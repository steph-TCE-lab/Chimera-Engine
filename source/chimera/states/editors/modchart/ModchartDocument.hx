package chimera.states.editors.modchart;

import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import chimera.codename.VCModchart;

using StringTools;

typedef DocAttr = {k:String, v:String};

/** Evento de <Events>. startValue null = implícito (último valor asignado) hasta exportar. */
typedef DocEvent = {
    var type:String;
    var step:Float;
    var name:String;
    var property:String;
    var value:Float;
    var time:Float;
    var ease:String;
    var startValue:Null<Float>;
    var extra:Array<DocAttr>;
}

typedef DocInit = {type:String, attrs:Array<DocAttr>};

/** Marcador informativo (regla, BPM, secciones, eventos del chart). Nunca se exporta. */
typedef DocMarker = {step:Float, kind:String, label:String};

typedef DocCatalog = {
    var shaders:Array<String>;
    var modifiers:Array<String>;
    var uniforms:Map<String, Array<String>>;
    var defaults:Map<String, Float>;
}

typedef ExportResult = {ok:Bool, exists:Bool, error:String, path:String};

private typedef DocCommand = {removeIdx:Int, removed:DocEvent, insertIdx:Int, inserted:DocEvent};

/** Modelo Init + Events del modchart, independiente del chart de notas y de ChartingTake. */
class ModchartDocument
{
    public static final EVENT_TYPES:Array<String> = ["setShaderProperty", "tweenShaderProperty", "setModifierValue", "tweenModifierValue", "addCameraZoom", "addHUDZoom"];
    /** Valores de camera que entiende VCModchart (cualquier otro cae en camGame). */
    public static final CAMERA_VALUES:Array<String> = ["game", "camGame", "hud", "camHUD", "other", "camOther"];
    static final KNOWN_ATTRS:Array<String> = ["type", "step", "name", "property", "value", "time", "ease", "startValue"];

    public var rootName:String = "Modchart";
    public var noteModchart:Bool = false;
    public var init:Array<DocInit> = [];
    public var events(default, null):Array<DocEvent> = [];
    public var markers:Array<DocMarker> = [];
    public var chartEvents:Array<DocMarker> = [];
    public var totalSteps:Float = 0;
    public var catalog:DocCatalog = null;
    public var originalXml(default, null):String = null;
    /** Sube con cada cambio del modelo; la UI redibuja solo cuando cambia. */
    public var version(default, null):Int = 0;
    public var dirty(default, null):Bool = false;

    var undoStack:Array<DocCommand> = [];
    var redoStack:Array<DocCommand> = [];

    public function new() {}

    public static function newEvent(type:String, step:Float):DocEvent
        return {type: type, step: step, name: null, property: null, value: 0, time: 0, ease: null, startValue: null, extra: []};

    public static function cloneEvent(e:DocEvent):DocEvent
        return {type: e.type, step: e.step, name: e.name, property: e.property, value: e.value, time: e.time, ease: e.ease, startValue: e.startValue, extra: e.extra.copy()};

    public static function isTween(type:String):Bool return type == "tweenShaderProperty" || type == "tweenModifierValue";
    public static function isShaderType(type:String):Bool return type == "setShaderProperty" || type == "tweenShaderProperty";
    public static function isModifierType(type:String):Bool return type == "setModifierValue" || type == "tweenModifierValue";

    /** Pista visual: 0 Camera, 1 HUD, 2 Shaders, 3 Modifiers. */
    public static function laneOf(type:String):Int
    {
        return switch (type)
        {
            case "addCameraZoom": 0;
            case "addHUDZoom": 1;
            case "setShaderProperty" | "tweenShaderProperty": 2;
            default: 3;
        }
    }

    public static function attr(entry:DocInit, key:String):String
    {
        for (a in entry.attrs) if (a.k == key) return a.v;
        return null;
    }

    // ---- edición con undo/redo ----

    public function add(e:DocEvent):Int
    {
        var ev = cloneEvent(e);
        var idx = insertionIndex(ev.step);
        run({removeIdx: -1, removed: null, insertIdx: idx, inserted: ev});
        return idx;
    }

    public function replace(index:Int, e:DocEvent):Int
    {
        if (index < 0 || index >= events.length) return -1;
        var ev = cloneEvent(e);
        var old = events[index];
        events.splice(index, 1);
        var idx = insertionIndex(ev.step);
        events.insert(index, old);
        run({removeIdx: index, removed: old, insertIdx: idx, inserted: ev});
        return idx;
    }

    public function remove(index:Int):Bool
    {
        if (index < 0 || index >= events.length) return false;
        run({removeIdx: index, removed: events[index], insertIdx: -1, inserted: null});
        return true;
    }

    public function canUndo():Bool return undoStack.length > 0;
    public function canRedo():Bool return redoStack.length > 0;

    public function undo():Bool
    {
        if (undoStack.length == 0) return false;
        var c = undoStack.pop();
        if (c.insertIdx >= 0) events.splice(c.insertIdx, 1);
        if (c.removeIdx >= 0) events.insert(c.removeIdx, c.removed);
        redoStack.push(c);
        touch();
        return true;
    }

    public function redo():Bool
    {
        if (redoStack.length == 0) return false;
        var c = redoStack.pop();
        apply(c);
        undoStack.push(c);
        touch();
        return true;
    }

    function run(c:DocCommand):Void
    {
        apply(c);
        undoStack.push(c);
        if (undoStack.length > 200) undoStack.shift();
        redoStack = [];
        touch();
    }

    function apply(c:DocCommand):Void
    {
        if (c.removeIdx >= 0) events.splice(c.removeIdx, 1);
        if (c.insertIdx >= 0) events.insert(c.insertIdx, c.inserted);
    }

    function touch():Void { version++; dirty = true; }

    function insertionIndex(step:Float):Int
    {
        var j = events.length;
        while (j > 0 && events[j - 1].step > step) j--;
        return j;
    }

    // ---- catálogo ----

    public function setCatalogFrom(vc:VCModchart):Void
    {
        if (vc == null) { catalog = null; version++; return; }
        var c:DocCatalog = {shaders: vc.getShaderNames(), modifiers: vc.getModifierNames(), uniforms: new Map(), defaults: vc.getDefaults()};
        for (s in c.shaders) c.uniforms.set(s, vc.getUniformNames(s));
        catalog = c;
        version++;
    }

    public function shaderNames():Array<String>
    {
        var out:Array<String> = [];
        for (i in init) if (i.type == "initShader") addUnique(out, attr(i, "name"));
        if (catalog != null) for (s in catalog.shaders) addUnique(out, s);
        out.sort(compareStr);
        return out;
    }

    public function modifierNames():Array<String>
    {
        var out:Array<String> = [];
        for (i in init) if (i.type == "initModifier") addUnique(out, attr(i, "name"));
        if (catalog != null) for (m in catalog.modifiers) addUnique(out, m);
        out.sort(compareStr);
        return out;
    }

    /** Uniforms escalares sugeridos para la UI: catálogo del runtime + los ya usados en el documento. */
    public function uniformChoices(shader:String):Array<String>
    {
        var out:Array<String> = [];
        if (shader == null) return out;
        if (catalog != null && catalog.uniforms.exists(shader)) for (u in catalog.uniforms.get(shader)) addUnique(out, u);
        for (i in init) if (i.type == "setShaderProperty" && attr(i, "name") == shader) addUnique(out, attr(i, "property"));
        for (e in events) if (isShaderType(e.type) && e.name == shader) addUnique(out, e.property);
        out.sort(compareStr);
        return out;
    }

    static function addUnique(list:Array<String>, v:String):Void
    {
        if (v != null && v.length > 0 && list.indexOf(v) == -1) list.push(v);
    }

    static function compareStr(a:String, b:String):Int return a < b ? -1 : (a > b ? 1 : 0);

    // ---- validación ----

    public function validate():Array<String>
    {
        var out:Array<String> = [];
        var shaders = shaderNames();
        var mods = modifierNames();
        if (shaders.indexOf("colorswap") == -1) shaders.push("colorswap");
        for (i in init)
            if (i.type == "setCameraShader")
            {
                var cam = attr(i, "camera");
                var n = attr(i, "name");
                if (n == null || shaders.indexOf(n) == -1) out.push('Init setCameraShader: shader "$n" no existe');
                if (cam != null && CAMERA_VALUES.indexOf(cam) == -1) out.push('Init setCameraShader "$n": cámara "$cam" no válida (${CAMERA_VALUES.join("/")})');
            }
        for (idx in 0...events.length)
        {
            var e = events[idx];
            var tag = 'evento #${idx + 1} ${e.type} @${e.step}';
            if (EVENT_TYPES.indexOf(e.type) == -1) { out.push('$tag: tipo desconocido'); continue; }
            if (!Math.isFinite(e.step) || e.step < 0) out.push('$tag: step inválido');
            if (!Math.isFinite(e.value)) out.push('$tag: valor inválido');
            if (isShaderType(e.type))
            {
                if (e.name == null || shaders.indexOf(e.name) == -1) out.push('$tag: shader "${e.name}" no existe');
                else if (e.property == null || e.property.length == 0) out.push('$tag: falta uniform');
                else if (catalog != null && catalog.uniforms.exists(e.name))
                {
                    var known = catalog.uniforms.get(e.name);
                    if (known.length > 0 && known.indexOf(e.property) == -1) out.push('$tag: uniform "${e.property}" no existe en "${e.name}"');
                }
            }
            else if (isModifierType(e.type))
            {
                if (e.name == null || mods.indexOf(e.name) == -1) out.push('$tag: modificador "${e.name}" no existe');
            }
            if (isTween(e.type))
            {
                if (!Math.isFinite(e.time) || e.time < 0) out.push('$tag: duración debe ser >= 0');
                if (e.ease != null && e.ease.length > 0 && !VCModchart.isEaseName(e.ease)) out.push('$tag: easing "${e.ease}" no válido');
                if (e.startValue != null && !Math.isFinite(e.startValue)) out.push('$tag: startValue inválido');
            }
        }
        return out;
    }

    // ---- XML ----

    static inline function fmt(v:Float):String return Std.string(v);

    static function esc(s:String):String return StringTools.htmlEscape(s == null ? "" : s, true);

    static function numAttr(s:String):Float
    {
        if (s == null) return 0;
        var v = Std.parseFloat(s);
        return Math.isNaN(v) ? 0 : v;
    }

    static function keyOf(e:DocEvent):String
    {
        if (isShaderType(e.type)) return e.name + "." + e.property;
        if (isModifierType(e.type)) return e.name;
        return null;
    }

    /** startValue efectivo por evento, siguiendo el orden del documento igual que VCModchart.load(). */
    function resolveStarts():Array<Float>
    {
        var current:Map<String, Float> = new Map();
        if (catalog != null) for (k => v in catalog.defaults) current.set(k, v);
        for (i in init)
        {
            if (i.type == "setShaderProperty") current.set(attr(i, "name") + "." + attr(i, "property"), numAttr(attr(i, "value")));
            else if (i.type == "initModifier" && noteModchart) current.set(attr(i, "name"), numAttr(attr(i, "value")));
        }
        var out:Array<Float> = [];
        for (e in events)
        {
            var n = keyOf(e);
            var start = 0.0;
            if (n != null)
            {
                if (isTween(e.type))
                {
                    if (!current.exists(n)) current.set(n, 0);
                    start = e.startValue != null ? e.startValue : current.get(n);
                }
                else if (!current.exists(n)) current.set(n, e.value);
                current.set(n, e.value);
            }
            out.push(start);
        }
        return out;
    }

    /** explicitStart=true (exportar): tweens con startValue explícito y eventos ordenados por step. false (preview): orden del documento, startValue solo si fue explícito. */
    public function toXml(explicitStart:Bool = true):String
    {
        var starts = explicitStart ? resolveStarts() : null;
        var order = [for (i in 0...events.length) i];
        if (explicitStart)
            order.sort(function(a, b)
            {
                var d = events[a].step - events[b].step;
                return d < 0 ? -1 : (d > 0 ? 1 : a - b);
            });
        var sb = new StringBuf();
        sb.add('<$rootName noteModchart="${noteModchart}">\n');
        sb.add("  <Init>\n");
        for (i in init)
        {
            sb.add('    <Event type="${esc(i.type)}"');
            for (a in i.attrs) sb.add(' ${a.k}="${esc(a.v)}"');
            sb.add("/>\n");
        }
        sb.add("  </Init>\n  <Events>\n");
        for (idx in order)
        {
            var e = events[idx];
            sb.add('    <Event type="${e.type}" step="${fmt(e.step)}"');
            if (isShaderType(e.type)) sb.add(' name="${esc(e.name)}" property="${esc(e.property)}"');
            else if (isModifierType(e.type)) sb.add(' name="${esc(e.name)}"');
            sb.add(' value="${fmt(e.value)}"');
            if (isTween(e.type))
            {
                sb.add(' time="${fmt(e.time)}"');
                if (e.ease != null && e.ease.length > 0) sb.add(' ease="${esc(e.ease)}"');
                if (explicitStart) sb.add(' startValue="${fmt(starts[idx])}"');
                else if (e.startValue != null) sb.add(' startValue="${fmt(e.startValue)}"');
            }
            for (a in e.extra) sb.add(' ${a.k}="${esc(a.v)}"');
            sb.add("/>\n");
        }
        sb.add('  </Events>\n</$rootName>\n');
        return sb.toString();
    }

    /** Única escritura a disco. Si el destino existe y overwrite es false devuelve exists=true sin escribir. */
    public function exportNew(path:String, overwrite:Bool = false):ExportResult
    {
        if (path == null || path.trim().length == 0) return {ok: false, exists: false, error: "Ruta vacía", path: path};
        var errors = validate();
        if (errors.length > 0) return {ok: false, exists: false, error: errors[0] + (errors.length > 1 ? ' (+${errors.length - 1} más)' : ""), path: path};
        try
        {
            var abs = FileSystem.absolutePath(path.trim());
            if (FileSystem.exists(abs))
            {
                if (FileSystem.isDirectory(abs)) return {ok: false, exists: false, error: "La ruta es una carpeta", path: abs};
                if (!overwrite) return {ok: false, exists: true, error: "El archivo ya existe", path: abs};
            }
            makeDirs(Path.directory(abs));
            File.saveContent(abs, toXml(true));
            dirty = false;
            trace('[ModchartDocument] exportado: $abs');
            return {ok: true, exists: false, error: null, path: abs};
        }
        catch (e:Dynamic)
        {
            trace('[ModchartDocument] error al exportar: $e');
            return {ok: false, exists: false, error: Std.string(e), path: path};
        }
    }

    static function makeDirs(dir:String):Void
    {
        if (dir == null || dir.length == 0 || FileSystem.exists(dir)) return;
        var parent = Path.directory(dir);
        if (parent != dir) makeDirs(parent);
        FileSystem.createDirectory(dir);
    }

    public static function fromXml(text:String):ModchartDocument
    {
        var doc = new ModchartDocument();
        doc.originalXml = text;
        var xml = Xml.parse(text).firstElement();
        if (xml == null) throw "XML sin elemento raíz";
        doc.rootName = xml.nodeName;
        doc.noteModchart = (xml.get("noteModchart") == "true");
        for (list in xml.elementsNamed("Init"))
            for (ev in list.elementsNamed("Event"))
            {
                var entry:DocInit = {type: ev.get("type"), attrs: []};
                for (a in ev.attributes()) if (a != "type") entry.attrs.push({k: a, v: ev.get(a)});
                doc.init.push(entry);
            }
        for (list in xml.elementsNamed("Events"))
            for (ev in list.elementsNamed("Event"))
            {
                var type = ev.get("type");
                if (EVENT_TYPES.indexOf(type) == -1) { trace('[ModchartDocument] evento "$type" ignorado'); continue; }
                var e = newEvent(type, numAttr(ev.get("step")));
                e.name = ev.get("name");
                e.property = ev.get("property");
                e.value = numAttr(ev.get("value"));
                e.time = numAttr(ev.get("time"));
                e.ease = ev.get("ease");
                if (ev.exists("startValue")) e.startValue = numAttr(ev.get("startValue"));
                for (a in ev.attributes()) if (KNOWN_ATTRS.indexOf(a) == -1) e.extra.push({k: a, v: ev.get(a)});
                doc.events.push(e);
            }
        return doc;
    }

    /** Esqueleto desde el chart: marcadores por mapa de tempo (steps, nunca ms fijos), pistas vacías, noteModchart desactivado. */
    public static function fromChart(song:Dynamic):ModchartDocument
    {
        var doc = new ModchartDocument();
        doc.noteModchart = false;
        if (song == null) return doc;
        try
        {
            var cur:Float = (song.bpm != null && song.bpm > 0) ? song.bpm : 100;
            var sections:Array<Dynamic> = song.notes;
            var segs:Array<{step:Float, ms:Float, bpm:Float}> = [{step: 0, ms: 0, bpm: cur}];
            doc.markers.push({step: 0, kind: "start", label: 'Inicio ${cur} BPM'});
            var step = 0.0, ms = 0.0;
            if (sections != null)
                for (i in 0...sections.length)
                {
                    var sec:Dynamic = sections[i];
                    if (sec == null) continue;
                    if (sec.changeBPM == true && sec.bpm != null && sec.bpm > 0 && sec.bpm != cur)
                    {
                        cur = sec.bpm;
                        segs.push({step: step, ms: ms, bpm: cur});
                        doc.markers.push({step: step, kind: "bpm", label: '${cur} BPM'});
                    }
                    if (i > 0) doc.markers.push({step: step, kind: "section", label: Std.string(i + 1)});
                    var n = sectionSteps(sec);
                    ms += n * 15000 / cur;
                    step += n;
                }
            doc.totalSteps = step;
            doc.markers.push({step: step, kind: "end", label: "Fin"});
            var evs:Array<Dynamic> = song.events;
            if (evs != null)
                for (g in evs)
                    try
                    {
                        var t:Float = g[0];
                        var list:Array<Dynamic> = g[1];
                        var names:Array<String> = [];
                        for (x in list) names.push(Std.string(x[0]));
                        doc.chartEvents.push({step: stepFromMs(segs, t), kind: "event", label: names.join(", ")});
                    }
                    catch (e:Dynamic) {}
        }
        catch (e:Dynamic) { trace('[ModchartDocument] fromChart: $e'); }
        return doc;
    }

    static function sectionSteps(sec:Dynamic):Float
    {
        var ls:Dynamic = sec.lengthInSteps;
        if (ls != null && ls > 0) return ls;
        var sb:Dynamic = sec.sectionBeats;
        if (sb != null && sb > 0) return sb * 4;
        return 16;
    }

    static function stepFromMs(segs:Array<{step:Float, ms:Float, bpm:Float}>, ms:Float):Float
    {
        var seg = segs[0];
        for (s in segs) if (s.ms <= ms) seg = s;
        return seg.step + (ms - seg.ms) / (15000 / seg.bpm);
    }

    /** Descarta el contenido; los marcadores del chart se conservan. */
    public function clear():Void
    {
        init = [];
        events.splice(0, events.length);
        undoStack = [];
        redoStack = [];
        originalXml = null;
        dirty = false;
        version++;
    }
}
