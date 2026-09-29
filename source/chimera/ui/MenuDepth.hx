package chimera.ui;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import openfl.display.BitmapData;

/**
 * Ronda 176: profundidad en menús — viñeteado suave en los bordes y parallax del fondo
 * (sigue al ratón si se movió; si no, a la selección actual; más una deriva lenta).
 */
class MenuDepth
{
    static var _vig:FlxGraphic;

    /** Sprite de viñeta a pantalla completa (textura 320x180 generada una vez y escalada con antialiasing). */
    public static function vignette(strength:Float = 0.6):FlxSprite
    {
        if (_vig == null || _vig.bitmap == null)
        {
            var w = 320, h = 180;
            var bmp = new BitmapData(w, h, true, 0);
            for (y in 0...h) for (x in 0...w)
            {
                var nx = (x + 0.5) / w * 2 - 1;
                var ny = (y + 0.5) / h * 2 - 1;
                var t = (Math.sqrt(nx * nx + ny * ny) / 1.41421356 - 0.35) / 0.65;
                if (t <= 0) continue;
                if (t > 1) t = 1;
                t = t * t * (3 - 2 * t);
                bmp.setPixel32(x, y, Std.int(t * 255) << 24);
            }
            _vig = FlxGraphic.fromBitmapData(bmp, false, "chimera_vignette");
            _vig.persist = true;
            _vig.destroyOnNoUse = false;
        }
        var s = new FlxSprite().loadGraphic(_vig);
        s.setGraphicSize(FlxG.width, FlxG.height);
        s.updateHitbox();
        s.setPosition(0, 0);
        s.scrollFactor.set();
        s.antialiasing = true;
        s.alpha = strength;
        return s;
    }
}

/** Mueve un sprite de fondo unos píxeles; lo agranda lo justo para que nunca se vean los bordes. */
class MenuParallax
{
    var target:FlxSprite;
    var baseX:Float;
    var baseY:Float;
    var maxX:Float;
    var maxY:Float;
    var curX:Float = 0;
    var curY:Float = 0;
    var t:Float = 0;
    var mouseOn:Bool = false;

    /** Selección normalizada en [-1, 1] (la fija cada menú). */
    public var selX:Float = 0;
    public var selY:Float = 0;

    public function new(target:FlxSprite, maxX:Float = 18, maxY:Float = 12)
    {
        this.target = target;
        this.maxX = maxX;
        this.maxY = maxY;
        var extra = 1 + 2 * Math.max(maxX / FlxG.width, maxY / FlxG.height) + 0.01;
        target.scale.set(target.scale.x * extra, target.scale.y * extra);
        target.updateHitbox();
        baseX = (FlxG.width - target.width) / 2;
        baseY = (FlxG.height - target.height) / 2;
        target.setPosition(baseX, baseY);
    }

    /** Helper: índice -> [-1, 1]. */
    public static inline function frac(i:Int, count:Int):Float
        return count > 1 ? (i / (count - 1)) * 2 - 1 : 0;

    public function update(elapsed:Float):Void
    {
        if (target == null || UITheme.effects == 0) return;
        t += elapsed;
        if (FlxG.mouse.justMoved) mouseOn = true;
        var tx = selX, ty = selY;
        if (mouseOn)
        {
            var mx = FlxG.mouse.viewX / FlxG.width * 2 - 1;
            var my = FlxG.mouse.viewY / FlxG.height * 2 - 1;
            tx = mx * 0.7 + selX * 0.3;
            ty = my * 0.7 + selY * 0.3;
        }
        tx += Math.sin(t * 0.35) * 0.15;
        ty += Math.cos(t * 0.27) * 0.15;
        if (tx > 1) tx = 1; else if (tx < -1) tx = -1;
        if (ty > 1) ty = 1; else if (ty < -1) ty = -1;
        curX = UITheme.damp(curX, tx, 4, elapsed);
        curY = UITheme.damp(curY, ty, 4, elapsed);
        // Se mueve al revés que el cursor: el fondo "queda lejos".
        target.x = baseX - curX * maxX;
        target.y = baseY - curY * maxY;
    }
}
