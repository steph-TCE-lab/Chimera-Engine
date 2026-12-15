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
    public static var camMS(default, null):chimera.ui.CamMS;
    public static var fpsVar:chimera.ui.FPSCounter; // Nombre de Psych (Main.fpsVar)
    static var volumeSaveTimer:Float = 0;

    public function new()
    {
        super();
        addEventListener(Event.ADDED_TO_STAGE, init);
    }

    /**
     * Límite global de trace(): cada mensaje único se imprime hasta MAX_TRACE_REPEATS veces y luego se silencia.
     * FlxG.log.warn() llama a trace(), así que también cubre los warnings internos de Flixel.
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

        // Valida el save por defecto de Flixel (FlxG.initSave dentro de new FlxGame) y el legacy "flixel" antes de crear
        // el juego: un .sol ilegible crashea el arranque (ver SafeSave).
        try
        {
            var fileName:String = stage.application.meta["file"];
            chimera.backend.SafeSave.sanitize(fileName);
            chimera.backend.SafeSave.sanitize("flixel");
        }
        catch (e:Dynamic) {}

        ClientPrefs.loadDefaultKeys();
        ClientPrefs.loadPrefs();
        // Más espacio libre mínimo en el GC de hxcpp: las colecciones cuestan lo mismo pero ocurren menos veces.
        // No se aplica en Modo Memoria Baja.
        #if cpp
        if (!ClientPrefs.lowQuality) try cpp.vm.Gc.setMinimumFreeSpace(192 * 1024 * 1024) catch (e:Dynamic) {}
        #end
        Mods.loadTopMod();
        AudioManager.init();

        stage.align = StageAlign.TOP_LEFT;
        stage.scaleMode = StageScaleMode.NO_SCALE;
        #if windows
        chimera.backend.DesktopRenderResolution.install(stage);
        #end

        var game = new FlxGame(
            gameWidth,
            gameHeight,
            initialState,
            Std.int(Math.min(ClientPrefs.framerate, 120)),
            Std.int(Math.min(ClientPrefs.framerate, 120)),
            skipSplash,
            startFullscreen
        );
        // Bandeja de volumen propia (sin beep); FlxGame la instancia al entrar al stage.
        @:privateAccess game._customSoundTray = chimera.ui.VolumeTray;
        camMS = new chimera.ui.CamMS();
        camMS.addChild(game);
        addChild(camMS);
        #if (desktop && !web)
        try
        {
            var icon = lime.graphics.Image.fromFile("assets/images/chimeraIcon.png");
            if (icon != null && lime.app.Application.current != null && lime.app.Application.current.window != null)
                lime.app.Application.current.window.setIcon(icon);
        }
        catch (e:Dynamic) { trace('[Main] setIcon: $e'); }
        #end
        try chimera.backend.Enhancements.init(camMS) catch (e:Dynamic) trace('[Main] Enhancements.init: $e');

        // Como Main de Psych: el state Init (que lo llamaba) no se instancia nunca.
        #if DISCORD_ALLOWED
        if (ClientPrefs.discordRPC) try chimera.backend.DiscordClient.prepare() catch (e:Dynamic) trace('[Main] DiscordClient.prepare: $e');
        #end

        fpsCounter = new chimera.ui.FPSCounter(10, 3);
        addChild(fpsCounter);
        fpsVar = fpsCounter;

        FlxG.fixedTimestep = false;
        FlxG.autoPause = false;
        FlxG.camera.antialiasing = true;
        FlxG.camera.pixelPerfectRender = false;

        FlxG.sound.muteKeys = [];
        FlxG.sound.volumeDownKeys = [];
        FlxG.sound.volumeUpKeys = [];
        FlxG.signals.postUpdate.add(chimera.ui.PsychUIInputText.clearCapturedKey);
        FlxG.signals.preUpdate.add(function() {
            try {
                if (FlxG.keys == null) return;
                var input = Std.downcast(stage.focus, openfl.text.TextField);
                var typing = chimera.ui.PsychUIInputText.capturesKeyboard() || (input != null && input.type == openfl.text.TextFieldType.INPUT);
                if (!typing)
                {
                    if (FlxG.keys.justPressed.ZERO || FlxG.keys.justPressed.NUMPADZERO) FlxG.sound.toggleMuted();
                    else if (FlxG.keys.justPressed.PLUS || FlxG.keys.justPressed.NUMPADPLUS)
                    {
                        AudioManager.changeMasterVolume(AudioManager.volumeStep);
                        volumeSaveTimer = 1.0;
                    }
                    else if (FlxG.keys.justPressed.MINUS || FlxG.keys.justPressed.NUMPADMINUS)
                    {
                        AudioManager.changeMasterVolume(-AudioManager.volumeStep);
                        volumeSaveTimer = 1.0;
                    }
                }
                if (volumeSaveTimer > 0)
                {
                    volumeSaveTimer -= FlxG.elapsed;
                    if (volumeSaveTimer <= 0) ClientPrefs.saveSettings();
                }
            } catch (e:Dynamic) {
            }
        });

        #if DISCORD_ALLOWED
        // DiscordClient corre RunCallbacks() en un Thread propio (como Psych): no hace falta un hook aquí.
        #end

        FlxG.signals.preStateSwitch.add(onPreStateSwitch);
    }

    private function onPreStateSwitch():Void {}
}
