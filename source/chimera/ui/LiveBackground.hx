package chimera.ui;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.addons.display.FlxBackdrop;
import flixel.graphics.FlxGraphic;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.util.FlxColor;
import openfl.display.BitmapData;
import openfl.display.BlendMode;

/**
 * Ronda 89: fondo "vivo" de los menús (DISEÑO UI PREMIUM, sec. 2). Capas: degradado (opcional, si el menú no
 * tiene PNG propio), nebulosa (manchas radiales ADD que derivan), grilla diagonal (FlxBackdrop), polvo de luz
 * (pool fijo, sin allocations por frame) y viñeta. Parallax con el mouse, pulso al beat (pulse()) y tinte
 * (tint()) con el color de la canción/week/mod. Efectos: completo = todo; reducido = degradado + nebulosa +
 * viñeta; apagado = degradado + viñeta.
 */
class LiveBackground extends FlxTypedGroup<FlxSprite>
{
    static var _gradient:FlxGraphic;
    static var _blob:FlxGraphic;
    static var _dot:FlxGraphic;
    static var _vignette:FlxGraphic;
    static var _grid:FlxGraphic;

    var gradient:FlxSprite;
    var blobs:Array<FlxSprite> = [];
    var blobBase:Array<{x:Float, y:Float, phase:Float, speed:Float, amp:Float}> = [];
    var grid:FlxBackdrop;
    var dust:Array<FlxSprite> = [];
    var dustData:Array<{life:Float, maxLife:Float, vx:Float, vy:Float, phase:Float, baseAlpha:Float}> = [];
    var vignette:FlxSprite;
    var time:Float = 0;
    var pulseAmt:Float = 0;
    var parX:Float = 0;
    var parY:Float = 0;
    var tintColor:FlxColor = UITheme.ACCENT;
    var targetTint:FlxColor = UITheme.ACCENT;
    var tintT:Float = 1;
    var fromTint:FlxColor = UITheme.ACCENT;

    public function new(withGradient:Bool = false, dustCount:Int = 36)
    {
        super();
        makeTextures();
        var fx = UITheme.effects;

        if (withGradient)
        {
            gradient = new FlxSprite().loadGraphic(_gradient);
            gradient.setGraphicSize(FlxG.width, FlxG.height);
            gradient.updateHitbox();
            gradient.scrollFactor.set();
            add(gradient);
        }

        if (fx >= 1)
        {
            var spots = [[0.2, 0.3], [0.75, 0.25], [0.55, 0.8]];
            for (i in 0...spots.length)
            {
                var b = new FlxSprite().loadGraphic(_blob);
                b.scale.set(3.2, 3.2);
                b.updateHitbox();
                b.blend = BlendMode.ADD;
                b.alpha = 0.08;
                b.color = (i == 1) ? UITheme.ACCENT_DEEP : UITheme.ACCENT;
                b.scrollFactor.set();
                b.antialiasing = true;
                blobs.push(b);
                blobBase.push({x: FlxG.width * spots[i][0] - b.width / 2, y: FlxG.height * spots[i][1] - b.height / 2,
                    phase: FlxG.random.float(0, Math.PI * 2), speed: FlxG.random.float(0.16, 0.3), amp: FlxG.random.float(30, 60)});
                add(b);
            }
        }

        if (fx >= 2)
        {
            grid = new FlxBackdrop(_grid);
            grid.alpha = 0.05;
            grid.velocity.set(8, 6);
            grid.scrollFactor.set();
            add(grid);

            for (i in 0...dustCount)
            {
                var d = new FlxSprite().loadGraphic(_dot);
                d.blend = BlendMode.ADD;
                d.color = UITheme.ACCENT_GLOW;
                d.scrollFactor.set();
                d.antialiasing = true;
                dust.push(d);
                dustData.push({life: 0, maxLife: 1, vx: 0, vy: 0, phase: 0, baseAlpha: 0});
                respawn(i, true);
                add(d);
            }
        }

        vignette = new FlxSprite().loadGraphic(_vignette);
        vignette.setGraphicSize(FlxG.width, FlxG.height);
        vignette.updateHitbox();
        vignette.scrollFactor.set();
        vignette.alpha = 0.55;
        add(vignette);
    }

    function respawn(i:Int, anywhere:Bool):Void
    {
        var d = dust[i];
        var s = FlxG.random.float(0.5, 1);
        d.scale.set(s, s);
        d.updateHitbox();
        d.x = FlxG.random.float(0, FlxG.width);
        d.y = anywhere ? FlxG.random.float(0, FlxG.height) : FlxG.height + FlxG.random.float(0, 40);
        var dd = dustData[i];
        dd.maxLife = FlxG.random.float(6, 12);
        dd.life = anywhere ? FlxG.random.float(0, dd.maxLife) : 0;
        dd.vy = -FlxG.random.float(8, 20);
        dd.vx = FlxG.random.float(-4, 4);
        dd.phase = FlxG.random.float(0, Math.PI * 2);
        dd.baseAlpha = FlxG.random.float(0.1, 0.35);
        d.alpha = 0;
    }

    /** Pulso al beat (partículas +10 % de brillo, nebulosa +2 % de escala, decae en 0.3 s). */
    public function pulse(amount:Float = 1):Void
        pulseAmt = Math.max(pulseAmt, Math.min(1, amount));

    /** Tiñe la nebulosa con el color de la canción/week/mod (lerp 0.4 s, 25 % hacia el color). */
    public function tint(color:FlxColor):Void
    {
        fromTint = tintColor;
        targetTint = FlxColor.interpolate(UITheme.ACCENT, color, 0.45);
        tintT = 0;
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        time += elapsed;
        pulseAmt = Math.max(0, pulseAmt - elapsed / 0.3);

        if (tintT < 1)
        {
            tintT = Math.min(1, tintT + elapsed / 0.4);
            tintColor = FlxColor.interpolate(fromTint, targetTint, tintT);
        }

        // parallax suave hacia el cursor
        var mx = (FlxG.mouse.viewX / FlxG.width - 0.5), my = (FlxG.mouse.viewY / FlxG.height - 0.5);
        parX = UITheme.damp(parX, mx, 3, elapsed);
        parY = UITheme.damp(parY, my, 3, elapsed);

        for (i in 0...blobs.length)
        {
            var b = blobs[i], d = blobBase[i];
            var t = time * d.speed + d.phase;
            b.x = d.x + Math.sin(t) * d.amp + parX * 8;
            b.y = d.y + Math.cos(t * 0.8) * d.amp * 0.6 + parY * 8;
            var s = 3.2 * (1 + pulseAmt * 0.02);
            b.scale.set(s, s);
            b.color = (i == 1) ? FlxColor.interpolate(UITheme.ACCENT_DEEP, tintColor, 0.5) : tintColor;
        }

        for (i in 0...dust.length)
        {
            var p = dust[i], d = dustData[i];
            d.life += elapsed;
            if (d.life >= d.maxLife || p.y < -10) { respawn(i, false); continue; }
            p.x += (d.vx + Math.sin(time * 0.7 + d.phase) * 6) * elapsed + (parX * 4 - 0) * elapsed;
            p.y += d.vy * elapsed;
            var k = d.life / d.maxLife;
            var fade = k < 0.15 ? k / 0.15 : (k > 0.8 ? (1 - k) / 0.2 : 1);
            var flicker = 0.75 + 0.25 * Math.sin(time * 2 + d.phase);
            p.alpha = d.baseAlpha * fade * flicker * (1 + pulseAmt * 0.1);
        }
    }

    // ------------------------------------------------------------ texturas (se generan una sola vez)

    static function makeTextures():Void
    {
        if (_gradient != null && _gradient.bitmap != null) return;
        var g = new BitmapData(4, 256, false, 0);
        for (y in 0...256)
        {
            var c = FlxColor.interpolate(UITheme.BG_DEEP, UITheme.BG_MID, y / 255);
            for (x in 0...4) g.setPixel32(x, y, c);
        }
        _gradient = keep(g, "chimera_ui_gradient");

        var bs = 128;
        var b = new BitmapData(bs, bs, true, 0);
        for (y in 0...bs) for (x in 0...bs)
        {
            var dx = (x - bs / 2) / (bs / 2), dy = (y - bs / 2) / (bs / 2);
            var r = Math.sqrt(dx * dx + dy * dy);
            var a = r >= 1 ? 0 : Math.pow(1 - r, 2);
            b.setPixel32(x, y, (Std.int(a * 255) << 24) | 0xFFFFFF);
        }
        _blob = keep(b, "chimera_ui_blob");

        var ds = 6;
        var d = new BitmapData(ds, ds, true, 0);
        for (y in 0...ds) for (x in 0...ds)
        {
            var dx = (x - ds / 2 + 0.5) / (ds / 2), dy = (y - ds / 2 + 0.5) / (ds / 2);
            var r = Math.sqrt(dx * dx + dy * dy);
            var a = r >= 1 ? 0 : 1 - r;
            d.setPixel32(x, y, (Std.int(a * 255) << 24) | 0xFFFFFF);
        }
        _dot = keep(d, "chimera_ui_dot");

        var vw = 160, vh = 90;
        var v = new BitmapData(vw, vh, true, 0);
        for (y in 0...vh) for (x in 0...vw)
        {
            var dx = (x - vw / 2) / (vw / 2), dy = (y - vh / 2) / (vh / 2);
            var r = Math.sqrt(dx * dx + dy * dy) / 1.2;
            var a = r < 0.55 ? 0 : Math.min(1, (r - 0.55) / 0.6);
            v.setPixel32(x, y, (Std.int(a * a * 255) << 24) | 0x05030A);
        }
        _vignette = keep(v, "chimera_ui_vignette");

        var gs = 48;
        var gr = new BitmapData(gs, gs, true, 0);
        for (i in 0...gs) { gr.setPixel32(i, 0, 0xFFFFFFFF); gr.setPixel32(0, i, 0xFFFFFFFF); }
        _grid = keep(gr, "chimera_ui_grid");
    }

    static function keep(bmp:BitmapData, key:String):FlxGraphic
    {
        var g = FlxGraphic.fromBitmapData(bmp, false, key);
        g.persist = true;
        g.destroyOnNoUse = false;
        return g;
    }
}
