package chimera.backend;

import lime.media.AudioBuffer;
import openfl.media.Sound;

/**
 * EQ por software: filtra el PCM al cargar (low-shelf 180 Hz + high-shelf 5 kHz, biquad RBJ); no usa OpenAL EFX.
 * Un cambio de valor aplica al recargar el audio (Paths.invalidateSoundCache vacía la caché).
 */
class AudioEQ
{
    static inline var BASS_MAX_DB:Float = 12;
    static inline var CLARITY_MAX_DB:Float = 9;
    static inline var LOW_FREQ:Float = 180;
    static inline var HIGH_FREQ:Float = 5000;

    public static function bassDb():Float return clamp01(Enhancements.get(Enhancements.KEY_BASS, 0)) * BASS_MAX_DB;

    public static function clarityDb():Float return clamp01(Enhancements.get(Enhancements.KEY_CLARITY, 0)) * CLARITY_MAX_DB;

    public static function active():Bool return bassDb() > 0.05 || clarityDb() > 0.05;

    public static function loadSound(path:String):Sound
    {
        if (!active()) return Sound.fromFile(path);
        var buf:AudioBuffer = null;
        try buf = AudioBuffer.fromFile(path) catch (e:Dynamic) {}
        if (buf == null) return Sound.fromFile(path);
        try process(buf) catch (e:Dynamic) trace('[AudioEQ] Error procesando $path: $e');
        return Sound.fromAudioBuffer(buf);
    }

    public static function prepareSound(sound:Sound):Sound
    {
        if (sound == null || !active()) return sound;
        #if !flash
        try
        {
            var source:AudioBuffer = @:privateAccess sound.__buffer;
            if (source == null || source.data == null || source.bitsPerSample != 16) return sound;
            var copy = new AudioBuffer();
            copy.bitsPerSample = source.bitsPerSample;
            copy.channels = source.channels;
            copy.sampleRate = source.sampleRate;
            var bytes:haxe.io.Bytes = source.data.buffer;
            copy.data = lime.utils.UInt8Array.fromBytes(bytes.sub(source.data.byteOffset, source.data.byteLength));
            if (process(copy)) return Sound.fromAudioBuffer(copy);
        }
        catch (e:Dynamic) trace('[AudioEQ] Recurso empaquetado sin EQ: $e');
        #end
        return sound;
    }

    /** Filtra el buffer en el lugar. Solo PCM de 16 bits (lo que entrega lime para OGG/WAV). */
    public static function process(buf:AudioBuffer):Bool
    {
        if (buf == null || buf.data == null || buf.bitsPerSample != 16 || buf.channels < 1 || buf.sampleRate <= 0) return false;
        var bDb = bassDb(), cDb = clarityDb();
        var fs:Float = buf.sampleRate;
        var lo = shelf(true, LOW_FREQ, bDb, fs);
        var hi = shelf(false, HIGH_FREQ, cDb, fs);
        // headroom: la mitad del realce máximo, el resto lo absorbe el limitador suave
        var pre = Math.pow(10, -Math.max(bDb, cDb) * 0.5 / 20) / 32768;

        var bytes:haxe.io.Bytes = buf.data.buffer;
        var off = buf.data.byteOffset;
        var ch = buf.channels;
        var frames = Std.int(Std.int(buf.data.byteLength / 2) / ch);
        // estado Direct Form I por canal: [x1, x2, y1, y2] graves + [x1, x2, y1, y2] agudos
        var st = new haxe.ds.Vector<Float>(ch * 8);
        for (j in 0...st.length) st[j] = 0;

        var lb0 = lo[0], lb1 = lo[1], lb2 = lo[2], la1 = lo[3], la2 = lo[4];
        var hb0 = hi[0], hb1 = hi[1], hb2 = hi[2], ha1 = hi[3], ha2 = hi[4];
        var pos = off;
        for (f in 0...frames)
        {
            for (c in 0...ch)
            {
                var k = c * 8;
                var raw = bytes.getUInt16(pos);
                if (raw >= 32768) raw -= 65536;
                var x:Float = raw * pre;

                var y = lb0 * x + lb1 * st[k] + lb2 * st[k + 1] - la1 * st[k + 2] - la2 * st[k + 3];
                st[k + 1] = st[k]; st[k] = x; st[k + 3] = st[k + 2]; st[k + 2] = y;

                var z = hb0 * y + hb1 * st[k + 4] + hb2 * st[k + 5] - ha1 * st[k + 6] - ha2 * st[k + 7];
                st[k + 5] = st[k + 4]; st[k + 4] = y; st[k + 7] = st[k + 6]; st[k + 6] = z;

                // limitador suave por encima de 0.85 (nunca pasa de 1.0)
                var a = z < 0 ? -z : z;
                if (a > 0.85)
                {
                    var t = (a - 0.85) / 0.15;
                    a = 0.85 + 0.15 * (t / (1 + t));
                    z = z < 0 ? -a : a;
                }
                bytes.setUInt16(pos, Std.int(z * 32767) & 0xFFFF);
                pos += 2;
            }
        }
        return true;
    }

    /** Coeficientes RBJ (S = 1) normalizados por a0: [b0, b1, b2, a1, a2]. gainDb = 0 -> filtro identidad. */
    static function shelf(low:Bool, freq:Float, gainDb:Float, fs:Float):Array<Float>
    {
        if (freq >= fs * 0.45) freq = fs * 0.45;
        var A = Math.pow(10, gainDb / 40);
        var w0 = 2 * Math.PI * freq / fs;
        var cw = Math.cos(w0);
        var alpha = Math.sin(w0) / 2 * Math.sqrt(2);
        var sa = 2 * Math.sqrt(A) * alpha;
        var b0:Float, b1:Float, b2:Float, a0:Float, a1:Float, a2:Float;
        if (low)
        {
            b0 = A * ((A + 1) - (A - 1) * cw + sa);
            b1 = 2 * A * ((A - 1) - (A + 1) * cw);
            b2 = A * ((A + 1) - (A - 1) * cw - sa);
            a0 = (A + 1) + (A - 1) * cw + sa;
            a1 = -2 * ((A - 1) + (A + 1) * cw);
            a2 = (A + 1) + (A - 1) * cw - sa;
        }
        else
        {
            b0 = A * ((A + 1) + (A - 1) * cw + sa);
            b1 = -2 * A * ((A - 1) + (A + 1) * cw);
            b2 = A * ((A + 1) + (A - 1) * cw - sa);
            a0 = (A + 1) - (A - 1) * cw + sa;
            a1 = 2 * ((A - 1) - (A + 1) * cw);
            a2 = (A + 1) - (A - 1) * cw - sa;
        }
        return [b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0];
    }

    static inline function clamp01(v:Float):Float return v < 0 ? 0 : (v > 1 ? 1 : v);
}
