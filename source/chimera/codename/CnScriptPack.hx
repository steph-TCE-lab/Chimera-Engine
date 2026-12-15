package chimera.codename;

import flixel.math.FlxPoint;
import chimera.backend.Mods;
import chimera.backend.ModContext;
import chimera.backend.Paths;
import chimera.scripts.HScriptManager;
import chimera.states.PlayState;
import sys.FileSystem;
import haxe.io.Path;

using StringTools;

class CnFlxPoint
{
    public static function get(x:Float = 0, y:Float = 0):flixel.math.FlxPoint.FlxBasePoint return FlxPoint.get(x, y);
    public static function weak(x:Float = 0, y:Float = 0):flixel.math.FlxPoint.FlxBasePoint return FlxPoint.weak(x, y);
}

class CnFlxAxes
{
    public static var X:Int = 0x01;
    public static var Y:Int = 0x10;
    public static var XY:Int = 0x11;
    public static var NONE:Int = 0x00;
}

class CnEventManager
{
    public static function get(?cls:Dynamic):CnEvent return new CnEvent();
}

/**
 * ScriptPack de Codename (PlayState.scripts): agrupa los ids de HScriptManager de los scripts Codename
 * de la canción (call/event/get/set/importScript + variables públicas compartidas).
 */
class CnScriptPack
{
    public static var current:CnScriptPack = null;

    public var ids:Array<String> = [];
    public var characterIds:Array<String> = [];
    public var scriptPaths:Map<String, String> = new Map();
    public var scriptParents:Map<String, Dynamic> = new Map();
    var pendingCharacterPostCreates:Map<String, Bool> = new Map();
    public var publicVariables:Map<String, Dynamic> = new Map();
    public var game:CnGame = null;
    public var parent:Dynamic = null;
    /** Archivos que Chimera reemplaza con código nativo (no se cargan; importScript devuelve un stub). */
    public var skipFiles:Array<String> = [];
    public var created:Bool = false;
    public var postCreated:Bool = false;
    var _importing:Map<String, Bool> = new Map();

    public function new()
    {
        current = this;
    }

    function idFromScript(script:Dynamic):String
    {
        if (script == null) return null;
        if (Std.isOfType(script, String)) return Std.string(script);
        return HScriptManager.instance.getCodenameScriptId(script);
    }

    public function add(script:Dynamic, ?path:String):Void
    {
        var id = idFromScript(script);
        if (id == null || id.length == 0) return;
        var target = StringTools.startsWith(id, "cnchar_") ? characterIds : ids;
        if (!target.contains(id)) target.push(id);
        if (path != null) scriptPaths.set(id, path);
        else if (!scriptPaths.exists(id)) scriptPaths.set(id, HScriptManager.instance.getCodenameScriptPath(id));
        HScriptManager.instance.attachCodenameScript(id, this);
    }

    function findId(pathOrId:String):String
    {
        if (pathOrId == null) return null;
        if (ids.contains(pathOrId)) return pathOrId;
        var normalized = pathOrId.replace("\\", "/");
        for (id in ids)
        {
            var path = scriptPaths.get(id);
            if (path != null && path.replace("\\", "/") == normalized) return id;
        }
        return null;
    }

    public function contains(path:String):Bool return findId(path) != null;

    public function getByPath(path:String):Dynamic
    {
        var id = findId(path);
        return id != null ? HScriptManager.instance.getCodenameScriptObject(id) : null;
    }

    public function getByName(name:String):Dynamic
    {
        if (name == null) return null;
        var target = Path.withoutExtension(Path.withoutDirectory(name)).toLowerCase();
        for (id in ids)
        {
            var path = scriptPaths.get(id);
            var fileName = path != null ? Path.withoutExtension(Path.withoutDirectory(path)) : id;
            if (fileName.toLowerCase() == target) return HScriptManager.instance.getCodenameScriptObject(id);
        }
        return null;
    }

    public function insert(position:Int, script:Dynamic):Void
    {
        var id = idFromScript(script);
        if (id == null) return;
        var isCharacterScript = StringTools.startsWith(id, "cnchar_");
        var target = isCharacterScript ? characterIds : ids;
        if (target.contains(id)) return;
        var at = Std.int(Math.max(0, Math.min(position, ids.length)));
        if (isCharacterScript) characterIds.push(id); else ids.insert(at, id);
        scriptPaths.set(id, HScriptManager.instance.getCodenameScriptPath(id));
        HScriptManager.instance.attachCodenameScript(id, this);
    }

    public function remove(script:Dynamic):Dynamic
    {
        var id = idFromScript(script);
        if (id == null || (!ids.remove(id) && !characterIds.remove(id))) return null;
        scriptPaths.remove(id);
        scriptParents.remove(id);
        HScriptManager.instance.detachCodenameScript(id, this);
        return HScriptManager.instance.getCodenameScriptObject(id);
    }

    public function removeById(id:String):Void
    {
        ids.remove(id);
        characterIds.remove(id);
        scriptPaths.remove(id);
    }

    public function setParent(value:Dynamic):Void
    {
        parent = value;
        HScriptManager.instance.attachCodenameParent(this, value);
    }

    public function reload():Void
    {
        var mgr = HScriptManager.instance;
        var reloadIds = ids.copy();
        for (id in reloadIds)
        {
            var path = scriptPaths.get(id);
            if (path == null || path.length == 0) path = mgr.getCodenameScriptPath(id);
            if (path == null || path.length == 0) continue;
            mgr.unloadScript(id);
            if (!mgr.loadCodenameScript(id, path, this)) continue;
            if (created)
            {
                mgr.callCodenameRaw(id, "create", []);
                if (postCreated) mgr.callCodenameRaw(id, "postCreate", []);
                else if (PlayState.instance != null) PlayState.instance._pendingSongScriptPosts.push(id);
            }
            else chimera.states.LoadingState.pendingSongScriptOnCreates.push(id);
        }
    }

    public function destroy():Void
    {
        var mgr = HScriptManager.instance;
        for (id in ids.copy()) mgr.unloadScript(id);
        for (id in characterIds.copy()) mgr.unloadScript(id);
        ids = [];
        characterIds = [];
        scriptPaths.clear();
        scriptParents.clear();
        pendingCharacterPostCreates.clear();
        publicVariables.clear();
        if (current == this) current = null;
    }

    public function call(name:String, ?args:Array<Dynamic>):Dynamic
    {
        var mgr = HScriptManager.instance;
        for (id in ids.copy()) if (mgr.isActive(id)) mgr.callCodenameRaw(id, name, args);
        return null;
    }

    function activeCharacterScriptIds():Array<String>
    {
        var out:Array<String> = [];
        if (game != null) game.sync();
        if (game == null || game.strumLines == null) return out;
        for (line in game.strumLines.members)
        {
            if (line == null || line.characters == null) continue;
            for (character in line.characters)
            {
                if (character == null) continue;
                var id = "cnchar_" + HScriptManager.sanitizeScriptId(character.curCharacter);
                if (characterIds.contains(id) && !out.contains(id)) out.push(id);
            }
        }
        return out;
    }

    public function callCharacters(name:String, ?args:Array<Dynamic>):Void
    {
        var mgr = HScriptManager.instance;
        for (id in activeCharacterScriptIds()) if (mgr.isActive(id)) mgr.callCodenameRaw(id, name, args);
    }

    public function event(name:String, ev:Dynamic):Dynamic
    {
        var mgr = HScriptManager.instance;
        var snapshot = ids.copy();
        // Codename first dispatches to the pack (cancellable propagation), then to each character even if
        // a pack script cancelled the default action.
        for (id in snapshot)
        {
            if (StringTools.startsWith(id, "cnchar_") || !mgr.isActive(id)) continue;
            mgr.callCodenameRaw(id, name, [ev]);
            if (ev != null && Std.isOfType(ev, CnEvent))
            {
                var cnEvent:CnEvent = cast ev;
                if (cnEvent.cancelled && !cnEvent.__continueCalls) break;
            }
        }
        for (id in activeCharacterScriptIds()) if (mgr.isActive(id)) mgr.callCodenameRaw(id, name, [ev]);
        return ev;
    }

    public function updateEvents(songPos:Float):Void
    {
        if (game == null || game.events == null) return;
        var guard = 0;
        while (game.events.length > 0 && guard < 64)
        {
            var last:Dynamic = game.events[game.events.length - 1];
            var t:Float = (last != null && last.time != null) ? last.time : 0;
            if (t > songPos) break;
            game.events.pop();
            guard++;
            if (last == null) continue;
            if (last.params == null) last.params = [];
            if (wasSkipped("characterAndStageChanges.hx"))
            {
                try
                {
                    if (last.name == "Change Characters" && last.params.length >= 2)
                        changeCharacters(Std.string(last.params[0]), Std.string(last.params[1]));
                    else if (last.name == "Change Stage" && last.params.length > 0 && PlayState.instance != null)
                        PlayState.instance.changeStage(Std.string(last.params[0]));
                }
                catch (e:Dynamic) { trace('[CnScriptPack] Evento nativo "${last.name}": $e'); }
            }
            try
            {
                var dispatched = event("onEvent", new CnEvent({event: last}));
                if (!dispatched.cancelled) applyChartEvent(last);
            }
            catch (e:Dynamic) { trace('[CnScriptPack] Error en onEvent "${last.name}": $e'); }
        }
    }

    function applyChartEvent(chartEvent:Dynamic):Void
    {
        var params:Array<Dynamic> = chartEvent.params;
        switch (chartEvent.name)
        {
            case "HScript Call" if (params.length > 0 && params[0] != null):
                var name = Std.string(params[0]);
                var args:Array<Dynamic> = params.length > 1 && params[1] != null && params[1] != ""
                    ? cast Std.string(params[1]).split(",") : [];
                var mgr = HScriptManager.instance;
                var shared = publicVariables.get(name);
                var glob = chimera.codename.CnStatics.CnScript.staticVariables.get(name);
                var activeChars = activeCharacterScriptIds();
                for (id in ids.copy())
                {
                    if (!mgr.isActive(id) || (id.startsWith("cnchar_") && !activeChars.contains(id))) continue;
                    var interp:hscript.Interp = mgr.getCodenameScriptObject(id);
                    var fn = interp != null ? interp.variables.get(name) : null;
                    if (fn == null || fn == shared || fn == glob) continue;
                    mgr.callCodenameRaw(id, name, args);
                }
                if (Reflect.isFunction(shared)) Reflect.callMethod(null, shared, args);
                if (glob != shared && Reflect.isFunction(glob)) Reflect.callMethod(null, glob, args);
            case "Alt Animation Toggle" if (params.length >= 3):
                var index = Std.parseInt(Std.string(params[2]));
                if (index == null || index < 0 || index >= game.strumLines.members.length) return;
                var line = game.strumLines.members[index];
                if (line == null) return;
                line.altAnim = params[0] == true;
                for (character in line.characters)
                    if (character != null) character.idleSuffix = params[1] == true ? "-alt" : "";
            case "Camera Flash" if (params.length >= 3):
                var ps = PlayState.instance;
                if (ps == null || chimera.backend.ClientPrefs.gameplaySettings.get("flashingLights") == false) return;
                var cam = params.length > 3 && params[3] == "camHUD" ? ps.camHUD : ps.camGame;
                if (cam == null) return;
                var steps:Float = Std.parseFloat(Std.string(params[2]));
                if (Math.isNaN(steps)) return;
                var duration:Float = chimera.backend.Conductor.stepCrochet * 0.001 * steps;
                var rawColor:Dynamic = params[1];
                var color:Int = Std.isOfType(rawColor, Float) ? Std.int(rawColor) : chimera.backend.CoolUtil.colorFromString(Std.string(rawColor));
                if (params[0] == true)
                    cam.fade(color, duration, false, cam.stopFade, true);
                else
                    cam.flash(color, duration, null, true);
            default:
        }
    }
    /** Reemplazo del evento/script Voiid; idempotente frente al evento Psych convertido del mismo chart. */
    public function changeCharacters(group:String, characterNames:String):Void
    {
        var ps = PlayState.instance;
        if (ps == null || game == null || group == null || characterNames == null) return;
        var slot = switch (group.trim().toLowerCase())
        {
            case "bf" | "boyfriend": 0;
            case "dad" | "opponent": 1;
            case "gf" | "girlfriend": 2;
            default:
                var index = Std.parseInt(group);
                index != null && index >= 0 && index < game.strumLines.members.length && game.strumLines.members[index] != null
                    ? game.strumLines.members[index].side : -1;
        };
        if (slot < 0 || slot > 2) return;
        var names = [for (name in characterNames.split(",")) name.trim()];
        if (names.length == 0 || names[0].length == 0) return;
        var main = ps.slotMain(slot);
        var mainChanged = main != null && main.curCharacter != names[0];
        if (mainChanged) ps.changeCharacterInPlace(main, names[0]);
        var extras = names.slice(1);
        var current = ps.extraCharacters[slot];
        var changed = current.length != extras.length;
        if (!changed) for (i in 0...extras.length)
            if (current[i] == null || current[i].curCharacter != extras[i]) { changed = true; break; }
        if (changed) ps.setExtraCharacters(slot, extras);
        game.sync();
        if (mainChanged || changed)
        {
            trace('[CnScriptPack] Change Characters: $group -> $characterNames');
            for (line in game.strumLines.members) if (line != null && line.side == slot)
            {
                try { call("onCharactersChanged", [line.ID, characterNames]); }
                catch (e:Dynamic) { trace('[CnScriptPack] onCharactersChanged: $e'); }
                break;
            }
        }
    }

    public function strumCreation():Void
    {
        var ps = PlayState.instance;
        if (ps == null || game == null) return;
        game.sync();
        for (line in game.strumLines.members)
            strumCreationLine(line);
    }

    public function strumCreationLine(line:CnStrumLine):Void
    {
        if (line == null) return;
        for (strum in line.members)
        {
            if (strum == null) continue;
            var prefix = line.strumAnimPrefix.length > 0 ? line.strumAnimPrefix[strum.noteData % line.strumAnimPrefix.length] : "left";
            var ev = new CnEvent({strum: strum, player: line.ID, strumLineID: line.ID, strumID: strum.noteData, sprite: "game/notes/default", animPrefix: prefix});
            try { event("onStrumCreation", ev); } catch (e:Dynamic) { trace('[CnScriptPack] onStrumCreation: $e'); }
            var sprite:Dynamic = ev.get("sprite");
            if (sprite != null && sprite != "game/notes/default") strum.reloadSkin(Std.string(sprite));
            try { event("onPostStrumCreation", ev); } catch (e:Dynamic) {}
        }
    }

    public function generateStrums():Void
    {
        if (game == null) return;
        game.sync();
        var ev = new CnEvent({amount: null});
        try { event("onPreGenerateStrums", ev); }
        catch (e:Dynamic) { trace('[CnScriptPack] onPreGenerateStrums: $e'); }
        if (!ev.cancelled)
        {
            var amount:Dynamic = ev.get("amount");
            if (amount != null)
                for (line in game.strumLines.members) if (line != null) line.generateStrums(Std.int(amount));
        }
        if (!ev.cancelled)
        {
            game.sync();
            try { event("onPostGenerateStrums", ev); }
            catch (e:Dynamic) { trace('[CnScriptPack] onPostGenerateStrums: $e'); }
        }
    }

    public function noteCreation(notes:Array<chimera.objects.Note>):Void
    {
        if (notes == null) return;
        var count = 0;
        for (n in notes)
        {
            if (n == null) continue;
            var line = CnGame.strumLineForNote(n);
            var ev = new CnEvent({
                note: n, noteType: n.noteType, noteSprite: "game/notes/default", noteScale: 0.7,
                strumLineID: line != null ? line.ID : (n.mustPress ? 1 : 0), strumID: n.noteData, mustHit: n.mustPress,
                animSuffix: n.animSuffix
            });
            try { event("onNoteCreation", ev); } catch (e:Dynamic) { trace('[CnScriptPack] onNoteCreation: $e'); }
            var sprite:Dynamic = ev.get("noteSprite");
            if (sprite != null && sprite != "game/notes/default")
            {
                try { n.texture = Std.string(sprite); count++; } catch (e:Dynamic) {}
            }
            if (n.avoid) n.ignoreNote = true;
            var suf:Dynamic = ev.get("animSuffix");
            if (suf != null && suf != n.animSuffix) n.animSuffix = Std.string(suf);
            try { event("onPostNoteCreation", ev); } catch (e:Dynamic) { trace('[CnScriptPack] onPostNoteCreation: $e'); }
        }
        if (count > 0) trace('[CnScriptPack] onNoteCreation: $count notas con skin del mod');
    }

    public function noteHitEvent(note:chimera.objects.Note, player:Bool):CnEvent
    {
        var line = CnGame.strumLineForNote(note);
        var ps = PlayState.instance;
        var chars:Array<Dynamic> = (ps != null) ? [note.gfNote ? ps.gf : (note.mustPress ? ps.boyfriend : ps.dad)] : [];
        var ev = new CnEvent({
            note: note, noteType: note.noteType, direction: note.noteData, player: note.mustPress,
            strumLineID: line != null ? line.ID : (note.mustPress ? 1 : 0), characters: chars,
            animSuffix: (note.animSuffix == null || note.animSuffix == "") && line != null && line.altAnim ? "-alt" : note.animSuffix, healthGain: HIT_SENTINEL, showSplash: note.mustPress && !note.isSustainNote,
            ratingPrefix: "", forceAnim: true, unmuteVocals: true, deleteNote: !note.isSustainNote,
            accuracy: 1, countAsCombo: true
        });
        try
        {
            event(player ? "onPlayerHit" : "onDadHit", ev);
            event("onNoteHit", ev);
        }
        catch (e:Dynamic) { trace('[CnScriptPack] onNoteHit: $e'); }
        return ev;
    }

    public static inline var HIT_SENTINEL:Float = -9999.5;

    public function noteMissEvent(note:chimera.objects.Note):CnEvent
    {
        var line = CnGame.strumLineForNote(note);
        var ps = PlayState.instance;
        var chars:Array<Dynamic> = (ps != null) ? [ps.boyfriend] : [];
        var ev = new CnEvent({
            note: note, noteType: note != null ? note.noteType : "", direction: note != null ? note.noteData : 0,
            playerID: line != null ? line.ID : 1, strumLineID: line != null ? line.ID : 1, characters: chars,
            healthGain: HIT_SENTINEL, missSound: true, ghostMiss: note == null, animSuffix: "miss", stunned: false
        });
        try { event("onPlayerMiss", ev); } catch (e:Dynamic) { trace('[CnScriptPack] onPlayerMiss: $e'); }
        return ev;
    }

    public function inputUpdateEvent(pressed:Array<Bool>, justPressed:Array<Bool>, justReleased:Array<Bool>):CnEvent
    {
        if (game != null) game.sync();
        var line:CnStrumLine = null;
        if (game != null && game.strumLines != null)
            for (candidate in game.strumLines.members)
                if (candidate != null && candidate.side == 0) { line = candidate; break; }
        var ev = new CnEvent({pressed: pressed, justPressed: justPressed, justReleased: justReleased,
            strumLine: line, strumLineID: line != null ? line.ID : 0});
        try { event("onInputUpdate", ev); } catch (e:Dynamic) { trace('[CnScriptPack] onInputUpdate: $e'); }
        return ev;
    }

    public function postInputUpdate(ev:CnEvent):Void
    {
        if (ev == null) return;
        try
        {
            call("onPostInputUpdate", []);
            callCharacters("onPostInputUpdate", []);
        }
        catch (e:Dynamic) { trace('[CnScriptPack] onPostInputUpdate: $e'); }
    }

    public function postNoteHit(ev:CnEvent):Void
    {
        if (ev == null) return;
        try { event("onPostNoteHit", ev); } catch (e:Dynamic) { trace('[CnScriptPack] onPostNoteHit: $e'); }
    }

    public function characterEvent(character:String, name:String, ev:CnEvent):CnEvent
    {
        if (character == null || name == null || ev == null) return ev;
        var id = "cnchar_" + HScriptManager.sanitizeScriptId(character);
        if (!characterIds.contains(id) || !HScriptManager.instance.isActive(id)) return ev;
        try { HScriptManager.instance.callCodenameRaw(id, name, [ev]); }
        catch (e:Dynamic) { trace('[CnScriptPack] $name ($character): $e'); }
        return ev;
    }

    public function get(name:String):Dynamic
    {
        var mgr = HScriptManager.instance;
        for (id in ids)
        {
            var value = mgr.get(id, name);
            if (value != null) return value;
        }
        return publicVariables.get(name);
    }

    public function set(name:String, v:Dynamic):Void
    {
        publicVariables.set(name, v);
        var mgr = HScriptManager.instance;
        for (id in ids.copy()) mgr.set(id, name, v);
    }

    public static function resolveScriptPath(path:String):String
    {
        if (path == null) return null;
        var p = path;
        if (p.startsWith("assets/")) p = p.substr(7);
        var cands = [p];
        if (!p.endsWith(".hx") && !p.endsWith(".hscript") && !p.endsWith(".hxs")) { cands.push(p + ".hx"); cands.push(p + ".hscript"); cands.push(p + ".hxs"); }
        for (c in cands)
        {
            var f = Paths.modFolderPath(c);
            if (f != null && FileSystem.exists(f)) return f;
        }
        return null;
    }

    public function isSkipped(path:String):Bool
    {
        var base = path.replace("\\", "/").split("/").pop().toLowerCase();
        for (s in skipFiles) if (s.toLowerCase() == base) { if (!skippedSeen.contains(base)) skippedSeen.push(base); return true; }
        return false;
    }
    public var skippedSeen:Array<String> = [];
    public function wasSkipped(name:String):Bool return skippedSeen.contains(name.toLowerCase());

    /**
     * Publica las variables/funciones de los scripts reemplazados (skipFiles) que otros scripts del pack siguen leyendo
     * (Voiid Chronicles: multikey.hx, vcModcharts.hx). Solo se instala si el mod trae el script reemplazado.
     */
    public function installSkippedShims():Void
    {
        var pv = publicVariables;
        if (isSkipped("characterAndStageChanges.hx") && resolveScriptPath("songs/characterAndStageChanges.hx") != null)
            pv.set("changeCharacters", changeCharacters);
        if (isSkipped("vcModcharts.hx") && resolveScriptPath("songs/vcModcharts.hx") != null)
        {
            if (!pv.exists("modcharts")) pv.set("modcharts", true);
            if (!pv.exists("opponentPlay")) pv.set("opponentPlay", false);
            if (!pv.exists("showOnlyStrums")) pv.set("showOnlyStrums", false);
            // VCModchart maneja el colorswap (FlxRuntimeShader, sin acceso .hue); null = rama "sin shader" del mod.
            if (!pv.exists("colorswapShader")) pv.set("colorswapShader", null);
        }
        if (!isSkipped("multikey.hx") || resolveScriptPath("data/scripts/multikey.hx") == null) return;

        var scales:Array<Float> = [], widths:Array<Float> = [], offsets:Array<Float> = [];
        var singDirs:Array<Array<Int>> = [], splashIDs:Array<Array<Int>> = [];
        var strumAnims:Array<Array<Array<String>>> = [], noteAnims:Array<Array<Array<String>>> = [];
        var xml:Xml = null;
        var num = function(v:String, def:Float):Float { var f = v != null ? Std.parseFloat(v) : Math.NaN; return Math.isNaN(f) ? def : f; };
        var txt = CnStatics.CnAssets.getText("assets/data/multikeyData.xml");
        if (txt != null)
        {
            try
            {
                xml = Xml.parse(txt);
                for (keyData in xml.elementsNamed("keyData"))
                    for (g in keyData.elementsNamed("keyGroup"))
                    {
                        scales.push(num(g.get("scale"), 0.7));
                        widths.push(num(g.get("gapWidth"), 160));
                        offsets.push(num(g.get("xOffset"), 0));
                        var sd:Array<Int> = [], sp:Array<Int> = [], sa:Array<Array<String>> = [], na:Array<Array<String>> = [];
                        for (k in g.elementsNamed("key"))
                        {
                            sd.push(Std.int(num(k.get("singDir"), 0)));
                            sp.push(Std.int(num(k.get("splashID"), 0)));
                            sa.push([k.get("strumStatic"), k.get("strumConfirm"), k.get("strumPress")]);
                            na.push([k.get("note"), k.get("noteHold"), k.get("noteHoldEnd")]);
                        }
                        singDirs.push(sd); splashIDs.push(sp); strumAnims.push(sa); noteAnims.push(na);
                    }
            }
            catch (e:Dynamic) trace('[CnScriptPack] multikeyData.xml: $e');
        }
        else trace('[CnScriptPack] multikeyData.xml no encontrado (shims de multikey con valores por defecto)');

        var keyCounts:Array<Int> = [4, 4, 4];
        var noteScales:Array<Float> = [0.7, 0.7, 0.7];
        var swagWidths:Array<Float> = [112, 112, 112];
        // Chimera usa un solo keyCount para todas las líneas (multikey nativo).
        var capped = function(id:Int):Int
        {
            var ps = PlayState.instance;
            var kc = ps != null ? ps.keyCount : 4;
            if (scales.length > 0 && kc > scales.length) kc = scales.length;
            return kc < 1 ? 1 : kc;
        };
        var keyIndex = function(id:Int):Int
        {
            var kc = capped(id);
            var idx = kc - 1;
            if (id >= 0 && id < 16)
            {
                while (keyCounts.length <= id) keyCounts.push(4);
                while (noteScales.length <= id) noteScales.push(0.7);
                while (swagWidths.length <= id) swagWidths.push(112);
                keyCounts[id] = kc;
                if (idx < scales.length) noteScales[id] = scales[idx];
                if (idx < widths.length) swagWidths[id] = widths[idx] * 0.7;
            }
            return idx;
        };
        pv.set("multikeyScales", scales);
        pv.set("multikeyWidths", widths);
        pv.set("multikeyOffsets", offsets);
        pv.set("multikeySingDirs", singDirs);
        pv.set("multikeySplashIDs", splashIDs);
        pv.set("multikeyStrumAnims", strumAnims);
        pv.set("multikeyNoteAnims", noteAnims);
        pv.set("multikeyXML", xml);
        pv.set("strumLineKeyCounts", keyCounts);
        pv.set("strumLineNoteScales", noteScales);
        pv.set("strumLineSwagWidths", swagWidths);
        pv.set("maniaChanges", new Array<Dynamic>());
        pv.set("getCappedKeyCount", capped);
        pv.set("getKeyCountIndex", keyIndex);
        trace('[CnScriptPack] shims de multikey.hx instalados (${scales.length} grupos de teclas)');
    }

    /** importScript(ruta): carga el script en el pack y le entrega los callbacks de ciclo de vida ya ocurridos. */
    public function importScript(path:String):Dynamic
    {
        var full = resolveScriptPath(path);
        if (full == null) { trace('[CnScriptPack] importScript: no existe "$path"'); return null; }
        if (isSkipped(full)) { trace('[CnScriptPack] importScript "$path": reemplazado por Chimera (nativo), no se carga'); return new CnEvent({path: path}); }
        var id = "cn_" + HScriptManager.sanitizeScriptId(path.replace("\\", "/"));
            if (ids.contains(id)) return HScriptManager.instance.getCodenameScriptObject(id);
        if (_importing.exists(id)) return new CnEvent({id: id, path: path});
        _importing.set(id, true);
        var mgr = HScriptManager.instance;
        var ok = mgr.loadCodenameScript(id, full, this);
        _importing.remove(id);
        if (!ok) return null;
        var ps = PlayState.instance;
        if (!created) chimera.states.LoadingState.pendingSongScriptOnCreates.push(id);
        else if (!postCreated)
        {
            mgr.callCodenameRaw(id, "create", []);
            if (ps != null) ps._pendingSongScriptPosts.push(id);
        }
        else
        {
            mgr.callCodenameRaw(id, "create", []);
            mgr.callCodenameRaw(id, "postCreate", []);
        }
        return mgr.getCodenameScriptObject(id);
    }

    /** Codename: data/characters/<nombre>.hx con "this" = el personaje (x, y, playAnim... sueltos). */
    public function loadCharacterScripts(chars:Array<chimera.objects.Character>, beforeXml:Bool = false):Void
    {
        var mgr = HScriptManager.instance;
        for (c in chars)
        {
            if (c == null) continue;
            var full = resolveScriptPath("data/characters/" + c.curCharacter + ".hx");
            if (full == null || isSkipped(full)) continue;
            var id = "cnchar_" + HScriptManager.sanitizeScriptId(c.curCharacter);
            if (characterIds.contains(id)) continue;
            scriptParents.set(id, c);
            mgr.codenameParentOverride = c;
            var ok = false;
            try { ok = mgr.loadCodenameScript(id, full, this); }
            catch (e:Dynamic) { trace('[CnScriptPack] script de personaje ${c.curCharacter}: $e'); }
            mgr.codenameParentOverride = null;
            if (!ok) continue;
            mgr.setCodenameSecondary(id, PlayState.instance);
            if (beforeXml)
            {
                try { mgr.callCodenameRaw(id, "create", []); }
                catch (e:Dynamic) { trace('[CnScriptPack] create de personaje $id: $e'); }
                pendingCharacterPostCreates.set(id, true);
            }
            else if (!created && !chimera.states.LoadingState.pendingSongScriptOnCreates.contains(id))
                chimera.states.LoadingState.pendingSongScriptOnCreates.push(id);
            trace('[CnScriptPack] Script de personaje cargado: ${c.curCharacter}');
        }
    }

    public function finishCharacterScriptLoad(character:chimera.objects.Character):Void
    {
        if (character == null) return;
        var id = "cnchar_" + HScriptManager.sanitizeScriptId(character.curCharacter);
        if (!pendingCharacterPostCreates.exists(id)) return;
        pendingCharacterPostCreates.remove(id);
        if (!HScriptManager.instance.isActive(id)) return;
        try { HScriptManager.instance.callCodenameRaw(id, "postCreate", []); }
        catch (e:Dynamic) { trace('[CnScriptPack] postCreate de personaje $id: $e'); }
    }

    /** Scripts de Codename de la canción (orden de Codename): songs/*.hx globales, songs/<Canción>/scripts/, stage, eventos. */
    public static function collectSongScripts(mod:String, songRel:String, stageName:String, eventNames:Array<String>, ?noteTypes:Array<String>):Array<String>
    {
        var out:Array<String> = [];
        if (mod == null) return out;
        var roots = [mod].concat(Mods.getContentLayers(mod));
        function addDir(dir:String)
        {
            if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) return;
            var files = FileSystem.readDirectory(dir);
            files.sort(function(a, b) return Reflect.compare(a.toLowerCase(), b.toLowerCase()));
            for (f in files)
            {
                var lf = f.toLowerCase();
                if ((lf.endsWith(".hx") || lf.endsWith(".hscript") || lf.endsWith(".hxs")) && !FileSystem.isDirectory(dir + f) && !out.contains(dir + f)) out.push(dir + f);
            }
        }
        for (r in roots) addDir(Mods.getModsFolder() + r + "/songs/");
        if (songRel != null)
            for (r in roots)
            {
                addDir(Mods.getModsFolder() + r + "/" + songRel + "scripts/");
            }
        if (stageName != null && stageName.length > 0)
            for (r in roots)
            {
                var sp = Mods.getModsFolder() + r + "/data/stages/" + stageName + ".hx";
                if (FileSystem.exists(sp)) { out.push(sp); break; }
            }
        if (eventNames != null)
            for (ev in eventNames)
                for (r in roots)
                {
                    var ep = Mods.getModsFolder() + r + "/data/events/" + ev + ".hx";
                    if (FileSystem.exists(ep)) { if (!out.contains(ep)) out.push(ep); break; }
                }
        if (noteTypes != null)
            for (nt in noteTypes)
            {
                if (nt == null || nt.length == 0) continue;
                for (r in roots)
                {
                    var np = Mods.getModsFolder() + r + "/data/notes/" + nt + ".hx";
                    if (FileSystem.exists(np)) { if (!out.contains(np)) out.push(np); break; }
                }
            }
        return out;
    }
}
