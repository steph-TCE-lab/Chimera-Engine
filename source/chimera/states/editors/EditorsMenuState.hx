package chimera.states.editors;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import chimera.backend.Paths;
import chimera.backend.ClientPrefs;
import chimera.states.TitleState;

import chimera.ui.CustomFadeTransition;

class EditorsMenuState extends FlxState
{
    static inline var ROW_X:Float = 40;
    static inline var PAPER_X:Float = 733;
    static inline var PAPER_Y:Float = 73;
    static inline var PAPER_ANGLE:Float = 2;

    var options:Array<{label:String, title:String, desc:String, tools:String, action:Void->Void}> = [];
    var rows:Array<FlxSpriteGroup> = [];
    var plates:Array<FlxSprite> = [];
    var shadows:Array<FlxSprite> = [];
    var markers:Array<FlxSprite> = [];
    var labels:Array<FlxText> = [];
    var numbers:Array<FlxText> = [];
    var indexText:FlxText;
    var titleText:FlxText;
    var descText:FlxText;
    var toolsText:FlxText;
    var curSelected:Int = 0;
    var leaving:Bool = false;
    var unit:Float = 1;
    var left:Float = 0;
    var top:Float = 0;
    var bodyFont:String;
    var displayFont:String;

    override public function create():Void
    {
        super.create();
        chimera.backend.AudioManager.ensureMenuMusic("music/Tea Time", 0.6);
        FlxG.autoPause = false;
        FlxG.mouse.visible = false;
        #if DISCORD_ALLOWED
        chimera.backend.DiscordClient.setMenuPresence("En el menú de editores");
        #end

        unit = Math.min(FlxG.width / 1280, FlxG.height / 720);
        left = (FlxG.width - 1280 * unit) / 2;
        top = (FlxG.height - 720 * unit) / 2;
        bodyFont = EditorHubTheme.font("vcr.ttf", "_sans");
        displayFont = EditorHubTheme.font("HTF.ttf", bodyFont);
        options = [
            {
                label: "NOTE SPLASH", title: "Editor de Note Splash",
                desc: "Personaliza el efecto al acertar notas.",
                tools: "Colores por columna\nEscala / offset / FPS / alpha",
                action: function() switchTo(() -> new NoteSplashEditorState())
            },
            {
                label: "CHARTS", title: "Editor de Charts",
                desc: "Construye el ritmo de la canción.",
                tools: "Notas y secciones / 4K-9K\nSnap / BPM / speed / audio",
                action: function() switchTo(() -> new ChartingState())
            },
            {
                label: "PERSONAJES", title: "Editor de Personajes",
                desc: "Dale movimiento y presencia al personaje.",
                tools: "Animaciones / offsets / escala\nIcono de salud / characters/*.json",
                action: function() switchTo(() -> new CharacterEditorState())
            },
            {
                label: "SEMANAS", title: "Editor de Semanas",
                desc: "Organiza las canciones de cada semana.",
                tools: "Canciones / dificultades\nDesbloqueo / fondo",
                action: function() switchTo(() -> new WeekEditorState())
            }
        ];
        buildBackground();
        buildHeader();
        buildRows();
        buildPaper();
        buildFooter();
        changeSelection(0, true);
    }

    function box(x:Float, y:Float, w:Float, h:Float, color:FlxColor):FlxSprite
    {
        var s = new FlxSprite(left + x * unit, top + y * unit).makeGraphic(1, 1, FlxColor.WHITE);
        s.scale.set(w * unit, h * unit);
        s.updateHitbox();
        s.origin.set();
        s.offset.set();
        s.color = color;
        s.antialiasing = ClientPrefs.antialiasing;
        s.scrollFactor.set();
        s.active = false;
        return s;
    }

    function text(x:Float, y:Float, w:Float, value:String, size:Int, color:FlxColor, display:Bool = false):FlxText
    {
        var t = new FlxText(left + x * unit, top + y * unit, w * unit, value);
        t.setFormat(display ? displayFont : bodyFont, Std.int(Math.max(1, Math.round(size * unit))), color, LEFT);
        t.updateHitbox();
        t.origin.set();
        t.offset.set();
        t.scrollFactor.set();
        t.antialiasing = ClientPrefs.antialiasing;
        t.active = false;
        return t;
    }

    function buildBackground():Void
    {
        add(new FlxSprite().makeGraphic(FlxG.width, FlxG.height, EditorHubTheme.INK));
        var graphic = Paths.image("EFmg", null, null, ClientPrefs.lowQuality ? 960 : 1400);
        if (graphic != null && graphic != Paths.getDefaultGraphic())
        {
            var bg = new FlxSprite().loadGraphic(graphic);
            var sc = Math.max(FlxG.width / bg.frameWidth, FlxG.height / bg.frameHeight);
            bg.scale.set(sc, sc);
            bg.updateHitbox();
            bg.x = (FlxG.width - bg.width) / 2;
            bg.y = (FlxG.height - bg.height) / 2;
            bg.antialiasing = Paths.needsResizeSmoothing(graphic) || ClientPrefs.antialiasing;
            bg.active = false;
            add(bg);
        }
        var shade = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, EditorHubTheme.INK);
        shade.alpha = 0.80;
        shade.active = false;
        add(shade);
    }

    function buildHeader():Void
    {
        var stripe = box(-30, 65, 735, 105, EditorHubTheme.PINK);
        stripe.angle = -4;
        add(stripe);
        add(text(44, 6, 670, "CHIMERA / EDITORES", 15, EditorHubTheme.PINK_SOFT));
        add(text(40, 44, 650, "EDITORES", 76, EditorHubTheme.INK, true));
        add(text(48, 148, 650, "CUATRO HERRAMIENTAS. TU PRÓXIMA CREACIÓN.", 13, EditorHubTheme.PINK_SOFT));
        var graphic = EditorHubTheme.image("ChimeraIcon");
        if (graphic != null)
        {
            var logo = new FlxSprite(left + 1151 * unit, top + 12 * unit).loadGraphic(graphic);
            logo.scale.set(85 * unit / logo.frameWidth, 85 * unit / logo.frameWidth);
            logo.updateHitbox();
            logo.antialiasing = ClientPrefs.antialiasing;
            logo.active = false;
            add(logo);
        }
    }

    function buildRows():Void
    {
        for (i in 0...options.length)
        {
            var y = 200 + i * 112;
            // Children use screen coordinates; the group owns only the selection displacement.
            var row = new FlxSpriteGroup();
            var shadow = box(ROW_X + 6, y + 6, 602, 77, EditorHubTheme.PINK_DEEP);
            row.add(shadow);
            shadows.push(shadow);
            row.add(box(ROW_X, y, 602, 77, 0xFF503947));
            var plate = box(ROW_X + 1, y + 1, 600, 75, EditorHubTheme.INK);
            row.add(plate);
            plates.push(plate);
            var marker = box(ROW_X, y, 9, 77, EditorHubTheme.PINK);
            row.add(marker);
            markers.push(marker);
            var number = text(ROW_X + 22, y + 25, 44, "0" + (i + 1), 18, EditorHubTheme.PINK_SOFT);
            row.add(number);
            numbers.push(number);
            var label = text(ROW_X + 68, y + 14, 480, options[i].label, 35, EditorHubTheme.PAPER, true);
            row.add(label);
            labels.push(label);
            row.add(text(ROW_X + 558, y + 18, 30, ">", 30, EditorHubTheme.PINK_DEEP));
            rows.push(row);
            add(row);
        }
    }

    function paperAdd(s:FlxSprite, x:Float, y:Float):Void
    {
        var a = PAPER_ANGLE * Math.PI / 180;
        s.x = left + (PAPER_X + x * Math.cos(a) - y * Math.sin(a)) * unit;
        s.y = top + (PAPER_Y + x * Math.sin(a) + y * Math.cos(a)) * unit;
        s.origin.set();
        s.offset.set();
        s.angle = PAPER_ANGLE;
        add(s);
    }

    function buildPaper():Void
    {
        paperAdd(box(0, 0, 492, 541, EditorHubTheme.INK), 12, 12);
        paperAdd(box(0, 0, 492, 541, EditorHubTheme.PAPER), 0, 0);
        paperAdd(box(0, 0, 492, 12, EditorHubTheme.PINK), 0, 0);
        indexText = text(0, 0, 430, "", 15, EditorHubTheme.PINK_DEEP);
        paperAdd(indexText, 30, 38);
        titleText = text(0, 0, 430, "", 48, EditorHubTheme.INK, true);
        paperAdd(titleText, 30, 76);
        paperAdd(box(0, 0, 50, 5, EditorHubTheme.PINK), 30, 172);
        descText = text(0, 0, 390, "", 18, EditorHubTheme.INK);
        paperAdd(descText, 30, 190);
        toolsText = text(0, 0, 430, "", 14, EditorHubTheme.INK_DIM);
        paperAdd(toolsText, 30, 300);
        var graphic = EditorHubTheme.image("ChimeraIcon");
        if (graphic != null)
        {
            var art = new FlxSprite().loadGraphic(graphic);
            var sc = 220 * unit / art.frameWidth;
            art.scale.set(sc, sc);
            art.updateHitbox();
            art.antialiasing = ClientPrefs.antialiasing;
            art.active = false;
            paperAdd(art, 262, 330);
        }
        paperAdd(box(0, 0, 233, 42, EditorHubTheme.PINK), 30, 431);
        paperAdd(text(0, 0, 225, "ENTER / ABRIR >", 16, EditorHubTheme.INK), 43, 440);
        paperAdd(text(0, 0, 430, "CHIMERA / CREATIVE TOOLS", 12, EditorHubTheme.INK_DIM), 30, 508);
    }

    function buildFooter():Void
    {
        add(box(0, 671, 1280, 49, EditorHubTheme.INK));
        add(box(0, 671, 1280, 3, EditorHubTheme.PINK));
        add(text(40, 687, 800, "↑ ↓ / W S  ELEGIR    ENTER / ESPACIO  ABRIR", 13, EditorHubTheme.PAPER));
        var back = text(870, 687, 370, "ESC / RETROCESO  VOLVER AL TITLE", 13, EditorHubTheme.PINK_SOFT);
        back.alignment = RIGHT;
        add(back);
    }

    function switchTo(makeState:Void->FlxState):Void
    {
        if (leaving) return;
        leaving = true;
        CustomFadeTransition.fadeOutIn(0.3, 0.3, EditorHubTheme.INK, function() {
            FlxG.switchState(makeState);
        });
    }

    function changeSelection(change:Int, immediate:Bool = false):Void
    {
        curSelected = (curSelected + change + options.length) % options.length;
        for (i in 0...rows.length)
        {
            var selected = i == curSelected;
            plates[i].color = selected ? EditorHubTheme.PAPER : EditorHubTheme.INK;
            shadows[i].visible = selected;
            markers[i].visible = selected;
            labels[i].color = selected ? EditorHubTheme.INK : EditorHubTheme.PAPER;
            numbers[i].color = selected ? EditorHubTheme.PINK_DEEP : EditorHubTheme.PINK_SOFT;
            if (immediate || ClientPrefs.lowQuality) rows[i].x = selected ? 12 * unit : 0;
        }
        var option = options[curSelected];
        indexText.text = "HERRAMIENTA 0" + (curSelected + 1) + " / 0" + options.length;
        titleText.font = displayFont;
        titleText.bold = false;
        titleText.wordWrap = true;
        titleText.size = Std.int(Math.max(1, Math.round((curSelected == 0 || curSelected == 2 ? 40 : 48) * unit)));
        titleText.text = option.title;
        descText.text = option.desc;
        toolsText.text = option.tools;
        // Text regeneration resets sprite geometry; retain the paper's top-left rotation pivot.
        for (t in [indexText, titleText, descText, toolsText])
        {
            t.updateHitbox();
            t.origin.set();
            t.offset.set();
        }
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        if (leaving) return;
        var factor = ClientPrefs.lowQuality ? 1.0 : 1 - Math.exp(-22 * elapsed);
        for (i in 0...rows.length)
        {
            var target:Float = i == curSelected ? 12 * unit : 0;
            var delta = target - rows[i].x;
            if (delta != 0) rows[i].x = Math.abs(delta) < 0.05 * unit ? target : rows[i].x + delta * factor;
        }
        if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.BACKSPACE)
        {
            switchTo(() -> new TitleState());
            return;
        }
        if (FlxG.keys.justPressed.UP || FlxG.keys.justPressed.W) changeSelection(-1);
        else if (FlxG.keys.justPressed.DOWN || FlxG.keys.justPressed.S) changeSelection(1);
        if (FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.SPACE)
        {
            options[curSelected].action();
            return;
        }
    }
}
