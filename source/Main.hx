package;

import chimera.backend.ClientPrefs;
import chimera.backend.CrashHandler;
import chimera.backend.Mods;
import chimera.backend.AudioManager;
import chimera.states.SplashState;

import flixel.FlxG;
import flixel.FlxGame;
import flixel.FlxState;
import openfl.display.Sprite;
import openfl.display.StageAlign;
import openfl.display.StageScaleMode;
import openfl.events.Event;
import openfl.Lib;

class Main extends Sprite
{
    var gameWidth:Int = 1280;
    var gameHeight:Int = 720;
    var initialState:Class<FlxState> = SplashState;
    var skipSplash:Bool = true;
    var startFullscreen:Bool = false;
    
    public static var engineVersion:String = "1.0.0";
    public static var engineName:String = "Chimera Engine";
    public static var fpsCounter:chimera.ui.FPSCounter;
    public static var fpsVar:chimera.ui.FPSCounter; // Ronda 160: nombre de Psych (Main.fpsVar)
    static var volumeSaveTimer:Float = 0;

    public function new()
    {
        super();
        addEventListener(Event.ADDED_TO_STAGE, init);
    }

    /**
     * Rate-limit global real de trace() — sin esto, cualquier warning que
     * se repita muchas veces por segundo (confirmado real con: errores
     * de scripts Lua, el watchdog de audio, y ahora warnings internos de
     * Flixel como "Could not create animation" disparados por scripts
     * que reproducen animaciones con nombres que no coinciden con ningún
     * frame real del atlas) genera suficiente trabajo de formateo de
     * string + I/O de consola como para causar lag real, incluso sin
     * llegar a ningún crash. FlxG.log.warn() internamente llama trace(),
     * así que interceptar acá cubre TODOS los orígenes de una sola vez,
     * no solo los nuestros.
     *
     * Cada mensaje único (por texto exacto) se muestra hasta
     * MAX_TRACE_REPEATS veces; después queda silenciado por el resto de
     * la sesión, con un único aviso final.
     */
    static var traceRepeatCounts:Map<String, Int> = new Map();
    static inline var MAX_TRACE_REPEATS:Int = 5;
    static var originalTrace:Dynamic->haxe.PosInfos->Void;

    function installTraceRateLimit():Void
    {
        originalTrace = haxe.Log.trace;
        haxe.Log.trace = function(v:Dynamic, ?pos:haxe.PosInfos):Void
        {
            var msg = Std.string(v);
            var count = (traceRepeatCounts.exists(msg) ? traceRepeatCounts.get(msg) : 0) + 1;
            traceRepeatCounts.set(msg, count);

            if (count <= MAX_TRACE_REPEATS)
            {
                originalTrace(v, pos);
                if (count == MAX_TRACE_REPEATS)
                    originalTrace('(mensaje anterior repetido $MAX_TRACE_REPEATS veces — silenciando futuras apariciones idénticas)', pos);
            }
            // Por encima del límite: se descarta en silencio, sin ni
            // siquiera el costo de formatear/imprimir el mensaje.
        };
    }

    private function init(?e:Event):Void
    {
        if (hasEventListener(Event.ADDED_TO_STAGE))
            removeEventListener(Event.ADDED_TO_STAGE, init);

        #if windows
        CrashHandler.init();
        #end

        installTraceRateLimit();

        // Ronda 92: el save por defecto de Flixel (FlxG.initSave dentro de new FlxGame) y el legacy "flixel"
        // se validan antes; un .sol ilegible crasheaba el arranque sin reporte (ver SafeSave).
        try
        {
            var fileName:String = stage.application.meta["file"];
            chimera.backend.SafeSave.sanitize(fileName);
            chimera.backend.SafeSave.sanitize("flixel");
        }
        catch (e:Dynamic) {}

        ClientPrefs.loadDefaultKeys();
        ClientPrefs.loadPrefs();
        Mods.loadTopMod();
        AudioManager.init();

        stage.align = StageAlign.TOP_LEFT;
        stage.scaleMode = StageScaleMode.NO_SCALE;
        
        var game = new FlxGame(
            gameWidth,
            gameHeight,
            initialState,
            1000, 
            1000, 
            skipSplash,
            startFullscreen
        );
        // Bandeja de volumen propia (sin beep); FlxGame la instancia al entrar al stage.
        @:privateAccess game._customSoundTray = chimera.ui.VolumeTray;
        addChild(game);
        // Ronda 117: Opciones -> Mejoras (color de pantalla + EQ de audio).
        try chimera.backend.Enhancements.init() catch (e:Dynamic) trace('[Main] Enhancements.init: $e');

        // Ronda 75: contador de FPS persistente (Opciones -> Mostrar FPS).
        fpsCounter = new chimera.ui.FPSCounter(10, 3);
        addChild(fpsCounter);
        fpsVar = fpsCounter;

        FlxG.fixedTimestep = false;
        FlxG.autoPause = false;
        FlxG.camera.antialiasing = true;
        FlxG.camera.pixelPerfectRender = false;

        // Manejador global de teclas de volumen (con protección)
        FlxG.signals.preUpdate.add(function() {
            try {
                if (FlxG.keys == null) return;
                if (FlxG.keys.justPressed.PLUS) {
                    AudioManager.changeMasterVolume(AudioManager.volumeStep);
                    volumeSaveTimer = 1.0;
                } else if (FlxG.keys.justPressed.MINUS) {
                    AudioManager.changeMasterVolume(-AudioManager.volumeStep);
                    volumeSaveTimer = 1.0;
                }
                // Ronda 75: guardar el volumen 1 s después del último +/- (antes se perdía al cerrar el juego).
                if (volumeSaveTimer > 0)
                {
                    volumeSaveTimer -= FlxG.elapsed;
                    if (volumeSaveTimer <= 0) ClientPrefs.saveSettings();
                }
            } catch (e:Dynamic) {
                // Silenciar errores en el manejador de teclas
            }
        });

        #if DISCORD_ALLOWED
        // RunCallbacks() ahora corre en un Thread propio dentro de
        // DiscordClient (patrón real de Psych, más robusto que engancharlo
        // al framerate del juego vía preUpdate) — no requiere ningún hook
        // acá, DiscordClient.prepare() ya lo arranca en Init.hx.
        #end

        FlxG.signals.preStateSwitch.add(onPreStateSwitch);
    }

    private function onPreStateSwitch():Void {}
}