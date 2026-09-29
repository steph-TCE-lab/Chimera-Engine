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
import sys.FileSystem;
import sys.io.File;

using StringTools;

/**
 * Ronda 88: runtime nativo del formato modchart.xml de Voiid Chronicles (Codename). Réplica de
 * songs/vcModcharts.hx + data/scripts/modchartManager.hx del mod:
 *  - <Init>: initShader (shaders/<x>.frag + defaults de shaders/<x>.txt), setCameraShader, setShaderProperty,
 *    initModifier (código GLSL insertado en shaders/notePerspective.vert/.frag por strumLine y columna).
 *  - <Events>: setShaderProperty / tweenShaderProperty / setModifierValue / tweenModifierValue /
 *    addCameraZoom / addHUDZoom, en steps (curStepFloat), con el mismo lerp que el script.
 *  - noteModchart="true": cada strum y nota recibe un shader de perspectiva propio (atributos vertexID y
 *    noteCurPos por vértice, uniforms de posición/tiempo y <modificador>_value).
 * Diferencias con Chimera: las notas viajan a 0.5 px/ms (Codename 0.45) -> el uniform scrollSpeed se ajusta
 * para que "y -= curPos*0.45*scrollSpeed" siga anulando el desplazamiento del motor; las posiciones de
 * notas son absolutas (en Codename son relativas al strum), así que screenX/Y no suman el strum.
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
    var values:Map<String, Float> = new Map();

    // Modificadores de notas
    var noteModchart:Bool = false;
    var modifiers:Array<Modifier> = [];
    var modifierByName:Map<String, Modifier> = new Map();
    var vertTable:Array<Array<String>> = [];
    var fragTable:Array<Array<String>> = [];
    var shaderPool:Array<Array<Array<FlxRuntimeShader>>> = [];
    // Ronda 146: variante para splashes (desplazamiento del modchart convertido a su escala/rotación)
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

    function new(ps:PlayState)
    {
        this.ps = ps;
        var fov = 90 * (Math.PI / 180);
        var focal = 1.0 * (1.0 / Math.tan(fov * 0.5));
        perspectiveMatrix = [focal, 0, 0, 0, 0, focal, 0, 0, 0, 0, 1.0, 1.0, 0, 0, 0, 0];
    }

    /** Crea el runtime si la canción Codename tiene modchart.xml (o modchart-<dif>.xml). null si no. */
    public static function tryCreate(ps:PlayState, ?difficulty:String):VCModchart
    {
        try
        {
            if (ps == null || PlayState.SONG == null || !ClientPrefs.shadersEnabled) return null;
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

    // ------------------------------------------------------------ carga

    function load(text:String):Void
    {
        var sides:Array<Dynamic> = Reflect.field(PlayState.SONG, "codenameStrumSides");
        if (sides != null) for (s in sides) strumSides.push(Std.int(s));
        else strumSides = [1, 0];
        keyCount = (ps.keyCount > 0) ? ps.keyCount : 4;

        var xml = Xml.parse(text).firstElement();
        noteModchart = (xml.get("noteModchart") == "true");

        // colorswap de los sprites del stage (vcModcharts.loadEvents)
        colorswap = createShader("colorswap");
        if (colorswap != null)
        {
            shaders.set("colorswap", colorswap);
            setUniform(colorswap, "hue", 0);
            shaderDefaults.set("colorswap.hue", 0);
        }

        for (list in xml.elementsNamed("Init"))
            for (ev in list.elementsNamed("Event"))
            {
                switch (ev.get("type"))
                {
                    case "initShader":
                        var file = ev.get("shader");
                        var s = createShader(file);
                        if (s == null) { trace('[VCModchart] shader "$file" no se pudo crear'); continue; }
                        shaders.set(ev.get("name"), s);
                        loadShaderDefaults(ev.get("name"), file, s);
                    case "setCameraShader":
                        var s = shaders.get(ev.get("name"));
                        if (s == null) continue;
                        var camName = ev.get("camera");
                        var cam:FlxCamera = ps.camGame;
                        if (camName == "hud" || camName == "camHUD") cam = ps.camHUD;
                        else if (camName == "other") cam = ps.camOther;
                        if (cam != null) addCameraShader(cam, s);
                    case "setShaderProperty":
                        shaderDefaults.set(ev.get("name") + "." + ev.get("property"), num(ev.get("value")));
                    case "initModifier":
                        if (!noteModchart) continue;
                        var m:Modifier = {
                            name: ev.get("name"),
                            value: num(ev.get("value")),
                            code: ev.get("code"),
                            strumLineID: ev.exists("strumLineID") ? Std.parseInt(ev.get("strumLineID")) : -1,
                            strumID: ev.exists("strumID") ? Std.parseInt(ev.get("strumID")) : -1,
                            defaultValue: ev.exists("defaultValue") ? num(ev.get("defaultValue")) : 0.0,
                            autoDisable: ev.exists("autoDisable") ? ev.get("autoDisable") == "true" : false
                        };
                        m.initial = m.value;
                        modifiers.push(m);
                        modifierByName.set(m.name, m);
                }
            }

        // valores actuales al procesar la lista (startValue implícito = último valor asignado)
        var current:Map<String, Float> = new Map();
        for (k => v in shaderDefaults) current.set(k, v);
        for (m in modifiers) current.set(m.name, m.value);

        var downscroll = ClientPrefs.downScroll;
        for (list in xml.elementsNamed("Events"))
            for (ev in list.elementsNamed("Event"))
            {
                var type = ev.get("type");
                switch (type)
                {
                    case "setShaderProperty" | "setModifierValue":
                        var n = (type == "setShaderProperty") ? ev.get("name") + "." + ev.get("property") : ev.get("name");
                        var v = num(ev.get("value"));
                        if (!current.exists(n)) { current.set(n, v); if (type == "setShaderProperty") shaderDefaults.set(n, v); }
                        events.push({type: (type == "setShaderProperty") ? TYPE_SET_SHADER : TYPE_SET_MOD, step: num(ev.get("step")), name: n, value: v, time: 0, ease: null, startValue: 0});
                        current.set(n, v);
                    case "tweenShaderProperty" | "tweenModifierValue":
                        var n = (type == "tweenShaderProperty") ? ev.get("name") + "." + ev.get("property") : ev.get("name");
                        if (!current.exists(n)) { current.set(n, 0); if (type == "tweenShaderProperty") shaderDefaults.set(n, 0); }
                        var e:ModEvent = {
                            type: (type == "tweenShaderProperty") ? TYPE_TWEEN_SHADER : TYPE_TWEEN_MOD,
                            step: num(ev.get("step")), name: n, value: num(ev.get("value")), time: num(ev.get("time")),
                            ease: getEase(ev.get("ease")),
                            startValue: ev.exists("startValue") ? num(ev.get("startValue")) : current.get(n)
                        };
                        if (type == "tweenShaderProperty" && downscroll)
                        {
                            if (ev.get("DI_startValue") == "true") e.startValue *= -1;
                            if (ev.get("DI_value") == "true") e.value *= -1;
                        }
                        if (e.step <= -1) e.step = 0;
                        events.push(e);
                        current.set(n, num(ev.get("value")));
                    case "addCameraZoom" | "addHUDZoom":
                        events.push({type: (type == "addCameraZoom") ? TYPE_CAM_ZOOM : TYPE_HUD_ZOOM, step: num(ev.get("step")), name: null, value: num(ev.get("value")), time: 0, ease: null, startValue: 0});
                }
            }
        events.sort(function(a, b) return a.step < b.step ? -1 : (a.step > b.step ? 1 : 0));

        if (noteModchart) initNoteModchart();
        resetValuesToDefault();
        if (colorswap != null) applyStageColorswap();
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
        list.push(new ShaderFilter(s));
        cam.filters = list;
    }

    /** onStageChanged de vcModcharts: colorswap a los sprites del stage nuevo. */
    public function onStageChanged():Void
    {
        if (colorswap != null) applyStageColorswap();
    }

    // ------------------------------------------------------------ update

    public function update(elapsed:Float):Void
    {
        if (!active) return;
        var curStepFloat = Conductor.getStepFromTime(Conductor.songPosition);
        var i = 0;
        while (i < events.length)
        {
            var e = events[i];
            if (curStepFloat < e.step) break;
            switch (e.type)
            {
                case TYPE_SET_SHADER | TYPE_SET_MOD:
                    setValue(e.name, e.value);
                    events.splice(i, 1);
                    continue;
                case TYPE_TWEEN_SHADER | TYPE_TWEEN_MOD:
                    if (curStepFloat < e.step + e.time)
                    {
                        var l = (curStepFloat - e.step) / e.time;
                        setValue(e.name, FlxMath.lerp(e.startValue, e.value, e.ease(l)));
                    }
                    else
                    {
                        setValue(e.name, e.value);
                        events.splice(i, 1);
                        continue;
                    }
                case TYPE_CAM_ZOOM:
                    if (ps.camGame != null) ps.camGame.zoom += e.value;
                    events.splice(i, 1);
                    continue;
                case TYPE_HUD_ZOOM:
                    if (ps.camHUD != null) ps.camHUD.zoom += e.value;
                    events.splice(i, 1);
                    continue;
            }
            i++;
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

    function setValue(name:String, value:Float):Void
    {
        var m = modifierByName.get(name);
        if (m != null) { m.value = value; return; }
        var dot = name.indexOf(".");
        if (dot < 0) return;
        var s = shaders.get(name.substr(0, dot));
        if (s != null) setUniform(s, name.substr(dot + 1), value);
    }

    // ------------------------------------------------------------ notas (modchartManager.hx)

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
        // Ronda 146: el vert suma x/y en espacio LOCAL del sprite (antes de openfl_Matrix) -> el desplazamiento sale
        // multiplicado por la escala y rotado por el ángulo de cada sprite. Strums y splashes tienen escala/ángulo
        // distintos (splash genérico rotado -90/180/0/90) -> el splash no seguía a la flecha visual. La variante
        // convierte el desplazamiento: o_local = S_splash^-1 * R(-ángulo) * (escalaStrum * o).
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

    /** Quita declaraciones que el header de FlxGraphicsShader ya trae (Codename no las incluye en el suyo). */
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
        var groups = [ps.opponentStrums, ps.playerStrums];
        for (g in 0...2)
        {
            var group = groups[g];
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

        // devolver al pool los shaders de notas que ya no están vivas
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

    /**
     * Ronda 137: los strums se mueven solo en el vertex shader (x/y/z del modchart), así que los splashes salían en
     * la posición lógica del strum. Cada splash visible recibe un shader de perspectiva de su strum (mismo lado y
     * columna, mismos modificadores), con su propio frame y centro (= centro del strum). Equivale al arreglo de
     * splashes de modchartManager.hx (splash.shader = strum.shader), pero con frameUV propio.
     */
    function updateSplashShaders(songPos:Float, curBeat:Float, downscroll:Bool, point:FlxPoint, hud:FlxCamera):Void
    {
        // Ronda 149: los splashes ya NO usan shader. El shader de perspectiva suma el desplazamiento en espacio local del
        // sprite y su pivote depende del tamaño/posición del sprite -> con otro tamaño/ángulo nunca coincidía del todo.
        // Ahora se calcula por CPU dónde se VE el centro de cada strum (réplica de notePerspective.vert: modificadores,
        // rotación/escala, matriz del sprite, cámara, perspectiveMatrix * viewMatrix) y el splash se corre esa diferencia
        // vía offset (los tweens del splash no tocan offset). Solo se calcula para strums con un splash visible.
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

    /** Ejecuta en CPU el código GLSL de los modificadores de (lado p, columna col). Casi todos son "v += n_value;" o if/else. */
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

    /** Diferencia (en coords de cámara) entre dónde se VE el centro del strum y dónde está lógicamente. */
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

    function updateViewMatrix():Void
    {
        var forward = normalize([lookAt[0] - eye[0], (-lookAt[1]) - (-eye[1]), lookAt[2] - eye[2], 0]);
        var right = normalize(cross(up, forward));
        var upv = cross(forward, right);
        var negEye = [-eye[0], eye[1], -eye[2], -eye[3]];
        viewMatrix = [
            right[0], upv[0], forward[0], 0,
            right[1], upv[1], forward[1], 0,
            right[2], upv[2], forward[2], 0,
            dot(right, negEye), dot(upv, negEye), dot(forward, negEye), 1
        ];
    }

    static function normalize(v:Array<Float>):Array<Float>
    {
        var mag = Math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2] + v[3] * v[3]);
        if (mag == 0) return v;
        return [v[0] / mag, v[1] / mag, v[2] / mag, v[3] / mag];
    }
    static function cross(a:Array<Float>, b:Array<Float>):Array<Float>
        return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0], 1];
    static function dot(a:Array<Float>, b:Array<Float>):Float
        return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];

    // ------------------------------------------------------------ helpers de shader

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
        if (s == null) return;
        // Ronda 136: sin Std.isOfType(ShaderParameter) (falla en este build; ver CodenameShader.paramKind)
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

    static function getEase(ease:String):Float->Float
    {
        if (ease == null) return FlxEase.linear;
        return switch (ease.toLowerCase())
        {
            case 'backin': FlxEase.backIn;
            case 'backinout': FlxEase.backInOut;
            case 'backout': FlxEase.backOut;
            case 'bouncein': FlxEase.bounceIn;
            case 'bounceinout': FlxEase.bounceInOut;
            case 'bounceout': FlxEase.bounceOut;
            case 'circin': FlxEase.circIn;
            case 'circinout': FlxEase.circInOut;
            case 'circout': FlxEase.circOut;
            case 'cubein': FlxEase.cubeIn;
            case 'cubeinout': FlxEase.cubeInOut;
            case 'cubeout': FlxEase.cubeOut;
            case 'elasticin': FlxEase.elasticIn;
            case 'elasticinout': FlxEase.elasticInOut;
            case 'elasticout': FlxEase.elasticOut;
            case 'expoin': FlxEase.expoIn;
            case 'expoinout': FlxEase.expoInOut;
            case 'expoout': FlxEase.expoOut;
            case 'quadin': FlxEase.quadIn;
            case 'quadinout': FlxEase.quadInOut;
            case 'quadout': FlxEase.quadOut;
            case 'quartin': FlxEase.quartIn;
            case 'quartinout': FlxEase.quartInOut;
            case 'quartout': FlxEase.quartOut;
            case 'quintin': FlxEase.quintIn;
            case 'quintinout': FlxEase.quintInOut;
            case 'quintout': FlxEase.quintOut;
            case 'sinein': FlxEase.sineIn;
            case 'sineinout': FlxEase.sineInOut;
            case 'sineout': FlxEase.sineOut;
            case 'smoothstepin': FlxEase.smoothStepIn;
            case 'smoothstepinout' | 'smoothstepout': FlxEase.smoothStepInOut; // igual que vcModcharts.getEase
            case 'smootherstepin': FlxEase.smootherStepIn;
            case 'smootherstepinout': FlxEase.smootherStepInOut;
            case 'smootherstepout': FlxEase.smootherStepOut;
            default: FlxEase.linear;
        }
    }

    public function destroy():Void
    {
        active = false;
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
