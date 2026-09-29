package chimera.cutscenes;

import flixel.FlxBasic;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.util.FlxSort;
import flixel.util.FlxDestroyUtil;
import flixel.util.FlxColor;
import flixel.math.FlxMath;
import flixel.addons.display.FlxPieDial;
import chimera.backend.Paths;
import chimera.backend.Controls;
import chimera.states.PlayState;

typedef CutsceneEvent = {
    var time:Float;
    var func:Void->Void;
}

/**
 * Manejador genérico de cutscenes con eventos temporizados (mostrar un
 * sprite en el segundo 2, reproducir un sonido en el 4.5, etc.) y soporte
 * de "mantener para saltear" con un indicador circular de progreso.
 *
 * Uso típico desde un stage/note type/evento:
 *   var cutscene = new CutsceneHandler();
 *   cutscene.timer(2.0, function() { ... mostrar algo ... });
 *   cutscene.endTime = 8.0;
 *   cutscene.finishCallback = function() { ... volver al gameplay ... };
 *   cutscene.music = "miMusicaDeCutscene";
 */
class CutsceneHandler extends FlxBasic
{
    public var timedEvents:Array<CutsceneEvent> = [];
    public var skipCallback:Void->Void = null;
    public var onStart:Void->Void = null;
    public var finishCallback:Void->Void = null;
    public var endTime:Float = 0;
    public var objects:Array<FlxSprite> = [];
    public var music:String = null;
    public var holdingTime:Float = 0;
    public var skipSprite:FlxPieDial;

    static inline var TIME_TO_SKIP:Float = 1;
    var canSkip:Bool = false;
    var cutsceneTime:Float = 0;
    var firstFrame:Bool = false;

    public function new(canSkip:Bool = true)
    {
        super();

        timer(0, function() {
            if (music != null)
            {
                try
                {
                    var snd = Paths.music(music);
                    if (snd != null) { FlxG.sound.playMusic(snd, 0, false); FlxG.sound.music.fadeIn(); }
                }
                catch (e:Dynamic) {}
            }
            if (onStart != null) onStart();
        });

        if (FlxG.state != null) FlxG.state.add(this);

        this.canSkip = canSkip;
        if (canSkip)
        {
            skipSprite = new FlxPieDial(0, 0, 40, FlxColor.WHITE, 40, true, 24);
            skipSprite.replaceColor(FlxColor.BLACK, FlxColor.TRANSPARENT);
            skipSprite.x = FlxG.width - (skipSprite.width + 80);
            skipSprite.y = FlxG.height - (skipSprite.height + 72);
            skipSprite.amount = 0;
            if (FlxG.cameras.list.length > 0) skipSprite.cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];
            if (FlxG.state != null) FlxG.state.add(skipSprite);
        }
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        // Igual que el original: espera un frame antes de empezar a
        // contar tiempo, para no procesar eventos con timestamp 0 antes
        // de que el resto del state termine de armarse.
        if (FlxG.state != PlayState.instance || !firstFrame)
        {
            firstFrame = true;
            return;
        }

        cutsceneTime += elapsed;
        while (timedEvents.length > 0 && timedEvents[0].time <= cutsceneTime)
        {
            timedEvents[0].func();
            timedEvents.shift();
        }

        if (canSkip && cutsceneTime > 0.1)
        {
            if (Controls.getInstance().pressed("accept"))
                holdingTime = Math.max(0, Math.min(TIME_TO_SKIP, holdingTime + elapsed));
            else if (holdingTime > 0)
                holdingTime = Math.max(0, FlxMath.lerp(holdingTime, -0.1, FlxMath.bound(elapsed * 3, 0, 1)));

            updateSkipAlpha();
        }

        if (endTime <= cutsceneTime || holdingTime >= TIME_TO_SKIP)
        {
            if (holdingTime >= TIME_TO_SKIP)
            {
                trace("[CutsceneHandler] Cutscene salteada por el jugador.");
                if (skipCallback != null) skipCallback();
            }
            else if (finishCallback != null) finishCallback();

            for (spr in objects)
            {
                spr.kill();
                if (PlayState.instance != null) PlayState.instance.remove(spr);
                spr.destroy();
            }

            skipSprite = FlxDestroyUtil.destroy(skipSprite);
            destroy();
            if (PlayState.instance != null) PlayState.instance.remove(this);
        }
    }

    function updateSkipAlpha():Void
    {
        if (skipSprite == null) return;
        skipSprite.amount = Math.min(1, Math.max(0, (holdingTime / TIME_TO_SKIP) * 1.025));
        skipSprite.alpha = FlxMath.remapToRange(skipSprite.amount, 0.025, 1, 0, 1);
    }

    /** Registra un sprite creado por la cutscene, para que se destruya automáticamente al terminar (saltear o llegar a endTime). */
    public function push(spr:FlxSprite):Void
    {
        objects.push(spr);
    }

    /** Agenda una función para ejecutarse en el segundo `time` de la cutscene (0 = inmediatamente al crearla). */
    public function timer(time:Float, func:Void->Void):Void
    {
        timedEvents.push({time: time, func: func});
        timedEvents.sort(function(a, b) return FlxSort.byValues(FlxSort.ASCENDING, a.time, b.time));
    }
}
