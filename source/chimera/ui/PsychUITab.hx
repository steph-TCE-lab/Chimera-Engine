package chimera.ui;

import flixel.FlxSprite;
import flixel.FlxCamera;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.util.FlxColor;
import flixel.util.FlxDestroyUtil;

/**
 * Una pestaña individual dentro de un PsychUIBox — tiene su propio grupo
 * "menu" donde se agregan los widgets reales de esa pestaña (solo se
 * dibujan/actualizan cuando esta pestaña está seleccionada).
 */
class PsychUITab extends FlxSprite
{
    public var name(default, set):String;
    public var text:FlxText;
    public var menu:FlxSpriteGroup = new FlxSpriteGroup();

    public function new(name:String)
    {
        super();
        makeGraphic(1, 1, FlxColor.WHITE);
        color = FlxColor.BLACK;
        alpha = 0.6;

        this.name = name;
        text = new FlxText(0, 0, 100, name);
        text.alignment = FlxTextAlign.CENTER;
    }

    override public function draw():Void
    {
        super.draw();
        if (visible && text != null && text.exists && text.visible)
        {
            text.x = x;
            text.y = y + height / 2 - text.height / 2;
            text.draw();
        }
    }

    override public function destroy():Void
    {
        text = FlxDestroyUtil.destroy(text);
        menu = FlxDestroyUtil.destroy(menu);
        super.destroy();
    }

    public function updateMenu(parent:PsychUIBox, elapsed:Float):Void
    {
        if (menu != null && menu.exists && menu.active)
        {
            menu.scrollFactor.set(parent.scrollFactor.x, parent.scrollFactor.y);
            menu.update(elapsed);
        }
    }

    public function drawMenu(parent:PsychUIBox):Void
    {
        if (menu != null && menu.exists && menu.visible)
        {
            menu.x = parent.x;
            menu.y = parent.y + parent.tabHeight;
            menu.draw();
        }
    }

    public function resize(width:Int, height:Int):Void
    {
        setGraphicSize(width, height);
        updateHitbox();
        text.fieldWidth = width;
    }

    function set_name(v:String):String
    {
        if (text != null) text.text = v;
        return name = v;
    }

    override function set_cameras(v:Array<FlxCamera>):Array<FlxCamera>
    {
        text.cameras = v;
        menu.cameras = v;
        return super.set_cameras(v);
    }

    override function set_camera(v:FlxCamera):FlxCamera
    {
        text.camera = v;
        menu.camera = v;
        return super.set_camera(v);
    }
}
