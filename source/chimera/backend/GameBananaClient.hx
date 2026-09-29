package chimera.backend;

#if sys
import sys.thread.Thread;
import sys.FileSystem;
import sys.io.File;
#end
using StringTools;

/**
 * Cliente de la API pública de GameBanana (apiv11, gameid 8694 = FNF).
 * haxe.Http es BLOQUEANTE en cpp: todo corre en hilos y los resultados vuelven
 * al hilo principal por una cola (pendingCalls), vaciada en checkPending()
 * desde update() del State. Nunca se toca Flixel/OpenFL desde un hilo.
 *
 * Ronda 53: detalles (descripción, archivos), imágenes (bytes) y
 * descarga+instalación de .zip con validación de seguridad.
 */
class GameBananaClient
{
    public static inline var FNF_GAME_ID:Int = 8694;
    public static inline var USER_AGENT:String = "ChimeraEngine/1.0";
    public static inline var TEMP_FOLDER:String = "chimera_downloads/";

    /** Bytes descargados de la descarga activa (lectura desde el hilo principal, solo informativo). */
    public static var downloadProgress:Int = 0;

    static final DANGEROUS_EXTS = [".exe", ".dll", ".bat", ".cmd", ".sh", ".msi", ".scr", ".com", ".pif",
        ".vbs", ".vbe", ".js", ".jse", ".wsf", ".wsh", ".ps1", ".jar", ".lnk", ".reg"];
    static final ROOT_DIR_MARKERS = ["data", "songs", "images", "music", "sounds", "characters", "stages",
        "weeks", "scripts", "shaders", "fonts", "videos", "custom_events", "custom_notetypes", "shared"];
    static final ROOT_FILE_MARKERS = ["pack.json", "pack.png", "_polymod_meta.json"];

    #if sys
    static var pendingCalls:Array<Void->Void> = [];
    static var mutex:sys.thread.Mutex = new sys.thread.Mutex();

    static function post(fn:Void->Void):Void
    {
        mutex.acquire();
        pendingCalls.push(fn);
        mutex.release();
    }
    #end

    public static function checkPending():Void
    {
        #if sys
        mutex.acquire();
        var toProcess = pendingCalls;
        pendingCalls = [];
        mutex.release();
        for (fn in toProcess)
        {
            try { fn(); }
            catch (e:Dynamic) { trace('[GameBananaClient] Error en callback: $e'); }
        }
        #end
    }

    // ------------------------------------------------------------------
    //  Catálogo
    // ------------------------------------------------------------------
    public static function fetchRecentMods(page:Int, callback:GameBananaResult->Void):Void
    {
        #if sys
        Thread.create(function() {
            var result:GameBananaResult = {success: false, mods: [], errorMessage: null};
            try
            {
                var url = 'https://gamebanana.com/apiv11/Game/$FNF_GAME_ID/Subfeed?_nPage=$page&_nPerpage=20&_csvModelInclusions=Mod';
                var raw = httpGetBytes(url).toString();
                result.mods = parseModsFromJson(raw);
                result.success = true;
            }
            catch (e:Dynamic) { result.errorMessage = Std.string(e); }
            post(function() callback(result));
        });
        #else
        callback({success: false, mods: [], errorMessage: "Plataforma sin acceso a internet."});
        #end
    }

    /** Detalles de un mod: descripción, archivos descargables, imágenes. */
    public static function fetchModDetails(modId:Int, callback:GameBananaModDetails->Void):Void
    {
        #if sys
        Thread.create(function() {
            var d:GameBananaModDetails = {success: false, id: modId, name: 'Mod #$modId', description: "", author: "", category: "",
                likes: 0, views: 0, downloads: 0, imageUrl: null, profileUrl: 'https://gamebanana.com/mods/$modId', files: [], errorMessage: null};
            try
            {
                var raw = httpGetBytes('https://gamebanana.com/apiv11/Mod/$modId/ProfilePage').toString();
                var data:Dynamic = haxe.Json.parse(raw);
                if (Reflect.hasField(data, "_sErrorCode") || Reflect.hasField(data, "_sErrorMessage"))
                    throw Std.string(Reflect.field(data, "_sErrorMessage"));
                d.name = str(Reflect.field(data, "_sName"), d.name);
                d.description = htmlToText(str(Reflect.field(data, "_sText"), ""));
                if (d.description.length == 0) d.description = str(Reflect.field(data, "_sDescription"), "");
                d.author = subName(Reflect.field(data, "_aSubmitter"));
                d.category = subName(Reflect.field(data, "_aCategory"));
                if (d.category.length == 0) d.category = subName(Reflect.field(data, "_aRootCategory"));
                d.likes = int(Reflect.field(data, "_nLikeCount"));
                d.views = int(Reflect.field(data, "_nViewCount"));
                d.downloads = int(Reflect.field(data, "_nDownloadCount"));
                d.profileUrl = str(Reflect.field(data, "_sProfileUrl"), d.profileUrl);
                d.imageUrl = extractImage(Reflect.field(data, "_aPreviewMedia"), "_sFile530");
                var files:Array<Dynamic> = Reflect.field(data, "_aFiles");
                if (files != null) for (f in files)
                {
                    if (f == null) continue;
                    var fid = int(Reflect.field(f, "_idRow"));
                    d.files.push({
                        id: fid,
                        name: str(Reflect.field(f, "_sFile"), 'file_$fid'),
                        size: int(Reflect.field(f, "_nFilesize")),
                        description: str(Reflect.field(f, "_sDescription"), ""),
                        url: str(Reflect.field(f, "_sDownloadUrl"), 'https://gamebanana.com/dl/$fid')
                    });
                }
                d.success = true;
            }
            catch (e:Dynamic) { d.errorMessage = Std.string(e); }
            post(function() callback(d));
        });
        #else
        callback(null);
        #end
    }

    /** Descarga bytes (imágenes). callback(null) si falla. */
    public static function fetchBytes(url:String, callback:haxe.io.Bytes->Void):Void
    {
        #if sys
        Thread.create(function() {
            var b:haxe.io.Bytes = null;
            try { b = httpGetBytes(url); } catch (e:Dynamic) { b = null; }
            post(function() callback(b));
        });
        #else
        callback(null);
        #end
    }

    // ------------------------------------------------------------------
    //  Descarga + instalación
    // ------------------------------------------------------------------
    public static function downloadAndInstall(modId:Int, modName:String, file:GameBananaFile, callback:GameBananaInstallResult->Void):Void
    {
        #if sys
        downloadProgress = 0;
        Thread.create(function() {
            var res:GameBananaInstallResult = {success: false, message: "", folder: null};
            var tmp = TEMP_FOLDER + 'gb_${modId}_${file.id}.zip';
            try
            {
                if (!file.name.toLowerCase().endsWith(".zip"))
                    throw 'Formato no soportado para instalación automática (${file.name}). Solo .zip.';
                if (!FileSystem.exists(TEMP_FOLDER)) FileSystem.createDirectory(TEMP_FOLDER);
                var out = File.write(tmp, true);
                try { httpGetToOutput(file.url, out, true); }
                catch (e:Dynamic) { out.close(); throw e; }
                out.close();
                res = installZip(tmp, modName, modId);
            }
            catch (e:Dynamic) { res.success = false; res.message = Std.string(e); }
            try { if (FileSystem.exists(tmp)) FileSystem.deleteFile(tmp); } catch (e:Dynamic) {}
            post(function() callback(res));
        });
        #else
        callback({success: false, message: "Plataforma sin acceso a disco/internet.", folder: null});
        #end
    }

    #if sys
    static function installZip(zipPath:String, modName:String, modId:Int):GameBananaInstallResult
    {
        var input = File.read(zipPath, true);
        var entries:List<haxe.zip.Entry> = null;
        try { entries = new haxe.zip.Reader(input).read(); }
        catch (e:Dynamic) { input.close(); return {success: false, message: 'Zip inválido o no soportado: $e', folder: null}; }
        input.close();

        // 1) normalizar + seguridad
        var files:Array<{path:String, entry:haxe.zip.Entry}> = [];
        var dangerous:Array<String> = [];
        for (e in entries)
        {
            var p = e.fileName.replace("\\", "/");
            if (p.endsWith("/") || p.length == 0) continue;
            if (p.startsWith("/") || p.indexOf(":") != -1 || p.split("/").indexOf("..") != -1)
                return {success: false, message: 'Ruta insegura dentro del zip: $p', folder: null};
            var low = p.toLowerCase();
            for (ext in DANGEROUS_EXTS) if (low.endsWith(ext)) { dangerous.push(p); break; }
            files.push({path: p, entry: e});
        }
        if (dangerous.length > 0)
            return {success: false, message: 'Rechazado: contiene ejecutables (${dangerous.length}, ej. ${dangerous[0]}). Probablemente es un build completo del juego, no un mod.', folder: null};

        // 2) raíz del mod: prefijo más corto que contiene un marcador
        var root:String = null;
        var rootDepth = 999;
        for (f in files)
        {
            var seg = f.path.split("/");
            for (i in 0...seg.length)
            {
                var s = seg[i].toLowerCase();
                var isDir = i < seg.length - 1 && ROOT_DIR_MARKERS.indexOf(s) != -1;
                var isFile = i == seg.length - 1 && ROOT_FILE_MARKERS.indexOf(s) != -1;
                if (isDir || isFile)
                {
                    if (i < rootDepth) { rootDepth = i; root = seg.slice(0, i).join("/"); }
                    break;
                }
            }
        }
        if (root == null)
            return {success: false, message: "Estructura no reconocida: no hay data/, songs/, images/, pack.json ni _polymod_meta.json.", folder: null};

        // 3) carpeta destino
        var base = sanitizeFolderName(modName);
        if (base.length == 0) base = 'gb_$modId';
        var folderName = base;
        var n = 2;
        while (FileSystem.exists(Mods.getModsFolder() + folderName)) { folderName = '$base ($n)'; n++; }
        var dest = Mods.getModsFolder() + folderName + "/";

        // 4) extraer
        var prefix = root.length > 0 ? root + "/" : "";
        var count = 0;
        var hasMeta = false;
        for (f in files)
        {
            if (prefix.length > 0 && !f.path.startsWith(prefix)) continue;
            var rel = f.path.substr(prefix.length);
            if (rel.length == 0) continue;
            var lowRel = rel.toLowerCase();
            if (lowRel == "pack.json" || lowRel == "_polymod_meta.json") hasMeta = true;
            var full = dest + rel;
            var dir = haxe.io.Path.directory(full);
            if (dir.length > 0 && !FileSystem.exists(dir)) FileSystem.createDirectory(dir);
            File.saveBytes(full, haxe.zip.Reader.unzip(f.entry));
            count++;
        }
        if (!hasMeta)
        {
            File.saveContent(dest + "pack.json", haxe.Json.stringify({
                name: modName, description: 'Instalado desde GameBanana (#$modId)', restart: false, runsGlobally: false
            }, "\t"));
        }
        return {success: true, message: 'Instalado: $count archivos en mods/$folderName', folder: folderName};
    }

    static function sanitizeFolderName(name:String):String
    {
        var out = new StringBuf();
        for (i in 0...name.length)
        {
            var c = name.charAt(i);
            if (~/[A-Za-z0-9 _\-\.\(\)\[\]]/.match(c)) out.add(c);
        }
        var s = out.toString().trim();
        while (s.endsWith(".")) s = s.substr(0, s.length - 1);
        return s.length > 60 ? s.substr(0, 60).trim() : s;
    }

    // ------------------------------------------------------------------
    //  HTTP (sys): sigue redirecciones (gamebanana.com/dl/<id> -> files.gamebanana.com)
    // ------------------------------------------------------------------
    static function httpGetBytes(url:String):haxe.io.Bytes
    {
        var out = new haxe.io.BytesOutput();
        httpGetToOutput(url, out, false);
        return out.getBytes();
    }

    static function httpGetToOutput(url:String, target:haxe.io.Output, trackProgress:Bool):Void
    {
        var current = url;
        for (hop in 0...6)
        {
            var http = new haxe.Http(current);
            http.cnxTimeout = 20;
            http.setHeader("User-Agent", USER_AGENT);
            var gate = new GateOutput(target, trackProgress);
            var status = 0;
            var err:String = null;
            http.onStatus = function(s:Int) { status = s; gate.open = (s >= 200 && s < 300); };
            http.onError = function(m:String) err = m;
            http.customRequest(false, gate);
            if (status >= 300 && status < 400)
            {
                var loc:String = null;
                if (http.responseHeaders != null)
                    for (k in http.responseHeaders.keys()) if (k.toLowerCase() == "location") loc = http.responseHeaders.get(k);
                if (loc == null) throw 'Redirección $status sin Location';
                if (loc.startsWith("/"))
                {
                    var schemeEnd = current.indexOf("://") + 3;
                    var hostEnd = current.indexOf("/", schemeEnd);
                    loc = (hostEnd == -1 ? current : current.substr(0, hostEnd)) + loc;
                }
                current = loc;
                continue;
            }
            if (err != null) throw 'Error de red: $err';
            if (status != 0 && (status < 200 || status >= 300)) throw 'HTTP $status';
            return;
        }
        throw "Demasiadas redirecciones";
    }

    // ------------------------------------------------------------------
    //  Parseo
    // ------------------------------------------------------------------
    static function parseModsFromJson(raw:String):Array<GameBananaModEntry>
    {
        var entries:Array<GameBananaModEntry> = [];
        try
        {
            var data:Dynamic = haxe.Json.parse(raw);
            var itemsArray:Array<Dynamic> = null;
            if (Std.isOfType(data, Array)) itemsArray = cast data;
            else if (Reflect.hasField(data, "_aRecords")) itemsArray = Reflect.field(data, "_aRecords");
            else if (Reflect.hasField(data, "list")) itemsArray = Reflect.field(data, "list");
            else if (Reflect.hasField(data, "records")) itemsArray = Reflect.field(data, "records");
            if (itemsArray == null)
            {
                trace('[GameBananaClient] Formato no reconocido (primeros 300): ${raw.substr(0, 300)}');
                return entries;
            }
            for (item in itemsArray)
            {
                if (item == null || !Reflect.isObject(item)) continue;
                var modId = int(firstField(item, ["_idRow", "idrow", "id"]));
                var model = str(Reflect.field(item, "_sModelName"), "Mod");
                if (model != "Mod") continue;
                entries.push({
                    id: modId,
                    name: str(firstField(item, ["_sName", "sname", "name"]), 'Mod #$modId'),
                    profileUrl: str(firstField(item, ["_sProfileUrl", "sprofileurl", "profileUrl"]), 'https://gamebanana.com/mods/$modId'),
                    thumbnailUrl: extractImage(firstField(item, ["_aPreviewMedia", "apreviewmedia"]), "_sFile220"),
                    author: subName(Reflect.field(item, "_aSubmitter")),
                    category: subName(Reflect.field(item, "_aRootCategory")),
                    likes: int(Reflect.field(item, "_nLikeCount")),
                    views: int(Reflect.field(item, "_nViewCount"))
                });
            }
        }
        catch (e:Dynamic) { trace('[GameBananaClient] Error parseando JSON: $e'); }
        return entries;
    }
    #end

    static function firstField(obj:Dynamic, candidates:Array<String>):Dynamic
    {
        for (f in candidates) if (Reflect.hasField(obj, f)) return Reflect.field(obj, f);
        return null;
    }

    static function str(v:Dynamic, def:String):String return v == null ? def : Std.string(v);

    static function int(v:Dynamic):Int
    {
        if (v == null) return 0;
        var f = Std.parseFloat(Std.string(v));
        return Math.isNaN(f) ? 0 : Std.int(f);
    }

    static function subName(o:Dynamic):String
    {
        if (o == null || !Reflect.isObject(o)) return "";
        return str(Reflect.field(o, "_sName"), "");
    }

    /** Imagen de _aPreviewMedia; prefiere la variante reducida pedida (_sFile220/_sFile530). */
    static function extractImage(previewMedia:Dynamic, sizeField:String):String
    {
        try
        {
            if (previewMedia == null) return null;
            var images:Array<Dynamic> = Reflect.field(previewMedia, "_aImages");
            if (images == null || images.length == 0) return null;
            var base = Reflect.field(images[0], "_sBaseUrl");
            var file = Reflect.field(images[0], sizeField);
            if (file == null) file = Reflect.field(images[0], "_sFile");
            if (base != null && file != null) return '$base/$file';
        }
        catch (e:Dynamic) {}
        return null;
    }

    public static function htmlToText(html:String):String
    {
        if (html == null) return "";
        var s = ~/<br\s*\/?>/gi.replace(html, "\n");
        s = ~/<\/(p|div|li|h[1-6])>/gi.replace(s, "\n");
        s = ~/<li[^>]*>/gi.replace(s, "- ");
        s = ~/<[^>]*>/g.replace(s, "");
        s = s.replace("&nbsp;", " ").replace("&quot;", "\"").replace("&#39;", "'").replace("&apos;", "'")
             .replace("&lt;", "<").replace("&gt;", ">").replace("&amp;", "&");
        s = ~/\n{3,}/g.replace(s, "\n\n");
        return s.trim();
    }

    public static function formatSize(bytes:Float):String
    {
        if (bytes >= 1024 * 1024) return '${Math.round(bytes / 1024 / 1024 * 10) / 10} MB';
        if (bytes >= 1024) return '${Math.round(bytes / 1024)} KB';
        return '${Std.int(bytes)} B';
    }
}

#if sys
/** Output que solo escribe al destino cuando la respuesta es 2xx (descarta cuerpos de redirección). */
private class GateOutput extends haxe.io.Output
{
    public var open:Bool = false;
    var target:haxe.io.Output;
    var track:Bool;

    public function new(target:haxe.io.Output, track:Bool)
    {
        this.target = target;
        this.track = track;
    }

    override public function writeByte(c:Int):Void
    {
        if (!open) return;
        target.writeByte(c);
        if (track) GameBananaClient.downloadProgress++;
    }

    override public function writeBytes(b:haxe.io.Bytes, pos:Int, len:Int):Int
    {
        if (!open) return len;
        target.writeFullBytes(b, pos, len);
        if (track) GameBananaClient.downloadProgress += len;
        return len;
    }
}
#end

typedef GameBananaModEntry = {
    var id:Int;
    var name:String;
    var profileUrl:String;
    var ?thumbnailUrl:String;
    var ?author:String;
    var ?category:String;
    var ?likes:Int;
    var ?views:Int;
}

typedef GameBananaResult = {
    var success:Bool;
    var mods:Array<GameBananaModEntry>;
    var errorMessage:String;
}

typedef GameBananaFile = {
    var id:Int;
    var name:String;
    var size:Int;
    var description:String;
    var url:String;
}

typedef GameBananaModDetails = {
    var success:Bool;
    var id:Int;
    var name:String;
    var description:String;
    var author:String;
    var category:String;
    var likes:Int;
    var views:Int;
    var downloads:Int;
    var imageUrl:String;
    var profileUrl:String;
    var files:Array<GameBananaFile>;
    var errorMessage:String;
}

typedef GameBananaInstallResult = {
    var success:Bool;
    var message:String;
    var folder:String;
}
