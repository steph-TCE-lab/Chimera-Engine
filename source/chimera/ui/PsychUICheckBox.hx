package chimera.ui;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxPoint;
import flixel.text.FlxText;
import flixel.util.FlxColor;

/**
 * Casilla de verificación. El original cargaba un spritesheet
 * "psych-ui/checkbox.png" (2 frames: marcado/desmarcado) que no existe en
 * este proyecto — se reemplaza por un cuadrado generado en código con un
 * check dibujado como texto "X" superpuesto, sin depender de ningún
 * asset externo.
 */
class PsychUICheckBox extends FlxSpriteGroup
{
    public static final CLICK_EVENT = "checkbox_click";

    public var name:String;
    public var box:FlxSprite;
    public var checkMark:FlxText;
    public var text:FlxText;
    public var label(get, set):String;

    public var checked(default, set):Bool = false;
    public var onClick:Void->Void = null;

    public function new(x:Float, y:Float, label:String, textWid:Int = 100, ?callback:Void->Void)
    {
        super(x, y);

        box = new FlxSprite().makeGraphic(16, 16, FlxColor.WHITE);
        box.color = 0xFFAAAAAA;
        add(box);

        checkMark = new FlxText(0, -2, 16, "X", 14);
        checkMark.alignment = flixel.text.FlxText.FlxTextAlign.CENTER;
        checkMark.color = FlxColor.BLACK;
        add(checkMark);

        text = new FlxText(box.width + 4, 0, textWid, label);
        text.y += box.height / 2 - text.height / 2;
        add(text);

        this.onClick = callback;
        checked = false;
    }

    public var broadcastCheckBoxEvent:Bool = true;

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        if (FlxG.mouse.justPressed)
        {
            var screenPos = getScreenPosition(null, camera);
            var mousePos = FlxG.mouse.getViewPosition(camera);
            if (mousePos.x >= screenPos.x && mousePos.x < screenPos.x + width &&
                mousePos.y >= screenPos.y && mousePos.y < screenPos.y + height)
            {
                checked = !checked;
                if (onClick != null) onClick();
                if (broadcastCheckBoxEvent) PsychUIEventHandler.event(CLICK_EVENT, this);
            }
        }
    }

    function set_checked(v:Bool):Bool
    {
        checkMark.visible = v;
        return checked = v;
    }

    function get_label():String return text.text;
    function set_label(v:String):String return text.text = v;
}
