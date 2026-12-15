package chimera.ui;

import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.util.FlxColor;

/** Partículas redondas de menú: pool fijo, sin tweens ni asignaciones por frame. */
class RoundParticles extends FlxTypedGroup<FlxSprite>
{
    var vx:Array<Float> = [];
    var vy:Array<Float> = [];
    var life:Array<Float> = [];
    var maxLife:Array<Float> = [];
    var size:Array<Float> = [];
    var peak:Array<Float> = [];
    var dragK:Array<Float> = [];
    var cursor:Int = 0;

    public function new(count:Int = 56)
    {
        super();
        var g = FreeplayCardArt.dotGraphic();
        for (i in 0...count)
        {
            var s = new FlxSprite().loadGraphic(g);
            s.blend = openfl.display.BlendMode.ADD;
            s.scrollFactor.set();
            s.antialiasing = true;
            s.exists = false;
            add(s);
            vx.push(0); vy.push(0); life.push(0); maxLife.push(1); size.push(1); peak.push(1); dragK.push(0);
        }
    }

    /** x, y = centro. sizePx = diámetro. Si el pool está lleno reutiliza la más vieja. */
    public function spawn(x:Float, y:Float, velX:Float, velY:Float, seconds:Float, sizePx:Float, color:FlxColor, alpha:Float = 1, drag:Float = 2.6):Void
    {
        if (members.length == 0) return;
        var i = cursor;
        cursor = (cursor + 1) % members.length;
        var s = members[i];
        s.exists = true;
        s.color = color;
        s.x = x - s.frameWidth / 2;
        s.y = y - s.frameHeight / 2;
        vx[i] = velX; vy[i] = velY;
        life[i] = seconds; maxLife[i] = seconds;
        size[i] = sizePx / s.frameWidth;
        peak[i] = alpha;
        dragK[i] = drag;
        s.scale.set(size[i], size[i]);
        s.alpha = alpha;
    }

    /** Estallido hacia afuera desde el perímetro de un rectángulo centrado en (cx, cy). */
    public function burst(cx:Float, cy:Float, w:Float, h:Float, count:Int, color:FlxColor, power:Float = 1):Void
    {
        for (n in 0...count)
        {
            var side = Std.random(4);
            var u = Math.random() - 0.5;
            var px = cx, py = cy, dx = 0.0, dy = 0.0;
            switch (side)
            {
                case 0: px += u * w; py -= h / 2; dy = -1; dx = u * 0.8;
                case 1: px += u * w; py += h / 2; dy = 1; dx = u * 0.8;
                case 2: px -= w / 2; py += u * h; dx = -1; dy = u * 0.8;
                default: px += w / 2; py += u * h; dx = 1; dy = u * 0.8;
            }
            var speed = (90 + Math.random() * 170) * power;
            var col:FlxColor = Math.random() < 0.3 ? FlxColor.WHITE : color;
            spawn(px, py, dx * speed, dy * speed, 0.45 + Math.random() * 0.45, 5 + Math.random() * 9, col, 0.9);
        }
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        for (i in 0...members.length)
        {
            var s = members[i];
            if (!s.exists) continue;
            life[i] -= elapsed;
            if (life[i] <= 0) { s.exists = false; continue; }
            var drag = Math.exp(-dragK[i] * elapsed);
            vx[i] *= drag;
            vy[i] *= drag;
            s.x += vx[i] * elapsed;
            s.y += vy[i] * elapsed;
            var k = life[i] / maxLife[i];
            s.alpha = peak[i] * k * Math.sqrt(k);
            var sc = size[i] * (0.55 + 0.45 * k);
            s.scale.set(sc, sc);
        }
    }
}
