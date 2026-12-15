package chimera.states.editors;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSprite;
import flixel.FlxCamera;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import flixel.sound.FlxSound;
import flixel.math.FlxMath;
import flixel.graphics.FlxGraphic;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import openfl.display.BitmapData;
import openfl.display.Shape;
import openfl.geom.Rectangle;
import haxe.Json;
import sys.FileSystem;
import sys.io.File;
import chimera.backend.Paths;
import chimera.backend.Conductor;
import chimera.backend.Song;
import chimera.backend.Song.SwagSong;
import chimera.backend.Song.SwagSection;
import chimera.backend.MultikeyLayoutData;
import chimera.ui.PsychUIBox;
import chimera.ui.PsychUIInputText;
import chimera.ui.PsychUICheckBox;
import chimera.ui.PsychUINumericStepper;
import chimera.ui.PsychUIButton;
import chimera.ui.HealthIcon;
import chimera.states.editors.EditorsMenuState;
import chimera.ui.CustomFadeTransition;
using StringTools;

/**
 * Editor de charts propio (no es un port del de Psych). Eventos en formato [strumTime, [[nombre,v1,v2], ...]].
 * "Scroll Speed" del editor es solo visual; "Speed" del chart es song.speed y sí se guarda.
 */
class ChartingState extends FlxState
{
    static inline var GRID_COL_W_BASE:Int = 40;
    var GRID_COL_W:Int = GRID_COL_W_BASE;
    static inline var STEPS_PER_SECTION:Int = 16;
    static inline var EVENT_COL_W:Int = 40;

    var camHUD:FlxCamera;
    var camOverlay:FlxCamera;

    var songName:String = "newsong";
    var bpm:Float = 100;
    var speed:Float = 1;
    var songOffset:Float = 0;
    var mania:Int = 4;
    var needsVoices:Bool = true;
    var player1:String = "bf";
    var player2:String = "dad";
    var gfVersion:String = "gf";
    var stage:String = "stage";
    var arrowSkin:String = "";
    var splashSkin:String = "";

    var sections:Array<SwagSection> = [];
    var curSection:Int = 0;
    var snapDivision:Int = 4;

    var editorRowH:Float = 160; // px por beat; lo fija el zoom (pxPerStep() * 4)

    var selectedNoteType:String = ""; // Se asigna a la próxima nota que se coloque
    var selectedNoteIndex:Int = -1;   // Índice dentro de sec.sectionNotes
    var draggingNoteIndex:Int = -1;
    var dragStartY:Float = 0;
    var dragMoved:Bool = false;

    var hitSounds:ChartHitsounds = new ChartHitsounds();
    var instMusic:FlxSound;
    var vocalTracks:Array<FlxSound> = [];
    var vocalSyncT:Float = 0;
    var vocalsMuted:Bool = false;
    var vocalsVolume:Float = 1;
    var isPlaying:Bool = false;

    var focusPanel:String = "notes";

    var gridBg:FlxSprite;
    var gridLines:FlxTypedGroup<FlxSprite>;
    var noteSprites:FlxTypedGroup<FlxSprite>;
    var playhead:FlxSprite;

    var eventBg:FlxSprite;
    var eventMarks:FlxTypedGroup<FlxSprite>;

    var txtMetaHint:FlxText;
    var panelNoteBg:FlxSprite;
    var txtNoteTitle:FlxText;
    var txtNoteInfo:FlxText;
    var panelEventsBg:FlxSprite;
    var txtEventsTitle:FlxText;
    var txtEventsList:FlxText;
    var txtHint:FlxText;
    var txtStatus:FlxText;
    var statusTimer:Float = 0;

    var gridX:Float = 500;
    var gridY:Float = 96;
    var gridH:Float;

    var editingField:Null<String> = null;
    var fieldBuffer:String = "";

    // Lista plana ordenada por tiempo; cada grupo reúne los eventos de un mismo strumTime.
    var events:Array<{time:Float, events:Array<{name:String, v1:String, v2:String}>}> = [];
    var curEventGroupIdx:Int = -1;
    var curEventSubIdx:Int = 0;
    var chartModDir:String;
    var exiting:Bool = false;
    var clipboardMania:Int = 4;
    var chartOwners:Map<String, String> = new Map();

    var pendingWheelDelta:Int = 0;

    static inline var UNDO_LIMIT:Int = 200;
    static inline var HISTORY_MAX_CHARS:Int = 16 * 1024 * 1024;
    var undoStack:Array<String> = [];
    var redoStack:Array<String> = [];
    var dragUndoPushed:Bool = false;
    var clipboardNotes:Array<Array<Dynamic>> = null; // Tiempos relativos al inicio de la sección
    var clipboardEvents:Array<{offsetMs:Float, events:Array<{name:String, v1:String, v2:String}>}> = null;
    static inline var AUTOSAVE_CHANGE_LIMIT:Int = 15;
    var autosaveChangeCount:Int = 0;
    var autosavePending:Bool = false;
    var isDirty:Bool = false;
    var recoveryId:String = ChartRecoveryStore.newId();
    var recoveryPending:Bool = false;
    var recoveryElapsed:Float = 0;
    static var recoveryOffered:Bool = false;
    var songNameEditOriginal:Null<String> = null;
    var syncingMetaBox:Bool = false;
    var pendingSaveFlowOpen:Bool = false;
    var pendingAfterSave:Void->Void = null;
    var loadedDocument:String;
    var chartSavePath:String = null;
    var selectedDifficulty:String = "normal";

    // ── Vista ──
    static inline var ROW_PX:Int = 40;          // Alto de fila del tablero; a zoom 1 una fila = 1 step
    static final ZOOM_LEVELS:Array<Float> = [0.25, 0.5, 1, 2, 3, 4, 6, 8]; // Mismos pasos que Psych (3 y 6 dan filas de tresillo)
    static final SNAP_QUANTS:Array<Int> = [4, 8, 12, 16, 20, 24, 32, 48, 64, 96, 192];
    static inline var TOP_BAR_H:Int = 40;
    static inline var HEADER_H:Int = 56;
    static inline var BOTTOM_BAR_H:Int = 46;
    static inline var SIDE_PANEL_W:Int = 320;
    static inline var SIDE_MARGIN:Int = 10;
    static inline var RIGHT_GUTTER:Int = 92;    // A la derecha del tablero: número de sección y minimapa
    static inline var MINIMAP_W:Int = 14;
    static inline var SUSTAIN_W:Int = 8;
    static inline var ICON_PX:Int = 34;
    static inline var CHIP_W:Int = 104;
    static inline var LINE_POS:Float = 0.25;    // Posición de la línea de strums dentro del tablero (0 = arriba)
    static inline var FX_TIME:Float = 0.18;

    var zoomIndex:Int = 2;
    var viewStep:Float = 0;        // Step que está sobre la línea de strums (animado)
    var viewStepTarget:Float = 0;
    var lineY:Float = 0;
    var lineSection:Int = 0;       // Sección bajo la línea
    var lastSeenSection:Int = 0;   // Para detectar cambios de curSection hechos fuera de la vista
    var secTimes:Array<Float> = [0, 2400];
    var stepLengths:Array<Float> = [150];
    var secStarts:Array<Float> = [0, 16];
    var layoutDirty:Bool = true;
    var layoutErrorTraced:Bool = false;
    var uiTime:Float = 0;

    var playClockMs:Float = 0;
    var lastHitScanMs:Float = 0;
    var lastBeat:Int = -1;
    var beatPulse:Float = 0;

    var eventX:Float = 0;          // Izquierda de la columna de eventos (el tablero empieza ahí)
    var eventLabelW:Float = 120;
    var minimapX:Float = 0;
    var arrowPx:Float = 40;
    var uiFont:String = "_sans";
    var chartTitles:Array<FlxText> = [];

    var rowGraphic:FlxGraphic;
    var gridRows:FlxTypedGroup<FlxSprite>;
    var colLines:FlxTypedGroup<FlxSprite>;
    var sustainSprites:FlxTypedGroup<FlxSprite>;
    var noteTags:FlxTypedGroup<FlxText>;
    var eventTexts:FlxTypedGroup<FlxText>;
    var sectionLabels:FlxTypedGroup<FlxText>;
    var receptors:FlxTypedGroup<ChartEditorArrow>;
    var rowPool:Array<FlxSprite> = [];
    var linePool:Array<FlxSprite> = [];
    var sustainPool:Array<FlxSprite> = [];
    var arrowPool:Array<ChartEditorArrow> = [];
    var tagPool:Array<FlxText> = [];
    var eventMarkPool:Array<FlxSprite> = [];
    var eventTextPool:Array<FlxText> = [];
    var sectionLabelPool:Array<FlxText> = [];

    var ghostCell:FlxSprite;
    var ghostArrow:ChartEditorArrow;
    var selRing:FlxSprite;
    var selVisible:Bool = false;
    var selX:Float = 0;
    var selY:Float = 0;
    var lineGlow:FlxSprite;
    var minimap:FlxSprite;
    var minimapView:FlxSprite;
    var minimapLine:FlxSprite;
    var minimapDirty:Bool = true;

    var pickSec:Int = -1;
    var pickIdx:Int = -1;
    var pickedNoteIdx:Int = -1;    // Nota bajo el cursor resuelta por handleMouse para handleGridClick/RightClick
    // kind 0 = nota recién colocada (rebote), 1 = nota recién borrada (se desvanece)
    var fx:Array<{kind:Int, t:Float, raw:Int, age:Float}> = [];

    var txtTopLeft:FlxText;
    var txtTopCenter:FlxText;
    var chipBgs:Array<FlxSprite> = [];
    var chipTexts:Array<FlxText> = [];
    var chipLast:Array<String> = [];
    var statusBg:FlxSprite;
    var txtEventHeader:FlxText;
    var iconA:HealthIcon;
    var iconB:HealthIcon;
    var helpOpen:Bool = false;
    var helpBg:FlxSprite;
    var txtHelp:FlxText;

    override public function create():Void
    {
        super.create();
        chimera.backend.AudioManager.stopMusic();
        chartModDir = chimera.backend.Mods.currentModDirectory;
        FlxG.autoPause = false;
        FlxG.mouse.visible = true;
        songOffset = 0;

        // FlxG.mouse.wheel devuelve siempre 0 en cpp con ciertas versiones de Lime:
        // se escucha el evento de rueda del stage.
        try
        {
            FlxG.stage.addEventListener(openfl.events.MouseEvent.MOUSE_WHEEL, onNativeMouseWheel);
        }
        catch (e:Dynamic) { trace('[ChartingState] No se pudo registrar listener de rueda: $e'); }
        gridY = TOP_BAR_H + HEADER_H;
        gridH = FlxG.height - gridY - BOTTOM_BAR_H;
        editorRowH = pxPerStep() * 4;

        camHUD = new FlxCamera();
        camHUD.bgColor.alpha = 0;
        FlxG.cameras.add(camHUD, false);
        camOverlay = new FlxCamera();
        camOverlay.bgColor.alpha = 0;
        FlxG.cameras.add(camOverlay, false);

        add(ChartEditorTheme.buildBackground());

        ensureAtLeastOneSection();
        rebuildSectionCache();

        buildGridSprites();
        buildUI();

        rebuildGrid();
        refreshAll();

        ChartEditorTheme.styleState(this);
        for (member in members) styleChartText(member);
        if(activeTake!=null) commitTake();
        if (draft != null) resumeDraft();
        else if(!recoveryOffered) {
            recoveryOffered=true;
            try {
                if(ChartRecoveryStore.list().length>0) {
                    var panel=new EditorQuickPanel("Copias de Charting disponibles");
                    panel.setSaveStyle("Borradores y guardados conservados fuera de bin.");
                    panel.addButton("Revisar copias",ChartEditorTheme.COL_OK,function() {closeSubState();openRecoveryPanel();});
                    panel.addButton("Continuar",ChartEditorTheme.COL_TEXT_DIM,function() closeSubState());openChartPanel(panel);
                }
            } catch(e:Dynamic) {showStatus('Recuperación no disponible: $e',true);}
        }
        camHUD.alpha = 0;
        FlxTween.tween(camHUD, {alpha: 1}, 0.25, {ease: FlxEase.quadOut});
    }

    function ensureAtLeastOneSection():Void
    {
        if (sections.length == 0)
            sections.push(makeSection(true));
    }

    function makeSection(mustHit:Bool):SwagSection
    {
        return {
            sectionNotes: [],
            lengthInSteps: STEPS_PER_SECTION,
            mustHitSection: mustHit,
            sectionBeats: 4,
            sectionEvents: []
        };
    }

    // ───────────────────────── Vista: tablero, flechas y distribución ─────────────────────────
    // Tablero estilo Psych 1.0.4: filas de alto fijo, la línea de strums queda quieta y el tablero se desplaza.
    // El tiempo de una nota es el borde superior de su celda. El zoom cambia cuánto tiempo cubre cada fila.

    inline function pxPerStep():Float return ROW_PX * ZOOM_LEVELS[zoomIndex];
    inline function rowSteps():Float return 1 / ZOOM_LEVELS[zoomIndex];

    // Unidad de colocación en steps: el snap (flechas izquierda/derecha) o la fila del tablero, lo que sea más fino.
    // Así cada celda que aparece al acercar el zoom se puede usar aunque el snap sea más grueso.
    inline function snapUnitSteps():Float return Math.min(4.0 / snapDivision, rowSteps());

    function cycleSnap(direction:Int):Void
    {
        var current = snapDivision * 4;
        var index = SNAP_QUANTS.indexOf(current);
        if (index < 0)
        {
            index = 0;
            for (i in 0...SNAP_QUANTS.length)
                if (SNAP_QUANTS[i] >= current) { index = i; break; }
        }
        index = Std.int(FlxMath.bound(index + direction, 0, SNAP_QUANTS.length - 1));
        snapDivision = Std.int(SNAP_QUANTS[index] / 4);
    }

    function stepToY(strumTime:Float):Float
    {
        return lineY + (stepAt(strumTime) - viewStep) * pxPerStep();
    }

    function yToStep(y:Float):Float
    {
        return (y - lineY) / pxPerStep() + viewStep;
    }

    // Inicio de cada sección en steps (índice n = fin de la canción). Se reconstruye al cambiar el tempo o las secciones.
    function rebuildSectionCache():Void
    {
        var n = sections.length;
        if (secStarts.length != n + 1) secStarts.resize(n + 1);
        secTimes.resize(n + 1);
        stepLengths.resize(n);
        var time:Float = 0;
        var tempo = bpm > 0 ? bpm : 100.0;
        var total:Float = 0;
        for (i in 0...n)
        {
            secStarts[i] = total;
            var sec = sections[i];
            if (sec != null && sec.changeBPM == true && sec.bpm > 0) tempo = sec.bpm;
            secTimes[i] = time;
            stepLengths[i] = 15000 / tempo;
            var length = sectionSteps(sec);
            time += length * stepLengths[i];
            total += length;
        }
        secStarts[n] = total;
        secTimes[n] = time;
    }

    function sectionSteps(sec:SwagSection):Float
    {
        var beats:Float = sec == null || Reflect.field(sec, "sectionBeats") == null ? 0 : Reflect.field(sec, "sectionBeats");
        if (beats > 0) return beats * 4;
        return sec != null && sec.lengthInSteps > 0 ? sec.lengthInSteps : STEPS_PER_SECTION;
    }

    function msAt(step:Float):Float
    {
        var s = sectionAtStep(step);
        return secTimes[s] + (step - secStarts[s]) * stepLengths[s];
    }

    function stepAt(ms:Float):Float
    {
        var lo = 0;
        var hi = stepLengths.length - 1;
        while (lo < hi)
        {
            var mid = (lo + hi + 1) >> 1;
            if (secTimes[mid] <= ms) lo = mid; else hi = mid - 1;
        }
        return secStarts[lo] + (ms - secTimes[lo]) / stepLengths[lo];
    }

    inline function totalSteps():Float return secStarts[secStarts.length - 1];

    function sectionAtStep(step:Float):Int
    {
        var n = secStarts.length - 1;
        if (n <= 1 || step <= 0) return 0;
        var lo = 0;
        var hi = n - 1;
        while (lo < hi)
        {
            var mid = (lo + hi + 1) >> 1;
            if (secStarts[mid] <= step) lo = mid;
            else hi = mid - 1;
        }
        return lo;
    }

    inline function noteCol(rawData:Int):Int
    {
        return (rawData >= 0 && rawData < totalCols()) ? rawData : (rawData % mania);
    }

    function makePixel():FlxSprite
    {
        var s = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
        s.cameras = [camHUD];
        s.active = false;
        return s;
    }

    inline function sizePixel(s:FlxSprite, w:Float, h:Float):Void
    {
        s.setGraphicSize(Math.max(1, w), Math.max(1, h));
        s.updateHitbox();
    }

    function shapeGraphic(key:String, size:Int, radius:Float, filled:Bool):FlxGraphic
    {
        var cached = FlxG.bitmap.get(key);
        if (cached != null && cached.bitmap != null) return cached;
        var shape = new Shape();
        if (filled)
        {
            shape.graphics.lineStyle(2, 0x000000, 0.45);
            shape.graphics.beginFill(0xFFFFFF, 1);
            shape.graphics.drawRoundRect(1, 1, size - 2, size - 2, radius, radius);
            shape.graphics.endFill();
        }
        else
        {
            shape.graphics.lineStyle(3, 0xFFFFFF, 1);
            shape.graphics.drawRoundRect(2, 2, size - 4, size - 4, radius, radius);
        }
        var bmp = new BitmapData(size, size, true, 0x00000000);
        bmp.draw(shape, null, null, null, null, true);
        return FlxGraphic.fromBitmapData(bmp, false, key);
    }

    function buildGridSprites():Void
    {
        // Los carriles ocupan todo el alto de la pantalla; la barra superior, la cabecera y la barra inferior los tapan.
        gridBg = makePixel();
        add(gridBg);

        eventBg = makePixel();
        add(eventBg);

        gridRows = new FlxTypedGroup<FlxSprite>();
        gridRows.cameras = [camHUD];
        add(gridRows);

        gridLines = new FlxTypedGroup<FlxSprite>();
        gridLines.cameras = [camHUD];
        add(gridLines);

        colLines = new FlxTypedGroup<FlxSprite>();
        colLines.cameras = [camHUD];
        add(colLines);

        waveGroup = new FlxTypedGroup<FlxSprite>();
        waveGroup.cameras = [camHUD];
        add(waveGroup);
        ghostCell = makePixel();
        ghostCell.visible = false;
        add(ghostCell);

        eventMarks = new FlxTypedGroup<FlxSprite>();
        eventMarks.cameras = [camHUD];
        add(eventMarks);

        eventTexts = new FlxTypedGroup<FlxText>();
        eventTexts.cameras = [camHUD];
        add(eventTexts);

        sustainSprites = new FlxTypedGroup<FlxSprite>();
        sustainSprites.cameras = [camHUD];
        add(sustainSprites);

        noteSprites = new FlxTypedGroup<FlxSprite>();
        noteSprites.cameras = [camHUD];
        add(noteSprites);

        noteTags = new FlxTypedGroup<FlxText>();
        noteTags.cameras = [camHUD];
        add(noteTags);

        selRing = new FlxSprite().loadGraphic(shapeGraphic("chimera_chart_selring", 48, 12, false));
        selRing.cameras = [camHUD];
        selRing.active = false;
        selRing.visible = false;
        add(selRing);

        ghostArrow = new ChartEditorArrow();
        ghostArrow.cameras = [camHUD];
        ghostArrow.visible = false;
        add(ghostArrow);

        receptors = new FlxTypedGroup<ChartEditorArrow>();
        receptors.cameras = [camHUD];
        add(receptors);

        lineGlow = makePixel();
        add(lineGlow);

        playhead = makePixel();
        add(playhead);

        sectionLabels = new FlxTypedGroup<FlxText>();
        sectionLabels.cameras = [camHUD];
        add(sectionLabels);

        minimap = new FlxSprite();
        minimap.cameras = [camHUD];
        minimap.active = false;
        add(minimap);

        minimapView = makePixel();
        minimapView.alpha = 0.22;
        add(minimapView);

        minimapLine = makePixel();
        add(minimapLine);
    }

    function makeText(x:Float, y:Float, w:Float, size:Int, color:FlxColor, align:FlxTextAlign, outline:Bool = false):FlxText
    {
        var t = new FlxText(x, y, w, "", size);
        if (outline) t.setFormat(uiFont, size, color, align, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        else t.setFormat(uiFont, size, color, align);
        t.bold = true;
        t.cameras = [camHUD];
        t.active = false;
        return t;
    }

    function addCard(x:Float, y:Float, w:Float, h:Float, title:String):FlxText
    {
        var bg = new FlxSprite(x, y).makeGraphic(Std.int(w), Std.int(h), ChartEditorTheme.COL_PANEL);
        bg.cameras = [camHUD];
        bg.active = false;
        add(bg);
        var edge = new FlxSprite(x, y).makeGraphic(Std.int(w), 3, ChartEditorTheme.COL_PANEL_EDGE);
        edge.cameras = [camHUD];
        edge.active = false;
        add(edge);
        var t = makeText(x + 12, y + 9, w - 24, 16, ChartEditorTheme.COL_ACCENT, FlxTextAlign.LEFT, true);
        t.text = title;
        t.font = ChartEditorTheme.titleFont();
        t.size = 20;
        chartTitles.push(t);
        add(t);
        return t;
    }

    function styleChartText(member:flixel.FlxBasic):Void
    {
        if (Std.isOfType(member, PsychUIInputText))
        {
            var input:PsychUIInputText = cast member;
            input.textObj.font = uiFont;
            input.textObj.bold = true;
            input.text = input.text;
        }
        else if (Std.isOfType(member, FlxText))
        {
            var label:FlxText = cast member;
            if (!chartTitles.contains(label)) label.font = uiFont;
            label.bold = true;
        }
        else if (Std.isOfType(member, flixel.group.FlxSpriteGroup))
        {
            var group:flixel.group.FlxSpriteGroup = cast member;
            for (child in group.members) if (child != null) styleChartText(child);
            if (Std.isOfType(member, PsychUIButton))
            {
                var button:PsychUIButton = cast member;
                button.text.updateHitbox();
                button.text.y = button.bg.y + (button.bg.height - button.text.height) / 2;
            }
        }
    }

    function buildUI():Void
    {
        uiFont = Paths.font("vcr.ttf");
        if (uiFont == null) uiFont = "_sans";

        var panelY:Float = TOP_BAR_H + 12;
        var leftX:Float = SIDE_MARGIN;
        var rightX:Float = FlxG.width - SIDE_MARGIN - SIDE_PANEL_W;
        var panelBottom:Float = FlxG.height - BOTTOM_BAR_H - 8;
        var panelW:Float = SIDE_PANEL_W;

        var headerBg = new FlxSprite(0, TOP_BAR_H).makeGraphic(FlxG.width, HEADER_H, ChartEditorTheme.COL_BG);
        headerBg.cameras = [camHUD];
        headerBg.active = false;
        add(headerBg);

        var topBar = new FlxSprite(0, 0).makeGraphic(FlxG.width, TOP_BAR_H, ChartEditorTheme.COL_BG);
        topBar.cameras = [camHUD];
        topBar.active = false;
        add(topBar);
        var topLine = new FlxSprite(0, TOP_BAR_H - 2).makeGraphic(FlxG.width, 2, ChartEditorTheme.COL_PANEL_EDGE);
        topLine.cameras = [camHUD];
        topLine.active = false;
        add(topLine);

        txtTopLeft = makeText(14, 10, 330, 16, ChartEditorTheme.COL_TEXT, FlxTextAlign.LEFT, true);
        add(txtTopLeft);
        txtTopCenter = makeText(350, 13, 476, 13, ChartEditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
        add(txtTopCenter);

        // Indicadores de la derecha: estado, BPM, snap (color por cuantización) y zoom.
        chipBgs = [];
        chipTexts = [];
        chipLast = [];
        for (i in 0...4)
        {
            var cx = FlxG.width - 14 - (4 - i) * (CHIP_W + 6) + 6;
            var bg = makePixel();
            sizePixel(bg, CHIP_W, 24);
            bg.setPosition(cx, 7);
            bg.color = ChartEditorTheme.COL_PANEL;
            add(bg);
            var t = makeText(cx, 11, CHIP_W, 13, ChartEditorTheme.COL_TEXT, FlxTextAlign.CENTER);
            add(t);
            chipBgs.push(bg);
            chipTexts.push(t);
            chipLast.push("");
        }

        // Panel izquierdo: datos de la canción, sesión y controles.
        var metaBoxH = 236;
        buildMetaBox(leftX, panelY, panelW, metaBoxH);

        var infoY = panelY + metaBoxH + 8;
        var infoH = 126;
        addCard(leftX, infoY, panelW, infoH, "SESIÓN");
        txtMetaHint = makeText(leftX + 12, infoY + 34, panelW - 24, 13, ChartEditorTheme.COL_TEXT, FlxTextAlign.LEFT);
        add(txtMetaHint);

        var ctrlY = infoY + infoH + 8;
        addCard(leftX, ctrlY, panelW, panelBottom - ctrlY, "CONTROLES");
        var half = Std.int((panelW - 32) / 2);
        var openButton = new PsychUIButton(leftX + 12, ctrlY + 36, "Abrir", openLoadChartPanel, half, 26);
        var saveButton = new PsychUIButton(leftX + half + 20, ctrlY + 36, "Guardar", function() saveChart(), half, 26);
        var toolsButton = new PsychUIButton(leftX + 12, ctrlY + 70, "Herramientas y prueba   F2", chartTools, Std.int(panelW - 24), 28);
        toolbar = [openButton, saveButton, toolsButton];
        for (button in toolbar)
        {
            button.normalStyle = {bgColor:ChartEditorTheme.COL_PANEL, textColor:ChartEditorTheme.COL_TEXT, bgAlpha:1};
            button.hoverStyle = {bgColor:ChartEditorTheme.COL_SELECTED_BG, textColor:FlxColor.WHITE, bgAlpha:1};
            button.cameras = [camHUD];
            add(button);
        }
        var txtControls = makeText(leftX + 12, ctrlY + 110, panelW - 24, 12, ChartEditorTheme.COL_TEXT_DIM, FlxTextAlign.LEFT);
        txtControls.text = "Shift+clic: seleccionar\nCtrl+clic / Alt+flechas: mover   DEL: borrar\nQ/E: acortar / alargar sustain\nEspacio: escuchar   F1: ayuda";
        add(txtControls);

        // Panel derecho: nota seleccionada y eventos.
        var noteH = 150;
        txtNoteTitle = addCard(rightX, panelY, panelW, noteH, "NOTA");
        txtNoteInfo = makeText(rightX + 12, panelY + 34, panelW - 24, 13, ChartEditorTheme.COL_TEXT, FlxTextAlign.LEFT);
        add(txtNoteInfo);

        var eventsY = panelY + noteH + 8;
        txtEventsTitle = addCard(rightX, eventsY, panelW, panelBottom - eventsY, "");
        txtEventsList = makeText(rightX + 12, eventsY + 34, panelW - 24, 13, ChartEditorTheme.COL_TEXT, FlxTextAlign.LEFT);
        add(txtEventsList);

        // Barra inferior con los atajos más usados; el aviso de estado aparece encima del tablero.
        var hintBg = new FlxSprite(0, FlxG.height - BOTTOM_BAR_H).makeGraphic(FlxG.width, BOTTOM_BAR_H, ChartEditorTheme.COL_BG);
        hintBg.cameras = [camHUD];
        hintBg.active = false;
        add(hintBg);
        var hintLine = new FlxSprite(0, FlxG.height - BOTTOM_BAR_H).makeGraphic(FlxG.width, 2, ChartEditorTheme.COL_PANEL_EDGE);
        hintLine.cameras = [camHUD];
        hintLine.active = false;
        add(hintLine);

        txtHint = makeText(14, FlxG.height - BOTTOM_BAR_H + 8, FlxG.width - 28, 12, ChartEditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
        add(txtHint);

        statusBg = makePixel();
        statusBg.color = ChartEditorTheme.COL_BG;
        statusBg.visible = false;
        add(statusBg);

        txtStatus = makeText(20, FlxG.height - BOTTOM_BAR_H - 38, FlxG.width - 40, 16, ChartEditorTheme.COL_OK, FlxTextAlign.CENTER, true);
        add(txtStatus);
    }

    function rebuildGrid():Void
    {
        var cols = totalCols();

        // Mismo spacingMult que PlayState.spawnStrums, para que el editor coincida con gameplay.
        // Entero porque se usa en posiciones de pantalla; se reduce si las columnas no caben entre los paneles.
        GRID_COL_W = Std.int(GRID_COL_W_BASE * MultikeyLayoutData.get(mania).spacingMult);
        var regionLeft:Float = SIDE_MARGIN + SIDE_PANEL_W + 8;
        var regionW:Float = FlxG.width - regionLeft * 2;
        var maxColW = Std.int((regionW - EVENT_COL_W - RIGHT_GUTTER - 60) / cols);
        if (GRID_COL_W > maxColW) GRID_COL_W = maxColW;
        if (GRID_COL_W < 12) GRID_COL_W = 12;

        var gridW = cols * GRID_COL_W;
        var boardW = EVENT_COL_W + gridW;
        eventLabelW = FlxMath.bound(regionW - boardW - RIGHT_GUTTER, 60, 150);
        eventX = Math.round(regionLeft + (regionW - (eventLabelW + boardW + RIGHT_GUTTER)) / 2 + eventLabelW);
        gridX = eventX + EVENT_COL_W;
        minimapX = gridX + gridW + RIGHT_GUTTER - MINIMAP_W - 4;
        lineY = gridY + Math.round(gridH * LINE_POS);
        arrowPx = Math.min(GRID_COL_W, ROW_PX);

        sizePixel(gridBg, boardW, FlxG.height);
        gridBg.setPosition(eventX, 0);
        gridBg.color = ChartEditorTheme.COL_BG;
        gridBg.alpha = 0.94;

        sizePixel(eventBg, EVENT_COL_W, FlxG.height);
        eventBg.setPosition(eventX, 0);
        eventBg.color = 0xFF1B2333;

        // Una fila = 2 frames de (cols x 1) px escalados: celdas nítidas sin regenerar el gráfico al desplazar.
        var rowKey = 'chimera_chart_rows_${mania}';
        rowGraphic = FlxG.bitmap.get(rowKey);
        if (rowGraphic == null || rowGraphic.bitmap == null)
        {
            var bmp = new BitmapData(cols, 2, false, 0xFF000000);
            for (c in 0...cols)
            {
                var sideB = (c >= mania);
                var light:Int = sideB ? 0xFF2D3354 : 0xFF362E52;
                var dark:Int = sideB ? 0xFF21253D : 0xFF272039;
                var even = ((c % mania) % 2 == 0);
                bmp.setPixel32(c, 0, even ? light : dark);
                bmp.setPixel32(c, 1, even ? dark : light);
            }
            rowGraphic = FlxGraphic.fromBitmapData(bmp, false, rowKey);
        }
        for (row in rowPool)
        {
            row.loadGraphic(rowGraphic, true, cols, 1);
            row.antialiasing = false;
        }

        for (old in colLines.members.copy()) if (old != null) { colLines.remove(old, true); old.destroy(); }
        for (c in 0...(cols + 1))
        {
            var isHalf = (c == mania);
            var isEdge = (c == 0 || c == cols);
            var w = isHalf ? 3 : (isEdge ? 2 : 1);
            var vline = makePixel();
            sizePixel(vline, w, FlxG.height);
            vline.setPosition(gridX + c * GRID_COL_W - Std.int(w / 2), 0);
            vline.color = isHalf ? ChartEditorTheme.COL_ACCENT : (isEdge ? 0xFF0A0810 : 0xFF14101E);
            vline.alpha = isHalf ? 0.9 : (isEdge ? 1 : 0.7);
            colLines.add(vline);
        }
        var evEdge = makePixel();
        sizePixel(evEdge, 2, FlxG.height);
        evEdge.setPosition(eventX - 1, 0);
        evEdge.color = 0xFF0A0810;
        colLines.add(evEdge);

        for (old in receptors.members.copy()) if (old != null) { receptors.remove(old, true); old.destroy(); }
        var angles = MultikeyLayoutData.visualAnglesFor(mania);
        for (c in 0...cols)
        {
            var k = c % mania;
            var r = new ChartEditorArrow();
            r.cameras = [camHUD];
            r.setup(MultikeyLayoutData.getSingDirectionIndex(mania, k), true);
            r.visualAngle = (angles != null && k < angles.length) ? angles[k] : 0;
            receptors.add(r);
        }

        sizePixel(playhead, boardW, 4);
        playhead.setPosition(eventX, lineY - 2);
        sizePixel(lineGlow, boardW, 18);
        lineGlow.setPosition(eventX, lineY - 9);
        lineGlow.color = ChartEditorTheme.COL_ACCENT;

        if (txtEventHeader != null)
        {
            txtEventHeader.x = eventX;
            txtEventHeader.fieldWidth = EVENT_COL_W;
        }

        updateSideLabels();
        redrawNotes();
        redrawEvents();
    }

    function redrawNotes():Void
    {
        layoutDirty = true;
        minimapDirty = true;
    }

    function redrawEvents():Void
    {
        layoutDirty = true;
    }

    function getRow(i:Int):FlxSprite
    {
        if (i < rowPool.length) { rowPool[i].visible = true; return rowPool[i]; }
        var s = new FlxSprite().loadGraphic(rowGraphic, true, totalCols(), 1);
        s.cameras = [camHUD];
        s.active = false;
        s.antialiasing = false;
        rowPool.push(s);
        gridRows.add(s);
        return s;
    }

    function getPixel(pool:Array<FlxSprite>, group:FlxTypedGroup<FlxSprite>, i:Int):FlxSprite
    {
        if (i < pool.length) { pool[i].visible = true; return pool[i]; }
        var s = makePixel();
        pool.push(s);
        group.add(s);
        return s;
    }

    function getArrow(i:Int):ChartEditorArrow
    {
        if (i < arrowPool.length) { arrowPool[i].visible = true; return arrowPool[i]; }
        var a = new ChartEditorArrow();
        a.cameras = [camHUD];
        arrowPool.push(a);
        noteSprites.add(a);
        return a;
    }

    function getText(pool:Array<FlxText>, group:FlxTypedGroup<FlxText>, i:Int, size:Int, align:FlxTextAlign):FlxText
    {
        if (i < pool.length) { pool[i].visible = true; return pool[i]; }
        var t = makeText(0, 0, 40, size, FlxColor.WHITE, align, true);
        pool.push(t);
        group.add(t);
        return t;
    }

    function getEventMark(i:Int):FlxSprite
    {
        if (i < eventMarkPool.length) { eventMarkPool[i].visible = true; return eventMarkPool[i]; }
        var s = new FlxSprite().loadGraphic(shapeGraphic("chimera_chart_eventmark", 32, 10, true));
        s.cameras = [camHUD];
        s.active = false;
        eventMarkPool.push(s);
        eventMarks.add(s);
        return s;
    }

    inline function hideSprites(pool:Array<FlxSprite>, from:Int):Void
    {
        for (i in from...pool.length) pool[i].visible = false;
    }

    inline function hideTexts(pool:Array<FlxText>, from:Int):Void
    {
        for (i in from...pool.length) pool[i].visible = false;
    }

    inline function setLabel(t:FlxText, s:String):Void
    {
        if (t.text != s) t.text = s;
    }

    // Nombre corto del note type para la etiqueta sobre la flecha ("Hurt Note" -> "HURT").
    function typeTag(noteType:String, maxLen:Int):String
    {
        var word = noteType.trim();
        var sp = word.indexOf(" ");
        if (sp > 0) word = word.substr(0, sp);
        if (word.length > maxLen) word = word.substr(0, maxLen);
        return word.toUpperCase();
    }

    function fxScale(kind:Int, t:Float, raw:Int):Float
    {
        for (f in fx)
            if (f.kind == kind && f.raw == raw && Math.abs(f.t - t) < 0.5)
            {
                var p = 1 - f.age / FX_TIME;
                return 1 + 0.4 * p * p;
            }
        return 1;
    }

    function addFx(kind:Int, t:Float, raw:Int):Void
    {
        fx.push({kind: kind, t: t, raw: raw, age: 0});
        layoutDirty = true;
    }

    /** Posiciona filas, líneas, notas, sustains y eventos visibles. Se llama desde draw() cuando algo cambió. */
    function layoutAll():Void
    {
        layoutDirty = false;
        if (rowGraphic == null) return;

        var pps = pxPerStep();
        var stepMs = safeStepMs();
        var cols = totalCols();
        var gridW = cols * GRID_COL_W;
        drawWaveform(gridW);
        var boardW = EVENT_COL_W + gridW;
        var top = gridY;
        var bottom = gridY + gridH;
        var n = sections.length;
        var firstSec = sectionAtStep(yToStep(top));
        var lastSec = sectionAtStep(yToStep(bottom));
        var cur = Std.int(FlxMath.bound(curSection, 0, n - 1));

        var ri = 0;
        var li = 0;
        var lbl = 0;
        for (s in firstSec...(lastSec + 1))
        {
            var secTop = lineY + (secStarts[s] - viewStep) * pps;
            var secLen = secStarts[s + 1] - secStarts[s];
            var secPx = secLen * pps;
            var isCur = (s == cur);

            var rows = Math.ceil(secPx / ROW_PX - 0.0001);
            var r0 = Std.int(Math.max(0, Math.floor((top - secTop) / ROW_PX)));
            var r1 = Std.int(Math.min(rows, Math.ceil((bottom - secTop) / ROW_PX)));
            for (r in r0...r1)
            {
                var row = getRow(ri++);
                row.animation.frameIndex = r % 2;
                row.scale.set(GRID_COL_W, Math.min(ROW_PX, secPx - r * ROW_PX));
                row.updateHitbox();
                row.setPosition(gridX, secTop + r * ROW_PX);
                row.color = isCur ? 0xFFFFFFFF : 0xFF8A889C;
            }

            // Línea de inicio de sección (gruesa) y de cada beat.
            var beats = Math.ceil(secLen / 4);
            for (b in 0...beats)
            {
                var ly = secTop + b * 4 * pps;
                if (ly < top - 4 || ly > bottom + 4) continue;
                var first = (b == 0);
                var line = getPixel(linePool, gridLines, li++);
                sizePixel(line, boardW, first ? 3 : 2);
                line.setPosition(eventX, ly - 1);
                line.color = first ? ChartEditorTheme.COL_PANEL_EDGE : 0xFF6A5A96;
                line.alpha = first ? 1 : (isCur ? 0.85 : 0.5);
            }

            // Número de sección: se queda pegado arriba mientras su sección sigue en pantalla.
            var ly0 = Math.max(secTop, top) + 4;
            if (ly0 < secTop + secPx - 18 && ly0 < bottom - 18)
            {
                var t = getText(sectionLabelPool, sectionLabels, lbl++, 15, FlxTextAlign.LEFT);
                if (t.fieldWidth != 60) t.fieldWidth = 60;
                setLabel(t, Std.string(s + 1));
                t.setPosition(gridX + gridW + 8, ly0);
                t.color = isCur ? ChartEditorTheme.COL_ACCENT : ChartEditorTheme.COL_TEXT_DIM;
            }
        }

        // Fin de la canción.
        var endY = lineY + (totalSteps() - viewStep) * pps;
        if (endY >= top - 4 && endY <= bottom + 4)
        {
            var endLine = getPixel(linePool, gridLines, li++);
            sizePixel(endLine, boardW, 3);
            endLine.setPosition(eventX, endY - 1);
            endLine.color = ChartEditorTheme.COL_WARN;
            endLine.alpha = 1;
        }
        hideSprites(rowPool, ri);
        hideSprites(linePool, li);
        hideTexts(sectionLabelPool, lbl);

        // Notas. Se revisan dos secciones antes de la primera visible por los sustains largos.
        var ai = 0;
        var si = 0;
        var ti = 0;
        var angles = MultikeyLayoutData.visualAnglesFor(mania);
        var tagLen = (GRID_COL_W >= 34) ? 4 : 3;
        selVisible = false;
        var nFirst = Std.int(Math.max(0, firstSec - 2));
        for (s in nFirst...(lastSec + 1))
        {
            var sec = sections[s];
            if (sec == null || sec.sectionNotes == null) continue;
            var isCur = (s == cur);
            var baseAlpha:Float = isCur ? 1 : 0.5;
            for (i in 0...sec.sectionNotes.length)
            {
                var nd:Array<Dynamic> = cast sec.sectionNotes[i];
                if (nd == null || nd.length < 2) continue;
                var t:Float = nd[0];
                var raw:Int = Std.int(nd[1]);
                var col = noteCol(raw);
                if (col < 0 || col >= cols) continue;
                var sus:Float = (nd.length > 2 && nd[2] != null) ? nd[2] : 0;
                var y = lineY + (stepAt(t) - viewStep) * pps;
                // Como Psych: el sustain llega hasta el final de la celda donde termina.
                var susPx:Float = (sus > 0) ? Math.max(ROW_PX / 4, (stepAt(t + sus) - stepAt(t)) * pps + ROW_PX / 2) : 0;
                if (y + ROW_PX + susPx < top || y > bottom) continue;

                var k = col % mania;
                var dir = MultikeyLayoutData.getSingDirectionIndex(mania, k);
                var cx = gridX + col * GRID_COL_W + GRID_COL_W / 2;
                var cy = y + ROW_PX / 2;

                if (sus > 0)
                {
                    var bar = getPixel(sustainPool, sustainSprites, si++);
                    sizePixel(bar, SUSTAIN_W, susPx);
                    bar.setPosition(cx - SUSTAIN_W / 2, cy);
                    bar.color = ChartEditorArrow.TINTS[dir];
                    bar.alpha = baseAlpha * 0.9;
                }

                var a = getArrow(ai++);
                a.setup(dir, false);
                a.visualAngle = (angles != null && k < angles.length) ? angles[k] : 0;
                a.fit(arrowPx * fxScale(0, t, raw));
                a.setCenter(cx, cy);
                a.alpha = baseAlpha;
                if (pickedNotes.contains(nd)) a.alpha = 0.55 + 0.4 * Math.abs(Math.sin(uiTime * 5));

                if (isCur && i == selectedNoteIndex)
                {
                    selVisible = true;
                    selX = cx;
                    selY = cy;
                }

                var noteType:String = (nd.length > 3 && nd[3] != null) ? Std.string(nd[3]) : "";
                if (noteType.length > 0)
                {
                    var tag = getText(tagPool, noteTags, ti++, 10, FlxTextAlign.CENTER);
                    if (tag.fieldWidth != GRID_COL_W + 8) tag.fieldWidth = GRID_COL_W + 8;
                    setLabel(tag, typeTag(noteType, tagLen));
                    tag.setPosition(cx - (GRID_COL_W + 8) / 2, cy - 7);
                    tag.color = FlxColor.YELLOW;
                    tag.alpha = baseAlpha;
                }
            }
        }

        // Notas recién borradas: se desvanecen agrandándose.
        for (f in fx)
        {
            if (f.kind != 1) continue;
            var col = noteCol(f.raw);
            if (col < 0 || col >= cols) continue;
            var k = col % mania;
            var p = f.age / FX_TIME;
            var a = getArrow(ai++);
            a.setup(MultikeyLayoutData.getSingDirectionIndex(mania, k), false);
            a.visualAngle = (angles != null && k < angles.length) ? angles[k] : 0;
            a.fit(arrowPx * (1 + 0.5 * p));
            a.setCenter(gridX + col * GRID_COL_W + GRID_COL_W / 2, lineY + (stepAt(f.t) - viewStep) * pps + ROW_PX / 2);
            a.alpha = 0.8 * (1 - p);
        }
        for (i in ai...arrowPool.length) arrowPool[i].visible = false;
        hideSprites(sustainPool, si);
        hideTexts(tagPool, ti);

        // Eventos: marca en su columna y texto a la izquierda del tablero.
        var ei = 0;
        for (gi in 0...events.length)
        {
            var group = events[gi];
            var y = lineY + (stepAt(group.time) - viewStep) * pps;
            if (y + ROW_PX < top || y > bottom) continue;
            var isSel = (gi == curEventGroupIdx);

            var mark = getEventMark(ei);
            mark.setGraphicSize(EVENT_COL_W - 10, ROW_PX - 10);
            mark.updateHitbox();
            mark.setPosition(eventX + 5, y + 5);
            mark.color = isSel ? FlxColor.YELLOW : FlxColor.fromRGB(255, 140, 60);

            var label:String;
            if (group.events.length == 1)
            {
                var ev = group.events[0];
                var vals = (ev.v1 != null && ev.v1.length > 0) ? ev.v1 : "";
                if (ev.v2 != null && ev.v2.length > 0) vals += (vals.length > 0 ? ", " : "") + ev.v2;
                label = (vals.length > 0) ? ev.name + "\n" + vals : ev.name;
            }
            else label = group.events[0].name + "\n+" + (group.events.length - 1) + " más";

            var txt = getText(eventTextPool, eventTexts, ei, 11, FlxTextAlign.RIGHT);
            if (txt.fieldWidth != eventLabelW) txt.fieldWidth = eventLabelW;
            setLabel(txt, label);
            txt.setPosition(eventX - eventLabelW - 6, y + 6);
            txt.color = isSel ? FlxColor.YELLOW : ChartEditorTheme.COL_TEXT;
            ei++;
        }
        hideSprites(eventMarkPool, ei);
        hideTexts(eventTextPool, ei);
    }

    /** Elementos que cambian cada frame: receptores, línea, cursor fantasma, selección, barra superior y minimapa. */
    function layoutOverlay():Void
    {
        var pps = pxPerStep();
        var cols = totalCols();
        var gridW = cols * GRID_COL_W;

        for (c in 0...receptors.members.length)
        {
            var r = receptors.members[c];
            if (r == null) continue;
            var f = r.flashT / ChartEditorArrow.FLASH_TIME;
            r.fit(arrowPx * (1 + 0.12 * f));
            r.setCenter(gridX + c * GRID_COL_W + GRID_COL_W / 2, lineY + ROW_PX / 2);
            r.alpha = 0.55 + 0.45 * f;
        }

        playhead.color = isPlaying ? ChartEditorTheme.COL_ACCENT : FlxColor.WHITE;
        lineGlow.alpha = 0.10 + 0.30 * beatPulse;

        selRing.visible = selVisible;
        if (selVisible)
        {
            selRing.setGraphicSize(arrowPx + 10, arrowPx + 10);
            selRing.updateHitbox();
            selRing.setPosition(selX - selRing.width / 2, selY - selRing.height / 2);
            selRing.alpha = 0.6 + 0.4 * Math.sin(uiTime * 7);
        }

        // Cursor fantasma: muestra dónde caería la nota con el snap actual.
        var mx:Float = FlxG.mouse.viewX;
        var my:Float = FlxG.mouse.viewY;
        var showCell = false;
        var showArrow = false;
        var canHover = editingField == null && subState == null && !helpOpen && draggingNoteIndex < 0
            && my >= gridY && my <= gridY + gridH && !(analysisOpen && mx >= FlxG.width - 520);
        if (canHover && mx >= eventX && mx < gridX + gridW)
        {
            var step = snappedStepFromY(my);
            if (step >= 0 && step < totalSteps())
            {
                var gy = lineY + (step - viewStep) * pps;
                var slotH = Math.max(4, Math.min(ROW_PX, snapUnitSteps() * pps));
                showCell = true;
                if (mx >= gridX)
                {
                    var col = Std.int((mx - gridX) / GRID_COL_W);
                    if (pickNoteAt(mx, my))
                    {
                        // Sobre una nota existente: se resalta su celda en vez de proponer una nueva.
                        var nd:Array<Dynamic> = cast sections[pickSec].sectionNotes[pickIdx];
                        gy = stepToY(nd[0]);
                        slotH = ROW_PX;
                    }
                    else
                    {
                        var k = col % mania;
                        var angles = MultikeyLayoutData.visualAnglesFor(mania);
                        showArrow = true;
                        ghostArrow.setup(MultikeyLayoutData.getSingDirectionIndex(mania, k), false);
                        ghostArrow.visualAngle = (angles != null && k < angles.length) ? angles[k] : 0;
                        ghostArrow.fit(arrowPx);
                        ghostArrow.setCenter(gridX + col * GRID_COL_W + GRID_COL_W / 2, gy + ROW_PX / 2);
                        ghostArrow.alpha = 0.4;
                    }
                    sizePixel(ghostCell, GRID_COL_W, slotH);
                    ghostCell.setPosition(gridX + col * GRID_COL_W, gy);
                }
                else
                {
                    sizePixel(ghostCell, EVENT_COL_W, slotH);
                    ghostCell.setPosition(eventX, gy);
                }
                ghostCell.alpha = 0.16;
            }
        }
        ghostCell.visible = showCell;
        ghostArrow.visible = showArrow;

        // Aviso de estado: aparece y se desvanece.
        var statusOn = statusTimer > 0 && txtStatus.text.length > 0;
        statusBg.visible = statusOn;
        if (statusOn)
        {
            var a = Math.min(1, statusTimer / 0.4) * Math.min(1, (4.0 - statusTimer) / 0.12 + 0.2);
            txtStatus.alpha = a;
            var tw = txtStatus.textField.textWidth + 32;
            sizePixel(statusBg, tw, 28);
            statusBg.setPosition(txtStatus.x + (txtStatus.fieldWidth - tw) / 2, txtStatus.y - 5);
            statusBg.alpha = 0.88 * a;
        }

        refreshTopBar();

        // Minimapa: densidad de notas por sección, tramo visible y posición de la línea.
        if (minimapDirty) rebuildMinimap();
        var total = totalSteps();
        var mmH = minimap.height;
        var mmY = gridY + 8;
        if (total > 0 && mmH > 0)
        {
            var v0 = FlxMath.bound(yToStep(gridY) / total, 0, 1);
            var v1 = FlxMath.bound(yToStep(gridY + gridH) / total, 0, 1);
            sizePixel(minimapView, MINIMAP_W + 6, Math.max(4, (v1 - v0) * mmH));
            minimapView.setPosition(minimapX - 3, mmY + v0 * mmH);
            sizePixel(minimapLine, MINIMAP_W + 6, 2);
            minimapLine.setPosition(minimapX - 3, mmY + FlxMath.bound(viewStep / total, 0, 1) * mmH - 1);
        }
    }

    function rebuildMinimap():Void
    {
        minimapDirty = false;
        var h = Std.int(Math.max(8, gridH - 16));
        if (minimap.graphic == null || minimap.frameHeight != h)
            minimap.makeGraphic(MINIMAP_W, h, 0xFF15111F, true);
        minimap.setPosition(minimapX, gridY + 8);

        var bmp = minimap.pixels;
        bmp.fillRect(bmp.rect, 0xFF15111F);
        var total = totalSteps();
        if (total <= 0) return;
        var rect = new Rectangle(0, 0, 1, 1);
        for (s in 0...sections.length)
        {
            var sec = sections[s];
            var count = (sec != null && sec.sectionNotes != null) ? sec.sectionNotes.length : 0;
            if (count == 0) continue;
            var len = secStarts[s + 1] - secStarts[s];
            var y0 = Std.int(secStarts[s] / total * h);
            var y1 = Std.int(Math.max(y0 + 1, secStarts[s + 1] / total * h));
            // Unas 12 notas en 16 steps llenan el ancho.
            var density = Math.min(1, count / Math.max(1, len * 0.75));
            rect.x = 0;
            rect.y = y0;
            rect.width = Math.max(2, MINIMAP_W * (0.25 + 0.75 * density));
            rect.height = y1 - y0;
            bmp.fillRect(rect, sec.mustHitSection ? 0xFF58B8FF : 0xFFFF7A7A);
        }
        minimap.dirty = true;
    }

    function fmtTime(ms:Float):String
    {
        if (ms < 0 || Math.isNaN(ms)) ms = 0;
        var totalSec = Std.int(ms / 1000);
        var m = Std.int(totalSec / 60);
        var s = totalSec % 60;
        var d = Std.int((ms % 1000) / 100);
        return m + ":" + (s < 10 ? "0" : "") + s + "." + d;
    }

    function setChip(i:Int, text:String, bgColor:FlxColor, textColor:FlxColor):Void
    {
        if (chipLast[i] == text) return;
        chipLast[i] = text;
        chipTexts[i].text = text;
        chipTexts[i].color = textColor;
        chipBgs[i].color = bgColor;
    }

    // Colores de cuantización de Psych/ArrowVortex según el valor musical del snap (4 = negras, 16 = semicorcheas...).
    function snapColor(noteValue:Int):FlxColor
    {
        return switch (noteValue)
        {
            case 4: 0xFFDF0000;
            case 8: 0xFF4040CF;
            case 12 | 24: 0xFFAF00AF;
            case 16: 0xFFC88A00;
            case 32: 0xFFD8501E;
            case 48: 0xFF00A8A8;
            case 64: 0xFF00A000;
            default: 0xFF707070;
        };
    }

    function refreshTopBar():Void
    {
        var name = songName == null || songName.length == 0 ? "(sin nombre)" : songName;
        setLabel(txtTopLeft, "CHART · " + (name.length > 22 ? name.substr(0, 21) + "…" : name));

        var stepMs = safeStepMs();
        var cur = Std.int(FlxMath.bound(curSection, 0, sections.length - 1));
        var inSec = viewStep - secStarts[Std.int(FlxMath.bound(lineSection, 0, sections.length - 1))];
        var time = fmtTime(msAt(viewStep));
        if (instMusic != null && instMusic.length > 0) time += " / " + fmtTime(instMusic.length);
        setLabel(txtTopCenter, time + "  ·  Sección " + (cur + 1) + "/" + sections.length
            + "  ·  Beat " + (Std.int(Math.max(0, inSec) / 4) + 1) + "  ·  Step " + (Std.int(Math.max(0, inSec)) + 1));

        var noteValue = Math.round(16 / snapUnitSteps());
        var zoom = ZOOM_LEVELS[zoomIndex];
        setChip(0, isPlaying ? "PLAY" : (instMusic != null ? "PAUSA" : "SIN AUDIO"), isPlaying ? 0xFF2E7D4F : ChartEditorTheme.COL_PANEL,
            isPlaying ? FlxColor.WHITE : ChartEditorTheme.COL_TEXT_DIM);
        setChip(1, "BPM " + (Math.round(15000 / stepLengths[cur] * 100) / 100), ChartEditorTheme.COL_PANEL, ChartEditorTheme.COL_TEXT);
        setChip(2, "SNAP 1/" + noteValue, snapColor(noteValue), FlxColor.WHITE);
        setChip(3, "ZOOM " + zoom + "x", ChartEditorTheme.COL_PANEL, ChartEditorTheme.COL_TEXT);
    }

    /** Avance de la vista; corre al principio de update(), antes de teclas y mouse. */
    function updateView(elapsed:Float):Void
    {
        uiTime += elapsed;
        if (beatPulse > 0) beatPulse = Math.max(0, beatPulse - elapsed * 4);

        // Otra función cambió la sección (A/D, Inicio/Fin, deshacer, análisis, duplicar): la vista va a su inicio.
        if (curSection != lastSeenSection)
        {
            lastSeenSection = curSection;
            if (!isPlaying)
            {
                var s = Std.int(FlxMath.bound(curSection, 0, sections.length - 1));
                viewStepTarget = secStarts[s];
                lineSection = s;
            }
            layoutDirty = true;
        }

        viewStepTarget = FlxMath.bound(viewStepTarget, 0, totalSteps());
        if (!isPlaying && viewStep != viewStepTarget)
        {
            var d = viewStepTarget - viewStep;
            if (Math.abs(d) < 0.002) viewStep = viewStepTarget;
            else viewStep += d * (1 - Math.exp(-elapsed * 16));
            layoutDirty = true;
        }

        var i = fx.length;
        while (i-- > 0)
        {
            fx[i].age += elapsed;
            if (fx[i].age >= FX_TIME) fx.splice(i, 1);
            layoutDirty = true;
        }

        if (!FlxG.keys.pressed.CONTROL && editingField == null && !PsychUIInputText.capturesKeyboard())
        {
            var dir = (FlxG.keys.pressed.S ? 1 : 0) - (FlxG.keys.pressed.W ? 1 : 0);
            if (dir != 0) scrollView(dir * elapsed * 9 * rowSteps() * (FlxG.keys.pressed.SHIFT ? 4 : 1));
        }
    }

    /** Desplaza la línea de strums (en steps). La sección actual pasa a ser la que queda bajo la línea. */
    function scrollView(deltaSteps:Float):Void
    {
        if (deltaSteps == 0) return;
        var t = FlxMath.bound((isPlaying ? viewStep : viewStepTarget) + deltaSteps, 0, totalSteps());
        viewStepTarget = t;
        if (isPlaying)
        {
            viewStep = t;
            playClockMs = msAt(t);
            lastHitScanMs = playClockMs;
            var audioTime = Math.max(0, playClockMs - songOffset);
            if (instMusic != null) instMusic.time = audioTime;
            seekVocals(audioTime);
        }
        syncSectionToLine();
        layoutDirty = true;
    }

    function syncSectionToLine():Void
    {
        var s = sectionAtStep(viewStepTarget + 0.0001);
        if (s == lineSection) return;
        lineSection = s;
        // Mientras se arrastra un sustain la sección activa no cambia: el arrastre apunta a una nota de esa sección.
        if (draggingNoteIndex >= 0 || s == curSection) return;
        curSection = s;
        lastSeenSection = s;
        selectedNoteIndex = -1;
        refreshAll();
    }

    function changeZoom(dir:Int):Void
    {
        var z = Std.int(FlxMath.bound(zoomIndex + dir, 0, ZOOM_LEVELS.length - 1));
        if (z == zoomIndex) return;
        zoomIndex = z;
        editorRowH = pxPerStep() * 4;
        layoutDirty = true;
        refreshMetaPanel();
    }

    /** Nota bajo el cursor en cualquier sección visible; deja el resultado en pickSec/pickIdx. */
    function pickNoteAt(mx:Float, my:Float):Bool
    {
        pickSec = -1;
        pickIdx = -1;
        var col = Std.int((mx - gridX) / GRID_COL_W);
        if (mx < gridX || col < 0 || col >= totalCols()) return false;
        var stepMs = safeStepMs();
        var pps = pxPerStep();
        var s0 = Std.int(Math.max(0, sectionAtStep(yToStep(my - ROW_PX)) - 1));
        var s1 = Std.int(Math.min(sections.length - 1, sectionAtStep(yToStep(my)) + 1));
        var best:Float = ROW_PX;
        for (s in s0...(s1 + 1))
        {
            var sec = sections[s];
            if (sec == null || sec.sectionNotes == null) continue;
            for (i in 0...sec.sectionNotes.length)
            {
                var nd:Array<Dynamic> = cast sec.sectionNotes[i];
                if (nd == null || nd.length < 2 || noteCol(Std.int(nd[1])) != col) continue;
                var dy = my - (lineY + (stepAt(nd[0]) - viewStep) * pps);
                // Con flechas solapadas (zoom bajo) gana la que empieza más cerca por encima del cursor.
                if (dy >= 0 && dy < best)
                {
                    best = dy;
                    pickSec = s;
                    pickIdx = i;
                }
            }
        }
        return pickIdx >= 0;
    }

    function pickEventAt(my:Float):Int
    {
        var stepMs = safeStepMs();
        var pps = pxPerStep();
        var best:Float = ROW_PX;
        var found = -1;
        for (i in 0...events.length)
        {
            var dy = my - (lineY + (stepAt(events[i].time) - viewStep) * pps);
            if (dy >= 0 && dy < best)
            {
                best = dy;
                found = i;
            }
        }
        return found;
    }

    function toggleHelp():Void
    {
        helpOpen = !helpOpen;
        if (helpOpen && analysisOpen)
        {
            analysisOpen = false;
            if (analysisBg != null) analysisBg.visible = txtAnalysis.visible = false;
        }
        if (helpBg == null)
        {
            var w = 760;
            var h = 500;
            helpBg = new FlxSprite((FlxG.width - w) / 2, (FlxG.height - h) / 2).makeGraphic(w, h, FlxColor.fromRGB(12, 10, 20, 240));
            helpBg.cameras = [camOverlay];
            helpBg.active = false;
            add(helpBg);
            txtHelp = makeText(helpBg.x + 24, helpBg.y + 18, w - 48, 14, FlxColor.WHITE, FlxTextAlign.LEFT);
            txtHelp.cameras = [camOverlay];
            txtHelp.text =
                "ATAJOS DEL EDITOR DE CHARTS                                      F1: cerrar\n\n" +
                "MOUSE\n" +
                "  Click: colocar / quitar nota           Arrastrar nota nueva: sustain\n" +
                "  Click derecho: borrar nota             Click en columna de eventos: crear / seleccionar\n" +
                "  Rueda: desplazar (SHIFT = x4)          CTRL+Rueda: zoom\n" +
                "  Barra lateral derecha: saltar a cualquier punto de la canción\n\n" +
                "NAVEGACIÓN\n" +
                "  A / D: sección anterior / siguiente    Inicio / Fin: primera / última sección\n" +
                "  W / S: desplazar (SHIFT = x4)          Z / X: alejar / acercar\n" +
                "  ESPACIO: reproducir / pausar desde la línea        L o Ctrl+L: cargar audio\n" +
                "  V: silenciar voces                     SHIFT+V: volumen de voces\n\n" +
                "EDICIÓN\n" +
                "  Q: acortar sustain / E: alargar         M: foco de cámara      SHIFT+N: nueva sección\n" +
                "  T: note type      I: tiempo exacto      U: longitud de sustain      DEL: borrar\n" +
                "  Ctrl+Z/Y: historial   Ctrl+C/V: selección o sección   Ctrl+X: cortar selección\n" +
                "  Ctrl+D: duplicar sección      Ctrl+M: espejo      Ctrl+DEL: vaciar sección\n\n" +
                "EVENTOS\n" +
                "  Flechas arriba / abajo: grupos; izquierda / derecha: eventos del grupo\n" +
                "  N: nombre      1 / 2: valores      I: tiempo del grupo\n" +
                "  ENTER: agregar evento al grupo seleccionado o al playhead\n\n" +
                "ARCHIVO\n" +
                "  Ctrl+S: guardar   Ctrl+Shift+S: guardar como   Ctrl+O: abrir   1/2/3: canción/BPM/speed\n" +
                "  F7: análisis del chart      ESC: salir";
            txtHelp.text = "F2: Archivo / sección / audio / gameplay · F12: ensayo desde la línea\n" +
                "Shift+clic: selección · Ctrl+clic / Alt+flechas: mover · Flechas: snap (sin evento)\n" + txtHelp.text;
            while (txtHelp.size > 10 && txtHelp.height + 36 > FlxG.height - 16) txtHelp.size--;
            var helpH = Std.int(Math.min(FlxG.height - 16, txtHelp.height + 36));
            helpBg.setGraphicSize(w, helpH);
            helpBg.updateHitbox();
            helpBg.y = (FlxG.height - helpH) / 2;
            txtHelp.y = helpBg.y + 18;
            add(txtHelp);
        }
        helpBg.visible = txtHelp.visible = helpOpen;
    }



    // El borde superior del grid es el inicio de la sección actual, no t=0.
    function sectionStartStep(index:Int):Float
    {
        if (secStarts.length == 0) return 0;
        return secStarts[Std.int(FlxMath.bound(index, 0, secStarts.length - 1))];
    }

    function sectionStartMs(index:Int):Float return msAt(sectionStartStep(index));



    function safeStepMs():Float
    {
        return stepLengths[Std.int(FlxMath.bound(curSection, 0, stepLengths.length - 1))];
    }



    // 2*mania columnas, como el editor de Psych: noteData tal cual, relativo a mustHitSection.
    inline function totalCols():Int return mania * 2;

    var txtSideA:FlxText;
    var txtSideB:FlxText;

    function updateSideLabels():Void
    {
        var halfW = mania * GRID_COL_W;
        if (txtSideA == null)
        {
            txtSideA = makeText(0, 0, 10, 12, FlxColor.WHITE, FlxTextAlign.CENTER, true);
            add(txtSideA);
            txtSideB = makeText(0, 0, 10, 12, FlxColor.WHITE, FlxTextAlign.CENTER, true);
            add(txtSideB);
            txtEventHeader = makeText(eventX, gridY - 15, EVENT_COL_W, 12, FlxColor.fromRGB(255, 170, 90), FlxTextAlign.CENTER, true);
            txtEventHeader.text = "EV";
            add(txtEventHeader);
            // Iconos de cada lado, como en el editor de Psych. Si el icono no carga, quedan solo las etiquetas.
            try
            {
                iconA = new HealthIcon(player1, true);
                iconA.cameras = [camHUD];
                add(iconA);
                iconB = new HealthIcon(player2, false);
                iconB.cameras = [camHUD];
                add(iconB);
            }
            catch (e:Dynamic)
            {
                trace('[ChartingState] No se pudieron crear los iconos: $e');
                iconA = null;
                iconB = null;
            }
        }
        txtSideA.fieldWidth = halfW; txtSideB.fieldWidth = halfW;
        txtSideA.x = gridX; txtSideB.x = gridX + halfW;
        txtSideA.y = txtSideB.y = gridY - 15;
        var sec = (curSection >= 0 && curSection < sections.length) ? sections[curSection] : null;
        var mustHit = (sec != null && sec.mustHitSection);
        txtSideA.text = mustHit ? "JUGADOR" : "OPONENTE";
        txtSideB.text = mustHit ? "OPONENTE" : "JUGADOR";
        txtSideA.color = mustHit ? FlxColor.fromRGB(120, 200, 255) : FlxColor.fromRGB(255, 140, 140);
        txtSideB.color = mustHit ? FlxColor.fromRGB(255, 140, 140) : FlxColor.fromRGB(120, 200, 255);

        if (iconA != null && iconB != null)
        {
            try
            {
                iconA.changeIcon(mustHit ? player1 : player2);
                iconB.changeIcon(mustHit ? player2 : player1);
                for (icon in [iconA, iconB])
                {
                    icon.setGraphicSize(ICON_PX, ICON_PX);
                    icon.updateHitbox();
                    icon.y = TOP_BAR_H + 3;
                }
                iconA.x = gridX + (halfW - iconA.width) / 2;
                iconB.x = gridX + halfW + (halfW - iconB.width) / 2;
                // El lado A es siempre el que tiene la cámara (mustHitSection decide quién es).
                iconA.alpha = 1;
                iconB.alpha = 0.55;
            }
            catch (e:Dynamic) { trace('[ChartingState] Icono de lado: $e'); }
        }
        layoutDirty = true;
        minimapDirty = true;
    }

    function noteColor(col:Int):FlxColor
    {
        col = col % mania;
        var palette = [FlxColor.PURPLE, FlxColor.BLUE, FlxColor.GREEN, FlxColor.RED,
            FlxColor.fromRGB(255, 180, 0), FlxColor.CYAN, FlxColor.MAGENTA,
            FlxColor.YELLOW, FlxColor.WHITE];
        return palette[col % palette.length];
    }

    function refreshAll():Void
    {
        if (txtSideA != null) updateSideLabels();
        refreshMetaPanel();
        syncMetaBox();
        refreshNotePanel();
        refreshEventsPanel();
        refreshHint();
    }

    var metaBox:PsychUIBox;
    var inputSongName:PsychUIInputText;
    var stepperBpm:PsychUINumericStepper;
    var stepperSpeed:PsychUINumericStepper;
    var stepperMania:PsychUINumericStepper;
    var checkMustHit:PsychUICheckBox;
    var checkGFSection:PsychUICheckBox;
    var checkAltAnim:PsychUICheckBox;
    var checkNeedsVoices:PsychUICheckBox;

    function buildMetaBox(x:Float, y:Float, w:Float, h:Float):Void
    {
        metaBox = new PsychUIBox(x, y, Std.int(w), Std.int(h), ["Canción", "Sección"]);
        metaBox.cameras = [camHUD];
        metaBox.tabHeight = 26;
        metaBox.updateTabs();
        add(metaBox);

        var tabSong = metaBox.tabs[0];
        var tabSection = metaBox.tabs[1];

        var lbl1 = new FlxText(10, 8, 80, "Nombre:", 13);
        lbl1.color = FlxColor.WHITE;
        tabSong.menu.add(lbl1);
        inputSongName = new PsychUIInputText(90, 4, Std.int(w - 110), songName, 13);
        inputSongName.onChange = function(old, cur) {
            if (syncingMetaBox || old == cur) return;
            if (songNameEditOriginal == null) { songNameEditOriginal = old; pushUndo(); }
            songName = cur;
        };
        tabSong.menu.add(inputSongName);

        var lbl2 = new FlxText(10, 40, 80, "BPM:", 13);
        lbl2.color = FlxColor.WHITE;
        tabSong.menu.add(lbl2);
        stepperBpm = new PsychUINumericStepper(90, 34, 1, bpm, 30, 999, 0, 90);
        stepperBpm.value = bpm;
        stepperBpm.onValueChange = function() {
            if (!Math.isFinite(stepperBpm.value) || stepperBpm.value <= 0) { stepperBpm.value = bpm; return; }
            if (bpm != stepperBpm.value) { pushUndo(); setGlobalBpm(stepperBpm.value); markChartChanged(); }
        };
        tabSong.menu.add(stepperBpm);

        var lbl3 = new FlxText(10, 74, 80, "Speed:", 13);
        lbl3.color = FlxColor.WHITE;
        tabSong.menu.add(lbl3);
        stepperSpeed = new PsychUINumericStepper(90, 68, 0.1, speed, 0.1, 10, 2, 90);
        stepperSpeed.value = speed;
        stepperSpeed.onValueChange = function() { if (!Math.isFinite(stepperSpeed.value) || stepperSpeed.value <= 0) { stepperSpeed.value = speed; return; } if (speed != stepperSpeed.value) { pushUndo(); speed = stepperSpeed.value; markChartChanged(); } };
        tabSong.menu.add(stepperSpeed);

        var lbl4 = new FlxText(10, 108, 80, "Mania:", 13);
        lbl4.color = FlxColor.WHITE;
        tabSong.menu.add(lbl4);
        stepperMania = new PsychUINumericStepper(90, 102, 1, mania, 1, 16, 0, 90);
        stepperMania.value = mania;
        stepperMania.onValueChange = function() {
            if (!Math.isFinite(stepperMania.value)) { stepperMania.value = mania; return; }
            var next = Std.int(stepperMania.value);
            if (mania == next) return;
            pushUndo(); mania = next; rebuildGrid(); refreshAll(); markChartChanged();
        };
        tabSong.menu.add(stepperMania);

        checkNeedsVoices = new PsychUICheckBox(10, 140, "needsVoices (cargar voces)", Std.int(w - 30));
        checkNeedsVoices.onClick = function() {
            if (needsVoices == checkNeedsVoices.checked) return;
            pushUndo(); needsVoices = checkNeedsVoices.checked; reloadVocalsAtPlayhead(); markChartChanged();
        };
        tabSong.menu.add(checkNeedsVoices);

        var note1 = new FlxText(10, 170, Std.int(w - 20), "El zoom solo cambia la vista; no altera el gameplay.", 12);
        note1.color = ChartEditorTheme.COL_TEXT_DIM;
        tabSong.menu.add(note1);

        checkMustHit = new PsychUICheckBox(10, 10, "Foco al jugador (mustHit)", Std.int(w - 30));
        checkMustHit.onClick = function() {
            if (curSection >= 0 && curSection < sections.length && sections[curSection].mustHitSection != checkMustHit.checked) {
                setSectionFocus(checkMustHit.checked);
            }
        };
        tabSection.menu.add(checkMustHit);

        checkGFSection = new PsychUICheckBox(10, 38, "gfSection (canta GF)", Std.int(w - 30));
        checkGFSection.onClick = function() {
            if (sections[curSection].gfSection != checkGFSection.checked) {
                pushUndo(); sections[curSection].gfSection = checkGFSection.checked; markChartChanged();
            }
        };
        tabSection.menu.add(checkGFSection);

        checkAltAnim = new PsychUICheckBox(10, 66, "altAnim (animación alternativa)", Std.int(w - 30));
        checkAltAnim.onClick = function() {
            if (sections[curSection].altAnim != checkAltAnim.checked) {
                pushUndo(); sections[curSection].altAnim = checkAltAnim.checked; markChartChanged();
            }
        };
        tabSection.menu.add(checkAltAnim);

        var note2 = new FlxText(10, 96, Std.int(w - 20), "Sección: A/D. Snap: flechas. Q/E: sustain. Las columnas muestran ambos lados.", 12);
        note2.color = ChartEditorTheme.COL_TEXT_DIM;
        tabSection.menu.add(note2);
        for (widget in [lbl1, inputSongName, lbl2, stepperBpm, lbl3, stepperSpeed, lbl4, stepperMania, note1, checkNeedsVoices,
            checkMustHit, checkGFSection, checkAltAnim, note2])
            widget.cameras = [camHUD];
    }

    function syncMetaBox():Void
    {
        if (metaBox == null) return;
        syncingMetaBox = true;
        if (inputSongName != null && inputSongName.text != songName) inputSongName.text = songName;
        syncingMetaBox = false;
        if (stepperBpm != null) stepperBpm.value = bpm;
        if (stepperSpeed != null) stepperSpeed.value = speed;
        if (stepperMania != null) stepperMania.value = mania;
        if (checkMustHit != null && curSection >= 0 && curSection < sections.length)
            checkMustHit.checked = sections[curSection].mustHitSection;
        if (checkGFSection != null && curSection >= 0 && curSection < sections.length)
            checkGFSection.checked = sections[curSection].gfSection == true;
        if (checkAltAnim != null && curSection >= 0 && curSection < sections.length)
            checkAltAnim.checked = sections[curSection].altAnim == true;
        if (checkNeedsVoices != null) checkNeedsVoices.checked = needsVoices;
    }

    function refreshMetaPanel():Void
    {
        if (txtMetaHint == null) return;
        var sec = sections[curSection];
        var lines = [
            'Sección: ${curSection + 1} / ${sections.length}   [A/D]',
            'Notas en esta sección: ${sec.sectionNotes.length}',
            'Snap: 1/${snapDivision * 4}   [←/→]' + (rowSteps() < 4.0 / snapDivision ? ' · zoom efectivo 1/${Math.round(16 / snapUnitSteps())}' : ''),
            'Zoom: ${ZOOM_LEVELS[zoomIndex]}x   [Z/X, CTRL+rueda]',
            'Audio: ${isPlaying ? "reproduciendo" : (instMusic != null ? "en pausa" : "sin cargar  [L]")}   [ESPACIO]'
        ];
        txtMetaHint.text = lines.join("\n");
    }

    function refreshNotePanel():Void
    {
        var sec = sections[curSection];

        if (selectedNoteIndex >= 0 && selectedNoteIndex < sec.sectionNotes.length)
        {
            var n:Array<Dynamic> = cast sec.sectionNotes[selectedNoteIndex];
            var strumTime:Float = n[0];
            var rawCol = Std.int(n[1]);
            var col = rawCol % mania;
            var sideName = ((rawCol < mania) == sec.mustHitSection) ? "jugador" : "oponente";
            var sustain:Float = (n.length > 2 && n[2] != null) ? n[2] : 0;
            var noteType:String = (n.length > 3 && n[3] != null) ? Std.string(n[3]) : "(normal)";

            txtNoteInfo.text =
                'Columna ${col + 1} ($sideName)\n' +
                'Tiempo: ${Math.round(strumTime)} ms  [I]\n' +
                'Sustain: ${Math.round(sustain)} ms  [U / arrastrar]\n' +
                'Note type: $noteType   [T]\n' +
                'DEL o click derecho: borrar';

            if (editingField == "noteType")
                txtNoteInfo.text = txtNoteInfo.text.split("\n").map(function(l)
                    return l.startsWith("Note type:") ? 'Note type: > ${fieldBuffer}_' : l
                ).join("\n");
        }
        else
        {
            txtNoteInfo.text =
                'Note type para notas nuevas:\n${selectedNoteType.length > 0 ? selectedNoteType : "(normal)"}   [T]\n\n' +
                "Shift+clic en una nota del tablero\npara ver y editar sus detalles.";
            if (editingField == "defaultNoteType")
                txtNoteInfo.text = 'Note type para notas nuevas:\n> ${fieldBuffer}_\n\nENTER: aceptar   ESC: cancelar';
        }
    }

    function refreshEventsPanel():Void
    {
        txtEventsTitle.text = 'EVENTOS  (${events.length})';

        if (curEventGroupIdx < 0 || curEventGroupIdx >= events.length)
        {
            txtEventsList.text =
                "Sin evento seleccionado.\n\n" +
                "Click en la columna EV (a la\nizquierda del tablero) crea un\nevento en ese tiempo.\n\n" +
                "ENTER añade uno en el playhead.\nFlechas ↑/↓ recorren grupos.";
            return;
        }

        var group = events[curEventGroupIdx];
        var lines = ['Tiempo: ${Math.round(group.time)} ms  [I]', 'Evento ${curEventSubIdx + 1} / ${group.events.length}', ""];
        var firstEvent = Std.int(Math.max(0, curEventSubIdx - 1));
        var visibleCount = Std.int(Math.max(1, (FlxG.height - txtEventsList.y - BOTTOM_BAR_H - 90) / 58));
        for (i in firstEvent...Std.int(Math.min(group.events.length, firstEvent + visibleCount)))
        {
            var marker = (i == curEventSubIdx) ? "> " : "  ";
            var ev = group.events[i];
            var nameDisplay = (editingField == "eventName" && i == curEventSubIdx) ? '${fieldBuffer}_' : ev.name;
            var v1Display = (editingField == "eventV1" && i == curEventSubIdx) ? '${fieldBuffer}_' : ev.v1;
            var v2Display = (editingField == "eventV2" && i == curEventSubIdx) ? '${fieldBuffer}_' : ev.v2;
            lines.push('$marker$nameDisplay');
            lines.push('    valor 1: $v1Display');
            lines.push('    valor 2: $v2Display');
        }
        lines.push("");
        lines.push("← / → elegir · ENTER añadir en este grupo");
        lines.push("N nombre · 1/2 valores · I tiempo · DEL borrar");
        txtEventsList.text = lines.join("\n");
    }

    function refreshHint():Void
    {
        txtHint.text =
            "ARCHIVO   Ctrl+O Abrir   Ctrl+S Guardar      EDICIÓN   T tipo   I tiempo   U sustain   ENTER evento\n" +
            "AUDIO   L Cargar   Espacio Escuchar      F2 Herramientas y Playtest      Ctrl+Z/Y historial   F1 Ayuda";
    }

    override public function update(elapsed:Float):Void
    {
        if (exiting) return;
        if (audition) { updateAudition(); return; }
        var boardActive = !analysisOpen && !helpOpen && subState == null;
        metaBox.active = boardActive;
        for (button in toolbar) button.active = boardActive;
        super.update(elapsed);
        if (pendingSaveFlowOpen && subState == null)
        {
            pendingSaveFlowOpen = false;
            pendingAfterSave = null;
        }
        if (songNameEditOriginal != null && PsychUIInputText.focusOn != inputSongName) finishSongNameEdit();
        recoveryElapsed+=elapsed;
        if(isDirty && recoveryPending && recoveryElapsed>=5 && draggingNoteIndex<0 && PsychUIInputText.focusOn==null && editingField==null)
            persistRecovery("draft");
        if (subState != null) return;
        if (autosavePending && draggingNoteIndex < 0)
        {
            runAutoSave();
            if (subState != null) return;
        }
        updateView(elapsed);

        if (statusTimer > 0)
        {
            statusTimer -= elapsed;
            if (statusTimer <= 0) txtStatus.text = "";
        }

        // Escribiendo en un campo del panel (nombre, BPM...): las teclas sueltas no son atajos.
        if (PsychUIInputText.capturesKeyboard()) { handleMouse(); updatePlayheadFromAudio(); return; }

        if (helpOpen)
        {
            if (FlxG.keys.justPressed.F1 || FlxG.keys.justPressed.ESCAPE) toggleHelp();
            return;
        }
        if (analysisOpen && FlxG.keys.justPressed.ESCAPE) { toggleAnalysis(); return; }

        if (FlxG.keys.justPressed.ESCAPE)
        {
            requestDestructiveAction(function() {
                exiting = true;
                stopAudio();
                CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                    FlxG.switchState(() -> new EditorsMenuState());
                });
            }, "salir del editor");
            return;
        }

        // Con CTRL presionado solo corren los atajos Ctrl+X, no las teclas sueltas.
        if (FlxG.keys.pressed.CONTROL)
        {
            handleCtrlShortcuts();
            handleMouse();
            updatePlayheadFromAudio();
            return;
        }

        if (FlxG.keys.justPressed.F2) { chartTools(); return; }
        if (FlxG.keys.justPressed.F12) { startAudition(); return; }
        if (FlxG.keys.justPressed.F7) toggleAnalysis();
        if (FlxG.keys.justPressed.F1) toggleHelp();
        if (FlxG.keys.justPressed.Z) changeZoom(-1);
        if (FlxG.keys.justPressed.X) changeZoom(1);
        if (analysisOpen)
        {
            if (FlxG.keys.justPressed.TAB) jumpToIssue(FlxG.keys.pressed.SHIFT ? -1 : 1);
            if (FlxG.keys.justPressed.ENTER) exportAnalysis();
            return;
        }

        if (pickedNotes.length > 0 && (FlxG.keys.pressed.ALT || FlxG.keys.justPressed.DELETE))
        {
            var k = FlxG.keys.justPressed;
            if (k.LEFT || k.RIGHT || k.UP || k.DOWN || k.DELETE)
            {
                editSelection(k.LEFT ? -1 : (k.RIGHT ? 1 : 0), k.UP ? -1 : (k.DOWN ? 1 : 0), k.DELETE);
                return;
            }
        }
        if (FlxG.keys.justPressed.HOME) { curSection = 0; selectedNoteIndex = -1; redrawNotes(); redrawEvents(); refreshAll(); }
        if (FlxG.keys.justPressed.END)  { curSection = sections.length - 1; selectedNoteIndex = -1; redrawNotes(); redrawEvents(); refreshAll(); }

        if (FlxG.keys.justPressed.A) { curSection = Std.int(Math.max(0, curSection - 1)); selectedNoteIndex = -1; redrawNotes(); redrawEvents(); refreshAll(); }
        if (FlxG.keys.justPressed.D) { curSection = Std.int(Math.min(sections.length - 1, curSection + 1)); selectedNoteIndex = -1; redrawNotes(); redrawEvents(); refreshAll(); }

        if (FlxG.keys.justPressed.N && FlxG.keys.pressed.SHIFT) appendSection();

        if (FlxG.keys.justPressed.M) setSectionFocus(!sections[curSection].mustHitSection);

        if (FlxG.keys.justPressed.Q) adjustSelectedSustain(-1);
        if (FlxG.keys.justPressed.E) adjustSelectedSustain(1);

        if (FlxG.keys.justPressed.SPACE) toggleAudio();

        var hasEventSelection = curEventGroupIdx >= 0 && curEventGroupIdx < events.length
            && curEventSubIdx >= 0 && curEventSubIdx < events[curEventGroupIdx].events.length;
        if (!hasEventSelection && (FlxG.keys.justPressed.LEFT || FlxG.keys.justPressed.RIGHT))
        {
            cycleSnap(FlxG.keys.justPressed.LEFT ? -1 : 1);
            refreshAll();
        }
        if (hasEventSelection && FlxG.keys.justPressed.N) { eventTypeMenu(); return; }
        if (hasEventSelection && FlxG.keys.justPressed.ONE) startEditField("eventV1");
        else if (FlxG.keys.justPressed.ONE) startEditField("songName");
        if (hasEventSelection && FlxG.keys.justPressed.TWO) startEditField("eventV2");
        else if (FlxG.keys.justPressed.TWO) startEditField("bpm");
        if (FlxG.keys.justPressed.THREE) startEditField("speed");
        if (FlxG.keys.justPressed.I)
        {
            if (hasEventSelection) startEditField("eventTime");
            else if (selectedNoteIndex >= 0) startEditField("noteTime");
        }
        if (FlxG.keys.justPressed.U && selectedNoteIndex >= 0) startEditField("noteSustain");
        if (FlxG.keys.justPressed.ENTER) addEventToSelectedGroup();

        if (FlxG.keys.justPressed.T)
        {
            noteTypeMenu();
        }

        if (FlxG.keys.justPressed.L) loadAudio();
        if (FlxG.keys.justPressed.V) cycleVocals(FlxG.keys.pressed.SHIFT);
        if (FlxG.keys.justPressed.O) openLoadChartPanel();
        if (FlxG.keys.justPressed.G) saveChart();

        if (FlxG.keys.justPressed.DELETE)
        {
            if (curEventGroupIdx >= 0) deleteSelectedEvent();
            else if (selectedNoteIndex >= 0) deleteSelectedNote();
        }

        if (events.length > 0)
        {
            if (FlxG.keys.justPressed.UP)
            {
                curEventGroupIdx = (curEventGroupIdx <= 0) ? events.length - 1 : curEventGroupIdx - 1;
                curEventSubIdx = 0;
                refreshAll();
                redrawEvents();
            }
            if (FlxG.keys.justPressed.DOWN)
            {
                curEventGroupIdx = (curEventGroupIdx + 1) % events.length;
                curEventSubIdx = 0;
                refreshAll();
                redrawEvents();
            }
            if (hasEventSelection && FlxG.keys.justPressed.LEFT)
            {
                var count = events[curEventGroupIdx].events.length;
                if (count > 0) curEventSubIdx = (curEventSubIdx + count - 1) % count;
                refreshAll();
            }
            if (hasEventSelection && FlxG.keys.justPressed.RIGHT)
            {
                var count = events[curEventGroupIdx].events.length;
                if (count > 0) curEventSubIdx = (curEventSubIdx + 1) % count;
                refreshAll();
            }
        }

        handleMouse();
        updatePlayheadFromAudio();
    }

    var analysisOpen:Bool = false;
    var analysisBg:FlxSprite;
    var txtAnalysis:FlxText;
    var issues:Array<{time:Float, section:Int, severity:Int, message:String}> = [];
    var issueCursor:Int = -1;
    static final KNOWN_NOTE_TYPES:Array<String> = ["", "Normal", "Alt Animation", "Hey!", "Hurt Note", "GF Sing", "No Animation"];

    function analyzeChart():Void
    {
        issues = [];
        var stepMs = safeStepMs();
        var cols = totalCols();
        var curBpm = bpm;
        for (si in 0...sections.length)
        {
            var sec = sections[si];
            if (sec == null) continue;
            var start = sectionStartMs(si);
            var len:Int = (sec.lengthInSteps > 0) ? sec.lengthInSteps : STEPS_PER_SECTION;
            var end = sectionStartMs(si + 1);
            var playerNotes = 0, oppNotes = 0;
            var seen = new Map<String, Bool>();
            var lastByCol = new Map<Int, Float>();
            var sorted:Array<Array<Dynamic>> = [for (r in sec.sectionNotes) cast r];
            sorted.sort(function(a, b) { var ta:Float = a[0], tb:Float = b[0]; return ta < tb ? -1 : (ta > tb ? 1 : 0); });
            for (n in sorted)
            {
                if (n == null || n.length < 2) continue;
                var t:Float = n[0];
                var d:Int = Std.int(n[1]);
                var sus:Float = (n.length > 2 && n[2] != null) ? n[2] : 0;
                var nt:String = (n.length > 3 && n[3] != null) ? Std.string(n[3]) : "";
                if (Math.isNaN(t)) { issues.push({time: start, section: si, severity: 2, message: 'Nota con tiempo inválido (NaN)'}); continue; }
                if (d < 0 || d >= cols) issues.push({time: t, section: si, severity: 2, message: 'Nota fuera de rango: columna ${d} (válidas 0-${cols - 1})'});
                if (sus < 0) issues.push({time: t, section: si, severity: 2, message: 'Sustain negativo (${Math.round(sus)}ms)'});
                if (t < start - 1 || t >= end + 1) issues.push({time: t, section: si, severity: 1, message: 'Nota fuera de los límites de su sección (${Math.round(t)}ms)'});
                var key = '${Math.round(t)}|$d';
                if (seen.exists(key)) issues.push({time: t, section: si, severity: 2, message: 'Nota duplicada (misma columna y tiempo)'});
                seen.set(key, true);
                if (lastByCol.exists(d) && t - lastByCol.get(d) < 50 && t - lastByCol.get(d) > 0)
                    issues.push({time: t, section: si, severity: 1, message: 'Notas a menos de 50ms en la misma columna (${Math.round(t - lastByCol.get(d))}ms)'});
                lastByCol.set(d, t + (sus > 0 ? sus : 0));
                if (KNOWN_NOTE_TYPES.indexOf(nt) == -1)
                    issues.push({time: t, section: si, severity: 0, message: 'Note type custom "$nt" (verificá custom_notetypes/$nt)'});
                var isPlayer = ((d % cols) < mania) == sec.mustHitSection;
                if (isPlayer) playerNotes++; else oppNotes++;
            }
            if (playerNotes == 0 && oppNotes > 0 && sec.mustHitSection)
                issues.push({time: start, section: si, severity: 0, message: 'Sección del jugador (mustHit) sin notas del jugador'});
            if (sec.changeBPM == true)
            {
                if (sec.bpm == null || sec.bpm <= 0) issues.push({time: start, section: si, severity: 2, message: 'changeBPM con BPM inválido'});
                else if (sec.bpm == curBpm) issues.push({time: start, section: si, severity: 1, message: 'changeBPM sin cambio real (${sec.bpm})'});
                else curBpm = sec.bpm;
            }
        }
        var evSeen = new Map<String, Bool>();
        for (g in events)
            for (ev in g.events)
            {
                var k = '${Math.round(g.time)}|${ev.name}|${ev.v1}|${ev.v2}';
                if (evSeen.exists(k)) issues.push({time: g.time, section: sectionIndexAt(g.time), severity: 1, message: 'Evento duplicado: ${ev.name}'});
                evSeen.set(k, true);
            }
        issues.sort(function(a, b) return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
        issueCursor = issues.length > 0 ? 0 : -1;
    }

    function sectionIndexAt(time:Float):Int
    {
        for (i in 0...sections.length) if (time < sectionStartMs(i + 1)) return i;
        return Std.int(Math.max(0, sections.length - 1));
    }

    function toggleAnalysis():Void
    {
        analysisOpen = !analysisOpen;
        if (analysisOpen && helpOpen)
        {
            helpOpen = false;
            if (helpBg != null) helpBg.visible = txtHelp.visible = false;
        }
        if (analysisBg == null)
        {
            var font = Paths.font("vcr.ttf");
            if (font == null) font = "_sans";
            analysisBg = new FlxSprite(FlxG.width - 520, 70).makeGraphic(500, Std.int(FlxG.height - 170), FlxColor.fromRGB(12, 10, 20, 235));
            analysisBg.cameras = [camOverlay];
            add(analysisBg);
            txtAnalysis = new FlxText(FlxG.width - 508, 80, 476, "", 13);
            txtAnalysis.setFormat(uiFont, 13, FlxColor.WHITE, FlxTextAlign.LEFT);
            txtAnalysis.bold = true;
            txtAnalysis.cameras = [camOverlay];
            add(txtAnalysis);
        }
        analysisBg.visible = txtAnalysis.visible = analysisOpen;
        if (analysisOpen) { analyzeChart(); refreshAnalysis(); }
    }

    function refreshAnalysis():Void
    {
        if (txtAnalysis == null) return;
        var errs = 0, warns = 0, infos = 0;
        for (i in issues) switch (i.severity) { case 2: errs++; case 1: warns++; default: infos++; }
        var b = new StringBuf();
        b.add('CHART INTELLIGENCE  —  $errs errores · $warns avisos · $infos info\n');
        b.add('TAB / SHIFT+TAB: ir al problema · ENTER: exportar · F7: cerrar\n\n');
        if (issues.length == 0) b.add('Sin problemas detectados.');
        var first = Std.int(Math.max(0, issueCursor - 8));
        var last = Std.int(Math.min(issues.length, first + 22));
        for (i in first...last)
        {
            var it = issues[i];
            var tag = it.severity == 2 ? "[ERROR]" : (it.severity == 1 ? "[AVISO]" : "[info] ");
            b.add((i == issueCursor ? "> " : "  ") + '$tag S${it.section + 1} ${Math.round(it.time)}ms: ${it.message}\n');
        }
        if (last < issues.length) b.add('  ... (${issues.length - last} más)');
        txtAnalysis.text = b.toString();
    }

    function jumpToIssue(dir:Int):Void
    {
        if (issues.length == 0) return;
        issueCursor = (issueCursor + dir + issues.length) % issues.length;
        var it = issues[issueCursor];
        curSection = Std.int(FlxMath.bound(it.section, 0, sections.length - 1));
        selectedNoteIndex = -1;
        redrawNotes(); redrawEvents(); refreshAll();
        refreshAnalysis();
    }

    function exportAnalysis():Void
    {
        try
        {
            analyzeChart();
            var dir = 'charts_export';
            if (!FileSystem.exists(dir)) FileSystem.createDirectory(dir);
            var formatted = Song.formatToSongPath(songName != null && songName.length > 0 ? songName : "chart");
            var b = new StringBuf();
            b.add('Chart Intelligence — $songName (${sections.length} secciones, BPM $bpm, mania $mania)\n\n');
            for (it in issues)
                b.add('${it.severity == 2 ? "ERROR" : (it.severity == 1 ? "AVISO" : "INFO")}\tS${it.section + 1}\t${Math.round(it.time)}ms\t${it.message}\n');
            var path = '$dir/${formatted}_report.txt';
            File.saveContent(path, b.toString());
            refreshAnalysis();
            showStatus('Reporte exportado: $path (${issues.length} problemas)', false);
        }
        catch (e:Dynamic) { showStatus('Error exportando reporte: $e', true); }
    }

    function snapshotState():String
    {
        return Json.stringify({s: sections, e: events, m: mania, b: bpm, sp: speed, c: curSection,
            n: songName, o: songOffset, v: needsVoices, p1: player1, p2: player2, gf: gfVersion, st: stage, aSkin: arrowSkin, sSkin: splashSkin});
    }

    function restoreState(json:String):Void
    {
        pickedNotes = [];
        var d:Dynamic = Json.parse(json);
        sections = cast d.s;
        events = cast d.e;
        mania = Std.int(d.m);
        bpm = d.b;
        speed = d.sp;
        if (Reflect.hasField(d, "n")) songName = d.n;
        if (Reflect.hasField(d, "o")) songOffset = d.o;
        if (Reflect.hasField(d, "v")) needsVoices = d.v;
        if (Reflect.hasField(d, "p1")) player1 = d.p1;
        if (Reflect.hasField(d, "p2")) player2 = d.p2;
        if (Reflect.hasField(d, "gf")) gfVersion = d.gf;
        if (Reflect.hasField(d, "st")) stage = d.st;
        if (Reflect.hasField(d, "aSkin")) arrowSkin = d.aSkin;
        if (Reflect.hasField(d, "sSkin")) splashSkin = d.sSkin;
        curSection = Std.int(Math.max(0, Math.min(Std.int(d.c), sections.length - 1)));
        ensureAtLeastOneSection();
        rebuildSectionCache();
        selectedNoteIndex = -1;
        draggingNoteIndex = -1;
        dragMoved = false;
        dragUndoPushed = false;
        curEventGroupIdx = -1;
        rebuildGrid();
        redrawEvents();
        refreshAll();
    }

    /** Se llama antes de una acción destructiva. Una acción nueva vacía el redo. */
    function trimHistory():Void
    {
        var chars = 0;
        for (entry in undoStack) chars += entry.length;
        for (entry in redoStack) chars += entry.length;
        while (undoStack.length > 1 && (undoStack.length > UNDO_LIMIT || chars > HISTORY_MAX_CHARS)) chars -= undoStack.shift().length;
        while (redoStack.length > 1 && (redoStack.length > UNDO_LIMIT || chars > HISTORY_MAX_CHARS)) chars -= redoStack.shift().length;
    }

    function pushUndo():Void
    {
        undoStack.push(snapshotState());
        redoStack = [];
        trimHistory();
    }

    function markChartChanged():Void
    {
        isDirty = true;
        recoveryPending = true;
        autosaveChangeCount++;
        if (autosaveChangeCount >= AUTOSAVE_CHANGE_LIMIT) autosavePending = true;
    }

    function runAutoSave():Void
    {
        if(draggingNoteIndex>=0 || PsychUIInputText.focusOn!=null || editingField!=null) return;
        autosavePending=false;
        saveChart(true);
    }

    function finishSongNameEdit():Void
    {
        if (songNameEditOriginal == null) return;
        var changed = songName != songNameEditOriginal;
        songNameEditOriginal = null;
        if (changed)
        {
            stopAudio();
            isDirty = true;
            recoveryPending = true;
            autosaveChangeCount++;
            if (autosaveChangeCount >= AUTOSAVE_CHANGE_LIMIT) autosavePending = true;
        }
    }

    function requestDestructiveAction(action:Void->Void, verb:String):Void
    {
        if (!isDirty) { action(); return; }
        persistRecovery("draft");
        var panel = new EditorQuickPanel("Cambios sin guardar");
        panel.setSaveStyle('Hay cambios pendientes. Elige qué hacer antes de $verb.');
        panel.addDetailButton("Guardar y continuar", "Guarda el JSON y continúa", ChartEditorTheme.COL_OK, function() {
            closeSubState();
            pendingAfterSave = action;
            saveChart();
        });
        panel.addDetailButton("Descartar cambios", "Continúa sin guardar los cambios recientes", ChartEditorTheme.COL_WARN, function() {
            closeSubState();
            persistRecovery("discarded");
            var previousRecoveryId=recoveryId;
            isDirty = false;
            recoveryPending = false;
            autosaveChangeCount = 0;
            autosavePending = false;
            action();
            if(!exiting && recoveryId==previousRecoveryId) {isDirty=true;recoveryPending=true;}
        });
        panel.addButton("Seguir editando", ChartEditorTheme.COL_TEXT_DIM, function() closeSubState());
        openChartPanel(panel);
    }

    function undo():Void
    {
        if (undoStack.length == 0) { showStatus("Nada para deshacer", true); return; }
        redoStack.push(snapshotState());
        restoreState(undoStack.pop());
        trimHistory();
        markChartChanged();
        showStatus('↶ Deshacer (${undoStack.length} restantes)', false);
    }

    function redo():Void
    {
        if (redoStack.length == 0) { showStatus("Nada para rehacer", true); return; }
        undoStack.push(snapshotState());
        restoreState(redoStack.pop());
        trimHistory();
        markChartChanged();
        showStatus('↷ Rehacer (${redoStack.length} restantes)', false);
    }

    function performerLane(lane:Int, mustHit:Bool):Int
    {
        return lane % mania + (((lane < mania) == mustHit) ? 0 : mania);
    }

    function copyNotes(secIndex:Int):Array<Array<Dynamic>>
    {
        var start = sectionStartMs(secIndex);
        var out:Array<Array<Dynamic>> = [];
        for (raw in sections[secIndex].sectionNotes)
        {
            var n:Array<Dynamic> = cast raw;
            if (n == null || n.length < 2) continue;
            var c:Array<Dynamic> = n.copy();
            c[0] = (n[0]:Float) - start;
            c[1] = performerLane(Std.int(n[1]), sections[secIndex].mustHitSection);
            c[2] = n[2] == null ? 0 : n[2];
            out.push(c);
        }
        return out;
    }

    function pasteNotes(notes:Array<Array<Dynamic>>, secIndex:Int):Int
    {
        var sec = sections[secIndex];
        var start = sectionStartMs(secIndex);
        var stepMs = safeStepMs();
        var added = 0;
        for (n in notes)
        {
            var t:Float = start + n[0];
            if (t < 0 || t >= msAt(totalSteps())) continue;
            var target = sections[sectionIndexAt(t)];
            var raw:Int = performerLane(Std.int(n[1]), target.mustHitSection);
            var dup = false;
            for (e in target.sectionNotes)
            {
                var en:Array<Dynamic> = cast e;
                if (Std.int(en[1]) == raw && Math.abs((en[0]:Float) - t) < 1) { dup = true; break; }
            }
            if (dup) continue;
            var c:Array<Dynamic> = n.copy();
            c[0] = t;
            c[1] = raw;
            c[2] = n[2] == null ? 0 : n[2];
            target.sectionNotes.push(c);
            added++;
        }
        return added;
    }

    function copyEvents(secIndex:Int):Array<{offsetMs:Float, events:Array<{name:String, v1:String, v2:String}>}>
    {
        var start = sectionStartMs(secIndex);
        var end = sectionStartMs(secIndex + 1);
        var out:Array<{offsetMs:Float, events:Array<{name:String, v1:String, v2:String}>}> = [];
        for (group in events)
        {
            if (group.time < start || group.time >= end) continue;
            out.push({offsetMs:group.time - start, events:[for (ev in group.events) {name:ev.name, v1:ev.v1, v2:ev.v2}]});
        }
        return out;
    }

    function pasteEvents(clip:Array<{offsetMs:Float, events:Array<{name:String, v1:String, v2:String}>}>, secIndex:Int):Int
    {
        if (clip == null || secIndex < 0 || secIndex >= sections.length) return 0;
        var start = sectionStartMs(secIndex);
        var end = sectionStartMs(secIndex + 1);
        var added = 0;
        for (entry in clip)
        {
            var time = start + entry.offsetMs;
            if (time < 0 || time >= msAt(totalSteps())) continue;
            var groupIndex = -1;
            for (i in 0...events.length)
                if (Math.abs(events[i].time - time) < 1) { groupIndex = i; break; }
            if (groupIndex < 0)
            {
                events.push({time:time, events:[]});
                groupIndex = events.length - 1;
            }
            for (ev in entry.events)
            {
                events[groupIndex].events.push({name:ev.name, v1:ev.v1, v2:ev.v2});
                added++;
            }
        }
        events.sort(function(a, b) return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
        return added;
    }

    function handleCtrlShortcuts():Void
    {
        var k = FlxG.keys.justPressed;
        if (k.A)
        {
            pickedNotes = [for (n in sections[curSection].sectionNotes) cast n];
            layoutDirty = true;
            return;
        }
        if ((k.C || k.X) && pickedNotes.length > 0)
        {
            var first = Math.POSITIVE_INFINITY;
            for (n in pickedNotes) first = Math.min(first, n[0]);
            selectionClip = [];
            clipboardMania = mania;
            for (n in pickedNotes)
            {
                var copy = n.copy();
                copy[0] = (n[0]:Float) - first;
                for (section in sections)
                    if (section.sectionNotes.indexOf(n) >= 0)
                    {
                        copy[1] = performerLane(Std.int(n[1]), section.mustHitSection);
                        break;
                    }
                copy[2] = n[2] == null ? 0 : n[2];
                selectionClip.push(copy);
            }
            clipboardNotes = null;
            if (k.X) editSelection(0, 0, true);
            showStatus('Copiadas ${selectionClip.length} notas', false);
            return;
        }
        if (k.V && selectionClip.length > 0)
        {
            if (clipboardMania != mania) { showStatus("El portapapeles usa otra cantidad de teclas. Copia de nuevo.", true); return; }
            var base = msAt(Math.round(viewStepTarget / snapUnitSteps()) * snapUnitSteps());
            for (n in selectionClip) if (base + n[0] >= msAt(totalSteps())) { showStatus("La selección supera el final del chart.", true); return; }
            pushUndo();
            pickedNotes = [];
            for (n in selectionClip)
            {
                var copy = n.copy();
                var time:Float = base + copy[0];
                var target = sections[sectionIndexAt(time)];
                copy[0] = time;
                copy[1] = performerLane(Std.int(n[1]), target.mustHitSection);
                copy[2] = n[2] == null ? 0 : n[2];
                target.sectionNotes.push(copy);
                pickedNotes.push(copy);
            }
            redrawNotes(); refreshAll(); markChartChanged();
            return;
        }
        if (k.Z && FlxG.keys.pressed.SHIFT) { redo(); return; }
        if (k.Z) { undo(); return; }
        if (k.Y) { redo(); return; }
        if (k.S) { if (FlxG.keys.pressed.SHIFT) openDifficultySavePanel(); else saveChart(); return; }
        if (k.O) { openLoadChartPanel(); return; }
        if (k.L) { loadAudio(); return; }

        if (k.C)
        {
            selectionClip = [];
            clipboardMania = mania;
            clipboardNotes = copyNotes(curSection);
            clipboardEvents = copyEvents(curSection);
            var eventCount = 0;
            for (group in clipboardEvents) eventCount += group.events.length;
            showStatus('Sección ${curSection + 1} copiada: ${clipboardNotes.length} notas · $eventCount eventos', false);
            return;
        }
        if (k.V)
        {
            if (clipboardMania != mania) { showStatus("El portapapeles usa otra cantidad de teclas. Copia de nuevo.", true); return; }
            var hasNotes = clipboardNotes != null && clipboardNotes.length > 0;
            var hasEvents = clipboardEvents != null && clipboardEvents.length > 0;
            if (!hasNotes && !hasEvents) { showStatus("Portapapeles vacío (Ctrl+C primero)", true); return; }
            pushUndo();
            var added = hasNotes ? pasteNotes(clipboardNotes, curSection) : 0;
            var addedEvents = hasEvents ? pasteEvents(clipboardEvents, curSection) : 0;
            if (added > 0 || addedEvents > 0) markChartChanged();
            selectedNoteIndex = -1;
            redrawNotes(); refreshAll();
            showStatus('Pegadas $added notas · $addedEvents eventos en la sección ${curSection + 1}', false);
            return;
        }
        if (k.D)
        {
            pushUndo();
            var src = sections[curSection];
            var copy = copyNotes(curSection);
            var eventCopy = copyEvents(curSection);
            var ns = makeSection(src.mustHitSection);
            ns.lengthInSteps = src.lengthInSteps;
            ns.sectionBeats = src.sectionBeats;
            ns.bpm = src.bpm;
            ns.changeBPM = src.changeBPM;
            ns.gfSection = src.gfSection;
            ns.altAnim = src.altAnim;
            sections.insert(curSection + 1, ns);
            var shiftMs = sectionSteps(src) * safeStepMs();
            rebuildSectionCache();
            for (i in (curSection + 2)...sections.length)
                for (raw in sections[i].sectionNotes) { var n:Array<Dynamic> = cast raw; n[0] = (n[0]:Float) + shiftMs; }
            var startNext = sectionStartMs(curSection + 1);
            for (ev in events) if (ev.time >= startNext) ev.time += shiftMs;
            curSection++;
            pasteNotes(copy, curSection);
            pasteEvents(eventCopy, curSection);
            markChartChanged();
            selectedNoteIndex = -1;
            redrawNotes(); redrawEvents(); refreshAll();
            showStatus('Sección duplicada -> ${curSection + 1}', false);
            return;
        }
        if (k.M)
        {
            pushUndo();
            for (raw in sections[curSection].sectionNotes)
            {
                var n:Array<Dynamic> = cast raw;
                var r:Int = Std.int(n[1]);
                var side:Int = Std.int(r / mania);
                var col:Int = r % mania;
                n[1] = side * mania + (mania - 1 - col);
            }
            redrawNotes(); refreshAll();
            markChartChanged();
            showStatus('Sección ${curSection + 1} espejada', false);
            return;
        }
        if (k.DELETE)
        {
            pushUndo();
            sections[curSection].sectionNotes = [];
            pickedNotes = [];
            var sectionStart = sectionStartMs(curSection);
            var sectionEnd = sectionStartMs(curSection + 1);
            events = [for (group in events) if (group.time < sectionStart || group.time >= sectionEnd) group];
            curEventGroupIdx = -1;
            markChartChanged();
            selectedNoteIndex = -1;
            redrawNotes(); refreshAll();
            showStatus('Sección ${curSection + 1} vaciada', false);
            return;
        }
    }

    function handleMouse():Void
    {
        if (subState != null) return;
        var mx:Float = FlxG.mouse.viewX;
        var my:Float = FlxG.mouse.viewY;

        // Rueda: desplaza el tablero una fila (SHIFT = 4). Con CTRL cambia el zoom.
        if (pendingWheelDelta != 0)
        {
            if (FlxG.keys.pressed.CONTROL) changeZoom(pendingWheelDelta);
            else scrollView(-pendingWheelDelta * rowSteps() * (FlxG.keys.pressed.SHIFT ? 4 : 1));
            pendingWheelDelta = 0;
        }

        var gw = totalCols() * GRID_COL_W;
        var inBand = my >= gridY && my <= gridY + gridH;
        var blocked = helpOpen || (analysisOpen && mx >= FlxG.width - 520);
        var inGridArea = !blocked && inBand && mx >= gridX && mx < gridX + gw;
        var inEventArea = !blocked && inBand && mx >= eventX && mx < gridX;
        var inMinimap = !blocked && inBand && mx >= minimapX - 6 && mx <= minimapX + MINIMAP_W + 6;

        // El arrastre de sustain sigue aunque el cursor salga del tablero y desplaza la vista cerca de los bordes.
        if (draggingNoteIndex >= 0)
        {
            if (FlxG.mouse.pressed)
            {
                // Un click sin mover el cursor solo selecciona: el sustain empieza al arrastrar.
                if (!dragMoved && Math.abs(my - dragStartY) >= 8) dragMoved = true;
                if (dragMoved)
                {
                    if (my > gridY + gridH - 30) scrollView(FlxG.elapsed * 12 * rowSteps());
                    else if (my < gridY + 30) scrollView(-FlxG.elapsed * 12 * rowSteps());
                    handleSustainDrag(FlxMath.bound(my, gridY, gridY + gridH));
                }
            }
            else
            {
                draggingNoteIndex = -1;
                dragMoved = false;
                dragUndoPushed = false;
                if (autosavePending) runAutoSave();
            }
            return;
        }

        if (inGridArea)
        {
            if (FlxG.mouse.justPressed || FlxG.mouse.justPressedRight)
            {
                var step = snappedStepFromY(my);
                var found = pickNoteAt(mx, my);
                if (found || (step >= 0 && step < totalSteps()))
                {
                    // Las secciones vecinas también se editan: la sección activa pasa a ser la de la celda tocada.
                    var target = found ? pickSec : sectionAtStep(step + 0.0001);
                    if (target != curSection)
                    {
                        curSection = target;
                        lastSeenSection = target;
                        selectedNoteIndex = -1;
                    }
                    if (curEventGroupIdx >= 0) { curEventGroupIdx = -1; redrawEvents(); }
                    pickedNoteIdx = found ? pickIdx : -1;
                    if (FlxG.mouse.justPressed) handleGridClick(mx, my);
                    else handleGridRightClick(mx, my);
                    pickedNoteIdx = -1;
                    if (draggingNoteIndex >= 0)
                    {
                        dragStartY = my;
                        dragMoved = false;
                    }
                }
            }
        }
        else if (inEventArea)
        {
            if (FlxG.mouse.justPressed)
            {
                var step = snappedStepFromY(my);
                if (pickEventAt(my) >= 0 || (step >= 0 && step < totalSteps()))
                {
                    selectedNoteIndex = -1;
                    handleEventAreaClick(my);
                    redrawNotes();
                }
            }
        }
        else if (inMinimap && FlxG.mouse.pressed && minimap.height > 0)
        {
            var target = Math.floor(FlxMath.bound((my - minimap.y) / minimap.height, 0, 1) * totalSteps());
            scrollView(target - (isPlaying ? viewStep : viewStepTarget));
        }
    }

    // La celda tocada es la que empieza en o antes del cursor (el tiempo de una nota es el borde superior de su celda).
    function snappedStepFromY(y:Float):Float
    {
        var rowStep = yToStep(y);
        var snapUnit:Float = snapUnitSteps();
        return Math.floor(rowStep / snapUnit + 0.0001) * snapUnit;
    }

    function adjustSelectedSustain(direction:Int):Void
    {
        var targets = pickedNotes.copy();
        if (targets.length == 0 && selectedNoteIndex >= 0 && selectedNoteIndex < sections[curSection].sectionNotes.length)
            targets.push(cast sections[curSection].sectionNotes[selectedNoteIndex]);
        if (targets.length == 0) { showStatus("Shift+clic: selecciona una nota. Q acorta; E alarga su sustain.", false); return; }
        pushUndo();
        for (note in targets)
        {
            var time:Float = note[0];
            var endStep = stepAt(time + (note.length > 2 && note[2] != null ? note[2] : 0));
            note[2] = Math.max(0, msAt(endStep + direction * snapUnitSteps()) - time);
        }
        redrawNotes();
        refreshAll();
        markChartChanged();
    }

    function handleGridClick(mx:Float, my:Float):Void
    {
        var col = Std.int((mx - gridX) / GRID_COL_W);
        var stepMs = safeStepMs();
        var strumTime = msAt(snappedStepFromY(my));

        var sec = sections[curSection];
        // Sin flecha bajo el cursor solo cuenta una nota en ese mismo tiempo exacto (tolerancia 1 ms).
        var existingIndex = (pickedNoteIdx >= 0) ? pickedNoteIdx : findNoteAt(sec, col, strumTime, 2.0);

        if (FlxG.keys.pressed.ALT || FlxG.keys.pressed.CONTROL)
        {
            if (pickedNotes.length == 0) { showStatus("Selecciona notas con Shift+clic antes de moverlas.", true); return; }
            var anchor = pickedNotes[0];
            editSelection(col - Std.int(anchor[1]), Math.round((stepAt(strumTime) - stepAt(anchor[0])) / snapUnitSteps()), false);
            return;
        }
        if (existingIndex >= 0 && FlxG.keys.pressed.SHIFT)
        {
            var note:Array<Dynamic> = cast sec.sectionNotes[existingIndex];
            if (!pickedNotes.remove(note)) pickedNotes.push(note);
            selectedNoteIndex = pickedNotes.contains(note) ? existingIndex : -1;
            layoutDirty = true;
            refreshNotePanel();
            showStatus('Selección: ${pickedNotes.length} / Ctrl+clic o Alt+flechas: mover / DEL: borrar', false);
            return;
        }
        pickedNotes = [];
        if (existingIndex >= 0)
        {
            handleGridRightClick(mx, my);
            return;
        }
        else
        {
            pushUndo();
            sec.sectionNotes.push([strumTime, col, 0, selectedNoteType]);
            markChartChanged();
            selectedNoteIndex = sec.sectionNotes.length - 1;
            // Mantener el click y bajar crea el sustain en el mismo gesto (y en la misma entrada de deshacer).
            draggingNoteIndex = selectedNoteIndex;
            dragUndoPushed = true;
            addFx(0, strumTime, col);
        }

        redrawNotes();
        refreshAll();
    }

    function handleGridRightClick(mx:Float, my:Float):Void
    {
        var col = Std.int((mx - gridX) / GRID_COL_W);
        var stepMs = safeStepMs();
        var strumTime = msAt(snappedStepFromY(my));

        var sec = sections[curSection];
        var idx = (pickedNoteIdx >= 0) ? pickedNoteIdx : findNoteAt(sec, col, strumTime, 2.0);
        if (idx >= 0)
        {
            pushUndo();
            var gone:Array<Dynamic> = cast sec.sectionNotes[idx];
            addFx(1, gone[0], Std.int(gone[1]));
            sec.sectionNotes.splice(idx, 1);
            markChartChanged();
            if (selectedNoteIndex == idx) selectedNoteIndex = -1;
            else if (selectedNoteIndex > idx) selectedNoteIndex--;
            pickedNotes.remove(gone);
            redrawNotes();
            refreshAll();
        }
    }

    function handleSustainDrag(my:Float):Void
    {
        var sec = sections[curSection];
        if (draggingNoteIndex < 0 || draggingNoteIndex >= sec.sectionNotes.length) return;

        var n:Array<Dynamic> = cast sec.sectionNotes[draggingNoteIndex];
        var strumTime:Float = n[0];
        var stepMs = safeStepMs();
        var draggedStep = snappedStepFromY(my);
        var noteStep = stepAt(strumTime);
        var sustainSteps = draggedStep - noteStep;

        if (sustainSteps > 0)
        {
            var countDragChange = !dragUndoPushed;
            if (countDragChange) { pushUndo(); dragUndoPushed = true; }
            n[2] = msAt(draggedStep) - strumTime;
            if (countDragChange) markChartChanged();
            redrawNotes();
            refreshNotePanel();
        }
        else if (n.length > 2 && n[2] != null && (n[2] : Float) > 0)
        {
            if (!dragUndoPushed) { pushUndo(); dragUndoPushed = true; markChartChanged(); }
            n[2] = 0;
            redrawNotes();
            refreshNotePanel();
        }
    }

    function findNoteAt(sec:SwagSection, col:Int, strumTime:Float, stepMs:Float):Int
    {
        for (i in 0...sec.sectionNotes.length)
        {
            var n:Array<Dynamic> = cast sec.sectionNotes[i];
            if (Std.int(n[1]) == col && Math.abs((n[0]:Float) - strumTime) < stepMs * 0.5)
                return i;
        }
        return -1;
    }

    function handleEventAreaClick(my:Float):Void
    {
        var stepMs = safeStepMs();
        var strumTime = msAt(snappedStepFromY(my));

        var hit = pickEventAt(my);
        if (hit >= 0)
        {
            pickedNotes = [];
            curEventGroupIdx = hit;
            curEventSubIdx = 0;
            redrawEvents();
            refreshAll();
            return;
        }

        for (i in 0...events.length)
        {
            if (Math.abs(events[i].time - strumTime) < stepMs * 0.5)
            {
                pickedNotes = [];
                curEventGroupIdx = i;
                curEventSubIdx = 0;
                refreshAll();
                return;
            }
        }

        pushUndo();
        events.push({time: strumTime, events: [{name: "Camera Follow Pos", v1: "", v2: ""}]});
        markChartChanged();
        events.sort(function(a, b) return (a.time < b.time) ? -1 : (a.time > b.time ? 1 : 0));
        curEventGroupIdx = events.indexOf(events[events.length - 1]);
        for (i in 0...events.length) if (Math.abs(events[i].time - strumTime) < 1) curEventGroupIdx = i;
        curEventSubIdx = 0;

        redrawEvents();
        refreshAll();
    }

    function addEventToSelectedGroup():Void
    {
        var time = msAt(Math.min(viewStepTarget, Math.max(0, totalSteps() - 0.0001)));
        var groupIndex = (curEventGroupIdx >= 0 && curEventGroupIdx < events.length) ? curEventGroupIdx : -1;
        if (groupIndex < 0)
        {
            for (i in 0...events.length)
                if (Math.abs(events[i].time - time) < 1) { groupIndex = i; break; }
        }

        pushUndo();
        if (groupIndex < 0)
        {
            events.push({time:time, events:[]});
            groupIndex = events.length - 1;
        }
        events[groupIndex].events.push({name:"Camera Follow Pos", v1:"", v2:""});
        var group = events[groupIndex];
        events.sort(function(a, b) return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
        curEventGroupIdx = events.indexOf(group);
        curEventSubIdx = group.events.length - 1;
        markChartChanged();
        redrawEvents();
        refreshAll();
        showStatus('Evento añadido en ${Math.round(group.time)} ms · N: nombre · 1/2: valores', false);
    }

    function deleteSelectedNote():Void
    {
        var sec = sections[curSection];
        if (selectedNoteIndex < 0 || selectedNoteIndex >= sec.sectionNotes.length) return;
        pushUndo();
        var gone:Array<Dynamic> = cast sec.sectionNotes[selectedNoteIndex];
        addFx(1, gone[0], Std.int(gone[1]));
        sec.sectionNotes.splice(selectedNoteIndex, 1);
        pickedNotes.remove(gone);
        markChartChanged();
        selectedNoteIndex = -1;
        redrawNotes();
        refreshAll();
    }

    function deleteSelectedEvent():Void
    {
        if (curEventGroupIdx < 0 || curEventGroupIdx >= events.length) return;
        pushUndo();
        var group = events[curEventGroupIdx];
        if (curEventSubIdx < 0 || curEventSubIdx >= group.events.length) curEventSubIdx = 0;
        if (group.events.length == 0) { events.splice(curEventGroupIdx, 1); markChartChanged(); curEventGroupIdx = -1; redrawEvents(); refreshAll(); return; }

        if (group.events.length > 1)
        {
            group.events.splice(curEventSubIdx, 1);
            markChartChanged();
            if (curEventSubIdx >= group.events.length) curEventSubIdx = group.events.length - 1;
        }
        else
        {
            events.splice(curEventGroupIdx, 1);
        markChartChanged();
            curEventGroupIdx = -1;
        }
        redrawEvents();
        refreshAll();
    }

    function loadAudio():Void
    {
        try
        {
            var key = Paths.inst(songName, null, chartModDir);
            var snd = key != null ? Paths.sound(key) : null;
            if (snd == null)
            {
                showStatus('✗ No se encontró Inst para "$songName".', true);
                return;
            }
            var replacement = new FlxSound().loadEmbedded(snd, false, false);
            var resume = isPlaying;
            stopAudio();
            instMusic = replacement;
            FlxG.sound.list.add(instMusic);
            peaks = [];
            loadVocals();
            applyRate();
            if (showWave) cacheWave();
            if (resume) toggleAudio();
            else refreshAll();
            showStatus('✓ Audio cargado: $songName' + (vocalTracks.length > 0 ? ' (voces: ${vocalTracks.length})' : ' (sin voces)'), false);
        }
        catch (e:Dynamic)
        {
            showStatus('✗ Error cargando audio: $e', true);
        }
    }

    // vocals_file del JSON del personaje (Psych 1.0.4+); null si no tiene o no se pudo leer.
    function charVocalsFile(char:String):String
    {
        try
        {
            var data = chimera.objects.Character.getCharacterDataPublic(char);
            if (data != null && data.vocals_file != null && data.vocals_file.length > 0) return data.vocals_file;
        }
        catch (e:Dynamic) {}
        return null;
    }

    // Como PlayState._splitVoiceKey: solo vale si resolvió a Voices-<sufijo>.
    function splitVoiceKey(suffixes:Array<String>):String
    {
        for (sfx in suffixes)
        {
            if (sfx == null || sfx.length == 0) continue;
            var k = Paths.voices(songName, sfx, chartModDir);
            if (k != null && k.toLowerCase().indexOf("voices-" + sfx.toLowerCase()) != -1) return k;
        }
        return null;
    }

    // Voces junto al Inst, con el mismo orden que PlayState.songAudioKeys: jugador = Voices-<vocals_file | Player | player1>
    // o Voices; oponente = Voices-<vocals_file | Opponent | player2>. Se respeta needsVoices, como en Psych.
    function loadVocals():Void
    {
        if (!needsVoices) return;
        var voiceKey = splitVoiceKey([charVocalsFile(player1), "Player", player1]);
        var usedSplitPlayer = (voiceKey != null);
        if (voiceKey == null) voiceKey = Paths.voices(songName, null, chartModDir);
        var oppKey = splitVoiceKey([charVocalsFile(player2), "Opponent", player2]);
        if (oppKey == null && (usedSplitPlayer || voiceKey == null || voiceKey.indexOf("Voices-") != -1))
            oppKey = Paths.voicesOpponent(songName, chartModDir);
        var keys:Array<String> = [];
        for (k in [voiceKey, oppKey])
            if (k != null && keys.indexOf(k) == -1) keys.push(k);
        for (k in keys)
        {
            try
            {
                var snd = Paths.sound(k);
                if (snd == null) continue;
                var v = new FlxSound().loadEmbedded(snd, false, false);
                FlxG.sound.list.add(v);
                vocalTracks.push(v);
            }
            catch (e:Dynamic) { trace('[ChartingState] Error cargando voces "$k": $e'); }
        }
        applyVocalsVolume();
    }

    function reloadVocalsAtPlayhead():Void
    {
        var time = instMusic != null ? instMusic.time : Math.max(0, msAt(viewStepTarget) - songOffset);
        var resume = isPlaying;
        clearVocals();
        loadVocals();
        applyRate();
        for (v in vocalTracks)
        {
            if (v == null) continue;
            if (resume && (v.length <= 0 || time < v.length - 50)) v.play(true, time);
            else v.time = time;
        }
        applyVocalsVolume();
    }

    function applyVocalsVolume():Void
    {
        for (v in vocalTracks) if (v != null) v.volume = vocalsMuted ? 0 : vocalsVolume;
    }

    function cycleVocals(changeVolume:Bool):Void
    {
        if (changeVolume)
        {
            vocalsVolume = (vocalsVolume <= 0.25) ? 1 : vocalsVolume - 0.25;
            vocalsMuted = false;
        }
        else vocalsMuted = !vocalsMuted;
        applyVocalsVolume();
        var state = vocalsMuted ? "silenciadas" : '${Math.round(vocalsVolume * 100)} %';
        showStatus('Voces: $state' + (vocalTracks.length == 0 ? " (no hay voces cargadas)" : ""), false);
    }

    function clearVocals():Void
    {
        for (v in vocalTracks)
        {
            if (v == null) continue;
            v.stop();
            FlxG.sound.list.remove(v, true);
            v.destroy();
        }
        vocalTracks = [];
    }

    // Una pista de voces más corta que el Inst se pausa pasado su final y se relanza al volver atrás.
    function seekVocals(ms:Float):Void
    {
        for (v in vocalTracks)
        {
            if (v == null) continue;
            if (v.length > 0 && ms >= v.length - 50) { if (v.playing) v.pause(); }
            else if (v.playing) v.time = ms;
            else v.play(true, ms);
        }
    }

    function toggleAudio():Void
    {
        if (instMusic == null) { showStatus("✗ Cargá el audio primero (L).", true); return; }
        if (isPlaying)
        {
            hitSounds.stop();
            instMusic.pause();
            for (v in vocalTracks) if (v != null) v.pause();
            isPlaying = false;
            viewStepTarget = viewStep;
            syncSectionToLine();
        }
        else
        {
            // Se reproduce desde la línea de strums, no desde donde se pausó.
            var chartStart = msAt(viewStepTarget);
            var audioStart = Math.max(0, chartStart - songOffset);
            if (instMusic.length > 0 && audioStart >= instMusic.length - 50) { chartStart = 0; audioStart = 0; }
            viewStep = viewStepTarget = stepAt(chartStart);
            playClockMs = chartStart;
            lastHitScanMs = chartStart-0.001;
            lastBeat = -1;
            instMusic.play(true, audioStart);
            seekVocals(audioStart);
            applyRate();
            vocalSyncT = 0;
            isPlaying = true;
        }
        refreshAll();
    }

    function stopAudio():Void
    {
        hitSounds.stop();
        if (instMusic != null) { instMusic.stop(); FlxG.sound.list.remove(instMusic, true); instMusic.destroy(); instMusic = null; }
        clearVocals();
        peaks = [];
        isPlaying = false;
    }

    function updatePlayheadFromAudio():Void
    {
        if (instMusic == null || !isPlaying) return;
        if (!instMusic.playing)
        {
            for (v in vocalTracks) if (v != null && v.playing) v.pause();
            isPlaying = false;
            viewStepTarget = viewStep;
            refreshAll();
            return;
        }

        // Reloj propio corregido con el audio: FlxSound.time avanza a saltos y el desplazamiento se vería a tirones.
        playClockMs += FlxG.elapsed * 1000 * rate;
        var audioTime = instMusic.time;
        var real = audioTime + songOffset;
        vocalSyncT += FlxG.elapsed;
        if (vocalSyncT >= 0.5)
        {
            vocalSyncT = 0;
            for (v in vocalTracks)
                if (v != null && v.playing && Math.abs(v.time - audioTime) > 50) v.time = audioTime;
        }
        if (Math.abs(real - playClockMs) > 45) playClockMs = real;
        else playClockMs += (real - playClockMs) * 0.08;
        var t = playClockMs;
        var stepMs = safeStepMs();

        viewStep = viewStepTarget = FlxMath.bound(stepAt(t), 0, totalSteps());

        var changed = false;
        while (curSection < sections.length - 1 && viewStep >= secStarts[curSection + 1]) { curSection++; changed = true; }
        while (curSection > 0 && viewStep < secStarts[curSection]) { curSection--; changed = true; }
        lineSection = curSection;
        if (changed)
        {
            lastSeenSection = curSection;
            selectedNoteIndex = -1;
            refreshAll();
        }

        // Los receptores se iluminan cuando una nota cruza la línea.
        if (t > lastHitScanMs)
        {
            var cols = totalCols();
            var s0 = Std.int(Math.max(0, curSection - 1));
            var s1 = Std.int(Math.min(sections.length - 1, curSection + 1));
            for (s in s0...(s1 + 1))
            {
                var sec = sections[s];
                if (sec == null || sec.sectionNotes == null) continue;
                for (raw in sec.sectionNotes)
                {
                    var nd:Array<Dynamic> = cast raw;
                    if (nd == null || nd.length < 2) continue;
                    var nt:Float = nd[0];
                    if (nt <= lastHitScanMs || nt > t) continue;
                    var rawColumn=Std.int(nd[1]);
                    if(rawColumn>=0 && rawColumn<cols) hitSounds.play((rawColumn<mania)==sec.mustHitSection);
                    var col = noteCol(rawColumn);
                    if (col >= 0 && col < cols && col < receptors.members.length && receptors.members[col] != null)
                        receptors.members[col].flash();
                }
            }
        }
        lastHitScanMs = t;

        var beat = Math.floor(stepAt(t) / 4);
        if (beat != lastBeat)
        {
            if (metro) FlxG.sound.play(Paths.sound("chimeraScroll"), 0.35);
            lastBeat = beat;
            beatPulse = 1;
        }
        layoutDirty = true;
    }

    function startEditField(field:String):Void
    {
        editingField = field;
        var sec = sections[curSection];
        var noteValid = selectedNoteIndex >= 0 && selectedNoteIndex < sec.sectionNotes.length;
        var eventValid = curEventGroupIdx >= 0 && curEventGroupIdx < events.length
            && curEventSubIdx >= 0 && curEventSubIdx < events[curEventGroupIdx].events.length;

        fieldBuffer = switch (field)
        {
            case "songName": songName;
            case "player1": player1;
            case "player2": player2;
            case "gfVersion": gfVersion;
            case "stage": stage;
            case "arrowSkin": arrowSkin;
            case "splashSkin": splashSkin;
            case "songOffset": Std.string(songOffset);
            case "difficulty": "";
            case "bpm": Std.string(bpm);
            case "speed": Std.string(speed);
            case "defaultNoteType": selectedNoteType;
            case "noteType":
                pickedNotes.length > 0 ? Std.string(pickedNotes[0].length > 3 ? pickedNotes[0][3] : "")
                    : (noteValid ? Std.string((cast sec.sectionNotes[selectedNoteIndex] : Array<Dynamic>).length > 3
                        ? (cast sec.sectionNotes[selectedNoteIndex] : Array<Dynamic>)[3] : "") : "");
            case "noteTime": noteValid ? Std.string((cast sec.sectionNotes[selectedNoteIndex] : Array<Dynamic>)[0]) : "";
            case "noteSustain": noteValid ? Std.string(((cast sec.sectionNotes[selectedNoteIndex] : Array<Dynamic>).length > 2
                ? (cast sec.sectionNotes[selectedNoteIndex] : Array<Dynamic>)[2] : 0)) : "";
            case "eventName": eventValid ? events[curEventGroupIdx].events[curEventSubIdx].name : "";
            case "eventV1": eventValid ? events[curEventGroupIdx].events[curEventSubIdx].v1 : "";
            case "eventV2": eventValid ? events[curEventGroupIdx].events[curEventSubIdx].v2 : "";
            case "eventTime": eventValid ? Std.string(events[curEventGroupIdx].time) : "";
            default: "";
        };

        // Si la nota/evento seleccionado ya no existe se cancela la edición: confirmar con ENTER escribiría sobre un índice inválido.
        var isNoteField = (field == "noteType" || field == "noteTime" || field == "noteSustain");
        var isEventField = (field == "eventName" || field == "eventV1" || field == "eventV2" || field == "eventTime");
        if ((isNoteField && !noteValid && !(field == "noteType" && pickedNotes.length > 0)) || (isEventField && !eventValid))
        {
            editingField = null;
            return;
        }

        var initialValue = fieldBuffer;
        editingField = null;
        var title = switch (field)
        {
            case "songName": "Nombre de la canción";
            case "player1": "Personaje del jugador";
            case "player2": "Personaje oponente";
            case "gfVersion": "Personaje GF";
            case "stage": "Escenario";
            case "arrowSkin": "Arrow skin";
            case "splashSkin": "Splash skin";
            case "songOffset": "Offset de audio";
            case "bpm": "Editar BPM";
            case "speed": "Velocidad del chart";
            case "difficulty": "Dificultad personalizada";
            case "noteType": "Tipo de la nota seleccionada";
            case "noteTime": "Tiempo de la nota (ms)";
            case "noteSustain": "Duración del sustain (ms)";
            case "defaultNoteType": "Tipo para notas nuevas";
            case "eventName": "Nombre del evento";
            case "eventV1": "Evento: valor 1";
            case "eventV2": "Evento: valor 2";
            case "eventTime": "Tiempo del grupo de eventos (ms)";
            default: "Editar valor";
        };
        var description = switch (field)
        {
            case "bpm": 'BPM actual: $initialValue. Introduce un número mayor que cero.';
            case "speed": 'Speed actual: $initialValue. Modifica la velocidad de las notas en gameplay.';
            case "songOffset": 'Milisegundos de ajuste al iniciar el audio. Rango: -500 a 500.';
            case "noteTime", "eventTime": 'Tiempo absoluto en milisegundos dentro de la canción.';
            case "noteSustain": 'Longitud en milisegundos. Usa 0 para quitar el sustain.';
            case "difficulty": "Escribe el nombre que llevará el archivo de esta dificultad.";
            default: "Edita el valor y pulsa Aplicar para confirmar.";
        };
        var panel = new EditorQuickPanel(title);
        panel.setSaveStyle(description);
        panel.setInputField(initialValue, function(value) {
            if (value == initialValue && field != "difficulty") return;
            applyEditField(field, value);
        }, function(value) {
            if (field == "bpm" || field == "speed" || field == "songOffset" || field == "noteTime" || field == "noteSustain" || field == "eventTime")
            {
                var number = Std.parseFloat(value);
                if (Math.isNaN(number) || !Math.isFinite(number)) return "Introduce un número válido.";
                if ((field == "bpm" || field == "speed") && number <= 0) return "Introduce un número mayor que cero.";
                if ((field == "noteTime" || field == "eventTime" || field == "noteSustain") && number < 0)
                    return "El tiempo o la duración no puede ser negativo.";
                if (field == "songOffset" && (number < -500 || number > 500)) return "Usa un valor entre -500 y 500 ms.";
                if ((field == "noteTime" || field == "eventTime") && number >= msAt(totalSteps()))
                    return "El tiempo debe quedar dentro de la duración del chart.";
            }
            if (["songName", "player1", "player2", "gfVersion", "stage", "eventName", "difficulty"].contains(field) && value.trim().length == 0)
                return "Este campo no puede estar vacío.";
            return null;
        });
        openChartPanel(panel);
    }

    function noteTypeMenu():Void
    {
        var hasSelection = pickedNotes.length > 0 || (selectedNoteIndex >= 0 && selectedNoteIndex < sections[curSection].sectionNotes.length);
        var panel = new EditorQuickPanel("Tipo de nota");
        panel.setSaveStyle(hasSelection ? 'Aplicar a ${pickedNotes.length > 0 ? pickedNotes.length : 1} nota(s) seleccionada(s).' : "Elegir el tipo que usarán las próximas notas.");
        var types:Array<String> = ["", "Alt Animation", "Hey!", "Hurt Note", "GF Sing", "No Animation"];
        for (noteType in types)
        {
            var selectedType = noteType;
            var label = selectedType.length == 0 ? "Normal" : selectedType;
            panel.addDetailButton(label, noteType.length == 0 ? "Sin tipo especial" : "Tipo estándar de Psych", ChartEditorTheme.COL_ACCENT,
                function() { closeSubState(); applyNoteType(selectedType, hasSelection); });
        }
        panel.addDetailButton("Personalizado", "Escribir un tipo propio", ChartEditorTheme.COL_TEXT_DIM, function() {
            closeSubState();
            startEditField(hasSelection ? "noteType" : "defaultNoteType");
        });
        openChartPanel(panel);
    }

    function eventTypeMenu(page:Int = 0):Void
    {
        var choices = [
            {name:"Camera Follow Pos", detail:"V1: X / V2: Y. Vacíos liberan la cámara."},
            {name:"Change Character", detail:"V1: Dad, BF o GF / V2: nombre del personaje."},
            {name:"Play Animation", detail:"V1: animación / V2: Dad, BF o GF."},
            {name:"Add Camera Zoom", detail:"V1: zoom de juego / V2: zoom de HUD."},
            {name:"Screen Shake", detail:"V1: juego / V2: HUD. Formato: duración,intensidad."},
            {name:"Change Scroll Speed", detail:"V1: multiplicador / V2: duración en segundos."},
            {name:"Set GF Speed", detail:"V1: intervalo de beats de GF (1 = normal)."},
            {name:"Hey!", detail:"V1: BF o GF / V2: duración en segundos."},
            {name:"Alt Idle Animation", detail:"V1: Dad, BF o GF / V2: sufijo del idle."},
            {name:"Set Property", detail:"V1: ruta de propiedad / V2: valor."},
            {name:"Play Sound", detail:"V1: recurso de sonido / V2: volumen 0 a 1."}
        ];
        var roots = ["assets/custom_events", "assets/shared/custom_events", Paths.mods("custom_events")];
        if (chartModDir != null && chartModDir != "base" && chartModDir.length > 0)
        {
            roots.unshift(Paths.mods(chartModDir + "/custom_events"));
            for (layer in chimera.backend.Mods.getContentLayers(chartModDir)) roots.push(Paths.mods(layer + "/custom_events"));
        }
        for (root in roots)
        {
            if (!FileSystem.exists(root) || !FileSystem.isDirectory(root)) continue;
            for (file in FileSystem.readDirectory(root))
            {
                var ext = haxe.io.Path.extension(file).toLowerCase();
                if (ext != "lua" && ext != "hx" && ext != "hxc") continue;
                var name = haxe.io.Path.withoutExtension(file);
                var found = false;
                for (choice in choices) if (choice.name == name) { found = true; break; }
                if (!found) choices.push({name:name, detail:"Evento personalizado del mod. Sus valores dependen del script."});
            }
        }
        var panel = new EditorQuickPanel("Tipo de evento");
        panel.setSaveStyle('Página ${page + 1} de ${Math.ceil(choices.length / 4)} / después usa 1 y 2 para sus valores.');
        for (i in page * 4...Std.int(Math.min(choices.length, page * 4 + 4)))
        {
            var choice = choices[i];
            panel.addDetailButton(choice.name, choice.detail, ChartEditorTheme.COL_ACCENT, function() {
                closeSubState();
                applyEditField("eventName", choice.name);
            });
        }
        if (page > 0) panel.addButton("Anterior", ChartEditorTheme.COL_TEXT_DIM, function() { closeSubState(); eventTypeMenu(page - 1); });
        if ((page + 1) * 4 < choices.length) panel.addButton("Siguiente", ChartEditorTheme.COL_TEXT_DIM, function() { closeSubState(); eventTypeMenu(page + 1); });
        panel.addButton("Escribir otro nombre", ChartEditorTheme.COL_TEXT_DIM, function() { closeSubState(); startEditField("eventName"); });
        openChartPanel(panel);
    }

    function applyNoteType(noteType:String, selected:Bool):Void
    {
        if (!selected)
        {
            selectedNoteType = noteType;
            refreshNotePanel();
            showStatus('Tipo para las próximas notas: ${noteType.length > 0 ? noteType : "Normal"}', false);
            return;
        }
        var targets = pickedNotes.length > 0 ? pickedNotes.copy() : [cast sections[curSection].sectionNotes[selectedNoteIndex]];
        var changed = false;
        for (raw in targets)
        {
            var note:Array<Dynamic> = cast raw;
            if (note.length <= 3 || note[3] != noteType) { changed = true; break; }
        }
        if (changed)
        {
            pushUndo();
            for (raw in targets)
            {
                var note:Array<Dynamic> = cast raw;
                if (note.length < 4) note.resize(4);
                note[3] = noteType;
            }
            markChartChanged();
            redrawNotes();
            refreshAll();
        }
    }

    function applyEditField(field:String, value:String):Void
    {
        editingField = field;
        fieldBuffer = value;
        var sec = sections[curSection];
        var noteValid = selectedNoteIndex >= 0 && selectedNoteIndex < sec.sectionNotes.length;
        var eventValid = curEventGroupIdx >= 0 && curEventGroupIdx < events.length
            && curEventSubIdx >= 0 && curEventSubIdx < events[curEventGroupIdx].events.length;
        if (editingField != "defaultNoteType" && editingField != "difficulty") pushUndo();

        switch (editingField)
        {
            case "songName": songName = fieldBuffer.length > 0 ? fieldBuffer : songName; stopAudio(); markChartChanged();
            case "player1": player1 = fieldBuffer; reloadVocalsAtPlayhead(); markChartChanged();
            case "player2": player2 = fieldBuffer; reloadVocalsAtPlayhead(); markChartChanged();
            case "gfVersion": gfVersion = fieldBuffer; markChartChanged();
            case "stage": stage = fieldBuffer; markChartChanged();
            case "arrowSkin": arrowSkin = fieldBuffer; markChartChanged();
            case "splashSkin": splashSkin = fieldBuffer; markChartChanged();
            case "songOffset": songOffset = Std.parseFloat(fieldBuffer); markChartChanged();
            case "difficulty":
                editingField = null;
                saveWithDifficulty(fieldBuffer);
                return;
            case "bpm":
                var p = Std.parseFloat(fieldBuffer);
                if (!Math.isNaN(p) && p > 0 && bpm != p) { setGlobalBpm(p); markChartChanged(); }
            case "speed":
                var p2 = Std.parseFloat(fieldBuffer);
                if (!Math.isNaN(p2) && p2 > 0 && speed != p2) { speed = p2; markChartChanged(); }
            case "defaultNoteType": selectedNoteType = fieldBuffer;
            case "noteType":
                if (noteValid || pickedNotes.length > 0)
                {
                    var targets = pickedNotes.length > 0 ? pickedNotes.copy() : [cast sec.sectionNotes[selectedNoteIndex]];
                    for (raw in targets)
                    {
                        var note:Array<Dynamic> = cast raw;
                        if (note.length < 4) note.resize(4);
                        note[3] = fieldBuffer;
                    }
                    markChartChanged();
                }
            case "noteTime":
                if (noteValid) { setSelectedNoteTime(Std.parseFloat(fieldBuffer)); markChartChanged(); }
            case "noteSustain":
                if (noteValid)
                {
                    var note:Array<Dynamic> = cast sec.sectionNotes[selectedNoteIndex];
                    if (note.length < 3) note.resize(3);
                    note[2] = Std.parseFloat(fieldBuffer);
                    markChartChanged();
                }
            case "eventName":
                if (eventValid && fieldBuffer.length > 0)
                { events[curEventGroupIdx].events[curEventSubIdx].name = fieldBuffer; markChartChanged(); }
            case "eventV1":
                if (eventValid) { events[curEventGroupIdx].events[curEventSubIdx].v1 = fieldBuffer; markChartChanged(); }
            case "eventV2":
                if (eventValid) { events[curEventGroupIdx].events[curEventSubIdx].v2 = fieldBuffer; markChartChanged(); }
            case "eventTime":
                if (eventValid) { setSelectedEventTime(Std.parseFloat(fieldBuffer)); markChartChanged(); }
        }
        editingField = null;
        redrawNotes();
        redrawEvents();
        refreshAll();
    }

    function buildSongData():SwagSong
    {
        var eventsRaw:Array<Dynamic> = [];
        for (group in events)
        {
            var evArr:Array<Dynamic> = [];
            for (ev in group.events) evArr.push([ev.name, ev.v1, ev.v2]);
            eventsRaw.push([group.time, evArr]);
        }

        var data:SwagSong = {
            song: songName,
            notes: sections,
            bpm: bpm,
            needsVoices: needsVoices,
            speed: speed,
            player1: player1,
            player2: player2,
            gfVersion: gfVersion,
            stage: stage,
            mania: mania,
            events: eventsRaw
        };
        Reflect.setField(data, "offset", songOffset);
        data.arrowSkin = arrowSkin;
        data.splashSkin = splashSkin;
        return data;
    }

    function buildPlaytestSongData():Dynamic
    {
        var data:Dynamic = buildSongData();
        if (loadedDocument == null) return data;
        try
        {
            var root:Dynamic = Json.parse(loadedDocument);
            var original:Dynamic = Std.isOfType(root.song, String) ? root : root.song;
            if (original == null || !Reflect.isObject(original)) return data;
            var complete:Dynamic = Json.parse(Json.stringify(original));
            for (key in Reflect.fields(data)) Reflect.setField(complete, key, Reflect.field(data, key));
            var chartFormat:Dynamic = Reflect.field(complete, "format");
            if (chartFormat == null) chartFormat = Reflect.field(root, "format");
            if (chartFormat != null && StringTools.startsWith(Std.string(chartFormat), "psych_v1"))
            {
                Reflect.setField(complete, "format", chartFormat);
                Song.convertAbsoluteSidesToRelative(cast Reflect.field(complete, "notes"), Std.int(Reflect.field(complete, "mania")));
            }
            return complete;
        }
        catch (e:Dynamic) { trace('[ChartingState] No se pudieron copiar metadatos al playtest: $e'); }
        return data;
    }

    function setGlobalBpm(value:Float):Void
    {
        if (!Math.isFinite(value) || value <= 0 || bpm == value) return;
        var noteAnchors:Array<{note:Array<Dynamic>, step:Float, endStep:Float}> = [];
        for (section in sections)
            for (raw in section.sectionNotes)
            {
                var note:Array<Dynamic> = cast raw;
                var time:Float = note[0];
                noteAnchors.push({note:note, step:stepAt(time), endStep:stepAt(time + (note.length > 2 && note[2] != null ? note[2] : 0))});
            }
        var eventAnchors:Array<{group:Dynamic, step:Float}> = [];
        for (group in events) eventAnchors.push({group:group, step:stepAt(group.time)});
        bpm = value;
        rebuildSectionCache();
        for (anchor in noteAnchors)
        {
            var time = msAt(anchor.step);
            anchor.note[0] = time;
            if (anchor.note.length > 2) anchor.note[2] = msAt(anchor.endStep) - time;
        }
        for (anchor in eventAnchors) anchor.group.time = msAt(anchor.step);
        events.sort(function(a, b) return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
    }

    function setSelectedNoteTime(time:Float):Void
    {
        var source = sections[curSection];
        var note:Array<Dynamic> = cast source.sectionNotes[selectedNoteIndex];
        var oldTime:Float = note[0];
        var oldStep = stepAt(oldTime);
        var sustainSteps = stepAt(oldTime + (note.length > 2 && note[2] != null ? note[2] : 0)) - oldStep;
        var rawData = Std.int(note[1]);
        var wasPlayer = ((rawData % totalCols()) < mania) == source.mustHitSection;
        var newStep = stepAt(time);
        source.sectionNotes.splice(selectedNoteIndex, 1);
        var targetIndex = sectionAtStep(newStep);
        note[0] = time;
        if (rawData >= 0 && rawData < totalCols())
        {
            var sideA = wasPlayer == sections[targetIndex].mustHitSection;
            note[1] = (rawData % mania) + (sideA ? 0 : mania);
        }
        if (note.length > 2) note[2] = msAt(newStep + sustainSteps) - time;
        sections[targetIndex].sectionNotes.push(note);
        sections[targetIndex].sectionNotes.sort(function(a, b) return a[0] < b[0] ? -1 : (a[0] > b[0] ? 1 : 0));
        curSection = targetIndex;
        selectedNoteIndex = sections[targetIndex].sectionNotes.indexOf(note);
        pickedNotes = [note];
    }

    function setSelectedEventTime(time:Float):Void
    {
        var group = events[curEventGroupIdx];
        group.time = time;
        var i = 0;
        while (i < events.length)
        {
            var other = events[i];
            if (other != group && Math.abs(other.time - time) < 1)
            {
                for (ev in other.events) group.events.push(ev);
                events.splice(i, 1);
                if (i < curEventGroupIdx) curEventGroupIdx--;
            }
            else i++;
        }
        events.sort(function(a, b) return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
        curEventGroupIdx = events.indexOf(group);
    }

    function sectionTiming(length:Bool):Void
    {
        var sec = sections[curSection];
        var initial = length ? sectionSteps(sec) / 4 : 15000 / safeStepMs();
        var panel = new EditorQuickPanel(length ? "Duración de la sección" : "BPM de la sección");
        panel.setSaveStyle(length ? "Pulsos por sección (1 a 16)." : "0 para heredar el tempo anterior.");
        panel.setInputField(Std.string(initial), function(text) {
            var v = Std.parseFloat(text);
            pushUndo();
            var anchors = [];
            for (s in 0...sections.length)
                for (raw in sections[s].sectionNotes)
                {
                    var n:Array<Dynamic> = cast raw;
                    var t:Float = n[0];
                    anchors.push({note:n, section:s, offset:stepAt(t)-secStarts[s], sustain:stepAt(t + (n[2] == null ? 0 : n[2]))-stepAt(t)});
                }
            var eventAnchors = [for (e in events) {section:sectionAtStep(stepAt(e.time)), step:stepAt(e.time)}];
            for (a in eventAnchors) a.step -= secStarts[a.section];
            if (length) { Reflect.setField(sec, "sectionBeats", v); sec.lengthInSteps = Math.round(v * 4); }
            else { sec.changeBPM = v > 0; sec.bpm = v; }
            rebuildSectionCache();
            for (a in anchors)
            {
                var step = secStarts[a.section] + a.offset;
                a.note[0] = msAt(step);
                a.note[2] = msAt(step + a.sustain) - msAt(step);
            }
            for (i in 0...events.length) events[i].time = msAt(secStarts[eventAnchors[i].section] + eventAnchors[i].step);
            redrawNotes(); redrawEvents(); refreshAll(); markChartChanged();
        }, function(text) {
            var v = Std.parseFloat(text);
            if (!Math.isFinite(v) || v < 0 || (length && (v < 1 || v > 16 || v * 4 != Math.round(v * 4)))) return "Valor inválido.";
            if (length && v * 4 < sectionSteps(sec))
            {
                var limit = msAt(secStarts[curSection] + v * 4);
                for (n in sec.sectionNotes) if (n[0] >= limit) return "Mueve las notas antes de acortar la sección.";
                for (e in events) if (sectionIndexAt(e.time) == curSection && e.time >= limit) return "Mueve los eventos antes de acortar.";
            }
            return null;
        });
        openChartPanel(panel);
    }

    var selectionClip:Array<Array<Dynamic>> = [];
    var pickedNotes:Array<Array<Dynamic>> = [];
    function editSelection(dx:Int, dy:Int, erase:Bool):Void
    {
        var batch = [];
        for (sec in sections)
            for (raw in sec.sectionNotes)
            {
                var n:Array<Dynamic> = cast raw;
                if (!pickedNotes.contains(n)) continue;
                var step = stepAt(n[0]) + dy * snapUnitSteps();
                var lane = Std.int(n[1]) + dx;
                if (!erase && (step < 0 || step >= totalSteps() || lane < 0 || lane >= totalCols())) return;
                batch.push({note:n, owner:sec, step:step, lane:lane, sustain:stepAt(n[0] + (n[2] == null ? 0 : n[2])) - stepAt(n[0])});
            }
        if (batch.length == 0 || (!erase && dx == 0 && dy == 0)) return;
        pushUndo();
        for (item in batch) item.owner.sectionNotes.remove(item.note);
        if (!erase)
            for (item in batch)
            {
                item.note[0] = msAt(item.step);
                item.note[1] = performerLane(performerLane(item.lane, item.owner.mustHitSection), sections[sectionAtStep(item.step)].mustHitSection);
                item.note[2] = msAt(item.step + item.sustain) - msAt(item.step);
                sections[sectionAtStep(item.step)].sectionNotes.push(item.note);
            }
        else pickedNotes = [];
        selectedNoteIndex = -1;
        redrawNotes(); refreshAll(); markChartChanged();
    }

    var toolbar:Array<PsychUIButton> = [];
    var waveGroup:FlxTypedGroup<FlxSprite>;
    var wavePool:Array<FlxSprite> = [];
    var peaks:Array<Float> = [];
    var showWave:Bool = false;
    var metro:Bool = false;
    var rate:Float = 1;

    function cacheWave():Void
    {
        #if desktop
        var buf:flixel.addons.display.waveform.FlxWaveformBuffer = null;
        try
        {
            buf = flixel.addons.display.waveform.FlxWaveformBuffer.fromFlxSound(instMusic);
            if (buf == null) return;
            var samples = buf.getChannelData(0);
            if (samples != null && buf.sampleRate > 0)
            {
                var span = buf.sampleRate / 100.0;
                var count = Math.ceil(samples.length / span);
                for (i in 0...count)
                {
                    var peak = 0.0;
                    for (j in Std.int(i * span)...Std.int(Math.min(samples.length, (i + 1) * span)))
                        peak = Math.max(peak, Math.abs(samples[j]));
                    peaks.push(Math.min(1, peak));
                }
            }
        }
        catch (e:Dynamic) { peaks = []; trace('[ChartingState] Forma de onda: $e'); }
        if (buf != null) buf.destroy();
        #end
    }

    function drawWaveform(width:Float):Void
    {
        var used = 0;
        if (showWave && peaks.length > 0)
        {
            var y = gridY;
            while (y + 4 <= gridY + gridH)
            {
                var bin = Std.int(Math.floor(Math.max(0, msAt(yToStep(y)) - songOffset) / 10));
                if (bin >= 0 && bin < peaks.length && peaks[bin] > 0)
                {
                    var bar = getPixel(wavePool, waveGroup, used++);
                    var w = Math.max(1, peaks[bin] * width);
                    sizePixel(bar, w, 3);
                    bar.setPosition(gridX + (width - w) / 2, y);
                    bar.color = ChartEditorTheme.COL_ACCENT;
                    bar.alpha = 0.3;
                }
                y += 4;
            }
        }
        hideSprites(wavePool, used);
    }

    function applyRate():Void
    {
        #if FLX_PITCH
        if (instMusic != null)
        {
            instMusic.pitch = rate;
            // Refresh the channel gain after pitch changes and channel recreation.
            instMusic.volume = instMusic.volume;
        }
        for (v in vocalTracks) if (v != null) v.pitch = rate;
        applyVocalsVolume();
        #end
    }

    var audition:Bool = false;
    var auditionStart:Float = 0;
    var auditionHits:Int = 0;
    var auditionPlayed:Array<Array<Dynamic>> = [];

    function startAudition():Void
    {
        if (mania > 9)
        {
            showStatus("La prueba de teclas integrada admite hasta 9K; 10K–16K requieren binds de un mod.", true);
            return;
        }
        if (instMusic == null) loadAudio();
        if (instMusic == null) return;
        if (isPlaying) toggleAudio();
        auditionStart = viewStepTarget;
        auditionHits = 0;
        auditionPlayed = [];
        toggleAudio();
        audition = isPlaying;
    }

    function updateAudition():Void
    {
        updatePlayheadFromAudio();
        if (!isPlaying || FlxG.keys.justPressed.ESCAPE)
        {
            if (isPlaying) toggleAudio();
            audition = false;
            viewStep = viewStepTarget = auditionStart;
            syncSectionToLine();
            auditionPlayed = [];
            refreshAll();
            showStatus('Fin de la prueba: $auditionHits aciertos', false);
            return;
        }
        for (lane in 0...mania)
        {
            var binds = mania == 4 ? chimera.backend.ClientPrefs.keyBinds["note_" + chimera.objects.Note.directionArray[lane]]
                : chimera.backend.ClientPrefs.getMultikeyBind(mania, lane);
            if (binds == null || !FlxG.keys.anyJustPressed(binds)) continue;
            var nearest:Array<Dynamic> = null;
            var distance = 150.0;
            var chartTime = instMusic.time + songOffset;
            var from = sectionAtStep(stepAt(chartTime - distance));
            var to = sectionAtStep(stepAt(chartTime + distance));
            for (s in from...(to + 1))
                for (raw in sections[s].sectionNotes)
                {
                    var n:Array<Dynamic> = cast raw;
                    var col = Std.int(n[1]);
                    if ((col < mania) != sections[s].mustHitSection || col % mania != lane || auditionPlayed.contains(n)) continue;
                    var delta = Math.abs(n[0] - chartTime);
                    if (delta <= distance) { nearest = n; distance = delta; }
                }
            if (nearest != null)
            {
                auditionPlayed.push(nearest);
                auditionHits++;
                showStatus('Acierto · ${Math.round(distance)} ms · $auditionHits', false);
            }
        }
    }

    function persistRecovery(status:String):Bool
    {
        try {
            var data={state:snapshotState(),song:Json.stringify(buildPlaytestSongData()),document:loadedDocument,
                path:chartSavePath!=null ? FileSystem.absolutePath(chartSavePath) : null,mod:chartModDir,diff:selectedDifficulty,
                status:status,updated:Date.now().toString(),mode:"charting",zoom:zoomIndex,snap:snapDivision,
                step:viewStepTarget,rate:rate};
            ChartRecoveryStore.write(recoveryId,data);
            recoveryPending=false;recoveryElapsed=0;return true;
        } catch(e:Dynamic) {
            recoveryElapsed=0;autosavePending=false;
            showStatus('No se pudo proteger el borrador: $e',true);return false;
        }
    }

    function openRecoveryPanel(page:Int=0):Void
    {
        try {
            var files=ChartRecoveryStore.list();
            if(files.length==0) {showStatus("No hay copias de recuperación.",false);return;}
            var panel=new EditorQuickPanel("Recuperación de Charting");
            panel.setSaveStyle('Página ${page+1}/${Math.ceil(files.length/4)} · restaurar no sobrescribe el chart');
            for(i in page*4...Std.int(Math.min(files.length,page*4+4))) {
                var path=files[i];
                try {
                    var record=ChartRecoveryStore.read(path);var song:Dynamic=Json.parse(record.song);
                    var label=record.status=="saved" ? "Guardado" : record.status=="discarded" ? "Descartado" : record.mode=="charting-preview" ? "Toma grabada" : "Borrador";
                    panel.addDetailButton(Std.string(song.song)+" / "+Std.string(record.diff),
                        Std.string(record.updated)+" / "+label+" / "+Std.string(record.mod),ChartEditorTheme.COL_TEXT,
                        function() {closeSubState();requestDestructiveAction(function() recoverDraft(path),"recuperar otro borrador");});
                } catch(e:Dynamic) {panel.addInfo("Copia ilegible: "+haxe.io.Path.withoutDirectory(path));}
            }
            if(page>0) panel.addButton("Anterior",ChartEditorTheme.COL_ACCENT,function() {closeSubState();openRecoveryPanel(page-1);});
            if((page+1)*4<files.length) panel.addButton("Siguiente",ChartEditorTheme.COL_ACCENT,function() {closeSubState();openRecoveryPanel(page+1);});
            panel.addButton("Cancelar",ChartEditorTheme.COL_TEXT_DIM,function() closeSubState());openChartPanel(panel);
        } catch(e:Dynamic) showStatus('No se pudieron listar las copias: $e',true);
    }

    function recoverDraft(path:String):Void
    {
        try {
            var record=ChartRecoveryStore.read(path);
            var song:Dynamic=validateEditorSong(Json.parse(record.song));
            var state:Dynamic=Json.parse(record.state);
            if(!Std.isOfType(state.s,Array) || !Std.isOfType(state.e,Array) || state.s.length==0) throw "Estado de editor inválido.";
            for(key in ["m","b","sp","c","o"]) {
                var value:Dynamic=Reflect.field(state,key);
                if(!Std.isOfType(value,Int) && !Std.isOfType(value,Float)) throw "Número de estado inválido: "+key;
                chartNumber(value,key);
            }
            for(key in ["n","p1","p2","gf","st","aSkin","sSkin"])
                if(!Std.isOfType(Reflect.field(state,key),String)) throw "Texto de estado inválido: "+key;
            // Validate the exact state that will be restored, not only its playable counterpart.
            var check:Dynamic=Json.parse(record.song);check.notes=state.s;check.bpm=state.b;check.speed=state.sp;check.mania=state.m;
            check.song=state.n;check.offset=state.o;check.player1=state.p1;check.player2=state.p2;
            check.gfVersion=state.gf;check.stage=state.st;check.arrowSkin=state.aSkin;check.splashSkin=state.sSkin;
            if(!Std.isOfType(state.v,Bool)) throw "needsVoices inválido.";
            chartNumber(state.c,"Sección");
            if(record.mod!=null && !Std.isOfType(record.mod,String)) throw "Mod inválido.";
            if(record.diff!=null && !Std.isOfType(record.diff,String)) throw "Dificultad inválida.";
            validateEditorSong(check);
            record.state=Json.stringify(state);
            if(record.document!=null) validateEditorSong(Json.parse(record.document));
            if(record.path!=null && !Std.isOfType(record.path,String)) throw "Destino inválido.";
            for(group in (cast state.e:Array<Dynamic>)) {
                if(!Std.isOfType(group.time,Int) && !Std.isOfType(group.time,Float)) throw "Tiempo de evento inválido.";
                chartNumber(group.time,"Tiempo de evento");if(!Std.isOfType(group.events,Array)) throw "Eventos de borrador inválidos.";
                for(event in (cast group.events:Array<Dynamic>))
                    for(key in ["name","v1","v2"]) if(!Std.isOfType(Reflect.field(event,key),String)) throw "Evento de borrador inválido.";
            }
            var recoveredZoom=record.zoom!=null ? Std.int(chartNumber(record.zoom,"Zoom")) : zoomIndex;
            var recoveredSnap=record.snap!=null ? Std.int(chartNumber(record.snap,"Snap")) : snapDivision;
            var recoveredStep=record.step!=null ? chartNumber(record.step,"Vista") : 0.0;
            var recoveredRate=record.rate!=null ? chartNumber(record.rate,"Velocidad de escucha") : 1.0;
            if(recoveredZoom<0 || recoveredZoom>=ZOOM_LEVELS.length || recoveredSnap<1 || recoveredSnap>48 || recoveredRate<.25 || recoveredRate>2) throw "Vista del borrador inválida.";
            stopAudio();editingField=null;PsychUIInputText.focusOn=null;
            zoomIndex=recoveredZoom;snapDivision=recoveredSnap;rate=recoveredRate;
            loadedDocument=record.document;chartSavePath=record.path;chartModDir=record.mod;
            selectedDifficulty=record.diff!=null ? record.diff : "normal";
            restoreState(record.state);undoStack=[];redoStack=[];
            viewStep=viewStepTarget=Math.max(0,recoveredStep);
            recoveryElapsed=0;
            recoveryId=ChartRecoveryStore.newId();isDirty=true;recoveryPending=true;
            autosaveChangeCount=0;autosavePending=false;
            loadAudio();persistRecovery("draft");
            showStatus("Borrador recuperado. Revisa el destino y guarda cuando termines.",false);
        } catch(e:Dynamic) showStatus('No se pudo recuperar: $e',true);
    }

    static var draft:Dynamic;
    static var activeTake:ChartingTake;
    static var recordPlayer:Bool=true;
    static var recordLatency:Float=0;
    static var recordAlignNotes:Bool=true;

    function previewModeMenu():Void
    {
        var panel=new EditorQuickPanel("Modo de Preview");
        panel.setSaveStyle("Prueba el chart o graba una toma editable con tus teclas.");
        panel.addDetailButton("Preview","Jugar el chart sin agregar notas",ChartEditorTheme.COL_ACCENT,function() {closeSubState();launchPlaytest();});
        panel.addDetailButton("Charting-Preview","Grabar notas y sostenidas en gameplay",ChartEditorTheme.COL_OK,function() {closeSubState();recordingMenu();});
        panel.addDetailButton("Preview Modchart","Abrir o crear un modchart y editarlo en gameplay",ChartEditorTheme.COL_ACCENT,function() {closeSubState();modchartMenu();});
        panel.addButton("Cancelar",ChartEditorTheme.COL_TEXT_DIM,function() closeSubState());openChartPanel(panel);
    }

    function modchartMenu():Void
    {
        var panel=new EditorQuickPanel("Preview Modchart");
        panel.setSaveStyle("La línea de tiempo Lua guarda un modchart por canción. El editor XML conserva su flujo de exportación.");
        if(chimera.states.editors.modchart.ModchartPreviewSession.hasPersistedVisualFor(chartModDir, songName))
            panel.addDetailButton("Continuar línea de tiempo Lua","Retoma los cambios en memoria",ChartEditorTheme.COL_OK,function() {closeSubState();launchPlaytest(false,chimera.states.editors.modchart.ModchartPreviewSession.MODE_LUA_CONTINUE);});
        panel.addDetailButton("Abrir línea de tiempo Lua","Abre los bloques guardados o empieza desde el chart actual",ChartEditorTheme.COL_ACCENT,function() {closeSubState();launchPlaytest(false,chimera.states.editors.modchart.ModchartPreviewSession.MODE_LUA);});
        if(chimera.states.editors.modchart.ModchartPreviewSession.hasPersistedFor(songName,selectedDifficulty))
            panel.addDetailButton("Continuar documento en memoria","Retoma el documento de la sesión anterior",ChartEditorTheme.COL_OK,function() {closeSubState();launchPlaytest(false,chimera.states.editors.modchart.ModchartPreviewSession.MODE_CONTINUE);});
        panel.addDetailButton("Abrir modchart de esta dificultad","Carga el XML del mod en memoria sin modificarlo",ChartEditorTheme.COL_ACCENT,function() {closeSubState();launchPlaytest(false,chimera.states.editors.modchart.ModchartPreviewSession.MODE_OPEN);});
        panel.addDetailButton("Crear desde el chart actual","Esqueleto con tempo, secciones y pistas vacías",ChartEditorTheme.COL_OK,function() {closeSubState();launchPlaytest(false,chimera.states.editors.modchart.ModchartPreviewSession.MODE_CHART);});
        panel.addButton("Cancelar",ChartEditorTheme.COL_TEXT_DIM,function() closeSubState());openChartPanel(panel);
    }

    function recordingMenu():Void
    {
        var panel=new EditorQuickPanel("Charting-Preview");
        panel.setSaveStyle('Añadir toma · ${recordPlayer ? "Jugador" : "Oponente"} · ${rate}x');
        panel.addDetailButton("Alineación de flechas",recordAlignNotes ? "Rejilla 1/${snapDivision*4}" : "Libre · conserva el tiempo capturado",ChartEditorTheme.COL_ACCENT,function() {closeSubState();recordAlignNotes=!recordAlignNotes;recordingMenu();});
        panel.addDetailButton("Lado a grabar",recordPlayer ? "Jugador / BF" : "Oponente / Dad",ChartEditorTheme.COL_ACCENT,function() {closeSubState();recordPlayer=!recordPlayer;recordingMenu();});
        panel.addDetailButton("Velocidad",'${rate}x · también ajustable durante la toma',ChartEditorTheme.COL_ACCENT,function() {closeSubState();recordingSpeedMenu();});
        panel.addDetailButton("Compensación de entrada",'${recordLatency} ms reales; positivo adelanta la nota',ChartEditorTheme.COL_ACCENT,function() {
            closeSubState();var input=new EditorQuickPanel("Compensación de captura");
            input.setInputField(Std.string(recordLatency),function(value) {recordLatency=Std.parseFloat(value);recordingMenu();},function(value) {
                var n=Std.parseFloat(value);return Math.isFinite(n) && n>=-500 && n<=500 ? null : "Usa de -500 a 500 ms.";
            });openChartPanel(input);
        });
        panel.addDetailButton("Iniciar toma","Desde el inicio; añade notas sin borrar las existentes. ESC: volver.",ChartEditorTheme.COL_OK,function() {closeSubState();launchPlaytest(true);});
        panel.addButton("Cancelar",ChartEditorTheme.COL_TEXT_DIM,function() closeSubState());openChartPanel(panel);
    }

    function recordingSpeedMenu():Void
    {
        var panel=new EditorQuickPanel("Velocidad de Charting-Preview");
        for(value in ChartingTake.RATES) {
            var chosen=value;
            #if FLX_PITCH
            panel.addButton(Std.string(chosen)+"x",ChartEditorTheme.COL_ACCENT,function() {closeSubState();rate=chosen;applyRate();recordingMenu();});
            #else
            if(chosen==1) panel.addButton("1x",ChartEditorTheme.COL_ACCENT,function() {closeSubState();rate=1;recordingMenu();});
            #end
        }
        panel.addButton("Volver",ChartEditorTheme.COL_TEXT_DIM,function() {closeSubState();recordingMenu();});openChartPanel(panel);
    }

    static function commitTake():Void
    {
        var take=activeTake;activeTake=null;if(take==null) return;
        take.finish();
        if(draft!=null) {
            draft.rate=take.currentRate;
            if(take.count>0) {
                draft.undo.push(draft.state);draft.redo=[];
                for(section in (cast take.editorState.s:Array<Dynamic>))
                    (cast section.sectionNotes:Array<Array<Dynamic>>).sort(function(a,b) return a[0]<b[0] ? -1 : a[0]>b[0] ? 1 : 0);
                draft.state=Json.stringify(take.editorState);draft.song=Json.stringify(take.song);
                draft.dirty=true;draft.changes=15;
            }
        }
    }

    function launchPlaytest(recording:Bool=false,modchartMode:Int=-1):Void
    {
        if (exiting) return;
        if (instMusic == null) loadAudio();
        if (instMusic == null) return;
        if(isDirty && !persistRecovery("draft")) return;
        if(recording) {
            if(mania<4 || mania>9) {showStatus("Charting-Preview admite las teclas configuradas de 4K a 9K.",true);return;}
            var assigned=0;
            for(lane in 0...mania) {
                var binds=mania==4 ? ClientPrefs.keyBinds["note_"+chimera.objects.Note.directionArray[lane]] : ClientPrefs.getMultikeyBind(mania,lane);
                if(binds!=null && binds.filter(function(key) return key!=flixel.input.keyboard.FlxKey.NONE && key!=flixel.input.keyboard.FlxKey.ESCAPE).length>0) assigned++;
            }
            if(assigned!=mania) {showStatus("Configura las teclas de todas las columnas antes de grabar.",true);return;}
        }
        var song = buildPlaytestSongData();
        draft = {song:Json.stringify(song), state:snapshotState(), undo:undoStack.copy(), redo:redoStack.copy(),
            document:loadedDocument, path:chartSavePath, mod:chartModDir, diff:selectedDifficulty, changes:autosaveChangeCount, dirty:isDirty,
            recoveryId:recoveryId, offset:chimera.backend.Conductor.offset, step:viewStepTarget,
            rate:rate, wave:showWave, metro:metro, zoom:zoomIndex, snap:snapDivision,
            previousSong:chimera.states.PlayState.SONG, previousStory:chimera.states.PlayState.isStoryMode,
            previousDiff:chimera.states.PlayState.storyDifficulty, previousName:chimera.states.PlayState.difficultyName,
            previousMod:chimera.backend.ModContext.activeModDir};
        if(recording) {activeTake=new ChartingTake(draft,rate,recordPlayer,recordLatency,recordAlignNotes);chimera.states.PlayState.editorRecorder=activeTake;}
        chimera.states.PlayState.modchartSession = modchartMode>=0 ? new chimera.states.editors.modchart.ModchartPreviewSession(modchartMode) : null;
        exiting = true;
        stopAudio();
        chimera.states.PlayState.editorReturn = returnFromPlaytest;
        chimera.states.PlayState.isStoryMode = false;
        chimera.states.PlayState.storyDifficulty = chimera.backend.CoolUtil.difficultyToInt(selectedDifficulty);
        chimera.states.PlayState.difficultyName = selectedDifficulty;
        chimera.backend.Conductor.offset = songOffset;
        chimera.states.LoadingState.loadAndSwitch(cast Json.parse(draft.song), chartModDir);
    }

    static function returnFromPlaytest():Void
    {
        commitTake();
        FlxG.switchState(() -> new ChartingState());
    }

    function resumeDraft():Void
    {
        var saved = draft;
        draft = null;
        if(saved.recoveryId!=null) recoveryId=saved.recoveryId;
        var song:SwagSong = cast Json.parse(saved.song);
        songName = song.song;
        player1 = song.player1;
        player2 = song.player2;
        gfVersion = song.gfVersion;
        stage = song.stage;
        needsVoices = song.needsVoices;
        songOffset = Reflect.field(song, "offset") != null ? Reflect.field(song, "offset") : saved.offset;
        arrowSkin = song.arrowSkin != null ? song.arrowSkin : "";
        splashSkin = song.splashSkin != null ? song.splashSkin : "";
        restoreState(saved.state);
        undoStack = saved.undo;
        redoStack = saved.redo;
        chartSavePath = saved.path;
        chartModDir = saved.mod;
        loadedDocument = saved.document;
        selectedDifficulty = saved.diff;
        autosaveChangeCount = saved.changes;
        autosavePending = false;
        isDirty = saved.dirty;
        trimHistory();
        recoveryPending=isDirty;
        zoomIndex = saved.zoom;
        snapDivision = saved.snap;
        viewStep = viewStepTarget = saved.step;
        lastSeenSection = lineSection = curSection;
        rate = saved.rate;
        metro = saved.metro;
        showWave = saved.wave;
        chimera.states.PlayState.SONG = saved.previousSong;
        chimera.states.PlayState.isStoryMode = saved.previousStory;
        chimera.states.PlayState.storyDifficulty = saved.previousDiff;
        chimera.states.PlayState.difficultyName = saved.previousName;
        chimera.backend.ModContext.setActive(saved.previousMod);
        chimera.backend.Conductor.offset = saved.offset;
        loadAudio();
        refreshAll();
        if(isDirty) persistRecovery("draft");
    }

    function chartTools():Void
    {
        var panel = new EditorQuickPanel("Herramientas del chart");
        panel.setSaveStyle('Sección ${curSection + 1}  ·  ${pickedNotes.length} notas seleccionadas');
        panel.addDetailButton("Archivo", "Abrir, guardar o elegir otra dificultad", ChartEditorTheme.COL_ACCENT, function() { closeSubState(); fileMenu(); });
        panel.addDetailButton("Sección", "Tempo y duración en pulsos", ChartEditorTheme.COL_ACCENT, function() { closeSubState(); sectionMenu(); });
        panel.addDetailButton("Metadatos de canción", "Personajes, stage, skins y offset", ChartEditorTheme.COL_ACCENT, function() { closeSubState(); songMetadataMenu(); });
        panel.addDetailButton("Audio", "Escucha, metrónomo y forma de onda", ChartEditorTheme.COL_ACCENT, function() { closeSubState(); audioMenu(); });
        panel.addDetailButton("Ensayar desde la línea", "Toca las notas con tus controles. Esc vuelve a la edición.", ChartEditorTheme.COL_OK, function() { closeSubState(); startAudition(); });
        panel.addDetailButton("Preview / Charting-Preview", "Probar o grabar una toma en gameplay", ChartEditorTheme.COL_OK, function() { closeSubState(); previewModeMenu(); });
        openChartPanel(panel);
    }

    function fileMenu():Void
    {
        var panel = new EditorQuickPanel("Archivo del chart");
        panel.setSaveStyle(chartSavePath != null ? chartSavePath : "Todavía no guardado");
        panel.addDetailButton("Abrir chart", "Mods instalados, assets y charts_export / Ctrl+O", ChartEditorTheme.COL_ACCENT, function() { closeSubState(); openLoadChartPanel(); });
        panel.addDetailButton("Guardar", "Actualizar el archivo actual / Ctrl+S", ChartEditorTheme.COL_OK, function() { closeSubState(); saveChart(); });
        panel.addDetailButton("Guardar como / dificultad", "Elegir Normal, Easy, Hard o un nombre propio / Ctrl+Shift+S", ChartEditorTheme.COL_ACCENT, function() { closeSubState(); openDifficultySavePanel(); });
        panel.addDetailButton("Recuperar borrador", "Copias persistentes fuera de bin", ChartEditorTheme.COL_OK, function() {closeSubState();openRecoveryPanel();});
        panel.addButton("Volver", ChartEditorTheme.COL_TEXT_DIM, function() { closeSubState(); chartTools(); });
        openChartPanel(panel);
    }

    function songMetadataMenu():Void
    {
        var panel = new EditorQuickPanel("Metadatos de canción");
        panel.setSaveStyle("Estos valores se guardan en el JSON y se envían al Playtest.");
        panel.addDetailButton("Jugador", player1, ChartEditorTheme.COL_ACCENT, function() { closeSubState(); startEditField("player1"); });
        panel.addDetailButton("Oponente", player2, ChartEditorTheme.COL_ACCENT, function() { closeSubState(); startEditField("player2"); });
        panel.addDetailButton("Girlfriend", gfVersion, ChartEditorTheme.COL_ACCENT, function() { closeSubState(); startEditField("gfVersion"); });
        panel.addDetailButton("Stage", stage, ChartEditorTheme.COL_ACCENT, function() { closeSubState(); startEditField("stage"); });
        panel.addDetailButton("Offset de audio", '${songOffset} ms', ChartEditorTheme.COL_ACCENT, function() { closeSubState(); startEditField("songOffset"); });
        panel.addDetailButton("Arrow skin", arrowSkin.length > 0 ? arrowSkin : "Predeterminada", ChartEditorTheme.COL_ACCENT, function() { closeSubState(); startEditField("arrowSkin"); });
        panel.addDetailButton("Splash skin", splashSkin.length > 0 ? splashSkin : "Predeterminada", ChartEditorTheme.COL_ACCENT, function() { closeSubState(); startEditField("splashSkin"); });
        panel.addButton("Volver", ChartEditorTheme.COL_TEXT_DIM, function() { closeSubState(); chartTools(); });
        openChartPanel(panel);
    }

    function setSectionFocus(player:Bool):Void
    {
        var section = sections[curSection];
        if (section.mustHitSection == player) return;
        pushUndo();
        // Psych 1.0 stores performer lanes absolutely; changing camera focus must not exchange singers.
        for (raw in section.sectionNotes)
        {
            var note:Array<Dynamic> = cast raw;
            note[1] = (Std.int(note[1]) + mania) % totalCols();
        }
        section.mustHitSection = player;
        redrawNotes();
        refreshAll();
        markChartChanged();
    }

    function appendSection():Void
    {
        pushUndo();
        sections.push(makeSection(!sections[curSection].mustHitSection));
        rebuildSectionCache();
        curSection = sections.length - 1;
        curEventGroupIdx = -1;
        selectedNoteIndex = -1;
        pickedNotes = [];
        redrawNotes();
        redrawEvents();
        refreshAll();
        markChartChanged();
    }

    function sectionMenu():Void
    {
        var panel = new EditorQuickPanel('Sección ${curSection + 1}');
        panel.setSaveStyle('${15000 / safeStepMs()} BPM  ·  ${sectionSteps(sections[curSection]) / 4} pulsos');
        panel.addButton("BPM de sección", ChartEditorTheme.COL_ACCENT, function() { closeSubState(); sectionTiming(false); });
        panel.addButton("Duración en pulsos", ChartEditorTheme.COL_ACCENT, function() { closeSubState(); sectionTiming(true); });
        panel.addDetailButton("Añadir sección al final", "Shift+N / Ctrl+D duplica la sección actual.", ChartEditorTheme.COL_OK, function() { closeSubState(); appendSection(); });
        panel.addButton("Volver", ChartEditorTheme.COL_TEXT_DIM, function() { closeSubState(); chartTools(); });
        openChartPanel(panel);
    }

    function hitsoundMenu():Void
    {
        var panel=new EditorQuickPanel("Golpes de notas");
        panel.setSaveStyle("0% silencia ese lado. Suenan las cabezas de notas, no las colas.");
        for(player in [true,false]) {
            var side=player;var value=side ? ChartHitsounds.playerVolume : ChartHitsounds.opponentVolume;
            panel.addDetailButton(side ? "Jugador / BF" : "Oponente / Dad",Std.int(value*100)+"%",ChartEditorTheme.COL_ACCENT,function() {
                closeSubState();var input=new EditorQuickPanel(side ? "Golpe del jugador" : "Golpe del oponente");
                input.setInputField(Std.string(Std.int(value*100)),function(text) {
                    var volume=Std.parseFloat(text)/100;
                    if(side) ChartHitsounds.playerVolume=volume;else ChartHitsounds.opponentVolume=volume;
                    hitSounds.stop();hitsoundMenu();
                },function(text) {var n=Std.parseFloat(text);return Math.isFinite(n) && n>=0 && n<=100 ? null : "Usa un volumen de 0 a 100.";});
                openChartPanel(input);
            });
        }
        panel.addButton("Volver",ChartEditorTheme.COL_TEXT_DIM,function() {closeSubState();audioMenu();});openChartPanel(panel);
    }

    function audioMenu():Void
    {
        var panel = new EditorQuickPanel("Audio del editor");
        panel.setSaveStyle('Velocidad de escucha: ${rate}x');
        panel.addDetailButton("Golpes de notas", "Volumen independiente de jugador y oponente", ChartEditorTheme.COL_OK,function() {closeSubState();hitsoundMenu();});
        panel.addButton(metro ? "Silenciar metrónomo" : "Activar metrónomo", ChartEditorTheme.COL_ACCENT, function() { closeSubState(); metro = !metro; });
        #if FLX_PITCH
        panel.addButton('Reproducción: ${rate}x', ChartEditorTheme.COL_ACCENT, function() {
            closeSubState();
            var speedPanel = new EditorQuickPanel("Velocidad de escucha");
            speedPanel.setSaveStyle("1 equivale al tempo original. El chart conserva su BPM.");
            speedPanel.setInputField(Std.string(rate), function(s) { rate = Std.parseFloat(s); applyRate(); },
                function(s) { var n = Std.parseFloat(s); return Math.isFinite(n) && n >= 0.25 && n <= 2 ? null : "Usa un valor de 0.25 a 2."; });
            openChartPanel(speedPanel);
        });
        #end
        #if desktop
        panel.addButton(showWave ? "Ocultar forma de onda" : "Mostrar forma de onda", ChartEditorTheme.COL_ACCENT, function() {
            closeSubState();
            if (instMusic == null) loadAudio();
            if (instMusic == null) return;
            if (peaks.length == 0) cacheWave();
            showWave = !showWave && peaks.length > 0;
            layoutDirty = true;
        });
        #end
        openChartPanel(panel);
    }

    function openChartPanel(panel:EditorQuickPanel):Void
    {
        if (isPlaying) toggleAudio();
        PsychUIInputText.focusOn = null;
        panel.setOpener(this);

        panel.fontOverride = uiFont;
        panel.boldText = true;
        panel.setCamera(camOverlay);
        openSubState(panel);
    }

    function openDifficultySavePanel():Void
    {
        if (pendingAfterSave != null) pendingSaveFlowOpen = true;
        var panel = new EditorQuickPanel("Guardar chart");
        panel.setSaveStyle("Elige dificultad y luego mods/ del juego o del source.");
        panel.addSeparator("DIFICULTAD");
        panel.addDetailButton("Normal", '${Song.formatToSongPath(songName)}.json', ChartEditorTheme.COL_ACCENT, function() { closeSubState(); saveWithDifficulty("normal"); });
        panel.addDetailButton("Easy", '${Song.formatToSongPath(songName)}-easy.json', ChartEditorTheme.COL_ACCENT, function() { closeSubState(); saveWithDifficulty("easy"); });
        panel.addDetailButton("Hard", '${Song.formatToSongPath(songName)}-hard.json', ChartEditorTheme.COL_ACCENT, function() { closeSubState(); saveWithDifficulty("hard"); });
        panel.addDetailButton("Personalizada", "Escribir el nombre de la dificultad", ChartEditorTheme.COL_ACCENT, function() {
            closeSubState();
            startEditField("difficulty");
            showStatus("Escribe la dificultad personalizada y confirma con ENTER.", false);
        });
        openChartPanel(panel);
    }

    function chartOwnerFolder():String
    {
        return chartModDir != null && chartModDir.length > 0 && chartModDir != "base" ? chartModDir + "/" : "";
    }

    function saveWithDifficulty(difficulty:String):Void
    {
        var targetDifficulty = difficulty == null || difficulty.trim().length == 0 ? "normal" : Song.formatToSongPath(difficulty);
        var songKey = Song.formatToSongPath(songName);
        if (songKey == null || songKey.length == 0)
        {
            showStatus("✗ Escribe el nombre de la canción antes de guardar.", true);
            return;
        }
        if (songKey == "." || songKey == ".." || targetDifficulty == "." || targetDifficulty == ".."
            || ~/[\\\/:*?"<>|]/.match(songKey) || ~/[\\\/:*?"<>|]/.match(targetDifficulty))
        {
            showStatus("Nombre de canción o dificultad inválido para un archivo.", true);
            return;
        }
        var dir = Paths.mods(chartOwnerFolder()+'data/$songKey');
        var suffix = targetDifficulty == "normal" ? "" : '-$targetDifficulty';
        chooseChartDestination('$dir/$songKey$suffix.json',targetDifficulty,true);
    }

    function chooseChartDestination(runtimePath:String,difficulty:String,confirmOverwrite:Bool):Void
    {
        if(pendingAfterSave!=null) pendingSaveFlowOpen=true;
        var runtime=FileSystem.absolutePath(runtimePath).replace("\\","/");
        var source=ChartRecoveryStore.sourceDestination(runtime);
        var panel=new EditorQuickPanel("Dónde guardar el chart");
        panel.setSaveStyle("Rutas normales del mod. Los borradores se conservan aparte.");
        panel.addDetailButton("Guardar en mods/ del juego",runtime,ChartEditorTheme.COL_ACCENT,function() {
            closeSubState();commitChartDestination(runtime,difficulty,confirmOverwrite);
        });
        if(source!=runtime) panel.addDetailButton("Guardar en mods/ del source",source,ChartEditorTheme.COL_OK,function() {
            closeSubState();commitChartDestination(source,difficulty,confirmOverwrite);
        });
        else panel.addInfo("No se detectó un source separado; mods/ del juego es el destino disponible.");
        panel.addButton("Cancelar",ChartEditorTheme.COL_TEXT_DIM,function() {
            closeSubState();pendingAfterSave=null;pendingSaveFlowOpen=false;
        });
        openChartPanel(panel);
    }

    function commitChartDestination(path:String,difficulty:String,confirmOverwrite:Bool):Void
    {
        var changed=chartSavePath==null || FileSystem.absolutePath(chartSavePath).replace("\\","/")!=path;
        function write():Void {
            selectedDifficulty=difficulty;chartSavePath=path;saveChart();
        }
        if(FileSystem.exists(path) && (confirmOverwrite || changed)) {
            var panel=new EditorQuickPanel("El chart ya existe");panel.setSaveStyle(path);
            panel.addButton("Reemplazar JSON",ChartEditorTheme.COL_WARN,function() {closeSubState();write();});
            panel.addButton("Cancelar",ChartEditorTheme.COL_TEXT_DIM,function() {
                closeSubState();pendingAfterSave=null;pendingSaveFlowOpen=false;
            });openChartPanel(panel);
        } else write();
    }

    function saveChart(autosave:Bool = false):Void
    {
        if (draggingNoteIndex >= 0 && FlxG.mouse.pressed)
        {
            showStatus("Termina de arrastrar la nota antes de guardar.", true);
            return;
        }
        try
        {
            finishSongNameEdit();
            var safeName = songName != null ? songName.trim() : "";
            if (safeName.length == 0)
            {
                pendingAfterSave = null;
                pendingSaveFlowOpen = false;
                showStatus('Escribe el nombre de la canción antes de guardar (campo 1).', true);
                return;
            }

            if (chartSavePath == null || chartSavePath.length == 0)
            {
                autosavePending = false;
                openDifficultySavePanel();
                return;
            }
            if(!persistRecovery("draft")) throw "No se pudo proteger el borrador; revisa la carpeta de recuperación antes de guardar.";
            var data:Dynamic = buildSongData();
            if (loadedDocument != null)
            {
                var root:Dynamic = Json.parse(loadedDocument);
                var target:Dynamic = Std.isOfType(root.song, String) ? root : root.song;
                var format:Dynamic = Reflect.field(target, "format");
                if (format == null) format = Reflect.field(root, "format");
                if (format != null && Std.string(format).startsWith("psych_v1"))
                {
                    data.notes = Json.parse(Json.stringify(sections));
                    Song.convertAbsoluteSidesToRelative(data.notes, mania);
                }
                for (key in Reflect.fields(data)) Reflect.setField(target, key, Reflect.field(data, key));
                data = root;
            }
            for (dir in [Paths.mods(), Paths.mods("data"), haxe.io.Path.directory(chartSavePath)])
                if (!FileSystem.exists(dir)) FileSystem.createDirectory(dir);
            validateEditorSong(Json.parse(Json.stringify(data)));
            ChartRecoveryStore.backupOriginal(chartSavePath);
            ChartRecoveryStore.atomicWrite(chartSavePath, Json.stringify(data, null, "\t"));
            chimera.backend.Song.invalidateAvailableInfoCache();
            loadedDocument = Json.stringify(data);
            autosaveChangeCount = 0;
            autosavePending = false;
            isDirty = false;
            recoveryPending=false;
            var checkpointSaved=persistRecovery("saved");
            var saveVerb = autosave ? "Autoguardado" : "Guardado";
            showStatus('✓ $saveVerb en $chartSavePath — ${sections.length} secciones, ${events.length} eventos', false);
            if(!checkpointSaved) showStatus("Chart guardado; falló actualizar la copia de recuperación.",true);
            var continuation = pendingAfterSave;
            pendingAfterSave = null;
            pendingSaveFlowOpen = false;
            if (continuation != null) continuation();
        }
        catch (e:Dynamic)
        {
            pendingAfterSave = null;
            pendingSaveFlowOpen = false;
            showStatus('✗ Error al guardar: $e', true);
        }
    }

    function isChartCandidate(path:String):Bool
    {
        try
        {
            var root:Dynamic = Json.parse(File.getContent(path));
            var nested:Dynamic = Reflect.field(root, "song");
            var song:Dynamic = nested != null && !Std.isOfType(nested, String) ? nested : root;
            return song != null && Reflect.isObject(song) && Std.isOfType(Reflect.field(song, "notes"), Array);
        }
        catch (e:Dynamic) return false;
    }

    function collectChartFiles(root:String, owner:String, files:Array<String>):Void
    {
        if (!FileSystem.exists(root) || !FileSystem.isDirectory(root)) return;
        for (entry in FileSystem.readDirectory(root))
        {
            var path = root + "/" + entry;
            var candidates = FileSystem.isDirectory(path) ? FileSystem.readDirectory(path) : [entry];
            var dir = FileSystem.isDirectory(path) ? path : root;
            for (file in candidates)
            {
                var full = dir + "/" + file;
                if (FileSystem.isDirectory(full) || !file.toLowerCase().endsWith(".json")) continue;
                if (files.contains(full) || !isChartCandidate(full)) continue;
                files.push(full);
                chartOwners.set(full, owner);
            }
        }
    }

    function openLoadChartPanel():Void
    {
        var files:Array<String> = [];
        chartOwners = new Map();
        try
        {
            for (mod in chimera.backend.Mods.getAllInstalledMods())
            {
                collectChartFiles(chimera.backend.Mods.getModsFolder() + mod + "/data", mod, files);
                try
                {
                    for (layer in chimera.backend.Mods.getContentLayers(mod))
                        collectChartFiles(chimera.backend.Mods.getModsFolder() + layer + "/data", mod, files);
                }
                catch (e:Dynamic) trace('[ChartingState] No se pudieron revisar las capas de "$mod": $e');
            }
            collectChartFiles(Paths.mods("data"), chartModDir, files);
            collectChartFiles("assets/data", "base", files);
            collectChartFiles("assets/shared/data", "base", files);
            collectChartFiles("charts_export", chartModDir, files);
            files.sort(Reflect.compare);
            if (files.length > 0) showChartPage(files, 0);
            else showStatus("No hay JSON de chart compatibles. Se omiten eventos y metadatos sin secciones de notas.", true);
        }
        catch (e:Dynamic) { showStatus('Error al buscar charts: $e', true); }
    }

    function showChartPage(files:Array<String>, page:Int):Void
    {
        var panel = new EditorQuickPanel("Abrir chart");
        panel.setSaveStyle('Página ${page + 1} de ${Math.ceil(files.length / 4)}');
        for (i in page * 4...Std.int(Math.min(files.length, page * 4 + 4)))
        {
            var path = files[i];
            panel.addDetailButton(haxe.io.Path.withoutDirectory(path), haxe.io.Path.directory(path), ChartEditorTheme.COL_ACCENT,
                function() { closeSubState(); loadChartFromPath(path); });
        }
        if (page > 0) panel.addButton("Anterior", ChartEditorTheme.COL_TEXT_DIM, function() { closeSubState(); showChartPage(files, page - 1); });
        if (page * 4 + 4 < files.length) panel.addButton("Siguiente", ChartEditorTheme.COL_TEXT_DIM, function() { closeSubState(); showChartPage(files, page + 1); });
        panel.addButton("Buscar canción o dificultad", ChartEditorTheme.COL_TEXT_DIM, function() { closeSubState(); searchChartFiles(files); });
        openChartPanel(panel);
    }

    function searchChartFiles(files:Array<String>):Void
    {
        var panel = new EditorQuickPanel("Buscar chart");
        panel.setSaveStyle("Escribe parte del nombre. Vacío muestra la lista completa.");
        panel.setInputField("", function(query) {
            var text = query.trim().toLowerCase();
            var matches = [for (file in files) if (file.toLowerCase().indexOf(text) >= 0) file];
            if (matches.length > 0) showChartPage(matches, 0);
            else showStatus("No hay charts que coincidan con la búsqueda.", true);
        }, function(_) return null);
        openChartPanel(panel);
    }

    static function chartNumber(value:Dynamic, label:String):Float
    {
        var number:Float;
        if (Std.isOfType(value, String))
        {
            var text = StringTools.trim(cast value);
            if (!~/^[+-]?([0-9]+(\.[0-9]*)?|\.[0-9]+)([eE][+-]?[0-9]+)?$/.match(text)) throw label + ": texto numérico inválido.";
            number = Std.parseFloat(text);
        }
        else
        {
            if (!(Std.isOfType(value, Int) || Std.isOfType(value, Float))) throw label + ": se esperaba un número.";
            number = value;
        }
        if (!Math.isFinite(number)) throw label + ": número no finito.";
        return number;
    }

    static function validateEditorSong(root:Dynamic):Dynamic
    {
        if (root == null || !Reflect.isObject(root)) throw "Documento JSON inválido.";
        var song:Dynamic = Std.isOfType(root.song, String) ? root : root.song;
        if (song == null || !Std.isOfType(song.notes, Array)) throw "JSON sin secciones de chart.";
        if (!Std.isOfType(song.song, String) || StringTools.trim(song.song).length == 0) throw "El chart no tiene nombre.";
        song.bpm = song.bpm == null ? 100.0 : chartNumber(song.bpm, "BPM");
        song.speed = song.speed == null ? 1.0 : chartNumber(song.speed, "Speed");
        song.offset = song.offset == null ? 0.0 : chartNumber(song.offset, "Offset");
        for (field in ["player1", "player2", "gfVersion", "player3", "stage", "arrowSkin", "splashSkin"])
        {
            var value:Dynamic = Reflect.field(song, field);
            if (value != null && !Std.isOfType(value, String)) throw field + ": se esperaba texto.";
        }
        if (song.bpm <= 0 || song.speed <= 0) throw "BPM y Speed deben ser mayores que cero.";
        var keys = song.mania == null ? 4.0 : chartNumber(song.mania, "Mania");
        if (keys == 0) keys = 4;
        if (keys < 1 || keys > 16 || keys != Math.floor(keys)) throw "Mania debe estar entre 1 y 16 teclas.";
        song.mania = Std.int(keys);
        var legacy:Array<Dynamic> = [];
        var hadEvents = song.events != null;
        var noteTypes = ["", "Alt Animation", "Hey!", "Hurt Note", "GF Sing", "No Animation"];
        var tempo:Float = song.bpm;
        var duration = 0.0;
        for (section in (song.notes:Array<Dynamic>))
        {
            if (section == null || !Std.isOfType(section.sectionNotes, Array)) throw "Sección sin lista de notas.";
            var steps = section.sectionBeats != null ? chartNumber(section.sectionBeats, "Pulsos de sección") * 4
                : (section.lengthInSteps != null ? chartNumber(section.lengthInSteps, "Steps de sección") : 16.0);
            if (steps <= 0 || steps > 1000000 || steps != Math.floor(steps)) throw "La sección necesita un número entero positivo de steps.";
            section.sectionBeats = steps / 4;
            section.lengthInSteps = Std.int(steps);
            section.mustHitSection = section.mustHitSection == true;
            if (section.changeBPM == true)
            {
                tempo = chartNumber(section.bpm, "BPM de sección");
                if (tempo <= 0) throw "BPM de sección inválido.";
            }
            duration += steps * 15000 / tempo;
            if (!Math.isFinite(duration)) throw "Duración de chart inválida.";
            var notes:Array<Dynamic> = [];
            for (value in (section.sectionNotes:Array<Dynamic>))
            {
                if (!Std.isOfType(value, Array) || value.length < 2) throw "Nota inválida.";
                var note:Array<Dynamic> = cast value;
                note[0] = chartNumber(note[0], "Tiempo de nota");
                var lane = chartNumber(note[1], "Columna de nota");
                if (lane != Math.floor(lane)) throw "La columna de nota debe ser entera.";
                if (lane < 0)
                {
                    if (note.length < 3) throw "Evento legacy sin nombre.";
                    if (!hadEvents) legacy.push([note[0], [[note[2], note.length > 3 ? note[3] : "", note.length > 4 ? note[4] : ""]]]);
                    continue;
                }
                if (lane >= keys * 2) throw "Nota fuera de las columnas de Mania.";
                note[1] = Std.int(lane);
                if (note.length < 3) note.push(0);
                note[2] = note[2] == null ? 0.0 : chartNumber(note[2], "Sustain");
                if (note[2] < 0) throw "Sustain negativo.";
                if (note.length < 4) note.push("");
                if (note[3] == null) note[3] = "";
                else if (Std.isOfType(note[3], Bool)) note[3] = note[3] == true ? "Alt Animation" : "";
                else if (!Std.isOfType(note[3], String))
                {
                    var type = chartNumber(note[3], "Tipo de nota");
                    if (type != Math.floor(type) || type < 0 || type >= noteTypes.length) throw "Tipo numérico de nota desconocido.";
                    note[3] = noteTypes[Std.int(type)];
                }
                notes.push(note);
            }
            section.sectionNotes = notes;
        }
        if (!hadEvents) song.events = legacy;
        if (!Std.isOfType(song.events, Array)) throw "Eventos inválidos.";
        for (value in (song.events:Array<Dynamic>))
        {
            if (!Std.isOfType(value, Array) || value.length < 2 || !Std.isOfType(value[1], Array)) throw "Grupo de eventos inválido.";
            value[0] = chartNumber(value[0], "Tiempo de evento");
            for (event in (value[1]:Array<Dynamic>))
            {
                if (!Std.isOfType(event, Array) || event.length < 1 || !Std.isOfType(event[0], String)) throw "Evento sin nombre válido.";
                for (i in 1...3)
                {
                    if (event.length <= i) event.push("");
                    else event[i] = event[i] == null ? "" : Std.string(event[i]);
                }
            }
        }
        if (song.gfVersion == null && Std.isOfType(song.player3, String)) song.gfVersion = song.player3;
        return song;
    }

    function loadChartFromPath(path:String):Void
    {
        if (isDirty)
        {
            try { validateEditorSong(Json.parse(File.getContent(path))); }
            catch (e:Dynamic) { showStatus('Error al cargar: $e', true); return; }
            requestDestructiveAction(function() loadChartFromPath(path), "reemplazar el chart actual");
            return;
        }
        try
        {


            var content = File.getContent(path);
            var raw:Dynamic = Json.parse(content);
            var rawSong:Dynamic = validateEditorSong(raw);
            var chartFormat:Dynamic = Reflect.field(rawSong, "format");
            if (chartFormat == null) chartFormat = Reflect.field(raw, "format");
            if (chartFormat != null && StringTools.startsWith(Std.string(chartFormat), "psych_v1"))
                Song.convertAbsoluteSidesToRelative(cast rawSong.notes, rawSong.mania);
            stopAudio();
            editingField = null;
            draggingNoteIndex = -1;
            dragMoved = false;
            dragUndoPushed = false;
            pickedNotes = [];
            songName = (Reflect.hasField(rawSong, "song") && rawSong.song != null) ? rawSong.song : songName;
            bpm = (Reflect.hasField(rawSong, "bpm") && rawSong.bpm != null) ? rawSong.bpm : 100;
            speed = (Reflect.hasField(rawSong, "speed") && rawSong.speed != null) ? rawSong.speed : 1;
            songOffset = (Reflect.hasField(rawSong, "offset") && rawSong.offset != null) ? rawSong.offset : 0;
            mania = (Reflect.hasField(rawSong, "mania") && rawSong.mania != null && rawSong.mania > 0) ? rawSong.mania : 4;
            needsVoices = !Reflect.hasField(rawSong, "needsVoices") || rawSong.needsVoices != false;
            player1 = (Reflect.hasField(rawSong, "player1") && rawSong.player1 != null) ? rawSong.player1 : "bf";
            player2 = (Reflect.hasField(rawSong, "player2") && rawSong.player2 != null) ? rawSong.player2 : "dad";
            gfVersion = (Reflect.hasField(rawSong, "gfVersion") && rawSong.gfVersion != null) ? rawSong.gfVersion : "gf";
            stage = (Reflect.hasField(rawSong, "stage") && rawSong.stage != null) ? rawSong.stage : "stage";
            arrowSkin = (Reflect.hasField(rawSong, "arrowSkin") && rawSong.arrowSkin != null) ? rawSong.arrowSkin : "";
            splashSkin = (Reflect.hasField(rawSong, "splashSkin") && rawSong.splashSkin != null) ? rawSong.splashSkin : "";
            sections = (Reflect.hasField(rawSong, "notes") && rawSong.notes != null) ? rawSong.notes : [];
            ensureAtLeastOneSection();
            curSection = 0;
            selectedNoteIndex = -1;

            events = [];
            if (Reflect.hasField(rawSong, "events") && rawSong.events != null)
            {
                for (entry in (rawSong.events : Array<Dynamic>))
                {
                    var arr:Array<Dynamic> = cast entry;
                    if (arr == null || arr.length < 2) continue;
                    var time:Float = Std.parseFloat(Std.string(arr[0]));
                    var rawList:Array<Dynamic> = cast arr[1];
                    var evList:Array<{name:String, v1:String, v2:String}> = [];
                    for (ev in rawList)
                    {
                        var evArr:Array<Dynamic> = cast ev;
                        if (evArr == null || evArr.length < 1) continue;
                        evList.push({
                            name: Std.string(evArr[0]),
                            v1: evArr.length > 1 ? Std.string(evArr[1]) : "",
                            v2: evArr.length > 2 ? Std.string(evArr[2]) : ""
                        });
                    }
                    if (evList.length > 0) events.push({time: time, events: evList});
                }
            }
            curEventGroupIdx = -1;
            curSection = 0;
            viewStep = viewStepTarget = 0;
            lineSection = 0;
            lastSeenSection = 0;
            fx = [];
            pickedNotes = [];
            undoStack = [];
            redoStack = [];

            recoveryId=ChartRecoveryStore.newId();
            recoveryPending=false; recoveryElapsed=0;
            loadedDocument = content;
            chartSavePath = path;
            if (chartOwners.exists(path)) chartModDir = chartOwners.get(path);
            var fileKey = haxe.io.Path.withoutExtension(haxe.io.Path.withoutDirectory(path));
            var prefix = Song.formatToSongPath(songName) + "-";
            selectedDifficulty = fileKey.startsWith(prefix) ? fileKey.substr(prefix.length) : "normal";
            autosaveChangeCount = 0;
            autosavePending = false;
            isDirty = false;
            rebuildSectionCache();
            rebuildGrid();
            refreshAll();
            events.sort(function(a, b) return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
            loadAudio();
            var sidecar = haxe.io.Path.directory(path) + "/events.json";
            var externalInfo = FileSystem.exists(sidecar) ? " / events.json separado: no importado." : "";
            showStatus('Cargado: ${haxe.io.Path.withoutDirectory(path)}' + externalInfo + (instMusic == null ? " / audio no encontrado; revisa el nombre y pulsa L." : " / audio listo (Espacio)."), instMusic == null);
        }
        catch (e:Dynamic)
        {
            showStatus('✗ Error al cargar: $e', true);
        }
    }

    function showStatus(msg:String, isError:Bool):Void
    {
        txtStatus.text = msg;
        txtStatus.color = isError ? ChartEditorTheme.COL_WARN : ChartEditorTheme.COL_OK;
        statusTimer = 4.0;
    }

    function onNativeMouseWheel(e:openfl.events.MouseEvent):Void
    {
        pendingWheelDelta = e.delta > 0 ? 1 : (e.delta < 0 ? -1 : 0);
    }

    override public function draw():Void
    {
        try
        {
            if (layoutDirty || isPlaying) layoutAll();
            layoutOverlay();
        }
        catch (e:Dynamic)
        {
            if (!layoutErrorTraced) { layoutErrorTraced = true; trace('[ChartingState] Error de layout: $e'); }
        }
        super.draw();
    }

    override public function destroy():Void
    {
        try { FlxG.stage.removeEventListener(openfl.events.MouseEvent.MOUSE_WHEEL, onNativeMouseWheel); } catch (e:Dynamic) {}
        if(isDirty && recoveryPending) persistRecovery("draft");
        stopAudio();
        hitSounds.destroy();
        super.destroy();
    }
}
