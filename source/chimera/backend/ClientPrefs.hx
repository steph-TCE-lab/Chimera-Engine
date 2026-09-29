package chimera.backend;

import flixel.FlxG;
import flixel.input.keyboard.FlxKey;
import flixel.util.FlxSave;

class ClientPrefs
{
    public static var downScroll:Bool = false;

    // Ronda 98: valores originales de las prefs que cambió un script de mod durante la canción
    // (setPropertyFromClass('ClientPrefs', ...), setProperty('downscroll')). PlayState.destroy los
    // restaura: el mod ve el cambio en su canción pero no pisa la configuración del jugador
    // (Pibby: settings-mod.lua forzaba middleScroll y custom_events/downscroll.lua bajaba downScroll).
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
    // Fuerza TODOS los charts a 4K real, ignorando el mania/multikey
    // declarado por el propio chart — pedido explícito del usuario para
    // jugadores que prefieren jugar todo en 4K estándar, sin importar si
    // el mod original fue diseñado para 5K-9K.
    public static var forceMania4K:Bool = false;
    public static var middlescroll:Bool = false;
    public static var showFPS:Bool = true;
    public static var flashing:Bool = true;
    public static var globalAntialiasing:Bool = true;
    // CRÍTICO: gap real confirmado con evidencia directa (Cinematics.lua
    // real, script muy popular y ampliamente usado en la comunidad de
    // Psych — "getPropertyFromClass('ClientPrefs', 'healthBarAlpha')"
    // fallaría siempre al no existir este campo, rompiendo el cálculo
    // de opacidad real de la barra de vida durante cinemáticas).
    public static var healthBarAlpha:Float = 1.0;
    // CRÍTICO: persistencia real de práctica/botplay — pedido explícito
    // del usuario ("agrega que botplay y practica se guarden si estan
    // activos o no"). Mismo patrón real ya usado para downScroll.
    public static var practiceModeSaved:Bool = false;
    public static var botplaySaved:Bool = false;
    public static var noteSplashes:Bool = true;
    // Sesión 11: campo de Psych ("data.comboStacking"); Chimera reutiliza su pool de popups, así que solo
    // se expone para que getPropertyFromClass/setPropertyFromClass de los mods no devuelvan nil.
    public static var comboStacking:Bool = true;
    public static var lowQuality:Bool = false;
    // Muestra errores de script (Lua/HScript) directamente en pantalla
    // además de en consola — útil probando mods sin tener la consola
    // abierta. Desactivado por defecto para no ensuciar la pantalla de
    // un usuario normal que no está desarrollando/probando mods.
    public static var scriptErrorsOnScreen:Bool = false;
    public static var shadersEnabled:Bool = true;
    public static var scoreZoom:Bool = true;
    public static var cameraZoomOnBeat:Bool = true;
    public static var bassZoomEnabled:Bool = true;
    // NOTA: "noFailMode" real fue quitado — confirmado redundante con
    // PlayState.practiceMode ya existente (ambos logran el mismo
    // resultado real: nunca game over por salud), pedido explícito del
    // usuario tras notar la duplicación funcional.
    // Modificadores reales de juego adicionales — pedido explícito del
    // usuario (Hidden/Sudden/Mirror). Todos leídos en hot path
    // (updateNotes/spawnStrums), campos directos reales por rendimiento.
    public static var hiddenNotes:Bool = false;
    public static var suddenDeath:Bool = false;
    public static var mirrorMode:Bool = false;
    // Sistema real de "Modcharts avanzados" — pedido explícito.
    // Confirmado con evidencia real (modchart.disabledhx) que Psych usa
    // "ClientPrefs.data.modcharts" para esto; nuestra convención real es
    // un campo directo, siguiendo el resto de flags de gameplay ya
    // existentes en este archivo.
    public static var modchartsEnabled:Bool = true;
    public static var noReset:Bool = false;
    public static var hideHud:Bool = false;
    public static var autoPause:Bool = true;
    public static var framerate:Int = 60;
    public static var frameCap:Int = 240;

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
    public static var ghostTapping:Bool = true;
    public static var gpuCaching:Bool = false;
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

    // ────────────────────────────────────────────────────────────
    //  MULTIKEY (5K-9K): un layout de teclas DISTINTO por keyCount,
    //  ya que la posición física óptima cambia según cuántas columnas
    //  haya (ej. columna 0 es "D" en 5K pero "A" en 8K). Basado en el
    //  estándar real usado por mods multikey de Funkin' (osu!mania-style).
    //  Formato: multikeyBinds[keyCount] = Array<Array<FlxKey>> (una
    //  entrada por columna, cada una con 1-2 teclas posibles).
    // ────────────────────────────────────────────────────────────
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

    /**
     * Devuelve las teclas asignadas a la columna `col` (0-indexed) para un
     * chart de `keyCount` teclas. Para keyCount<=4 devuelve null — ese caso
     * lo maneja el bind legacy note_left/down/up/right directamente.
     */
    public static function getMultikeyBind(keyCount:Int, col:Int):Array<FlxKey>
    {
        if (keyCount < 5 || keyCount > 9) return null;
        var set = multikeyBinds.get(keyCount);
        if (set != null && col >= 0 && col < set.length && set[col] != null && set[col].length > 0)
            return set[col];

        // Fallback: la columna pedida no tiene bind válido en el set
        // actual (guardado corrupto/incompleto de una versión anterior) —
        // usar el default de esa columna en vez de dejar el carril mudo.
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
    public static var windowWidth:Int = 1280;
    public static var windowHeight:Int = 720;
    public static var ratingPosition:String = "center";
    /** Ronda 151: calidad de rendimiento: "auto" (adaptativa), "full", "reduced", "minimal". */
    public static var qualityMode:String = "auto";
    // Recuerda el índice real de la última canción seleccionada en
    // Freeplay/History — pedido explícito del usuario: al entrar a una
    // canción y volver, el cursor debería quedar en esa misma posición
    // en vez de reiniciar siempre a la primera canción de la lista.
    public static var lastFreeplaySongIndex:Int = 0;

    public static function loadDefaultKeys():Void
    {
        defaultKeys = new Map();
        for (key in keyBinds.keys())
            defaultKeys.set(key, keyBinds.get(key).copy());
    }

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
        if (save.data.gpuCaching != null) gpuCaching = save.data.gpuCaching;
        if (save.data.shadersEnabled != null) shadersEnabled = save.data.shadersEnabled;
        if (save.data.scoreZoom != null) scoreZoom = save.data.scoreZoom;
        if (save.data.cameraZoomOnBeat != null) cameraZoomOnBeat = save.data.cameraZoomOnBeat;
        if (save.data.bassZoomEnabled != null) bassZoomEnabled = save.data.bassZoomEnabled;
        if (save.data.hiddenNotes != null) hiddenNotes = save.data.hiddenNotes;
        if (save.data.suddenDeath != null) suddenDeath = save.data.suddenDeath;
        if (save.data.mirrorMode != null) mirrorMode = save.data.mirrorMode;
        if (save.data.modchartsEnabled != null) modchartsEnabled = save.data.modchartsEnabled;
        if (save.data.noReset != null) noReset = save.data.noReset;
        // CRÍTICO: 14 campos reales genuinos confirmados con análisis
        // sistemático completo (comparando TODOS los campos declarados
        // en ClientPrefs contra saveSettings()) — nunca se cargaban ni
        // guardaban, pedido explícito del usuario tras notar que
        // "algunas configuraciones no se guardan".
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
        // Arrays anidados reales (comboOffset, arrowHSV, arrowRGB) — se
        // reconstruyen explícitamente desde el objeto real guardado,
        // ya que FlxSave puede devolver una estructura real distinta a
        // un Array<T> tipado directo tras la deserialización.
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
        if (save.data.masterVolume != null) {
            var v = Std.parseFloat(Std.string(save.data.masterVolume)); // Ronda 75: se guarda como Float, no String
            if (!Math.isNaN(v)) AudioManager.masterVolume = v;
        }
        if (save.data.hideHud != null) hideHud = save.data.hideHud;
        if (save.data.autoPause != null) autoPause = save.data.autoPause;
        if (save.data.pauseMusic != null) pauseMusic = save.data.pauseMusic;
        if (save.data.ratingPosition != null) ratingPosition = save.data.ratingPosition;
        if (save.data.qualityMode != null) qualityMode = save.data.qualityMode;
        if (save.data.forceMania4K != null) forceMania4K = save.data.forceMania4K;
        if (save.data.lastFreeplaySongIndex != null) lastFreeplaySongIndex = save.data.lastFreeplaySongIndex;

        if (save.data.windowWidth != null) {
            var v = Std.parseInt(save.data.windowWidth);
            if (v != null) windowWidth = v;
        }
        if (save.data.windowHeight != null) {
            var v = Std.parseInt(save.data.windowHeight);
            if (v != null) windowHeight = v;
        }
        if (save.data.framerate != null) {
            var v = Std.parseInt(save.data.framerate);
            if (v != null) framerate = v;
        }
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
                // Solo se acepta el set guardado si trae EXACTAMENTE
                // kc columnas — un guardado parcial/corrupto (ej. de una
                // versión anterior con menos columnas) dejaría las
                // columnas faltantes sin ninguna tecla asignada, haciendo
                // que esos carriles nunca respondan al input. En ese caso
                // se conserva el default ya cargado por
                // loadDefaultMultikeyBinds() en vez de un set incompleto.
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
        save.data.gpuCaching = gpuCaching;
        save.data.shadersEnabled = shadersEnabled;
        save.data.scoreZoom = scoreZoom;
        save.data.cameraZoomOnBeat = cameraZoomOnBeat;
        save.data.bassZoomEnabled = bassZoomEnabled;
        save.data.hiddenNotes = hiddenNotes;
        save.data.suddenDeath = suddenDeath;
        save.data.mirrorMode = mirrorMode;
        save.data.modchartsEnabled = modchartsEnabled;
        save.data.noReset = noReset;
        // Mismos 14 campos reales — ver comentario completo en la
        // función de carga correspondiente.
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
        save.data.hideHud = hideHud;
        save.data.autoPause = autoPause;
        save.data.safeFrames = safeFrames;
        save.data.pauseMusic = pauseMusic;
        save.data.ratingPosition = ratingPosition;
        save.data.qualityMode = qualityMode;
        save.data.forceMania4K = forceMania4K;
        save.data.lastFreeplaySongIndex = lastFreeplaySongIndex;

        if (FlxG.stage != null && FlxG.stage.window != null)
        {
            windowWidth = FlxG.stage.window.width;
            windowHeight = FlxG.stage.window.height;
        }
        
        save.data.windowWidth = windowWidth;
        save.data.windowHeight = windowHeight;
        save.data.framerate = framerate;
        save.data.frameCap = frameCap;
        save.data.noteOffset = noteOffset;
        save.data.ratingOffset = ratingOffset;
        save.data.hitsoundVolume = hitsoundVolume;
        save.data.opponentStrums = opponentStrums;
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

    // CRÍTICO: setGameplaySetting real público — necesario para el fix
    // de compatibilidad real con mods que escriben healthGain/
    // healthLoss (y otros ajustes de gameplay) EN RUNTIME, no solo los
    // leen. Confirmado con evidencia directa real (The_OG_Funkin_UI_1.lua,
    // script muy popular de la comunidad de Psych, múltiples
    // colaboradores conocidos): "setProperty('healthGain', 0.85)" real
    // nunca tenía efecto en nuestro motor, porque no existía forma real
    // de escribir en gameplaySettings desde un script.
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

    public static function applyFramerate():Void
    {
        if (FlxG.game == null) return;
        
        // Ronda 107: subir -> primero update; bajar -> primero draw (si no, Flixel avisa
        // "the update framerate shouldn't be smaller than the draw framerate").
        if (framerate > FlxG.drawFramerate)
        {
            FlxG.updateFramerate = framerate;
            FlxG.drawFramerate = framerate;
        }
        else
        {
            FlxG.drawFramerate = framerate;
            FlxG.updateFramerate = framerate;
        }
    }

    public static function applyFullscreen():Void
    {
        if (FlxG.game == null) return;
        
        FlxG.fullscreen = fullscreen;
        if (fullscreen)
        {
            try
            {
                var display = lime.system.System.getDisplay(0);
                if (display != null)
                {
                    var w = display.bounds.width;
                    var h = display.bounds.height;
                    if (w > 0 && h > 0)
                        FlxG.resizeWindow(Std.int(w), Std.int(h));
                }
            }
            catch (e:Dynamic) {}
        }
        else
        {
            if (windowWidth > 0 && windowHeight > 0)
                FlxG.resizeWindow(windowWidth, windowHeight);
            else
                FlxG.resizeWindow(1280, 720);
        }
    }

    public static function toggleFullscreen():Void
    {
        fullscreen = !fullscreen;
        applyFullscreen();
        saveSettings();
    }
}