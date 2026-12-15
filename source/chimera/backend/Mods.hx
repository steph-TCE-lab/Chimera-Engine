package chimera.backend;

import haxe.Json;
import sys.FileSystem;
import sys.io.File;
import flixel.util.FlxSave;
using StringTools;

typedef ModData =
{
    var ?title:String;
    var ?description:String;
    var ?author:String;
    var ?version:String;
    var ?color:Null<Int>;
    var ?iconPath:String;
    var ?psychEngineVersion:String;
    var ?chimeraEngineVersion:String;
    var ?restart:Bool;
    var ?dependencies:Array<String>;
    var ?compatWarning:String;
    var ?hasProblematicFileNames:Bool;
    var ?hasDangerousFiles:Bool;
    var ?dangerousFilesList:Array<String>;
    var ?detectedEngine:String;
    var ?heavyWarning:String;
}

typedef RawModData =
{
    var ?title:String;
    var ?name:String;
    var ?description:String;
    var ?author:String;
    var ?version:String;
    var ?color:Dynamic;
    var ?iconPath:String;
    var ?psychEngineVersion:String;
    var ?chimeraEngineVersion:String;
    var ?pgm28EngineVersion:String; // nombre anterior del engine
    var ?restart:Bool;
    var ?dependencies:Array<String>;
}

class Mods
{
    public static var currentModDirectory:String = "";
    public static var globalMods:Array<String> = [];
    static var downloadedGameBananaIds:Array<Int> = [];
    static var downloadedIdsLoaded:Bool = false;

    static function ensureDownloadedIdsLoaded():Void
    {
        if (downloadedIdsLoaded) return;
        downloadedIdsLoaded = true;
        try
        {
            if (chimera.backend.ClientPrefs.save != null && chimera.backend.ClientPrefs.save.data.downloadedGameBananaIds != null)
                downloadedGameBananaIds = (cast chimera.backend.ClientPrefs.save.data.downloadedGameBananaIds : Array<Dynamic>).map(function(v) return Std.parseInt(Std.string(v)));
        }
        catch (e:Dynamic) {}
    }

    public static function isGameBananaModDownloaded(modId:Int):Bool
    {
        ensureDownloadedIdsLoaded();
        return downloadedGameBananaIds.contains(modId);
    }

    public static function markGameBananaModDownloaded(modId:Int):Void
    {
        ensureDownloadedIdsLoaded();
        if (downloadedGameBananaIds.contains(modId)) return;
        downloadedGameBananaIds.push(modId);
        try
        {
            if (chimera.backend.ClientPrefs.save != null)
            {
                chimera.backend.ClientPrefs.save.data.downloadedGameBananaIds = downloadedGameBananaIds;
                chimera.backend.ClientPrefs.save.flush();
            }
        }
        catch (e:Dynamic) {}
    }
    public static var modListCache:Array<String> = null;
    public static var modDataCache:Map<String, ModData> = new Map();

    public static function getModsFolder():String
        return "mods/";

    public static function loadTopMod():Void
    {
        var list = getModsList();
        globalMods = list.copy();
        currentModDirectory = list.length > 0 ? list[0] : "";
    }

    public static function loadAllMods():Void
    {
        var list = getModsList();
        globalMods = list.copy();
        currentModDirectory = list.length > 0 ? list[0] : "";
    }

    // Persistido en ClientPrefs. getModsList() los filtra, así que deshabilitar afecta a todo el motor y no solo al menú.
    static var disabledMods:Array<String> = [];
    static var disabledModsLoaded:Bool = false;

    static function ensureDisabledModsLoaded():Void
    {
        if (disabledModsLoaded) return;
        disabledModsLoaded = true;
        try
        {
            if (chimera.backend.ClientPrefs.save != null && chimera.backend.ClientPrefs.save.data.disabledMods != null)
                disabledMods = (cast chimera.backend.ClientPrefs.save.data.disabledMods : Array<Dynamic>).map(function(v) return Std.string(v));
        }
        catch (e:Dynamic) {}
    }

    public static function isModEnabled(modDirectory:String):Bool
    {
        ensureDisabledModsLoaded();
        return !disabledMods.contains(modDirectory);
    }

    /** Habilitar un mod con archivos peligrosos (hasDangerousFiles) se rechaza y devuelve false; deshabilitar siempre se permite. */
    public static function setModEnabled(modDirectory:String, enabled:Bool):Bool
    {
        if (enabled)
        {
            var data = getModData(modDirectory);
            if (data != null && data.hasDangerousFiles == true)
            {
                trace('[Mods] Activación real RECHAZADA para "$modDirectory" — contiene archivo(s) potencialmente peligroso(s): ${data.dangerousFilesList != null ? data.dangerousFilesList.join(", ") : ""}');
                return false;
            }
        }

        ensureDisabledModsLoaded();
        if (enabled) disabledMods.remove(modDirectory);
        else if (!disabledMods.contains(modDirectory)) disabledMods.push(modDirectory);

        try
        {
            if (chimera.backend.ClientPrefs.save != null)
            {
                chimera.backend.ClientPrefs.save.data.disabledMods = disabledMods;
                chimera.backend.ClientPrefs.save.flush();
            }
        }
        catch (e:Dynamic) {}

        modListCache = null;
        runsGloballyCache = null;
        assetRevision++;
        return true;
    }

    /** Mods con "runsGlobally": true en pack.json (criterio de Psych Mods.getGlobalMods); se invalida al refrescar la lista. */
    public static var assetRevision(default, null):Int = 0;
    static var runsGloballyCache:Array<String> = null;
    // false = prioridad de Psych; true conserva el aislamiento estricto como opción.
    public static var strictIsolation:Bool = false;
    public static function getRunsGloballyMods():Array<String>
    {
        if (strictIsolation && ModContext.activeModDir != null && ModContext.activeModDir.length > 0) return [];
        if (runsGloballyCache != null) return runsGloballyCache;
        var result:Array<String> = [];
        #if sys
        try
        {
            var installed = getModsList();
            var ordered = globalMods == null ? [] : globalMods.copy();
            for (mod in installed) if (!ordered.contains(mod)) ordered.push(mod);
            for (mod in ordered)
            {
                if (!installed.contains(mod)) continue;
                var packPath = getModsFolder() + mod + '/pack.json';
                if (!FileSystem.exists(packPath)) continue;
                try
                {
                    var pack:Dynamic = Json.parse(File.getContent(packPath));
                    if (pack != null && Reflect.field(pack, "runsGlobally") == true) result.push(mod);
                }
                catch (e:Dynamic) {}
            }
        }
        catch (e:Dynamic) {}
        #end
        runsGloballyCache = result;
        return result;
    }

    public static function getModsList(forceRefresh:Bool = false):Array<String>
    {
        if (modListCache != null && !forceRefresh) return modListCache;
        runsGloballyCache = null;
        assetRevision++;
        _contentLayers = new Map();
        ensureDisabledModsLoaded();
        var list:Array<String> = [];
        #if sys
        var folder = getModsFolder();
        if (!FileSystem.exists(folder))
        {
            try {
                FileSystem.createDirectory(folder);
            } catch (e:Dynamic) {}
            modListCache = list;
            return list;
        }
        for (entry in FileSystem.readDirectory(folder))
        {
            if (entry.startsWith(".") || entry.startsWith("_")) continue;
            if (disabledMods.contains(entry)) continue;
            var full = folder + entry;
            if (!FileSystem.isDirectory(full)) continue;
            if (isValidMod(full))
            {
                warnIfProblematicModName(entry);
                list.push(entry);
            }
        }
        list.sort(function(a, b) return Reflect.compare(a.toLowerCase(), b.toLowerCase()));
        #end
        modListCache = list;
        return list;
    }

    static var _contentLayers:Map<String, Array<String>> = new Map();

    /**
     * Sub-librerías Codename "content/<pack>" (ModsFolder.loadModLib): ["<mod>/content/<pack>", ...] según content/order.txt,
     * luego el resto de carpetas. Vacío si no hay content/. Cacheado (se limpia con getModsList(true)).
     */
    public static function getContentLayers(mod:String):Array<String>
    {
        if (mod == null || mod.length == 0 || mod == "base") return [];
        var cached = _contentLayers.get(mod);
        if (cached != null) return cached;
        var out:Array<String> = [];
        #if sys
        try
        {
            var base = getModsFolder() + mod + "/content/";
            if (FileSystem.exists(base) && FileSystem.isDirectory(base))
            {
                if (FileSystem.exists(base + "order.txt"))
                    for (line in File.getContent(base + "order.txt").split("\n"))
                    {
                        var f = StringTools.trim(line);
                        var id = mod + "/content/" + f;
                        if (f.length > 0 && !out.contains(id) && FileSystem.exists(base + f) && FileSystem.isDirectory(base + f)) out.push(id);
                    }
                var rest:Array<String> = [];
                for (f in FileSystem.readDirectory(base))
                {
                    var id = mod + "/content/" + f;
                    if (!out.contains(id) && FileSystem.isDirectory(base + f)) rest.push(id);
                }
                rest.sort(function(a, b) return Reflect.compare(a.toLowerCase(), b.toLowerCase()));
                for (r in rest) out.push(r);
            }
        }
        catch (e:Dynamic) { trace('[Mods] Error leyendo content/ de "$mod": $e'); }
        #end
        _contentLayers.set(mod, out);
        if (out.length > 0) trace('[Mods] "$mod": ${out.length} librerías content/ (Codename)');
        return out;
    }

    static var warnedModNames:Map<String, Bool> = new Map();

    static function warnIfProblematicModName(name:String):Void
    {
        if (warnedModNames.exists(name)) return;
        warnedModNames.set(name, true);

        var problematic = ~/[()\[\]{}'"]/;
        if (problematic.match(name))
        {
            trace('[Mods] ⚠ El mod "$name" tiene caracteres especiales en su nombre de carpeta (paréntesis, corchetes o comillas).');
            trace('[Mods] Esto puede causar comportamiento inesperado en ciertas herramientas — si notás bugs raros con este mod específico, probá renombrar la carpeta a algo simple (ej. solo letras, números y guiones bajos) como primer paso de diagnóstico.');
        }
    }

    /** Todos los mods instalados, habilitados o no (getModsList() filtra los deshabilitados); para el gestor de mods. */
    public static function getAllInstalledMods():Array<String>
    {
        var list:Array<String> = [];
        #if sys
        var folder = getModsFolder();
        if (!FileSystem.exists(folder)) return list;
        for (entry in FileSystem.readDirectory(folder))
        {
            if (entry.startsWith(".") || entry.startsWith("_")) continue;
            var full = folder + entry;
            if (!FileSystem.isDirectory(full)) continue;
            if (isValidMod(full)) list.push(entry);
        }
        list.sort(function(a, b) return Reflect.compare(a.toLowerCase(), b.toLowerCase()));
        #end
        return list;
    }

    static function isValidMod(folderPath:String):Bool
    {
        if (FileSystem.exists(folderPath + "/pack.json") || FileSystem.exists(folderPath + "/pack.png"))
            return true;
        var subdirs = ["songs", "weeks", "characters", "stages", "images", "sounds", "music", "data"];
        for (sub in subdirs)
        {
            if (FileSystem.exists(folderPath + "/" + sub) && FileSystem.isDirectory(folderPath + "/" + sub))
                return true;
        }
        return false;
    }

    public static function getGlobalMods():Array<String>
        return globalMods;

    public static function setGlobalMods(mods:Array<String>):Void
    {
        globalMods = mods;
        if (globalMods.length > 0)
            currentModDirectory = globalMods[0];
        else
            currentModDirectory = "";
        modListCache = null;
        runsGloballyCache = null;
        assetRevision++;
    }

    public static function isEnabled(modDirectory:String):Bool
    {
        #if sys
        var path = getModsFolder() + modDirectory;
        return FileSystem.exists(path) && FileSystem.isDirectory(path);
        #else
        return false;
        #end
    }

    static function normalizeModColor(raw:Dynamic):Null<Int>
    {
        if (raw == null) return null;
        if (Std.isOfType(raw, Int) || Std.isOfType(raw, Float)) return Std.int(raw);
        if (Std.isOfType(raw, Array))
        {
            var arr:Array<Dynamic> = cast raw;
            if (arr.length >= 3)
            {
                var r = Std.int(arr[0]);
                var g = Std.int(arr[1]);
                var b = Std.int(arr[2]);
                return (r << 16) | (g << 8) | b;
            }
        }
        return null;
    }

    /** Prioridad: iconPath de pack.json, icon.png en la raíz del mod, healthicon de una canción del mod. null si no hay ninguno. */
    public static function getModIconPath(modDirectory:String):String
    {
        #if sys
        var data = getModData(modDirectory);
        if (data.iconPath != null && data.iconPath.length > 0)
        {
            var declared = getModsFolder() + modDirectory + "/" + data.iconPath;
            if (FileSystem.exists(declared)) return declared;
        }
        var conventional = getModsFolder() + modDirectory + "/icon.png";
        if (FileSystem.exists(conventional)) return conventional;

        var fallbackIcon = getFallbackModIconFromSong(modDirectory);
        if (fallbackIcon != null) return fallbackIcon;
        #end
        return null;
    }

    static function getFallbackModIconFromSong(modDirectory:String):String
    {
        #if sys
        var dataFolder = getModsFolder() + modDirectory + "/data";
        if (!FileSystem.exists(dataFolder) || !FileSystem.isDirectory(dataFolder)) return null;

        try
        {
            for (songFolder in FileSystem.readDirectory(dataFolder))
            {
                var fullSongFolder = dataFolder + "/" + songFolder;
                if (!FileSystem.isDirectory(fullSongFolder)) continue;

                var jsonFile:String = null;
                try
                {
                    for (f in FileSystem.readDirectory(fullSongFolder))
                        if (f.toLowerCase().endsWith(".json")) { jsonFile = fullSongFolder + "/" + f; break; }
                }
                catch (e:Dynamic) { continue; }
                if (jsonFile == null) continue;

                try
                {
                    var raw = File.getContent(jsonFile);
                    var parsed:Dynamic = Json.parse(raw);
                    var songData:Dynamic = Reflect.hasField(parsed, "song") ? Reflect.field(parsed, "song") : parsed;
                    var healthicon:String = Reflect.hasField(songData, "healthicon") ? Reflect.field(songData, "healthicon") : null;
                    if (healthicon == null || healthicon.length == 0) continue;

                    var modIconPng = getModsFolder() + modDirectory + '/images/icons/icon-$healthicon.png';
                    if (FileSystem.exists(modIconPng)) return modIconPng;
                    var baseIconPng = 'assets/images/icons/icon-$healthicon.png';
                    if (FileSystem.exists(baseIconPng)) return baseIconPng;
                }
                catch (e:Dynamic) { continue; }
            }
        }
        catch (e:Dynamic) {}
        #end
        return null;
    }

    /** "chimera" = sin mod activo; si no, el de analyzeCompatibility ("psych" por defecto, "vslice", "codename"). */
    public static function getDetectedEngine(modDirectory:String):String
    {
        if (modDirectory == null || modDirectory.length == 0 || modDirectory == "base") return "chimera";
        try
        {
            var d = getModData(modDirectory);
            if (d != null && d.detectedEngine != null) return d.detectedEngine;
        }
        catch (e:Dynamic) {}
        return "psych";
    }

    public static function getModData(modDirectory:String):ModData
    {
        if (modDataCache.exists(modDirectory)) return modDataCache.get(modDirectory);
        #if sys
        var path = getModsFolder() + modDirectory + "/pack.json";
        if (FileSystem.exists(path))
        {
            try {
                var raw:RawModData = cast Json.parse(File.getContent(path));
                var data:ModData = {
                    title: (raw.title != null && raw.title.length > 0) ? raw.title : raw.name,
                    description: raw.description,
                    author: raw.author,
                    version: raw.version,
                    color: normalizeModColor(raw.color),
                    iconPath: raw.iconPath,
                    psychEngineVersion: raw.psychEngineVersion,
                    chimeraEngineVersion: raw.chimeraEngineVersion != null ? raw.chimeraEngineVersion : raw.pgm28EngineVersion,
                    restart: raw.restart,
                    dependencies: raw.dependencies
                };
                analyzeCompatibility(modDirectory, data);
                modDataCache.set(modDirectory, data);
                return data;
            } catch (e:Dynamic) {}
        }
        #end
        var defaultData:ModData = { title: modDirectory, description: "No description provided.", author: "Unknown" };
        analyzeCompatibility(modDirectory, defaultData);
        modDataCache.set(modDirectory, defaultData);
        return defaultData;
    }

    /**
     * Heurística (admite falsos positivos): imports funkin.* o archivos .hxc = V-Slice; psychlua.* = Psych 1.0+/Codename;
     * modchart.* = sistema de modcharts. También detecta nombres de archivo con corchetes/paréntesis/llaves.
     */
    static function analyzeCompatibility(modDirectory:String, data:ModData):Void
    {
        #if sys
        try
        {
            var modRoot = getModsFolder() + modDirectory;
            if (!FileSystem.exists(modRoot)) return;

            var suspectFolders = ["scripts", "custom_events", "custom_notetypes", "events", "notetypes"];
            var vsliceHints = 0;
            var codenameHints = 0;
            var modchartHints = 0;
            var hxcFiles = 0;
            var problematicNames = false;

            var dangerousExts = [".exe", ".bat", ".cmd", ".sh", ".msi", ".scr", ".com", ".pif",
                ".vbs", ".vbe", ".jse", ".wsf", ".wsh", ".ps1", ".jar"];
            var dangerousFound:Array<String> = [];

            // Métricas de mod pesado; heavySeen evita contar dos veces un archivo que scanFolder recorre dos veces.
            var heavySeen = new Map<String, Bool>();
            var hugeTex:Array<String> = [];      // lado > 8192 px
            var atlas8192 = 0;
            var maxFilters = 0;
            var maxFiltersFile = "";
            var perFrameFiles:Array<String> = [];

            function scanFolder(folder:String, depth:Int):Void
            {
                if (depth > 6 || !FileSystem.exists(folder)) return;
                try
                {
                    for (file in FileSystem.readDirectory(folder))
                    {
                        var full = folder + "/" + file;
                        if (file.indexOf("[") != -1 || file.indexOf("]") != -1
                            || file.indexOf("{") != -1 || file.indexOf("}") != -1
                            || file.indexOf("(") != -1 || file.indexOf(")") != -1)
                            problematicNames = true;

                        var lowerFile = file.toLowerCase();
                        // V-Slice solo carga .hxc desde scripts/; los sueltos en otras carpetas no cuentan como indicio.
                        if (lowerFile.endsWith(".hxc")
                            && StringTools.startsWith(full.split("\\").join("/").toLowerCase(), (modRoot.split("\\").join("/") + "/scripts/").toLowerCase()))
                        { vsliceHints += 2; hxcFiles++; }

                        // Se revisa toda la carpeta del mod, no solo las de scripts: un ejecutable puede estar en cualquier subcarpeta.
                        for (ext in dangerousExts)
                        {
                            if (lowerFile.endsWith(ext)) { dangerousFound.push(full); break; }
                        }

                        if (FileSystem.isDirectory(full))
                        {
                            scanFolder(full, depth + 1);
                            continue;
                        }

                        if (lowerFile.endsWith(".png") && !heavySeen.exists(full))
                        {
                            heavySeen.set(full, true);
                            var d = pngSize(full);
                            if (d != null)
                            {
                                var mx = d[0] > d[1] ? d[0] : d[1];
                                if (mx > 8192) hugeTex.push('$file (${d[0]}x${d[1]})');
                                else if (mx == 8192) atlas8192++;
                            }
                        }

                        if (lowerFile.endsWith(".lua") || lowerFile.endsWith(".hx"))
                        {
                            try
                            {
                                var content = File.getContent(full);
                                if (!heavySeen.exists(full))
                                {
                                    heavySeen.set(full, true);
                                    var nf = maxShaderFiltersPerCall(content);
                                    if (nf > maxFilters) { maxFilters = nf; maxFiltersFile = file; }
                                    if (hasHeavyPerFrameWork(content) && perFrameFiles.length < 5) perFrameFiles.push(file);
                                }
                                // "psychlua." es paquete de Psych 0.7/1.0, no de Codename. Codename usa funkin.backend.* / funkin.game.*,
                                // que también empiezan con "import funkin." (indicio de V-Slice), por eso se evalúan primero.
                                if (content.indexOf("funkin.backend.") != -1 || content.indexOf("funkin.game.") != -1)
                                    codenameHints++;
                                else if (content.indexOf("funkin.play.notes") != -1 || content.indexOf("funkin.graphics") != -1 || content.indexOf("import funkin.") != -1)
                                    vsliceHints++;
                                if (content.indexOf("modchart.ModManager") != -1 || content.indexOf("modchart.modifiers") != -1)
                                    modchartHints++;
                            }
                            catch (e:Dynamic) {}
                        }
                    }
                }
                catch (e:Dynamic) {}
            }

            for (sf in suspectFolders) scanFolder(modRoot + "/" + sf, 0);
            scanFolder(modRoot, 0);

            data.hasProblematicFileNames = problematicNames;
            data.hasDangerousFiles = dangerousFound.length > 0;
            data.dangerousFilesList = dangerousFound;

            var warnings:Array<String> = [];
            if (dangerousFound.length > 0)
                warnings.push('⚠ CONTIENE ${dangerousFound.length} ARCHIVO(S) POTENCIALMENTE PELIGROSO(S) — revisar antes de activar');
            // Los .hxc son exclusivos de V-Slice; sin ellos gana la mayoría (un mod Codename también importa funkin.*).
            data.detectedEngine = hxcFiles > 0 ? "vslice"
                : (codenameHints > 0 && codenameHints >= vsliceHints) ? "codename"
                : (vsliceHints > 0 ? "vslice" : "psych");
            if (data.detectedEngine == "vslice")
                warnings.push("es posible que este mod tenga problemas por ser de V-Slice");
            if (data.detectedEngine == "codename")
                warnings.push("es posible que este mod tenga problemas por ser de Codename Engine o Psych 1.0+ muy moderno");
            if (modchartHints > 0)
                warnings.push("este mod usa el sistema de Modcharts, no soportado completamente todavía");
            if (problematicNames)
                warnings.push("algunos archivos tienen corchetes/paréntesis/llaves en el nombre — se recomienda revisar y renombrarlos sin esos caracteres");

            if (warnings.length > 0)
                data.compatWarning = warnings.join(". ") + ".";

            var heavy:Array<String> = [];
            if (hugeTex.length > 0)
                heavy.push('${hugeTex.length} imagen(es) de más de 8192 px (ej. ${hugeTex[0]}): carga lenta, mucha memoria de video y tirones; conviene reempaquetar a 4096 px o menos');
            if (atlas8192 >= 5)
                heavy.push('$atlas8192 imágenes de 8192 px (~268 MB de memoria cada una al cargarse)');
            if (maxFilters > 8)
                heavy.push('hasta $maxFilters filtros de shader en una cámara ($maxFiltersFile): mucha carga de GPU por frame');
            if (perFrameFiles.length > 0)
                heavy.push('crea sprites o textos en cada frame (${perFrameFiles.join(", ")})');
            if (heavy.length > 0)
            {
                data.heavyWarning = heavy.join(". ") + ".";
                trace('[Mods] Mod pesado "$modDirectory": ${data.heavyWarning}');
            }
        }
        catch (e:Dynamic) {}
        #end
    }

    #if sys
    /** Ancho y alto de un PNG leyendo solo la cabecera IHDR (24 bytes). null si no es PNG. */
    static function pngSize(path:String):Array<Int>
    {
        var input:sys.io.FileInput = null;
        try
        {
            input = File.read(path, true);
            var b = input.read(24);
            input.close();
            input = null;
            if (b.length < 24 || b.get(1) != 0x50 || b.get(2) != 0x4E || b.get(3) != 0x47) return null;
            inline function be(o:Int):Int return (b.get(o) << 24) | (b.get(o + 1) << 16) | (b.get(o + 2) << 8) | b.get(o + 3);
            return [be(16), be(20)];
        }
        catch (e:Dynamic)
        {
            if (input != null) try { input.close(); } catch (e2:Dynamic) {}
            return null;
        }
    }
    #end

    static function maxShaderFiltersPerCall(content:String):Int
    {
        var best = 0;
        var i = 0;
        while (true)
        {
            i = content.indexOf("setFilters([", i);
            if (i < 0) break;
            var lineStart = content.lastIndexOf("\n", i) + 1;
            var commented = content.substring(lineStart, i).indexOf("--") != -1 || content.substring(lineStart, i).indexOf("//") != -1;
            var j = content.indexOf("]);", i);
            if (j < 0) j = content.length;
            if (!commented)
            {
                var n = 0, k = i;
                while ((k = content.indexOf("ShaderFilter", k)) != -1 && k < j) { n++; k += 12; }
                if (n > best) best = n;
            }
            i = j;
        }
        return best;
    }

    /** Detecta onUpdate/onUpdatePost (Lua) que crea sprites/textos o ejecuta runHaxeCode (aproximado por bloque). */
    static function hasHeavyPerFrameWork(content:String):Bool
    {
        for (cb in ["function onUpdate(", "function onUpdatePost("])
        {
            var i = content.indexOf(cb);
            if (i < 0) continue;
            var end = content.indexOf("\nfunction ", i + cb.length);
            var body = content.substring(i, end < 0 ? content.length : end);
            if (body.indexOf("makeLuaSprite") != -1 || body.indexOf("makeLuaText") != -1 || body.indexOf("makeAnimatedLuaSprite") != -1)
                return true;
        }
        return false;
    }

    public static function hasDataFile(modDirectory:String, filePath:String):Bool
    {
        #if sys
        return FileSystem.exists(getModsFolder() + modDirectory + "/" + filePath);
        #else
        return false;
        #end
    }

    public static function modFolder(path:String):String
    {
        if (currentModDirectory == null || currentModDirectory.length == 0) return "";
        return getModsFolder() + currentModDirectory + "/" + path;
    }

    public static function getPath(path:String, ?modDir:String = null):String
    {
        if (modDir == null) modDir = currentModDirectory;
        if (modDir != null && modDir.length > 0)
            return getModsFolder() + modDir + "/" + path;
        return path;
    }

    public static function mergeAllTextsNamed(path:String, ?defaultDirectory:String):Array<String>
    {
        var result:Array<String> = [];
        #if sys
        if (defaultDirectory != null)
        {
            var base = defaultDirectory + path;
            if (FileSystem.exists(base))
            {
                try {
                    for (line in File.getContent(base).split("\n"))
                    {
                        line = line.trim();
                        if (line.length > 0 && !result.contains(line)) result.push(line);
                    }
                } catch (e:Dynamic) {}
            }
        }
        for (mod in getModsList())
        {
            var modPath = getModsFolder() + mod + "/" + path;
            if (!FileSystem.exists(modPath)) continue;
            try {
                for (line in File.getContent(modPath).split("\n"))
                {
                    line = line.trim();
                    if (line.length > 0 && !result.contains(line)) result.push(line);
                }
            } catch (e:Dynamic) {}
        }
        #end
        return result;
    }

    public static function getMergedJsonsList(path:String, base:Array<Dynamic>):Array<Dynamic>
    {
        var result:Array<Dynamic> = base.copy();
        #if sys
        for (mod in getModsList())
        {
            var modPath = getModsFolder() + mod + "/" + path;
            if (!FileSystem.exists(modPath)) continue;
            try {
                var json:Array<Dynamic> = cast Json.parse(File.getContent(modPath));
                for (item in json) result.push(item);
            } catch (e:Dynamic) {}
        }
        #end
        return result;
    }

    public static function checkForNewMods():Array<String>
    {
        modListCache = null;
        runsGloballyCache = null;
        assetRevision++;
        return getModsList(true);
    }

    public static function getActiveMods():Array<String>
    {
        return globalMods;
    }

    public static function setActiveMods(mods:Array<String>):Void
    {
        setGlobalMods(mods);
        var save = new FlxSave();
        chimera.backend.SafeSave.bind(save, "chimera_mods");
        save.data.activeMods = mods;
        save.flush();
        save.close();
    }

    public static function loadActiveModsFromSave():Void
    {
        var save = new FlxSave();
        chimera.backend.SafeSave.bind(save, "chimera_mods");
        if (save.data.activeMods != null)
        {
            try {
                var mods:Array<String> = save.data.activeMods;
                setGlobalMods(mods);
            } catch (e:Dynamic) {}
        }
        save.close();
    }
}