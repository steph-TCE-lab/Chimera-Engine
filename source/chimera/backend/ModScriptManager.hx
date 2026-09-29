package chimera.backend;

import chimera.scripts.HScriptManager;
import sys.FileSystem;
import sys.io.File;
import haxe.Json;
using StringTools;

/**
 * ModScriptManager — mismo flujo que Psych Engine:
 *
 *   custom_notetypes/<TipoDeNota>.lua   → ID = "notetype_<TipoDeNota>"
 *   custom_events/<NombreEvento>.lua    → ID = "event_<NombreEvento>"
 *   songs/<cancion>/script.lua          → ID = "song_<cancion>"
 *   scripts/*.lua                       → ID = "mod_<nombre>"
 *
 * REGLA: el ID siempre es prefijo + nombre_del_archivo_sin_extensión
 * usando HScriptManager.sanitizeScriptId() para que los lookups coincidan.
 */
class ModScriptManager
{
    public static var songScriptId:String = "";

    // ─────────────────────────────────────────────────────────────────────────
    //  CARGA DE SCRIPTS DE CANCIÓN
    //  Busca en la carpeta de la canción TODOS los .lua y .hx
    // ─────────────────────────────────────────────────────────────────────────

    public static function loadSongScripts(songName:String):Void
    {
        var songFmt = Song.formatToSongPath(songName);
        songScriptId = "";

        var folders:Array<String> = [];
        var activeMod1 = chimera.backend.ModContext.activeModDir;
        if (activeMod1 != null && activeMod1.length > 0)
            folders.push(Mods.getModsFolder() + activeMod1 + '/songs/$songFmt/');
        folders.push(Paths.getPreloadPath('songs/$songFmt/'));

        var loadedIds:Array<String> = [];

        for (folder in folders)
        {
            if (folder == null || !FileSystem.exists(folder)) continue;
            try
            {
                for (file in FileSystem.readDirectory(folder))
                {
                    var isLua = file.endsWith(".lua");
                    var isHx  = file.endsWith(".hx");
                    if (!isLua && !isHx) continue;

                    var fullPath = folder + file;
                    var name     = file.substr(0, file.length - (isLua ? 4 : 3));

                    var id = "song_" + HScriptManager.sanitizeScriptId(songFmt)
                           + "_"    + HScriptManager.sanitizeScriptId(name);

                    if (HScriptManager.instance.isActive(id)) { loadedIds.push(id); continue; }

                    // Mismo fix real de motor que taskLoadSongScripts
                    // (LoadingState) — diferir onCreate/onCreatePost
                    // hasta que PlayState los dispare explícitamente
                    // después de spawnCharacters().
                    if (HScriptManager.instance.loadScript(id, fullPath, false))
                    {
                        loadedIds.push(id);
                        if (songScriptId.length == 0) songScriptId = id;
                        chimera.states.LoadingState.pendingSongScriptOnCreates.push(id);
                        trace('[ModScriptManager] Script canción cargado: $id');
                    }
                }
            }
            catch(e:Dynamic) { trace('[ModScriptManager] Error escaneando $folder: $e'); }
        }

        // Fallback: meta.json indica un script concreto
        _tryLoadMetaScript(songName, songFmt, loadedIds);

        if (loadedIds.length == 0)
            trace('[ModScriptManager] Sin scripts de canción para "$songName"');
    }

    static function _tryLoadMetaScript(songName:String, songFmt:String, loadedIds:Array<String>):Void
    {
        var jsonPath = Paths.modFolderPath('songs/$songFmt/meta.json');
        if (jsonPath == null || !FileSystem.exists(jsonPath)) return;
        try
        {
            var data = Json.parse(File.getContent(jsonPath));
            if (data == null || data.script == null || data.script.length == 0) return;
            var scriptFile = data.script;
            var candidates = [
                Paths.modFolderPath('songs/$songFmt/$scriptFile'),
                Paths.modFolderPath('scripts/$scriptFile'),
                Paths.getPreloadPath('songs/$songFmt/$scriptFile')
            ];
            for (path in candidates)
            {
                if (path == null || !FileSystem.exists(path)) continue;
                var name = scriptFile.indexOf(".") != -1
                    ? scriptFile.substr(0, scriptFile.lastIndexOf("."))
                    : scriptFile;
                var id = "song_" + HScriptManager.sanitizeScriptId(songFmt)
                       + "_"    + HScriptManager.sanitizeScriptId(name);
                if (!HScriptManager.instance.isActive(id))
                {
                    if (HScriptManager.instance.loadScript(id, path))
                    {
                        loadedIds.push(id);
                        if (songScriptId.length == 0) songScriptId = id;
                    }
                }
                return;
            }
        }
        catch(e:Dynamic) { trace('[ModScriptManager] Error leyendo meta.json: $e'); }
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  CARGA DE SCRIPTS DE EVENTO
    //  custom_events/<NombreEvento>.lua  →  ID = "event_<NombreEvento>"
    //  Si usedEvents es null o vacío, carga TODOS los scripts encontrados.
    // ─────────────────────────────────────────────────────────────────────────

    public static function loadEventScripts(?usedEvents:Array<String>):Void
    {
        var folders:Array<String> = [];
        var activeMod2 = chimera.backend.ModContext.activeModDir;
        if (activeMod2 != null && activeMod2.length > 0)
        {
            folders.push(Mods.getModsFolder() + activeMod2 + '/custom_events/');
            folders.push(Mods.getModsFolder() + activeMod2 + '/events/');
        }
        folders.push(Paths.getPreloadPath('custom_events/'));
        folders.push(Paths.getPreloadPath('events/'));

        // Ronda 118: como Psych, solo los eventos que el chart usa. Lista vacía = ninguno (antes cargaba TODOS:
        // Pibby FIGHT-BACK sin eventos cargaba ~780 scripts, entre ellos "defeat script.lua" = muerte al 1er fallo).
        // null sigue significando "todos" para llamadas externas.
        if (usedEvents != null && usedEvents.length == 0) return;
        var shouldFilter = (usedEvents != null && usedEvents.length > 0);

        for (folder in folders)
        {
            if (folder == null || !FileSystem.exists(folder)) continue;
            try
            {
                for (file in FileSystem.readDirectory(folder))
                {
                    var isLua = file.endsWith(".lua");
                    var isHx  = file.endsWith(".hx");
                    if (!isLua && !isHx) continue;

                    var name = file.substr(0, file.length - (isLua ? 4 : 3));

                    // Si se debe filtrar y el nombre no está en la lista, saltar
                    if (shouldFilter && !_listContainsCaseInsensitive(usedEvents, name)) continue;

                    var id = "event_" + HScriptManager.sanitizeScriptId(name);

                    if (!HScriptManager.instance.isActive(id))
                    {
                        HScriptManager.instance.loadScript(id, folder + file);
                        trace('[ModScriptManager] Event script cargado: $id ($name)');
                    }
                }
            }
            catch(e:Dynamic) { trace('[ModScriptManager] Error cargando events de $folder: $e'); }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  CARGA DE SCRIPTS DE TIPO DE NOTA
    //  custom_notetypes/<TipoDeNota>.lua  →  ID = "notetype_<TipoDeNota>"
    //  Si usedNoteTypes es null o vacío, carga TODOS los scripts encontrados.
    // ─────────────────────────────────────────────────────────────────────────

    public static function loadNoteTypeScripts(?usedNoteTypes:Array<String>):Void
    {
        var folders:Array<String> = [];
        var activeMod3 = chimera.backend.ModContext.activeModDir;
        if (activeMod3 != null && activeMod3.length > 0)
        {
            folders.push(Mods.getModsFolder() + activeMod3 + '/custom_notetypes/');
            folders.push(Mods.getModsFolder() + activeMod3 + '/notetypes/');
        }
        folders.push(Paths.getPreloadPath('custom_notetypes/'));
        folders.push(Paths.getPreloadPath('notetypes/'));

        // Ronda 118: lista vacía = el chart no usa tipos custom -> no cargar ninguno (Psych).
        if (usedNoteTypes != null && usedNoteTypes.length == 0) return;
        var shouldFilter = (usedNoteTypes != null && usedNoteTypes.length > 0);

        for (folder in folders)
        {
            if (folder == null || !FileSystem.exists(folder)) continue;
            try
            {
                for (file in FileSystem.readDirectory(folder))
                {
                    var isLua = file.endsWith(".lua");
                    var isHx  = file.endsWith(".hx");
                    if (!isLua && !isHx) continue;

                    var name = file.substr(0, file.length - (isLua ? 4 : 3));

                    if (shouldFilter && !_listContainsCaseInsensitive(usedNoteTypes, name)) continue;

                    var id = "notetype_" + HScriptManager.sanitizeScriptId(name);

                    if (!HScriptManager.instance.isActive(id))
                    {
                        HScriptManager.instance.loadScript(id, folder + file);
                        trace('[ModScriptManager] NoteType script cargado: $id ($name)');
                    }
                }
            }
            catch(e:Dynamic) { trace('[ModScriptManager] Error cargando notetypes de $folder: $e'); }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  CARGA DE SCRIPTS GLOBALES DEL MOD  (scripts/*.lua)
    // ─────────────────────────────────────────────────────────────────────────

    /** Mods con "runsGlobally": true en pack.json (criterio de Psych Mods.getGlobalMods). */
    static function _getRunsGloballyMods():Array<String>
    {
        var result:Array<String> = [];
        try
        {
            for (mod in Mods.getModsList())
            {
                var packPath = Mods.getModsFolder() + mod + '/pack.json';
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
        return result;
    }

    public static function loadModScripts():Void
    {
        // CRÍTICO: bug real definitivo confirmado — antes esto iteraba
        // TODOS los mods instalados en mods/ (Mods.getModsList()), sin
        // ningún filtro real por mod activo, cargando scripts de
        // CUALQUIER mod presente en la carpeta sin importar cuál esté
        // realmente jugándose (patrón real de bug completamente
        // distinto y no relacionado al ya corregido en ModContext/
        // LoadingState.buildFolderList). Pedido explícito del usuario:
        // durante gameplay real, solo debe cargar scripts/utilidades
        // del mod y canción actual — nunca de otros mods, aunque estén
        // habilitados/instalados.
        var folders:Array<String> = [];
        var activeMod = chimera.backend.ModContext.activeModDir;
        if (activeMod != null && activeMod.length > 0)
            folders.push(Mods.getModsFolder() + activeMod + '/scripts/');
        folders.push(Paths.getPreloadPath('scripts/'));
        // Ronda 44 (bug real reportado: texto de canción de OTRO mod -- scripts/timeBar.lua de
        // voidmatt/fanchartlar2 -- apareciendo en una canción de PR): Paths.modFolderPath('scripts/')
        // sin mod global caía a Mods.getModsList() y devolvía la carpeta scripts/ del PRIMER mod
        // instalado que la tuviera, cargando scripts ajenos. Psych real (directoriesWithFile) solo
        // carga: mods/scripts/ (raíz), el mod actual y los mods con "runsGlobally": true.
        folders.push(Mods.getModsFolder() + 'scripts/');
        for (gm in Mods.getRunsGloballyMods())
            if (gm != activeMod) folders.push(Mods.getModsFolder() + gm + '/scripts/');

        for (folder in folders)
        {
            if (folder == null || !FileSystem.exists(folder)) continue;
            try
            {
                for (file in FileSystem.readDirectory(folder))
                {
                    var isLua = file.endsWith(".lua");
                    var isHx  = file.endsWith(".hx");
                    if (!isLua && !isHx) continue;

                    var name = file.substr(0, file.length - (isLua ? 4 : 3));
                    var id   = "mod_" + HScriptManager.sanitizeScriptId(name);

                    if (HScriptManager.instance.isActive(id)) continue;
                    HScriptManager.instance.loadScript(id, folder + file);
                }
            }
            catch(e:Dynamic) { trace('[ModScriptManager] Error cargando mod scripts de $folder: $e'); }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  CALLBACKS — se llaman desde PlayState
    // ─────────────────────────────────────────────────────────────────────────

    // Ronda 54: onUpdate al inicio del frame y onUpdatePost al FINAL (updateScriptsPost), como Psych:
    // onUpdatePost ve notas/strums/cámara ya actualizados (modcharts que reposicionan notas ahí
    // antes eran pisados por updateNotes). Una sola lista y un solo array de args por pasada.
    // Con F10 activo, HScriptManager.call mide cada script.
    public static function updateScripts(elapsed:Float):Void
    {
        callUpdatePass("onUpdate", elapsed);
    }

    public static function updateScriptsPost(elapsed:Float):Void
    {
        callUpdatePass("onUpdatePost", elapsed);
    }

    static function callUpdatePass(funcName:String, elapsed:Float):Void
    {
        // Ronda 55e: lista compartida (sin armar un Array nuevo por pase y por frame).
        var ids = HScriptManager.instance.getActiveScriptsShared();
        var args:Array<Dynamic> = [elapsed];
        for (id in ids) HScriptManager.instance.call(id, funcName, args);
    }

    public static function callSongEvent(funcName:String, args:Array<Dynamic>):Void
    {
        // onSongStart (y en general los eventos de ciclo de vida de la
        // canción) deben llegar a TODOS los scripts activos, no solo a
        // los de prefijo "song_" — mods reales usan onSongStart en
        // eventos custom (event_*) y note types (notetype_*) para
        // inicializar estado que luego onUpdate necesita (ej.
        // shakey_arrows.lua guarda la posición inicial de los strums en
        // onSongStart; sin este fix, ese array nunca se llenaba y
        // onUpdate crasheaba indexando un array vacío).
        for (id in HScriptManager.instance.getActiveScriptsShared())
            HScriptManager.instance.call(id, funcName, args);
    }

    public static function callNoteTypeEvent(noteType:String, funcName:String, ?args:Array<Dynamic>):Dynamic
    {
        if (noteType == null || noteType.length == 0) return null;
        var id = "notetype_" + HScriptManager.sanitizeScriptId(noteType);
        if (!HScriptManager.instance.isActive(id)) return null;
        return HScriptManager.instance.call(id, funcName, args != null ? args : []);
    }

    public static function hasNoteTypeScript(noteType:String):Bool
    {
        if (noteType == null || noteType.length == 0) return false;
        return HScriptManager.instance.isActive("notetype_" + HScriptManager.sanitizeScriptId(noteType));
    }

    public static function onNoteSpawn(noteType:String, noteData:Int, strumTime:Float, mustPress:Bool):Void
        callNoteTypeEvent(noteType, "onSpawn",    [noteData, strumTime, mustPress]);

    public static function onNoteHit(noteType:String, noteData:Int, strumTime:Float, rating:String):Void
        callNoteTypeEvent(noteType, "onNoteHit",  [noteData, strumTime, rating]);

    public static function onNoteMiss(noteType:String, noteData:Int, strumTime:Float):Void
        callNoteTypeEvent(noteType, "onNoteMiss", [noteData, strumTime]);

    // Ronda 55e: callSongEvent ya llega a TODOS los scripts; el bucle extra duplicaba la llamada en
    // los que no son song_ (sin uso actual: PlayState despacha beat/step por otro camino).
    public static function onBeatHit(beat:Int):Void
        callSongEvent("onBeatHit", [beat]);

    public static function onStepHit(step:Int):Void
        callSongEvent("onStepHit", [step]);

    // Ronda 54: UNA llamada onEvent(name, v1, v2) por script y por evento, como Psych
    // (callOnScripts('onEvent', ...)). Antes: event_<name> la recibía 3 veces (EventSystem +
    // callSongEvent + callEvent) + onEventPushed 2 veces, y song_/mod_ 2 veces -> eventos que
    // alternan/cuentan (flip, count, toggles) se aplicaban de más.
    // event_<name> ya la recibió en EventSystem.callEventScript (necesario para Function_Stop).
    // Scripts HScript reciben además el objeto de Codename (onEvent(e) con e.event.name/params).
    public static function onEvent(name:String, value1:String, value2:String, ?params:Array<String>):Void
    {
        var mgr = HScriptManager.instance;
        var eventId = "event_" + EventSystem.sanitizeEventName(name);
        var psychArgs:Array<Dynamic> = [name, value1, value2];
        var realParams = params != null ? params : [value1, value2];
        var codenameArgs:Array<Dynamic> = [{ event: { name: name, params: realParams } }];
        for (id in mgr.getActiveScriptsShared())
        {
            if (id != eventId) mgr.call(id, "onEvent", psychArgs);
            if (mgr.hasHScript(id)) mgr.callHx(id, "onEvent", codenameArgs); // 55f: solo la mitad .hx (id doble .lua+.hx incluido)
        }
    }

    public static function onDestroy():Void
    {
        for (id in HScriptManager.instance.getActiveScripts())
            HScriptManager.instance.call(id, "onDestroy", HScriptManager.EMPTY_ARGS);
    }

    public static function unloadSongScript():Void
    {
        for (id in HScriptManager.instance.getActiveScripts())
            if (id.startsWith("song_")) HScriptManager.instance.unloadScript(id);
        songScriptId = "";
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  Helpers
    // ─────────────────────────────────────────────────────────────────────────

    static function _listContainsCaseInsensitive(list:Array<String>, value:String):Bool
    {
        if (list == null) return false;
        var v = value.toLowerCase();
        for (item in list)
            if (item.toLowerCase() == v) return true;
        return false;
    }
}