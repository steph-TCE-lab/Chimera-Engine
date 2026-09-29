package chimera.ui;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import openfl.display.BitmapData;
import openfl.display.BlendMode;

/**
 * Ronda 89: piezas de movimiento de los menús (DISEÑO UI PREMIUM, sec. 3): píldora de selección que se desliza,
 * anillo de confirmación, destello y rectángulos redondeados cacheados.
 */
class MenuFX
{
    static var _ring:FlxGraphic;
    static var _rounded:Map<String, FlxGraphic> = new Map();

    /** Rectángulo redondeado (relleno + borde de 1-2 px), cacheado por tamaño/colores. */
    public static function rounded(w:Int, h:Int, radius:Int, fill:FlxColor, border:FlxColor, borderSize:Int = 2):FlxGraphic
    {
        var key = 'chimera_rr_${w}x${h}_${radius}_${fill}_${border}_$borderSize';
        var g = _rounded.get(key);
        if (g != null && g.bitmap != null) return g;
        var bmp = new BitmapData(w, h, true, 0);
        for (y in 0...h) for (x in 0...w)
        {
            var cx = x < radius ? radius - x : (x >= w - radius ? x - (w - radius - 1) : 0);
            var cy = y < radius ? radius - y : (y >= h - radius ? y - (h - radius - 1) : 0);
            var d = Math.sqrt(cx * cx + cy * cy);
            if (cx > 0 && cy > 0 && d > radius) continue;
            var edge = (cx > 0 && cy > 0) ? radius - d : Math.min(Math.min(x, w - 1 - x), Math.min(y, h - 1 - y));
            bmp.setPixel32(x, y, edge < borderSize ? border : fill);
        }
        g = FlxGraphic.fromBitmapData(bmp, false, key);
        g.persist = true;
        g.destroyOnNoUse = false;
        _rounded.set(key, g);
        return g;
    }

    /** Píldora de selección: panel acento al 18 % + borde acento. */
    public static function makePill(w:Int, h:Int):FlxSprite
    {
        var fill = FlxColor.fromRGBFloat(UITheme.ACCENT.redFloat, UITheme.ACCENT.greenFloat, UITheme.ACCENT.blueFloat, 0.18);
        var s = new FlxSprite().loadGraphic(rounded(w, h, 10, fill, UITheme.ACCENT, 2));
        s.scrollFactor.set();
        s.antialiasing = true;
        return s;
    }

    /** Anillo de luz que crece y se desvanece (confirmar). */
    public static function ring(state:flixel.FlxState, x:Float, y:Float, ?color:FlxColor, ?cameras:Array<flixel.FlxCamera>):Void
    {
        if (UITheme.effects == 0 || state == null) return;
        if (_ring == null || _ring.bitmap == null)
        {
            var s = 128;
            var b = new BitmapData(s, s, true, 0);
            for (yy in 0...s) for (xx in 0...s)
            {
                var dx = xx - s / 2 + 0.5, dy = yy - s / 2 + 0.5;
                var r = Math.sqrt(dx * dx + dy * dy);
                var a = Math.max(0, 1 - Math.abs(r - 56) / 6);
                b.setPixel32(xx, yy, (Std.int(a * 255) << 24) | 0xFFFFFF);
            }
            _ring = FlxGraphic.fromBitmapData(b, false, "chimera_ui_ring");
            _ring.persist = true;
            _ring.destroyOnNoUse = false;
        }
        for (k in 0...2)
        {
            var r = new FlxSprite().loadGraphic(_ring);
            r.blend = BlendMode.ADD;
            r.color = color != null ? color : UITheme.ACCENT_GLOW;
            r.scrollFactor.set();
            if (cameras != null) r.cameras = cameras;
            r.x = x - r.width / 2;
            r.y = y - r.height / 2;
            r.scale.set(0.2, 0.2);
            r.alpha = 0.8;
            state.add(r);
            FlxTween.tween(r.scale, {x: 3 + k, y: 3 + k}, 0.55 + k * 0.15, {ease: FlxEase.expoOut, startDelay: k * 0.08});
            FlxTween.tween(r, {alpha: 0}, 0.55 + k * 0.15, {ease: FlxEase.quadOut, startDelay: k * 0.08, onComplete: function(_) { state.remove(r, true); r.destroy(); }});
        }
    }

    /** Destello blanco sobre un sprite (alfa 0.6 -> 0 en 0.3 s). */
    public static function flash(state:flixel.FlxState, target:FlxSprite):Void
    {
        if (UITheme.effects == 0 || state == null || target == null) return;
        var f = new FlxSprite(target.x, target.y).makeGraphic(Std.int(Math.max(1, target.width)), Std.int(Math.max(1, target.height)), FlxColor.WHITE);
        f.scrollFactor.set();
        f.cameras = target.cameras;
        f.alpha = 0.6;
        f.blend = BlendMode.ADD;
        state.add(f);
        FlxTween.tween(f, {alpha: 0}, 0.3, {ease: FlxEase.quadOut, onComplete: function(_) { state.remove(f, true); f.destroy(); }});
    }
}
