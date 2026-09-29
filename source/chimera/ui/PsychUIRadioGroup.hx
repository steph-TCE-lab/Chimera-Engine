package chimera.ui;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxCamera;
import flixel.FlxObject;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxMath;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.util.FlxColor;
import flixel.util.FlxDestroyUtil;

/**
 * Grupo de radio buttons (selección única entre varias opciones), con
 * scroll opcional si hay más opciones que las visibles (maxItems).
 *
 * NOTA sobre scroll con rueda del mouse: este componente usa
 * FlxG.mouse.wheel, que tiene un bug real y documentado en targets CPP de
 * HaxeFlixel (a veces siempre devuelve 0 — ver el fix real que se aplicó
 * en ChartingState.hx con un listener de evento nativo). Si el scroll acá
 * no responde, aplicar el mismo patrón.
 */
class PsychUIRadioGroup extends FlxSpriteGroup
{
    public static final CLICK_EVENT = "radiogroup_click";

    public var labels(default, set):Array<String> = [];
    public var radios:Array<PsychUIRadioItem> = [];

    public var space(default, set):Float = 25;
    public var textWidth(default, set):Int = 100;
    public var maxItems(default, set):Int = 0;

    public var stackHorizontal(default, set):Bool = false;

    public var checked(default, set):Int = -1;
    public var checkedRadio(default, set):PsychUIRadioItem;

    public var arrowUp:FlxSprite;
    public var arrowDown:FlxSprite;

    public var onClick:Void->Void;

    var _hitbox:FlxObject;

    public function new(x:Float, y:Float, labels:Array<String>, space:Float = 25, maxItems:Int = 0, isHorizontal:Bool = false, textWidth:Int = 100)
    {
        super(x, y);

        _hitbox = new FlxObject();

        // Flechas generadas en código (texto ▲/▼) — el original cargaba
        // psych-ui/arrow_up.png y arrow_down.png, que no existen acá.
        arrowUp = makeArrowSprite("▲");
        arrowUp.visible = false;
        arrowDown = makeArrowSprite("▼");
        arrowDown.visible = false;

        this.space = space;
        this.textWidth = textWidth;
        @:bypassAccessor if (labels != null) this.labels = labels;
        @:bypassAccessor this.stackHorizontal = isHorizontal;
        this.maxItems = maxItems;
    }

    function makeArrowSprite(symbol:String):FlxSprite
    {
        var spr = new FlxSprite().makeGraphic(24, 18, FlxColor.TRANSPARENT);
        var txt = new FlxText(0, 0, 24, symbol, 14);
        txt.alignment = FlxTextAlign.CENTER;
        txt.color = FlxColor.WHITE;
        spr.stamp(cast txt, 0, 2);
        return spr;
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        _hitbox.x = x;
        _hitbox.y = y;
        _hitbox.width = width;
        _hitbox.height = height;
        if (maxItems > 0 && maxItems < labels.length && FlxG.mouse.wheel != 0 && FlxG.mouse.overlaps(_hitbox, camera))
            curScroll -= FlxG.mouse.wheel;

        var baseY = y + radios.length * space;
        if (stackHorizontal) baseY = y + 25;

        var hasArrowUp = false;
        var hasArrowDown = false;
        if (arrowDown != null && arrowDown.exists && arrowDown.active)
        {
            arrowDown.x = x;
            arrowDown.y = baseY;
            hasArrowDown = true;
        }

        if (arrowUp != null && arrowUp.exists && arrowUp.active)
        {
            arrowUp.x = x;
            arrowUp.y = baseY;
            hasArrowUp = true;
            if (hasArrowDown) arrowDown.x += arrowUp.width + 8;
        }

        if (FlxG.mouse.justPressed)
        {
            if (hasArrowUp && maxItems > 0 && curScroll > 0 && FlxG.mouse.overlaps(arrowUp, camera))
                curScroll--;
            else if (hasArrowDown && maxItems > 0 && curScroll < (labels.length - maxItems) && FlxG.mouse.overlaps(arrowDown, camera))
                curScroll++;
        }
    }

    override public function draw():Void
    {
        super.draw();
        if (arrowUp != null && arrowUp.exists && arrowUp.active) arrowUp.draw();
        if (arrowDown != null && arrowDown.exists && arrowDown.active) arrowDown.draw();
    }

    override public function destroy():Void
    {
        _hitbox = FlxDestroyUtil.destroy(_hitbox);
        arrowUp = FlxDestroyUtil.destroy(arrowUp);
        arrowDown = FlxDestroyUtil.destroy(arrowDown);
        super.destroy();
    }

    public var curScroll(default, set):Int = 0;

    function set_curScroll(v:Int):Int
    {
        var lastScroll = curScroll;
        if (maxItems > 0 && labels.length > maxItems)
        {
            curScroll = Std.int(FlxMath.bound(v, 0, labels.length - maxItems));
            if (arrowUp != null && arrowUp.exists)
            {
                arrowUp.visible = arrowUp.active = true;
                arrowUp.alpha = (curScroll != 0) ? 1 : 0.4;
            }
            if (arrowDown != null && arrowDown.exists)
            {
                arrowDown.visible = arrowDown.active = true;
                arrowDown.alpha = (curScroll != (labels.length - maxItems)) ? 1 : 0.4;
            }
        }
        else
        {
            curScroll = 0;
            if (arrowUp != null && arrowUp.exists) { arrowUp.visible = arrowUp.active = false; arrowUp.alpha = 1; }
            if (arrowDown != null && arrowDown.exists) { arrowDown.visible = arrowDown.active = false; arrowDown.alpha = 1; }
        }
        if (curScroll != lastScroll)
        {
            checked += (lastScroll - curScroll);
            updateRadioItems();
        }
        return curScroll;
    }

    function set_stackHorizontal(v:Bool):Bool
    {
        stackHorizontal = v;
        updateRadioItems();
        return stackHorizontal;
    }

    function set_checked(v:Int):Int
    {
        checked = Std.int(FlxMath.bound(v, -1, Math.min(labels.length - 1, radios.length - 1)));
        @:bypassAccessor checkedRadio = null;
        for (num in 0...radios.length)
        {
            var radio = radios[num];
            radio.checked = (num == checked);
            if (num == checked) { @:bypassAccessor checkedRadio = radio; }
        }
        return checked;
    }

    function set_labels(v:Array<String>):Array<String>
    {
        labels = v;
        updateRadioItems();
        set_checked(checked);
        set_curScroll(curScroll);
        return labels;
    }

    function set_checkedRadio(v:PsychUIRadioItem):PsychUIRadioItem
    {
        checkedRadio = null;
        @:bypassAccessor checked = -1;
        for (num in 0...radios.length)
        {
            var radio = radios[num];
            radio.checked = (v == radio);
            if (v == radio) { checkedRadio = radio; @:bypassAccessor checked = num; }
        }
        return checkedRadio;
    }

    function set_space(v:Float):Float
    {
        space = v;
        for (num in 0...radios.length)
        {
            var radio = radios[num];
            if (!stackHorizontal) radio.y = y + num * space;
            else radio.x = x + num * (textWidth + space);
        }
        return space;
    }

    function set_textWidth(v:Int):Int
    {
        textWidth = v;
        for (radio in radios) radio.text.fieldWidth = textWidth;
        return textWidth;
    }

    function set_maxItems(v:Int):Int
    {
        maxItems = v;
        set_curScroll(curScroll);
        updateRadioItems();
        return maxItems;
    }

    public function updateRadioItems():Void
    {
        if (maxItems > 0)
        {
            for (radio in radios) radio.kill();
            radios = [];
            for (i in 0...maxItems)
            {
                var rad = _addNewRadio();
                if (i >= labels.length) rad.visible = rad.active = false;
            }
        }
        else
        {
            while (radios.length > labels.length)
            {
                radios[radios.length - 1].kill();
                radios.pop();
            }
            while (radios.length < labels.length) _addNewRadio();
        }

        for (num in 0...radios.length)
        {
            var radio = radios[num];
            radio.visible = radio.active = (num < labels.length || labels.length > maxItems);
            radio.label = labels[num + curScroll] != null ? labels[num + curScroll] : "";
            if (!stackHorizontal) { radio.x = x; radio.y = y + num * space; }
            else { radio.x = x + num * (textWidth + space); radio.y = y; }
        }
    }

    override function set_cameras(v:Array<FlxCamera>):Array<FlxCamera>
    {
        if (arrowUp != null && arrowUp.exists) arrowUp.cameras = v;
        if (arrowDown != null && arrowDown.exists) arrowDown.cameras = v;
        return super.set_cameras(v);
    }

    override function set_camera(v:FlxCamera):FlxCamera
    {
        if (arrowUp != null && arrowUp.exists) arrowUp.camera = v;
        if (arrowDown != null && arrowDown.exists) arrowDown.camera = v;
        return super.set_camera(v);
    }

    public var broadcastRadioGroupEvent:Bool = true;

    function _addNewRadio():PsychUIRadioItem
    {
        var radio:PsychUIRadioItem = cast recycle(PsychUIRadioItem);
        radio.onClick = function() {
            checkedRadio = radio;
            if (onClick != null) onClick();
            if (broadcastRadioGroupEvent) PsychUIEventHandler.event(CLICK_EVENT, this);
        };
        radio.visible = radio.active = true;
        radio.text.fieldWidth = textWidth;
        radios.push(radio);
        return cast insert(0, radio);
    }
}

/**
 * Un radio button individual — extiende PsychUICheckBox (círculo relleno
 * en vez de check "X" sería lo ideal visualmente, pero se reutiliza el
 * mismo gráfico generado en código del checkbox por simplicidad, ya que
 * tampoco hay asset real "psych-ui/radio.png" disponible).
 */
class PsychUIRadioItem extends PsychUICheckBox
{
    public function new(x:Float, y:Float, label:String, textWid:Int = 100)
    {
        super(x, y, label, textWid);
        broadcastCheckBoxEvent = false;
    }
}
