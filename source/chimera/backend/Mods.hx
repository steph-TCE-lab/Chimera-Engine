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
    // Análisis real de compatibilidad — pedido explícito del usuario:
    // heurística real (no 100% certera, pero útil como aviso) que
    // revisa el CONTENIDO real de la carpeta del mod (no solo su
    // metadata) buscando patrones reales que sugieran un origen V-Slice/
    // Codename/versión muy moderna de Psych, o nombres de archivo reales
    // problemáticos (corchetes/paréntesis/llaves), dando una
    // recomendación real al jugador antes de que se lleve una sorpresa
    // real jugando.
    var ?compatWarning:String;
    var ?hasProblematicFileNames:Bool;
    // CRÍTICO: seguridad real — pedido explícito ("nesecitamos que el
    // engine [...] filtre los que no son portables"). Confirmado con
    // investigación real (WeekBox/FunkHub) que ningún mod real
    // legítimo de FNF debería incluir ejecutables sueltos — esto es
    // requisito de seguridad ya documentado como no negociable en
    // pendientes.txt para el diseño de la tienda de mods, ahora
    // aplicado también a mods instalados manualmente.
    var ?hasDangerousFiles:Bool;
    var ?dangerousFilesList:Array<String>;
    // Ronda 41: motor de origen detectado por heurística ("psych", "vslice", "codename").
    var ?detectedEngine:String;
    // Ronda 96: aviso de mod pesado (texturas enormes, muchos filtros de shader, trabajo pesado por frame).
    var ?heavyWarning:String;
}

/**
 * Estructura cruda del JSON tal como puede venir (formatos alternativos de packs
 * estilo Psych Engine, ej: "name" en vez de "title", "color" como array [r,g,b]).
 */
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
    // CRÍTICO: registro real de IDs de GameBanana ya descargados —
    // pedido explícito ("sepa si un mod ya fue descargado"). Separado
    // del listado normal de mods reales (que se identifican por
    // nombre de carpeta) porque un mod de GameBanana real puede
    // instalarse con cualquier nombre de carpeta — el ID real de
    // GameBanana es el identificador estable real para esta
    // verificación específica.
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

    // Mods deshabilitados por el usuario — antes no existía NINGÚN
    // mecanismo real para esto (isEnabled() solo comprobaba si la carpeta
    // existía físicamente). Se persiste en ClientPrefs para que el estado
    // sobreviva entre sesiones, y getModsList() lo respeta filtrando la
    // lista real que el resto del motor usa (búsqueda de assets/scripts,
    // ModContext, etc.) — deshabilitar un mod acá tiene efecto real en
    // todo el juego, no solo en el menú.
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

    /**
     * Habilita/deshabilita un mod real. CRÍTICO: bloqueo real
     * confirmado explícitamente por el usuario — si se intenta HABILITAR
     * (enabled=true) un mod real que contiene archivos peligrosos
     * confirmados (ver analyzeCompatibility/hasDangerousFiles), la
     * operación real se RECHAZA por completo, devolviendo false.
     * Deshabilitar (enabled=false) siempre se permite, sin importar el
     * estado de seguridad real — nunca hay razón para bloquear apagar
     * un mod.
     */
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

        modListCache = null; // forzar recálculo en la próxima getModsList()
        return true;
    }

    /**
     * Lista real de mods HABILITADOS únicamente — usada por TODO el
     * motor real (FreeplayState, StoryMenuState, loadAllMods,
     * ModContext) para determinar qué mods están realmente activos y
     * jugables. CRÍTICO: bug real confirmado por el usuario — una
     * versión anterior de esta función quitó el filtro de
     * disabledMods para que el Gestor de Mods pudiera MOSTRAR mods
     * deshabilitados (y así poder reactivarlos) — pero eso rompió a
     * TODOS los demás consumidores reales, que dependían de recibir
     * solo mods habilitados: un mod desactivado en el Gestor seguía
     * apareciendo jugable en Freeplay/Historia. La solución real
     * correcta es esta separación: getModsList() FILTRA (comportamiento
     * correcto para el resto del motor), y getAllInstalledMods() (ver
     * abajo) NO filtra — es la única función real que el Gestor de
     * Mods debe usar para listar sus opciones.
     */
    /**
     * Ronda 45: mods con "runsGlobally": true en su pack.json (criterio de Psych
     * Mods.getGlobalMods). Cacheado; se invalida al refrescar la lista de mods.
     */
    static var runsGloballyCache:Array<String> = null;
    // Ronda 98: pedido del usuario — cada mod es independiente: con un mod activo (su canción en
    // juego) no se cargan scripts ni assets de mods "runsGlobally" ajenos (ej. WeekEnd 1 en Pibby).
    // false = comportamiento de Psych.
    public static var strictIsolation:Bool = true;
    public static function getRunsGloballyMods():Array<String>
    {
        if (strictIsolation && ModContext.activeModDir != null && ModContext.activeModDir.length > 0) return [];
        if (runsGloballyCache != null) return runsGloballyCache;
        var result:Array<String> = [];
        #if sys
        try
        {
            for (mod in getModsList())
            {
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
     * Ronda 87: sub-librerías estilo Codename "content/<pack>" (Voiid Chronicles data/global.hx las monta con
     * ModsFolder.loadModLib): devuelve ["<mod>/content/<pack>", ...] en el orden de content/order.txt y después
     * el resto de carpetas. Vacío si el mod no tiene content/. Cacheado (se limpia con getModsList(true)).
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

    /**
     * Blindaje preventivo real: advierte en consola si el nombre de una
     * carpeta de mod contiene caracteres que pueden causar problemas
     * reales en algunas herramientas/toolchains (paréntesis, corchetes,
     * comillas, etc.) — no se sanitiza automáticamente el nombre (eso
     * rompería la identidad real del mod tal como el usuario lo instaló),
     * pero al menos queda documentado en el log en vez de descubrirse por
     * prueba y error, como pasó con un mod real llamado "Tutorial(P-MIX)".
     * Solo se advierte una vez por nombre, no en cada refresh de la lista.
     */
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

    /** Lista de TODOS los mods instalados (habilitados o no) — para mostrar en el menú de gestión, donde también hay que ver los deshabilitados. */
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

    /**
     * Normaliza el campo "color" del pack.json, que puede venir como:
     * - Int (0xRRGGBB)
     * - Array<Int> [r, g, b]  (formato usado por varios packs Psych-style)
     */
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

    /**
     * Resuelve la ruta real del ícono de un mod — pedido explícito del
     * usuario para el gestor de mods (nombre grande + ícono al lado).
     * Prioridad real: iconPath declarado en pack.json, luego la
     * convención real "icon.png" en la raíz del mod. Devuelve null si
     * ninguno existe realmente (la UI debe manejar ese caso con un
     * placeholder real, no asumir que siempre hay ícono).
     */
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

        // CRÍTICO: fallback real pedido explícitamente por el usuario —
        // si el mod no tiene icon.png propio, usar el healthicon de
        // ALGUNA canción real del mod (la primera que se encuentre en
        // data/), dándole identidad visual real al mod sin necesitar un
        // ícono dedicado (ej. Stephanie en Encounter, Triki en
        // vs-triki). Mismo patrón real confirmado de convención de
        // rutas que usa HealthIcon.hx ("icons/icon-<nombre>.png").
        var fallbackIcon = getFallbackModIconFromSong(modDirectory);
        if (fallbackIcon != null) return fallbackIcon;
        #end
        return null;
    }

    /**
     * Busca el healthicon real de la primera canción encontrada en
     * data/ del mod, y resuelve la ruta real completa del PNG
     * correspondiente (icons/icon-<healthicon>.png, o dentro del propio
     * mod si tiene sus íconos custom ahí). Devuelve null si no hay
     * ninguna canción real, o ninguna declara healthicon, o el archivo
     * real del ícono no existe en ningún lado conocido.
     */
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

                // Buscar el .json real del chart dentro de esta carpeta
                // de canción — puede tener el mismo nombre que la
                // carpeta, o cualquier otro .json real presente ahí.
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
                    // Formato real: puede venir en la raíz o anidado bajo "song"
                    // (ambos formatos reales confirmados en sesiones anteriores
                    // con distintos charts de Psych real).
                    var songData:Dynamic = Reflect.hasField(parsed, "song") ? Reflect.field(parsed, "song") : parsed;
                    var healthicon:String = Reflect.hasField(songData, "healthicon") ? Reflect.field(songData, "healthicon") : null;
                    if (healthicon == null || healthicon.length == 0) continue;

                    // Probar la ruta real dentro del propio mod primero
                    // (íconos custom del mod), luego assets/ base.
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

    /**
     * Ronda 41: tipo de mod para decidir comportamiento compatible en PlayState.
     * "chimera" = sin mod activo (contenido base del motor); si no, el detectado por
     * analyzeCompatibility ("psych" por defecto, "vslice", "codename").
     */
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
                    chimeraEngineVersion: raw.chimeraEngineVersion != null ? raw.chimeraEngineVersion : raw.pgm28EngineVersion, // nombre anterior del engine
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
     * Análisis real heurístico de compatibilidad — pedido explícito del
     * usuario. Escanea rutas reales conocidas dentro de la carpeta del
     * mod buscando patrones reales confirmados que sugieren un origen
     * V-Slice/FunkinCrew (imports de "funkin.*", archivos ".hxc" reales
     * confirmados como formato V-Slice), Psych 1.0+ moderno/Codename
     * (imports de "psychlua.*"), o el sistema real de Modcharts (import
     * "modchart.*", confirmado real como módulo completo no
     * implementado). También revisa nombres de archivo reales con
     * corchetes/paréntesis/llaves, que suelen causar problemas reales de
     * parseo de rutas en muchos motores. Esto es una HEURÍSTICA real, no
     * una certeza — puede haber falsos positivos/negativos reales, por
     * eso el mensaje siempre se redacta como "es posible que..." y
     * recomienda revisar, no afirma con certeza absoluta.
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

            // Extensiones reales peligrosas — pedido explícito de
            // seguridad, no negociable (ver pendientes.txt, diseño de
            // la tienda de mods). Ningún mod real legítimo de FNF
            // debería incluir estos archivos.
            var dangerousExts = [".exe", ".bat", ".cmd", ".sh", ".msi", ".scr", ".com", ".pif",
                ".vbs", ".vbe", ".jse", ".wsf", ".wsh", ".ps1", ".jar"];
            var dangerousFound:Array<String> = [];

            // Ronda 96: métricas de "mod pesado" (cada archivo se cuenta una vez aunque scanFolder pase dos veces)
            var heavySeen = new Map<String, Bool>();
            var hugeTex:Array<String> = [];      // lado > 8192 px
            var atlas8192 = 0;                   // lado == 8192 px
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
                        // Ronda 178: V-Slice solo carga .hxc desde scripts/; los sueltos en otras carpetas son restos
                        // (Garcello Relit, port Psych, tiene 3 en "New Folder" y se detectaba como V-Slice).
                        if (lowerFile.endsWith(".hxc")
                            && StringTools.startsWith(full.split("\\").join("/").toLowerCase(), (modRoot.split("\\").join("/") + "/scripts/").toLowerCase()))
                        { vsliceHints += 2; hxcFiles++; } // confirmado real: formato exclusivo V-Slice

                        // CRÍTICO: seguridad real — pedido explícito.
                        // Se revisa en TODA la carpeta del mod
                        // (profundidad real ampliada a 6, cubre la raíz
                        // completa, no solo suspectFolders), ya que un
                        // ejecutable peligroso real podría estar en
                        // cualquier subcarpeta, no solo en scripts/.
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
                                // Ronda 50: "psychlua." es el paquete de Psych 0.7/1.0 (runHaxeCode/HScript), NO Codename:
                                // un mod Psych con "import psychlua.LuaUtils" se detectaba como codename. Codename usa
                                // funkin.backend.* / funkin.game.* (también empiezan con "import funkin.", por eso van primero).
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
            // Escaneo real de seguridad sobre la carpeta RAÍZ completa
            // del mod — separado del loop de suspectFolders (que ya
            // recorre esas subcarpetas específicas) para no escanear
            // dos veces la misma carpeta si coincide, pero cubriendo
            // TODO el mod real, no solo las carpetas de scripts.
            scanFolder(modRoot, 0);

            data.hasProblematicFileNames = problematicNames;
            data.hasDangerousFiles = dangerousFound.length > 0;
            data.dangerousFilesList = dangerousFound;

            var warnings:Array<String> = [];
            if (dangerousFound.length > 0)
                warnings.push('⚠ CONTIENE ${dangerousFound.length} ARCHIVO(S) POTENCIALMENTE PELIGROSO(S) — revisar antes de activar');
            // Ronda 135: un mod Codename con algún "import funkin.<otro>" (options, editors...) sumaba vsliceHints y se
            // detectaba como V-Slice (caso Voiid Chronicles). .hxc es exclusivo de V-Slice; si no hay, gana la mayoría.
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

            // Ronda 96: aviso de mod pesado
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
    /** Ronda 96: ancho y alto de un PNG leyendo solo la cabecera IHDR (24 bytes). null si no es PNG. */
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

    /** Ronda 96: mayor cantidad de "ShaderFilter" dentro de un mismo setFilters([...]) (código no comentado en Lua). */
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

    /** Ronda 96: onUpdate/onUpdatePost (Lua) que crea sprites/textos o ejecuta runHaxeCode (aproximado por bloque). */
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