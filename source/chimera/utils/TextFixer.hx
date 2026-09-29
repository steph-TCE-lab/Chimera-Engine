package chimera.utils;

import flixel.FlxBasic;
import flixel.text.FlxText;
import flixel.group.FlxGroup;
import flixel.FlxG;
import flixel.util.FlxColor;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;

class TextFixer
{
    public static function fixBasic(obj:FlxBasic):Void
    {
        if (obj == null) return;
        if (Std.isOfType(obj, FlxText))
        {
            var txt:FlxText = cast obj;
            try
            {
                if (txt.fieldWidth <= 0) txt.fieldWidth = Std.int(FlxG.width);
                if (txt.text == null || txt.text.length == 0) txt.text = " ";
                if (txt.size <= 0) txt.size = 16;
                txt.setFormat(null, txt.size, txt.color, txt.alignment, txt.borderStyle, txt.borderColor);
                txt.updateHitbox();
                if (txt.graphic == null) txt.makeGraphic(1, 1, FlxColor.TRANSPARENT);
            }
            catch(e:Dynamic)
            {
                txt.makeGraphic(1, 1, FlxColor.TRANSPARENT);
            }
        }
        else if (Std.isOfType(obj, FlxSprite) && !Std.isOfType(obj, FlxSpriteGroup))
        {
            var spr:FlxSprite = cast obj;
            if (spr.graphic == null) spr.makeGraphic(1, 1, FlxColor.TRANSPARENT);
        }
        else if (Std.isOfType(obj, FlxGroup))
        {
            var grp:FlxGroup = cast obj;
            for (member in grp.members) fixBasic(member);
        }
    }

    public static function fixAllInState(state:flixel.FlxState):Void
    {
        if (state == null) return;
        for (member in state.members) fixBasic(member);
        if (state.subState != null) fixAllInState(state.subState);
    }
}