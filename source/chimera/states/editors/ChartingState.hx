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
import flixel.input.keyboard.FlxKey;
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
import chimera.states.editors.EditorsMenuState;
import chimera.ui.CustomFadeTransition;
using StringTools;

/**
 * ════════════════════════════════════════════════════════════════════
 *  EDITOR DE CHARTS
 * ════════════════════════════════════════════════════════════════════
 *
 * No es un port del ChartingState de Psych (ese depende por completo de
 * PsychUIBox/waveform/vórtice) — es una reescritura propia con controles
 * nativos, cubriendo lo que un chart realmente define:
 *
 *   1) NOTAS: qué columna, en qué momento exacto, con qué sustain y con
 *      qué note type (el "objeto" custom que sale — Sword, Bell, etc.)
 *   2) EVENTOS: qué pasa y CUÁNDO (zoom de cámara, cambio de personaje,
 *      shaders, etc.) — el mismo formato "raíz por tiempo" que PlayState
 *      ya soporta ([strumTime, [[nombre,v1,v2], ...]])
 *   3) METADATA: BPM, velocidad de scroll del gameplay, mania (4K-9K),
 *      personajes, stage.
 *
 * CONTROLES DE MOUSE (nuevo):
 *   - Click izquierdo en el grid: colocar nota (o quitarla si ya hay una)
 *   - Click y arrastrar hacia abajo sobre una nota: crear/extender sustain
 *   - Click derecho: quitar nota bajo el cursor
 *   - Rueda del mouse: hace scroll vertical por el grid (zoom de tiempo)
 *
 * VELOCIDAD (nuevo, 2 tipos distintos que NO hay que confundir):
 *   - "Scroll Speed" del editor: qué tan grande se ve el grid en pantalla
 *     (solo visual, no se guarda en el chart)
 *   - "Speed" del chart: la velocidad real de caída de notas en gameplay
 *     (SÍ se guarda, es el campo song.speed)
 */
class ChartingState extends FlxState
{
    static inline var GRID_COL_W_BASE:Int = 40;
    // CRÍTICO: pedido explícito del usuario — GRID_COL_W ahora es
    // dinámico real, calculado según mania vía MultikeyLayoutData
    // (mismo sistema real ya usado en PlayState.spawnStrums para
    // gameplay). Antes era un static inline FIJO, así que un chart de
    // 7K-9K se veía en el editor con columnas del MISMO ancho que 4K,
    // ocupando mucho más espacio horizontal del necesario y sin
    // coincidir visualmente con la distribución real que el jugador
    // va a ver en gameplay.
    var GRID_COL_W:Int = GRID_COL_W_BASE;
    static inline var STEPS_PER_SECTION:Int = 16;
    static inline var EVENT_COL_W:Int = 90;

    var camHUD:FlxCamera;

    // ── Metadata del chart ──
    var songName:String = "newsong";
    var bpm:Float = 100;
    var speed:Float = 1;               // velocidad REAL de gameplay (se guarda)
    var mania:Int = 4;
    var needsVoices:Bool = false;
    var player1:String = "bf";
    var player2:String = "dad";
    var gfVersion:String = "gf";
    var stage:String = "stage";

    var sections:Array<SwagSection> = [];
    var curSection:Int = 0;
    var snapDivision:Int = 4;

    // ── Zoom vertical del EDITOR (no se guarda, solo cambia cuánto se ve) ──
    var editorRowH:Float = 40;
    static inline var ROW_H_MIN:Float = 15;
    static inline var ROW_H_MAX:Float = 90;

    // ── Nota / evento seleccionado actualmente ──
    var selectedNoteType:String = ""; // se asigna a la PRÓXIMA nota que coloques
    var selectedNoteIndex:Int = -1;   // índice dentro de sec.sectionNotes, para editar noteType/sustain
    var draggingNoteIndex:Int = -1;   // nota que se está extendiendo como sustain con el mouse

    // ── Audio ──
    var instMusic:FlxSound;
    var isPlaying:Bool = false;

    // ── Panel activo: "notes" | "events" | "meta" ──
    var focusPanel:String = "notes";

    // ── UI: grid de notas ──
    var gridBg:FlxSprite;
    var gridLines:FlxTypedGroup<FlxSprite>;
    var noteSprites:FlxTypedGroup<FlxSprite>;
    var playhead:FlxSprite;

    // ── UI: columna de eventos (a la derecha del grid) ──
    var eventBg:FlxSprite;
    var eventMarks:FlxTypedGroup<FlxSprite>;

    // ── UI: paneles de texto ──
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

    var gridX:Float = 300;
    var gridY:Float = 76;
    var gridH:Float;

    var editingField:Null<String> = null;
    var fieldBuffer:String = "";

    // ── Eventos: lista plana [{time, events:[{name,v1,v2}]}], ordenada ──
    var events:Array<{time:Float, events:Array<{name:String, v1:String, v2:String}>}> = [];
    var curEventGroupIdx:Int = -1; // grupo de eventos seleccionado (mismo tiempo)
    var curEventSubIdx:Int = 0;    // cuál evento dentro del grupo

    var pendingWheelDelta:Int = 0;

    // ── ChartingState 2.0 / Fase 1: undo/redo, portapapeles de sección ──
    static inline var UNDO_LIMIT:Int = 200;
    var undoStack:Array<String> = [];
    var redoStack:Array<String> = [];
    var dragUndoPushed:Bool = false;
    var clipboardNotes:Array<Array<Dynamic>> = null; // tiempos RELATIVOS al inicio de la sección

    override public function create():Void
    {
        super.create();
        FlxG.autoPause = false;
        FlxG.mouse.visible = true;

        // FlxG.mouse.wheel tiene un bug real y conocido en targets CPP de
        // HaxeFlixel/OpenFL (siempre devuelve 0 en ciertas versiones de
        // Lime) — en vez de depender de eso, se escucha el evento nativo
        // de rueda directo del stage, que sí es confiable.
        try
        {
            FlxG.stage.addEventListener(openfl.events.MouseEvent.MOUSE_WHEEL, onNativeMouseWheel);
        }
        catch (e:Dynamic) { trace('[ChartingState] No se pudo registrar listener de rueda: $e'); }
        gridH = FlxG.height - gridY - 160;

        camHUD = new FlxCamera();
        camHUD.bgColor.alpha = 0;
        FlxG.cameras.add(camHUD, false);

        add(EditorTheme.buildBackground());

        ensureAtLeastOneSection();

        buildGridSprites();
        buildUI();

        rebuildGrid();
        refreshAll();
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

    // ════════════════════════════════════════════════════════════
    //  CONSTRUCCIÓN DE INTERFAZ
    // ════════════════════════════════════════════════════════════

    function buildGridSprites():Void
    {
        gridBg = new FlxSprite(gridX, gridY);
        gridBg.cameras = [camHUD];
        add(gridBg);

        gridLines = new FlxTypedGroup<FlxSprite>();
        gridLines.cameras = [camHUD];
        add(gridLines);

        eventBg = new FlxSprite(0, gridY);
        eventBg.cameras = [camHUD];
        add(eventBg);

        eventMarks = new FlxTypedGroup<FlxSprite>();
        eventMarks.cameras = [camHUD];
        add(eventMarks);

        noteSprites = new FlxTypedGroup<FlxSprite>();
        noteSprites.cameras = [camHUD];
        add(noteSprites);

        playhead = new FlxSprite(gridX, gridY);
        playhead.cameras = [camHUD];
        add(playhead);
    }

    function buildUI():Void
    {
        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        var topBar = new FlxSprite(0, 0).makeGraphic(FlxG.width, 56, FlxColor.fromRGB(20, 16, 30, 235));
        topBar.cameras = [camHUD];
        add(topBar);
        var topLine = new FlxSprite(0, 56).makeGraphic(FlxG.width, 3, EditorTheme.COL_PANEL_EDGE);
        topLine.cameras = [camHUD];
        add(topLine);

        var title = new FlxText(20, 12, 700, "EDITOR DE CHARTS", 28);
        title.setFormat(font, 28, EditorTheme.COL_TEXT, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.fromRGB(70, 20, 110));
        title.cameras = [camHUD];
        add(title);

        var subtitle = new FlxText(0, 16, FlxG.width - 30, "", 15);
        subtitle.setFormat(font, 15, EditorTheme.COL_TEXT_DIM, FlxTextAlign.RIGHT);
        subtitle.cameras = [camHUD];
        add(subtitle);

        // ── Panel izquierdo: METADATA — migrado a PsychUIBox real ──
        var metaW = gridX - 40;
        var metaBoxH = Std.int(gridH * 0.55);
        buildMetaBox(20, gridY, metaW, metaBoxH);

        txtMetaHint = new FlxText(20, gridY + metaBoxH + 10, metaW, "", 13);
        txtMetaHint.setFormat(font, 13, EditorTheme.COL_TEXT_DIM, FlxTextAlign.LEFT);
        txtMetaHint.cameras = [camHUD];
        add(txtMetaHint);

        // ── Panel derecho arriba: NOTA/EVENTO SELECCIONADO ──
        var rightX = gridX + totalCols() * GRID_COL_W + EVENT_COL_W + 40;
        var rightW = FlxG.width - rightX - 20;

        panelNoteBg = new FlxSprite(rightX, gridY).makeGraphic(Std.int(rightW), 170, EditorTheme.COL_PANEL);
        panelNoteBg.cameras = [camHUD];
        add(panelNoteBg);
        var edgeN = new FlxSprite(rightX, gridY).makeGraphic(Std.int(rightW), 4, EditorTheme.COL_PANEL_EDGE);
        edgeN.cameras = [camHUD];
        add(edgeN);

        txtNoteTitle = new FlxText(rightX + 14, gridY + 10, rightW - 28, "NOTA / EVENTO", 18);
        txtNoteTitle.setFormat(font, 18, EditorTheme.COL_ACCENT, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        txtNoteTitle.cameras = [camHUD];
        add(txtNoteTitle);

        txtNoteInfo = new FlxText(rightX + 14, gridY + 40, rightW - 28, "", 14);
        txtNoteInfo.setFormat(font, 14, EditorTheme.COL_TEXT, FlxTextAlign.LEFT);
        txtNoteInfo.cameras = [camHUD];
        add(txtNoteInfo);

        // ── Panel derecho abajo: LISTA DE EVENTOS ──
        var eventsY = gridY + 180;
        var eventsH = gridH - 180;
        panelEventsBg = new FlxSprite(rightX, eventsY).makeGraphic(Std.int(rightW), Std.int(eventsH), EditorTheme.COL_PANEL);
        panelEventsBg.cameras = [camHUD];
        add(panelEventsBg);
        var edgeE = new FlxSprite(rightX, eventsY).makeGraphic(Std.int(rightW), 4, EditorTheme.COL_PANEL_EDGE);
        edgeE.cameras = [camHUD];
        add(edgeE);

        txtEventsTitle = new FlxText(rightX + 14, eventsY + 10, rightW - 28, "", 18);
        txtEventsTitle.setFormat(font, 18, EditorTheme.COL_ACCENT, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        txtEventsTitle.cameras = [camHUD];
        add(txtEventsTitle);

        txtEventsList = new FlxText(rightX + 14, eventsY + 40, rightW - 28, "", 13);
        txtEventsList.setFormat(font, 13, EditorTheme.COL_TEXT, FlxTextAlign.LEFT);
        txtEventsList.cameras = [camHUD];
        add(txtEventsList);

        // ── Barra de estado y ayuda ──
        txtStatus = new FlxText(20, FlxG.height - 96, FlxG.width - 40, "", 16);
        txtStatus.setFormat(font, 16, EditorTheme.COL_OK, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        txtStatus.cameras = [camHUD];
        add(txtStatus);

        var hintBg = new FlxSprite(0, FlxG.height - 70).makeGraphic(FlxG.width, 70, FlxColor.fromRGB(15, 12, 22, 235));
        hintBg.cameras = [camHUD];
        add(hintBg);

        txtHint = new FlxText(20, FlxG.height - 64, FlxG.width - 40, "", 14);
        txtHint.setFormat(font, 14, EditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
        txtHint.cameras = [camHUD];
        add(txtHint);
    }

    // ════════════════════════════════════════════════════════════
    //  GRID DE NOTAS
    // ════════════════════════════════════════════════════════════

    function rebuildGrid():Void
    {
        // Recalcular el ancho real de columna según mania — mismo
        // sistema real que PlayState.spawnStrums, para que el editor
        // muestre una distribución visual consistente con gameplay real.
        // Redondeado a Int real (GRID_COL_W se usa en multiplicaciones
        // de posición de pantalla, necesita ser un entero real estable).
        GRID_COL_W = Std.int(GRID_COL_W_BASE * MultikeyLayoutData.get(mania).spacingMult);
        if (GRID_COL_W < 12) GRID_COL_W = 12; // piso real de seguridad — evita columnas ilegibles en 9K

        var gridW = totalCols() * GRID_COL_W;

        gridBg.makeGraphic(gridW, Std.int(gridH), FlxColor.fromRGB(30, 22, 45));
        gridBg.x = gridX;
        gridBg.y = gridY;

        eventBg.makeGraphic(EVENT_COL_W, Std.int(gridH), FlxColor.fromRGB(24, 30, 40));
        eventBg.x = gridX + gridW + 4;
        eventBg.y = gridY;

        gridLines.clear();
        var rows = Std.int(gridH / editorRowH) + 1;

        // CRÍTICO: subdivisiones visuales reales al hacer zoom — pedido
        // explícito del usuario ("agregar que se generen más cuadritos
        // al hacerle zoom"). Cada fila real ya representa 1 step
        // (1/4 de beat); por debajo de cierto umbral de editorRowH
        // (poco zoom, filas muy chicas) no tiene sentido subdividir más
        // (se verían amontonadas). Por encima del umbral, se agregan
        // líneas reales adicionales de 1/2 step, y por encima de un
        // segundo umbral mayor, de 1/4 de step — dando más referencia
        // visual real cuanto más zoom in se hace. Esto es PURAMENTE
        // visual: no cambia snapDivision (dónde el mouse realmente
        // puede colocar una nota), evitando confundir "más detalle
        // visual" con "más precisión real de snap".
        var subdivisions = 1; // 1 = sin subdividir (comportamiento real anterior)
        if (editorRowH >= 70) subdivisions = 4;
        else if (editorRowH >= 45) subdivisions = 2;

        for (r in 0...rows)
        {
            var isBeat = r % 4 == 0;
            var line = new FlxSprite(gridX, gridY + r * editorRowH)
                .makeGraphic(gridW, isBeat ? 2 : 1, isBeat ? FlxColor.fromRGB(120, 100, 160) : FlxColor.fromRGB(60, 50, 80));
            line.cameras = [camHUD];
            gridLines.add(line);

            // Líneas reales de subdivisión — más finas y tenues que las
            // líneas de step real, para no competir visualmente con
            // ellas ni con las de beat.
            if (subdivisions > 1 && r < rows - 1)
            {
                for (sub in 1...subdivisions)
                {
                    var subY = gridY + r * editorRowH + (sub / subdivisions) * editorRowH;
                    var subLine = new FlxSprite(gridX, subY).makeGraphic(gridW, 1, FlxColor.fromRGB(40, 35, 55));
                    subLine.cameras = [camHUD];
                    subLine.alpha = 0.6;
                    gridLines.add(subLine);
                }
            }
        }
        for (c in 0...totalCols())
        {
            // Ronda 55q: divisor grueso entre las dos mitades (lado A = noteData 0..mania-1, lado B = mania..2*mania-1)
            var isHalf = (c == mania);
            var vline = new FlxSprite(gridX + c * GRID_COL_W - (isHalf ? 1 : 0), gridY).makeGraphic(isHalf ? 3 : 1, Std.int(gridH), isHalf ? FlxColor.fromRGB(200, 170, 255) : FlxColor.fromRGB(70, 60, 95));
            vline.cameras = [camHUD];
            gridLines.add(vline);
        }
        updateSideLabels();

        playhead.makeGraphic(gridW, 3, FlxColor.WHITE);
        playhead.x = gridX;

        redrawNotes();
        redrawEvents();
    }

    // CS 2.0 (fix previo a Fase 1): el grid dibujaba y colocaba SIEMPRE desde t=0 sin importar
    // curSection -> en la sección N las notas nuevas quedaban con tiempos de la sección 0 y las
    // notas reales de secciones >= 3 no se veían (fuera del alto del grid). Ahora la parte
    // superior del grid es el inicio de la sección actual.
    function sectionStartStep(index:Int):Float
    {
        var total:Float = 0;
        for (i in 0...Std.int(Math.min(index, sections.length)))
        {
            var sec = sections[i];
            var len:Int = (sec != null && sec.lengthInSteps > 0) ? sec.lengthInSteps : STEPS_PER_SECTION;
            total += len;
        }
        return total;
    }

    function sectionStartMs(index:Int):Float return sectionStartStep(index) * safeStepMs();

    function stepToY(strumTime:Float):Float
    {
        var stepIndex = strumTime / safeStepMs() - sectionStartStep(curSection);
        return gridY + stepIndex * (editorRowH / 4);
    }

    function yToStep(y:Float):Float
    {
        return (y - gridY) / (editorRowH / 4) + sectionStartStep(curSection);
    }

    function safeStepMs():Float
    {
        var safeBpm = (bpm > 0 && !Math.isNaN(bpm)) ? bpm : 100;
        return (60000 / safeBpm) / 4;
    }

    function redrawNotes():Void
    {
        noteSprites.clear();
        var sec = sections[curSection];
        if (sec == null) return;

        var stepMs = safeStepMs();

        for (i in 0...sec.sectionNotes.length)
        {
            var n:Array<Dynamic> = cast sec.sectionNotes[i];
            if (n == null || n.length < 2) continue;
            var strumTime:Float = n[0];
            var rawData:Int = Std.int(n[1]);
            var sustain:Float = (n.length > 2 && n[2] != null) ? n[2] : 0;
            var noteType:String = (n.length > 3 && n[3] != null) ? Std.string(n[3]) : "";
            var col = (rawData >= 0 && rawData < totalCols()) ? rawData : (rawData % mania);

            var y = stepToY(strumTime);
            if (y < gridY - editorRowH || y > gridY + gridH) continue;

            // Sustain: barra desde la nota hacia abajo
            if (sustain > 0)
            {
                var sustainH = (sustain / stepMs) * (editorRowH / 4);
                var sustainBar = new FlxSprite(gridX + col * GRID_COL_W + GRID_COL_W / 2 - 3, y)
                    .makeGraphic(6, Std.int(Math.max(2, sustainH)), FlxColor.fromRGB(255, 255, 255, 130));
                sustainBar.cameras = [camHUD];
                noteSprites.add(sustainBar);
            }

            var isSelected = (i == selectedNoteIndex);
            var h = Std.int(Math.max(6, editorRowH * 0.28));
            var spr = new FlxSprite(gridX + col * GRID_COL_W + 2, y - h / 2)
                .makeGraphic(GRID_COL_W - 4, h, noteColor(col));
            if (isSelected) spr.color = FlxColor.WHITE;
            spr.cameras = [camHUD];
            noteSprites.add(spr);

            // Ícono pequeño si tiene note type custom
            if (noteType.length > 0)
            {
                var font = Paths.font("vcr.ttf");
                var tag = new FlxText(gridX + col * GRID_COL_W, y - h / 2 - 12, GRID_COL_W, "★", 10);
                tag.setFormat(font, 10, FlxColor.YELLOW, FlxTextAlign.CENTER);
                tag.cameras = [camHUD];
                noteSprites.add(tag);
            }
        }
    }

    /** Dibuja marcas de eventos en la columna dedicada, con su nombre. */
    function redrawEvents():Void
    {
        eventMarks.clear();
        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        var eventX = gridX + totalCols() * GRID_COL_W + 8;

        for (gi in 0...events.length)
        {
            var group = events[gi];
            var y = stepToY(group.time);
            if (y < gridY - editorRowH || y > gridY + gridH) continue;

            var isSelected = (gi == curEventGroupIdx);
            var mark = new FlxSprite(eventX, y - 4).makeGraphic(EVENT_COL_W - 16, 8,
                isSelected ? FlxColor.YELLOW : FlxColor.fromRGB(255, 140, 60));
            mark.cameras = [camHUD];
            eventMarks.add(mark);

            var label = group.events.length == 1 ? group.events[0].name : '${group.events.length} eventos';
            var txt = new FlxText(eventX, y + 5, EVENT_COL_W - 16, label, 10);
            txt.setFormat(font, 10, isSelected ? FlxColor.YELLOW : EditorTheme.COL_TEXT_DIM, FlxTextAlign.LEFT);
            txt.cameras = [camHUD];
            eventMarks.add(txt);
        }
    }

    // Ronda 55q: el grid mostraba solo "mania" columnas y dibujaba noteData % mania -> las notas del
    // otro lado (mania..2*mania-1) quedaban superpuestas a las del primero y no se podían crear. Ahora
    // hay 2*mania columnas (como el editor de Psych: noteData tal cual, relativo a mustHitSection).
    inline function totalCols():Int return mania * 2;

    var txtSideA:FlxText;
    var txtSideB:FlxText;

    function updateSideLabels():Void
    {
        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";
        var halfW = mania * GRID_COL_W;
        if (txtSideA == null)
        {
            txtSideA = new FlxText(0, 0, 10, "", 12);
            txtSideA.setFormat(font, 12, FlxColor.WHITE, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
            txtSideA.cameras = [camHUD];
            add(txtSideA);
            txtSideB = new FlxText(0, 0, 10, "", 12);
            txtSideB.setFormat(font, 12, FlxColor.WHITE, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
            txtSideB.cameras = [camHUD];
            add(txtSideB);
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
    }

    function noteColor(col:Int):FlxColor
    {
        col = col % mania;
        var palette = [FlxColor.PURPLE, FlxColor.BLUE, FlxColor.GREEN, FlxColor.RED,
            FlxColor.fromRGB(255, 180, 0), FlxColor.CYAN, FlxColor.MAGENTA,
            FlxColor.YELLOW, FlxColor.WHITE];
        return palette[col % palette.length];
    }

    // ════════════════════════════════════════════════════════════
    //  RENDER DE PANELES DE TEXTO
    // ════════════════════════════════════════════════════════════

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

    /**
     * Construye el panel real de metadata como PsychUIBox interactivo —
     * primer paso de la migración incremental de ChartingState (el
     * editor más grande, dejado para el final por su complejidad real).
     * Los atajos de teclado existentes (BPM +/-, M para mustHitSection,
     * etc.) se mantienen intactos como alternativa rápida — estos
     * widgets dan una forma real de editar con el mouse, sin necesitar
     * memorizar teclas, y reflejan el valor real actual en todo momento.
     */
    function buildMetaBox(x:Float, y:Float, w:Float, h:Float):Void
    {
        metaBox = new PsychUIBox(x, y, Std.int(w), Std.int(h), ["Canción", "Sección"]);
        metaBox.cameras = [camHUD];
        metaBox.tabHeight = 26;
        metaBox.updateTabs();
        add(metaBox);

        var tabSong = metaBox.tabs[0];
        var tabSection = metaBox.tabs[1];

        // ── Pestaña Canción: nombre, BPM, speed, mania ──
        var lbl1 = new FlxText(10, 8, 80, "Nombre:", 13);
        lbl1.color = FlxColor.WHITE;
        tabSong.menu.add(lbl1);
        inputSongName = new PsychUIInputText(90, 4, Std.int(w - 110), songName, 13);
        inputSongName.onChange = function(_, cur) { songName = cur; };
        tabSong.menu.add(inputSongName);

        var lbl2 = new FlxText(10, 40, 80, "BPM:", 13);
        lbl2.color = FlxColor.WHITE;
        tabSong.menu.add(lbl2);
        stepperBpm = new PsychUINumericStepper(90, 34, 1, bpm, 30, 999, 0, 90);
        stepperBpm.value = bpm;
        stepperBpm.onValueChange = function() { bpm = stepperBpm.value; };
        tabSong.menu.add(stepperBpm);

        var lbl3 = new FlxText(10, 74, 80, "Speed:", 13);
        lbl3.color = FlxColor.WHITE;
        tabSong.menu.add(lbl3);
        stepperSpeed = new PsychUINumericStepper(90, 68, 0.1, speed, 0.1, 10, 2, 90);
        stepperSpeed.value = speed;
        stepperSpeed.onValueChange = function() { speed = stepperSpeed.value; };
        tabSong.menu.add(stepperSpeed);

        var lbl4 = new FlxText(10, 108, 80, "Mania:", 13);
        lbl4.color = FlxColor.WHITE;
        tabSong.menu.add(lbl4);
        stepperMania = new PsychUINumericStepper(90, 102, 1, mania, 1, 16, 0, 90);
        stepperMania.value = mania;
        stepperMania.onValueChange = function() { mania = Std.int(stepperMania.value); rebuildGrid(); refreshAll(); };
        tabSong.menu.add(stepperMania);

        var note1 = new FlxText(10, 140, Std.int(w - 20), "El zoom del editor se controla con la rueda del mouse — solo visual, no afecta el gameplay real.", 12);
        note1.color = EditorTheme.COL_TEXT_DIM;
        tabSong.menu.add(note1);

        // ── Pestaña Sección: mustHitSection real de la sección actual ──
        checkMustHit = new PsychUICheckBox(10, 10, "mustHitSection (canta el jugador)", Std.int(w - 30));
        checkMustHit.onClick = function() {
            if (curSection >= 0 && curSection < sections.length)
                sections[curSection].mustHitSection = checkMustHit.checked;
        };
        tabSection.menu.add(checkMustHit);

        var note2 = new FlxText(10, 40, Std.int(w - 20), "Navegación de sección: A/D. Snap real: Q/E.", 12);
        note2.color = EditorTheme.COL_TEXT_DIM;
        tabSection.menu.add(note2);
    }

    /**
     * Sincroniza los widgets reales del panel de metadata con el estado
     * actual del editor — se llama junto con refreshMetaPanel() para que
     * los valores mostrados en los widgets nunca queden desactualizados
     * respecto a cambios hechos por teclado (los atajos viejos siguen
     * funcionando, y esto asegura que el widget refleje el resultado).
     */
    function syncMetaBox():Void
    {
        if (metaBox == null) return;
        if (inputSongName != null && inputSongName.text != songName) inputSongName.text = songName;
        if (stepperBpm != null) stepperBpm.value = bpm;
        if (stepperSpeed != null) stepperSpeed.value = speed;
        if (stepperMania != null) stepperMania.value = mania;
        if (checkMustHit != null && curSection >= 0 && curSection < sections.length)
            checkMustHit.checked = sections[curSection].mustHitSection;
    }

    function refreshMetaPanel():Void
    {
        // NOTA: songName/BPM/speed/mania/mustHitSection ahora se editan
        // directo en los widgets reales de metaBox (PsychUIBox) — ya no
        // hace falta mostrarlos como texto. Esta función queda para la
        // info real dinámica que sigue cambiando por navegación/atajos
        // de teclado (sección actual, snap, estado de audio), mostrada
        // en txtMetaHint si existe.
        if (txtMetaHint == null) return;
        var sec = sections[curSection];
        var lines = [
            'Sección: ${curSection + 1} / ${sections.length}   [A/D]',
            'Notas en esta sección: ${sec.sectionNotes.length}',
            'Snap: 1/$snapDivision   [Q/E]',
            'Zoom del editor: ${Std.int(editorRowH)}px   [rueda del mouse]',
            'Audio: ${isPlaying ? "▶ reproduciendo" : "⏸ pausado"}   [ESPACIO]   L: cargar Inst'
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
                'Columna: ${col + 1} ($sideName)   Tiempo: ${Math.round(strumTime)}ms\n' +
                'Sustain: ${Math.round(sustain)}ms   [arrastrar con mouse hacia abajo]\n' +
                'Note type: $noteType   [T para editar]\n' +
                "  ↳ nombre del script/objeto custom\n" +
                "     que se ejecuta al tocar esta nota\n" +
                'DEL: borrar esta nota';

            if (editingField == "noteType")
                txtNoteInfo.text = txtNoteInfo.text.split("\n").map(function(l)
                    return l.startsWith("Note type:") ? 'Note type: > ${fieldBuffer}_' : l
                ).join("\n");
        }
        else
        {
            txtNoteInfo.text =
                'Note type por defecto para\nnuevas notas: ${selectedNoteType.length > 0 ? selectedNoteType : "(normal)"}   [T]\n\n' +
                "Click en una nota del grid\npara ver/editar sus detalles.";
        }
    }

    function refreshEventsPanel():Void
    {
        txtEventsTitle.text = 'EVENTOS  (${events.length})';

        if (curEventGroupIdx < 0 || curEventGroupIdx >= events.length)
        {
            txtEventsList.text =
                "Sin evento seleccionado.\n\n" +
                "ENTER en el grid (fuera de las\ncolumnas de notas) crea un evento\nen ese momento exacto.\n\n" +
                "↑↓: navegar eventos existentes";
            return;
        }

        var group = events[curEventGroupIdx];
        var lines = ['Tiempo: ${Math.round(group.time)}ms', ""];
        for (i in 0...group.events.length)
        {
            var marker = (i == curEventSubIdx) ? "▶ " : "   ";
            var ev = group.events[i];
            var nameDisplay = (editingField == "eventName" && i == curEventSubIdx) ? '${fieldBuffer}_' : ev.name;
            var v1Display = (editingField == "eventV1" && i == curEventSubIdx) ? '${fieldBuffer}_' : ev.v1;
            var v2Display = (editingField == "eventV2" && i == curEventSubIdx) ? '${fieldBuffer}_' : ev.v2;
            lines.push('$marker$nameDisplay');
            lines.push('    valor1: $v1Display   valor2: $v2Display');
        }
        lines.push("");
        lines.push("N: nombre  1: valor1  2: valor2");
        lines.push("ENTER: agregar otro evento aquí");
        lines.push("DEL: borrar este evento");
        txtEventsList.text = lines.join("\n");
    }

    function refreshHint():Void
    {
        txtHint.text =
            "MOUSE: click=colocar/quitar nota, arrastrar=sustain, click derecho=borrar, RUEDA=zoom vertical\n" +
            "A/D: sección   Q/E: snap   M: mustHitSection   T: note type de la nota seleccionada   ENTER en col. eventos: crear evento\n" +
            "1/2/3: editar campos   G/Ctrl+S: guardar   O/Ctrl+O: abrir   L/Ctrl+L: audio   ESPACIO: play/pause   ESC: salir\n" +
            "Ctrl+Z/Y: deshacer/rehacer   Ctrl+C/V: copiar/pegar sección   Ctrl+D: duplicar   Ctrl+M: espejo   Ctrl+DEL: vaciar   Inicio/Fin   F7: análisis del chart";
    }

    // ════════════════════════════════════════════════════════════
    //  UPDATE / INPUT
    // ════════════════════════════════════════════════════════════

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        if (statusTimer > 0)
        {
            statusTimer -= elapsed;
            if (statusTimer <= 0) txtStatus.text = "";
        }

        if (editingField != null) { handleTextInput(); return; }

        if (FlxG.keys.justPressed.ESCAPE)
        {
            stopAudio();
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                FlxG.switchState(() -> new EditorsMenuState());
            });
            return;
        }

        // CS 2.0 Fase 1: con CTRL presionado solo corren los atajos Ctrl+X (no las teclas sueltas).
        if (FlxG.keys.pressed.CONTROL)
        {
            handleCtrlShortcuts();
            handleMouse();
            updatePlayheadFromAudio();
            return;
        }

        // Ronda 55q: CS 2.0 Fase 2 — Chart Intelligence (F7 abre/cierra; TAB / SHIFT+TAB salta al
        // problema siguiente/anterior; ENTER exporta charts_export/<song>_report.txt).
        if (FlxG.keys.justPressed.F7) toggleAnalysis();
        if (analysisOpen)
        {
            if (FlxG.keys.justPressed.TAB) jumpToIssue(FlxG.keys.pressed.SHIFT ? -1 : 1);
            if (FlxG.keys.justPressed.ENTER) exportAnalysis();
        }

        if (FlxG.keys.justPressed.HOME) { curSection = 0; selectedNoteIndex = -1; redrawNotes(); redrawEvents(); refreshAll(); }
        if (FlxG.keys.justPressed.END)  { curSection = sections.length - 1; selectedNoteIndex = -1; redrawNotes(); redrawEvents(); refreshAll(); }

        if (FlxG.keys.justPressed.A) { curSection = Std.int(Math.max(0, curSection - 1)); selectedNoteIndex = -1; redrawNotes(); redrawEvents(); refreshAll(); }
        if (FlxG.keys.justPressed.D) { curSection = Std.int(Math.min(sections.length - 1, curSection + 1)); selectedNoteIndex = -1; redrawNotes(); redrawEvents(); refreshAll(); }

        if (FlxG.keys.justPressed.N && FlxG.keys.pressed.SHIFT)
        {
            pushUndo();
            sections.push(makeSection(!sections[curSection].mustHitSection));
            curSection = sections.length - 1;
            redrawNotes();
            refreshAll();
        }

        if (FlxG.keys.justPressed.M)
        {
            pushUndo();
            sections[curSection].mustHitSection = !sections[curSection].mustHitSection;
            refreshAll();
        }

        if (FlxG.keys.justPressed.Q) { snapDivision = Std.int(Math.max(1, snapDivision / 2)); refreshAll(); }
        if (FlxG.keys.justPressed.E) { snapDivision = Std.int(Math.min(64, snapDivision * 2)); refreshAll(); }

        if (FlxG.keys.justPressed.PLUS  && mania < 9) { pushUndo(); mania++; rebuildGrid(); refreshAll(); }
        if (FlxG.keys.justPressed.MINUS && mania > 4) { pushUndo(); mania--; rebuildGrid(); refreshAll(); }

        if (FlxG.keys.justPressed.SPACE) toggleAudio();

        if (FlxG.keys.justPressed.ONE)   startEditField("songName");
        if (FlxG.keys.justPressed.TWO)   startEditField("bpm");
        if (FlxG.keys.justPressed.THREE) startEditField("speed");

        if (FlxG.keys.justPressed.T)
        {
            if (selectedNoteIndex >= 0) startEditField("noteType");
            else startEditField("defaultNoteType");
        }

        if (FlxG.keys.justPressed.L) loadAudio();
        if (FlxG.keys.justPressed.O) openLoadChartPanel();
        if (FlxG.keys.justPressed.G) saveChart();

        if (FlxG.keys.justPressed.DELETE)
        {
            if (curEventGroupIdx >= 0) deleteSelectedEvent();
            else if (selectedNoteIndex >= 0) deleteSelectedNote();
        }

        // Navegación de eventos existentes con ↑↓ (cuando no hay nota seleccionada)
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
        }

        handleMouse();
        updatePlayheadFromAudio();
    }

    // ════════════════════════════════════════════════════════════
    //  MOUSE: colocar/arrastrar/borrar notas, crear eventos, zoom
    // ════════════════════════════════════════════════════════════

    // ════════════════════════════════════════════════════════════
    //  CHARTINGSTATE 2.0 — FASE 1: undo/redo + portapapeles de sección
    // ════════════════════════════════════════════════════════════

    // ════════════════════════════════════════════════════════════
    //  CHARTINGSTATE 2.0 — FASE 2: CHART INTELLIGENCE
    // ════════════════════════════════════════════════════════════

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
            var end = start + len * stepMs;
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
        // eventos duplicados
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
        if (analysisBg == null)
        {
            var font = Paths.font("vcr.ttf");
            if (font == null) font = "_sans";
            analysisBg = new FlxSprite(FlxG.width - 520, 70).makeGraphic(500, Std.int(FlxG.height - 170), FlxColor.fromRGB(12, 10, 20, 235));
            analysisBg.cameras = [camHUD];
            add(analysisBg);
            txtAnalysis = new FlxText(FlxG.width - 508, 80, 476, "", 13);
            txtAnalysis.setFormat(font, 13, FlxColor.WHITE, FlxTextAlign.LEFT);
            txtAnalysis.cameras = [camHUD];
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
        return Json.stringify({s: sections, e: events, m: mania, b: bpm, sp: speed, c: curSection});
    }

    function restoreState(json:String):Void
    {
        var d:Dynamic = Json.parse(json);
        sections = cast d.s;
        events = cast d.e;
        mania = Std.int(d.m);
        bpm = d.b;
        speed = d.sp;
        curSection = Std.int(Math.max(0, Math.min(Std.int(d.c), sections.length - 1)));
        ensureAtLeastOneSection();
        selectedNoteIndex = -1;
        draggingNoteIndex = -1;
        curEventGroupIdx = -1;
        rebuildGrid();
        redrawEvents();
        refreshAll();
    }

    /** Guardar el estado ANTES de una acción destructiva. Una acción nueva invalida el redo. */
    function pushUndo():Void
    {
        undoStack.push(snapshotState());
        if (undoStack.length > UNDO_LIMIT) undoStack.shift();
        redoStack = [];
    }

    function undo():Void
    {
        if (undoStack.length == 0) { showStatus("Nada para deshacer", true); return; }
        redoStack.push(snapshotState());
        restoreState(undoStack.pop());
        showStatus('↶ Deshacer (${undoStack.length} restantes)', false);
    }

    function redo():Void
    {
        if (redoStack.length == 0) { showStatus("Nada para rehacer", true); return; }
        undoStack.push(snapshotState());
        restoreState(redoStack.pop());
        showStatus('↷ Rehacer (${redoStack.length} restantes)', false);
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
            var t:Float = start + (n[0]:Float);
            var raw:Int = Std.int(n[1]);
            var dup = false;
            for (e in sec.sectionNotes)
            {
                var en:Array<Dynamic> = cast e;
                if (Std.int(en[1]) == raw && Math.abs((en[0]:Float) - t) < stepMs * 0.5) { dup = true; break; }
            }
            if (dup) continue;
            var c:Array<Dynamic> = n.copy();
            c[0] = t;
            sec.sectionNotes.push(c);
            added++;
        }
        return added;
    }

    function handleCtrlShortcuts():Void
    {
        var k = FlxG.keys.justPressed;
        if (k.Z && FlxG.keys.pressed.SHIFT) { redo(); return; }
        if (k.Z) { undo(); return; }
        if (k.Y) { redo(); return; }
        if (k.S) { saveChart(); return; }
        if (k.O) { openLoadChartPanel(); return; }
        if (k.L) { loadAudio(); return; }

        if (k.C)
        {
            clipboardNotes = copyNotes(curSection);
            showStatus('Sección ${curSection + 1} copiada (${clipboardNotes.length} notas)', false);
            return;
        }
        if (k.V)
        {
            if (clipboardNotes == null || clipboardNotes.length == 0) { showStatus("Portapapeles vacío (Ctrl+C primero)", true); return; }
            pushUndo();
            var added = pasteNotes(clipboardNotes, curSection);
            selectedNoteIndex = -1;
            redrawNotes(); refreshAll();
            showStatus('Pegadas $added notas en la sección ${curSection + 1}', false);
            return;
        }
        if (k.D)
        {
            pushUndo();
            var src = sections[curSection];
            var copy = copyNotes(curSection);
            var ns = makeSection(src.mustHitSection);
            ns.lengthInSteps = src.lengthInSteps;
            ns.gfSection = src.gfSection;
            ns.altAnim = src.altAnim;
            sections.insert(curSection + 1, ns);
            // Las secciones siguientes se corren una sección en el tiempo.
            var shiftMs = ((src.lengthInSteps > 0) ? src.lengthInSteps : STEPS_PER_SECTION) * safeStepMs();
            for (i in (curSection + 2)...sections.length)
                for (raw in sections[i].sectionNotes) { var n:Array<Dynamic> = cast raw; n[0] = (n[0]:Float) + shiftMs; }
            var startNext = sectionStartMs(curSection + 1);
            for (ev in events) if (ev.time >= startNext) ev.time += shiftMs;
            curSection++;
            pasteNotes(copy, curSection);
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
            showStatus('Sección ${curSection + 1} espejada', false);
            return;
        }
        if (k.DELETE)
        {
            pushUndo();
            sections[curSection].sectionNotes = [];
            selectedNoteIndex = -1;
            redrawNotes(); refreshAll();
            showStatus('Sección ${curSection + 1} vaciada', false);
            return;
        }
    }

    function handleMouse():Void
    {
        var mx = FlxG.mouse.viewX;
        var my = FlxG.mouse.viewY;

        // Rueda del mouse: zoom vertical del editor (no afecta el chart real)
        if (pendingWheelDelta != 0)
        {
            editorRowH = FlxMath.bound(editorRowH + pendingWheelDelta * 4, ROW_H_MIN, ROW_H_MAX);
            rebuildGrid();
            pendingWheelDelta = 0;
        }

        var gw = totalCols() * GRID_COL_W;
        var inGridArea = mx >= gridX && mx < gridX + gw && my >= gridY && my <= gridY + gridH;
        var inEventArea = mx >= gridX + gw && mx <= gridX + gw + EVENT_COL_W && my >= gridY && my <= gridY + gridH;

        if (inGridArea)
        {
            if (FlxG.mouse.justPressed) handleGridClick(mx, my);
            if (FlxG.mouse.justPressedRight) handleGridRightClick(mx, my);
            if (FlxG.mouse.pressed && draggingNoteIndex >= 0) handleSustainDrag(my);
            if (FlxG.mouse.justReleased) draggingNoteIndex = -1;
        }
        else if (inEventArea)
        {
            if (FlxG.mouse.justPressed) handleEventAreaClick(my);
        }
    }

    function snappedStepFromY(y:Float):Float
    {
        var rowStep = yToStep(y);
        var snapUnit:Float = 4.0 / snapDivision;
        return Math.round(rowStep / snapUnit) * snapUnit;
    }

    function handleGridClick(mx:Float, my:Float):Void
    {
        var col = Std.int((mx - gridX) / GRID_COL_W);
        var stepMs = safeStepMs();
        var strumTime = snappedStepFromY(my) * stepMs;

        var sec = sections[curSection];
        var existingIndex = findNoteAt(sec, col, strumTime, stepMs);

        if (existingIndex >= 0)
        {
            // Click sobre una nota existente: seleccionarla (para editar
            // note type/ver sustain) y habilitar arrastre para sustain.
            selectedNoteIndex = existingIndex;
            draggingNoteIndex = existingIndex;
            dragUndoPushed = false;
        }
        else
        {
            pushUndo();
            sec.sectionNotes.push([strumTime, col, 0, selectedNoteType]);
            selectedNoteIndex = sec.sectionNotes.length - 1;
        }

        redrawNotes();
        refreshAll();
    }

    function handleGridRightClick(mx:Float, my:Float):Void
    {
        var col = Std.int((mx - gridX) / GRID_COL_W);
        var stepMs = safeStepMs();
        var strumTime = snappedStepFromY(my) * stepMs;

        var sec = sections[curSection];
        var idx = findNoteAt(sec, col, strumTime, stepMs);
        if (idx >= 0)
        {
            pushUndo();
            sec.sectionNotes.splice(idx, 1);
            if (selectedNoteIndex == idx) selectedNoteIndex = -1;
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
        var noteStep = strumTime / stepMs;
        var sustainSteps = draggedStep - noteStep;

        if (sustainSteps > 0)
        {
            if (!dragUndoPushed) { pushUndo(); dragUndoPushed = true; }
            n[2] = sustainSteps * stepMs;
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

    /** Click en la columna de eventos: crea un evento nuevo en ese tiempo, o selecciona el existente más cercano. */
    function handleEventAreaClick(my:Float):Void
    {
        var stepMs = safeStepMs();
        var strumTime = snappedStepFromY(my) * stepMs;

        // ¿Ya hay un grupo de eventos muy cerca de este tiempo?
        for (i in 0...events.length)
        {
            if (Math.abs(events[i].time - strumTime) < stepMs * 0.5)
            {
                curEventGroupIdx = i;
                curEventSubIdx = 0;
                refreshAll();
                return;
            }
        }

        // Crear grupo nuevo con un evento placeholder
        pushUndo();
        events.push({time: strumTime, events: [{name: "Camera Follow Pos", v1: "", v2: ""}]});
        events.sort(function(a, b) return (a.time < b.time) ? -1 : (a.time > b.time ? 1 : 0));
        curEventGroupIdx = events.indexOf(events[events.length - 1]);
        for (i in 0...events.length) if (Math.abs(events[i].time - strumTime) < 1) curEventGroupIdx = i;
        curEventSubIdx = 0;

        redrawEvents();
        refreshAll();
    }

    function deleteSelectedNote():Void
    {
        var sec = sections[curSection];
        if (selectedNoteIndex < 0 || selectedNoteIndex >= sec.sectionNotes.length) return;
        pushUndo();
        sec.sectionNotes.splice(selectedNoteIndex, 1);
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
        if (group.events.length == 0) { events.splice(curEventGroupIdx, 1); curEventGroupIdx = -1; redrawEvents(); refreshAll(); return; }

        if (group.events.length > 1)
        {
            group.events.splice(curEventSubIdx, 1);
            if (curEventSubIdx >= group.events.length) curEventSubIdx = group.events.length - 1;
        }
        else
        {
            events.splice(curEventGroupIdx, 1);
            curEventGroupIdx = -1;
        }
        redrawEvents();
        refreshAll();
    }

    // ════════════════════════════════════════════════════════════
    //  AUDIO
    // ════════════════════════════════════════════════════════════

    function loadAudio():Void
    {
        try
        {
            var key = Paths.inst(songName);
            var snd = key != null ? Paths.sound(key) : null;
            if (snd == null)
            {
                showStatus('✗ No se encontró Inst para "$songName".', true);
                return;
            }
            if (instMusic != null) { instMusic.stop(); instMusic.destroy(); }
            instMusic = new FlxSound().loadEmbedded(snd, false, false);
            FlxG.sound.list.add(instMusic);
            showStatus('✓ Audio cargado: $songName', false);
        }
        catch (e:Dynamic)
        {
            showStatus('✗ Error cargando audio: $e', true);
        }
    }

    function toggleAudio():Void
    {
        if (instMusic == null) { showStatus("✗ Cargá el audio primero (L).", true); return; }
        if (isPlaying) { instMusic.pause(); isPlaying = false; }
        else { instMusic.play(); isPlaying = true; }
        refreshAll();
    }

    function stopAudio():Void
    {
        if (instMusic != null) { instMusic.stop(); instMusic.destroy(); instMusic = null; }
        isPlaying = false;
    }

    function updatePlayheadFromAudio():Void
    {
        if (instMusic == null || !isPlaying) return;
        // CS 2.0: con offset por sección, el editor avanza de sección siguiendo al audio.
        var t = instMusic.time;
        var changed = false;
        while (curSection < sections.length - 1 && t >= sectionStartMs(curSection + 1)) { curSection++; changed = true; }
        while (curSection > 0 && t < sectionStartMs(curSection)) { curSection--; changed = true; }
        if (changed) { selectedNoteIndex = -1; redrawNotes(); redrawEvents(); refreshAll(); }
        playhead.y = stepToY(t);

        if (!instMusic.playing) isPlaying = false;
    }

    // ════════════════════════════════════════════════════════════
    //  EDICIÓN DE TEXTO
    // ════════════════════════════════════════════════════════════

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
            case "bpm": Std.string(bpm);
            case "speed": Std.string(speed);
            case "defaultNoteType": selectedNoteType;
            case "noteType":
                noteValid ? Std.string((cast sec.sectionNotes[selectedNoteIndex] : Array<Dynamic>)[3]) : "";
            case "eventName": eventValid ? events[curEventGroupIdx].events[curEventSubIdx].name : "";
            case "eventV1": eventValid ? events[curEventGroupIdx].events[curEventSubIdx].v1 : "";
            case "eventV2": eventValid ? events[curEventGroupIdx].events[curEventSubIdx].v2 : "";
            default: "";
        };

        // Si el campo pedido no tiene un objetivo válido (ej. se abrió con
        // T pero la nota/evento seleccionado ya no existe por un borrado
        // concurrente), cancelar la edición en vez de dejarla "abierta"
        // apuntando a nada — evita guardar un valor sobre un índice que
        // después ya no exista al confirmar con ENTER.
        var isNoteField = (field == "noteType");
        var isEventField = (field == "eventName" || field == "eventV1" || field == "eventV2");
        if ((isNoteField && !noteValid) || (isEventField && !eventValid))
        {
            editingField = null;
            return;
        }

        refreshAll();
    }

    function handleTextInput():Void
    {
        if (FlxG.keys.justPressed.ENTER)
        {
            var sec = sections[curSection];
            var noteValid = selectedNoteIndex >= 0 && selectedNoteIndex < sec.sectionNotes.length;
            var eventValid = curEventGroupIdx >= 0 && curEventGroupIdx < events.length
                && curEventSubIdx >= 0 && curEventSubIdx < events[curEventGroupIdx].events.length;
            if (editingField != "defaultNoteType") pushUndo();

            switch (editingField)
            {
                case "songName": songName = fieldBuffer.length > 0 ? fieldBuffer : songName;
                case "bpm":
                    var p = Std.parseFloat(fieldBuffer);
                    if (!Math.isNaN(p) && p > 0) bpm = p;
                case "speed":
                    var p2 = Std.parseFloat(fieldBuffer);
                    if (!Math.isNaN(p2) && p2 > 0) speed = p2;
                case "defaultNoteType": selectedNoteType = fieldBuffer;
                case "noteType":
                    if (noteValid)
                        (cast sec.sectionNotes[selectedNoteIndex] : Array<Dynamic>)[3] = fieldBuffer;
                case "eventName":
                    if (eventValid && fieldBuffer.length > 0)
                        events[curEventGroupIdx].events[curEventSubIdx].name = fieldBuffer;
                case "eventV1":
                    if (eventValid) events[curEventGroupIdx].events[curEventSubIdx].v1 = fieldBuffer;
                case "eventV2":
                    if (eventValid) events[curEventGroupIdx].events[curEventSubIdx].v2 = fieldBuffer;
            }
            editingField = null;
            redrawNotes();
            redrawEvents();
            refreshAll();
            return;
        }
        if (FlxG.keys.justPressed.ESCAPE) { editingField = null; refreshAll(); return; }
        if (FlxG.keys.justPressed.BACKSPACE && fieldBuffer.length > 0)
        {
            fieldBuffer = fieldBuffer.substr(0, fieldBuffer.length - 1);
            refreshAll();
            return;
        }

        var keys = [A,B,C,D,E,F,G,H,I,J,K,L,M,N,O,P,Q,R,S,T,U,V,W,X,Y,Z,
            ZERO,ONE,TWO,THREE,FOUR,FIVE,SIX,SEVEN,EIGHT,NINE,MINUS,PERIOD,SPACE];
        for (key in keys)
        {
            if (FlxG.keys.anyJustPressed([key]))
            {
                var ch = keyToChar(key);
                if (ch != null) { fieldBuffer += ch; refreshAll(); }
                break;
            }
        }
    }

    function keyToChar(key:FlxKey):String
    {
        var shift = FlxG.keys.pressed.SHIFT;
        return switch (key)
        {
            case SPACE: " ";
            case MINUS: "-";
            case PERIOD: ".";
            case ZERO: "0"; case ONE: "1"; case TWO: "2"; case THREE: "3"; case FOUR: "4";
            case FIVE: "5"; case SIX: "6"; case SEVEN: "7"; case EIGHT: "8"; case NINE: "9";
            default:
                var name = Std.string(key);
                if (name.length == 1) shift ? name.toUpperCase() : name.toLowerCase();
                else null;
        };
    }

    // ════════════════════════════════════════════════════════════
    //  GUARDADO / CARGA — formato real que Song.hx / PlayState leen
    // ════════════════════════════════════════════════════════════

    function buildSongData():SwagSong
    {
        var eventsRaw:Array<Dynamic> = [];
        for (group in events)
        {
            var evArr:Array<Dynamic> = [];
            for (ev in group.events) evArr.push([ev.name, ev.v1, ev.v2]);
            eventsRaw.push([group.time, evArr]);
        }

        return {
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
    }

    function saveChart():Void
    {
        try
        {
            var safeName = songName != null ? songName.trim() : "";
            if (safeName.length == 0)
            {
                showStatus('✗ Ponele un nombre a la canción antes de guardar (campo 1).', true);
                return;
            }

            var dir = 'charts_export';
            if (!FileSystem.exists(dir)) FileSystem.createDirectory(dir);
            var formatted = Song.formatToSongPath(safeName);
            if (formatted == null || formatted.length == 0) formatted = "chart";
            var path = '$dir/$formatted.json';
            var wrapped = { song: buildSongData() };
            File.saveContent(path, Json.stringify(wrapped, null, "\t"));
            showStatus('✓ Guardado en $path — ${sections.length} secciones, ${events.length} eventos', false);
        }
        catch (e:Dynamic)
        {
            showStatus('✗ Error al guardar: $e', true);
        }
    }

    /**
     * Abre un panel real de selección — pedido explícito del usuario
     * ("mejora la estética y funciones de importación de JSON, ya que 1
     * falta"). Bug real confirmado: loadChart() antes SIEMPRE cargaba
     * el primer archivo real de charts_export/ (files[0]), sin ninguna
     * forma de elegir entre varios charts guardados — "1 falta" se
     * refiere exactamente a esto: con más de un chart exportado, todos
     * menos el primero quedaban inaccesibles desde la UI. Ahora se
     * listan TODOS los charts reales encontrados, cada uno con
     * metadata real (nombre de canción, BPM, secciones, eventos) visible
     * antes de elegir cuál cargar.
     */
    function openLoadChartPanel():Void
    {
        var dir = 'charts_export';
        if (!FileSystem.exists(dir)) { showStatus("✗ No hay charts exportados para cargar.", true); return; }
        var files = FileSystem.readDirectory(dir).filter(function(f) return f.toLowerCase().endsWith(".json"));
        if (files.length == 0) { showStatus("✗ Carpeta charts_export vacía.", true); return; }

        var panel = new EditorQuickPanel("📂 Cargar Chart");
        panel.setOpener(this);
        panel.addSeparator('${files.length} chart(s) disponible(s)');

        for (file in files)
        {
            var fullPath = dir + "/" + file;
            var previewLabel = file;
            var previewInfo = "";
            try
            {
                var content = File.getContent(fullPath);
                var raw:Dynamic = Json.parse(content);
                var rawSong:Dynamic = Reflect.hasField(raw, "song") ? raw.song : raw;
                var pName = (Reflect.hasField(rawSong, "song") && rawSong.song != null) ? Std.string(rawSong.song) : file;
                var pBpm = (Reflect.hasField(rawSong, "bpm") && rawSong.bpm != null) ? Std.string(rawSong.bpm) : "?";
                var pSections = (Reflect.hasField(rawSong, "notes") && rawSong.notes != null) ? (cast(rawSong.notes, Array<Dynamic>)).length : 0;
                var pEvents = (Reflect.hasField(rawSong, "events") && rawSong.events != null) ? (cast(rawSong.events, Array<Dynamic>)).length : 0;
                previewLabel = pName;
                previewInfo = '  BPM $pBpm · $pSections sección(es) · $pEvents evento(s)';
            }
            catch (e:Dynamic) { previewInfo = "  ⚠ No se pudo leer metadata"; }

            panel.addButton('🎵 $previewLabel', EditorTheme.COL_ACCENT, function() { loadChartFromPath(fullPath); });
            panel.addInfo(previewInfo);
        }

        openSubState(panel);
    }

    /**
     * Carga un chart real desde una ruta específica — misma lógica real
     * que antes vivía inline en loadChart(), ahora parametrizada por
     * ruta para poder cargar cualquier archivo elegido del panel real
     * de selección, no solo el primero de la carpeta.
     */
    function loadChartFromPath(path:String):Void
    {
        try
        {
            // Detener el audio ANTES de reemplazar bpm/notas/eventos — si
            // seguía sonando, quedaría reproduciendo la canción vieja
            // mientras el grid ya muestra el chart nuevo con un BPM
            // distinto, dando un playhead completamente desincronizado.
            stopAudio();
            selectedNoteIndex = -1;
            curEventGroupIdx = -1;
            editingField = null;

            var content = File.getContent(path);
            var raw:Dynamic = Json.parse(content);
            var rawSong:Dynamic = Reflect.hasField(raw, "song") ? raw.song : raw;

            songName = (Reflect.hasField(rawSong, "song") && rawSong.song != null) ? rawSong.song : songName;
            bpm = (Reflect.hasField(rawSong, "bpm") && rawSong.bpm != null) ? rawSong.bpm : 100;
            speed = (Reflect.hasField(rawSong, "speed") && rawSong.speed != null) ? rawSong.speed : 1;
            mania = (Reflect.hasField(rawSong, "mania") && rawSong.mania != null && rawSong.mania > 0) ? rawSong.mania : 4;
            needsVoices = Reflect.hasField(rawSong, "needsVoices") && rawSong.needsVoices == true;
            player1 = (Reflect.hasField(rawSong, "player1") && rawSong.player1 != null) ? rawSong.player1 : "bf";
            player2 = (Reflect.hasField(rawSong, "player2") && rawSong.player2 != null) ? rawSong.player2 : "dad";
            gfVersion = (Reflect.hasField(rawSong, "gfVersion") && rawSong.gfVersion != null) ? rawSong.gfVersion : "gf";
            stage = (Reflect.hasField(rawSong, "stage") && rawSong.stage != null) ? rawSong.stage : "stage";
            sections = (Reflect.hasField(rawSong, "notes") && rawSong.notes != null) ? rawSong.notes : [];
            // BUG-01: charts Psych 1.0 (format "psych_v1*") usan lados absolutos; se pasan al
            // formato relativo del editor (mismo criterio que Song.loadFromJson).
            var chartFormat:Dynamic = Reflect.field(rawSong, "format");
            if (chartFormat == null) chartFormat = Reflect.field(raw, "format");
            if (chartFormat != null && StringTools.startsWith(Std.string(chartFormat), "psych_v1"))
                chimera.backend.Song.convertAbsoluteSidesToRelative(cast sections, mania);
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
            undoStack = [];
            redoStack = [];

            rebuildGrid();
            refreshAll();
            showStatus('✓ Cargado: $path', false);
        }
        catch (e:Dynamic)
        {
            showStatus('✗ Error al cargar: $e', true);
        }
    }

    function showStatus(msg:String, isError:Bool):Void
    {
        txtStatus.text = msg;
        txtStatus.color = isError ? EditorTheme.COL_WARN : EditorTheme.COL_OK;
        statusTimer = 4.0;
    }

    function onNativeMouseWheel(e:openfl.events.MouseEvent):Void
    {
        pendingWheelDelta = e.delta > 0 ? 1 : (e.delta < 0 ? -1 : 0);
    }

    override public function destroy():Void
    {
        try { FlxG.stage.removeEventListener(openfl.events.MouseEvent.MOUSE_WHEEL, onNativeMouseWheel); } catch (e:Dynamic) {}
        stopAudio();
        super.destroy();
    }
}
