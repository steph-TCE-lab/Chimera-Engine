package chimera.codename;

import flixel.math.FlxPoint;
import chimera.backend.Mods;
import chimera.backend.ModContext;
import chimera.backend.Paths;
import chimera.scripts.HScriptManager;
import chimera.states.PlayState;
import sys.FileSystem;

using StringTools;

/** Ronda 88: FlxPoint (abstract en flixel 6) para scripts. */
class CnFlxPoint
{
    public static function get(x:Float = 0, y:Float = 0):flixel.math.FlxPoint.FlxBasePoint return FlxPoint.get(x, y);
    public static function weak(x:Float = 0, y:Float = 0):flixel.math.FlxPoint.FlxBasePoint return FlxPoint.weak(x, y);
}

/** Ronda 88: FlxAxes (enum abstract) para scripts. */
class CnFlxAxes
{
    public static var X:Int = 0x01;
    public static var Y:Int = 0x10;
    public static var XY:Int = 0x11;
    public static var NONE:Int = 0x00;
}

/** Ronda 88: EventManager.get(Clase) de Codename -> evento genérico. */
class CnEventManager
{
    public static function get(?cls:Dynamic):CnEvent return new CnEvent();
}

/**
 * Ronda 88: ScriptPack de Codename (PlayState.scripts). Agrupa los ids de HScriptManager de los scripts de
 * Codename de la canción: call/event/get/set/importScript + variables públicas compartidas.
 */
class CnScriptPack
{
    public static var current:CnScriptPack = null;

    public var ids:Array<String> = [];
    public var publicVariables:Map<String, Dynamic> = new Map();
    public var game:CnGame = null;
    /** Archivos que Chimera reemplaza con código nativo (no se cargan; importScript devuelve un stub). */
    public var skipFiles:Array<String> = [];
    public var created:Bool = false;
    public var postCreated:Bool = false;
    var _importing:Map<String, Bool> = new Map();

    public function new()
    {
        current = this;
    }

    public function add(id:String):Void if (!ids.contains(id)) ids.push(id);

    public function contains(id:String):Bool return ids.contains(id);

    public function call(name:String, ?args:Array<Dynamic>):Dynamic
    {
        var ret:Dynamic = null;
        var mgr = HScriptManager.instance;
        var i = 0;
        while (i < ids.length)
        {
            var r = mgr.callCodenameRaw(ids[i], name, args);
            if (r != null) ret = r;
            i++;
        }
        return ret;
    }

    public function event(name:String, ev:Dynamic):Dynamic
    {
        var mgr = HScriptManager.instance;
        var i = 0;
        while (i < ids.length)
        {
            mgr.callCodenameRaw(ids[i], name, [ev]);
            if (ev != null && Std.isOfType(ev, CnEvent) && !(cast ev : CnEvent).__continueCalls) break;
            i++;
        }
        return ev;
    }

    /** Eventos de Codename (CnGame.events, orden descendente) cuyo tiempo ya pasó -> onEvent(e) de los scripts. */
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
            try { event("onEvent", new CnEvent({event: last})); }
            catch (e:Dynamic) { trace('[CnScriptPack] Error en onEvent "${last.name}": $e'); }
        }
    }

    /** onStrumCreation de Codename por cada strum (event.sprite -> skin del strum). */
    public function strumCreation():Void
    {
        var ps = PlayState.instance;
        if (ps == null || game == null) return;
        game.sync();
        for (line in game.strumLines.members)
        {
            if (line == null) continue;
            for (strum in line.members)
            {
                if (strum == null) continue;
                var ev = new CnEvent({strum: strum, player: line.ID, strumID: strum.noteData, sprite: "game/notes/default", animPrefix: ["left", "down", "up", "right"][strum.noteData % 4]});
                try { event("onStrumCreation", ev); } catch (e:Dynamic) { trace('[CnScriptPack] onStrumCreation: $e'); }
                var sprite:Dynamic = ev.get("sprite");
                if (sprite != null && sprite != "game/notes/default") strum.reloadSkin(Std.string(sprite));
                try { event("onPostStrumCreation", ev); } catch (e:Dynamic) {}
            }
        }
    }

    /** onNoteCreation de Codename por cada nota del chart; aplica noteSprite/avoid/ventanas de hit. */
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
        }
        if (count > 0) trace('[CnScriptPack] onNoteCreation: $count notas con skin del mod');
    }

    /** onPlayerHit/onDadHit + onNoteHit. Devuelve el evento (null sin pack). */
    public function noteHitEvent(note:chimera.objects.Note, player:Bool):CnEvent
    {
        var line = CnGame.strumLineForNote(note);
        var ps = PlayState.instance;
        var chars:Array<Dynamic> = (ps != null) ? [note.gfNote ? ps.gf : (note.mustPress ? ps.boyfriend : ps.dad)] : [];
        var ev = new CnEvent({
            note: note, noteType: note.noteType, direction: note.noteData, player: note.mustPress,
            strumLineID: line != null ? line.ID : (note.mustPress ? 1 : 0), characters: chars,
            animSuffix: note.animSuffix, healthGain: HIT_SENTINEL, showSplash: note.mustPress && !note.isSustainNote,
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

    /** onPlayerMiss. */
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

    public function get(name:String):Dynamic return publicVariables.get(name);
    public function set(name:String, v:Dynamic):Void publicVariables.set(name, v);

    /** Ruta real de un script ("data/scripts/x.hx", con o sin extensión) en el mod activo y sus content/. */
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
    /** Ronda 161: scripts que existían en el mod y se saltearon (nombre en minúsculas). */
    public var skippedSeen:Array<String> = [];
    public function wasSkipped(name:String):Bool return skippedSeen.contains(name.toLowerCase());

    /**
     * Ronda 126: variables/funciones públicas de los scripts que Chimera reemplaza (skipFiles) y que OTROS scripts del
     * pack siguen leyendo. Voiid Chronicles: vcUI/vcNoteTypes llaman getKeyCountIndex/multikeySingDirs/multikeyStrumAnims/
     * strumLineNoteScales (multikey.hx); burnout.hx lee modcharts, Sporting.hx showOnlyStrums, stages Rejected/GodFDBG y
     * v2echos colorswapShader (vcModcharts.hx). Sin esto cada acceso lanzaba "Unknown variable" (vcNoteTypes.postUpdate
     * por frame con notas especiales, burnout.stepHit por step). Solo se instala si el mod trae el script reemplazado.
     */
    public function installSkippedShims():Void
    {
        var pv = publicVariables;
        if (isSkipped("vcModcharts.hx") && resolveScriptPath("songs/vcModcharts.hx") != null)
        {
            if (!pv.exists("modcharts")) pv.set("modcharts", true);
            if (!pv.exists("opponentPlay")) pv.set("opponentPlay", false);
            if (!pv.exists("showOnlyStrums")) pv.set("showOnlyStrums", false);
            // El colorswap real lo maneja VCModchart (FlxRuntimeShader, sin acceso .hue); null = rama "sin shader" del mod.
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
        if (ids.contains(id) || _importing.exists(id)) return new CnEvent({id: id, path: path});
        _importing.set(id, true);
        var mgr = HScriptManager.instance;
        var ok = mgr.loadCodenameScript(id, full, this);
        _importing.remove(id);
        if (!ok) return null;
        // Mismos callbacks de ciclo de vida que el resto del pack: si todavía no pasaron, entra a las listas de
        // pendientes (onCreate se reparte recorriendo LoadingState.pendingSongScriptOnCreates en vivo).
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
        return new CnEvent({id: id, path: path});
    }

    /** Codename: data/characters/<nombre>.hx con "this" = el personaje (x, y, playAnim... sueltos). */
    public function loadCharacterScripts(chars:Array<chimera.objects.Character>):Void
    {
        var mgr = HScriptManager.instance;
        for (c in chars)
        {
            if (c == null) continue;
            var full = resolveScriptPath("data/characters/" + c.curCharacter + ".hx");
            if (full == null || isSkipped(full)) continue;
            var id = "cnchar_" + HScriptManager.sanitizeScriptId(c.curCharacter);
            if (ids.contains(id)) continue;
            mgr.codenameParentOverride = c;
            var ok = false;
            try { ok = mgr.loadCodenameScript(id, full, this); }
            catch (e:Dynamic) { trace('[CnScriptPack] script de personaje ${c.curCharacter}: $e'); }
            mgr.codenameParentOverride = null;
            if (!ok) continue;
            mgr.setCodenameSecondary(id, PlayState.instance);
            if (!created) chimera.states.LoadingState.pendingSongScriptOnCreates.push(id);
            trace('[CnScriptPack] Script de personaje cargado: ${c.curCharacter}');
        }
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
        // Ronda 90: scripts de note type de Codename (data/notes/<tipo>.hx) de los tipos que usa el chart.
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
