package chimera.states;

import flixel.FlxSubState;
import flixel.FlxBasic;
import flixel.util.FlxTimer;
import flixel.FlxG;
import chimera.utils.TextFixer;

class MusicBeatSubState extends FlxSubState
{
    public function new(transparent:Int = 0)
    {
        super(transparent);
    }

    override public function create():Void
    {
        super.create();
    }

    override public function add(Object:FlxBasic):FlxBasic
    {
        TextFixer.fixBasic(Object);
        return super.add(Object);
    }

    override public function insert(Position:Int, Object:FlxBasic):FlxBasic
    {
        TextFixer.fixBasic(Object);
        return super.insert(Position, Object);
    }

    override public function draw():Void
    {
        try { super.draw(); } catch (_:Dynamic) {}
    }
}