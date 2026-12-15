package chimera.states.editors.modchart;

import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import openfl.display.BitmapData;
import openfl.geom.Rectangle;
import chimera.backend.Conductor;
import chimera.codename.VCModchart;
import chimera.states.PlayState;
import chimera.states.editors.ChartEditorTheme;
import chimera.states.editors.modchart.ModchartDocument;
import chimera.ui.PsychUIButton;
import chimera.ui.PsychUIInputText;

/**
 * Panel de línea de tiempo del modchart. Se dibuja solo en la cámara que recibe (nunca camHUD).
 * Zoom (Camera/HUD): al hacer seek se muestra el valor en el playhead (sin re-pulso); en reproducción normal el pulso suena una vez.
 */
class ModchartPanel
{
    // Único punto de colores: todo sale de ChartEditorTheme.
    static inline var C_PANEL:Int = ChartEditorTheme.COL_PANEL;
    static inline var C_EDGE:Int = ChartEditorTheme.COL_PANEL_EDGE;
    static inline var C_TRACK:Int = ChartEditorTheme.COL_BG;
    static inline var C_LANE:Int = ChartEditorTheme.COL_SELECTED_BG;
    static inline var C_TEXT:Int = ChartEditorTheme.COL_TEXT;
    static inline var C_DIM:Int = ChartEditorTheme.COL_TEXT_DIM;
    static inline var C_SET:Int = ChartEditorTheme.COL_ACCENT;
    static inline var C_TWEEN:Int = ChartEditorTheme.COL_WARN;
    static inline var C_ZOOM:Int = ChartEditorTheme.COL_OK;
    static inline var C_OK:Int = ChartEditorTheme.COL_OK;
    static inline var C_WARN:Int = ChartEditorTheme.COL_WARN;

    static inline var PANEL_H:Int = 246;
    static inline var RULER_H:Int = 22;
    static inline var LANE_H:Int = 10;
    static inline var LANES:Int = 5;
    static inline var TRACK_H:Int = RULER_H + LANE_H * LANES;
    static inline var LABEL_POOL:Int = 24;
    static inline var STEPS_PER_MEASURE:Int = 16;

    public var isOpen(default, null):Bool = false;
    public var doc(default, null):ModchartDocument;

    var owner:PlayState;
    var cam:FlxCamera;
    var onSeek:Float->Void;
    var onApply:Void->String;
    var onDiscard:Void->Void;

    var panelY:Float;
    var trackX:Float = 80;
    var trackW:Int;
    var trackY:Float;
    var bg:FlxSprite;
    var track:FlxSprite;
    var bd:BitmapData;
    var cursor:FlxSprite;
    var title:FlxText;
    var status:FlxText;
    var labels:Array<FlxText> = [];
    var staticTexts:Array<FlxText> = [];
    var widgets:Array<FlxBasic> = [];
    var typeBtn:PsychUIButton;
    var shaderBtn:PsychUIButton;
    var propBtn:PsychUIButton;
    var easeBtn:PsychUIButton;
    var discardBtn:PsychUIButton;
    var overwriteBtn:PsychUIButton;
    var stepInput:PsychUIInputText;
    var valueInput:PsychUIInputText;
    var startInput:PsychUIInputText;
    var timeInput:PsychUIInputText;
    var pathInput:PsychUIInputText;
    var _rect:Rectangle = new Rectangle();

    var viewStart:Float = 0;
    var stepsVisible:Float = 64;
    var playStep:Float = 0;
    var followAcc:Float = 0;
    var trackDirty:Bool = true;
    var lastVersion:Int = -1;
    var appliedVersion:Int = -1;
    var sel:Int = -1;
    var typeIdx:Int = 0;
    var shaderIdx:Int = 0;
    var propIdx:Int = 0;
    var easeIdx:Int = 0;
    var shaderList:Array<String> = [];
    var propList:Array<String> = [];
    var easeNames:Array<String>;
    var pendingOverwrite:Bool = false;
    var lastPath:String = "";
    var discardArmed:Bool = false;
    var armTime:Float = 0;

    public function new(owner:PlayState, cam:FlxCamera, doc:ModchartDocument, onSeek:Float->Void, onApply:Void->String, onDiscard:Void->Void)
    {
        this.owner = owner;
        this.cam = cam;
        this.doc = doc;
        this.onSeek = onSeek;
        this.onApply = onApply;
        this.onDiscard = onDiscard;
        easeNames = VCModchart.getEaseNames();
        easeIdx = easeNames.indexOf("linear");
        if (easeIdx < 0) easeIdx = 0;
        panelY = FlxG.height - PANEL_H;
        trackY = panelY + 40;
        trackW = FlxG.width - Std.int(trackX) - 16;
        build();
        setOpen(false);
    }

    function build():Void
    {
        bg = new FlxSprite(0, panelY).makeGraphic(FlxG.width, PANEL_H, C_PANEL);
        place(bg);
        var edge = new FlxSprite(0, panelY).makeGraphic(FlxG.width, 3, C_EDGE);
        place(edge);
        title = text(12, panelY + 6, FlxG.width - 24, "MODCHART  /  F7 ocultar  /  rueda: zoom  /  Shift+rueda: mover  /  clic en regla: ir al step  /  zoom de cámara: valor en el playhead", 10, C_DIM);
        status = text(12, panelY + 22, FlxG.width - 24, "", 12, C_TEXT);

        track = new FlxSprite(trackX, trackY).makeGraphic(trackW, TRACK_H, C_TRACK, true);
        place(track);
        bd = track.pixels;
        cursor = new FlxSprite(trackX, trackY).makeGraphic(2, TRACK_H, C_TEXT);
        place(cursor);
        var laneNames = ["Camera", "HUD", "Shaders", "Modifiers", "Chart"];
        for (i in 0...LANES) text(12, trackY + RULER_H + i * LANE_H - 1, 64, laneNames[i], 8, C_DIM);
        for (i in 0...LABEL_POOL)
        {
            var l = text(0, trackY + 2, 60, "", 8, C_DIM);
            labels.push(l);
        }

        var y1 = panelY + 120;
        typeBtn = button(12, y1, 232, "", function() cycle(0));
        shaderBtn = button(252, y1, 190, "", function() cycle(1));
        propBtn = button(450, y1, 210, "", function() cycle(2));
        easeBtn = button(668, y1, 190, "", function() cycle(3));

        var y2 = panelY + 152;
        text(12, y2 + 3, 44, "step", 12, C_DIM);
        stepInput = input(56, y2, 64, "0");
        text(132, y2 + 3, 56, "valor", 12, C_DIM);
        valueInput = input(188, y2, 84, "0");
        text(286, y2 + 3, 56, "inicio", 12, C_DIM);
        startInput = input(342, y2, 84, "");
        text(440, y2 + 3, 44, "dur", 12, C_DIM);
        timeInput = input(484, y2, 70, "4");
        text(566, y2 + 3, 300, "inicio vacío = último valor; dur en steps", 10, C_DIM);

        var y3 = panelY + 184;
        button(12, y3, 176, "Colocar en playhead", placeAtPlayhead);
        button(196, y3, 110, "Reemplazar", replaceSelected);
        button(314, y3, 80, "Borrar", removeSelected);
        button(402, y3, 90, "Deshacer", function() { if (doc.undo()) { sel = -1; setStatus("Deshecho", C_DIM); } });
        button(500, y3, 90, "Rehacer", function() { if (doc.redo()) { sel = -1; setStatus("Rehecho", C_DIM); } });
        button(598, y3, 90, "Aplicar", applyNow);
        discardBtn = button(696, y3, 170, "Descartar documento", discardClick);

        var y4 = panelY + 214;
        text(12, y4 + 3, 44, "ruta", 12, C_DIM);
        pathInput = input(56, y4, 640, "modchart_export/modchart.xml");
        button(706, y4, 130, "Guardar como", function() saveAs(false));
        overwriteBtn = button(844, y4, 130, "Sobrescribir", function() saveAs(true));
        overwriteBtn.exists = false;

        refreshChoices();
        refreshLabels();
    }

    function place(o:FlxSprite):Void
    {
        o.cameras = [cam];
        o.scrollFactor.set();
        owner.add(o);
        widgets.push(o);
    }

    function text(x:Float, y:Float, w:Float, s:String, size:Int, color:Int):FlxText
    {
        var t = new FlxText(x, y, w, s, size);
        t.setFormat(ChartEditorTheme.bodyFont(), size, color);
        t.cameras = [cam];
        t.scrollFactor.set();
        t.active = false;
        owner.add(t);
        widgets.push(t);
        staticTexts.push(t);
        return t;
    }

    function button(x:Float, y:Float, w:Int, label:String, action:Void->Void):PsychUIButton
    {
        var b = new PsychUIButton(x, y, label, function() { try action() catch (e:Dynamic) { trace('[ModchartPanel] error: $e'); setStatus('Error: $e', C_WARN); } }, w, 24);
        b.cameras = [cam];
        b.scrollFactor.set();
        ChartEditorTheme.styleWidget(b);
        owner.add(b);
        widgets.push(b);
        return b;
    }

    function input(x:Float, y:Float, w:Int, value:String):PsychUIInputText
    {
        var i = new PsychUIInputText(x, y, w, value, 12);
        i.cameras = [cam];
        i.scrollFactor.set();
        ChartEditorTheme.styleWidget(i);
        owner.add(i);
        widgets.push(i);
        return i;
    }

    // ---- ciclo de vida ----

    public function setDocument(d:ModchartDocument):Void
    {
        doc = d;
        lastVersion = -1;
        appliedVersion = -1;
        sel = -1;
        trackDirty = true;
    }

    public function setDefaultPath(p:String):Void
    {
        pathInput.text = p;
        lastPath = p;
    }

    public function open():Void
    {
        setOpen(true);
        setPlayhead(readStep(), true);
        trackDirty = true;
    }

    public function close():Void
    {
        PsychUIInputText.focusOn = null;
        setOpen(false);
    }

    function setOpen(v:Bool):Void
    {
        isOpen = v;
        for (w in widgets)
        {
            w.visible = v;
            w.active = v && !Std.isOfType(w, FlxText);
        }
        overwriteBtn.exists = v && pendingOverwrite;
    }

    /** Hay un campo de texto con foco: ni hotkeys del panel ni atajos de juego deben actuar. */
    public function capturesKeys():Bool return isOpen && PsychUIInputText.focusOn != null;

    /** true si el documento cambió desde la última compilación al runtime. */
    public function needsApply():Bool return doc != null && doc.version != appliedVersion;

    public function markApplied():Void appliedVersion = doc.version;

    public function setStatusPublic(msg:String, ok:Bool):Void setStatus(msg, ok ? C_OK : C_WARN);

    public function updateWidgets(elapsed:Float):Void
    {
        if (!isOpen) return;
        for (w in widgets)
            if (w.exists && w.active && w.visible) w.update(elapsed);
    }

    public function destroy():Void
    {
        PsychUIInputText.focusOn = null;
        for (w in widgets)
        {
            try { owner.remove(w, true); w.destroy(); } catch (e:Dynamic) {}
        }
        widgets = [];
        labels = [];
        staticTexts = [];
        bd = null;
        owner = null;
        cam = null;
        onSeek = null;
        onApply = null;
        onDiscard = null;
    }

    // ---- bucle ----

    public function tick(elapsed:Float):Void
    {
        if (!isOpen || doc == null) return;
        if (doc.version != lastVersion)
        {
            lastVersion = doc.version;
            refreshChoices();
            refreshLabels();
            trackDirty = true;
        }
        if (discardArmed)
        {
            armTime -= elapsed;
            if (armTime <= 0) disarmDiscard();
        }
        if (pathInput.text != lastPath)
        {
            lastPath = pathInput.text;
            if (pendingOverwrite) { pendingOverwrite = false; overwriteBtn.exists = false; }
        }
        if (FlxG.mouse.justPressed || FlxG.mouse.wheel != 0) handleMouse();
        if (!owner.paused)
        {
            followAcc += elapsed;
            if (followAcc >= 0.05) { followAcc = 0; setPlayhead(readStep(), true); }
        }
        if (trackDirty) redraw();
    }

    function readStep():Float return Conductor.getStepFromTime(Conductor.songPosition);

    public function setPlayhead(step:Float, follow:Bool):Void
    {
        playStep = step;
        if (follow && (step < viewStart || step > viewStart + stepsVisible))
        {
            viewStart = Math.max(0, step - stepsVisible * 0.1);
            trackDirty = true;
        }
        var px = (playStep - viewStart) * trackW / stepsVisible;
        cursor.visible = isOpen && px >= 0 && px < trackW;
        var nx = trackX + Math.round(px) - 1;
        if (cursor.x != nx) cursor.x = nx;
    }

    function pxOf(step:Float):Float return (step - viewStart) * trackW / stepsVisible;

    function handleMouse():Void
    {
        var p = FlxG.mouse.getViewPosition(cam);
        var mx = p.x, my = p.y;
        p.put();
        if (mx < trackX || mx >= trackX + trackW || my < trackY || my >= trackY + TRACK_H) return;
        var wheel = FlxG.mouse.wheel;
        if (wheel != 0)
        {
            if (FlxG.keys.pressed.SHIFT) viewStart = Math.max(0, viewStart - wheel * stepsVisible * 0.15);
            else
            {
                var rel = (mx - trackX) / trackW;
                var anchor = viewStart + rel * stepsVisible;
                stepsVisible = Math.max(16, Math.min(2048, stepsVisible * (wheel > 0 ? 0.8 : 1.25)));
                viewStart = Math.max(0, anchor - rel * stepsVisible);
            }
            trackDirty = true;
            setPlayhead(playStep, false);
            return;
        }
        if (!FlxG.mouse.justPressed) return;
        var step = viewStart + (mx - trackX) / trackW * stepsVisible;
        if (my >= trackY + RULER_H)
        {
            var lane = Std.int((my - trackY - RULER_H) / LANE_H);
            var hit = -1;
            if (lane < 4)
                for (i in 0...doc.events.length)
                {
                    var e = doc.events[i];
                    if (ModchartDocument.laneOf(e.type) != lane) continue;
                    var x0 = trackX + pxOf(e.step);
                    var x1 = ModchartDocument.isTween(e.type) ? trackX + pxOf(e.step + e.time) : x0;
                    if (mx >= x0 - 4 && mx <= x1 + 4) hit = i;
                }
            if (hit >= 0) { selectEvent(hit); return; }
        }
        if (!FlxG.keys.pressed.SHIFT) step = Math.round(step);
        seek(step);
    }

    function seek(step:Float):Void
    {
        step = Math.max(0, step);
        if (onSeek != null) onSeek(step);
        setPlayhead(step, false);
    }

    // ---- edición ----

    function cycle(kind:Int):Void
    {
        var dir = FlxG.keys.pressed.SHIFT ? -1 : 1;
        switch (kind)
        {
            case 0: typeIdx = wrap(typeIdx + dir, ModchartDocument.EVENT_TYPES.length); propIdx = 0;
            case 1: shaderIdx = wrap(shaderIdx + dir, shaderList.length); propIdx = 0;
            case 2: propIdx = wrap(propIdx + dir, propList.length);
            case 3: easeIdx = wrap(easeIdx + dir, easeNames.length);
        }
        refreshChoices();
        refreshLabels();
    }

    static function wrap(i:Int, n:Int):Int
    {
        if (n <= 0) return 0;
        return (i % n + n) % n;
    }

    function refreshChoices():Void
    {
        shaderList = doc.shaderNames();
        if (shaderIdx >= shaderList.length) shaderIdx = 0;
        var t = ModchartDocument.EVENT_TYPES[typeIdx];
        propList = ModchartDocument.isShaderType(t) ? doc.uniformChoices(shaderList[shaderIdx])
            : (ModchartDocument.isModifierType(t) ? doc.modifierNames() : []);
        if (propIdx >= propList.length) propIdx = 0;
    }

    function refreshLabels():Void
    {
        var t = ModchartDocument.EVENT_TYPES[typeIdx];
        var isShader = ModchartDocument.isShaderType(t);
        var isMod = ModchartDocument.isModifierType(t);
        typeBtn.label = "Tipo: " + t;
        shaderBtn.label = isShader ? "Shader: " + (shaderList.length > 0 ? shaderList[shaderIdx] : "(ninguno)") : "Shader: -";
        propBtn.label = (isShader ? "Uniform: " : "Mod: ") + (propList.length > 0 ? propList[propIdx] : "(ninguno)");
        if (!isShader && !isMod) propBtn.label = "Uniform: -";
        easeBtn.label = ModchartDocument.isTween(t) ? "Ease: " + easeNames[easeIdx] : "Ease: -";
    }

    function parseNum(s:String):Float
    {
        if (s == null || s.length == 0) return Math.NaN;
        return Std.parseFloat(s);
    }

    function buildEvent(step:Float):DocEvent
    {
        var t = ModchartDocument.EVENT_TYPES[typeIdx];
        var e = ModchartDocument.newEvent(t, step);
        e.value = parseNum(valueInput.text);
        if (Math.isNaN(e.value)) { setStatus("Valor inválido", C_WARN); return null; }
        if (ModchartDocument.isShaderType(t))
        {
            if (shaderList.length == 0 || propList.length == 0) { setStatus("Sin shader/uniform: carga un modchart con Init o elige otro tipo", C_WARN); return null; }
            e.name = shaderList[shaderIdx];
            e.property = propList[propIdx];
        }
        else if (ModchartDocument.isModifierType(t))
        {
            if (propList.length == 0) { setStatus("Sin modificadores (noteModchart/Init)", C_WARN); return null; }
            e.name = propList[propIdx];
        }
        if (ModchartDocument.isTween(t))
        {
            e.time = parseNum(timeInput.text);
            if (Math.isNaN(e.time) || e.time < 0) { setStatus("Duración inválida (>= 0)", C_WARN); return null; }
            e.ease = easeNames[easeIdx];
            if (startInput.text.length > 0)
            {
                var sv = parseNum(startInput.text);
                if (Math.isNaN(sv)) { setStatus("Inicio inválido", C_WARN); return null; }
                e.startValue = sv;
            }
        }
        return e;
    }

    function placeAtPlayhead():Void
    {
        var step = Math.round((owner.paused ? playStep : readStep()) * 4) / 4;
        var e = buildEvent(step);
        if (e == null) return;
        sel = doc.add(e);
        stepInput.text = Std.string(step);
        setStatus('Evento añadido en step $step', C_OK);
    }

    function replaceSelected():Void
    {
        if (sel < 0 || sel >= doc.events.length) { setStatus("Selecciona un evento (clic en su marca)", C_WARN); return; }
        var step = parseNum(stepInput.text);
        if (Math.isNaN(step)) { setStatus("Step inválido", C_WARN); return; }
        var e = buildEvent(step);
        if (e == null) return;
        e.extra = doc.events[sel].extra.copy();
        sel = doc.replace(sel, e);
        setStatus("Evento reemplazado", C_OK);
    }

    function removeSelected():Void
    {
        if (sel < 0 || !doc.remove(sel)) { setStatus("Nada seleccionado", C_WARN); return; }
        sel = -1;
        setStatus("Evento borrado", C_DIM);
    }

    function selectEvent(i:Int):Void
    {
        sel = i;
        var e = doc.events[i];
        typeIdx = Std.int(Math.max(0, ModchartDocument.EVENT_TYPES.indexOf(e.type)));
        if (ModchartDocument.isShaderType(e.type)) shaderIdx = Std.int(Math.max(0, doc.shaderNames().indexOf(e.name)));
        refreshChoices();
        propIdx = Std.int(Math.max(0, propList.indexOf(ModchartDocument.isShaderType(e.type) ? e.property : e.name)));
        if (e.ease != null) easeIdx = Std.int(Math.max(0, easeNames.indexOf(e.ease)));
        stepInput.text = Std.string(e.step);
        valueInput.text = Std.string(e.value);
        timeInput.text = Std.string(e.time);
        startInput.text = e.startValue != null ? Std.string(e.startValue) : "";
        refreshLabels();
        trackDirty = true;
        setStatus('Seleccionado #${i + 1}: ${e.type} @${e.step}', C_DIM);
    }

    function applyNow():Void
    {
        var err = doc.validate();
        if (err.length > 0) { setStatus(err[0] + (err.length > 1 ? ' (+${err.length - 1})' : ""), C_WARN); return; }
        var res = onApply != null ? onApply() : null;
        if (res != null) { setStatus(res, C_WARN); return; }
        markApplied();
        setStatus("Aplicado al preview", C_OK);
    }

    function discardClick():Void
    {
        if (!discardArmed)
        {
            discardArmed = true;
            armTime = 3;
            discardBtn.label = "Confirmar descarte";
            return;
        }
        disarmDiscard();
        if (onDiscard != null) onDiscard();
        sel = -1;
        setStatus("Documento descartado (el chart no se tocó)", C_DIM);
    }

    function disarmDiscard():Void
    {
        discardArmed = false;
        discardBtn.label = "Descartar documento";
    }

    function saveAs(overwrite:Bool):Void
    {
        var res = doc.exportNew(pathInput.text, overwrite);
        if (res.ok)
        {
            pendingOverwrite = false;
            overwriteBtn.exists = false;
            setStatus("Guardado: " + res.path, C_OK);
        }
        else if (res.exists)
        {
            pendingOverwrite = true;
            overwriteBtn.exists = true;
            overwriteBtn.visible = true;
            overwriteBtn.active = true;
            setStatus("Ya existe: pulsa Sobrescribir para confirmar o cambia la ruta", C_WARN);
        }
        else setStatus(res.error, C_WARN);
    }

    function setStatus(msg:String, color:Int):Void
    {
        status.text = msg;
        status.color = color;
    }

    // ---- dibujo (solo al cambiar) ----

    inline function fillR(x:Float, y:Float, w:Float, h:Float, c:Int):Void
    {
        var x0 = Std.int(Math.max(0, x));
        var x1 = Std.int(Math.min(trackW, x + w));
        if (x1 <= x0) return;
        _rect.setTo(x0, y, x1 - x0, h);
        bd.fillRect(_rect, c);
    }

    function redraw():Void
    {
        trackDirty = false;
        if (bd == null) return;
        fillR(0, 0, trackW, TRACK_H, C_TRACK);
        for (i in 0...LANES) if (i % 2 == 0) fillR(0, RULER_H + i * LANE_H, trackW, LANE_H, C_LANE);

        var pps = trackW / stepsVisible;
        var first = Std.int(Math.floor(viewStart));
        var last = Std.int(Math.ceil(viewStart + stepsVisible));
        var used = 0;
        for (s in first...last + 1)
        {
            var x = (s - viewStart) * pps;
            if (s % STEPS_PER_MEASURE == 0)
            {
                fillR(x, RULER_H - 14, 1, 14, C_TEXT);
                if (used < LABEL_POOL) { var l = labels[used++]; l.text = "C" + (Std.int(s / STEPS_PER_MEASURE) + 1) + " s" + s; l.x = trackX + x + 3; l.visible = true; }
            }
            else if (s % 4 == 0)
            {
                fillR(x, RULER_H - 8, 1, 8, C_DIM);
                if (pps * 4 >= 44 && used < LABEL_POOL) { var l = labels[used++]; l.text = "b" + (Std.int(s / 4) + 1); l.x = trackX + x + 3; l.visible = true; }
            }
            else if (pps >= 6) fillR(x, RULER_H - 4, 1, 4, C_DIM);
        }
        for (i in used...LABEL_POOL) labels[i].visible = false;

        for (m in doc.markers)
        {
            var x = pxOf(m.step);
            if (x < -2 || x > trackW + 2) continue;
            var c = (m.kind == "bpm") ? C_WARN : ((m.kind == "section") ? C_EDGE : C_OK);
            fillR(x, RULER_H, 1, LANE_H * LANES, c);
        }
        for (m in doc.chartEvents)
        {
            var x = pxOf(m.step);
            if (x < -2 || x > trackW + 2) continue;
            fillR(x - 1, RULER_H + 4 * LANE_H + 2, 2, LANE_H - 4, C_DIM);
        }
        for (i in 0...doc.events.length)
        {
            var e = doc.events[i];
            var lane = ModchartDocument.laneOf(e.type);
            var x = pxOf(e.step);
            var tween = ModchartDocument.isTween(e.type);
            var x2 = tween ? pxOf(e.step + e.time) : x;
            if (x2 < -4 || x > trackW + 4) continue;
            var c = (i == sel) ? C_TEXT : (lane < 2 ? C_ZOOM : (tween ? C_TWEEN : C_SET));
            var y = RULER_H + lane * LANE_H;
            if (tween) fillR(x, y + 4, Math.max(1, x2 - x), 2, c);
            fillR(x - 1, y + 1, 3, LANE_H - 2, c);
        }
        track.dirty = true;
    }
}
