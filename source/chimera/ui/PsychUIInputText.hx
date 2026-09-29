package chimera.ui;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxObject;
import flixel.group.FlxSpriteGroup;
import flixel.input.keyboard.FlxKey;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.util.FlxDestroyUtil;
import flash.events.KeyboardEvent;
import lime.system.Clipboard;

enum abstract AccentCode(Int) from Int from UInt to Int to UInt
{
    var NONE = -1;
    var GRAVE = 0;
    var ACUTE = 1;
    var CIRCUMFLEX = 2;
    var TILDE = 3;
}

enum abstract FilterMode(Int) from Int from UInt to Int to UInt
{
    var NO_FILTER:Int = 0;
    var ONLY_ALPHA:Int = 1;
    var ONLY_NUMERIC:Int = 2;
    var ONLY_ALPHANUMERIC:Int = 3;
    var ONLY_HEXADECIMAL:Int = 4;
    var CUSTOM_FILTER:Int = 5;
}

enum abstract CaseMode(Int) from Int from UInt to Int to UInt
{
    var ALL_CASES:Int = 0;
    var UPPER_CASE:Int = 1;
    var LOWER_CASE:Int = 2;
}

/**
 * Campo de texto editable real — cursor visual, selección con SHIFT,
 * cortar/copiar/pegar con Ctrl+X/C/V, soporte de acentos internacionales
 * (á, ñ, ç, etc. vía teclas muertas), navegación por palabra con Ctrl+←→.
 * Muchísimo más completo que el sistema de "buffer + tecla por tecla" que
 * usaban los editores de Chimera hasta ahora.
 */
class PsychUIInputText extends FlxSpriteGroup
{
    public static final CHANGE_EVENT = "inputtext_change";

    static final KEY_TILDE = 126;
    static final KEY_ACUTE = 180;

    public static var focusOn(default, set):PsychUIInputText = null;

    public var name:String;
    public var bg:FlxSprite;
    public var behindText:FlxSprite;
    public var selection:FlxSprite;
    public var textObj:FlxText;
    public var caret:FlxSprite;
    public var onChange:String->String->Void;

    public var fieldWidth(default, set):Int = 0;
    public var maxLength(default, set):Int = 0;
    public var passwordMask(default, set):Bool = false;
    public var text(default, set):String = null;

    public var forceCase(default, set):CaseMode = ALL_CASES;
    public var filterMode(default, set):FilterMode = NO_FILTER;
    public var customFilterPattern(default, set):EReg;

    // El resaltado de selección se muestra con el sprite "selection"
    // (rectángulo azul detrás del texto) — se quitó la dependencia de
    // FlxTextFormat.addFormat/removeFormat (cambiar el color del texto
    // seleccionado carácter por carácter) porque esa clase daba "Type not
    // found" en la versión de Flixel de este proyecto. El sprite de
    // selección ya deja perfectamente claro qué está seleccionado.

    public function new(x:Float = 0, y:Float = 0, wid:Int = 100, text:String = "", size:Int = 8)
    {
        super(x, y);
        bg = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
        behindText = new FlxSprite(1, 1).makeGraphic(1, 1, FlxColor.WHITE);
        selection = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
        textObj = new FlxText(1, 1, Math.max(1, wid - 2), "", size);
        caret = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
        add(bg); add(behindText); add(selection); add(textObj); add(caret);

        textObj.color = FlxColor.BLACK;
        textObj.textField.selectable = false;
        textObj.textField.wordWrap = false;
        textObj.textField.multiline = false;
        selection.color = FlxColor.BLUE;

        fieldWidth = wid;
        setGraphicSize(wid + 2, textObj.height + 2);
        updateHitbox();
        this.text = text;

        FlxG.stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
    }

    public var selectIndex:Int = -1;
    public var caretIndex(default, set):Int = -1;
    var _caretTime:Float = 0;

    var _nextAccent:AccentCode = NONE;
    public var inInsertMode:Bool = false;

    function onKeyDown(e:KeyboardEvent):Void
    {
        if (focusOn != this) return;

        var keyCode:Int = e.keyCode;
        var charCode:Int = e.charCode;
        var flxKey:FlxKey = cast keyCode;

        switch (keyCode)
        {
            case 231: charCode = e.shiftKey ? 0xC7 : 0xE7; // ç / Ç
        }

        if (e.controlKey)
        {
            switch (flxKey)
            {
                case A:
                    selectIndex = Std.int(Math.min(0, text.length - 1));
                    caretIndex = text.length;

                case X, C:
                    if (caretIndex >= 0 && selectIndex != 0 && caretIndex != selectIndex)
                    {
                        Clipboard.text = text.substring(caretIndex, selectIndex);
                        if (flxKey == X) deleteSelection();
                    }

                case V:
                    if (Clipboard.text == null) return;
                    if (selectIndex > -1 && selectIndex != caretIndex) deleteSelection();
                    var lastText = text;
                    text = text.substring(0, caretIndex) + Clipboard.text + text.substring(caretIndex);
                    caretIndex += Clipboard.text.length;
                    if (onChange != null) onChange(lastText, text);
                    if (broadcastInputTextEvent) PsychUIEventHandler.event(CHANGE_EVENT, this);

                case BACKSPACE:
                    if (selectIndex < 0 || selectIndex == caretIndex)
                    {
                        var lastText = text;
                        var deletedText = text.substr(0, Std.int(Math.max(0, caretIndex - 1)));
                        var space = deletedText.lastIndexOf(" ");
                        if (space > -1 && space != caretIndex - 1)
                        {
                            var start = deletedText.substring(0, space + 1);
                            var end = text.substring(caretIndex);
                            caretIndex -= Std.int(Math.max(0, text.length - (start.length + end.length)));
                            text = start + end;
                        }
                        else
                        {
                            text = text.substring(caretIndex);
                            caretIndex = 0;
                        }
                        selectIndex = -1;
                        if (onChange != null) onChange(lastText, text);
                        if (broadcastInputTextEvent) PsychUIEventHandler.event(CHANGE_EVENT, this);
                    }
                    else deleteSelection();

                case DELETE:
                    if (selectIndex < 0 || selectIndex == caretIndex)
                    {
                        var deletedText = text.substring(caretIndex);
                        var spc = 0;
                        var space = deletedText.indexOf(" ");
                        while (deletedText.substr(spc, 1) == " ")
                        {
                            spc++;
                            space = deletedText.substr(spc).indexOf(" ");
                        }
                        var lastText = text;
                        if (space > -1) text = text.substr(0, caretIndex) + text.substring(caretIndex + space + spc);
                        else text = text.substr(0, caretIndex);
                        if (onChange != null) onChange(lastText, text);
                        if (broadcastInputTextEvent) PsychUIEventHandler.event(CHANGE_EVENT, this);
                    }
                    else deleteSelection();

                case LEFT:
                    if (caretIndex > 0)
                    {
                        do
                        {
                            caretIndex--;
                            var a = text.substr(caretIndex - 1, 1);
                            var b = text.substr(caretIndex, 1);
                            if (a == " " && b != " ") break;
                        }
                        while (caretIndex > 0);
                    }

                case RIGHT:
                    if (caretIndex < text.length)
                    {
                        do
                        {
                            caretIndex++;
                            var a = text.substr(caretIndex - 1, 1);
                            var b = text.substr(caretIndex, 1);
                            if (a != " " && b == " ") break;
                        }
                        while (caretIndex < text.length);
                    }

                default:
            }
            updateCaret();
            return;
        }

        var ignored = [SHIFT, CONTROL, ESCAPE];
        if (ignored.contains(flxKey)) return;

        var lastAccent = _nextAccent;
        switch (keyCode)
        {
            case KEY_TILDE:
                _nextAccent = !e.shiftKey ? TILDE : CIRCUMFLEX;
                if (lastAccent == NONE) return;
            case KEY_ACUTE:
                _nextAccent = !e.shiftKey ? ACUTE : GRAVE;
                if (lastAccent == NONE) return;
            default:
                lastAccent = NONE;
        }

        switch (flxKey)
        {
            case LEFT:
                if (!FlxG.keys.pressed.SHIFT) selectIndex = -1;
                else if (selectIndex == -1) selectIndex = caretIndex;
                caretIndex = Std.int(Math.max(0, caretIndex - 1));

            case RIGHT:
                if (!FlxG.keys.pressed.SHIFT) selectIndex = -1;
                else if (selectIndex == -1) selectIndex = caretIndex;
                caretIndex = Std.int(Math.min(text.length, caretIndex + 1));

            case HOME:
                if (!FlxG.keys.pressed.SHIFT) selectIndex = -1;
                else if (selectIndex == -1) selectIndex = caretIndex;
                caretIndex = 0;

            case END:
                if (!FlxG.keys.pressed.SHIFT) selectIndex = -1;
                else if (selectIndex == -1) selectIndex = caretIndex;
                caretIndex = text.length;

            case INSERT:
                inInsertMode = !inInsertMode;

            case BACKSPACE:
                if (caretIndex <= 0) return;
                if (selectIndex > -1 && selectIndex != caretIndex) deleteSelection();
                else
                {
                    var lastText = text;
                    text = text.substring(0, caretIndex - 1) + text.substring(caretIndex);
                    caretIndex--;
                    if (onChange != null) onChange(lastText, text);
                    if (broadcastInputTextEvent) PsychUIEventHandler.event(CHANGE_EVENT, this);
                }
                _nextAccent = NONE;

            case DELETE:
                if (selectIndex > -1 && selectIndex != caretIndex) { deleteSelection(); updateCaret(); return; }
                if (caretIndex >= text.length) return;
                var lastText = text;
                if (caretIndex < 1) text = text.substr(1);
                else text = text.substring(0, caretIndex) + text.substring(caretIndex + 1);
                if (caretIndex >= text.length) caretIndex = text.length;
                if (onChange != null) onChange(lastText, text);
                if (broadcastInputTextEvent) PsychUIEventHandler.event(CHANGE_EVENT, this);

            case SPACE:
                if (_nextAccent != NONE) _typeLetter(getAccentCharCode(_nextAccent));
                else _typeLetter(charCode);
                _nextAccent = NONE;

            case A, O:
                var grave = 0x0; var capital = 0x0;
                switch (flxKey) { case A: grave = 0xC0; capital = 0x41; case O: grave = 0xD2; capital = 0x4f; default: }
                if (_nextAccent != NONE) charCode += grave - capital + _nextAccent;
                _typeLetter(charCode);
                _nextAccent = NONE;

            case E, I, U:
                var grave = 0x0; var capital = 0x0;
                switch (flxKey)
                {
                    case E: grave = 0xC8; capital = 0x45;
                    case I: grave = 0xCC; capital = 0x49;
                    case U: grave = 0xD9; capital = 0x55;
                    default:
                }
                if (_nextAccent == GRAVE || _nextAccent == ACUTE || _nextAccent == CIRCUMFLEX) charCode += grave - capital + _nextAccent;
                else if (_nextAccent == TILDE) _typeLetter(getAccentCharCode(_nextAccent));
                _typeLetter(charCode);
                _nextAccent = NONE;

            case N:
                if (_nextAccent == TILDE) charCode += 0xD1 - 0x4E;
                else _typeLetter(getAccentCharCode(_nextAccent));
                _typeLetter(charCode);
                _nextAccent = NONE;

            case ESCAPE:
                focusOn = null;

            case ENTER:
                onPressEnter(e);

            default:
                if (charCode < 1)
                    if ((charCode = getAccentCharCode(_nextAccent)) < 1) return;
                if (lastAccent != NONE) _typeLetter(getAccentCharCode(lastAccent));
                else if (_nextAccent != NONE) _typeLetter(getAccentCharCode(_nextAccent));
                _typeLetter(charCode);
                _nextAccent = NONE;
        }
        updateCaret();
    }

    public dynamic function onPressEnter(e:KeyboardEvent):Void
        focusOn = null;

    public var unfocus:Void->Void;

    static function set_focusOn(v:PsychUIInputText):PsychUIInputText
    {
        if (focusOn != null && focusOn != v && focusOn.exists)
        {
            if (focusOn.unfocus != null) focusOn.unfocus();
            focusOn.resetCaret();
        }
        return focusOn = v;
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        if (FlxG.mouse.justPressed)
        {
            if (FlxG.mouse.overlaps(behindText, camera))
            {
                if (!FlxG.keys.pressed.SHIFT) selectIndex = -1;
                else if (selectIndex == -1) selectIndex = caretIndex;
                focusOn = this;
                caretIndex = 0;
                var lastBound:Float = 0;
                var textObjX = textObj.getScreenPosition(camera).x;
                var mousePosX = FlxG.mouse.getViewPosition(camera).x;
                var txtX = textObjX - textObj.textField.scrollH;

                for (i in 0..._boundaries.length)
                {
                    var bound = _boundaries[i];
                    if (mousePosX >= txtX + (bound - lastBound) / 2)
                    {
                        caretIndex = i + 1;
                        txtX += bound - lastBound;
                        lastBound = bound;
                    }
                    else break;
                }
                updateCaret();
            }
            else if (focusOn == this) focusOn = null;
        }

        if (focusOn == this)
        {
            _caretTime = (_caretTime + elapsed) % 1;
            if (textObj != null && textObj.exists)
            {
                var drewSelection = false;
                if (selection != null && selection.exists)
                {
                    if (selectIndex != -1 && selectIndex != caretIndex) { selection.visible = true; drewSelection = true; }
                    else selection.visible = false;
                }
                if (caret != null && caret.exists)
                {
                    if (!drewSelection && _caretTime < 0.5 && caret.x >= textObj.x) { caret.visible = true; caret.color = textObj.color; }
                    else caret.visible = false;
                }
            }
        }
        else
        {
            _caretTime = 0;
            inInsertMode = false;
            if (selection != null && selection.exists) selection.visible = false;
            if (caret != null && caret.exists) caret.visible = false;
        }
    }

    public function resetCaret():Void
    {
        selectIndex = -1;
        caretIndex = 0;
        updateCaret();
    }

    public function updateCaret():Void
    {
        if (textObj == null || !textObj.exists) return;

        var textField = textObj.textField;
        textField.setSelection(caretIndex, caretIndex);
        _caretTime = 0;
        if (caret != null && caret.exists)
        {
            caret.y = textObj.y + 2;
            caret.x = textObj.x + 1 - textObj.textField.scrollH;
            if (caretIndex > 0)
                caret.x += _boundaries[Std.int(Math.max(0, Math.min(_boundaries.length - 1, caretIndex - 1)))];
        }

        if (selection != null && selection.exists)
        {
            selection.y = textObj.y + 2;
            selection.x = textObj.x + 1 - textObj.textField.scrollH;
            if (selectIndex > 0)
                selection.x += _boundaries[Std.int(Math.max(0, Math.min(_boundaries.length - 1, selectIndex - 1)))];

            selection.scale.y = textField.textHeight;
            selection.scale.x = caret.x - selection.x;
            if (selection.scale.x < 0) { selection.scale.x = Math.abs(selection.scale.x); selection.x -= selection.scale.x; }

            if (selection.x < textObj.x)
            {
                var diff = textObj.x - selection.x;
                selection.x += diff;
                selection.scale.x -= diff;
            }
            if (selection.x + selection.scale.x > textObj.x + textObj.width)
                selection.scale.x += (textObj.x + textObj.width - selection.x - selection.scale.x);

            selection.updateHitbox();
            // Ver comentario en la declaración de este campo más arriba:
            // el resaltado real de la selección lo da el sprite
            // "selection" mismo, sin necesitar reformatear el color del
            // texto por rango de caracteres.
        }
    }

    function deleteSelection():Void
    {
        var lastText = text;
        if (selectIndex > caretIndex)
            text = text.substring(0, caretIndex) + text.substring(selectIndex);
        else
        {
            text = text.substring(0, selectIndex) + text.substring(caretIndex);
            caretIndex = selectIndex;
        }
        selectIndex = -1;
        if (onChange != null) onChange(lastText, text);
        if (broadcastInputTextEvent) PsychUIEventHandler.event(CHANGE_EVENT, this);
    }

    override public function destroy():Void
    {
        _boundaries = null;
        if (focusOn == this) focusOn = null;
        FlxG.stage.removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
        super.destroy();
    }

    function set_caretIndex(v:Int):Int
    {
        caretIndex = v;
        updateCaret();
        return v;
    }

    override public function setGraphicSize(width:Float = 0, height:Float = 0):Void
    {
        super.setGraphicSize(width, height);
        bg.setGraphicSize(width, height);
        behindText.setGraphicSize(width - 2, height - 2);
        if (textObj != null && textObj.exists)
        {
            textObj.scale.x = 1;
            textObj.scale.y = 1;
            if (caret != null && caret.exists) caret.setGraphicSize(1, textObj.height - 4);
        }
    }

    override public function updateHitbox():Void
    {
        super.updateHitbox();
        bg.updateHitbox();
        behindText.updateHitbox();
        if (textObj != null && textObj.exists)
        {
            textObj.updateHitbox();
            if (caret != null && caret.exists) caret.updateHitbox();
        }
    }

    function set_fieldWidth(v:Int):Int
    {
        textObj.fieldWidth = Math.max(1, v - 2);
        textObj.textField.selectable = false;
        textObj.textField.wordWrap = false;
        textObj.textField.multiline = false;
        return fieldWidth = v;
    }

    function set_maxLength(v:Int):Int
    {
        var lastText = text;
        v = Std.int(Math.max(0, v));
        if (v > 0 && text.length > v) text = text.substr(0, v);
        if (onChange != null) onChange(lastText, text);
        if (broadcastInputTextEvent) PsychUIEventHandler.event(CHANGE_EVENT, this);
        return maxLength = v;
    }

    function set_passwordMask(v:Bool):Bool
    {
        passwordMask = v;
        text = text;
        return passwordMask;
    }

    var _boundaries:Array<Float> = [];

    function set_text(v:String):String
    {
        while (_boundaries.length > 0) _boundaries.pop();
        v = filter(v);

        textObj.text = "";
        if (v != null && v.length > 0)
        {
            if (v.length > 1)
            {
                for (i in 0...v.length)
                {
                    var toPrint = v.substr(i, 1);
                    if (toPrint == "\n") toPrint = " ";
                    textObj.textField.appendText(!passwordMask ? toPrint : "*");
                    _boundaries.push(textObj.textField.textWidth);
                }
            }
            else
            {
                textObj.text = !passwordMask ? v : "*";
                _boundaries.push(textObj.textField.textWidth);
            }
        }
        text = v;
        updateCaret();
        return v;
    }

    public static function getAccentCharCode(accent:AccentCode):Int
    {
        return switch (accent)
        {
            case TILDE: 0x7E;
            case CIRCUMFLEX: 0x5E;
            case ACUTE: 0xB4;
            case GRAVE: 0x60;
            default: 0x0;
        };
    }

    public var broadcastInputTextEvent:Bool = true;

    function _typeLetter(charCode:Int):Void
    {
        if (charCode < 1) return;
        if (selectIndex > -1 && selectIndex != caretIndex) deleteSelection();

        var letter = String.fromCharCode(charCode);
        letter = filter(letter);
        if (letter.length > 0 && (maxLength == 0 || (text.length + letter.length) <= maxLength))
        {
            var lastText = text;
            if (!inInsertMode) text = text.substring(0, caretIndex) + letter + text.substring(caretIndex);
            else text = text.substring(0, caretIndex) + letter + text.substring(caretIndex + 1);

            caretIndex += letter.length;
            if (onChange != null) onChange(lastText, text);
            if (broadcastInputTextEvent) PsychUIEventHandler.event(CHANGE_EVENT, this);
        }
        _caretTime = 0;
    }

    function set_forceCase(v:CaseMode):CaseMode { forceCase = v; text = filter(text); return forceCase; }
    function set_filterMode(v:FilterMode):FilterMode { filterMode = v; text = filter(text); return filterMode; }
    function set_customFilterPattern(cfp:EReg):EReg { customFilterPattern = cfp; filterMode = CUSTOM_FILTER; return customFilterPattern; }

    function filter(text:String):String
    {
        if (forceCase == UPPER_CASE) text = text.toUpperCase();
        else if (forceCase == LOWER_CASE) text = text.toLowerCase();

        if (filterMode != NO_FILTER)
        {
            var pattern:EReg;
            switch (filterMode)
            {
                case ONLY_ALPHA: pattern = ~/[^a-zA-Z]*/g;
                case ONLY_NUMERIC: pattern = ~/[^0-9]*/g;
                case ONLY_ALPHANUMERIC: pattern = ~/[^a-zA-Z0-9]*/g;
                case ONLY_HEXADECIMAL: pattern = ~/[^a-fA-F0-9]*/g;
                case CUSTOM_FILTER: pattern = customFilterPattern;
                default: throw "PsychUIInputText: filterMode desconocido (" + filterMode + ")";
            }
            text = pattern.replace(text, "");
        }
        return text;
    }
}
