// Modificado por m28KING para Chimera Engine. Deriva de source/objects/AttachedSprite.hx de Psych Engine (Apache License 2.0); ver THIRD_PARTY_NOTICES.md.
package chimera.ui;

import flixel.FlxSprite;
import flixel.util.FlxColor;
import chimera.backend.Paths;

class AttachedSprite extends FlxSprite
{
    public var sprTracker:FlxSprite;
    public var xAdd:Float = 0;
    public var yAdd:Float = 0;
    public var alphaFollow:Bool = true;
    public var angleFollow:Bool = true;

    public function new(image:String = "", library:String = "")
    {
        super();
        if (image != null && image.length > 0)
        {
            var graphic = Paths.image(image, library);
            if (graphic != null)
                loadGraphic(graphic);
            else
                makeGraphic(1, 1, FlxColor.TRANSPARENT);
        }
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        if (sprTracker != null)
        {
            setPosition(sprTracker.x + xAdd, sprTracker.y + yAdd);
            if (angleFollow) angle = sprTracker.angle;
            if (alphaFollow) alpha = sprTracker.alpha;
        }
    }
}