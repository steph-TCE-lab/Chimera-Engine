package chimera.vslice;

import flixel.FlxBasic;
import flixel.FlxG;
import flixel.FlxSprite;
import chimera.codename.ScriptedClass.ScriptedClassDef;
import chimera.objects.Character;
import chimera.objects.Note;
import chimera.scripts.HScriptManager;
import chimera.states.PlayState;
import chimera.vslice.VSliceApi;
#if sys
import sys.FileSystem;
import sys.io.File;
#end

using StringTools;

/**
 * Runtime de scripts V-Slice (.hxc). Despacho: módulos (por prioridad) -> stage -> personajes -> canción.
 * onSongRetry no se despacha: reiniciar recrea el PlayState (y este runtime) desde cero.
 */
class VSliceRuntime
{
    public static var active:VSliceRuntime = null;
    /** Personajes a los que un script les hizo destroy() para reemplazarlos: se ocultan hasta addCharacter. */
    public static var pendingDestroy:Array<Character> = [];
    public static var namedProps:Map<String, FlxSprite> = new Map();

    public var hosts:Array<VSScriptHost> = [];
    var modules:Array<VSScriptHost> = [];
    var songHosts:Array<VSScriptHost> = [];
    var stageHosts:Array<VSScriptHost> = [];
    var charHosts:Array<VSScriptHost> = [];
    var eventHosts:Map<String, VSScriptHost> = new Map();
    var kindHosts:Map<String, VSScriptHost> = new Map();
    var rawEvents:Array<VSEventData> = [];
    var eventIdx:Int = 0;
    var songId:String;
    var stageAdded:Array<FlxBasic> = [];
    var errors:Map<String, Bool> = new Map();
    /** Clases de script que no son de V-Slice (extends FunkinSprite/FlxSprite/grupos): visibles desde todos los .hxc. */
    var sharedDefs:Map<String, ScriptedClassDef> = new Map();
    var interps:Array<chimera.scripts.CustomInterp> = [];

    function new() {}

    /** Llamado al final de PlayState.create (después de onCreatePost de los scripts Psych). */
    public static function start(ps:PlayState):Void
    {
        stop();
        #if (sys && HSCRIPT_ALLOWED)
        try
        {
            var modDir = chimera.backend.ModContext.activeModDir;
            if (modDir == null || modDir == "" || modDir == "base") return;
            var root = chimera.backend.Mods.getModsFolder() + modDir + "/scripts";
            if (!FileSystem.exists(root) || !FileSystem.isDirectory(root)) return;
            var files:Array<String> = [];
            collect(root, files, 0);
            if (files.length == 0) return;

            var rt = new VSliceRuntime();
            active = rt;
            rt.songId = normId(PlayState.SONG != null ? PlayState.SONG.song : "");
            var t0 = haxe.Timer.stamp();
            for (f in files) rt.loadFile(f, root);
            rt.shareClasses();
            rt.modules.sort(function(a, b) return a.priority - b.priority);
            rt.bindCharacters();
            rt.loadRawEvents();
            trace('[VSlice] ${files.length} .hxc, ${rt.hosts.length} clases (módulos ${rt.modules.length}, canción ${rt.songHosts.length}, stage ${rt.stageHosts.length}, personajes ${rt.charHosts.length}, eventos ${[for (k in rt.eventHosts.keys()) k].length}, note kinds ${[for (k in rt.kindHosts.keys()) k].length}) en ${Math.round((haxe.Timer.stamp() - t0) * 1000)} ms');

            stageZoom = ps.defaultCamZoom;
            rt.dispatchTo(rt.stageHosts, "buildStage", []);
            var targetState = VSPlayState.instance;
            rt.dispatch("onStateChangeEnd", new VSEvent("STATE_CHANGE_END", ["targetState" => targetState]));
            rt.dispatch("onSongLoaded", new VSEvent("SONG_LOADED", ["id" => rt.songId, "difficulty" => chimera.backend.CoolUtil.difficultyFromInt(PlayState.storyDifficulty)]));
            rt.dispatch("onCreate", new VSEvent("CREATE"));
        }
        catch (e:Dynamic) { trace('[VSlice] Error iniciando runtime: $e'); }
        #end
    }

    public static function stop():Void
    {
        if (active == null) return;
        var rt = active;
        try { rt.dispatch("onDestroy", new VSEvent("DESTROY")); } catch (e:Dynamic) {}
        active = null;
        pendingDestroy = [];
        namedProps = new Map();
        VSliceApi.zIndexes = new haxe.ds.ObjectMap();
        VSGameOver.instance = null;
        VSliceApiExtra.VSStrumGroupProxy.clearCache();
    }

    #if sys
    static function collect(dir:String, out:Array<String>, depth:Int):Void
    {
        if (depth > 6) return;
        var list = FileSystem.readDirectory(dir);
        list.sort(Reflect.compare);
        for (n in list)
        {
            var full = dir + "/" + n;
            if (FileSystem.isDirectory(full)) collect(full, out, depth + 1);
            else if (n.toLowerCase().endsWith(".hxc")) out.push(full);
        }
    }
    #end

    function loadFile(path:String, root:String):Void
    {
        #if (sys && HSCRIPT_ALLOWED)
        var rel = path.substr(root.length + 1);
        try
        {
            var code = fixSyntax(File.getContent(path));
            var res = HScriptManager.instance.createVSliceInterp("vslice_" + HScriptManager.sanitizeScriptId(rel), code);
            if (res == null) return;
            interps.push(res.interp);
            for (c in res.classes)
            {
                if (!VSScriptHost.isVSliceBase(c.extend))
                {
                    try
                    {
                        var sdef = ScriptedClassDef.build(res.interp, c, false);
                        if (sdef != null) { res.interp.variables.set(c.name, sdef); sharedDefs.set(c.name, sdef); }
                    }
                    catch (e:Dynamic) { trace('[VSlice] $rel: clase ${c.name}: $e'); }
                    continue;
                }
                try
                {
                    var def = ScriptedClassDef.build(res.interp, c, true);
                    if (def == null) continue;
                    res.interp.variables.set(c.name, def);
                    var host:VSScriptHost = cast def.create([]);
                    register(host);
                }
                catch (e:Dynamic) { trace('[VSlice] $rel: clase ${c.name}: $e'); }
            }
        }
        catch (e:Dynamic) { trace('[VSlice] Error cargando $rel: $e'); }
        #end
    }

    function shareClasses():Void
    {
        for (ip in interps)
            for (name in sharedDefs.keys())
                if (!ip.variables.exists(name)) ip.variables.set(name, sharedDefs.get(name));
    }

    function register(h:VSScriptHost):Void
    {
        hosts.push(h);
        switch (h.kind)
        {
            case "module": modules.push(h);
            case "song": if (normId(h.id) == songId) songHosts.push(h);
            case "stage": if (normId(h.id) == normId(PlayState.curStage) || stageMatchesChart(h.id)) stageHosts.push(h);
            case "event": eventHosts.set(h.id, h);
            case "notekind":
                var k:String = h.__fields.exists("noteKind") ? Std.string(h.__fields.get("noteKind")) : h.id;
                kindHosts.set(k, h);
            case "character": charHosts.push(h);
            default:
        }
    }

    static function stageMatchesChart(id:String):Bool
    {
        var s:Dynamic = PlayState.SONG != null ? Reflect.field(PlayState.SONG, "stage") : null;
        return s != null && normId(Std.string(s)) == normId(id);
    }

    static function normId(s:String):String return s == null ? "" : s.toLowerCase().trim().replace(" ", "-");

    function bindCharacters():Void
    {
        var ps = PlayState.instance;
        if (ps == null) return;
        for (h in charHosts)
        {
            var id = h.id.toLowerCase();
            var c:Character = null;
            for (ch in [ps.boyfriend, ps.dad, ps.gf]) if (ch != null && ch.curCharacter.toLowerCase() == id) { c = ch; break; }
            h.bound = c;
        }
    }

    function loadRawEvents():Void
    {
        rawEvents = [];
        eventIdx = 0;
        var raw:Array<Dynamic> = PlayState.SONG != null ? Reflect.field(PlayState.SONG, "vsliceEvents") : null;
        if (raw == null) return;
        for (e in raw)
        {
            if (e == null) continue;
            var t:Float = e.t != null ? e.t : 0;
            rawEvents.push(new VSEventData(t, Std.string(e.e), e.v));
        }
        rawEvents.sort(function(a, b) return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
    }

    /** hscript 2.7 no tiene "??" ni asignación a "a?.b". Se reescriben a formas equivalentes. */
    public static function fixSyntax(code:String):String
    {
        if (code == null) return "";
        var m = chimera.codename.CodenameSyntax.mask(code);
        // a?.b = v;  ->  if (a != null) a.b = v;
        var re = ~/([A-Za-z_][\w.]*)\?\.(\w+)(\s*=[^=])/;
        var out = new StringBuf();
        var pos = 0;
        while (re.matchSub(m, pos))
        {
            var mp = re.matchedPos();
            out.add(code.substring(pos, mp.pos));
            var target = code.substr(mp.pos, re.matched(1).length);
            out.add('if ($target != null) $target.${re.matched(2)}${code.substr(mp.pos + re.matched(1).length + 2 + re.matched(2).length, re.matched(3).length)}');
            pos = mp.pos + mp.len;
        }
        out.add(code.substr(pos));
        code = out.toString();
        // x ?? y  ->  __vsNC(x, y)   (operandos acotados por ( , = ; return ) en la misma profundidad)
        var guard = 0;
        while (guard++ < 200)
        {
            m = chimera.codename.CodenameSyntax.mask(code);
            var i = m.indexOf("??");
            if (i < 0) break;
            var l = i - 1;
            var depth = 0;
            while (l >= 0)
            {
                var c = m.charAt(l);
                if (c == ")" || c == "]" || c == "}") depth++;
                else if (c == "(" || c == "[" || c == "{") { if (depth == 0) break; depth--; }
                else if (depth == 0 && (c == "=" || c == "," || c == ";" || c == ":" || (c == "?" && m.charAt(l + 1) != "."))) break;
                l--;
            }
            var lStart = l + 1;
            var leftText = code.substring(lStart, i);
            var retMatch = ~/^(\s*return\s+)/;
            var prefix = "";
            if (retMatch.match(leftText)) { prefix = retMatch.matched(1); leftText = leftText.substr(prefix.length); }
            var r = i + 2;
            depth = 0;
            while (r < m.length)
            {
                var c = m.charAt(r);
                if (c == "(" || c == "[" || c == "{") depth++;
                else if (c == ")" || c == "]" || c == "}") { if (depth == 0) break; depth--; }
                else if (depth == 0 && (c == "," || c == ";")) break;
                r++;
            }
            var rightText = code.substring(i + 2, r);
            code = code.substring(0, lStart) + prefix + "__vsNC(" + leftText.trim() + ", " + rightText.trim() + ")" + code.substr(r);
        }
        return code;
    }

    public static function reportError(h:VSScriptHost, method:String, e:Dynamic):Void
    {
        var rt = active;
        var key = (h != null ? h.id : "?") + "." + method;
        if (rt != null) { if (rt.errors.exists(key)) return; rt.errors.set(key, true); }
        trace('[VSlice] Error en $key: $e');
    }

    inline function callHost(h:VSScriptHost, method:String, args:Array<Dynamic>):Void
    {
        if (h.active && h.__def != null && h.__def.hasMethod(method))
        {
            try { h.__def.callMethod(h, method, args); }
            catch (e:Dynamic) { reportError(h, method, e); }
        }
    }

    function dispatchTo(list:Array<VSScriptHost>, method:String, args:Array<Dynamic>):Void
        for (h in list) callHost(h, method, args);

    function dispatch(method:String, event:Dynamic):Void
    {
        var args:Array<Dynamic> = [event];
        dispatchTo(modules, method, args);
        dispatchTo(stageHosts, method, args);
        for (h in charHosts) if (h.bound != null) callHost(h, method, args);
        dispatchTo(songHosts, method, args);
    }

    public static function charHost(c:Character):VSScriptHost
    {
        var rt = active;
        if (rt == null || c == null) return null;
        for (h in rt.charHosts) if (h.bound == c) return h;
        return null;
    }

    public function moduleById(id:String):VSScriptHost
    {
        for (m in modules) if (m.id == id) return m;
        return null;
    }

    public static function update(elapsed:Float):Void
    {
        var rt = active;
        if (rt == null) return;
        var pos = chimera.backend.Conductor.songPosition;
        while (rt.eventIdx < rt.rawEvents.length && rt.rawEvents[rt.eventIdx].time <= pos)
            rt.fireSongEvent(rt.rawEvents[rt.eventIdx++]);
        for (c in pendingDestroy) if (c != null) c.visible = false;
        rt.bindCharacters(); // changeCharacterInPlace cambia el id del mismo objeto
        var ev = new VSEvent("UPDATE", ["elapsed" => elapsed]);
        rt.dispatch("onUpdate", ev);
        for (h in rt.stageHosts) rt.callHost(h, "update", [elapsed]);
    }

    function fireSongEvent(data:VSEventData):Void
    {
        data.activated = true;
        var h = eventHosts.get(data.eventKind);
        if (h != null) callHost(h, "handleEvent", [data]);
        dispatch("onSongEvent", new VSEvent("SONG_EVENT", ["eventData" => data]));
    }

    public static function stepHit(step:Int, beat:Int):Void
    {
        var rt = active;
        if (rt == null) return;
        rt.dispatch("onStepHit", new VSEvent("SONG_STEP_HIT", ["step" => step, "beat" => beat]));
    }

    public static function beatHit(step:Int, beat:Int):Void
    {
        var rt = active;
        if (rt == null) return;
        rt.dispatch("onBeatHit", new VSEvent("SONG_BEAT_HIT", ["step" => step, "beat" => beat]));
    }

    public static function simple(method:String, type:String):Void
    {
        var rt = active;
        if (rt == null) return;
        rt.dispatch(method, new VSEvent(type));
    }

    /**
     * Evento cancelable (onCountdownStart/onSongEnd con event.cancel() para cutscenes; luego el script llama
     * startCountdown()/endSong()). Devuelve true si algún script lo canceló.
     */
    public static function cancelable(method:String, type:String):Bool
    {
        var rt = active;
        if (rt == null) return false;
        var ev = new VSEvent(type);
        rt.dispatch(method, ev);
        return ev.eventCanceled;
    }

    public static function countdownStart():Bool return cancelable("onCountdownStart", "COUNTDOWN_START");
    public static var stageZoom:Float = 1;

    static final COUNTDOWN_STEPS = ["THREE", "TWO", "ONE", "GO", "AFTER"];
    public static function countdownStep(counter:Int):Void
    {
        var rt = active;
        if (rt == null) return;
        var st = (counter >= 0 && counter < COUNTDOWN_STEPS.length) ? COUNTDOWN_STEPS[counter] : "AFTER";
        rt.dispatch("onCountdownStep", new VSEvent("COUNTDOWN_STEP", ["step" => st]));
        if (st == "AFTER") rt.dispatch("onCountdownEnd", new VSEvent("COUNTDOWN_END", ["step" => st]));
    }

    /** Nota golpeada (jugador u oponente) o fallada. Las piezas de sustain no cuentan (V-Slice: solo la cabeza). */
    public static function noteEvent(n:Note, hit:Bool):Void
    {
        var rt = active;
        if (rt == null || n == null || n.isSustainNote) return;
        var vn = new VSNote(n, hit);
        var ev = new VSEvent(hit ? "NOTE_HIT" : "NOTE_MISS", ["note" => vn, "judgement" => "sick", "isComboBreak" => !hit, "playSound" => true, "healthChange" => 0.0]);
        var method = hit ? "onNoteHit" : "onNoteMiss";
        if (vn.kind != null)
        {
            var k = rt.kindHosts.get(vn.kind);
            if (k != null) rt.callHost(k, method, [ev]);
        }
        rt.dispatch(method, ev);
    }

    /** add() de un script de stage: detrás de los personajes salvo zIndex > 300 (bf), como el orden de V-Slice. */
    public static function stageAdd(o:Dynamic):Dynamic
    {
        var ps = PlayState.instance;
        if (ps == null || !Std.isOfType(o, FlxBasic)) return o;
        var b:FlxBasic = cast o;
        var rt = active;
        if (rt != null) rt.stageAdded.push(b);
        placeByZ(ps, b);
        return o;
    }

    static function placeByZ(ps:PlayState, b:FlxBasic):Void
    {
        if (ps.members.indexOf(b) != -1) ps.remove(b, true);
        var z = VSliceApi.getZ(b);
        var anchor:FlxBasic = null;
        if (z > 300) anchor = null;
        else if (z > 200) anchor = ps.boyfriendGroup;
        else if (z > 100) anchor = ps.dadGroup;
        else anchor = ps.gfGroup;
        var idx = anchor != null ? ps.members.indexOf(anchor) : -1;
        if (z > 300)
        {
            var bfIdx = ps.members.indexOf(ps.boyfriendGroup);
            if (bfIdx != -1) ps.insert(bfIdx + 1, b); else ps.add(b);
        }
        else if (idx != -1) ps.insert(idx, b);
        else ps.add(b);
    }

    public static function refreshZ():Void
    {
        var rt = active;
        var ps = PlayState.instance;
        if (rt == null || ps == null) return;
        var list = rt.stageAdded.copy();
        list.sort(function(a, b) return VSliceApi.getZ(a) - VSliceApi.getZ(b));
        for (b in list) if (b != null && b.exists) placeByZ(ps, b);
    }

    public static function isPlayerTurn():Bool
    {
        var ps = PlayState.instance;
        if (ps == null || PlayState.SONG == null || PlayState.SONG.notes == null) return false;
        var sec = Std.int(ps.curStep / 16);
        if (sec < 0 || sec >= PlayState.SONG.notes.length) return false;
        var s = PlayState.SONG.notes[sec];
        return s != null && s.mustHitSection == true;
    }

    public static function songInfo():Dynamic
    {
        var id = active != null ? active.songId : normId(PlayState.SONG != null ? PlayState.SONG.song : "");
        return {id: id, songName: PlayState.SONG != null ? PlayState.SONG.song : id};
    }

    public static function chartInfo():Dynamic
    {
        var s = PlayState.SONG;
        var ps = PlayState.instance;
        return {
            characters: {
                player: ps != null && ps.boyfriend != null ? ps.boyfriend.curCharacter : (s != null ? s.player1 : "bf"),
                opponent: ps != null && ps.dad != null ? ps.dad.curCharacter : (s != null ? s.player2 : "dad"),
                girlfriend: ps != null && ps.gf != null ? ps.gf.curCharacter : "gf"
            },
            stage: PlayState.curStage,
            scrollSpeed: s != null ? s.speed : 1.0
        };
    }
}
