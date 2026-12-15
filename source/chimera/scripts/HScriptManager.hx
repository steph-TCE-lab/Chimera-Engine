// Modificado por m28KING para Chimera Engine. Contiene código derivado de Psych Engine (psychlua: TextFunctions, ExtraFunctions, ShaderFunctions, ReflectionFunctions, LuaUtils) y de Codename Engine (PR #1044) (Apache License 2.0); ver THIRD_PARTY_NOTICES.md.
package chimera.scripts;

import hscript.Parser;
import hscript.Interp;
import Type.ValueType;
import chimera.backend.Paths;
import chimera.backend.ClientPrefs;
import chimera.backend.Conductor;
import chimera.backend.Song;
import chimera.backend.AudioManager;
import chimera.backend.ShaderManager;
import chimera.backend.CoolUtil;
import chimera.objects.Character;
import chimera.objects.CharacterTrail;
import chimera.objects.Note;
import chimera.objects.StrumNote;
import chimera.states.PlayState;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxCamera;
import flixel.addons.display.FlxRuntimeShader;
import openfl.filters.ShaderFilter;
import flixel.FlxObject;
import flixel.group.FlxGroup;
import flixel.group.FlxSpriteGroup;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxEase.EaseFunction;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import flixel.util.FlxSave;
import flixel.input.gamepad.FlxGamepadInputID;
import flixel.text.FlxText;
import flixel.math.FlxMath;
import flixel.sound.FlxSound;
import sys.io.File;
import sys.FileSystem;
using StringTools;

class HScriptManager
{
    public static var instance(default, null):HScriptManager = new HScriptManager();

    private var scripts:Map<String, Interp>                          = new Map();
    private var luaRuntimes:Map<String, chimera.scripts.LuaRuntime>     = new Map();
    // Psych: un intérprete hscript persistente por script Lua; cada runHaxeCode reparsa y ejecuta el código
    // sobre ese mismo intérprete, así que las variables de una llamada siguen vivas en la siguiente.
    private var luaHaxeInterps:Map<String, Interp> = new Map();
    private var luaPendingHaxeLibs:Map<String, Map<String, Dynamic>> = new Map();
    private var scriptPaths:Map<String, String>                      = new Map();
    // El orden explícito evita depender del hash interno de Map y se comparte entre HScript, Lua y note types nativos.
    private var scriptLoadOrder:Array<String> = [];
    public function getLoadedScriptFiles():Array<String>
        return [for (p in scriptPaths) if (p != null && !StringTools.startsWith(p, "inline:")) p];
    private var scriptGlobals:Map<String, Map<String, Dynamic>>      = new Map();
    // Compartido entre todos los scripts (setOnLuas); scriptGlobals es por script.
    public static var sharedLuaGlobals:Map<String, Dynamic> = new Map();
    // Estático: los saves de initSaveData/getDataFromSave/setDataFromSave viven mientras el juego esté abierto,
    // no solo mientras el script esté activo (como MusicBeatState.getVariables() en Psych).
    private static var scriptSaves:Map<String, FlxSave>               = new Map();
    private static var scriptCreatedInstances:Map<String, Dynamic>    = new Map();
    // Timers de runTimer indexados por "scriptId::tag" (cancelTimer los busca así).
    private static var activeTimers:Map<String, flixel.util.FlxTimer> = new Map();

    static inline var LUA_TIMER_OWNER:String = "__lua_timers__";

    static function _blendFromString(blend:String):openfl.display.BlendMode
    {
        if (blend == null) return openfl.display.BlendMode.NORMAL;
        return switch (StringTools.trim(blend).toLowerCase())
        {
            case 'add': openfl.display.BlendMode.ADD;
            case 'alpha': openfl.display.BlendMode.ALPHA;
            case 'darken': openfl.display.BlendMode.DARKEN;
            case 'difference': openfl.display.BlendMode.DIFFERENCE;
            case 'erase': openfl.display.BlendMode.ERASE;
            case 'hardlight': openfl.display.BlendMode.HARDLIGHT;
            case 'invert': openfl.display.BlendMode.INVERT;
            case 'layer': openfl.display.BlendMode.LAYER;
            case 'lighten': openfl.display.BlendMode.LIGHTEN;
            case 'multiply': openfl.display.BlendMode.MULTIPLY;
            case 'overlay': openfl.display.BlendMode.OVERLAY;
            case 'screen': openfl.display.BlendMode.SCREEN;
            case 'shader': openfl.display.BlendMode.SHADER;
            case 'subtract': openfl.display.BlendMode.SUBTRACT;
            default: openfl.display.BlendMode.NORMAL;
        };
    }

    /** LuaUtils.getTweenEaseByString de Psych, sin distinguir mayúsculas. null si no es un nombre de Psych. */
    public static function psychEaseByName(name:String):Null<EaseFunction>
    {
        if (name == null) return null;
        return switch (StringTools.trim(name).toLowerCase())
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
            case 'smoothstepinout': FlxEase.smoothStepInOut;
            case 'smoothstepout': FlxEase.smoothStepOut;
            case 'smootherstepin': FlxEase.smootherStepIn;
            case 'smootherstepinout': FlxEase.smootherStepInOut;
            case 'smootherstepout': FlxEase.smootherStepOut;
            case 'linear': FlxEase.linear;
            default: null;
        };
    }

    private static function cancelNamedTimer(scriptId:String, tag:String):Void
    {
        var key = scriptId + "::" + tag;
        if (activeTimers.exists(key))
        {
            var t = activeTimers.get(key);
            if (t != null) t.cancel();
            activeTimers.remove(key);
        }
    }
    // Objeto en curso por script (p. ej. la Note que procesa un notetype): resuelve getProperty("note.X") y
    // setProperty("note.X", v) sin pasar el objeto Haxe a Lua.
    private var scriptContext:Map<String, Dynamic>                    = new Map();
    // Lua_helper.callbacks (linc_luajit) es un Map estático global, compartido por todos los scripts Lua.
    // Este id indica cuál está corriendo (como lastCalledScript de Psych); los callbacks resuelven contra él.
    private var currentLuaScriptId:String = null;

    public var codenameLoad:Bool = false;
    /** "this" para scripts de Codename que se cargan fuera del gameplay. */
    public var codenameParentOverride:Dynamic = null;
    var _nextCodename:chimera.codename.CodenameSyntax.CodenamePreprocessed = null;
    var _loadingPack:chimera.codename.CnScriptPack = null;
    var _codenamePackOf:Map<String, chimera.codename.CnScriptPack> = new Map();
    var _codenameDetached:Map<String, Bool> = new Map();
    /** Nota del callback de hit/miss en curso (para armar el evento de Codename). */
    public static var currentNote:Dynamic = null;

    public function loadCodenameScript(scriptId:String, path:String, pack:chimera.codename.CnScriptPack):Bool
    {
        var prevLoad = codenameLoad, prevPack = _loadingPack;
        var prevParent = codenameParentOverride;
        if (pack != null && pack.scriptParents.exists(scriptId))
            codenameParentOverride = pack.scriptParents.get(scriptId);
        codenameLoad = true;
        _loadingPack = pack;
        var ok = false;
        try { ok = loadScript(scriptId, path, false); }
        catch (e:Dynamic) { trace('[HScriptManager] Error cargando script Codename $path: $e'); }
        codenameLoad = prevLoad;
        _loadingPack = prevPack;
        codenameParentOverride = prevParent;
        if (ok && pack != null)
        {
            pack.add(scriptId, path);
            _codenameStyle.set(scriptId, true);
        }
        return ok;
    }

    public function isCodenameScript(scriptId:String):Bool return _codenamePackOf.exists(scriptId);
    public function isCodenameStyle(scriptId:String):Bool return _codenameStyle.exists(scriptId);

    public function getCodenameScriptObject(scriptId:String):Dynamic return scripts.get(scriptId);
    public function getCodenameScriptPath(scriptId:String):String return scriptPaths.get(scriptId);

    public function getCodenameScriptId(script:Dynamic):String
    {
        if (script == null) return null;
        for (id in scripts.keys()) if (scripts.get(id) == script && _codenameStyle.exists(id)) return id;
        return null;
    }

    public function attachCodenameScript(scriptId:String, pack:chimera.codename.CnScriptPack):Void
    {
        if (scriptId == null || pack == null || !scripts.exists(scriptId)) return;
        _codenameDetached.remove(scriptId);
        _codenamePackOf.set(scriptId, pack);
        _codenameStyle.set(scriptId, true);
        var it = scripts.get(scriptId);
        if (it == null || !Std.isOfType(it, CustomInterp)) return;
        var ci:CustomInterp = cast it;
        var scriptParent = pack.scriptParents.get(scriptId);
        if (scriptParent != null) ci.setParentInstance(scriptParent);
        else if (!StringTools.startsWith(scriptId, "cnchar_")) ci.setParentInstance(pack.game != null ? pack.game : PlayState.instance);
        ci.setSecondaryInstance(PlayState.instance);
    }

    public function detachCodenameScript(scriptId:String, pack:chimera.codename.CnScriptPack):Void
    {
        if (scriptId == null || _codenamePackOf.get(scriptId) != pack) return;
        _codenamePackOf.remove(scriptId);
        _codenameDetached.set(scriptId, true);
    }

    /** No-op: los scripts de importScript ya quedan en el pack durante la carga. */
    public function importingCodenameDone(pack:chimera.codename.CnScriptPack):Void {}

    public function attachCodenamePack(pack:chimera.codename.CnScriptPack, ps:PlayState):Void
    {
        if (pack == null) return;
        for (id in pack.ids)
        {
            if (StringTools.startsWith(id, "cnchar_")) continue;
            var it = scripts.get(id);
            if (it != null && Std.isOfType(it, CustomInterp))
            {
                var ci:CustomInterp = cast it;
                if (!StringTools.startsWith(id, "cnchar_")) ci.setParentInstance(pack.game != null ? pack.game : ps);
                ci.setSecondaryInstance(ps);
            }
        }
    }

    public function setCodenameSecondary(scriptId:String, inst:Dynamic):Void
    {
        var it = scripts.get(scriptId);
        if (it != null && Std.isOfType(it, CustomInterp)) (cast it : CustomInterp).setSecondaryInstance(inst);
    }

    public function attachCodenameParent(pack:chimera.codename.CnScriptPack, parent:Dynamic):Void
    {
        if (pack == null) return;
        for (id in pack.ids)
        {
            var it = scripts.get(id);
            if (it != null && Std.isOfType(it, CustomInterp))
            {
                var ci:CustomInterp = cast it;
                ci.setParentInstance(parent);
                ci.setSecondaryInstance(null);
                ci.variables.set("state", parent);
            }
        }
    }

    /**
     * Codename: "import X;" de un archivo de source/X.hx del mod (clase + funciones de módulo). Se ejecuta en el
     * mismo intérprete (sus funciones quedan disponibles) y sus clases se registran (nativas o ScriptedClass).
     */
    function _loadCodenameSourceImports(ci:CustomInterp, imports:Array<Array<String>>, scriptId:String):Void
    {
        if (imports == null) return;
        for (imp in imports)
        {
            var full = imp[0];
            if (full == null || full.indexOf(".") != -1) continue;
            var path = chimera.codename.CnScriptPack.resolveScriptPath("source/" + full + ".hx");
            if (path == null) continue;
            try
            {
                var info = chimera.codename.CodenameSyntax.preprocess(File.getContent(path));
                var code = rewriteArrowFunctions(info.code);
                var subImports = _extractImports(code);
                code = stripModuleDeclarations(code);
                code = stripVarTypeAnnotations(code);
                code = fixCStyleForLoopsBalanced(code);
                _applyImports(ci, subImports, scriptId);
                var parser = new Parser();
                parser.allowJSON = true; parser.allowMetadata = true; parser.allowTypes = true;
                chimera.codename.ScriptedClass.registerAll(ci, info.classes, scriptId);
                ci.execute(parser.parseString(code));
                trace('[HScriptManager] $scriptId (Codename): import de source/$full.hx cargado');
            }
            catch (e:Dynamic) { trace('[HScriptManager] $scriptId (Codename): error en source/$full.hx: $e'); }
        }
    }

    /** Llamada directa a una función de un script de Codename (sin traducción de callbacks de Psych). */
    public function callCodenameRaw(scriptId:String, funcName:String, ?args:Array<Dynamic>):Dynamic
    {
        var interp = scripts.get(scriptId);
        if (interp == null || !interp.variables.exists(funcName)) return null;
        var fn = interp.variables.get(funcName);
        if (fn == null || !Reflect.isFunction(fn)) return null;
        if (args == null) args = [];
        try { return Reflect.callMethod(null, fn, args); }
        catch (e:Dynamic)
        {
            var msg = Std.string(e);
            if (msg.indexOf("Invalid number of parameters") != -1)
            {
                var ereg = new EReg("required (\\d+)", "");
                if (ereg.match(msg))
                {
                    var expected = Std.parseInt(ereg.matched(1));
                    var adj = args.copy();
                    while (adj.length < expected) adj.push(null);
                    if (adj.length > expected) adj = adj.slice(0, expected);
                    try { return Reflect.callMethod(null, fn, adj); }
                    catch (e2:Dynamic) { trace('[HScriptManager] Error en $funcName de $scriptId: $e2'); return null; }
                }
            }
            trace('[HScriptManager] Error en $funcName de $scriptId: $e');
            return null;
        }
    }

    static final CN_CLASS_ALIASES:Map<String, String> = [
        "funkin.backend.assets.Paths" => "chimera.codename.CnPaths",
        "funkin.backend.assets.ModsFolder" => "chimera.codename.CnMenuSupport.CnModsFolder",
        "funkin.backend.assets.ModsFolderLibrary" => "chimera.codename.CnMenuSupport.CnLibrary",
        "funkin.backend.utils.DiscordUtil" => "chimera.codename.CnMenuSupport.CnDiscordUtil",
        "funkin.backend.utils.WindowUtils" => "chimera.codename.CnMenuSupport.CnWindowUtils",
        "funkin.backend.utils.CoolUtil" => "chimera.codename.CnCoolUtil",
        "funkin.options.Options" => "chimera.codename.CnOptions",
        "funkin.options.PlayerSettings" => "chimera.codename.CnMenuSupport.CnPlayerSettings",
        "funkin.backend.system.Controls" => "chimera.backend.Controls",
        "funkin.backend.scripting.Script" => "chimera.codename.CnScript",
        "funkin.backend.system.Conductor" => "chimera.codename.CnConductor",
        "funkin.game.PlayState" => "chimera.codename.CnPlayState",
        "funkin.game.Character" => "chimera.objects.Character",
        "funkin.game.Stage" => "chimera.objects.Stage",
        "funkin.game.Note" => "chimera.objects.Note",
        "funkin.game.Strum" => "chimera.objects.StrumNote",
        "funkin.game.StrumLine" => "chimera.codename.CnStrumLine",
        "funkin.game.HealthIcon" => "chimera.ui.HealthIcon",
        "funkin.game.HudCamera" => "flixel.FlxCamera",
        "funkin.backend.shaders.CustomShader" => "chimera.codename.CnCustomShader",
        "funkin.backend.shaders.FunkinShader" => "chimera.codename.CnFunkinShader",
        "funkin.system.FunkinSprite" => "chimera.codename.CnFunkinSprite",
        "funkin.backend.FunkinSprite" => "chimera.codename.CnFunkinSprite",
        "funkin.backend.scripting.EventManager" => "chimera.codename.CnEventManager",
        "lime.utils.Assets" => "chimera.codename.CnAssets",
        "openfl.utils.Assets" => "chimera.codename.CnAssets",
        "flixel.math.FlxPoint" => "chimera.codename.CnFlxPoint",
        "flixel.util.FlxAxes" => "chimera.codename.CnFlxAxes",
        "funkin.backend.chart.Chart" => "chimera.codename.CnChart",
        "funkin.savedata.FunkinSave" => "chimera.codename.CnFunkinSave",
        "funkin.backend.utils.AudioAnalyzer" => "chimera.codename.CnAudioAnalyzer",
        "funkin.backend.MusicBeatGroup" => "flixel.group.FlxTypedGroup",
        "funkin.backend.scripting.ModState" => "chimera.codename.CnMenuHost",
        "funkin.menus.MainMenuState" => "chimera.states.FreeplayState",
        "funkin.menus.FreeplayState" => "chimera.codename.CnFreeplayHost",
        "funkin.menus.StoryMenuState" => "chimera.states.StoryMenuState",
        "funkin.menus.TitleState" => "chimera.states.TitleState",
        "voiid.Leaderboards" => "chimera.codename.CnMenuSupport.CnLeaderboards"
    ];

    function _setupCodenameInterp(ci:CustomInterp, scriptId:String, imports:Array<Array<String>>, info:chimera.codename.CodenameSyntax.CodenamePreprocessed):Void
    {
        var pack = _loadingPack != null ? _loadingPack : chimera.codename.CnScriptPack.current;
        ci.codenameMode = true;
        ci.sharedVars = pack != null ? pack.publicVariables : new Map();
        ci.publicNames = info != null ? info.publics : [];
        var game = chimera.codename.CnGame.current;
        if (codenameParentOverride != null) { ci.setParentInstance(codenameParentOverride); ci.variables.set("state", codenameParentOverride); }
        else
        {
            if (game != null) ci.setParentInstance(game);
            if (PlayState.instance != null) ci.setSecondaryInstance(PlayState.instance);
        }
        if (!_cnFallbacksAdded) // Flag propio: PsychShims también agrega fallbacks, la longitud no sirve como señal.
        {
            _cnFallbacksAdded = true;
            CustomInterp.classFallbacks.push({from: chimera.codename.CnStatics.CnCoolUtil, to: CoolUtil});
            CustomInterp.classFallbacks.push({from: chimera.codename.CnStatics.CnOptions, to: ClientPrefs});
            CustomInterp.classFallbacks.push({from: chimera.codename.CnStatics.CnConductor, to: Conductor});
            CustomInterp.classFallbacks.push({from: chimera.codename.CnStatics.CnPaths, to: Paths});
            CustomInterp.classFallbacks.push({from: chimera.codename.CnStatics.CnPlayState, to: PlayState});
        }
        var v = ci.variables;
        v.set("Paths", chimera.codename.CnStatics.CnPaths);
        v.set("Assets", chimera.codename.CnStatics.CnAssets);
        v.set("CoolUtil", chimera.codename.CnStatics.CnCoolUtil);
        v.set("Options", chimera.codename.CnStatics.CnOptions);
        v.set("Conductor", chimera.codename.CnStatics.CnConductor);
        v.set("PlayState", chimera.codename.CnStatics.CnPlayState);
        v.set("Script", chimera.codename.CnStatics.CnScript);
        v.set("CustomShader", chimera.codename.CodenameShader.CnCustomShader);
        v.set("FunkinShader", chimera.codename.CodenameShader.CnFunkinShader);
        v.set("FunkinSprite", chimera.codename.CnFunkinSprite);
        v.set("FunkinText", flixel.text.FlxText);
        v.set("EventManager", chimera.codename.CnScriptPack.CnEventManager);
        v.set("FlxPoint", chimera.codename.CnScriptPack.CnFlxPoint);
        v.set("FlxAxes", chimera.codename.CnScriptPack.CnFlxAxes);
        v.set("StrumLine", chimera.codename.CnStrumLine);
        v.set("Strum", StrumNote);
        v.set("Note", Note);
        v.set("Character", Character);
        v.set("HealthIcon", chimera.ui.HealthIcon);
        v.set("Json", JsonShim); // haxe.Json.parse es inline y no se puede llamar por reflexión: se expone un shim.
        v.set("Xml", Xml);
        v.set("FlxCamera", FlxCamera);
        v.set("FlxSprite", FlxSprite);
        v.set("FlxG", FlxG);
        v.set("state", FlxG.state);
        v.set("importScript", function(path:String):Dynamic {
            var p = pack != null ? pack : chimera.codename.CnScriptPack.current;
            return p != null ? p.importScript(path) : null;
        });
        v.set("disableScript", function() {});
        v.set("__script__", {path: scriptId});
        v.set("scripts", pack);
        v.set("MainMenuState", chimera.states.FreeplayState);
        v.set("MusicBeatGroup", flixel.group.FlxGroup);
        v.set("Chart", chimera.codename.CnMenuSupport.CnChart);
        v.set("FunkinSave", chimera.codename.CnMenuSupport.CnFunkinSave);
        v.set("AudioAnalyzer", chimera.codename.CnMenuSupport.CnAudioAnalyzer);
        v.set("Leaderboards", chimera.codename.CnMenuSupport.CnLeaderboards);
        v.set("FlxTypedGroup", flixel.group.FlxGroup);
        if (imports != null)
            for (imp in imports)
            {
                var full = imp[0];
                if (full == null || StringTools.endsWith(full, "*")) continue;
                var name = (imp[1] != null && imp[1].length > 0) ? imp[1] : full.split(".").pop();
                var alias = CN_CLASS_ALIASES.get(full);
                if (alias != null)
                {
                    var c = Type.resolveClass(alias);
                    if (c != null) v.set(name, c);
                }
                else if (StringTools.startsWith(full, "funkin.backend.scripting.events.")) v.set(name, chimera.codename.CnEvent);
                else if (full == "funkin.backend.system.Controls.Control")
                {
                    var controlEnum = Type.resolveEnum("chimera.codename.CnMenuSupport.CnControl");
                    if (controlEnum != null) v.set(name, controlEnum);
                }
                else if (!v.exists(name) && StringTools.startsWith(full, "funkin."))
                    trace('[HScriptManager] $scriptId (Codename): import "$full" sin equivalente en Chimera');
            }
    }

    function _finishCodenameScript(scriptId:String, interp:Interp, info:chimera.codename.CodenameSyntax.CodenamePreprocessed):Void
    {
        var pack = _loadingPack != null ? _loadingPack : chimera.codename.CnScriptPack.current;
        if (pack == null || info == null) return;
        // funciones públicas -> compartidas (las variables públicas ya van ahí vía setVar)
        for (n in info.publics)
            if (interp.variables.exists(n)) pack.publicVariables.set(n, interp.variables.get(n));
        if (info.classes.length > 0)
            for (c in info.classes)
                trace('[HScriptManager] $scriptId (Codename): clase "${c.name}" extends ${c.extend} -> ScriptedClass');
        chimera.codename.ScriptedClass.registerAll(interp, info.classes, scriptId);
    }

    public function new() {}

    /**
     * Memo de sanitizeScriptId (se llama por nota). El id ignora mayúsculas y trata espacios, guiones y
     * guiones bajos como equivalentes: "Hurt Note", "hurt-note" y "hurt_note" dan el mismo id.
     */
    static var _sanitizeCache:Map<String, String> = new Map();

    public static function sanitizeScriptId(name:String):String
    {
        if (name == null) return "";
        var hit = _sanitizeCache.get(name);
        if (hit != null) return hit;
        var lower = name.toLowerCase();
        var cleaned = new EReg("[^a-z0-9_]", "g").replace(lower, "_");
        cleaned = new EReg("_+", "g").replace(cleaned, "_");
        cleaned = new EReg("^_+|_+$", "g").replace(cleaned, "");
        if (cleaned.length > 0 && cleaned.charAt(0) >= '0' && cleaned.charAt(0) <= '9')
            cleaned = "_" + cleaned;
        _sanitizeCache.set(name, cleaned);
        return cleaned;
    }

    // Gemelas x.lua / x.hx de la misma carpeta (Psych las carga como dos scripts): comparten id, al cargar una
    // se carga la otra y call() despacha a ambas. Las demás extensiones (.txt) no se ejecutan.
    static var _loadingCompanion:Bool = false;
    var companionPaths:Map<String, String> = new Map();

    function _loadCompanionScript(scriptId:String, path:String, callOnCreate:Bool):Void
    {
        if (_loadingCompanion || path == null || path.startsWith("inline:")) return;
        try
        {
            var p = path.replace("\\", "/");
            var slash = p.lastIndexOf("/");
            var dir = slash >= 0 ? p.substr(0, slash + 1) : "./";
            var file = p.substr(slash + 1);
            var lower = file.toLowerCase();
            var isLua = lower.endsWith(".lua");
            if (!isLua && !lower.endsWith(".hx")) return;
            if (isLua ? scripts.exists(scriptId) : luaRuntimes.exists(scriptId)) return;
            var baseId = sanitizeScriptId(file.substr(0, file.length - (isLua ? 4 : 3)));
            var wantExt = isLua ? ".hx" : ".lua";
            if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) return;
            for (f in FileSystem.readDirectory(dir))
            {
                var lf = f.toLowerCase();
                if (!lf.endsWith(wantExt)) continue;
                if (sanitizeScriptId(f.substr(0, f.length - wantExt.length)) != baseId) continue;
                _loadingCompanion = true;
                var cok = false;
                // Siempre sin onCreate: primero se decide si es un duplicado (ver _twinsAreDuplicates).
                try { cok = loadScript(scriptId, dir + f, false); }
                catch (e:Dynamic) { trace('[HScriptManager] Error cargando gemela ${dir}${f}: $e'); }
                _loadingCompanion = false;
                if (!cok) { trace('[HScriptManager] Gemela FALLÓ: $scriptId <- ${dir}${f} (queda solo $file)'); break; }
                if (_twinsAreDuplicates(scriptId))
                {
                    // Mismo conjunto de callbacks = el mismo script portado a dos formatos (mods multi-engine).
                    // Ejecutar ambos duplicaría cada efecto. Se conserva el .lua (Psych) salvo que el .hx ya
                    // haya corrido su onCreate (carga inmediata): ahí se descarta la gemela recién cargada.
                    var dropHx = !isLua && !callOnCreate ? true : isLua;
                    if (dropHx) { scripts.remove(scriptId); }
                    else { var rtd = luaRuntimes.get(scriptId); luaRuntimes.remove(scriptId); if (rtd != null) rtd.destroy(); }
                    _activeScriptsCache = null;
                    companionPaths.remove(scriptId);
                    if (dropHx && !isLua) scriptPaths.set(scriptId, dir + f);
                    trace('[HScriptManager] Gemelas duplicadas (mismos callbacks): $scriptId -> se usa ${dropHx ? ".lua" : ".hx"}, se ignora ${dropHx ? ".hx" : ".lua"} (${dir}${f} / $file)');
                    break;
                }
                trace('[HScriptManager] Gemela cargada: $scriptId <- ${dir}${f} (junto a $file; callbacks distintos, corren ambas como en Psych)');
                if (callOnCreate)
                {
                    if (isLua) callHx(scriptId, "onCreate", []);
                    else { var rtc = luaRuntimes.get(scriptId); if (rtc != null) { currentLuaScriptId = scriptId; syncLuaStateGlobals(rtc); } callLua(scriptId, "onCreate", []); }
                    var sid = scriptId; var twinIsHx = isLua;
                    new flixel.util.FlxTimer().start(0, function(_) {
                        if (twinIsHx) callHx(sid, "onCreatePost", []);
                        else callLua(sid, "onCreatePost", []);
                    });
                }
                break;
            }
        }
        catch (e:Dynamic) { _loadingCompanion = false; trace('[HScriptManager] _loadCompanionScript error: $e'); }
    }

    static final TWIN_CALLBACKS:Array<String> = ["onCreate", "onCreatePost", "onUpdate", "onUpdatePost", "onBeatHit",
        "onStepHit", "onSectionHit", "onEvent", "onEventPushed", "goodNoteHit", "opponentNoteHit", "noteMiss",
        "noteMissPress", "goodNoteHitPre", "opponentNoteHitPre", "onSongStart", "onEndSong", "onCountdownTick",
        "onCountdownStarted", "onStartCountdown", "onSpawnNote", "onDestroy", "onPause", "onResume", "onGameOver",
        "onMoveCamera", "onTimerCompleted", "onTweenCompleted", "onKeyPress", "onKeyRelease", "onRecalculateRating",
        "onUpdateScore", "onGhostTap"];

    function _twinsAreDuplicates(scriptId:String):Bool
    {
        var rt = luaRuntimes.get(scriptId);
        var interp = scripts.get(scriptId);
        if (rt == null || interp == null) return false;
        var count = 0;
        for (cb in TWIN_CALLBACKS)
        {
            var inLua = rt.hasFunction(cb);
            var inHx = interp.variables.exists(cb) && Reflect.isFunction(interp.variables.get(cb));
            if (inLua != inHx) return false;
            if (inLua) count++;
        }
        return count > 0;
    }

    public function loadScript(scriptId:String, path:String, callOnCreate:Bool = true):Bool
    {
        try
        {
            if (!FileSystem.exists(path))
            {
                trace('[HScriptManager] Archivo no encontrado: $path');
                return false;
            }
            var content = File.getContent(path);
            var ext = path.toLowerCase().split(".").pop();
            var ok:Bool;

            if (ext == "lua")
            {
                ok = loadLuaRuntime(scriptId, content, callOnCreate);
            }
            else
            {
                // hscript.Parser.parseString no reconoce "class" (solo parseModule): una clase inline con solo campos y
                // constructor se reescribe a una función factory, como primer paso de limpieza.
                if (codenameLoad)
                {
                    var cnInfo = chimera.codename.CodenameSyntax.preprocess(content);
                    content = cnInfo.code;
                    _nextCodename = cnInfo;
                }
                else _nextCodename = null;
                content = rewriteInlineDataClasses(content);
                // hscript solo acepta flechas con un identificador sin tipo; "(a:T) -> {...}" o varios parámetros rompen
                // el parseo, así que se reescriben a function(...) {...}.
                content = rewriteArrowFunctions(content);
                _nextScriptImports = _extractImports(content);
                content = stripModuleDeclarations(content);
                // hscript no soporta type annotations en var top-level (var x:Array<Float>)
                content = stripVarTypeAnnotations(content);
                // hscript no soporta for C-style (con ;) — convertir a while balanceado
                content = fixCStyleForLoopsBalanced(content);
                ok = loadScriptFromString(scriptId, content, callOnCreate);
            }

            if (ok)
            {
                _registerScriptOrder(scriptId);
                trace('[HScriptManager] Script cargado: $scriptId <- $path (callOnCreate=$callOnCreate, estado real actual: ${flixel.FlxG.state != null ? Type.getClassName(Type.getClass(flixel.FlxG.state)) : "null"})');
                if (_loadingCompanion) companionPaths.set(scriptId, path);
                else
                {
                    scriptPaths.set(scriptId, path);
                    try { scriptLoadTimestamps.set(scriptId, sys.FileSystem.stat(path).mtime.getTime()); }
                    catch (e:Dynamic) {}
                    _loadCompanionScript(scriptId, path, callOnCreate);
                }
            }
            else
            {
                trace('[HScriptManager] Fallo al cargar: $scriptId <- $path');
                // Fallback: note type con versión nativa (SwordEchoNoteType); cuenta como cargado para isActive().
                // Una gemela .lua/.hx que falla no lo registra: taparía la otra mitad.
                ok = !_loadingCompanion && tryFallbackNoteType(scriptId, path);
                if (ok)
                {
                    trace('[HScriptManager] Fallback nativo activado para: $scriptId');
                    if (callOnCreate)
                    {
                        try { call(scriptId, "onCreate", []); }
                        catch(e:Dynamic) { trace('[HScriptManager] Error en onCreate (fallback) de $scriptId: $e'); }

                        // Los fallbacks nativos también reciben onCreatePost (necesitan boyfriendGroup), diferido 1 frame como los .lua.
                        var scriptIdForPost = scriptId;
                        new flixel.util.FlxTimer().start(0, function(_) {
                            if (!isActive(scriptIdForPost)) return;
                            try { call(scriptIdForPost, "onCreatePost", []); }
                            catch(e:Dynamic) { trace('[HScriptManager] Error en onCreatePost (fallback) de $scriptIdForPost: $e'); }
                        });
                    }
                }
            }
            return ok;
        }
        catch(e:Dynamic)
        {
            trace('[HScriptManager] Error cargando $path: $e');
            return false;
        }
    }

    private static var fallbackNoteTypes:Map<String, Dynamic> = new Map();

    private function _registerScriptOrder(scriptId:String):Void
    {
        if (scriptId != null && !scriptLoadOrder.contains(scriptId)) scriptLoadOrder.push(scriptId);
        _activeScriptsCache = null;
    }

    private function _removeScriptOrder(scriptId:String):Void
    {
        scriptLoadOrder.remove(scriptId);
        _activeScriptsCache = null;
    }

    /**
     * Note types "con eco de sprite" conocidos, reconocidos por el nombre del noteType (el del archivo varía).
     * Si scriptId coincide, activa SwordEchoNoteType con la config de ese mod.
     */
    private function tryFallbackNoteType(scriptId:String, path:String):Bool
    {
        var fileName = path.split("/").pop().split("\\").pop();
        var dot = fileName.lastIndexOf(".");
        var rawName = (dot > 0) ? fileName.substr(0, dot) : fileName;

        // punchstufflol.hx (Wii-Funkim-bside) maneja dos note types con lógica y timing distintos:
        // no encaja en la config de SwordEchoNoteType y usa una clase dedicada.
        if (rawName == "punchstufflol")
        {
            fallbackNoteTypes.set(scriptId, new chimera.scripts.PunchEchoNoteType());
            _registerScriptOrder(scriptId);
            scriptPaths.set(scriptId, path);
            return true;
        }

        var config = switch (rawName)
        {
            case "R-VIP-SWORD4": {
                noteTypeName: "R-VIP-SWORD4", echoImage: "characters/VC-MATTATTACK4",
                echoAnimPrefix: "attack", textureName: "REJECTEDVIP/SpecialNotesSkins/RejVIPsword",
                offsetX: -1000.0, offsetY: -400.0, instaKillOnMiss: true, shakeOnHit: true
            };
            case "sr2": {
                noteTypeName: "sr2", echoImage: "characters/empty",
                echoAnimPrefix: "attack", textureName: "SwordRiv",
                offsetX: -1500.0, offsetY: -400.0, instaKillOnMiss: true, shakeOnHit: true
            };
            case "Sword_VC": {
                noteTypeName: "Sword_VC", echoImage: "characters/MattSlash",
                echoAnimPrefix: "mattslash", textureName: "swordvoiid",
                offsetX: -1000.0, offsetY: -400.0, instaKillOnMiss: true, shakeOnHit: true
            };
            case "SwordRiv": {
                noteTypeName: "SwordRiv", echoImage: "characters/MattStand_SlashRiv",
                echoAnimPrefix: "attack", textureName: "SwordRiv",
                offsetX: -1500.0, offsetY: -400.0, instaKillOnMiss: true, shakeOnHit: true
            };
            case "R-VIP-PUNCH3": {
                noteTypeName: "R-VIP-PUNCH3", echoImage: "characters/VC-MATTATTACK3",
                echoAnimPrefix: "attack", textureName: "REJECTEDVIP/SpecialNotesSkins/VIPPunch",
                offsetX: -700.0, offsetY: -100.0, instaKillOnMiss: true, shakeOnHit: true
            };
            default: null;
        };

        if (config == null) return false;

        fallbackNoteTypes.set(scriptId, new chimera.scripts.SwordEchoNoteType(config));
        _registerScriptOrder(scriptId);
        scriptPaths.set(scriptId, path);
        return true;
    }

    public function isFallbackNoteType(scriptId:String):Bool
    {
        return fallbackNoteTypes.exists(scriptId);
    }

    public function getFallbackNoteType(scriptId:String):Dynamic
    {
        return fallbackNoteTypes.get(scriptId);
    }

    static function stripModuleDeclarations(code:String):String
    {
        code = new EReg("^\\s*package\\s+[a-zA-Z0-9_.]*\\s*;", "gm").replace(code, "");
        code = new EReg("^\\s*import\\s+[a-zA-Z0-9_.*]+(\\s+(as|in)\\s+[A-Za-z_][A-Za-z0-9_]*)?\\s*;", "gm").replace(code, "");
        code = new EReg("^\\s*using\\s+[a-zA-Z0-9_.]+\\s*;", "gm").replace(code, "");
        return code;
    }

    /**
     * Recolecta "import x.y.Z;" e "import x.y.Z as W;" (que luego se borran) para registrarlos en el intérprete
     * con resolveClassSafe: paquetes de Psych -> chimera.*, respetando la allowlist.
     */
    static function _extractImports(code:String):Array<Array<String>>
    {
        var out:Array<Array<String>> = [];
        if (code == null || code.indexOf("import") == -1) return out;
        var re = new EReg("^\\s*import\\s+([a-zA-Z0-9_.*]+)(\\s+(as|in)\\s+([A-Za-z_][A-Za-z0-9_]*))?\\s*;", "gm");
        var pos = 0;
        while (pos < code.length && re.matchSub(code, pos))
        {
            var full = re.matched(1);
            var alias:String = null;
            try { alias = re.matched(4); } catch (e:Dynamic) {}
            out.push([full, alias]);
            var mp = re.matchedPos();
            pos = mp.pos + (mp.len > 0 ? mp.len : 1);
        }
        return out;
    }

    function _applyImports(interp:Interp, imports:Array<Array<String>>, scriptId:String):Void
    {
        if (interp == null || imports == null) return;
        for (imp in imports)
        {
            var full = imp[0];
            if (full == null || StringTools.endsWith(full, "*")) continue;
            var name = (imp[1] != null && imp[1].length > 0) ? imp[1] : full.split(".").pop();
            if (interp.variables.exists(name)) continue; // no pisar wrappers propios (FlxColor, etc.)
            var v:Dynamic = _psychShimFor(full);
            if (v == null) v = resolveClassSafe(full);
            if (v == null) { try { v = Type.resolveEnum(full); } catch (e:Dynamic) {} }
            if (v != null) interp.variables.set(name, v);
            else trace('[HScriptManager] $scriptId: import "$full" no resuelto (abstract/typedef o clase no compilada)');
        }
    }

    static function isPrimitiveSafe(v:Dynamic):Bool
    {
        if (v == null) return true;
        if (Std.isOfType(v, String) || Std.isOfType(v, Bool)) return true;
        if (Std.isOfType(v, Array)) return true;
        // TObject = anónimo ({a:1}), que Convert.toLua sí convierte; las instancias de clase dan TClass y se bloquean.
        // El contenido no se valida aquí: lo sanea sanitizeForLua.
        if (Type.typeof(v) == ValueType.TObject) return true;
        return isNumeric(v);
    }

    static function isNumeric(v:Dynamic):Bool
    {
        if (v == null) return false;
        // UInt es un abstract (Std.isOfType no lo acepta); en hxcpp es Int en runtime, así que Int ya lo cubre
        // (p. ej. FlxSprite.frameWidth/frameHeight).
        if (Std.isOfType(v, Int) || Std.isOfType(v, Float)) return true;
        // hxcpp: si no es función/objeto/string/bool y convierte a un Float válido, se trata como numérico.
        if (Std.isOfType(v, String) || Std.isOfType(v, Bool) || Reflect.isFunction(v) || Reflect.isObject(v)) return false;
        var f:Float = v;
        return !Math.isNaN(f);
    }

    /**
     * El puente Lua admite primitivos, arrays y anónimos; LuaRuntime valida sus elementos al serializarlos.
     */
    static function sanitizeForLua(v:Dynamic):Dynamic
    {
        // LuaRuntime valida recursivamente tablas y ciclos al empujar cada valor a Lua.
        return isPrimitiveSafe(v) ? v : null;
    }

    /**
     * Sanea el retorno que cruza a Lua. Llama con Reflect.callMethod directo, sin Reflect.makeVarArgs
     * (no verificado en hxcpp con funciones de retorno tipado :Float/:Bool).
     */
    static function wrapForLua(fn:Dynamic):Dynamic
    {
        return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
            var result:Dynamic = null;
            try { result = Reflect.callMethod(null, fn, args); }
            catch(e:Dynamic) { trace('[HScriptManager] Error en función Lua: $e'); }
            return sanitizeForLua(result);
        });
    }

    // Wrappers del catálogo creados una sola vez y re-registrados en cada LuaRuntime: resuelven
    // currentLuaScriptId al ejecutarse, por eso compartir la entrada de Lua_helper.callbacks es seguro.
    private var sharedLuaApi:Map<String, Dynamic> = null;
    // Alias de shader: nombre de variable Haxe usado por los scripts ("bloomEffect") -> id de ShaderManager.
    private var shaderAliases:Map<String, String> = new Map();

    private function buildSharedLuaApi():Map<String, Dynamic>
    {
        var api:Map<String, Dynamic> = new Map();
        registerAPI(function(name:String, value:Dynamic) {
            if (Reflect.isFunction(value)) api.set(name, value);
        }, "__lua_shared__", null);

        // Los retornos que son objetos Haxe (Character, FlxSprite, clases) se filtran a null:
        // convertir una instancia a Lua provoca un crash nativo.
        api.set("getProperty", function(variable:String):Dynamic {
            try { var v = getContextual(currentLuaScriptId, variable); return isPrimitiveSafe(v) ? v : null; }
            catch(e:Dynamic) { return null; }
        });
        api.set("runHaxeCode", function(code:String, ?varsToBring:Dynamic, ?funcToRun:String, ?funcArgs:Array<Dynamic>):Dynamic {
            var result = execHaxeCode(currentLuaScriptId, code);
            if (funcToRun != null && funcToRun.length > 0)
            {
                var interp = luaHaxeInterps.get(currentLuaScriptId);
                if (interp != null && interp.variables.exists(funcToRun))
                {
                    try { return Reflect.callMethod(null, interp.variables.get(funcToRun), funcArgs != null ? funcArgs : []); }
                    catch (e:Dynamic) { trace('[HScriptManager] Error real llamando función "$funcToRun" de runHaxeCode: $e'); }
                }
            }
            return isPrimitiveSafe(result) ? result : null;
        });
        api.set("runHaxeFunction", function(funcToRun:String, ?funcArgs:Array<Dynamic>):Dynamic {
            var interp = luaHaxeInterps.get(currentLuaScriptId);
            if (interp == null || !interp.variables.exists(funcToRun))
            {
                trace('[HScriptManager] runHaxeFunction: HScript real no inicializado todavía para "$currentLuaScriptId" — usar runHaxeCode primero.');
                return null;
            }
            try
            {
                var result = Reflect.callMethod(null, interp.variables.get(funcToRun), funcArgs != null ? funcArgs : []);
                return isPrimitiveSafe(result) ? result : null;
            }
            catch (e:Dynamic) { trace('[HScriptManager] Error real en runHaxeFunction "$funcToRun": $e'); return null; }
        });
        // Shaders (Psych, ShaderFunctions.hx): setSpriteShader asigna el shader a un objeto/cámara;
        // setShaderFloat/Bool/Int reciben el objeto, no el nombre del shader, y operan sobre target.shader.
        api.set("initLuaShader", function(name:String, ?glslVersion:Int) {
            try { return ShaderManager.instance.initLuaShader(name, glslVersion != null ? glslVersion : 120); }
            catch(e:Dynamic) { return false; }
        });
        // attachShaderScript (adaptación de ScriptableShader de Codename Engine): scripts/shaders/<nombre>.hx|.lua
        // recibe update(shaderId, elapsed) y draw(shaderId) cada frame.
        api.set("attachShaderScript", function(shaderId:String, scriptName:String) {
            try
            {
                if (PlayState.instance == null || PlayState.instance.scriptedShaderManager == null) return false;
                return PlayState.instance.scriptedShaderManager.attachScript(shaderId, scriptName, chimera.backend.ModContext.activeModDir);
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("detachShaderScript", function(shaderId:String) {
            try
            {
                if (PlayState.instance != null && PlayState.instance.scriptedShaderManager != null)
                    PlayState.instance.scriptedShaderManager.detachScript(shaderId);
                return true;
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("setSpriteShader", function(obj:String, shaderName:String):Bool {
            try {
                if (!ShaderManager.instance.isEnabled()) return false;
                if (!ShaderManager.instance.hasShader(shaderName) && !ShaderManager.instance.initLuaShader(shaderName))
                    return false;
                var target = _resolveShaderTarget(obj);
                if (target == null) return false;
                var shader = ShaderManager.instance.getShader(shaderName);
                if (shader == null) return false;
                if (Std.isOfType(target, FlxSprite))
                {
                    // Psych: instancia propia por sprite (los uniforms no se mezclan) y sin reescalar el sprite a la pantalla.
                    var own = ShaderManager.instance.createInstance(shaderName);
                    if (own != null) return ShaderManager.instance.applyShaderInstanceToSprite(shaderName, cast target, own);
                    return ShaderManager.instance.applyShaderToSprite(shaderName, cast target);
                }
                else if (Std.isOfType(target, FlxCamera))
                {
                    ShaderManager.instance.applyShaderInstanceToCamera(shaderName, shader, cast target, true, false);
                    return true;
                }
                return false;
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("removeSpriteShader", function(obj:String):Bool {
            try {
                var target = _resolveShaderTarget(obj);
                if (target == null) return false;
                if (Std.isOfType(target, FlxSprite)) ShaderManager.instance.removeShaderFromSprite(cast target);
                else if (Std.isOfType(target, FlxCamera)) ShaderManager.instance.clearShadersFromCamera(cast target);
                return true;
            }
            catch(e:Dynamic) { return false; }
        });
        // applyShaderToScene(tag): copia a todos los sprites de la escena en camGame (menos dad/gf y los que ya tienen shader)
        // el shader del sprite Lua <tag>; así comparten los uniforms de ese sprite. removeShaderFromScene(tag) lo revierte.
        api.set("applyShaderToScene", function(tag:String):Int {
            try {
                if (!ShaderManager.instance.isEnabled()) return 0;
                var ps = PlayState.instance;
                if (ps == null) return 0;
                var src = _resolveObjectRef(tag);
                if (src == null || src.shader == null) return 0;
                var prev = _sceneShaders.get(tag);
                if (prev != null) _restoreSceneShader(prev);
                var shader = src.shader;
                var list:Array<FlxSprite> = [];
                var visit:Dynamic = null;
                visit = function(o:Dynamic, depth:Int):Void {
                    if (o == null || depth > 8) return;
                    if (Std.isOfType(o, FlxSpriteGroup) || (Std.isOfType(o, FlxGroup) && !Std.isOfType(o, FlxSprite)))
                    {
                        var mem:Array<Dynamic> = Reflect.getProperty(o, "members");
                        if (mem != null) for (m in mem) visit(m, depth + 1);
                        return;
                    }
                    if (!Std.isOfType(o, FlxSprite)) return;
                    var spr:FlxSprite = cast o;
                    if (spr == src || spr == ps.dad || spr == ps.gf || spr == ps.boyfriend) return;
                    if (spr.shader != null) return;
                    var cams = spr.cameras;
                    if (cams != null && cams.indexOf(ps.camGame) == -1) return;
                    if (Std.isOfType(shader, FlxRuntimeShader))
                        ShaderManager.instance.applyShaderInstanceToSprite("__scene__" + tag, spr, cast shader);
                    else spr.shader = shader;
                    list.push(spr);
                };
                for (m in ps.members) visit(m, 0);
                for (k in ps.modchartSprites.keys()) visit(ps.modchartSprites.get(k), 0);
                _sceneShaders.set(tag, {shader: shader, sprites: list});
                return list.length;
            }
            catch(e:Dynamic) { trace('[HScriptManager] applyShaderToScene("$tag"): $e'); return 0; }
        });
        api.set("removeShaderFromScene", function(tag:String):Bool {
            try {
                var prev = _sceneShaders.get(tag);
                if (prev == null) return false;
                _restoreSceneShader(prev);
                _sceneShaders.remove(tag);
                return true;
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("setShaderFloat", function(obj:String, prop:String, value:Dynamic) {
            try {
                var v:Float = Std.isOfType(value, String) ? Std.parseFloat(cast value) : cast value;
                if (Math.isNaN(v) || !Math.isFinite(v)) return false;
                var shader = _getShaderFromTarget(obj);
                if (shader == null) return false;
                return ShaderManager.setShaderFloatOn(shader, prop, v);
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("setShaderInt", function(obj:String, prop:String, value:Dynamic) {
            try {
                var shader = _getShaderFromTarget(obj);
                if (shader == null) return false;
                return ShaderManager.setShaderIntValueOn(shader, prop, value);
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("setShaderBool", function(obj:String, prop:String, value:Dynamic) {
            try {
                var shader = _getShaderFromTarget(obj);
                if (shader == null) return false;
                return ShaderManager.setShaderBoolOn(shader, prop, value == true || value == "true");
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("setShaderFloatArray", function(obj:String, prop:String, values:Dynamic) {
            try {
                var shader = _getShaderFromTarget(obj);
                if (shader == null) return false;
                if (!Std.isOfType(values, Array)) return false;
                return ShaderManager.setShaderFloatArrayOn(shader, prop, cast values);
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("setShaderSampler2D", function(obj:String, prop:String, bitmapdataPath:String) {
            try {
                var shader = _getShaderFromTarget(obj);
                if (shader == null) return false;
                var g = Paths.image(bitmapdataPath);
                if (g == null || g.bitmap == null) return false;
                return ShaderManager.setShaderSampler2DOn(shader, prop, g.bitmap);
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("applyShaderToCamera", function(shaderId:String, ?cameraName:String) {
            try { ShaderManager.instance.applyShaderToCamera(shaderId, getCamera(cameraName), true); return true; }
            catch(e:Dynamic) { return false; }
        });
        api.set("removeShaderFromCamera", function(shaderId:String, ?cameraName:String) {
            try { ShaderManager.instance.removeShaderFromCamera(shaderId, getCamera(cameraName)); return true; }
            catch(e:Dynamic) { return false; }
        });
        api.set("clearShadersFromCamera", function(?cameraName:String) {
            try { ShaderManager.instance.clearShadersFromCamera(getCamera(cameraName)); return true; }
            catch(e:Dynamic) { return false; }
        });

        api.set("createParticleEmitter", function(id:String, x:Dynamic, y:Dynamic, ?width:Dynamic, ?height:Dynamic, ?poolSize:Dynamic, ?shape:String, ?size:Dynamic) {
            try {
                var fx:Float = Std.isOfType(x, String) ? Std.parseFloat(cast x) : cast x;
                var fy:Float = Std.isOfType(y, String) ? Std.parseFloat(cast y) : cast y;
                var fw:Float = (width != null) ? (Std.isOfType(width, String) ? Std.parseFloat(cast width) : cast width) : 0;
                var fh:Float = (height != null) ? (Std.isOfType(height, String) ? Std.parseFloat(cast height) : cast height) : 0;
                var pool:Int = (poolSize != null) ? (Std.isOfType(poolSize, String) ? Std.parseInt(cast poolSize) : cast poolSize) : 30;
                var siz:Int = (size != null) ? (Std.isOfType(size, String) ? Std.parseInt(cast size) : cast size) : 6;
                chimera.backend.ParticleManager.createEmitter(id, fx, fy, fw, fh, pool, shape != null ? shape : "square", siz);
                return true;
            } catch(e:Dynamic) { return false; }
        });
        api.set("configureParticleEmitter", function(id:String, colorStart:String, colorEnd:String,
            velXMin:Dynamic, velYMin:Dynamic, velXMax:Dynamic, velYMax:Dynamic,
            lifespanMin:Dynamic, lifespanMax:Dynamic, ?alphaStart:Dynamic, ?alphaEnd:Dynamic,
            ?scaleStart:Dynamic, ?scaleEnd:Dynamic) {
            try {
                function toF(v:Dynamic, def:Float):Float {
                    if (v == null) return def;
                    return Std.isOfType(v, String) ? Std.parseFloat(cast v) : cast v;
                }
                chimera.backend.ParticleManager.configureEmitter(id, colorStart, colorEnd,
                    toF(velXMin, -20), toF(velYMin, -40), toF(velXMax, 20), toF(velYMax, -10),
                    toF(lifespanMin, 1), toF(lifespanMax, 2),
                    toF(alphaStart, 1), toF(alphaEnd, 0), toF(scaleStart, 1), toF(scaleEnd, 1));
                return true;
            } catch(e:Dynamic) { return false; }
        });
        api.set("startParticleEmitter", function(id:String, ?frequency:Dynamic) {
            try {
                var f:Float = (frequency != null) ? (Std.isOfType(frequency, String) ? Std.parseFloat(cast frequency) : cast frequency) : 0.1;
                chimera.backend.ParticleManager.startEmitter(id, f);
                return true;
            } catch(e:Dynamic) { return false; }
        });
        api.set("burstParticleEmitter", function(id:String, ?quantity:Dynamic) {
            try {
                var q:Int = (quantity != null) ? (Std.isOfType(quantity, String) ? Std.parseInt(cast quantity) : cast quantity) : 10;
                chimera.backend.ParticleManager.burstEmitter(id, q);
                return true;
            } catch(e:Dynamic) { return false; }
        });
        api.set("stopParticleEmitter", function(id:String) {
            try { chimera.backend.ParticleManager.stopEmitter(id); return true; } catch(e:Dynamic) { return false; }
        });
        api.set("moveParticleEmitter", function(id:String, x:Dynamic, y:Dynamic) {
            try {
                var fx:Float = Std.isOfType(x, String) ? Std.parseFloat(cast x) : cast x;
                var fy:Float = Std.isOfType(y, String) ? Std.parseFloat(cast y) : cast y;
                chimera.backend.ParticleManager.moveEmitter(id, fx, fy);
                return true;
            } catch(e:Dynamic) { return false; }
        });

        api.set("setParticleEmitterCamera", function(id:String, cameraName:String) {
            try {
                chimera.backend.ParticleManager.setEmitterCamera(id, cameraName);
                return true;
            } catch(e:Dynamic) { return false; }
        });

        api.set("destroyParticleEmitter", function(id:String) {
            try { chimera.backend.ParticleManager.destroyEmitter(id); return true; } catch(e:Dynamic) { return false; }
        });

        var pmF = function(v:Dynamic, def:Float):Float {
            if (v == null) return def;
            var f:Float = Std.isOfType(v, String) ? Std.parseFloat(cast v) : cast v;
            return Math.isNaN(f) ? def : f;
        };
        api.set("burstParticleEmitterAt", function(id:String, x:Dynamic, y:Dynamic, ?quantity:Dynamic) {
            try { chimera.backend.ParticleManager.burstAt(id, pmF(x, 0), pmF(y, 0), Std.int(pmF(quantity, 10))); return true; }
            catch(e:Dynamic) { return false; }
        });
        api.set("setParticleEmitterGravity", function(id:String, accelX:Dynamic, accelY:Dynamic) {
            try { chimera.backend.ParticleManager.setEmitterGravity(id, pmF(accelX, 0), pmF(accelY, 0)); return true; }
            catch(e:Dynamic) { return false; }
        });
        api.set("setParticleEmitterDrag", function(id:String, dragX:Dynamic, dragY:Dynamic) {
            try { chimera.backend.ParticleManager.setEmitterDrag(id, pmF(dragX, 0), pmF(dragY, 0)); return true; }
            catch(e:Dynamic) { return false; }
        });
        api.set("setParticleEmitterRotation", function(id:String, spinMin:Dynamic, spinMax:Dynamic, ?angleMin:Dynamic, ?angleMax:Dynamic) {
            try {
                var s0 = pmF(spinMin, 0);
                var a0 = pmF(angleMin, 0);
                chimera.backend.ParticleManager.setEmitterRotation(id, s0, pmF(spinMax, s0), a0, pmF(angleMax, a0));
                return true;
            } catch(e:Dynamic) { return false; }
        });
        api.set("setParticleEmitterRadial", function(id:String, speedMin:Dynamic, speedMax:Dynamic, ?angleMin:Dynamic, ?angleMax:Dynamic) {
            try {
                var s0 = pmF(speedMin, 0);
                chimera.backend.ParticleManager.setEmitterRadial(id, s0, pmF(speedMax, s0), pmF(angleMin, -180), pmF(angleMax, 180));
                return true;
            } catch(e:Dynamic) { return false; }
        });
        api.set("setParticleEmitterBlend", function(id:String, blend:String) {
            try { chimera.backend.ParticleManager.setEmitterBlend(id, _blendFromString(blend)); return true; }
            catch(e:Dynamic) { return false; }
        });
        api.set("setParticleEmitterSize", function(id:String, width:Dynamic, height:Dynamic) {
            try { chimera.backend.ParticleManager.setEmitterSize(id, pmF(width, 0), pmF(height, 0)); return true; }
            catch(e:Dynamic) { return false; }
        });
        api.set("setParticleEmitterVisible", function(id:String, visible:Dynamic) {
            try { chimera.backend.ParticleManager.setEmitterVisible(id, !(visible == false || visible == "false")); return true; }
            catch(e:Dynamic) { return false; }
        });
        api.set("setParticleEmitterScrollFactor", function(id:String, sx:Dynamic, sy:Dynamic) {
            try { chimera.backend.ParticleManager.setEmitterScrollFactor(id, pmF(sx, 1), pmF(sy, 1)); return true; }
            catch(e:Dynamic) { return false; }
        });
        api.set("setParticleEmitterImage", function(id:String, image:String):Bool {
            try {
                if (image == null || image.length == 0) return false;
                var g = Paths.image(image);
                if (g == null || g == Paths.getDefaultGraphic()) return false;
                return chimera.backend.ParticleManager.setEmitterGraphic(id, g);
            } catch(e:Dynamic) { return false; }
        });
        api.set("particleEmitterExists", function(id:String):Bool {
            try { return chimera.backend.ParticleManager.hasEmitter(id); } catch(e:Dynamic) { return false; }
        });
        api.set("getParticleEmitterAlive", function(id:String):Int {
            try { return chimera.backend.ParticleManager.countAlive(id); } catch(e:Dynamic) { return -1; }
        });
        api.set("clearParticleEmitter", function(id:String) {
            try { chimera.backend.ParticleManager.clearEmitter(id); return true; } catch(e:Dynamic) { return false; }
        });
        // setParticleBudget(n): tope de partículas nuevas por frame entre todos los emisores (20..2000, default 400).
        api.set("setParticleBudget", function(n:Dynamic) {
            try {
                var v = Std.int(pmF(n, 400));
                if (v < 20) v = 20;
                if (v > 2000) v = 2000;
                chimera.backend.ParticleManager.maxEmitPerFrame = v;
                return true;
            } catch(e:Dynamic) { return false; }
        });

        api.set("registerShaderAlias", function(alias:String, shaderName:String) {
            shaderAliases.set(alias, shaderName);
            return true;
        });
        api.set("registerShaderAliasFromSprite", function(alias:String, spriteTag:String) {
            // El shader vive en sprite.shader (setSpriteShader) y no tiene id propio: el alias apunta a "__sprite__<tag>".
            shaderAliases.set(alias, "__sprite__" + spriteTag);
            return true;
        });
        api.set("resolveShaderAlias", function(alias:String):String {
            return shaderAliases.exists(alias) ? shaderAliases.get(alias) : alias;
        });
        // Variantes *ByAlias para el traductor de runHaxeCode: operan por ID de shader en ShaderManager;
        // setShaderFloat/etc. siguen la API de Psych y esperan un sprite.
        api.set("setShaderFloatByAlias", function(alias:String, prop:String, value:Dynamic) {
            try {
                var resolved = shaderAliases.exists(alias) ? shaderAliases.get(alias) : alias;
                var v:Float = Std.isOfType(value, String) ? Std.parseFloat(cast value) : cast value;
                if (Math.isNaN(v) || !Math.isFinite(v)) return false;
                if (StringTools.startsWith(resolved, "__sprite__"))
                {
                    var spr = _getSpr(resolved.substr("__sprite__".length));
                    if (spr != null && Std.isOfType(spr.shader, FlxRuntimeShader)) return ShaderManager.setShaderFloatOn(cast spr.shader, prop, v);
                    return false;
                }
                return ShaderManager.instance.setShaderFloat(resolved, prop, v);
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("setShaderBoolByAlias", function(alias:String, prop:String, value:Dynamic) {
            try {
                var resolved = shaderAliases.exists(alias) ? shaderAliases.get(alias) : alias;
                var b = value == true || value == "true";
                if (StringTools.startsWith(resolved, "__sprite__"))
                {
                    var spr = _getSpr(resolved.substr("__sprite__".length));
                    if (spr != null && Std.isOfType(spr.shader, FlxRuntimeShader)) return ShaderManager.setShaderBoolOn(cast spr.shader, prop, b);
                    return false;
                }
                return ShaderManager.instance.setShaderBool(resolved, prop, b);
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("setShaderIntByAlias", function(alias:String, prop:String, value:Dynamic) {
            try {
                var resolved = shaderAliases.exists(alias) ? shaderAliases.get(alias) : alias;
                if (StringTools.startsWith(resolved, "__sprite__"))
                {
                    var spr = _getSpr(resolved.substr("__sprite__".length));
                    if (spr != null && Std.isOfType(spr.shader, FlxRuntimeShader)) return ShaderManager.setShaderIntValueOn(cast spr.shader, prop, value);
                    return false;
                }
                var shader = ShaderManager.instance.getShader(resolved);
                return ShaderManager.setShaderIntValueOn(shader, prop, value);
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("applyShaderToCameraByAlias", function(alias:String, cameraName:String, clearOthers:Dynamic) {
            try {
                var resolved = shaderAliases.exists(alias) ? shaderAliases.get(alias) : alias;
                var clear = clearOthers == true || clearOthers == "true";
                if (StringTools.startsWith(resolved, "__sprite__"))
                {
                    var spriteTag = resolved.substr("__sprite__".length);
                    var spr = _getSpr(spriteTag);
                    if (spr != null && Std.isOfType(spr.shader, FlxRuntimeShader))
                    {
                        var cam = getCamera(cameraName);
                        ShaderManager.instance.applyShaderInstanceToCamera(resolved, cast spr.shader, cam, clear, true);
                    }
                }
                else
                {
                    ShaderManager.instance.applyShaderToCamera(resolved, getCamera(cameraName), clear);
                }
                return true;
            }
            catch(e:Dynamic) { return false; }
        });

        api.set("setNoteSkin", function(skinName:String) {
            try {
                Note.noteSkin = (skinName != null && skinName.length > 0) ? skinName : "NOTE_assets";
                if (PlayState.instance == null) return true;
                for (n in PlayState.instance.unspawnNotes)
                    if (n.noteType == null || n.noteType.length == 0 || n.noteType == "Normal")
                        n.reloadNoteSkin();
                if (PlayState.instance.notes != null)
                    for (n in PlayState.instance.notes.members)
                        if (n != null && n.exists && (n.noteType == null || n.noteType.length == 0 || n.noteType == "Normal"))
                            n.reloadNoteSkin();
                return true;
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("getNoteSkin", function():String {
            return Note.noteSkin;
        });

        api.set("instanceArg", function(instanceName:String, ?classVar:String):String {
            return "___INSTANCE_ARG___" + instanceName + (classVar != null ? "|" + classVar : "");
        });
        api.set("setProperty", function(variable:String, value:Dynamic, ?allowMaps:Bool = false, ?allowInstances:Bool = false) {
            try {
                var resolvedValue = value;
                if (allowInstances && Std.isOfType(value, String))
                {
                    var raw:String = cast value;
                    if (raw.startsWith("___INSTANCE_ARG___"))
                    {
                        var rest = raw.substr("___INSTANCE_ARG___".length);
                        var instanceName = rest.indexOf("|") != -1 ? rest.split("|")[0] : rest;
                        resolvedValue = resolveInstanceArg(instanceName);
                    }
                }
                setContextual(currentLuaScriptId, variable, resolvedValue);
            } catch(e:Dynamic) {}
        });
        api.set("getPropertyFromClass", function(className:String, variable:String, ?allowMaps:Dynamic):Dynamic {
            try {
                var v = _getFromClass(className, variable);
                return isPrimitiveSafe(v) ? v : null;
            } catch(e:Dynamic) { return null; }
        });
        api.set("getPropertyFromGroup", function(groupName:String, index:Int, variable:String):Dynamic {
            try {
                var group = Reflect.getProperty(PlayState.instance, groupName);
                if (group == null) return null;
                var members:Dynamic = Std.isOfType(group, Array) ? group : Reflect.getProperty(group, "members");
                if (members == null || index < 0 || index >= members.length) return null;
                var v = getNestedProperty(variable, members[index]);
                return isPrimitiveSafe(v) ? v : null;
            } catch(e:Dynamic) { return null; }
        });
        // Se filtra a primitivos: la ruta puede resolver a un objeto Haxe, que no cruza a Lua
        // (Convert.hx: "return value not supported").
        api.set("getPropertyFromGroupEx", function(groupName:String, index:Int, variable:String):Dynamic {
            try {
                var group = Reflect.getProperty(PlayState.instance, groupName);
                if (group == null) return null;
                var members:Dynamic = Std.isOfType(group, Array) ? group : Reflect.getProperty(group, "members");
                if (members == null || index < 0 || index >= members.length) return null;
                var obj = members[index];
                if (obj == null) return null;
                var v = getNestedProperty(variable, obj);
                return isPrimitiveSafe(v) ? v : null;
            } catch(e:Dynamic) { return null; }
        });

        // Para Lua devuelve null: un FlxSprite no cruza la conversión nativa (Convert.hx: "return value not supported").
        // getGlobal/getVar se filtran a primitivos por el mismo motivo.
        api.set("getLuaSprite", function(tag:String):Dynamic {
            return null;
        });
        api.set("getGlobal", function(key:String):Dynamic {
            var v = scriptGlobals.exists(currentLuaScriptId) ? scriptGlobals.get(currentLuaScriptId).get(key) : null;
            return isPrimitiveSafe(v) ? v : null;
        });
        api.set("getVar", function(key:String):Dynamic {
            var v = scriptGlobals.exists(currentLuaScriptId) ? scriptGlobals.get(currentLuaScriptId).get(key) : null;
            return isPrimitiveSafe(v) ? v : null;
        });

        api.set("getInstance", function(variableName:String):Dynamic {
            var v = _lookupInstance(variableName);
            return isPrimitiveSafe(v) ? v : null;
        });
        api.set("callMethod", function(funcToRun:String, ?args:Array<Dynamic>):Dynamic {
            try {
                var split = funcToRun.split(".");
                var parent:Dynamic = PlayState.instance;
                var root = (split.length > 0) ? _lookupInstance(split[0]) : null;
                if (root != null) {
                    parent = root;
                    split.shift();
                }
                var v = _callMethodFromObject(parent, split.join("."), _parseInstanceArgs(args));
                return isPrimitiveSafe(v) ? v : null;
            } catch(e:Dynamic) { return null; }
        });
        api.set("callMethodFromClass", function(className:String, funcToRun:String, ?args:Array<Dynamic>):Dynamic {
            try {
                var cls = resolveClassSafe(className);
                if (cls == null) return null;
                var v = _callMethodFromObject(cls, funcToRun, _parseInstanceArgs(args));
                return isPrimitiveSafe(v) ? v : null;
            } catch(e:Dynamic) { return null; }
        });
        // Psych: setVar/getVar usan un mapa global compartido por todos los scripts Lua y HScript.
        // Se escribe en el global y en el mapa del script; getVar lee primero el global.
        api.set("setVar", function(key:String, value:Dynamic) {
            try {
                if (PlayState.instance != null) PlayState.instance.variables.set(key, value);
                if (currentLuaScriptId != null && scriptGlobals.exists(currentLuaScriptId))
                    scriptGlobals.get(currentLuaScriptId).set(key, value);
            } catch(e:Dynamic) {}
            return value;
        });
        api.set("getVar", function(key:String):Dynamic {
            try {
                var v:Dynamic = null;
                if (PlayState.instance != null && PlayState.instance.variables.exists(key)) v = PlayState.instance.variables.get(key);
                else if (currentLuaScriptId != null && scriptGlobals.exists(currentLuaScriptId)) v = scriptGlobals.get(currentLuaScriptId).get(key);
                return isPrimitiveSafe(v) ? v : null;
            } catch(e:Dynamic) { return null; }
        });
        api.set("removeVar", function(key:String):Bool {
            try {
                var had = PlayState.instance != null && PlayState.instance.variables.remove(key);
                if (currentLuaScriptId != null && scriptGlobals.exists(currentLuaScriptId) && scriptGlobals.get(currentLuaScriptId).remove(key)) had = true;
                return had;
            } catch(e:Dynamic) { return false; }
        });
        api.set("setGlobal", function(key:String, value:Dynamic) {
            if (currentLuaScriptId != null && scriptGlobals.exists(currentLuaScriptId))
                scriptGlobals.get(currentLuaScriptId).set(key, value);
        });
        api.set("getGlobal", function(key:String):Dynamic {
            if (currentLuaScriptId != null && scriptGlobals.exists(currentLuaScriptId))
                return scriptGlobals.get(currentLuaScriptId).get(key);
            return null;
        });
        api.set("closeScript", function() {
            if (currentLuaScriptId != null) unloadScript(currentLuaScriptId);
        });
        return api;
    }

    /**
     * Refresca en el intérprete .hx los valores que cambian cada frame (score, health, curBeat...) antes de cada callback;
     * registerAPI los fija una sola vez al cargar.
     */
    private function syncHScriptVars(interp:Interp):Void
    {
        var ps = PlayState.instance;
        if (ps == null || interp == null) return;
        var v = interp.variables;
        // Los scripts cargados en LoadingState guardan game/boyfriend/dad/gf de la PlayState anterior (ya destruida):
        // se refrescan cuando cambia la instancia.
        if (v.get("game") != ps)
        {
            v.set("game", ps);
            v.set("boyfriend", ps.boyfriend);
            v.set("dad", ps.dad);
            v.set("gf", ps.gf);
        }
        v.set("curBeat", ps.curBeat);
        v.set("curStep", ps.curStep);
        v.set("curSection", ps.curSection);
        v.set("score", ps.songScore);
        v.set("misses", ps.songMisses);
        v.set("hits", ps.songHits);
        v.set("combo", ps.combo);
        v.set("isStoryMode", PlayState.isStoryMode);
        v.set("shadersEnabled", ClientPrefs.shadersEnabled);
        v.set("playbackRate", ps.playbackRate);
        v.set("botPlay", ps.cpuControlled);
        v.set("seenCutscene", ps.seenCutsceneAtLoad);
        v.set("health", ps.targetHealth);
        v.set("rating", ps.ratingPercent);
        v.set("ratingName", ps.ratingName);
        v.set("ratingFC", ps.ratingFC);
    }

    private function syncLuaStateGlobals(rt:chimera.scripts.LuaRuntime):Void
    {
        var ps = PlayState.instance;
        var cond = chimera.backend.Conductor;
        rt.setGlobalCached("bpm", cond.bpm);
        rt.setGlobalCached("curBpm", cond.bpm);
        if (PlayState.SONG != null && PlayState.SONG.speed != null) rt.setGlobalCached("scrollSpeed", PlayState.SONG.speed);
        rt.setGlobalCached("crochet", cond.crochet);
        rt.setGlobalCached("stepCrochet", cond.stepCrochet);
        rt.setGlobalCached("songPosition", cond.songPosition);
        rt.setGlobalCached("songPos", cond.songPosition);
        // Los valores planos van acá y no en registerAPI: sharedLuaApi solo acepta funciones y descarta el resto antes de llegar a Lua.
        rt.setGlobalCached("screenWidth", FlxG.width);
        rt.setGlobalCached("screenHeight", FlxG.height);
        rt.setGlobalCached("lowQuality", ClientPrefs.lowQuality);
        rt.setGlobalCached("middlescroll", ClientPrefs.middlescroll);
        rt.setGlobalCached("framerate", ClientPrefs.framerate);
        rt.setGlobalCached("ghostTapping", ClientPrefs.ghostTapping);
        rt.setGlobalCached("hideHud", ClientPrefs.hideHud);
        rt.setGlobalCached("timeBarType", "Time Left");
        rt.setGlobalCached("scoreZoom", ClientPrefs.scoreZoom);
        rt.setGlobalCached("cameraZoomOnBeat", ClientPrefs.cameraZoomOnBeat);
        rt.setGlobalCached("noteOffset", ClientPrefs.noteOffset);
        rt.setGlobalCached("healthBarAlpha", ClientPrefs.healthBarAlpha);
        rt.setGlobalCached("noResetButton", ClientPrefs.noReset);
        rt.setGlobalCached("noteSkin", "Default");
        rt.setGlobalCached("noteSkinPostfix", "");
        rt.setGlobalCached("splashSkin", "Psych");
        rt.setGlobalCached("splashSkinPostfix", "");
        rt.setGlobalCached("splashAlpha", 0.6);
        rt.setGlobalCached("flashingLights", ClientPrefs.gameplaySettings.get("flashingLights") != false);
        if (ps != null)
        {
            rt.setGlobalCached("songLength", ps.songLength);
            rt.setGlobalCached("playbackRate", ps.playbackRate);
        }
        // Los globals predefinidos (version, scriptName, variables de canción) se re-sincronizan en cada llamada:
        // el runtime puede perderlos entre la carga en LoadingState y el primer callback en PlayState.
        registerPredefinedGlobals(rt.setGlobalCached, rt.scriptId);
        if (ps != null)
        {
            rt.setGlobalCached("curBeat", ps.curBeat);
            rt.setGlobalCached("curStep", ps.curStep);
            rt.setGlobalCached("curSection", ps.curSection);
            rt.setGlobalCached("score", ps.songScore);
            rt.setGlobalCached("misses", ps.songMisses);
            rt.setGlobalCached("hits", ps.songHits);
            rt.setGlobalCached("rating", ps.ratingPercent);
            rt.setGlobalCached("ratingName", ps.ratingName);
            rt.setGlobalCached("ratingFC", ps.ratingFC);
            // targetHealth es la vida efectiva; ps.health es el valor suavizado por lerp. Igual que getProperty('health') y checkDeath().
            rt.setGlobalCached("health", ps.targetHealth);
            rt.setGlobalCached("combo", ps.combo);
            rt.setGlobalCached("mania", false);
            rt.setGlobalCached("downscroll", ClientPrefs.downScroll);
            rt.setGlobalCached("isStoryMode", PlayState.isStoryMode);
            rt.setGlobalCached("shadersEnabled", ClientPrefs.shadersEnabled);
            rt.setGlobalCached("playbackRate", ps.playbackRate);
            rt.setGlobalCached("botPlay", ps.cpuControlled);
            rt.setGlobalCached("seenCutscene", ps.seenCutsceneAtLoad);
            var curSec = (PlayState.SONG != null && PlayState.SONG.notes != null && ps.curSection >= 0 && ps.curSection < PlayState.SONG.notes.length)
                ? PlayState.SONG.notes[ps.curSection] : null;
            rt.setGlobalCached("mustHitSection", curSec != null ? (curSec.mustHitSection == true) : true);
            rt.setGlobalCached("songName", (PlayState.SONG != null && PlayState.SONG.song != null) ? PlayState.SONG.song : "");
            rt.setGlobalCached("difficulty", chimera.backend.CoolUtil.psychDifficultyIndex(PlayState.storyDifficulty));
            rt.setGlobalCached("difficultyName", chimera.backend.CoolUtil.difficultyDisplayName(PlayState.storyDifficulty));
        }
        else
        {
            rt.setGlobalCached("curBeat", 0);
            rt.setGlobalCached("curStep", 0);
            rt.setGlobalCached("curSection", 0);
            rt.setGlobalCached("score", 0);
            rt.setGlobalCached("misses", 0);
            rt.setGlobalCached("hits", 0);
            rt.setGlobalCached("rating", 0);
            rt.setGlobalCached("ratingName", "");
            rt.setGlobalCached("ratingFC", "");
            rt.setGlobalCached("health", 1.0);
            rt.setGlobalCached("combo", 0);
            rt.setGlobalCached("downscroll", ClientPrefs.downScroll);
            rt.setGlobalCached("isStoryMode", PlayState.isStoryMode);
            rt.setGlobalCached("shadersEnabled", ClientPrefs.shadersEnabled);
            rt.setGlobalCached("playbackRate", 1.0);
            rt.setGlobalCached("mustHitSection", true);
            rt.setGlobalCached("songName", (PlayState.SONG != null && PlayState.SONG.song != null) ? PlayState.SONG.song : "");
        }
    }

    // Callbacks que Psych dispara después de setOnScripts('score'/'misses'/'hits'/'rating') en RecalculateRating:
    // esos globals se sincronizan antes de invocarlos, no solo en onUpdate.
    static final SCORE_SYNC_CALLBACKS:Array<String> = ["onRecalculateRating", "onUpdateScore", "goodNoteHit", "opponentNoteHit", "noteMiss", "noteMissPress"];

    private function syncLuaScoreGlobals(rt:chimera.scripts.LuaRuntime):Void
    {
        var ps = PlayState.instance;
        if (ps == null) return;
        rt.setGlobalCached("score", ps.songScore);
        rt.setGlobalCached("misses", ps.songMisses);
        rt.setGlobalCached("hits", ps.songHits);
        rt.setGlobalCached("rating", ps.ratingPercent);
        rt.setGlobalCached("ratingName", ps.ratingName);
        rt.setGlobalCached("ratingFC", ps.ratingFC);
        rt.setGlobalCached("health", ps.targetHealth);
        rt.setGlobalCached("combo", ps.combo);
    }

    /**
     * Array vacío reutilizable para llamadas sin argumentos (evita un [] nuevo por llamada).
     * Optimización tomada de Codename Engine, PR #1044.
     */
    public static var EMPTY_ARGS:Array<Dynamic> = [];

    private static var __execHaxeCodeParser:Parser = null;

    var _sceneShaders:Map<String, {shader:Dynamic, sprites:Array<FlxSprite>}> = new Map();

    function _restoreSceneShader(e:{shader:Dynamic, sprites:Array<FlxSprite>}):Void
    {
        for (spr in e.sprites)
            if (spr != null && spr.shader == e.shader) ShaderManager.instance.removeShaderFromSprite(spr);
    }

    static var _castCallRe:EReg = new EReg("\\bcast\\s*\\(\\s*([^,()]+?)\\s*,\\s*[A-Za-z_][A-Za-z0-9_.]*\\s*\\)", "g");

    /** Haxe `cast(expr, Tipo)` no existe en hscript: se reduce a `(expr)` (hscript es dinámico, no hace falta el tipo). */
    static function _shimCastCall(code:String):String
    {
        if (code.indexOf("cast") == -1) return code;
        return _castCallRe.replace(code, "($1)");
    }

    private function execHaxeCode(scriptId:String, code:String):Dynamic
    {
        try
        {
            var interp = luaHaxeInterps.get(scriptId);
            if (interp == null)
            {
                var customInterp = new CustomInterp();
                customInterp.setParentInstance(PlayState.instance); customInterp.classResolver = function(c:String):Dynamic return resolveClassSafe(c);
                interp = customInterp;
                setupInterp(interp, scriptId);
                luaHaxeInterps.set(scriptId, interp);
                var pend = luaPendingHaxeLibs.get(scriptId);
                if (pend != null) { for (k in pend.keys()) interp.variables.set(k, pend.get(k)); luaPendingHaxeLibs.remove(scriptId); }
            }
            code = _shimCastCall(code);
            // runHaxeCode con "import ...;": Psych/SScript lo acepta, hscript no lo parsea.
            var codeImports = _extractImports(code);
            if (codeImports.length > 0) { code = stripModuleDeclarations(code); _applyImports(interp, codeImports, scriptId); }
            if (__execHaxeCodeParser == null)
            {
                __execHaxeCodeParser = new Parser();
                __execHaxeCodeParser.allowJSON = true;
                __execHaxeCodeParser.allowMetadata = true;
                __execHaxeCodeParser.allowTypes = true;
            }
            if (codeImports.length > 0) return interp.execute(__execHaxeCodeParser.parseString(code));
            return _rhcExecuteCached(interp, code);
        }
        catch (e:Dynamic)
        {
            // Coma faltante en un literal de array ("new A(...)\n new B(...)"): se reintenta solo si el parseo falló justo ahí.
            var es = Std.string(e);
            if (es.indexOf("EUnexpected(new)") != -1 || es.indexOf("Unexpected new") != -1 || es.indexOf("Unexpected token: \"new\"") != -1)
            {
                var fixed = new EReg("\\)(\\s*\\n\\s*)new\\b", "g").replace(code, "),$1new");
                if (fixed != code)
                {
                    try
                    {
                        var interp = luaHaxeInterps.get(scriptId);
                        if (interp != null)
                        {
                            var expr = __execHaxeCodeParser.parseString(fixed);
                            if (_rhcExactCount < RHC_MAX) { _rhcExact.set(code, expr); _rhcExactCount++; }
                            _warnOnce('$scriptId|rhcComma', '[HScriptManager] runHaxeCode en "$scriptId": coma faltante antes de "new" corregida');
                            return interp.execute(expr);
                        }
                    }
                    catch (e2:Dynamic)
                    {
                        trace('[HScriptManager] Error real ejecutando runHaxeCode en "$scriptId": $e2');
                        return null;
                    }
                }
            }
            trace('[HScriptManager] Error real ejecutando runHaxeCode en "$scriptId": $e');
            return null;
        }
    }

    // Caché de parseo de runHaxeCode (hscript no modifica el Expr al ejecutar): por código idéntico y por plantilla
    // (literales numéricos como variables __rhc<id>_<i>). La plantilla no se usa si el código define funciones/lambdas.
    static var _rhcExact:Map<String, hscript.Expr> = new Map();
    static var _rhcExactCount:Int = 0;
    static var _rhcTpl:Map<String, {expr:hscript.Expr, id:Int}> = new Map();
    static var _rhcTplSeen:Map<String, Bool> = new Map();
    static var _rhcTplBad:Map<String, Bool> = new Map();
    static var _rhcTplCount:Int = 0;
    static inline var RHC_MAX:Int = 512;

    function _rhcExecuteCached(interp:Interp, code:String):Dynamic
    {
        var cached = _rhcExact.get(code);
        if (cached != null) return interp.execute(cached);

        var tpl = (code.indexOf("function") == -1 && code.indexOf("->") == -1) ? _rhcTemplate(code) : null;
        if (tpl != null && tpl.nums.length > 0 && !_rhcTplBad.exists(tpl.key))
        {
            var t = _rhcTpl.get(tpl.key);
            if (t == null && _rhcTplSeen.exists(tpl.key) && _rhcTplCount < RHC_MAX)
            {
                var id = _rhcTplCount++;
                var src = tpl.key;
                for (i in 0...tpl.nums.length) src = src.replace('\u0001$i\u0001', '__rhc${id}_$i');
                try { t = {expr: __execHaxeCodeParser.parseString(src), id: id}; _rhcTpl.set(tpl.key, t); }
                catch (e:Dynamic) { _rhcTplBad.set(tpl.key, true); t = null; }
            }
            if (t != null)
            {
                for (i in 0...tpl.nums.length) interp.variables.set('__rhc${t.id}_$i', tpl.nums[i]);
                return interp.execute(t.expr);
            }
            if (!_rhcTplSeen.exists(tpl.key) && _rhcTplCount < RHC_MAX) _rhcTplSeen.set(tpl.key, true);
        }

        var expr = __execHaxeCodeParser.parseString(code);
        if (_rhcExactCount < RHC_MAX) { _rhcExact.set(code, expr); _rhcExactCount++; }
        return interp.execute(expr);
    }

    /** Reemplaza literales numéricos decimales (fuera de strings/comentarios) por marcadores \u0001i\u0001. */
    static function _rhcTemplate(code:String):{key:String, nums:Array<Dynamic>}
    {
        var buf = new StringBuf();
        var nums:Array<Dynamic> = [];
        var n = code.length;
        var i = 0;
        inline function isId(c:Int):Bool return (c >= "a".code && c <= "z".code) || (c >= "A".code && c <= "Z".code) || (c >= "0".code && c <= "9".code) || c == "_".code;
        inline function isDigit(c:Int):Bool return c >= "0".code && c <= "9".code;
        while (i < n)
        {
            var c = StringTools.fastCodeAt(code, i);
            if (c == '"'.code || c == "'".code)
            {
                var j = i + 1;
                while (j < n)
                {
                    var d = StringTools.fastCodeAt(code, j);
                    if (d == "\\".code) { j += 2; continue; }
                    j++;
                    if (d == c) break;
                }
                buf.add(code.substring(i, j)); i = j; continue;
            }
            if (c == "/".code && i + 1 < n)
            {
                var d = StringTools.fastCodeAt(code, i + 1);
                if (d == "/".code) { var j = code.indexOf("\n", i); if (j == -1) j = n; buf.add(code.substring(i, j)); i = j; continue; }
                if (d == "*".code) { var j = code.indexOf("*/", i + 2); j = (j == -1) ? n : j + 2; buf.add(code.substring(i, j)); i = j; continue; }
            }
            var prev = (i > 0) ? StringTools.fastCodeAt(code, i - 1) : -1;
            if (isDigit(c) && !(prev != -1 && (isId(prev) || prev == ".".code)))
            {
                var j = i;
                while (j < n && isDigit(StringTools.fastCodeAt(code, j))) j++;
                var isFloat = false;
                var hexOrOdd = (j < n && isId(StringTools.fastCodeAt(code, j)) && !(StringTools.fastCodeAt(code, j) == "e".code || StringTools.fastCodeAt(code, j) == "E".code));
                if (!hexOrOdd && j + 1 < n && StringTools.fastCodeAt(code, j) == ".".code && isDigit(StringTools.fastCodeAt(code, j + 1)))
                {
                    isFloat = true; j++;
                    while (j < n && isDigit(StringTools.fastCodeAt(code, j))) j++;
                }
                if (!hexOrOdd && j < n && (StringTools.fastCodeAt(code, j) == "e".code || StringTools.fastCodeAt(code, j) == "E".code))
                {
                    var k = j + 1;
                    if (k < n && (StringTools.fastCodeAt(code, k) == "-".code || StringTools.fastCodeAt(code, k) == "+".code)) k++;
                    if (k < n && isDigit(StringTools.fastCodeAt(code, k)))
                    {
                        isFloat = true; j = k;
                        while (j < n && isDigit(StringTools.fastCodeAt(code, j))) j++;
                    }
                }
                var lit = code.substring(i, j);
                var after = (j < n) ? StringTools.fastCodeAt(code, j) : -1;
                // hex (0x..), sufijos raros o enteros grandes: se dejan literales.
                if (hexOrOdd || (after != -1 && isId(after)) || (!isFloat && lit.length > 9)) { buf.add(lit); i = j; continue; }
                nums.push(isFloat ? (Std.parseFloat(lit) : Dynamic) : (Std.parseInt(lit) : Dynamic));
                buf.add('\u0001${nums.length - 1}\u0001');
                i = j; continue;
            }
            buf.addChar(c);
            i++;
        }
        return {key: buf.toString(), nums: nums};
    }

    public function loadLuaFromString(scriptId:String, luaCode:String):Bool
    {
        return !isActive(scriptId) && loadLuaRuntime(scriptId, luaCode, false);
    }

    private function loadLuaRuntime(scriptId:String, luaCode:String, callOnCreate:Bool = true):Bool
    {
        #if desktop
        try
        {
            var rt = new chimera.scripts.LuaRuntime(scriptId);

            if (sharedLuaApi == null) sharedLuaApi = buildSharedLuaApi();
            for (name in sharedLuaApi.keys())
                rt.registerFunction(name, wrapForLua(sharedLuaApi.get(name)));

            var savedLoadingId = currentLuaScriptId;
            currentLuaScriptId = scriptId;
            var ok = rt.doString(luaCode);
            currentLuaScriptId = savedLoadingId;
            if (ok)
            {
                luaRuntimes.set(scriptId, rt); _activeScriptsCache = null;
                _registerScriptOrder(scriptId);
                if (!scriptGlobals.exists(scriptId)) scriptGlobals.set(scriptId, new Map());
                // doString solo ejecuta el top-level; no llama onCreate. Los scripts de Stage lo difieren (ver Stage.hx):
                // corren antes de que existan personajes, notas y HUD.
                if (callOnCreate)
                {
                    currentLuaScriptId = scriptId;
                    // Los globals se sincronizan antes del primer onCreate; si no, screenWidth, curBeat, etc. llegan como nil.
                    syncLuaStateGlobals(rt);
                    try { callLua(scriptId, "onCreate", []); }
                    catch(e:Dynamic) { trace('[HScriptManager] Error en onCreate de $scriptId: $e'); }

                    // onCreatePost se difiere un frame con FlxTimer(0): Psych lo ejecuta después del primer frame de onCreate.
                    var scriptIdForPost = scriptId;
                    new flixel.util.FlxTimer().start(0, function(_) {
                        if (!isActive(scriptIdForPost)) return;
                        var savedId = currentLuaScriptId;
                        currentLuaScriptId = scriptIdForPost;
                        var rtForPost = luaRuntimes.get(scriptIdForPost);
                        if (rtForPost != null) syncLuaStateGlobals(rtForPost);
                        try { callLua(scriptIdForPost, "onCreatePost", []); }
                        catch(e:Dynamic) { trace('[HScriptManager] Error en onCreatePost de $scriptIdForPost: $e'); }
                        currentLuaScriptId = savedId;
                    });
                }
            }
            else rt.destroy();
            return ok;
        }
        catch(e:Dynamic)
        {
            trace('[HScriptManager] LuaRuntime fallback falló para $scriptId: $e');
            return false;
        }
        #else
        return false;
        #end
    }

    var _nextScriptImports:Array<Array<String>> = null;

    /**
     * Intérprete para un script V-Slice (.hxc). No se registra en `scripts` (no recibe callbacks de Psych): VSliceRuntime
     * instancia sus clases y les despacha los eventos. Los imports funkin.* usan VSliceApi.SHIMS y pisan lo de setupInterp.
     */
    public function createVSliceInterp(scriptId:String, code:String):{interp:CustomInterp, classes:Array<chimera.codename.CodenameSyntax.CodenameClassDef>}
    {
        var imports = _extractImports(code);
        var pre = chimera.codename.CodenameSyntax.preprocess(code);
        var body = stripModuleDeclarations(pre.code);
        var ci = new CustomInterp();
        ci.vsliceLocked = true; // Los scripts V-Slice no tocan flechas ni skins de notas.
        ci.setParentInstance(PlayState.instance);
        ci.classResolver = function(c:String):Dynamic return resolveClassSafe(c);
        setupInterp(ci, scriptId);
        var rest:Array<Array<String>> = [];
        for (imp in imports)
        {
            var shim:Dynamic = chimera.vslice.VSliceApi.shimFor(imp[0]);
            if (shim != null) ci.variables.set((imp[1] != null && imp[1].length > 0) ? imp[1] : imp[0].split(".").pop(), shim);
            else rest.push(imp);
        }
        _applyImports(ci, rest, scriptId);
        ci.variables.set("__vsNC", function(a:Dynamic, b:Dynamic):Dynamic return a != null ? a : b);
        try
        {
            if (StringTools.trim(body).length > 0)
            {
                var parser = new Parser();
                parser.allowJSON = true; parser.allowMetadata = true; parser.allowTypes = true;
                ci.execute(parser.parseString(body));
            }
        }
        catch (e:Dynamic) { trace('[HScriptManager] V-Slice ' + scriptId + ' (nivel superior): ' + e); }
        return {interp: ci, classes: pre.classes};
    }

    public function loadScriptFromString(scriptId:String, hxCode:String, callOnCreate:Bool = true):Bool
    {
        var interp:Interp = null;
        var imports = (_nextScriptImports != null) ? _nextScriptImports : _extractImports(hxCode);
        _nextScriptImports = null;
        var cnInfo = _nextCodename;
        _nextCodename = null;
        if (imports.length > 0) hxCode = stripModuleDeclarations(hxCode);
        // hscript 2.7 no tiene "??" (Codename lo usa): se reescribe a __vsNC(a, b).
        if (hxCode.indexOf("??") != -1) { try { hxCode = chimera.vslice.VSliceRuntime.fixSyntax(hxCode); } catch (e:Dynamic) { trace('[HScriptManager] fixSyntax "??" en ' + scriptId + ': ' + e); } }

        if (hxCode.indexOf("funkin.play.notes") != -1 || hxCode.indexOf("funkin.graphics.FunkinSprite") != -1)
        {
            trace('[HScriptManager] ⚠ "$scriptId" contiene imports reales de "funkin.*" (namespace de V-Slice/Funkin.Crew moderno) — este código NO es compatible con nuestro motor (usa clases y sintaxis que hscript real no soporta, ej. safe navigation "?."/"??", clases con "extends"). Es muy probable que este archivo haya terminado en la carpeta de scripts por error (ej. al copiar assets de un proyecto de referencia distinto) — revisá si realmente pertenece ahí.');
            return false;
        }

        try
        {
            var parser = new Parser();
            parser.allowJSON     = true;
            parser.allowMetadata = true;
            parser.allowTypes    = true;
            var customInterp = new CustomInterp();
            customInterp.setParentInstance(PlayState.instance); customInterp.classResolver = function(c:String):Dynamic return resolveClassSafe(c);
            interp = customInterp;
            setupInterp(interp, scriptId);
            _applyImports(interp, imports, scriptId);
            if (cnInfo != null) { _setupCodenameInterp(customInterp, scriptId, imports, cnInfo); _loadCodenameSourceImports(customInterp, imports, scriptId); }
            var program = parser.parseString(hxCode);
            interp.execute(program);
        }
        catch(e:Dynamic)
        {
            trace('[HScriptManager] Error parseando $scriptId: $e');
            trace('[HScriptManager] Reintentando con limpieza de código...');
            interp = null;
            try
            {
                var cleaned  = cleanHaxeCode(hxCode);
                var parser2  = new Parser();
                parser2.allowJSON = true; parser2.allowMetadata = true; parser2.allowTypes = true;
                var customInterp2 = new CustomInterp();
                customInterp2.setParentInstance(PlayState.instance); customInterp2.classResolver = function(c:String):Dynamic return resolveClassSafe(c);
                interp = customInterp2;
                setupInterp(interp, scriptId);
                _applyImports(interp, imports, scriptId);
                if (cnInfo != null) { _setupCodenameInterp(customInterp2, scriptId, imports, cnInfo); _loadCodenameSourceImports(customInterp2, imports, scriptId); }
                var prog2 = parser2.parseString(cleaned);
                interp.execute(prog2);
            }
            catch(e2:Dynamic)
            {
                trace('[HScriptManager] FALLO DEFINITIVO parseando $scriptId: $e2');
                trace('[HScriptManager] --- Código que falló (primeras 500 chars) ---');
                trace(hxCode.length > 500 ? hxCode.substr(0, 500) : hxCode);
                return false;
            }
        }

        if (interp == null) return false;

        if (scripts.exists(scriptId)) scripts.remove(scriptId);
        scripts.set(scriptId, interp); _activeScriptsCache = null;
        _registerScriptOrder(scriptId);
        _detectCodenameStyle(scriptId, interp);
        if (cnInfo != null) { _codenameStyle.set(scriptId, true); _finishCodenameScript(scriptId, interp, cnInfo); }
        scriptPaths.set(scriptId, "inline:" + scriptId);
        if (!scriptGlobals.exists(scriptId)) scriptGlobals.set(scriptId, new Map());

        if (!callOnCreate) return true;

        try { callHx(scriptId, "onCreate", []); }
        catch(e3:Dynamic)
        {
            trace('[HScriptManager] Error en onCreate de $scriptId: $e3 — script descartado');
            scripts.remove(scriptId); scriptPaths.remove(scriptId); scriptGlobals.remove(scriptId); _activeScriptsCache = null;
            return false;
        }
        var scriptIdForPost = scriptId;
        new flixel.util.FlxTimer().start(0, function(_) {
            if (!isActive(scriptIdForPost)) return;
            try { callHx(scriptIdForPost, "onCreatePost", []); }
            catch(e:Dynamic) { trace('[HScriptManager] Error en onCreatePost de $scriptIdForPost: $e'); }
        });
        return true;
    }

    static function insertMissingSemicolons(code:String):String
    {
        var out = new StringBuf();
        var i = 0;
        var inStr = false;
        var strCh = '';
        while (i < code.length)
        {
            var c = code.charAt(i);
            if (inStr)
            {
                out.add(c);
                if (c == '\\' && i + 1 < code.length) { out.add(code.charAt(i+1)); i += 2; continue; }
                if (c == strCh) inStr = false;
                i++;
                continue;
            }
            if (c == '"' || c == "'") { inStr = true; strCh = c; out.add(c); i++; continue; }
            if (c == '}')
            {
                var s = out.toString();
                var j = s.length - 1;
                while (j >= 0 && (s.charAt(j) == ' ' || s.charAt(j) == '\t' || s.charAt(j) == '\n' || s.charAt(j) == '\r')) j--;
                if (j >= 0)
                {
                    var b = s.charAt(j);
                    var bc = b.charCodeAt(0);
                    var ok = (bc >= 97 && bc <= 122) || (bc >= 65 && bc <= 90)
                        || (bc >= 48 && bc <= 57) || b == '_' || b == ')' || b == ']' || b == '"' || b == "'";
                    if (ok)
                    {
                        var depth = 1;
                        var parenDepth = 0;
                        var k = s.length - 1;
                        var hasComma = false;
                        var hasEquals = false;
                        while (k >= 0 && depth > 0)
                        {
                            var ch = s.charAt(k);
                            if (ch == '}') depth++;
                            else if (ch == '{') depth--;
                            else if (ch == ')') parenDepth++;
                            else if (ch == '(') parenDepth--;
                            else if (depth == 1 && parenDepth == 0 && ch == ',') hasComma = true;
                            else if (depth == 1 && parenDepth == 0 && ch == '=') hasEquals = true;
                            k--;
                        }
                        if (hasComma && !hasEquals) ok = false;
                    }
                    if (ok) out.add(";");
                }
            }
            out.add(c);
            i++;
        }
        return out.toString();
    }

    /**
     * Reescribe clases inline simples (solo campos + constructor) como factory __make_X y cada "new X(" como "__make_X(":
     * parseString de hscript no reconoce "class". Si la clase no calza exacto con ese patrón, no se toca.
     */
    static function rewriteInlineDataClasses(code:String):String
    {
        if (code.indexOf("class ") == -1) return code;
        var out = code;
        var classHeaderRe = new EReg("class\\s+([A-Za-z_][A-Za-z0-9_]*)\\s+extends\\s+([A-Za-z_][A-Za-z0-9_.]*)\\s*\\{", "");
        var searchFrom = 0;
        var guard = 0;
        while (guard++ < 25)
        {
            var idx = out.indexOf("class ", searchFrom);
            if (idx == -1) break;
            var rest = out.substring(idx);
            if (!classHeaderRe.match(rest)) { searchFrom = idx + 6; continue; }
            var mp = classHeaderRe.matchedPos();
            if (mp.pos != 0) { searchFrom = idx + 6; continue; }

            var className = classHeaderRe.matched(1);
            var baseClass = classHeaderRe.matched(2);
            var classStart = idx;
            var bodyStart = idx + mp.len;

            var depth = 1;
            var i = bodyStart;
            var classEnd = -1;
            while (i < out.length)
            {
                var c = out.charAt(i);
                if (c == "{") depth++;
                else if (c == "}") { depth--; if (depth == 0) { classEnd = i; break; } }
                i++;
            }
            if (classEnd == -1) { searchFrom = bodyStart; continue; }

            var classBody = out.substring(bodyStart, classEnd);
            var ctorRe = new EReg("override\\s+function\\s+new\\s*\\(([^)]*)\\)\\s*\\{", "");
            if (!ctorRe.match(classBody)) { trace('[HScriptManager] clase inline $className: sin "override function new", no se convierte'); searchFrom = classEnd + 1; continue; }
            var ctorMp = ctorRe.matchedPos();
            var ctorParams = ctorRe.matched(1);
            var ctorBodyStart = ctorMp.pos + ctorMp.len;

            var depth2 = 1;
            var j = ctorBodyStart;
            var ctorBodyEnd = -1;
            while (j < classBody.length)
            {
                var cc = classBody.charAt(j);
                if (cc == "{") depth2++;
                else if (cc == "}") { depth2--; if (depth2 == 0) { ctorBodyEnd = j; break; } }
                j++;
            }
            if (ctorBodyEnd == -1) { searchFrom = classEnd + 1; continue; }

            var beforeCtor = classBody.substring(0, ctorMp.pos);
            var afterCtor = classBody.substring(ctorBodyEnd + 1);
            if (beforeCtor.indexOf("function") != -1 || afterCtor.indexOf("function") != -1)
            { trace('[HScriptManager] clase inline $className: tiene otros métodos, no se convierte'); searchFrom = classEnd + 1; continue; }

            var ctorBody = classBody.substring(ctorBodyStart, ctorBodyEnd);
            var superRe = new EReg("^\\s*super\\s*\\(([^)]*)\\)\\s*;", "");
            if (!superRe.match(ctorBody)) { trace('[HScriptManager] clase inline $className: el constructor no empieza con super(...), no se convierte'); searchFrom = classEnd + 1; continue; }
            var superMp = superRe.matchedPos();
            var superArgs = superRe.matched(1);
            var restBody = ctorBody.substring(superMp.pos + superMp.len);

            var fieldNames:Array<String> = [];
            var fr = new EReg("var\\s+([A-Za-z_][A-Za-z0-9_]*)", "g");
            var tmp = beforeCtor;
            while (fr.match(tmp))
            {
                fieldNames.push(fr.matched(1));
                tmp = fr.matchedRight();
            }

            for (fname in fieldNames)
            {
                var assignRe = new EReg("\\b" + fname + "\\s*=(?!=)", "g");
                restBody = assignRe.replace(restBody, "__obj." + fname + " =");
            }

            var factoryName = "__make_" + className;
            if (baseClass == "FlxSprite") baseClass = "DynSprite"; // FlxSprite no admite los campos extra de la clase.
            var factory = 'function $factoryName($ctorParams) { var __obj = new $baseClass($superArgs); $restBody\n return __obj; }';

            out = out.substring(0, classStart) + factory + out.substring(classEnd + 1);

            var newCallRe = new EReg("\\bnew\\s+" + className + "\\s*\\(", "g");
            out = newCallRe.replace(out, factoryName + "(");

            searchFrom = 0;
        }
        return out;
    }

    /**
     * Reescribe flechas con cuerpo de bloque ("(a:T, b) -> { ... }") como function(a:T, b) { ... }: hscript solo acepta
     * flechas de un único parámetro sin tipo. Las de cuerpo de expresión ("(x) -> x + 1") no se tocan.
     */
    static function rewriteArrowFunctions(code:String):String
    {
        if (code.indexOf("->") == -1) return code;
        var out = code;
        var arrowRe = new EReg("\\(([^()]*)\\)\\s*->\\s*\\{", "");
        var searchFrom = 0;
        var guard = 0;
        while (guard++ < 200)
        {
            var rest = out.substring(searchFrom);
            if (!arrowRe.match(rest)) break;
            var mp = arrowRe.matchedPos();
            var absStart = searchFrom + mp.pos;
            var absBodyStart = searchFrom + mp.pos + mp.len;
            var params = arrowRe.matched(1);

            var depth = 1;
            var i = absBodyStart;
            var bodyEnd = -1;
            while (i < out.length)
            {
                var c = out.charAt(i);
                if (c == "{") depth++;
                else if (c == "}") { depth--; if (depth == 0) { bodyEnd = i; break; } }
                i++;
            }
            if (bodyEnd == -1) { searchFrom = absBodyStart; continue; }

            var replacement = "function(" + params + ") {" + out.substring(absBodyStart, bodyEnd) + "}";
            out = out.substring(0, absStart) + replacement + out.substring(bodyEnd + 1);
            // Se reescanea desde el mismo punto: el cuerpo puede traer flechas anidadas.
            // No hay loop infinito: el "->" ya resuelto no existe en el texto nuevo.
            searchFrom = absStart;
        }
        return out;
    }

    static function stripVarTypeAnnotations(code:String):String
    {
        var varReg = new EReg("\\bvar\\s+([a-zA-Z_][a-zA-Z0-9_]*)\\s*:[A-Za-z][a-zA-Z0-9_<>, .?]*", "");
        var lines = code.split("\n");
        for (i in 0...lines.length)
        {
            var l = lines[i];
            if (l.indexOf(":") == -1) continue;
            while (varReg.match(l)) l = varReg.replace(l, "var " + varReg.matched(1));
            lines[i] = l;
        }
        return lines.join("\n");
    }

    static function fixCStyleForLoopsBalanced(code:String):String
    {
        var out = new StringBuf();
        var i = 0;
        var forTag = "for";
        while (i < code.length)
        {
            if (code.charAt(i) == 'f' && code.substr(i, 3) == "for"
                && (i == 0 || !isIdentChar(code.charAt(i - 1)))
                && i + 3 < code.length)
            {
                var j = i + 3;
                while (j < code.length && (code.charAt(j) == ' ' || code.charAt(j) == '\t')) j++;
                if (j < code.length && code.charAt(j) == '(')
                {
                    var parenStart = j;
                    var depth = 1;
                    var k = j + 1;
                    while (k < code.length && depth > 0)
                    {
                        if (code.charAt(k) == '(') depth++;
                        else if (code.charAt(k) == ')') depth--;
                        k++;
                    }
                    if (depth == 0)
                    {
                        var inner = code.substring(parenStart + 1, k - 1);
                        var parts = splitTopLevelSemicolons(inner);
                        if (parts.length == 3)
                        {
                            var m = k;
                            while (m < code.length && (code.charAt(m) == ' ' || code.charAt(m) == '\t' || code.charAt(m) == '\n' || code.charAt(m) == '\r')) m++;
                            if (m < code.length && code.charAt(m) == '{')
                            {
                                var init = parts[0].trim();
                                var cond = parts[1].trim();
                                var inc  = parts[2].trim();
                                var varPart = (init.indexOf("=") != -1 && !StringTools.startsWith(init, "var "))
                                    ? "var " + init : init;
                                out.add(varPart + "; while (" + cond + ") {");
                                out.add("\n" + inc + ";");
                                i = m + 1;
                                continue;
                            }
                        }
                    }
                }
            }
            out.add(code.charAt(i));
            i++;
        }
        return out.toString();
    }

    static inline function isIdentChar(c:String):Bool
    {
        if (c.length == 0) return false;
        var code = c.charCodeAt(0);
        return (code >= 97 && code <= 122) || (code >= 65 && code <= 90)
            || (code >= 48 && code <= 57) || c == '_';
    }

    static function splitTopLevelSemicolons(s:String):Array<String>
    {
        var parts:Array<String> = [];
        var depth = 0;
        var inStr = false;
        var strCh = '';
        var cur = new StringBuf();
        var i = 0;
        while (i < s.length)
        {
            var c = s.charAt(i);
            if (inStr)
            {
                cur.add(c);
                if (c == strCh) inStr = false;
                i++;
                continue;
            }
            if (c == '"' || c == "'") { inStr = true; strCh = c; cur.add(c); i++; continue; }
            if (c == '(') { depth++; cur.add(c); i++; continue; }
            if (c == ')') { depth--; cur.add(c); i++; continue; }
            if (c == ';' && depth == 0) { parts.push(cur.toString()); cur = new StringBuf(); i++; continue; }
            cur.add(c);
            i++;
        }
        parts.push(cur.toString());
        return parts;
    }

    static function cleanHaxeCode(code:String):String
    {
        code = new EReg(",\\s*\\}",    "g").replace(code, "}");
        code = new EReg(",\\s*\\]",    "g").replace(code, "]");
        code = new EReg(";\\s*\\}",    "g").replace(code, "}");
        code = new EReg(",\\s*\\)",    "g").replace(code, ")");
        code = new EReg(";\\s*;+",     "g").replace(code, ";");
        code = new EReg("\\{\\s*\\}",  "g").replace(code, "{ }");
        code = new EReg("\\bdo\\b\\s*$", "gm").replace(code, "{");

        code = insertMissingSemicolons(code);
        code = new EReg(";\\s*;", "g").replace(code, ";");

        var varReg   = new EReg("\\bvar\\s+([a-zA-Z_][a-zA-Z0-9_]*)\\s*:[A-Za-z][a-zA-Z0-9_<>, .?]*", "");
        var paramReg = new EReg("([a-zA-Z_][a-zA-Z0-9_]*)\\s*:[A-Z][a-zA-Z0-9_<>, .?]*", "g");
        var lines = code.split("\n");
        for (k in 0...lines.length)
        {
            var l = lines[k];
            if (l.indexOf(":") == -1) continue;
            while (varReg.match(l))
            {
                var name = varReg.matched(1);
                l = varReg.replace(l, "var " + name);
            }
            if (l.indexOf("function") != -1)
                while (paramReg.match(l)) l = paramReg.replace(l, paramReg.matched(1));
            lines[k] = l;
        }
        code = lines.join("\n");

        code = fixCStyleForLoopsBalanced(code);

        // ["key"] = val -> "key": val (ambos tipos de comillas).
        code = _replaceTableKeys(code);

        // Function_StopHScript/StopAll/StopLua contienen "Function_Stop" como prefijo: se reemplazan antes que él.
        code = StringTools.replace(code, "Function_StopAll",     '"Function_StopAll"');
        code = StringTools.replace(code, "Function_StopLua",     '"Function_StopLua"');
        code = StringTools.replace(code, "Function_StopHScript", '"Function_StopHScript"');
        code = StringTools.replace(code, "Function_Stop",        '"Function_Stop"');
        code = StringTools.replace(code, "Function_Continue",    '"Function_Continue"');

        return code;
    }

    static function _replaceTableKeys(code:String):String
    {
        var out = new StringBuf();
        var i = 0;
        while (i < code.length)
        {
            if (i + 1 < code.length && code.charAt(i) == '[' &&
                (code.charAt(i + 1) == '"' || code.charAt(i + 1) == "'"))
            {
                var q = code.charAt(i + 1);
                var end = code.indexOf(q, i + 2);
                if (end != -1)
                {
                    var after = end + 1;
                    if (after < code.length && code.charAt(after) == ']')
                    {
                        var eq = after + 1;
                        while (eq < code.length && (code.charAt(eq) == ' ' || code.charAt(eq) == '\t')) eq++;
                        if (eq < code.length && code.charAt(eq) == '=' && (eq + 1 >= code.length || code.charAt(eq + 1) != '='))
                        {
                            var key = code.substring(i + 2, end);
                            out.add('"'); out.add(key); out.add('":');
                            i = eq + 1;
                            continue;
                        }
                    }
                }
            }
            out.add(code.charAt(i));
            i++;
        }
        return out.toString();
    }

    private var scriptLoadTimestamps:Map<String, Float> = new Map();

    public function hotReloadChangedScripts():Int
    {
        var reloadedCount = 0;
        var idsSnapshot = [for (id in scriptPaths.keys()) id];

        for (id in idsSnapshot)
        {
            var path = scriptPaths.get(id);
            if (path == null) continue;

            try
            {
                if (!sys.FileSystem.exists(path)) continue;
                var stat = sys.FileSystem.stat(path);
                var modTime:Float = stat.mtime.getTime();
                var lastLoad = scriptLoadTimestamps.exists(id) ? scriptLoadTimestamps.get(id) : 0;

                if (modTime > lastLoad)
                {
                    trace('[HScriptManager] Hot reload real: "$id" cambió en disco, recargando desde $path...');
                    unloadScript(id);
                    loadScript(id, path);
                    scriptLoadTimestamps.set(id, modTime);
                    reloadedCount++;
                }
            }
            catch (e:Dynamic)
            {
                trace('[HScriptManager] Error real en hot reload de "$id": $e');
            }
        }

        return reloadedCount;
    }

    public function unloadScript(scriptId:String):Void
    {
        // Destruir en el orden de Psych: Lua primero, luego HScript del mismo id.
        if (luaRuntimes.exists(scriptId))
        {
            var rt = luaRuntimes.get(scriptId);
            try { rt.callFunction("onDestroy", []); }
            catch (e:Dynamic) { trace('[HScriptManager] Error en onDestroy (Lua, $scriptId): $e'); }
            rt.destroy();
            luaRuntimes.remove(scriptId);
        }
        if (scripts.exists(scriptId))
        {
            try { callHx(scriptId, "onDestroy", []); }
            catch (e:Dynamic) { trace('[HScriptManager] Error en onDestroy (HScript, $scriptId): $e'); }
            scripts.remove(scriptId);
        }
        var cnPack = _codenamePackOf.get(scriptId);
        if (cnPack != null) cnPack.removeById(scriptId);
        _codenamePackOf.remove(scriptId);
        _codenameDetached.remove(scriptId);
        _codenameStyle.remove(scriptId);
        if (fallbackNoteTypes.exists(scriptId)) fallbackNoteTypes.remove(scriptId);
        _removeScriptOrder(scriptId);
        scriptPaths.remove(scriptId);
        scriptGlobals.remove(scriptId);
        companionPaths.remove(scriptId);
        for (key in scriptContext.keys())
            if (key.startsWith(scriptId + ":")) scriptContext.remove(key);
    }

    public function unloadAll():Void
    {
        // scriptCreatedInstances es static: sin limpiarlo, createInstance con un tag repetido falla al rejugar la canción.
        scriptCreatedInstances.clear();
        _luaAnimPrefix = new Map();
        for (t in activeTimers) if (t != null) t.cancel();
        activeTimers.clear();
        var destroyOrder = getActiveScriptsShared().copy();
        for (id in destroyOrder)
        {
            if (luaRuntimes.exists(id))
            {
                try { luaRuntimes.get(id).callFunction("onDestroy", []); }
                catch (e:Dynamic) { trace('[HScriptManager] Error en onDestroy (Lua, $id): $e'); }
            }
            if (scripts.exists(id))
            {
                try { callHx(id, "onDestroy", []); }
                catch (e:Dynamic) { trace('[HScriptManager] Error en onDestroy (HScript, $id): $e'); }
            }
        }
        for (id in _codenamePackOf.keys())
        {
            var pack = _codenamePackOf.get(id);
            if (pack != null) pack.removeById(id);
        }
        scripts.clear(); scriptPaths.clear(); scriptGlobals.clear(); scriptContext.clear(); companionPaths.clear(); scriptLoadOrder = []; _activeScriptsCache = null;
        _codenamePackOf.clear(); _codenameDetached.clear(); _codenameStyle.clear();
        for (id in luaHaxeInterps.keys()) luaHaxeInterps.get(id).variables.clear();
        luaHaxeInterps.clear();
        luaPendingHaxeLibs.clear();
        for (id in [for (key in luaRuntimes.keys()) key])
        {
            var rt = luaRuntimes.get(id);
            rt.destroy();
        }
        luaRuntimes.clear(); _activeScriptsCache = null;
        fallbackNoteTypes.clear(); _activeScriptsCache = null;
        chimera.scripts.LuaSounds.clear();
        // Cancelar los tweens con tag: su onComplete no debe disparar callbacks sobre los scripts de la canción siguiente.
        for (twKey in luaTweens.keys())
        {
            var twn:FlxTween = luaTweens.get(twKey);
            if (twn != null) { try { twn.cancel(); } catch (e:Dynamic) {} }
        }
        luaTweens.clear(); luaTweenSig.clear(); luaTweenObj.clear(); luaTweenBorn.clear(); twCount = 0; twCountTick = -1; twBudgetWarned = false;
        try { chimera.backend.ParticleManager.clearAll(); } catch (e:Dynamic) {}
        // Pendientes de onCreate/onCreatePost diferido: si sobreviven a un reinicio, el siguiente PlayState.create()
        // los llama sobre scripts ya destruidos y se congela.
        chimera.states.LoadingState.pendingSongScriptOnCreates = [];
        chimera.states.LoadingState.pendingNoteTypeOnCreates = [];
    }

    /**
     * Como callOnScripts de Psych: llama a todos los scripts activos (note types, eventos, canción, stage), no solo
     * al del note type: los scripts de canción también reaccionan a goodNoteHit/noteMiss de note types ajenos.
     */
    public function callOnAllScripts(funcName:String, args:Array<Dynamic>):Void
    {
        var ids = getActiveScriptsShared().copy();
        // Psych recorre el arreglo Lua completo y después el arreglo HScript completo.
        for (id in ids)
        {
            if (luaRuntimes.exists(id))
            {
                try { callLua(id, funcName, args); }
                catch (e:Dynamic) { trace('[HScriptManager] Error en $funcName (Lua, $id): $e'); }
            }
        }
        for (id in ids)
        {
            if (scripts.exists(id))
            {
                try { callHx(id, funcName, args); }
                catch (e:Dynamic) { trace('[HScriptManager] Error en $funcName (HScript, $id): $e'); }
            }
            if (fallbackNoteTypes.exists(id))
            {
                try { call(id, funcName, args); }
                catch (e:Dynamic) { trace('[HScriptManager] Error en $funcName (fallback, $id): $e'); }
            }
        }
    }

    /**
     * Etapa generateSong de Psych (onEventPushed/eventEarlyTrigger): solo canción, stage y globales; Lua y luego HScript.
     * Devuelve el último retorno que no sea null, Function_Continue ni 0 numérico (exclusions [0] de Psych).
     */
    public function callOnSongScripts(funcName:String, args:Array<Dynamic>):Dynamic
    {
        var result:Dynamic = null;
        for (pass in 0...2)
        {
            var ids = getActiveScriptsShared().copy();
            for (id in ids)
            {
                if (id.startsWith("event_") || id.startsWith("notetype_")) continue;
                if (pass == 0 && !luaRuntimes.exists(id)) continue;
                if (pass == 1 && !scripts.exists(id)) continue;
                try
                {
                    var ret:Dynamic = (pass == 0) ? callLua(id, funcName, args) : callHx(id, funcName, args);
                    if (ret == null || ret == "Function_Continue") continue;
                    if ((Std.isOfType(ret, Float) || Std.isOfType(ret, Int)) && (ret : Float) == 0) continue;
                    result = ret;
                }
                catch (e:Dynamic) { trace('[HScriptManager] Error en $funcName (${pass == 0 ? "Lua" : "HScript"}, $id): $e'); }
            }
        }
        return result;
    }

    /**
     * Llama a todos los scripts (no corta al primer cancel) y devuelve true si alguno cancela, como callOnScripts de Psych.
     * Function_Stop/StopAll cancelan siempre; Function_StopLua solo desde Lua y Function_StopHScript solo desde HScript.
     */
    public function callOnAllScriptsCancelable(funcName:String, args:Array<Dynamic>, ?hxArgs:Array<Dynamic>):Bool
    {
        var canceled:Bool = false;
        var hArgs:Array<Dynamic> = (hxArgs != null) ? hxArgs : args;
        for (id in getActiveScriptsShared().copy())
        {
            if (!luaRuntimes.exists(id)) continue;
            try
            {
                var ret = callLua(id, funcName, args);
                if (ret == "Function_Stop" || ret == "Function_StopAll" || ret == "Function_StopLua") canceled = true;
            }
            catch (e:Dynamic) { trace('[HScriptManager] Error en callback cancelable $funcName (Lua, $id): $e'); }
        }
        for (id in getActiveScriptsShared().copy())
        {
            if (!scripts.exists(id)) continue;
            try
            {
                var ret = callHx(id, funcName, hArgs);
                if (ret == "Function_Stop" || ret == "Function_StopAll" || ret == "Function_StopHScript") canceled = true;
            }
            catch (e:Dynamic) { trace('[HScriptManager] Error en callback cancelable $funcName (HScript, $id): $e'); }
        }
        for (id in getActiveScriptsShared().copy())
        {
            if (!fallbackNoteTypes.exists(id)) continue;
            try { call(id, funcName, args); }
            catch (e:Dynamic) { trace('[HScriptManager] Error en callback cancelable $funcName (fallback, $id): $e'); }
        }
        return canceled;
    }

    /** Args distintos por tipo de script. Psych: onCountdownTick da [counter] a Lua y [tick:Countdown, counter] a HScript. */
    public function callOnAllScriptsSplit(funcName:String, luaArgs:Array<Dynamic>, hscriptArgs:Array<Dynamic>):Void
    {
        for (id in getActiveScriptsShared().copy())
        {
            if (!luaRuntimes.exists(id)) continue;
            try { callLua(id, funcName, luaArgs); }
            catch (e:Dynamic) { trace('[HScriptManager] Error en $funcName (Lua, $id): $e'); }
        }
        for (id in getActiveScriptsShared().copy())
        {
            if (!scripts.exists(id)) continue;
            try { callHx(id, funcName, hscriptArgs); }
            catch (e:Dynamic) { trace('[HScriptManager] Error en $funcName (HScript, $id): $e'); }
        }
        for (id in getActiveScriptsShared().copy())
        {
            if (!fallbackNoteTypes.exists(id)) continue;
            try { call(id, funcName, hscriptArgs); }
            catch (e:Dynamic) { trace('[HScriptManager] Error en $funcName (fallback, $id): $e'); }
        }
    }

    /**
     * Callbacks de nota de Psych (goodNoteHit, opponentNoteHit, noteMiss, onSpawnNote): HScript recibe [note] y Lua
     * [membersIndex, noteData, noteType, isSustainNote(, strumTime)], igual que los note types nativos de respaldo.
     */
    public function callOnAllScriptsNote(funcName:String, luaArgs:Array<Dynamic>, note:Dynamic):Void
    {
        var hxArgs:Array<Dynamic> = [note];
        for (id in getActiveScriptsShared().copy())
        {
            if (!luaRuntimes.exists(id)) continue;
            try { callLua(id, funcName, luaArgs); }
            catch (e:Dynamic) { trace('[HScriptManager] Error en $funcName (Lua, $id): $e'); }
        }
        for (id in getActiveScriptsShared().copy())
        {
            if (!scripts.exists(id)) continue;
            try { callHx(id, funcName, hxArgs); }
            catch (e:Dynamic) { trace('[HScriptManager] Error en $funcName (HScript, $id): $e'); }
        }
        for (id in getActiveScriptsShared().copy())
        {
            if (!fallbackNoteTypes.exists(id)) continue;
            try { call(id, funcName, luaArgs); }
            catch (e:Dynamic) { trace('[HScriptManager] Error en $funcName (fallback, $id): $e'); }
        }
    }

    public function call(scriptId:String, funcName:String, ?args:Array<Dynamic>):Dynamic
    {
        if (!chimera.backend.PerfProfiler.enabled) return callInner(scriptId, funcName, args);
        var t0 = haxe.Timer.stamp();
        var r = callInner(scriptId, funcName, args);
        chimera.backend.PerfProfiler.addScriptTime(scriptId, (haxe.Timer.stamp() - t0) * 1000);
        return r;
    }

    function callInner(scriptId:String, funcName:String, ?args:Array<Dynamic>):Dynamic
    {
        if (fallbackNoteTypes.exists(scriptId))
        {
            var nt = fallbackNoteTypes.get(scriptId);
            var a = (args == null) ? [] : args;
            try
            {
                switch (funcName)
                {
                    case "onCreate": if (Reflect.hasField(nt, "onCreate")) nt.onCreate();
                    case "onCreatePost": if (Reflect.hasField(nt, "onCreatePost")) nt.onCreatePost();
                    case "onUpdate": if (Reflect.hasField(nt, "onUpdate")) nt.onUpdate(a.length > 0 ? a[0] : 0.0);
                    case "onUpdatePost": if (Reflect.hasField(nt, "onUpdatePost")) nt.onUpdatePost(a.length > 0 ? a[0] : 0.0);
                    case "goodNoteHit": if (Reflect.hasField(nt, "goodNoteHit")) nt.goodNoteHit(a.length > 2 ? Std.string(a[2]) : "");
                    case "noteMiss": if (Reflect.hasField(nt, "noteMiss")) nt.noteMiss(a.length > 2 ? Std.string(a[2]) : "");
                    default:
                }
            }
            catch (e:Dynamic) { trace('[HScriptManager] Error real en fallback de note type "$scriptId" ($funcName): $e'); }
            return null;
        }
        // Un mismo id puede tener mitad Lua y mitad HScript (x.lua + x.hx, Psych carga ambos): call() despacha a las dos.
        var hasLua = luaRuntimes.exists(scriptId);
        var hasHx = scripts.exists(scriptId);
        if (hasLua && hasHx)
        {
            var rl = _callLuaInner(scriptId, funcName, args);
            var rh = _callHxInner(scriptId, funcName, args);
            if (_isStopValue(rl)) return rl;
            return (rh != null) ? rh : rl;
        }
        if (hasLua) return _callLuaInner(scriptId, funcName, args);
        if (hasHx) return _callHxInner(scriptId, funcName, args);
        return null;
    }

    static inline function _isStopValue(v:Dynamic):Bool
        return v == "Function_Stop" || v == "Function_StopAll" || v == "Function_StopLua" || v == "Function_StopHScript";

    public function callLua(scriptId:String, funcName:String, ?args:Array<Dynamic>):Dynamic
    {
        if (!luaRuntimes.exists(scriptId)) return null;
        if (!chimera.backend.PerfProfiler.enabled) return _callLuaInner(scriptId, funcName, args);
        var t0 = haxe.Timer.stamp();
        var r = _callLuaInner(scriptId, funcName, args);
        chimera.backend.PerfProfiler.addScriptTime(scriptId, (haxe.Timer.stamp() - t0) * 1000);
        return r;
    }

    public function callHx(scriptId:String, funcName:String, ?args:Array<Dynamic>):Dynamic
    {
        if (!scripts.exists(scriptId)) return null;
        if (!chimera.backend.PerfProfiler.enabled) return _callHxInner(scriptId, funcName, args);
        var t0 = haxe.Timer.stamp();
        var r = _callHxInner(scriptId, funcName, args);
        chimera.backend.PerfProfiler.addScriptTime(scriptId, (haxe.Timer.stamp() - t0) * 1000);
        return r;
    }

    public function hasHScript(scriptId:String):Bool return scripts.exists(scriptId);

    // Caché por tag: ¿algún script con onTweenCompleted lo menciona (o su prefijo sin números)?
    // Se invalida cuando cambia la cantidad de scripts cargados.
    var _twListenCache:Map<String, Bool> = new Map();
    var _twListenCacheSize:Int = 0;
    /** Último prefijo con el que un script agregó cada animación (clave tag|nombre). */
    var _luaAnimPrefix:Map<String, String> = new Map();
    var _twListenCount:Int = -1;
    var _twListenerSources:Array<String> = null;
    public function tweenTagHasListener(tag:String):Bool
    {
        var n = 0;
        for (_ in scriptPaths) n++;
        for (_ in companionPaths) n++;
        if (n != _twListenCount)
        {
            _twListenCount = n;
            _twListenCache = new Map();
            _twListenCacheSize = 0;
            _twListenerSources = [];
            var paths:Array<String> = [];
            for (p in scriptPaths) paths.push(p);
            for (p in companionPaths) paths.push(p);
            for (p in paths)
            {
                if (p == null || p.startsWith("inline:")) continue;
                try { if (FileSystem.exists(p)) { var c = File.getContent(p); if (c.indexOf("onTweenCompleted") != -1) _twListenerSources.push(c); } }
                catch (e:Dynamic) {}
            }
        }
        var cached = _twListenCache.get(tag);
        if (cached != null) return cached;
        // Tope: los tags al azar por partícula ('pt_83421_x') llenan esta caché sin límite.
        if (++_twListenCacheSize > 4096) { _twListenCache = new Map(); _twListenCacheSize = 1; }
        var prefix = ~/[0-9_]+$/.replace(tag, "");
        var res = false;
        for (c in _twListenerSources)
            if (c.indexOf(tag) != -1 || (prefix.length >= 3 && c.indexOf(prefix) != -1)) { res = true; break; }
        _twListenCache.set(tag, res);
        return res;
    }

    public function forEachScriptSource(fn:String->Void):Void
    {
        var paths:Array<String> = [];
        for (p in scriptPaths) paths.push(p);
        for (p in companionPaths) paths.push(p);
        for (p in paths)
        {
            if (p == null || p.startsWith("inline:")) continue;
            try { if (FileSystem.exists(p)) fn(File.getContent(p)); }
            catch (e:Dynamic) {}
        }
    }

    public function anyScriptSourceContains(needle:String):Bool
    {
        var paths:Array<String> = [];
        for (p in scriptPaths) paths.push(p);
        for (p in companionPaths) paths.push(p);
        for (p in paths)
        {
            if (p == null || p.startsWith("inline:")) continue;
            try { if (FileSystem.exists(p) && File.getContent(p).indexOf(needle) != -1) return true; }
            catch (e:Dynamic) {}
        }
        return false;
    }

    function _callLuaInner(scriptId:String, funcName:String, ?args:Array<Dynamic>):Dynamic
    {
        var savedId = currentLuaScriptId;
        var result:Dynamic = null;
        try { result = _invokeLua(scriptId, funcName, args); }
        catch (e:Dynamic)
        {
            currentLuaScriptId = savedId;
            throw e;
        }
        currentLuaScriptId = savedId;
        return result;
    }

    function _invokeLua(scriptId:String, funcName:String, ?args:Array<Dynamic>):Dynamic
    {
            currentLuaScriptId = scriptId;
            var rt = luaRuntimes.get(scriptId);
            // Los globals de estado (bpm, curBeat...) se sincronizan siempre en onUpdate y en onCreate/onCreatePost diferidos;
            // en el resto, solo si el script define la función (sincronizar en cada llamada con 200+ scripts da lag).
            if (rt.leatherStyle == -1) rt.leatherStyle = _detectLeatherStyle(rt) ? 1 : 0;
            if (rt.leatherStyle == 1)
            {
                var alias = LEATHER_CALLBACKS.get(funcName);
                if (alias != null && !rt.hasFunction(funcName))
                {
                    if (funcName == "onUpdate" || funcName == "onCreate" || funcName == "onCreatePost") { syncLuaStateGlobals(rt); syncLeatherGlobals(rt); }
                    if (!rt.hasFunction(alias)) { rt.lastReturnValue = null; return null; }
                    if (funcName == "onUpdatePost" || funcName == "onSongStart" || funcName == "onCountdownStarted") syncLeatherGlobals(rt);
                    var la:Array<Dynamic> = (args == null) ? [] : [for (a in args) isPrimitiveSafe(a) ? a : null];
                    if (funcName == "onCreate" && PlayState.SONG != null) la = [PlayState.SONG.song];
                    rt.callFunction(alias, la);
                    return rt.lastReturnValue;
                }
            }
            if (funcName == "onUpdate" || funcName == "onCreate" || funcName == "onCreatePost") syncLuaStateGlobals(rt);
            if (funcName != "onUpdate" && !rt.hasFunction(funcName)) { rt.lastReturnValue = null; return null; }
            else if (SCORE_SYNC_CALLBACKS.indexOf(funcName) != -1) syncLuaScoreGlobals(rt);
            var safeArgs = (args == null) ? [] : [for (a in args) isPrimitiveSafe(a) ? a : null];
            rt.callFunction(funcName, safeArgs);
            return rt.lastReturnValue;
    }

    function _isLeatherScript(scriptId:String):Bool
    {
        var id = (currentLuaScriptId != null) ? currentLuaScriptId : scriptId;
        var rt = luaRuntimes.get(id);
        return rt != null && rt.leatherStyle == 1;
    }

    /**
     * getProperty con la convención Leather/Voiid: "" -> PlayState.<prop>, si no PlayState.<obj>.<prop>.
     * "speed" en Voiid es la velocidad de reproducción (1.0), no la de scroll.
     */
    function _leatherGetProperty(scriptId:String, object:String, prop:String):Dynamic
    {
        if (object == null || object == "")
        {
            if (prop == "speed") return 1.0;
            return getContextual(scriptId, prop);
        }
        return getContextual(scriptId, object + "." + prop);
    }

    function _leatherSetProperty(scriptId:String, object:String, prop:String, value:Dynamic):Void
    {
        if (object == null || object == "")
        {
            if (prop == "speed") return;
            setContextual(scriptId, prop, value);
        }
        else setContextual(scriptId, object + "." + prop, value);
    }

    static final LEATHER_CALLBACKS:Map<String, String> = [
        "onCreate" => "create", "onCreatePost" => "createPost", "onUpdate" => "update", "onUpdatePost" => "updatePost",
        "onStepHit" => "stepHit", "onBeatHit" => "beatHit", "onCountdownStarted" => "start", "onSongStart" => "songStart"
    ];

    function _detectLeatherStyle(rt:chimera.scripts.LuaRuntime):Bool
    {
        for (f in ["onCreate", "onCreatePost", "onUpdate", "onUpdatePost"]) if (rt.hasFunction(f)) return false;
        for (f in ["create", "createPost", "update", "updatePost", "songStart"]) if (rt.hasFunction(f)) { trace('[HScriptManager] Script Leather/Voiid detectado: ${rt.scriptId}'); return true; }
        return false;
    }

    /** Globals exclusivos de la convención Leather. Solo scripts detectados como Leather:
     *  "downscroll" (1/0) y "crochet" (stepCrochet) chocan con Psych. */
    function syncLeatherGlobals(rt:chimera.scripts.LuaRuntime):Void
    {
        var ps = PlayState.instance;
        var cond = chimera.backend.Conductor;
        try
        {
            rt.setGlobalCached("crochet", cond.stepCrochet);
            rt.setGlobalCached("crochetUnscaled", cond.stepCrochet);
            rt.setGlobalCached("downscroll", ClientPrefs.downScroll ? 1 : 0);
            rt.setGlobalCached("downscrollBool", ClientPrefs.downScroll);
            rt.setGlobalCached("songBpm", cond.bpm);
            rt.setGlobalCached("modcharts", true);
            rt.setGlobalCached("mechanics", true);
            rt.setGlobalCached("opponentPlay", false);
            rt.setGlobalCached("noDeath", false);
            rt.setGlobalCached("bloomSetting", 1.0);
            rt.setGlobalCached("shaders", ClientPrefs.shadersEnabled);
            rt.setGlobalCached("flashing", ClientPrefs.gameplaySettings.get("flashingLights") != false);
            rt.setGlobalCached("fpsCap", ClientPrefs.framerate);
            rt.setGlobalCached("characterPlayingAs", 0);
            rt.setGlobalCached("inReplay", false);
            rt.setGlobalCached("mobile", false);
            rt.setGlobalCached("curStage", PlayState.curStage);
            rt.setGlobalCached("windowWidth", openfl.Lib.application.window.width);
            rt.setGlobalCached("windowHeight", openfl.Lib.application.window.height);
            if (PlayState.SONG != null)
            {
                rt.setGlobalCached("songLower", PlayState.SONG.song.toLowerCase());
                rt.setGlobalCached("scrollspeed", ClientPrefs.getGameplaySetting("scrollspeed", 1.0) * PlayState.SONG.speed);
                rt.setGlobalCached("player1", PlayState.SONG.player1);
                rt.setGlobalCached("player2", PlayState.SONG.player2);
            }
            if (ps == null) return;
            rt.setGlobalCached("keyCount", ps.keyCount);
            rt.setGlobalCached("playerKeyCount", ps.keyCount);
            rt.setGlobalCached("bot", ps.cpuControlled);
            rt.setGlobalCached("cameraZoom", FlxG.camera.zoom);
            if (ps.camHUD != null)
            {
                rt.setGlobalCached("hudZoom", ps.camHUD.zoom);
                rt.setGlobalCached("camHudAngle", ps.camHUD.angle);
                rt.setGlobalCached("hudWidth", ps.camHUD.width);
                rt.setGlobalCached("hudHeight", ps.camHUD.height);
            }
            rt.setGlobalCached("cameraAngle", FlxG.camera.angle);
            if (PlayState.SONG != null && PlayState.SONG.notes != null && ps.curSection >= 0 && ps.curSection < PlayState.SONG.notes.length)
                rt.setGlobalCached("mustHit", PlayState.SONG.notes[ps.curSection].mustHitSection == true);
            // Voiid fija defaultStrum{i}X/Y/Angle una sola vez, tras generar los strums.
            if (!rt.leatherStrumsSet && ps.strumLineNotes != null && ps.strumLineNotes.length > 0)
            {
                rt.leatherStrumsSet = true;
                var i = 0;
                for (m in ps.strumLineNotes.members)
                {
                    if (m == null) continue;
                    rt.setGlobal("defaultStrum" + i + "X", m.x);
                    rt.setGlobal("defaultStrum" + i + "Y", m.y);
                    rt.setGlobal("defaultStrum" + i + "Angle", m.angle);
                    if (i == 0) rt.setGlobal("strumLineY", m.y);
                    i++;
                }
            }
        }
        catch (e:Dynamic) { trace('[HScriptManager] syncLeatherGlobals error (${rt.scriptId}): $e'); }
    }

    // Scripts .hx estilo Codename (create/postCreate/update/beatHit..., sin callbacks on* de Psych): se traducen
    // los nombres de callback; los de beat/step/measure reciben el número.
    static final CODENAME_CALLBACKS:Map<String, String> = [
        "onCreate" => "create", "onCreatePost" => "postCreate", "onUpdate" => "update", "onUpdatePost" => "postUpdate",
        "onBeatHit" => "beatHit", "onStepHit" => "stepHit", "onSectionHit" => "measureHit", "onDestroy" => "destroy",
        "onSongStart" => "onSongStart", "onCountdownTick" => "countdown"
    ];
    var _codenameStyle:Map<String, Bool> = new Map();

    function _detectCodenameStyle(scriptId:String, interp:Interp):Void
    {
        _codenameStyle.remove(scriptId);
        if (interp == null) return;
        var v = interp.variables;
        for (psych in ["onCreate", "onCreatePost", "onUpdate", "onUpdatePost", "onBeatHit", "onStepHit", "onEvent", "goodNoteHit", "opponentNoteHit", "onSongStart"])
            if (v.exists(psych) && Reflect.isFunction(v.get(psych))) return;
        for (cn in ["create", "postCreate", "update", "postUpdate", "beatHit", "stepHit"])
            if (v.exists(cn) && Reflect.isFunction(v.get(cn)))
            {
                _codenameStyle.set(scriptId, true);
                trace('[HScriptManager] $scriptId: script estilo Codename (create/update/beatHit...) -> callbacks traducidos');
                return;
            }
    }

    function _callHxInner(scriptId:String, funcName:String, ?args:Array<Dynamic>):Dynamic
    {
        if (_codenameDetached.exists(scriptId)) return null;
        var interp = scripts.get(scriptId);
        if (_codenamePackOf.exists(scriptId))
        {
            var r = _callCodenameTranslated(scriptId, funcName, args);
            if (r != NOT_HANDLED) return r;
        }
        if (_codenameStyle.exists(scriptId) && CODENAME_CALLBACKS.exists(funcName) && !interp.variables.exists(funcName))
        {
            var cn = CODENAME_CALLBACKS.get(funcName);
            var ps = PlayState.instance;
            var cnArgs:Array<Dynamic> = args;
            if (ps != null)
                switch (cn)
                {
                    case "beatHit": cnArgs = [ps.curBeat];
                    case "stepHit": cnArgs = [ps.curStep];
                    case "measureHit": cnArgs = [ps.curSection];
                    default:
                }
            if (interp.variables.exists(cn)) { funcName = cn; args = cnArgs; }
        }
        try
        {
            if (!interp.variables.exists(funcName)) return null;
            syncHScriptVars(interp);
            var fn = interp.variables.get(funcName);
            if (fn == null) return null;
            if (args == null) args = [];

            try { return Reflect.callMethod(null, fn, args); }
            catch(eArgs:Dynamic)
            {
                var msg = Std.string(eArgs);
                if (msg.indexOf("Invalid number of parameters") != -1)
                {
                    var expected = -1;
                    var ereg = new EReg("required (\\d+)", "");
                    if (ereg.match(msg)) expected = Std.parseInt(ereg.matched(1));
                    if (expected >= 0)
                    {
                        var adj = args.copy();
                        while (adj.length < expected) adj.push(null);
                        if (adj.length > expected) adj = adj.slice(0, expected);
                        return Reflect.callMethod(null, fn, adj);
                    }
                }
                throw eArgs;
            }
        }
        catch(e:Dynamic)
        {
            trace('[HScriptManager] Error llamando $funcName en $scriptId: $e');
            return null;
        }
    }

    static final NOT_HANDLED:Dynamic = {};

    /**
     * Callbacks de Psych -> eventos de Codename. onEvent de Psych (name, v1, v2) no se entrega: estos scripts reciben
     * los eventos originales del chart (CnScriptPack.updateEvents, con params tipados).
     */
    static final CN_EVENT_CALLBACKS = ["onNoteHit", "onPlayerHit", "onDadHit", "onPlayerMiss", "onNoteCreation", "onStrumCreation",
        "onPostStrumCreation", "onCountdown", "onPostCountdown", "onCameraMove", "onGamePause", "onInputUpdate", "onStartCountdown",
        "onPreGenerateStrums", "onPostGenerateStrums", "onRatingUpdate", "onGameOver", "onPostGameOver", "onSongEnd",
        "onPostNoteCreation", "onPostNoteHit", "onNoteDelete", "onSubstateOpen", "onSubstateClose", "draw", "postDraw"];

    function _callCodenameTranslated(scriptId:String, funcName:String, args:Array<Dynamic>):Dynamic
    {
        if (CN_EVENT_CALLBACKS.contains(funcName))
        {
            if (args != null && args.length == 1 && Std.isOfType(args[0], chimera.codename.CnEvent)) return callCodenameRaw(scriptId, funcName, args);
            return null;
        }
        switch (funcName)
        {
            case "onEvent":
                if (args != null && args.length == 1 && Std.isOfType(args[0], chimera.codename.CnEvent))
                    return callCodenameRaw(scriptId, "onEvent", args);
                return null;
            case "goodNoteHit" | "opponentNoteHit" | "noteMiss" | "noteMissPress" | "goodNoteHitPre" | "opponentNoteHitPre":
                // PlayState los entrega como eventos de Codename (CnScriptPack.noteHitEvent/noteMissEvent)
                return null;
            case "onSongStart":
                callCodenameRaw(scriptId, "onSongStart", []);
                callCodenameRaw(scriptId, "onStartSong", []);
                return null;
            case "onEndSong":
                return callCodenameRaw(scriptId, "onSongEnd", []);
        }
        return NOT_HANDLED;
    }

    function _codenameNoteEvent(args:Array<Dynamic>, player:Bool):chimera.codename.CnEvent
    {
        var note:Note = null;
        if (args != null && args.length > 0 && Std.isOfType(args[0], Note)) note = cast args[0];
        else if (currentNote != null && Std.isOfType(currentNote, Note)) note = cast currentNote;
        if (note == null) return null;
        var line = chimera.codename.CnGame.strumLineForNote(note);
        var ps = PlayState.instance;
        var chars:Array<Dynamic> = [];
        if (ps != null) chars = [note.gfNote ? ps.gf : (note.mustPress ? ps.boyfriend : ps.dad)];
        var ev = new chimera.codename.CnEvent({
            note: note, noteType: note.noteType, direction: note.noteData, player: note.mustPress,
            strumLineID: line != null ? line.ID : (note.mustPress ? 1 : 0), characters: chars,
            animSuffix: note.animSuffix, healthGain: 0.023, showSplash: note.mustPress && !note.isSustainNote,
            ratingPrefix: "", forceAnim: true, unmuteVocals: true, deleteNote: !note.isSustainNote,
            accuracy: 1, countAsCombo: true, misses: true, stunned: false, ghostMiss: false
        });
        return ev;
    }

    public function callAll(funcName:String, ?args:Array<Dynamic>):Void
    {
        for (id in getActiveScriptsShared().copy())
            if (scripts.exists(id))
                try { callHx(id, funcName, args); }
                catch (e:Dynamic) { trace('[HScriptManager] Error en $funcName (HScript, $id): $e'); }
    }

    public function set(scriptId:String, variable:String, value:Dynamic):Void
    {
        if (scripts.exists(scriptId))
        {
            scripts.get(scriptId).variables.set(variable, value);
        }
        // Objetos (Note, Character...) van al contexto que resuelve getProperty de Lua; primitivos, a scriptGlobals.
        if (!isPrimitiveSafe(value) && value != null)
            scriptContext.set(scriptId + ":" + variable, value);
        else if (scriptGlobals.exists(scriptId))
            scriptGlobals.get(scriptId).set(variable, value);
    }

    public function get(scriptId:String, variable:String):Dynamic
    {
        if (scripts.exists(scriptId)) return scripts.get(scriptId).variables.get(variable);
        if (scriptContext.exists(scriptId + ":" + variable)) return scriptContext.get(scriptId + ":" + variable);
        if (scriptGlobals.exists(scriptId)) return scriptGlobals.get(scriptId).get(variable);
        return null;
    }

    /**
     * Vía rápida para "tag.campo" / "tag.scale.x" de sprites Lua (mods que mueven cientos por frame): sin reflexión
     * ni los casos especiales de getContextual/setContextual. Campos fuera de la lista siguen el camino normal.
     */
    inline function _fastSpr(parts:Array<String>):FlxSprite
        return (PlayState.instance != null && (parts.length == 2 || (parts.length == 3 && parts[1] == "scale")))
            ? PlayState.instance.getLuaSprite(parts[0]) : null;

    function _fastGet(spr:FlxSprite, parts:Array<String>):Dynamic
    {
        if (parts.length == 3) return switch (parts[2]) { case "x": spr.scale.x; case "y": spr.scale.y; default: _FAST_MISS; };
        return switch (parts[1])
        {
            case "x": spr.x;
            case "y": spr.y;
            case "alpha": spr.alpha;
            case "angle": spr.angle;
            case "visible": spr.visible;
            case "width": spr.width;
            case "height": spr.height;
            default: _FAST_MISS;
        };
    }

    function _fastSet(spr:FlxSprite, parts:Array<String>, value:Dynamic):Bool
    {
        if (parts.length == 3)
        {
            if (!Std.isOfType(value, Float)) return false;
            var v:Float = value;
            switch (parts[2]) { case "x": spr.scale.x = v; case "y": spr.scale.y = v; default: return false; }
            return true;
        }
        if (parts[1] == "visible")
        {
            if (!Std.isOfType(value, Bool)) return false;
            spr.visible = value;
            return true;
        }
        if (!Std.isOfType(value, Float)) return false;
        var f:Float = value;
        switch (parts[1])
        {
            case "x": spr.x = f;
            case "y": spr.y = f;
            case "alpha": spr.alpha = f;
            case "angle": spr.angle = f;
            default: return false;
        }
        return true;
    }
    static final _FAST_MISS:Dynamic = {};

    public function getContextual(scriptId:String, variable:String):Dynamic
    {
        if (variable == null) return null;
        variable = _hudAlias(variable);
        var parts = cachedSplit(variable);
        var fs = _fastSpr(parts);
        if (fs != null)
        {
            var fv:Dynamic = _fastGet(fs, parts);
            if (fv != _FAST_MISS) return fv;
        }
        var root = parts[0];

        // health aquí es solo el lerp hacia targetHealth (el que usa checkDeath); Psych expone el valor directo.
        if (root == "health" && parts.length == 1 && PlayState.instance != null) return PlayState.instance.targetHealth;
        if (root == "healthGain") return chimera.backend.ClientPrefs.getGameplaySetting("healthgain", 1.0);
        if (root == "healthLoss") return chimera.backend.ClientPrefs.getGameplaySetting("healthloss", 1.0);

        // Psych: singAnimations es un array fijo con los 4 nombres de dirección (singLEFT...); no depende del personaje.
        if (root == "singAnimations" || _stepPropFieldName(root) == "singAnimations")
        {
            var singAnims = ["singLEFT", "singDOWN", "singUP", "singRIGHT"];
            if (root == "singAnimations" && parts.length == 1) return singAnims;
            // getProperty('singAnimations[0]'): el split es por ".", así que root trae los corchetes pegados.
            var br:Int = root.indexOf("[");
            if (br == -1) return singAnims;
            var closeIdx:Int = root.indexOf("]", br);
            var idx:Null<Int> = (closeIdx != -1) ? Std.parseInt(root.substring(br + 1, closeIdx)) : null;
            return (idx != null && idx >= 0 && idx < singAnims.length) ? singAnims[idx] : null;
        }

        var rootField = _stepPropFieldName(root);

        var luaSpr = _getSpr(rootField);
        if (luaSpr != null)
        {
            // luaSpr ya es el objeto que nombra root: no se vuelve a resolver root sobre él.
            // _stepProp solo se usa si root trae su propio corchete ("tag[0]").
            var current:Dynamic = luaSpr;
            var rootBr:Int = root.indexOf("[");
            if (rootBr != -1) current = _stepProp(luaSpr, root.substr(rootBr));
            for (i in 1...parts.length)
            {
                if (current == null) return null;
                current = _stepProp(current, parts[i]);
            }
            return current;
        }

        // Psych (LuaUtils.getVarInArray/getObjectDirectly) busca también en las variables globales (setVar, createInstance).
        if (PlayState.instance != null && PlayState.instance.variables.exists(rootField))
        {
            var vCur:Dynamic = PlayState.instance.variables.get(rootField);
            var vBr:Int = root.indexOf("[");
            if (vBr != -1) vCur = _stepProp(vCur, root.substr(vBr));
            for (i in 1...parts.length)
            {
                if (vCur == null) return null;
                vCur = _stepProp(vCur, parts[i]);
            }
            return vCur;
        }

        var ctxKey = scriptId + ":" + rootField;
        var ctxCurrent:Dynamic = scriptContext.exists(ctxKey) ? scriptContext.get(ctxKey) : null;
        if (ctxCurrent == null) return getNestedProperty(variable, PlayState.instance);
        // ctxCurrent ya es el valor de la variable que nombra root; _stepProp solo si root trae su propio corchete.
        var current:Dynamic = ctxCurrent;
        var ctxRootBr:Int = root.indexOf("[");
        if (ctxRootBr != -1) current = _stepProp(ctxCurrent, root.substr(ctxRootBr));
        for (i in 1...parts.length)
        {
            if (current == null) return null;
            current = _stepProp(current, parts[i]);
        }
        return current;
    }

    // Caché de split(".") por string de variable: el mismo tag se repite frame tras frame
    // (stages con 300+ sprites reciclados y varios setProperty por frame).
    static var _splitCache:Map<String, Array<String>> = new Map();
    static var _splitCacheCount:Int = 0;

    // Los avisos repetitivos de scripts se emiten una vez por script/función/objeto: trace() sincroniza stdout y da tirones.
    static var _warnedOnce:Map<String, Bool> = new Map();

    static function _warnOnce(key:String, msg:String):Void
    {
        if (_warnedOnce.exists(key)) return;
        _warnedOnce.set(key, true);
        trace(msg + ' (repeticiones silenciadas)');
    }

    public static function resetWarnOnce():Void
    {
        _warnedOnce = new Map();
    }
    static inline function cachedSplit(variable:String):Array<String>
    {
        var cached = _splitCache.get(variable);
        if (cached != null) return cached;
        var parts = variable.split(".");
        // Tope: los tags con número creciente ("psychicTrailBF123.alpha") llenan la caché sin límite.
        if (++_splitCacheCount > 4096) { _splitCache = new Map(); _splitCacheCount = 0; }
        _splitCache.set(variable, parts);
        return parts;
    }

    static function _resolveAnimateAtlasDir(path:String, modDir:String, requireDefaultAnimation:Bool = true):String
    {
        if (path == null || StringTools.trim(path).length == 0) return null;
        var imageKey = StringTools.startsWith(path, 'images/') ? path.substr(7) : path;
        var candidates = [path, Paths.modFolderPath('images/' + imageKey, modDir), Paths.modFolderPath(imageKey, modDir),
            'assets/images/' + imageKey, 'assets/shared/images/' + imageKey];
        for (candidate in candidates)
        {
            if (candidate == null || !FileSystem.isDirectory(candidate)) continue;
            if (!requireDefaultAnimation || FileSystem.exists(candidate + '/Animation.json')) return candidate;
        }
        return null;
    }

    static function _resolveAnimateJsonPath(path:String, modDir:String, atlasDir:String):String
    {
        if (path == null || StringTools.trim(path).length == 0) return null;
        var candidates = [path, Paths.modFolderPath(path, modDir), atlasDir + '/' + path,
            Paths.modFolderPath('images/' + path, modDir), 'assets/images/' + path, 'assets/shared/images/' + path];
        for (candidate in candidates)
            if (candidate != null && FileSystem.exists(candidate) && !FileSystem.isDirectory(candidate)) return candidate;
        return null;
    }

    /** Atlas de Adobe Animate (Animation.json + spritemap[N].json/png) leído con sys desde mods/. */
    public static function _loadAnimateAtlasSys(x:Float, y:Float, dir:String):flxanimate.FlxAnimate
    {
        var built = _buildAnimateFramesSys(dir);
        if (built == null) return null;
        try
        {
            var spr = new flxanimate.FlxAnimate(x, y);
            spr.loadSeparateAtlas(built.anim, built.frames);
            return spr;
        }
        catch (e:Dynamic)
        {
            trace('[HScriptManager] Error cargando atlas Animate "' + dir + '": ' + e);
            return null;
        }
    }

    public static function _buildAnimateFramesSys(dir:String, ?spriteJsonPath:String, ?animationJsonPath:String):{anim:String, frames:flxanimate.frames.FlxAnimateFrames}
    {
        try
        {
            var animPath = animationJsonPath != null ? animationJsonPath : dir + '/Animation.json';
            var animTxt:String = File.getContent(animPath);
            if (animTxt == null || animTxt.length == 0) return null;
            animTxt = animTxt.split(String.fromCharCode(0xFEFF)).join("");
            var frames = new flxanimate.frames.FlxAnimateFrames();
            var maps:Array<String> = [];
            if (spriteJsonPath != null)
                maps.push(spriteJsonPath);
            else
            {
                if (FileSystem.exists(dir + '/spritemap.json')) maps.push(dir + '/spritemap.json');
                var i = 1;
                while (FileSystem.exists(dir + '/spritemap' + i + '.json')) { maps.push(dir + '/spritemap' + i + '.json'); i++; }
            }
            var added = 0;
            for (m in maps)
            {
                var j:Dynamic = haxe.Json.parse(File.getContent(m).split(String.fromCharCode(0xFEFF)).join(""));
                if (j == null || j.meta == null || j.ATLAS == null) continue;
                var imageName = Std.string(j.meta.image);
                var imgPath = imageName;
                if (!FileSystem.exists(imgPath)) imgPath = haxe.io.Path.directory(m) + '/' + imageName;
                if (!FileSystem.exists(imgPath) && dir != null) imgPath = dir + '/' + imageName;
                // Los ports móviles de V-Slice traen el spritemap en .astc en vez de .png.
                if (!FileSystem.exists(imgPath) && FileSystem.exists(haxe.io.Path.withoutExtension(imgPath) + '.astc'))
                    imgPath = haxe.io.Path.withoutExtension(imgPath) + '.astc';
                if (!FileSystem.exists(imgPath)) continue;
                var bmp = StringTools.endsWith(imgPath.toLowerCase(), '.astc') ? chimera.backend.AstcDecoder.loadBitmap(imgPath) : openfl.display.BitmapData.fromFile(imgPath);
                if (bmp == null) continue;
                var graphic = flixel.graphics.FlxGraphic.fromBitmapData(bmp, false, imgPath);
                var atlas = new flixel.graphics.frames.FlxAtlasFrames(graphic);
                var sprites:Array<Dynamic> = j.ATLAS.SPRITES;
                for (sp in sprites)
                {
                    var l:Dynamic = sp.SPRITE;
                    var rotated:Bool = (l.rotated == true);
                    var rect = flixel.math.FlxRect.get(l.x, l.y, l.w, l.h);
                    if (rotated) rect.setSize(rect.height, rect.width);
                    flxanimate.frames.FlxAnimateFrames.sliceFrame(Std.string(l.name), rotated, rect, atlas);
                }
                frames.addAtlas(atlas);
                added++;
            }
            if (added == 0) { trace('[HScriptManager] Atlas Animate sin spritemap válido: ' + dir); return null; }
            return {anim: animTxt, frames: frames};
        }
        catch (e:Dynamic)
        {
            trace('[HScriptManager] Error cargando atlas Animate "' + dir + '": ' + e);
            return null;
        }
    }

    /** Resuelve el "actor" de la API Leather/Voiid: sprite Lua, personaje, índice de strum o campo de PlayState. */
    function _voiidActor(id:Dynamic):Dynamic
    {
        var ps = PlayState.instance;
        if (ps == null || id == null) return null;
        var sid = Std.string(id);
        var spr = ps.getLuaSprite(sid);
        if (spr != null) return spr;
        switch (sid.toLowerCase())
        {
            case "boyfriend" | "bf": return ps.boyfriend;
            case "dad" | "opponent": return ps.dad;
            case "girlfriend" | "gf": return ps.gf;
            case "camgame" | "game": return ps.camGame;
            case "camhud" | "hud": return ps.camHUD;
        }
        var idx = Std.parseInt(sid);
        if (idx != null && ps.strumLineNotes != null)
            return (idx >= 0 && idx < ps.strumLineNotes.length) ? ps.strumLineNotes.members[idx] : null;
        try { return Reflect.getProperty(ps, sid); } catch (e:Dynamic) { return null; }
    }

    static function _voiidNote(id:Int):chimera.objects.Note
    {
        var ps = PlayState.instance;
        if (ps == null || ps.notes == null || id < 0 || id >= ps.notes.members.length) return null;
        return ps.notes.members[id];
    }

    static var _easeCache:Map<String, Float->Float> = null;
    /** Voiid getEase: nombre de FlxEase sin distinguir mayúsculas; desconocido -> linear. */
    static function _voiidEase(name:String):Float->Float
    {
        if (name == null || name.length == 0) return FlxEase.linear;
        if (_easeCache == null)
        {
            _easeCache = new Map();
            for (f in Type.getClassFields(FlxEase))
            {
                var fn:Dynamic = Reflect.field(FlxEase, f);
                if (Reflect.isFunction(fn)) _easeCache.set(f.toLowerCase(), cast fn);
            }
        }
        var e = _easeCache.get(name.toLowerCase());
        return (e != null) ? e : FlxEase.linear;
    }

    static var _psFieldCache:Map<String, Bool> = null;

    /**
     * Asigna un campo existente de PlayState (o PlayState.variables) como Psych, con coerción de strings
     * numéricos/booleanos (Lua suele pasar value1/value2 de eventos como string).
     */
    function _setPlayStateFieldPsych(field:String, value:Dynamic):Bool
    {
        var ps = PlayState.instance;
        if (ps == null || field == null || field.length == 0) return false;
        if (ps.variables != null && ps.variables.exists(field)) { ps.variables.set(field, value); return true; }
        if (_psFieldCache == null)
        {
            _psFieldCache = new Map();
            for (f in Type.getInstanceFields(Type.getClass(ps))) _psFieldCache.set(f, true);
        }
        if (!_psFieldCache.exists(field)) return false;
        try
        {
            var cur:Dynamic = Reflect.getProperty(ps, field);
            var v:Dynamic = value;
            if (Std.isOfType(v, String) && cur != null)
            {
                var str:String = StringTools.trim(cast v);
                if (Std.isOfType(cur, Bool)) v = (str.toLowerCase() == "true");
                else if (Std.isOfType(cur, Int) || Std.isOfType(cur, Float))
                {
                    var f = Std.parseFloat(str);
                    if (Math.isNaN(f)) return true;
                    v = f;
                }
            }
            if (Reflect.isFunction(cur)) return false;
            Reflect.setProperty(ps, field, v);
            return true;
        }
        catch (e:Dynamic) { trace('[HScriptManager] setProperty("$field") en PlayState: $e'); return true; }
    }

    // Un texto reescrito en cada frame regenera TextField -> BitmapData -> textura: cada FlxText se regenera a 30 Hz
    // como máximo; el último valor pedido se aplica en flushPendingTexts (desde PlayState.update).
    static inline var TEXT_MIN_INTERVAL:Float = 1 / 30;
    static var _textLastSet:haxe.ds.ObjectMap<flixel.text.FlxText, Float> = new haxe.ds.ObjectMap();
    static var _textPending:haxe.ds.ObjectMap<flixel.text.FlxText, String> = new haxe.ds.ObjectMap();
    static var _textPendingCount:Int = 0;

    public static function setTextThrottled(t:flixel.text.FlxText, str:String):Void
    {
        if (t.text == str) { if (_textPending.remove(t)) _textPendingCount--; return; }
        var now:Float = haxe.Timer.stamp();
        var last:Null<Float> = _textLastSet.get(t);
        if (last != null && now - last < TEXT_MIN_INTERVAL)
        {
            if (!_textPending.exists(t)) _textPendingCount++;
            _textPending.set(t, str);
            return;
        }
        t.text = str;
        _textLastSet.set(t, now);
        if (_textPending.remove(t)) _textPendingCount--;
    }

    public static function flushPendingTexts():Void
    {
        if (_textPendingCount <= 0) return;
        var now:Float = haxe.Timer.stamp();
        for (t in [for (k in _textPending.keys()) k])
        {
            var last:Null<Float> = _textLastSet.get(t);
            if (last != null && now - last < TEXT_MIN_INTERVAL) continue;
            var str = _textPending.get(t);
            _textPending.remove(t);
            _textPendingCount--;
            if (t.exists && str != null) { t.text = str; _textLastSet.set(t, now); }
        }
    }

    public static function resetTextThrottle():Void
    {
        _textLastSet = new haxe.ds.ObjectMap();
        _textPending = new haxe.ds.ObjectMap();
        _textPendingCount = 0;
    }

    public static var allowScriptPrecache:Bool = false;
    public static var allowScriptAudioResync:Bool = false;
    static var _limitWarned:Map<String, Bool> = new Map();
    static function _limitNote(sid:String, what:String):Void
    {
        var k = sid + "|" + what;
        if (_limitWarned.exists(k)) return;
        _limitWarned.set(k, true);
        trace('[HScriptManager] Limitador: "$what" ignorado en $sid (lo maneja el engine).');
    }
    static function _isSongClockPath(path:String):Bool
    {
        if (path == null) return false;
        var p = StringTools.replace(path, "data.", "");
        return p == "vocals.time" || p == "inst.time" || p == "opponentVocals.time" || p == "vocals.pitch"
            || p == "FlxG.sound.music.time" || p == "songPosition" || p == "Conductor.songPosition";
    }

    public function setContextual(scriptId:String, variable:String, value:Dynamic):Void
    {
        if (!allowScriptAudioResync && _isSongClockPath(variable) && PlayState.instance != null)
        {
            _limitNote(scriptId, "setProperty('" + variable + "')");
            return;
        }
        if (variable == null) return;
        variable = _hudAlias(variable);
        var parts = cachedSplit(variable);
        var fs = _fastSpr(parts);
        if (fs != null && _fastSet(fs, parts, value)) return;
        var root = parts[0];

        if (parts.length > 1 && PlayState.instance != null && _getSpr(_stepPropFieldName(root)) == null
            && PlayState.instance.variables.exists(_stepPropFieldName(root)))
        {
            var vObj:Dynamic = PlayState.instance.variables.get(_stepPropFieldName(root));
            var vBr:Int = root.indexOf("[");
            if (vBr != -1) vObj = _stepProp(vObj, root.substr(vBr));
            if (vObj != null) setNestedProperty(variable.substr(variable.indexOf(".") + 1), value, vObj);
            return;
        }

        // Ajustes globales de gameplay (downscroll...): como en Psych no son por script; se escriben en ClientPrefs
        // y gana el último script que los cambia.
        if (parts.length == 1)
        {
            switch (root)
            {
                case "health":
                    // Psych: setProperty('health', x) es inmediato; sin fijar también targetHealth, el lerp lo revierte.
                    if (PlayState.instance != null)
                    {
                        var hv = Std.parseFloat(Std.string(value));
                        if (!Math.isNaN(hv)) { PlayState.instance.targetHealth = hv; PlayState.instance.health = hv; }
                    }
                    return;
                case "downscroll":
                    chimera.backend.ClientPrefs.rememberScriptOverride("downScroll");
                    chimera.backend.ClientPrefs.downScroll = (value == true || value == "true");
                    return;
                case "botplay":
                    if (PlayState.instance != null) PlayState.instance.cpuControlled = (value == true || value == "true");
                    return;
                case "practice":
                    PlayState.practiceMode = (value == true || value == "true");
                    return;
                case "healthGain":
                    chimera.backend.ClientPrefs.setGameplaySetting("healthgain", Std.parseFloat(Std.string(value)));
                    return;
                case "healthLoss":
                    chimera.backend.ClientPrefs.setGameplaySetting("healthloss", Std.parseFloat(Std.string(value)));
                    return;
            }
        }

        var rootField = _stepPropFieldName(root);
        var rootHasIndex = root.indexOf("[") != -1;
        var restPath = parts.slice(1).join(".");

        if (parts.length > 1)
        {
            var luaSpr = _getSpr(rootField);
            if (luaSpr != null)
            {
                // luaSpr ya es el objeto que nombra root; _stepProp solo si root trae su propio corchete ("tag[0]").
                var luaCurrent:Dynamic = luaSpr;
                var rootBr:Int = root.indexOf("[");
                if (rootBr != -1) luaCurrent = _stepProp(luaSpr, root.substr(rootBr));
                if (_isProtectedHudTag(rootField) && _isBlockedHudFieldPath(restPath))
                {
                    trace('[HScript:$scriptId] setProperty: bloqueado -- "$rootField.$restPath" es posición/escala protegida del HUD nativo (solo textura/alpha/angle).');
                    return;
                }
                setNestedProperty(restPath, value, luaCurrent);
                return;
            }
        }

        var ctxKey = scriptId + ":" + rootField;
        if (parts.length == 1 && !rootHasIndex)
        {
            // Psych: setProperty('campo', v) de un solo segmento -> LuaUtils.setVarInArray(PlayState): primero
            // PlayState.variables, si no el campo de PlayState (defaultCamZoom, camZooming, cameraSpeed...).
            if (_setPlayStateFieldPsych(rootField, value)) return;
            scriptContext.set(ctxKey, value);
            // Se espeja en scriptGlobals para que getVar vea lo que guardó setProperty (patrón setOnLuas:
            // setProperty('x', {...}) y luego runHaxeCode con getVar('x')).
            if (scriptGlobals.exists(scriptId)) scriptGlobals.get(scriptId).set(rootField, value);
            return;
        }
        var ctxCurrent:Dynamic = scriptContext.exists(ctxKey) ? scriptContext.get(ctxKey) : null;
        if (ctxCurrent == null) { setNestedProperty(variable, value, PlayState.instance); return; }
        if (parts.length == 1)
        {
            // root es la variable de contexto completa y trae su propio índice ("campo[i]"): se escribe el elemento del array directo.
            var br0 = root.indexOf("[");
            var closeIdx0 = root.indexOf("]", br0);
            var idx0:Null<Int> = (closeIdx0 != -1) ? Std.parseInt(root.substring(br0 + 1, closeIdx0)) : null;
            if (idx0 != null && Std.isOfType(ctxCurrent, Array))
            {
                var arr0:Array<Dynamic> = cast ctxCurrent;
                if (idx0 >= 0 && idx0 < arr0.length) arr0[idx0] = value;
            }
            return;
        }
        // ctxCurrent ya es el valor de la variable nombrada por root (objeto o array de scriptContext);
        // no se vuelve a buscar un campo "root" dentro de él.
        var ctxBase:Dynamic = ctxCurrent;
        var ctxRootBr:Int = root.indexOf("[");
        if (ctxRootBr != -1) ctxBase = _stepProp(ctxCurrent, root.substr(ctxRootBr));
        setNestedProperty(restPath, value, ctxBase);
    }

    public function isActive(scriptId:String):Bool return scripts.exists(scriptId) || luaRuntimes.exists(scriptId) || fallbackNoteTypes.exists(scriptId);

    public function isLuaScript(scriptId:String):Bool return luaRuntimes.exists(scriptId);

    // Lista compartida de solo lectura para los pases por frame. Se invalida en cada alta/baja de script y nunca se
    // modifica en sitio: iterarla mientras un callback carga/descarga scripts es seguro.
    static var _activeScriptsCache:Array<String> = null;

    public function getActiveScriptsShared():Array<String>
    {
        if (_activeScriptsCache == null) _activeScriptsCache = getActiveScripts();
        return _activeScriptsCache;
    }

    public function getActiveScripts():Array<String>
    {
        var keys:Array<String> = [];
        for (key in scriptLoadOrder)
            if ((scripts.exists(key) || luaRuntimes.exists(key) || fallbackNoteTypes.exists(key)) && !keys.contains(key)) keys.push(key);
        // Recupera entradas antiguas o registradas por una ruta secundaria sin volver al orden hash.
        for (key in scripts.keys()) if (!keys.contains(key)) keys.push(key);
        for (key in luaRuntimes.keys()) if (!keys.contains(key)) keys.push(key);
        for (key in fallbackNoteTypes.keys()) if (!keys.contains(key)) keys.push(key);
        return keys;
    }

    public function debugListActiveScripts():String
    {
        var ids:Array<String> = [];
        for (id in getActiveScriptsShared())
        {
            if (scripts.exists(id)) ids.push(id + "(hx)");
            if (luaRuntimes.exists(id)) ids.push(id + "(lua)");
            if (fallbackNoteTypes.exists(id)) ids.push(id + "(fallback)");
        }
        return ids.join(", ");
    }

    public function setOnAllScripts(variable:String, value:Dynamic):Void
    {
        for (id in scripts.keys()) set(id, variable, value);
        for (id in luaRuntimes.keys())
        {
            var v = sanitizeForLua(value);
            luaRuntimes.get(id).setGlobal(variable, v);
        }
    }

    /**
     * setOnScripts con filtro (Psych PlayState.setOnLuas/setOnHScript/setOnScripts + exclusions).
     * mode: 0 = todos, 1 = solo Lua, 2 = solo HScript. exclusions: ids o rutas (sufijo, sin mayúsculas).
     */
    public function setOnScriptsFiltered(variable:String, value:Dynamic, mode:Int, ?exclusions:Array<String>):Void
    {
        var excl:Array<String> = [];
        if (exclusions != null)
            for (e in exclusions) if (e != null && e.length > 0) excl.push(e.replace("\\", "/").toLowerCase());
        function excluded(id:String):Bool
        {
            if (excl.length == 0) return false;
            var lid:String = id.toLowerCase();
            var p:String = scriptPaths.get(id);
            var norm:String = (p == null) ? null : p.replace("\\", "/").toLowerCase();
            for (e in excl)
            {
                if (e == lid) return true;
                if (norm != null && (norm == e || StringTools.endsWith(norm, "/" + e))) return true;
            }
            return false;
        }
        if (mode != 1)
            for (id in scripts.keys()) if (!excluded(id)) set(id, variable, value);
        if (mode != 2)
        {
            var v = sanitizeForLua(value);
            for (id in luaRuntimes.keys()) if (!excluded(id)) luaRuntimes.get(id).setGlobal(variable, v);
        }
    }

    /** Devuelve los ids cargados (en orden) para que el llamador pueda diferir onCreate. */
    public function loadAllScriptsFromFolder(folder:String, prefix:String = "", callOnCreate:Bool = true):Array<String>
    {
        var loadedIds:Array<String> = [];
        if (folder == null) return loadedIds;
        if (!folder.endsWith("/") && !folder.endsWith("\\")) folder += "/";
        if (!FileSystem.exists(folder)) return loadedIds;
        try
        {
            var files = FileSystem.readDirectory(folder);
            for (file in files)
            {
                var lowerFile = file.toLowerCase();
                if (lowerFile.endsWith(".lua") || lowerFile.endsWith(".hx"))
                {
                    var name = file.substr(0, file.length - (lowerFile.endsWith(".lua") ? 4 : 3));
                    var id   = prefix + sanitizeScriptId(name);
                    if (!isActive(id))
                    {
                        var ok = loadScript(id, folder + file, callOnCreate);
                        if (!ok) trace('[HScriptManager] No se pudo cargar: ${folder}${file}');
                        else if (isActive(id) && !loadedIds.contains(id)) loadedIds.push(id);
                    }
                }
            }
        }
        catch(e:Dynamic) { trace('[HScriptManager] Error cargando carpeta $folder: $e'); }
        return loadedIds;
    }

    public function addLuaSpriteNow(tag:String, front:Bool):Void
    {
        if (PlayState.instance == null) return;
        if (chimera.backend.ParticleManager.isIntercepted(tag))
        {
            if (chimera.backend.ParticleManager.showIntercepted(tag, front, front ? -1 : lowestCharacterIndex())) return;
            chimera.backend.ParticleManager.forgetIntercepted(tag);
        }
        var spr:FlxSprite = PlayState.instance.getLuaSprite(tag);
        if (spr == null) { trace('[HScriptManager] addLuaSpriteNow: sprite no encontrado "$tag"'); return; }
        // camGame solo como default: no pisa la cámara asignada con setObjectCamera antes de addLuaSprite.
        if (spr.cameras == null || spr.cameras.length == 0)
        {
            if (PlayState.instance.camGame != null) spr.cameras = [cast PlayState.instance.camGame];
        }
        // No se agrega al FlxSpriteGroup del stage: preAdd (flixel 5.7) pisa _cameras y copia scrollFactor.
        // Psych: insert(members.indexOf(getLowestCharacterGroup()), spr) en el estado.
        var ps = PlayState.instance;
        if (ps.members.indexOf(cast spr) != -1) ps.remove(cast spr, true);
        if (ps.stage != null && ps.stage.members.indexOf(cast spr) != -1)
        {
            var keepCams = spr.cameras;
            ps.stage.remove(cast spr, true);
            spr.cameras = keepCams;
        }
        if (!front)
        {
            var lowest:Int = lowestCharacterIndex();
            if (lowest != -1) ps.insert(lowest, cast spr); else ps.add(cast spr);
        }
        else ps.add(cast spr);

        #if debug
        var finalContainer:Dynamic = (!front && PlayState.instance.stage != null) ? PlayState.instance.stage : PlayState.instance;
        var finalIndex = finalContainer.members.indexOf(cast spr);
        trace('[HScriptManager DIAG] addLuaSpriteNow "$tag": width=${spr.width}, height=${spr.height}, x=${spr.x}, y=${spr.y}, alpha=${spr.alpha}, visible=${spr.visible}, front=$front, índice final real=$finalIndex de ${finalContainer.members.length} miembros (${!front && PlayState.instance.stage != null ? "stage" : "PlayState"}), cámaras=${spr.cameras}');
        #end
    }

    /** Índice en members del grupo de personaje más bajo (-1 si no hay): donde Psych inserta con addLuaSprite(tag, false). */
    function lowestCharacterIndex():Int
    {
        var ps = PlayState.instance;
        var lowest:Int = -1;
        if (ps == null) return lowest;
        for (g in [ps.gfGroup, ps.dadGroup, ps.boyfriendGroup])
        {
            if (g == null) continue;
            var gi = ps.members.indexOf(g);
            if (gi != -1 && (lowest == -1 || gi < lowest)) lowest = gi;
        }
        return lowest;
    }

    private function getStrum(note:Int):StrumNote
    {
        if (PlayState.instance == null) return null;
        var kc = PlayState.instance.keyCount;
        if (note < kc)
        {
            var opp = PlayState.instance.opponentStrums;
            return (opp != null && note < opp.length) ? opp.members[note] : null;
        }
        var plrIdx = note - kc;
        var plr = PlayState.instance.playerStrums;
        return (plr != null && plrIdx >= 0 && plrIdx < plr.length) ? plr.members[plrIdx] : null;
    }

    private function setupInterp(interp:Interp, scriptId:String):Void
    {
        registerAPI(function(name:String, value:Dynamic) interp.variables.set(name, value), scriptId, interp);
        registerPredefinedGlobals(function(name, value) interp.variables.set(name, value), scriptId);
        _presetPsychHScript(interp);
    }

    /**
     * Nombres del preset de HScript de Psych 0.7/1.0 disponibles sin import (Character, Note, Alphabet, ...),
     * más add/insert/remove sobre FlxG.state. Solo se agregan si no existen ya.
     */
    function _presetPsychHScript(interp:Interp):Void
    {
        var v = interp.variables;
        var classes:Array<Array<String>> = [
            ["Character", "objects.Character"], ["Note", "objects.Note"], ["StrumNote", "objects.StrumNote"],
            ["Alphabet", "objects.Alphabet"], ["CustomSubstate", "psychlua.CustomSubstate"],
            ["ShaderFilter", "openfl.filters.ShaderFilter"], ["Json", "chimera.scripts.JsonShim"], ["Lambda", "Lambda"],
            ["FlxBasic", "flixel.FlxBasic"], ["FlxObject", "flixel.FlxObject"], ["FlxRuntimeShader", "flixel.addons.display.FlxRuntimeShader"],
            ["CoolUtil", "backend.CoolUtil"], ["Highscore", "backend.Highscore"], ["Song", "backend.Song"],
            ["HealthIcon", "objects.HealthIcon"], ["MusicBeatState", "backend.MusicBeatState"],
            ["MusicBeatSubstate", "backend.MusicBeatSubState"], ["BGSprite", "objects.BGSprite"],
            ["FileSystem", "sys.FileSystem"], ["File", "sys.io.File"] // solo lectura (PsychShims)
        ];
        for (c in classes)
        {
            if (v.exists(c[0])) continue;
            var cls:Dynamic = _psychShimFor(c[1]);
            if (cls == null) cls = resolveClassSafe(c[1]);
            if (cls != null) v.set(c[0], cls);
        }
        if (!v.exists("add"))    v.set("add",    function(obj:Dynamic):Dynamic { return (FlxG.state != null) ? FlxG.state.add(obj) : null; });
        if (!v.exists("insert")) v.set("insert", function(pos:Int, obj:Dynamic):Dynamic { return (FlxG.state != null) ? FlxG.state.insert(pos, obj) : null; });
        if (!v.exists("remove")) v.set("remove", function(obj:Dynamic, ?splice:Bool = false):Dynamic { return (FlxG.state != null) ? FlxG.state.remove(obj, splice) : null; });
        v.set("customSubstate", chimera.substates.CustomSubstate.instance);
        v.set("customSubstateName", chimera.substates.CustomSubstate.name);
    }

    /** Globales predefinidas (valores, no funciones): en Lua requieren setGlobal; registerFunction solo expone funciones. */
    static var _predefSongName:String = null;
    static var _predefSongPath:String = "";

    private function registerPredefinedGlobals(setVar:(String, Dynamic)->Void, scriptId:String):Void
    {
        setVar("version", Main.engineVersion);
        setVar("scriptName", scriptId);
        setVar("modFolder", chimera.backend.ModContext.activeModDir != null ? chimera.backend.ModContext.activeModDir : "");
        setVar("currentModDirectory", chimera.backend.ModContext.activeModDir != null ? chimera.backend.ModContext.activeModDir : "");
        #if windows
        setVar("buildTarget", "windows");
        #elseif mac
        setVar("buildTarget", "mac");
        #elseif linux
        setVar("buildTarget", "linux");
        #else
        setVar("buildTarget", "unknown");
        #end

        var curSongName = (PlayState.SONG != null && PlayState.SONG.song != null) ? PlayState.SONG.song : "";
        if (curSongName != _predefSongName) { _predefSongName = curSongName; _predefSongPath = Song.formatToSongPath(curSongName); }
        setVar("songName", curSongName);
        setVar("songPath", _predefSongPath);
        setVar("loadedSongName", curSongName);
        setVar("loadedSongPath", _predefSongPath);
        setVar("bpm", Conductor.bpm);

        // Constantes de Psych para cancelar desde un callback ("return Function_Stop").
        // Mismos strings que EventSystem.STOP/CONTINUE.
        setVar("Function_Stop", "Function_Stop");
        setVar("Function_Continue", "Function_Continue");
        setVar("Function_StopLua", "Function_StopLua");
        setVar("Function_StopHScript", "Function_StopHScript");
        setVar("Function_StopAll", "Function_StopAll");
    }

    private function registerAPI(set:(String, Dynamic)->Void, scriptId:String, ?interp:Interp):Void
    {
        // Funciones de forks de Psych (PlusEngine, JS Engine, NovaFlare) y video Lua de PlusEngine.
        // Lua comparte un único juego de funciones ("__lua_shared__"): el script que llama sale de currentLuaScriptId.
        try
        {
            chimera.scripts.CompatApiExtra.register(set);
            chimera.scripts.LuaVideoApi.register(set, function() return scriptId == "__lua_shared__" ? currentLuaScriptId : scriptId);
        }
        catch (e:Dynamic) { trace('[HScriptManager] Error registrando CompatApiExtra/LuaVideoApi: $e'); }
        set("FlxG",          FlxG);
        set("FlxSprite",      FlxSprite);
        set("DynSprite",      chimera.scripts.DynSprite);
        set("FlxCamera",      FlxCamera);
        set("FlxTween",       FlxTween);
        set("FlxEase",        FlxEase);
        set("FlxMath",        FlxMath);
        set("FlxTimer",       flixel.util.FlxTimer);
        set("FlxText",        FlxText);
        set("FlxSound",       FlxSound);
        set("FlxSpriteGroup", FlxSpriteGroup);
        set("Paths",          Paths);
        set("ClientPrefs",    ClientPrefs);
        set("LuaUtils",       chimera.scripts.LuaUtils);
        set("PlayState",      PlayState);
        set("Math",           Math);
        set("Std",            Std);
        set("StringTools",    ScriptStringTools); // wrapper con funciones reales: contains/startsWith son inline en StringTools
        set("Reflect",        Reflect);
        set("Type",           Type);
        set("__vsNC",         function(a:Dynamic, b:Dynamic):Dynamic return a != null ? a : b);

        // FlxColor wrapper (scripts can't use abstract statics directly)
        var flxColorWrapper = {
            WHITE:       FlxColor.WHITE,
            BLACK:       FlxColor.BLACK,
            RED:         FlxColor.RED,
            GREEN:       FlxColor.GREEN,
            BLUE:        FlxColor.BLUE,
            YELLOW:      FlxColor.YELLOW,
            CYAN:        FlxColor.CYAN,
            MAGENTA:     FlxColor.MAGENTA,
            ORANGE:      FlxColor.ORANGE,
            PINK:        FlxColor.PINK,
            GRAY:        FlxColor.GRAY,
            TRANSPARENT: FlxColor.TRANSPARENT,
            fromRGB:     function(r:Int, g:Int, b:Int, a:Int = 255):Int { return FlxColor.fromRGB(r, g, b, a); },
            fromHSB:     function(h:Float, s:Float, b:Float, a:Float = 1):Int { return FlxColor.fromHSB(h, s, b, a); },
            fromString:  function(str:String):Int { return FlxColor.fromString(str); },
            interpolate: function(a:Int, b:Int, f:Float = 0.5):Int { return FlxColor.interpolate(a, b, f); }
        };
        set("FlxColor", flxColorWrapper);

        var cond = chimera.backend.Conductor;
        set("Conductor",       cond);
        set("bpm",             cond.bpm);
        set("crochet",         cond.crochet);
        set("stepCrochet",     cond.stepCrochet);
        set("songPosition",    cond.songPosition);
        if (PlayState.SONG != null && PlayState.SONG.speed != null) set("scrollSpeed", PlayState.SONG.speed);

        set("game", PlayState.instance);
        set("addBehindGF",  function(obj:Dynamic) { try { if (PlayState.instance != null && Std.isOfType(obj, flixel.FlxBasic)) PlayState.instance.addBehindGF(cast obj); } catch(e:Dynamic) {} });
        set("addBehindBF",  function(obj:Dynamic) { try { if (PlayState.instance != null && Std.isOfType(obj, flixel.FlxBasic)) PlayState.instance.addBehindBF(cast obj); } catch(e:Dynamic) {} });
        set("addBehindDad", function(obj:Dynamic) { try { if (PlayState.instance != null && Std.isOfType(obj, flixel.FlxBasic)) PlayState.instance.addBehindDad(cast obj); } catch(e:Dynamic) {} });
        // Tabla global vacía: scripts de forks de Psych leen settings.X directo; evita "attempt to index global 'settings'".
        set("settings", {});

        function _parseColor(v:Dynamic):Int
        {
            if (v == null) return 0xFFFFFFFF;
            if (Std.isOfType(v, Int) || Std.isOfType(v, Float)) return Std.int(v);
            // FlxColor.fromString devuelve null (no lanza) para hex sin prefijo ("FFFFFF"), el formato habitual en scripts de Psych.
            return colorFromStringPsych(Std.string(v));
        }

        set("lowQuality",    ClientPrefs.lowQuality);
        set("middlescroll",      ClientPrefs.middlescroll);
        set("framerate",         ClientPrefs.framerate);
        set("ghostTapping",      ClientPrefs.ghostTapping);
        set("hideHud",           ClientPrefs.hideHud);
        set("timeBarType",       "Time Left");
        set("scoreZoom",         ClientPrefs.scoreZoom);
        set("cameraZoomOnBeat",  ClientPrefs.cameraZoomOnBeat);
        set("noteOffset",        ClientPrefs.noteOffset);
        set("healthBarAlpha",    ClientPrefs.healthBarAlpha);
        set("noResetButton",     ClientPrefs.noReset);
        set("noteSkin",          "Default");
        set("noteSkinPostfix",   "");
        set("splashSkin",        "Psych");
        set("splashSkinPostfix", "");
        set("splashAlpha",       0.6);
        set("screenWidth",   FlxG.width);
        set("screenHeight",  FlxG.height);

        var ps = PlayState.instance;
        if (ps != null)
        {
            set("boyfriend", ps.boyfriend);
            set("dad",       ps.dad);
            set("gf",        ps.gf);
            set("curBeat",   ps.curBeat);
            set("curStep",   ps.curStep);
            set("curSection", ps.curSection);
            set("score",     ps.songScore);
            set("misses",    ps.songMisses);
            set("health",    ps.health);
            set("combo",     ps.combo);
            set("inst",      null);
            set("mania",     false);
            set("downscroll", ClientPrefs.downScroll);
            set("flashingLights", ClientPrefs.gameplaySettings.get("flashingLights"));
            set("ghostTap",   ClientPrefs.ghostTapping);
            var curSec = (PlayState.SONG != null && PlayState.SONG.notes != null && ps.curSection >= 0 && ps.curSection < PlayState.SONG.notes.length)
                ? PlayState.SONG.notes[ps.curSection] : null;
            set("mustHitSection", curSec != null ? (curSec.mustHitSection == true) : true);
        }

        set("characterExists", function(character:String):Bool {
            return getCharacter(character) != null;
        });
        set("changeCharacter", function(character:String, newChar:String) {
            try { var c = getCharacter(character); if (c != null && PlayState.instance != null) PlayState.instance.changeCharacterInPlace(c, newChar); } catch(e:Dynamic) {}
        });
        set("playAnimation", function(character:String, anim:String, ?force:Null<Bool>) {
            if (force == null) force = false;
            try { var c = getCharacter(character); if (c != null) c.playAnim(anim, force); } catch(e:Dynamic) {}
        });
        set("getModSetting", function(name:String, ?modName:String):Dynamic {
            try { return getModSettingPsych(name, modName); } catch(e:Dynamic) { return null; }
        });
        set("getSongLength", function():Float {
            try { return AudioManager.getMusicLength(); } catch(e:Dynamic) { return 0; }
        });
        set("setGraphicSize", function(tag:String, w:Int, h:Int) {
            try { var spr = _getSpr(tag); if (spr != null) { spr.setGraphicSize(w, h); spr.updateHitbox(); } } catch(e:Dynamic) {}
        });

        set("debugPrint", function(msg:Dynamic) { trace('[HScript:$scriptId] ' + Std.string(msg)); });
        set("trace",      function(msg:Dynamic) { trace('[HScript:$scriptId] ' + Std.string(msg)); });

        // Forma Leather/Voiid: getProperty(objeto, propiedad) ("" = campo de PlayState). En Psych el 2º arg es Bool (allowMaps).
        set("getProperty", function(variable:String, ?leatherProp:Dynamic):Dynamic {
            try {
                if (leatherProp != null && Std.isOfType(leatherProp, String)) return _leatherGetProperty(scriptId, variable, leatherProp);
                return getContextual(scriptId, variable);
            } catch(e:Dynamic) { return null; }
        });
        // instanceArg (Psych): devuelve un string con prefijo que setProperty (allowInstances=true) resuelve a la instancia.
        set("instanceArg", function(instanceName:String, ?classVar:String):String {
            return "___INSTANCE_ARG___" + instanceName + (classVar != null ? "|" + classVar : "");
        });
        set("setProperty", function(variable:String, value:Dynamic, ?allowMaps:Dynamic, ?allowInstances:Dynamic) {
            try {
                // Forma Leather/Voiid setProperty(objeto, propiedad, valor): Psych nunca pasa variable "" ni 3er arg no-Bool.
                // En scripts detectados como Leather, 3 args es siempre la forma Leather (incluso con valor Bool).
                if (Std.isOfType(value, String) && (variable == "" || (allowMaps != null && (!Std.isOfType(allowMaps, Bool) || _isLeatherScript(scriptId)))))
                {
                    _leatherSetProperty(scriptId, variable, value, allowMaps);
                    return;
                }
                var resolvedValue = value;
                if (allowInstances == true && Std.isOfType(value, String))
                {
                    var raw:String = cast value;
                    if (raw.startsWith("___INSTANCE_ARG___"))
                    {
                        var rest = raw.substr("___INSTANCE_ARG___".length);
                        var instanceName = rest.indexOf("|") != -1 ? rest.split("|")[0] : rest;
                        resolvedValue = resolveInstanceArg(instanceName);
                    }
                }
                setContextual(scriptId, variable, resolvedValue);
            } catch(e:Dynamic) {}
        });
        set("getPropertyFromClass", function(className:String, variable:String, ?allowMaps:Dynamic):Dynamic {
            try { return _getFromClass(className, variable); } catch(e:Dynamic) { return null; }
        });
        set("setPropertyFromClass", function(className:String, variable:String, value:Dynamic, ?allowMaps:Dynamic, ?allowInstances:Dynamic) {
            try { _setToClass(className, variable, value); } catch(e:Dynamic) {}
        });
        set("getPropertyFromGroup", function(groupName:String, index:Int, variable:String):Dynamic {
            try {
                var group = Reflect.getProperty(PlayState.instance, groupName);
                if (group == null) return null;
                var members:Dynamic = Std.isOfType(group, Array) ? group : Reflect.getProperty(group, "members");
                if (members == null || index < 0 || index >= members.length) return null;
                var v = getNestedProperty(variable, members[index]);
                return isPrimitiveSafe(v) ? v : null;
            } catch(e:Dynamic) { return null; }
        });
        set("setPropertyFromGroup", function(groupName:String, index:Int, variable:String, value:Dynamic) {
            try {
                if (_isProtectedHudGroup(groupName) && _isBlockedHudFieldPath(variable))
                {
                    trace('[HScript:$scriptId] setPropertyFromGroup: bloqueado -- "$groupName[$index].$variable" es posición/escala protegida.');
                    return;
                }
                var group = Reflect.getProperty(PlayState.instance, groupName);
                if (group == null) return;
                var members:Dynamic = Std.isOfType(group, Array) ? group : Reflect.getProperty(group, "members");
                if (members == null || index < 0 || index >= members.length) return;
                setNestedProperty(variable, value, members[index]);
            } catch(e:Dynamic) {}
        });
        set("getPropertyFromGroupEx", function(groupName:String, index:Int, variable:String):Dynamic {
            try {
                var group = Reflect.getProperty(PlayState.instance, groupName);
                if (group == null) return null;
                var members:Dynamic = Std.isOfType(group, Array) ? group : Reflect.getProperty(group, "members");
                if (members == null || index < 0 || index >= members.length) return null;
                var obj = members[index];
                return obj != null ? getNestedProperty(variable, obj) : null;
            } catch(e:Dynamic) { return null; }
        });
        set("setPropertyFromGroupEx", function(groupName:String, index:Int, variable:String, value:Dynamic) {
            try {
                if (_isProtectedHudGroup(groupName) && _isBlockedHudFieldPath(variable))
                {
                    trace('[HScript:$scriptId] setPropertyFromGroupEx: bloqueado -- "$groupName[$index].$variable" es posición/escala protegida.');
                    return;
                }
                var group = Reflect.getProperty(PlayState.instance, groupName);
                if (group == null) return;
                var members:Dynamic = Std.isOfType(group, Array) ? group : Reflect.getProperty(group, "members");
                if (members == null || index < 0 || index >= members.length) return;
                var obj = members[index];
                if (obj != null) setNestedProperty(variable, value, obj);
            } catch(e:Dynamic) {}
        });
        set("callMethodFromGroup", function(groupName:String, index:Int, funcName:String, ?args:Array<Dynamic>):Dynamic {
            try {
                var group = Reflect.getProperty(PlayState.instance, groupName);
                if (group == null) return null;
                var members:Dynamic = Std.isOfType(group, Array) ? group : Reflect.getProperty(group, "members");
                if (members == null || index < 0 || index >= members.length) return null;
                var obj = members[index];
                if (obj == null) return null;
                var fn = Reflect.field(obj, funcName);
                if (fn == null) return null;
                return Reflect.callMethod(obj, fn, args != null ? args : []);
            } catch(e:Dynamic) { return null; }
        });

        set("playMusic", function(musicName:String, ?volume:Null<Float>, ?loop:Null<Bool>) {
            if (volume == null) volume = 1;
            if (loop   == null) loop   = false;
            try { var mus = Paths.music(musicName); if (mus != null) FlxG.sound.playMusic(mus, volume, loop); } catch(e:Dynamic) {}
        });
        set("stopMusic", function() {
            try { if (FlxG.sound.music != null) FlxG.sound.music.stop(); } catch(e:Dynamic) {}
        });
        set("pauseMusic", function() {
            try { if (FlxG.sound.music != null) FlxG.sound.music.pause(); } catch(e:Dynamic) {}
        });
        set("resumeMusic", function() {
            try { if (FlxG.sound.music != null) FlxG.sound.music.resume(); } catch(e:Dynamic) {}
        });
        set("setVolume",    function(sndOrGrp:Dynamic, volume:Float) {
            try {
                if (Std.isOfType(sndOrGrp, FlxSound)) cast(sndOrGrp, FlxSound).volume = volume;
                else if (Reflect.hasField(sndOrGrp, "volume")) Reflect.setProperty(sndOrGrp, "volume", volume);
            } catch(e:Dynamic) {}
        });

        set("characterPlayAnim", function(character:String, anim:String, ?force:Null<Bool>) {
            if (force == null) force = false;
            try { var c = getCharacter(character); if (c != null) c.playAnim(anim, force); } catch(e:Dynamic) {}
        });
        // Psych: un nombre desconocido resuelve a boyfriend.
        set("characterDance",     function(character:String) {
            try { var c = _psychCharacter(character); if (c != null) c.dance(); } catch(e:Dynamic) {}
        });
        set("characterAddOffset", function(character:String, anim:String, x:Float, y:Float) {
            try { var c = getCharacter(character); if (c != null) c.addOffset(anim, x, y); } catch(e:Dynamic) {}
        });
        set("characterHasAnim",   function(character:String, anim:String):Bool {
            try { var c = getCharacter(character); return c != null && c.hasAnimation(anim); } catch(e:Dynamic) { return false; }
        });
        // Psych devuelve/asigna la posición del grupo (dadGroup.x, sin positionArray). Aquí los grupos están en 0 y el personaje
        // en coordenadas absolutas: grupo = personaje - positionArray, y set mueve el grupo (incluye capas).
        set("getCharacterX",      function(character:String):Float {
            try {
                var c = _psychCharacter(character);
                if (c == null) return 0;
                var pa = c.positionArray;
                return c.x - ((pa != null && pa.length > 0) ? pa[0] : 0);
            } catch(e:Dynamic) { return 0; }
        });
        set("getCharacterY",      function(character:String):Float {
            try {
                var c = _psychCharacter(character);
                if (c == null) return 0;
                var pa = c.positionArray;
                return c.y - ((pa != null && pa.length > 1) ? pa[1] : 0);
            } catch(e:Dynamic) { return 0; }
        });
        set("setCharacterX",      function(character:String, x:Float) {
            try {
                var c = _psychCharacter(character);
                if (c == null) return;
                var pa = c.positionArray;
                var cur:Float = c.x - ((pa != null && pa.length > 0) ? pa[0] : 0);
                var grp = _psychCharacterGroup(character);
                if (grp != null) grp.x += (x - cur); else c.x += (x - cur);
            } catch(e:Dynamic) {}
        });
        set("setCharacterY",      function(character:String, y:Float) {
            try {
                var c = _psychCharacter(character);
                if (c == null) return;
                var pa = c.positionArray;
                var cur:Float = c.y - ((pa != null && pa.length > 1) ? pa[1] : 0);
                var grp = _psychCharacterGroup(character);
                if (grp != null) grp.y += (y - cur); else c.y += (y - cur);
            } catch(e:Dynamic) {}
        });

        set("getScore",    function():Int { return PlayState.instance != null ? PlayState.instance.songScore : 0; });
        set("getMisses",   function():Int { return PlayState.instance != null ? PlayState.instance.songMisses : 0; });
        set("setHealth",   function(value:Float = 0) { if (PlayState.instance != null) PlayState.instance.targetHealth = value; });
        set("getHealth",   function():Float { return PlayState.instance != null ? PlayState.instance.targetHealth : 0; });
        set("addHealth",   function(value:Float = 0) { if (PlayState.instance != null) PlayState.instance.targetHealth += value; });
        set("addCombo",    function(value:Int = 0) { if (PlayState.instance != null) PlayState.instance.combo += value; });
        set("setCombo",    function(value:Int = 0) { if (PlayState.instance != null) PlayState.instance.combo = value; });
        set("getCombo",    function():Int { return PlayState.instance != null ? PlayState.instance.combo : 0; });
        // Psych: triggerEvent(name, arg1:Dynamic, arg2:Dynamic); los mods pasan números y se convierten a texto (nil -> "").
        set("triggerEvent",function(name:String, ?v1:Dynamic, ?v2:Dynamic):Bool {
            if (PlayState.instance != null)
                PlayState.instance.triggerEvent(name, v1 == null ? "" : Std.string(v1), v2 == null ? "" : Std.string(v2));
            return true;
        });

        set("cameraShake", function(cam:String = "game", intensity:Float = 0.025, duration:Float = 0.05) {
            try { getCamera(cam).shake(intensity, duration); } catch(e:Dynamic) {}
        });
        set("cameraFlash", function(cam:String = "game", color:String = "white", duration:Float = 1, ?forced:Null<Bool>) {
            if (forced == null) forced = false;
            try { getCamera(cam).flash(colorFromStringPsych(color), duration, null, forced); } catch(e:Dynamic) {}
        });
        // Psych: cameraFade(camera, color, duration, forced, ?fadeOut=false); fadeOut=true hace el fade desde el color.
        set("cameraFade",  function(cam:String = "game", color:String = "black", duration:Float = 1, ?forced:Null<Bool>, ?fadeOut:Null<Bool>) {
            if (forced == null) forced = false;
            if (fadeOut == null) fadeOut = false;
            try { getCamera(cam).fade(colorFromStringPsych(color), duration, fadeOut, null, forced); } catch(e:Dynamic) {}
        });
        set("cameraZoom",  function(cam:String = "game", zoom:Float, lerp:Float = 0.05) {
            try {
                var c = getCamera(cam);
                if (Std.isOfType(c, chimera.objects.SwagCamera)) cast(c, chimera.objects.SwagCamera).lerpZoomTo(zoom, lerp);
                else c.zoom = zoom;
            } catch(e:Dynamic) {}
        });
        set("setCameraZoom", function(cam:String = "game", zoom:Float) {
            try { getCamera(cam).zoom = zoom; } catch(e:Dynamic) {}
        });
        set("getCameraZoom", function(cam:String = "game"):Float {
            try { return getCamera(cam).zoom; } catch(e:Dynamic) { return 1; }
        });
        set("cameraSetPos", function(cam:String = "game", x:Float, y:Float) {
            try { getCamera(cam).setPosition(x, y); } catch(e:Dynamic) {}
        });
        set("cameraFollow", function(target:FlxObject, cam:String = "game", lerp:Float = 0.08) {
            try { getCamera(cam).follow(target, LOCKON, lerp); } catch(e:Dynamic) {}
        });

        set("luaSpriteMakeGraphic", function(tag:String, width:Int, height:Int, color:Dynamic) {
            try {
                var spr = _getSpr(tag);
                if (spr != null)
                {
                    var col:FlxColor = _parseColor(color);
                    spr.makeGraphic(width, height, col);
                }
            } catch(e:Dynamic) { trace('[HScript:$scriptId] luaSpriteMakeGraphic error: $e'); }
        });
        set("getColorFromHex", function(hex:String):Int {
            try {
                var clean = StringTools.startsWith(hex, "#") ? hex.substr(1) : hex;
                return FlxColor.fromString("#" + clean);
            } catch(e:Dynamic) { return FlxColor.WHITE; }
        });
        set("getColorFromName", function(name:String):Int {
            try { return FlxColor.fromString(name); }
            catch(e:Dynamic) { return FlxColor.WHITE; }
        });
        set("isRunning", function(scriptPathOrId:String):Bool {
            try {
                if (HScriptManager.instance.isActive(scriptPathOrId)) return true;
                var sanitized = HScriptManager.sanitizeScriptId(scriptPathOrId);
                for (id in HScriptManager.instance.getActiveScripts())
                    if (id == sanitized || id.indexOf(sanitized) != -1) return true;
                return false;
            } catch(e:Dynamic) { return false; }
        });
        set("getRunningScripts", function():Array<String> {
            try { return HScriptManager.instance.getActiveScripts(); }
            catch(e:Dynamic) { return []; }
        });
        set("makeLuaSprite", function(tag:String, image:String, x:Float = 0, y:Float = 0, maxDimension:Int = 0) {
            try {
                if (tag != null) tag = tag.replace('.', '');
                var sprite = new FlxSprite(x, y);
                if (image != null && image.length > 0)
                {
                    var g = Paths.image(image, null, chimera.backend.ModContext.activeModDir, maxDimension);
                    if (g != null)
                    {
                        sprite.loadGraphic(g);
                        // Cache automático: cacheGraphic incrementa useCount, así que repetirlo con el mismo gráfico no vuelve a subir la textura.
                        if (PlayState.instance != null && PlayState.instance.graphicCache != null)
                            PlayState.instance.graphicCache.cacheGraphic(g);
                    }
                    else trace('[HScript:$scriptId] makeLuaSprite: imagen no encontrada "$image"');
                }
                sprite.antialiasing = ClientPrefs.globalAntialiasing;
                if (PlayState.instance != null) PlayState.instance.addLuaSprite(tag, sprite);
            } catch(e:Dynamic) { trace('[HScript:$scriptId] makeLuaSprite error: $e'); }
        });
        set("makeAnimatedLuaSprite", function(tag:String, image:String, x:Float = 0, y:Float = 0, ?spriteType:String) {
            try {
                if (tag != null) tag = tag.replace('.', '');
                var sprite = new FlxSprite(x, y);
                var st = spriteType != null ? spriteType.toLowerCase() : "sparrow";
                var atlas:flixel.graphics.frames.FlxAtlasFrames = null;
                var loadedVia = "ninguno";
                if (st == "packer" || st == "packeratlas" || st == "pac")
                {
                    atlas = Paths.getPackerAtlas(image, null, chimera.backend.ModContext.activeModDir);
                    if (atlas != null) loadedVia = "atlas Packer";
                }
                else
                {
                    atlas = Paths.getSparrowAtlas(image, null, chimera.backend.ModContext.activeModDir);
                    if (atlas != null) loadedVia = "atlas Sparrow";
                    // Psych 1.0 (spriteType 'auto' -> Paths.getAtlas): sin .xml prueba .txt packer.
                    else if (st == "sparrow" || st == "auto")
                    {
                        atlas = Paths.getPackerAtlas(image, null, chimera.backend.ModContext.activeModDir);
                        if (atlas != null) loadedVia = "atlas Packer (auto)";
                    }
                }
                if (atlas != null) sprite.frames = atlas;
                else { var g = Paths.image(image, null, chimera.backend.ModContext.activeModDir); if (g != null) { sprite.loadGraphic(g); loadedVia = "imagen simple"; } }
                sprite.antialiasing = ClientPrefs.globalAntialiasing;
                if (PlayState.instance != null) PlayState.instance.addLuaSprite(tag, sprite);
                #if debug trace('[HScript DIAG] makeAnimatedLuaSprite "$tag" <- "$image": cargado vía $loadedVia, width=${sprite.width}, height=${sprite.height}, x=${sprite.x}, y=${sprite.y}, activeModDir real=${chimera.backend.ModContext.activeModDir}'); #end
            } catch(e:Dynamic) { trace('[HScript:$scriptId] makeAnimatedLuaSprite error: $e'); }
        });
        // Capa de compatibilidad con la API de scripts de modchart Leather/Voiid (mismos nombres y firmas); implementación propia de Chimera.
        // Actor = sprite Lua | personaje (boyfriend/dad/girlfriend/gf) | número = strumLineNotes[n] | campo de PlayState.
        set("makeSprite", function(id:Dynamic, filename:String, x:Float = 0, y:Float = 0, size:Float = 1) {
            try {
                var ps = PlayState.instance;
                var tag = Std.string(id);
                if (ps == null || ps.getLuaSprite(tag) != null) return;
                var spr = new FlxSprite(x, y);
                if (filename != null && filename.length > 0)
                {
                    var g = Paths.image(filename);
                    if (g != null) { spr.loadGraphic(g); spr.setGraphicSize(Std.int(spr.width * size)); spr.updateHitbox(); }
                    else spr.visible = false;
                }
                else spr.visible = false; // Voiid: sprite vacío = contenedor de valores (x/y/angle/alpha)
                ps.addLuaSprite(tag, spr);
                ps.add(spr);
            } catch (e:Dynamic) { trace('[HScript:$scriptId] makeSprite error: $e'); }
        });
        set("getActorLayer", function(id:Dynamic):Int {
            var a:Dynamic = _voiidActor(id);
            return (a != null && PlayState.instance != null) ? PlayState.instance.members.indexOf(a) : -1;
        });
        set("setActorX", function(x:Float, id:Dynamic) { var a:Dynamic = _voiidActor(id); if (a != null) try { a.x = x; } catch (e:Dynamic) {} });
        set("setActorY", function(y:Float, id:Dynamic) { var a:Dynamic = _voiidActor(id); if (a != null) try { a.y = y; } catch (e:Dynamic) {} });
        set("setActorPos", function(x:Float, y:Float, id:Dynamic) { var a:Dynamic = _voiidActor(id); if (a != null) try { a.x = x; a.y = y; } catch (e:Dynamic) {} });
        set("setActorAlpha", function(alpha:Float, id:Dynamic) { var a:Dynamic = _voiidActor(id); if (a != null) try { a.alpha = alpha; } catch (e:Dynamic) {} });
        set("setActorAngle", function(angle:Float, id:Dynamic) { var a:Dynamic = _voiidActor(id); if (a != null) try { a.angle = angle; } catch (e:Dynamic) {} });
        // Leather v0.4.2: StrumNote.update fija angle = modAngle cada frame (setActorAngle sobre un strum queda anulado).
        set("setActorModAngle", function(angle:Float, id:Dynamic) {
            var a:Dynamic = _voiidActor(id);
            if (a == null) return;
            try {
                if (Std.isOfType(a, StrumNote)) { var st:StrumNote = cast a; st.modAngle = angle; st.angle = angle; }
                else a.angle = angle;
            } catch (e:Dynamic) {}
        });
        set("setActorVisible", function(visible:Bool, id:Dynamic) { var a:Dynamic = _voiidActor(id); if (a != null) try { a.visible = visible; } catch (e:Dynamic) {} });
        set("setActorScale", function(scale:Float, id:Dynamic) {
            var a:Dynamic = _voiidActor(id);
            if (a != null && Std.isOfType(a, FlxSprite)) { var s:FlxSprite = cast a; s.setGraphicSize(Std.int(s.width * scale)); }
        });
        set("setActorScaleXY", function(scaleX:Float, scaleY:Float, id:Dynamic) {
            var a:Dynamic = _voiidActor(id);
            if (a != null && Std.isOfType(a, FlxSprite)) { var s:FlxSprite = cast a; s.setGraphicSize(Std.int(s.width * scaleX), Std.int(s.height * scaleY)); }
        });
        set("getActorX", function(id:Dynamic):Float { var a:Dynamic = _voiidActor(id); try { return (a != null) ? a.x : 0.0; } catch (e:Dynamic) { return 0.0; } });
        set("getActorY", function(id:Dynamic):Float { var a:Dynamic = _voiidActor(id); try { return (a != null) ? a.y : 0.0; } catch (e:Dynamic) { return 0.0; } });
        set("getActorAlpha", function(id:Dynamic):Float { var a:Dynamic = _voiidActor(id); try { return (a != null) ? a.alpha : 0.0; } catch (e:Dynamic) { return 0.0; } });
        set("getActorAngle", function(id:Dynamic):Float { var a:Dynamic = _voiidActor(id); try { return (a != null) ? a.angle : 0.0; } catch (e:Dynamic) { return 0.0; } });
        set("getActorWidth", function(id:Dynamic):Float { var a:Dynamic = _voiidActor(id); try { return (a != null) ? a.width : 0.0; } catch (e:Dynamic) { return 0.0; } });
        set("getActorHeight", function(id:Dynamic):Float { var a:Dynamic = _voiidActor(id); try { return (a != null) ? a.height : 0.0; } catch (e:Dynamic) { return 0.0; } });
        set("getActorScaleX", function(id:Dynamic):Float { var a:Dynamic = _voiidActor(id); try { return (a != null) ? a.scale.x : 1.0; } catch (e:Dynamic) { return 1.0; } });
        set("getActorScaleY", function(id:Dynamic):Float { var a:Dynamic = _voiidActor(id); try { return (a != null) ? a.scale.y : 1.0; } catch (e:Dynamic) { return 1.0; } });
        set("setActorScaleX", function(id:Dynamic, scale:Float) { var a:Dynamic = _voiidActor(id); if (a != null) try { a.scale.x = scale; } catch (e:Dynamic) {} });
        set("setActorScaleY", function(id:Dynamic, scale:Float) { var a:Dynamic = _voiidActor(id); if (a != null) try { a.scale.y = scale; } catch (e:Dynamic) {} });
        set("setActorFlipX", function(flip:Bool, id:Dynamic) { var a:Dynamic = _voiidActor(id); if (a != null) try { a.flipX = flip; } catch (e:Dynamic) {} });
        set("setActorFlipY", function(flip:Bool, id:Dynamic) { var a:Dynamic = _voiidActor(id); if (a != null) try { a.flipY = flip; } catch (e:Dynamic) {} });
        set("setActorColor", function(id:Dynamic, r:Int, g:Int, b:Int, ?alpha:Int = 255) {
            var a:Dynamic = _voiidActor(id);
            if (a != null) try { a.color = FlxColor.fromRGB(r, g, b, alpha); } catch (e:Dynamic) {}
        });
        set("getPlayingActorAnimation", function(id:Dynamic):String {
            var a:Dynamic = _voiidActor(id);
            try { if (a != null && a.animation != null && a.animation.curAnim != null) return a.animation.curAnim.name; } catch (e:Dynamic) {}
            return "unknown";
        });
        set("getPlayingActorAnimationFrame", function(id:Dynamic):Int {
            var a:Dynamic = _voiidActor(id);
            try { if (a != null && a.animation != null && a.animation.curAnim != null) return a.animation.curAnim.curFrame; } catch (e:Dynamic) {}
            return 0;
        });
        // Leather: firmas deducidas del uso en mods (sin fuente verificada); implementación mínima (playAnim / skipDance).
        set("playCharacterAnimation", function(character:String, anim:String, ?force:Bool = false) {
            try { var c = getCharacter(character); if (c != null && anim != null) c.playAnim(anim, force == true); }
            catch (e:Dynamic) { trace('[HScript:$scriptId] playCharacterAnimation error: $e'); }
        });
        set("setCharacterPreventDanceForAnim", function(character:String, ?prevent:Bool = true) {
            try { var c = getCharacter(character); if (c != null) c.specialAnim = prevent; }
            catch (e:Dynamic) { trace('[HScript:$scriptId] setCharacterPreventDanceForAnim error: $e'); }
        });
        // Voiid/Leather: tiempo en ms de un step, respetando cambios de BPM.
        set("getStrumTimeFromStep", function(step:Dynamic):Float {
            try { var sf:Float = Std.parseFloat(Std.string(step)); return chimera.backend.Conductor.getTimeFromStep(Math.isNaN(sf) ? 0 : sf); } catch (e:Dynamic) { return 0; }
        });
        set("setCharacterShouldDance", function(character:String, ?shouldDance:Bool = true) {
            try { var c = getCharacter(character); if (c != null) c.skipDance = (shouldDance == false); }
            catch (e:Dynamic) { trace('[HScript:$scriptId] setCharacterShouldDance error: $e'); }
        });
        set("playActorAnimation", function(id:Dynamic, anim:String, ?force:Bool = false, ?reverse:Bool = false, ?frame:Int = 0) {
            var a:Dynamic = _voiidActor(id);
            if (a == null || anim == null) return;
            try {
                if (Std.isOfType(a, chimera.objects.Character)) { var c:chimera.objects.Character = cast a; c.playAnim(anim, force); }
                else if (a.animation != null) a.animation.play(anim, force, reverse, frame);
            } catch (e:Dynamic) { trace('[HScript:$scriptId] playActorAnimation error: $e'); }
        });
        set("setActorProperty", function(id:Dynamic, prop:String, value:Dynamic) {
            var a:Dynamic = _voiidActor(id);
            if (a != null && prop != null) try { if (Reflect.getProperty(a, prop) != null) Reflect.setProperty(a, prop, value); } catch (e:Dynamic) {}
        });
        set("tweenActorProperty", function(id:Dynamic, prop:String, value:Dynamic, time:Float, ?easeStr:String = "linear") {
            try {
                var a:Dynamic = _voiidActor(id);
                if (a == null || prop == null || Reflect.getProperty(a, prop) == null) return;
                var startVal:Float = Reflect.getProperty(a, prop);
                var endVal:Float = Std.parseFloat(Std.string(value));
                if (Math.isNaN(endVal)) return;
                var ease = _voiidEase(easeStr);
                FlxTween.num(0, 1, Math.max(time, 0.0001), {onComplete: function(_) { try Reflect.setProperty(a, prop, endVal) catch (e:Dynamic) {} }},
                    function(t:Float) { try Reflect.setProperty(a, prop, FlxMath.lerp(startVal, endVal, ease(t))) catch (e:Dynamic) {} });
            } catch (e:Dynamic) { trace('[HScript:$scriptId] tweenActorProperty error: $e'); }
        });
        function _voiidTween(id:Dynamic, values:Dynamic, time:Float, ease:Float->Float, onComplete:String)
        {
            var a:Dynamic = _voiidActor(id);
            if (a == null) return;
            var sid = scriptId;
            var safeValues:Dynamic = {};
            if (values != null)
            {
                for (field in Reflect.fields(values))
                {
                    var from:Dynamic = null;
                    var to:Dynamic = Reflect.field(values, field);
                    try { from = Reflect.getProperty(a, field); } catch (e:Dynamic) {}
                    var fromNumeric:Bool = (Std.isOfType(from, Int) || Std.isOfType(from, Float)) && Math.isFinite(from);
                    var toNumeric:Bool = (Std.isOfType(to, Int) || Std.isOfType(to, Float)) && Math.isFinite(to);
                    if (!fromNumeric || !toNumeric)
                    {
                        var className:String = "?";
                        try { var c = Type.getClass(a); if (c != null) className = Type.getClassName(c); } catch (e:Dynamic) {}
                        trace('[HScript:$sid] tween: la propiedad "$field" de "$id" ($className) no es numérica; se ignora.');
                        continue;
                    }
                    Reflect.setField(safeValues, field, to);
                }
            }
            if (Reflect.fields(safeValues).length == 0) return;
            try FlxTween.tween(a, safeValues, Math.max(time, 0.0001), {ease: ease, onComplete: function(_) {
                if (onComplete != null && onComplete != "") try HScriptManager.instance.call(sid, onComplete, [Std.string(id)]) catch (e:Dynamic) {}
            }}) catch (e:Dynamic) { trace('[HScript:$sid] tween error para "$id": $e'); }
        }
        set("tweenPos", function(id:Dynamic, toX:Float, toY:Float, time:Float, ?onComplete:String = "") _voiidTween(id, {x: toX, y: toY}, time, FlxEase.linear, onComplete));
        set("tweenPosOut", function(id:Dynamic, toX:Float, toY:Float, time:Float, ?onComplete:String = "") _voiidTween(id, {x: toX, y: toY}, time, FlxEase.cubeOut, onComplete));
        set("tweenPosXAngle", function(id:Dynamic, toX:Float, toAngle:Float, time:Float, ?onComplete:String = "") _voiidTween(id, {x: toX, angle: toAngle}, time, FlxEase.linear, onComplete));
        set("tweenPosYAngle", function(id:Dynamic, toY:Float, toAngle:Float, time:Float, ?onComplete:String = "") _voiidTween(id, {y: toY, angle: toAngle}, time, FlxEase.linear, onComplete));
        set("tweenPosYAngleOut", function(id:Dynamic, toY:Float, toAngle:Float, time:Float, ?onComplete:String = "") _voiidTween(id, {y: toY, angle: toAngle}, time, FlxEase.cubeOut, onComplete));
        set("tweenAngle", function(id:Dynamic, toAngle:Float, time:Float, ?onComplete:String = "") _voiidTween(id, {angle: toAngle}, time, FlxEase.quintInOut, onComplete));
        set("tweenAngleOut", function(id:Dynamic, toAngle:Float, time:Float, ?onComplete:String = "") _voiidTween(id, {angle: toAngle}, time, FlxEase.cubeOut, onComplete));
        set("tweenCameraZoom", function(toZoom:Float, time:Float, ?onComplete:String = "") {
            if (PlayState.instance != null) FlxTween.tween(PlayState.instance, {defaultCamZoom: toZoom}, Math.max(time, 0.0001), {ease: FlxEase.linear});
        });
        set("tweenCameraZoomOut", function(toZoom:Float, time:Float, ?onComplete:String = "") {
            if (PlayState.instance != null) FlxTween.tween(PlayState.instance, {defaultCamZoom: toZoom}, Math.max(time, 0.0001), {ease: FlxEase.cubeOut});
        });
        // Voiid tweenHudZoom -> defaultHudCamZoom; en Chimera se tweenea camHUD.zoom directamente.
        set("tweenHudZoom", function(toZoom:Float, time:Float, ?onComplete:String = "") {
            if (PlayState.instance != null && PlayState.instance.camHUD != null) FlxTween.tween(PlayState.instance.camHUD, {zoom: toZoom}, Math.max(time, 0.0001), {ease: FlxEase.linear});
        });
        set("getCamZoom", function():Float { return FlxG.camera != null ? FlxG.camera.zoom : 1.0; });
        set("getRenderedNotes", function():Int { return (PlayState.instance != null && PlayState.instance.notes != null) ? PlayState.instance.notes.length : 0; });
        set("getRenderedNoteX", function(id:Int):Float { var n = _voiidNote(id); return n != null ? n.x : 0.0; });
        set("getRenderedNoteY", function(id:Int):Float { var n = _voiidNote(id); return n != null ? n.y : 0.0; });
        set("getRenderedNoteType", function(id:Int):Int { var n = _voiidNote(id); return n != null ? n.noteData : 0; }); // Voiid devuelve noteData
        set("getRenderedNoteHit", function(id:Int):Bool { var n = _voiidNote(id); return n != null && n.mustPress; });
        set("getRenderedNoteStrumtime", function(id:Int):Float { var n = _voiidNote(id); return n != null ? n.strumTime : 0.0; });
        set("getRenderedNoteScaleX", function(id:Int):Float { var n = _voiidNote(id); return n != null ? n.scale.x : 1.0; });
        set("getRenderedNoteScaleY", function(id:Int):Float { var n = _voiidNote(id); return n != null ? n.scale.y : 1.0; });
        set("getRenderedNoteSustainScaleY", function(id:Int):Float { var n = _voiidNote(id); return n != null ? n.scale.y : 1.0; });
        set("getRenderedNoteWidth", function(id:Int):Float { var n = _voiidNote(id); return n != null ? n.width : 0.0; });
        set("getRenderedNoteHeight", function(id:Int):Float { var n = _voiidNote(id); return n != null ? n.height : 0.0; });
        set("getRenderedNoteOffsetX", function(id:Int):Float { var n = _voiidNote(id); return n != null ? n.offsetX : 0.0; });
        set("getRenderedNoteOffsetY", function(id:Int):Float { var n = _voiidNote(id); return n != null ? n.offsetY : 0.0; });
        set("getRenderedNotePrevNoteStrumtime", function(id:Int):Float {
            var n = _voiidNote(id);
            if (n == null) return 0.0;
            var p:Dynamic = Reflect.getProperty(n, "prevNote");
            return (p != null) ? p.strumTime : n.strumTime;
        });
        set("getRenderedNoteCalcX", function(id:Int):Float {
            var n = _voiidNote(id);
            var ps = PlayState.instance;
            if (n == null || ps == null) return 0.0;
            var d = Std.int(Math.abs(n.noteData));
            var grp = n.mustPress ? ps.playerStrums : ps.opponentStrums;
            return (grp != null && d < grp.length && grp.members[d] != null) ? grp.members[d].x : n.x;
        });
        set("setRenderedNotePos", function(x:Float, y:Float, id:Int) { var n = _voiidNote(id); if (n != null) { n.x = x; n.y = y; } });
        set("setRenderedNoteAlpha", function(alpha:Float, id:Int) { var n = _voiidNote(id); if (n != null) n.alpha = alpha; });
        set("setRenderedNoteScale", function(scale:Float, id:Int) { var n = _voiidNote(id); if (n != null) n.setGraphicSize(Std.int(n.width * scale)); });
        set("setRenderedNoteScaleX", function(scale:Float, id:Int) { var n = _voiidNote(id); if (n != null) n.scale.x = scale; });
        set("setRenderedNoteScaleY", function(scale:Float, id:Int) { var n = _voiidNote(id); if (n != null) n.scale.y = scale; });
        set("setRenderedNoteAngle", function(angle:Float, id:Int) { var n = _voiidNote(id); if (n != null) n.angle = angle; });
        set("makeFlxAnimateSprite", function(tag:String, x:Float = 0, y:Float = 0, atlasPath:String = "") {
            try {
                // Psych (Paths.loadAnimateAtlas) busca el atlas en images/<ruta>/Animation.json. Sin atlas válido se crea un sprite vacío.
                var modDir = chimera.backend.ModContext.activeModDir;
                var fullPath = _resolveAnimateAtlasDir(atlasPath, modDir);
                if (PlayState.instance == null) return;
                if (fullPath == null)
                {
                    trace('[HScript:$scriptId] makeFlxAnimateSprite: atlas no encontrado "images/$atlasPath/Animation.json" (sprite vacío)');
                    var empty = new flxanimate.FlxAnimate(x, y);
                    empty.makeGraphic(1, 1, 0x00000000);
                    PlayState.instance.addLuaSprite(tag, empty);
                    return;
                }
                // flxanimate 4.0.0: loadAtlas usa openfl.Assets.exists y no ve mods/. Se lee el atlas con sys y se pasa por loadSeparateAtlas.
                var sprite = _loadAnimateAtlasSys(x, y, fullPath);
                if (sprite == null)
                {
                    var empty = new flxanimate.FlxAnimate(x, y);
                    empty.makeGraphic(1, 1, 0x00000000);
                    PlayState.instance.addLuaSprite(tag, empty);
                    return;
                }
                sprite.antialiasing = ClientPrefs.globalAntialiasing;
                PlayState.instance.addLuaSprite(tag, cast sprite);
            } catch(e:Dynamic) { trace('[HScript:$scriptId] makeFlxAnimateSprite error: $e'); }
        });
        set("loadAnimateAtlas", function(tag:String, folderOrImg:String, spriteJson:String = null, animationJson:String = null) {
            try {
                var spr = _getSpr(tag);
                if (spr == null || !Std.isOfType(spr, flxanimate.FlxAnimate)) return;
                var modDir = chimera.backend.ModContext.activeModDir;
                var atlasDir = _resolveAnimateAtlasDir(folderOrImg, modDir, animationJson == null);
                if (atlasDir == null) { trace('[HScript:$scriptId] loadAnimateAtlas: atlas no encontrado "' + folderOrImg + '"'); return; }
                var spritePath = _resolveAnimateJsonPath(spriteJson, modDir, atlasDir);
                var animationPath = _resolveAnimateJsonPath(animationJson, modDir, atlasDir);
                if (spriteJson != null && spritePath == null) { trace('[HScript:$scriptId] loadAnimateAtlas: spritemap no encontrado "' + spriteJson + '"'); return; }
                if (animationJson != null && animationPath == null) { trace('[HScript:$scriptId] loadAnimateAtlas: Animation.json no encontrado "' + animationJson + '"'); return; }
                var built = _buildAnimateFramesSys(atlasDir, spritePath, animationPath);
                if (built == null) return;
                var animate:flxanimate.FlxAnimate = cast spr;
                animate.loadSeparateAtlas(built.anim, built.frames);
            } catch(e:Dynamic) { trace('[HScript:$scriptId] loadAnimateAtlas error: $e'); }
        });
        set("addAnimationBySymbol", function(tag:String, animName:String, symbolName:String, fps:Float = 24, loop:Bool = false, matX:Float = 0, matY:Float = 0):Bool {
            try {
                var spr = _getSpr(tag);
                if (spr == null || !Std.isOfType(spr, flxanimate.FlxAnimate)) return false;
                var anim:flxanimate.FlxAnimate = cast spr;
                anim.anim.addBySymbol(animName, symbolName, fps, loop, matX, matY);
                if (anim.anim.curSymbol == null) anim.anim.play(animName, true);
                return true;
            } catch(e:Dynamic) { trace('[HScript:$scriptId] addAnimationBySymbol error: $e'); return false; }
        });
        set("addAnimationBySymbolIndices", function(tag:String, animName:String, symbolName:String, indices:Dynamic = null, fps:Float = 24, loop:Bool = false, matX:Float = 0, matY:Float = 0):Bool {
            try {
                var spr = _getSpr(tag);
                if (spr == null || !Std.isOfType(spr, flxanimate.FlxAnimate)) return false;
                var parsedIndices:Array<Int> = [0];
                if (indices != null)
                {
                    parsedIndices = [];
                    if (Std.isOfType(indices, String))
                    {
                        var parts:Array<String> = StringTools.trim(cast indices).split(',');
                        for (part in parts)
                        {
                            var value = Std.parseInt(StringTools.trim(part));
                            if (value != null) parsedIndices.push(value);
                        }
                    }
                    else
                        parsedIndices = cast indices;
                }
                var anim:flxanimate.FlxAnimate = cast spr;
                anim.anim.addBySymbolIndices(animName, symbolName, parsedIndices, fps, loop, matX, matY);
                if (anim.anim.curSymbol == null) anim.anim.play(animName, true);
                return true;
            } catch(e:Dynamic) { trace('[HScript:$scriptId] addAnimationBySymbolIndices error: $e'); return false; }
        });
        set("makeGraphicLuaSprite", function(tag:String, w:Int, h:Int, color:Int, x:Float = 0, y:Float = 0) {
            try {
                var sprite = new FlxSprite(x, y);
                sprite.makeGraphic(w, h, color);
                if (PlayState.instance != null) PlayState.instance.addLuaSprite(tag, sprite);
            } catch(e:Dynamic) {}
        });
        set("addAnimationByPrefix", function(tag:String, name:String, prefix:String, fps:Int = 24, loop:Bool = true):Bool {
            try {
                var spr = _getSpr(tag);
                if (spr == null || spr.animation == null) return false;
                // Psych (addByPrefix) reemplaza la animación si se vuelve a agregar con otro prefijo.
                // Mismo prefijo que la vez anterior = sin trabajo (hay mods que lo llaman cada frame).
                var animKey:String = tag + "|" + name;
                if (spr.animation.getByName(name) == null || _luaAnimPrefix.get(animKey) != prefix)
                {
                    var realPrefix = _resolveActualPrefixForSprite(spr, prefix);
                    // Orden por número final de frame: evita "Could not parse frame number" con prefijos como 'X!!0000' o 'X idle0000'.
                    if (!chimera.objects.Character.addByPrefixSorted(spr, name, realPrefix != null ? realPrefix : prefix, fps, loop))
                        spr.animation.addByPrefix(name, realPrefix != null ? realPrefix : prefix, fps, loop);
                    _luaAnimPrefix.set(animKey, prefix);
                }
                // Psych: reproduce la animación recién agregada si el sprite todavía no tiene ninguna activa.
                if (spr.animation.curAnim == null) { spr.animation.play(name, true); _applyLuaAnimOffset(tag, spr, name); }
                return true;
            } catch(e:Dynamic) { return false; }
        });
        set("luaSpriteAddAnimationByPrefix", function(tag:String, name:String, prefix:String, fps:Int = 24, loop:Bool = true):Bool {
            try {
                var spr = _getSpr(tag);
                if (spr == null || spr.animation == null) return false;
                var animKey:String = tag + "|" + name;
                if (spr.animation.getByName(name) == null || _luaAnimPrefix.get(animKey) != prefix)
                {
                    var realPrefix = _resolveActualPrefixForSprite(spr, prefix);
                    if (!chimera.objects.Character.addByPrefixSorted(spr, name, realPrefix != null ? realPrefix : prefix, fps, loop))
                        spr.animation.addByPrefix(name, realPrefix != null ? realPrefix : prefix, fps, loop);
                    _luaAnimPrefix.set(animKey, prefix);
                }
                if (spr.animation.curAnim == null) { spr.animation.play(name, true); _applyLuaAnimOffset(tag, spr, name); }
                return true;
            } catch(e:Dynamic) { return false; }
        });
        set("addAnimationByIndices", function(tag:String, name:String, prefix:String, indices:Dynamic, fps:Int = 24, loop:Bool = false):Bool {
            try {
                var spr = _getSpr(tag);
                if (spr == null || spr.animation == null) return false;
                // Psych: indices acepta string CSV ("0,1,2") o tabla Lua (llega como Array de Float y se convierte a Int); nil -> [0].
                var realIndices:Array<Int> = _dynToIntArray(indices);
                if (realIndices.length == 0) realIndices = [0];
                if (spr.animation.getByName(name) == null)
                {
                    var realPrefix = _resolveActualPrefixForSprite(spr, prefix);
                    spr.animation.addByIndices(name, realPrefix != null ? realPrefix : prefix, realIndices, "", fps, loop);
                }
                if (spr.animation.curAnim == null) { spr.animation.play(name, true); _applyLuaAnimOffset(tag, spr, name); }
                return true;
            } catch(e:Dynamic) { return false; }
        });
        set("playAnim", function(tag:String, name:String, ?forcedArg:Dynamic, ?reverseArg:Dynamic, ?startFrameArg:Dynamic):Bool {
            // Firma de Psych: playAnim(obj, name, forced=false, reverse=false, startFrame=0).
            // Compatibilidad con la firma vieja: 4º argumento numérico sin 5º se toma como startFrame.
            var forced:Bool = (forcedArg == true);
            var reverse:Bool = (reverseArg == true);
            var startFrame:Int = 0;
            if (startFrameArg != null) startFrame = _dynToInt(startFrameArg);
            else if (reverseArg != null && !Std.isOfType(reverseArg, Bool)) { startFrame = _dynToInt(reverseArg); reverse = false; }
            try {
                // Primero se resuelve como personaje (boyfriend/dad/gf), con la misma normalización de nombre que Character.playAnim
                // (findRegisteredAnimNormalized): los note types custom disparan animaciones especiales como 'dodgeUP'.
                var character:chimera.objects.Character = switch (tag.toLowerCase()) {
                    case "boyfriend", "bf": PlayState.instance != null ? PlayState.instance.boyfriend : null;
                    case "dad", "opponent": PlayState.instance != null ? PlayState.instance.dad : null;
                    case "gf", "girlfriend": PlayState.instance != null ? PlayState.instance.gf : null;
                    default: null;
                }
                if (character != null)
                {
                    character.playAnim(name, forced, reverse, startFrame);
                    return true;
                }
                var spr = _getSpr(tag);
                if (spr == null) return false;
                if (Std.isOfType(spr, chimera.objects.Character))
                {
                    (cast spr : chimera.objects.Character).playAnim(name, forced, reverse, startFrame);
                    return true;
                }
                if (Std.isOfType(spr, flxanimate.FlxAnimate))
                {
                    var fa:flxanimate.FlxAnimate = cast spr;
                    if (fa.anim == null) return false;
                    fa.anim.play(name, forced, reverse, startFrame);
                    return true;
                }
                if (spr.animation.getByName(name) != null)
                {
                    spr.animation.play(name, forced, reverse, startFrame);
                    _applyLuaAnimOffset(tag, spr, name);
                    return true;
                }
                var realMatch = _findRegisteredAnimNormalizedForSprite(spr, name);
                if (realMatch != null)
                {
                    spr.animation.play(realMatch, forced, reverse, startFrame);
                    _applyLuaAnimOffset(tag, spr, realMatch);
                    return true;
                }
            } catch(e:Dynamic) { trace('[HScript:$scriptId] playAnim error: $e'); }
            return false;
        });
        set("addLuaSprite", function(tag:String, front:Bool = false) {
            try { if (PlayState.instance != null) HScriptManager.instance.addLuaSpriteNow(tag, front); } catch(e:Dynamic) {}
        });
        // Psych: removeLuaSprite(tag, destroy=true). destroy=false solo lo saca del estado
        // (patrón de mods que después vuelven a llamar addLuaSprite con el mismo tag).
        // Psych 1.0.4: tercer parámetro group -> groupObj.remove(obj, true) en ese grupo en vez del estado.
          set("removeLuaSprite", function(tag:String, ?destroy:Dynamic, ?group:String) {
        try {
        if (PlayState.instance == null) return;

        chimera.backend.ParticleManager.forgetIntercepted(tag);
        if (group != null && group.length > 0)
        {
                    var ps = PlayState.instance;
                    var spr = ps.getLuaSprite(tag);
                    var grp:Dynamic = ps.variables.exists(group) ? ps.variables.get(group) : Reflect.getProperty(ps, group);
                    if (spr != null && grp != null && !Std.isOfType(grp, Array) && grp.members != null && grp.members.indexOf(spr) != -1)
                    {
                        var keepCams = spr.cameras;
                        grp.remove(spr, true);
                        spr.cameras = keepCams;
                    }
                    else if (spr != null && grp == null) trace('[HScript:$scriptId] removeLuaSprite: grupo "$group" no existe.');
                }
                if (destroy == false) PlayState.instance.detachLuaSprite(tag);
                else PlayState.instance.removeLuaSprite(tag);
            } catch(e:Dynamic) { trace('[HScript:$scriptId] removeLuaSprite error: $e'); }
        });
        set("removeLuaObject", function(tag:String) {
        try {
        chimera.backend.ParticleManager.forgetIntercepted(tag);
        if (PlayState.instance != null) PlayState.instance.removeLuaSprite(tag);
        } catch(e:Dynamic) {}
        });
        set("objectExists", function(tag:String):Bool {
            return PlayState.instance != null && PlayState.instance.getLuaSprite(tag) != null;
        });
        set("getScorePercent", function():Float {
            try {
                var ps = PlayState.instance;
                if (ps == null) return 0;
                var total = ps.totalHits + ps.songMisses;
                return total > 0 ? FlxMath.roundDecimal((ps.totalAccuracyWeight / total) * 100, 2) : 0;
            } catch(e:Dynamic) { return 0; }
        });
        set("getLuaSprite",    function(tag:String):FlxSprite {
            if (PlayState.instance == null) return null;
            return PlayState.instance.getLuaSprite(tag);
        });
        set("setLuaSpritePos", function(tag:String, x:Float, y:Float) {
            try { var spr = _getSpr(tag); if (spr != null) spr.setPosition(x, y); } catch(e:Dynamic) {}
        });
        set("setLuaSpriteScale", function(tag:String, x:Float, y:Float) {
            try { var spr = _getSpr(tag); if (spr != null) spr.scale.set(x, y); } catch(e:Dynamic) {}
        });
        set("setLuaSpriteAlpha", function(tag:String, alpha:Float) {
            try { var spr = _getSpr(tag); if (spr != null) spr.alpha = alpha; } catch(e:Dynamic) {}
        });
        set("setLuaSpriteVisible", function(tag:String, visible:Bool) {
            try { var spr = _getSpr(tag); if (spr != null) spr.visible = visible; } catch(e:Dynamic) {}
        });
        set("setLuaSpriteAngle", function(tag:String, angle:Float) {
            try { var spr = _getSpr(tag); if (spr != null) spr.angle = angle; } catch(e:Dynamic) {}
        });
        set("setLuaSpriteFlip", function(tag:String, flipX:Bool, flipY:Bool) {
            try { var spr = _getSpr(tag); if (spr != null) { spr.flipX = flipX; spr.flipY = flipY; } } catch(e:Dynamic) {}
        });
        set("setLuaSpriteColor", function(tag:String, color:Int) {
            try { var spr = _getSpr(tag); if (spr != null) spr.color = color; } catch(e:Dynamic) {}
        });
        set("setLuaSpriteBlend", function(tag:String, blend:String) {
            try { var spr = _getSpr(tag); if (spr != null) spr.blend = _blendFromString(blend); } catch(e:Dynamic) {}
        });
        set("setScrollFactor",   function(tag:String, scrollX:Float, ?scrollY:Null<Float>) {
            try {
                var spr = _getSpr(tag);
                if (spr != null) { if (scrollY == null) scrollY = scrollX; spr.scrollFactor.set(scrollX, scrollY); }
            } catch(e:Dynamic) {}
        });
        set("scaleObject",        function(tag:String, x:Float, y:Float) {
            if (_isProtectedHudTag(tag))
            {
                trace('[HScript:$scriptId] scaleObject: bloqueado -- "$tag" tiene escala protegida.');
                return;
            }
            // Flixel no ajusta origin/hitbox al escalar: sin updateHitbox() un escalado no uniforme deja el sprite desalineado.
            try { var spr = _getSpr(tag); if (spr != null) { spr.scale.set(x, y); spr.updateHitbox(); } } catch(e:Dynamic) {}
        });
        // Psych 1.0: resuelve cualquier FlxBasic (grupos como strumLineNotes incluidos) y usa remove(obj, true), sin dejar nulls.
        // Un sprite Lua agregado con addLuaSprite(tag, false) vive en el grupo "stage": se saca de ahí para no duplicarlo.
        set("setObjectOrder",     function(tag:String, order:Int, ?group:String) {
            try {
                chimera.backend.ParticleManager.forgetIntercepted(tag); // pasa a members: deja la capa de micro-sprites
                var ps = PlayState.instance;
                var obj = _resolveOrderObject(tag);
                if (ps == null || obj == null) { trace('[HScript:$scriptId] setObjectOrder: "$tag" no existe.'); return; }
                if (group != null && group.length > 0)
                {
                    var grp:Dynamic = Reflect.getProperty(ps, group);
                    if (grp == null) { trace('[HScript:$scriptId] setObjectOrder: grupo "$group" no existe.'); return; }
                    if (Std.isOfType(grp, Array))
                    {
                        var arr:Array<Dynamic> = cast grp;
                        arr.remove(obj);
                        arr.insert(Std.int(Math.max(0, Math.min(order, arr.length))), obj);
                    }
                    else
                    {
                        grp.remove(obj, true);
                        grp.insert(Std.int(Math.max(0, Math.min(order, grp.members.length))), obj);
                    }
                    return;
                }
                if (ps.stage != null && ps.stage.members.indexOf(cast obj) != -1) ps.stage.remove(cast obj, true);
                if (ps.members.indexOf(obj) != -1) ps.remove(obj, true);
                // Índice estilo Psych: se suma psychOrderOffset() por los objetos internos de Chimera al principio de members.
                ps.insert(Std.int(Math.max(0, Math.min(order + ps.psychOrderOffset(), ps.members.length))), obj);
            } catch(e:Dynamic) { trace('[HScript:$scriptId] setObjectOrder error: $e'); }
        });
        set("getObjectOrder",     function(tag:String, ?group:String):Int {
            try {
                var ps = PlayState.instance;
                var obj = _resolveOrderObject(tag);
                if (ps == null || obj == null) return -1;
                if (group != null && group.length > 0)
                {
                    var grp:Dynamic = Reflect.getProperty(ps, group);
                    if (grp == null) return -1;
                    if (Std.isOfType(grp, Array)) return (cast grp:Array<Dynamic>).indexOf(obj);
                    return grp.members.indexOf(obj);
                }
                var idx = ps.members.indexOf(obj);
                // Sprite Lua dentro del grupo "stage" (addLuaSprite front=false): se dibuja en la
                // posición del grupo stage dentro del estado.
                if (idx == -1 && ps.stage != null && ps.stage.members.indexOf(cast obj) != -1) idx = ps.members.indexOf(ps.stage);
                if (idx >= 0) idx = Std.int(Math.max(0, idx - ps.psychOrderOffset()));
                return idx;
            } catch(e:Dynamic) { return -1; }
        });
        set("setObjectCamera",    function(tag:String, camera:String) {
            try { var spr = _getSpr(tag); if (spr != null) spr.cameras = [getCamera(camera)]; } catch(e:Dynamic) {}
        });
        set("getObjectCamera", function(tag:String):String {
            try {
                var spr = _getSpr(tag);
                if (spr == null || PlayState.instance == null) return "none";
                if (spr.cameras == null || spr.cameras.length == 0) return "default";
                var cam = spr.cameras[0];
                if (cam == PlayState.instance.camGame) return "game";
                if (cam == PlayState.instance.camHUD) return "hud";
                if (cam == PlayState.instance.camOther) return "other";
                return "unknown";
            } catch(e:Dynamic) { return "error"; }
        });
        set("screenCenter",       function(tag:String, ?axes:Null<String>) {
            try {
                var spr = _getSpr(tag);
                if (spr != null)
                {
                    var ax = (axes == null) ? "xy" : StringTools.trim(axes).toLowerCase();
                    switch (ax)
                    {
                        case "x": spr.screenCenter(flixel.util.FlxAxes.X);
                        case "y": spr.screenCenter(flixel.util.FlxAxes.Y);
                        default: spr.screenCenter(flixel.util.FlxAxes.XY);
                    }
                }
            } catch(e:Dynamic) {}
        });
        set("updateHitbox",       function(tag:String) {
            try { var spr = _getSpr(tag); if (spr != null) spr.updateHitbox(); } catch(e:Dynamic) {}
        });
        set("setSpriteSize",      function(tag:String, w:Float, h:Float) {
            try { var spr = _getSpr(tag); if (spr != null) { spr.setGraphicSize(Std.int(w), Std.int(h)); spr.updateHitbox(); } } catch(e:Dynamic) {}
        });
        set("setBlendMode",       function(tag:String, blend:String) {
            try { var spr = _getSpr(tag); if (spr != null) spr.blend = _blendFromString(blend); } catch(e:Dynamic) {}
        });
        set("makeGraphic",        function(tag:String, ?w:Null<Int>, ?h:Null<Int>, ?color:Dynamic) {
            try {
                var gw:Int = (w == null) ? 256 : w;
                var gh:Int = (h == null) ? 256 : h;
                var gc:Int = color == null ? FlxColor.WHITE : _parseColor(color);

                // makeGraphic chico en ráfaga (partículas hechas a mano): el sprite recibe un recorte de una textura
                // compartida en vez de un bitmap propio, y addLuaSprite lo pasa a una capa de ParticleManager.
                if (chimera.backend.ParticleManager.autoInterceptEnabled && currentLuaScriptId != null && tag != null)
                {
                    var existingNow:FlxSprite = (PlayState.instance != null) ? PlayState.instance.getLuaSprite(tag) : null;
                    if (chimera.backend.ParticleManager.tryInterceptMicroSprite(currentLuaScriptId, tag, existingNow, gw, gh, gc))
                    {
                        PlayState.instance.exemptLuaSpriteFromLimit(tag);
                        return;
                    }
                }

                // Psych (FunkinLua.makeGraphic) opera sobre el sprite ya creado: conserva posición, escala, alpha y scrollFactor.
                var existing:FlxSprite = (PlayState.instance != null) ? PlayState.instance.getLuaSprite(tag) : null;
                if (existing == null && tag != null && PlayState.instance != null) existing = _resolveObjectRef(tag);
                if (existing != null)
                {
                    existing.makeGraphic(gw, gh, gc);
                    return;
                }
                var sprite = new FlxSprite();
                sprite.makeGraphic(gw, gh, gc);
                if (PlayState.instance != null) PlayState.instance.addLuaSprite(tag, sprite);
            } catch(e:Dynamic) { trace('[HScript:$scriptId] makeGraphic error: $e'); }
        });

        set("makeLuaText", function(tag:String, text:String, width:Float = 0, x:Float = 0, y:Float = 0) {
            try {
                if (tag != null) tag = tag.replace('.', ''); // Psych quita los puntos del tag.
                var txt:flixel.text.FlxText = (PlayState.instance != null) ? PlayState.instance.takePooledLuaText() : null;
                if (txt != null)
                {
                    txt.revive();
                    txt.setPosition(x, y);
                    txt.fieldWidth = width;
                    txt.text = text;
                    txt.alpha = 1; txt.visible = true; txt.angle = 0;
                    txt.scale.set(1, 1); txt.offset.set(0, 0);
                    txt.flipX = false; txt.flipY = false;
                    txt.shader = null; txt.blend = null; txt.clipRect = null;
                    txt.antialiasing = ClientPrefs.globalAntialiasing;
                }
                else txt = new flixel.text.FlxText(x, y, width, text, 16);
                // Psych (TextFunctions.makeLuaText): CENTER, borde OUTLINE negro de 2 px, scrollFactor 0 y camHUD por defecto.
                txt.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, CENTER, flixel.text.FlxText.FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
                txt.scrollFactor.set();
                txt.borderSize = 2;
                if (PlayState.instance != null)
                {
                    txt.cameras = [cast PlayState.instance.camHUD];
                    PlayState.instance.addLuaSprite(tag, txt);
                }
            } catch(e:Dynamic) { trace('[HScript:$scriptId] makeLuaText error: $e'); }
        });
        set("addLuaText", function(tag:String, front:Bool = true) {
            try { if (PlayState.instance != null) HScriptManager.instance.addLuaSpriteNow(tag, front); } catch(e:Dynamic) {}
        });
        set("setTextString", function(tag:String, text:Dynamic) {
            try { var t = cast(_getSpr(tag), flixel.text.FlxText); if (t != null) setTextThrottled(t, (text == null) ? "" : Std.string(text)); } catch(e:Dynamic) {}
        });
        set("setTextSize", function(tag:String, size:Float) {
            try { var t = cast(_getSpr(tag), flixel.text.FlxText); if (t != null) t.size = Std.int(size); } catch(e:Dynamic) {}
        });
        set("setTextColor", function(tag:String, color:Dynamic) {
            try { var t = cast(_getSpr(tag), flixel.text.FlxText); if (t != null) t.color = _parseColor(color); } catch(e:Dynamic) {}
        });
        set("setTextFont", function(tag:String, font:String) {
            try { var t = cast(_getSpr(tag), flixel.text.FlxText); if (t != null) t.font = Paths.font(font); } catch(e:Dynamic) {}
        });
        set("setTextAlignment", function(tag:String, align:String) {
            try {
                var t = cast(_getSpr(tag), flixel.text.FlxText);
                if (t != null) t.alignment = switch(align == null ? "" : StringTools.trim(align).toLowerCase()) { case "center": CENTER; case "right": RIGHT; case "justify": JUSTIFY; default: LEFT; };
            } catch(e:Dynamic) {}
        });
        // Portado de TextFunctions.hx (Psych Engine).
        set("setTextWidth", function(tag:String, width:Float) {
            try { var t = cast(_getSpr(tag), flixel.text.FlxText); if (t != null) t.fieldWidth = width; } catch(e:Dynamic) {}
        });
        set("setTextHeight", function(tag:String, height:Float) {
            try { var t = cast(_getSpr(tag), flixel.text.FlxText); if (t != null) t.fieldHeight = height; } catch(e:Dynamic) {}
        });
        set("setTextAutoSize", function(tag:String, value:Bool) {
            try { var t = cast(_getSpr(tag), flixel.text.FlxText); if (t != null) t.autoSize = value; } catch(e:Dynamic) {}
        });
        set("setTextBorder", function(tag:String, size:Float, color:Dynamic, style:String = "outline") {
            try {
                var t = cast(_getSpr(tag), flixel.text.FlxText);
                if (t == null) return;
                // Psych (TextFunctions + CoolUtil.setTextBorderFromString): size <= 0 quita el borde (NONE) aunque se pase un estilo.
                var st:String = (size > 0 && style != null) ? StringTools.trim(style).toLowerCase() : "none";
                t.borderStyle = switch (st) {
                    case "none": NONE;
                    case "shadow": SHADOW;
                    case "outline_fast", "outlinefast": OUTLINE_FAST;
                    default: OUTLINE;
                };
                if (size > 0) t.borderSize = size;
                t.borderColor = _parseColor(color);
            } catch(e:Dynamic) {}
        });
        set("setTextItalic", function(tag:String, italic:Bool) {
            try { var t = cast(_getSpr(tag), flixel.text.FlxText); if (t != null) t.italic = italic; } catch(e:Dynamic) {}
        });
        set("getTextString", function(tag:String):String {
            try { var t = cast(_getSpr(tag), flixel.text.FlxText); return (t != null) ? t.text : null; } catch(e:Dynamic) { return null; }
        });
        set("getTextSize", function(tag:String):Float {
            try { var t = cast(_getSpr(tag), flixel.text.FlxText); return (t != null) ? t.size : -1; } catch(e:Dynamic) { return -1; }
        });
        set("getTextFont", function(tag:String):String {
            try { var t = cast(_getSpr(tag), flixel.text.FlxText); return (t != null) ? t.font : null; } catch(e:Dynamic) { return null; }
        });
        set("getTextWidth", function(tag:String):Float {
            try { var t = cast(_getSpr(tag), flixel.text.FlxText); return (t != null) ? t.fieldWidth : 0; } catch(e:Dynamic) { return 0; }
        });
        set("getTextHeight", function(tag:String):Float {
            try { var t = cast(_getSpr(tag), flixel.text.FlxText); return (t != null) ? t.fieldHeight : 0; } catch(e:Dynamic) { return 0; }
        });

        // Portado de ExtraFunctions.hx (Psych Engine): guardado persistente por mod, archivos e input genérico.

        set("initSaveData", function(name:String, ?folder:String = "chimeramods") {
            try {
                if (!scriptSaves.exists(name)) {
                    var s = new FlxSave();
                    chimera.backend.SafeSave.bind(s, name, CoolUtil.getSavePath() + "/" + folder);
                    scriptSaves.set(name, s);
                } else {
                    trace('[HScript:$scriptId] initSaveData: Save "$name" ya estaba inicializado.');
                }
            } catch(e:Dynamic) { trace('[HScript:$scriptId] initSaveData error: $e'); }
        });
        set("flushSaveData", function(name:String) {
            try {
                if (scriptSaves.exists(name)) scriptSaves.get(name).flush();
                else trace('[HScript:$scriptId] flushSaveData: Save "$name" no inicializado.');
            } catch(e:Dynamic) {}
        });
        set("getDataFromSave", function(name:String, field:String, ?defaultValue:Dynamic = null):Dynamic {
            try {
                if (!scriptSaves.exists(name)) {
                    trace('[HScript:$scriptId] getDataFromSave: Save "$name" no inicializado.');
                    return defaultValue;
                }
                var data = scriptSaves.get(name).data;
                return Reflect.hasField(data, field) ? Reflect.field(data, field) : defaultValue;
            } catch(e:Dynamic) { return defaultValue; }
        });
        set("setDataFromSave", function(name:String, field:String, value:Dynamic) {
            try {
                if (!scriptSaves.exists(name)) {
                    trace('[HScript:$scriptId] setDataFromSave: Save "$name" no inicializado.');
                    return;
                }
                Reflect.setField(scriptSaves.get(name).data, field, value);
            } catch(e:Dynamic) {}
        });
        set("eraseSaveData", function(name:String) {
            try {
                if (scriptSaves.exists(name)) scriptSaves.get(name).erase();
                else trace('[HScript:$scriptId] eraseSaveData: Save "$name" no inicializado.');
            } catch(e:Dynamic) {}
        });

        set("checkFileExists", function(filename:String, ?absolute:Bool = false):Bool {
            try { return absolute ? FileSystem.exists(filename) : Paths.exists(filename); }
            catch(e:Dynamic) { return false; }
        });
        set("saveFile", function(path:String, content:String, ?absolute:Bool = false):Bool {
            try {
                var target = absolute ? path : Paths.mods(path);
                File.saveContent(target, content);
                return true;
            } catch(e:Dynamic) { trace('[HScript:$scriptId] saveFile error: $e'); return false; }
        });
        set("deleteFile", function(path:String, ?ignoreModFolders:Bool = false, ?absolute:Bool = false):Bool {
            try {
                var target = absolute ? path : (ignoreModFolders ? Paths.getPreloadPath(path) : Paths.mods(path));
                if (FileSystem.exists(target)) { FileSystem.deleteFile(target); return true; }
            } catch(e:Dynamic) { trace('[HScript:$scriptId] deleteFile error: $e'); }
            return false;
        });
        set("getTextFromFile", function(path:String):String {
            try { return Paths.getTextFromFile(path); } catch(e:Dynamic) { return null; }
        });
        set("directoryFileList", function(folder:String):Array<String> {
            var list:Array<String> = [];
            try {
                if (FileSystem.exists(folder))
                    for (f in FileSystem.readDirectory(folder))
                        if (!list.contains(f)) list.push(f);
            } catch(e:Dynamic) {}
            return list;
        });

        set("anyGamepadJustPressed", function(name:String):Bool {
            try { return FlxG.gamepads.anyJustPressed(name); } catch(e:Dynamic) { return false; }
        });
        set("anyGamepadPressed", function(name:String):Bool {
            try { return FlxG.gamepads.anyPressed(name); } catch(e:Dynamic) { return false; }
        });
        set("anyGamepadReleased", function(name:String):Bool {
            try { return FlxG.gamepads.anyJustReleased(name); } catch(e:Dynamic) { return false; }
        });
        set("gamepadAnalogX", function(id:Int, ?leftStick:Bool = true):Float {
            try {
                var c = FlxG.gamepads.getByID(id);
                if (c == null) return 0.0;
                return c.getXAxis(leftStick ? LEFT_ANALOG_STICK : RIGHT_ANALOG_STICK);
            } catch(e:Dynamic) { return 0.0; }
        });
        set("gamepadAnalogY", function(id:Int, ?leftStick:Bool = true):Float {
            try {
                var c = FlxG.gamepads.getByID(id);
                if (c == null) return 0.0;
                return c.getYAxis(leftStick ? LEFT_ANALOG_STICK : RIGHT_ANALOG_STICK);
            } catch(e:Dynamic) { return 0.0; }
        });
        set("gamepadJustPressed", function(id:Int, name:String):Bool {
            try {
                var c = FlxG.gamepads.getByID(id);
                return c != null && Reflect.getProperty(c.justPressed, name) == true;
            } catch(e:Dynamic) { return false; }
        });
        set("gamepadPressed", function(id:Int, name:String):Bool {
            try {
                var c = FlxG.gamepads.getByID(id);
                return c != null && Reflect.getProperty(c.pressed, name) == true;
            } catch(e:Dynamic) { return false; }
        });
        set("gamepadReleased", function(id:Int, name:String):Bool {
            try {
                var c = FlxG.gamepads.getByID(id);
                return c != null && Reflect.getProperty(c.justReleased, name) == true;
            } catch(e:Dynamic) { return false; }
        });

        set("getRandomInt", function(min:Int, ?max:Null<Int>, ?exclude:String = ""):Int {
            var realMax = (max == null) ? 2147483647 : max;
            var toExclude:Array<Int> = [];
            if (exclude != null && exclude.length > 0)
                for (part in exclude.split(",")) {
                    var n = Std.parseInt(part.trim());
                    if (n != null) toExclude.push(n);
                }
            return FlxG.random.int(min, realMax, toExclude);
        });
        set("getRandomFloat", function(min:Float, ?max:Null<Float>, ?exclude:String = ""):Float {
            var realMax = (max == null) ? 1.0 : max;
            var toExclude:Array<Float> = [];
            if (exclude != null && exclude.length > 0)
                for (part in exclude.split(",")) {
                    var n = Std.parseFloat(part.trim());
                    if (!Math.isNaN(n)) toExclude.push(n);
                }
            return FlxG.random.float(min, realMax, toExclude);
        });
        set("getRandomBool", function(?chance:Float = 50):Bool {
            return FlxG.random.bool(chance);
        });

        set("tonumber", function(v:Dynamic):Dynamic {
            if (v == null) return null;
            if (Std.isOfType(v, Float) || Std.isOfType(v, Int)) return v;
            var s = Std.string(v);
            var f = Std.parseFloat(s);
            return Math.isNaN(f) ? null : f;
        });
        set("tostring", function(v:Dynamic):String { return Std.string(v); });
        set("random",   function(min:Float = 0, max:Float = 1):Float { return FlxG.random.float(min, max); });
        set("cos",      function(v:Float):Float { return Math.cos(v); });
        set("sin",      function(v:Float):Float { return Math.sin(v); });
        set("getSongPosition", function():Float {
            return Conductor.songPosition;
        });

        function _buildEase(ease:Null<String>):Dynamic
        {
            if (ease == null || ease.length == 0) return FlxEase.linear;
            var psychEase = psychEaseByName(ease);
            if (psychEase != null) return psychEase;
            var fn = Reflect.field(FlxEase, ease);
            return (fn != null) ? fn : FlxEase.linear;
        }

        function _onTweenComplete(tag:String):Void
        {
            var realScriptId = (chimera.scripts.LuaRuntime.activeRuntime != null)
                ? chimera.scripts.LuaRuntime.activeRuntime.scriptId
                : (currentLuaScriptId != null ? currentLuaScriptId : scriptId);
            call(realScriptId, "onTweenCompleted", [tag]);
        }

        // VarTween lee el valor inicial durante update(), fuera del try del API. Valida también rutas anidadas
        // y valores finitos antes de registrar el tween para que un y dinámico no derribe el siguiente frame.
        function hasNumericField(obj:Dynamic, fieldPath:String):Bool
        {
            if (obj == null) return false;
            try
            {
                var parts = fieldPath.split(".");
                if (parts.length == 0) return false;
                var target:Dynamic = obj;
                for (i in 0...(parts.length - 1))
                {
                    target = Reflect.getProperty(target, parts[i]);
                    if (target == null) return false;
                }
                var value:Dynamic = Reflect.getProperty(target, parts[parts.length - 1]);
                return (Std.isOfType(value, Int) || Std.isOfType(value, Float)) && Math.isFinite(value);
            }
            catch (e:Dynamic) { return false; }
        }

        set("HUDslideL", function(toX:Float, duration:Float, ?ease:Null<String>) {
            try {
                var grp = Reflect.field(PlayState.instance, "hudGroup");
                if (grp != null) FlxTween.tween(grp, {x: toX}, duration, {ease: _buildEase(ease)});
            } catch(e:Dynamic) {}
        });
        set("HUDslideR", function(toX:Float, duration:Float, ?ease:Null<String>) {
            try {
                var grp = Reflect.field(PlayState.instance, "hudGroup");
                if (grp != null) FlxTween.tween(grp, {x: toX}, duration, {ease: _buildEase(ease)});
            } catch(e:Dynamic) {}
        });
        set("HUDslideU", function(toY:Float, duration:Float, ?ease:Null<String>) {
            try {
                var grp = Reflect.field(PlayState.instance, "hudGroup");
                if (grp != null && hasNumericField(grp, "y")) FlxTween.tween(grp, {y: toY}, duration, {ease: _buildEase(ease)});
                else if (grp != null) trace('[HScript:$scriptId] HUDslideU: hudGroup.y no es numérico; se omite');
            } catch(e:Dynamic) {}
        });
        set("getStrumX",    function(note:Int):Float { try { var s = getStrum(note); return s != null ? s.x : 0; } catch(e:Dynamic) { return 0; } });
        set("getStrumY",    function(note:Int):Float { try { var s = getStrum(note); return s != null ? s.y : 0; } catch(e:Dynamic) { return 0; } });
        set("setStrumX",    function(note:Int, x:Float) { try { var s = getStrum(note); if (s != null) s.x = x; } catch(e:Dynamic) {} });
        set("setStrumY",    function(note:Int, y:Float) { try { var s = getStrum(note); if (s != null) s.y = y; } catch(e:Dynamic) {} });
        set("setStrumAlpha",function(note:Int, a:Float) { try { var s = getStrum(note); if (s != null) s.alpha = a; } catch(e:Dynamic) {} });
        set("setStrumAngle",function(note:Int, a:Float) { try { var s = getStrum(note); if (s != null) s.angle = a; } catch(e:Dynamic) {} });

        set("setHealthBarColors", function(leftHex:Dynamic, rightHex:Dynamic) {
            try {
                if (PlayState.instance == null || PlayState.instance.healthBar == null) return;
                var parseHex = function(v:Dynamic):Int {
                    var s = Std.string(v);
                    if (s.indexOf("#") != 0 && s.indexOf("0x") != 0) s = "0xFF" + s;
                    return Std.parseInt(s);
                };
                PlayState.instance.healthBar.createFilledBar(parseHex(leftHex), parseHex(rightHex));
            } catch(e:Dynamic) {}
        });
        set("setShadersEnabled", function(enabled:Bool) {
            ShaderManager.instance.setEnabled(enabled);
        });

        // initLuaShader, setShaderFloat/Int/Bool/FloatArray, removeSpriteShader y los de cámara se registran más arriba:
        // no repetirlos acá, un set() posterior con el mismo nombre pisa al anterior.
        set("getShaderFloat", function(shaderName:String, prop:String):Float {
            try {
                var s = ShaderManager.instance.getShader(shaderName);
                if (s == null) return 0;
                var field = Reflect.field(s.data, prop);
                if (field != null && Reflect.hasField(field, "value")) return cast(Reflect.getProperty(s.data, prop).value[0], Float);
            } catch(e:Dynamic) {}
            return 0;
        });
        // Portado de ShaderFunctions.hx (Psych Engine).
        set("getShaderBool", function(shaderName:String, prop:String):Bool {
            try {
                var s = ShaderManager.instance.getShader(shaderName);
                if (s == null) return false;
                var field = Reflect.field(s.data, prop);
                if (field != null && Reflect.hasField(field, "value")) return cast(Reflect.getProperty(s.data, prop).value[0], Bool);
            } catch(e:Dynamic) {}
            return false;
        });
        set("getShaderInt", function(shaderName:String, prop:String):Int {
            try {
                var s = ShaderManager.instance.getShader(shaderName);
                if (s == null) return 0;
                var field = Reflect.field(s.data, prop);
                if (field != null && Reflect.hasField(field, "value")) return cast(Reflect.getProperty(s.data, prop).value[0], Int);
            } catch(e:Dynamic) {}
            return 0;
        });
        set("getShaderBoolArray", function(shaderName:String, prop:String):Array<Bool> {
            try {
                var s = ShaderManager.instance.getShader(shaderName);
                if (s == null) return [];
                var field = Reflect.field(s.data, prop);
                if (field != null && Reflect.hasField(field, "value")) {
                    var raw:Dynamic = Reflect.getProperty(s.data, prop).value;
                    return cast raw;
                }
            } catch(e:Dynamic) {}
            return [];
        });
        set("getShaderIntArray", function(shaderName:String, prop:String):Array<Int> {
            try {
                var s = ShaderManager.instance.getShader(shaderName);
                if (s == null) return [];
                var field = Reflect.field(s.data, prop);
                if (field != null && Reflect.hasField(field, "value")) {
                    var raw:Dynamic = Reflect.getProperty(s.data, prop).value;
                    return cast raw;
                }
            } catch(e:Dynamic) {}
            return [];
        });
        set("getShaderFloatArray", function(shaderName:String, prop:String):Array<Float> {
            try {
                var s = ShaderManager.instance.getShader(shaderName);
                if (s == null) return [];
                var field = Reflect.field(s.data, prop);
                if (field != null && Reflect.hasField(field, "value")) {
                    var raw:Dynamic = Reflect.getProperty(s.data, prop).value;
                    return cast raw;
                }
            } catch(e:Dynamic) {}
            return [];
        });

        set("setActorShader", function(tag:String, shaderName:String) {
            try {
                var spr = _getSpr(tag);
                if (spr != null) ShaderManager.instance.applyShaderToSprite(shaderName, spr);
            } catch(e:Dynamic) { trace('[HScript:$scriptId] setActorShader error: $e'); }
        });
        set("resetActorShader", function(tag:String) {
            try { var spr = _getSpr(tag); if (spr != null) ShaderManager.instance.removeShaderFromSprite(spr); } catch(e:Dynamic) {}
        });

        set("setCameraShader", function(?camName:Null<String>, shaderName:String) {
            if (camName == null) camName = "game";
            ShaderManager.instance.applyShaderToCamera(shaderName, getCamera(camName), false);
        });
        set("removeCameraShader", function(?camName:Null<String>, shaderName:String) {
            if (camName == null) camName = "game";
            ShaderManager.instance.removeShaderFromCamera(shaderName, getCamera(camName));
        });

        // API de shaders de Voiid Chronicles / VS Matt: initShader(nombre, ClaseEffect), setShaderProperty(nombre, prop, valor),
        // tweenShaderProperty(nombre, prop, valor, tiempo, ease = "linear", ?inicio). Sin .frag en el mod es un no-op silencioso.
        set("initShader", function(shaderName:String, ?effectClass:String):Bool {
            try
            {
                var ok = ShaderManager.instance.initEffectShader(shaderName, effectClass != null ? effectClass : shaderName);
                if (!ok) _warnOnce('$scriptId|initShader|$shaderName', '[HScript:$scriptId] initShader: sin .frag para "$effectClass" en el mod (efecto desactivado)');
                return ok;
            }
            catch (e:Dynamic) { trace('[HScript:$scriptId] initShader error: $e'); return false; }
        });
        set("setShaderProperty", function(shaderName:String, prop:String, value:Dynamic) {
            try { ShaderManager.instance.setUniform(shaderName, prop, value); } catch (e:Dynamic) {}
        });
        set("getShaderProperty", function(shaderName:String, prop:String):Dynamic {
            try { return ShaderManager.instance.getUniformFloat(shaderName, prop); } catch (e:Dynamic) { return null; }
        });
        set("tweenShaderProperty", function(shaderName:String, prop:String, value:Dynamic, time:Dynamic, ?easeStr:String, ?startVal:Dynamic) {
            try
            {
                var sm = ShaderManager.instance;
                if (!sm.hasShader(shaderName)) return;
                var to:Float = Std.isOfType(value, String) ? Std.parseFloat(value) : value;
                if (Math.isNaN(to)) return;
                var from:Null<Float> = null;
                if (startVal != null) { var sv:Float = Std.isOfType(startVal, String) ? Std.parseFloat(startVal) : startVal; if (!Math.isNaN(sv)) from = sv; }
                if (from == null) from = sm.getUniformFloat(shaderName, prop);
                if (from == null) from = 0;
                var dur:Float = Std.isOfType(time, String) ? Std.parseFloat(time) : time;
                if (Math.isNaN(dur) || dur <= 0) { sm.setUniform(shaderName, prop, to); return; }
                var ease:EaseFunction = psychEaseByName(easeStr != null ? easeStr : "linear");
                if (ease == null) ease = FlxEase.linear;
                // Voiid: tweens del mismo prop no se cancelan entre sí (el último en actualizarse gana).
                FlxTween.num(from, to, dur, {ease: ease, onComplete: function(_) { try { sm.setUniform(shaderName, prop, to); } catch (e:Dynamic) {} }},
                    function(v:Float) { try { sm.setUniform(shaderName, prop, v); } catch (e:Dynamic) {} });
            }
            catch (e:Dynamic) { trace('[HScript:$scriptId] tweenShaderProperty error: $e'); }
        });

        set("loadShader", function(name:String):Bool {
            return ShaderManager.instance.initLuaShader(name);
        });

        set("updateShader", function(?name:Null<String>) {
            try { if (PlayState.instance != null) PlayState.instance.reapplyGameShader(); } catch(e:Dynamic) {}
        });
        set("reapplyShader", function() {
            try { if (PlayState.instance != null) PlayState.instance.reapplyGameShader(); } catch(e:Dynamic) {}
        });

        set("getPerformanceLevel", function():Int {
            return chimera.backend.PerformanceManager.qualityLevel;
        });
        set("getParticleScale", function():Float {
            return chimera.backend.PerformanceManager.getParticleScale();
        });
        set("isFullQuality", function():Bool {
            return chimera.backend.PerformanceManager.isFullQuality();
        });
        set("precacheImage", function(image:String) {
            if (!allowScriptPrecache) { _limitNote(scriptId, "precacheImage"); return; }
            try {
                var g = Paths.image(image, null, chimera.backend.ModContext.activeModDir);
                if (g != null && PlayState.instance != null && PlayState.instance.graphicCache != null)
                    PlayState.instance.graphicCache.cacheGraphic(g);
            } catch(e:Dynamic) {}
        });
        set("precacheAnimatedSprite", function(image:String) {
            if (!allowScriptPrecache) { _limitNote(scriptId, "precacheAnimatedSprite"); return; }
            try {
                if (image == null || image.length == 0) return;
                var atlas = Paths.getSparrowAtlas(image, null, chimera.backend.ModContext.activeModDir);
                if (atlas != null && atlas.parent != null && PlayState.instance != null && PlayState.instance.graphicCache != null)
                    PlayState.instance.graphicCache.cacheGraphic(atlas.parent);
            } catch(e:Dynamic) {}
        });
        set("precacheSound", function(sound:String)  { if (!allowScriptPrecache) { _limitNote(scriptId, "precacheSound"); return; } try { Paths.sound(sound);  } catch(e:Dynamic) {} });
        set("precacheMusic", function(music:String)  { if (!allowScriptPrecache) { _limitNote(scriptId, "precacheMusic"); return; } try { Paths.music(music);  } catch(e:Dynamic) {} });
        set("precacheShader", function(shaderName:String) {
            if (!allowScriptPrecache) { _limitNote(scriptId, "precacheShader"); return; }
            try { ShaderManager.instance.loadShader(shaderName, shaderName); } catch(e:Dynamic) {}
        });
        // close(true): el script deja de recibir callbacks (patrón de Psych para stages que solo montan el fondo en onCreate).
        // Diferido con FlxTimer(0): no es seguro destruir el runtime mientras ese script sigue en la pila de llamada.
        set("close", function(?stopScript:Bool = true) {
            if (!stopScript) return;
            // currentLuaScriptId y no el scriptId del closure: la API Lua es compartida (buildSharedLuaApi) y el id capturado
            // es el del registro compartido, no el del script que llamó a close().
            var idToClose = (currentLuaScriptId != null) ? currentLuaScriptId : scriptId;
            new flixel.util.FlxTimer().start(0, function(_) {
                try { HScriptManager.instance.unloadScript(idToClose); }
                catch(e:Dynamic) {}
            });
        });
        set("runHaxeCode", function(?code:String) {
            // Reconoce el patrón "game.setOnLuas(a, b)" (argumentos desde getVar(...)[0]/[1]) en código generado en runtime
            // y lo redirige a PlayState.setOnLuas.
            if (code != null && code.indexOf("game.setOnLuas(") != -1)
            {
                try
                {
                    var ctxKey = currentLuaScriptId + ":setOnLuas_varHolder";
                    var varHolder = scriptContext.exists(ctxKey) ? scriptContext.get(ctxKey) : null;
                    if (varHolder != null && Std.isOfType(varHolder, Array))
                    {
                        var arr:Array<Dynamic> = cast varHolder;
                        if (arr.length >= 2 && PlayState.instance != null)
                            PlayState.instance.setOnLuas(Std.string(arr[0]), arr[1]);
                    }
                }
                catch (e:Dynamic) { trace('[HScriptManager] Error real ejecutando patrón setOnLuas interceptado: $e'); }
            }
            return null;
        });
        set("runHaxeFunction", function(funcName:String, ?args:Array<Dynamic>):Dynamic {
            // Funciones del bloque runHaxeCode de un mod de trail, transcriptas a Haxe nativo en chimera.scripts.FixRHC:
            // se reconocen por nombre y cantidad de argumentos.
            var handled = _tryFixRHC(funcName, args);
            if (handled) return null;

            trace('[HScript:$scriptId] runHaxeFunction("$funcName"): sin efecto — el bloque runHaxeCode que la hubiera definido fue recortado al cargar el script (no soportado por este engine, salvo los casos conocidos ya redirigidos a FixRHC).');
            return null;
        });
        // Psych addHaxeLibrary(libName, libPackage): importa la clase al intérprete de runHaxeCode del script Lua (o al propio .hx).
        set("addHaxeLibrary", function(libName:String, ?libPackage:String) {
            try {
                if (libName == null || libName.length == 0) return;
                var full = (libPackage != null && libPackage.length > 0) ? libPackage + "." + libName : libName;
                var v:Dynamic = _psychShimFor(full);
                if (v == null) v = resolveClassSafe(full);
                if (v == null) { try { v = Type.resolveEnum(full); } catch (e:Dynamic) {} }
                if (v == null) { trace('[HScript:$scriptId] addHaxeLibrary: "$full" no encontrada'); return; }
                if (interp != null) { interp.variables.set(libName, v); return; }
                var sid = currentLuaScriptId;
                var li = luaHaxeInterps.get(sid);
                if (li != null) li.variables.set(libName, v);
                else
                {
                    if (!luaPendingHaxeLibs.exists(sid)) luaPendingHaxeLibs.set(sid, new Map());
                    luaPendingHaxeLibs.get(sid).set(libName, v);
                }
            } catch (e:Dynamic) { trace('[HScript:$scriptId] addHaxeLibrary error: $e'); }
        });
        set("addCharacterToList", function(charName:String, ?role:String = null) {
            try { Paths.getSparrowAtlas('characters/$charName'); } catch(e:Dynamic) {}
            try { if (PlayState.instance != null) PlayState.instance.requestPrewarmCharacter(charName); } catch(e:Dynamic) {}
        });

        set("getInstrumentalBass", chimera.backend.AudioAnalyzer.getInstrumentalBass);
        set("getInstrumentalBassOnsetTime", chimera.backend.AudioAnalyzer.getInstrumentalBassOnsetTime);
        set("getInstrumentalBassOnsetAge", chimera.backend.AudioAnalyzer.getInstrumentalBassOnsetAge);
        set("setTrailEnabled", function(role:String, enabled:Bool) {
            try {
                var t = _getTrailByRole(role);
                if (t != null) t.setEnabled(enabled);
            } catch(e:Dynamic) {}
        });
        // alpha: opacidad del blur; life: duración (s) de la pose anterior; delay: sin efecto, se conserva por compatibilidad;
        // exposure (s), maxBlur (px), poseAlpha. Un argumento nulo conserva el valor actual.
        set("setTrailConfig", function(role:String, ?alpha:Float, ?life:Float, ?delay:Float, ?exposure:Float, ?maxBlur:Float, ?poseAlpha:Float) {
            try {
                var t = _getTrailByRole(role);
                if (t != null) t.configure(alpha, exposure, maxBlur, poseAlpha, life);
            } catch(e:Dynamic) {}
        });
        set("resetTrailConfig", function(role:String) {
            try {
                var t = _getTrailByRole(role);
                if (t != null) t.resetConfig();
            } catch(e:Dynamic) {}
        });
        set("clearTrail", function(role:String) {
            try {
                var t = _getTrailByRole(role);
                if (t != null) t.clear();
            } catch(e:Dynamic) {}
        });

        set("setText", function(tag:String, text:String) {
            try { var obj = _getSpr(tag); if (Std.isOfType(obj, FlxText)) cast(obj, FlxText).text = text; } catch(e:Dynamic) {}
        });
        set("setTextFormat", function(tag:String, font:String, size:Int, color:Int, alignment:String = "left") {
            try {
                var obj = _getSpr(tag);
                if (Std.isOfType(obj, FlxText))
                {
                    var txt:FlxText = cast obj;
                    txt.setFormat(font != null ? font : null, size, color, alignment);
                }
            } catch(e:Dynamic) {}
        });

        // API Lua de Psych 1.0.4: startVideo(videoFile, canSkip = true, forMidSong = false, shouldLoop = false, playOnLoad = true).
        // PlayState.startVideo recibe (forMidSong, canSkip), en orden inverso. 0.7.3 solo pasa videoFile. Devuelve true como Psych.
        set("startVideo", function(name:String, ?canSkip:Dynamic, ?forMidSong:Dynamic, ?loop:Dynamic, ?playOnLoad:Dynamic):Bool {
            try {
                if (PlayState.instance == null) return false;
                PlayState.instance.startVideo(name, forMidSong == true, canSkip != false, loop == true, playOnLoad != false);
                return true;
            } catch(e:Dynamic) { trace('[HScriptManager] Error en startVideo("$name"): $e'); }
            return false;
        });

        set("markCutsceneSeen", function() {
            try {
                PlayState.seenCutscene = true; // Solo dura la sesión, como en Psych: no se persiste.
            } catch(e:Dynamic) { trace('[HScriptManager] Error en markCutsceneSeen(): $e'); }
        });

        set("createTimer", function(duration:Float, onComplete:Dynamic, ?loops:Null<Int>) {
            if (loops == null) loops = 1;
            try {
                var t = new FlxTimer();
                t.start(duration, function(_) { if (onComplete != null) Reflect.callMethod(null, onComplete, []); }, loops);
            } catch(e:Dynamic) {}
        });
        set("runTimer", function(tag:String, durationRaw:Dynamic, loopsRaw:Dynamic = 1) {
            try {
                // duration y loops pueden llegar como string desde Lua (mods con split propio que no convierten a número).
                var duration:Float = Std.isOfType(durationRaw, String) ? Std.parseFloat(cast durationRaw) : cast durationRaw;
                if (Math.isNaN(duration)) duration = 0;
                var parsedLoops:Null<Int> = Std.isOfType(loopsRaw, String) ? Std.parseInt(cast loopsRaw) : cast loopsRaw;
                var loops:Int = (parsedLoops == null) ? 1 : parsedLoops;
                // Se captura el id del script al momento de la llamada: el scriptId del closure es siempre "__lua_shared__" (API compartida),
                // que no existe como script registrado, y onTimerCompleted no llegaría a ningún script.
                var realScriptId = (chimera.scripts.LuaRuntime.activeRuntime != null)
                    ? chimera.scripts.LuaRuntime.activeRuntime.scriptId
                    : (currentLuaScriptId != null ? currentLuaScriptId : scriptId);
                // Psych 0.7.3 runTimer: en Lua el tag es global y onTimerCompleted(tag, loops, loopsLeft) va a todos los scripts Lua.
                // El timer solo sale del registro al terminar (tmr.finished), así cancelTimer detiene timers con loops > 1 o infinitos.
                var fromLua:Bool = luaRuntimes.exists(realScriptId);
                var ownerId:String = fromLua ? LUA_TIMER_OWNER : realScriptId;
                cancelNamedTimer(ownerId, tag);
                var t = new FlxTimer();
                var key = ownerId + "::" + tag;
                activeTimers.set(key, t);
                t.start(duration, function(timer:FlxTimer) {
                    if (timer.finished && activeTimers.get(key) == timer) activeTimers.remove(key);
                    var args:Array<Dynamic> = [tag, timer.loops, timer.loopsLeft];
                    if (fromLua)
                    {
                        for (id in [for (k in luaRuntimes.keys()) k]) call(id, "onTimerCompleted", args);
                    }
                    else call(realScriptId, "onTimerCompleted", args);
                }, loops);
            } catch(e:Dynamic) {}
        });
        set("cancelTimer", function(tag:String) {
            var realScriptId = (chimera.scripts.LuaRuntime.activeRuntime != null)
                ? chimera.scripts.LuaRuntime.activeRuntime.scriptId
                : (currentLuaScriptId != null ? currentLuaScriptId : scriptId);
            cancelNamedTimer(luaRuntimes.exists(realScriptId) ? LUA_TIMER_OWNER : realScriptId, tag);
        });

        // Portado de ReflectionFunctions.hx (Psych Engine). Resuelve clases por nombre (Type.resolveClass) sin sandbox,
        // igual que Psych.

        set("createInstance", function(variableToSave:String, className:String, ?args:Array<Dynamic>):Bool {
            try {
                variableToSave = variableToSave.trim().replace(".", "");
                if (scriptCreatedInstances.exists(variableToSave) || (PlayState.instance != null && PlayState.instance.variables.get(variableToSave) != null)) {
                    trace('[HScript:$scriptId] createInstance: "$variableToSave" ya está en uso.');
                    return false;
                }
                var cls = resolveClassSafe(className);
                if (cls == null) {
                    trace('[HScript:$scriptId] createInstance: Clase "$className" no encontrada.');
                    return false;
                }
                var obj = Type.createInstance(cls, _parseInstanceArgs(args));
                if (obj == null) {
                    trace('[HScript:$scriptId] createInstance: Falló crear "$variableToSave" (argumentos incorrectos?).');
                    return false;
                }
                scriptCreatedInstances.set(variableToSave, obj);
                if (PlayState.instance != null) PlayState.instance.variables.set(variableToSave, obj);
                return true;
            } catch(e:Dynamic) { trace('[HScript:$scriptId] createInstance error: $e'); return false; }
        });

        set("getInstance", function(variableName:String):Dynamic {
            return _lookupInstance(variableName);
        });

        set("addInstance", function(objectName:String, ?inFront:Bool = false):Void {
            try {
                var obj = _lookupInstance(objectName);
                if (obj == null || PlayState.instance == null) {
                    trace('[HScript:$scriptId] addInstance: "$objectName" no existe.');
                    return;
                }
                if (Std.isOfType(obj, FlxSprite))
                {
                    PlayState.instance.addLuaSprite(objectName, cast obj);
                    // Psych: addInstance agrega el objeto al estado (inFront -> arriba; si no, detrás de los personajes).
                    HScriptManager.instance.addLuaSpriteNow(objectName, inFront);
                }
            } catch(e:Dynamic) { trace('[HScript:$scriptId] addInstance error: $e'); }
        });

        set("callMethod", function(funcToRun:String, ?args:Array<Dynamic>):Dynamic {
            try {
                var split = funcToRun.split(".");
                var parent:Dynamic = PlayState.instance;
                var root = (split.length > 0) ? _lookupInstance(split[0]) : null;
                if (root != null) {
                    parent = root;
                    split.shift();
                }
                return _callMethodFromObject(parent, split.join("."), _parseInstanceArgs(args));
            } catch(e:Dynamic) { trace('[HScript:$scriptId] callMethod error: $e'); return null; }
        });

        set("callMethodFromClass", function(className:String, funcToRun:String, ?args:Array<Dynamic>):Dynamic {
            try {
                var cls = resolveClassSafe(className);
                if (cls == null) {
                    trace('[HScript:$scriptId] callMethodFromClass: Clase "$className" no encontrada.');
                    return null;
                }
                return _callMethodFromObject(cls, funcToRun, _parseInstanceArgs(args));
            } catch(e:Dynamic) { trace('[HScript:$scriptId] callMethodFromClass error: $e'); return null; }
        });

        set("addToGroup", function(groupPath:String, tag:String, ?index:Int = -1):Void {
            try {
                var obj = _getSpr(tag);
                if (obj == null) {
                    trace('[HScript:$scriptId] addToGroup: Objeto "$tag" no válido.');
                    return;
                }
                var groupOrArray = getNestedProperty(groupPath, PlayState.instance);
                if (groupOrArray == null) {
                    trace('[HScript:$scriptId] addToGroup: Grupo/Array "$groupPath" no encontrado.');
                    return;
                }
                if (Std.isOfType(groupOrArray, Array)) {
                    var arr:Array<Dynamic> = cast groupOrArray;
                    if (index < 0) arr.push(obj); else arr.insert(index, obj);
                } else {
                    // Llamada dinámica directa como Psych: Reflect.hasField no detecta métodos de instancias de clase (FlxGroup) en cpp.
                    var g:Dynamic = groupOrArray;
                    if (index < 0) g.add(obj); else g.insert(index, obj);
                }
            } catch(e:Dynamic) { trace('[HScript:$scriptId] addToGroup error: $e'); }
        });

        set("removeFromGroup", function(groupPath:String, ?index:Int = -1, ?tag:String = null, ?destroy:Bool = true):Void {
            try {
                var obj:Dynamic = (tag != null) ? _getSpr(tag) : null;
                var groupOrArray = getNestedProperty(groupPath, PlayState.instance);
                if (groupOrArray == null) {
                    trace('[HScript:$scriptId] removeFromGroup: Grupo/Array "$groupPath" no encontrado.');
                    return;
                }
                if (Std.isOfType(groupOrArray, Array)) {
                    var arr:Array<Dynamic> = cast groupOrArray;
                    var target = (obj != null) ? obj : ((index >= 0 && index < arr.length) ? arr[index] : null);
                    if (target != null) {
                        arr.remove(target);
                        if (destroy) try { (target:Dynamic).destroy(); } catch(e2:Dynamic) {}
                    }
                } else {
                    // Acceso dinámico directo: Reflect.hasField no ve métodos ni propiedades de clase en cpp.
                    var g:Dynamic = groupOrArray;
                    var members:Array<Dynamic> = g.members;
                    var target:Dynamic = (obj != null) ? obj : ((index >= 0 && members != null && index < members.length) ? members[index] : null);
                    if (target != null) {
                        g.remove(target, true);
                        if (destroy) target.destroy();
                    }
                }
            } catch(e:Dynamic) { trace('[HScript:$scriptId] removeFromGroup error: $e'); }
        });
        set("keyboardJustPressed", function(keyName:String):Bool {
            try {
                var key = flixel.input.keyboard.FlxKey.fromString(keyName.toUpperCase());
                return key != flixel.input.keyboard.FlxKey.NONE && FlxG.keys.anyJustPressed([key]);
            } catch(e:Dynamic) { return false; }
        });
        set("keyboardPressed", function(keyName:String):Bool {
            try {
                var key = flixel.input.keyboard.FlxKey.fromString(keyName.toUpperCase());
                return key != flixel.input.keyboard.FlxKey.NONE && FlxG.keys.anyPressed([key]);
            } catch(e:Dynamic) { return false; }
        });
        set("keyboardReleased", function(keyName:String):Bool {
            try {
                var key = flixel.input.keyboard.FlxKey.fromString(keyName.toUpperCase());
                return key != flixel.input.keyboard.FlxKey.NONE && FlxG.keys.anyJustReleased([key]);
            } catch(e:Dynamic) { return false; }
        });
        // Psych: aceptan un nombre de dirección ("left", "down"...) o un índice numérico de columna (keyJustPressed(noteData)).
        set("keyJustPressed", function(key:Dynamic):Bool { return _resolveKeyCheck(key, "justPressed"); });
        set("keyPressed", function(key:Dynamic):Bool { return _resolveKeyCheck(key, "pressed"); });
        set("keyJustReleased", function(key:Dynamic):Bool { return _resolveKeyCheck(key, "justReleased"); });
        // Psych: keyReleased equivale a "just released".
        set("keyReleased", function(key:Dynamic):Bool { return _resolveKeyCheck(key, "justReleased"); });
        set("getColorFromRGB", function(r:Int, g:Int, b:Int):Int    { return FlxColor.fromRGB(r, g, b);     });
        set("getColorFromString", function(str:String):Int          { return colorFromStringPsych(str);     });
        set("lerpVal",         function(a:Float, b:Float, t:Float):Float { return FlxMath.lerp(a, b, t);   });
        set("clampVal",        function(v:Float, min:Float, max:Float):Float { return FlxMath.bound(v, min, max); });
        set("roundDecimal",    function(v:Float, decimals:Int):Float { return FlxMath.roundDecimal(v, decimals); });
        set("mathFmod",        function(a:Float, b:Float):Float { return a - Math.floor(a / b) * b; });
        set("mathModf",        function(a:Float):Array<Dynamic> { var i = Math.floor(a); return [i, a - i]; });
        set("osClock",         function():Float { return haxe.Timer.stamp(); });
        set("osTime",          function():Float { return Date.now().getTime() / 1000; });

        set("tableInsert",   function(t:Array<Dynamic>, ?pos:Dynamic, ?val:Dynamic) {
            try {
                if (val == null) { t.push(pos); }
                else { var p:Int = Std.int(pos); t.insert(p, val); }
            } catch(e:Dynamic) {}
        });
        set("tableRemove",   function(t:Array<Dynamic>, ?pos:Null<Int>):Dynamic {
            try { return (pos == null) ? t.pop() : t.splice(pos, 1)[0]; } catch(e:Dynamic) { return null; }
        });
        set("tableSort",     function(t:Array<Dynamic>, ?comp:Dynamic) {
            try { t.sort(comp != null ? comp : function(a:Dynamic, b:Dynamic) return Reflect.compare(a, b)); } catch(e:Dynamic) {}
        });
        set("tableConcat",   function(t:Array<Dynamic>, sep:String = "", i:Int = 0, ?j:Null<Int>):String {
            try { var end = j != null ? j : t.length - 1; return [for (k in i...(end+1)) Std.string(t[k])].join(sep); } catch(e:Dynamic) { return ""; }
        });
        set("tableGetn",     function(t:Array<Dynamic>):Int { return t != null ? t.length : 0; });
        set("stringSub",     function(s:String, i:Int, ?j:Null<Int>):String {
            try { var end = j != null ? j : s.length; return s.substring(i > 0 ? i-1 : 0, end); } catch(e:Dynamic) { return s; }
        });
        set("stringLen",     function(s:String):Int    { return s != null ? s.length : 0; });
        set("stringLower",   function(s:String):String { return s != null ? s.toLowerCase() : ""; });
        set("stringUpper",   function(s:String):String { return s != null ? s.toUpperCase() : ""; });
        set("stringRep",     function(s:String, n:Int, ?sep:Null<String>):String {
            var result = "";
            var spacer = sep != null ? sep : "";
            for (i in 0...n) { if (i > 0) result += spacer; result += s; }
            return result;
        });
        set("stringReverse", function(s:String):String {
            if (s == null) return "";
            var r = ""; for (i in 0...s.length) r = s.charAt(i) + r; return r;
        });
        set("stringByte",    function(s:String, ?i:Null<Int>):Int { return s != null && s.length > 0 ? s.charCodeAt(i != null ? i-1 : 0) : 0; });
        set("stringChar",    function(code:Int):String { return String.fromCharCode(code); });
        set("stringFind",    function(s:String, pattern:String, ?init:Null<Int>):Int {
            if (s == null || pattern == null) return -1;
            var start = init != null ? init - 1 : 0;
            return s.indexOf(pattern, start) + 1;  // Índice base 1 como Lua; 0 = no encontrado.
        });
        set("stringFormat",  function(fmt:String, ?args:Array<Dynamic>):String {
            if (args == null) return fmt;
            var result = fmt;
            for (arg in args)
            {
                result = new EReg("%[sdif]", "").replace(result, Std.string(arg));
            }
            return result;
        });
        set("stringGsub",   function(s:String, pattern:String, repl:Dynamic):String {
            try {
                if (Std.isOfType(repl, String))
                    return StringTools.replace(s, pattern, cast repl);
                return s;
            } catch(e:Dynamic) { return s; }
        });
        set("stringMatch",   function(s:String, pattern:String):Null<String> {
            try { var r = new EReg(pattern, ""); return r.match(s) ? r.matched(0) : null; } catch(e:Dynamic) { return null; }
        });

        set("luaPcall",   function(fn:Dynamic, ?args:Array<Dynamic>):Array<Dynamic> {
            try { var r = Reflect.callMethod(null, fn, args != null ? args : []); return [true, r]; }
            catch(e:Dynamic) { return [false, Std.string(e)]; }
        });
        set("luaError",   function(msg:Dynamic) { throw Std.string(msg); });
        set("luaAssert",  function(v:Dynamic, ?msg:Null<String>) { if (!v) throw (msg != null ? msg : "assertion failed"); });
        set("unpack",     function(t:Array<Dynamic>, ?i:Null<Int>, ?j:Null<Int>):Array<Dynamic> {
            var start = i != null ? i-1 : 0;
            var end   = j != null ? j   : t.length;
            return t.slice(start, end);
        });
        // ipairs/pairs no se sobrescriben: son de la librería base de Lua (LuaL.openlibs). Una versión en Haxe rompe el
        // protocolo de iteradores (ipairs devuelve función iteradora + tabla + índice inicial, no un Array).

        set("setGlobal", function(key:String, value:Dynamic) {
            if (scriptGlobals.exists(scriptId)) scriptGlobals.get(scriptId).set(key, value);
        });
        set("getGlobal", function(key:String):Dynamic {
            if (scriptGlobals.exists(scriptId)) return scriptGlobals.get(scriptId).get(key);
            return null;
        });
        set("setVar", function(key:String, value:Dynamic) {
            try {
                if (PlayState.instance != null) PlayState.instance.variables.set(key, value);
                if (scriptGlobals.exists(scriptId)) scriptGlobals.get(scriptId).set(key, value);
            } catch(e:Dynamic) {}
            return value;
        });
        set("getVar", function(key:String):Dynamic {
            try {
                if (PlayState.instance != null && PlayState.instance.variables.exists(key)) return PlayState.instance.variables.get(key);
                if (scriptGlobals.exists(scriptId)) return scriptGlobals.get(scriptId).get(key);
            } catch(e:Dynamic) {}
            return null;
        });
        set("removeVar", function(key:String):Bool {
            try {
                var had = PlayState.instance != null && PlayState.instance.variables.remove(key);
                if (scriptGlobals.exists(scriptId) && scriptGlobals.get(scriptId).remove(key)) had = true;
                return had;
            } catch(e:Dynamic) { return false; }
        });
        set("stringTrim", function(s:String):String { return s != null ? StringTools.trim(s) : ""; });
        set("stringSplit", function(s:String, sep:String):Array<String> { return s != null ? s.split(sep) : []; });
        set("stringStartsWith", function(s:String, start:String):Bool { return s != null && start != null && StringTools.startsWith(s, start); });
        set("stringEndsWith", function(s:String, end:String):Bool { return s != null && end != null && StringTools.endsWith(s, end); });
        set("luaSpriteExists", function(tag:String):Bool {
            return PlayState.instance != null && PlayState.instance.getLuaSprite(tag) != null;
        });
        // Los textos Lua (makeLuaText) se guardan en el mismo Map que los sprites: la comprobación es la de luaSpriteExists.
        set("luaTextExists", function(tag:String):Bool {
            return PlayState.instance != null && PlayState.instance.getLuaSprite(tag) != null;
        });
        set("objectPlayAnimation", function(tag:String, anim:String, ?forced:Null<Bool>, ?startFrame:Null<Int>) {
            if (forced == null) forced = false;
            var sf:Int = (startFrame != null) ? startFrame : 0;
            try {
                var spr = _getSpr(tag);
                if (spr == null) return;
                if (spr.animation.getByName(anim) != null)
                {
                    spr.animation.play(anim, forced, false, sf);
                    return;
                }
                var realMatch = _findRegisteredAnimNormalizedForSprite(spr, anim);
                if (realMatch != null) spr.animation.play(realMatch, forced, false, sf);
            } catch(e:Dynamic) {}
        });
        set("setLuaSpriteScrollFactor", function(tag:String, x:Float, ?y:Null<Float>) {
            try { var spr = _getSpr(tag); if (spr != null) spr.scrollFactor.set(x, y != null ? y : x); } catch(e:Dynamic) {}
        });
        set("getMidpointX", function(tag:String):Float {
            try { var spr = _getSpr(tag); return spr != null ? spr.getMidpoint().x : 0; } catch(e:Dynamic) { return 0; }
        });
        set("getMidpointY", function(tag:String):Float {
            try { var spr = _getSpr(tag); return spr != null ? spr.getMidpoint().y : 0; } catch(e:Dynamic) { return 0; }
        });
        set("tableCopy", function(t:Array<Dynamic>):Array<Dynamic> { return t != null ? t.copy() : []; });
        set("cameraSetTarget", function(target:Dynamic, ?cam:Null<String>, lerp:Float = 0.08):Bool {
            try {
                var obj:FlxObject = null;
                // Psych 1.0: con 'gf'/'dad'/'opponent'/otro string no se fija la cámara al personaje; solo mueve camFollow al punto
                // de foco y la siguiente sección la vuelve a mover. Sprites Lua y objetos usan follow().
                if (Std.isOfType(target, String) && PlayState.instance != null && PlayState.instance.getLuaSprite(Std.string(target)) == null)
                {
                    var ps = PlayState.instance;
                    if (ps.cameraFollowOverride)
                    {
                        ps.cameraFollowOverride = false;
                        ps.camGame.follow(ps.camFollowPos, LOCKON, ps.camGameFollowLerp);
                    }
                    var isDad:Bool = false;
                    switch (StringTools.trim(Std.string(target)).toLowerCase())
                    {
                        case "gf", "girlfriend": ps.moveCameraToGirlfriend();
                        case "dad", "opponent":  ps.moveCamera(true); isDad = true;
                        default:                 ps.moveCamera(false);
                    }
                    return isDad;
                }
                if (Std.isOfType(target, String))
                {
                    var name:String = cast target;
                    obj = switch (name.toLowerCase())
                    {
                        case "boyfriend", "bf": PlayState.instance.boyfriend;
                        case "dad", "opponent": PlayState.instance.dad;
                        case "gf", "girlfriend": PlayState.instance.gf;
                        default: cast _getSpr(name);
                    }
                }
                else obj = cast target;
                if (obj != null)
                {
                    // cameraFollowOverride evita que moveCameraSection() compita con este target manual; restoreCameraFollow lo revierte.
                    if (PlayState.instance != null) PlayState.instance.cameraFollowOverride = true;
                    getCamera(cam != null ? cam : "game").follow(obj, LOCKON, lerp);
                }
            } catch(e:Dynamic) {}
            return false;
        });
        set("restoreCameraFollow", function(?cam:Null<String>, ?lerp:Null<Float>) {
            try {
                if (PlayState.instance == null) return;
                PlayState.instance.cameraFollowOverride = false;
                getCamera(cam != null ? cam : "game").follow(PlayState.instance.camFollowPos, LOCKON, lerp != null ? lerp : PlayState.instance.camGameFollowLerp);
            } catch(e:Dynamic) {}
        });
        set("refreshVisualChartCamera", function() {
            if (PlayState.instance != null) PlayState.instance.refreshVisualChartCamera();
        });
        set("addVisualLegacyShader", function(id:String, camera:String, asset:String, amount:Float):Bool {
            var shaders = ShaderManager.instance;
            if (!shaders.isEnabled()) return false;
            var effect = switch (asset)
            {
                case "legacy_greyscale": chimera.backend.LegacyShaderEffects.greyscale();
                case "legacy_invert": chimera.backend.LegacyShaderEffects.invert();
                case "legacy_scanline": chimera.backend.LegacyShaderEffects.scanline(false);
                case "legacy_vcr": chimera.backend.LegacyShaderEffects.vcr(Math.max(0, Math.min(1, amount)), true, true, false);
                case "legacy_glitch": chimera.backend.LegacyShaderEffects.glitch(0.25, 0.35, Math.max(0, Math.min(0.15, amount)));
                case "legacy_distortion": chimera.backend.LegacyShaderEffects.distortBG(0.25, 0.35, Math.max(0, Math.min(0.15, amount)));
                case "legacy_chromatic": chimera.backend.LegacyShaderEffects.chromatic(Math.max(0, Math.min(0.05, amount)));
                case "legacy_tiltshift": chimera.backend.LegacyShaderEffects.tiltshift(Math.max(0, Math.min(2, amount)), 1);
                case "legacy_pulse": chimera.backend.LegacyShaderEffects.pulse(0.25, 0.35, Math.max(0, Math.min(0.15, amount)));
                case "legacy_bloom": chimera.backend.LegacyShaderEffects.bloom(Math.max(0, Math.min(2, amount)), 1);
                default: null;
            };
            if (effect == null || effect.shader == null) return false;
            shaders.applyShaderInstanceToCamera(id, effect.shader, getCamera(camera), false);
            return true;
        });
        set("snapCameraToTarget", function(?cam:Null<String>) {
            try { getCamera(cam != null ? cam : "game").snapToTarget(); } catch(e:Dynamic) {}
        });
        set("closeScript", function() { unloadScript(scriptId); });

        // Este bloque va al final de registerAPI para sobrescribir registros anteriores del mismo nombre (HScript y Lua).
        function _n(v:Dynamic, def:Float):Float
        {
            if (v == null) return def;
            var f:Float = Std.parseFloat(Std.string(v));
            return Math.isNaN(f) ? def : f;
        }
        function _toIntArray(v:Dynamic):Array<Int>
        {
            var out:Array<Int> = [];
            if (v == null) return out;
            if (Std.isOfType(v, String))
            {
                for (p in cast(v, String).split(","))
                {
                    var n:Null<Int> = Std.parseInt(StringTools.trim(p));
                    if (n != null) out.push(n);
                }
            }
            else if (Std.isOfType(v, Array))
            {
                var arr:Array<Dynamic> = cast v;
                for (x in arr)
                {
                    var n:Null<Int> = Std.parseInt(StringTools.trim(Std.string(x)));
                    if (n != null) out.push(n);
                }
            }
            return out;
        }

        // Psych: playSound(sound, volume, tag, loop). La firma legacy playSound(sound, volume, loop:Bool) sigue soportada:
        // el 3.er argumento Bool se interpreta como loop, String como tag.
        set("playSound", function(soundName:String, ?volume:Null<Float>, ?tagOrLoop:Dynamic, ?loop:Null<Bool>):Dynamic {
            try {
                var vol:Float = (volume == null) ? 1 : volume;
                var tag:String = null;
                var lp:Bool = (loop == true);
                if (Std.isOfType(tagOrLoop, Bool)) lp = (tagOrLoop == true);
                else if (tagOrLoop != null) tag = Std.string(tagOrLoop);
                return chimera.scripts.LuaSounds.play(soundName, vol, tag, lp);
            } catch(e:Dynamic) { trace('[HScript:$scriptId] playSound error: $e'); return null; }
        });
        set("stopSound", function(?snd:Dynamic) {
            try {
                if (snd != null && Std.isOfType(snd, FlxSound)) { cast(snd, FlxSound).stop(); return; }
                chimera.scripts.LuaSounds.stop(snd == null ? "" : Std.string(snd));
            } catch(e:Dynamic) {}
        });
        set("pauseSound", function(?snd:Dynamic) {
            try {
                if (snd != null && Std.isOfType(snd, FlxSound)) { cast(snd, FlxSound).pause(); return; }
                chimera.scripts.LuaSounds.pause(snd == null ? "" : Std.string(snd));
            } catch(e:Dynamic) {}
        });
        set("resumeSound", function(?snd:Dynamic) {
            try {
                if (snd != null && Std.isOfType(snd, FlxSound)) { cast(snd, FlxSound).resume(); return; }
                chimera.scripts.LuaSounds.resume(snd == null ? "" : Std.string(snd));
            } catch(e:Dynamic) {}
        });
        set("soundFadeIn", function(?tag:String, ?duration:Dynamic, ?fromValue:Dynamic, ?toValue:Dynamic) {
            try { chimera.scripts.LuaSounds.fadeIn(tag, _n(duration, 1), _n(fromValue, 0), _n(toValue, 1)); } catch(e:Dynamic) {}
        });
        set("soundFadeOut", function(?tag:String, ?duration:Dynamic, ?toValue:Dynamic) {
            try { chimera.scripts.LuaSounds.fadeOut(tag, _n(duration, 1), _n(toValue, 0)); } catch(e:Dynamic) {}
        });
        set("soundFadeCancel", function(?tag:String) {
            try { chimera.scripts.LuaSounds.fadeCancel(tag); } catch(e:Dynamic) {}
        });
        set("musicFadeIn", function(?duration:Dynamic, ?fromValue:Dynamic, ?toValue:Dynamic) {
            try { chimera.scripts.LuaSounds.fadeIn("", _n(duration, 1), _n(fromValue, 0), _n(toValue, 1)); } catch(e:Dynamic) {}
        });
        set("musicFadeOut", function(?duration:Dynamic, ?toValue:Dynamic) {
            try { chimera.scripts.LuaSounds.fadeOut("", _n(duration, 1), _n(toValue, 0)); } catch(e:Dynamic) {}
        });
        set("getSoundVolume", function(?tag:String):Float {
            try { return chimera.scripts.LuaSounds.getVolume(tag); } catch(e:Dynamic) { return 0; }
        });
        set("setSoundVolume", function(?tag:String, ?value:Dynamic) {
            try { chimera.scripts.LuaSounds.setVolume(tag, _n(value, 1)); } catch(e:Dynamic) {}
        });
        set("getSoundTime", function(?tag:String):Float {
            try {
                if (tag == null || tag.length == 0)
                {
                    // El instrumental de la canción vive en AudioManager (no en FlxG.sound.music).
                    if (PlayState.instance != null && chimera.backend.AudioManager.isMusicPlaying())
                        return chimera.backend.AudioManager.getMusicTime();
                    if (FlxG.sound.music != null) return FlxG.sound.music.time;
                    return 0;
                }
                return chimera.scripts.LuaSounds.getTime(tag);
            } catch(e:Dynamic) { return 0; }
        });
        set("setSoundTime", function(?tag:String, ?value:Dynamic) {
            // Sin tag = instrumental de la canción: el resync hecho por mods se bloquea (los sonidos Lua sí se ajustan).
            if (!allowScriptAudioResync && (tag == null || tag == "") && PlayState.instance != null) { _limitNote(scriptId, "setSoundTime(inst)"); return; }
            try { chimera.scripts.LuaSounds.setTime(tag, _n(value, 0)); } catch(e:Dynamic) {}
        });
        set("getSoundPitch", function(?tag:String):Float {
            try { return chimera.scripts.LuaSounds.getPitch(tag); } catch(e:Dynamic) { return 1; }
        });
        set("setSoundPitch", function(?tag:String, ?value:Dynamic, ?doPause:Dynamic) {
            try { chimera.scripts.LuaSounds.setPitch(tag, _n(value, 1), doPause == true); } catch(e:Dynamic) {}
        });
        set("luaSoundExists", function(tag:String):Bool {
            try { return chimera.scripts.LuaSounds.exists(tag); } catch(e:Dynamic) { return false; }
        });

        set("getMouseX", function(?camera:Null<String>):Float {
            try {
                var p = FlxG.mouse.getViewPosition(getCamera(camera != null ? camera : "game"));
                var v:Float = p.x; p.put(); return v;
            } catch(e:Dynamic) { return 0; }
        });
        set("getMouseY", function(?camera:Null<String>):Float {
            try {
                var p = FlxG.mouse.getViewPosition(getCamera(camera != null ? camera : "game"));
                var v:Float = p.y; p.put(); return v;
            } catch(e:Dynamic) { return 0; }
        });
        set("mouseClicked", function(?button:Null<String>):Bool {
            try {
                return switch ((button == null ? "left" : button).trim().toLowerCase()) {
                    case "middle": FlxG.mouse.justPressedMiddle;
                    case "right":  FlxG.mouse.justPressedRight;
                    default:       FlxG.mouse.justPressed;
                };
            } catch(e:Dynamic) { return false; }
        });
        set("mousePressed", function(?button:Null<String>):Bool {
            try {
                return switch ((button == null ? "left" : button).trim().toLowerCase()) {
                    case "middle": FlxG.mouse.pressedMiddle;
                    case "right":  FlxG.mouse.pressedRight;
                    default:       FlxG.mouse.pressed;
                };
            } catch(e:Dynamic) { return false; }
        });
        set("mouseReleased", function(?button:Null<String>):Bool {
            try {
                return switch ((button == null ? "left" : button).trim().toLowerCase()) {
                    case "middle": FlxG.mouse.justReleasedMiddle;
                    case "right":  FlxG.mouse.justReleasedRight;
                    default:       FlxG.mouse.justReleased;
                };
            } catch(e:Dynamic) { return false; }
        });

        set("setCameraFollowPoint", function(?x:Dynamic, ?y:Dynamic) {
            try { if (PlayState.instance != null) PlayState.instance.camFollow.setPosition(_n(x, 0), _n(y, 0)); } catch(e:Dynamic) {}
        });
        set("addCameraFollowPoint", function(?x:Dynamic, ?y:Dynamic) {
            try {
                if (PlayState.instance == null) return;
                PlayState.instance.camFollow.x += _n(x, 0);
                PlayState.instance.camFollow.y += _n(y, 0);
            } catch(e:Dynamic) {}
        });
        set("getCameraFollowX", function():Float {
            try { return PlayState.instance != null ? PlayState.instance.camFollow.x : 0; } catch(e:Dynamic) { return 0; }
        });
        set("getCameraFollowY", function():Float {
            try { return PlayState.instance != null ? PlayState.instance.camFollow.y : 0; } catch(e:Dynamic) { return 0; }
        });
        set("setCameraScroll", function(?x:Dynamic, ?y:Dynamic) {
            try { getCamera("game").scroll.set(_n(x, 0) - FlxG.width / 2, _n(y, 0) - FlxG.height / 2); } catch(e:Dynamic) {}
        });
        set("addCameraScroll", function(?x:Dynamic, ?y:Dynamic) {
            try { getCamera("game").scroll.add(_n(x, 0), _n(y, 0)); } catch(e:Dynamic) {}
        });
        set("getCameraScrollX", function():Float {
            try { return getCamera("game").scroll.x + FlxG.width / 2; } catch(e:Dynamic) { return 0; }
        });
        set("getCameraScrollY", function():Float {
            try { return getCamera("game").scroll.y + FlxG.height / 2; } catch(e:Dynamic) { return 0; }
        });

        set("getGraphicMidpointX", function(tag:String):Float {
            try {
                var o = _resolveObjectRef(tag);
                if (o != null) { var p = o.getGraphicMidpoint(); var v:Float = p.x; p.put(); return v; }
            } catch(e:Dynamic) {}
            return 0;
        });
        set("getGraphicMidpointY", function(tag:String):Float {
            try {
                var o = _resolveObjectRef(tag);
                if (o != null) { var p = o.getGraphicMidpoint(); var v:Float = p.y; p.put(); return v; }
            } catch(e:Dynamic) {}
            return 0;
        });
        set("getScreenPositionX", function(tag:String, ?camera:Null<String>):Float {
            try {
                var o = _resolveObjectRef(tag);
                if (o != null) { var p = o.getScreenPosition(null, getCamera(camera != null ? camera : "game")); var v:Float = p.x; p.put(); return v; }
            } catch(e:Dynamic) {}
            return 0;
        });
        set("getScreenPositionY", function(tag:String, ?camera:Null<String>):Float {
            try {
                var o = _resolveObjectRef(tag);
                if (o != null) { var p = o.getScreenPosition(null, getCamera(camera != null ? camera : "game")); var v:Float = p.y; p.put(); return v; }
            } catch(e:Dynamic) {}
            return 0;
        });
        set("objectsOverlap", function(tag1:String, tag2:String):Bool {
            try {
                var o1 = _resolveObjectRef(tag1);
                var o2 = _resolveObjectRef(tag2);
                return o1 != null && o2 != null && FlxG.overlap(o1, o2);
            } catch(e:Dynamic) { return false; }
        });
        set("getPixelColor", function(tag:String, x:Dynamic, y:Dynamic):Dynamic {
            try {
                var o = _resolveObjectRef(tag);
                if (o != null && o.pixels != null) return o.pixels.getPixel32(Std.int(_n(x, 0)), Std.int(_n(y, 0)));
            } catch(e:Dynamic) {}
            return FlxColor.BLACK;
        });

        // addAnimation(obj, name, frames, framerate=24, loop=true): frames = tabla Lua o CSV.
        set("addAnimation", function(tag:String, name:String, ?frames:Dynamic, ?fps:Dynamic, ?loop:Dynamic):Bool {
            try {
                var spr = _resolveObjectRef(tag);
                if (spr == null || spr.animation == null) return false;
                var idx:Array<Int> = _toIntArray(frames);
                if (idx.length == 0) idx = [0];
                spr.animation.add(name, idx, _n(fps, 24), (loop == null) ? true : (loop == true));
                if (spr.animation.curAnim == null) spr.animation.play(name, true);
                return true;
            } catch(e:Dynamic) { return false; }
        });
        set("addOffset", function(tag:String, anim:String, ?x:Dynamic, ?y:Dynamic):Bool {
            try {
                var c = getCharacter(tag);
                if (c == null)
                {
                    var spr = _resolveObjectRef(tag);
                    if (spr != null && Std.isOfType(spr, chimera.objects.Character)) c = cast spr;
                }
                if (c != null) { c.addOffset(anim, _n(x, 0), _n(y, 0)); return true; }
                // Sprites Lua: como ModchartSprite.addOffset de Psych, playAnim aplica offset.set(x, y).
                var ps = PlayState.instance;
                if (ps != null && anim != null && ps.getLuaSprite(tag) != null)
                {
                    var m = ps.luaSpriteAnimOffsets.get(tag);
                    if (m == null) { m = new Map<String, Array<Float>>(); ps.luaSpriteAnimOffsets.set(tag, m); }
                    m.set(anim, [_n(x, 0), _n(y, 0)]);
                    return true;
                }
            } catch(e:Dynamic) {}
            return false;
        });
        set("loadGraphic", function(tag:String, image:String, ?gridX:Dynamic, ?gridY:Dynamic) {
            try {
                var spr = _resolveObjectRef(tag);
                if (spr == null || image == null || image.length == 0) return;
                var gx:Int = Std.int(_n(gridX, 0));
                var gy:Int = Std.int(_n(gridY, 0));
                var g = Paths.image(image, null, chimera.backend.ModContext.activeModDir);
                if (g == null) return;
                // La grilla se limita al tamaño de la imagen: una mayor (o imagen faltante = gráfico por defecto de 100 px)
                // deja el sprite sin frames.
                if (g.bitmap != null)
                {
                    if (gx > g.bitmap.width) gx = g.bitmap.width;
                    if (gy > g.bitmap.height) gy = g.bitmap.height;
                }
                spr.loadGraphic(g, (gx != 0 || gy != 0), gx, gy);
                if (PlayState.instance != null && PlayState.instance.graphicCache != null)
                    PlayState.instance.graphicCache.cacheGraphic(g);
            } catch(e:Dynamic) { trace('[HScript:$scriptId] loadGraphic error: $e'); }
        });
        set("loadFrames", function(tag:String, image:String, ?spriteType:Null<String>) {
            try {
                var spr = _resolveObjectRef(tag);
                if (spr == null || image == null || image.length == 0) return;
                var st:String = (spriteType != null) ? spriteType.toLowerCase().replace(" ", "") : "auto";
                var atlas:flixel.graphics.frames.FlxAtlasFrames = null;
                if (st == "packer" || st == "packeratlas" || st == "pac")
                    atlas = Paths.getPackerAtlas(image, null, chimera.backend.ModContext.activeModDir);
                else
                {
                    atlas = Paths.getSparrowAtlas(image, null, chimera.backend.ModContext.activeModDir);
                    if (atlas == null && st == "auto") atlas = Paths.getPackerAtlas(image, null, chimera.backend.ModContext.activeModDir);
                }
                if (atlas != null) spr.frames = atlas;
                else
                {
                    var g = Paths.image(image, null, chimera.backend.ModContext.activeModDir);
                    if (g != null) spr.loadGraphic(g);
                }
            } catch(e:Dynamic) { trace('[HScript:$scriptId] loadFrames error: $e'); }
        });
        set("removeLuaText", function(tag:String, ?destroy:Dynamic) {
            try {
                if (PlayState.instance == null) return;
                if (destroy == false)
                {
                    var t = PlayState.instance.getLuaSprite(tag);
                    if (t != null && PlayState.instance.members.indexOf(t) != -1) PlayState.instance.remove(t);
                }
                else PlayState.instance.removeLuaSprite(tag);
            } catch(e:Dynamic) {}
        });

        // Psych (DeprecatedFunctions.hx): addAnimationByIndices/luaSpriteAddAnimationByIndices no hacen loop por default;
        // addAnimationByIndicesLoop sí.
        function _addIndicesAnim(tag:String, name:String, prefix:String, indices:Dynamic, fps:Dynamic, loop:Bool):Void
        {
            var spr = _resolveObjectRef(tag);
            if (spr == null || spr.animation == null) return;
            var realIndices:Array<Int> = _toIntArray(indices);
            if (spr.animation.getByName(name) == null)
            {
                var realPrefix = _resolveActualPrefixForSprite(spr, prefix);
                spr.animation.addByIndices(name, realPrefix != null ? realPrefix : prefix, realIndices, "", Std.int(_n(fps, 24)), loop);
            }
            if (spr.animation.curAnim == null) spr.animation.play(name, true);
        }
        set("addAnimationByIndicesLoop", function(tag:String, name:String, prefix:String, ?indices:Dynamic, ?fps:Dynamic) {
            try { _addIndicesAnim(tag, name, prefix, indices, fps, true); } catch(e:Dynamic) {}
        });
        set("luaSpriteAddAnimationByIndices", function(tag:String, name:String, prefix:String, ?indices:Dynamic, ?fps:Dynamic) {
            try { _addIndicesAnim(tag, name, prefix, indices, fps, false); } catch(e:Dynamic) {}
        });
        set("luaSpritePlayAnimation", function(tag:String, name:String, ?forced:Dynamic) {
            try {
                var spr = _getSpr(tag);
                if (spr == null) return;
                var f:Bool = (forced == true);
                if (spr.animation.getByName(name) != null) { spr.animation.play(name, f); return; }
                var realMatch = _findRegisteredAnimNormalizedForSprite(spr, name);
                if (realMatch != null) spr.animation.play(realMatch, f);
            } catch(e:Dynamic) {}
        });
        set("setLuaSpriteCamera", function(tag:String, ?camera:Null<String>):Bool {
            try {
                var spr = _getSpr(tag);
                if (spr == null) return false;
                spr.cameras = [getCamera(camera != null ? camera : "game")];
                return true;
            } catch(e:Dynamic) { return false; }
        });
        set("scaleLuaSprite", function(tag:String, x:Dynamic, y:Dynamic):Bool {
            try {
                var spr = _getSpr(tag);
                if (spr == null) return false;
                spr.scale.set(_n(x, 1), _n(y, 1));
                spr.updateHitbox();
                return true;
            } catch(e:Dynamic) { return false; }
        });
        set("getPropertyLuaSprite", function(tag:String, variable:String):Dynamic {
            try {
                var spr = _getSpr(tag);
                if (spr == null || variable == null) return null;
                var v:Dynamic = getNestedProperty(variable, spr);
                return isPrimitiveSafe(v) ? v : null;
            } catch(e:Dynamic) { return null; }
        });
        set("setPropertyLuaSprite", function(tag:String, variable:String, value:Dynamic):Bool {
            try {
                var spr = _getSpr(tag);
                if (spr == null || variable == null) return false;
                if (variable.indexOf(".") == -1) Reflect.setProperty(spr, variable, value);
                else setNestedProperty(variable, value, spr);
                return true;
            } catch(e:Dynamic) { return false; }
        });

        // Diferidos con FlxTimer(0), igual que close(): endSong()/resetSong() terminan en HScriptManager.unloadAll(),
        // que cierra el estado Lua del script que aún está ejecutando.
        set("endSong", function():Bool {
            try {
                if (PlayState.instance == null) return false;
                new FlxTimer().start(0, function(_) {
                    try { if (PlayState.instance != null) PlayState.instance.endSong(); } catch(e:Dynamic) {}
                });
                return true;
            } catch(e:Dynamic) {}
            return false;
        });
        set("restartSong", function(?skipTransition:Dynamic):Bool {
            try {
                if (PlayState.instance == null) return false;
                new FlxTimer().start(0, function(_) {
                    try { if (PlayState.instance != null) PlayState.instance.restartSong(); } catch(e:Dynamic) {}
                });
                return true;
            } catch(e:Dynamic) {}
            return false;
        });

        set("startCountdown", function():Bool {
            try {
                if (PlayState.instance == null) return false;
                PlayState.instance.startCountdown();
                return true;
            } catch(e:Dynamic) {}
            return false;
        });

        // loadSong se difiere 1 frame igual que restartSong: la limpieza destruye el script llamador.
        set("loadSong", function(?name:String, ?difficultyNum:Null<Int>):Void {
            try {
                if (PlayState.instance == null) return;
                var dif:Int = (difficultyNum == null) ? -1 : difficultyNum;
                new FlxTimer().start(0, function(_) {
                    try { if (PlayState.instance != null) PlayState.instance.loadSongFromScript(name, dif); }
                    catch(e:Dynamic) { trace('[HScriptManager] loadSong error: $e'); }
                });
            } catch(e:Dynamic) { trace('[HScript:$scriptId] loadSong error: $e'); }
        });

        set("startDialogue", function(dialogueFile:String, ?music:String):Bool {
            try {
                var game = PlayState.instance;
                if (game == null || dialogueFile == null) return false;
                var found = chimera.cutscenes.DialogueBox.resolveSongDialogue(dialogueFile, PlayState.SONG != null ? PlayState.SONG.song : "");
                trace('[HScript:$scriptId] startDialogue("$dialogueFile") -> ' + (found != null ? found : 'no encontrado'));
                if (found != null)
                {
                    var shit = chimera.cutscenes.DialogueBox.loadDialogueFile(found);
                    if (shit != null && shit.dialogue != null && shit.dialogue.length > 0)
                    {
                        game.startDialogue(shit, music);
                        return true;
                    }
                    trace('[HScript:$scriptId] startDialogue: archivo mal formado');
                    game.startAndEnd(); // Sin diálogo válido se continúa como archivo faltante, para no quedar en inCutscene.
                }
                else game.startAndEnd();
            } catch(e:Dynamic) { trace('[HScript:$scriptId] startDialogue error: $e'); }
            return false;
        });

        set("loadMultipleFrames", function(tag:Dynamic, images:Dynamic):Void {
            try {
                var spr = _resolveObjectRef(Std.string(tag));
                if (spr == null || images == null) return;
                var arr:Array<String> = [];
                if (Std.isOfType(images, Array))
                {
                    for (x in (cast images : Array<Dynamic>)) if (x != null) arr.push(Std.string(x));
                }
                else arr.push(Std.string(images));
                if (arr.length == 0) return;
                var atlas = chimera.backend.Paths.getMultiAtlas(arr);
                if (atlas != null) spr.frames = atlas;
            } catch(e:Dynamic) { trace('[HScript:$scriptId] loadMultipleFrames error: $e'); }
        });

        // Psych: sale a StoryMenuState/FreeplayState según isStoryMode. Diferido con FlxTimer(0) como endSong/restartSong:
        // cambia de estado mientras el script llamador sigue en su stack.
        set("exitSong", function(?skipTransition:Dynamic):Bool {
            try {
                if (PlayState.instance == null) return false;
                var doSkip:Bool = (skipTransition == true);
                new FlxTimer().start(0, function(_) {
                    try {
                        if (PlayState.instance == null) return;
                        PlayState.instance.persistentUpdate = false;
                        FlxG.sound.playMusic(chimera.backend.Paths.music('freakyMenu'));
                        chimera.backend.Mods.loadTopMod();
                        if (doSkip)
                        {
                            if (PlayState.isStoryMode) FlxG.switchState(() -> new chimera.states.StoryMenuState());
                            else FlxG.switchState(() -> new chimera.states.FreeplayState());
                        }
                        else
                        {
                            chimera.ui.CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                                if (PlayState.isStoryMode) FlxG.switchState(() -> new chimera.states.StoryMenuState());
                                else FlxG.switchState(() -> new chimera.states.FreeplayState());
                            });
                        }
                    } catch(e:Dynamic) {}
                });
                return true;
            } catch(e:Dynamic) {}
            return false;
        });

        // ignoreSelf=true por default (Psych). Se restaura currentLuaScriptId, que call() deja en el último script llamado.
        // mode: 0 = todos (callOnScripts), 1 = solo Lua (callOnLuas), 2 = solo no-Lua (callOnHScript).
        function _broadcastCall(funcName:String, args:Array<Dynamic>, ignoreSelf:Bool, mode:Int):Void
        {
            var caller:String = (interp == null) ? currentLuaScriptId : scriptId;
            var callerSaved:String = currentLuaScriptId;
            // ignoreSelf excluye solo la mitad que llama; su gemela .lua/.hx sí recibe.
            var callerIsLua:Bool = (interp == null);
            var a:Array<Dynamic> = args != null ? args : [];
            for (id in getActiveScripts())
            {
                var hasL = luaRuntimes.exists(id);
                var hasH = scripts.exists(id);
                var self = ignoreSelf && id == caller;
                try
                {
                    if (mode != 2 && hasL && !(self && callerIsLua)) callLua(id, funcName, a);
                    if (mode != 1 && hasH && !(self && !callerIsLua)) callHx(id, funcName, a);
                    if (mode != 1 && !hasL && !hasH && !self) call(id, funcName, a); // fallback nativo de note type
                }
                catch(e:Dynamic) {}
            }
            currentLuaScriptId = callerSaved;
        }
        set("callOnLuas", function(funcName:String, ?args:Array<Dynamic>, ?ignoreStops:Dynamic, ?ignoreSelf:Dynamic):Void {
            _broadcastCall(funcName, args, ignoreSelf != false, 1);
        });
        set("callOnHScript", function(funcName:String, ?args:Array<Dynamic>, ?ignoreStops:Dynamic, ?ignoreSelf:Dynamic):Void {
            _broadcastCall(funcName, args, ignoreSelf != false, 2);
        });
        set("callOnScripts", function(funcName:String, ?args:Array<Dynamic>, ?ignoreStops:Dynamic, ?ignoreSelf:Dynamic):Void {
            _broadcastCall(funcName, args, ignoreSelf != false, 0);
        });
        set("callScript", function(luaFile:String, funcName:String, ?args:Array<Dynamic>):Dynamic {
            try {
                if (luaFile == null) return null;
                var wanted:String = luaFile.replace("\\", "/").toLowerCase();
                if (wanted.indexOf(".") == -1) wanted += ".lua";
                var callerSaved:String = currentLuaScriptId;
                var result:Dynamic = null;
                for (id in scriptPaths.keys())
                {
                    var p:String = scriptPaths.get(id);
                    if (p == null) continue;
                    var norm:String = p.replace("\\", "/").toLowerCase();
                    if (norm == wanted || StringTools.endsWith(norm, "/" + wanted))
                    {
                        result = call(id, funcName, args != null ? args : []);
                        break;
                    }
                }
                currentLuaScriptId = callerSaved;
                return result;
            } catch(e:Dynamic) { return null; }
        });
        set("openCustomSubstate", function(name:String, ?pauseGame:Dynamic) {
            try { chimera.substates.CustomSubstate.openCustomSubstate(name, pauseGame == true); }
            catch(e:Dynamic) { trace('[HScript:$scriptId] openCustomSubstate error: $e'); }
        });
        set("closeCustomSubstate", function():Bool {
            try { return chimera.substates.CustomSubstate.closeCustomSubstate(); } catch(e:Dynamic) { return false; }
        });
        set("insertToCustomSubstate", function(tag:String, ?pos:Dynamic):Bool {
            try { chimera.backend.ParticleManager.forgetIntercepted(tag); return chimera.substates.CustomSubstate.insertToCustomSubstate(tag, pos == null ? -1 : Std.int(_n(pos, -1))); }
            catch(e:Dynamic) { return false; }
        });
        // Solo primitivos, como Psych 0.7.3.
        set("getGlobalFromScript", function(luaFile:String, global:String):Dynamic {
            try {
                var id = _scriptIdForFile(luaFile);
                if (id == null || !luaRuntimes.exists(id)) return null;
                var v:Dynamic = luaRuntimes.get(id).getGlobal(global);
                return isPrimitiveSafe(v) ? v : null;
            } catch(e:Dynamic) { return null; }
        });
        set("setGlobalFromScript", function(luaFile:String, global:String, ?val:Dynamic) {
            try {
                var id = _scriptIdForFile(luaFile);
                if (id != null && luaRuntimes.exists(id)) luaRuntimes.get(id).setGlobal(global, val);
            } catch(e:Dynamic) {}
        });
        // Como Psych: setOnLuas solo Lua, setOnHScript solo HScript; ignoreSelf=false por default.
        // exclusions = scriptName (id en Chimera) o ruta.
        function _broadcastSet(varName:String, arg:Dynamic, ignoreSelf:Dynamic, exclusions:Dynamic, mode:Int):Void
        {
            var excl:Array<String> = [];
            if (exclusions != null)
            {
                if (Std.isOfType(exclusions, Array)) { var a:Array<Dynamic> = cast exclusions; for (x in a) if (x != null) excl.push(Std.string(x)); }
                else if (Std.isOfType(exclusions, String)) excl.push(exclusions);
                else for (f in Reflect.fields(exclusions)) { var x = Reflect.field(exclusions, f); if (x != null) excl.push(Std.string(x)); }
            }
            if (ignoreSelf == true) excl.push((interp == null) ? currentLuaScriptId : scriptId);
            setOnScriptsFiltered(varName, arg, mode, excl);
        }
        set("setOnLuas", function(varName:String, ?arg:Dynamic, ?ignoreSelf:Dynamic, ?exclusions:Dynamic):Void {
            try { _broadcastSet(varName, arg, ignoreSelf, exclusions, 1); } catch(e:Dynamic) {}
        });
        set("setOnHScript", function(varName:String, ?arg:Dynamic, ?ignoreSelf:Dynamic, ?exclusions:Dynamic):Void {
            try { _broadcastSet(varName, arg, ignoreSelf, exclusions, 2); } catch(e:Dynamic) {}
        });
        set("setOnScripts", function(varName:String, ?arg:Dynamic, ?ignoreSelf:Dynamic, ?exclusions:Dynamic):Void {
            try { _broadcastSet(varName, arg, ignoreSelf, exclusions, 0); } catch(e:Dynamic) {}
        });

        // Psych (LuaUtils.tweenPrepare/cancelTween): un tween con el mismo tag cancela el anterior, cancelTween recibe el tag
        // y onTweenCompleted(tag, vars) va a todos los scripts (callOnLuas).
        function _twKey(tag:String):String
        {
            var ck:String = HScriptManager.twKeyCache.get(tag);
            if (ck != null) return ck;
            ck = "tween_" + StringTools.trim(tag).split(" ").join("_").split(".").join("");
            if (HScriptManager.twKeyCacheN < 4096) { HScriptManager.twKeyCache.set(tag, ck); HScriptManager.twKeyCacheN++; }
            return ck;
        }
        // Un tween idéntico ya activo (tag, objeto, destino, duración, ease) se deja correr en vez de recrearlo cada frame.
        // No se aplica si algún script con onTweenCompleted menciona el tag (cambiaría su momento de disparo).
        function _twSig(duration:Dynamic, ease:Dynamic, v:Dynamic):String
        {
            var f = Reflect.fields(v);
            f.sort(Reflect.compare);
            return Std.string(_n(duration, 1)) + "|" + Std.string(ease) + "|" + [for (k in f) k + "=" + Std.string(Reflect.field(v, k))].join(",");
        }
        function _twHasSigned(tag:Dynamic):Bool
        {
            if (tag == null) return false;
            var key = _twKey(Std.string(tag));
            var t:FlxTween = HScriptManager.luaTweens.get(key);
            return t != null && t.active && !t.finished && HScriptManager.luaTweenSig.exists(key);
        }
        function _twSameRunning(tag:Dynamic, obj:Dynamic, sig:String):Bool
        {
            if (tag == null) return false;
            var key = _twKey(Std.string(tag));
            var t:FlxTween = HScriptManager.luaTweens.get(key);
            if (t == null || !t.active || t.finished) return false;
            if (HScriptManager.luaTweenObj.get(key) != obj || HScriptManager.luaTweenSig.get(key) != sig) return false;
            // Psych reinicia el tween en cada llamada (parte del valor actual): solo es equivalente omitirla si el tween nació este mismo frame.
            if (HScriptManager.luaTweenBorn.get(key) != (FlxG.game != null ? FlxG.game.ticks : 0)) return false;
            return !HScriptManager.instance.tweenTagHasListener(Std.string(tag));
        }
        /** Otro tween (otro tag) activo sobre el mismo objeto: en Psych un tween "al mismo valor" lo pisaría, así que no se puede omitir. */
        function _twOtherOnObj(tag:Dynamic, obj:Dynamic):Bool
        {
            var own:String = (tag != null) ? _twKey(Std.string(tag)) : null;
            for (k in HScriptManager.luaTweenObj.keys())
            {
                if (k == own || HScriptManager.luaTweenObj.get(k) != obj) continue;
                var t:FlxTween = HScriptManager.luaTweens.get(k);
                if (t != null && t.active && !t.finished) return true;
            }
            return false;
        }
        // Tweens omitidos por no-op que se revisan al frame siguiente (ver _twLateAdd).
        var _twLate:Array<Dynamic> = [];
        var _twLateKeys:Map<String, Int> = new Map();
        var _twLateN:Int = 0;
        var _twLateTick:Int = -1;
        function _twCancel(tag:Dynamic):Void
        {
            if (tag == null) return;
            var s:String = Std.string(tag);
            var key:String = StringTools.startsWith(s, "tween_") ? s : _twKey(s);
            _twLateKeys.remove(key);
            var t:FlxTween = HScriptManager.luaTweens.get(key);
            if (t != null)
            {
                try { t.cancel(); } catch (e:Dynamic) {}
                HScriptManager.luaTweens.remove(key);
                HScriptManager.luaTweenSig.remove(key); HScriptManager.luaTweenObj.remove(key); HScriptManager.luaTweenBorn.remove(key);
            }
        }
        function _twNotify(funcName:String, args:Array<Dynamic>):Void
        {
            if (funcName == null || funcName.length == 0) return;
            var saved:String = currentLuaScriptId;
            for (id in getActiveScripts())
            {
                try { call(id, funcName, args); } catch (e:Dynamic) {}
            }
            currentLuaScriptId = saved;
        }
        function _twEase(name:Dynamic):Dynamic
        {
            if (name == null) return FlxEase.linear;
            var s:String = StringTools.trim(Std.string(name));
            if (s.length == 0) return FlxEase.linear;
            var psychEase = psychEaseByName(s);
            if (psychEase != null) return psychEase;
            var fn:Dynamic = Reflect.field(FlxEase, s);
            if (fn == null) fn = Reflect.field(FlxEase, s.charAt(0).toLowerCase() + s.substr(1));
            return (fn != null && Reflect.isFunction(fn)) ? fn : FlxEase.linear;
        }
        function _twType(t:Dynamic):FlxTweenType
        {
            if (t == null) return FlxTweenType.ONESHOT;
            return switch (StringTools.trim(Std.string(t)).toLowerCase())
            {
                case "backward": FlxTweenType.BACKWARD;
                case "looping" | "loop": FlxTweenType.LOOPING;
                case "persist": FlxTweenType.PERSIST;
                case "pingpong": FlxTweenType.PINGPONG;
                default: FlxTweenType.ONESHOT;
            };
        }
        function _twHas(obj:Dynamic, field:String):Bool
        {
            if (obj == null || field == null) return false;
            try { if (Reflect.hasField(obj, field) || Reflect.getProperty(obj, field) != null) return true; }
            catch (e:Dynamic) {}
            // Sin fallback por Type.getInstanceFields: VarTween (Flixel 5.7) valida con Reflect.getProperty en su update(),
            // fuera de try; si aquí da null, allá lanza.
            return false;
        }
        // Filtra campos y números inválidos antes de FlxTween: valores actuales no numéricos fallarían en update().
        // Números de destino en string ("100") se convierten. Devuelve null si no queda ningún campo.
        function _twValues(obj:Dynamic, values:Dynamic):Dynamic
        {
            if (obj == null || values == null) return null;
            var out:Dynamic = {};
            var count:Int = 0;
            for (f in Reflect.fields(values))
            {
                var v:Dynamic = Reflect.field(values, f);
                if (Std.isOfType(v, String))
                {
                    var n:Float = Std.parseFloat(cast v);
                    if (!Math.isNaN(n)) v = n;
                }
                // nil -> 0 como Psych (doTweenAlpha(tag, obj, nil, ...) en hxcpp tweenea a 0).
                if (v == null) v = 0.0;
                if (!(Std.isOfType(v, Int) || Std.isOfType(v, Float)) || !Math.isFinite(v))
                {
                    trace('[HScript:$scriptId] tween: destino no numérico para "$f", se ignora');
                    continue;
                }
                if (!_twHas(obj, f.split(".")[0]))
                {
                    var cn:String = "?";
                    try { var c = Type.getClass(obj); if (c != null) cn = Type.getClassName(c); } catch (e:Dynamic) {}
                    trace('[HScript:$scriptId] tween: el objeto ($cn) no tiene el campo "$f"');
                    continue;
                }
                if (!hasNumericField(obj, f))
                {
                    var numericClassName:String = "?";
                    try { var c = Type.getClass(obj); if (c != null) numericClassName = Type.getClassName(c); } catch (e:Dynamic) {}
                    trace('[HScript:$scriptId] tween: la propiedad "$f" del objeto ($numericClassName) no es numérica, se ignora');
                    continue;
                }
                Reflect.setField(out, f, v);
                count++;
            }
            return count > 0 ? out : null;
        }
        function _twOptName(lo:Dynamic, field:String):String
        {
            if (lo == null) return null;
            var v:Dynamic = Reflect.field(lo, field);
            return (v != null && Std.isOfType(v, String)) ? cast v : null;
        }
        // Crea y registra el tween. lo = tabla de opciones de startTween (o null para doTween*/noteTween*).
        // colorTo != null -> FlxTween.color. Devuelve la clave "tween_<tag>" (o null si no hay tag/falló).
        var _twPendingSig:String = null;
        function _twOverBudget():Bool
        {
            var tick:Int = FlxG.game != null ? FlxG.game.ticks : 0;
            if (HScriptManager.twCountTick != tick)
            {
                HScriptManager.twCountTick = tick;
                var n = 0;
                for (t in HScriptManager.luaTweens) if (t != null && t.active && !t.finished) n++;
                HScriptManager.twCount = n;
            }
            if (HScriptManager.twCount >= chimera.backend.PerformanceManager.maxLuaTweens())
            {
                if (!HScriptManager.twBudgetWarned)
                {
                    HScriptManager.twBudgetWarned = true;
                    trace('[HScriptManager] Tope de ${HScriptManager.twCount} tweens activos (calidad ${chimera.backend.PerformanceManager.qualityLevel}): los nuevos sin onTweenCompleted se aplican directo. Aviso único.');
                }
                return true;
            }
            HScriptManager.twCount++;
            return false;
        }
        function _twRun(tag:Dynamic, obj:Dynamic, values:Dynamic, duration:Float, easeName:Dynamic, vars:String, lo:Dynamic, colorTo:Dynamic):Dynamic
        {
            var key:String = (tag != null) ? _twKey(Std.string(tag)) : null;
            var hasLo:Bool = (lo != null);
            var ty:FlxTweenType = hasLo ? _twType(Reflect.field(lo, "type")) : FlxTweenType.ONESHOT;
            var reportTag:Dynamic = hasLo ? key : (tag != null ? Std.string(tag) : null);
            var cbStart:String = _twOptName(lo, "onStart");
            var cbUpdate:String = _twOptName(lo, "onUpdate");
            var cbComplete:String = hasLo ? _twOptName(lo, "onComplete") : (tag != null ? "onTweenCompleted" : null); // Psych: sin tag no se notifica onTweenCompleted.
            var cbArgs:Array<Dynamic> = (vars != null) ? [reportTag, vars] : [reportTag];

            var opts:TweenOptions = { ease: _twEase(hasLo ? Reflect.field(lo, "ease") : easeName), type: ty };
            if (hasLo)
            {
                var sd:Float = _n(Reflect.field(lo, "startDelay"), 0);
                var ld:Float = _n(Reflect.field(lo, "loopDelay"), 0);
                if (sd > 0) opts.startDelay = sd;
                if (ld > 0) opts.loopDelay = ld;
            }
            if (cbStart != null) opts.onStart = function(tw:FlxTween) { _twNotify(cbStart, cbArgs); };
            if (cbUpdate != null) opts.onUpdate = function(tw:FlxTween) { _twNotify(cbUpdate, cbArgs); };
            opts.onComplete = function(tw:FlxTween)
            {
                // Se quita del registro ANTES de notificar: el callback puede reiniciar un tween con el mismo tag.
                if (key != null && (ty == FlxTweenType.ONESHOT || ty == FlxTweenType.BACKWARD) && HScriptManager.luaTweens.get(key) == tw)
                {
                    HScriptManager.luaTweens.remove(key);
                    HScriptManager.luaTweenSig.remove(key); HScriptManager.luaTweenObj.remove(key); HScriptManager.luaTweenBorn.remove(key);
                }
                if (cbComplete != null) _twNotify(cbComplete, cbArgs);
            };

            // Tope por calidad adaptativa (FPS promedio): sin onTweenCompleted que esperar, el tween se aplica directo al valor final.
            if (!hasLo && colorTo == null && key != null && values != null && _twOverBudget() && !HScriptManager.instance.tweenTagHasListener(Std.string(tag)))
            {
                for (f in Reflect.fields(values))
                {
                    var fv:Dynamic = Reflect.field(values, f);
                    if (fv != null && Std.isOfType(fv, Float)) try Reflect.setProperty(obj, f, fv) catch (e:Dynamic) {}
                }
                _twPendingSig = null;
                return key;
            }
            var tw:FlxTween = null;
            try
            {
                if (colorTo != null)
                {
                    var curInt:Int = obj.color;
                    var curColor:FlxColor = curInt;
                    curColor.alphaFloat = obj.alpha;
                    tw = FlxTween.color(obj, duration, curColor, _parseColor(colorTo), opts);
                }
                else tw = FlxTween.tween(obj, values, duration, opts);
            }
            catch (e:Dynamic) { trace('[HScript:$scriptId] tween: error creando el tween: $e'); return null; }
            if (key != null && tw != null)
            {
                HScriptManager.luaTweens.set(key, tw);
                if (_twPendingSig != null && !hasLo && colorTo == null) { HScriptManager.luaTweenSig.set(key, _twPendingSig); HScriptManager.luaTweenObj.set(key, obj); HScriptManager.luaTweenBorn.set(key, FlxG.game != null ? FlxG.game.ticks : 0); }
                else { HScriptManager.luaTweenSig.remove(key); HScriptManager.luaTweenObj.remove(key); HScriptManager.luaTweenBorn.remove(key); }
            }
            _twPendingSig = null;
            return key;
        }
        // Psych/flixel leen el valor inicial del tween en su primer update: un script puede pedir el tween "a 0" y mover el objeto
        // después, en el mismo frame (doTweenAngle(tag, 'camGame', 0, ...) y luego camGame.angle = 10). El tween omitido por no-op
        // se revisa al frame siguiente (los timers corren antes que los tweens) y se crea si el objeto ya no está en el destino;
        // sin esto la cámara quedaba girada/desplazada.
        function _twLateBusy(own:String, obj:Dynamic, v:Dynamic):Bool
        {
            for (k in HScriptManager.luaTweenObj.keys())
            {
                if (k == own || HScriptManager.luaTweenObj.get(k) != obj) continue;
                var t:FlxTween = HScriptManager.luaTweens.get(k);
                if (t == null || !t.active || t.finished) continue;
                var sg:String = HScriptManager.luaTweenSig.get(k);
                if (sg == null) return true;
                var flds:String = "," + sg.substr(sg.lastIndexOf("|") + 1);
                for (f in Reflect.fields(v)) if (flds.indexOf("," + f + "=") >= 0) return true;
            }
            return false;
        }
        function _twLateFlush(tm:FlxTimer):Void
        {
            var list:Array<Dynamic> = _twLate;
            _twLate = [];
            for (e in list)
            {
                try
                {
                    var key:String = e.key;
                    var n:Int = e.n;
                    if (_twLateKeys.get(key) != n) continue;
                    _twLateKeys.remove(key);
                    var t:FlxTween = HScriptManager.luaTweens.get(key);
                    if (t != null && t.active && !t.finished) continue;
                    var moved:Bool = false;
                    for (f in Reflect.fields(e.v))
                    {
                        var cur:Dynamic = Reflect.getProperty(e.obj, f);
                        var dst:Dynamic = Reflect.field(e.v, f);
                        if (cur != null && dst != null && Std.isOfType(cur, Float) && Std.isOfType(dst, Float) && Math.abs((cur:Float) - (dst:Float)) > 0.0001) { moved = true; break; }
                    }
                    if (!moved || _twLateBusy(key, e.obj, e.v)) continue;
                    _twPendingSig = null;
                    _twRun(e.tag, e.obj, e.v, e.dur, e.ease, e.vars, null, null);
                }
                catch (err:Dynamic) {}
            }
        }
        function _twLateAdd(tag:Dynamic, obj:Dynamic, v:Dynamic, dur:Float, ease:Dynamic, vars:String):Void
        {
            var key:String = _twKey(Std.string(tag));
            _twLateN++;
            _twLateKeys.set(key, _twLateN);
            _twLate.push({key: key, n: _twLateN, tag: tag, obj: obj, v: v, dur: dur, ease: ease, vars: vars});
            var tick:Int = FlxG.game != null ? FlxG.game.ticks : 0;
            if (tick != _twLateTick)
            {
                _twLateTick = tick;
                new FlxTimer().start(0, _twLateFlush);
            }
        }
        function _twOld(fn:String, tag:Dynamic, target:Dynamic, values:Dynamic, duration:Dynamic, ease:Dynamic):Dynamic
        {
            try
            {
                if (!_twHasSigned(tag)) _twCancel(tag); // Con un tween firmado (_twSig) la cancelación se decide más abajo.
                if (target == null) return null;
                // Micro-sprite interceptado por ParticleManager: su capa anima x/y/alpha/angle con la misma curva, sin FlxTween.
                // Si algún script espera el onTweenCompleted de ese tag, o el campo es otro, se crea el tween normal.
                if (chimera.backend.ParticleManager.isIntercepted(Std.string(target))
                    && (tag == null || !HScriptManager.instance.tweenTagHasListener(Std.string(tag)))
                    && chimera.backend.ParticleManager.tweenIntercepted(Std.string(target), values, _n(duration, 1), _twEase(ease)))
                {
                    chimera.backend.ParticleManager.tweensSavedTotal++;
                    _twPendingSig = null;
                    return tag != null ? _twKey(Std.string(tag)) : null;
                }
                if (_isProtectedHudTag(Std.string(target)) && _hasBlockedTweenField(values))
                {
                    trace('[HScript:$scriptId] $fn: bloqueado -- "$target" tiene posición/escala protegida (solo textura/alpha/angle).');
                    return null;
                }
                var obj:Dynamic = _resolveTweenTarget(Std.string(target));
                if (obj == null) { _warnOnce('$scriptId|$fn|$target', '[HScript:$scriptId] $fn: no se encontró el objeto "$target"'); return null; }
                var v:Dynamic = _twValues(obj, values);
                if (v == null) return null;
                var sig = _twSig(duration, ease, v);
                if (_twSameRunning(tag, obj, sig)) return _twKey(Std.string(tag));
                _twCancel(tag);
                // Tween hacia donde el objeto ya está = no-op visual; se omite solo si ningún script escucha ese tag.
                if (tag != null && !HScriptManager.instance.tweenTagHasListener(Std.string(tag)))
                {
                    var noop = true;
                    for (f in Reflect.fields(v))
                    {
                        var cur:Dynamic = Reflect.getProperty(obj, f);
                        var dst:Dynamic = Reflect.field(v, f);
                        if (cur == null || dst == null || !Std.isOfType(cur, Float) || !Std.isOfType(dst, Float) || Math.abs((cur:Float) - (dst:Float)) > 0.0001) { noop = false; break; }
                    }
                    if (noop && !_twOtherOnObj(tag, obj))
                    {
                        _twPendingSig = null;
                        _twLateAdd(tag, obj, v, _n(duration, 1), ease, Std.string(target));
                        return _twKey(Std.string(tag));
                    }
                }
                _twPendingSig = sig;
                return _twRun(tag, obj, v, _n(duration, 1), ease, Std.string(target), null, null);
            }
            catch (e:Dynamic) { trace('[HScript:$scriptId] $fn error: $e'); return null; }
        }
        function _twNote(tag:Dynamic, note:Dynamic, values:Dynamic, scaleTarget:Bool, duration:Dynamic, ease:Dynamic):Dynamic
        {
            try
            {
                if (!_twHasSigned(tag)) _twCancel(tag); // Con un tween firmado (_twSig) la cancelación se decide más abajo.
                // Psych noteTweenFunction: strumLineNotes.members[note % length] (0.7.3: note < 0 -> 0).
                var ni:Int = Std.int(_n(note, 0));
                if (ni < 0) ni = 0;
                var totalStrums:Int = 0;
                if (PlayState.instance != null)
                {
                    if (PlayState.instance.opponentStrums != null) totalStrums += PlayState.instance.opponentStrums.length;
                    if (PlayState.instance.playerStrums != null) totalStrums += PlayState.instance.playerStrums.length;
                }
                if (totalStrums > 0) ni = ni % totalStrums;
                var strum:StrumNote = getStrum(ni);
                if (strum == null) return null;
                if (_isProtectedHudGroup("strumLineNotes") && (scaleTarget || (values != null && (Reflect.hasField(values, "x") || Reflect.hasField(values, "y")))))
                {
                    trace('[HScript:$scriptId] noteTween: bloqueado -- la posición/escala del strum está protegida (solo textura/alpha/angle).');
                    return null;
                }
                var obj:Dynamic = strum;
                if (scaleTarget) obj = strum.scale;
                var v:Dynamic = _twValues(obj, values);
                if (v == null) return null;
                // noteTween con duración ~0 (ej. 0.001 en cada frame, modcharts "wavy"): termina en el siguiente update, así que se asigna el
                // destino directo y se evita crear un FlxTween por strum y frame. Con onTweenCompleted escuchando el tag se usa el tween normal.
                if (tag != null && _n(duration, 1) <= 0.002 && !HScriptManager.instance.tweenTagHasListener(Std.string(tag)))
                {
                    _twCancel(tag);
                    for (f in Reflect.fields(v))
                    {
                        var dv:Dynamic = Reflect.field(v, f);
                        if (dv != null && Std.isOfType(dv, Float)) Reflect.setProperty(obj, f, dv);
                    }
                    _twPendingSig = null;
                    return Std.string(tag);
                }
                var sig = _twSig(duration, ease, v);
                if (_twSameRunning(tag, obj, sig)) return Std.string(tag);
                _twCancel(tag);
                _twPendingSig = sig;
                // Tween a donde el strum ya está = no-op visual: se omite solo si todos los campos ya valen el destino.
                // Diferencia con Psych: ese tween no dispara onTweenCompleted.
                var noop = true;
                for (f in Reflect.fields(v))
                {
                    var cur:Dynamic = Reflect.getProperty(obj, f);
                    var dst:Dynamic = Reflect.field(v, f);
                    if (cur == null || dst == null || !Std.isOfType(cur, Float) || !Std.isOfType(dst, Float) || Math.abs((cur:Float) - (dst:Float)) > 0.0001) { noop = false; break; }
                }
                if (noop && !_twOtherOnObj(tag, obj))
                {
                    _twPendingSig = null;
                    if (tag != null) _twLateAdd(tag, obj, v, _n(duration, 1), ease, null);
                    return Std.string(tag);
                }
                return _twRun(tag, obj, v, _n(duration, 1), ease, null, null, null);
            }
            catch (e:Dynamic) { trace('[HScript:$scriptId] noteTween error: $e'); return null; }
        }
        set("doTweenX", function(tag:Dynamic, target:Dynamic, value:Dynamic, duration:Dynamic, ?ease:Dynamic):Dynamic {
            return _twOld("doTweenX", tag, target, {x: value}, duration, ease);
        });
        set("doTweenY", function(tag:Dynamic, target:Dynamic, value:Dynamic, duration:Dynamic, ?ease:Dynamic):Dynamic {
            return _twOld("doTweenY", tag, target, {y: value}, duration, ease);
        });
        set("doTweenAngle", function(tag:Dynamic, target:Dynamic, value:Dynamic, duration:Dynamic, ?ease:Dynamic):Dynamic {
            return _twOld("doTweenAngle", tag, target, {angle: value}, duration, ease);
        });
        set("doTweenAlpha", function(tag:Dynamic, target:Dynamic, value:Dynamic, duration:Dynamic, ?ease:Dynamic):Dynamic {
            return _twOld("doTweenAlpha", tag, target, {alpha: value}, duration, ease);
        });
        set("doTweenZoom", function(tag:Dynamic, camera:Dynamic, value:Dynamic, duration:Dynamic, ?ease:Dynamic):Dynamic {
            var cam:String = (camera == null) ? "camGame" : Std.string(camera);
            var lc:String = StringTools.trim(cam).toLowerCase();
            if (lc == "camgame" || lc == "game") cam = "camGame";
            else if (lc == "camhud" || lc == "hud") cam = "camHUD";
            else if (lc == "camother" || lc == "other") cam = "camOther";
            return _twOld("doTweenZoom", tag, cam, {zoom: value}, duration, ease);
        });
        set("doTweenColor", function(tag:Dynamic, target:Dynamic, targetColor:Dynamic, duration:Dynamic, ?ease:Dynamic):Dynamic {
            try
            {
                _twCancel(tag);
                var obj:Dynamic = (target == null) ? null : _resolveTweenTarget(Std.string(target));
                if (obj == null || !_twHas(obj, "color")) { _warnOnce('$scriptId|doTweenColor|$target', '[HScript:$scriptId] doTweenColor: no se encontró el objeto "$target"'); return null; }
                return _twRun(tag, obj, null, _n(duration, 1), ease, Std.string(target), null, (targetColor == null) ? "FFFFFF" : targetColor);
            }
            catch (e:Dynamic) { trace('[HScript:$scriptId] doTweenColor error: $e'); return null; }
        });
        set("doTweenScale", function(tag:Dynamic, target:Dynamic, toX:Dynamic, toY:Dynamic, duration:Dynamic, ?ease:Dynamic):Dynamic {
            try
            {
                _twCancel(tag);
                if (target != null && _isProtectedHudTag(Std.string(target)))
                {
                    trace('[HScript:$scriptId] doTweenScale: bloqueado -- "$target" tiene escala protegida.');
                    return null;
                }
                var obj:Dynamic = (target == null) ? null : _resolveTweenTarget(Std.string(target));
                if (obj == null || !_twHas(obj, "scale")) { _warnOnce('$scriptId|doTweenScale|$target', '[HScript:$scriptId] doTweenScale: no se encontró el objeto "$target"'); return null; }
                var sc:Dynamic = obj.scale;
                var v:Dynamic = _twValues(sc, {x: toX, y: toY});
                if (v == null) return null;
                return _twRun(tag, sc, v, _n(duration, 1), ease, Std.string(target), null, null);
            }
            catch (e:Dynamic) { trace('[HScript:$scriptId] doTweenScale error: $e'); return null; }
        });
        set("cancelTween", function(tag:Dynamic) {
            try { _twCancel(tag); } catch (e:Dynamic) {}
        });
        // Devuelve a lo normal (angle 0, x/y 0) las cámaras que un script dejó giradas o desplazadas.
        // camera: nombre de cámara; nil o "all" = game, hud y other. duration <= 0 = inmediato. Devuelve true si había algo que corregir.
        set("resetCameraTransform", function(?camera:Dynamic, ?duration:Dynamic, ?ease:Dynamic):Bool {
            var fixed:Bool = false;
            try
            {
                var cs:String = (camera == null) ? "all" : StringTools.trim(Std.string(camera));
                var names:Array<String> = (cs == "" || cs.toLowerCase() == "all") ? ["game", "hud", "other"] : [cs];
                var dur:Float = _n(duration, 0.5);
                var easeName:Dynamic = (ease == null) ? "quadOut" : ease;
                for (nm in names)
                {
                    var cam:FlxCamera = getCamera(nm);
                    if (cam == null) continue;
                    var v:Dynamic = {};
                    var off:Bool = false;
                    if (Math.abs(cam.angle) > 0.0001) { Reflect.setField(v, "angle", 0.0); off = true; }
                    if (Math.abs(cam.x) > 0.0001) { Reflect.setField(v, "x", 0.0); off = true; }
                    if (Math.abs(cam.y) > 0.0001) { Reflect.setField(v, "y", 0.0); off = true; }
                    if (!off) continue;
                    fixed = true;
                    var rtag:String = "__camReset_" + nm.toLowerCase();
                    _twCancel(rtag);
                    if (dur <= 0)
                    {
                        cam.angle = 0;
                        cam.x = 0;
                        cam.y = 0;
                        continue;
                    }
                    _twPendingSig = null;
                    _twRun(rtag, cam, v, dur, null, null, {ease: easeName}, null);
                }
            }
            catch (e:Dynamic) { trace('[HScript:$scriptId] resetCameraTransform error: $e'); }
            return fixed;
        });
        set("noteTweenX", function(tag:Dynamic, note:Dynamic, value:Dynamic, duration:Dynamic, ?ease:Dynamic):Dynamic {
            return _twNote(tag, note, {x: value}, false, duration, ease);
        });
        set("noteTweenY", function(tag:Dynamic, note:Dynamic, value:Dynamic, duration:Dynamic, ?ease:Dynamic):Dynamic {
            return _twNote(tag, note, {y: value}, false, duration, ease);
        });
        set("noteTweenAngle", function(tag:Dynamic, note:Dynamic, value:Dynamic, duration:Dynamic, ?ease:Dynamic):Dynamic {
            return _twNote(tag, note, {angle: value}, false, duration, ease);
        });
        set("noteTweenAlpha", function(tag:Dynamic, note:Dynamic, value:Dynamic, duration:Dynamic, ?ease:Dynamic):Dynamic {
            return _twNote(tag, note, {alpha: value}, false, duration, ease);
        });
        set("noteTweenScale", function(tag:Dynamic, note:Dynamic, value:Dynamic, duration:Dynamic, ?ease:Dynamic):Dynamic {
            return _twNote(tag, note, {x: value, y: value}, true, duration, ease);
        });
        // Como Psych, tweenea StrumNote.direction (ángulo de viaje de las notas), no el angle de la flecha.
        set("noteTweenDirection", function(tag:Dynamic, note:Dynamic, value:Dynamic, duration:Dynamic, ?ease:Dynamic):Dynamic {
            return _twNote(tag, note, {direction: value}, false, duration, ease);
        });
        // JS Engine noteTweenScaleX/Y: value se multiplica por la escala base del strum (StrumNote.realScale; 0.7 en Psych).
        set("noteTweenScaleX", function(tag:Dynamic, note:Dynamic, value:Dynamic, duration:Dynamic, ?ease:Dynamic):Dynamic {
            return _twNote(tag, note, {x: _n(value, 1) * StrumNote.realScale}, true, duration, ease);
        });
        set("noteTweenScaleY", function(tag:Dynamic, note:Dynamic, value:Dynamic, duration:Dynamic, ?ease:Dynamic):Dynamic {
            return _twNote(tag, note, {y: _n(value, 1) * StrumNote.realScale}, true, duration, ease);
        });
        // startTween(tag, vars, values, duration, options): tween genérico de Psych. options = {ease, type,
        // startDelay, loopDelay, onStart, onUpdate, onComplete} (los on* son NOMBRES de función Lua).
        set("startTween", function(tag:Dynamic, vars:Dynamic, ?values:Dynamic, ?duration:Dynamic, ?options:Dynamic):Dynamic {
            try
            {
                _twCancel(tag);
                if (vars == null) return null;
                if (_isProtectedHudTag(Std.string(vars)) && _hasBlockedTweenField(values))
                {
                    trace('[HScript:$scriptId] startTween: bloqueado -- "$vars" tiene posición/escala protegida (solo textura/alpha/angle).');
                    return null;
                }
                var obj:Dynamic = _resolveTweenTarget(Std.string(vars));
                if (obj == null) { _warnOnce('$scriptId|startTween|$vars', '[HScript:$scriptId] startTween: no se encontró el objeto "$vars"'); return null; }
                if (values == null) { trace('[HScript:$scriptId] startTween: no hay valores en el 3er argumento'); return null; }
                var v:Dynamic = _twValues(obj, values);
                if (v == null) return null;
                // Psych: sin options no hay callbacks (ni onTweenCompleted); {} = sin callbacks, ease linear.
                var key:Dynamic = _twRun(tag, obj, v, _n(duration, 1), null, Std.string(vars), options != null ? options : {}, null);
                return (key != null && tag != null) ? Std.string(tag) : null;
            }
            catch (e:Dynamic) { trace('[HScript:$scriptId] startTween error: $e'); return null; }
        });

        // Psych llama RecalculateRating() tras cada cambio: refresca el texto de score y dispara onUpdateScore.
        set("addScore", function(?value:Dynamic) {
            var g:PlayState = PlayState.instance; if (g == null) return;
            g.songScore += Std.int(_n(value, 0)); g.updateScore();
        });
        set("addMisses", function(?value:Dynamic) {
            var g:PlayState = PlayState.instance; if (g == null) return;
            g.songMisses += Std.int(_n(value, 0)); g.updateScore();
        });
        set("addHits", function(?value:Dynamic) {
            var g:PlayState = PlayState.instance; if (g == null) return;
            g.songHits += Std.int(_n(value, 0)); g.updateScore();
        });
        set("setScore", function(?value:Dynamic) {
            var g:PlayState = PlayState.instance; if (g == null) return;
            g.songScore = Std.int(_n(value, 0)); g.updateScore();
        });
        set("setMisses", function(?value:Dynamic) {
            var g:PlayState = PlayState.instance; if (g == null) return;
            g.songMisses = Std.int(_n(value, 0)); g.updateScore();
        });
        set("setHits", function(?value:Dynamic) {
            var g:PlayState = PlayState.instance; if (g == null) return;
            g.songHits = Std.int(_n(value, 0)); g.updateScore();
        });
        set("getHits", function():Int { return PlayState.instance != null ? PlayState.instance.songHits : 0; });
        set("setRatingPercent", function(?value:Dynamic) {
            var g:PlayState = PlayState.instance; if (g == null) return;
            g.ratingPercent = _n(value, 0);
            setOnAllScripts("rating", g.ratingPercent);
        });
        set("setRatingName", function(?value:Dynamic) {
            var g:PlayState = PlayState.instance; if (g == null) return;
            g.ratingName = (value == null) ? "" : Std.string(value);
            setOnAllScripts("ratingName", g.ratingName);
        });
        set("setRatingFC", function(?value:Dynamic) {
            var g:PlayState = PlayState.instance; if (g == null) return;
            g.ratingFC = (value == null) ? "" : Std.string(value);
            setOnAllScripts("ratingFC", g.ratingFC);
        });
        set("updateScoreText", function() {
            if (PlayState.instance != null) PlayState.instance.updateScoreText();
        });
        // left = parte ya recorrida de la barra, right = parte restante.
        set("setTimeBarColors", function(?left:Dynamic, ?right:Dynamic) {
            try
            {
                var g:PlayState = PlayState.instance;
                if (g == null || g.timeBar == null) return;
                if (left != null && Std.string(left) != "") g.timeBarLeftColor = colorFromStringPsych(Std.string(left));
                if (right != null && Std.string(right) != "") g.timeBarRightColor = colorFromStringPsych(Std.string(right));
                g.timeBar.createFilledBar(g.timeBarRightColor, g.timeBarLeftColor);
            }
            catch (e:Dynamic) { trace('[HScript:$scriptId] setTimeBarColors error: $e'); }
        });

        // findScript de Psych: <mod>/<ruta>, assets/<ruta>, o la ruta tal cual.
        function _findScriptFile(name:String, ext:String):String
        {
            if (name == null) return null;
            var n:String = StringTools.trim(name).split("\\").join("/");
            if (!StringTools.endsWith(n.toLowerCase(), ext)) n += ext;
            var full:String = Paths.modFolderPath(n);
            if (full != null && FileSystem.exists(full)) return full;
            full = Paths.getPreloadPath(n);
            if (full != null && FileSystem.exists(full)) return full;
            return FileSystem.exists(n) ? n : null;
        }
        function _addScriptFile(fn:String, name:String, ext:String, ignoreRunning:Dynamic):Bool
        {
            try
            {
                var full:String = _findScriptFile(name, ext);
                if (full == null) { trace('[HScript:$scriptId] $fn: el script "$name" no existe'); return false; }
                var id:String = "mod_" + sanitizeScriptId(name);
                if (isActive(id))
                {
                    if (ignoreRunning != true) { trace('[HScript:$scriptId] $fn: el script "$name" ya está corriendo'); return false; }
                    id += "_" + (HScriptManager._extraScriptCounter++);
                }
                return loadScript(id, full);
            }
            catch (e:Dynamic) { trace('[HScript:$scriptId] $fn error: $e'); return false; }
        }
        // Diferido con FlxTimer(0): no es seguro destruir un script mientras se está ejecutando (ver close()).
        function _removeScriptFile(fn:String, name:String, ext:String):Bool
        {
            try
            {
                if (name == null) return false;
                var wanted:String = StringTools.trim(name).split("\\").join("/").toLowerCase();
                if (!StringTools.endsWith(wanted, ext)) wanted += ext;
                var found:Array<String> = [];
                for (id in scriptPaths.keys())
                {
                    var p:String = scriptPaths.get(id);
                    if (p == null) continue;
                    var norm:String = p.split("\\").join("/").toLowerCase();
                    if (norm == wanted || StringTools.endsWith(norm, "/" + wanted)) found.push(id);
                }
                if (found.length == 0) { trace('[HScript:$scriptId] $fn: el script "$name" no está corriendo'); return false; }
                new FlxTimer().start(0, function(_) {
                    for (id in found) { try { unloadScript(id); } catch (e:Dynamic) {} }
                });
                return true;
            }
            catch (e:Dynamic) { trace('[HScript:$scriptId] $fn error: $e'); return false; }
        }
        set("addLuaScript", function(luaFile:String, ?ignoreAlreadyRunning:Dynamic):Bool {
            return _addScriptFile("addLuaScript", luaFile, ".lua", ignoreAlreadyRunning);
        });
        set("addHScript", function(scriptFile:String, ?ignoreAlreadyRunning:Dynamic):Bool {
            return _addScriptFile("addHScript", scriptFile, ".hx", ignoreAlreadyRunning);
        });
        set("removeLuaScript", function(luaFile:String):Bool { return _removeScriptFile("removeLuaScript", luaFile, ".lua"); });
        set("removeHScript", function(scriptFile:String):Bool { return _removeScriptFile("removeHScript", scriptFile, ".hx"); });

        // Sin estos stubs el script Lua aborta con "attempt to call a nil value". Los logros consultan
        // chimera.backend.Achievements (ids distintos a los .json de Psych).
        set("achievementExists", function(?name:Dynamic):Bool {
            if (name == null) return false;
            var id = Std.string(name);
            for (a in chimera.backend.Achievements.getAll()) if (a.id == id) return true;
            return false;
        });
        set("isAchievementUnlocked", function(?name:Dynamic):Bool {
            return (name != null) ? chimera.backend.Achievements.isUnlocked(Std.string(name)) : false;
        });
        // No-op a propósito: Psych asume logros definidos por el mod (JSON en achievements/, score por logro);
        // chimera.backend.Achievements es una lista fija del motor, sin score ni logros custom.
        set("unlockAchievement", function(?name:Dynamic):Dynamic { return null; });
        set("getAchievementScore", function(?name:Dynamic):Float { return 0; });
        set("setAchievementScore", function(?name:Dynamic, ?value:Dynamic, ?saveIfNotUnlocked:Dynamic):Dynamic { return null; });
        set("addAchievementScore", function(?name:Dynamic, ?value:Dynamic):Dynamic { return null; });
        set("changeDiscordPresence", function(?details:Dynamic, ?state:Dynamic, ?smallImageKey:Dynamic, ?hasStartTimestamp:Dynamic, ?endTimestamp:Dynamic, ?largeImageKey:Dynamic) {
            #if DISCORD_ALLOWED
            var d:String = (details != null) ? Std.string(details) : null;
            var s:String = (state != null) ? Std.string(state) : null;
            var sik:String = (smallImageKey != null) ? Std.string(smallImageKey) : null;
            var hst:Bool = (hasStartTimestamp == true);
            var et:Float = (endTimestamp != null) ? Std.parseFloat(Std.string(endTimestamp)) : 0;
            var lik:String = (largeImageKey != null) ? Std.string(largeImageKey) : null;
            chimera.backend.DiscordClient.setLuaPresence(d, s, sik, hst, et, lik);
            #end
        });
        set("changeDiscordClientID", function(?id:Dynamic) {
            #if DISCORD_ALLOWED
            chimera.backend.DiscordClient.changeClientID((id != null) ? Std.string(id) : null);
            #end
        });
        // Sin sistema de idiomas: devuelve el texto por defecto reemplazando {1}, {2}...
        set("getTranslationPhrase", function(?key:Dynamic, ?defaultPhrase:Dynamic, ?values:Dynamic):String {
            var text:String = (defaultPhrase != null) ? Std.string(defaultPhrase) : (key != null ? Std.string(key) : "");
            if (values != null && Std.isOfType(values, Array))
            {
                var arr:Array<Dynamic> = cast values;
                for (i in 0...arr.length) text = StringTools.replace(text, "{" + (i + 1) + "}", Std.string(arr[i]));
            }
            return text;
        });
        set("getFileTranslation", function(?key:Dynamic):String { return key != null ? Std.string(key) : ""; });
        set("updateHitboxFromGroup", function(group:String, index:Int) {
            try
            {
                var grp:Dynamic = Reflect.getProperty(PlayState.instance, group);
                if (grp == null) return;
                var members:Dynamic = Std.isOfType(grp, Array) ? grp : Reflect.getProperty(grp, "members");
                var item:Dynamic = (members != null && index >= 0 && index < members.length) ? members[index] : null;
                if (item != null) item.updateHitbox();
            }
            catch (e:Dynamic) {}
        });
        set("setShaderIntArray", function(obj:String, prop:String, values:Dynamic):Bool {
            try
            {
                var shader = _getShaderFromTarget(obj);
                if (shader == null || !Std.isOfType(values, Array)) return false;
                return ShaderManager.setShaderIntArrayOn(shader, prop, cast values);
            }
            catch (e:Dynamic) { return false; }
        });
        set("setShaderBoolArray", function(obj:String, prop:String, values:Dynamic):Bool {
            try
            {
                var shader = _getShaderFromTarget(obj);
                if (shader == null || !Std.isOfType(values, Array)) return false;
                return ShaderManager.setShaderBoolArrayOn(shader, prop, cast values);
            }
            catch (e:Dynamic) { return false; }
        });

        set("import", function(className:String) {
            var cls = resolveClassSafe(className);
            if (cls != null) set(className.split(".").pop(), cls);
        });
    }

    // Clases de Psych 1.0 con otra forma en Chimera (ver PsychShims). Solo para imports y presets de HScript;
    // la API Lua (callMethodFromClass, etc.) usa las clases reales.
    static var PSYCH_SHIMS:Map<String, Dynamic> = null;
    static function _psychShimFor(className:String):Dynamic
    {
        if (className == null) return null;
        if (PSYCH_SHIMS == null)
        {
            PSYCH_SHIMS = [
                "animate.FlxAnimate" => PsychShims.PsychAnimate,
                "animate.FlxAnimateFrames" => PsychShims.PsychAnimateFrames,
                "backend.WeekData" => PsychShims.PsychWeekData,
                "backend.Highscore" => PsychShims.PsychHighscore,
                "backend.Difficulty" => PsychShims.PsychDifficulty,
                "sys.FileSystem" => PsychShims.PsychFileSystem,
                "sys.io.File" => PsychShims.PsychFile,
                "vlc.MP4Handler" => chimera.scripts.VideoShims.MP4HandlerShim,
                "hxcodec.VideoHandler" => chimera.scripts.VideoShims.MP4HandlerShim,
                "hxvlc.flixel.FlxVideoSprite" => chimera.scripts.VideoShims.HxvlcVideoSprite
            ];
            if (!_shimFallbacksAdded)
            {
                _shimFallbacksAdded = true;
                CustomInterp.classFallbacks.push({from: PsychShims.PsychWeekData, to: chimera.backend.WeekData});
                CustomInterp.classFallbacks.push({from: PsychShims.PsychHighscore, to: chimera.backend.Highscore});
            }
        }
        return PSYCH_SHIMS.get(className);
    }
    static var _shimFallbacksAdded:Bool = false;
    static var _cnFallbacksAdded:Bool = false;

    // getModSetting de Psych 1.0: FlxG.save.data.modSettings[mod][tag]; si no, "value" de data/settings.json del mod
    // (type key/keybind -> {keyboard, gamepad}). modName por defecto = mod activo; sin settings.json cae al setting de gameplay.
    static var _modSettingsCache:Map<String, Map<String, Dynamic>> = new Map();
    public static function getModSettingPsych(saveTag:String, ?modName:String):Dynamic
    {
        if (saveTag == null) return null;
        if (modName == null || modName.length == 0) modName = chimera.backend.ModContext.activeModDir;
        if (modName == null || modName.length == 0) return ClientPrefs.getGameplaySetting(saveTag);
        try
        {
            var all:Dynamic = FlxG.save.data.modSettings;
            if (all != null && Std.isOfType(all, haxe.ds.StringMap))
            {
                var m:Dynamic = (all : haxe.ds.StringMap<Dynamic>).get(modName);
                if (m != null && Std.isOfType(m, haxe.ds.StringMap) && (m : haxe.ds.StringMap<Dynamic>).exists(saveTag))
                    return (m : haxe.ds.StringMap<Dynamic>).get(saveTag);
            }
        }
        catch (e:Dynamic) {}
        var settings = _modSettingsCache.get(modName);
        if (settings == null)
        {
            var path = chimera.backend.Mods.getModsFolder() + modName + '/data/settings.json';
            if (!FileSystem.exists(path)) return ClientPrefs.getGameplaySetting(saveTag);
            settings = new Map();
            try
            {
                var arr:Dynamic = CoolUtil.parseJsonLenient(File.getContent(path), path);
                if (Std.isOfType(arr, Array))
                    for (sub in (arr : Array<Dynamic>))
                    {
                        if (sub == null || sub.save == null) continue;
                        var key = Std.string(sub.save);
                        if (settings.exists(key)) continue;
                        var t = Std.string(sub.type);
                        if (t != 'keybind' && t != 'key') { if (sub.value != null) settings.set(key, sub.value); }
                        else settings.set(key, {keyboard: sub.keyboard, gamepad: sub.gamepad});
                    }
            }
            catch (e:Dynamic) { trace('[HScriptManager] settings.json inválido: $path ($e)'); }
            _modSettingsCache.set(modName, settings);
        }
        return settings.get(saveTag);
    }

    // Nombres de HUD de otras versiones de Psych sin objeto propio en Chimera.
    // 1.0: healthBar es Bar (healthBar.bg/leftBar/rightBar). 0.6: timeBarBG (AttachedSprite).
    static function _hudAlias(path:String):String
    {
        if (path == null || path.length < 8) return path;
        var c0 = path.charCodeAt(0);
        if (c0 != 'h'.code && c0 != 't'.code) return path;
        for (pre in _HUD_ALIAS_KEYS)
            if (path == pre || StringTools.startsWith(path, pre + "."))
                return _HUD_ALIAS[pre] + path.substr(pre.length);
        return path;
    }
    static var _HUD_ALIAS_KEYS:Array<String> = ["healthBar.bg", "healthBar.leftBar", "healthBar.rightBar", "timeBarBG", "timeBar.bg", "timeBar.leftBar", "timeBar.rightBar"];
    static var _HUD_ALIAS:Map<String, String> = [
        "healthBar.bg" => "healthBarBG", "healthBar.leftBar" => "healthBar", "healthBar.rightBar" => "healthBar",
        "timeBarBG" => "timeBar", "timeBar.bg" => "timeBar", "timeBar.leftBar" => "timeBar", "timeBar.rightBar" => "timeBar"
    ];

    private function _getSpr(tag:String):FlxSprite
    {
        if (PlayState.instance == null) return null;
        tag = _hudAlias(tag);
        var spr = PlayState.instance.getLuaSprite(tag);
        if (spr != null || tag == null) return spr;
        try
        {
            var f:Dynamic = Reflect.getProperty(PlayState.instance, tag);
            if (f != null && Std.isOfType(f, FlxSprite)) return cast f;
        }
        catch (e:Dynamic) {}
        // Ruta con puntos como Psych (LuaUtils.getPropertyLoop + getVarInArray):
        // raíz = sprite Lua o campo de PlayState, resto navegado con getNestedProperty.
        var dot:Int = tag.indexOf(".");
        if (dot > 0)
        {
            try
            {
                var rootName:String = tag.substr(0, dot);
                var root:Dynamic = PlayState.instance.getLuaSprite(rootName);
                if (root == null) root = Reflect.getProperty(PlayState.instance, rootName);
                var v:Dynamic = (root != null) ? getNestedProperty(tag.substr(dot + 1), root) : null;
                if (v != null && Std.isOfType(v, FlxSprite)) return cast v;
            }
            catch (e:Dynamic) {}
        }
        return null;
    }

    /**
     * Acepta nombre de dirección ("left"/"down"/"up"/"right") o índice de columna (0-8), como Psych.
     * El índice se resuelve contra los binds de la canción actual (4K y multikey 5K-9K), no contra una tecla fija.
     */
    private function _padKeyCheck(key:Dynamic, mode:String):Bool
    {
        var pad = FlxG.gamepads.firstActive;
        if (pad == null || key == null) return false;
        var name:String = (Std.isOfType(key, Int) || Std.isOfType(key, Float))
            ? (Std.int(key) >= 0 && Std.int(key) < 4 ? ["left", "down", "up", "right"][Std.int(key)] : "")
            : Std.string(key).toLowerCase();
        var btns:Array<flixel.input.gamepad.FlxGamepadInputID> = switch (name)
        {
            case "left":   [flixel.input.gamepad.FlxGamepadInputID.DPAD_LEFT, flixel.input.gamepad.FlxGamepadInputID.X, flixel.input.gamepad.FlxGamepadInputID.LEFT_STICK_DIGITAL_LEFT];
            case "down":   [flixel.input.gamepad.FlxGamepadInputID.DPAD_DOWN, flixel.input.gamepad.FlxGamepadInputID.A, flixel.input.gamepad.FlxGamepadInputID.LEFT_STICK_DIGITAL_DOWN];
            case "up":     [flixel.input.gamepad.FlxGamepadInputID.DPAD_UP, flixel.input.gamepad.FlxGamepadInputID.Y, flixel.input.gamepad.FlxGamepadInputID.LEFT_STICK_DIGITAL_UP];
            case "right":  [flixel.input.gamepad.FlxGamepadInputID.DPAD_RIGHT, flixel.input.gamepad.FlxGamepadInputID.B, flixel.input.gamepad.FlxGamepadInputID.LEFT_STICK_DIGITAL_RIGHT];
            case "accept": [flixel.input.gamepad.FlxGamepadInputID.A, flixel.input.gamepad.FlxGamepadInputID.START];
            case "back":   [flixel.input.gamepad.FlxGamepadInputID.B];
            case "pause":  [flixel.input.gamepad.FlxGamepadInputID.START];
            case "reset":  [flixel.input.gamepad.FlxGamepadInputID.BACK];
            default: null;
        };
        if (btns == null) return false;
        return switch (mode)
        {
            case "justPressed": pad.anyJustPressed(btns);
            case "pressed": pad.anyPressed(btns);
            case "justReleased": pad.anyJustReleased(btns);
            default: false;
        };
    }

    private function _resolveKeyCheck(key:Dynamic, mode:String):Bool
    {
        try
        {
            var binds:Array<flixel.input.keyboard.FlxKey> = null;

            if (Std.isOfType(key, Int) || Std.isOfType(key, Float))
            {
                var col = Std.int(key);
                if (PlayState.instance != null)
                {
                    var kc = PlayState.instance.keyCount;
                    if (kc <= 4 && col >= 0 && col < Note.directionArray.length)
                        binds = ClientPrefs.keyBinds["note_" + Note.directionArray[col]];
                    else
                        binds = ClientPrefs.getMultikeyBind(kc, col);
                }
            }
            else
            {
                var name = Std.string(key).toLowerCase().trim();
                binds = switch (name)
                {
                    case "left":  ClientPrefs.keyBinds["note_left"];
                    case "down":  ClientPrefs.keyBinds["note_down"];
                    case "up":    ClientPrefs.keyBinds["note_up"];
                    case "right": ClientPrefs.keyBinds["note_right"];
                    // Psych 0.6.3 acepta "space"; 0.7/1.0 cae a controls.justPressed(name) con nombres de control
                    // ("accept", "back", "pause", "reset", "ui_left", "note_up"...).
                    case "space": [flixel.input.keyboard.FlxKey.SPACE];
                    default:
                        if (ClientPrefs.keyBinds.exists(name)) ClientPrefs.keyBinds.get(name) else {
                        var fk = flixel.input.keyboard.FlxKey.fromString(name.toUpperCase());
                        (fk != flixel.input.keyboard.FlxKey.NONE) ? [fk] : null;
                        }
                }
            }

            // Psych: keyJustPressed/keyPressed/keyReleased usan controls (teclado + gamepad).
            if (_padKeyCheck(key, mode)) return true;
            if (binds == null || binds.length == 0) return false;

            return switch (mode)
            {
                case "justPressed": FlxG.keys.anyJustPressed(binds);
                case "pressed": FlxG.keys.anyPressed(binds);
                case "justReleased": FlxG.keys.anyJustReleased(binds);
                default: false;
            };
        }
        catch (e:Dynamic) { return false; }
    }

    private function _callMethodFromObject(root:Dynamic, path:String, args:Array<Dynamic>):Dynamic
    {
        if (root == null || path == null || path.length == 0) return null;
        var split = path.split(".");
        var obj:Dynamic = root;
        var owner:Dynamic = root;
        for (i in 0...split.length)
        {
            var seg = split[i].trim();
            if (obj == null) return null;
            owner = obj;
            // Reflect.field sirve tanto para un campo estático de una Class (callMethodFromClass) como para uno de instancia.
            obj = Reflect.field(obj, seg);
            if (obj == null) obj = Reflect.getProperty(owner, seg);
        }
        var func:Dynamic = obj;
        if (func == null || !Reflect.isFunction(func)) return null;
        return Reflect.callMethod(owner, func, args);
    }

    private function _resolveShaderTarget(name:String):Dynamic
    {
        if (name == null) return null;
        switch (name.toLowerCase())
        {
            case "camgame", "game": return PlayState.instance != null ? PlayState.instance.camGame : null;
            case "camhud", "hud": return PlayState.instance != null ? PlayState.instance.camHUD : null;
            case "camother", "other": return PlayState.instance != null ? PlayState.instance.camOther : null;
        }
        return _resolveObjectRef(name);
    }

    private function _getShaderFromTarget(name:String):FlxRuntimeShader
    {
        var target = _resolveShaderTarget(name);
        if (target == null) return null;
        if (Std.isOfType(target, FlxSprite))
        {
            var spr:FlxSprite = cast target;
            return Std.isOfType(spr.shader, FlxRuntimeShader) ? cast spr.shader : null;
        }
        if (Std.isOfType(target, FlxCamera))
        {
            var cam:FlxCamera = cast target;
            if (cam.filters != null && cam.filters.length > 0)
            {
                var f = cam.filters[0];
                if (Std.isOfType(f, ShaderFilter))
                {
                    var sf:ShaderFilter = cast f;
                    return Std.isOfType(sf.shader, FlxRuntimeShader) ? cast sf.shader : null;
                }
            }
        }
        return null;
    }

    static function _normalizeAnimNameForMatch(name:String):String
    {
        if (name == null) return "";
        return name.toLowerCase().split(" ").join("").split("-").join("").split("_").join("");
    }

    static function _findRegisteredAnimNormalizedForSprite(sprite:FlxSprite, animName:String):String
    {
        if (sprite == null) return null;
        var target = _normalizeAnimNameForMatch(animName);
        if (target.length == 0) return null;
        var names = sprite.animation.getNameList();
        if (names == null) return null;
        for (n in names)
            if (_normalizeAnimNameForMatch(n) == target) return n;
        return null;
    }

    // Tags y grupos de HUD que los mods no pueden mover ni reescalar (setProperty, tweens, scaleObject, startTween).
    // Listas vacías = sin protección, como Psych; agregar nombres acá la reactiva.
    static var PROTECTED_HUD_TAGS:Array<String> = [];
    static var PROTECTED_HUD_GROUPS:Array<String> = [];

    static function _isProtectedHudTag(tag:String):Bool
    {
        if (tag == null) return false;
        return PROTECTED_HUD_TAGS.indexOf(StringTools.trim(tag)) != -1;
    }

    static function _isProtectedHudGroup(name:String):Bool
    {
        if (name == null) return false;
        return PROTECTED_HUD_GROUPS.indexOf(StringTools.trim(name)) != -1;
    }

    static function _isBlockedHudFieldPath(path:String):Bool
    {
        if (path == null || path.length == 0) return false;
        var first = path.split(".")[0];
        var br:Int = first.indexOf("[");
        if (br != -1) first = first.substr(0, br);
        return first == "x" || first == "y" || first == "scale" || first == "scaleX" || first == "scaleY";
    }

    static function _hasBlockedTweenField(values:Dynamic):Bool
    {
        if (values == null) return false;
        try
        {
            return Reflect.hasField(values, "x") || Reflect.hasField(values, "y")
                || Reflect.hasField(values, "scale") || Reflect.hasField(values, "scaleX") || Reflect.hasField(values, "scaleY");
        }
        catch (e:Dynamic) { return false; }
    }

    static function _resolveActualPrefixForSprite(sprite:FlxSprite, prefix:String):String
    {
        if (sprite == null || sprite.frames == null || sprite.frames.frames == null) return null;
        // Coincidencia exacta primero, sin toLowerCase por frame: un trail crea ~20 sprites/s con el atlas completo
        // del personaje (miles de strings por llamada).
        for (f in sprite.frames.frames) if (f.name != null && StringTools.startsWith(f.name, prefix)) return prefix;
        var lp = prefix.toLowerCase();
        for (f in sprite.frames.frames)
        {
            if (f.name == null) continue;
            var lname = f.name.toLowerCase();
            if (StringTools.startsWith(lname, lp))
                return f.name.substr(0, prefix.length);
        }
        var normalizedPrefix = _normalizeAnimNameForMatch(prefix);
        if (normalizedPrefix.length == 0) return null;
        for (f in sprite.frames.frames)
        {
            if (f.name == null) continue;
            var normalizedFrameStart = _normalizeAnimNameForMatch(f.name.substr(0, Std.int(Math.min(f.name.length, prefix.length + 10))));
            if (StringTools.startsWith(normalizedFrameStart, normalizedPrefix))
            {
                var realChars = 0;
                var cutAt = 0;
                for (i in 0...f.name.length)
                {
                    var ch = f.name.charAt(i);
                    if (ch != " " && ch != "-" && ch != "_") realChars++;
                    cutAt = i + 1;
                    if (realChars >= normalizedPrefix.length) break;
                }
                return f.name.substr(0, cutAt);
            }
        }
        return null;
    }

    /**
     * Raíz de callMethod/addInstance/getInstance como Psych (MusicBeatState.getVariables):
     * instancias de createInstance, variables de setVar y, en 1.0, sprites Lua.
     */
    private function _lookupInstance(name:String):Dynamic
    {
        if (name == null) return null;
        var n = StringTools.trim(name);
        if (scriptCreatedInstances.exists(n)) return scriptCreatedInstances.get(n);
        if (PlayState.instance == null) return null;
        if (PlayState.instance.variables.exists(n)) return PlayState.instance.variables.get(n);
        return PlayState.instance.getLuaSprite(n);
    }

    /** Psych parseInstances: instanceArg('x') dentro de los args se resuelve a la instancia. */
    private function _parseInstanceArgs(args:Array<Dynamic>):Array<Dynamic>
    {
        if (args == null) return [];
        var out:Array<Dynamic> = [];
        for (a in args)
        {
            if (Std.isOfType(a, String) && StringTools.startsWith(cast a, "___INSTANCE_ARG___"))
            {
                var rest:String = (cast a:String).substr("___INSTANCE_ARG___".length);
                var name = rest.indexOf("|") != -1 ? rest.split("|")[0] : rest;
                out.push(resolveInstanceArg(name));
            }
            else out.push(a);
        }
        return out;
    }

    /** Como _resolveObjectRef pero acepta cualquier FlxBasic (grupos: strumLineNotes, notes...). */
    private function _resolveOrderObject(tag:String):flixel.FlxBasic
    {
        if (PlayState.instance == null || tag == null) return null;
        var spr:FlxSprite = PlayState.instance.getLuaSprite(tag);
        if (spr != null) return spr;
        var resolved:Dynamic = getNestedProperty(tag, PlayState.instance);
        return Std.isOfType(resolved, flixel.FlxBasic) ? cast resolved : null;
    }

    /** Offset por animación de sprite Lua (Psych ModchartSprite.playAnim). Sin entrada no toca el offset. */
    private function _applyLuaAnimOffset(tag:String, spr:FlxSprite, anim:String):Void
    {
        var ps = PlayState.instance;
        if (ps == null || tag == null || spr == null) return;
        var m = ps.luaSpriteAnimOffsets.get(tag);
        if (m == null) return;
        var o = m.get(anim);
        if (o != null) spr.offset.set(o[0], o[1]);
    }

    static function _dynToInt(v:Dynamic):Int
    {
        if (v == null) return 0;
        var f = Std.parseFloat(Std.string(v));
        return Math.isNaN(f) ? 0 : Std.int(f);
    }

    static function _dynToIntArray(v:Dynamic):Array<Int>
    {
        var out:Array<Int> = [];
        if (v == null) return out;
        if (Std.isOfType(v, String))
        {
            for (p in (v : String).trim().split(","))
            {
                var n:Null<Int> = Std.parseInt(p.trim());
                if (n != null) out.push(n);
            }
        }
        else if (Std.isOfType(v, Array))
        {
            for (x in (v : Array<Dynamic>)) if (x != null) out.push(_dynToInt(x));
        }
        return out;
    }

    private function _resolveObjectRef(tag:String):FlxSprite
    {
        if (PlayState.instance == null) return null;
        var spr:FlxSprite = PlayState.instance.getLuaSprite(tag);
        if (spr != null) return spr;
        var resolved = getNestedProperty(tag, PlayState.instance);
        return Std.isOfType(resolved, FlxSprite) ? cast resolved : null;
    }

    private function _resolveTweenTarget(target:String):Dynamic
    {
        if (PlayState.instance == null) return null;
        target = _hudAlias(target);

        // Un sprite Lua se registra por su tag simple: se separa el primer segmento (tag) del resto de la ruta ("lens_5.scale").
        var dotIdx = target.indexOf(".");
        if (dotIdx == -1)
        {
            var spr:FlxSprite = PlayState.instance.getLuaSprite(target);
            if (spr != null) return spr;
            return getNestedProperty(target, PlayState.instance);
        }

        var baseTag = target.substr(0, dotIdx);
        var restPath = target.substr(dotIdx + 1);
        var luaSpr = PlayState.instance.getLuaSprite(baseTag);
        if (luaSpr != null) return getNestedProperty(restPath, luaSpr);

        return getNestedProperty(target, PlayState.instance);
    }

    private function _scriptIdForFile(luaFile:String):String
    {
        if (luaFile == null) return null;
        var wanted:String = luaFile.replace("\\", "/").toLowerCase();
        if (wanted.indexOf(".") == -1) wanted += ".lua";
        for (id in scriptPaths.keys())
        {
            var p:String = scriptPaths.get(id);
            if (p == null) continue;
            var norm:String = p.replace("\\", "/").toLowerCase();
            if (norm == wanted || StringTools.endsWith(norm, "/" + wanted)) return id;
        }
        return null;
    }

    /** Psych LuaUtils: 'dad'/'opponent', 'gf'/'girlfriend', cualquier otro = boyfriend. */
    private function _psychCharacter(name:String):Character
    {
        if (PlayState.instance == null) return null;
        var c = getCharacter(name);
        return (c != null) ? c : PlayState.instance.boyfriend;
    }

    private function _psychCharacterGroup(name:String):flixel.group.FlxSpriteGroup
    {
        var ps = PlayState.instance;
        if (ps == null) return null;
        return switch ((name == null ? "" : name).toLowerCase())
        {
            case "dad" | "opponent": ps.dadGroup;
            case "gf" | "girlfriend": ps.gfGroup;
            default: ps.boyfriendGroup;
        };
    }

    private function getCharacter(name:String):Character
    {
        if (PlayState.instance == null || name == null) return null;
        return switch(name.toLowerCase()) {
            case "bf" | "boyfriend":    PlayState.instance.boyfriend;
            case "dad" | "opponent":    PlayState.instance.dad;
            case "gf" | "girlfriend":   PlayState.instance.gf;
            default: null;
        };
    }

    private function _getTrailByRole(role:String):CharacterTrail
    {
        if (PlayState.instance == null || role == null) return null;
        return switch (role.toLowerCase().trim())
        {
            case "bf" | "boyfriend" | "0": PlayState.instance.trailBF;
            case "dad" | "opponent" | "1": PlayState.instance.trailDAD;
            case "gf" | "girlfriend" | "2": PlayState.instance.trailGF;
            default: null;
        };
    }

    /**
     * Reconoce por nombre y cantidad de argumentos las llamadas runHaxeFunction de trail (trailInit, trailTick,
     * trailRebuild, trailClear) y las ejecuta sobre una instancia FixRHC del rol. Devuelve false si no aplica.
     */
    private function _tryFixRHC(funcName:String, args:Array<Dynamic>):Bool
    {
        if (PlayState.instance == null || args == null) return false;

        function getInstance(role:String):chimera.scripts.FixRHC
        {
            if (role == null) return null;
            var key = role.toLowerCase().trim();
            if (!PlayState.instance.fixRHC.exists(key))
            {
                var group = switch (key)
                {
                    case "boyfriend": PlayState.instance.boyfriendGroup;
                    case "dad": PlayState.instance.dadGroup;
                    case "gf": PlayState.instance.gfGroup;
                    default: null;
                };
                if (group == null) return null;
                PlayState.instance.fixRHC.set(key, new chimera.scripts.FixRHC(key, group));
            }
            return PlayState.instance.fixRHC.get(key);
        }

        switch (funcName)
        {
            case "trailInit" if (args.length >= 2):
                var inst = getInstance(Std.string(args[0]));
                if (inst == null) return false;
                inst.init(Std.int(args[1]));
                return true;

            case "trailTick" if (args.length >= 6):
                var inst = getInstance(Std.string(args[0]));
                if (inst == null) return false;
                inst.tick(args[1], args[2], args[4], args[5]);
                return true;

            case "trailRebuild" if (args.length >= 2):
                var inst = getInstance(Std.string(args[0]));
                if (inst == null) return false;
                inst.rebuild();
                return true;

            case "trailClear" if (args.length >= 1):
                var inst = getInstance(Std.string(args[0]));
                if (inst == null) return false;
                inst.clearTrail();
                return true;

            default: return false;
        }
    }

    /** instanceArg de Psych ('camHUD', 'playerStrums.members[0]'): cámaras, luego personajes, luego sprites Lua. */
    private function resolveInstanceArg(instanceName:String):Dynamic
    {
        if (instanceName == null) return null;
        var trimmed = instanceName.trim();
        return switch (trimmed.toLowerCase())
        {
            case "camgame", "game": PlayState.instance != null ? PlayState.instance.camGame : null;
            case "camhud", "hud": PlayState.instance != null ? PlayState.instance.camHUD : null;
            case "camother", "other": PlayState.instance != null ? PlayState.instance.camOther : null;
            case "boyfriend", "bf": PlayState.instance != null ? PlayState.instance.boyfriend : null;
            case "dad", "opponent": PlayState.instance != null ? PlayState.instance.dad : null;
            case "gf", "girlfriend": PlayState.instance != null ? PlayState.instance.gf : null;
            default: _resolveInstanceFallback(trimmed);
        }
    }

    /** Psych (parseSingleInstance/getVarInArray): sprite Lua, luego variables de setVar, luego campo de PlayState con ruta. */
    private function _resolveInstanceFallback(name:String):Dynamic
    {
        var spr = _getSpr(name);
        if (spr != null) return spr;
        if (PlayState.instance == null) return null;
        if (PlayState.instance.variables.exists(name)) return PlayState.instance.variables.get(name);
        try { return getNestedProperty(name, PlayState.instance); } catch(e:Dynamic) { return null; }
    }

    /**
     * Como CoolUtil.colorFromString de Psych: nombre ("white"), "#RRGGBB", "0xAARRGGBB" (usa los últimos 6 dígitos)
     * y hex sin prefijo ("FFFFFF"). Si no se puede interpretar devuelve blanco.
     */
    public static function colorFromStringPsych(color:String):Int
    {
        if (color == null) return FlxColor.WHITE;
        var c:String = StringTools.trim(color);
        c = c.split("\t").join("").split("\n").join("").split("\r").join("");
        if (StringTools.startsWith(c, "0x") && c.length >= 6) c = c.substring(c.length - 6);
        var n:Null<FlxColor> = FlxColor.fromString(c);
        if (n == null) n = FlxColor.fromString("#" + c);
        return n != null ? n : FlxColor.WHITE;
    }

    private function getCamera(name:String):FlxCamera
    {
        if (PlayState.instance == null) return FlxG.camera;
        if (name == null) return PlayState.instance.camGame;
        return switch(StringTools.trim(name).toLowerCase()) {
            case "camhud", "hud":     PlayState.instance.camHUD;
            case "camother", "other": PlayState.instance.camOther;
            case "camgame", "game":   PlayState.instance.camGame;
            default:
                // Psych 1.0 LuaUtils.cameraFromString: cámara custom guardada en variables (setVar). Si no, camGame.
                var custom:Dynamic = PlayState.instance.variables.get(name);
                (custom != null && Std.isOfType(custom, FlxCamera)) ? cast custom : PlayState.instance.camGame;
        };
    }

    /** Type.resolveClass exige el nombre con paquete; los mods de Psych pasan el nombre corto ("Conductor", "ClientPrefs"). */
    private static var classNameCache:Map<String, Class<Dynamic>> = new Map();

    // Tweens por tag (Psych los guarda como "tween_<tag>"): cancelTween(tag) los cancela y un doTween* con el mismo tag
    // reemplaza al anterior. Se limpia en unloadAll().
    public static var luaTweens:Map<String, FlxTween> = new Map();
    // Firma (objeto + valores + duración + ease) del tween activo de cada tag (doTween*/noteTween*).
    public static var luaTweenSig:Map<String, String> = new Map();
    public static var luaTweenObj:Map<String, Dynamic> = new Map();
    /** FlxG.game.ticks en que nació cada tween firmado: omitir una llamada repetida solo es equivalente a Psych si el tween es del mismo frame. */
    public static var twKeyCache:Map<String, String> = new Map();
    public static var twKeyCacheN:Int = 0;
    public static var twCountTick:Int = -1;
    public static var twCount:Int = 0;
    public static var twBudgetWarned:Bool = false;
    public static var luaTweenBorn:Map<String, Int> = new Map();
    static var _extraScriptCounter:Int = 0;

    // Clases que los scripts solo piden por reflexión (addHaxeLibrary/callMethodFromClass/import): sin esta referencia
    // Haxe no las compila y Type.resolveClass devuelve null.
    static var _reflectionOnlyClasses:Array<Dynamic> = [chimera.backend.StageData];

    static var CLASS_NAME_ALIASES:Map<String, String> = [
        "GameOverSubstate" => "GameOverSubState",
        "MusicBeatSubstate" => "MusicBeatSubState",
        "PauseSubstate" => "PauseSubState",
        "MainMenuState" => "TitleState",
        "CreditsState" => "AboutState"
    ];

    static var CLIENT_PREFS_ALIASES:Map<String, String> = [
        "middleScroll" => "middlescroll",
        "shaders" => "shadersEnabled",
        "cacheOnGPU" => "gpuCaching",
        "camZooms" => "cameraZoomOnBeat",
        // Psych 0.7+ "antialiasing" = globalAntialiasing; ClientPrefs.antialiasing de Chimera se guarda pero el motor no lo lee.
        "antialiasing" => "globalAntialiasing"
    ];
    // Campos de Psych que Chimera no tiene: solo lectura, con el valor por defecto de Psych.
    static var CLIENT_PREFS_DEFAULTS:Map<String, Dynamic> = [
        "timeBarType" => "Time Left",
        "splashAlpha" => 0.6,
        "splashSkin" => "Psych",
        "noteSkin" => "Default",
        "checkForUpdates" => false,
        "loadingScreen" => true,
        "language" => "en-US"
    ];

    static var DISALLOWED_CLASS_PREFIXES:Array<String> = [
        "sys.io.",
        "sys.FileSystem",
        "sys.net.",
        "sys.Http",
        "haxe.Http",
        "sys.thread.",
        "cpp.",
        "cs.",
        "java.",
        "python.",
        "js.Lib",
        "openfl.filesystem.",
        "openfl.net.URLLoader",
        "openfl.desktop.NativeProcess",
    ];
    static var DISALLOWED_EXACT_CLASSES:Array<String> = [
        "Sys",
    ];

    static function isClassAllowed(className:String):Bool
    {
        if (className == null) return false;
        for (exact in DISALLOWED_EXACT_CLASSES)
            if (className == exact) return false;
        for (prefix in DISALLOWED_CLASS_PREFIXES)
            if (StringTools.startsWith(className, prefix)) return false;
        return true;
    }

    public static function _isEditorClassName(className:String):Bool
    {
        if (className == null) return false;
        var low = className.toLowerCase();
        if (low.indexOf("editors.") != -1) return true;
        var shortName = low.split(".").pop();
        return shortName == "chartingstate" || shortName == "charactereditorstate" || shortName == "editorsmenustate"
            || shortName == "weekeditorstate" || shortName == "menucharactereditorstate" || shortName == "notesplasheditorstate"
            || shortName == "stageeditorstate" || shortName == "dialogueeditorstate" || shortName == "dialoguecharactereditorstate";
    }

    private function resolveClassSafe(className:String):Class<Dynamic>
    {
        if (className == null) return null;
        if (className == "haxe.Json") return JsonShim;
        if (classNameCache.exists(className)) return classNameCache.get(className);

        // Los editores no son accesibles desde scripts de mods (ni por ruta de Psych "states.editors.X" ni por la de Chimera).
        if (_isEditorClassName(className))
        {
            trace('[HScriptManager] ⚠ Un script intentó abrir un editor ("$className"): bloqueado, los editores solo se abren desde el menú.');
            classNameCache.set(className, null);
            return null;
        }
        if (!isClassAllowed(className))
        {
            trace('[HScriptManager] ⚠ Un script intentó resolver la clase "$className", bloqueada por seguridad — si es un mod legítimo, reportalo para revisar la allowlist.');
            classNameCache.set(className, null);
            return null;
        }

        var cls = Type.resolveClass(className);
        if (cls == null)
        {
            // Nombre calificado de Psych ("backend.ClientPrefs"): se prueba "chimera.<ruta completa>" y luego el nombre corto
            // (último segmento) contra la lista.
            var shortName:String = className.split(".").pop();
            if (CLASS_NAME_ALIASES.exists(shortName)) shortName = CLASS_NAME_ALIASES.get(shortName);
            var candidates:Array<String> = [];
            if (className.indexOf(".") != -1 && !StringTools.startsWith(className, "chimera."))
            {
                var pathParts:Array<String> = className.split(".");
                pathParts[pathParts.length - 1] = shortName;
                candidates.push('chimera.' + pathParts.join("."));
            }
            for (pkg in ["backend", "backend.modchart", "backend.modchart.modifiers", "objects", "states", "substates", "scripts", "ui", "core"])
                candidates.push('chimera.$pkg.$shortName');
            for (candidate in candidates)
            {
                cls = Type.resolveClass(candidate);
                if (cls != null) break;
            }
        }
        classNameCache.set(className, cls);
        return cls;
    }

    private function _stepPropFieldName(name:String):String
    {
        if (name == null) return name;
        var br:Int = name.indexOf("[");
        return (br == -1) ? name : name.substr(0, br);
    }

    private function _stepProp(obj:Dynamic, name:String):Dynamic
    {
        if (obj == null || name == null) return null;
        var br:Int = name.indexOf("[");
        var field:String = (br == -1) ? name : name.substr(0, br);
        var cur:Dynamic = obj;
        if (field.length > 0)
        {
            // 'length' de Array/String se lee directo: Reflect sobre un Array de hxcpp no garantiza exponerlo.
            // x/y de un grupo de personaje = posición "Psych" del grupo (como CustomInterp).
            if ((field == "x" || field == "y") && Std.isOfType(obj, flixel.group.FlxSpriteGroup) && CustomInterp._charOfGroup(obj) != null)
                cur = CustomInterp._groupPsychPos(CustomInterp._charOfGroup(obj), field == "x");
            else if (field == "length" && Std.isOfType(obj, Array)) cur = (obj : Array<Dynamic>).length;
            else if (field == "length" && Std.isOfType(obj, String)) cur = (obj : String).length;
            else
            {
                try { cur = Reflect.getProperty(obj, field); }
                catch (e:Dynamic) { return null; }
            }
        }
        var rest:String = (br == -1) ? "" : name.substr(br);
        while (rest.length > 0 && cur != null)
        {
            var close:Int = rest.indexOf("]");
            if (rest.charAt(0) != "[" || close == -1) break;
            var idx:Null<Int> = Std.parseInt(rest.substr(1, close - 1));
            if (idx == null || !Std.isOfType(cur, Array)) return null;
            var arr:Array<Dynamic> = cast cur;
            cur = (idx >= 0 && idx < arr.length) ? arr[idx] : null;
            rest = rest.substr(close + 1);
        }
        return cur;
    }

    private function _normalizePrefsPath(parts:Array<String>):Void
    {
        if (parts.length > 1 && parts[0] == "data") parts.shift();
        if (parts.length > 0 && CLIENT_PREFS_ALIASES.exists(parts[0])) parts[0] = CLIENT_PREFS_ALIASES.get(parts[0]);
    }

    /**
     * Ruta de puntos como Psych (ReflectionFunctions): ('states.PlayState', 'SONG.notes'),
     * ('flixel.FlxG', 'sound.music.time'), ('backend.ClientPrefs', 'data.downScroll').
     */
    private function _getFromClass(className:String, variable:String):Dynamic
    {
        var cls:Class<Dynamic> = resolveClassSafe(className);
        if (cls == null || variable == null) return null;
        var parts:Array<String> = variable.split(".");
        var isPrefs:Bool = (Type.getClassName(cls) == "chimera.backend.ClientPrefs");
        if (isPrefs)
        {
            _normalizePrefsPath(parts);
            if (parts.length == 1 && CLIENT_PREFS_DEFAULTS.exists(parts[0]) && _stepProp(cls, parts[0]) == null)
                return CLIENT_PREFS_DEFAULTS.get(parts[0]);
        }
        var cur:Dynamic = cls;
        for (p in parts)
        {
            if (cur == null) return null;
            cur = _stepProp(cur, p);
        }
        return cur;
    }

    private function _setToClass(className:String, variable:String, value:Dynamic):Void
    {
        var cls:Class<Dynamic> = resolveClassSafe(className);
        if (cls == null || variable == null) return;
        if (!allowScriptAudioResync && PlayState.instance != null)
        {
            var cn:String = Type.getClassName(cls);
            if ((cn == "chimera.backend.Conductor" && (variable == "songPosition" || variable == "offset"))
                || (cn == "flixel.FlxG" && (variable == "sound.music.time" || variable == "sound.music.pitch")))
            {
                _limitNote(currentLuaScriptId != null ? currentLuaScriptId : "script", "setPropertyFromClass('" + className + "', '" + variable + "')");
                return;
            }
        }
        if (!ClientPrefs.scriptsForceWindow)
        {
            var cn2:String = Type.getClassName(cls);
            if ((cn2 == "flixel.FlxG" && (variable == "sound.volume" || variable == "fullscreen"))
                || (cn2 == "openfl.Lib" && variable.indexOf("window.fullscreen") != -1))
            {
                _limitNote(currentLuaScriptId != null ? currentLuaScriptId : "script", "setPropertyFromClass('" + className + "', '" + variable + "')");
                return;
            }
        }
        var parts:Array<String> = variable.split(".");
        if (Type.getClassName(cls) == "chimera.backend.ClientPrefs")
        {
            _normalizePrefsPath(parts);
            if (parts.length == 1)
            {
                // No pisa métodos ni campos inexistentes (p. ej. un mod que asigna 'saveSettings' = true).
                var curVal:Dynamic = null;
                try { curVal = Reflect.getProperty(cls, parts[0]); } catch (e:Dynamic) {}
                if (curVal == null || Reflect.isFunction(curVal)) return;
                // Escribir el mismo valor no hace nada: hay mods que lo repiten cada frame.
                if (curVal == value || (value != null && Std.string(curVal) == Std.string(value))) return;
                chimera.backend.ClientPrefs.rememberScriptOverride(parts[0]);
            }
        }
        var cur:Dynamic = cls;
        for (i in 0...parts.length - 1)
        {
            cur = _stepProp(cur, parts[i]);
            if (cur == null) return;
        }
        var last:String = parts[parts.length - 1];
        var br:Int = last.indexOf("[");
        if (br != -1)
        {
            var container:Dynamic = _stepProp(cur, last.substr(0, br));
            var idx:Null<Int> = Std.parseInt(last.substr(br + 1, last.indexOf("]") - br - 1));
            if (container != null && idx != null && Std.isOfType(container, Array))
            {
                var arr:Array<Dynamic> = cast container;
                if (idx >= 0 && idx < arr.length) arr[idx] = value;
            }
            return;
        }
        try { Reflect.setProperty(cur, last, value); }
        catch (e:Dynamic) { trace('[HScriptManager] setPropertyFromClass "$className.$variable": $e'); }
    }

    public function getNestedProperty(variable:String, obj:Dynamic):Dynamic
    {
        if (variable == null || obj == null) return null;
        var parts   = variable.split(".");
        var current = obj;
        for (p in parts)
        {
            if (current == null) return null;
            current = _stepProp(current, p);
        }
        return current;
    }

    public function setNestedProperty(variable:String, value:Dynamic, obj:Dynamic):Void
    {
        if (variable == null || obj == null) return;
        var parts   = variable.split(".");
        var current = obj;
        for (i in 0...parts.length - 1) { if (current == null) return; current = _stepProp(current, parts[i]); }
        if (current == null) return;
        var field = parts[parts.length - 1];
        var br:Int = field.indexOf("[");
        if (br != -1)
        {
            var container = _stepProp(current, field.substr(0, br));
            var closeIdx = field.indexOf("]", br);
            var idx:Null<Int> = (closeIdx != -1) ? Std.parseInt(field.substring(br + 1, closeIdx)) : null;
            if (container != null && idx != null && Std.isOfType(container, Array))
            {
                var arr:Array<Dynamic> = cast container;
                if (idx >= 0 && idx < arr.length) arr[idx] = value;
            }
            return;
        }
        if ((field == "x" || field == "y") && Std.isOfType(current, flixel.group.FlxSpriteGroup) && (Std.isOfType(value, Float) || Std.isOfType(value, Int))
            && CustomInterp._charOfGroup(current) != null)
        {
            // setProperty('boyfriendGroup.x', v): mueve el grupo la diferencia (personaje + capas).
            var g:flixel.group.FlxSpriteGroup = cast current;
            var nv:Float = value;
            var chr = CustomInterp._charOfGroup(current);
            if (field == "x") g.x += nv - CustomInterp._groupPsychPos(chr, true); else g.y += nv - CustomInterp._groupPsychPos(chr, false);
            return;
        }
        if (!Reflect.hasField(current, field) && !Reflect.isObject(current))
        {
            trace('[HScriptManager] setNestedProperty ignorado (campo inexistente): $field');
            return;
        }
        try { Reflect.setProperty(current, field, value); }
        catch(e:Dynamic) { trace('[HScriptManager] Error setNestedProperty ${field}: $e'); }
    }
}
