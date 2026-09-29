package chimera.backend;

import haxe.io.Bytes;

/**
 * Ronda 119: decodificador ASTC (LDR, 2D) en software.
 * Ports móviles de V-Slice guardan las texturas como .astc (formato de GPU móvil que las GPU de PC no leen).
 * Se decodifica a RGBA8 al cargar la imagen. Implementación según la especificación Khronos
 * (KHR_texture_compression_astc_ldr): block modes, ISE (trits/quints), particiones, CEM LDR, dual plane,
 * infill de pesos, void-extent. Modos HDR -> color de error (magenta), como el decodificador de referencia.
 */
class AstcDecoder
{
    public static inline var MAGIC:Int = 0x5CA1AB13;

    // ---------- tablas ----------
    // niveles de cuantización: [trits, quints, bits]
    static var QUANT_LEVELS:Array<Int> = [2, 3, 4, 5, 6, 8, 10, 12, 16, 20, 24, 32, 40, 48, 64, 80, 96, 128, 160, 192, 256];
    static var WEIGHT_LEVELS:Array<Int> = [2, 3, 4, 5, 6, 8, 10, 12, 16, 20, 24, 32];

    static inline function levelTrits(l:Int):Int return (l == 3 || l == 6 || l == 12 || l == 24 || l == 48 || l == 96 || l == 192) ? 1 : 0;
    static inline function levelQuints(l:Int):Int return (l == 5 || l == 10 || l == 20 || l == 40 || l == 80 || l == 160) ? 1 : 0;

    static function levelBits(l:Int):Int
    {
        var base = l;
        if (levelTrits(l) == 1) base = Std.int(l / 3);
        else if (levelQuints(l) == 1) base = Std.int(l / 5);
        var n = 0;
        while ((1 << n) < base) n++;
        return n;
    }

    static function iseBitCount(count:Int, level:Int):Int
    {
        var n = levelBits(level);
        if (levelTrits(level) == 1) return count * n + Std.int((8 * count + 4) / 5);
        if (levelQuints(level) == 1) return count * n + Std.int((7 * count + 2) / 3);
        return count * n;
    }

    // ---------- estado por bloque (reutilizado) ----------
    var blk:Array<Int> = [0, 0, 0, 0];
    var rev:Array<Int> = [0, 0, 0, 0];
    var iseOut:Array<Int> = [for (i in 0...128) 0];
    var weights:Array<Int> = [for (i in 0...128) 0];
    var colorVals:Array<Int> = [for (i in 0...32) 0];
    var ep:Array<Int> = [for (i in 0...32) 0]; // 4 particiones x 2 endpoints x 4 canales
    var cems:Array<Int> = [0, 0, 0, 0];
    var infW0:Array<Int> = [];
    var infW1:Array<Int> = [];
    var texW:Array<Int> = [];      // pesos por texel (plano 0)
    var texW2:Array<Int> = [];     // plano 1
    var bw:Int;
    var bh:Int;
    // tabla de infill cacheada por (gridW, gridH)
    var infillKey:Int = -1;
    var infIdx:Array<Int> = [];    // 4 índices por texel
    var infFac:Array<Int> = [];    // 4 factores por texel
    var partCache:Map<Int, Array<Int>> = new Map();

    public function new(blockW:Int, blockH:Int)
    {
        bw = blockW;
        bh = blockH;
        var n = bw * bh;
        texW = [for (i in 0...n) 0];
        texW2 = [for (i in 0...n) 0];
    }

    #if (sys && !macro && !eval)
    /** Carga un .astc como BitmapData (RGBA8). null si el archivo no es ASTC 2D LDR válido. */
    public static function loadBitmap(path:String):openfl.display.BitmapData
    {
        try
        {
            var t0 = haxe.Timer.stamp();
            var r = decode(sys.io.File.getBytes(path));
            if (r == null) { trace('[AstcDecoder] Archivo ASTC no soportado: $path'); return null; }
            var buf = new lime.graphics.ImageBuffer(lime.utils.UInt8Array.fromBytes(r.rgba), r.width, r.height, 32, lime.graphics.PixelFormat.RGBA32);
            buf.premultiplied = false;
            var bmp = openfl.display.BitmapData.fromImage(new lime.graphics.Image(buf));
            trace('[AstcDecoder] ${r.width}x${r.height} decodificado en ${Math.round((haxe.Timer.stamp() - t0) * 1000)} ms: $path');
            return bmp;
        }
        catch (e:Dynamic)
        {
            trace('[AstcDecoder] Error decodificando $path: $e');
            return null;
        }
    }
    #end

    /** Devuelve {width, height, rgba} o null si no es un .astc 2D válido. */
    public static function decode(file:Bytes):{width:Int, height:Int, rgba:Bytes}
    {
        if (file == null || file.length < 16) return null;
        if (file.getInt32(0) != MAGIC) return null;
        var bx = file.get(4), by = file.get(5), bz = file.get(6);
        if (bz != 1 || bx < 4 || by < 4 || bx > 12 || by > 12) return null;
        var w = file.get(7) | (file.get(8) << 8) | (file.get(9) << 16);
        var h = file.get(10) | (file.get(11) << 8) | (file.get(12) << 16);
        if (w <= 0 || h <= 0) return null;
        var bxn = Std.int((w + bx - 1) / bx), byn = Std.int((h + by - 1) / by);
        if (file.length < 16 + bxn * byn * 16) return null;
        var out = Bytes.alloc(w * h * 4);
        var dec = new AstcDecoder(bx, by);
        var px = [for (i in 0...(bx * by * 4)) 0];
        var off = 16;
        for (j in 0...byn)
        {
            for (i in 0...bxn)
            {
                dec.decodeBlock(file, off, px);
                off += 16;
                var x0 = i * bx, y0 = j * by;
                for (ty in 0...by)
                {
                    var y = y0 + ty;
                    if (y >= h) break;
                    var o = (y * w + x0) * 4;
                    var p = ty * bx * 4;
                    for (tx in 0...bx)
                    {
                        if (x0 + tx >= w) break;
                        out.set(o, px[p]);
                        out.set(o + 1, px[p + 1]);
                        out.set(o + 2, px[p + 2]);
                        out.set(o + 3, px[p + 3]);
                        o += 4;
                        p += 4;
                    }
                }
            }
        }
        return {width: w, height: h, rgba: out};
    }

    // ---------- lectura de bits ----------
    // Límite de lectura de la secuencia ISE actual: los bits que faltan de un grupo trit/quint incompleto
    // valen 0 (no se leen los datos que siguen, p.ej. los pesos).
    static var readLimit:Int = 128;

    static inline function bitsFrom(words:Array<Int>, pos:Int, n:Int):Int
    {
        if (n <= 0) return 0;
        var r = 0;
        var i = 0;
        while (i < n)
        {
            var p = pos + i;
            if (p >= readLimit) break;
            if (p >= 0 && ((words[p >> 5] >>> (p & 31)) & 1) != 0) r |= (1 << i);
            i++;
        }
        return r;
    }

    inline function bits(pos:Int, n:Int):Int return bitsFrom(blk, pos, n);

    static inline function reverse32(v:Int):Int
    {
        v = ((v >>> 1) & 0x55555555) | ((v & 0x55555555) << 1);
        v = ((v >>> 2) & 0x33333333) | ((v & 0x33333333) << 2);
        v = ((v >>> 4) & 0x0F0F0F0F) | ((v & 0x0F0F0F0F) << 4);
        v = ((v >>> 8) & 0x00FF00FF) | ((v & 0x00FF00FF) << 8);
        return (v >>> 16) | (v << 16);
    }

    function fillError(px:Array<Int>):Void
    {
        var n = bw * bh;
        for (i in 0...n) { px[i * 4] = 255; px[i * 4 + 1] = 0; px[i * 4 + 2] = 255; px[i * 4 + 3] = 255; }
    }

    // ---------- bloque ----------
    public function decodeBlock(src:Bytes, off:Int, px:Array<Int>):Void
    {
        for (k in 0...4) blk[k] = src.getInt32(off + k * 4);
        readLimit = 128;

        var mode = bits(0, 11);
        // void-extent
        if ((mode & 0x1FF) == 0x1FC)
        {
            if ((mode & 0x200) != 0) { fillError(px); return; } // HDR
            var r = bits(64, 16) >>> 8, g = bits(80, 16) >>> 8, b = bits(96, 16) >>> 8, a = bits(112, 16) >>> 8;
            var n = bw * bh;
            for (i in 0...n) { px[i * 4] = r; px[i * 4 + 1] = g; px[i * 4 + 2] = b; px[i * 4 + 3] = a; }
            return;
        }

        // block mode
        var gw = 0, gh = 0;
        var baseQ = (mode >> 4) & 1;
        var hbit = (mode >> 9) & 1;
        var dual = (mode >> 10) & 1;
        var a = (mode >> 5) & 3;
        if ((mode & 3) != 0)
        {
            baseQ |= (mode & 3) << 1;
            var b = (mode >> 7) & 3;
            switch ((mode >> 2) & 3)
            {
                case 0: gw = b + 4; gh = a + 2;
                case 1: gw = b + 8; gh = a + 2;
                case 2: gw = a + 2; gh = b + 8;
                default:
                    b &= 1;
                    if ((mode & 0x100) != 0) { gw = b + 2; gh = a + 2; }
                    else { gw = a + 2; gh = b + 6; }
            }
        }
        else
        {
            baseQ |= ((mode >> 2) & 3) << 1;
            if (((mode >> 2) & 3) == 0) { fillError(px); return; }
            var b = (mode >> 9) & 3;
            switch ((mode >> 7) & 3)
            {
                case 0: gw = 12; gh = a + 2;
                case 1: gw = a + 2; gh = 12;
                case 2: gw = a + 6; gh = b + 6; dual = 0; hbit = 0;
                default:
                    switch (a)
                    {
                        case 0: gw = 6; gh = 10;
                        case 1: gw = 10; gh = 6;
                        default: fillError(px); return;
                    }
            }
        }
        if (gw > bw || gh > bh) { fillError(px); return; }
        var wLevel = WEIGHT_LEVELS[(baseQ - 2) + 6 * hbit];
        var planes = dual + 1;
        var wCount = gw * gh * planes;
        if (wCount > 64) { fillError(px); return; }
        var wBits = iseBitCount(wCount, wLevel);
        if (wBits < 24 || wBits > 96) { fillError(px); return; }

        var partitions = bits(11, 2) + 1;
        if (dual == 1 && partitions == 4) { fillError(px); return; }

        // CEM
        var colorStart:Int;
        var belowWeights = 128 - wBits;
        var partIndex = 0;
        if (partitions == 1)
        {
            cems[0] = bits(13, 4);
            colorStart = 17;
        }
        else
        {
            partIndex = bits(13, 10);
            colorStart = 29;
            var cem = bits(23, 6);
            var baseClass = cem & 3;
            if (baseClass == 0)
            {
                for (p in 0...partitions) cems[p] = (cem >> 2) & 0xF;
            }
            else
            {
                var extra = 3 * partitions - 4;
                belowWeights -= extra;
                var enc = cem | (bits(belowWeights, extra) << 6);
                baseClass--;
                var bp = 2;
                for (p in 0...partitions) { cems[p] = (((enc >> bp) & 1) + baseClass) << 2; bp++; }
                for (p in 0...partitions) { cems[p] |= (enc >> bp) & 3; bp += 2; }
            }
        }
        var ccs = -1;
        if (dual == 1)
        {
            belowWeights -= 2;
            ccs = bits(belowWeights, 2);
        }

        var colorCount = 0;
        for (p in 0...partitions) colorCount += ((cems[p] >> 2) + 1) * 2;
        if (colorCount > 18) { fillError(px); return; }
        var colorBits = belowWeights - colorStart;
        if (colorBits < 0) { fillError(px); return; }
        var cLevel = -1;
        var qi = QUANT_LEVELS.length - 1;
        while (qi >= 0)
        {
            if (iseBitCount(colorCount, QUANT_LEVELS[qi]) <= colorBits) { cLevel = QUANT_LEVELS[qi]; break; }
            qi--;
        }
        if (cLevel < 6) { fillError(px); return; }

        // colores
        decodeISE(blk, colorStart, colorCount, cLevel);
        for (i in 0...colorCount) colorVals[i] = unquantColor(iseOut[i], cLevel);
        var ci = 0;
        for (p in 0...partitions)
        {
            if (!decodeEndpoints(cems[p], ci, p)) { fillError(px); return; }
            ci += ((cems[p] >> 2) + 1) * 2;
        }

        readLimit = 128;
        // pesos (leídos invertidos desde el bit 127)
        for (k in 0...4) rev[k] = reverse32(blk[3 - k]);
        decodeISE(rev, 0, wCount, wLevel);
        for (i in 0...wCount) weights[i] = unquantWeight(iseOut[i], wLevel);

        infill(gw, gh, planes);

        // partición por texel
        var partMap:Array<Int> = null;
        if (partitions > 1) partMap = getPartitionMap(partIndex, partitions);

        var n = bw * bh;
        for (t in 0...n)
        {
            var p = partMap != null ? partMap[t] : 0;
            var e = p * 8;
            var w0 = texW[t];
            var w1 = dual == 1 ? texW2[t] : w0;
            for (c in 0...4)
            {
                var w = (c == ccs) ? w1 : w0;
                var c0 = ep[e + c], c1 = ep[e + 4 + c];
                c0 = (c0 << 8) | c0;
                c1 = (c1 << 8) | c1;
                var v = (c0 * (64 - w) + c1 * w + 32) >> 6;
                px[t * 4 + c] = (v * 255 + 32768) >> 16;
            }
        }
    }

    // ---------- ISE ----------
    function decodeISE(words:Array<Int>, start:Int, count:Int, level:Int):Void
    {
        var n = levelBits(level);
        var pos = start;
        var mask = (1 << n) - 1;
        readLimit = start + iseBitCount(count, level);
        if (readLimit > 128) readLimit = 128;
        if (levelTrits(level) == 1)
        {
            var i = 0;
            while (i < count)
            {
                var m = [0, 0, 0, 0, 0];
                var t = 0;
                m[0] = bitsFrom(words, pos, n); pos += n;
                t |= bitsFrom(words, pos, 2); pos += 2;
                m[1] = bitsFrom(words, pos, n); pos += n;
                t |= bitsFrom(words, pos, 2) << 2; pos += 2;
                m[2] = bitsFrom(words, pos, n); pos += n;
                t |= bitsFrom(words, pos, 1) << 4; pos += 1;
                m[3] = bitsFrom(words, pos, n); pos += n;
                t |= bitsFrom(words, pos, 2) << 5; pos += 2;
                m[4] = bitsFrom(words, pos, n); pos += n;
                t |= bitsFrom(words, pos, 1) << 7; pos += 1;
                var tr = decodeTrits(t);
                for (k in 0...5)
                {
                    if (i + k >= count) break;
                    iseOut[i + k] = (tr[k] << n) | (m[k] & mask);
                }
                i += 5;
            }
        }
        else if (levelQuints(level) == 1)
        {
            var i = 0;
            while (i < count)
            {
                var m = [0, 0, 0];
                var q = 0;
                m[0] = bitsFrom(words, pos, n); pos += n;
                q |= bitsFrom(words, pos, 3); pos += 3;
                m[1] = bitsFrom(words, pos, n); pos += n;
                q |= bitsFrom(words, pos, 2) << 3; pos += 2;
                m[2] = bitsFrom(words, pos, n); pos += n;
                q |= bitsFrom(words, pos, 2) << 5; pos += 2;
                var qu = decodeQuints(q);
                for (k in 0...3)
                {
                    if (i + k >= count) break;
                    iseOut[i + k] = (qu[k] << n) | (m[k] & mask);
                }
                i += 3;
            }
        }
        else
        {
            for (i in 0...count) { iseOut[i] = bitsFrom(words, pos, n); pos += n; }
        }
    }

    static function decodeTrits(T:Int):Array<Int>
    {
        var t0, t1, t2, t3, t4;
        var C:Int;
        if (((T >> 2) & 7) == 7)
        {
            C = (((T >> 5) & 7) << 2) | (T & 3);
            t4 = 2; t3 = 2;
        }
        else
        {
            C = T & 0x1F;
            if (((T >> 5) & 3) == 3) { t4 = 2; t3 = (T >> 7) & 1; }
            else { t4 = (T >> 7) & 1; t3 = (T >> 5) & 3; }
        }
        if ((C & 3) == 3)
        {
            t2 = 2; t1 = (C >> 4) & 1;
            var c3 = (C >> 3) & 1, c2 = (C >> 2) & 1;
            t0 = (c3 << 1) | (c2 & (1 - c3));
        }
        else if (((C >> 2) & 3) == 3)
        {
            t2 = 2; t1 = 2; t0 = C & 3;
        }
        else
        {
            t2 = (C >> 4) & 1; t1 = (C >> 2) & 3;
            var c1 = (C >> 1) & 1, c0 = C & 1;
            t0 = (c1 << 1) | (c0 & (1 - c1));
        }
        return [t0, t1, t2, t3, t4];
    }

    static function decodeQuints(Q:Int):Array<Int>
    {
        var q0, q1, q2;
        if (((Q >> 1) & 3) == 3 && ((Q >> 5) & 3) == 0)
        {
            var q0b = Q & 1;
            var nq0 = 1 - q0b;
            q2 = (q0b << 2) | ((((Q >> 4) & 1) & nq0) << 1) | (((Q >> 3) & 1) & nq0);
            q1 = 4; q0 = 4;
        }
        else
        {
            var C:Int;
            if (((Q >> 1) & 3) == 3)
            {
                q2 = 4;
                C = (((Q >> 3) & 3) << 3) | (((~(Q >> 5)) & 3) << 1) | (Q & 1);
            }
            else
            {
                q2 = (Q >> 5) & 3;
                C = Q & 0x1F;
            }
            if ((C & 7) == 5) { q1 = 4; q0 = (C >> 3) & 3; }
            else { q1 = (C >> 3) & 3; q0 = C & 7; }
        }
        return [q0, q1, q2];
    }

    // ---------- descuantización ----------
    static function unquantColor(v:Int, level:Int):Int
    {
        var n = levelBits(level);
        var trit = levelTrits(level) == 1, quint = levelQuints(level) == 1;
        if (!trit && !quint)
        {
            // replicación de bits a 8
            var r = 0, sh = 8;
            while (sh > 0)
            {
                sh -= n;
                if (sh >= 0) r |= v << sh;
                else r |= v >> (-sh);
            }
            return r & 0xFF;
        }
        var D = v >> n;
        var bb = v & ((1 << n) - 1);
        var A = (bb & 1) != 0 ? 0x1FF : 0;
        var b = (bb >> 1) & 1, c = (bb >> 2) & 1, d = (bb >> 3) & 1, e = (bb >> 4) & 1, f = (bb >> 5) & 1;
        var B = 0, C = 0;
        if (trit)
        {
            switch (n)
            {
                case 1: B = 0; C = 204;
                case 2: B = (b << 8) | (b << 4) | (b << 2) | (b << 1); C = 93;
                case 3: B = (c << 8) | (b << 7) | (c << 3) | (b << 2) | (c << 1) | b; C = 44;
                case 4: B = (d << 8) | (c << 7) | (b << 6) | (d << 2) | (c << 1) | b; C = 22;
                case 5: B = (e << 8) | (d << 7) | (c << 6) | (b << 5) | (e << 1) | d; C = 11;
                case 6: B = (f << 8) | (e << 7) | (d << 6) | (c << 5) | (b << 4) | f; C = 5;
                default:
            }
        }
        else
        {
            switch (n)
            {
                case 1: B = 0; C = 113;
                case 2: B = (b << 8) | (b << 3) | (b << 2); C = 54;
                case 3: B = (c << 8) | (b << 7) | (c << 2) | (b << 1) | c; C = 26;
                case 4: B = (d << 8) | (c << 7) | (b << 6) | (d << 1) | c; C = 13;
                case 5: B = (e << 8) | (d << 7) | (c << 6) | (b << 5) | e; C = 6;
                default:
            }
        }
        var T = D * C + B;
        T ^= A;
        return ((A & 0x80) | (T >> 2)) & 0xFF;
    }

    static function unquantWeight(v:Int, level:Int):Int
    {
        var n = levelBits(level);
        var trit = levelTrits(level) == 1, quint = levelQuints(level) == 1;
        var r:Int;
        if (!trit && !quint)
        {
            r = 0;
            var sh = 6;
            while (sh > 0)
            {
                sh -= n;
                if (sh >= 0) r |= v << sh;
                else r |= v >> (-sh);
            }
            r &= 0x3F;
        }
        else if (n == 0)
        {
            if (trit) r = [0, 32, 63][v];
            else r = [0, 16, 32, 47, 63][v];
        }
        else
        {
            var D = v >> n;
            var bb = v & ((1 << n) - 1);
            var A = (bb & 1) != 0 ? 0x7F : 0;
            var b = (bb >> 1) & 1, c = (bb >> 2) & 1;
            var B = 0, C = 0;
            if (trit)
            {
                switch (n)
                {
                    case 1: B = 0; C = 50;
                    case 2: B = (b << 6) | (b << 2) | b; C = 23;
                    case 3: B = (c << 6) | (b << 5) | (c << 1) | b; C = 11;
                    default:
                }
            }
            else
            {
                switch (n)
                {
                    case 1: B = 0; C = 28;
                    case 2: B = (b << 6) | (b << 1); C = 13;
                    default:
                }
            }
            var T = D * C + B;
            T ^= A;
            r = (A & 0x20) | (T >> 2);
        }
        if (r > 32) r++;
        return r;
    }

    // ---------- endpoints (LDR) ----------
    static inline function clamp8(v:Int):Int return v < 0 ? 0 : (v > 255 ? 255 : v);

    inline function setEp(p:Int, which:Int, r:Int, g:Int, b:Int, a:Int):Void
    {
        var o = p * 8 + which * 4;
        ep[o] = clamp8(r); ep[o + 1] = clamp8(g); ep[o + 2] = clamp8(b); ep[o + 3] = clamp8(a);
    }

    var bt:Array<Int> = [0, 0];

    // bit_transfer_signed(a, b): devuelve en bt[0]=a, bt[1]=b
    inline function bitTransfer(a:Int, b:Int):Void
    {
        b = (b >> 1) | (a & 0x80);
        a = (a >> 1) & 0x3F;
        if ((a & 0x20) != 0) a -= 0x40;
        bt[0] = a;
        bt[1] = b;
    }

    function decodeEndpoints(cem:Int, i:Int, p:Int):Bool
    {
        var v = colorVals;
        switch (cem)
        {
            case 0:
                setEp(p, 0, v[i], v[i], v[i], 255);
                setEp(p, 1, v[i + 1], v[i + 1], v[i + 1], 255);
            case 1:
                var l0 = (v[i] >> 2) | (v[i + 1] & 0xC0);
                var l1 = l0 + (v[i + 1] & 0x3F);
                if (l1 > 255) l1 = 255;
                setEp(p, 0, l0, l0, l0, 255);
                setEp(p, 1, l1, l1, l1, 255);
            case 4:
                setEp(p, 0, v[i], v[i], v[i], v[i + 2]);
                setEp(p, 1, v[i + 1], v[i + 1], v[i + 1], v[i + 3]);
            case 5:
                bitTransfer(v[i + 1], v[i]); var d0 = bt[0], b0 = bt[1];
                bitTransfer(v[i + 3], v[i + 2]); var d1 = bt[0], b1 = bt[1];
                setEp(p, 0, b0, b0, b0, b1);
                setEp(p, 1, b0 + d0, b0 + d0, b0 + d0, b1 + d1);
            case 6:
                var s = v[i + 3];
                setEp(p, 0, (v[i] * s) >> 8, (v[i + 1] * s) >> 8, (v[i + 2] * s) >> 8, 255);
                setEp(p, 1, v[i], v[i + 1], v[i + 2], 255);
            case 8:
                var s0 = v[i] + v[i + 2] + v[i + 4], s1 = v[i + 1] + v[i + 3] + v[i + 5];
                if (s1 >= s0)
                {
                    setEp(p, 0, v[i], v[i + 2], v[i + 4], 255);
                    setEp(p, 1, v[i + 1], v[i + 3], v[i + 5], 255);
                }
                else
                {
                    setEp(p, 0, (v[i + 1] + v[i + 5]) >> 1, (v[i + 3] + v[i + 5]) >> 1, v[i + 5], 255);
                    setEp(p, 1, (v[i] + v[i + 4]) >> 1, (v[i + 2] + v[i + 4]) >> 1, v[i + 4], 255);
                }
            case 9:
                bitTransfer(v[i + 1], v[i]); var dr = bt[0], r0 = bt[1];
                bitTransfer(v[i + 3], v[i + 2]); var dg = bt[0], g0 = bt[1];
                bitTransfer(v[i + 5], v[i + 4]); var db = bt[0], b0 = bt[1];
                if (dr + dg + db >= 0)
                {
                    setEp(p, 0, r0, g0, b0, 255);
                    setEp(p, 1, r0 + dr, g0 + dg, b0 + db, 255);
                }
                else
                {
                    var r1 = r0 + dr, g1 = g0 + dg, b1 = b0 + db;
                    setEp(p, 0, (r1 + b1) >> 1, (g1 + b1) >> 1, b1, 255);
                    setEp(p, 1, (r0 + b0) >> 1, (g0 + b0) >> 1, b0, 255);
                }
            case 10:
                var s = v[i + 3];
                setEp(p, 0, (v[i] * s) >> 8, (v[i + 1] * s) >> 8, (v[i + 2] * s) >> 8, v[i + 4]);
                setEp(p, 1, v[i], v[i + 1], v[i + 2], v[i + 5]);
            case 12:
                var s0 = v[i] + v[i + 2] + v[i + 4], s1 = v[i + 1] + v[i + 3] + v[i + 5];
                if (s1 >= s0)
                {
                    setEp(p, 0, v[i], v[i + 2], v[i + 4], v[i + 6]);
                    setEp(p, 1, v[i + 1], v[i + 3], v[i + 5], v[i + 7]);
                }
                else
                {
                    setEp(p, 0, (v[i + 1] + v[i + 5]) >> 1, (v[i + 3] + v[i + 5]) >> 1, v[i + 5], v[i + 7]);
                    setEp(p, 1, (v[i] + v[i + 4]) >> 1, (v[i + 2] + v[i + 4]) >> 1, v[i + 4], v[i + 6]);
                }
            case 13:
                bitTransfer(v[i + 1], v[i]); var dr = bt[0], r0 = bt[1];
                bitTransfer(v[i + 3], v[i + 2]); var dg = bt[0], g0 = bt[1];
                bitTransfer(v[i + 5], v[i + 4]); var db = bt[0], b0 = bt[1];
                bitTransfer(v[i + 7], v[i + 6]); var da = bt[0], a0 = bt[1];
                if (dr + dg + db >= 0)
                {
                    setEp(p, 0, r0, g0, b0, a0);
                    setEp(p, 1, r0 + dr, g0 + dg, b0 + db, a0 + da);
                }
                else
                {
                    var r1 = r0 + dr, g1 = g0 + dg, b1 = b0 + db, a1 = a0 + da;
                    setEp(p, 0, (r1 + b1) >> 1, (g1 + b1) >> 1, b1, a1);
                    setEp(p, 1, (r0 + b0) >> 1, (g0 + b0) >> 1, b0, a0);
                }
            default:
                return false; // HDR
        }
        return true;
    }

    // ---------- infill de pesos ----------
    function infill(gw:Int, gh:Int, planes:Int):Void
    {
        var key = gw * 100 + gh;
        if (key != infillKey)
        {
            infillKey = key;
            var n = bw * bh;
            infIdx = [for (i in 0...(n * 4)) 0];
            infFac = [for (i in 0...(n * 4)) 0];
            var ds = Std.int((1024 + (bw >> 1)) / (bw - 1));
            var dt = Std.int((1024 + (bh >> 1)) / (bh - 1));
            var maxIdx = gw * gh - 1;
            for (t in 0...bh)
                for (s in 0...bw)
                {
                    var cs = ds * s, ct = dt * t;
                    var gs = (cs * (gw - 1) + 32) >> 6;
                    var gt = (ct * (gh - 1) + 32) >> 6;
                    var js = gs >> 4, fs = gs & 0xF;
                    var jt = gt >> 4, ft = gt & 0xF;
                    var v0 = js + jt * gw;
                    var w11 = (fs * ft + 8) >> 4;
                    var w10 = ft - w11;
                    var w01 = fs - w11;
                    var w00 = 16 - fs - ft + w11;
                    var o = (t * bw + s) * 4;
                    infIdx[o] = v0 > maxIdx ? maxIdx : v0;
                    infIdx[o + 1] = v0 + 1 > maxIdx ? maxIdx : v0 + 1;
                    infIdx[o + 2] = v0 + gw > maxIdx ? maxIdx : v0 + gw;
                    infIdx[o + 3] = v0 + gw + 1 > maxIdx ? maxIdx : v0 + gw + 1;
                    infFac[o] = w00; infFac[o + 1] = w01; infFac[o + 2] = w10; infFac[o + 3] = w11;
                }
        }
        var n = bw * bh;
        for (t in 0...n)
        {
            var o = t * 4;
            if (planes == 1)
            {
                texW[t] = (weights[infIdx[o]] * infFac[o] + weights[infIdx[o + 1]] * infFac[o + 1]
                    + weights[infIdx[o + 2]] * infFac[o + 2] + weights[infIdx[o + 3]] * infFac[o + 3] + 8) >> 4;
            }
            else
            {
                texW[t] = (weights[infIdx[o] * 2] * infFac[o] + weights[infIdx[o + 1] * 2] * infFac[o + 1]
                    + weights[infIdx[o + 2] * 2] * infFac[o + 2] + weights[infIdx[o + 3] * 2] * infFac[o + 3] + 8) >> 4;
                texW2[t] = (weights[infIdx[o] * 2 + 1] * infFac[o] + weights[infIdx[o + 1] * 2 + 1] * infFac[o + 1]
                    + weights[infIdx[o + 2] * 2 + 1] * infFac[o + 2] + weights[infIdx[o + 3] * 2 + 1] * infFac[o + 3] + 8) >> 4;
            }
        }
    }

    // ---------- particiones ----------
    function getPartitionMap(seed:Int, count:Int):Array<Int>
    {
        var key = seed | (count << 10);
        var m = partCache.get(key);
        if (m != null) return m;
        var small = bw * bh < 31;
        m = [];
        for (y in 0...bh)
            for (x in 0...bw)
                m.push(selectPartition(seed, x, y, 0, count, small));
        partCache.set(key, m);
        return m;
    }

    static function hash52(p:Int):Int
    {
        p ^= p >>> 15; p -= p << 17; p += p << 7; p += p << 4;
        p ^= p >>> 5; p += p << 16; p ^= p >>> 7; p ^= p >>> 3;
        p ^= p << 6; p ^= p >>> 17;
        return p;
    }

    static function selectPartition(seed:Int, x:Int, y:Int, z:Int, count:Int, small:Bool):Int
    {
        if (small) { x <<= 1; y <<= 1; z <<= 1; }
        seed += (count - 1) * 1024;
        var rnum = hash52(seed);
        var s1 = rnum & 0xF, s2 = (rnum >>> 4) & 0xF, s3 = (rnum >>> 8) & 0xF, s4 = (rnum >>> 12) & 0xF;
        var s5 = (rnum >>> 16) & 0xF, s6 = (rnum >>> 20) & 0xF, s7 = (rnum >>> 24) & 0xF, s8 = (rnum >>> 28) & 0xF;
        var s9 = (rnum >>> 18) & 0xF, s10 = (rnum >>> 22) & 0xF, s11 = (rnum >>> 26) & 0xF;
        var s12 = ((rnum >>> 30) | (rnum << 2)) & 0xF;
        s1 *= s1; s2 *= s2; s3 *= s3; s4 *= s4; s5 *= s5; s6 *= s6;
        s7 *= s7; s8 *= s8; s9 *= s9; s10 *= s10; s11 *= s11; s12 *= s12;
        var sh1:Int, sh2:Int;
        if ((seed & 1) != 0)
        {
            sh1 = (seed & 2) != 0 ? 4 : 5;
            sh2 = count == 3 ? 6 : 5;
        }
        else
        {
            sh1 = count == 3 ? 6 : 5;
            sh2 = (seed & 2) != 0 ? 4 : 5;
        }
        var sh3 = (seed & 0x10) != 0 ? sh1 : sh2;
        s1 >>= sh1; s2 >>= sh2; s3 >>= sh1; s4 >>= sh2; s5 >>= sh1; s6 >>= sh2;
        s7 >>= sh1; s8 >>= sh2; s9 >>= sh3; s10 >>= sh3; s11 >>= sh3; s12 >>= sh3;
        var a = (s1 * x + s2 * y + s11 * z + (rnum >>> 14)) & 0x3F;
        var b = (s3 * x + s4 * y + s12 * z + (rnum >>> 10)) & 0x3F;
        var c = (s5 * x + s6 * y + s9 * z + (rnum >>> 6)) & 0x3F;
        var d = (s7 * x + s8 * y + s10 * z + (rnum >>> 2)) & 0x3F;
        if (count < 4) d = 0;
        if (count < 3) c = 0;
        if (a >= b && a >= c && a >= d) return 0;
        if (b >= c && b >= d) return 1;
        if (c >= d) return 2;
        return 3;
    }
}
