package chimera.ui;

import flixel.FlxG;
import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.util.FlxColor;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.util.FlxTimer;

class CustomFadeTransition
{
    // Cooldown de input tras cada transición, solo para menús (gameplay, GameOver y Pause tienen su propio timing).
    public static var inputCooldownUntil:Float = 0;
    static inline var INPUT_COOLDOWN_SECONDS:Float = 2.0;

    public static function canAcceptInput():Bool
    {
        return Date.now().getTime() / 1000 >= inputCooldownUntil;
    }

    static function armInputCooldown():Void
    {
        inputCooldownUntil = (Date.now().getTime() / 1000) + INPUT_COOLDOWN_SECONDS;
    }

    public static function fadeOut(callback:Void->Void, duration:Float = 0.8, color:FlxColor = 0xFF33205D, ease:EaseFunction = null):Void
    {
        var fade = createFadeSprite(color);
        fade.alpha = 1;
        addToState(fade);
        var options:Dynamic = { onComplete: function(_) { if (callback != null) callback(); } };
        if (ease != null) options.ease = ease;
        FlxTween.tween(fade, {alpha: 0}, duration, options);
    }

    public static function fadeIn(duration:Float = 0.8, color:FlxColor = 0xFF33205D, ease:EaseFunction = null, onComplete:Void->Void = null):Void
    {
        var fade = createFadeSprite(color);
        fade.alpha = 0;
        addToState(fade);
        var options:Dynamic = { onComplete: function(_) { if (onComplete != null) onComplete(); fade.destroy(); } };
        if (ease != null) options.ease = ease;
        FlxTween.tween(fade, {alpha: 1}, duration, options);
    }

    /** 1 s cerrando + 2 s abriendo. Arma el cooldown de input al empezar a abrirse (el nuevo estado ya es visible). */
    public static function fadeOutIn(outDur:Float = 1.0, inDur:Float = 2.0, color:FlxColor = 0xFF33205D, midCallback:Void->Void = null, ease:EaseFunction = null):Void
    {
        closeCurtain(outDur, color, function() {
            if (midCallback != null) midCallback();
            armInputCooldown();
            openCurtain(inDur, color);
        });
    }

    /**
     * Cámara propia agregada al final de la lista (las cámaras se dibujan en orden de inserción):
     * la transición queda encima de todo lo que dibuje el estado.
     */
    static function getTopCamera():FlxCamera
    {
        var cam = new FlxCamera(0, 0, Std.int(FlxG.width), Std.int(FlxG.height));
        cam.bgColor.alpha = 0;
        FlxG.cameras.add(cam, false);
        return cam;
    }

    static function removeTopCamera(cam:FlxCamera):Void
    {
        FlxG.cameras.remove(cam);
    }

    public static function closeCurtain(duration:Float, color:FlxColor, callback:Void->Void):Void
    {
        var cam = getTopCamera();
        var transition = new TransitionEffect(color, "close");
        transition.cameras = [cam];
        if (FlxG.state != null) FlxG.state.add(transition);
        transition.animate("close", duration, function() {
            if (callback != null) callback();
        });
        // openCurtain la reutiliza en el nuevo estado (el switchState corre entre medio);
        // evita un frame sin cámara superior entre el cierre y la apertura.
        _pendingTopCamera = cam;
    }

    static var _pendingTopCamera:FlxCamera = null;

    public static function openCurtain(duration:Float, color:FlxColor):Void
    {
        var cam = (_pendingTopCamera != null) ? _pendingTopCamera : getTopCamera();
        _pendingTopCamera = null;
        var transition = new TransitionEffect(color, "open");
        transition.cameras = [cam];
        if (FlxG.state != null) FlxG.state.add(transition);
        transition.animate("open", duration, function() {
            transition.destroy();
            removeTopCamera(cam);
        });
    }

    private static function createFadeSprite(color:FlxColor):FlxSprite
    {
        var spr = new FlxSprite();
        spr.makeGraphic(Std.int(FlxG.width), Std.int(FlxG.height), color);
        spr.scrollFactor.set();
        return spr;
    }

    private static function addToState(spr:FlxSprite):Void
    {
        if (FlxG.state != null) FlxG.state.add(spr);
    }
}

class TransitionEffect extends FlxSpriteGroup
{
    private var line:FlxSprite;
    private var glowEdge:FlxSprite;
    private var transitionColor:FlxColor;
    private var morphColor:FlxColor;
    private var w:Int;
    private var h:Int;
    // px; más ancha que la pantalla para cubrirla con un solo slide, sin scale.
    private var lineWidth:Int = 2000;
    #if (!flash && sys)
    private var dissolveShader:DissolveTransitionShader;
    #end

    public function new(color:FlxColor, mode:String)
    {
        super();
        this.transitionColor = color;
        this.morphColor = FlxColor.interpolate(color, FlxColor.WHITE, 0.35);
        w = Std.int(FlxG.width);
        h = Std.int(FlxG.height);
        buildScene(mode);
    }

    private function buildScene(mode:String):Void
    {
        line = new FlxSprite(0, 0);
        line.makeGraphic(lineWidth, h, transitionColor);
        line.antialiasing = false;

        add(line);

        glowEdge = new FlxSprite(0, 0);
        glowEdge.makeGraphic(18, h, FlxColor.WHITE);
        glowEdge.blend = ADD;
        glowEdge.alpha = 0.5;
        add(glowEdge);

        if (mode == "close")
        {
            line.x = -lineWidth;
            line.alpha = 1;
            glowEdge.x = line.x + lineWidth - 9;
        }
        else
        {
            line.x = 0;
            line.alpha = 1;
            line.color = morphColor;
            glowEdge.x = line.x + lineWidth - 9;
        }
    }

    public function animate(mode:String, duration:Float, callback:Void->Void):Void
    {
        if (mode == "close")
        {
            FlxTween.tween(line, {x: 0}, duration, {
                ease: FlxEase.expoOut,
                onUpdate: function(_) {
                    glowEdge.x = line.x + lineWidth - 9;
                    #if (!flash && sys)
                    if (dissolveShader != null) dissolveShader.setProgress(0.0);
                    #end
                },
                onComplete: function(_)
                {
                    if (callback != null) callback();
                }
            });

            FlxTween.tween(glowEdge, {alpha: 0.9}, duration * 0.5, {ease: FlxEase.quadOut});

            var morphProxy = {t: 0.0};
            FlxTween.tween(morphProxy, {t: 1.0}, duration, {
                onUpdate: function(_) { line.color = FlxColor.interpolate(transitionColor, morphColor, morphProxy.t); }
            });
        }
        else
        {
            FlxTween.tween(line, {x: -lineWidth}, duration, {
                ease: FlxEase.expoIn,
                onUpdate: function(_) {
                    glowEdge.x = line.x + lineWidth - 9;
                    #if (!flash && sys)
                    var t = 1 - ((line.x + lineWidth) / lineWidth);
                    if (dissolveShader != null) dissolveShader.setProgress(t * 0.9);
                    #end
                },
                onComplete: function(_) { if (callback != null) callback(); }
            });
            FlxTween.tween(line, {alpha: 0}, duration * 0.5, {startDelay: duration * 0.5});
            FlxTween.tween(glowEdge, {alpha: 0}, duration * 0.4);

            var morphProxy = {t: 0.0};
            FlxTween.tween(morphProxy, {t: 1.0}, duration, {
                onUpdate: function(_) { line.color = FlxColor.interpolate(morphColor, transitionColor, morphProxy.t); }
            });
        }
    }
}
