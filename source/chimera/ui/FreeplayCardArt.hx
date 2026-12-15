package chimera.ui;

import flixel.FlxG;
import flixel.graphics.FlxGraphic;
import flixel.util.FlxColor;
import openfl.display.BitmapData;
import openfl.geom.ColorTransform;
import openfl.geom.Matrix;
import openfl.geom.Point;
import openfl.geom.Rectangle;
import chimera.backend.CoolUtil;
import chimera.backend.Paths;
import chimera.backend.Song;
#if sys
import sys.FileSystem;
import sys.io.File;
#end

using StringTools;

/** Arte de una canción: nombres de archivo dentro de la caché ("" = no tiene). state: 0 sin resolver, 1 en cola, 2 listo. */
typedef CardArtEntry =
{
    var bg:String;
    var sil:String;
    var state:Int;
    var rev:Int;
}

private typedef ArtJob =
{
    var key:String;
    var song:String;
    var mod:String;
    var diffs:Array<String>;
}

private typedef SilSource =
{
    var png:String;
    var xml:String;
    var prefix:String;
}

/**
 * Miniaturas de las tarjetas de Freeplay: fondo del stage + silueta del rival.
 * Las imágenes originales se decodifican en un hilo de fondo, se reducen a una miniatura
 * y se liberan; la miniatura queda en cache/freeplay_cards/ para que las siguientes sesiones no lean charts ni atlas.
 */
@:access(chimera.backend.Paths)
class FreeplayCardArt
{
    // Miniatura del fondo al doble del área interior de la tarjeta (218 x 113).
    public static inline var THUMB_W:Int = 436;
    public static inline var THUMB_H:Int = 226;
    public static inline var SIL_H:Int = 170;

    static inline var CACHE_DIR:String = "cache/freeplay_cards/";
    static inline var INDEX_FILE:String = "cache/freeplay_cards/index.json";
    static inline var INDEX_VERSION:Int = 1;
    static inline var MAX_GRAPHICS:Int = 48;
    static inline var MAX_QUEUE:Int = 10;

    static var entries:Map<String, CardArtEntry> = new Map();
    static var graphics:Map<String, FlxGraphic> = new Map();
    static var lru:Array<String> = [];
    static var queue:Array<ArtJob> = [];
    static var busy:Bool = false;
    static var loading:Map<String, Bool> = new Map();
    static var indexDirty:Bool = false;
    static var indexSavedAt:Float = 0;
    static var gen:Int = 0;
    static var index:Dynamic = null;
    static var diskOk:Bool = true;

    static inline function keyOf(song:String, mod:String):String
        return (mod == null ? "" : mod) + "|" + song;

    public static function entry(song:String, mod:String):CardArtEntry
    {
        var key = keyOf(song, mod);
        var e = entries.get(key);
        if (e != null) return e;
        e = {bg: "", sil: "", state: 0, rev: 0};
        try
        {
            var rec:Dynamic = Reflect.field(loadIndex().songs, key);
            if (rec != null)
            {
                var b:String = rec.bg != null ? Std.string(rec.bg) : "";
                var s:String = rec.sil != null ? Std.string(rec.sil) : "";
                if ((b == "" || cached(b)) && (s == "" || cached(s))) { e.bg = b; e.sil = s; e.state = 2; }
            }
        }
        catch (ex:Dynamic) { trace('[FreeplayCardArt] índice: $ex'); }
        entries.set(key, e);
        return e;
    }

    /** Pide generar el arte de una canción todavía sin resolver. Lo más reciente va primero. */
    public static function request(song:String, mod:String, diffs:Array<String>):Void
    {
        var e = entry(song, mod);
        if (e.state != 0) return;
        e.state = 1;
        queue.unshift({key: keyOf(song, mod), song: song, mod: mod, diffs: diffs != null ? diffs : []});
        while (queue.length > MAX_QUEUE)
        {
            var old = queue.pop();
            var oe = entries.get(old.key);
            if (oe != null && oe.state == 1) oe.state = 0;
        }
    }

    /** Arranca el siguiente trabajo pendiente (uno a la vez). Llamar por frame solo con la selección quieta. */
    public static function tick():Void
    {
        // El índice se escribe como máximo cada 2 s (antes: una escritura síncrona por canción generada).
        if (indexDirty && haxe.Timer.stamp() - indexSavedAt > 2) { indexDirty = false; indexSavedAt = haxe.Timer.stamp(); saveIndex(); }
        if (busy || queue.length == 0) return;
        runJob(queue.shift());
    }

    public static function graphic(file:String):FlxGraphic
    {
        if (file == null || file == "") return null;
        var g = graphics.get(file);
        if (g != null && !g.isDestroyed && g.bitmap != null) { touch(file); return g; }
        graphics.remove(file);
        #if sys
        // La lectura y decodificación del PNG va en un hilo de fondo: hacerla acá trababa el menú al llegar a cada tarjeta.
        // Mientras llega devuelve null; al terminar sube rev de las entradas que usan el archivo y la tarjeta lo reaplica.
        if (!loading.exists(file))
        {
            try
            {
                var p = CACHE_DIR + file;
                if (FileSystem.exists(p))
                {
                    loading.set(file, true);
                    var myGen = gen;
                    var f = new lime.app.Future<BitmapData>(function() return BitmapData.fromFile(p), true);
                    f.onComplete(function(b:BitmapData)
                    {
                        loading.remove(file);
                        if (gen != myGen) { if (b != null) b.dispose(); return; }
                        if (b == null || b.width < 2) return;
                        put(file, b);
                        for (e in entries) if (e.bg == file || e.sil == file) e.rev++;
                    });
                    f.onError(function(_) { loading.remove(file); });
                }
            }
            catch (ex:Dynamic) { loading.remove(file); trace('[FreeplayCardArt] no se pudo leer $file: $ex'); }
        }
        #end
        return null;
    }

    /** Libera las miniaturas en memoria y descarta lo que esté en curso (al salir de Freeplay). */
    public static function clearMemory():Void
    {
        gen++;
        busy = false;
        loading = new Map();
        if (indexDirty) { indexDirty = false; saveIndex(); }
        queue = [];
        for (g in graphics) if (g != null) FlxG.bitmap.remove(g);
        graphics = new Map();
        lru = [];
        entries = new Map();
    }

    /** Borra las miniaturas guardadas para regenerarlas (un mod cambió su stage o su personaje). */
    public static function purgeDisk():Void
    {
        clearMemory();
        index = {v: INDEX_VERSION, songs: {}};
        #if sys
        try
        {
            if (FileSystem.exists(CACHE_DIR) && FileSystem.isDirectory(CACHE_DIR))
                for (f in FileSystem.readDirectory(CACHE_DIR))
                    if (f.endsWith(".png") || f.endsWith(".json")) FileSystem.deleteFile(CACHE_DIR + f);
        }
        catch (ex:Dynamic) { trace('[FreeplayCardArt] purgeDisk: $ex'); }
        #end
    }

    // ── Gráficos compartidos ─────────────────────────────────

    public static inline var FRAME_COLOR:Int = 0xFF7B2CF0;
    public static inline var GLOW_PAD:Int = 20;

    static function shared(key:String, build:Void->BitmapData):FlxGraphic
    {
        var g = FlxG.bitmap.get(key);
        if (g != null && !g.isDestroyed && g.bitmap != null) return g;
        if (g != null) FlxG.bitmap.remove(g);
        g = FlxGraphic.fromBitmapData(build(), false, key);
        g.persist = true;
        g.destroyOnNoUse = false;
        return g;
    }

    /** Marco de 480 x 270: borde exterior de 16 px, separación de 6 px, borde interior de 4 px, centro hueco. */
    public static function frameGraphic():FlxGraphic
    {
        return shared("chimera_fpcard_frame", function()
        {
            var b = new BitmapData(480, 270, true, FRAME_COLOR);
            b.fillRect(new Rectangle(16, 16, 448, 238), 0xFF0A0618);
            b.fillRect(new Rectangle(22, 22, 436, 226), FRAME_COLOR);
            b.fillRect(new Rectangle(26, 26, 428, 218), 0x00000000);
            return b;
        });
    }

    /** Resplandor (blend ADD): banda del borde encendida + halo que cae hacia afuera. Tarjeta 240 x 135 + GLOW_PAD. */
    public static function glowGraphic():FlxGraphic
    {
        return shared("chimera_fpcard_glow", function()
        {
            var w = 240 + GLOW_PAD * 2, h = 135 + GLOW_PAD * 2;
            var b = new BitmapData(w, h, true, 0);
            for (y in 0...h)
                for (x in 0...w)
                {
                    var lx = x + 0.5 - GLOW_PAD, ly = y + 0.5 - GLOW_PAD;
                    var dx = Math.max(0, Math.max(-lx, lx - 240));
                    var dy = Math.max(0, Math.max(-ly, ly - 135));
                    var a = 0.0;
                    if (dx == 0 && dy == 0)
                    {
                        var edge = Math.min(Math.min(lx, 240 - lx), Math.min(ly, 135 - ly));
                        if (edge < 8) a = 0.55;
                    }
                    else
                    {
                        var d = Math.sqrt(dx * dx + dy * dy) / GLOW_PAD;
                        if (d < 1) a = (1 - d) * (1 - d) * 0.6;
                    }
                    if (a > 0) b.setPixel32(x, y, (Std.int(a * 255) << 24) | 0xFFFFFF);
                }
            return b;
        });
    }

    /** Fondo de respaldo sin imagen: gradiente vertical gris (la tarjeta lo tiñe con el color de la canción). */
    public static function placeholder():FlxGraphic
    {
        return shared("chimera_fpcard_grad", function()
        {
            var w = 218, h = 113;
            var b = new BitmapData(w, h, false, 0xFF101018);
            for (y in 0...h)
                b.fillRect(new Rectangle(0, y, w, 1), FlxColor.interpolate(0xFF8C8CA0, 0xFF1C1C26, y / (h - 1)));
            return b;
        });
    }

    /** Disco de borde suave para las partículas redondas. */
    public static function dotGraphic():FlxGraphic
    {
        return shared("chimera_fpcard_dot", function()
        {
            var s = 32;
            var b = new BitmapData(s, s, true, 0);
            var r = s / 2;
            for (y in 0...s)
                for (x in 0...s)
                {
                    var dx = (x + 0.5 - r) / r, dy = (y + 0.5 - r) / r;
                    var a = Math.min(1, (1 - Math.sqrt(dx * dx + dy * dy)) * 4);
                    if (a > 0) b.setPixel32(x, y, (Std.int(a * 255) << 24) | 0xFFFFFF);
                }
            return b;
        });
    }

    // ── Caché en memoria / disco ─────────────────────────────

    static function touch(file:String):Void
    {
        lru.remove(file);
        lru.push(file);
    }

    static function put(file:String, b:BitmapData):FlxGraphic
    {
        var key = "chimera_fpcard_" + file;
        var old = FlxG.bitmap.get(key);
        if (old != null) FlxG.bitmap.remove(old);
        var g = FlxGraphic.fromBitmapData(b, false, key);
        g.persist = true;
        g.destroyOnNoUse = false;
        graphics.set(file, g);
        touch(file);
        // Se descarta la más vieja que ninguna tarjeta esté usando.
        var i = 0;
        while (lru.length > MAX_GRAPHICS && i < lru.length)
        {
            var f = lru[i];
            var og = graphics.get(f);
            if (og == null || og.useCount <= 0)
            {
                lru.splice(i, 1);
                graphics.remove(f);
                if (og != null) FlxG.bitmap.remove(og);
            }
            else i++;
        }
        return g;
    }

    static function cached(file:String):Bool
    {
        var g = graphics.get(file);
        if (g != null && !g.isDestroyed) return true;
        #if sys
        return FileSystem.exists(CACHE_DIR + file);
        #else
        return false;
        #end
    }

    static function loadIndex():Dynamic
    {
        if (index != null) return index;
        index = {v: INDEX_VERSION, songs: {}};
        #if sys
        try
        {
            if (FileSystem.exists(INDEX_FILE))
            {
                var raw:Dynamic = haxe.Json.parse(File.getContent(INDEX_FILE));
                if (raw != null && raw.v == INDEX_VERSION && raw.songs != null) index = raw;
            }
        }
        catch (ex:Dynamic) { trace('[FreeplayCardArt] índice ilegible, se regenera: $ex'); }
        #end
        return index;
    }

    static function saveIndex():Void
    {
        #if sys
        if (!diskOk) return;
        try
        {
            ensureDir();
            File.saveContent(INDEX_FILE, haxe.Json.stringify(loadIndex()));
        }
        catch (ex:Dynamic) { diskOk = false; trace('[FreeplayCardArt] no se pudo guardar el índice: $ex'); }
        #end
    }

    static function ensureDir():Void
    {
        #if sys
        if (!FileSystem.exists(CACHE_DIR)) FileSystem.createDirectory(CACHE_DIR);
        #end
    }

    static function savePng(b:BitmapData, file:String):Void
    {
        #if sys
        if (!diskOk) return;
        try
        {
            ensureDir();
            var bytes = b.encode(b.rect, new openfl.display.PNGEncoderOptions());
            if (bytes != null) File.saveBytes(CACHE_DIR + file, bytes);
        }
        catch (ex:Dynamic) { diskOk = false; trace('[FreeplayCardArt] caché en disco desactivada: $ex'); }
        #end
    }

    static inline function hash(s:String):String
        return haxe.crypto.Md5.encode(s).substr(0, 16);

    // ── Generación ───────────────────────────────────────────

    static function runJob(job:ArtJob):Void
    {
        busy = true;
        var myGen = gen;
        var bgPath:String = null;
        var sil:SilSource = null;
        try
        {
            var stage:String = null, rival:String = null;
            var fmt = Song.formatToSongPath(job.song);
            var tries:Array<String> = (job.diffs.length == 0 || job.diffs.contains("normal")) ? [""] : [];
            for (d in job.diffs) if (d != "normal" && tries.length < 2) tries.push("-" + d);
            for (suf in tries)
            {
                var sw = Song.loadFromJson(fmt + suf, fmt, job.mod);
                if (sw != null) { stage = sw.stage; rival = sw.player2; break; }
            }
            if (stage == null || stage.length == 0) stage = "stage";
            bgPath = findStageImage(stage, job.mod);
            if (rival != null && rival.length > 0) sil = findSilhouette(rival, job.mod);
        }
        catch (ex:Dynamic) { trace('[FreeplayCardArt] ${job.song}: $ex'); }

        var bgFile = "", silFile = "";
        function finish():Void
        {
            if (gen != myGen) return;
            var e = entries.get(job.key);
            if (e != null) { e.bg = bgFile; e.sil = silFile; e.state = 2; e.rev++; }
            try
            {
                Reflect.setField(loadIndex().songs, job.key, {bg: bgFile, sil: silFile});
                indexDirty = true;
            }
            catch (ex:Dynamic) {}
            busy = false;
        }
        function doSil():Void
        {
            if (gen != myGen) return;
            if (sil == null) { finish(); return; }
            var rect = findFrameRect(sil.xml, sil.prefix);
            if (rect == null) { finish(); return; }
            silFile = "sil_" + hash(sil.png + "|" + rect.x + "," + rect.y + "," + rect.width + "," + rect.height) + ".png";
            if (cached(silFile)) { finish(); return; }
            loadAsync(sil.png, function(src:BitmapData)
            {
                if (gen != myGen) { src.dispose(); return; }
                try { var baked = bakeSil(src, rect); savePng(baked, silFile); put(silFile, baked); }
                catch (ex:Dynamic) { silFile = ""; trace('[FreeplayCardArt] silueta de ${job.song}: $ex'); }
                finish();
            }, function() { silFile = ""; finish(); });
        }
        if (bgPath == null) { doSil(); return; }
        bgFile = "bg_" + hash(bgPath) + ".png";
        if (cached(bgFile)) { doSil(); return; }
        loadAsync(bgPath, function(src:BitmapData)
        {
            if (gen != myGen) { src.dispose(); return; }
            try { var baked = bakeBg(src); savePng(baked, bgFile); put(bgFile, baked); }
            catch (ex:Dynamic) { bgFile = ""; trace('[FreeplayCardArt] fondo de ${job.song}: $ex'); }
            doSil();
        }, function() { bgFile = ""; doSil(); });
    }

    static function loadAsync(path:String, onOk:BitmapData->Void, onErr:Void->Void):Void
    {
        try
        {
            // Decodifica en un hilo de fondo: un atlas de 4096 px tarda lo suyo y no debe trabar el menú.
            var f = new lime.app.Future<BitmapData>(function() return path.toLowerCase().endsWith(".astc") ? chimera.backend.AstcDecoder.loadBitmap(path) : BitmapData.fromFile(path), true);
            f.onComplete(function(b:BitmapData) { if (b == null || b.width < 2) onErr(); else onOk(b); });
            f.onError(function(_) onErr());
        }
        catch (ex:Dynamic) { onErr(); }
    }

    /** Recorte que cubre toda la miniatura + oscurecido parejo (la "viñeta" de la tarjeta, ya horneada). */
    static function bakeBg(src:BitmapData):BitmapData
    {
        var dst = new BitmapData(THUMB_W, THUMB_H, false, 0xFF000000);
        var sc = Math.max(THUMB_W / src.width, THUMB_H / src.height);
        var m = new Matrix();
        m.scale(sc, sc);
        m.translate((THUMB_W - src.width * sc) / 2, (THUMB_H - src.height * sc) / 2);
        dst.draw(src, m, null, null, null, true);
        dst.colorTransform(dst.rect, new ColorTransform(0.67, 0.67, 0.67, 1));
        src.dispose();
        return dst;
    }

    static function bakeSil(src:BitmapData, rect:Rectangle):BitmapData
    {
        var rx = Std.int(Math.max(0, rect.x)), ry = Std.int(Math.max(0, rect.y));
        var rw = Std.int(Math.min(rect.width, src.width - rx)), rh = Std.int(Math.min(rect.height, src.height - ry));
        if (rw < 2 || rh < 2) { src.dispose(); throw "frame fuera del atlas"; }
        var region = new BitmapData(rw, rh, true, 0);
        region.copyPixels(src, new Rectangle(rx, ry, rw, rh), new Point(0, 0));
        src.dispose();
        var sc = Math.min(SIL_H / rh, THUMB_W / rw);
        var dst = new BitmapData(Std.int(Math.max(1, Math.ceil(rw * sc))), Std.int(Math.max(1, Math.ceil(rh * sc))), true, 0);
        var m = new Matrix();
        m.scale(sc, sc);
        dst.draw(region, m, null, null, null, true);
        region.dispose();
        return dst;
    }

    // ── Búsqueda de fuentes ──────────────────────────────────

    static function fileExists(p:String):Bool
    {
        #if sys
        return p != null && FileSystem.exists(p) && !FileSystem.isDirectory(p);
        #else
        return false;
        #end
    }

    static function readText(p:String):String
    {
        #if sys
        return File.getContent(p);
        #else
        return null;
        #end
    }

    static function isRaster(p:String):Bool
    {
        if (p == null) return false;
        var l = p.toLowerCase();
        return l.endsWith(".png") || l.endsWith(".jpg") || l.endsWith(".jpeg") || l.endsWith(".astc");
    }

    static function imageFile(key:String, library:String, mod:String):String
    {
        var p:String = null;
        try { p = Paths.getImagePath(key, library, mod); } catch (ex:Dynamic) {}
        return (isRaster(p) && fileExists(p)) ? p : null;
    }

    /** Imagen de fondo del stage: de las primeras declaradas (JSON, Lua o XML) se queda con el archivo más pesado. */
    static function findStageImage(stage:String, mod:String):String
    {
        var keys:Array<String> = [];
        var dir:String = "";
        for (p in [Paths.modFolderPath('stages/$stage.json', mod), 'assets/stages/$stage.json',
                   Paths.modFolderPath('data/stages/$stage.json', mod), 'assets/data/stages/$stage.json'])
        {
            if (!fileExists(p)) continue;
            try
            {
                var raw:Dynamic = CoolUtil.parseJsonLenient(readText(p), p);
                if (raw == null) continue;
                if (raw.directory != null) dir = Std.string(raw.directory);
                var bgs:Array<Dynamic> = raw.backgrounds;
                if (bgs != null) for (b in bgs) if (b != null && b.path != null && keys.length < 8) keys.push(Std.string(b.path));
                var objs:Array<Dynamic> = raw.objects; // Psych 1.0
                if (objs != null) for (o in objs) if (o != null && o.image != null && keys.length < 8) keys.push(Std.string(o.image));
                var props:Array<Dynamic> = raw.props; // V-Slice
                if (props != null) for (pr in props)
                    if (pr != null && pr.assetPath != null && keys.length < 8)
                    {
                        var a = Std.string(pr.assetPath);
                        if (a.length > 0 && a.charAt(0) != "#") keys.push(a.indexOf(":") != -1 ? a.substr(a.indexOf(":") + 1) : a);
                    }
            }
            catch (ex:Dynamic) {}
            if (keys.length > 0) break;
        }
        if (keys.length == 0)
            for (p in [Paths.modFolderPath('stages/$stage.lua', mod), 'assets/stages/$stage.lua',
                       Paths.modFolderPath('scripts/$stage.lua', mod), Paths.modFolderPath('data/stages/$stage.lua', mod)])
            {
                if (!fileExists(p)) continue;
                var src = readText(p);
                if (src == null) continue;
                // Variables locales de texto (local stage = 'stages/week2/NEWYORK/') para resolver "stage..'BG'".
                var vars = new Map<String, String>();
                var rv = ~/local\s+([A-Za-z_][A-Za-z0-9_]*)\s*=\s*['"]([^'"]*)['"]/;
                var tmp = src;
                while (rv.match(tmp)) { vars.set(rv.matched(1), rv.matched(2)); tmp = rv.matchedRight(); }
                var r = ~/makeLuaSprite\s*\(\s*['"][^'"]*['"]\s*,\s*(?:([A-Za-z_][A-Za-z0-9_]*)\s*\.\.\s*)?['"]([^'"]+)['"]/;
                tmp = src;
                while (keys.length < 8 && r.match(tmp))
                {
                    var pre = r.matched(1) != null ? vars.get(r.matched(1)) : "";
                    if (pre != null) keys.push(pre + r.matched(2));
                    tmp = r.matchedRight();
                }
                if (keys.length > 0) break;
            }
        if (keys.length == 0)
            for (p in [Paths.modFolderPath('data/stages/$stage.xml', mod), Paths.modFolderPath('stages/$stage.xml', mod),
                       'assets/data/stages/$stage.xml'])
            {
                if (!fileExists(p)) continue;
                var src = readText(p);
                var rf = ~/<stage[^>]*\sfolder="([^"]*)"/;
                var folder = (src != null && rf.match(src)) ? rf.matched(1) : "";
                var r = ~/<sprite[^>]*\ssprite="([^"]+)"/;
                while (src != null && keys.length < 8 && r.match(src)) { keys.push(folder + r.matched(1)); src = r.matchedRight(); }
                if (keys.length > 0) break;
            }

        if (keys.length == 0)
        {
            // V-Slice: el stage se arma en scripts/stages/<id>.hxc con Paths.image('carpeta/archivo').
            var hp = Paths.modFolderPath('scripts/stages/$stage.hxc', mod);
            if (fileExists(hp))
            {
                var hs = readText(hp);
                var rh = ~/Paths\.image\s*\(\s*['"]([^'"]+)['"]/;
                while (hs != null && keys.length < 8 && rh.match(hs)) { keys.push(rh.matched(1)); hs = rh.matchedRight(); }
            }
        }

        var best:String = null;
        var bestSize:Float = -1;
        if (dir.length > 0 && !dir.endsWith("/")) dir += "/";
        for (k in keys)
        {
            var f = dir.length > 0 ? imageFile(dir + k, null, mod) : null;
            if (f == null && dir.length > 0) f = imageFile(k, dir.substr(0, dir.length - 1), mod);
            if (f == null) f = imageFile(k, null, mod);
            if (f == null) continue;
            var size:Float = 0;
            #if sys
            try { size = FileSystem.stat(f).size; } catch (ex:Dynamic) {}
            #end
            if (size > bestSize) { bestSize = size; best = f; }
        }
        return best;
    }

    /** Atlas Sparrow del rival + prefijo de su idle (JSON de Psych o V-Slice, XML de Codename). */
    static function findSilhouette(rival:String, mod:String):SilSource
    {
        var img:String = null, prefix:String = null;
        for (p in [Paths.modFolderPath('characters/$rival.json', mod), 'assets/characters/$rival.json',
                   Paths.modFolderPath('data/characters/$rival.json', mod), 'assets/data/characters/$rival.json'])
        {
            if (!fileExists(p)) continue;
            try
            {
                var raw:Dynamic = CoolUtil.parseJsonLenient(readText(p), p);
                if (raw == null) continue;
                var i:Dynamic = raw.image != null ? raw.image : raw.assetPath;
                if (i == null) continue;
                img = Std.string(i).split(",")[0].trim();
                if (img.indexOf(":") != -1) img = img.substr(img.indexOf(":") + 1);
                var anims:Array<Dynamic> = raw.animations;
                var first:String = null, idle:String = null, dance:String = null;
                if (anims != null) for (a in anims)
                {
                    if (a == null) continue;
                    // Psych: anim = nombre, name = prefijo. V-Slice: name = nombre, prefix = prefijo.
                    var nm:String = a.anim != null ? Std.string(a.anim) : (a.name != null ? Std.string(a.name) : "");
                    var pre:String = a.anim != null ? (a.name != null ? Std.string(a.name) : null) : (a.prefix != null ? Std.string(a.prefix) : null);
                    if (pre == null || pre.length == 0) continue;
                    if (first == null) first = pre;
                    if (nm == "idle") idle = pre;
                    else if (dance == null && (nm.startsWith("idle") || nm.startsWith("dance"))) dance = pre;
                }
                prefix = idle != null ? idle : (dance != null ? dance : first);
            }
            catch (ex:Dynamic) {}
            if (img != null) break;
        }
        if (img == null)
            for (p in [Paths.modFolderPath('data/characters/$rival.xml', mod), Paths.modFolderPath('characters/$rival.xml', mod),
                       'assets/data/characters/$rival.xml'])
            {
                if (!fileExists(p)) continue;
                var src = readText(p);
                if (src == null) continue;
                var rs = ~/<character[^>]*\ssprite="([^"]+)"/;
                img = rs.match(src) ? rs.matched(1) : rival;
                var ra = ~/<anim[^>]*\sname="idle"[^>]*\sanim="([^"]+)"/;
                var rb = ~/<anim[^>]*\sanim="([^"]+)"[^>]*\sname="idle"/;
                if (ra.match(src)) prefix = ra.matched(1); else if (rb.match(src)) prefix = rb.matched(1);
                break;
            }
        if (img == null || img.length == 0) return null;

        var png = imageFile(img.startsWith("characters/") ? img : 'characters/$img', null, mod);
        if (png == null) png = imageFile(img, null, mod);
        if (png == null) return null;
        var lp = png.toLowerCase();
        if (!lp.endsWith(".png") && !lp.endsWith(".astc")) return null;
        var xml = png.substr(0, png.lastIndexOf(".")) + ".xml";
        if (!fileExists(xml)) return null;
        return {png: png, xml: xml, prefix: prefix};
    }

    /** Rectángulo del primer frame (no rotado) cuyo nombre empieza con el prefijo; si no hay, prueba nombres comunes. */
    static function findFrameRect(xmlPath:String, prefix:String):Rectangle
    {
        var content:String = null;
        try { content = readText(xmlPath); } catch (ex:Dynamic) {}
        if (content == null) return null;
        var prefs:Array<String> = (prefix != null && prefix.length > 0) ? [prefix] : [];
        for (p in ["idle", "Idle", "IDLE", "danceLeft", "dance"]) prefs.push(p);
        for (p in prefs)
        {
            var r = scanFrame(content, 'name="' + p);
            if (r != null) return r;
        }
        return scanFrame(content, 'name="');
    }

    static function scanFrame(content:String, needle:String):Rectangle
    {
        var pos = 0;
        for (n in 0...24)
        {
            var i = content.indexOf(needle, pos);
            if (i < 0) return null;
            var st = content.lastIndexOf("<", i), en = content.indexOf(">", i);
            if (st < 0 || en < 0) return null;
            pos = en;
            var el = content.substring(st, en);
            if (!el.startsWith("<SubTexture") || attr(el, "rotated") == "true") continue;
            var x = Std.parseFloat(attr(el, "x")), y = Std.parseFloat(attr(el, "y"));
            var w = Std.parseFloat(attr(el, "width")), h = Std.parseFloat(attr(el, "height"));
            if (Math.isNaN(x) || Math.isNaN(y) || Math.isNaN(w) || Math.isNaN(h) || w < 2 || h < 2) continue;
            return new Rectangle(x, y, w, h);
        }
        return null;
    }

    static function attr(el:String, name:String):String
    {
        var k = ' $name="';
        var i = el.indexOf(k);
        if (i < 0) return "";
        i += k.length;
        var j = el.indexOf('"', i);
        return j < 0 ? "" : el.substring(i, j);
    }
}
