package chimera.codename;

import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.addons.display.FlxRuntimeShader;
import flixel.math.FlxMath;
import flixel.math.FlxPoint;
import flixel.tweens.FlxEase;
import openfl.display.ShaderParameter;
import openfl.filters.ShaderFilter;
import chimera.backend.Conductor;
import chimera.backend.ClientPrefs;
import chimera.backend.Paths;
import chimera.backend.ShaderManager;
import chimera.backend.Song;
import chimera.objects.Note;
import chimera.objects.StrumNote;
import chimera.states.PlayState;
import chimera.states.editors.modchart.ModchartDocument;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/**
 * Runtime propio de Chimera para el formato modchart.xml (Init/Events) que usan mods como Voiid Chronicles.
 * Notas a 0.5 px/ms (Codename 0.45): se ajusta el uniform scrollSpeed; posiciones absolutas, no relativas al strum.
 */
class VCModchart
{
    static inline var TYPE_SET_SHADER = 0;
    static inline var TYPE_TWEEN_SHADER = 1;
    static inline var TYPE_SET_MOD = 2;
    static inline var TYPE_TWEEN_MOD = 3;
    static inline var TYPE_CAM_ZOOM = 4;
    static inline var TYPE_HUD_ZOOM = 5;

    var ps:PlayState;
    var shaders:Map<String, FlxRuntimeShader> = new Map();
    var shaderDefaults:Map<String, Float> = new Map();
    var iTimeShaders:Array<{shader:FlxRuntimeShader, iTime:Float, hasSpeed:Bool, speed:Float}> = [];
    var events:Array<ModEvent> = [];
    var eventIndex:Int = 0;
    var activeTweens:Array<ModEvent> = [];
    var addedFilters:Array<{cam:FlxCamera, filter:ShaderFilter}> = [];
    var baseGameZoom:Float = 1;
    var baseHudZoom:Float = 1;
    /** XML con el que se cargó esta instancia (null si no se usó load). */
    public var sourceText(default, null):String = null;
    /** Lista completa de eventos ordenada por step. Solo lectura: no modificar. */
    public var allEvents(get, never):Array<ModEvent>;
    function get_allEvents():Array<ModEvent> return events;
    var values:Map<String, Float> = new Map();

    var noteModchart:Bool = false;
    var modifiers:Array<Modifier> = [];
    var modifierByName:Map<String, Modifier> = new Map();
    var vertTable:Array<Array<String>> = [];
    var fragTable:Array<Array<String>> = [];
    var shaderPool:Array<Array<Array<FlxRuntimeShader>>> = [];
    var splashVertTable:Array<Array<String>> = [];
    var splashPool:Array<Array<Array<FlxRuntimeShader>>> = [];
    var noteShaders:Map<Note, FlxRuntimeShader> = new Map();
    var splashShaders:haxe.ds.ObjectMap<FlxSprite, {shader:FlxRuntimeShader, p:Int, col:Int}> = new haxe.ds.ObjectMap();
    var strumSides:Array<Int> = [];
    var keyCount:Int = 4;

    var perspectiveMatrix:Array<Float>;
    var viewMatrix:Array<Float> = [];
    var eye:Array<Float> = [0, 0, -0.71, 0];
    var lookAt:Array<Float> = [0, 0, 0, 0];
    var up:Array<Float> = [0, 1, 0, 0];
    var colorswap:FlxRuntimeShader = null;

    public var active(default, null):Bool = false;
    /** true si el modchart mueve las flechas/notas con shaders (noteModchart). */
    public function movesNotes():Bool return active && noteModchart;

    function new(ps:PlayState)
    {
        this.ps = ps;
        var fov = 90 * (Math.PI / 180);
        var focal = 1.0 * (1.0 / Math.tan(fov * 0.5));
        perspectiveMatrix = [focal, 0, 0, 0, 0, focal, 0, 0, 0, 0, 1.0, 1.0, 0, 0, 0, 0];
    }

    public static function tryCreate(ps:PlayState, ?difficulty:String):VCModchart
    {
        try
        {
            if (ps == null || PlayState.SONG == null || !ClientPrefs.shadersEnabled) return null;
            var path = resolvePath(difficulty);
            if (path == null) return null;
            var m = new VCModchart(ps);
            m.load(File.getContent(path));
            trace('[VCModchart] modchart.xml cargado: $path (${m.events.length} eventos, ${m.modifiers.length} modificadores, noteModchart=${m.noteModchart})');
            m.active = true;
            return m;
        }
        catch (e:Dynamic)
        {
            trace('[VCModchart] Error cargando modchart.xml: $e');
            return null;
        }
    }

    /** Ruta del modchart de la canción/dificultad activa (modchart-<dif>.xml o modchart.xml), o null. */
    public static function resolvePath(?difficulty:String):String
    {
        if (PlayState.SONG == null) return null;
        var folder = Paths.formatToSongPath(PlayState.SONG.song);
        var rel = Song.codenameSongRel(folder, null);
        if (rel == null) return null;
        var path:String = null;
        if (difficulty != null && difficulty.length > 0)
        {
            var p = Paths.modFolderPath(rel + "modchart-" + difficulty + ".xml");
            if (p != null && FileSystem.exists(p)) path = p;
        }
        if (path == null)
        {
            var p = Paths.modFolderPath(rel + "modchart.xml");
            if (p != null && FileSystem.exists(p)) path = p;
        }
        return path;
    }

    /** Runtime en memoria para la sesión de preview del editor: valida el documento y no lee disco. */
    public static function createPreview(ps:PlayState, doc:ModchartDocument):VCModchart
    {
        var m:VCModchart = null;
        try
        {
            if (ps == null || doc == null || PlayState.SONG == null || !ClientPrefs.shadersEnabled) return null;
            var errors = doc.validate();
            if (errors.length > 0) { trace('[VCModchart] createPreview: documento inválido: ${errors[0]}'); return null; }
            m = new VCModchart(ps);
            m.load(doc.toXml(false));
            trace('[VCModchart] preview en memoria (${m.events.length} eventos, ${m.modifiers.length} modificadores, noteModchart=${m.noteModchart})');
            m.active = true;
            return m;
        }
        catch (e:Dynamic)
        {
            trace('[VCModchart] Error creando preview: $e');
            if (m != null) try m.destroy() catch (e2:Dynamic) {}
            return null;
        }
    }

    /** Lee el XML: sección Init (shaders, cámaras, valores iniciales, modificadores) y sección Events (línea de tiempo). */
    function load(text:String):Void
    {
        sourceText = text;
        readStrumSides();
        final root = Xml.parse(text).firstElement();
        noteModchart = root.get("noteModchart") == "true";
        installColorswap();

        for (section in root.elementsNamed("Init"))
            for (node in section.elementsNamed("Event")) readInitNode(node);

        // Último valor asignado a cada propiedad, en orden de documento: es el inicio implícito de los tweens sin startValue.
        final lastValue:Map<String, Float> = [for (key => v in shaderDefaults) key => v];
        for (m in modifiers) lastValue.set(m.name, m.value);
        final flip = ClientPrefs.downScroll;
        for (section in root.elementsNamed("Events"))
            for (node in section.elementsNamed("Event"))
            {
                final parsed = readTimelineNode(node, lastValue, flip);
                if (parsed != null) events.push(parsed);
            }
        events.sort((a, b) -> a.step < b.step ? -1 : (a.step > b.step ? 1 : 0));

        if (noteModchart) initNoteModchart();
        resetValuesToDefault();
        if (colorswap != null) applyStageColorswap();
        if (ps.camGame != null) baseGameZoom = ps.camGame.zoom;
        if (ps.camHUD != null) baseHudZoom = ps.camHUD.zoom;
    }

    function readStrumSides():Void
    {
        final sides:Array<Dynamic> = Reflect.field(PlayState.SONG, "codenameStrumSides");
        strumSides = sides != null ? [for (side in sides) Std.int(side)] : [1, 0];
        keyCount = ps.keyCount > 0 ? ps.keyCount : 4;
    }

    /** colorswap está siempre disponible (hue 0) aunque el XML no lo declare. */
    function installColorswap():Void
    {
        colorswap = createShader("colorswap");
        if (colorswap == null) return;
        shaders.set("colorswap", colorswap);
        setUniform(colorswap, "hue", 0);
        shaderDefaults.set("colorswap.hue", 0);
    }

    function readInitNode(node:Xml):Void
    {
        final name = node.get("name");
        switch (node.get("type"))
        {
            case "initShader":
                final file = node.get("shader");
                final created = createShader(file);
                if (created == null) { trace('[VCModchart] shader "$file" no se pudo crear'); return; }
                shaders.set(name, created);
                loadShaderDefaults(name, file, created);
            case "setCameraShader":
                final target = shaders.get(name);
                final cam = cameraNamed(node.get("camera"));
                if (target != null && cam != null) addCameraShader(cam, target);
            case "setShaderProperty":
                shaderDefaults.set(name + "." + node.get("property"), num(node.get("value")));
            case "initModifier" if (noteModchart):
                registerModifier(node);
            default:
        }
    }

    function cameraNamed(id:String):FlxCamera
    {
        return switch (id)
        {
            case "hud" | "camHUD": ps.camHUD;
            case "other": ps.camOther;
            default: ps.camGame;
        }
    }

    function registerModifier(node:Xml):Void
    {
        final m:Modifier = {
            name: node.get("name"),
            value: num(node.get("value")),
            code: node.get("code"),
            strumLineID: intAttr(node, "strumLineID", -1),
            strumID: intAttr(node, "strumID", -1),
            defaultValue: node.exists("defaultValue") ? num(node.get("defaultValue")) : 0.0,
            autoDisable: node.get("autoDisable") == "true"
        };
        m.initial = m.value;
        modifiers.push(m);
        modifierByName.set(m.name, m);
    }

    static inline function intAttr(node:Xml, attr:String, fallback:Int):Int
        return node.exists(attr) ? Std.parseInt(node.get(attr)) : fallback;

    /** Convierte un nodo de Events en evento de la línea de tiempo; null si el tipo no se reconoce. */
    function readTimelineNode(node:Xml, lastValue:Map<String, Float>, flip:Bool):ModEvent
    {
        final kind = node.get("type");
        final at = num(node.get("step"));
        switch (kind)
        {
            case "addCameraZoom" | "addHUDZoom":
                return {type: kind == "addCameraZoom" ? TYPE_CAM_ZOOM : TYPE_HUD_ZOOM, step: at, name: null,
                    value: num(node.get("value")), time: 0, ease: null, startValue: 0};

            case "setShaderProperty" | "setModifierValue":
                final onShader = kind == "setShaderProperty";
                final key = onShader ? node.get("name") + "." + node.get("property") : node.get("name");
                final v = num(node.get("value"));
                if (onShader && !lastValue.exists(key)) shaderDefaults.set(key, v);
                lastValue.set(key, v);
                return {type: onShader ? TYPE_SET_SHADER : TYPE_SET_MOD, step: at, name: key, value: v, time: 0, ease: null, startValue: 0};

            case "tweenShaderProperty" | "tweenModifierValue":
                final onShader = kind == "tweenShaderProperty";
                final key = onShader ? node.get("name") + "." + node.get("property") : node.get("name");
                if (!lastValue.exists(key))
                {
                    lastValue.set(key, 0);
                    if (onShader) shaderDefaults.set(key, 0);
                }
                final target = num(node.get("value"));
                var from = node.exists("startValue") ? num(node.get("startValue")) : lastValue.get(key);
                var to = target;
                // DI_*: el valor se refleja con downscroll (solo en propiedades de shader).
                if (onShader && flip)
                {
                    if (node.get("DI_startValue") == "true") from = -from;
                    if (node.get("DI_value") == "true") to = -to;
                }
                lastValue.set(key, target);
                return {type: onShader ? TYPE_TWEEN_SHADER : TYPE_TWEEN_MOD, step: at <= -1 ? 0 : at, name: key, value: to,
                    time: num(node.get("time")), ease: getEase(node.get("ease")), startValue: from};

            default:
                return null;
        }
    }

    function loadShaderDefaults(name:String, file:String, s:FlxRuntimeShader):Void
    {
        var p = Paths.modFolderPath("shaders/" + file + ".txt");
        if (p == null || !FileSystem.exists(p)) return;
        var data:{shader:FlxRuntimeShader, iTime:Float, hasSpeed:Bool, speed:Float} = null;
        for (line in File.getContent(p).split("\n"))
        {
            var d = line.trim().split(" ");
            if (d.length < 2 || d[0].length == 0) continue;
            var v = num(d[1]);
            var key = name + "." + d[0];
            if (!shaderDefaults.exists(key)) shaderDefaults.set(key, v);
            setUniform(s, d[0], v);
            if (d[0] == "iTime") { if (data == null) data = {shader: s, iTime: 0, hasSpeed: false, speed: 1}; setUniform(s, "iTime", 0); }
            if (d[0] == "speed") { if (data == null) data = {shader: s, iTime: 0, hasSpeed: false, speed: 1}; data.hasSpeed = true; }
        }
        if (data != null) iTimeShaders.push(data);
    }

    function resetValuesToDefault():Void
    {
        for (key => v in shaderDefaults) setValue(key, v);
        for (m in modifiers) m.value = m.initial;
    }

    function applyStageColorswap():Void
    {
        if (ps.stage == null) return;
        for (m in ps.stage.members)
            if (m != null && Std.isOfType(m, FlxSprite))
            {
                var spr:FlxSprite = cast m;
                if (spr.shader == null) spr.shader = colorswap;
            }
    }

    function addCameraShader(cam:FlxCamera, s:FlxRuntimeShader):Void
    {
        var list = (cam.filters != null) ? cam.filters.copy() : [];
        var filter = new ShaderFilter(s);
        list.push(filter);
        cam.filters = list;
        addedFilters.push({cam: cam, filter: filter});
    }

    public function onStageChanged():Void
    {
        if (colorswap != null) applyStageColorswap();
    }

    public function update(elapsed:Float):Void
    {
        if (!active) return;
        var curStepFloat = Conductor.getStepFromTime(Conductor.songPosition);
        // Tweens en curso primero (están antes en la lista que cualquier evento por consumir), como el recorrido original.
        var t = 0;
        while (t < activeTweens.length)
        {
            var e = activeTweens[t];
            if (curStepFloat < e.step + e.time)
            {
                setValue(e.name, FlxMath.lerp(e.startValue, e.value, e.ease((curStepFloat - e.step) / e.time)));
                t++;
            }
            else
            {
                setValue(e.name, e.value);
                activeTweens.splice(t, 1);
            }
        }
        while (eventIndex < events.length)
        {
            var e = events[eventIndex];
            if (curStepFloat < e.step) break;
            eventIndex++;
            switch (e.type)
            {
                case TYPE_SET_SHADER | TYPE_SET_MOD:
                    setValue(e.name, e.value);
                case TYPE_TWEEN_SHADER | TYPE_TWEEN_MOD:
                    if (curStepFloat < e.step + e.time)
                    {
                        setValue(e.name, FlxMath.lerp(e.startValue, e.value, e.ease((curStepFloat - e.step) / e.time)));
                        activeTweens.push(e);
                    }
                    else setValue(e.name, e.value);
                case TYPE_CAM_ZOOM:
                    if (ps.camGame != null) ps.camGame.zoom += e.value;
                case TYPE_HUD_ZOOM:
                    if (ps.camHUD != null) ps.camHUD.zoom += e.value;
            }
        }

        for (d in iTimeShaders)
        {
            if (d.hasSpeed)
            {
                d.iTime += FlxG.elapsed * getUniform(d.shader, "speed", 1);
                setUniform(d.shader, "iTime", d.iTime);
            }
            else setUniform(d.shader, "iTime", Conductor.songPosition * 0.001);
        }

        if (noteModchart) updateNoteShaders();
    }

    /** Vuelve al estado inicial: defaults de shaders/modificadores, zoom base de camGame/camHUD y cursor de eventos en 0. */
    public function reset():Void
    {
        activeTweens = [];
        eventIndex = 0;
        resetValuesToDefault();
        for (d in iTimeShaders) { d.iTime = 0; setUniform(d.shader, "iTime", 0); }
        if (ps.camGame != null) ps.camGame.zoom = baseGameZoom;
        if (ps.camHUD != null) ps.camHUD.zoom = baseHudZoom;
    }

    /** reset() + estado en step. Los pulsos de zoom no se re-aplican: se muestra el valor en el playhead (zoom base). */
    public function seekTo(step:Float):Void
    {
        reset();
        applyEventsUpTo(step);
    }

    /** Estado en step sin tocar el zoom actual (previsualizar en pausa). El cursor de eventos queda listo para seguir reproduciendo. */
    public function applyAt(step:Float):Void
    {
        activeTweens = [];
        resetValuesToDefault();
        applyEventsUpTo(step);
    }

    function applyEventsUpTo(step:Float):Void
    {
        var lo = 0, hi = events.length;
        while (lo < hi)
        {
            var mid = (lo + hi) >> 1;
            if (events[mid].step <= step) lo = mid + 1; else hi = mid;
        }
        var running:Array<ModEvent> = [];
        for (i in 0...lo)
        {
            var e = events[i];
            switch (e.type)
            {
                case TYPE_SET_SHADER | TYPE_SET_MOD:
                    setValue(e.name, e.value);
                case TYPE_TWEEN_SHADER | TYPE_TWEEN_MOD:
                    if (step < e.step + e.time) running.push(e);
                    else setValue(e.name, e.value);
                default:
            }
        }
        for (e in running)
        {
            setValue(e.name, FlxMath.lerp(e.startValue, e.value, e.ease((step - e.step) / e.time)));
            activeTweens.push(e);
        }
        eventIndex = lo;
    }

    /** Quita solo los ShaderFilter añadidos por esta instancia (una asignación de filters por cámara). */
    public function removeCameraShaders():Void
    {
        if (addedFilters.length == 0) return;
        var cams:Array<FlxCamera> = [];
        for (a in addedFilters) if (cams.indexOf(a.cam) == -1) cams.push(a.cam);
        for (cam in cams)
        {
            try
            {
                if (cam == null || cam.filters == null) continue;
                var mine:Array<openfl.filters.BitmapFilter> = [];
                for (a in addedFilters) if (a.cam == cam) mine.push(a.filter);
                var keep = cam.filters.filter(function(f) return mine.indexOf(f) == -1);
                cam.filters = keep;
            }
            catch (e:Dynamic) { trace('[VCModchart] removeCameraShaders: $e'); }
        }
        addedFilters = [];
    }

    public function getShaderNames():Array<String>
    {
        var out:Array<String> = [for (k in shaders.keys()) k];
        out.sort(function(a, b) return a < b ? -1 : (a > b ? 1 : 0));
        return out;
    }

    public function getModifierNames():Array<String> return [for (m in modifiers) m.name];

    public static function getCameraNames():Array<String> return ["game", "hud", "other"];

    /** Uniforms escalares conocidos del shader: defaults del .txt/Init y parámetros FLOAT del programa. */
    public function getUniformNames(shaderName:String):Array<String>
    {
        var out:Array<String> = [];
        var seen:Map<String, Bool> = new Map();
        var prefix = shaderName + ".";
        for (k in shaderDefaults.keys())
            if (k.startsWith(prefix))
            {
                var u = k.substr(prefix.length);
                if (u != "iTime" && !seen.exists(u)) { seen.set(u, true); out.push(u); }
            }
        var s = shaders.get(shaderName);
        if (s != null)
            try
            {
                for (f in Reflect.fields(s.data))
                {
                    if (f.startsWith("openfl_") || f == "iTime" || seen.exists(f)) continue;
                    var p:Dynamic = Reflect.field(s.data, f);
                    if (p != null && p.type == openfl.display.ShaderParameterType.FLOAT) { seen.set(f, true); out.push(f); }
                }
            }
            catch (e:Dynamic) {}
        out.sort(function(a, b) return a < b ? -1 : (a > b ? 1 : 0));
        return out;
    }

    /** Valores por defecto: "shader.uniform" y nombre de modificador. */
    public function getDefaults():Map<String, Float>
    {
        var out:Map<String, Float> = new Map();
        for (k => v in shaderDefaults) out.set(k, v);
        for (m in modifiers) out.set(m.name, m.initial);
        return out;
    }

    function setValue(name:String, value:Float):Void
    {
        var m = modifierByName.get(name);
        if (m != null) { m.value = value; return; }
        var dot = name.indexOf(".");
        if (dot < 0) return;
        var s = shaders.get(name.substr(0, dot));
        if (s != null) setUniform(s, name.substr(dot + 1), value);
    }

    function initNoteModchart():Void
    {
        var fragCode = readShaderFile("notePerspective", ".frag");
        var vertCode = readShaderFile("notePerspective", ".vert");
        if (vertCode == null) { trace('[VCModchart] falta shaders/notePerspective.vert: modificadores de notas desactivados'); noteModchart = false; return; }
        if (fragCode == null) fragCode = "#pragma header\n#pragma modifierUniforms\nvoid main() { vec4 color = flixel_texture2D(bitmap, openfl_TextureCoordv);\n#pragma modifierFunctions\ngl_FragColor = color; }";
        vertCode = dedupeHeaderDecls(vertCode, VERT_HEADER_NAMES);
        fragCode = dedupeHeaderDecls(fragCode, FRAG_HEADER_NAMES);
        var lines = strumSides.length;
        for (p in 0...lines)
        {
            vertTable.push([]); fragTable.push([]); shaderPool.push([]);
            for (i in 0...keyCount)
            {
                var uv = "", fv = "", uf = "", ff = "";
                for (m in modifiers)
                {
                    if (!((m.strumLineID == -1 || m.strumLineID == p) && (m.strumID == -1 || m.strumID == i))) continue;
                    uv += "uniform float " + m.name + "_value;\n";
                    if (m.autoDisable)
                    {
                        var dv = Std.string(m.defaultValue);
                        if (dv.indexOf(".") == -1) dv += ".0";
                        fv += "if (" + m.name + "_value != " + dv + ") {" + m.code + "}";
                    }
                    else fv += m.code;
                }
                vertTable[p].push(vertCode.replace("#pragma modifierUniforms", uv).replace("#pragma modifierFunctions", fv));
                fragTable[p].push(fragCode.replace("#pragma modifierUniforms", uf).replace("#pragma modifierFunctions", ff));
                shaderPool[p].push([]);
            }
        }
        // El vert suma x/y en espacio local del sprite (antes de openfl_Matrix): el desplazamiento sale escalado y rotado.
        // Variante para splashes: o_local = S_splash^-1 * R(-ángulo) * (escalaStrum * o).
        for (p in 0...vertTable.length)
        {
            splashVertTable.push([]); splashPool.push([]);
            for (i in 0...vertTable[p].length)
            {
                splashVertTable[p].push(makeSplashVert(vertTable[p][i]));
                splashPool[p].push([]);
            }
        }
        if (splashVertTable.length > 0 && splashVertTable[0].length > 0 && splashVertTable[0][0] == null)
            trace('[VCModchart] notePerspective.vert sin el patrón de desplazamiento esperado: splashes usan el shader del strum');
    }

    static function makeSplashVert(code:String):String
    {
        var re = ~/pos\.x\s*\+=\s*x;\s*if\s*\(\s*downscroll\s*\)[^\n]*\n\s*pos\.y\s*\+=\s*y;\s*else\s*\n\s*pos\.y\s*-=\s*y;/;
        if (!re.match(code) || code.indexOf("uniform float screenY;") == -1) return null;
        var repl = "vec2 splOff = vec2(x, downscroll ? y : -y) * splashK;\n"
            + "\tsplOff = vec2(splOff.x * splashRot.x + splOff.y * splashRot.y, -splOff.x * splashRot.y + splOff.y * splashRot.x) / splashScale;\n"
            + "\tpos.x += splOff.x;\n\tpos.y += splOff.y;";
        code = re.replace(code, repl);
        return code.replace("uniform float screenY;", "uniform float screenY;\nuniform float splashK;\nuniform vec2 splashRot;\nuniform vec2 splashScale;");
    }

    function getSplashShader(p:Int, i:Int):FlxRuntimeShader
    {
        if (p < 0 || p >= splashVertTable.length || i < 0 || i >= splashVertTable[p].length || splashVertTable[p][i] == null)
            return getPerspectiveShader(p, i);
        var pool = splashPool[p][i];
        if (pool.length > 0) return pool.pop();
        var s = new chimera.backend.ErrorHandledShader.ErrorHandledRuntimeShader("notePerspectiveSplash", fragTable[p][i], splashVertTable[p][i]);
        setAttr(s, "vertexID", [0, 1, 2, 3]);
        setMat(s, "perspectiveMatrix", perspectiveMatrix);
        return s;
    }

    static final VERT_HEADER_NAMES = ["alpha", "colorMultiplier", "colorOffset", "hasColorTransform"];
    static final FRAG_HEADER_NAMES = ["hasTransform", "hasColorTransform"];

    static function dedupeHeaderDecls(code:String, names:Array<String>):String
    {
        var out = [];
        for (line in code.split("\n"))
        {
            var t = line.trim();
            var skip = false;
            for (n in names)
            {
                var re = new EReg("^(attribute|uniform|varying)\\s+\\w+\\s+" + n + "\\s*;", "");
                if (re.match(t)) { skip = true; break; }
            }
            if (!skip) out.push(line);
        }
        return out.join("\n");
    }

    function sideIndex(isPlayer:Bool):Int
    {
        for (p in 0...strumSides.length) if ((strumSides[p] == 0) == isPlayer && strumSides[p] != 2) return p;
        return isPlayer ? 1 : 0;
    }

    function getPerspectiveShader(p:Int, i:Int):FlxRuntimeShader
    {
        if (p < 0 || p >= shaderPool.length || i < 0 || i >= shaderPool[p].length) return null;
        var pool = shaderPool[p][i];
        if (pool.length > 0) return pool.pop();
        var s = new chimera.backend.ErrorHandledShader.ErrorHandledRuntimeShader("notePerspective", fragTable[p][i], vertTable[p][i]);
        setAttr(s, "vertexID", [0, 1, 2, 3]);
        setMat(s, "perspectiveMatrix", perspectiveMatrix);
        return s;
    }

    function updateNoteShaders():Void
    {
        updateViewMatrix();
        var hud = ps.camHUD;
        var downscroll = ClientPrefs.downScroll;
        var curBeat = Conductor.songPosition / Conductor.crochet;
        var songPos = Conductor.songPosition;
        var point = FlxPoint.get();
        for (g in 0...2)
        {
            var group = g == 0 ? ps.opponentStrums : ps.playerStrums;
            if (group == null) continue;
            var p = sideIndex(g == 1);
            for (strum in group.members)
            {
                if (strum == null) continue;
                var col = strum.noteData;
                if (strum.shader == null || !Std.isOfType(strum.shader, FlxRuntimeShader)) strum.shader = getPerspectiveShader(p, col);
                var s:FlxRuntimeShader = cast strum.shader;
                if (s == null) continue;
                applyCommon(s, p, col, songPos, curBeat, downscroll, false);
                setAttr(s, "noteCurPos", [0, 0, 0, 0]);
                setUniform(s, "scrollSpeed", 0);
                if (strum.frame != null) setVec(s, "frameUV", [strum.frame.uv.left, strum.frame.uv.top, strum.frame.uv.right, strum.frame.uv.bottom]);
                strum.getScreenPosition(point, hud);
                setUniform(s, "screenX", strum.origin.x + point.x - strum.offset.x);
                setUniform(s, "screenY", strum.origin.y + point.y - strum.offset.y);
                applyModifiers(s, p, col);
            }
        }

        updateSplashShaders(songPos, curBeat, downscroll, point, hud);

        var scrollBase = pixelSpeed() / 0.45;
        var alive = new Map<Note, Bool>();
        if (ps.notes != null)
            for (n in ps.notes.members)
            {
                if (n == null || !n.exists || !n.alive) continue;
                alive.set(n, true);
                var p = sideIndex(n.mustPress);
                var col = n.noteData;
                var s = noteShaders.get(n);
                if (s == null)
                {
                    s = getPerspectiveShader(p, col);
                    if (s == null) continue;
                    noteShaders.set(n, s);
                }
                if (n.shader != s) n.shader = s;
                applyCommon(s, p, col, songPos, curBeat, downscroll, n.isSustainNote);
                if (n.frame != null) setVec(s, "frameUV", [n.frame.uv.left, n.frame.uv.top, n.frame.uv.right, n.frame.uv.bottom]);
                var curPos = songPos - n.strumTime;
                var nextCurPos = curPos;
                if (n.isSustainNote) nextCurPos = n.isLastSustainPiece ? curPos - Conductor.stepCrochet * 0.5 : curPos - Conductor.stepCrochet;
                if (n.isSustainNote && n.wasHit && curPos >= 0) curPos = 0;
                n.getScreenPosition(point, hud);
                setUniform(s, "screenX", n.origin.x + point.x - n.offset.x);
                setUniform(s, "screenY", n.origin.y + point.y - n.offset.y);
                setAttr(s, "noteCurPos", [curPos, curPos, nextCurPos, nextCurPos]);
                setUniform(s, "scrollSpeed", scrollBase * n.multSpeed);
                applyModifiers(s, p, col);
            }
        point.put();

        var dead:Array<Note> = [];
        for (n => s in noteShaders) if (!alive.exists(n)) dead.push(n);
        for (n in dead)
        {
            var s = noteShaders.get(n);
            noteShaders.remove(n);
            if (n.shader == s) n.shader = null;
            var p = sideIndex(n.mustPress);
            var col = n.noteData;
            if (p >= 0 && p < shaderPool.length && col >= 0 && col < shaderPool[p].length) shaderPool[p][col].push(s);
        }
    }

    function updateSplashShaders(songPos:Float, curBeat:Float, downscroll:Bool, point:FlxPoint, hud:FlxCamera):Void
    {
        // Los strums solo se mueven en el vertex shader: se calcula por CPU dónde se ve su centro (réplica de
        // notePerspective.vert) y el splash se corre esa diferencia vía offset, que sus tweens no tocan.
        if (ps.splashOwner == null) return;
        var cache = new Map<StrumNote, Array<Float>>();
        for (sp => strum in ps.splashOwner)
        {
            if (sp == null || strum == null) continue;
            releaseSplashShader(sp);
            var visibleNow = sp.exists && sp.visible && sp.alpha > 0;
            var base = _splashBase.get(sp);
            if (!visibleNow)
            {
                if (base != null) { sp.offset.set(base[0], base[1]); _splashBase.remove(sp); }
                continue;
            }
            var g = (ps.playerStrums != null && ps.playerStrums.members.indexOf(strum) != -1) ? 1
                : ((ps.opponentStrums != null && ps.opponentStrums.members.indexOf(strum) != -1) ? 0 : -1);
            if (g < 0) continue;
            var d = cache.get(strum);
            if (d == null)
            {
                d = strumVisualDelta(strum, sideIndex(g == 1), strum.noteData, songPos, curBeat, downscroll, hud);
                if (d == null) d = [0, 0];
                cache.set(strum, d);
            }
            if (base == null) { base = [sp.offset.x, sp.offset.y]; _splashBase.set(sp, base); if (!_splashTraced) { _splashTraced = true; trace('[VCModchart] splashes siguen la posición visual del strum (CPU)'); } }
            sp.offset.set(base[0] - d[0], base[1] - d[1]);
        }
    }

    var _splashBase:haxe.ds.ObjectMap<FlxSprite, Array<Float>> = new haxe.ds.ObjectMap();
    var _cpuInterp:hscript.Interp = null;
    var _modExprs:Map<String, hscript.Expr> = new Map();
    var _modBad:Map<String, Bool> = new Map();
    var _tmpPt:FlxPoint = FlxPoint.get();

    /** Ejecuta en CPU el GLSL de los modificadores de (lado p, columna col); casi todos son "v += n_value;" o if/else. */
    function cpuModifierVars(p:Int, col:Int, songPos:Float, curBeat:Float, downscroll:Bool):Map<String, Float>
    {
        if (_cpuInterp == null)
        {
            _cpuInterp = new hscript.Interp();
            var v = _cpuInterp.variables;
            v.set("sin", Math.sin); v.set("cos", Math.cos); v.set("tan", Math.tan); v.set("abs", Math.abs);
            v.set("sqrt", Math.sqrt); v.set("pow", Math.pow); v.set("floor", Math.floor); v.set("ceil", Math.ceil);
            v.set("min", Math.min); v.set("max", Math.max); v.set("exp", Math.exp); v.set("log", Math.log);
            v.set("fract", function(a:Float) return a - Math.floor(a));
            v.set("mod", function(a:Float, b:Float) return a - b * Math.floor(a / b));
            v.set("clamp", function(a:Float, lo:Float, hi:Float) return a < lo ? lo : (a > hi ? hi : a));
            v.set("mix", function(a:Float, b:Float, t:Float) return a + (b - a) * t);
            v.set("radians", function(a:Float) return a * Math.PI / 180);
            v.set("PI", Math.PI);
        }
        var names = ["x", "y", "z", "a", "angleX", "angleY", "angleZ", "scaleX", "scaleY", "incomingAngleX", "incomingAngleY", "incomingAngleZ"];
        var v = _cpuInterp.variables;
        for (n in names) v.set(n, (n == "a" || n == "scaleX" || n == "scaleY") ? 1.0 : 0.0);
        v.set("curPos", 0.0); v.set("strumID", col * 1.0); v.set("strumLineID", p * 1.0);
        v.set("songPosition", songPos); v.set("curBeat", curBeat); v.set("downscroll", downscroll);
        v.set("scrollSpeed", 0.0); v.set("rad", Math.PI / 180);
        for (m in modifiers) v.set(m.name + "_value", m.value);
        for (m in modifiers)
        {
            if (!((m.strumLineID == -1 || m.strumLineID == p) && (m.strumID == -1 || m.strumID == col))) continue;
            if (m.autoDisable && m.value == m.defaultValue) continue;
            if (m.code == null || _modBad.exists(m.name)) continue;
            var e = _modExprs.get(m.name);
            if (e == null)
            {
                try
                {
                    var code = m.code.split("float ").join("var ").split("&lt;").join("<").split("&gt;").join(">");
                    e = new hscript.Parser().parseString(code);
                    _modExprs.set(m.name, e);
                }
                catch (err:Dynamic) { _modBad.set(m.name, true); trace('[VCModchart] modificador "${m.name}" no evaluable en CPU (splashes lo ignoran): $err'); continue; }
            }
            try { _cpuInterp.execute(e); }
            catch (err:Dynamic) { _modBad.set(m.name, true); trace('[VCModchart] modificador "${m.name}" falló en CPU: $err'); }
        }
        var out = new Map<String, Float>();
        for (n in names) { var val:Dynamic = v.get(n); out.set(n, (val == null) ? 0.0 : (val : Float)); }
        return out;
    }

    /** rotation3d() de notePerspective.vert aplicada a (x,y,z) con la semántica column-major de GLSL. */
    static function rot3(ax:Float, ay:Float, az:Float, angle:Float, px:Float, py:Float, pz:Float):Array<Float>
    {
        var len = Math.sqrt(ax * ax + ay * ay + az * az);
        ax /= len; ay /= len; az /= len;
        var s = Math.sin(angle), c = Math.cos(angle), oc = 1 - c;
        var m = [
            oc * ax * ax + c,       oc * ax * ay - az * s,  oc * az * ax + ay * s,  0.0,
            oc * ax * ay + az * s,  oc * ay * ay + c,       oc * ay * az - ax * s,  0.0,
            oc * az * ax - ay * s,  oc * ay * az + ax * s,  oc * az * az + c,       0.0,
            0.0, 0.0, 0.0, 1.0
        ];
        return [m[0] * px + m[4] * py + m[8] * pz, m[1] * px + m[5] * py + m[9] * pz, m[2] * px + m[6] * py + m[10] * pz];
    }

    static function mulMat4(m:Array<Float>, v:Array<Float>):Array<Float>
    {
        if (m == null || m.length < 16) return v;
        return [for (r in 0...4) m[r] * v[0] + m[4 + r] * v[1] + m[8 + r] * v[2] + m[12 + r] * v[3]];
    }

    function strumVisualDelta(strum:StrumNote, p:Int, col:Int, songPos:Float, curBeat:Float, downscroll:Bool, hud:FlxCamera):Array<Float>
    {
        if (strum.frame == null || hud == null) return null;
        var mv = cpuModifierVars(p, col, songPos, curBeat, downscroll);
        var fr = strum.frame;
        var cx = fr.frame.width / 2, cy = fr.frame.height / 2;
        strum.getScreenPosition(_tmpPt, hud);
        var sx = strum.origin.x + _tmpPt.x - strum.offset.x;
        var sy = strum.origin.y + _tmpPt.y - strum.offset.y;
        var rad = Math.PI / 180;
        // escala + rotación alrededor de screenX/Y (igual que el .vert, rama !isSustainNote)
        var q = rot3(0, 0, 1, mv.get("angleZ") * rad, (cx - sx) * mv.get("scaleX"), (cy - sy) * mv.get("scaleY"), 0);
        q = rot3(0, 1, 0, mv.get("angleY") * rad, q[0], q[1], q[2]);
        q = rot3(1, 0, 0, mv.get("angleX") * rad, q[0], q[1], q[2]);
        var lx = q[0] + sx + mv.get("x");
        var ly = q[1] + sy + (downscroll ? mv.get("y") : -mv.get("y"));
        var lz = mv.get("z") + q[2];
        var vis = localToCam(strum, fr, lx, ly, hud);
        vis = projectCam(vis[0], vis[1], lz, hud);
        var logic = localToCam(strum, fr, cx, cy, hud);
        return [vis[0] - logic[0], vis[1] - logic[1]];
    }

    /** Local del frame -> coords de cámara (FlxSprite.drawComplex: frame.offset, -origin, scale, angle, +pos). */
    function localToCam(spr:FlxSprite, fr:flixel.graphics.frames.FlxFrame, lx:Float, ly:Float, hud:FlxCamera):Array<Float>
    {
        var x = lx + fr.offset.x - spr.origin.x;
        var y = ly + fr.offset.y - spr.origin.y;
        x *= spr.scale.x; y *= spr.scale.y;
        if (spr.angle != 0)
        {
            var a = spr.angle * Math.PI / 180, c = Math.cos(a), s = Math.sin(a);
            var nx = x * c - y * s; y = x * s + y * c; x = nx;
        }
        spr.getScreenPosition(_tmpPt, hud);
        return [x + _tmpPt.x - spr.offset.x + spr.origin.x, y + _tmpPt.y - spr.offset.y + spr.origin.y];
    }

    /** Cámara -> NDC del stage -> perspectiveMatrix * viewMatrix (z como el .vert) -> de vuelta a coords de cámara. */
    function projectCam(cxp:Float, cyp:Float, z:Float, cam:FlxCamera):Array<Float>
    {
        var sc = FlxG.scaleMode.scale, so = FlxG.scaleMode.offset;
        var stW:Float = FlxG.stage.stageWidth, stH:Float = FlxG.stage.stageHeight;
        if (stW <= 0 || stH <= 0) return [cxp, cyp];
        var hw = cam.width / 2, hh = cam.height / 2;
        var wx = sc.x * (cam.zoom * (cxp - hw) + hw + cam.x) + so.x;
        var wy = sc.y * (cam.zoom * (cyp - hh) + hh + cam.y) + so.y;
        var nx = wx / stW * 2 - 1, ny = 1 - wy / stH * 2;
        var o = mulMat4(perspectiveMatrix, mulMat4(viewMatrix, [nx, ny, z * 0.001 * 1.5, 1.0]));
        if (o[3] == 0 || Math.isNaN(o[3])) return [cxp, cyp];
        var px = o[0] / o[3], py = o[1] / o[3];
        var wx2 = (px + 1) / 2 * stW, wy2 = (1 - py) / 2 * stH;
        return [((wx2 - so.x) / sc.x - cam.x - hw) / cam.zoom + hw, ((wy2 - so.y) / sc.y - cam.y - hh) / cam.zoom + hh];
    }

    var _splashTraced:Bool = false;
    var _splashOwnerTraced:Bool = false;

    function releaseSplashShader(sp:FlxSprite):Void
    {
        var cur = splashShaders.get(sp);
        if (cur == null) return;
        splashShaders.remove(sp);
        if (sp.shader == cur.shader) sp.shader = null;
        var usePool = (cur.p >= 0 && cur.p < splashVertTable.length && cur.col >= 0 && cur.col < splashVertTable[cur.p].length && splashVertTable[cur.p][cur.col] != null) ? splashPool : shaderPool;
        if (cur.p >= 0 && cur.p < usePool.length && cur.col >= 0 && cur.col < usePool[cur.p].length) usePool[cur.p][cur.col].push(cur.shader);
    }

    inline function pixelSpeed():Float
    {
        var rawSpeed:Null<Float> = PlayState.SONG.speed;
        var songSpeed:Float = (rawSpeed != null && rawSpeed > 0) ? rawSpeed : 1.0;
        return 0.5 * ClientPrefs.getGameplaySetting("scrollspeed", 1.0) * songSpeed * ps.eventScrollMult;
    }

    function applyCommon(s:FlxRuntimeShader, p:Int, col:Int, songPos:Float, curBeat:Float, downscroll:Bool, sustain:Bool):Void
    {
        setMat(s, "viewMatrix", viewMatrix);
        setUniform(s, "songPosition", songPos);
        setUniform(s, "curBeat", curBeat);
        setUniform(s, "strumID", col);
        setUniform(s, "strumLineID", p);
        setBool(s, "downscroll", downscroll);
        setBool(s, "isSustainNote", sustain);
    }

    function applyModifiers(s:FlxRuntimeShader, p:Int, col:Int):Void
    {
        for (m in modifiers)
            if ((m.strumLineID == -1 || m.strumLineID == p) && (m.strumID == -1 || m.strumID == col))
                setUniform(s, m.name + "_value", m.value);
    }

    /**
     * Matriz de vista (columna mayor) que consume el .vert de perspectiva. Convenciones necesarias para que los
     * modcharts existentes se vean igual: el eje Y del mundo se invierte, la traslación usa la Y del ojo sin invertir y
     * el vector lateral se escala con la componente homogénea 1 incluida en su longitud.
     */
    function updateViewMatrix():Void
    {
        final f = scaled(lookAt[0] - eye[0], eye[1] - lookAt[1], lookAt[2] - eye[2], 0);
        final s = scaled(up[1] * f[2] - up[2] * f[1], up[2] * f[0] - up[0] * f[2], up[0] * f[1] - up[1] * f[0], 1);
        final ux = f[1] * s[2] - f[2] * s[1];
        final uy = f[2] * s[0] - f[0] * s[2];
        final uz = f[0] * s[1] - f[1] * s[0];
        final ex = -eye[0], ey = eye[1], ez = -eye[2];
        viewMatrix = [
            s[0], ux, f[0], 0,
            s[1], uy, f[1], 0,
            s[2], uz, f[2], 0,
            s[0] * ex + s[1] * ey + s[2] * ez, ux * ex + uy * ey + uz * ez, f[0] * ex + f[1] * ey + f[2] * ez, 1
        ];
    }

    /** (x, y, z) dividido por la longitud de (x, y, z, w); sin cambios si esa longitud es 0. */
    static function scaled(x:Float, y:Float, z:Float, w:Float):Array<Float>
    {
        final len = Math.sqrt(x * x + y * y + z * z + w * w);
        return len == 0 ? [x, y, z] : [x / len, y / len, z / len];
    }

    function createShader(file:String):FlxRuntimeShader
    {
        var frag = readShaderFile(file, ".frag");
        var vert = readShaderFile(file, ".vert");
        if (frag == null && vert == null) return null;
        if (vert == null) return ShaderManager.instance.createInstance(file);
        try
        {
            var s = new chimera.backend.ErrorHandledShader.ErrorHandledRuntimeShader(file,
                frag != null ? dedupeHeaderDecls(frag, FRAG_HEADER_NAMES) : null, dedupeHeaderDecls(vert, VERT_HEADER_NAMES));
            return s;
        }
        catch (e:Dynamic) { trace('[VCModchart] Error creando shader "$file": $e'); return null; }
    }

    static function readShaderFile(name:String, ext:String):String
    {
        var p = Paths.modFolderPath("shaders/" + name + ext);
        if (p == null || !FileSystem.exists(p)) return null;
        try { return File.getContent(p); } catch (e:Dynamic) { return null; }
    }

    public static function setUniform(s:FlxRuntimeShader, name:String, v:Float):Void
    {
        if (s == null || !Math.isFinite(v)) return;
        var field:Dynamic = Reflect.field(s.data, name);
        if (field == null) return;
        if (field.type == openfl.display.ShaderParameterType.FLOAT)
        {
            var param:openfl.display.ShaderParameter<Float> = cast field;
            var values = param.value;
            if (values == null || values.length != 1) param.value = [v];
            else values[0] = v;
            return;
        }
        CodenameShader.setParam(s, name, v);
    }

    static function getUniform(s:FlxRuntimeShader, name:String, def:Float):Float
    {
        var p:Dynamic = Reflect.field(s.data, name);
        if (p == null || p.value == null || p.value.length == 0) return def;
        var x:Dynamic = p.value[0];
        return Std.isOfType(x, Bool) ? (x ? 1 : 0) : x;
    }

    static inline function setBool(s:FlxRuntimeShader, name:String, v:Bool):Void
    {
        var p:Dynamic = Reflect.field(s.data, name);
        if (p != null) p.value = [v];
    }

    static inline function setVec(s:FlxRuntimeShader, name:String, v:Array<Float>):Void
    {
        var p:Dynamic = Reflect.field(s.data, name);
        if (p != null) p.value = v;
    }

    static inline function setMat(s:FlxRuntimeShader, name:String, v:Array<Float>):Void
    {
        var p:Dynamic = Reflect.field(s.data, name);
        if (p != null) p.value = v;
    }

    static inline function setAttr(s:FlxRuntimeShader, name:String, v:Array<Float>):Void
    {
        var p:Dynamic = Reflect.field(s.data, name);
        if (p != null) p.value = v;
    }

    static inline function num(s:String):Float
    {
        if (s == null) return 0;
        var v = Std.parseFloat(s);
        return Math.isNaN(v) ? 0 : v;
    }

    static var easeMap:Map<String, Float->Float> = null;
    static var easeNames:Array<String> = null;

    static function initEases():Void
    {
        easeMap = new Map();
        easeNames = [];
        var reg = function(name:String, f:Float->Float) { easeMap.set(name.toLowerCase(), f); easeNames.push(name); };
        reg("linear", FlxEase.linear);
        reg("backIn", FlxEase.backIn); reg("backInOut", FlxEase.backInOut); reg("backOut", FlxEase.backOut);
        reg("bounceIn", FlxEase.bounceIn); reg("bounceInOut", FlxEase.bounceInOut); reg("bounceOut", FlxEase.bounceOut);
        reg("circIn", FlxEase.circIn); reg("circInOut", FlxEase.circInOut); reg("circOut", FlxEase.circOut);
        reg("cubeIn", FlxEase.cubeIn); reg("cubeInOut", FlxEase.cubeInOut); reg("cubeOut", FlxEase.cubeOut);
        reg("elasticIn", FlxEase.elasticIn); reg("elasticInOut", FlxEase.elasticInOut); reg("elasticOut", FlxEase.elasticOut);
        reg("expoIn", FlxEase.expoIn); reg("expoInOut", FlxEase.expoInOut); reg("expoOut", FlxEase.expoOut);
        reg("quadIn", FlxEase.quadIn); reg("quadInOut", FlxEase.quadInOut); reg("quadOut", FlxEase.quadOut);
        reg("quartIn", FlxEase.quartIn); reg("quartInOut", FlxEase.quartInOut); reg("quartOut", FlxEase.quartOut);
        reg("quintIn", FlxEase.quintIn); reg("quintInOut", FlxEase.quintInOut); reg("quintOut", FlxEase.quintOut);
        reg("sineIn", FlxEase.sineIn); reg("sineInOut", FlxEase.sineInOut); reg("sineOut", FlxEase.sineOut);
        reg("smoothStepIn", FlxEase.smoothStepIn);
        reg("smoothStepInOut", FlxEase.smoothStepInOut);
        reg("smoothStepOut", FlxEase.smoothStepInOut); // vcModcharts.getEase mapea ambos a smoothStepInOut
        reg("smootherStepIn", FlxEase.smootherStepIn); reg("smootherStepInOut", FlxEase.smootherStepInOut); reg("smootherStepOut", FlxEase.smootherStepOut);
    }

    /** Easings aceptados por el atributo ease (sin distinguir mayúsculas). */
    public static function getEaseNames():Array<String>
    {
        if (easeMap == null) initEases();
        return easeNames.copy();
    }

    public static function isEaseName(name:String):Bool
    {
        if (easeMap == null) initEases();
        return name != null && easeMap.exists(name.toLowerCase());
    }

    static function getEase(ease:String):Float->Float
    {
        if (ease == null) return FlxEase.linear;
        if (easeMap == null) initEases();
        var f = easeMap.get(ease.toLowerCase());
        return f != null ? f : FlxEase.linear;
    }

    public function destroy():Void
    {
        active = false;
        removeCameraShaders();
        if (colorswap != null && ps != null && ps.stage != null)
            try
            {
                for (m in ps.stage.members)
                    if (m != null && Std.isOfType(m, FlxSprite))
                    {
                        var spr:FlxSprite = cast m;
                        if (spr.shader == colorswap) spr.shader = null;
                    }
            }
            catch (e:Dynamic) {}
        activeTweens = [];
        eventIndex = 0;
        for (n => s in noteShaders) if (n != null && n.shader == s) n.shader = null;
        noteShaders.clear();
        for (sp => cur in splashShaders) if (sp != null && sp.shader == cur.shader) sp.shader = null;
        splashShaders = new haxe.ds.ObjectMap();
        shaderPool = [];
        splashPool = [];
        events = [];
        shaders.clear();
        iTimeShaders = [];
    }
}

typedef ModEvent = {
    var type:Int;
    var step:Float;
    var name:String;
    var value:Float;
    var time:Float;
    var ease:Float->Float;
    var startValue:Float;
}

typedef Modifier = {
    var name:String;
    var value:Float;
    var code:String;
    var strumLineID:Int;
    var strumID:Int;
    var defaultValue:Float;
    var autoDisable:Bool;
    @:optional var initial:Float;
}
