package chimera.states.editors.modchart;

import chimera.backend.Conductor;
import chimera.states.PlayState;
import chimera.states.editors.ChartEditorTheme;
import chimera.states.editors.EditorQuickPanel;
import chimera.states.editors.modchart.VisualShaderCatalog.VisualShaderPreset;
import chimera.states.editors.modchart.VisualModchartDocument.VisualModchartBlock;
import chimera.ui.PsychUIButton;
import chimera.ui.PsychUIInputText;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import openfl.geom.Rectangle;

class VisualModchartPanel
{
    static inline var PANEL_HEIGHT = 250;
    static inline var RULER_HEIGHT = 26;
    static inline var LANE_HEIGHT = 28;
    static inline var TRACK_HEIGHT = RULER_HEIGHT + 5 * LANE_HEIGHT;
    static inline var TRACK_TOP = 52;
    static inline var FOOTER_TOP = 224;
    static inline var LABELS = 18;
    static inline var INSPECTOR_HEIGHT = 349;
    static inline var SIDEBAR_TOP = 54;
    static inline var LIBRARY_WIDTH = 206;
    static inline var MIN_SPAN = 650;
    static inline var MAX_SPAN = 180000;
    static inline var DOUBLE_CLICK = 0.35;
    static inline var SCRUB_INTERVAL = 0.08;
    static inline var TOOLTIP_WIDTH = 252;
    static inline var TOOLTIP_HEIGHT = 70;
    static inline var WORKSPACE = 0xFF211A2D;
    static inline var INSET = 0xFF181321;
    static inline var RULER_BG = 0xFF1D1727;
    static inline var LANE_LINE = 0xFF2B2238;
    static inline var SECTION_BAND = 0xFF1C1626;
    static inline var GRID_BEAT = 0xFF221B2C;
    static inline var GRID_MEASURE = 0xFF352B45;
    static inline var TICK_MINOR = 0xFF6C5D80;
    static inline var TICK_MAJOR = 0xFFB9A9CC;
    static inline var PLAYHEAD = 0xFFFF5A7A;
    static inline var OUTLINE = 0xFFFFFFFF;
    static final SPLITTABLE = ["shader", "particle", "shake", "bass"];
    static final EASED = ["camera", "zoom", "roll", "tint", "position", "alpha", "scale", "scroll"];
    static final EASING_NAMES:Map<String, String> = [
        "linear" => "Lineal", "quadIn" => "Acelera al empezar", "quadOut" => "Frena al terminar",
        "quadInOut" => "Suave al empezar y terminar"
    ];
    static final LANES = ["Cámara", "Filtros", "Color y destellos", "Partículas", "Interfaz y actores"];
    static final CATEGORIES = ["Tiempo", "Cámara", "Filtros", "Color", "Partículas", "Actores / HUD", "Archivo"];
    static final EFFECTS = [
        [], ["camera", "zoom", "shake", "bass", "roll", "cameraRelease", "mirror"], ["shader"], ["tint", "flash"], ["particle"],
        ["position", "alpha", "scale", "visibility", "character", "animation", "scroll"], []
    ];
    static final EFFECT_LABELS:Map<String, String> = [
        "roll" => "Giro", "cameraRelease" => "Seguir chart", "mirror" => "Espejo", "character" => "Cambiar personaje", "animation" => "Animación", "scroll" => "Velocidad notas",
        "camera" => "Encuadre", "zoom" => "Zoom", "shader" => "Shader", "tint" => "Tinte",
        "flash" => "Flash", "particle" => "Emisor", "position" => "Posición", "alpha" => "Opacidad", "scale" => "Escala",
        "shake" => "Sacudida", "bass" => "Graves", "visibility" => "Visibilidad"
    ];
    static final PARTICLE_PRESETS = [
        {title: "Chispas doradas", count: 20, speed: 180, angle: -90, size: 4, life: 0.55, color: "FFF0A8", end: "FF833D", duration: 0},
        {title: "Confeti rosa", count: 24, speed: 105, angle: 90, size: 6, life: 1.10, color: "FF8DD1", end: "9455FF", duration: 0},
        {title: "Ceniza violeta", count: 12, speed: 38, angle: -90, size: 4, life: 1.25, color: "C8A8FF", end: "734BC5", duration: 1600},
        {title: "Polvo de luz", count: 10, speed: 30, angle: -70, size: 5, life: 1.35, color: "DDEEFF", end: "7CBAFF", duration: 1800},
        {title: "Lluvia de neón", count: 16, speed: 220, angle: 90, size: 3, life: 0.90, color: "61EFFC", end: "4C4FFF", duration: 1500},
        {title: "Ráfaga cian", count: 18, speed: 200, angle: 0, size: 4, life: 0.48, color: "90FFFF", end: "0A84FF", duration: 0},
        {title: "Burbujas suaves", count: 9, speed: 45, angle: -90, size: 9, life: 1.20, color: "F6CCFF", end: "A67FFF", duration: 1800}
    ];
    static final COLORS = [0xFFA5CBFB, 0xFFC0A2F5, 0xFFF181A6, 0xFF8DD9AC, 0xFFF0BB7C];
    static final RULERS = ["Segundos", "Pulsos", "Compases"];
    static final STEPS = [1, 4, 16];
    static final SNAP_NAMES = ["Libre", "¼ de pulso", "Pulso", "Compás"];
    static final TARGETS = ["boyfriend", "dad", "gf", "healthBar", "healthBarBG", "iconP1",
        "iconP2", "scoreTxt", "timeTxt", "timeBar", "botplayTxt"];
    static final BASE_SHADERS:Array<VisualShaderPreset> = [
        {title: "Viñeta", resource: "vignette", uniform: "strength", value: 0.40},
        {title: "Lente", resource: "fisheye", uniform: "strength", value: 0.20},
        {title: "RGB", resource: "rgbShift", uniform: "amount", value: 0.003},
        {title: "Blur", resource: "blur", uniform: "strength", value: 0.002},
        {title: "Grano", resource: "grain", uniform: "amount", value: 0.035},
        {title: "Onda", resource: "wave", uniform: "strength", value: 0.04},
        {title: "RTX Bloom", resource: "rtx_bloom", uniform: "uIntensity", value: 0.35},
        {title: "RTX Grade", resource: "rtx_grade", uniform: "uSaturation", value: 1.15},
        {title: "RTX Blur", resource: "rtx_blur", uniform: "uStrength", value: 2.0},
        {title: "RTX Rays", resource: "rtx_rays", uniform: "uIntensity", value: 0.30},
        {title: "ClubSSR Lens", resource: "clubssr_lens", uniform: "vignette", value: 0.30},
        {title: "Monocromo", resource: "legacy_greyscale", uniform: "", value: 1.0},
        {title: "Inversión", resource: "legacy_invert", uniform: "", value: 1.0},
        {title: "Scanlines", resource: "legacy_scanline", uniform: "", value: 1.0},
        {title: "VCR", resource: "legacy_vcr", uniform: "", value: 0.10},
        {title: "Glitch", resource: "legacy_glitch", uniform: "", value: 0.04},
        {title: "Distorsión", resource: "legacy_distortion", uniform: "", value: 0.04},
        {title: "Aberración", resource: "legacy_chromatic", uniform: "", value: 0.005},
        {title: "Tilt shift", resource: "legacy_tiltshift", uniform: "", value: 0.7},
        {title: "Pulso", resource: "legacy_pulse", uniform: "", value: 0.04},
        {title: "Bloom clásico", resource: "legacy_bloom", uniform: "", value: 0.35}
    ];

    public var isOpen(default, null):Bool = false;
    public var doc(default, null):VisualModchartDocument;
    public var hideGameplayHud(default, null):Bool = false;

    final owner:PlayState;
    final cam:FlxCamera;
    final onSeek:Float->Void;
    final onPause:Void->Void;
    final onTogglePlay:Void->Void;
    final onApply:Void->String;
    final onSave:Void->{message:String, ok:Bool};

    final panelY:Float;
    final trackX:Float = 154;
    final trackY:Float;
    final trackW:Int;
    final inspectorX:Float;
    final inspectorY:Float;
    final inspectorW:Int = 348;
    final all:Array<FlxSprite> = [];
    final persistent:Array<FlxSprite> = [];
    final categoryWidgets:Array<FlxSprite> = [];
    final labels:Array<FlxText> = [];
    final fields:Map<String, PsychUIInputText> = [];
    final fieldLabels:Map<String, FlxText> = [];
    final rect = new Rectangle();
    final viewerBounds = new Rectangle();

    var category:Int = 1;
    var gestureMode:Bool = true;
    var gestureButton:PsychUIButton;
    var displayButton:PsychUIButton;
    var playButton:PsychUIButton;
    var snapToolButton:PsychUIButton;
    var rulerToolButton:PsychUIButton;
    var timeText:FlxText;
    var positionText:FlxText;
    var rulerCaption:FlxText;
    final laneCounts:Array<FlxText> = [];
    var playheadHead:FlxSprite;
    var zoomKnob:FlxSprite;
    var zoomBarX:Float;
    var minimap:FlxSprite;
    var minimapHead:FlxSprite;
    var minimapWidth:Int;
    var tooltip:FlxSprite;
    var tooltipText:FlxText;
    var hovered:Int = -2;
    var lastPaused:Null<Bool> = null;
    var lastTimecode:Int = -1;
    var clock:Float = 0;
    var lastEmptyClick:Float = -1;
    var lastEmptyLane:Int = -1;
    var lastEmptyX:Float = 0;
    var scrubbing:Bool = false;
    var scrubClock:Float = 0;
    var lastScrubMs:Float = -1;
    var minimapDragging:Bool = false;
    var cameraGesture:VisualModchartBlock;
    var cameraDragX:Float;
    var cameraDragY:Float;
    var ruler:Int = 1;
    var snap:Int = 2;
    var selected:Int = -1;
    var clipboard:VisualModchartBlock;
    var drag:VisualModchartBlock;
    var dragOrigin:VisualModchartBlock;
    var dragX:Float;
    var resize:Bool;
    var placement:Bool = false;
    var placeDragging:Bool = false;
    var placing:VisualModchartBlock;
    var placingAtX:Float;
    var placingAtY:Float;
    var inspectorTitle:FlxText;
    var inspectorHelp:FlxText;
    var effectButtons:Array<PsychUIButton> = [];
    var previousFilters:PsychUIButton;
    var nextFilters:PsychUIButton;
    var filterPage:Int = 0;
    var shaders:Array<VisualShaderPreset> = [];
    var placementRelative:Bool = false;
    var dragPlacement:Bool = false;
    final clipLabels:Array<FlxText> = [];
    var categoryButtons:Array<PsychUIButton> = [];
    var propertyButtons:Array<PsychUIButton> = [];
    var colorSwatch:FlxSprite;
    var cursor:FlxSprite;
    var marker:FlxSprite;
    var track:FlxSprite;
    var status:FlxText;
    var rulerButton:PsychUIButton;
    var gridButton:PsychUIButton;
    var previewDifficulty:FlxText;
    var targetButton:PsychUIButton;
    var shaderButton:PsychUIButton;
    var importShaderButton:PsychUIButton;
    var timelineDirty:Bool = true;
    var appliedVersion:Int = -1;
    var drawnVersion:Int = -1;
    var viewStart:Float = 0;
    var span:Float = 16000;
    var playhead:Float = 0;
    var songLength:Float = 0;
    var followPlayback:Bool = true;

    public function new(owner:PlayState, cam:FlxCamera, doc:VisualModchartDocument, seek:Float->Void, pause:Void->Void,
        togglePlay:Void->Void, apply:Void->String, save:Void->{message:String, ok:Bool})
    {
        this.owner = owner;
        this.cam = cam;
        this.doc = doc;
        onSeek = seek;
        onPause = pause;
        onTogglePlay = togglePlay;
        onApply = apply;
        onSave = save;
        panelY = FlxG.height - PANEL_HEIGHT;
        trackY = panelY + TRACK_TOP;
        trackW = FlxG.width - Std.int(trackX) - 12;
        inspectorX = FlxG.width - inspectorW - 12;
        inspectorY = SIDEBAR_TOP;
        shaders = VisualShaderCatalog.build(BASE_SHADERS);
        buildTimeline();
        buildWorkspace();
        buildInspector();
        var front:Array<FlxSprite> = [tooltip, tooltipText];
        for (sprite in front)
        {
            owner.remove(sprite, true);
            owner.add(sprite);
        }
        close();
    }

    function buildTimeline():Void
    {
        add(new FlxSprite(0, panelY).makeGraphic(FlxG.width, PANEL_HEIGHT, ChartEditorTheme.COL_PANEL), persistent);
        var top = panelY + 6;
        button(12, top, 30, "|<", goStart, persistent);
        button(46, top, 30, "<<", () -> stepBeat(-1), persistent);
        playButton = button(80, top, 92, "Reproducir", togglePlay, persistent);
        button(176, top, 30, ">>", () -> stepBeat(1), persistent);
        add(new FlxSprite(212, top).makeGraphic(214, 23, INSET), persistent);
        timeText = label(218, top + 3, 80, "0:00.000", 14, persistent);
        positionText = label(298, top + 5, 126, "", 12, persistent);
        positionText.color = ChartEditorTheme.COL_TEXT_DIM;
        button(434, top, 80, "Deshacer", () -> history(false), persistent);
        button(518, top, 72, "Rehacer", () -> history(true), persistent);
        button(594, top, 64, "Dividir", splitSelected, persistent);
        button(662, top, 76, "Duplicar", duplicate, persistent);
        button(742, top, 72, "Eliminar", removeSelected, persistent);
        snapToolButton = button(822, top, 128, "", cycleSnap, persistent);
        rulerToolButton = button(954, top, 140, "", cycleRuler, persistent);
        button(FlxG.width - 180, top, 72, "Guardar", saveDocument, persistent);
        button(FlxG.width - 104, top, 92, "Opciones", showViewOptions, persistent);
        status = label(12, panelY + 31, FlxG.width - 24, "Clic o arrastre en la regla: mover el cursor. Doble clic en un carril vacío: añadir un efecto en ese punto.", 12, persistent);

        rulerCaption = label(12, trackY + 6, trackX - 18, "", 11, persistent);
        rulerCaption.color = ChartEditorTheme.COL_TEXT_DIM;
        for (i in 0...LANES.length)
        {
            var laneY = trackY + RULER_HEIGHT + LANE_HEIGHT * i;
            add(new FlxSprite(8, laneY).makeGraphic(Std.int(trackX) - 12, LANE_HEIGHT - 1, WORKSPACE), persistent);
            add(new FlxSprite(12, laneY + 5).makeGraphic(4, LANE_HEIGHT - 11, COLORS[i]), persistent);
            label(21, laneY + 6, trackX - 50, LANES[i], 12, persistent).wordWrap = false;
            var count = label(trackX - 34, laneY + 7, 24, "", 11, persistent);
            count.alignment = FlxTextAlign.RIGHT;
            count.color = ChartEditorTheme.COL_TEXT_DIM;
            laneCounts.push(count);
        }
        track = new FlxSprite(trackX, trackY).makeGraphic(trackW, TRACK_HEIGHT, ChartEditorTheme.COL_BG, true);
        add(track, persistent);
        for (_ in 0...LABELS)
            labels.push(label(trackX, trackY + 5, 83, "", 12, persistent));
        for (_ in 0...60) clipLabels.push(label(trackX, trackY, 80, "", 12, []));
        cursor = new FlxSprite(trackX, trackY).makeGraphic(2, TRACK_HEIGHT, PLAYHEAD);
        add(cursor, persistent);
        playheadHead = new FlxSprite(trackX, trackY).makeGraphic(13, 10, 0x00000000, true);
        for (row in 0...10)
        {
            var half = Std.int(6 - row * 0.6);
            rect.setTo(6 - half, row, half * 2 + 1, 1);
            playheadHead.pixels.fillRect(rect, PLAYHEAD);
        }
        playheadHead.dirty = true;
        add(playheadHead, persistent);

        var footer = panelY + FOOTER_TOP;
        button(12, footer, 28, "-", () -> zoomBy(1.25), persistent);
        zoomBarX = 44;
        add(new FlxSprite(zoomBarX, footer + 9).makeGraphic(130, 5, 0xFF38294A), persistent);
        zoomKnob = new FlxSprite(zoomBarX, footer + 5).makeGraphic(8, 13, ChartEditorTheme.COL_ACCENT);
        add(zoomKnob, persistent);
        button(178, footer, 28, "+", () -> zoomBy(0.8), persistent);
        button(210, footer, 150, "Ver toda la canción", fitSong, persistent);
        minimapWidth = Std.int(Math.max(120, FlxG.width - 372 - 482));
        minimap = new FlxSprite(372, footer + 5).makeGraphic(minimapWidth, 13, INSET, true);
        add(minimap, persistent);
        minimapHead = new FlxSprite(372, footer + 5).makeGraphic(1, 13, PLAYHEAD);
        add(minimapHead, persistent);
        var hint = label(FlxG.width - 476, footer + 5, 464,
            "Espacio: reproducir · ←/→: mover bloque · S: dividir · Ctrl+rueda: zoom · Supr: borrar", 10, persistent);
        hint.color = ChartEditorTheme.COL_TEXT_DIM;

        marker = new FlxSprite().makeGraphic(7, 7, ChartEditorTheme.COL_ACCENT);
        add(marker);
        tooltip = new FlxSprite().makeGraphic(TOOLTIP_WIDTH, TOOLTIP_HEIGHT, 0xF00E0A14);
        add(tooltip);
        tooltipText = label(0, 0, TOOLTIP_WIDTH - 12, "", 11, []);
    }

    function buildWorkspace():Void
    {
        var height = Std.int(Math.max(389, panelY - SIDEBAR_TOP - 8));
        add(new FlxSprite(8, SIDEBAR_TOP).makeGraphic(LIBRARY_WIDTH, height, WORKSPACE), persistent);
        add(new FlxSprite(inspectorX, SIDEBAR_TOP).makeGraphic(inspectorW, height, WORKSPACE), persistent);
        label(19, SIDEBAR_TOP + 8, LIBRARY_WIDTH - 22, "Biblioteca de efectos", 15, persistent);
        var trackStage = PlayState.SONG != null ? PlayState.SONG.stage : null;
        label(LIBRARY_WIDTH + 23, SIDEBAR_TOP + 8, Std.int(inspectorX - LIBRARY_WIDTH - 32),
            "Vista previa  /  " + (trackStage == null || trackStage == "" ? "Escenario del chart" : trackStage), 15, persistent);
        var toolsY = panelY - 31;
        var toolsX = LIBRARY_WIDTH + 23;
        var toolWidth = Std.int((inspectorX - toolsX - 12) / 4) - 4;
        gestureButton = button(toolsX, toolsY, toolWidth, "Gestos: sí", () -> {
            gestureMode = !gestureMode;
            updateViewButtons();
            cancelGesture();
        }, persistent);
        displayButton = button(toolsX + toolWidth + 4, toolsY, toolWidth, "Ocultar notas", () -> {
            hideGameplayHud = !hideGameplayHud;
            updateViewButtons();
        }, persistent);
        button(toolsX + 2 * (toolWidth + 4), toolsY, toolWidth, "Jugador", () -> focusActor(owner.boyfriend), persistent);
        button(toolsX + 3 * (toolWidth + 4), toolsY, toolWidth, "Oponente", () -> focusActor(owner.dad), persistent);
        for (i in 0...CATEGORIES.length)
        {
            var index = i;
            categoryButtons.push(button(19 + (i % 2) * 94, SIDEBAR_TOP + 34 + Std.int(i / 2) * 25,
                89, CATEGORIES[i], () -> showCategory(index), persistent));
        }
        for (i in 0...7)
        {
            var slot = i;
            effectButtons.push(button(19, SIDEBAR_TOP + 139 + i * 27, LIBRARY_WIDTH - 22,
                "", () -> {
                    if (category == 2) addEffect("shader", filterPage * effectButtons.length + slot);
                    else if (category == 4) addParticlePreset(slot);
                    else addEffect(EFFECTS[category][slot]);
                }, categoryWidgets));
        }
        previousFilters = button(19, SIDEBAR_TOP + 334, 89, "Anterior", () -> turnFilterPage(-1), categoryWidgets);
        nextFilters = button(113, SIDEBAR_TOP + 334, 89, "Siguiente", () -> turnFilterPage(1), categoryWidgets);
        importShaderButton = button(19, SIDEBAR_TOP + 361, LIBRARY_WIDTH - 22, "Importar filtro (.frag)", importShader, categoryWidgets);
    }

    function turnFilterPage(delta:Int):Void
    {
        var lastPage = Std.int((shaders.length - 1) / effectButtons.length);
        filterPage = Std.int(Math.max(0, Math.min(lastPage, filterPage + delta)));
        refreshInspector();
    }

    function buildInspector():Void
    {
        inspectorTitle = label(inspectorX + 12, inspectorY + 8, inspectorW - 24, "Propiedades", 15, persistent);
        inspectorHelp = label(inspectorX + 12, inspectorY + 36, inspectorW - 24,
            "Selecciona un bloque de la línea de tiempo para editarlo.", 13, categoryWidgets);
        button(inspectorX + 12, inspectorY + 53, 161, "Elegir parámetros", showEffectOptions, categoryWidgets).name = "block-options";
        field("start", "Inicio (ms)", 0, 0);
        field("duration", "Duración (ms)", 1, 0);
        field("target", "Aplicar a", 0, 1);
        field("easing", "Curva", 1, 1);
        field("x", "X", 0, 2);
        field("y", "Y", 1, 2);
        field("value", "Valor", 0, 3);
        field("difficulty", "Dificultad", 1, 3);
        field("shader", "Archivo", 0, 4);
        field("alias", "Alias", 1, 4);
        field("uniform", "Parámetro GLSL", 0, 5);
        field("r", "R", 0, 4, 32, 0);
        field("g", "G", 0, 4, 32, 50);
        field("b", "B", 0, 4, 32, 101);
        field("colorEnd", "Color final", 1, 4);
        field("speed", "Veloc. px/s", 0, 5);
        field("angle", "Dirección °", 1, 5);
        field("size", "Tamaño px", 0, 6);
        field("life", "Vida s", 1, 6);
        colorSwatch = new FlxSprite(inspectorX + 316, inspectorY + 166).makeGraphic(19, 19);
        add(colorSwatch, categoryWidgets);

        propertyButtons.push(button(inspectorX + 12, inspectorY + 277, 78, "Aplicar", commitFields, categoryWidgets));
        propertyButtons.push(button(inspectorX + 96, inspectorY + 277, 111, "Dificultad actual", applyCurrentDifficulty, categoryWidgets));
        propertyButtons.push(button(inspectorX + 213, inspectorY + 277, 123, "Colocar en visor", armPlacement, categoryWidgets));
        targetButton = button(inspectorX + 12, inspectorY + 307, 133, "Elegir destino", chooseTarget, categoryWidgets);
        shaderButton = button(inspectorX + 151, inspectorY + 307, 185, "Elegir filtro", chooseShader, categoryWidgets);
        rulerButton = button(inspectorX + 12, inspectorY + 33, 155, "", cycleRuler, categoryWidgets);
        gridButton = button(inspectorX + 175, inspectorY + 33, 161, "", cycleSnap, categoryWidgets);
        button(inspectorX + 12, inspectorY + 66, 195, "Centrar en el marcador", centerPlayback, categoryWidgets).name = "time";
        previewDifficulty = label(inspectorX + 12, inspectorY + 99, inspectorW - 24, "", 12, categoryWidgets);
        button(inspectorX + 12, inspectorY + 33, 154, "Guardar modchart", saveDocument, categoryWidgets).name = "file";
        button(inspectorX + 174, inspectorY + 33, 162, "Actualizar vista previa", applyPreview, categoryWidgets).name = "file";
    }

    function add(sprite:FlxSprite, ?group:Array<FlxSprite>):Void
    {
        sprite.cameras = [cam];
        sprite.scrollFactor.set();
        sprite.active = Std.isOfType(sprite, PsychUIButton) || Std.isOfType(sprite, PsychUIInputText);
        owner.add(sprite);
        all.push(sprite);
        if (group != null) group.push(sprite);
    }

    function label(x:Float, y:Float, width:Float, title:String, size:Int, group:Array<FlxSprite>):FlxText
    {
        var text = new FlxText(x, y, width, title, size);
        text.setFormat("_sans", size, ChartEditorTheme.COL_TEXT);
        add(text, group);
        return text;
    }

    function button(x:Float, y:Float, width:Int, title:String, click:Void->Void, group:Array<FlxSprite>):PsychUIButton
    {
        var widget = new PsychUIButton(x, y, title, function()
        {
            try click() catch (error:Dynamic) setStatusPublic(Std.string(error), false);
        }, width, 23);
        widget.text.font = "_sans";
        widget.text.size = 12;
        widget.normalStyle = {bgColor: 0xFF38294A, textColor: 0xFFF7EFFC, bgAlpha: 1};
        widget.hoverStyle = {bgColor: 0xFF604477, textColor: 0xFFFFFFFF, bgAlpha: 1};
        widget.forceCheckNext = true;
        add(widget, group);
        return widget;
    }

    function field(key:String, caption:String, column:Int, row:Int, width:Int = 76, offset:Int = 0):Void
    {
        var x = inspectorX + 12 + column * 164 + offset;
        var y = inspectorY + 85 + row * 27;
        var narrow = width < 60;
        var titleWidth = narrow ? 16 : 84;
        fieldLabels.set(key, label(x, y + 3, titleWidth, caption, 11, categoryWidgets));
        var input = new PsychUIInputText(x + titleWidth, y, width, "", 13);
        input.onChange = function(previous, next) { onPause(); updateSwatch(); };
        ChartEditorTheme.styleWidget(input);
        add(input, categoryWidgets);
        fields.set(key, input);
    }

    public function open():Void
    {
        isOpen = true;
        for (widget in persistent) toggle(widget, true);
        refreshInspector();
        setPlayhead(Conductor.songPosition, true);
        timelineDirty = true;
    }

    public function close():Void
    {
        isOpen = false;
        blurInputs();
        cancelGesture();
        for (widget in all) toggle(widget, false);
    }

    public function destroy():Void
    {
        close();
        for (widget in all)
        {
            owner.remove(widget, true);
            widget.destroy();
        }
        all.resize(0);
    }

    public function updateWidgets(elapsed:Float):Void
    {
        if (!isOpen) return;
        for (widget in all) if (widget.exists && widget.visible && widget.active) widget.update(elapsed);
    }

    public function capturesKeys():Bool return isOpen && PsychUIInputText.capturesKeyboard();
    public function needsApply():Bool return doc.version != appliedVersion;
    public function markApplied():Void appliedVersion = doc.version;

    public function setStatusPublic(message:String, ok:Bool):Void
    {
        status.text = message == null ? "" : message;
        status.color = ok ? ChartEditorTheme.COL_OK : ChartEditorTheme.COL_WARN;
    }

    public function setSongLength(ms:Float):Void
    {
        if (Math.isFinite(ms) && ms > 0) songLength = ms;
        viewStart = limitView(viewStart);
        timelineDirty = true;
    }

    public function setPlayhead(ms:Float, follow:Bool):Void
    {
        playhead = limitTime(ms);
        if (follow && followPlayback && (playhead < viewStart || playhead > viewStart + span))
        {
            viewStart = limitView(playhead - span * 0.14);
            timelineDirty = true;
        }
        var x = pixels(playhead);
        cursor.x = trackX + Math.round(x);
        cursor.visible = isOpen && x >= 0 && x < trackW;
        playheadHead.x = cursor.x - 5;
        playheadHead.y = trackY;
        playheadHead.visible = cursor.visible;
        minimapHead.x = minimap.x + Math.min(minimapWidth - 1, playhead / minimapLength() * minimapWidth);
        minimapHead.visible = isOpen;
        updateTimecode();
    }

    function updateTimecode():Void
    {
        var whole = Std.int(playhead);
        if (whole == lastTimecode) return;
        lastTimecode = whole;
        timeText.text = clockText(playhead);
        var where = musicalPosition(playhead);
        positionText.text = "Compás " + where.measure + " · Pulso " + where.beat;
    }

    static function clockText(ms:Float):String
    {
        var whole = Std.int(Math.max(0, ms));
        var seconds = Std.int(whole % 60000 / 1000);
        var millis = whole % 1000;
        return Std.int(whole / 60000) + ":" + (seconds < 10 ? "0" : "") + seconds + "." + (millis < 100 ? (millis < 10 ? "00" : "0") : "") + millis;
    }

    static function musicalPosition(ms:Float):{measure:Int, beat:Int}
    {
        var step = Math.max(0, Conductor.getStepFromTime(ms));
        var boundaries = Conductor.sectionStepBoundaries;
        var section = boundaries.length > 0 ? Conductor.getSectionFromStep(Std.int(step)) : -1;
        if (section < 0) return {measure: Std.int(step / 16) + 1, beat: Std.int(step % 16 / 4) + 1};
        var offset = step - boundaries[section];
        if (section == boundaries.length - 1)
            return {measure: section + 1 + Std.int(offset / 16), beat: Std.int(offset % 16 / 4) + 1};
        return {measure: section + 1, beat: Std.int(offset / 4) + 1};
    }

    public function tick(elapsed:Float):Void
    {
        if (!isOpen) return;
        clock += elapsed;
        scrubClock += elapsed;
        if (capturesKeys())
        {
            if (!owner.paused) onPause();
            if (FlxG.keys.justPressed.ENTER) commitFields();
        }
        else handleKeys();

        if (lastPaused != owner.paused)
        {
            lastPaused = owner.paused;
            playButton.label = owner.paused ? "Reproducir" : "Pausa";
        }
        if (!owner.paused && !scrubbing) setPlayhead(Conductor.songPosition, true);
        handleMouse();
        if (timelineDirty || drawnVersion != doc.version) redraw();
    }

    function handleKeys():Void
    {
        if (!FlxG.keys.pressed.CONTROL)
        {
            if (FlxG.keys.justPressed.SPACE) togglePlay();
            if (FlxG.keys.justPressed.S) splitSelected();
            if (FlxG.keys.justPressed.HOME) goStart();
            if (FlxG.keys.justPressed.LEFT) nudge(-1);
            if (FlxG.keys.justPressed.RIGHT) nudge(1);
        }
        if (FlxG.keys.pressed.CONTROL)
        {
            if (FlxG.keys.justPressed.Z) history(FlxG.keys.pressed.SHIFT);
            if (FlxG.keys.justPressed.Y) history(true);
            if (FlxG.keys.justPressed.S) saveDocument();
            if (FlxG.keys.justPressed.C && current() != null) clipboard = Reflect.copy(current());
            if (FlxG.keys.justPressed.V && clipboard != null)
            {
                onPause();
                var block:VisualModchartBlock = Reflect.copy(clipboard);
                block.startMs = snapped(playhead);
                select(doc.add(block));
                applyPreview();
            }
            if (FlxG.keys.justPressed.D) duplicate();
        }
        if (FlxG.keys.justPressed.DELETE) removeSelected();
    }

    function handleMouse():Void
    {
        var pointer = FlxG.mouse.getViewPosition(cam);
        var x = pointer.x;
        var y = pointer.y;
        pointer.put();
        if (dragOrigin != null)
        {
            hideTooltip();
            updateDrag(x);
            return;
        }
        if (placeDragging)
        {
            updatePlacement();
            return;
        }
        if (cameraGesture != null)
        {
            updateCameraGesture(x, y);
            return;
        }
        if (scrubbing)
        {
            updateScrub(x);
            return;
        }
        if (minimapDragging)
        {
            updateMinimap(x);
            return;
        }
        var overTrack = x >= trackX && x < trackX + trackW && y >= trackY && y < trackY + TRACK_HEIGHT;
        updateHover(overTrack ? blockAt(x, y) : -1, x, y);
        if (overTrack)
        {
            if (FlxG.mouse.wheel != 0) changeView(x);
            else if (FlxG.mouse.justPressed)
            {
                if (y < trackY + RULER_HEIGHT) beginScrub(x);
                else clickTrack(x, y);
            }
            return;
        }
        if (FlxG.mouse.justPressed && x >= minimap.x && x < minimap.x + minimapWidth && y >= minimap.y - 4 && y < minimap.y + minimap.height + 4)
        {
            minimapDragging = true;
            updateMinimap(x);
            return;
        }
        if (!FlxG.mouse.justPressed && FlxG.mouse.wheel == 0) return;
        if (category >= 0 && x >= inspectorX && x < inspectorX + inspectorW && y >= inspectorY && y < inspectorY + INSPECTOR_HEIGHT)
        {
            if (FlxG.mouse.justPressed)
            {
                if (PsychUIInputText.focusOn != null) onPause();
                for (input in fields)
                    if (input.visible && FlxG.mouse.overlaps(input.bg, cam)) { onPause(); break; }
            }
            return;
        }
        if (!gameplayViewport().contains(x, y)) return;
        if (placement && current() != null && FlxG.mouse.justPressed)
        {
            beginPlacement();
            return;
        }
        if (!gestureMode || !owner.hasSongStarted()) return;
        if (FlxG.mouse.wheel != 0)
        {
            var block = cameraBlock("zoom");
            var from = block.value;
            block.value = Math.min(2, Math.max(0.25, from + FlxG.mouse.wheel * 0.05));
            if (block.value != from) putCameraBlock(block);
        }
        else if (FlxG.mouse.justPressed)
        {
            onPause();
            cameraGesture = cameraBlock("camera");
            cameraDragX = x;
            cameraDragY = y;
        }
    }

    function cameraBlock(kind:String):VisualModchartBlock
    {
        var at = snapped(playhead);
        var existing = cameraBlockIndex(kind, at);
        if (existing >= 0) return VisualModchartDocument.copy(doc.blocks[existing]);
        var block = VisualModchartDocument.empty(kind, at);
        block.durationMs = 0;
        if (kind == "zoom") block.value = owner.camGame.zoom;
        else
        {
            block.x = owner.camFollow.x;
            block.y = owner.camFollow.y;
        }
        return block;
    }

    function cameraBlockIndex(kind:String, at:Float):Int
    {
        for (i in 0...doc.blocks.length)
            if (doc.blocks[i].kind == kind && Math.abs(doc.blocks[i].startMs - at) < 1) return i;
        return -1;
    }

    function putCameraBlock(block:VisualModchartBlock):Void
    {
        onPause();
        var index = cameraBlockIndex(block.kind, block.startMs);
        select(index >= 0 ? doc.replace(index, block) : doc.add(block));
        applyPreview();
        if (block.startMs > playhead) onSeek(block.startMs);
    }

    function updateCameraGesture(x:Float, y:Float):Void
    {
        marker.setPosition(x - 3, y - 3);
        marker.visible = true;
        if (FlxG.mouse.pressed) return;
        var block = cameraGesture;
        cameraGesture = null;
        marker.visible = false;
        var dx = x - cameraDragX;
        var dy = y - cameraDragY;
        if (Math.abs(dx) + Math.abs(dy) < 4) return;
        var viewport = gameplayViewport();
        var pixelsPerWorldUnit = viewport.width / FlxG.width * owner.camGame.zoom;
        block.x -= dx / pixelsPerWorldUnit;
        block.y -= dy / pixelsPerWorldUnit;
        putCameraBlock(block);
    }

    function focusActor(actor:chimera.objects.Character):Void
    {
        if (actor == null || !owner.hasSongStarted()) return;
        var block = cameraBlock("camera");
        var center = actor.getMidpoint();
        block.x = center.x;
        block.y = center.y;
        center.put();
        putCameraBlock(block);
    }

    function blockAt(x:Float, y:Float):Int
    {
        if (y < trackY + RULER_HEIGHT) return -1;
        var lane = Std.int(Math.floor((y - trackY - RULER_HEIGHT) / LANE_HEIGHT));
        var index = doc.blocks.length - 1;
        while (index >= 0)
        {
            var block = doc.blocks[index];
            var left = trackX + pixels(block.startMs) - (block.durationMs == 0 ? 2 : 0);
            var right = left + blockWidth(block) + (block.durationMs == 0 ? 4 : 0);
            if (laneOf(block.kind) == lane && x >= left && x < right) return index;
            index--;
        }
        return -1;
    }

    function clickTrack(x:Float, y:Float):Void
    {
        var lane = Std.int(Math.floor((y - trackY - RULER_HEIGHT) / LANE_HEIGHT));
        var index = blockAt(x, y);
        if (index >= 0)
        {
            var block = doc.blocks[index];
            var left = trackX + pixels(block.startMs);
            var right = left + blockWidth(block);
            select(index);
            setStatusPublic(describe(block), true);
            dragOrigin = Reflect.copy(block);
            dragX = x;
            resize = block.durationMs > 0 && x >= right - (right - left > 10 ? 7 : 3);
            return;
        }
        cancelGesture();
        if (lane >= 0 && lane < LANES.length && lane == lastEmptyLane && clock - lastEmptyClick < DOUBLE_CLICK && Math.abs(x - lastEmptyX) < 8)
        {
            lastEmptyClick = -1;
            openLaneEffects(lane);
            return;
        }
        lastEmptyClick = clock;
        lastEmptyLane = lane;
        lastEmptyX = x;
        followPlayback = true;
        var ms = snapped(viewStart + (x - trackX) * span / trackW);
        setPlayhead(ms, false);
        onSeek(ms);
    }

    function openLaneEffects(lane:Int):Void
    {
        showCategory(lane + 1);
        var choices:Array<{title:String, action:Void->Void}> = switch (lane)
        {
            case 1: [for (i in 0...shaders.length) {title: shaders[i].title, action: () -> addEffect("shader", i)}];
            case 3: [for (i in 0...PARTICLE_PRESETS.length) {title: PARTICLE_PRESETS[i].title, action: () -> addParticlePreset(i)}];
            default: [for (kind in EFFECTS[lane + 1]) {title: EFFECT_LABELS[kind], action: () -> addEffect(kind)}];
        };
        openChoices("Añadir en " + LANES[lane] + " (" + clockText(snapped(playhead)) + ")", choices);
    }

    function beginScrub(x:Float):Void
    {
        onPause();
        cancelGesture();
        hideTooltip();
        followPlayback = true;
        scrubbing = true;
        scrubClock = SCRUB_INTERVAL;
        lastScrubMs = -1;
        updateScrub(x);
    }

    function updateScrub(x:Float):Void
    {
        var ms = snapped(viewStart + Math.max(0, Math.min(trackW, x - trackX)) * span / trackW);
        setPlayhead(ms, false);
        if (!FlxG.mouse.pressed)
        {
            scrubbing = false;
            onSeek(ms);
            return;
        }
        if (scrubClock >= SCRUB_INTERVAL && ms != lastScrubMs)
        {
            scrubClock = 0;
            lastScrubMs = ms;
            onSeek(ms);
        }
    }

    function minimapLength():Float
    {
        if (songLength > 0) return songLength;
        var end = viewStart + span;
        for (block in doc.blocks) end = Math.max(end, block.startMs + block.durationMs);
        return Math.max(1, end);
    }

    function updateMinimap(x:Float):Void
    {
        var ratio = Math.max(0, Math.min(1, (x - minimap.x) / minimapWidth));
        followPlayback = false;
        viewStart = limitView(ratio * minimapLength() - span * 0.5);
        timelineDirty = true;
        setPlayhead(playhead, false);
        if (!FlxG.mouse.pressed) minimapDragging = false;
    }

    function maxSpan():Float return Math.max(MAX_SPAN, songLength);

    function zoomBy(factor:Float):Void
    {
        var anchor = playhead >= viewStart && playhead <= viewStart + span ? playhead : viewStart + span * 0.5;
        var ratio = (anchor - viewStart) / span;
        span = Math.max(MIN_SPAN, Math.min(maxSpan(), span * factor));
        viewStart = limitView(anchor - ratio * span);
        timelineDirty = true;
        setPlayhead(playhead, false);
    }

    function fitSong():Void
    {
        if (songLength <= 0)
        {
            setStatusPublic("Aún no se conoce la duración de la canción.", false);
            return;
        }
        followPlayback = false;
        span = Math.max(MIN_SPAN, songLength);
        viewStart = 0;
        timelineDirty = true;
        setPlayhead(playhead, false);
    }

    function togglePlay():Void
    {
        cancelGesture();
        onTogglePlay();
    }

    function goStart():Void
    {
        followPlayback = true;
        viewStart = 0;
        timelineDirty = true;
        setPlayhead(0, false);
        onSeek(0);
    }

    function stepBeat(direction:Int):Void
    {
        onPause();
        var step = Conductor.getStepFromTime(playhead);
        var target = direction > 0 ? Math.floor(step / 4 + 0.001) + 1 : Math.ceil(step / 4 - 0.001) - 1;
        var ms = limitTime(msAtStep(Math.max(0, target) * 4));
        onSeek(ms);
        setPlayhead(ms, true);
    }

    function nudge(direction:Int):Void
    {
        var block = current();
        if (block == null)
        {
            stepBeat(direction);
            return;
        }
        var start = shifted(block.startMs, direction);
        if (start == block.startMs) return;
        onPause();
        var moved = VisualModchartDocument.copy(block);
        moved.startMs = start;
        select(doc.replace(selected, moved));
        applyPreview();
    }

    function shifted(ms:Float, direction:Int):Float
    {
        if (snap == 0) return limitTime(ms + direction * 10);
        var unit = STEPS[snap - 1];
        var step = Conductor.getStepFromTime(ms) / unit;
        var target = direction > 0 ? Math.floor(step + 0.001) + 1 : Math.ceil(step - 0.001) - 1;
        return limitTime(msAtStep(Math.max(0, target) * unit));
    }

    function splitSelected():Void
    {
        var block = current();
        if (block == null)
        {
            setStatusPublic("Selecciona un bloque y coloca el cursor donde quieras dividirlo.", false);
            return;
        }
        if (!SPLITTABLE.contains(block.kind))
        {
            setStatusPublic("Solo se dividen filtros, partículas, sacudidas y graves. En las transiciones cambiaría el recorrido.", false);
            return;
        }
        var at = snapped(playhead);
        if (block.durationMs <= 0 || at <= block.startMs || at >= block.startMs + block.durationMs)
        {
            setStatusPublic("Coloca el cursor dentro del bloque para dividirlo.", false);
            return;
        }
        onPause();
        cancelGesture();
        var index = doc.split(selected, at);
        if (index < 0)
        {
            setStatusPublic("No se pudo dividir: se alcanzó el límite de bloques.", false);
            return;
        }
        select(index);
        applyPreview();
    }

    function updateHover(index:Int, x:Float, y:Float):Void
    {
        if (index < 0)
        {
            hideTooltip();
            return;
        }
        if (index != hovered || doc.version != drawnVersion)
        {
            hovered = index;
            tooltipText.text = tooltipFor(doc.blocks[index]);
        }
        tooltip.x = Math.min(x + 14, FlxG.width - TOOLTIP_WIDTH - 4);
        tooltip.y = Math.max(4, y - TOOLTIP_HEIGHT - 10);
        tooltipText.x = tooltip.x + 6;
        tooltipText.y = tooltip.y + 5;
        tooltip.visible = tooltipText.visible = true;
    }

    function hideTooltip():Void
    {
        hovered = -2;
        tooltip.visible = tooltipText.visible = false;
    }

    function tooltipFor(block:VisualModchartBlock):String
    {
        var where = musicalPosition(block.startMs);
        var text = blockTitle(block) + "  ·  " + LANES[laneOf(block.kind)]
            + "\nInicio: compás " + where.measure + ", pulso " + where.beat + " (" + clockText(block.startMs) + ")";
        text += block.durationMs > 0
            ? "\nDuración: " + durationText(block) + " (" + fmt(block.durationMs / 1000) + " s)" : "\nInstantáneo";
        if (block.durationMs > 0 && EASED.contains(block.kind))
            text += "\nCurva: " + (EASING_NAMES.exists(block.easing) ? EASING_NAMES[block.easing] : block.easing);
        return text;
    }

    function describe(block:VisualModchartBlock):String
    {
        var where = musicalPosition(block.startMs);
        var text = blockTitle(block) + " · empieza en el compás " + where.measure + ", pulso " + where.beat;
        return block.durationMs > 0
            ? text + " y dura " + durationText(block) + ". Arrastra su borde derecho para alargarlo."
            : text + ". Es instantáneo: arrástralo para moverlo.";
    }

    static function durationText(block:VisualModchartBlock):String
    {
        var beats = (Conductor.getStepFromTime(block.startMs + block.durationMs) - Conductor.getStepFromTime(block.startMs)) / 4;
        if (beats >= 4)
        {
            var measures = Math.round(beats / 4 * 100) / 100;
            return measures + (measures == 1 ? " compás" : " compases");
        }
        var rounded = Math.round(beats * 100) / 100;
        return rounded + (rounded == 1 ? " pulso" : " pulsos");
    }

    function updateDrag(x:Float):Void
    {
        if (drag == null && Math.abs(x - dragX) > 3)
        {
            onPause();
            drag = Reflect.copy(dragOrigin);
        }
        if (drag != null)
        {
            var delta = (x - dragX) * span / trackW;
            if (resize)
                drag.durationMs = Math.max(0, snapped(dragOrigin.startMs + dragOrigin.durationMs + delta) - dragOrigin.startMs);
            else
                drag.startMs = snapped(dragOrigin.startMs + delta);
            timelineDirty = true;
        }
        if (!FlxG.mouse.pressed)
        {
            if (drag != null)
            {
                select(doc.replace(selected, drag));
                applyPreview();
            }
            cancelGesture();
        }
    }

    function beginPlacement():Void
    {
        onPause();
        placing = Reflect.copy(current());
        var point = placementPoint(placing);
        placingAtX = point.x;
        placingAtY = point.y;
        point.put();
        dragPlacement = placementRelative;
        placeDragging = true;
        updatePlacement();
    }

    public function gameplayViewport():Rectangle
    {
        var left = LIBRARY_WIDTH + 23.0;
        var top = SIDEBAR_TOP + 32.0;
        var right = inspectorX - 12.0;
        var bottom = panelY - 37;
        var availableWidth = Math.max(1, right - left);
        var availableHeight = Math.max(1, bottom - top);
        var scale = Math.min(availableWidth / FlxG.width, availableHeight / FlxG.height);
        var width = FlxG.width * scale;
        var height = FlxG.height * scale;
        viewerBounds.setTo(left + (availableWidth - width) * 0.5, top + (availableHeight - height) * 0.5, width, height);
        return viewerBounds;
    }

    function placementPoint(block:VisualModchartBlock):flixel.math.FlxPoint
    {
        var viewport = gameplayViewport();
        var gameX = (FlxG.mouse.gameX - viewport.x) * FlxG.width / viewport.width;
        var gameY = (FlxG.mouse.gameY - viewport.y) * FlxG.height / viewport.height;
        return worldAt(block, gameX, gameY);
    }

    function worldAt(block:VisualModchartBlock, gameX:Float, gameY:Float):flixel.math.FlxPoint
    {
        var target = isHud(block) ? owner.camHUD : owner.camGame;
        var view = target.gameToViewPosition(gameX, gameY);
        var point = target.viewToWorldPosition(view);
        view.put();
        return point;
    }

    function isHud(block:VisualModchartBlock):Bool
    {
        return switch (block.kind)
        {
            case "particle": block.target == "hud";
            case "position":
                var sprite = owner.getLuaSprite(block.target);
                sprite != null ? sprite.cameras != null && sprite.cameras.contains(owner.camHUD)
                    : TARGETS.contains(block.target) && ["boyfriend", "dad", "gf"].indexOf(block.target) < 0;
            default: false;
        };
    }

    function updatePlacement():Void
    {
        var world = placementPoint(placing);
        var pointer = FlxG.mouse.getViewPosition(cam);
        marker.setPosition(pointer.x - 3, pointer.y - 3);
        marker.visible = true;
        if (dragPlacement)
        {
            placing.x = current().x + world.x - placingAtX;
            placing.y = current().y + world.y - placingAtY;
        }
        else
        {
            placing.x = world.x;
            placing.y = world.y;
        }
        for (key in ["x", "y"]) fields[key].text = fmt(key == "x" ? placing.x : placing.y);
        world.put();
        pointer.put();
        if (!FlxG.mouse.pressed)
        {
            select(doc.replace(selected, placing));
            cancelGesture();
            applyPreview();
        }
    }

    function changeView(x:Float):Void
    {
        followPlayback = false;
        var wheel = FlxG.mouse.wheel;
        if (!FlxG.keys.pressed.CONTROL)
            viewStart = limitView(viewStart - wheel * span * 0.16);
        else
        {
            var ratio = (x - trackX) / trackW;
            var anchor = viewStart + ratio * span;
            span = Math.max(MIN_SPAN, Math.min(maxSpan(), span * Math.pow(0.82, wheel)));
            viewStart = limitView(anchor - ratio * span);
        }
        timelineDirty = true;
        setPlayhead(playhead, false);
    }

    function centerPlayback():Void
    {
        followPlayback = true;
        viewStart = limitView(playhead - span * 0.5);
        timelineDirty = true;
        setPlayhead(playhead, false);
    }

    function cycleRuler():Void
    {
        ruler = (ruler + 1) % RULERS.length;
        timelineDirty = true;
        refreshInspector();
    }

    function cycleSnap():Void
    {
        snap = (snap + 1) % SNAP_NAMES.length;
        refreshInspector();
    }

    function limitTime(ms:Float):Float
        return Math.max(0, songLength > 0 ? Math.min(songLength, ms) : ms);

    function limitView(ms:Float):Float
        return Math.max(0, songLength > 0 ? Math.min(Math.max(0, songLength - span), ms) : ms);

    function snapped(ms:Float):Float
    {
        ms = limitTime(ms);
        if (snap == 0) return ms;
        var step = Conductor.getStepFromTime(ms);
        var interval = STEPS[snap - 1];
        var boundaries = Conductor.sectionStepBoundaries;
        if (snap == 3 && boundaries.length > 0 && step <= boundaries[boundaries.length - 1])
        {
            var index = Conductor.getSectionFromStep(Std.int(step));
            var left = boundaries[index];
            var right = boundaries[Std.int(Math.min(index + 1, boundaries.length - 1))];
            return limitTime(msAtStep(step - left <= right - step ? left : right));
        }
        return limitTime(msAtStep(Math.round(step / interval) * interval));
    }

    static function msAtStep(step:Float):Float
    {
        var changes = Conductor.bpmChangeMap;
        if (changes.length > 0 && step < changes[0].stepTime && Conductor.mapInitialBpm > 0)
            return step * 15000 / Conductor.mapInitialBpm;
        return Conductor.getTimeFromStep(step);
    }

    inline function pixels(ms:Float):Float return (ms - viewStart) * trackW / span;
    inline function blockWidth(block:VisualModchartBlock):Float return Math.max(8, block.durationMs * trackW / span);

    static function laneOf(kind:String):Int
        return switch (kind)
        {
            case "camera" | "zoom" | "shake" | "bass" | "roll" | "cameraRelease" | "mirror": 0;
            case "shader": 1;
            case "tint" | "flash": 2;
            case "particle": 3;
            default: 4;
        };

    function current():VisualModchartBlock
        return selected >= 0 && selected < doc.blocks.length ? doc.blocks[selected] : null;

    function showCategory(index:Int):Void
    {
        blurInputs();
        cancelGesture();
        category = index;
        refreshInspector();
    }

    function select(index:Int):Void
    {
        blurInputs();
        selected = index;
        var block = current();
        if (block != null)
        {
            category = laneOf(block.kind) + 1;
            loadFields(block);
        }
        refreshInspector();
        timelineDirty = true;
    }

    function addParticlePreset(index:Int):Void
    {
        onPause();
        var preset = PARTICLE_PRESETS[index];
        var block = VisualModchartDocument.empty("particle", snapped(playhead));
        block.alias = ["chispas", "confeti", "ceniza", "polvo", "lluvia", "rafaga", "burbujas"][index];
        block.value = preset.count;
        block.speed = preset.speed;
        block.angle = preset.angle;
        block.size = preset.size;
        block.life = preset.life;
        block.color = preset.color;
        block.colorEnd = preset.end;
        block.durationMs = preset.duration;
        block.x = owner.camFollow.x;
        block.y = owner.camFollow.y;
        select(doc.add(block));
        preparePlacement(false);
    }

    function addEffect(kind:String, shaderPreset:Int = 0):Void
    {
        onPause();
        var block = VisualModchartDocument.empty(kind, snapped(playhead));
        if (kind == "position") readTargetPosition(block);
        if (kind == "shader")
        {
            if (shaderPreset < 0 || shaderPreset >= shaders.length) return;
            assignShader(block, shaderPreset);
        }
        select(doc.add(block));
        if (kind == "particle" || kind == "camera" || kind == "position") preparePlacement(kind == "position");
        else applyPreview();
    }

    function removeSelected():Void
    {
        if (current() == null) return;
        onPause();
        cancelGesture();
        doc.remove(selected);
        select(-1);
        applyPreview();
    }

    function duplicate():Void
    {
        if (current() == null) return;
        onPause();
        var block:VisualModchartBlock = Reflect.copy(current());
        block.startMs = snapped(block.startMs + Math.max(block.durationMs, 160));
        select(doc.add(block));
        applyPreview();
    }

    function history(redo:Bool):Void
    {
        onPause();
        cancelGesture();
        if (redo ? doc.redo() : doc.undo())
        {
            select(-1);
            applyPreview();
        }
    }

    function armPlacement():Void
    {
        var block = current();
        preparePlacement(block != null && block.kind == "position");
    }

    function preparePlacement(relative:Bool):Void
    {
        placement = current() != null;
        placementRelative = relative;
        if (placement) setStatusPublic(relative ? "Arrastra en el visor para desplazar desde la posición actual."
            : "Haz clic en el visor para colocar el efecto en ese punto.", true);
    }

    function cancelGesture():Void
    {
        drag = null;
        dragOrigin = null;
        placement = false;
        placeDragging = false;
        cameraGesture = null;
        placing = null;
        scrubbing = false;
        minimapDragging = false;
        marker.visible = false;
    }

    function applyCurrentDifficulty():Void
    {
        onPause();
        fields["difficulty"].text = fields["difficulty"].text.length == 0
            ? (PlayState.difficultyName == null ? "" : PlayState.difficultyName) : "";
        commitFields();
    }

    function chooseTarget():Void
    {
        var block = current();
        if (block == null) return;
        var targets = switch (block.kind)
        {
            case "character" | "animation": ["boyfriend", "dad", "gf"];
            case "shader" | "roll" | "flash" | "shake": ["game", "hud", "other"];
            case "particle": ["game", "hud"];
            default: TARGETS.concat(owner.getLuaSpriteTags().filter(VisualShaderCatalog.validId));
        };
        openChoices("Destino del efecto", [for (target in targets) {title: targetLabel(target), action: () -> editSelected(edited -> {
            edited.target = target;
            if (edited.kind == "position") readTargetPosition(edited);
        })}]);
    }

    static function targetLabel(target:String):String
    {
        return switch (target)
        {
            case "boyfriend": "Jugador";
            case "dad": "Oponente";
            case "gf": "Acompañante";
            case "game": "Escenario y personajes";
            case "hud": "Notas e interfaz";
            case "other": "Superposiciones";
            default: target;
        };
    }

    function readTargetPosition(block:VisualModchartBlock):Void
    {
        var sprite = owner.getLuaSprite(block.target);
        var target:Dynamic = sprite != null ? sprite : Reflect.getProperty(owner, block.target);
        if (target == null) return;
        block.x = Reflect.getProperty(target, "x");
        block.y = Reflect.getProperty(target, "y");
    }

    function chooseShader():Void
    {
        openChoices("Filtro del mod", [for (i in 0...shaders.length)
            {title: shaders[i].title, action: () -> editSelected(block -> assignShader(block, i))}]);
    }

    function importShader():Void
    {
        onPause();
        var dialog = new lime.ui.FileDialog();
        dialog.onSelect.add(path -> {
            if (!isOpen || !owner.exists) return;
            try
            {
                var id = VisualShaderCatalog.importFragment(path);
                shaders = VisualShaderCatalog.build(BASE_SHADERS);
                for (i in 0...shaders.length)
                {
                    if (shaders[i].resource != id) continue;
                    filterPage = Std.int(i / effectButtons.length);
                    if (current() != null && current().kind == "shader") editSelected(block -> assignShader(block, i));
                    break;
                }
                refreshInspector();
                setStatusPublic("Filtro guardado en shaders/" + id + ".frag.", true);
            }
            catch (error:Dynamic) setStatusPublic(Std.string(error), false);
        });
        if (!dialog.browse(lime.ui.FileDialogType.OPEN, "*.frag", VisualShaderCatalog.modShaderFolder(), "Importar filtro GLSL"))
            setStatusPublic("El selector de archivos no está disponible.", false);
    }

    public function missingShaderResource():String
    {
        for (block in doc.blocks)
            if (block.kind == "shader")
            {
                var resource = block.shader != null && block.shader != "" ? block.shader : block.alias;
                if (!VisualShaderCatalog.exists(resource, BASE_SHADERS)) return resource != null && resource != "" ? resource : "(sin elegir)";
            }
        return null;
    }

    function editSelected(edit:VisualModchartBlock->Void):Void
    {
        var currentBlock = current();
        if (currentBlock == null) return;
        onPause();
        var block = VisualModchartDocument.copy(currentBlock);
        edit(block);
        cancelGesture();
        select(doc.replace(selected, block));
        applyPreview();
    }

    function openChoices(title:String, choices:Array<{title:String, action:Void->Void}>, page:Int = 0):Void
    {
        if (choices.length == 0)
        {
            setStatusPublic("No hay opciones disponibles para este bloque.", false);
            return;
        }
        onPause();
        blurInputs();
        var menu = new EditorQuickPanel(title);
        menu.setOpener(owner);
        menu.setCamera(cam);
        menu.setSaveStyle("Elige una opción");
        for (i in page * 5...Std.int(Math.min(choices.length, page * 5 + 5)))
        {
            var choice = choices[i];
            menu.addButton(choice.title, ChartEditorTheme.COL_TEXT, () -> {
                owner.closeSubState();
                choice.action();
            });
        }
        if (page > 0) menu.addButton("Anterior", ChartEditorTheme.COL_TEXT_DIM, () -> {
            owner.closeSubState();
            openChoices(title, choices, page - 1);
        });
        if ((page + 1) * 5 < choices.length) menu.addButton("Siguiente", ChartEditorTheme.COL_ACCENT, () -> {
            owner.closeSubState();
            openChoices(title, choices, page + 1);
        });
        owner.openSubState(menu);
    }

    function updateViewButtons():Void
    {
        gestureButton.label = gestureMode ? "Gestos: sí" : "Gestos: no";
        displayButton.label = hideGameplayHud ? "Mostrar notas" : "Ocultar notas";
    }

    function showViewOptions():Void
    {
        openChoices("Opciones del visor", [
            {title: "Unidad de la regla", action: () -> openChoices("Unidad de la regla", [for (i in 0...RULERS.length)
                {title: RULERS[i], action: () -> { ruler = i; timelineDirty = true; refreshInspector(); }}])},
            {title: "Ajuste de bloques a la cuadrícula", action: () -> openChoices("Ajuste de bloques", [for (i in 0...SNAP_NAMES.length)
                {title: SNAP_NAMES[i], action: () -> { snap = i; refreshInspector(); }}])},
            {title: hideGameplayHud ? "Mostrar notas e interfaz" : "Ocultar notas e interfaz", action: () -> { hideGameplayHud = !hideGameplayHud; updateViewButtons(); }},
            {title: gestureMode ? "Desactivar rueda y arrastre" : "Activar rueda y arrastre", action: () -> { gestureMode = !gestureMode; cancelGesture(); updateViewButtons(); }},
            {title: "Centrar la línea de tiempo en el cursor", action: centerPlayback}
        ]);
    }

    function showEffectOptions():Void
    {
        var block = current();
        if (block == null) return;
        var options:Array<{title:String, action:Void->Void}> = [];
        if (fields["target"].visible) options.push({title: "Elegir destino", action: chooseTarget});
        if (fields["easing"].visible) options.push({title: "Curva de movimiento", action: () -> {
            var values = ["linear", "quadIn", "quadOut", "quadInOut"];
            var names = ["Lineal", "Acelera al empezar", "Frena al terminar", "Suave al empezar y terminar"];
            openChoices("Curva de movimiento", [for (i in 0...values.length) {title: names[i], action: () -> editSelected(b -> { b.easing = values[i]; })}]);
        }});
        if (fields["duration"].visible) options.push({title: "Duración en pulsos", action: () -> {
            var values = [0.0, 0.25, 0.5, 1.0, 2.0, 4.0];
            openChoices("Duración", [for (beats in values)
                {title: beats == 0 ? "Instantáneo" : Std.string(beats) + " pulsos", action: () -> editSelected(b -> {
                    var step = Conductor.getStepFromTime(b.startMs);
                    b.durationMs = Math.max(0, msAtStep(step + beats * 4) - b.startMs);
                })}]);
        }});
        if (fields["x"].visible && fields["y"].visible)
        {
            options.push({title: "Colocar con un clic", action: () -> preparePlacement(false)});
            options.push({title: "Desplazar arrastrando", action: () -> preparePlacement(true)});
            options.push({title: "Elegir un punto del encuadre", action: chooseViewerAnchor});
        }
        if (block.kind == "shader")
        {
            options.push({title: "Elegir filtro", action: chooseShader});
            options.push({title: "Elegir parámetro del filtro", action: () -> openChoices("Parámetro GLSL",
                [for (uniform in VisualShaderCatalog.uniforms(block.shader)) {title: uniform, action: () -> editSelected(b -> { b.uniform = uniform; })}])});
        }
        if (colorSwatch.visible)
        {
            var colors = ["FFFFFF", "FF5CA8", "66E8FF", "FFDB80", "AD83FF", "101020"];
            var names = ["Blanco", "Magenta", "Cian", "Dorado", "Violeta", "Azul oscuro"];
            options.push({title: "Color predefinido", action: () -> openChoices("Color",
                [for (i in 0...colors.length) {title: names[i], action: () -> editSelected(b -> { b.color = colors[i]; })}])});
        }
        if (block.kind == "animation") options.push({title: "Elegir animación", action: chooseAnimation});
        if (block.kind == "character") options.push({title: "Elegir personaje", action: () -> openChoices("Personajes del mod",
            [for (name in VisualShaderCatalog.characterIds()) {title: name, action: () -> editSelected(b -> { b.alias = name; })}])});
        var values:Array<Float> = switch (block.kind)
        {
            case "zoom" | "scale": [0.5, 0.75, 1, 1.25, 1.5, 2];
            case "roll": [-30, -15, 0, 15, 30];
            case "shake": [0.005, 0.01, 0.02];
            case "bass": [0.02, 0.035, 0.06];
            case "mirror" | "visibility": [0, 1];
            case "scroll": [0.5, 0.75, 1, 1.25, 1.5, 2];
            case "particle": [8, 16, 24, 32, 48];
            case "alpha" | "tint" | "shader": [0, 0.25, 0.5, 0.75, 1];
            default: [];
        };
        if (values.length > 0) options.push({title: fieldLabels["value"].text, action: () -> openChoices(fieldLabels["value"].text,
            [for (value in values) {title: valueLabel(block.kind, value), action: () -> editSelected(b -> { b.value = value; })}])});
        if (options.length == 0)
            options.push({title: "Mover el evento al cursor", action: () -> editSelected(b -> { b.startMs = snapped(playhead); })});
        openChoices(EFFECT_LABELS[block.kind], options);
    }

    static function valueLabel(kind:String, value:Float):String
    {
        return switch (kind)
        {
            case "mirror": value == 0 ? "Ocultar el espejo" : "Usar la opción del juego";
            case "visibility": value == 0 ? "Ocultar" : "Mostrar";
            default: Std.string(value);
        };
    }

    function chooseAnimation():Void
    {
        var block = current();
        if (block == null) return;
        var actor = switch (block.target) { case "dad": owner.dad; case "gf": owner.gf; default: owner.boyfriend; };
        if (actor == null) return;
        openChoices("Animaciones de " + targetLabel(block.target), [for (name in actor.animation.getNameList())
            {title: name, action: () -> editSelected(b -> { b.alias = name; })}]);
    }

    function chooseViewerAnchor():Void
    {
        var anchors = [
            {title: "Centro", x: 0.5, y: 0.5}, {title: "Izquierda", x: 0.25, y: 0.5},
            {title: "Derecha", x: 0.75, y: 0.5}, {title: "Arriba", x: 0.5, y: 0.25},
            {title: "Abajo", x: 0.5, y: 0.75}
        ];
        openChoices("Punto del encuadre", [for (anchor in anchors) {title: anchor.title, action: () -> editSelected(b -> {
            var point = worldAt(b, anchor.x * FlxG.width, anchor.y * FlxG.height);
            b.x = point.x;
            b.y = point.y;
            point.put();
        })}]);
    }

    function assignShader(block:VisualModchartBlock, index:Int):Void
    {
        var preset = shaders[index];
        block.shader = preset.resource;
        block.uniform = preset.uniform;
        block.alias = preset.resource;
        block.value = preset.value;
    }

    static function fmt(value:Float):String return Std.string(Math.fround(value * 1000) / 1000);

    function loadFields(block:VisualModchartBlock):Void
    {
        fields["start"].text = fmt(block.startMs);
        fields["duration"].text = fmt(block.durationMs);
        fields["target"].text = block.target;
        fields["x"].text = fmt(block.x);
        fields["y"].text = fmt(block.y);
        fields["value"].text = fmt(block.value);
        fields["easing"].text = block.easing;
        fields["difficulty"].text = block.difficulty;
        fields["alias"].text = block.alias;
        fields["shader"].text = block.shader == null ? "" : block.shader;
        fields["uniform"].text = block.uniform == null ? "" : block.uniform;
        fields["speed"].text = fmt(block.speed == null ? 65 : block.speed);
        fields["angle"].text = fmt(block.angle == null ? -90 : block.angle);
        fields["size"].text = fmt(block.size == null ? 5 : block.size);
        fields["life"].text = fmt(block.life == null ? 0.6 : block.life);
        fields["colorEnd"].text = block.colorEnd == null ? "" : block.colorEnd;
        var n = Std.parseInt("0x" + block.color);
        if (n == null) n = 0xFFFFFF;
        fields["r"].text = Std.string((n >> 16) & 255);
        fields["g"].text = Std.string((n >> 8) & 255);
        fields["b"].text = Std.string(n & 255);
        updateSwatch();
    }

    function commitFields():Void
    {
        var block = current();
        if (block == null || category != laneOf(block.kind) + 1) return;
        onPause();
        var edited:VisualModchartBlock = Reflect.copy(block);
        for (key in ["start", "duration", "x", "y", "value", "speed", "angle", "size", "life"])
        {
            if (!fields[key].visible) continue;
            var value = Std.parseFloat(fields[key].text);
            if (!Math.isFinite(value))
            {
                setStatusPublic("Revisa el valor de " + fieldLabels[key].text + ".", false);
                return;
            }
            switch (key)
            {
                case "start": edited.startMs = limitTime(value);
                case "duration": edited.durationMs = Math.max(0, value);
                case "x": edited.x = value;
                case "y": edited.y = value;
                case "speed": edited.speed = Math.max(0, Math.min(700, value));
                case "angle": edited.angle = Math.max(-180, Math.min(180, value));
                case "size": edited.size = Math.max(1, Math.min(32, value));
                case "life": edited.life = Math.max(0.05, Math.min(3, value));
                default: edited.value = value;
            }
        }
        edited.target = StringTools.trim(fields["target"].text);
        edited.easing = StringTools.trim(fields["easing"].text);
        edited.difficulty = StringTools.trim(fields["difficulty"].text);
        edited.alias = StringTools.trim(fields["alias"].text);
        edited.shader = StringTools.trim(fields["shader"].text);
        edited.uniform = StringTools.trim(fields["uniform"].text);
        if (edited.kind == "shader" && !VisualShaderCatalog.exists(edited.shader, BASE_SHADERS))
        {
            setStatusPublic("No se encontró ese filtro. Busca en la biblioteca o importa el archivo .frag.", false);
            return;
        }
        if (edited.kind == "character" && !~/^[a-zA-Z0-9_][a-zA-Z0-9_-]{0,79}$/.match(edited.alias))
        {
            setStatusPublic("Indica el ID del personaje, sin .json.", false);
            return;
        }
        if (edited.kind == "animation" && edited.alias.length == 0)
        {
            setStatusPublic("Indica el nombre de la animación.", false);
            return;
        }
        if (edited.kind == "particle")
        {
            var colorEnd = StringTools.trim(fields["colorEnd"].text).toUpperCase();
            if (colorEnd.length > 0 && !~/^[0-9A-F]{6}$/.match(colorEnd))
            {
                setStatusPublic("El color final usa seis dígitos RGB hexadecimales.", false);
                return;
            }
            edited.colorEnd = colorEnd.length > 0 ? colorEnd : null;
        }
        if (colorSwatch.visible)
        {
            var color = readColor();
            if (color == null) { setStatusPublic("Los canales RGB deben ser enteros entre 0 y 255.", false); return; }
            edited.color = StringTools.hex(color, 6);
        }
        select(doc.replace(selected, edited));
        applyPreview();
    }

    function readColor():Null<Int>
    {
        var color = 0;
        for (key in ["r", "g", "b"])
        {
            var input = StringTools.trim(fields[key].text);
            if (!~/^[0-9]{1,3}$/.match(input)) return null;
            var channel = Std.parseInt(input);
            if (channel == null || channel > 255) return null;
            color = color * 256 + channel;
        }
        return color;
    }

    function updateSwatch():Void
    {
        var color = readColor();
        if (color != null) colorSwatch.color = 0xFF000000 | color;
    }

    function applyPreview():Void
    {
        var error = onApply();
        if (error == null) markApplied();
        setStatusPublic(error == null ? "Vista previa actualizada." : error, error == null);
    }

    function saveDocument():Void
    {
        var result = onSave();
        setStatusPublic(result.message, result.ok);
    }

    function blurInputs():Void
    {
        var focus = PsychUIInputText.focusOn;
        if (focus == null) return;
        for (input in fields) if (input == focus) { PsychUIInputText.focusOn = null; return; }
    }

    function refreshInspector():Void
    {
        for (widget in categoryWidgets) toggle(widget, false);
        for (i in 0...categoryButtons.length)
            categoryButtons[i].label = CATEGORIES[i] + (category == i ? "  •" : "");
        snapToolButton.label = "Imán: " + SNAP_NAMES[snap];
        rulerToolButton.label = "Regla: " + RULERS[ruler];
        rulerCaption.text = RULERS[ruler];
        if (!isOpen || category < 0) return;
        var block = current();
        var editing = block != null && laneOf(block.kind) + 1 == category;
        inspectorTitle.text = editing ? "Propiedades  /  " + EFFECT_LABELS[block.kind] : "Propiedades";
        toggle(inspectorHelp, !editing && category != 0 && category != 6);
        toggle(importShaderButton, category == 2);
        if (category == 0)
        {
            rulerButton.label = "Regla: " + RULERS[ruler];
            gridButton.label = "Cuadrícula: " + SNAP_NAMES[snap];
            previewDifficulty.text = "Dificultad: " + (PlayState.difficultyName == null ? "" : PlayState.difficultyName)
                + "  |  Espejo en Opciones: " + (chimera.backend.ClientPrefs.borderMirrorEnabled ? "ON" : "OFF");
            toggle(rulerButton, true);
            toggle(gridButton, true);
            toggle(previewDifficulty, true);
        }
        for (widget in categoryWidgets)
            if (Std.isOfType(widget, PsychUIButton))
            {
                var control:PsychUIButton = cast widget;
                if ((category == 0 && control.name == "time") || (category == 6 && control.name == "file") || (editing && control.name == "block-options")) toggle(control, true);
            }
        if (category == 2)
        {
            var first = filterPage * effectButtons.length;
            for (i in 0...effectButtons.length)
            {
                var preset = first + i;
                if (preset >= shaders.length) break;
                effectButtons[i].label = "+ " + shaders[preset].title;
                toggle(effectButtons[i], true);
            }
            toggle(previousFilters, filterPage > 0);
            toggle(nextFilters, first + effectButtons.length < shaders.length);
        }
        else if (category == 4)
        {
            for (i in 0...PARTICLE_PRESETS.length)
            {
                effectButtons[i].label = "+ " + PARTICLE_PRESETS[i].title;
                toggle(effectButtons[i], true);
            }
        }
        else for (i in 0...EFFECTS[category].length)
        {
            var effect = EFFECTS[category][i];
            effectButtons[i].label = "+ " + EFFECT_LABELS[effect];
            toggle(effectButtons[i], true);
        }
        if (!editing) return;

        var kind = block.kind;
        var position = kind == "camera" || kind == "particle" || kind == "position";
        var color = kind == "tint" || kind == "flash" || kind == "particle";
        for (key in ["start", "difficulty"]) showField(key);
        if (["cameraRelease", "mirror", "character", "animation"].indexOf(kind) < 0) showField("duration");
        if (["camera", "zoom", "roll", "tint", "position", "alpha", "scale", "scroll"].indexOf(kind) >= 0) showField("easing");
        var targetEditable = ["camera", "zoom", "bass", "cameraRelease", "mirror", "scroll"].indexOf(kind) < 0;
        if (targetEditable) showField("target");
        if (position) for (key in ["x", "y"]) showField(key);
        if (kind == "bass") showField("x");
        fieldLabels["x"].text = kind == "bass" ? "Umbral 0–1" : "X";
        if (["camera", "position", "flash", "cameraRelease", "character", "animation"].indexOf(kind) < 0) showField("value");
        fieldLabels["alias"].text = kind == "character" ? "ID personaje" : (kind == "animation" ? "Animación" : "Alias");
        if (kind == "character" || kind == "animation") showField("alias");
        fieldLabels["value"].text = switch (kind)
        {
            case "particle": "Cantidad";
            case "zoom" | "bass": "Zoom";
            case "visibility": "Visible 0–1";
            case "roll": "Ángulo °";
            case "scroll": "Multiplicador";
            case "mirror": "Usar opción 0–1";
            default: "Intensidad";
        };
        if (kind == "shader") for (key in ["shader", "alias", "uniform"]) showField(key);
        if (kind == "particle") for (key in ["speed", "angle", "size", "life", "colorEnd"]) showField(key);
        if (color) for (key in ["r", "g", "b"]) showField(key);
        toggle(colorSwatch, color);
        for (i in 0...propertyButtons.length) toggle(propertyButtons[i], i != 2 || position);
        toggle(targetButton, targetEditable);
        if (kind == "shader")
        {
            var preset = "Personalizado";
            for (item in shaders) if (item.resource == block.shader) preset = item.title;
            shaderButton.label = "Catálogo: " + preset;
            toggle(shaderButton, true);
        }
    }

    function showField(key:String):Void
    {
        toggle(fields[key], true);
        toggle(fieldLabels[key], true);
    }

    static function toggle(widget:FlxSprite, visible:Bool):Void
    {
        widget.visible = visible;
        widget.active = visible && (Std.isOfType(widget, PsychUIButton) || Std.isOfType(widget, PsychUIInputText));
    }

    inline function fill(x:Float, y:Float, w:Float, h:Float, color:Int):Void
    {
        var left = Math.max(0, Math.floor(x));
        var right = Math.min(trackW, Math.ceil(x + w));
        if (right <= left) return;
        rect.setTo(left, y, right - left, h);
        track.pixels.fillRect(rect, color);
    }

    function redraw():Void
    {
        timelineDirty = false;
        drawnVersion = doc.version;
        fill(0, 0, trackW, TRACK_HEIGHT, INSET);
        fill(0, 0, trackW, RULER_HEIGHT, RULER_BG);
        drawGrid();
        fill(0, RULER_HEIGHT - 1, trackW, 1, LANE_LINE);
        for (lane in 1...LANES.length + 1) fill(0, RULER_HEIGHT + lane * LANE_HEIGHT - 1, trackW, 1, LANE_LINE);
        drawRuler();
        for (entry in clipLabels) entry.visible = false;
        var captionIndex = 0;
        var counts = [for (_ in 0...LANES.length) 0];
        for (i in 0...doc.blocks.length)
        {
            var block = (i == selected && drag != null) ? drag : doc.blocks[i];
            var lane = laneOf(block.kind);
            counts[lane]++;
            var x = pixels(block.startMs);
            var width = blockWidth(block);
            if (x + width < -12 || x > trackW + 12) continue;
            var y = RULER_HEIGHT + lane * LANE_HEIGHT + 3;
            if (block.durationMs == 0) drawInstant(block, x, y, i == selected);
            else drawClip(block, x, y, width, COLORS[lane], i == selected);
            if (captionIndex >= clipLabels.length) continue;
            var left = block.durationMs == 0 ? x + 14 : Math.max(x, 0) + 6;
            var available = block.durationMs == 0 ? Math.min(150, trackW - left) : Math.min(x + width, trackW) - left - 6;
            if (available < 34) continue;
            var caption = clipLabels[captionIndex++];
            caption.x = trackX + left;
            caption.y = trackY + y + 3;
            caption.fieldWidth = available;
            caption.wordWrap = false;
            caption.color = block.durationMs == 0 ? ChartEditorTheme.COL_TEXT_DIM : INSET;
            var title = block.durationMs == 0 ? blockTitle(block) : clipCaption(block);
            var limit = Std.int(available / 6.5);
            caption.text = title.length > limit ? title.substr(0, Std.int(Math.max(1, limit - 1))) + "…" : title;
            caption.visible = true;
        }
        for (i in 0...laneCounts.length) laneCounts[i].text = counts[i] == 0 ? "" : Std.string(counts[i]);
        track.dirty = true;
        drawMinimap();
        var range = Math.log(maxSpan() / MIN_SPAN);
        var zoomed = range > 0 ? 1 - Math.log(span / MIN_SPAN) / range : 1;
        zoomKnob.x = zoomBarX + Math.max(0, Math.min(1, zoomed)) * 122;
    }

    function drawGrid():Void
    {
        var firstStep = Math.max(0, Conductor.getStepFromTime(viewStart));
        var lastStep = Conductor.getStepFromTime(viewStart + span);
        var beatWidth = (msAtStep(firstStep + 4) - msAtStep(firstStep)) * trackW / span;
        var boundaries = Conductor.sectionStepBoundaries;
        var measures:Array<Float> = [];
        var parityBase = Std.int(firstStep / 16);
        if (boundaries.length > 0)
        {
            var first = Std.int(Math.max(0, Conductor.getSectionFromStep(Std.int(firstStep))));
            parityBase = first;
            var section = first;
            while (section < boundaries.length && boundaries[section] <= lastStep)
            {
                measures.push(boundaries[section]);
                section++;
            }
            var tail:Float = boundaries[boundaries.length - 1] + 16;
            if (section >= boundaries.length)
                while (tail <= lastStep) { if (tail >= firstStep - 16) measures.push(tail); tail += 16; }
        }
        else
        {
            var step = Math.floor(firstStep / 16) * 16;
            while (step <= lastStep) { measures.push(step); step += 16; }
        }
        var every = Std.int(Math.max(1, Math.ceil(measures.length * 6 / trackW)));
        for (i in 0...measures.length)
        {
            if ((parityBase + i) % 2 == 0 && i + 1 < measures.length)
            {
                var left = pixels(msAtStep(measures[i]));
                fill(left, RULER_HEIGHT, pixels(msAtStep(measures[i + 1])) - left, TRACK_HEIGHT - RULER_HEIGHT, SECTION_BAND);
            }
        }
        if (beatWidth >= 8)
        {
            var beat = Math.ceil(firstStep / 4) * 4;
            while (beat <= lastStep)
            {
                var x = pixels(msAtStep(beat));
                fill(x, RULER_HEIGHT, 1, TRACK_HEIGHT - RULER_HEIGHT, GRID_BEAT);
                fill(x, RULER_HEIGHT - 6, 1, 6, TICK_MINOR);
                beat += 4;
            }
        }
        for (i in 0...measures.length)
        {
            if (i % every != 0) continue;
            var x = pixels(msAtStep(measures[i]));
            fill(x, RULER_HEIGHT, 1, TRACK_HEIGHT - RULER_HEIGHT, GRID_MEASURE);
            fill(x, RULER_HEIGHT - 12, 1, 12, TICK_MAJOR);
        }
    }

    function drawClip(block:VisualModchartBlock, x:Float, y:Float, width:Float, color:Int, chosen:Bool):Void
    {
        var height = LANE_HEIGHT - 6;
        var shade = darker(color);
        if (chosen)
        {
            fill(x - 2, y - 2, width + 4, height + 4, OUTLINE);
            fill(x, y, width, height, INSET);
        }
        fill(x + 1, y, width - 2, 1, color);
        fill(x, y + 1, width, height - 2, color);
        fill(x + 1, y + height - 1, width - 2, 1, color);
        fill(x, y + 1, 3, height - 2, shade);
        if (EASED.contains(block.kind) && width > 12)
        {
            var from = Std.int(Math.max(0, -x));
            var to = Std.int(Math.min(width, trackW - x));
            for (step in from...to)
            {
                var t = step / width;
                var eased = switch (block.easing)
                {
                    case "quadIn": t * t;
                    case "quadOut": t * (2 - t);
                    case "quadInOut": t < 0.5 ? 2 * t * t : 1 - 2 * (1 - t) * (1 - t);
                    default: t;
                };
                fill(x + step, y + height - 3 - Math.round(eased * (height - 6)), 1, 1, shade);
            }
        }
        if (width > 14)
        {
            fill(x + width - 6, y + 6, 1, height - 12, shade);
            fill(x + width - 3, y + 6, 1, height - 12, shade);
        }
    }

    function drawInstant(block:VisualModchartBlock, x:Float, y:Float, chosen:Bool):Void
    {
        var color = COLORS[laneOf(block.kind)];
        var top = y + Std.int((LANE_HEIGHT - 17) / 2);
        if (chosen)
            for (row in 0...15)
            {
                var half = 7 - Math.abs(7 - row);
                fill(x + 5 - half, top - 2 + row, half * 2 + 1, 1, OUTLINE);
            }
        for (row in 0...11)
        {
            var half = 5 - Math.abs(5 - row);
            fill(x + 5 - half, top + row, half * 2 + 1, 1, color);
        }
    }

    static function darker(color:Int):Int
    {
        var r = Std.int(((color >> 16) & 255) * 0.6);
        var g = Std.int(((color >> 8) & 255) * 0.6);
        var b = Std.int((color & 255) * 0.6);
        return 0xFF000000 | (r << 16) | (g << 8) | b;
    }

    function clipCaption(block:VisualModchartBlock):String
    {
        var value = switch (block.kind)
        {
            case "zoom" | "scale" | "scroll": " ×" + fmt(block.value);
            case "roll": " " + fmt(block.value) + "°";
            case "alpha" | "tint": " " + fmt(block.value);
            default: "";
        };
        return blockTitle(block) + value + "  ·  " + durationText(block);
    }

    function drawMinimap():Void
    {
        var pixelsMap = minimap.pixels;
        rect.setTo(0, 0, minimapWidth, minimap.height);
        pixelsMap.fillRect(rect, INSET);
        var length = minimapLength();
        for (block in doc.blocks)
        {
            var lane = laneOf(block.kind);
            var left = Std.int(block.startMs / length * minimapWidth);
            var width = Std.int(Math.max(1, block.durationMs / length * minimapWidth));
            rect.setTo(left, 1 + lane * 2 + (lane > 2 ? 1 : 0), Math.min(width, minimapWidth - left), 2);
            if (rect.width > 0) pixelsMap.fillRect(rect, COLORS[lane]);
        }
        var viewLeft = Std.int(viewStart / length * minimapWidth);
        var viewWidth = Std.int(Math.max(3, Math.min(minimapWidth - viewLeft, span / length * minimapWidth)));
        for (edge in [[viewLeft, 0, viewWidth, 1], [viewLeft, Std.int(minimap.height) - 1, viewWidth, 1],
            [viewLeft, 0, 1, Std.int(minimap.height)], [viewLeft + viewWidth - 1, 0, 1, Std.int(minimap.height)]])
        {
            rect.setTo(edge[0], edge[1], edge[2], edge[3]);
            pixelsMap.fillRect(rect, ChartEditorTheme.COL_ACCENT);
        }
        minimap.dirty = true;
    }

    function blockTitle(block:VisualModchartBlock):String
    {
        if (block.kind == "shader")
            for (preset in shaders) if (preset.resource == block.shader) return preset.title;
        if (block.kind == "particle" && block.alias != null && block.alias != "")
        {
            var index = ["chispas", "confeti", "ceniza", "polvo", "lluvia", "rafaga", "burbujas"].indexOf(block.alias);
            if (index >= 0) return PARTICLE_PRESETS[index].title;
        }
        return EFFECT_LABELS[block.kind];
    }

    function drawRuler():Void
    {
        var used = 0;
        if (ruler == 0)
        {
            var gap = span / LABELS;
            var interval = gap < 500 ? 500 : (gap < 1000 ? 1000 : (gap < 2000 ? 2000 : (gap < 5000 ? 5000 : 10000)));
            var ms = Math.ceil(viewStart / interval) * interval;
            while (ms <= viewStart + span && used < LABELS)
            {
                var minutes = Std.int(ms / 60000);
                var seconds = ms % 60000 / 1000;
                used = rulerLabel(used, ms, minutes + ":" + (seconds < 10 ? "0" : "") + seconds);
                ms += interval;
            }
        }
        else if (ruler == 2 && Conductor.sectionStepBoundaries.length > 0)
        {
            var boundaries = Conductor.sectionStepBoundaries;
            var first = Conductor.getSectionFromStep(Std.int(Conductor.getStepFromTime(viewStart)));
            var last = Conductor.getSectionFromStep(Std.int(Conductor.getStepFromTime(viewStart + span)));
            var interval = Std.int(Math.max(1, Math.ceil((last - first + 1) / LABELS)));
            var section = first;
            while (section <= last && used < LABELS)
            {
                used = rulerLabel(used, msAtStep(boundaries[section]), Std.string(section + 1));
                section += interval;
            }
        }
        else
        {
            var unit = ruler == 1 ? 4 : 16;
            var first = Conductor.getStepFromTime(viewStart);
            var last = Conductor.getStepFromTime(viewStart + span);
            var interval = unit * Std.int(Math.max(1, Math.ceil((last - first) / unit / LABELS)));
            var step = Math.ceil(first / interval) * interval;
            while (step <= last && used < LABELS)
            {
                used = rulerLabel(used, msAtStep(step), Std.string(Std.int(step / unit) + 1));
                step += interval;
            }
        }
        for (i in used...LABELS) labels[i].visible = false;
    }

    function rulerLabel(index:Int, ms:Float, name:String):Int
    {
        var x = pixels(ms);
        fill(x, RULER_HEIGHT - 12, 1, 12, TICK_MAJOR);
        if (x < 0 || x + 30 > trackW) return index;
        var text = labels[index];
        text.x = trackX + x + 3;
        text.text = name;
        text.visible = true;
        return index + 1;
    }
}
