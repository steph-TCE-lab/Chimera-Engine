package chimera.backend;

import chimera.scripts.HScriptManager;
import sys.FileSystem;
import sys.io.File;
import haxe.Json;
using StringTools;

/**
 * IDs de script, mismo flujo que Psych: custom_notetypes/<X> -> "notetype_<X>", custom_events/<X> -> "event_<X>",
 * songs/<c>/script -> "song_<c>", scripts/<n> -> "mod_<n>". El nombre pasa por HScriptManager.sanitizeScriptId().
 */
class ModScriptManager
{
    public static var songScriptId:String = "";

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

                    // onCreate/onCreatePost se difieren: PlayState los dispara después de spawnCharacters().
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

        // Como Psych, solo los eventos que el chart usa: lista vacía = ninguno; null = todos (llamadas externas).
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
        var folders:Array<String> = [];
        var activeMod = chimera.backend.ModContext.activeModDir;
        if (activeMod != null && activeMod.length > 0)
            folders.push(Mods.getModsFolder() + activeMod + '/scripts/');
        folders.push(Paths.getPreloadPath('scripts/'));
        // Como Psych (directoriesWithFile): solo mods/scripts/ (raíz), el mod actual y los mods con "runsGlobally": true.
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

    // onUpdate al inicio del frame y onUpdatePost al final (updateScriptsPost), como Psych: onUpdatePost ve
    // notas/strums/cámara ya actualizados (modcharts que reposicionan notas ahí).
    // Tope de frecuencia de onUpdate/onUpdatePost (ClientPrefs.frameCap, 0 = sin tope). El render sigue a todos los FPS;
    // los scripts de Psych suman y lerpean "por frame" pensando en <= 240 FPS y a 500+ FPS exageran sus efectos.
    // Los frames intermedios acumulan elapsed: el script recibe el tiempo real transcurrido en cada llamada.
    static var scriptAccum:Float = 0;
    static var scriptTick:Bool = true;
    static var scriptTickElapsed:Float = 0;

    public static function updateScripts(elapsed:Float):Void
    {
        var cap = ClientPrefs.frameCap;
        scriptAccum += elapsed;
        // Margen de 0.5 ms: a 240 Hz sobre un monitor de 240 el frame de 4.16 ms no se pierde por redondeo.
        if (cap <= 0 || scriptAccum >= 1 / cap - 0.0005)
        {
            scriptTick = true;
            scriptTickElapsed = scriptAccum;
            scriptAccum = 0;
            callUpdatePass("onUpdate", scriptTickElapsed);
        }
        else scriptTick = false;
    }

    public static function updateScriptsPost(elapsed:Float):Void
    {
        if (scriptTick) callUpdatePass("onUpdatePost", scriptTickElapsed);
    }

    static function callUpdatePass(funcName:String, elapsed:Float):Void
    {
        var ids = HScriptManager.instance.getActiveScriptsShared();
        var args:Array<Dynamic> = [elapsed];
        for (id in ids) HScriptManager.instance.call(id, funcName, args);
    }

    public static function callSongEvent(funcName:String, args:Array<Dynamic>):Void
    {
        // Los eventos de ciclo de vida (onSongStart, etc.) llegan a todos los scripts activos, no solo a song_*:
        // event_* y notetype_* inicializan ahí estado que luego usa onUpdate.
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

    public static function onBeatHit(beat:Int):Void
        callSongEvent("onBeatHit", [beat]);

    public static function onStepHit(step:Int):Void
        callSongEvent("onStepHit", [step]);

    // Una llamada onEvent(name, v1, v2) por script, como Psych; event_<name> ya la recibió en EventSystem.callEventScript
    // (necesario para Function_Stop). HScript recibe además el objeto de Codename: onEvent(e), e.event.name/params.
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
            if (mgr.hasHScript(id) && !mgr.isCodenameStyle(id)) mgr.callHx(id, "onEvent", codenameArgs);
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

    static function _listContainsCaseInsensitive(list:Array<String>, value:String):Bool
    {
        if (list == null) return false;
        var v = value.toLowerCase();
        for (item in list)
            if (item.toLowerCase() == v) return true;
        return false;
    }
}
