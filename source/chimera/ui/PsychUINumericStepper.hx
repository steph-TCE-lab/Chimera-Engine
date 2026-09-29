package chimera.ui;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.math.FlxMath;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.util.FlxColor;
using StringTools;

/**
 * Campo numérico con botones +/- y validación real (min/max/decimales/
 * porcentaje) — extiende PsychUIInputText, así que también se puede
 * escribir el número directamente con teclado, con el mismo cursor real.
 */
class PsychUINumericStepper extends PsychUIInputText
{
    public static final CHANGE_EVENT = "numericstepper_change";

    public var step:Float = 0;
    public var min(default, set):Float = 0;
    public var max(default, set):Float = 0;
    public var decimals(default, set):Int = 0;
    public var isPercent(default, set):Bool = false;
    public var buttonPlus:FlxSprite;
    public var buttonMinus:FlxSprite;

    public var onValueChange:Void->Void;
    public var value(default, set):Float;

    public function new(x:Float = 0, y:Float = 0, step:Float = 1, defValue:Float = 0, min:Float = -999, max:Float = 999, decimals:Int = 0, wid:Int = 60, isPercent:Bool = false)
    {
        super(x, y, wid, "");
        fieldWidth = Std.int(behindText.width + 2);
        @:bypassAccessor this.decimals = decimals;
        @:bypassAccessor this.isPercent = isPercent;
        @:bypassAccessor this.min = min;
        @:bypassAccessor this.max = max;
        this.step = step;
        _updateFilter();

        // Botones +/- generados en código — reemplazan
        // psych-ui/stepper_plus.png y stepper_minus.png (no disponibles).
        buttonPlus = makeStepperButton("+");
        buttonPlus.x = fieldWidth;
        add(buttonPlus);

        buttonMinus = makeStepperButton("-");
        buttonMinus.x = fieldWidth + buttonPlus.width;
        add(buttonMinus);

        unfocus = function() {
            _updateValue();
            _internalOnChange();
        };
        value = defValue;
    }

    function makeStepperButton(symbol:String):FlxSprite
    {
        var spr = new FlxSprite(0, 0).makeGraphic(16, 16, FlxColor.fromRGB(60, 60, 70));
        var txt = new FlxText(0, 0, 16, symbol, 12);
        txt.alignment = FlxTextAlign.CENTER;
        txt.color = FlxColor.WHITE;
        spr.stamp(cast txt, 0, 1);
        return spr;
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        if (FlxG.mouse.justPressed)
        {
            if (buttonPlus != null && buttonPlus.exists && FlxG.mouse.overlaps(buttonPlus, camera))
            {
                value += step;
                _internalOnChange();
            }
            else if (buttonMinus != null && buttonMinus.exists && FlxG.mouse.overlaps(buttonMinus, camera))
            {
                value -= step;
                _internalOnChange();
            }
        }
    }

    function set_value(v:Float):Float
    {
        value = Math.max(min, Math.min(max, v));
        text = Std.string(isPercent ? (value * 100) : value);
        _updateValue();
        return value;
    }

    function set_min(v:Float):Float
    {
        min = v;
        @:bypassAccessor if (min > max) max = min;
        _updateFilter();
        _updateValue();
        return min;
    }

    function set_max(v:Float):Float
    {
        max = v;
        @:bypassAccessor if (max < min) min = max;
        _updateFilter();
        _updateValue();
        return max;
    }

    function set_decimals(v:Int):Int
    {
        decimals = v;
        _updateFilter();
        return decimals;
    }

    function set_isPercent(v:Bool):Bool
    {
        var changed = (isPercent != v);
        isPercent = v;
        _updateFilter();

        if (changed)
        {
            text = Std.string(value * 100);
            _updateValue();
        }
        return isPercent;
    }

    function _updateValue():Void
    {
        var txt = text.replace("%", "");
        if (txt.indexOf("-") > 0) txt = txt.replace("-", "");

        while (txt.indexOf(".") > -1 && txt.indexOf(".") != txt.lastIndexOf("."))
        {
            var lastId = txt.lastIndexOf(".");
            txt = txt.substr(0, lastId) + txt.substring(lastId + 1);
        }

        var val = Std.parseFloat(txt);
        if (Math.isNaN(val)) val = 0;

        if (isPercent) val /= 100;

        if (val < min) val = min;
        else if (val > max) val = max;
        val = FlxMath.roundDecimal(val, decimals);
        @:bypassAccessor value = val;

        if (isPercent) { text = Std.string(val * 100); text += "%"; }
        else text = Std.string(val);

        if (caretIndex > text.length) caretIndex = text.length;
        if (selectIndex > text.length) selectIndex = text.length;
    }

    function _updateFilter():Void
    {
        if (min < 0)
        {
            if (decimals > 0)
                customFilterPattern = isPercent ? ~/[^0-9.%\-]*/g : ~/[^0-9.\-]*/g;
            else
                customFilterPattern = isPercent ? ~/[^0-9%\-]*/g : ~/[^0-9\-]*/g;
        }
        else
        {
            if (decimals > 0)
                customFilterPattern = isPercent ? ~/[^0-9.%]*/g : ~/[^0-9.]*/g;
            else
                customFilterPattern = isPercent ? ~/[^0-9%]*/g : ~/[^0-9]*/g;
        }
    }

    public var broadcastStepperEvent:Bool = true;

    function _internalOnChange():Void
    {
        if (onValueChange != null) onValueChange();
        if (broadcastStepperEvent) PsychUIEventHandler.event(CHANGE_EVENT, this);
    }

    override public function setGraphicSize(width:Float = 0, height:Float = 0):Void
    {
        super.setGraphicSize(width, height);
        behindText.setGraphicSize(width - 32, height - 2);
    }
}
