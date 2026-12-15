package chimera.backend;

import flixel.FlxG;
import flixel.input.keyboard.FlxKey;
import flixel.util.FlxSave;

class ClientPrefs
{
    public static var downScroll:Bool = false;

    // Valores originales de las prefs que un script de mod cambia durante la canción (setPropertyFromClass,
    // setProperty('downscroll')). PlayState.destroy los restaura para no pisar la configuración del jugador.
    public static var scriptOverrides:Map<String, Dynamic> = new Map();
    public static function rememberScriptOverride(field:String):Void
    {
        if (field == null || scriptOverrides.exists(field)) return;
        try { scriptOverrides.set(field, Reflect.getProperty(ClientPrefs, field)); } catch (e:Dynamic) {}
    }
    public static function restoreScriptOverrides():Void
    {
        for (k in scriptOverrides.keys())
        {
            try { Reflect.setProperty(ClientPrefs, k, scriptOverrides.get(k)); }
            catch (e:Dynamic) { trace('[ClientPrefs] No se pudo restaurar "$k": $e'); }
        }
        scriptOverrides.clear();
    }
    public static var forceMania4K:Bool = false;
    public static var middlescroll:Bool = false;
    public static var showFPS:Bool = true;
    public static var flashing:Bool = true;
    public static var globalAntialiasing:Bool = true;
    // Campo de Psych: los scripts lo leen con getPropertyFromClass('ClientPrefs', 'healthBarAlpha').
    public static var healthBarAlpha:Float = 1.0;
    public static var practiceModeSaved:Bool = false;
    public static var botplaySaved:Bool = false;
    public static var noteSplashes:Bool = true;
    // Campo de Psych (data.comboStacking): solo se expone para getPropertyFromClass/setPropertyFromClass;
    // Chimera reutiliza su pool de popups.
    public static var comboStacking:Bool = true;
    public static var lowQuality:Bool = false;
    public static var scriptErrorsOnScreen:Bool = false;
    public static var shadersEnabled:Bool = true;
    public static var borderMirrorEnabled:Bool = false;
    public static var scoreZoom:Bool = true;
    public static var cameraZoomOnBeat:Bool = true;
    public static var bassZoomEnabled:Bool = true;
    public static var hiddenNotes:Bool = false;
    public static var suddenDeath:Bool = false;
    public static var mirrorMode:Bool = false;
    public static var modchartsEnabled:Bool = true;
    public static var noReset:Bool = false;
    public static var hideHud:Bool = false;
    public static var autoPause:Bool = true;
    public static var framerate:Int = 60;
    public static var frameCap:Int = 60;
    /** false: los scripts no pueden forzar pantalla completa ni el volumen general (F11 y el mezclador son del usuario). */
    public static var scriptsForceWindow:Bool = false;

    public static var camZoom:Float = 1.05;
    public static var camFollowSpeed:Float = 1.0;

    public static var noteOffset:Int = 0;
    public static var ratingOffset:Int = 0;
    public static var sickWindow:Int = 70;
    public static var goodWindow:Int = 120;
    public static var badWindow:Int = 165;
    public static var safeFrames:Float = 10;

    public static var controllerMode:Bool = false;
    public static var hitsoundVolume:Float = 0;
    public static var pauseMusic:String = "Tea Time";

    public static var gameplayShaders:Bool = true;
    public static var opponentStrums:Bool = true;
    public static var preciseKeyboard:Bool = false;
    public static var ghostTapping:Bool = true;
    public static var gpuCaching:Bool = false;
    public static var sharedGraphicsMemory:Bool = false;
    public static inline function useGpuCache():Bool
        return gpuCaching && !sharedGraphicsMemory && !lowQuality;
    public static var antialiasing:Bool = true;
    public static var discordRPC:Bool = true;
    public static var vsync:Bool = false;
    public static var fullscreen:Bool = false;
    public static var curBackground:String = "Blue";
    public static var noteStyle:String = "normal";
    public static var comboOffset:Array<Int> = [0, 0, 0, 0];

    public static var arrowHSV:Array<Array<Int>> = [
        [0, 0, 0],
        [0, 0, 0],
        [0, 0, 0],
        [0, 0, 0]
    ];
    public static var arrowRGB:Array<Array<Array<Int>>> = [
        [[101,57,156],[247,117,253],[255,255,255]],
        [[52,182,57],[0,255,77],[255,255,255]],
        [[37,182,201],[0,217,255],[255,255,255]],
        [[207,46,46],[255,0,0],[255,255,255]]
    ];
    public static var gameplaySettings:Map<String, Dynamic> = [
        "scrollspeed" => 1.0,
        "scrolltype" => "multiplicative",
        "songspeed" => 1.0,
        "healthgain" => 1.0,
        "healthloss" => 1.0,
        "instakill" => false,
        "practice" => false,
        "botplay" => false,
        "menuMusicVolume" => 1.0,
        "flashingLights" => true,
        "colorblindMode" => false,
        "shader" => ""
    ];
    public static var keyBinds:Map<String, Array<FlxKey>> = [
        "note_left" => [FlxKey.LEFT, FlxKey.A],
        "note_down" => [FlxKey.DOWN, FlxKey.S],
        "note_up" => [FlxKey.UP, FlxKey.W],
        "note_right" => [FlxKey.RIGHT, FlxKey.D],
        "ui_left" => [FlxKey.LEFT, FlxKey.A],
        "ui_down" => [FlxKey.DOWN, FlxKey.S],
        "ui_up" => [FlxKey.UP, FlxKey.W],
        "ui_right" => [FlxKey.RIGHT, FlxKey.D],
        "accept" => [FlxKey.ENTER, FlxKey.SPACE],
        "back" => [FlxKey.ESCAPE, FlxKey.BACKSPACE],
        "pause" => [FlxKey.ENTER, FlxKey.ESCAPE],
        "reset" => [FlxKey.R],
        "volume_mute" => [FlxKey.ZERO],
        "volume_up" => [FlxKey.PLUS],
        "volume_down" => [FlxKey.MINUS],
        "debug_1" => [FlxKey.SEVEN],
        "debug_2" => [FlxKey.EIGHT],
        "cheat" => [FlxKey.NINE]
    ];

    // multikeyBinds[keyCount] = una entrada por columna, cada una con 1-2 teclas. Layout propio por keyCount (5K-9K)
    // porque la posición óptima cambia con el número de columnas (columna 0 es D en 5K y A en 8K).
    public static var multikeyBinds:Map<Int, Array<Array<FlxKey>>> = [
        5 => [[FlxKey.D], [FlxKey.F], [FlxKey.J], [FlxKey.K], [FlxKey.L]],
        6 => [[FlxKey.S], [FlxKey.D], [FlxKey.F], [FlxKey.J], [FlxKey.K], [FlxKey.L]],
        7 => [[FlxKey.S], [FlxKey.D], [FlxKey.F], [FlxKey.SPACE], [FlxKey.J], [FlxKey.K], [FlxKey.L]],
        8 => [[FlxKey.A], [FlxKey.S], [FlxKey.D], [FlxKey.F], [FlxKey.H], [FlxKey.J], [FlxKey.K], [FlxKey.L]],
        9 => [[FlxKey.A], [FlxKey.S], [FlxKey.D], [FlxKey.F], [FlxKey.SPACE], [FlxKey.H], [FlxKey.J], [FlxKey.K], [FlxKey.L]]
    ];
    public static var defaultMultikeyBinds:Map<Int, Array<Array<FlxKey>>> = null;

    public static function loadDefaultMultikeyBinds():Void
    {
        if (defaultMultikeyBinds != null) return;
        defaultMultikeyBinds = new Map();
        for (kc in multikeyBinds.keys())
            defaultMultikeyBinds.set(kc, [for (col in multikeyBinds.get(kc)) col.copy()]);
    }

    public static function getMultikeyBind(keyCount:Int, col:Int):Array<FlxKey>
    {
        if (keyCount < 5 || keyCount > 9) return null;
        var set = multikeyBinds.get(keyCount);
        if (set != null && col >= 0 && col < set.length && set[col] != null && set[col].length > 0)
            return set[col];

        loadDefaultMultikeyBinds();
        var def = defaultMultikeyBinds.get(keyCount);
        if (def != null && col >= 0 && col < def.length) return def[col];
        return null;
    }

    public static function setMultikeyBind(keyCount:Int, col:Int, keys:Array<FlxKey>):Void
    {
        if (keyCount < 5 || keyCount > 9) return;
        var set = multikeyBinds.get(keyCount);
        if (set == null || col < 0 || col >= set.length) return;
        set[col] = keys;
    }

    public static function resetMultikeyBinds(keyCount:Int):Void
    {
        loadDefaultMultikeyBinds();
        if (keyCount < 5 || keyCount > 9) return;
        var def = defaultMultikeyBinds.get(keyCount);
        if (def != null) multikeyBinds.set(keyCount, [for (col in def) col.copy()]);
    }

    public static var defaultKeys:Map<String, Array<FlxKey>> = new Map();
    public static var save:FlxSave;
    public static var ratingPosition:String = "center";
    /** Calidad de rendimiento: "auto" (adaptativa), "full", "reduced", "minimal". */
    public static var qualityMode:String = "auto";
    #if windows
    public static var render720p:Bool = false;
    #end
    public static var lastFreeplaySongIndex:Int = 0;

    public static function loadDefaultKeys():Void
    {
        defaultKeys = new Map();
        for (key in keyBinds.keys())
            defaultKeys.set(key, keyBinds.get(key).copy());
    }

    public static var audioOutput:String = "";

    public static function loadPrefs():Void
    {
        save = new FlxSave();
        chimera.backend.SafeSave.bind(save, "chimera_settings");

        if (save.data.downScroll != null) downScroll = save.data.downScroll;
        if (save.data.practiceModeSaved != null) practiceModeSaved = save.data.practiceModeSaved;
        if (save.data.botplaySaved != null) botplaySaved = save.data.botplaySaved;
        if (save.data.middlescroll != null) middlescroll = save.data.middlescroll;
        if (save.data.showFPS != null) showFPS = save.data.showFPS;
        if (save.data.flashing != null) flashing = save.data.flashing;
        if (save.data.globalAntialiasing != null) globalAntialiasing = save.data.globalAntialiasing;
        if (save.data.noteSplashes != null) noteSplashes = save.data.noteSplashes;
        if (save.data.comboStacking != null) comboStacking = save.data.comboStacking;
        if (save.data.lowQuality != null) lowQuality = save.data.lowQuality;
        if (save.data.audioOffset != null) chimera.backend.Conductor.offset = save.data.audioOffset;
        if (save.data.scriptErrorsOnScreen != null) scriptErrorsOnScreen = save.data.scriptErrorsOnScreen;
        if (save.data.sharedGraphicsMemory != null) sharedGraphicsMemory = save.data.sharedGraphicsMemory;
        if (save.data.gpuCaching != null) gpuCaching = save.data.gpuCaching;
        if (save.data.shadersEnabled != null) shadersEnabled = save.data.shadersEnabled;
        if (save.data.borderMirrorEnabled != null) borderMirrorEnabled = save.data.borderMirrorEnabled;
        if (save.data.scoreZoom != null) scoreZoom = save.data.scoreZoom;
        if (save.data.cameraZoomOnBeat != null) cameraZoomOnBeat = save.data.cameraZoomOnBeat;
        if (save.data.bassZoomEnabled != null) bassZoomEnabled = save.data.bassZoomEnabled;
        if (save.data.hiddenNotes != null) hiddenNotes = save.data.hiddenNotes;
        if (save.data.suddenDeath != null) suddenDeath = save.data.suddenDeath;
        if (save.data.mirrorMode != null) mirrorMode = save.data.mirrorMode;
        if (save.data.modchartsEnabled != null) modchartsEnabled = save.data.modchartsEnabled;
        if (save.data.noReset != null) noReset = save.data.noReset;
        if (save.data.antialiasing != null) antialiasing = save.data.antialiasing;
        if (save.data.discordRPC != null) discordRPC = save.data.discordRPC;
        if (save.data.gameplayShaders != null) gameplayShaders = save.data.gameplayShaders;
        if (save.data.sickWindow != null) sickWindow = save.data.sickWindow;
        if (save.data.goodWindow != null) goodWindow = save.data.goodWindow;
        if (save.data.badWindow != null) badWindow = save.data.badWindow;
        if (save.data.controllerMode != null) controllerMode = save.data.controllerMode;
        if (save.data.curBackground != null) curBackground = save.data.curBackground;
        if (save.data.noteStyle != null) noteStyle = save.data.noteStyle;
        if (save.data.camZoom != null) camZoom = save.data.camZoom;
        if (save.data.camFollowSpeed != null) camFollowSpeed = save.data.camFollowSpeed;
        // FlxSave puede devolver una estructura distinta a un Array<T> tipado al deserializar: los arrays anidados
        // (comboOffset, arrowHSV, arrowRGB) se reconstruyen elemento a elemento.
        if (save.data.comboOffset != null)
        {
            try { comboOffset = [for (v in (save.data.comboOffset : Array<Dynamic>)) Std.int(v)]; }
            catch (e:Dynamic) {}
        }
        if (save.data.arrowHSV != null)
        {
            try { arrowHSV = [for (row in (save.data.arrowHSV : Array<Dynamic>)) [for (v in (row : Array<Dynamic>)) Std.int(v)]]; }
            catch (e:Dynamic) {}
        }
        if (save.data.arrowRGB != null)
        {
            try { arrowRGB = [for (dir in (save.data.arrowRGB : Array<Dynamic>)) [for (row in (dir : Array<Dynamic>)) [for (v in (row : Array<Dynamic>)) Std.int(v)]]]; }
            catch (e:Dynamic) {}
        }
        if (Std.isOfType(save.data.audioOutput, String)) audioOutput = save.data.audioOutput;
        if (save.data.masterVolume != null) {
            var v = Std.parseFloat(Std.string(save.data.masterVolume));
            if (!Math.isNaN(v)) AudioManager.masterVolume = v;
        }
        if (save.data.hideHud != null) hideHud = save.data.hideHud;
        if (save.data.autoPause != null) autoPause = save.data.autoPause;
        if (save.data.pauseMusic != null) pauseMusic = save.data.pauseMusic;
        if (save.data.ratingPosition != null) ratingPosition = save.data.ratingPosition;
        if (save.data.qualityMode != null) qualityMode = save.data.qualityMode;
        #if windows
        render720p = save.data.render720p == true;
        #end
        if (save.data.forceMania4K != null) forceMania4K = save.data.forceMania4K;
        if (save.data.lastFreeplaySongIndex != null) lastFreeplaySongIndex = save.data.lastFreeplaySongIndex;

        if (save.data.framerate != null) {
            var v = Std.parseInt(save.data.framerate);
            if (v != null) framerate = v;
        }
        if (save.data.scriptsForceWindow != null) scriptsForceWindow = save.data.scriptsForceWindow == true;
        if (save.data.frameCap != null) {
            var v = Std.parseInt(save.data.frameCap);
            if (v != null) frameCap = v;
        }
        if (save.data.noteOffset != null) {
            var v = Std.parseInt(save.data.noteOffset);
            if (v != null) noteOffset = v;
        }
        if (save.data.ratingOffset != null) {
            var v = Std.parseInt(save.data.ratingOffset);
            if (v != null) ratingOffset = v;
        }
        if (save.data.safeFrames != null) {
            var v = Std.parseFloat(save.data.safeFrames);
            if (!Math.isNaN(v)) safeFrames = v;
        }
        if (save.data.hitsoundVolume != null) {
            var v = Std.parseFloat(save.data.hitsoundVolume);
            if (!Math.isNaN(v)) hitsoundVolume = v;
        }

        if (save.data.opponentStrums != null) opponentStrums = save.data.opponentStrums;
        preciseKeyboard = save.data.preciseKeyboard == true;
        if (save.data.ghostTapping != null) ghostTapping = save.data.ghostTapping;
        if (save.data.vsync != null) vsync = save.data.vsync;
        if (save.data.fullscreen != null) fullscreen = save.data.fullscreen;

        if (save.data.gameplaySettings != null)
        {
            var settings:Dynamic = save.data.gameplaySettings;
            for (key in Reflect.fields(settings))
                gameplaySettings.set(key, Reflect.getProperty(settings, key));
        }

        if (save.data.keyBinds != null)
        {
            var obj:Dynamic = save.data.keyBinds;
            for (key in Reflect.fields(obj))
            {
                var val = Reflect.getProperty(obj, key);
                var keys:Array<FlxKey> = [];
                if (Std.isOfType(val, Array))
                {
                    var arr:Array<Dynamic> = cast val;
                    for (k in arr)
                    {
                        if (Std.isOfType(k, Int))
                            keys.push(cast k);
                        else if (Std.isOfType(k, String))
                        {
                            var parsed = Std.parseInt(k);
                            if (parsed != null) keys.push(parsed);
                        }
                    }
                }
                if (keys.length > 0)
                    keyBinds.set(key, keys);
            }
        }

        if (!defaultKeys.keys().hasNext())
            loadDefaultKeys();

        loadDefaultMultikeyBinds();
        if (save.data.multikeyBinds != null)
        {
            var mkObj:Dynamic = save.data.multikeyBinds;
            for (kcStr in Reflect.fields(mkObj))
            {
                var kc = Std.parseInt(kcStr);
                if (kc == null || kc < 5 || kc > 9) continue;

                var colsRaw:Array<Dynamic> = Reflect.getProperty(mkObj, kcStr);
                if (colsRaw == null) continue;

                var cols:Array<Array<FlxKey>> = [];
                for (colRaw in colsRaw)
                {
                    var keysArr:Array<Dynamic> = cast colRaw;
                    var keys:Array<FlxKey> = [];
                    for (k in keysArr)
                    {
                        if (Std.isOfType(k, Int)) keys.push(cast k);
                        else if (Std.isOfType(k, String))
                        {
                            var parsed = Std.parseInt(k);
                            if (parsed != null) keys.push(parsed);
                        }
                    }
                    cols.push(keys);
                }
                if (cols.length == kc) multikeyBinds.set(kc, cols);
            }
        }

        applyFullscreen();
        applyFramerate();
    }

    public static function saveSettings():Void
    {
        if (save == null)
        {
            save = new FlxSave();
            chimera.backend.SafeSave.bind(save, "chimera_settings");
        }

        save.data.downScroll = downScroll;
        save.data.practiceModeSaved = practiceModeSaved;
        save.data.botplaySaved = botplaySaved;
        save.data.middlescroll = middlescroll;
        save.data.showFPS = showFPS;
        save.data.flashing = flashing;
        save.data.globalAntialiasing = globalAntialiasing;
        save.data.noteSplashes = noteSplashes;
        save.data.comboStacking = comboStacking;
        save.data.lowQuality = lowQuality;
        save.data.audioOffset = chimera.backend.Conductor.offset;
        save.data.scriptErrorsOnScreen = scriptErrorsOnScreen;
        save.data.sharedGraphicsMemory = sharedGraphicsMemory;
        save.data.gpuCaching = gpuCaching;
        save.data.shadersEnabled = shadersEnabled;
        save.data.borderMirrorEnabled = borderMirrorEnabled;
        save.data.scoreZoom = scoreZoom;
        save.data.cameraZoomOnBeat = cameraZoomOnBeat;
        save.data.bassZoomEnabled = bassZoomEnabled;
        save.data.hiddenNotes = hiddenNotes;
        save.data.suddenDeath = suddenDeath;
        save.data.mirrorMode = mirrorMode;
        save.data.modchartsEnabled = modchartsEnabled;
        save.data.noReset = noReset;
        save.data.antialiasing = antialiasing;
        save.data.discordRPC = discordRPC;
        save.data.gameplayShaders = gameplayShaders;
        save.data.sickWindow = sickWindow;
        save.data.goodWindow = goodWindow;
        save.data.badWindow = badWindow;
        save.data.controllerMode = controllerMode;
        save.data.curBackground = curBackground;
        save.data.noteStyle = noteStyle;
        save.data.camZoom = camZoom;
        save.data.camFollowSpeed = camFollowSpeed;
        save.data.comboOffset = comboOffset;
        save.data.arrowHSV = arrowHSV;
        save.data.arrowRGB = arrowRGB;
        save.data.masterVolume = AudioManager.masterVolume;
        save.data.audioOutput = audioOutput;
        save.data.hideHud = hideHud;
        save.data.autoPause = autoPause;
        save.data.safeFrames = safeFrames;
        save.data.pauseMusic = pauseMusic;
        save.data.ratingPosition = ratingPosition;
        save.data.qualityMode = qualityMode;
        #if windows
        save.data.render720p = render720p;
        #end
        save.data.forceMania4K = forceMania4K;
        save.data.lastFreeplaySongIndex = lastFreeplaySongIndex;

        save.data.framerate = framerate;
        save.data.frameCap = frameCap;
        save.data.scriptsForceWindow = scriptsForceWindow;
        save.data.noteOffset = noteOffset;
        save.data.ratingOffset = ratingOffset;
        save.data.hitsoundVolume = hitsoundVolume;
        save.data.opponentStrums = opponentStrums;
        save.data.preciseKeyboard = preciseKeyboard;
        save.data.ghostTapping = ghostTapping;
        save.data.vsync = vsync;
        save.data.fullscreen = fullscreen;

        var settingsObj:Dynamic = {};
        for (key in gameplaySettings.keys())
            Reflect.setProperty(settingsObj, key, gameplaySettings.get(key));

        save.data.gameplaySettings = settingsObj;

        var keyBindsObj:Dynamic = {};
        for (key in keyBinds.keys())
            Reflect.setProperty(keyBindsObj, key, keyBinds.get(key));

        save.data.keyBinds = keyBindsObj;

        var multikeyBindsObj:Dynamic = {};
        for (kc in multikeyBinds.keys())
            Reflect.setProperty(multikeyBindsObj, Std.string(kc), multikeyBinds.get(kc));

        save.data.multikeyBinds = multikeyBindsObj;

        save.flush();
    }

    public static function getGameplaySetting(name:String, defaultValue:Dynamic = null):Dynamic
    {
        return gameplaySettings.exists(name) ? gameplaySettings.get(name) : defaultValue;
    }

    public static function setGameplaySetting(name:String, value:Dynamic):Void
    {
        gameplaySettings.set(name, value);
    }

    public static function resetKeys(all:Bool = false):Void
    {
        if (!defaultKeys.keys().hasNext()) loadDefaultKeys();

        if (all)
        {
            for (key in defaultKeys.keys())
                keyBinds.set(key, defaultKeys.get(key).copy());

            loadDefaultMultikeyBinds();
            for (kc in defaultMultikeyBinds.keys())
                resetMultikeyBinds(kc);
        }
    }

    public static function applyFramerate(maximum:Int = 0):Void
    {
        if (FlxG.game == null) return;

        var target = maximum > 0 ? Std.int(Math.min(framerate, maximum)) : framerate;
        // Subir: primero update; bajar: primero draw. Flixel avisa si updateFramerate queda por debajo de drawFramerate.
        if (target > FlxG.drawFramerate)
        {
            FlxG.updateFramerate = target;
            FlxG.drawFramerate = target;
        }
        else
        {
            FlxG.drawFramerate = target;
            FlxG.updateFramerate = target;
        }
    }

    public static function applyFullscreen():Void
    {
        if (FlxG.game == null) return;
        FlxG.fullscreen = fullscreen;
    }

    public static function toggleFullscreen():Void
    {
        fullscreen = !fullscreen;
        applyFullscreen();
        saveSettings();
    }
}
