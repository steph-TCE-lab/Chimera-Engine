// Modificado por m28KING para Chimera Engine. Deriva de source/psychlua/DebugLuaText.hx de Psych Engine (Apache License 2.0); ver THIRD_PARTY_NOTICES.md.
package chimera.ui;

import flixel.FlxG;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import chimera.backend.Paths;

class DebugLuaText extends FlxText
{
    public var disableTime:Float = 6;

    public function new(x:Float, y:Float, msg:String)
    {
        super(x, y, FlxG.width - 20, msg, 16);
        setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.fromRGB(120, 20, 20));
        scrollFactor.set();
        borderSize = 1;
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        disableTime -= elapsed;
        if (disableTime < 0) disableTime = 0;
        if (disableTime < 1) alpha = disableTime;

        if (alpha <= 0 || y >= FlxG.height) kill();
    }
}
