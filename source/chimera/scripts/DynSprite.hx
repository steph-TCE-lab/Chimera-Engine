package chimera.scripts;

import flixel.FlxSprite;
import chimera.codename.CnEvent.CnDynamicFields;

/**
 * FlxSprite con campos libres para scripts: rewriteInlineDataClasses convierte "class X extends FlxSprite { var a; }"
 * en una factory y un FlxSprite normal no admite campos nuevos. CustomInterp.get/set usa __cnGet/__cnSet.
 */
@:keep
class DynSprite extends FlxSprite implements CnDynamicFields
{
    var __fields:Map<String, Dynamic> = new Map();

    public function new(?X:Float = 0, ?Y:Float = 0, ?SimpleGraphic:Dynamic)
    {
        super(X, Y, SimpleGraphic);
    }

    public function __cnHas(f:String):Bool return __fields.exists(f);
    public function __cnGet(f:String):Dynamic return __fields.get(f);
    public function __cnSet(f:String, v:Dynamic):Dynamic
    {
        __fields.set(f, v);
        return v;
    }
}
