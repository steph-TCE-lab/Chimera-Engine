package chimera.ui;

import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import chimera.backend.Paths;

/** Copia teñida de una tira. dx: desplazamiento fijo; split: cuánto se separa por cada unidad de jitter. */
typedef EmblemGhost = {color:FlxColor, dx:Float, split:Float, ?alpha:Float};

/**
 * Emblema del mod que se arma por partes (splash y pantalla de carga).
 * Las imágenes van a tamaño de pantalla en assets/images/splash/ y se dibujan sin escalar.
 * - addPiece: una imagen con su entrada ("spin" gira y crece, "pop" cae encima, "drop" baja con rebote).
 * - addStrips: una imagen cortada en tiras horizontales que entran por lados alternos; puede llevar
 *   copias teñidas (silueta) y una imagen alterna que sustituye tiras al azar según corrupt.
 * - addWhole: respaldo, el icono entero (assets/images/chimeraIcon.png).
 */
class SplashEmblem extends FlxTypedGroup<FlxSprite>
{
    /** Separación extra de las copias teñidas (px) y sacudida de las tiras. */
    public var jitter:Float = 0;
    /** 0..1: fracción de tiras que muestran la imagen alterna. */
    public var corrupt:Float = 0;

    var baseX:Float;
    var baseY:Float;
    var pieces:Array<{spr:FlxSprite, enter:String, delay:Float}> = [];
    var followers:Array<{spr:FlxSprite, main:FlxSprite, dx:Float, dy:Float, split:Float, a:Float}> = [];
    var strips:Array<FlxSprite> = [];
    var alts:Array<FlxSprite> = [];
    var altSeed:Array<Float> = [];
    var kick:Array<Float> = [];
    var shuffleT:Float = 0;
    var playLen:Float = 0;

    public function new(x:Float, y:Float)
    {
        super();
        baseX = x;
        baseY = y;
    }

    /** Imagen o null si no existe (Paths.image devuelve un gráfico vacío cuando falta). */
    public static function load(key:String):FlxGraphic
    {
        try
        {
            var g:FlxGraphic = Paths.image(key);
            if (g != null && g != Paths.getDefaultGraphic() && g.bitmap != null && g.bitmap.width > 1) return g;
        }
        catch (e:Dynamic) {}
        return null;
    }

    /** shadow: copia teñida debajo que sigue a la pieza. Devuelve null si la imagen no existe. */
    public function addPiece(key:String, dx:Float, dy:Float, enter:String, delay:Float, ?shadow:{color:FlxColor, dx:Float, dy:Float}):FlxSprite
    {
        var g = load(key);
        if (g == null)
        {
            trace('[SplashEmblem] falta $key');
            return null;
        }
        var s = new FlxSprite(baseX + dx, baseY + dy).loadGraphic(g);
        s.antialiasing = true;
        s.alpha = 0;
        if (shadow != null)
        {
            var sh = new FlxSprite().loadGraphic(g);
            sh.antialiasing = true;
            sh.color = shadow.color;
            sh.alpha = 0;
            sh.active = false;
            add(sh);
            followers.push({spr: sh, main: s, dx: shadow.dx, dy: shadow.dy, split: 0, a: 1});
        }
        add(s);
        pieces.push({spr: s, enter: enter, delay: delay});
        follow();
        return s;
    }

    /** La altura de la imagen debe ser múltiplo de stripH. altKey y silKey pueden ser null. */
    public function addStrips(key:String, altKey:String, silKey:String, dx:Float, dy:Float, stripH:Int, ?ghosts:Array<EmblemGhost>):Bool
    {
        var g = load(key);
        if (g == null || stripH <= 0 || g.height < stripH)
        {
            trace('[SplashEmblem] falta $key');
            return false;
        }
        var alt = (altKey != null) ? load(altKey) : null;
        if (alt != null && (alt.width != g.width || alt.height != g.height)) alt = null;
        var sil = (silKey != null) ? load(silKey) : null;
        if (sil != null && (sil.width != g.width || sil.height != g.height)) sil = null;
        var count = Std.int(g.height / stripH);

        var mains:Array<FlxSprite> = [];
        for (i in 0...count)
        {
            var s = strip(g, stripH, i);
            s.setPosition(baseX + dx, baseY + dy + i * stripH);
            mains.push(s);
        }
        if (sil != null && ghosts != null)
            for (gh in ghosts)
                for (i in 0...count)
                {
                    var s = strip(sil, stripH, i);
                    s.color = gh.color;
                    s.active = false;
                    add(s);
                    followers.push({spr: s, main: mains[i], dx: gh.dx, dy: 0, split: gh.split, a: gh.alpha == null ? 1 : gh.alpha});
                }
        for (i in 0...count)
        {
            add(mains[i]);
            strips.push(mains[i]);
            // Orden de entrada salteado: se ve como una señal que se va completando.
            pieces.push({spr: mains[i], enter: (i % 2 == 0) ? "left" : "right", delay: ((i * 5) % count) * 0.05});
            altSeed.push(1);
            kick.push(0);
        }
        if (alt != null)
            for (i in 0...count)
            {
                var s = strip(alt, stripH, i);
                s.active = false;
                s.visible = false;
                add(s);
                alts.push(s);
            }
        follow();
        return true;
    }

    function strip(g:FlxGraphic, stripH:Int, index:Int):FlxSprite
    {
        var s = new FlxSprite().loadGraphic(g, true, g.width, stripH);
        s.animation.frameIndex = index;
        s.alpha = 0;
        return s;
    }

    /** Respaldo: el icono entero centrado en (cx, cy) con la altura indicada. */
    public function addWhole(cx:Float, cy:Float, height:Float):Bool
    {
        var g = load("chimeraIcon");
        if (g == null) return false;
        var s = new FlxSprite().loadGraphic(g);
        s.antialiasing = true;
        s.setGraphicSize(0, Std.int(height));
        s.updateHitbox();
        s.setPosition(cx - s.width / 2, cy - s.height / 2);
        s.alpha = 0;
        add(s);
        pieces.push({spr: s, enter: "pop", delay: 0});
        return true;
    }

    /** Lanza la entrada de todas las piezas; onDone se llama cuando termina la última. */
    public function play(delay:Float = 0, ?onDone:Void->Void):Void
    {
        playLen = 0;
        for (p in pieces)
        {
            var s = p.spr;
            var d = delay + p.delay;
            var fx = s.x, fy = s.y;
            var sx = s.scale.x, sy = s.scale.y;
            var len:Float = 0.45;
            switch (p.enter)
            {
                case "spin":
                    len = 0.8;
                    s.scale.set(0.01, 0.01);
                    s.angle = -180;
                    FlxTween.tween(s, {alpha: 1, angle: 0}, len, {ease: FlxEase.backOut, startDelay: d});
                    FlxTween.tween(s.scale, {x: sx, y: sy}, len, {ease: FlxEase.backOut, startDelay: d});
                case "drop":
                    s.y = fy - 140;
                    FlxTween.tween(s, {y: fy, alpha: 1}, len, {ease: FlxEase.backOut, startDelay: d});
                case "left" | "right":
                    len = 0.32;
                    s.x = fx + (p.enter == "left" ? -260 : 260);
                    FlxTween.tween(s, {x: fx, alpha: 1}, len, {ease: FlxEase.quartOut, startDelay: d});
                default:
                    s.scale.set(sx * 1.6, sy * 1.6);
                    FlxTween.tween(s, {alpha: 1}, 0.3, {ease: FlxEase.quadOut, startDelay: d});
                    FlxTween.tween(s.scale, {x: sx, y: sy}, len, {ease: FlxEase.backOut, startDelay: d});
            }
            if (p.delay + len > playLen) playLen = p.delay + len;
        }
        follow();
        if (onDone != null) new FlxTimer().start(delay + playLen, function(_) onDone());
    }

    // Las copias siguen a su pieza; el centro de dibujo de un sprite es x + origin.
    function follow():Void
    {
        for (i in 0...strips.length) strips[i].offset.x = -kick[i];
        for (f in followers)
        {
            var m = f.main, s = f.spr;
            s.scale.set(m.scale.x, m.scale.y);
            s.angle = m.angle;
            s.alpha = m.alpha * f.a;
            s.offset.x = m.offset.x;
            s.x = m.x + m.origin.x - s.origin.x + f.dx + f.split * jitter;
            s.y = m.y + m.origin.y - s.origin.y + f.dy;
        }
        for (i in 0...alts.length)
        {
            var m = strips[i], s = alts[i];
            // La tira alterna sustituye a la normal (no se dibujan las dos).
            s.visible = altSeed[i] < corrupt && m.alpha > 0.5;
            m.visible = !s.visible;
            s.alpha = m.alpha;
            s.offset.x = m.offset.x;
            s.setPosition(m.x, m.y);
        }
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        if (strips.length > 0)
        {
            shuffleT -= elapsed;
            if (shuffleT <= 0)
            {
                // En calma las tiras cambian de vez en cuando; con golpe de señal, casi cada cuadro.
                shuffleT = (jitter > 3) ? 0.06 : 0.45 + Math.random() * 0.9;
                for (i in 0...strips.length)
                {
                    if (Math.random() < 0.35) altSeed[i] = Math.random();
                    kick[i] = (jitter > 1 && Math.random() < 0.5) ? (Math.random() - 0.5) * jitter * 1.5 : 0;
                }
            }
        }
        follow();
    }
}
