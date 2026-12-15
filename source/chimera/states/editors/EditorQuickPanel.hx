package chimera.states.editors;

import flixel.FlxG;
import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.FlxSubState;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import chimera.backend.Paths;
import openfl.display.BitmapData;
import openfl.display.Shape;
import flixel.graphics.FlxGraphic;
import chimera.ui.PsychUIInputText;

class EditorQuickPanel extends FlxSubState
{
    static inline var PANEL_W:Int = 520;
    static inline var BTN_H:Int = 44;
    static inline var BTN_GAP:Int = 8;

    var title:String;
    var cameraOverride:FlxCamera;
    var entries:Array<{type:String, label:String, color:FlxColor, action:Void->Void}> = [];
    var buttonSprites:Array<FlxSprite> = [];
    var buttonTexts:Array<FlxText> = [];
    var hoveredIndex:Int = -1;

    var scrollOffset:Float = 0;
    var contentH:Float = 0;
    var saveStyle:Bool = false;
    var subtitle:String = "";
    var details:Map<Int, String> = new Map();
    var visualItems:Array<{sprite:FlxSprite, y:Float, alpha:Float}> = [];
    var rowBorders:Array<FlxSprite> = [];
    var rowDetails:Array<FlxText> = [];
    var rowArrows:Array<FlxText> = [];
    var rowLevels:Array<Float> = [];
    var enterTime:Float = 0;
    var panelWidth:Float = PANEL_W;
    var backdrop:FlxSprite;
    var preferKeyboard:Bool = false;
    var lastMouseX:Float = 0;
    var lastMouseY:Float = 0;
    var inputWidget:PsychUIInputText;
    var inputError:FlxText;
    var inputFocused:Bool = false;
    var inputSubmitRequested:Bool = false;
    var inputConfig:{value:String, confirm:String->Void, validate:String->String};

    public function setInputField(value:String, confirm:String->Void, validate:String->String):Void
    {
        saveStyle = true;
        inputConfig = {value: value, confirm: confirm, validate: validate};
        addDetailButton("Aplicar", "Confirmar el valor escrito", EditorTheme.COL_ACCENT, submitInput);
        addDetailButton("Cancelar", "Conservar el valor anterior", EditorTheme.COL_TEXT_DIM, function() close());
    }

    function submitInput():Void
    {
        var value = inputWidget.text;
        var error = inputConfig.validate(value);
        if (error != null && error.length > 0)
        {
            inputError.text = error;
            PsychUIInputText.focusOn = inputWidget;
            return;
        }
        var confirm = inputConfig.confirm;
        close();
        confirm(value);
    }

    public function setSaveStyle(subtitle:String):Void
    {
        saveStyle = true;
        this.subtitle = subtitle;
    }

    public function addDetailButton(label:String, detail:String, color:FlxColor, action:Void->Void):Void
    {
        details.set(entries.length, detail);
        addButton(label, color, action);
    }

    public function new(title:String)
    {
        super();
        this.title = title;
    }

    public function addButton(label:String, color:FlxColor, action:Void->Void):Void
    {
        entries.push({type: "button", label: label, color: color, action: action});
    }

    public function addNavButton(label:String, color:FlxColor, buildTarget:Void->flixel.FlxSubState):Void
    {
        entries.push({type: "button", label: label, color: color, action: function() {
            var target = buildTarget();
            close();
            if (_openerState != null) _openerState.openSubState(target);
        }});
    }

    var _openerState:flixel.FlxState;
    public function setOpener(state:flixel.FlxState):Void { _openerState = state; }
    public function setCamera(camera:FlxCamera):Void { cameraOverride = camera; }

    function addPanelObject<T:FlxSprite>(object:T):T
    {
        if (cameraOverride != null) object.cameras = [cameraOverride];
        add(object);
        if (saveStyle) visualItems.push({sprite: object, y: object.y, alpha: object.alpha});
        return object;
    }

    public function addSeparator(label:String):Void
    {
        entries.push({type: "separator", label: label, color: EditorTheme.COL_TEXT_DIM, action: null});
    }

    public function addInfo(label:String):Void
    {
        entries.push({type: "info", label: label, color: EditorTheme.COL_TEXT, action: null});
    }

    var curSelection:Int = 0;
    public var fontOverride:String = null;
    public var boldText:Bool = false;

    override public function create():Void
    {
        super.create();
        FlxG.mouse.visible = true;
        lastMouseX = FlxG.mouse.viewX;
        lastMouseY = FlxG.mouse.viewY;

        var font = fontOverride!=null ? fontOverride : Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        if (saveStyle)
        {
            buildSavePanel(font);
            animateSavePanel(0);
            return;
        }

        var dim = new FlxSprite(0, 0).makeGraphic(FlxG.width, FlxG.height, FlxColor.fromRGB(0, 0, 0, 150));
        addPanelObject(dim);

        var panelH = Std.int(Math.min(FlxG.height - 80, 60 + entries.length * (BTN_H + BTN_GAP) + 20));
        var panelX = (FlxG.width - PANEL_W) / 2;
        var panelY = (FlxG.height - panelH) / 2;

        var panelBg = new FlxSprite(panelX, panelY).makeGraphic(PANEL_W, panelH, EditorTheme.COL_PANEL);
        addPanelObject(panelBg);
        var panelEdge = new FlxSprite(panelX, panelY).makeGraphic(PANEL_W, 4, EditorTheme.COL_PANEL_EDGE);
        addPanelObject(panelEdge);

        var titleTxt = new FlxText(panelX + 16, panelY + 12, PANEL_W - 32, title, 22);
        titleTxt.setFormat(font, 22, EditorTheme.COL_ACCENT, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        titleTxt.bold = boldText;
        addPanelObject(titleTxt);

        var closeBtn = new FlxSprite(panelX + PANEL_W - 40, panelY + 8).makeGraphic(32, 32, FlxColor.fromRGB(180, 50, 50));
        addPanelObject(closeBtn);
        var closeTxt = new FlxText(panelX + PANEL_W - 40, panelY + 8, 32, "X", 20);
        closeTxt.setFormat(font, 20, FlxColor.WHITE, FlxTextAlign.CENTER);
        closeTxt.bold = boldText;
        addPanelObject(closeTxt);

        var y = panelY + 56;
        for (i in 0...entries.length)
        {
            var e = entries[i];
            if (e.type == "separator")
            {
                var sepTxt = new FlxText(panelX + 16, y + 6, PANEL_W - 32, e.label, 15);
                sepTxt.setFormat(font, 15, EditorTheme.COL_TEXT_DIM, FlxTextAlign.LEFT);
                sepTxt.bold = boldText;
                addPanelObject(sepTxt);
                buttonSprites.push(null);
                buttonTexts.push(sepTxt);
                y += 30;
                continue;
            }

            if (e.type == "info")
            {
                var infoTxt = new FlxText(panelX + 16, y + 10, PANEL_W - 32, e.label, 15);
                infoTxt.setFormat(font, 15, e.color, FlxTextAlign.LEFT);
                infoTxt.bold = boldText;
                addPanelObject(infoTxt);
                buttonSprites.push(null);
                buttonTexts.push(infoTxt);
                y += BTN_H;
                continue;
            }

            var btnBg = new FlxSprite(panelX + 16, y).makeGraphic(PANEL_W - 32, BTN_H, FlxColor.fromRGB(50, 42, 68));
            addPanelObject(btnBg);
            var btnEdge = new FlxSprite(panelX + 16, y).makeGraphic(4, BTN_H, e.color);
            addPanelObject(btnEdge);
            var btnTxt = new FlxText(panelX + 32, y + 12, PANEL_W - 64, e.label, 17);
            btnTxt.setFormat(font, 17, EditorTheme.COL_TEXT, FlxTextAlign.LEFT);
            btnTxt.bold = boldText;
            addPanelObject(btnTxt);

            buttonSprites.push(btnBg);
            buttonTexts.push(btnTxt);
            y += BTN_H + BTN_GAP;
        }

        var hint = new FlxText(panelX, panelY + panelH + 8, PANEL_W, "Click en una opción, o ↑↓ + ENTER — TAB / ESC para cerrar", 13);
        hint.setFormat(font, 13, EditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
        hint.bold = boldText;
        addPanelObject(hint);

        this.closeBtnSprite = closeBtn;
        this.panelXCache = panelX;
        this.panelYCache = panelY;

        updateSelectionHighlight();
    }

    var closeBtnSprite:FlxSprite;
    var panelXCache:Float;
    var panelYCache:Float;

    function roundedBox(x:Float, y:Float, width:Float, height:Float, radius:Float, color:FlxColor):FlxSprite
    {
        var bitmapW = Std.int(Math.ceil(width));
        var bitmapH = Std.int(Math.ceil(height));
        var key = '_editorSaveBox_${bitmapW}_${bitmapH}_$radius';
        var graphic = FlxG.bitmap.get(key);
        if (graphic == null || graphic.bitmap == null)
        {
            var shape = new Shape();
            shape.graphics.beginFill(0xFFFFFF, 1);
            shape.graphics.drawRoundRect(0, 0, bitmapW, bitmapH, radius * 2, radius * 2);
            shape.graphics.endFill();
            var bitmap = new BitmapData(bitmapW, bitmapH, true, 0);
            bitmap.draw(shape, null, null, null, null, true);
            graphic = FlxGraphic.fromBitmapData(bitmap, false, key);
        }
        var sprite = new FlxSprite(x, y).loadGraphic(graphic);
        sprite.color = color;
        return sprite;
    }

    function panelText(x:Float, y:Float, width:Float, text:String, size:Int, color:FlxColor, font:String):FlxText
    {
        var label = new FlxText(x, y, width, text, size);
        label.setFormat(font, size, color, FlxTextAlign.LEFT);
        label.bold = boldText;
        return addPanelObject(label);
    }

    function buildSavePanel(font:String):Void
    {
        panelWidth = Math.min(580, FlxG.width - 48);
        var buttons = 0;
        var extraHeight:Float = inputConfig != null ? 100 : 0;
        for (entry in entries)
        {
            if (entry.type == "button") buttons++;
            else extraHeight += entry.type == "info" ? 64 : 28;
        }
        var rowHeight = Math.max(48, Math.min(68, (FlxG.height - 240 - extraHeight) / Math.max(1, buttons) - 8));
        var panelH = 164 + extraHeight + buttons * (rowHeight + 8);
        panelXCache = (FlxG.width - panelWidth) / 2;
        panelYCache = (FlxG.height - panelH) / 2;
        var x = panelXCache;
        var y = panelYCache;

        var dim = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
        backdrop = dim;
        dim.alpha = 0.72;
        addPanelObject(dim);
        var shadow = roundedBox(x - 5, y + 10, panelWidth + 10, panelH + 8, 24, FlxColor.BLACK);
        shadow.alpha = 0.3;
        addPanelObject(shadow);
        addPanelObject(roundedBox(x - 1, y - 1, panelWidth + 2, panelH + 2, 20, 0xFF65537E));
        addPanelObject(roundedBox(x, y, panelWidth, panelH, 18, 0xFF22202F));
        addPanelObject(roundedBox(x + 22, y, panelWidth - 44, 3, 3, 0xFFB887FF));
        panelText(x + 26, y + 18, panelWidth - 90, "CHIMERA / CHART EDITOR", 11, 0xFFB99BE7, font);
        panelText(x + 26, y + 40, panelWidth - 90, title, 24, 0xFFFAF7FF, font);
        panelText(x + 26, y + 76, panelWidth - 52, subtitle, 13, 0xFFAAA3B8, font);
        closeBtnSprite = addPanelObject(roundedBox(x + panelWidth - 52, y + 18, 30, 30, 8, 0xFF393345));
        var closeText = panelText(x + panelWidth - 52, y + 22, 30, "X", 16, 0xFFCCC1DD, font);
        closeText.alignment = FlxTextAlign.CENTER;

        var rowY = y + 110;
        if (inputConfig != null)
        {
            addPanelObject(roundedBox(x + 24, rowY, panelWidth - 48, 48, 10, 0xFFB887FF));
            inputWidget = new PsychUIInputText(x + 30, rowY + 9, Std.int(panelWidth - 64), inputConfig.value, 20);
            inputWidget.onPressEnter = function(_) { inputSubmitRequested = true; };
            inputWidget.textObj.setFormat(font, 20, 0xFFF0EDF8, FlxTextAlign.LEFT);
            inputWidget.textObj.bold = boldText;
            inputWidget.behindText.color = 0xFF181622;
            inputWidget.bg.color = 0xFF181622;
            addPanelObject(inputWidget);
            inputError = panelText(x + 26, rowY + 58, panelWidth - 52, "", 12, EditorTheme.COL_WARN, font);
            rowY += 100;
        }
        for (i in 0...entries.length)
        {
            var entry = entries[i];
            rowBorders.push(null);
            rowDetails.push(null);
            rowArrows.push(null);
            rowLevels.push(0);
            if (entry.type != "button")
            {
                var info = panelText(x + 26, rowY + 2, panelWidth - 52, entry.label, 13, 0xFFAAA3B8, font);
                buttonSprites.push(null);
                buttonTexts.push(info);
                rowY += entry.type == "info" ? Math.max(64, info.height + 12) : 28;
                continue;
            }
            rowBorders[i] = addPanelObject(roundedBox(x + 23, rowY - 1, panelWidth - 46, rowHeight + 2, 12, entry.color));
            var bg = addPanelObject(roundedBox(x + 24, rowY, panelWidth - 48, rowHeight, 10, 0xFF2A2738));
            var detail = details.get(i);
            var labelY = rowY + (detail != null ? 10 : (rowHeight - 22) / 2);
            var label = panelText(x + 42, labelY, panelWidth - 110, entry.label, 17, 0xFFE9E3F4, font);
            if (detail != null)
                rowDetails[i] = panelText(x + 42, rowY + 34, panelWidth - 110, detail, 12, 0xFFB0A6C0, font);
            rowArrows[i] = panelText(x + panelWidth - 60, rowY + (rowHeight - 22) / 2, 24, ">", 18, entry.color, font);
            buttonSprites.push(bg);
            buttonTexts.push(label);
            rowY += rowHeight + 8;
        }
        panelText(x + 26, y + panelH - 36, panelWidth - 52, inputConfig != null ? "ENTER Aplicar   ESC Cancelar" : "↑↓ Elegir   ENTER Confirmar   ESC Cancelar", 12, 0xFF9C93AC, font);
        for (i in 0...entries.length)
            if (entries[i].type == "button") { curSelection = i; break; }
    }

    function animateSavePanel(elapsed:Float):Void
    {
        enterTime = Math.min(0.18, enterTime + elapsed);
        var t = enterTime / 0.18;
        var eased = 1 - Math.pow(1 - t, 3);
        for (item in visualItems)
        {
            item.sprite.alpha = item.alpha * eased;
            item.sprite.y = item.y + (item.sprite == backdrop ? 0 : (1 - eased) * 12);
        }
        var blend = 1 - Math.exp(-18 * elapsed);
        for (i in 0...buttonSprites.length)
        {
            var bg = buttonSprites[i];
            if (bg == null) continue;
            var active = hoveredIndex >= 0 ? i == hoveredIndex : i == curSelection;
            rowLevels[i] += ((active ? 1.0 : 0.0) - rowLevels[i]) * blend;
            var level = rowLevels[i];
            bg.color = FlxColor.interpolate(0xFF2A2738, 0xFF3B3052, level);
            rowBorders[i].alpha = eased * (0.08 + level * 0.8);
            buttonTexts[i].x = panelXCache + 42 + level * 3;
            if (rowDetails[i] != null) rowDetails[i].x = panelXCache + 42 + level * 3;
            rowArrows[i].x = panelXCache + panelWidth - 60 + level * 3;
        }
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        if (saveStyle)
        {
            if (FlxG.mouse.viewX != lastMouseX || FlxG.mouse.viewY != lastMouseY || FlxG.mouse.justPressed)
                preferKeyboard = false;
            if (FlxG.keys.justPressed.UP || FlxG.keys.justPressed.DOWN) preferKeyboard = true;
            lastMouseX = FlxG.mouse.viewX;
            lastMouseY = FlxG.mouse.viewY;
            animateSavePanel(elapsed);
            if (enterTime < 0.12) return;
            if (inputWidget != null && !inputFocused)
            {
                inputFocused = true;
                PsychUIInputText.focusOn = inputWidget;
                inputWidget.selectIndex = 0;
                inputWidget.caretIndex = inputWidget.text.length;
                inputWidget.updateCaret();
            }
        }

        if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.TAB)
        {
            close();
            return;
        }

        if (FlxG.mouse.justPressed && closeBtnSprite != null && mouseOverSprite(closeBtnSprite))
        {
            close();
            return;
        }

        if (inputSubmitRequested)
        {
            inputSubmitRequested = false;
            submitInput();
            return;
        }
        if (inputWidget != null && (FlxG.keys.justPressed.UP || FlxG.keys.justPressed.DOWN))
            PsychUIInputText.focusOn = null;

        var selectableIndices = [for (i in 0...entries.length) if (entries[i].type == "button") i];
        if (selectableIndices.length > 0)
        {
            if (FlxG.keys.justPressed.UP)
            {
                var pos = selectableIndices.indexOf(curSelection);
                pos = (pos <= 0) ? selectableIndices.length - 1 : pos - 1;
                curSelection = selectableIndices[pos];
                updateSelectionHighlight();
            }
            if (FlxG.keys.justPressed.DOWN)
            {
                var pos = selectableIndices.indexOf(curSelection);
                pos = (pos < 0 || pos >= selectableIndices.length - 1) ? 0 : pos + 1;
                curSelection = selectableIndices[pos];
                updateSelectionHighlight();
            }
            if (FlxG.keys.justPressed.ENTER && curSelection >= 0 && curSelection < entries.length)
            {
                triggerEntry(curSelection);
                return;
            }
        }

        hoveredIndex = -1;
        for (i in 0...buttonSprites.length)
        {
            var spr = buttonSprites[i];
            if (spr == null) continue;
            if (mouseOverSprite(spr))
            {
                hoveredIndex = saveStyle && preferKeyboard ? -1 : i;
                if (FlxG.mouse.justPressed)
                {
                    triggerEntry(i);
                    return;
                }
                break;
            }
        }
        updateSelectionHighlight();
    }

    function mouseOverSprite(spr:FlxSprite):Bool
    {
        // FlxG.mouse.overlaps convierte el mouse al espacio de la cámara indicada; comparar screenX/Y contra spr.x/y
        // falla en cuanto la cámara tiene zoom o scroll.
        return FlxG.mouse.overlaps(spr, cameraOverride != null ? cameraOverride : FlxG.camera);
    }

    function triggerEntry(index:Int):Void
    {
        if (index < 0 || index >= entries.length) return;
        var e = entries[index];
        if (e.type != "button" || e.action == null) return;
        curSelection = index;

        e.action();
    }

    function updateSelectionHighlight():Void
    {
        if (saveStyle) return;
        for (i in 0...buttonSprites.length)
        {
            var spr = buttonSprites[i];
            if (spr == null) continue;
            var isActive = (i == curSelection) || (i == hoveredIndex);
            spr.color = isActive ? FlxColor.fromRGB(90, 70, 130) : FlxColor.fromRGB(50, 42, 68);
            spr.alpha = 1;
            spr.scale.set(isActive ? 1.02 : 1, 1);

            var txt = buttonTexts[i];
            if (txt != null) txt.color = isActive ? FlxColor.WHITE : EditorTheme.COL_TEXT;
        }
    }
}
