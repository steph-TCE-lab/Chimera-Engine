package chimera.ui;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.util.FlxColor;
import chimera.ui.PsychUIBox.UIStyleData;
using StringTools;

/**
 * Menú desplegable (dropdown) — extiende PsychUIInputText, ya que
 * también permite escribir para filtrar la lista mientras se despliega.
 *
 * NOTA sobre scroll: usa FlxG.mouse.wheel directo (mismo bug real de
 * HaxeFlixel documentado en ChartingState.hx) — las flechas ↑↓ del
 * teclado funcionan igual como alternativa mientras está enfocado.
 */
class PsychUIDropDownMenu extends PsychUIInputText
{
    public static final CLICK_EVENT = "dropdown_click";

    public var list(default, set):Array<String> = [];
    public var button:FlxSprite;
    public var onSelect:Int->String->Void;

    public var selectedIndex(default, set):Int = -1;
    public var selectedLabel(default, set):String = null;

    var _curFilter:Array<String>;
    var _itemWidth:Float = 0;

    public function new(x:Float, y:Float, list:Array<String>, callback:Int->String->Void, width:Float = 100)
    {
        super(x, y);
        if (list == null) list = [];

        _itemWidth = width - 2;
        setGraphicSize(width, 20);
        updateHitbox();
        textObj.y += 2;

        // Botón de flecha generado en código — reemplaza
        // psych-ui/dropdown_button.png (no disponible en este proyecto).
        button = new FlxSprite(behindText.width + 1, 0).makeGraphic(20, 20, FlxColor.fromRGB(60, 60, 70));
        var arrowTxt = new FlxText(0, 0, 20, "▼", 12);
        arrowTxt.alignment = FlxTextAlign.CENTER;
        arrowTxt.color = FlxColor.WHITE;
        button.stamp(cast arrowTxt, 0, 4);
        add(button);

        onSelect = callback;

        onChange = function(old:String, cur:String) {
            if (old != cur)
            {
                _curFilter = this.list.filter(function(str:String) return str.startsWith(cur));
                showDropDown(true, 0, _curFilter);
            }
        };
        unfocus = function() {
            showDropDownClickFix();
            showDropDown(false);
        };

        for (option in list) addOption(option);

        selectedIndex = 0;
        showDropDown(false);
    }

    function set_selectedIndex(v:Int):Int
    {
        selectedIndex = v;
        if (selectedIndex < 0 || selectedIndex >= list.length) selectedIndex = -1;

        @:bypassAccessor selectedLabel = list[selectedIndex];
        text = (selectedLabel != null) ? selectedLabel : "";
        return selectedIndex;
    }

    function set_selectedLabel(v:String):String
    {
        var id = list.indexOf(v);
        if (id >= 0)
        {
            @:bypassAccessor selectedIndex = id;
            selectedLabel = v;
            text = selectedLabel;
        }
        else
        {
            @:bypassAccessor selectedIndex = -1;
            selectedLabel = null;
            text = "";
        }
        return selectedLabel;
    }

    var _items:Array<PsychUIDropDownItem> = [];
    public var curScroll:Int = 0;

    override public function update(elapsed:Float):Void
    {
        var lastFocus = PsychUIInputText.focusOn;
        super.update(elapsed);
        if (FlxG.mouse.justPressed)
        {
            if (FlxG.mouse.overlaps(button, camera))
            {
                if (lastFocus != this) PsychUIInputText.focusOn = this;
                else if (PsychUIInputText.focusOn == this) PsychUIInputText.focusOn = null;
            }
        }

        if (lastFocus != PsychUIInputText.focusOn)
        {
            showDropDown(PsychUIInputText.focusOn == this);
        }
        else if (PsychUIInputText.focusOn == this)
        {
            var wheel = FlxG.mouse.wheel;
            if (FlxG.keys.justPressed.UP) wheel++;
            if (FlxG.keys.justPressed.DOWN) wheel--;
            if (wheel != 0) showDropDown(true, curScroll - wheel, _curFilter);
        }
    }

    function showDropDownClickFix():Void
    {
        if (FlxG.mouse.justPressed)
        {
            for (item in _items)
                if (item != null && item.active && item.visible) item.update(0);
        }
    }

    public function showDropDown(vis:Bool = true, scroll:Int = 0, ?onlyAllowed:Array<String>):Void
    {
        if (!vis)
        {
            text = selectedLabel;
            _curFilter = null;
        }

        curScroll = Std.int(Math.max(0, Math.min(onlyAllowed != null ? (onlyAllowed.length - 1) : (list.length - 1), scroll)));
        if (vis)
        {
            var n = 0;
            for (item in _items)
            {
                if (onlyAllowed != null)
                {
                    if (onlyAllowed.contains(item.label)) { item.active = item.visible = (n >= curScroll); n++; }
                    else item.active = item.visible = false;
                }
                else { item.active = item.visible = (n >= curScroll); n++; }
            }

            var txtY = behindText.y + behindText.height + 1;
            for (num in 0..._items.length)
            {
                var item = _items[num];
                if (!item.visible) continue;
                item.x = behindText.x;
                item.y = txtY;
                txtY += item.height;
                item.forceNextUpdate = true;
            }
            bg.scale.y = txtY - behindText.y + 2;
            bg.updateHitbox();
        }
        else
        {
            for (item in _items) item.active = item.visible = false;
            bg.scale.y = 20;
            bg.updateHitbox();
        }
    }

    public var broadcastDropDownEvent:Bool = true;

    function clickedOn(num:Int, label:String):Void
    {
        selectedIndex = num;
        showDropDown(false);
        if (onSelect != null) onSelect(num, label);
        if (broadcastDropDownEvent) PsychUIEventHandler.event(CLICK_EVENT, this);
    }

    function addOption(option:String):Void
    {
        @:bypassAccessor list.push(option);
        var curID = list.length - 1;
        var item:PsychUIDropDownItem = cast recycle(PsychUIDropDownItem, () -> new PsychUIDropDownItem(1, 1, this._itemWidth), true);
        item.cameras = cameras;
        item.label = option;
        item.visible = item.active = false;
        item.onClick = function() clickedOn(curID, option);
        item.forceNextUpdate = true;
        _items.push(item);
        insert(1, item);
    }

    function set_list(v:Array<String>):Array<String>
    {
        var selected = selectedLabel;
        showDropDown(false);

        for (item in _items) item.kill();

        _items = [];
        list = [];
        for (option in v) addOption(option);

        if (selectedLabel != null) selectedLabel = selected;
        return v;
    }
}

class PsychUIDropDownItem extends FlxSpriteGroup
{
    public var hoverStyle:UIStyleData = { bgColor: 0xFF0066FF, textColor: FlxColor.WHITE, bgAlpha: 1 };
    public var normalStyle:UIStyleData = { bgColor: FlxColor.WHITE, textColor: FlxColor.BLACK, bgAlpha: 1 };

    public var bg:FlxSprite;
    public var text:FlxText;

    public function new(x:Float = 0, y:Float = 0, width:Float = 100)
    {
        super(x, y);
        bg = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
        bg.setGraphicSize(width, 20);
        bg.updateHitbox();
        add(bg);

        text = new FlxText(0, 0, width, "", 8);
        text.color = FlxColor.BLACK;
        add(text);
    }

    public var onClick:Void->Void;
    public var forceNextUpdate:Bool = false;

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        if (FlxG.mouse.justMoved || FlxG.mouse.justPressed || forceNextUpdate)
        {
            var overlapped = FlxG.mouse.overlaps(bg, camera);
            var style = overlapped ? hoverStyle : normalStyle;
            bg.color = style.bgColor;
            text.color = style.textColor;
            bg.alpha = style.bgAlpha;
            forceNextUpdate = false;

            if (overlapped && FlxG.mouse.justPressed && onClick != null) onClick();
        }

        text.x = bg.x;
        text.y = bg.y + bg.height / 2 - text.height / 2;
    }

    public var label(default, set):String;

    function set_label(v:String):String
    {
        label = v;
        text.text = v;
        bg.scale.y = text.height + 6;
        bg.updateHitbox();
        return v;
    }
}
