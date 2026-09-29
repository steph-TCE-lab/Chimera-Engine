package chimera.vslice;

import flixel.FlxBasic;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.math.FlxPoint;
import chimera.backend.ClientPrefs;
import chimera.objects.Character;
import chimera.states.PlayState;
import chimera.codename.CnEvent.CnDynamicFields;

/**
 * Ronda 179: API de V-Slice (funkin.*) que usan los scripts .hxc, traducida a Chimera.
 * Solo cubre lo que usan los mods reales probados (Mindless Reborn, Playtime 2026); lo que falta falla dentro
 * del try/catch de cada callback (VSliceRuntime) sin cortar al resto.
 */
class VSliceApi
{
    /** import funkin.X -> shim. Tiene prioridad sobre las variables que setupInterp ya puso (PlayState, Paths...). */
    public static final SHIMS:Map<String, Dynamic> = [
        "funkin.play.PlayState" => VSPlayState,
        "funkin.play.stage.Stage" => VSStageProxy,
        "funkin.Conductor" => VSConductor,
        "funkin.save.Save" => VSSave,
        "funkin.Paths" => VSPaths,
        "funkin.Assets" => chimera.codename.CnStatics.CnAssets,
        "funkin.Preferences" => VSPreferences,
        "funkin.util.Constants" => VSConstants,
        "funkin.graphics.FunkinSprite" => VSFunkinSprite,
        "funkin.modding.module.ModuleHandler" => VSModuleHandler,
        "funkin.play.character.CharacterDataParser" => VSCharacterDataParser,
        "funkin.play.character.CharacterType" => VSCharacterType,
        "funkin.play.CountdownStep" => VSCountdownStep,
        "funkin.play.GameOverSubState" => VSGameOver,
        "funkin.play.components.HealthIcon" => chimera.ui.HealthIcon,
        // Estados que V-Slice compara con Std.isOfType(event.targetState, X): nunca son el PlayState.
        "funkin.ui.title.TitleState" => VSOtherState,
        "funkin.ui.options.OptionsState" => VSOtherState,
        "funkin.ui.options.PreferencesMenu" => VSOtherState,
        "funkin.play.PlayStatePlaylist" => VSOtherState,
        // Clases base y tipos de evento: solo se usan en "extends"/anotaciones; se registran para no ensuciar el log.
        "funkin.modding.module.Module" => VSOtherState,
        "funkin.play.song.Song" => VSOtherState,
        "funkin.play.event.SongEvent" => VSOtherState,
        "funkin.play.event.ScriptedSongEvent" => VSOtherState,
        "funkin.play.notes.notekind.NoteKind" => VSOtherState,
        "funkin.play.notes.notekind.ScriptedNoteKind" => VSOtherState,
        "funkin.play.character.SparrowCharacter" => VSOtherState,
        "funkin.play.character.BaseCharacter" => VSOtherState,
        "funkin.modding.events.ScriptEvent" => VSEvent,
        "funkin.modding.events.UpdateScriptEvent" => VSEvent,
        "funkin.modding.events.HitNoteScriptEvent" => VSEvent,
        "funkin.modding.events.SongLoadScriptEvent" => VSEvent,
        "funkin.modding.events.CountdownScriptEvent" => VSEvent
    ];

    public static inline function shimFor(className:String):Dynamic
        return className != null ? SHIMS.get(className) : null;

    // ---------------------------------------------------------------- zIndex (FlxBasic de V-Slice)

    public static var zIndexes:haxe.ds.ObjectMap<Dynamic, Int> = new haxe.ds.ObjectMap();
    public static function getZ(o:Dynamic):Int
    {
        if (o == null) return 0;
        if (zIndexes.exists(o)) return zIndexes.get(o);
        var ps = PlayState.instance;
        if (ps != null)
        {
            // Orden de V-Slice por defecto: gf 100, dad 200, bf 300.
            if (o == ps.gf) return 100;
            if (o == ps.dad) return 200;
            if (o == ps.boyfriend) return 300;
        }
        return 0;
    }

    // ---------------------------------------------------------------- campos que Chimera no tiene

    /** Marca "no manejado" para extraGet (null es un valor válido). */
    public static final NONE:Dynamic = {};

    /** Campos de V-Slice sobre objetos de Chimera (Character, HealthIcon, FlxSprite). Solo con el runtime activo. */
    public static function extraGet(o:Dynamic, f:String):Dynamic
    {
        if (f == "zIndex" && Std.isOfType(o, FlxBasic)) return getZ(o);
        if (Std.isOfType(o, Character))
        {
            var c:Character = cast o;
            switch (f)
            {
                case "characterId": return c.curCharacter;
                case "characterName": return c.curCharacter;
                case "characterType": return charType(c);
                case "cameraFocusPoint": return focusPoint(c);
                case "playAnimation":
                    return Reflect.makeVarArgs(function(a:Array<Dynamic>) { playAnimation(c, a[0], a[1] == true, a[3] == true); return null; });
                case "playSingAnimation":
                    return Reflect.makeVarArgs(function(a:Array<Dynamic>) { playSing(c, a[0], a[1] == true, a[2]); return null; });
                case "isSinging":
                    return function():Bool return c.animation != null && c.animation.curAnim != null && StringTools.startsWith(c.animation.curAnim.name, "sing");
                case "set_characterType" | "initHealthIcon" | "resetCharacter":
                    return Reflect.makeVarArgs(function(_) return null);
                case "getDeathCameraOffsets": return function() return [0.0, 0.0];
            }
        }
        if (Std.isOfType(o, chimera.ui.HealthIcon))
        {
            switch (f)
            {
                case "autoUpdate": return !_noAutoIcons.exists(o);
                case "updateHealthIcon": return Reflect.makeVarArgs(function(_) return null);
            }
        }
        return NONE;
    }

    /** true si se manejó. */
    public static function extraSet(o:Dynamic, f:String, v:Dynamic):Bool
    {
        if (f == "zIndex" && Std.isOfType(o, FlxBasic)) { zIndexes.set(o, Std.int(v)); return true; }
        if (f == "autoUpdate" && Std.isOfType(o, chimera.ui.HealthIcon))
        {
            if (v == false) _noAutoIcons.set(o, true) else _noAutoIcons.remove(o);
            return true;
        }
        return false;
    }
    static var _noAutoIcons:haxe.ds.ObjectMap<Dynamic, Bool> = new haxe.ds.ObjectMap();

    public static function charType(c:Character):String
    {
        var ps = PlayState.instance;
        if (ps == null) return VSCharacterType.OTHER;
        return c == ps.boyfriend ? VSCharacterType.BF : (c == ps.dad ? VSCharacterType.DAD : (c == ps.gf ? VSCharacterType.GF : VSCharacterType.OTHER));
    }

    static final SING_DIRS = ["singLEFT", "singDOWN", "singUP", "singRIGHT"];

    public static function playAnimation(c:Character, name:String, restart:Bool, reversed:Bool):Void
    {
        if (c == null || name == null) return;
        // V-Slice: un personaje con script puede reemplazar playAnimation (bfsword: sufijos de muerte).
        var h = VSliceRuntime.charHost(c);
        if (h != null && h.hasMethod("playAnimation")) { h.playAnimation(name, restart, false, reversed); return; }
        c.playAnim(name, restart, reversed);
    }

    public static function playSing(c:Character, dir:Dynamic, miss:Bool, ?suffix:String):Void
    {
        if (c == null || dir == null) return;
        var d:Int = Std.int(Math.abs(Std.int(dir))) % 4;
        var base = SING_DIRS[d] + (miss ? "miss" : "");
        var name = (suffix != null && suffix != "") ? base + "-" + suffix : base;
        if (c.animation != null && c.animation.getByName(name) == null && c.animOffsets != null && !c.animOffsets.exists(name)) name = base;
        c.holdTimer = 0;
        c.playAnim(name, true);
    }

    /** Punto de cámara del personaje (V-Slice cameraFocusPoint): centro + cameraPosition del JSON. */
    public static function focusPoint(c:Character):FlxPoint
    {
        var mid = c.getMidpoint();
        var p = FlxPoint.get(mid.x, mid.y);
        mid.put();
        var ps = PlayState.instance;
        var sign:Float = (ps != null && c == ps.boyfriend) ? -1 : 1;
        p.x += sign * 150 + (c.cameraPosition != null ? c.cameraPosition[0] * (sign < 0 ? -1 : 1) : 0);
        p.y += -100 + (c.cameraPosition != null ? c.cameraPosition[1] : 0);
        return p;
    }
}

/** Estados distintos del PlayState (TitleState, OptionsState...): solo sirven para Std.isOfType == false. */
class VSOtherState {}

/** funkin.play.PlayState: PlayState.instance devuelve este proxy (y Std.isOfType(x, PlayState) funciona con él). */
class VSPlayState implements CnDynamicFields
{
    public static var instance(get, never):VSPlayState;
    static var _inst:VSPlayState;
    static function get_instance():VSPlayState
    {
        if (PlayState.instance == null || VSliceRuntime.active == null) return null;
        if (_inst == null || _inst.ps != PlayState.instance) _inst = new VSPlayState(PlayState.instance);
        return _inst;
    }

    public var ps:PlayState;
    public function new(ps:PlayState) this.ps = ps;

    // Propiedades reales para que FlxTween (Reflect) pueda animarlas: tween(playState, {currentCameraZoom: x}).
    public var currentCameraZoom(get, set):Float;
    function get_currentCameraZoom():Float return ps.defaultCamZoom;
    function set_currentCameraZoom(v:Float):Float { ps.defaultCamZoom = v; return v; }
    public var health(get, set):Float;
    function get_health():Float return ps.targetHealth;
    function set_health(v:Float):Float { ps.targetHealth = v; ps.health = v; return v; }

    public function __cnHas(f:String):Bool return true;
    public function __cnGet(f:String):Dynamic
    {
        return switch (f)
        {
            case "currentCameraZoom" | "defaultCameraZoom" | "stageZoom": ps.defaultCamZoom;
            case "health": ps.targetHealth;
            case "camCutscene": ps.camOther;
            case "currentStage": VSStageProxy.get();
            case "playbackRate": 1.0;
            case "isMinimalMode": false;
            case "isBotPlayMode": ps.cpuControlled;
            case "isPracticeMode": PlayState.practiceMode;
            case "isInCutscene": ps.inCutscene;
            case "isPlayerTurn": VSliceRuntime.isPlayerTurn();
            case "cameraFollowPoint": ps.camFollow;
            case "currentSong": VSliceRuntime.songInfo();
            case "currentChart": VSliceRuntime.chartInfo();
            case "currentDifficulty": chimera.backend.CoolUtil.difficultyFromInt(PlayState.storyDifficulty);
            case "playerStrumline": VSStrumline.get(true);
            case "opponentStrumline": VSStrumline.get(false);
            case "comboPopUps": null;
            case "songScore": ps.songScore;
            case "startingSong": !ps.hasStartedCountdown();
            default: Reflect.getProperty(ps, f);
        };
    }
    public function __cnSet(f:String, v:Dynamic):Dynamic
    {
        switch (f)
        {
            case "currentCameraZoom" | "defaultCameraZoom" | "stageZoom": ps.defaultCamZoom = v;
            case "health": set_health(v);
            default: Reflect.setProperty(ps, f, v);
        }
        return v;
    }

    public function add(o:Dynamic):Dynamic return Std.isOfType(o, FlxBasic) ? ps.add(cast o) : o;
    public function insert(i:Int, o:Dynamic):Dynamic return Std.isOfType(o, FlxBasic) ? ps.insert(i < 0 ? 0 : i, cast o) : o;
    public function remove(o:Dynamic, ?splice:Bool = false):Dynamic return Std.isOfType(o, FlxBasic) ? ps.remove(cast o, splice) : o;
    public function get_currentChart():Dynamic return VSliceRuntime.chartInfo();
    public function cancelCameraZoomTween():Void {}
    public function resetCamera(?a:Dynamic, ?b:Dynamic, ?c:Dynamic):Void {}
}

/** funkin.play.stage.Stage vista desde PlayState.instance.currentStage (y base de los scripts de stage). */
class VSStageProxy implements CnDynamicFields
{
    static var _inst:VSStageProxy;
    public static function get():VSStageProxy
    {
        if (_inst == null) _inst = new VSStageProxy();
        return _inst;
    }
    public function new() {}

    public function getBoyfriend(?pop:Bool):Character { var ps = PlayState.instance; return ps != null ? ps.boyfriend : null; }
    public function getDad(?pop:Bool):Character { var ps = PlayState.instance; return ps != null ? ps.dad : null; }
    public function getGirlfriend(?pop:Bool):Character { var ps = PlayState.instance; return ps != null ? ps.gf : null; }
    public function getCharacter(id:String):Character
    {
        var ps = PlayState.instance;
        if (ps == null || id == null) return null;
        var low = id.toLowerCase();
        for (c in [ps.boyfriend, ps.dad, ps.gf]) if (c != null && c.curCharacter.toLowerCase() == low) return c;
        return switch (low) { case "bf" | "boyfriend": ps.boyfriend; case "dad": ps.dad; case "gf" | "girlfriend": ps.gf; default: null; };
    }
    public function getNamedProp(name:String):FlxSprite
    {
        var ps = PlayState.instance;
        if (ps == null || name == null) return null;
        var st = ps.stage;
        if (st != null && st.stageSprites.exists(name)) return st.stageSprites.get(name);
        var named = VSliceRuntime.namedProps.get(name);
        if (named != null) return named;
        var luaMap:Map<String, FlxSprite> = Reflect.field(ps, "luaSprites");
        var lua:Dynamic = luaMap != null ? luaMap.get(name) : null;
        return Std.isOfType(lua, FlxSprite) ? cast lua : null;
    }
    public var characters(get, never):Map<String, Character>;
    function get_characters():Map<String, Character>
    {
        var m = new Map<String, Character>();
        var ps = PlayState.instance;
        if (ps == null) return m;
        if (ps.boyfriend != null) m.set("bf", ps.boyfriend);
        if (ps.dad != null) m.set("dad", ps.dad);
        if (ps.gf != null) m.set("gf", ps.gf);
        return m;
    }
    /** V-Slice addCharacter(nuevo, tipo): acá se recarga el personaje del slot (changeCharacterInPlace). */
    public function addCharacter(token:Dynamic, type:Dynamic):Void
    {
        var ps = PlayState.instance;
        if (ps == null || token == null) return;
        var id:String = Std.isOfType(token, VSCharToken) ? (cast token : VSCharToken).characterId : (Std.isOfType(token, Character) ? (cast token : Character).curCharacter : null);
        if (id == null) return;
        var t = Std.string(type).toUpperCase();
        var slot:Character = (t == VSCharacterType.BF) ? ps.boyfriend : (t == VSCharacterType.GF ? ps.gf : ps.dad);
        if (slot == null) return;
        VSliceRuntime.pendingDestroy.remove(slot);
        slot.visible = true;
        ps.changeCharacterInPlace(slot, id);
        if (Std.isOfType(token, VSCharToken)) (cast token : VSCharToken).bound = slot;
    }
    public function add(o:Dynamic):Dynamic return VSliceRuntime.stageAdd(o);
    public function remove(o:Dynamic):Dynamic { var ps = PlayState.instance; return (ps != null && Std.isOfType(o, FlxBasic)) ? ps.remove(cast o, true) : o; }
    public function refresh():Void VSliceRuntime.refreshZ();

    public function __cnHas(f:String):Bool return true;
    public function __cnGet(f:String):Dynamic
    {
        var ps = PlayState.instance;
        return switch (f)
        {
            case "camZoom": ps != null ? ps.defaultCamZoom : 1.0;
            case "id" | "stageName": PlayState.curStage;
            case "characters": get_characters();
            default: (ps != null && ps.stage != null) ? Reflect.getProperty(ps.stage, f) : null;
        };
    }
    public function __cnSet(f:String, v:Dynamic):Dynamic
    {
        var ps = PlayState.instance;
        if (f == "camZoom" && ps != null) ps.defaultCamZoom = v;
        else if (ps != null && ps.stage != null) Reflect.setProperty(ps.stage, f, v);
        return v;
    }
}

/** Resultado de CharacterDataParser.fetchCharacter: el cambio real ocurre en addCharacter (mismo objeto de Chimera). */
class VSCharToken implements CnDynamicFields
{
    public var characterId:String;
    public var bound:Character;
    var _f:Map<String, Dynamic> = new Map();
    public function new(id:String) characterId = id;
    public function set_characterType(t:Dynamic):Void {}
    public function initHealthIcon(isOpponent:Bool):Void {}
    public function destroy():Void {}
    public function kill():Void {}
    public function __cnHas(f:String):Bool return true;
    public function __cnGet(f:String):Dynamic
    {
        if (bound != null) { var r = VSliceApi.extraGet(bound, f); return r != VSliceApi.NONE ? r : Reflect.getProperty(bound, f); }
        return _f.get(f);
    }
    public function __cnSet(f:String, v:Dynamic):Dynamic
    {
        if (f == "zIndex") { if (bound != null) VSliceApi.zIndexes.set(bound, Std.int(v)); _f.set(f, v); return v; }
        if (bound != null) { if (!VSliceApi.extraSet(bound, f, v)) Reflect.setProperty(bound, f, v); }
        else _f.set(f, v);
        return v;
    }
}

class VSCharacterDataParser
{
    public static function fetchCharacter(id:String, ?debug:Bool):VSCharToken
        return (id == null || id == "") ? null : new VSCharToken(id);
    public static function listCharacterIds():Array<String> return [];
}

class VSCharacterType
{
    public static var BF:String = "BF";
    public static var DAD:String = "DAD";
    public static var GF:String = "GF";
    public static var OTHER:String = "OTHER";
}

class VSCountdownStep
{
    public static var BEFORE:String = "BEFORE";
    public static var THREE:String = "THREE";
    public static var TWO:String = "TWO";
    public static var ONE:String = "ONE";
    public static var GO:String = "GO";
    public static var AFTER:String = "AFTER";
}

class VSGameOver
{
    public static var instance:Dynamic = null;
    public static var musicSuffix:String = "";
    public static var blueBallSuffix:String = "";
}

class VSConstants
{
    public static var PIXELS_PER_MS:Float = 0.45;
    public static var STEPS_PER_BEAT:Int = 4;
    public static var DEFAULT_ZOOM:Float = 1.05;
}

class VSPreferences
{
    public static var flashingLights(get, never):Bool;
    static function get_flashingLights():Bool return ClientPrefs.getGameplaySetting("flashingLights", true) == true;
    public static var downscroll(get, never):Bool;
    static function get_downscroll():Bool return ClientPrefs.downScroll;
    public static var antialiasing(get, never):Bool;
    static function get_antialiasing():Bool return ClientPrefs.globalAntialiasing;
    public static var naughtyness(get, never):Bool;
    static function get_naughtyness():Bool return true;
    public static var zoomCamera(get, never):Bool;
    static function get_zoomCamera():Bool return ClientPrefs.cameraZoomOnBeat;
}

/** funkin.Conductor: Conductor.instance.songPosition / bpm / beatLengthMs / stepLengthMs / currentBeat... */
class VSConductor implements CnDynamicFields
{
    public static var instance(get, never):VSConductor;
    static var _inst:VSConductor;
    static function get_instance():VSConductor { if (_inst == null) _inst = new VSConductor(); return _inst; }
    public function new() {}
    public function __cnHas(f:String):Bool return true;
    public function __cnGet(f:String):Dynamic
    {
        var ps = PlayState.instance;
        return switch (f)
        {
            case "songPosition": chimera.backend.Conductor.songPosition;
            case "bpm" | "startingBPM": chimera.backend.Conductor.bpm;
            case "beatLengthMs": chimera.backend.Conductor.crochet;
            case "stepLengthMs": chimera.backend.Conductor.stepCrochet;
            case "measureLengthMs": chimera.backend.Conductor.crochet * 4;
            case "currentBeat": ps != null ? Reflect.getProperty(ps, "curBeat") : 0;
            case "currentStep": ps != null ? Reflect.getProperty(ps, "curStep") : 0;
            case "currentBeatTime": chimera.backend.Conductor.songPosition / chimera.backend.Conductor.crochet;
            case "currentStepTime": chimera.backend.Conductor.songPosition / chimera.backend.Conductor.stepCrochet;
            case "currentMeasure": ps != null ? Std.int(Reflect.getProperty(ps, "curBeat") / 4) : 0;
            case "beatsPerMeasure": 4;
            case "stepsPerMeasure": 16;
            default: Reflect.getProperty(chimera.backend.Conductor, f);
        };
    }
    public function __cnSet(f:String, v:Dynamic):Dynamic return v;
}

/** funkin.save.Save: solo modOptions (persistido) y flush(). */
class VSSave
{
    public static var instance(get, never):VSSave;
    static var _inst:VSSave;
    static function get_instance():VSSave { if (_inst == null) _inst = new VSSave(); return _inst; }

    public var modOptions:Map<String, Dynamic>;
    var save:flixel.util.FlxSave;

    public function new()
    {
        save = new flixel.util.FlxSave();
        try { save.bind("vslice_modoptions", "chimera"); } catch (e:Dynamic) {}
        var m:Dynamic = (save.data != null) ? save.data.modOptions : null;
        modOptions = Std.isOfType(m, haxe.ds.StringMap) ? cast m : new Map<String, Dynamic>();
    }

    public function flush():Void
    {
        try { save.data.modOptions = modOptions; save.flush(); } catch (e:Dynamic) { trace('[VSSave] flush: $e'); }
    }
}

/** funkin.Paths: frag/vert (shaders) + el resto de Chimera Paths (classFallbacks). */
class VSPaths
{
    public static function frag(key:String, ?lib:String):String return shaderPath(key, "frag");
    public static function vert(key:String, ?lib:String):String return shaderPath(key, "vert");
    /** "assets/shaders/x.frag": CnAssets.getText (Assets de V-Slice/openfl) lo resuelve al mod. */
    static function shaderPath(key:String, ext:String):String
    {
        var f = chimera.codename.CnStatics.CnAssets.toFile('assets/shaders/$key.$ext');
        return f != null ? f : 'assets/shaders/$key.$ext';
    }
    public static function image(key:String, ?lib:String):Dynamic return chimera.backend.Paths.image(key);
    public static function getSparrowAtlas(key:String, ?lib:String):Dynamic return chimera.backend.Paths.getSparrowAtlas(key);
    public static function font(key:String, ?lib:String):String
    {
        var f = chimera.backend.Paths.font(key);
        if (f == null && key != null && key.indexOf(".") == -1) f = chimera.backend.Paths.font(key + ".ttf");
        return f;
    }
    public static function sound(key:String, ?lib:String):Dynamic return chimera.backend.Paths.sound(key);
    public static function music(key:String, ?lib:String):Dynamic return chimera.backend.Paths.music(key);
    public static function video(key:String, ?lib:String):String return chimera.backend.Paths.video(key);
}

/** funkin.graphics.FunkinSprite. */
class VSFunkinSprite extends FlxSprite
{
    public function new(?x:Float = 0, ?y:Float = 0)
    {
        super(x, y);
        antialiasing = ClientPrefs.globalAntialiasing;
    }
    public function makeSolidColor(w:Int, h:Int, color:Int = 0xFFFFFFFF):VSFunkinSprite
    {
        makeGraphic(1, 1, color);
        scale.set(w, h);
        updateHitbox();
        return this;
    }
    public function loadTexture(key:String):VSFunkinSprite
    {
        var g = chimera.backend.Paths.image(key);
        if (g != null) loadGraphic(g);
        return this;
    }
    public function loadSparrow(key:String):VSFunkinSprite
    {
        var a = chimera.backend.Paths.getSparrowAtlas(key);
        if (a != null) frames = a;
        return this;
    }
    public static function create(x:Float = 0, y:Float = 0, key:String):VSFunkinSprite return new VSFunkinSprite(x, y).loadTexture(key);
    public static function createSparrow(x:Float = 0, y:Float = 0, key:String):VSFunkinSprite return new VSFunkinSprite(x, y).loadSparrow(key);
}

/** funkin.modding.module.ModuleHandler. */
class VSModuleHandler
{
    public static function getModule(id:String):VSScriptHost
        return VSliceRuntime.active != null ? VSliceRuntime.active.moduleById(id) : null;
    public static function activateModule(id:String):Void { var m = getModule(id); if (m != null) m.active = true; }
    public static function deactivateModule(id:String):Void { var m = getModule(id); if (m != null) m.active = false; }
}

/** Strumline de V-Slice mínimo: strumlineNotes = strums de Chimera; notas/holds vacíos (no hay equivalente directo). */
class VSStrumline implements CnDynamicFields
{
    static var _p:VSStrumline;
    static var _o:VSStrumline;
    public static function get(player:Bool):VSStrumline
    {
        if (player) { if (_p == null) _p = new VSStrumline(true); return _p; }
        if (_o == null) _o = new VSStrumline(false);
        return _o;
    }
    public var isPlayer:Bool;
    public var holdNotes:Dynamic = {members: []};
    public var notes:Dynamic = {members: []};
    public function new(p:Bool) isPlayer = p;
    public function __cnHas(f:String):Bool return true;
    public function __cnGet(f:String):Dynamic
    {
        var ps = PlayState.instance;
        var strums:Dynamic = ps != null ? (isPlayer ? ps.playerStrums : ps.opponentStrums) : null;
        return switch (f)
        {
            case "strumlineNotes" | "members": strums;
            case "x": (strums != null && strums.members.length > 0) ? strums.members[0].x : 0;
            case "y": (strums != null && strums.members.length > 0) ? strums.members[0].y : 0;
            case "alpha": (strums != null && strums.members.length > 0) ? strums.members[0].alpha : 1;
            case "visible": (strums != null && strums.members.length > 0) ? strums.members[0].visible : true;
            default: null;
        };
    }
    public function __cnSet(f:String, v:Dynamic):Dynamic
    {
        var ps = PlayState.instance;
        var strums:Dynamic = ps != null ? (isPlayer ? ps.playerStrums : ps.opponentStrums) : null;
        if (strums != null && (f == "alpha" || f == "visible"))
            for (s in (strums.members : Array<Dynamic>)) if (s != null) Reflect.setProperty(s, f, v);
        return v;
    }
}

/** SongEventData de V-Slice (time, eventKind, value + getters tipados). */
class VSEventData
{
    public var time:Float;
    public var eventKind:String;
    public var value:Dynamic;
    public var activated:Bool = false;
    public function new(t:Float, kind:String, v:Dynamic) { time = t; eventKind = kind; value = v; }
    public function getDynamic(key:String):Dynamic return (value != null && Reflect.isObject(value) && !Std.isOfType(value, String)) ? Reflect.field(value, key) : null;
    public function getFloat(key:String):Null<Float>
    {
        var v = getDynamic(key);
        if (v == null) return null;
        var f = Std.parseFloat(Std.string(v));
        return Math.isNaN(f) ? null : f;
    }
    public function getInt(key:String):Null<Int> { var f = getFloat(key); return f == null ? null : Std.int(f); }
    public function getBool(key:String):Null<Bool> { var v = getDynamic(key); return v == null ? null : (v == true || Std.string(v) == "true"); }
    public function getString(key:String):String { var v = getDynamic(key); return v == null ? null : Std.string(v); }
}

/** SongNoteData de V-Slice construido desde una Note de Chimera. */
class VSNoteData
{
    public var time:Float;
    public var data:Int;
    public var length:Float;
    public var kind:String;
    var mustHit:Bool;
    public function new(n:chimera.objects.Note)
    {
        time = n.strumTime;
        data = Std.int(Math.abs(n.noteData)) % 4 + (n.mustPress ? 0 : 4);
        length = n.sustainLength;
        kind = (n.noteType != null && n.noteType != "") ? n.noteType : null;
        mustHit = n.mustPress;
    }
    public function getDirection(?strumlineSize:Int = 4):Int return data % 4;
    public function getMustHitNote(?strumlineSize:Int = 4):Bool return mustHit;
    public function getStrumlineIndex(?strumlineSize:Int = 4):Int return mustHit ? 0 : 1;
}

/** NoteSprite de V-Slice (event.note). */
class VSNote
{
    public var noteData:VSNoteData;
    public var direction:Int;
    public var kind:String;
    public var strumTime:Float;
    public var hasBeenHit:Bool;
    public var isHoldNote:Bool;
    public var sprite:chimera.objects.Note;
    public function new(n:chimera.objects.Note, hit:Bool)
    {
        sprite = n;
        noteData = new VSNoteData(n);
        direction = noteData.getDirection();
        kind = noteData.kind;
        strumTime = n.strumTime;
        hasBeenHit = hit;
        isHoldNote = n.sustainLength > 0;
    }
    public function get_isHoldNote():Bool return isHoldNote;
}

/** ScriptEvent genérico: campos según el tipo + cancel(). */
class VSEvent implements CnDynamicFields
{
    public var type:String;
    public var eventCanceled:Bool = false;
    public var cancelable:Bool = true;
    var _f:Map<String, Dynamic>;
    public function new(type:String, ?fields:Map<String, Dynamic>) { this.type = type; _f = fields != null ? fields : new Map(); }
    public function cancel():Void eventCanceled = true;
    public function cancelEvent():Void eventCanceled = true;
    public function stopPropagation():Void {}
    public function __cnHas(f:String):Bool return true;
    public function __cnGet(f:String):Dynamic return _f.get(f);
    public function __cnSet(f:String, v:Dynamic):Dynamic { _f.set(f, v); return v; }
}
