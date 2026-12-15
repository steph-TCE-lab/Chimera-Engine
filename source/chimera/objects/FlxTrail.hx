package chimera.objects;

import flixel.FlxSprite;
import flixel.graphics.frames.FlxFrame;
import flixel.group.FlxSpriteGroup;

/**
 * Equivalente a flixel.addons.effects.FlxTrail (misma firma); lo usan los shims de V-Slice y el HScript de Psych.
 * Copia frame, offset, flip, ángulo y escala del objetivo cada `delay` frames; el alpha baja en pasos de `diff`.
 */
class FlxTrail extends FlxSpriteGroup
{
    public var target(default, null):FlxSprite;
    public var delay:Int;
    public var xEnabled:Bool = true;
    public var yEnabled:Bool = true;
    public var rotationsEnabled:Bool = true;
    public var scalesEnabled:Bool = true;
    public var framesEnabled:Bool = true;

    var _counter:Int = 0;
    var _trailLength:Int;
    var _transp:Float;
    var _difference:Float;
    var _graphic:Dynamic;
    var _snaps:Array<TrailSnap> = [];

    public function new(target:FlxSprite, ?graphic:Dynamic, length:Int = 10, delay:Int = 3, alpha:Float = 0.4, diff:Float = 0.05)
    {
        super();
        this.target = target;
        this.delay = delay;
        _graphic = graphic;
        _transp = alpha;
        _difference = diff;
        _trailLength = 0;
        increaseLength(length);
        solid = false;
    }

    public function increaseLength(amount:Int):Void
    {
        if (amount <= 0) return;
        _trailLength += amount;
        for (i in 0...amount)
        {
            var s = new FlxSprite(0, 0);
            if (_graphic != null) s.loadGraphic(_graphic);
            else if (target != null && target.frames != null) s.frames = target.frames;
            s.antialiasing = target != null ? target.antialiasing : true;
            s.exists = false;
            super.add(s);
        }
    }

    public function changeGraphic(graphic:Dynamic):Void
    {
        _graphic = graphic;
        for (s in members) if (s != null && graphic != null) s.loadGraphic(graphic);
    }

    public function resetTrail():Void
    {
        _snaps = [];
        for (s in members) if (s != null) s.exists = false;
    }

    public function changeValuesEnabled(angle:Bool, x:Bool = true, y:Bool = true, scale:Bool = true):Void
    {
        rotationsEnabled = angle; xEnabled = x; yEnabled = y; scalesEnabled = scale;
    }

    override public function update(elapsed:Float):Void
    {
        if (target == null || !target.exists)
        {
            super.update(elapsed);
            return;
        }
        _counter++;
        if (_counter >= delay && _trailLength >= 1)
        {
            _counter = 0;
            var snap = _snaps.length >= _trailLength ? _snaps.pop() : new TrailSnap();
            snap.x = target.x; snap.y = target.y;
            snap.angle = target.angle;
            snap.scaleX = target.scale.x; snap.scaleY = target.scale.y;
            snap.frame = target.frame;
            snap.flipX = target.flipX; snap.flipY = target.flipY;
            snap.offX = target.offset.x; snap.offY = target.offset.y;
            snap.originX = target.origin.x; snap.originY = target.origin.y;
            _snaps.unshift(snap);
        }
        for (i in 0...members.length)
        {
            var s = members[i];
            if (s == null) continue;
            if (i >= _snaps.length) { s.exists = false; continue; }
            var sn = _snaps[i];
            s.exists = true;
            if (_graphic == null && framesEnabled && sn.frame != null)
            {
                if (s.frames != target.frames) s.frames = target.frames;
                s.frame = sn.frame;
            }
            if (xEnabled) s.x = sn.x;
            if (yEnabled) s.y = sn.y;
            if (rotationsEnabled) s.angle = sn.angle;
            if (scalesEnabled) s.scale.set(sn.scaleX, sn.scaleY);
            s.flipX = sn.flipX; s.flipY = sn.flipY;
            s.offset.set(sn.offX, sn.offY);
            s.origin.set(sn.originX, sn.originY);
            s.scrollFactor.set(target.scrollFactor.x, target.scrollFactor.y);
            s.color = target.color;
            s.blend = target.blend;
            s.shader = target.shader;
            if (target.cameras != null) s.cameras = target.cameras;
            s.alpha = Math.max(0, (_transp - _difference * i)) * alpha;
        }
        super.update(elapsed);
    }

    override public function destroy():Void
    {
        _snaps = null;
        target = null;
        _graphic = null;
        super.destroy();
    }
}

private class TrailSnap
{
    public var x:Float = 0;
    public var y:Float = 0;
    public var angle:Float = 0;
    public var scaleX:Float = 1;
    public var scaleY:Float = 1;
    public var frame:FlxFrame = null;
    public var flipX:Bool = false;
    public var flipY:Bool = false;
    public var offX:Float = 0;
    public var offY:Float = 0;
    public var originX:Float = 0;
    public var originY:Float = 0;
    public function new() {}
}
