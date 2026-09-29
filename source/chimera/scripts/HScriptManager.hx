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
    // CRÍTICO: reemplazo arquitectural completo del sistema de
    // runHaxeCode — confirmado con certeza absoluta el código fuente
    // REAL oficial de Psych Engine (HScript.hx real: "class HScript
    // extends Iris", "initHaxeModuleCode"). Psych NUNCA traduce
    // patrones de runHaxeCode — mantiene un intérprete hscript real
    // PERSISTENTE POR SCRIPT LUA (parent.hscript, creado una sola vez),
    // y cada llamada a runHaxeCode simplemente reparsa y re-ejecuta el
    // código Haxe crudo sobre ESE MISMO intérprete (variables definidas
    // en una llamada anterior persisten para la siguiente, mismo scope
    // real). Este Map real replica exactamente ese comportamiento —
    // reemplaza por completo mi sistema anterior de 8 patrones de
    // traducción por regex (translateRunHaxeCodePatterns), que era un
    // enfoque equivocado desde el principio: intentaba adivinar y
    // traducir casos conocidos, en vez de simplemente EJECUTAR el
    // código real tal cual, como Psych siempre hizo.
    private var luaHaxeInterps:Map<String, Interp> = new Map();
    private var luaPendingHaxeLibs:Map<String, Map<String, Dynamic>> = new Map();
    private var scriptPaths:Map<String, String>                      = new Map();
    /** Ronda 99: rutas de archivo de los scripts cargados (para escanearlos, ej. pre-roll de videos). */
    public function getLoadedScriptFiles():Array<String>
        return [for (p in scriptPaths) if (p != null && !StringTools.startsWith(p, "inline:")) p];
    private var scriptGlobals:Map<String, Map<String, Dynamic>>      = new Map();
    // Mapa real COMPARTIDO y transversal entre TODOS los scripts —
    // distinto de scriptGlobals (que es por-script). Necesario para el
    // patrón real confirmado "setOnLuas" (visto en un mod real de
    // producción, Stage Change Manager.lua): un script setea una
    // variable real para que OTROS scripts Lua reales también la vean,
    // patrón real común en mods avanzados que coordinan estado entre
    // varios archivos .lua (ej. stage real actual, offsets compartidos).
    public static var sharedLuaGlobals:Map<String, Dynamic> = new Map();
    // Saves persistentes iniciados por mods vía initSaveData/getDataFromSave/
    // setDataFromSave — estático porque debe sobrevivir mientras el juego
    // esté abierto, no solo mientras un script individual esté activo
    // (igual que MusicBeatState.getVariables() en Psych Engine).
    private static var scriptSaves:Map<String, FlxSave>               = new Map();
    // Instancias creadas dinámicamente vía createInstance (reflexión) —
    // estático por el mismo motivo que scriptSaves: deben sobrevivir
    // referenciadas por nombre entre llamadas del mismo script.
    private static var scriptCreatedInstances:Map<String, Dynamic>    = new Map();
    // Timers activos creados vía runTimer(tag, ...), indexados por
    // "scriptId::tag" — necesario para poder cancelarlos con cancelTimer.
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

    /** Ronda 54: LuaUtils.getTweenEaseByString de Psych (sin importar mayúsculas: 'quadout',
     *  'QuadOut', 'QUADOUT'). null si no es un nombre de Psych. */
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
    // Objeto "actual" por script (ej. la Note que está procesando un notetype
    // en este instante). Permite que getProperty("note.X")/setProperty("note.X", v)
    // funcionen para scripts Lua sin tener que pasar el objeto Haxe completo a Lua.
    private var scriptContext:Map<String, Dynamic>                    = new Map();
    // El sistema de callbacks de linc_luajit (Lua_helper.callbacks) es un
    // Map<String,Dynamic> ESTÁTICO Y GLOBAL, compartido por TODOS los scripts
    // Lua del proceso (todos comparten los mismos nombres de función:
    // getProperty, getSongPosition, etc.). Como la ejecución de scripts es
    // siempre secuencial (nunca dos scripts corriendo Lua en paralelo real),
    // este ID lleva registro de "qué script Lua está corriendo ahora mismo",
    // igual que el patrón lastCalledScript de Psych/FunkinLua.hx. Las funciones
    // registradas para Lua consultan este valor para saber contra qué
    // scriptId deben resolver getProperty/setProperty/getVar/etc.
    private var currentLuaScriptId:String = null;

    // ── Ronda 88: scripts de Codename Engine (hscript-improved) ─────────────────────────────
    /** true mientras se carga un script de Codename (CodenameSyntax + facade de PlayState de Codename). */
    public var codenameLoad:Bool = false;
    /** "this" para scripts de Codename que se cargan fuera del gameplay (states del Códex). */
    public var codenameParentOverride:Dynamic = null;
    var _nextCodename:chimera.codename.CodenameSyntax.CodenamePreprocessed = null;
    var _loadingPack:chimera.codename.CnScriptPack = null;
    var _codenamePackOf:Map<String, chimera.codename.CnScriptPack> = new Map();
    /** Nota del callback de hit/miss en curso (para armar el evento de Codename). */
    public static var currentNote:Dynamic = null;

    /** Carga un script de Codename dentro de un ScriptPack (importScript / scripts de canción de Codename). */
    public function loadCodenameScript(scriptId:String, path:String, pack:chimera.codename.CnScriptPack):Bool
    {
        var prevLoad = codenameLoad, prevPack = _loadingPack;
        codenameLoad = true;
        _loadingPack = pack;
        var ok = false;
        try { ok = loadScript(scriptId, path, false); }
        catch (e:Dynamic) { trace('[HScriptManager] Error cargando script Codename $path: $e'); }
        codenameLoad = prevLoad;
        _loadingPack = prevPack;
        if (ok && pack != null)
        {
            pack.add(scriptId);
            _codenamePackOf.set(scriptId, pack);
            _codenameStyle.set(scriptId, true);
        }
        return ok;
    }

    public function isCodenameScript(scriptId:String):Bool return _codenamePackOf.exists(scriptId);

    /** Scripts importados (importScript) durante la carga ya quedaron en el pack; se agregan a los pendientes de onCreate. */
    public function importingCodenameDone(pack:chimera.codename.CnScriptPack):Void {}

    /** Actualiza "this"/PlayState de los scripts de Codename cuando el PlayState real ya existe. */
    public function attachCodenamePack(pack:chimera.codename.CnScriptPack, ps:PlayState):Void
    {
        if (pack == null) return;
        for (id in pack.ids)
        {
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

    /** "this" de los scripts de un pack de menú de Codename = el state host. */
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
        "funkin.backend.utils.CoolUtil" => "chimera.codename.CnCoolUtil",
        "funkin.options.Options" => "chimera.codename.CnOptions",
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
        "funkin.menus.TitleState" => "chimera.states.TitleState"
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
        if (!_cnFallbacksAdded) // Ronda 160: antes "length == 0"; PsychShims también agrega fallbacks
        {
            _cnFallbacksAdded = true;
            CustomInterp.classFallbacks.push({from: chimera.codename.CnStatics.CnCoolUtil, to: CoolUtil});
            CustomInterp.classFallbacks.push({from: chimera.codename.CnStatics.CnOptions, to: ClientPrefs});
            CustomInterp.classFallbacks.push({from: chimera.codename.CnStatics.CnConductor, to: Conductor});
            CustomInterp.classFallbacks.push({from: chimera.codename.CnStatics.CnPaths, to: Paths});
            CustomInterp.classFallbacks.push({from: chimera.codename.CnStatics.CnPlayState, to: PlayState});
        }
        var v = ci.variables;
        // Globales por defecto de Codename (Script.hx de Codename: preset de clases sin import)
        v.set("Paths", chimera.codename.CnStatics.CnPaths);
        v.set("Assets", chimera.codename.CnStatics.CnAssets);
        v.set("CoolUtil", chimera.codename.CnStatics.CnCoolUtil);
        v.set("Options", chimera.codename.CnStatics.CnOptions);
        v.set("Conductor", chimera.codename.CnStatics.CnConductor);
        v.set("PlayState", chimera.codename.CnStatics.CnPlayState);
        v.set("Script", chimera.codename.CnStatics.CnScript);
        v.set("CustomShader", chimera.codename.CodenameShader.CnCustomShader);
        v.set("FunkinShader", chimera.codename.CodenameShader.CnFunkinShader);
        v.set("FunkinSprite", chimera.codename.CnFunkinSprite); // Ronda 161
        v.set("FunkinText", flixel.text.FlxText);
        v.set("EventManager", chimera.codename.CnScriptPack.CnEventManager);
        v.set("FlxPoint", chimera.codename.CnScriptPack.CnFlxPoint);
        v.set("FlxAxes", chimera.codename.CnScriptPack.CnFlxAxes);
        v.set("StrumLine", chimera.codename.CnStrumLine);
        v.set("Strum", StrumNote);
        v.set("Note", Note);
        v.set("Character", Character);
        v.set("HealthIcon", chimera.ui.HealthIcon);
        v.set("Json", JsonShim); // Ronda 137: haxe.Json.parse es inline (sin reflexión)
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
        // imports de Codename (funkin.*) -> clases de Chimera / facades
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
     * Normaliza un nombre a un ID de script válido y CONSISTENTE.
     * Es case-insensitive y trata espacios/guiones/guiones-bajos como equivalentes,
     * para que "Hurt Note", "hurt-note", "HurtNote" y "hurt_note" generen el MISMO id.
     */
    // Ronda 54: memo. Se llama por nota en spawn/hit/miss; antes compilaba 3 EReg nuevos por llamada.
    static var _sanitizeCache:Map<String, String> = new Map();

    public static function sanitizeScriptId(name:String):String
    {
        if (name == null) return "";
        var hit = _sanitizeCache.get(name);
        if (hit != null) return hit;
        var lower = name.toLowerCase();
        // Espacios y guiones se normalizan a underscore
        var cleaned = new EReg("[^a-z0-9_]", "g").replace(lower, "_");
        // Colapsar múltiples underscores consecutivos
        cleaned = new EReg("_+", "g").replace(cleaned, "_");
        // Quitar underscores al inicio/final
        cleaned = new EReg("^_+|_+$", "g").replace(cleaned, "");
        if (cleaned.length > 0 && cleaned.charAt(0) >= '0' && cleaned.charAt(0) <= '9')
            cleaned = "_" + cleaned;
        _sanitizeCache.set(name, cleaned);
        return cleaned;
    }

    // -------------------------------------------------------
    //  Load / Unload
    // -------------------------------------------------------

    // Ronda 55f: gemelas de formato. Psych carga x.lua y x.hx de la misma carpeta como dos scripts;
    // Chimera las deriva al mismo id, así que el cargador que llegaba primero ganaba y la otra no se
    // ejecutaba nunca. Ahora, al cargar una, se carga la otra (mismo nombre normalizado, misma carpeta)
    // como segunda mitad del id: call() despacha a ambas, los bucles por formato una vez cada una.
    // .txt y demás extensiones no se ejecutan nunca (en custom_events el .txt es la descripción de Psych).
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

    /** true si la mitad .lua y la .hx de un id definen exactamente los mismos callbacks conocidos (>= 1). */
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
                // Los .lua corren directo con LuaJIT real (linc_luajit), sin
                // pasar por una traducción a HScript que nunca puede cubrir
                // Lua completo de forma confiable.
                ok = loadLuaRuntime(scriptId, content, callOnCreate);
            }
            else
            {
                // Bug real reportado por el usuario: mods/Wii-Funkim-bside/
                // scripts/punchstufflol.hx real declara una clase completa
                // inline ("class EchoSprite extends FlxSprite {...}") --
                // patrón real común en mods (sprite con un par de campos de
                // datos extra) que hscript.Parser.parseString() (el camino
                // real que usa loadScriptFromString) NO reconoce -- "class"
                // solo se parsea vía parser.parseModule(), que Chimera no usa
                // para scripts de mod (real Psych soporta esto porque su
                // fork crowplexus.hscript trae una interpretación de
                // clases real que la librería estándar hscript no tiene,
                // ver faltantes_pgm28engine.txt). Reescribe el patrón
                // simple soportado (clase con SOLO campos + un constructor,
                // sin otros métodos reales) a una función factory real
                // ANTES de tocar nada más, para no interferir con los
                // demás pasos de limpieza de abajo.
                if (codenameLoad)
                {
                    var cnInfo = chimera.codename.CodenameSyntax.preprocess(content);
                    content = cnInfo.code;
                    _nextCodename = cnInfo;
                }
                else _nextCodename = null;
                content = rewriteInlineDataClasses(content);
                // hscript real (HaxeFoundation/hscript) solo soporta la
                // sintaxis flecha "(x) -> expr" de forma MUY limitada
                // (un solo identificador SIN tipo, confirmado real contra
                // el source oficial del parser) -- "(name:String) -> {...}"
                // y cualquier flecha con más de un parámetro (patrón real
                // muy común en mods modernos, ej. callbacks de
                // animation.onFinish.add/onFrameChange.add) rompe el
                // parseo. Se reescribe a function(...) {...} ANTES de
                // parsear -- sintaxis 100% equivalente que hscript sí
                // soporta nativamente (confirmado, usada en decenas de
                // scripts ya funcionando en este proyecto).
                content = rewriteArrowFunctions(content);
                // Archivos .hx de usuario: quitar package/import de nivel de módulo
                // que hscript.Parser NO soporta (rompería el parseo silenciosamente)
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
                // TRACE DIAGNÓSTICO REAL — pedido explícito del usuario
                // ("agregar traces para saber qué ocurre exactamente en
                // el gameplay"). Confirma con certeza, para CADA script
                // real cargado, si su onCreate/onCreatePost quedó
                // diferido (callOnCreate=false, correcto para scripts
                // que dependen de personajes/chart ya armados) o
                // inmediato (callOnCreate=true) — y en qué FlxState real
                // actual se está cargando. Este dato fue la causa
                // confirmada de 3 bugs reales distintos esta sesión
                // (note types, scripts de canción, stage).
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
                // Antes de rendirse: ¿este note type coincide con un
                // patrón conocido reescrito en Haxe nativo? (ver
                // SwordEchoNoteType — mismo espíritu que FixRHC, pero para
                // .hx de note types que fallan en vez de bloques
                // runHaxeCode). Si coincide, se activa la versión nativa
                // y se marca como "cargado" a efectos de isActive().
                // 55f: una gemela .lua/.hx que falla no registra el fallback nativo (taparía la otra mitad).
                ok = !_loadingCompanion && tryFallbackNoteType(scriptId, path);
                if (ok)
                {
                    trace('[HScriptManager] Fallback nativo activado para: $scriptId');
                    if (callOnCreate)
                    {
                        try { call(scriptId, "onCreate", []); }
                        catch(e:Dynamic) { trace('[HScriptManager] Error en onCreate (fallback) de $scriptId: $e'); }

                        // CRÍTICO: gap real confirmado — este camino solo
                        // llamaba onCreate, nunca onCreatePost. Fallbacks
                        // reales más nuevos (ej. PunchEchoNoteType, que
                        // reemplaza a punchstufflol.hx) necesitan
                        // específicamente onCreatePost (el script
                        // original real construye ahí su grupo de
                        // sprites, dependiendo de que boyfriendGroup ya
                        // exista). Mismo diferido de 1 frame real que el
                        // camino de scripts .lua, para consistencia.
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

    /** Quita declaraciones de módulo (package/import/class wrapper) que hscript no soporta */
    // Instancias de note types nativos activadas como fallback cuando el
    // .hx real de un mod falla al cargar (ver tryFallbackNoteType).
    private static var fallbackNoteTypes:Map<String, Dynamic> = new Map();

    /**
     * Catálogo de patrones "note type con eco de sprite" conocidos,
     * reconocidos por el nombre real del noteType (no por el nombre del
     * archivo, que varía). Si scriptId corresponde a uno de estos, se
     * activa SwordEchoNoteType con la config exacta transcripta del mod
     * real correspondiente.
     */
    private function tryFallbackNoteType(scriptId:String, path:String):Bool
    {
        // scriptId tiene forma "notetype_<nombre_sanitizado>" — se extrae
        // el noteType real leyendo el nombre de archivo (sin extensión),
        // ya que sanitizeScriptId es una función pura y determinística de
        // ese mismo nombre.
        var fileName = path.split("/").pop().split("\\").pop();
        var dot = fileName.lastIndexOf(".");
        var rawName = (dot > 0) ? fileName.substr(0, dot) : fileName;

        // Caso especial real: punchstufflol.hx (confirmado en producción,
        // mod Wii-Funkim-bside) maneja 2 note types con lógica y timing
        // distintos cada uno (White Punch: eco simple; Purple Punch: eco
        // + proyectil disparado en un frame específico de la animación)
        // — no encaja en el formato genérico de config de
        // SwordEchoNoteType, así que usa su propia clase real dedicada.
        if (rawName == "punchstufflol")
        {
            _activeScriptsCache = null; fallbackNoteTypes.set(scriptId, new chimera.scripts.PunchEchoNoteType());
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

        _activeScriptsCache = null; fallbackNoteTypes.set(scriptId, new chimera.scripts.SwordEchoNoteType(config));
        scriptPaths.set(scriptId, path);
        return true;
    }

    /** true si scriptId corresponde a un note type de fallback nativo activo. */
    public function isFallbackNoteType(scriptId:String):Bool
    {
        return fallbackNoteTypes.exists(scriptId);
    }

    /** Devuelve la instancia de fallback activa para scriptId, o null. */
    public function getFallbackNoteType(scriptId:String):Dynamic
    {
        return fallbackNoteTypes.get(scriptId);
    }

    static function stripModuleDeclarations(code:String):String
    {
        // Quitar líneas "package xxx;"
        code = new EReg("^\\s*package\\s+[a-zA-Z0-9_.]*\\s*;", "gm").replace(code, "");
        // Quitar líneas "import xxx;" (hscript no soporta import a nivel de módulo)
        code = new EReg("^\\s*import\\s+[a-zA-Z0-9_.*]+(\\s+(as|in)\\s+[A-Za-z_][A-Za-z0-9_]*)?\\s*;", "gm").replace(code, "");
        // Quitar "using xxx;"
        code = new EReg("^\\s*using\\s+[a-zA-Z0-9_.]+\\s*;", "gm").replace(code, "");
        return code;
    }

    /**
     * Ronda 55j: los "import x.y.Z;" (y "import x.y.Z as W;") se borraban sin registrar la clase, así
     * que un .hx de Psych que hacía "import objects.Note;" y usaba Note fallaba con variable
     * desconocida. SScript/Iris (Psych) sí importan. Se recolectan antes de borrarlos y se registran
     * en el intérprete con resolveClassSafe (mapea paquetes de Psych -> chimera.* y respeta la allowlist).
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

    /** Ejecuta un .lua con LuaJIT real (linc_luajit). API completa registrada en registerLuaAPI(). */
    static function isPrimitiveSafe(v:Dynamic):Bool
    {
        if (v == null) return true;
        if (Std.isOfType(v, String) || Std.isOfType(v, Bool)) return true;
        if (Std.isOfType(v, Array)) return true;
        // Gap real confirmado (sesión 2026-09-20, StageData.getStageFile):
        // el comentario de sanitizeForLua (abajo) ya documenta que
        // Convert.toLua (linc_luajit) SÍ soporta "TObject anónimo" como
        // valor de retorno — pero esta función bloqueaba TODO objeto por
        // igual (Reflect.isObject es true tanto para un anónimo {a:1} como
        // para una instancia de clase real), así que ningún
        // callMethod/callMethodFromClass que devolviera un struct simple
        // (ej. backend.StageData.getStageFile) podía cruzar a Lua — se
        // filtraba a null antes de llegar siquiera a sanitizeForLua.
        // Type.typeof == TObject distingue un anónimo real de una
        // instancia de clase (Character/FlxSprite/etc. dan TClass, y
        // siguen bloqueadas). No se valida recursivamente el contenido —
        // mismo criterio ya usado arriba para Array (se confía en que
        // sanitizeForLua/Convert.toLua reales manejan el resto).
        if (Type.typeof(v) == ValueType.TObject) return true;
        return isNumeric(v);
    }

    static function isNumeric(v:Dynamic):Bool
    {
        if (v == null) return false;
        // CRÍTICO: corregido — UInt es un abstract real de Haxe (no una
        // clase concreta), Std.isOfType no acepta abstracts como
        // argumento ("Cannot use abstract as value"). En runtime real
        // de hxcpp, UInt ES Int a nivel de tipo de máquina (misma
        // representación binaria) — Std.isOfType(v, Int) ya cubre el
        // caso real de FlxSprite.frameHeight/frameWidth (que son UInt
        // a nivel de tipo estático de Haxe, pero Int real en runtime).
        if (Std.isOfType(v, Int) || Std.isOfType(v, Float)) return true;
        // Fallback robusto contra el problema de tipos de máquina de hxcpp:
        // si Reflect no lo ve como función/objeto/string/bool, y una
        // conversión a Float da un número válido, es numérico.
        if (Std.isOfType(v, String) || Std.isOfType(v, Bool) || Reflect.isFunction(v) || Reflect.isObject(v)) return false;
        var f:Float = v;
        return !Math.isNaN(f);
    }

    /**
     * Convert.toLua (linc_luajit) solo soporta Null/Bool/Int/Float/String/
     * Array/TObject anónimo/StringMap como valor de retorno — cualquier otra
     * cosa (instancias de clase reales como Character, FlxSprite, o incluso
     * abstracts que el compilador no reduce a su tipo base) cae al "default"
     * y crashea/loguea "return value not supported". Esta función sanea
     * CUALQUIER retorno antes de que cruce a Lua, ya sea filtrando a null o
     * (para Arrays) saneando cada elemento recursivamente.
     */
    static function sanitizeForLua(v:Dynamic):Dynamic
    {
        if (v == null) return null;
        if (Std.isOfType(v, String) || Std.isOfType(v, Bool) || isNumeric(v)) return v;
        if (Std.isOfType(v, Array))
        {
            var arr:Array<Dynamic> = cast v;
            return [for (item in arr) sanitizeForLua(item)];
        }
        return null;
    }

    /** Envuelve una función del catálogo para que su valor de retorno siempre sea seguro para Convert.toLua. */
    /**
     * Envuelve una función del catálogo para sanear su retorno antes de
     * cruzar a Lua. NO usa Reflect.makeVarArgs (indirección adicional no
     * verificada de forma confiable contra hxcpp con funciones de retorno
     * tipado como :Float/:Bool) — en su lugar delega directo a
     * Reflect.callMethod con los argumentos reales que linc_luajit ya arma.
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

    // Wrappers estables del catálogo: se crean UNA sola vez y se re-registran
    // (misma referencia) contra cada nuevo LuaRuntime/State. Como resuelven
    // currentLuaScriptId en tiempo de ejecución (no capturan un scriptId fijo),
    // sobrescribir la entrada del Map global de Lua_helper.callbacks con la
    // MISMA función para cada script no causa ningún problema — siempre
    // termina resolviendo contra el script que está corriendo en ese momento.
    private var sharedLuaApi:Map<String, Dynamic> = null;
    // Mapa real de alias de shader — traduce nombres reales de variable
    // Haxe usados por scripts de mods (ej. "bloomEffect", "mirrorRepeat")
    // a los IDs reales que ShaderManager conoce internamente. Ver
    // translateRunHaxeCodePatterns y las funciones registerShaderAlias/
    // resolveShaderAlias/applyShaderToCameraByAlias.
    private var shaderAliases:Map<String, String> = new Map();

    private function buildSharedLuaApi():Map<String, Dynamic>
    {
        var api:Map<String, Dynamic> = new Map();
        registerAPI(function(name:String, value:Dynamic) {
            if (Reflect.isFunction(value)) api.set(name, value);
            // Valores directos (game, boyfriend, curBeat, etc.) no aplican
            // como global compartido entre states distintos: se acceden vía
            // getProperty() en su lugar.
        }, "__lua_shared__", null);

        // Overrides seguros: funciones que devuelven objetos Haxe complejos
        // (Character, FlxSprite, clases) se filtran a solo tipos primitivos
        // antes de cruzar a Lua (evita crash nativo al convertir instancias).
        api.set("getProperty", function(variable:String):Dynamic {
            try { var v = getContextual(currentLuaScriptId, variable); return isPrimitiveSafe(v) ? v : null; }
            catch(e:Dynamic) { return null; }
        });
        // CRÍTICO: runHaxeCode/runHaxeFunction reales — implementación
        // definitiva confirmada contra el código fuente oficial de
        // Psych Engine (HScript.hx real: initHaxeModuleCode). Ejecuta
        // código Haxe crudo directo sobre el intérprete hscript real
        // persistente del script actual (currentLuaScriptId) — sin
        // ninguna traducción ni recorte, reemplaza por completo el
        // sistema anterior de 8 patrones por regex.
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
        // ═══════════════════════════════════════════════════════════
        //  SHADERS — reescrito para coincidir EXACTAMENTE con la API
        //  oficial real de Psych Engine (confirmado con el código
        //  fuente real de ShaderFunctions.hx obtenido del usuario). El
        //  concepto real correcto: setSpriteShader ASIGNA un shader
        //  real a un objeto/cámara; setShaderFloat/Bool/Int/etc. reciben
        //  el OBJETO (no el nombre del shader) y leen el shader YA
        //  asignado a ese objeto (target.shader). Mi implementación
        //  anterior invertía este concepto (buscaba por nombre de
        //  shader en un registro global), rompiendo la compatibilidad
        //  real con scripts que siguen la convención oficial de Psych
        //  (confirmado con Rival-fix-Shaders.hx real, mod Rivalry:
        //  "setShaderFloat('blood', 'iTime', 0)" — 'blood' es un
        //  objeto/cámara real, no un nombre de shader registrado).
        // ═══════════════════════════════════════════════════════════
        api.set("initLuaShader", function(name:String, ?glslVersion:Int) {
            try { return ShaderManager.instance.initLuaShader(name, glslVersion != null ? glslVersion : 120); }
            catch(e:Dynamic) { return false; }
        });
        // CRÍTICO: attachShaderScript real — pedido explícito del
        // usuario (adaptación de ScriptableShader de Codename Engine).
        // Conecta un script real (scripts/shaders/$scriptName.hx o
        // .lua) al ciclo de vida de un shader ya inicializado —
        // llamará update(shaderId, elapsed)/draw(shaderId) en ese
        // script cada frame real, usando setShaderFloat/Bool/Int
        // (ya expuestas) para modificar el shader real desde ahí.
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
        // setSpriteShader real oficial — ASIGNA un shader ya inicializado
        // (initLuaShader) a un objeto/sprite/cámara real, guardando la
        // referencia en su campo .shader real de Flixel.
        api.set("setSpriteShader", function(obj:String, shaderName:String):Bool {
            try {
                if (!ShaderManager.instance.hasShader(shaderName) && !ShaderManager.instance.initLuaShader(shaderName))
                    return false;
                var target = _resolveShaderTarget(obj);
                if (target == null) return false;
                var shader = ShaderManager.instance.getShader(shaderName);
                if (shader == null) return false;
                if (Std.isOfType(target, FlxSprite))
                {
                    // Ronda 54 (Psych): instancia propia por sprite y SIN reescalar. Antes se reusaba una
                    // instancia compartida (uniforms mezclados entre sprites) y todo sprite más chico
                    // que la pantalla se estiraba a 1280x720 (personajes/íconos deformados con
                    // changeObjectShader / ca burst).
                    var own = ShaderManager.instance.createInstance(shaderName);
                    cast(target, FlxSprite).shader = (own != null) ? own : shader;
                }
                else if (Std.isOfType(target, FlxCamera)) cast(target, FlxCamera).filters = [new ShaderFilter(shader)];
                return true;
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("removeSpriteShader", function(obj:String):Bool {
            try {
                var target = _resolveShaderTarget(obj);
                if (target == null) return false;
                if (Std.isOfType(target, FlxSprite)) cast(target, FlxSprite).shader = null;
                else if (Std.isOfType(target, FlxCamera)) cast(target, FlxCamera).filters = [];
                return true;
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("setShaderFloat", function(obj:String, prop:String, value:Dynamic) {
            try {
                var v:Float = Std.isOfType(value, String) ? Std.parseFloat(cast value) : cast value;
                if (Math.isNaN(v)) return false;
                var shader = _getShaderFromTarget(obj);
                if (shader == null) return false;
                shader.setFloat(prop, v);
                return true;
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("setShaderInt", function(obj:String, prop:String, value:Dynamic) {
            try {
                var v:Int = Std.isOfType(value, String) ? Std.parseInt(cast value) : cast value;
                var shader = _getShaderFromTarget(obj);
                if (shader == null) return false;
                shader.setInt(prop, v);
                return true;
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("setShaderBool", function(obj:String, prop:String, value:Dynamic) {
            try {
                var shader = _getShaderFromTarget(obj);
                if (shader == null) return false;
                shader.setBool(prop, value == true || value == "true");
                return true;
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("setShaderFloatArray", function(obj:String, prop:String, values:Dynamic) {
            try {
                var shader = _getShaderFromTarget(obj);
                if (shader == null) return false;
                var arr:Array<Float> = Std.isOfType(values, Array) ? cast values : [];
                shader.setFloatArray(prop, arr);
                return true;
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("setShaderSampler2D", function(obj:String, prop:String, bitmapdataPath:String) {
            try {
                var shader = _getShaderFromTarget(obj);
                if (shader == null) return false;
                var g = Paths.image(bitmapdataPath);
                if (g == null || g.bitmap == null) return false;
                shader.setSampler2D(prop, g.bitmap);
                return true;
            }
            catch(e:Dynamic) { return false; }
        });
        // applyShaderToCamera/removeShaderFromCamera reales — forma
        // directa real ya soportada por ShaderManager, para el patrón
        // real confirmado de "asignar shader directo a una cámara por
        // nombre" (ej. changeCamShader.lua vía runHaxeCode).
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

        // ── Sistema real genérico de partículas — pedido explícito,
        //    documentado como pendiente en sesiones anteriores.
        //    Confirmado con evidencia real (NY-Nigth.lua) que mods
        //    reales implementan esto a mano por falta de una API
        //    nativa — esta es la alternativa real más simple.
        api.set("createParticleEmitter", function(id:String, x:Dynamic, y:Dynamic, ?width:Dynamic, ?height:Dynamic, ?poolSize:Dynamic, ?shape:String) {
            try {
                var fx:Float = Std.isOfType(x, String) ? Std.parseFloat(cast x) : cast x;
                var fy:Float = Std.isOfType(y, String) ? Std.parseFloat(cast y) : cast y;
                var fw:Float = (width != null) ? (Std.isOfType(width, String) ? Std.parseFloat(cast width) : cast width) : 0;
                var fh:Float = (height != null) ? (Std.isOfType(height, String) ? Std.parseFloat(cast height) : cast height) : 0;
                var pool:Int = (poolSize != null) ? (Std.isOfType(poolSize, String) ? Std.parseInt(cast poolSize) : cast poolSize) : 30;
                // Pedido explícito: variaciones reales de forma de
                // partícula (square/circle/star/line), usables desde
                // scripts. Default real "square" si no se especifica,
                // manteniendo compatibilidad con mods reales que ya
                // llamaban esta función antes de este parámetro existir.
                chimera.backend.ParticleManager.createEmitter(id, fx, fy, fw, fh, pool, shape != null ? shape : "square");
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
        api.set("destroyParticleEmitter", function(id:String) {
            try { chimera.backend.ParticleManager.destroyEmitter(id); return true; } catch(e:Dynamic) { return false; }
        });

        // ── Funciones reales de soporte para el traductor de
        //    runHaxeCode (ver translateRunHaxeCodePatterns) — mapean
        //    los nombres reales de variable que el script Lua real usa
        //    (ej. "bloomEffect", "mirrorRepeat") a los IDs reales de
        //    shader que ShaderManager conoce internamente.
        api.set("registerShaderAlias", function(alias:String, shaderName:String) {
            shaderAliases.set(alias, shaderName);
            return true;
        });
        api.set("registerShaderAliasFromSprite", function(alias:String, spriteTag:String) {
            // Caso especial real confirmado: el shader ya fue asignado
            // al sprite Lua real vía setSpriteShader — el "nombre de
            // shader" real para efectos de alias es el mismo alias
            // (no hay un ID separado real que rastrear, ya que el
            // shader vive directo en sprite.shader).
            shaderAliases.set(alias, "__sprite__" + spriteTag);
            return true;
        });
        api.set("resolveShaderAlias", function(alias:String):String {
            return shaderAliases.exists(alias) ? shaderAliases.get(alias) : alias;
        });
        // Funciones reales DEDICADAS para el traductor de runHaxeCode —
        // operan directo sobre ShaderManager por ID de shader real
        // (semántica real distinta de setShaderFloat/etc., que esperan
        // un OBJETO/sprite según la API oficial de Psych). Evita el
        // conflicto real de semánticas entre ambos sistemas.
        api.set("setShaderFloatByAlias", function(alias:String, prop:String, value:Dynamic) {
            try {
                var resolved = shaderAliases.exists(alias) ? shaderAliases.get(alias) : alias;
                var v:Float = Std.isOfType(value, String) ? Std.parseFloat(cast value) : cast value;
                if (Math.isNaN(v)) return false;
                if (StringTools.startsWith(resolved, "__sprite__"))
                {
                    var spr = _getSpr(resolved.substr("__sprite__".length));
                    if (spr != null && Std.isOfType(spr.shader, FlxRuntimeShader)) { cast(spr.shader, FlxRuntimeShader).setFloat(prop, v); return true; }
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
                    if (spr != null && Std.isOfType(spr.shader, FlxRuntimeShader)) { cast(spr.shader, FlxRuntimeShader).setBool(prop, b); return true; }
                    return false;
                }
                return ShaderManager.instance.setShaderBool(resolved, prop, b);
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("setShaderIntByAlias", function(alias:String, prop:String, value:Dynamic) {
            try {
                var resolved = shaderAliases.exists(alias) ? shaderAliases.get(alias) : alias;
                var v:Int = Std.isOfType(value, String) ? Std.parseInt(cast value) : cast value;
                if (StringTools.startsWith(resolved, "__sprite__"))
                {
                    var spr = _getSpr(resolved.substr("__sprite__".length));
                    if (spr != null && Std.isOfType(spr.shader, FlxRuntimeShader)) { cast(spr.shader, FlxRuntimeShader).setInt(prop, v); return true; }
                    return false;
                }
                return ShaderManager.instance.setShaderInt(resolved, prop, v);
            }
            catch(e:Dynamic) { return false; }
        });
        api.set("applyShaderToCameraByAlias", function(alias:String, cameraName:String, clearOthers:Dynamic) {
            try {
                var resolved = shaderAliases.exists(alias) ? shaderAliases.get(alias) : alias;
                var clear = clearOthers == true || clearOthers == "true";
                if (StringTools.startsWith(resolved, "__sprite__"))
                {
                    // Caso especial real: el shader vive en un sprite
                    // Lua ya existente (patrón mirrorRepeat/mirror) —
                    // se lee su .shader real y se aplica directo.
                    var spriteTag = resolved.substr("__sprite__".length);
                    var spr = _getSpr(spriteTag);
                    if (spr != null && Std.isOfType(spr.shader, FlxRuntimeShader))
                    {
                        var cam = getCamera(cameraName);
                        if (clear) cam.filters = [new ShaderFilter(cast spr.shader)];
                        else cam.filters = cam.filters.concat([new ShaderFilter(cast spr.shader)]);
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

        // ── Sistema real de Note Skins — pedido explícito del usuario
        //    ("distribución, zoom de flechas y funciones como en Psych/
        //    Codename"). El zoom/distribución multikey YA estaba
        //    implementado y bien maduro (MultikeyLayoutData.hx) — este
        //    gap real era específicamente la falta de setNoteSkin/
        //    getNoteSkin, patrón oficial confirmado que faltaba.
        api.set("setNoteSkin", function(skinName:String) {
            try {
                Note.noteSkin = (skinName != null && skinName.length > 0) ? skinName : "NOTE_assets";
                if (PlayState.instance == null) return true;
                // Recarga real de todas las notas YA existentes en
                // pantalla (tanto por spawnear como visibles) — patrón
                // oficial real de Psych: cambiar el skin a mitad de
                // canción se ve reflejado de inmediato, no solo en
                // notas que aparezcan después del cambio.
                for (n in PlayState.instance.unspawnNotes)
                    if (n.noteType == null || n.noteType.length == 0 || n.noteType == "Normal")
                        n.reloadNoteSkin();
                // Ronda 153: también las notas ya en pantalla (antes solo unspawnNotes -> las visibles seguían con el skin viejo)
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
                // Sesión 11: ruta de puntos + alias de clases/campos de Psych (ver _getFromClass).
                var v = _getFromClass(className, variable);
                return isPrimitiveSafe(v) ? v : null;
            } catch(e:Dynamic) { return null; }
        });
        api.set("getPropertyFromGroup", function(groupName:String, index:Int, variable:String):Dynamic {
            try {
                var group = Reflect.getProperty(PlayState.instance, groupName);
                if (group == null) return null;
                // Algunos "grupos" son FlxTypedGroup (tienen .members), otros
                // son Array<T> directos (ej. unspawnNotes) sin esa propiedad.
                var members:Dynamic = Std.isOfType(group, Array) ? group : Reflect.getProperty(group, "members");
                if (members == null || index < 0 || index >= members.length) return null;
                // Ronda 33: Psych real (ReflectionFunctions.hx) resuelve "variable" con
                // LuaUtils.getGroupStuff, que soporta rutas con puntos ("animation.curAnim.name")
                // DIRECTO en getPropertyFromGroup -- antes acá solo se leía un campo simple
                // (Reflect.getProperty plano), así que un mod real con una ruta compuesta
                // recibía null en vez del valor. getNestedProperty ya existe (usada por la
                // variante *Ex*) y es estrictamente compatible con un campo simple, así que
                // no hay cambio de comportamiento para el caso común de un solo campo.
                var v = getNestedProperty(variable, members[index]);
                return isPrimitiveSafe(v) ? v : null;
            } catch(e:Dynamic) { return null; }
        });
        // getPropertyFromGroupEx usa getNestedProperty (soporta rutas con
        // puntos, ej. "animation.curAnim.name") — mismo riesgo que
        // getPropertyFromGroup de devolver un objeto Haxe complejo crudo a
        // Lua si la ruta pedida resuelve a algo no-primitivo. Le faltaba
        // este mismo filtro (causa real confirmada de un crash: "llua
        // Convert.hx return value not supported" seguido de "does not
        // have the property alpha", producido al intentar acceder a un
        // campo sobre el objeto crudo que Lua no supo convertir).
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

        // getLuaSprite: pensada para HScript real (.hx), donde devolver un
        // FlxSprite es válido — pero para Lua, cruzar un sprite completo
        // rompe la conversión nativa ("Convert.hx: return value not
        // supported"), causa real confirmada de errores en cadena vistos
        // en mods reales. getGlobal/getVar también se filtran por el
        // mismo motivo, por si algún script guardó algo no-primitivo.
        api.set("getLuaSprite", function(tag:String):Dynamic {
            return null; // Lua no puede usar el objeto crudo de todas formas
        });
        api.set("getGlobal", function(key:String):Dynamic {
            var v = scriptGlobals.exists(currentLuaScriptId) ? scriptGlobals.get(currentLuaScriptId).get(key) : null;
            return isPrimitiveSafe(v) ? v : null;
        });
        api.set("getVar", function(key:String):Dynamic {
            var v = scriptGlobals.exists(currentLuaScriptId) ? scriptGlobals.get(currentLuaScriptId).get(key) : null;
            return isPrimitiveSafe(v) ? v : null;
        });

        // getInstance/callMethod/callMethodFromClass: features de
        // reflexión pensadas para HScript real (.hx), donde devolver un
        // objeto Haxe complejo es válido — pero si un script Lua las
        // llama, el objeto crudo nunca puede cruzar a Lua sin crashear
        // (mismo problema que getPropertyFromGroupEx). Se filtran acá
        // también a solo primitivos para scripts Lua.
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
        // Ronda 38: Psych real -- setVar/getVar usan un mapa GLOBAL (PlayState.variables /
        // MusicBeatState.getVariables()) compartido por TODOS los scripts Lua y HScript. Chimera lo
        // guardaba solo por script: un script no veía lo que otro seteaba. Ahora se escribe en el
        // global (y también en el mapa del script, por compatibilidad); getVar lee primero el global.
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
     * Sincroniza variables de estado que cambian frecuentemente (bpm, curBeat,
     * curStep, score, health, etc.) como globals REALES en el State Lua de
     * este script, justo antes de invocarlo. A diferencia de las funciones
     * del catálogo (getProperty, etc.), que son estables y se registran una
     * sola vez, estos son VALORES que cambian cada frame — no se pueden
     * exponer como global fijo al cargar el script sin quedar desactualizados.
     */
    /**
     * Sesión 12: equivalente de syncLuaStateGlobals para scripts .hx. registerAPI fija score/misses/
     * health/combo/curBeat/curStep/curSection UNA sola vez al cargar, así que en los callbacks
     * (onUpdate, onBeatHit, goodNoteHit...) quedaban con el valor de ese instante. Solo se ejecuta
     * si el script define la función llamada (call() ya salió antes si no existe) y son asignaciones
     * a un Map: costo despreciable frente al propio callMethod.
     */
    private function syncHScriptVars(interp:Interp):Void
    {
        var ps = PlayState.instance;
        if (ps == null || interp == null) return;
        var v = interp.variables;
        v.set("curBeat", ps.curBeat);
        v.set("curStep", ps.curStep);
        v.set("curSection", ps.curSection);
        v.set("score", ps.songScore);
        v.set("misses", ps.songMisses);
        v.set("hits", ps.songHits);
        v.set("combo", ps.combo);
        // Mismos 3 globals agregados al camino Lua (syncLuaStateGlobals) --
        // ver comentarios completos ahi. Paridad para scripts .hx reales.
        v.set("isStoryMode", PlayState.isStoryMode);
        v.set("shadersEnabled", ClientPrefs.shadersEnabled);
        v.set("playbackRate", 1.0);
        // botPlay: gap real confirmado (auditoría fanchartlar2,
        // scripts/timeBar.lua real: "if botPlay then bottext='(BOT)' end")
        // -- variable global real de Psych (FunkinLua.hx real:
        // set('botPlay', game.cpuControlled), confirmado con WebFetch
        // directo). Chimera ya tenía el dato real (PlayState.cpuControlled,
        // asignado desde botplayMode) pero nunca expuesto con el nombre
        // real "botPlay" que los scripts esperan.
        v.set("botPlay", ps.cpuControlled);
        // seenCutscene: gap real de 6.11 (Bob&Bosip script.lua x3) --
        // flag de solo lectura, true si la cutscene de ESTA cancion
        // (SONG.song) ya fue vista antes (persistido en Highscore, ver
        // markCutsceneSeen/isCutsceneSeen). Paridad con syncLuaStateGlobals.
        v.set("seenCutscene", ps.seenCutsceneAtLoad); // Ronda 178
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
        rt.setGlobalCached("crochet", cond.crochet);
        rt.setGlobalCached("stepCrochet", cond.stepCrochet);
        rt.setGlobalCached("songPosition", cond.songPosition);
        rt.setGlobalCached("songPos", cond.songPosition);
        // screenWidth/screenHeight/lowQuality: agregadas antes en el
        // bloque "PSYCH ENGINE COMPATIBILITY" de registerAPI, pero ese
        // registro filtra y descarta TODO valor que no sea función antes
        // de llegar a Lua real (sharedLuaApi solo acepta funciones, ya
        // que es compartida entre scripts/canciones distintas) — así que
        // nunca llegaban a scripts .lua reales. Van acá, en el sync real
        // por-runtime, que si soporta valores planos vía setGlobal.
        rt.setGlobalCached("screenWidth", FlxG.width);
        rt.setGlobalCached("screenHeight", FlxG.height);
        rt.setGlobalCached("lowQuality", ClientPrefs.lowQuality);
        // Ronda 66: globals de preferencias de Psych (FunkinLua) que registerAPI declaraba pero que
        // nunca llegaban a Lua (buildSharedLuaApi descarta todo lo que no es función) -> nil en scripts
        // (ej. timebar.lua: "noteOffset" nil; Shaders.lua: "flashingLights and x or 0" siempre 0).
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
        if (ps != null) rt.setGlobalCached("songLength", ps.songLength);
        // CRÍTICO: corrección real definitiva — variables globales
        // predefinidas (version/scriptName/Song Variables/etc.) movidas
        // ACÁ, re-sincronizadas en CADA onUpdate real (mismo patrón real
        // que bpm/curStep/etc., que sí funcionaban) — confirmado con
        // certeza matemática que setearlas una sola vez en la carga
        // inicial (loadLuaRuntime) no bastaba: el runtime real puede
        // perder ese valor si pasa por algún reset/cambio de contexto
        // entre la carga (confirmado real en LoadingState) y el primer
        // onUpdatePost real (ya en PlayState) — evidencia real exacta:
        // follow_cam_shit.lua seguía fallando pese al fix anterior.
        registerPredefinedGlobals(rt.setGlobalCached, rt.scriptId);
        if (ps != null)
        {
            rt.setGlobalCached("curBeat", ps.curBeat);
            rt.setGlobalCached("curStep", ps.curStep);
            rt.setGlobalCached("curSection", ps.curSection);
            rt.setGlobalCached("score", ps.songScore);
            rt.setGlobalCached("misses", ps.songMisses);
            // Sesión 11: hits/rating/ratingName/ratingFC (Psych RecalculateRating los expone como globals).
            rt.setGlobalCached("hits", ps.songHits);
            rt.setGlobalCached("rating", ps.ratingPercent);
            rt.setGlobalCached("ratingName", ps.ratingName);
            rt.setGlobalCached("ratingFC", ps.ratingFC);
            // Sesión 12: valor real (targetHealth), no el suavizado por lerp (ps.health), igual que
            // getProperty('health') (getContextual) y que checkDeath().
            rt.setGlobalCached("health", ps.targetHealth);
            rt.setGlobalCached("combo", ps.combo);
            rt.setGlobalCached("mania", false);
            rt.setGlobalCached("downscroll", ClientPrefs.downScroll);
            // isStoryMode: variable GLOBAL leida directo por scripts de dialogo/
            // cutscenes reales (Bob&Bosip script.lua x3, Sarvente/Repented
            // dialogue.lua) para decidir si disparar la cutscene (solo en Story
            // Mode). El dato ya existia como PlayState.isStoryMode pero nunca se
            // exponia como global -- en Lua quedaba nil (falsy) siempre, asi que
            // el chequeo real ("if isStoryMode and not seenCutscene") nunca era
            // true ni jugando en Story Mode. Gap #5 de la auditoria 6.11/6.12.
            rt.setGlobalCached("isStoryMode", PlayState.isStoryMode);
            // shadersEnabled: variable GLOBAL suelta leida por varios stages de
            // Sarvente/Repented (churchRainyErect.lua, churchStormyErect.lua,
            // theNothingWorldErect.lua) para decidir si aplicar el shader
            // adjustColor de ambientacion. El dato real es ClientPrefs.
            // shadersEnabled (ya accesible via getPropertyFromClass), pero como
            // global suelta no se exponia -- gap #11 del cierre de 6.12.
            rt.setGlobalCached("shadersEnabled", ClientPrefs.shadersEnabled);
            // playbackRate: variable GLOBAL usada por cutcene.lua de Sarvente/
            // Repented (runTimer(..., crochet * 0.0015 / playbackRate, 0)) para
            // escalar timers segun la velocidad de reproduccion. Chimera no tiene
            // un sistema real de "practice speed"/pitch variable hoy (confirmado,
            // ver auditoria) -- se expone fija en 1.0 (identidad neutra) para
            // evitar el error real de tipo (division por nil) que rompia el
            // timer y toda la logica de onTimerCompleted que dependia de el.
            // Si en el futuro se agrega velocidad de reproduccion variable,
            // reemplazar este literal por la variable real correspondiente.
            rt.setGlobalCached("playbackRate", 1.0);
            // botPlay: mismo gap y mismo dato que en syncHScriptVars -- ver
            // comentario completo ahí.
            rt.setGlobalCached("botPlay", ps.cpuControlled);
            // seenCutscene: mismo gap y mismo dato que en syncHScriptVars
            // (paridad Lua/HScript) -- ver comentario completo ahi.
            rt.setGlobalCached("seenCutscene", ps.seenCutsceneAtLoad); // Ronda 178
            // mustHitSection cambia de sección en sección durante la
            // canción — leída cada frame por mods de seguimiento de
            // cámara ("if mustHitSection == false then..."). Sin
            // sincronizarla acá quedaba congelada al valor de cuando el
            // script cargó, rompiendo el seguimiento a mitad de canción.
            var curSec = (PlayState.SONG != null && PlayState.SONG.notes != null && ps.curSection >= 0 && ps.curSection < PlayState.SONG.notes.length)
                ? PlayState.SONG.notes[ps.curSection] : null;
            rt.setGlobalCached("mustHitSection", curSec != null ? (curSec.mustHitSection == true) : true);
            // songName/difficulty: variables de contexto muy comunes en
            // mods reales (créditos, lógica condicional por dificultad,
            // etc.) que faltaban por completo — sin ellas, cualquier
            // script que las usara esperando un valor real recibía nil
            // (o en algunos casos, si el nombre coincidía por accidente
            // con un campo real de otra clase vía getPropertyFromClass,
            // un tipo inesperado, causando errores aritméticos reales).
            rt.setGlobalCached("songName", (PlayState.SONG != null && PlayState.SONG.song != null) ? PlayState.SONG.song : "");
            // Ronda 56: como FunkinLua: difficulty = índice (Int), difficultyName = Difficulty.getString().
            rt.setGlobalCached("difficulty", chimera.backend.CoolUtil.psychDifficultyIndex(PlayState.storyDifficulty)); // Ronda 112
            rt.setGlobalCached("difficultyName", chimera.backend.CoolUtil.difficultyDisplayName(PlayState.storyDifficulty));
        }
        else
        {
            // Ronda 50: scripts cargados antes de que exista PlayState (LoadingState) quedaban con
            // score/misses/etc. en nil hasta el primer onUpdate. Psych (FunkinLua.new) los define
            // siempre con valores iniciales -> "'Score:'..score" en onCreatePost/onUpdateScore fallaba.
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

    // Ronda 50: Psych hace setOnScripts('score'/'misses'/'hits'/'rating'/...) en RecalculateRating,
    // antes de onRecalculateRating/onUpdateScore y del goodNoteHit/noteMiss de la misma nota.
    // Acá solo se sincronizaba en onUpdate (valor de 1 frame atrás). Sync liviano solo para esos callbacks.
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
     * Ejecuta código Haxe crudo real sobre el intérprete hscript
     * PERSISTENTE asociado a este script Lua — mecanismo real central
     * de runHaxeCode, confirmado con certeza absoluta contra el código
     * fuente REAL oficial de Psych Engine (HScript.hx real,
     * initHaxeModuleCode: "hs.parse(true); var ret = hs.execute();").
     * Si es la primera llamada real para este scriptId, crea el
     * intérprete (con la misma API real ya expuesta a scripts .hx vía
     * registerAPI, para que "game", "FlxTween", etc. estén disponibles
     * igual que en Psych real) — llamadas SIGUIENTES reutilizan el
     * MISMO intérprete real, así que variables definidas en un
     * runHaxeCode anterior persisten para el siguiente (mismo scope
     * real, comportamiento confirmado exacto de Psych).
     */
    // CRÍTICO: pool real de Parser — optimización confirmada contra un
    // PR reciente y oficial de Codename Engine (PR #1044: "__parserPool
    // variable to reuse the Parser instance. Since the Parser class is
    // relatively large, reusing it may improve script startup speed
    // and slightly reduce memory usage"). Reutiliza una única instancia
    // real en vez de crear un Parser nuevo en cada llamada — crítico
    // para runHaxeCode real, confirmado ejecutándose repetidamente cada
    // frame en mods reales (ej. Shaders.lua de Rivalry, 28+ llamadas).
    // CRÍTICO: array vacío real reutilizable — optimización confirmada
    // contra el mismo PR oficial de Codename Engine (#1044):
    // "_EMPTY_ARGS variable for use in places where an empty array is
    // needed [...] would create a new array when parameters was null,
    // which was unnecessary". Especialmente relevante en loops reales
    // (onCreate/onCreatePost/onDestroy disparados sobre TODOS los
    // scripts activos) — antes creaba un [] nuevo en cada iteración.
    public static var EMPTY_ARGS:Array<Dynamic> = [];

    private static var __execHaxeCodeParser:Parser = null;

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
                // Ronda 55j: addHaxeLibrary llamado antes del primer runHaxeCode
                var pend = luaPendingHaxeLibs.get(scriptId);
                if (pend != null) { for (k in pend.keys()) interp.variables.set(k, pend.get(k)); luaPendingHaxeLibs.remove(scriptId); }
            }
            // Ronda 55j: runHaxeCode con "import ...;" (Psych/SScript lo acepta; hscript no parsea import).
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
            // Ronda 159: coma faltante en literal de array ("new A(...)\n new B(...)"), ej. Cage Fight
            // zshadTONICO.lua (filtros de cámara). Psych tampoco lo acepta, pero el mod queda sin shaders;
            // solo se reintenta si el parseo falló justo ahí, sin tocar código que ya parsea.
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

    // Ronda 55w: caché de parseo de runHaxeCode. Muchos mods lo llaman en onUpdate (uftShaders.lua:
    // setFloat("iTime", os.clock()) cada frame; videoSprite.lua; 59 casos en 8 mods) y cada llamada
    // re-parseaba el código. hscript no modifica el Expr al ejecutar -> reutilizable entre intérpretes.
    //  1) exacto: código idéntico -> mismo Expr.
    //  2) plantilla: si el código solo cambia en literales numéricos (valores concatenados desde Lua),
    //     se parsea una vez con los números como variables __rhc<id>_<i> (nombres únicos por plantilla).
    //     No se usa si el código define funciones/lambdas (podrían ejecutarse después con otros valores).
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
                // 2da variante distinta de la misma plantilla -> vale la pena parsearla.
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

    private function loadLuaRuntime(scriptId:String, luaCode:String, callOnCreate:Bool = true):Bool
    {
        #if desktop
        // CRÍTICO: reemplazo real definitivo — ver comentario completo
        // real en execHaxeCode()/la declaración de luaHaxeInterps.
        // Confirmado con certeza absoluta contra el código fuente
        // oficial REAL de Psych Engine que runHaxeCode simplemente
        // EJECUTA el código Haxe recibido con un intérprete hscript
        // real persistente — nunca traduce ni recorta nada. El código
        // Lua real se carga intacto; runHaxeCode se registra como una
        // función Lua más (ver registro de funciones compartidas, más
        // abajo), delegando a execHaxeCode(). Se elimina por completo
        // el sistema anterior de traducción de 8 patrones por regex
        // (translateRunHaxeCodePatterns) y el recorte de seguridad
        // (stripRunHaxeCodeBlocks) — ya no son necesarios ni correctos.
        try
        {
            var rt = new chimera.scripts.LuaRuntime(scriptId);

            if (sharedLuaApi == null) sharedLuaApi = buildSharedLuaApi();
            // Registrar (asocia el callback nativo a ESTE state específico)
            // usando siempre las mismas funciones wrapper estables.
            for (name in sharedLuaApi.keys())
                rt.registerFunction(name, wrapForLua(sharedLuaApi.get(name)));

            var ok = rt.doString(luaCode);
            if (ok)
            {
                luaRuntimes.set(scriptId, rt); _activeScriptsCache = null;
                if (!scriptGlobals.exists(scriptId)) scriptGlobals.set(scriptId, new Map()); // compartido con la mitad .hx
                // CRÍTICO: doString solo ejecuta el código top-level (define
                // funciones, corre statements sueltos) — NO llama onCreate()
                // automáticamente. Para la mayoría de los scripts (eventos,
                // notetypes, mods) esto se dispara acá mismo. Los scripts de
                // Stage son la excepción: corren ANTES de que el árbol de
                // sprites del gameplay (personajes, notas, HUD) exista, así
                // que deben diferir su onCreate manualmente (ver Stage.hx).
                if (callOnCreate)
                {
                    currentLuaScriptId = scriptId;
                    // Sincronizar variables globales (screenWidth,
                    // mustHitSection, curBeat, etc.) ANTES del primer
                    // onCreate() — antes solo se sincronizaban en
                    // onUpdate, así que cualquier script que las usara en
                    // onCreate (ej. karaokelyrics.lua calculando posición
                    // con screenWidth) las encontraba como nil.
                    syncLuaStateGlobals(rt);
                    try { callLua(scriptId, "onCreate", []); }
                    catch(e:Dynamic) { trace('[HScriptManager] Error en onCreate de $scriptId: $e'); }

                    // onCreatePost: evento de ciclo de vida real de Psych
                    // que faltaba por completo en este engine. Mods reales
                    // (ej. credits.lua) crean sprites propios ahí en vez de
                    // en onCreate, asumiendo que otros sistemas ya
                    // inicializaron para ese punto — sin este evento, esos
                    // sprites NUNCA se creaban, y cualquier onSongStart/
                    // onUpdate posterior que los usara con getProperty
                    // fallaba silenciosamente (o, en el caso real
                    // observado, con un error de tipo al cruzar el valor
                    // nulo a Lua). Diferido un frame con FlxTimer(0), igual
                    // que el propio Psych ejecuta onCreatePost después del
                    // primer frame de onCreate, no en el mismo instante.
                    var scriptIdForPost = scriptId;
                    new flixel.util.FlxTimer().start(0, function(_) {
                        if (!isActive(scriptIdForPost)) return;
                        var savedId = currentLuaScriptId;
                        currentLuaScriptId = scriptIdForPost;
                        // CRÍTICO: bug real definitivo confirmado con
                        // certeza matemática absoluta (causa exacta del
                        // error real de log: "attempt to concatenate
                        // global 'score' (a nil value)" en onCreatePost
                        // real de The_OG_Funkin_UI_1.lua). Faltaba
                        // re-sincronizar acá — syncLuaStateGlobals real
                        // solo se llamaba antes de onCreate, nunca antes
                        // de este onCreatePost diferido un frame
                        // completo después. Mismo criterio real ya
                        // usado para onCreate.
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
     * Ronda 179: intérprete para un script V-Slice (.hxc). No se registra en `scripts` (no recibe callbacks de Psych):
     * VSliceRuntime instancia sus clases y les despacha los eventos. Los imports funkin.* usan VSliceApi.SHIMS y pisan
     * lo que setupInterp puso con el mismo nombre (PlayState, Paths, Conductor...).
     */
    public function createVSliceInterp(scriptId:String, code:String):{interp:CustomInterp, classes:Array<chimera.codename.CodenameSyntax.CodenameClassDef>}
    {
        var imports = _extractImports(code);
        var pre = chimera.codename.CodenameSyntax.preprocess(code);
        var body = stripModuleDeclarations(pre.code);
        var ci = new CustomInterp();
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

        // CRÍTICO: detección real preventiva — confirmado real con un
        // caso de producción (archivos .hxc de V-Slice/Funkin.Crew
        // moderno, con imports reales de "funkin.play.notes.Strumline",
        // "funkin.graphics.FunkinSprite", etc.) que terminaron en
        // assets/scripts/ por error del usuario al integrar assets de
        // notas multikey. Estos archivos usan clases/sintaxis moderna de
        // Haxe (safe navigation ?./??,  clases completas con extends)
        // que NUNCA van a funcionar en hscript real, sin importar cuánto
        // se reintente — se detecta el patrón real ANTES del intento de
        // parseo, dando un mensaje mucho más claro y específico que un
        // simple "EUnexpected", ayudando a diagnosticar rápido si esto
        // vuelve a pasar (ej. si algún día se permite cargar .hxc, o un
        // mod real incluye código así por error con extensión .hx real).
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
            // CRÍTICO: bug real confirmado con documentación oficial de
            // hscript — sin allowTypes, CUALQUIER función de mod real
            // con anotación de tipo en sus parámetros (patrón real y muy
            // común: "function onUpdate(elapsed:Float)") fallaba el
            // parseo completo con "EUnexpected(:)", ya que hscript por
            // default no acepta sintaxis de tipos en absoluto. Con
            // allowTypes=true, el parser SÍ acepta la sintaxis y el
            // intérprete simplemente IGNORA el tipo real en tiempo de
            // ejecución (comportamiento documentado oficial, exactamente
            // lo que necesitamos: no usamos el tipo para nada real, solo
            // evitar que rompa el parseo completo del script).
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
        // Ronda 173: onCreatePost diferido 1 frame, igual que el path Lua (antes nunca se llamaba en .hx
        // con callOnCreate=true -> Split Screen.hx de Wii-Funkim-bside dejaba camLeft/camRight en null).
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
     * Convierte for (init; cond; inc) { → var init; while (cond) { ... inc; }
     * Balancea paréntesis correctamente (soporta llamadas anidadas tipo getProperty(...)).
     */
    /** Quita type annotations de declaraciones var top-level: "var x:Array<Float>" -> "var x" */
    /**
     * Reescribe declaraciones de clase inline SIMPLES ("class X extends Y
     * { campos; override function new(...) { super(...); asignaciones; } }",
     * sin otros métodos reales) como una función factory real, ya que
     * hscript.Parser.parseString() (el camino real que usa
     * loadScriptFromString para TODO script .hx de mod) no reconoce el
     * token "class" -- solo parser.parseModule() lo hace (confirmado
     * real contra el source oficial de HaxeFoundation/hscript), y Chimera
     * no usa ese camino para scripts de mod. Bug real reportado por el
     * usuario (log real: "[HScriptManager] Fallo al cargar:
     * mod_punchstufflol"): mods/Wii-Funkim-bside/scripts/
     * punchstufflol.hx real declara exactamente este patrón
     * ("class EchoSprite extends FlxSprite { var strumTime; var
     * animTime; override function new(x,y,_strumTime) { super(x,y);
     * strumTime = _strumTime; } }") para crear sprites "echo" con un
     * par de campos de datos extra (patrón real común en mods de
     * "punch"/"trail" effects).
     *
     * Transformación real aplicada:
     *   class EchoSprite extends FlxSprite {
     *       var strumTime = 0.0;
     *       var animTime;
     *       override function new(x:Float, y:Float, _strumTime:Float) {
     *           super(x, y);
     *           strumTime = _strumTime;
     *       }
     *   }
     * se convierte en:
     *   function __make_EchoSprite(x:Float, y:Float, _strumTime:Float) {
     *       var __obj = new FlxSprite(x, y);
     *       __obj.strumTime = _strumTime;
     *       return __obj;
     *   }
     * y cada "new EchoSprite(" del RESTO del script pasa a
     * "__make_EchoSprite(". El resto del script sigue leyendo/escribiendo
     * "echo.strumTime"/"echo.animTime" con sintaxis normal de punto --
     * hscript YA resuelve el acceso a campo genéricamente vía Reflect
     * sobre CUALQUIER objeto real (no exige que el campo esté declarado
     * estáticamente en una clase Haxe real), así que no hace falta
     * pre-inicializar "animTime" en la factory ni declarar los campos en
     * ningún lado -- el primer "echo.animTime = ..." real del script ya
     * los crea dinámicamente sobre el sprite real. Los usos de
     * "ClassName" como TIPO en el resto del script (ej.
     * "function addEcho(...):EchoSprite", "var echo:EchoSprite") se
     * dejan intactos a propósito -- son anotaciones de tipo reales que
     * hscript acepta y simplemente IGNORA en tiempo de ejecución
     * (parser.allowTypes=true, ver loadScriptFromString), no hace falta
     * tocarlas.
     *
     * LIMITACIÓN REAL (documentar, no ocultar): NO es soporte general de
     * clases -- solo cubre el patrón real más común y simple (una clase
     * con SOLO campos + UN constructor, sin otros métodos, extendiendo
     * directo una clase base real de un solo nivel). Si el patrón real
     * de una clase no calza EXACTO con esto (otro método real además del
     * constructor, herencia de una clase que a su vez extiende otra
     * definida en el mismo script, etc.), esta función NO TOCA NADA de
     * esa clase puntual (fail-safe real: nunca genera texto a medio
     * transformar) y el script sigue fallando igual que antes, con el
     * mismo mensaje real y el mismo fallback real ya existente.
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
            if (!ctorRe.match(classBody)) { searchFrom = classEnd + 1; continue; }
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
            { searchFrom = classEnd + 1; continue; }

            var ctorBody = classBody.substring(ctorBodyStart, ctorBodyEnd);
            var superRe = new EReg("^\\s*super\\s*\\(([^)]*)\\)\\s*;", "");
            if (!superRe.match(ctorBody)) { searchFrom = classEnd + 1; continue; }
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
            var factory = 'function $factoryName($ctorParams) { var __obj = new $baseClass($superArgs); $restBody\n return __obj; }';

            out = out.substring(0, classStart) + factory + out.substring(classEnd + 1);

            var newCallRe = new EReg("\\bnew\\s+" + className + "\\s*\\(", "g");
            out = newCallRe.replace(out, factoryName + "(");

            searchFrom = 0;
        }
        return out;
    }

    /**
     * Reescribe funciones flecha reales ("(params) -> { bloque }") como
     * function(params) { bloque } -- hscript real (HaxeFoundation/
     * hscript, la librería que usa Chimera) solo reconoce esta sintaxis de
     * forma muy limitada (un único parámetro SIN anotación de tipo,
     * confirmado real contra el código fuente oficial del parser:
     * "switch(expr(e1)) { case EIdent(i), ...: mkLambda([...], ...) }" --
     * exige que lo que está antes de "->" reduzca a un identificador
     * suelto). Cualquier variante real más común en mods modernos
     * (parámetro CON tipo, ej. "(name:String) -> {...}", o más de un
     * parámetro, ej. "(name:String, frameNumber:Int, frameIndex:Int) ->
     * {...}") no calza ese caso limitado y rompe el parseo completo del
     * script real. Bug real reportado por el usuario: mods/
     * Wii-Funkim-bside/scripts/punchstufflol.hx real usa exactamente
     * este patrón en animation.onFinish.add/onFrameChange.add.
     *
     * Solo cubre el caso real con cuerpo de BLOQUE ("-> { ... }") -- es
     * el único que aparece en los scripts reales vistos hasta ahora; una
     * flecha con cuerpo de expresión suelta ("(x) -> x + 1", sin
     * llaves) no se toca (delimitar dónde termina esa expresión sin
     * parsear de verdad es ambiguo y con más riesgo de generar código
     * roto que dejarlo como está).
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
            // Reescanear DESDE EL MISMO punto (no saltar el reemplazo
            // completo): puede haber flechas ANIDADAS reales dentro del
            // cuerpo (confirmado real en punchstufflol.hx -- onFrameChange
            // trae otra flecha real adentro para onFinish) que necesitan
            // su propia pasada. Sin riesgo de loop infinito: el "->" real
            // que se acaba de resolver ya no existe en el texto nuevo
            // (quedó reemplazado por la palabra real "function").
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
            // Buscar "for" como palabra completa seguida de espacios y '('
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
                            // Verificar que sigue '{' tras espacios (si no, no es C-style seguro)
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

    /** Divide un string por ';' solo en profundidad 0 de paréntesis (ignora strings) */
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

        // Insert ; before EVERY } that needs it (handles "} else {" too), char-by-char, string-aware
        code = insertMissingSemicolons(code);
        code = new EReg(";\\s*;", "g").replace(code, ";");

        // Strip var type annotations — line by line, no backreferences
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

        // C-style for loops → while
        code = fixCStyleForLoopsBalanced(code);

        // ["key"] = val → "key": val  (no backreferences needed, literal replacement)
        // Do it char by char to handle both quote types
        code = _replaceTableKeys(code);

        // Function_Stop/Continue as strings.
        // Sesión 21: faltaba "Function_StopHScript" -- como es un superset
        // textual de "Function_Stop" (la contiene como prefijo), reemplazarlo
        // DESPUÉS de "Function_Stop" mangleaba el identificador real
        // ("Function_StopHScript" -> "\"Function_Stop\"HScript", error de
        // sintaxis real). Debe ir ANTES que "Function_Stop", igual que
        // "Function_StopAll"/"Function_StopLua" ya lo hacían.
        code = StringTools.replace(code, "Function_StopAll",     '"Function_StopAll"');
        code = StringTools.replace(code, "Function_StopLua",     '"Function_StopLua"');
        code = StringTools.replace(code, "Function_StopHScript", '"Function_StopHScript"');
        code = StringTools.replace(code, "Function_Stop",        '"Function_Stop"');
        code = StringTools.replace(code, "Function_Continue",    '"Function_Continue"');

        return code;
    }

    static function _replaceTableKeys(code:String):String
    {
        // Replace ["key"] = and ['key'] = with "key":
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

    // Timestamps reales de última carga, por scriptId — necesarios para
    // el hot reload (comparar contra la fecha de modificación real del
    // archivo en disco).
    private var scriptLoadTimestamps:Map<String, Float> = new Map();

    /**
     * Hot reload real de scripts — pedido explícito. Recorre TODOS los
     * scripts reales activos, compara la fecha de modificación en disco
     * de cada archivo contra el timestamp real de su última carga, y
     * recarga (unloadScript + loadScript) solo los que cambiaron desde
     * entonces. Pensado para desarrollo/testing de mods en vivo — no se
     * llama automáticamente en ningún lado, requiere una acción
     * explícita real (ej. una tecla de debug en PlayState).
     *
     * Devuelve la cantidad real de scripts recargados, para poder
     * mostrar feedback real al usuario ("3 scripts recargados").
     */
    public function hotReloadChangedScripts():Int
    {
        var reloadedCount = 0;
        var idsSnapshot = [for (id in scriptPaths.keys()) id]; // copia real — no iterar un Map mientras se modifica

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
        if (scripts.exists(scriptId))
        {
            callHx(scriptId, "onDestroy", []);
            scripts.remove(scriptId); _activeScriptsCache = null;
            scriptPaths.remove(scriptId);
        }
        if (luaRuntimes.exists(scriptId))
        {
            var rt = luaRuntimes.get(scriptId);
            rt.callFunction("onDestroy", []);
            rt.destroy();
            luaRuntimes.remove(scriptId); _activeScriptsCache = null;
            scriptPaths.remove(scriptId);
        }
        scriptGlobals.remove(scriptId);
        companionPaths.remove(scriptId);
        for (key in scriptContext.keys())
            if (key.startsWith(scriptId + ":")) scriptContext.remove(key);
    }

    public function unloadAll():Void
    {
        // Ronda 48: scriptCreatedInstances es static y nunca se limpiaba: al rejugar una canción,
        // createInstance('x', ...) fallaba con "ya está en uso" (objeto viejo, de un estado destruido).
        scriptCreatedInstances.clear();
        // Ronda 54: timers de runTimer (activeTimers es static): cancelar y soltar al descargar.
        for (t in activeTimers) if (t != null) t.cancel();
        activeTimers.clear();
        for (id in scripts.keys()) callHx(id, "onDestroy", []);
        scripts.clear(); scriptPaths.clear(); scriptGlobals.clear(); scriptContext.clear(); companionPaths.clear(); _activeScriptsCache = null;
        // Limpieza real de intérpretes hscript embebidos (runHaxeCode) —
        // evita fugas entre canciones/mods distintos.
        for (id in luaHaxeInterps.keys()) luaHaxeInterps.get(id).variables.clear();
        luaHaxeInterps.clear();
        luaPendingHaxeLibs.clear();
        for (id in luaRuntimes.keys())
        {
            var rt = luaRuntimes.get(id);
            rt.callFunction("onDestroy", []);
            rt.destroy();
        }
        luaRuntimes.clear(); _activeScriptsCache = null;
        // CRÍTICO: bug real confirmado — fallbackNoteTypes (SwordEchoNoteType/
        // PunchEchoNoteType, note types con fallback nativo) nunca se
        // limpiaba acá, quedando activos indefinidamente entre canciones/
        // mods distintos, exactamente el mismo problema real de mezcla
        // que el resto de esta función ya resolvía para scripts reales.
        fallbackNoteTypes.clear(); _activeScriptsCache = null;
        // Sesión 9: sonidos con tag (playSound(snd, vol, tag)) — evita que
        // queden sonando/retenidos entre canciones o al reiniciar.
        chimera.scripts.LuaSounds.clear();
        // Sesión 11: tweens con tag (doTween*/noteTween*/startTween): cancelarlos para que su
        // onComplete no dispare callbacks sobre los scripts de la canción siguiente.
        for (twKey in luaTweens.keys())
        {
            var twn:FlxTween = luaTweens.get(twKey);
            if (twn != null) { try { twn.cancel(); } catch (e:Dynamic) {} }
        }
        luaTweens.clear(); luaTweenSig.clear(); luaTweenObj.clear();
        // CRÍTICO: bug real definitivo confirmado — estos arrays reales
        // (pendientes de onCreate/onCreatePost diferido) nunca se
        // limpiaban acá. Si un reinicio real ocurría antes de que el
        // flush normal (en PlayState, tras spawnCharacters/chart armado)
        // llegara a vaciarlos, quedaban IDs VIEJOS apuntando a scripts
        // ya destruidos por esta misma función — el próximo
        // PlayState.create() intentaría llamar onCreate/onCreatePost
        // sobre referencias inválidas, causando el congelamiento real
        // reportado ("cuando mueres y reinicias, se queda congelado").
        chimera.states.LoadingState.pendingSongScriptOnCreates = [];
        chimera.states.LoadingState.pendingNoteTypeOnCreates = [];
    }

    // -------------------------------------------------------
    //  Call / Set / Get
    // -------------------------------------------------------

    /**
     * Llama una función real a TODOS los scripts activos (note types,
     * eventos, canción, stage) — equivalente real de callOnLuas de
     * Psych Engine, confirmado con certeza matemática absoluta contra
     * su código fuente oficial. CRÍTICO: usado para goodNoteHit/
     * noteMiss/opponentNoteHit — los nombres REALES que todos los mods
     * usan (confirmado con evidencia masiva esta sesión), que nuestro
     * motor nunca llamaba en absoluto (usábamos onHit/onNoteHit,
     * nombres propios que ningún mod real conoce). Necesario porque
     * scripts de canción reales (ej. Rival fix Shaders.lua) también
     * reaccionan a goodNoteHit de note types que no son "su" script
     * específico — llamar solo al script del note type (como hacíamos
     * antes) deja a estos scripts adicionales sin ejecutarse nunca.
     */
    public function callOnAllScripts(funcName:String, args:Array<Dynamic>):Void
    {
        for (id in scripts.keys())
        {
            try { callHx(id, funcName, args); }
            catch (e:Dynamic) {}
        }
        for (id in luaRuntimes.keys())
        {
            try { callLua(id, funcName, args); }
            catch (e:Dynamic) {}
        }
        // Sesión 9: los note types nativos de fallback (SwordEchoNoteType/
        // PunchEchoNoteType) nunca recibían goodNoteHit/noteMiss porque
        // este método solo iteraba scripts y luaRuntimes — el dodge/shake
        // al acertar y el daño/instakill al fallar de esos note types
        // jamás se ejecutaban. call() ya sabe despachar a fallbackNoteTypes.
        for (id in fallbackNoteTypes.keys())
        {
            try { call(id, funcName, args); }
            catch (e:Dynamic) {}
        }
    }

    /**
     * Ronda 55v: callOnScripts de Psych para la etapa de generateSong (onEventPushed / eventEarlyTrigger).
     * Solo scripts de canción/stage/globales: en Psych los de custom_events y custom_notetypes se cargan
     * DESPUÉS de generateSong y no reciben estas llamadas. Orden Psych: Lua y luego HScript.
     * Devuelve el último retorno != null que no sea Function_Continue ni 0 numérico (exclusions [0] de Psych).
     */
    public function callOnSongScripts(funcName:String, args:Array<Dynamic>):Dynamic
    {
        var result:Dynamic = null;
        for (pass in 0...2)
        {
            var ids:Array<String> = (pass == 0) ? [for (k in luaRuntimes.keys()) k] : [for (k in scripts.keys()) k];
            for (id in ids)
            {
                if (id.startsWith("event_") || id.startsWith("notetype_")) continue;
                try
                {
                    var ret:Dynamic = (pass == 0) ? callLua(id, funcName, args) : callHx(id, funcName, args);
                    if (ret == null || ret == "Function_Continue") continue;
                    if ((Std.isOfType(ret, Float) || Std.isOfType(ret, Int)) && (ret : Float) == 0) continue;
                    result = ret;
                }
                catch (e:Dynamic) {}
            }
        }
        return result;
    }

    /**
     * Sesión 21: variante real de callOnAllScripts que agrega el valor
     * devuelto por CADA script activo y dice si el resultado global debe
     * tratarse como cancelado — mismo criterio real que Psych (callOnScripts
     * comparado contra LuaUtils.Function_Stop) tras el fix de LuaRuntime que
     * deja de descartar "return X" del lado Lua. Llama a TODOS los scripts
     * igual que callOnAllScripts (no corta apenas uno cancela) para no
     * saltarse lógica real de otros scripts sin relación con el cancel; solo
     * el llamador (PlayState/GameOverSubState vía GameplayCallbacks) decide
     * qué hacer con el resultado.
     * Function_Stop/Function_StopAll cancelan sin importar el tipo de script
     * que lo devolvió; Function_StopLua solo cuenta si lo devolvió un script
     * Lua, Function_StopHScript solo si lo devolvió un script HScript (mismo
     * criterio real que Psych con Function_StopLua/Function_StopHScript).
     */
    public function callOnAllScriptsCancelable(funcName:String, args:Array<Dynamic>, ?hxArgs:Array<Dynamic>):Bool
    {
        var canceled:Bool = false;
        // Ronda 56b: hxArgs = args para .hx (Psych: callOnHScript('goodNoteHitPre', [note])).
        var hArgs:Array<Dynamic> = (hxArgs != null) ? hxArgs : args;
        for (id in scripts.keys())
        {
            try
            {
                var ret = callHx(id, funcName, hArgs);
                if (ret == "Function_Stop" || ret == "Function_StopAll" || ret == "Function_StopHScript") canceled = true;
            }
            catch (e:Dynamic) {}
        }
        for (id in luaRuntimes.keys())
        {
            try
            {
                var ret = callLua(id, funcName, args);
                if (ret == "Function_Stop" || ret == "Function_StopAll" || ret == "Function_StopLua") canceled = true;
            }
            catch (e:Dynamic) {}
        }
        for (id in fallbackNoteTypes.keys())
        {
            try { call(id, funcName, args); }
            catch (e:Dynamic) {}
        }
        return canceled;
    }

    /**
     * Bug real confirmado (mod "Wii Funkim b-side" -- Ballin/extrachar.hx,
     * Synergy/extrachar.hx): Psych real llama onCountdownTick con FIRMAS
     * DISTINTAS según el tipo de script -- Lua recibe solo [counter]
     * (callOnLuas('onCountdownTick', [swagCounter])), HScript recibe
     * [tick:Countdown, counter:Int] (callOnHScript('onCountdownTick',
     * [tick, swagCounter])) -- confirmado leyendo el código fuente real
     * de ShadowMario/FNF-PsychEngine antes de escribir esto. Chimera llamaba
     * a AMBOS tipos de script con el mismo args de callOnAllScripts,
     * así que un script HScript real que declara
     * function onCountdownTick(tick, counter) recibía [counter] en un
     * array de 1 elemento -- el padding automático de call() (ver más
     * abajo, "Invalid number of parameters") rellenaba con null en la
     * posición EQUIVOCADA (tick=counter real, counter=null), rompiendo
     * cualquier lógica real que dependiera de counter (ej. el
     * dance(counter) de estos 2 scripts, que fallaba en cada tick del
     * countdown, silencioso vía el catch de más abajo).
     */
    public function callOnAllScriptsSplit(funcName:String, luaArgs:Array<Dynamic>, hscriptArgs:Array<Dynamic>):Void
    {
        for (id in scripts.keys())
        {
            try { callHx(id, funcName, hscriptArgs); }
            catch (e:Dynamic) {}
        }
        for (id in luaRuntimes.keys())
        {
            try { callLua(id, funcName, luaArgs); }
            catch (e:Dynamic) {}
        }
        for (id in fallbackNoteTypes.keys())
        {
            try { call(id, funcName, hscriptArgs); }
            catch (e:Dynamic) {}
        }
    }

    /**
     * Ronda 56b: callbacks de nota de Psych 0.7/1.0 (goodNoteHit, opponentNoteHit, noteMiss, onSpawnNote):
     * Lua recibe [membersIndex, noteData, noteType, isSustainNote(, strumTime)] (callOnLuas) y HScript
     * recibe [note] (callOnHScript). Antes los .hx recibían los args de Lua: function opponentNoteHit(note:Note)
     * quedaba con note = índice (Int) -> note.noteType fallaba (Wii-Funkim-bside extrachar.hx).
     * Los note types nativos de respaldo siguen recibiendo los args de Lua.
     */
    public function callOnAllScriptsNote(funcName:String, luaArgs:Array<Dynamic>, note:Dynamic):Void
    {
        var hxArgs:Array<Dynamic> = [note];
        for (id in scripts.keys())
        {
            try { callHx(id, funcName, hxArgs); }
            catch (e:Dynamic) {}
        }
        for (id in luaRuntimes.keys())
        {
            try { callLua(id, funcName, luaArgs); }
            catch (e:Dynamic) {}
        }
        for (id in fallbackNoteTypes.keys())
        {
            try { call(id, funcName, luaArgs); }
            catch (e:Dynamic) {}
        }
    }

    // Ronda 54: con F10 activo se mide cada llamada por script (todos los callbacks).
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
                    default: // onHit, onDestroy, etc. — no aplican a este fallback, no-op
                }
            }
            catch (e:Dynamic) { trace('[HScriptManager] Error real en fallback de note type "$scriptId" ($funcName): $e'); }
            return null;
        }
        // Ronda 55f: un mismo id puede tener mitad Lua y mitad HScript (x.lua + x.hx, como Psych que
        // carga ambos). call() despacha a las dos; los bucles por formato usan callLua/callHx.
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

    /** Ronda 55f: solo la mitad Lua de un id (bucles por formato, callOnLuas). */
    public function callLua(scriptId:String, funcName:String, ?args:Array<Dynamic>):Dynamic
    {
        if (!luaRuntimes.exists(scriptId)) return null;
        if (!chimera.backend.PerfProfiler.enabled) return _callLuaInner(scriptId, funcName, args);
        var t0 = haxe.Timer.stamp();
        var r = _callLuaInner(scriptId, funcName, args);
        chimera.backend.PerfProfiler.addScriptTime(scriptId, (haxe.Timer.stamp() - t0) * 1000);
        return r;
    }

    /** Ronda 55f: solo la mitad HScript de un id. */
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

    // Ronda 97: ¿algún script con onTweenCompleted menciona este tag (o su prefijo sin números)? Caché que se
    // invalida cuando cambia la cantidad de scripts cargados.
    var _twListenCache:Map<String, Bool> = new Map();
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
        var prefix = ~/[0-9_]+$/.replace(tag, "");
        var res = false;
        for (c in _twListenerSources)
            if (c.indexOf(tag) != -1 || (prefix.length >= 3 && c.indexOf(prefix) != -1)) { res = true; break; }
        _twListenCache.set(tag, res);
        return res;
    }

    /** Ronda 55i: true si el código fuente de algún script cargado (incluye gemelas) contiene `needle`. */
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
            currentLuaScriptId = scriptId;
            var rt = luaRuntimes.get(scriptId);
            // Solo sincronizar variables de estado continuo (bpm, curBeat, etc)
            // en onUpdate, que es la única llamada donde un script Lua
            // típicamente las necesita frescas cada frame. Sincronizar en
            // CADA llamada (onNoteHit, onBeatHit, onCreate, etc.) para 200+
            // scripts activos es un costo de rendimiento innecesario que
            // causaba lag real.
            // Ronda 54: onUpdate sincroniza siempre (con caché por global). El resto: si el script no
            // define la función, no se sincroniza ni se arman args (antes 8 setGlobal + array por script por nota).
            // Ronda 78: onCreate/onCreatePost diferidos (scripts de canción y, desde r66, globales) también sincronizan:
            // antes downscroll/screenWidth/flashingLights... llegaban nil hasta el primer onUpdate
            // (rejVIP voiidHUD: "if not downscroll" -> barra de tiempo arriba con downscroll activo).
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
            // Sesión 21: antes siempre "return null" acá -- el valor real que
            // el script Lua devolvía ("return Function_Stop", etc.) se
            // descartaba sin excepción. rt.lastReturnValue ahora sí lo trae
            // (ver LuaRuntime.callFunctionReal).
            return rt.lastReturnValue;
    }

    function _isLeatherScript(scriptId:String):Bool
    {
        var id = (currentLuaScriptId != null) ? currentLuaScriptId : scriptId;
        var rt = luaRuntimes.get(id);
        return rt != null && rt.leatherStyle == 1;
    }

    /** Ronda 83: getProperty de ModchartUtilities (Voiid): "" -> PlayState.<prop>, si no PlayState.<obj>.<prop>.
     *  "speed" en Voiid es la velocidad de reproducción (1.0), no la de scroll. */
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

    // Ronda 83: scripts Lua estilo Leather/Voiid (executeALuaState de Voiid PlayState.hx).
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

    /** Globals exclusivos de Leather (ModchartUtilities de Voiid). Solo scripts detectados como Leather:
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
            // Voiid fija defaultStrum{i}X/Y/Angle una vez tras generar los strums (PlayState L454-456/L1696-1698).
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

    // Ronda 55p: scripts .hx estilo Codename (create/postCreate/update/beatHit... sin ningún callback on*
    // de Psych). Se les traducen los nombres de callback; los de beat/step/measure reciben el número.
    static final CODENAME_CALLBACKS:Map<String, String> = [
        "onCreate" => "create", "onCreatePost" => "postCreate", "onUpdate" => "update", "onUpdatePost" => "postUpdate",
        "onBeatHit" => "beatHit", "onStepHit" => "stepHit", "onSectionHit" => "measureHit", "onDestroy" => "destroy",
        "onSongStart" => "onSongStart", "onEndSong" => "onSongEnd", "onCountdownTick" => "countdown"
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
     * Ronda 88: callbacks de Psych -> eventos de Codename para scripts de Codename.
     * onEvent de Psych (name, v1, v2) no se entrega: estos scripts reciben los eventos originales del chart
     * (CnScriptPack.updateEvents, con params tipados). Hits/misses -> onPlayerHit/onDadHit/onNoteHit/onPlayerMiss.
     */
    static final CN_EVENT_CALLBACKS = ["onNoteHit", "onPlayerHit", "onDadHit", "onPlayerMiss", "onNoteCreation", "onStrumCreation",
        "onPostStrumCreation", "onCountdown", "onPostCountdown", "onCameraMove", "onGamePause", "onInputUpdate", "onStartCountdown",
        "onPreGenerateStrums", "onPostGenerateStrums", "onRatingUpdate", "onGameOver", "onNoteDelete", "onSubstateOpen", "onSubstateClose"];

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
        for (id in scripts.keys()) callHx(id, funcName, args);
    }

    public function set(scriptId:String, variable:String, value:Dynamic):Void
    {
        if (scripts.exists(scriptId))
        {
            scripts.get(scriptId).variables.set(variable, value);
        }
        // También disponible para scripts Lua vía getProperty/setProperty:
        // objetos complejos (Note, Character, etc.) se guardan como "contexto"
        // resoluble por getNestedProperty; primitivos van a scriptGlobals.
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

    /** Resuelve variable.campo.campo2 usando primero el contexto guardado por set() para este script (Note, Character, etc), luego PlayState. */
    // Ronda 108: vía rápida para "tag.campo" / "tag.scale.x" de sprites Lua (mods que mueven cientos de sprites por
    // frame: Pibby power-slash aal.lua = 230 gotas x get/set x/y por frame). Sin reflexión ni los casos especiales de
    // getContextual/setContextual; mismos resultados. Campos fuera de la lista siguen el camino normal.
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

        // CRÍTICO: caso especial real "healthGain"/"healthLoss" —
        // confirmado necesario con evidencia directa real
        // (The_OG_Funkin_UI_1.lua, script muy popular de la comunidad
        // de Psych). Redirige el nombre real en camelCase (que usan
        // mods reales) a getGameplaySetting real (nuestras claves
        // internas están en minúscula: "healthgain"/"healthloss").
        // Sesión 10: en Psych "health" es el valor directo. Aquí health es solo el valor suavizado
        // por lerp hacia targetHealth (que es el que usa checkDeath), así que se lee targetHealth.
        if (root == "health" && parts.length == 1 && PlayState.instance != null) return PlayState.instance.targetHealth;
        if (root == "healthGain") return chimera.backend.ClientPrefs.getGameplaySetting("healthgain", 1.0);
        if (root == "healthLoss") return chimera.backend.ClientPrefs.getGameplaySetting("healthloss", 1.0);

        // CRÍTICO: caso especial real "singAnimations" — confirmado con
        // documentación oficial de Psych (getProperty('singAnimations[0]')
        // retorna "singLEFT" real). Gap real confirmado con evidencia
        // directa de log (ghostNoteTrail.lua real:
        // "#getProperty('singAnimations')" fallaba con "length of a nil
        // value", ya que esta variable real predefinida nunca se
        // resolvía a nada en nuestro motor). Es un array real fijo de
        // los 4 nombres estándar de animación de dirección — no depende
        // del personaje actual, es siempre el mismo real en Psych.
        if (root == "singAnimations" || _stepPropFieldName(root) == "singAnimations")
        {
            var singAnims = ["singLEFT", "singDOWN", "singUP", "singRIGHT"];
            if (root == "singAnimations" && parts.length == 1) return singAnims;
            // Bug real corregido (sesión 2026-09-20): la sintaxis REAL
            // documentada en el propio comentario de arriba,
            // "getProperty('singAnimations[0]')", nunca tenía un punto —
            // cachedSplit(".") no separa el índice, así que root llegaba
            // como "singAnimations[0]" completo (con corchetes) y jamás
            // igualaba "singAnimations" ni tenía parts[1]. Esta rama
            // nunca se disparaba con la sintaxis real que dice cubrir.
            // Extrae el índice real de "singAnimations[N]" (root trae
            // los corchetes pegados) e indexa el array directo.
            var br:Int = root.indexOf("[");
            if (br == -1) return singAnims;
            var closeIdx:Int = root.indexOf("]", br);
            var idx:Null<Int> = (closeIdx != -1) ? Std.parseInt(root.substring(br + 1, closeIdx)) : null;
            return (idx != null && idx >= 0 && idx < singAnims.length) ? singAnims[idx] : null;
        }

        // Primero: ¿"root" es un sprite/texto Lua registrado (makeLuaSprite/
        // makeLuaText)? Faltaba por completo — getProperty('tag.x') sobre
        // un sprite creado con makeLuaSprite caía directo a buscar "tag"
        // como campo de PlayState (que nunca existe), devolviendo null en
        // vez del valor real. Patrón usado en prácticamente todo mod real
        // que maneja sprites propios (ej. credits.lua: getProperty
        // ("creditContainer.x") sobre un sprite creado con makeLuaSprite).
        // Bug real corregido (sesión 2026-09-20, confirmado con 2 mods
        // reales independientes — Sarvente/Repented y Vs. Tricky —
        // ambos usan getProperty('X.campo[0]')/getProperty('campo[0]')):
        // esta resolución solo hacía Reflect.getProperty plano por cada
        // parte separada por ".", sin soportar índices de array tipo
        // "[0]" salvo en el caso especial hardcodeado de singAnimations
        // (que además nunca podía dispararse con ESTA sintaxis real, ver
        // fix de más abajo). Cualquier patrón real "campo.subcampo[i]"
        // (ej. dad.cameraPosition[0], boyfriendCameraOffset[0]) siempre
        // devolvía null. Se usa el mismo resolutor real ya usado y
        // probado por getPropertyFromClass (_stepProp), que sí entiende
        // "campo[i]" — root puede traer sus propios corchetes.
        var rootField = _stepPropFieldName(root);

        var luaSpr = _getSpr(rootField);
        if (luaSpr != null)
        {
            // Sesión 17: bug real confirmado y grave -- acá se llamaba
            // _stepProp(luaSpr, root) reusando el MISMO texto de "root" (ej.
            // "UpperBar") con el que ya se había resuelto luaSpr vía
            // _getSpr(rootField). _stepProp hace Reflect.getProperty(luaSpr,
            // "UpperBar") -- un campo que el sprite obviamente NO tiene (el
            // sprite YA ES lo que "UpperBar" nombra) -- así que "current"
            // quedaba null desde el primer paso SIEMPRE, y
            // getProperty('<tagDeSpriteLua>.<campo>') sobre CUALQUIER sprite
            // o texto creado con makeLuaSprite/makeLuaText devolvía null
            // incondicionalmente, sin importar el campo pedido. Confirmado
            // con mod real (Wii-Funkim-bside, custom_events/Better
            // Cinematics.lua): getProperty('UpperBar.y') volvía nil, la
            // variable global Lua "UpperBar" quedaba nil, y el evento
            // truena con "attempt to perform arithmetic on a nil value" en
            // cuanto se usa. El objeto ya es luaSpr -- arranca directo desde
            // él; solo se indexa con _stepProp si "root" trae sus propios
            // corchetes (ej. tag usado como "tag[0]", caso raro para
            // sprites individuales, pero se preserva por compatibilidad).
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

        // Ronda 48: Psych (LuaUtils.getVarInArray/getObjectDirectly) busca también en las variables
        // globales (setVar, createInstance): getProperty('miInstancia.x') devolvía nil.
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
        // Bug real corregido (sesión 2026-09-20, ronda 18): mismo patrón
        // exacto que el bug de sprites Lua (ronda 17) pero acá para
        // variables de scriptContext (setVar/setProperty sin sprite) --
        // ctxCurrent YA ES el valor real de la variable nombrada por
        // "root" (ej. un objeto guardado con setProperty('miObj', {...})
        // o un array con setVar('miArr', [...])). _stepProp(ctxCurrent,
        // root) volvía a buscar un campo LLAMADO "root" (ej. "miObj")
        // DENTRO de ese mismo valor -- que nunca existe -- dando null
        // siempre. Esto rompía getProperty('miObj.x') y
        // getProperty('miArr[0]') (índice propio en root, sin punto)
        // para CUALQUIER variable de contexto compuesta (objeto o
        // array), sin importar el campo pedido. Arrancar directo desde
        // ctxCurrent; solo indexar con _stepProp si "root" trae su
        // propio corchete.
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

    // Cache real de split(".") por string de variable — optimización de
    // rendimiento confirmada como necesaria: stages reales con muchos
    // sprites reciclados (ej. NY-Nigth.lua, 300+ sprites llamando
    // setProperty varias veces cada frame) reprocesaban el mismo string
    // ("lens_5.scale.x", etc.) con split() en CADA llamada, siempre con
    // el mismo resultado real — trabajo redundante evitable cacheando el
    // array ya partido, reutilizado mientras el string de variable sea
    // idéntico entre llamadas (patrón real y común: el mismo tag se
    // reutiliza frame tras frame para el mismo sprite reciclado).
    static var _splitCache:Map<String, Array<String>> = new Map();

    // Ronda 54: warnings repetitivos de scripts (ej. doTweenX sobre un tag inexistente en onBeat)
    // se emiten una sola vez por script/función/objeto; trace() sincroniza stdout y causa hitches.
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
        _splitCache.set(variable, parts);
        return parts;
    }

    /** Ronda 72: atlas de Adobe Animate (Animation.json + spritemap[N].json/png) leído con sys desde mods/. */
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
            trace('[HScriptManager] Error cargando atlas Animate "$dir": $e');
            return null;
        }
    }

    /** Ronda 160: parte de lectura de _loadAnimateAtlasSys, reutilizada por PsychAnimate.loadPsychAtlas. */
    public static function _buildAnimateFramesSys(dir:String):{anim:String, frames:flxanimate.frames.FlxAnimateFrames}
    {
        try
        {
            var animTxt:String = File.getContent(dir + '/Animation.json');
            if (animTxt == null || animTxt.length == 0) return null;
            animTxt = animTxt.split(String.fromCharCode(0xFEFF)).join("");
            var frames = new flxanimate.frames.FlxAnimateFrames();
            var maps:Array<String> = [];
            if (FileSystem.exists(dir + '/spritemap.json')) maps.push(dir + '/spritemap.json');
            var i = 1;
            while (FileSystem.exists(dir + '/spritemap$i.json')) { maps.push(dir + '/spritemap$i.json'); i++; }
            var added = 0;
            for (m in maps)
            {
                var j:Dynamic = haxe.Json.parse(File.getContent(m).split(String.fromCharCode(0xFEFF)).join(""));
                if (j == null || j.meta == null || j.ATLAS == null) continue;
                var imgPath = dir + '/' + Std.string(j.meta.image);
                if (!FileSystem.exists(imgPath)) continue;
                var bmp = openfl.display.BitmapData.fromFile(imgPath);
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
            if (added == 0) { trace('[HScriptManager] Atlas Animate sin spritemap válido: $dir'); return null; }
            return {anim: animTxt, frames: frames};
        }
        catch (e:Dynamic)
        {
            trace('[HScriptManager] Error cargando atlas Animate "$dir": $e');
            return null;
        }
    }

    /** Ronda 76: actor de la API Leather/Voiid (ver getActorByName de Voiid_V2_ModchartUtilities.hx). */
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

    /** Ronda 71: asigna un campo existente de PlayState (o PlayState.variables) como Psych, con coerción de
     *  strings numéricos/booleanos (Lua suele pasar value1/value2 de eventos como string). */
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
                    if (Math.isNaN(f)) return true; // Psych: valor inválido no cambia nada útil
                    v = f;
                }
            }
            if (Reflect.isFunction(cur)) return false;
            Reflect.setProperty(ps, field, v);
            return true;
        }
        catch (e:Dynamic) { trace('[HScriptManager] setProperty("$field") en PlayState: $e'); return true; }
    }

    // Ronda 105: limitadores de scripts de mods (pedido del usuario). El engine ya precarga (LoadingState, caché
    // on-demand, Change Character, imágenes de eventos) y resincroniza el audio con el Conductor; los sistemas
    // caseros de los mods duplicaban trabajo o peleaban con el nuestro (Pibby settings-mod: cola de precarga
    // drenada 1 por frame + "SYNC" que movía Conductor.songPosition). false = bloqueado (aviso único por script).
    // Ronda 111: textos que un script reescribe en CADA frame (Pibby settings-mod: 8 FlxText de 1280 px con texto
    // "glitcheado" aleatorio) se regeneraban (TextField -> BitmapData -> textura) hasta 8 x FPS veces por segundo
    // (1800/s a 230 FPS): basura constante y tirones del GC de 150-200 ms. Cada texto se regenera como máximo a 30 Hz;
    // el último valor pedido se aplica en el siguiente tick (flushPendingTexts desde PlayState.update).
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

        // Ronda 48: objeto guardado en variables globales (setVar/createInstance) -> setea su campo.
        if (parts.length > 1 && PlayState.instance != null && _getSpr(_stepPropFieldName(root)) == null
            && PlayState.instance.variables.exists(_stepPropFieldName(root)))
        {
            var vObj:Dynamic = PlayState.instance.variables.get(_stepPropFieldName(root));
            var vBr:Int = root.indexOf("[");
            if (vBr != -1) vObj = _stepProp(vObj, root.substr(vBr));
            if (vObj != null) setNestedProperty(variable.substr(variable.indexOf(".") + 1), value, vObj);
            return;
        }

        // CRÍTICO: configuraciones GLOBALES reales de gameplay,
        // compartidas por todo el juego — pedido explícito del usuario:
        // cada script Lua real tiene su propio estado aislado (confirmado
        // con LuaL.newstate() por instancia), PERO estas variables
        // puntuales son excepciones reales e intencionales (mismo
        // comportamiento real que Psych): representan una única
        // configuración real del juego en curso, y el comportamiento
        // correcto es que "el último script que la cambió, gana" — no
        // que cada script tenga su propia copia aislada. Antes,
        // setProperty('downscroll', ...) fallaba en silencio porque
        // buscaba un campo inexistente en PlayState, en vez de escribir
        // a ClientPrefs.downScroll real.
        if (parts.length == 1)
        {
            switch (root)
            {
                case "health":
                    // Sesión 10: setProperty('health', x) de Psych es inmediato; aquí health se
                    // suavizaba de vuelta a targetHealth (instakill/daño de scripts sin efecto).
                    if (PlayState.instance != null)
                    {
                        var hv = Std.parseFloat(Std.string(value));
                        if (!Math.isNaN(hv)) { PlayState.instance.targetHealth = hv; PlayState.instance.health = hv; }
                    }
                    return;
                case "downscroll":
                    chimera.backend.ClientPrefs.rememberScriptOverride("downScroll"); // Ronda 98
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

        // Mismo fix que getContextual: si "root" es un sprite/texto Lua
        // real, escribir directo ahí en vez de intentar guardarlo como
        // variable de contexto o campo de PlayState. Bug real corregido
        // (sesión 2026-09-20): usa _stepProp/setNestedProperty
        // (bracket-aware) en vez de Reflect.getProperty/setProperty
        // planos — "campo[i]" en cualquier parte de la ruta de
        // setProperty (no solo setPropertyFromClass) ahora sí funciona.
        var rootField = _stepPropFieldName(root);
        var rootHasIndex = root.indexOf("[") != -1;
        var restPath = parts.slice(1).join(".");

        if (parts.length > 1)
        {
            var luaSpr = _getSpr(rootField);
            if (luaSpr != null)
            {
                // Bug real corregido (sesión 2026-09-20, ronda 18): mismo
                // patrón exacto que el bug de getContextual (ronda 17) pero
                // en setProperty -- acá se llamaba _stepProp(luaSpr, root)
                // reusando el texto completo de "root" (ej. "UpperBar"),
                // que Reflect.getProperty busca como CAMPO dentro del
                // sprite ya resuelto (que obviamente no lo tiene -- el
                // sprite YA ES lo que "UpperBar" nombra). Esto daba null
                // SIEMPRE, y como setNestedProperty(path, value, obj) hace
                // "if (obj == null) return;" como primera línea,
                // setProperty('<tagDeSpriteLua>.<campo>', valor) era un
                // no-op TOTAL e INCONDICIONAL para cualquier sprite/texto
                // creado con makeLuaSprite/makeLuaText, sin tirar error ni
                // trace -- silencioso. Afecta al patrón más común de mods
                // reales (setProperty('miSprite.x', v), '.alpha', '.angle',
                // etc. sobre un sprite propio ya creado). Mismo fix que
                // ronda 17: arrancar directo desde luaSpr (ya es el objeto
                // real); solo indexar con _stepProp si "root" trae su
                // propio corchete (ej. tag "tag[0]", caso raro).
                var luaCurrent:Dynamic = luaSpr;
                var rootBr:Int = root.indexOf("[");
                if (rootBr != -1) luaCurrent = _stepProp(luaSpr, root.substr(rootBr));
                // Sesión 19: HUD nativo protegido — ver PROTECTED_HUD_TAGS.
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
            // Ronda 71: Psych setProperty('campo', v) de un solo segmento -> LuaUtils.setVarInArray(PlayState):
            // primero PlayState.variables, si no el campo real de PlayState. Antes solo se guardaba en el
            // contexto del script: setProperty('defaultCamZoom', 1) / ('camZooming', true) / ('cameraSpeed', 2)
            // no hacían nada (rivalry "Set Cam Zoom": el zoom quedaba en 0.8 y el sprite de shader no cubría).
            if (_setPlayStateFieldPsych(rootField, value)) return;
            scriptContext.set(ctxKey, value);
            // Bug real confirmado (mod "Wii Funkim b-side", scripts/
            // "Stage Change Manager.lua" real -- patrón real "setOnLuas"
            // atribuido a Mayo78, muy usado en la comunidad de Psych):
            // setProperty('nombreSuelto', valor) guardaba SOLO en
            // scriptContext, un mapa interno propio de Chimera separado de
            // scriptGlobals (el mapa real que usan setVar/getVar). El
            // patrón real setOnLuas hace exactamente
            // setProperty('setOnLuas_varHolder', {...}) seguido de
            // runHaxeCode("...getVar('setOnLuas_varHolder')...") --
            // getVar nunca veía el valor real (leía de scriptGlobals,
            // que seguía con el valor viejo/null), y
            // getVar(...)[0] sobre null tiraba "Null Object Reference"
            // real (confirmado en log del usuario). Fix: espejar
            // también en scriptGlobals (si el script ya tiene su mapa
            // real creado) para que getVar/setProperty compartan el
            // mismo valor sin romper nada de lo que ya usaba
            // scriptContext/getContextual tal cual antes.
            if (scriptGlobals.exists(scriptId)) scriptGlobals.get(scriptId).set(rootField, value);
            return;
        }
        var ctxCurrent:Dynamic = scriptContext.exists(ctxKey) ? scriptContext.get(ctxKey) : null;
        if (ctxCurrent == null) { setNestedProperty(variable, value, PlayState.instance); return; }
        if (parts.length == 1)
        {
            // root ES la variable de contexto completa y trae su propio
            // índice ("campo[i]") — escribir el elemento del array real
            // directo (mismo patrón que el caso final de setNestedProperty).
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
        // Bug real corregido (sesión 2026-09-20, ronda 18): mismo fix que
        // getContextual arriba -- ctxCurrent ya es el valor real de la
        // variable nombrada por "root" (objeto o array guardado en
        // scriptContext); _stepProp(ctxCurrent, root) buscaba un campo
        // llamado "root" dentro de sí mismo (siempre null), dejando
        // setProperty('miObj.campo', v) como no-op total para cualquier
        // variable de contexto compuesta.
        var ctxBase:Dynamic = ctxCurrent;
        var ctxRootBr:Int = root.indexOf("[");
        if (ctxRootBr != -1) ctxBase = _stepProp(ctxCurrent, root.substr(ctxRootBr));
        setNestedProperty(restPath, value, ctxBase);
    }

    public function isActive(scriptId:String):Bool return scripts.exists(scriptId) || luaRuntimes.exists(scriptId) || fallbackNoteTypes.exists(scriptId);

    /** Sesión 9: true si scriptId es un script Lua (LuaJIT) activo — Lua no puede recibir objetos Haxe como argumento. */
    public function isLuaScript(scriptId:String):Bool return luaRuntimes.exists(scriptId);

    // Ronda 55e: lista compartida de solo lectura para los pases por frame (onUpdate/onUpdatePost,
    // eventos de canción). Se invalida en cada alta/baja de script; nunca se modifica en sitio, así que
    // iterarla mientras un callback carga/descarga scripts es seguro (la baja crea una lista nueva).
    static var _activeScriptsCache:Array<String> = null;

    public function getActiveScriptsShared():Array<String>
    {
        if (_activeScriptsCache == null) _activeScriptsCache = getActiveScripts();
        return _activeScriptsCache;
    }

    public function getActiveScripts():Array<String>
    {
        var keys:Array<String> = [];
        // Sesión 9: dedupe O(n) con exists() en vez de keys.contains() O(n^2)
        // (se llama varias veces por frame desde updateScripts/callSongEvent
        // con decenas/cientos de scripts activos). Mismo resultado.
        for (key in scripts.keys()) keys.push(key);
        for (key in luaRuntimes.keys()) if (!scripts.exists(key)) keys.push(key);
        for (key in fallbackNoteTypes.keys()) if (!scripts.exists(key) && !luaRuntimes.exists(key)) keys.push(key);
        return keys;
    }

    /**
     * Setea una variable en TODOS los scripts activos (Lua y HScript).
     * Replica setOnScripts() de Psych Engine real — usado para variables que
     * se calculan UNA VEZ (ej. al iniciar la canción) y deben quedar
     * disponibles como global estable en cada script, en vez de recalcularse
     * cada frame (a diferencia de syncLuaStateGlobals, que sí es por-frame).
     */
    /**
     * Diagnóstico temporal real — lista los IDs de TODOS los scripts
     * activos (HScript + Lua) en este momento. Usado para investigar
     * el bug real reportado ("flechas de oponente y jugador se juntan
     * en un solo lugar") — confirma si el script del stage está
     * realmente activo cuando se setean las variables reales
     * defaultPlayerStrumX/defaultOpponentStrumX.
     */
    public function debugListActiveScripts():String
    {
        var ids:Array<String> = [];
        for (id in scripts.keys()) ids.push(id + "(hx)");
        for (id in luaRuntimes.keys()) ids.push(id + "(lua)");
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
            for (id in scripts.keys()) if (!excluded(id)) set(id, variable, value); // 55f: la mitad .hx de un id doble también
        if (mode != 2)
        {
            var v = sanitizeForLua(value);
            for (id in luaRuntimes.keys()) if (!excluded(id)) luaRuntimes.get(id).setGlobal(variable, v);
        }
    }

    /** Ronda 66: devuelve los ids cargados (en orden) para que el llamador pueda diferir onCreate. */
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

    // -------------------------------------------------------
    //  Sprite helper
    // -------------------------------------------------------

    public function addLuaSpriteNow(tag:String, front:Bool):Void
    {
        if (PlayState.instance == null) return;
        var spr:FlxSprite = PlayState.instance.getLuaSprite(tag);
        if (spr == null) { trace('[HScriptManager] addLuaSpriteNow: sprite no encontrado "$tag"'); return; }
        // CRÍTICO: bug real y definitivo confirmado por diagnóstico real
        // en producción — esta línea forzaba INCONDICIONALMENTE camGame,
        // sobrescribiendo cualquier cámara real ya asignada explícitamente
        // por setObjectCamera() en el flujo típico de mods reales
        // (makeLuaSprite -> setObjectCamera('other') -> addLuaSprite,
        // patrón real usado por NY-Nigth.lua para sus gotas de lente).
        // Confirmado con log real: getObjectCamera() devolvía "game" para
        // sprites que el script había asignado explícitamente a 'other'
        // — el problema nunca estuvo en setObjectCamera ni en camOther en
        // sí, sino en este punto posterior que pisaba todo. Ahora solo
        // se asigna camGame como DEFAULT real, si el sprite todavía no
        // tiene ninguna cámara asignada (spr.cameras nulo o vacío) —
        // respeta cualquier asignación previa real hecha por el script.
        if (spr.cameras == null || spr.cameras.length == 0)
        {
            if (PlayState.instance.camGame != null) spr.cameras = [cast PlayState.instance.camGame];
        }
        // Ronda 38 (BUG-02, causa restante): con front=false el sprite se agregaba al grupo
        // "stage" (FlxSpriteGroup). FlxSpriteGroup.preAdd (HaxeFlixel 5.7) PISA sprite._cameras y
        // copia su scrollFactor -> setObjectCamera y setScrollFactor hechos ANTES de addLuaSprite
        // se perdían (parallax de stages Lua y sprites de HUD terminaban en camGame con scroll 1).
        // Psych real: insert(members.indexOf(getLowestCharacterGroup()), spr) en el estado.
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
            var lowest:Int = -1;
            for (g in [ps.gfGroup, ps.dadGroup, ps.boyfriendGroup])
            {
                if (g == null) continue;
                var gi = ps.members.indexOf(g);
                if (gi != -1 && (lowest == -1 || gi < lowest)) lowest = gi;
            }
            if (lowest != -1) ps.insert(lowest, cast spr); else ps.add(cast spr);
        }
        else ps.add(cast spr);

        // Ronda 54: eliminada la "corrección de posición" de sprites parcialmente fuera de cámara
        // (no existe en Psych; movía hasta 200px sprites de mods). Psych agrega el sprite tal cual.

        // TRACE DIAGNÓSTICO REAL — pedido explícito del usuario. Confirma
        // con certeza real TODO lo relevante del sprite recién agregado:
        // dimensiones (0x0 real confirmaría que la imagen nunca cargó),
        // posición, alpha (0 real lo haría invisible aunque todo lo demás
        // esté bien), visible, y el índice final real donde quedó
        // insertado (para confirmar si "front" realmente lo puso al tope).
        // Sesión 16: el DIAG original siempre miraba PlayState.instance.members,
        // pero cuando front=false y hay stage activo el sprite se inserta en
        // PlayState.instance.stage (ver arriba), no en members directamente -- por
        // eso el log real mostraba "índice final real=-1" incluso con la
        // inserción funcionando bien. Ahora se busca en el contenedor real donde
        // quedó el sprite (stage si aplica, si no members) para que el número
        // reportado sea real.
        #if debug
        var finalContainer:Dynamic = (!front && PlayState.instance.stage != null) ? PlayState.instance.stage : PlayState.instance;
        var finalIndex = finalContainer.members.indexOf(cast spr);
        trace('[HScriptManager DIAG] addLuaSpriteNow "$tag": width=${spr.width}, height=${spr.height}, x=${spr.x}, y=${spr.y}, alpha=${spr.alpha}, visible=${spr.visible}, front=$front, índice final real=$finalIndex de ${finalContainer.members.length} miembros (${!front && PlayState.instance.stage != null ? "stage" : "PlayState"}), cámaras=${spr.cameras}');
        #end
    }

    private function getStrum(note:Int):StrumNote
    {
        if (PlayState.instance == null) return null;
        // Antes hardcodeado a 4K (note<4 oponente, note-4 jugador, 8
        // índices totales) — desde que el motor soporta multikey (5K-9K),
        // esto debe usar el keyCount real de la canción actual. Mods
        // reales asignan índices de sobra "por si acaso" (ej. hasta 21,
        // pensado para más columnas de las que el chart actual usa) — con
        // el bound real, esos índices fuera de rango devuelven null de
        // forma segura en vez de leer basura de otro array.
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

    // -------------------------------------------------------
    //  setupInterp  — all engine APIs exposed to scripts
    // -------------------------------------------------------

    private function setupInterp(interp:Interp, scriptId:String):Void
    {
        registerAPI(function(name:String, value:Dynamic) interp.variables.set(name, value), scriptId, interp);
        // Variables globales reales predefinidas — interp.variables.set
        // real SÍ soporta valores directos correctamente (a diferencia
        // de LuaJIT/registerFunction), así que este camino nunca tuvo
        // el bug real confirmado en Lua — solo se reconecta la llamada
        // acá tras moverla fuera del bloque compartido de registerAPI.
        registerPredefinedGlobals(function(name, value) interp.variables.set(name, value), scriptId);
        _presetPsychHScript(interp);
    }

    /**
     * Ronda 55j: nombres del preset de HScript de Psych 0.7/1.0 que Chimera no exponía sin import
     * (Character, Note, Alphabet, CustomSubstate, ShaderFilter, ...), más add/insert/remove sobre
     * FlxG.state y customSubstate/customSubstateName. Solo se agregan si no existen ya.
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
            ["FileSystem", "sys.FileSystem"], ["File", "sys.io.File"] // Ronda 160: solo lectura (PsychShims)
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

    /**
     * Registra el catálogo completo de la API del engine (Conductor, personajes,
     * sonido, cámaras, sprites, tweens, shaders, etc.) usando un "set" genérico.
     * Se usa tanto para scripts HScript (.hx) como para scripts Lua reales
     * (.lua vía LuaJIT), garantizando que ambos tengan la misma API disponible.
     *
     * @param set función que registra un nombre -> valor/función en el runtime
     *            de destino (interp.variables.set para HScript, o
     *            rt.registerFunction/rt.setGlobal para LuaJIT real)
     * @param scriptId id del script que se está configurando
     * @param interp instancia de Interp si es HScript, o null si es LuaJIT puro
     *               (se usa solo para el caso especial de "import")
     */
    /**
     * Registra variables globales reales predefinidas (NO funciones) —
     * separado de registerAPI porque estas necesitan setGlobal() real
     * para Lua (LuaRuntime.setGlobal), no registerFunction (que solo
     * puede exponer funciones llamables, nunca valores directos
     * accesibles sin paréntesis). Ver comentario completo real en el
     * punto de llamada (loadLuaRuntime) sobre el bug confirmado.
     */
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
        // Ronda 55e: se llama por script Lua en cada onUpdate; el path solo cambia con la canción.
        if (curSongName != _predefSongName) { _predefSongName = curSongName; _predefSongPath = Song.formatToSongPath(curSongName); }
        setVar("songName", curSongName);
        setVar("songPath", _predefSongPath);
        setVar("loadedSongName", curSongName);
        setVar("loadedSongPath", _predefSongPath);
        setVar("bpm", Conductor.bpm);

        // Sesión 21: constantes reales de Psych para cancelar el
        // comportamiento por defecto desde un callback ("return Function_Stop").
        // Antes NO existían como variable/global real ni para Lua ni para
        // HScript -- un script que hiciera "return Function_Stop" (identificador
        // sin comillas, igual que en Psych real) devolvía nil/null en vez del
        // string real, así que ninguna comparación "ret == Function_Stop" podía
        // dar true jamás. setVar acá cubre AMBOS runtimes (rt.setGlobal para Lua,
        // interp.variables.set para HScript -- ver los 2 call sites reales de
        // registerPredefinedGlobals). Ver HScriptManager.callOnAllScriptsCancelable
        // y EventSystem.STOP/CONTINUE (mismos strings, ya usados ahí).
        setVar("Function_Stop", "Function_Stop");
        setVar("Function_Continue", "Function_Continue");
        setVar("Function_StopLua", "Function_StopLua");
        setVar("Function_StopHScript", "Function_StopHScript");
        setVar("Function_StopAll", "Function_StopAll");
    }

    private function registerAPI(set:(String, Dynamic)->Void, scriptId:String, ?interp:Interp):Void
    {
        // Core Flixel / engine classes
        set("FlxG",          FlxG);
        set("FlxSprite",      FlxSprite);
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
        // Bug real confirmado (auditoría Wii Funkim b-side, custom_events/
        // "Split Screen.hx"): scripts .hx reales de Psych usan
        // LuaUtils.getTweenEaseByString(...) etc. asumiendo que el import
        // real ("import psychlua.LuaUtils;") deja "LuaUtils" resuelto --
        // Chimera elimina esa línea de import antes de parsear (no rompe el
        // parseo) pero nunca dejaba "LuaUtils" resuelto a nada. Se expone
        // directo, mismo patrón que Paths/ClientPrefs de arriba.
        set("LuaUtils",       chimera.scripts.LuaUtils);
        set("PlayState",      PlayState);
        set("Math",           Math);
        set("Std",            Std);
        set("StringTools",    ScriptStringTools); // Ronda 88: funciones reales (contains/startsWith son inline en StringTools)
        set("Reflect",        Reflect);
        set("Type",           Type);

        // CRÍTICO: variables globales reales predefinidas de Psych —
        // confirmado con documentación oficial (shadowmario.github.io/
        // CRÍTICO: bug real definitivo confirmado con certeza
        // matemática — estas variables reales predefinidas (version,
        // scriptName, modFolder, buildTarget, Song Variables) se
        // registraban acá vía "set" (registerFunction real para Lua),
        // que SOLO puede exponer FUNCIONES, nunca valores directos como
        // variables globales reales accesibles sin paréntesis.
        // Confirmado con evidencia real exacta (follow_cam_shit.lua:
        // "version:find('0.7')", sintaxis de método de string real de
        // Lua, que requiere que version YA SEA el string en sí, no una
        // función que haya que llamar primero) — esto NUNCA pudo
        // funcionar para scripts .lua reales pese a estar "registrado".
        // La implementación real correcta ahora vive en
        // registerPredefinedGlobals(), llamada desde
        // syncLuaStateGlobals() (re-sincronizada en cada onUpdate real,
        // mismo patrón que bpm/curStep/etc.) — interp.variables.set()
        // para HScript real
        // sigue funcionando sin cambios (si soporta valores directos).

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

        // Conductor shortcuts (very common in Lua mods)
        var cond = chimera.backend.Conductor;
        set("Conductor",       cond);
        set("bpm",             cond.bpm);
        set("crochet",         cond.crochet);
        set("stepCrochet",     cond.stepCrochet);
        set("songPosition",    cond.songPosition);
        // Ronda 98: Psych FunkinLua set('scrollSpeed', PlayState.SONG.speed) (Pibby notetype Shifter.lua).
        if (PlayState.SONG != null && PlayState.SONG.speed != null) set("scrollSpeed", PlayState.SONG.speed);

        // PlayState shortcuts
        set("game", PlayState.instance);
        // Psych HScript: addBehindGF/BF/Dad(obj)
        set("addBehindGF",  function(obj:Dynamic) { try { if (PlayState.instance != null && Std.isOfType(obj, flixel.FlxBasic)) PlayState.instance.addBehindGF(cast obj); } catch(e:Dynamic) {} });
        set("addBehindBF",  function(obj:Dynamic) { try { if (PlayState.instance != null && Std.isOfType(obj, flixel.FlxBasic)) PlayState.instance.addBehindBF(cast obj); } catch(e:Dynamic) {} });
        set("addBehindDad", function(obj:Dynamic) { try { if (PlayState.instance != null && Std.isOfType(obj, flixel.FlxBasic)) PlayState.instance.addBehindDad(cast obj); } catch(e:Dynamic) {} });
        // Tabla global real vacía por defecto — bug real confirmado con
        // un mod real (SmoothHPBar.lua) que asume "settings" como
        // variable global directa (patrón de algún fork custom de
        // Psych, distinto al oficial real documentado que usa la
        // función getModSetting()). Exponerla vacía evita el crash real
        // ("attempt to index global 'settings' (a nil value)") sin
        // necesitar adivinar la estructura completa que cada fork
        // específico espera — los scripts que la consulten
        // (settings.VerticalBar, etc.) simplemente obtendrán nil en cada
        // campo real (comportamiento seguro: "false"/desactivado por
        // default), en vez de crashear directamente.
        set("settings", {});

        // Psych scripts pasan colores como Int, "FFFFFF", "0xFFFFFF" o "#FFFFFF" indistintamente
        function _parseColor(v:Dynamic):Int
        {
            if (v == null) return 0xFFFFFFFF;
            if (Std.isOfType(v, Int) || Std.isOfType(v, Float)) return Std.int(v);
            // Sesión 9: FlxColor.fromString devuelve null (no lanza) para hex sin prefijo ("FFFFFF",
            // "000000": el formato habitual de los scripts de Psych) y ese null se convertía en 0
            // (transparente) al devolver Int; el fallback hex de abajo nunca se alcanzaba.
            return colorFromStringPsych(Std.string(v));
        }

        // ===================== PSYCH ENGINE COMPATIBILITY =====================
        // Variables globales que los mods de Psych Engine leen directamente
        // (no como funciones), evaluadas al momento de ejecutar el script.
        // Configuración gráfica/pantalla, leída directamente por mods
        // (ej. "if not lowQuality then <efecto pesado> end"). Sin esto,
        // lowQuality era nil/falsy en Lua SIEMPRE, invirtiendo la
        // intención del mod: los efectos "pesados" que debían saltarse en
        // modo bajo rendimiento se ejecutaban siempre en su lugar.
        set("lowQuality",    ClientPrefs.lowQuality);
        // Ronda 39: globals de preferencias que Psych (FunkinLua.create) define para TODO script y
        // Chimera no exponía -> nil en Lua (ej. "if middlescroll then" nunca se cumplía).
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
            // Gap real confirmado: flashingLights (preferencia real de
            // accesibilidad ya existente en ClientPrefs.gameplaySettings)
            // nunca se exponía a Lua — scripts reales como Shaders.lua
            // la usan para atenuar efectos de bloom/flash intensos
            // ("flashingLights and X or 0"). Sin esto, siempre caía al
            // valor por default de Lua real (nil→false en el ternario),
            // ignorando la preferencia real del jugador.
            set("flashingLights", ClientPrefs.gameplaySettings.get("flashingLights"));
            set("ghostTap",   ClientPrefs.ghostTapping);
            // mustHitSection: leída por prácticamente todo mod de stage
            // que sigue a la cámara según quién está cantando ("if
            // mustHitSection == false then <seguir a dad> else <seguir a
            // boyfriend> end"). Faltaba por completo — sin ella, la
            // condición siempre comparaba contra nil y tomaba la rama
            // "else" indistintamente de quién cantara en realidad.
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

        // Debug
        set("debugPrint", function(msg:Dynamic) { trace('[HScript:$scriptId] ' + Std.string(msg)); });
        set("trace",      function(msg:Dynamic) { trace('[HScript:$scriptId] ' + Std.string(msg)); });

        // ===================== PROPERTY ACCESS =====================

        // Ronda 83: forma Leather/Voiid getProperty(objeto, propiedad) ("" = campo de PlayState). Psych: 2º arg Bool (allowMaps).
        set("getProperty", function(variable:String, ?leatherProp:Dynamic):Dynamic {
            try {
                if (leatherProp != null && Std.isOfType(leatherProp, String)) return _leatherGetProperty(scriptId, variable, leatherProp);
                return getContextual(scriptId, variable);
            } catch(e:Dynamic) { return null; }
        });
        // CRÍTICO: instanceArg real — confirmado con documentación
        // oficial de Psych Engine (patrón real muy usado: asignar
        // cámaras/objetos reales del motor vía setProperty, ej.
        // "setProperty('sprite.camera', instanceArg('camHUD'), false,
        // true)"). Formatea un string con un prefijo real reconocible;
        // setProperty (con allowInstances=true) lo detecta y resuelve a
        // la instancia real antes de asignarlo, en vez de asignar el
        // string literal.
        set("instanceArg", function(instanceName:String, ?classVar:String):String {
            return "___INSTANCE_ARG___" + instanceName + (classVar != null ? "|" + classVar : "");
        });
        set("setProperty", function(variable:String, value:Dynamic, ?allowMaps:Dynamic, ?allowInstances:Dynamic) {
            try {
                // Ronda 83: forma Leather/Voiid setProperty(objeto, propiedad, valor). Psych nunca pasa variable "" ni 3er arg no-Bool.
                // Ronda 84: en scripts detectados como Leather, 3 args siempre es la forma Leather (incl. valor Bool).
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
                // Ronda 33: ver comentario real completo en la variante api.set() (HScript) de
                // esta misma función -- mismo gap real confirmado contra ReflectionFunctions.hx
                // de Psych (getGroupStuff soporta rutas con puntos), mismo fix.
                var v = getNestedProperty(variable, members[index]);
                return isPrimitiveSafe(v) ? v : null;
            } catch(e:Dynamic) { return null; }
        });
        set("setPropertyFromGroup", function(groupName:String, index:Int, variable:String, value:Dynamic) {
            try {
                // Sesión 19: HUD nativo protegido -- ver PROTECTED_HUD_GROUPS.
                if (_isProtectedHudGroup(groupName) && _isBlockedHudFieldPath(variable))
                {
                    trace('[HScript:$scriptId] setPropertyFromGroup: bloqueado -- "$groupName[$index].$variable" es posición/escala protegida.');
                    return;
                }
                var group = Reflect.getProperty(PlayState.instance, groupName);
                if (group == null) return;
                var members:Dynamic = Std.isOfType(group, Array) ? group : Reflect.getProperty(group, "members");
                if (members == null || index < 0 || index >= members.length) return;
                // Ronda 33: mismo gap real que getPropertyFromGroup (ver comentario ahí) --
                // Psych real (LuaUtils.setGroupStuff) soporta rutas con puntos en "variable"
                // DIRECTO en setPropertyFromGroup. setNestedProperty ya existe (usada por
                // setPropertyFromGroupEx) y es compatible con un campo simple.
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
                // Sesión 19: HUD nativo protegido -- ver PROTECTED_HUD_GROUPS.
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

        // ===================== SOUND =====================

        set("playMusic", function(musicName:String, ?volume:Null<Float>, ?loop:Null<Bool>) {
            if (volume == null) volume = 1;
            if (loop   == null) loop   = false; // Ronda 54: Psych playMusic(sound, volume = 1, loop = false)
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

        // ===================== CHARACTER =====================

        set("characterPlayAnim", function(character:String, anim:String, ?force:Null<Bool>) {
            if (force == null) force = false;
            try { var c = getCharacter(character); if (c != null) c.playAnim(anim, force); } catch(e:Dynamic) {}
        });
        // Ronda 54: Psych -> nombre desconocido = boyfriend.
        set("characterDance",     function(character:String) {
            try { var c = _psychCharacter(character); if (c != null) c.dance(); } catch(e:Dynamic) {}
        });
        set("characterAddOffset", function(character:String, anim:String, x:Float, y:Float) {
            try { var c = getCharacter(character); if (c != null) c.addOffset(anim, x, y); } catch(e:Dynamic) {}
        });
        set("characterHasAnim",   function(character:String, anim:String):Bool {
            try { var c = getCharacter(character); return c != null && c.hasAnimation(anim); } catch(e:Dynamic) { return false; }
        });
        // Ronda 54: Psych devuelve/asigna la posición del GRUPO (dadGroup.x = posición del stage, sin
        // positionArray). En Chimera los grupos están en 0 y el personaje en coordenadas absolutas, así
        // que se emula: grupo = personaje - positionArray, y set mueve el grupo (incluye capas).
        set("getCharacterX",      function(character:String):Float {
            try {
                var c = _psychCharacter(character);
                if (c == null) return 0;
                var pa = c.positionArray;
                return c.x - ((pa != null && pa.length > 0) ? pa[0] : 0);
            } catch(e:Dynamic) { return 0; }
        });
        // Ronda 54: Psych devuelve/asigna la posición del GRUPO (dadGroup.x = posición del stage, sin
        // positionArray). En Chimera los grupos están en 0 y el personaje en coordenadas absolutas, así
        // que se emula: grupo = personaje - positionArray, y set mueve el grupo (incluye capas).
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

        // ===================== SCORE / GAMEPLAY =====================

        set("getScore",    function():Int { return PlayState.instance != null ? PlayState.instance.songScore : 0; });
        set("getMisses",   function():Int { return PlayState.instance != null ? PlayState.instance.songMisses : 0; });
        set("setHealth",   function(value:Float = 0) { if (PlayState.instance != null) PlayState.instance.targetHealth = value; });
        set("getHealth",   function():Float { return PlayState.instance != null ? PlayState.instance.targetHealth : 0; });
        set("addHealth",   function(value:Float = 0) { if (PlayState.instance != null) PlayState.instance.targetHealth += value; });
        set("addCombo",    function(value:Int = 0) { if (PlayState.instance != null) PlayState.instance.combo += value; });
        set("setCombo",    function(value:Int = 0) { if (PlayState.instance != null) PlayState.instance.combo = value; });
        set("getCombo",    function():Int { return PlayState.instance != null ? PlayState.instance.combo : 0; });
        // Ronda 54: Psych triggerEvent(name, arg1:Dynamic, arg2:Dynamic): los mods pasan números
        // (triggerEvent('Add Camera Zoom', 0.03, 0.03)); con parámetros String tipados el valor
        // podía llegar mal. Se convierte a texto como Psych (nil -> "").
        set("triggerEvent",function(name:String, ?v1:Dynamic, ?v2:Dynamic):Bool {
            if (PlayState.instance != null)
                PlayState.instance.triggerEvent(name, v1 == null ? "" : Std.string(v1), v2 == null ? "" : Std.string(v2));
            return true; // Psych 0.7.3 / 1.0.4
        });

        // ===================== CAMERAS =====================

        // Ronda 50: Psych real es cameraShake(camera, intensity, duration) -- Chimera tenia
        // duration e intensity INVERTIDOS en la firma (el cuerpo ya llamaba .shake(intensity,
        // duration) bien, pero el 2do argumento posicional real de un mod es la intensidad y
        // llegaba a la variable "duration" y viceversa). Con el orden real de Psych, cualquier
        // mod que llamara cameraShake(cam, 0.05, 0.5) (intensidad 0.05, 0.5s) shakeaba con
        // intensidad 0.5 durante solo 0.05s -- 10x mas fuerte y 10x mas corto de lo pedido.
        set("cameraShake", function(cam:String = "game", intensity:Float = 0.025, duration:Float = 0.05) {
            try { getCamera(cam).shake(intensity, duration); } catch(e:Dynamic) {}
        });
        set("cameraFlash", function(cam:String = "game", color:String = "white", duration:Float = 1, ?forced:Null<Bool>) {
            if (forced == null) forced = false;
            try { getCamera(cam).flash(colorFromStringPsych(color), duration, null, forced); } catch(e:Dynamic) {}
        });
        // Ronda 50: faltaba el 5to argumento real de Psych "fadeOut" (cameraFade(camera, color,
        // duration, forced, ?fadeOut=false)) -- se llamaba siempre con fadeOut=false hardcodeado,
        // asi que un mod que pide fadeOut=true (revelar la escena, fade DESDE el color) nunca lo
        // obtenia.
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

        // ===================== LUA SPRITES =====================

        set("luaSpriteMakeGraphic", function(tag:String, width:Int, height:Int, color:Dynamic) {
            // Genera un rectángulo sólido de color real en memoria, sin
            // necesitar ninguna imagen externa — función faltante
            // confirmada real por un test de estrés de la API completa
            // (PE063_AdvancedFunctionStress.lua), patrón real de Psych
            // usado junto a makeLuaSprite(tag, "", x, y) con imagen vacía.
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
            // "FF00AA" (sin # real) -> Int de color real
            try {
                var clean = StringTools.startsWith(hex, "#") ? hex.substr(1) : hex;
                return FlxColor.fromString("#" + clean);
            } catch(e:Dynamic) { return FlxColor.WHITE; }
        });
        set("getColorFromName", function(name:String):Int {
            // Nombres reales estándar de color ("red", "blue", "white",
            // etc.) — FlxColor.fromString ya los soporta directamente.
            try { return FlxColor.fromString(name); }
            catch(e:Dynamic) { return FlxColor.WHITE; }
        });
        set("isRunning", function(scriptPathOrId:String):Bool {
            // Confirma si un script real (por id sanitizado o ruta) está
            // actualmente activo — usado por mods reales para chequear
            // dependencias opcionales antes de intentar comunicarse con
            // otro script.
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
        set("makeLuaSprite", function(tag:String, image:String, x:Float = 0, y:Float = 0) {
            try {
                if (tag != null) tag = tag.replace('.', ''); // Psych
                var sprite = new FlxSprite(x, y);
                if (image != null && image.length > 0)
                {
                    var g = Paths.image(image, null, chimera.backend.ModContext.activeModDir);
                    if (g != null)
                    {
                        sprite.loadGraphic(g);
                        // Cache automático real — beneficia a CUALQUIER
                        // mod existente sin necesitar que llame
                        // precacheImage explícitamente. cacheGraphic()
                        // internamente incrementa el useCount real, así
                        // que llamarlo varias veces con el mismo gráfico
                        // (ej. 200 sprites 'splash' reales) es seguro y
                        // barato — no vuelve a subir la textura a GPU si
                        // ya está cacheada.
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
                if (tag != null) tag = tag.replace('.', ''); // Psych
                var sprite = new FlxSprite(x, y);
                // CRÍTICO: gap real confirmado con certeza matemática
                // contra el código fuente oficial de Psych Engine
                // (LuaUtils.loadFrames real) — antes solo probábamos
                // getSparrowAtlas, nunca getPackerAtlas (formato
                // TexturePacker real, ya implementado en Paths.hx pero
                // nunca conectado acá), y nunca aceptábamos el
                // parámetro real "spriteType" que Psych sí acepta para
                // elegir el formato de atlas explícitamente
                // ("packer"/"packeratlas"/"pac" vs el default sparrow).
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
                // TRACE DIAGNÓSTICO REAL — pedido explícito del usuario.
                // Confirma con certeza real si la imagen/atlas se
                // encontró (loadedVia="ninguno" real confirmaría que
                // Paths nunca encontró el archivo real), y las
                // dimensiones reales resultantes del sprite tras cargar.
                #if debug trace('[HScript DIAG] makeAnimatedLuaSprite "$tag" <- "$image": cargado vía $loadedVia, width=${sprite.width}, height=${sprite.height}, x=${sprite.x}, y=${sprite.y}, activeModDir real=${chimera.backend.ModContext.activeModDir}'); #end
            } catch(e:Dynamic) { trace('[HScript:$scriptId] makeAnimatedLuaSprite error: $e'); }
        });
        // CRÍTICO: gap real crítico confirmado con un mod real de
        // producción (Garcello, "nerves.lua" — animación especial de fin
        // de canción). Formato Adobe Animate/FlxAnimate (distinto real
        // de Sparrow), usado por stages/eventos reales que crean sus
        // propios personajes animados fuera del sistema estándar de
        // Character.hx (mismo patrón real confirmado por el usuario en
        // FNF Baddies). La librería flxanimate ya estaba en las
        // dependencias reales del proyecto (Project.xml), pero nunca se
        // había usado en código — sin esto, CUALQUIER mod real que use
        // este patrón (probablemente varios más allá de Garcello) fallaba
        // en silencio desde la primera línea.
        // =====================================================================
        // Ronda 76: API de modcharts Leather/Voiid Chronicles (voidmatt, rejVIP blockStuff/rejectedStage).
        // Fuente verificada: _notas/referencias/Voiid_V2_ModchartUtilities.hx (TheZoroForce240/Voiid-Chronicles-V2-Source).
        // "Actor" = sprite Lua (makeSprite) | personaje (boyfriend/dad/girlfriend|gf) | número = strumLineNotes[n] | campo de PlayState.
        // =====================================================================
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
        // Ronda 84: Leather v0.4.2 StrumNote.update fija angle = modAngle cada frame (setActorAngle sobre un strum queda anulado).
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
        // Ronda 83: resto de getters/setters de actor de Voiid ModchartUtilities (firmas y orden de args verificados).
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
        // Ronda 98: Leather Engine (voidmatt Boxing-Match boxingmatch.lua). Firma según uso real del mod:
        // playCharacterAnimation(char, anim, force) y setCharacterShouldDance(char, bool). Sin fuente
        // verificada en engine_reference: implementación mínima (playAnim / skipDance).
        set("playCharacterAnimation", function(character:String, anim:String, ?force:Bool = false) {
            try { var c = getCharacter(character); if (c != null && anim != null) c.playAnim(anim, force == true); }
            catch (e:Dynamic) { trace('[HScript:$scriptId] playCharacterAnimation error: $e'); }
        });
        // Ronda 112: modcharts de Voiid/Leather (Pibby FIGHT-BACK ambEX.lua mapVelChanges): tiempo en ms de un step,
        // respetando cambios de BPM. Sin esto createPost cortaba y todo el modchart quedaba sin datos (pos = nil).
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
                // Voiid: FlxTween.num con lerp manual; al terminar fija el valor final.
                FlxTween.num(0, 1, Math.max(time, 0.0001), {onComplete: function(_) { try Reflect.setProperty(a, prop, endVal) catch (e:Dynamic) {} }},
                    function(t:Float) { try Reflect.setProperty(a, prop, FlxMath.lerp(startVal, endVal, ease(t))) catch (e:Dynamic) {} });
            } catch (e:Dynamic) { trace('[HScript:$scriptId] tweenActorProperty error: $e'); }
        });
        function _voiidTween(id:Dynamic, values:Dynamic, time:Float, ease:Float->Float, onComplete:String)
        {
            var a:Dynamic = _voiidActor(id);
            if (a == null) return;
            var sid = scriptId;
            FlxTween.tween(a, values, Math.max(time, 0.0001), {ease: ease, onComplete: function(_) {
                if (onComplete != null && onComplete != "") try HScriptManager.instance.call(sid, onComplete, [Std.string(id)]) catch (e:Dynamic) {}
            }});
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
        // ---- notas renderizadas (PlayState.notes.members[id]) ----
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
                // Ronda 71: Psych (Paths.loadAnimateAtlas) busca en images/<ruta>/Animation.json. Antes se pasaba
                // la ruta sin "images/" -> FlxAnimate sin atlas -> Null Object Reference al dibujar (crash en el
                // final de Nerves, Garcello). Sin atlas válido se crea un sprite vacío en vez de un FlxAnimate roto.
                var modDir = chimera.backend.ModContext.activeModDir;
                var fullPath:String = null;
                for (cand in [Paths.modFolderPath('images/' + atlasPath, modDir), Paths.modFolderPath(atlasPath, modDir), 'assets/images/' + atlasPath, 'assets/shared/images/' + atlasPath])
                {
                    if (cand != null && FileSystem.exists(cand + '/Animation.json')) { fullPath = cand; break; }
                }
                if (PlayState.instance == null) return;
                if (fullPath == null)
                {
                    trace('[HScript:$scriptId] makeFlxAnimateSprite: atlas no encontrado "images/$atlasPath/Animation.json" (sprite vacío)');
                    var empty = new FlxSprite(x, y);
                    empty.makeGraphic(1, 1, 0x00000000);
                    PlayState.instance.addLuaSprite(tag, empty);
                    return;
                }
                // flxanimate 4.0.0 loadAtlas usa openfl.Assets.exists (no ve mods/ -> "Animation file not found" y
                // sprite sin datos -> crash al dibujar). Se lee el atlas con sys y se pasa por loadSeparateAtlas.
                var sprite = _loadAnimateAtlasSys(x, y, fullPath);
                if (sprite == null)
                {
                    var empty = new FlxSprite(x, y);
                    empty.makeGraphic(1, 1, 0x00000000);
                    PlayState.instance.addLuaSprite(tag, empty);
                    return;
                }
                sprite.antialiasing = ClientPrefs.globalAntialiasing;
                PlayState.instance.addLuaSprite(tag, cast sprite);
            } catch(e:Dynamic) { trace('[HScript:$scriptId] makeFlxAnimateSprite error: $e'); }
        });
        set("addAnimationBySymbol", function(tag:String, animName:String, symbolName:String, fps:Int = 24, loop:Bool = false) {
            try {
                var spr = _getSpr(tag);
                if (spr != null && Std.isOfType(spr, flxanimate.FlxAnimate))
                {
                    var anim:flxanimate.FlxAnimate = cast spr;
                    anim.anim.addBySymbol(animName, symbolName, fps, loop);
                }
            } catch(e:Dynamic) { trace('[HScript:$scriptId] addAnimationBySymbol error: $e'); }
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
                if (spr.animation.getByName(name) == null)
                {
                    var realPrefix = _resolveActualPrefixForSprite(spr, prefix);
                    // Ronda 50: orden por número final (evita "Could not parse frame number" con 'X!!0000' / 'X idle0000')
                    if (!chimera.objects.Character.addByPrefixSorted(spr, name, realPrefix != null ? realPrefix : prefix, fps, loop))
                        spr.animation.addByPrefix(name, realPrefix != null ? realPrefix : prefix, fps, loop);
                }
                // CRÍTICO: comportamiento real confirmado con certeza
                // matemática contra el código fuente oficial de Psych
                // Engine (FunkinLua.hx real) — reproduce
                // AUTOMÁTICAMENTE la animación recién agregada si el
                // sprite no tiene ninguna activa todavía. Mods reales
                // pueden depender de esto (sin llamar playAnim
                // explícito después), causando animaciones "invisibles"
                // pese a agregarse correctamente en nuestro motor
                // anterior (sin este paso).
                if (spr.animation.curAnim == null) { spr.animation.play(name, true); _applyLuaAnimOffset(tag, spr, name); }
                return true;
            } catch(e:Dynamic) { return false; }
        });
        // Alias real: algunos mods (variantes de Psych/Codename distintas)
        // usan este nombre en vez de addAnimationByPrefix — misma función.
        set("luaSpriteAddAnimationByPrefix", function(tag:String, name:String, prefix:String, fps:Int = 24, loop:Bool = true):Bool {
            try {
                var spr = _getSpr(tag);
                if (spr == null || spr.animation == null) return false;
                if (spr.animation.getByName(name) == null)
                {
                    var realPrefix = _resolveActualPrefixForSprite(spr, prefix);
                    // Ronda 50: orden por número final (evita "Could not parse frame number" con 'X!!0000' / 'X idle0000')
                    if (!chimera.objects.Character.addByPrefixSorted(spr, name, realPrefix != null ? realPrefix : prefix, fps, loop))
                        spr.animation.addByPrefix(name, realPrefix != null ? realPrefix : prefix, fps, loop);
                }
                if (spr.animation.curAnim == null) { spr.animation.play(name, true); _applyLuaAnimOffset(tag, spr, name); }
                return true;
            } catch(e:Dynamic) { return false; }
        });
        // Sesión 9: loop default = false, igual que Psych (LuaUtils.addAnimByIndices:
        // "loop:Bool = false"; en Psych <=0.6 siempre false). Antes era true, así que
        // toda animación agregada por índices sin loop explícito repetía indefinidamente.
        set("addAnimationByIndices", function(tag:String, name:String, prefix:String, indices:Dynamic, fps:Int = 24, loop:Bool = false):Bool {
            try {
                var spr = _getSpr(tag);
                if (spr == null || spr.animation == null) return false;
                // CRÍTICO: tolerancia real confirmada contra el código
                // fuente oficial de Psych Engine (LuaUtils.addAnimByIndices
                // real) — indices puede llegar como string CSV real
                // ("0,1,2"), no solo como array real ya construido.
                // Ronda 53: indices nil -> [0] (Psych); tabla Lua (Array<Dynamic> de Float) se
                // convierte a Int en vez de cast directo a Array<Int>.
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
            // Ronda 53: firma de Psych playAnim(obj, name, forced=false, reverse=false, startFrame=0).
            // Antes el 4º arg era startFrame (reverse ignorado). Compat firma vieja: 4º numérico
            // sin 5º -> startFrame.
            var forced:Bool = (forcedArg == true);
            var reverse:Bool = (reverseArg == true);
            var startFrame:Int = 0;
            if (startFrameArg != null) startFrame = _dynToInt(startFrameArg);
            else if (reverseArg != null && !Std.isOfType(reverseArg, Bool)) { startFrame = _dynToInt(reverseArg); reverse = false; }
            try {
                // CRÍTICO: bug real definitivo confirmado con evidencia
                // directa (note types custom reales, ej. SwordRiv.lua:
                // "playAnim('boyfriend', 'dodgeUP', true)") — antes solo
                // se resolvía vía _getSpr (sprites Lua registrados),
                // NUNCA nombres de personaje reales (boyfriend/dad/gf).
                // Cualquier note type custom que dispare una animación
                // especial en el personaje (no solo sing/idle estándar)
                // fallaba en silencio. Se prueba primero como personaje
                // real conocido, con la MISMA tolerancia de
                // normalización ya confirmada en Character.playAnim()
                // (findRegisteredAnimNormalized) — necesaria porque
                // estas animaciones especiales reales (dodgeUP, hurt,
                // etc.) tienen mucho más margen real de error tipográfico
                // que idle/singX (siempre llamadas con el nombre exacto
                // interno).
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
                // Fallback real: sprite Lua genérico, para
                // makeLuaSprite/makeAnimatedLuaSprite/etc. — con la
                // misma tolerancia real de disparo ya validada en
                // Character.playAnim (gap real crítico confirmado:
                // sprites dinámicos de note types custom, patrón
                // "echo", no tenían ninguna tolerancia antes).
                var spr = _getSpr(tag);
                if (spr == null) return false;
                if (Std.isOfType(spr, chimera.objects.Character))
                {
                    (cast spr : chimera.objects.Character).playAnim(name, forced, reverse, startFrame);
                    return true;
                }
                // Ronda 71: Psych playAnim sobre ModchartAnimateSprite -> anim.play (atlas de Animate), no animation.
                if (Std.isOfType(spr, flxanimate.FlxAnimate))
                {
                    var fa:flxanimate.FlxAnimate = cast spr;
                    if (fa.anim == null) return false;
                    fa.anim.play(name, forced, reverse, startFrame); // flxanimate 4.0.0 FlxAnim.play(Name, Force, Reverse, Frame)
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
            try { if (PlayState.instance != null) PlayState.instance.removeLuaSprite(tag); } catch(e:Dynamic) {}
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
            // Ronda 54: Psych LuaUtils.blendModeFromString (sin importar mayúsculas: 'ADD', 'Add').
            try { var spr = _getSpr(tag); if (spr != null) spr.blend = _blendFromString(blend); } catch(e:Dynamic) {}
        });
        set("setScrollFactor",   function(tag:String, scrollX:Float, ?scrollY:Null<Float>) {
            try {
                var spr = _getSpr(tag);
                if (spr != null) { if (scrollY == null) scrollY = scrollX; spr.scrollFactor.set(scrollX, scrollY); }
            } catch(e:Dynamic) {}
        });
        set("scaleObject",        function(tag:String, x:Float, y:Float) {
            // Sesión 19: HUD nativo protegido -- ver PROTECTED_HUD_TAGS.
            if (_isProtectedHudTag(tag))
            {
                trace('[HScript:$scriptId] scaleObject: bloqueado -- "$tag" tiene escala protegida.');
                return;
            }
            // CRÍTICO: sin updateHitbox() después de escalar, Flixel dejaba
            // el origin/hitbox del sprite calculado con las dimensiones
            // SIN escalar — documentado oficialmente: "The hitbox is not
            // automatically adjusted, use updateHitbox() for that". Con
            // escalados NO uniformes (distinto valor por eje X/Y, patrón
            // real usado por NY-Nigth.lua: scaleObject('NY', 0.65, 0.55)),
            // esto puede dejar el punto de referencia visual desalineado
            // respecto al centro real esperado del sprite ya escalado —
            // causa real probable del fondo "chueco" reportado.
            try { var spr = _getSpr(tag); if (spr != null) { spr.scale.set(x, y); spr.updateHitbox(); } } catch(e:Dynamic) {}
        });
        // Ronda 38: Psych real (1.0) -- resuelve cualquier FlxBasic (grupos como strumLineNotes
        // incluidos), remove(obj, true) sin dejar huecos null, grupo opcional. Antes: solo
        // FlxSprite (getObjectOrder('strumLineNotes') daba -1), remove() sin splice dejaba nulls, y
        // un sprite Lua agregado con addLuaSprite(tag,false) vive en el grupo "stage": no se sacaba
        // de ahí -> quedaba DUPLICADO (dibujado y actualizado dos veces).
        set("setObjectOrder",     function(tag:String, order:Int, ?group:String) {
            try {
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
                // Ronda 79: índice estilo Psych (+ objetos internos de Chimera al principio de members).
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
                // Ronda 79: índice estilo Psych (sin los objetos internos de Chimera del principio).
                if (idx >= 0) idx = Std.int(Math.max(0, idx - ps.psychOrderOffset()));
                return idx;
            } catch(e:Dynamic) { return -1; }
        });
        set("setObjectCamera",    function(tag:String, camera:String) {
            try { var spr = _getSpr(tag); if (spr != null) spr.cameras = [getCamera(camera)]; } catch(e:Dynamic) {}
        });
        set("getObjectCamera", function(tag:String):String {
            // Función real faltante, agregada para diagnóstico real:
            // confirma con certeza a cuál de las 3 cámaras reales
            // (game/hud/other) está asignado un sprite Lua específico en
            // este momento, comparando la referencia real del objeto
            // (no solo asumiendo según el código que "debería" estar).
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
            // Ronda 54: Psych screenCenter(obj, pos='xy'): 'x' / 'y' centran solo ese eje (antes siempre XY).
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
            // Ronda 54: Psych LuaUtils.blendModeFromString (sin importar mayúsculas: 'ADD', 'Add').
            try { var spr = _getSpr(tag); if (spr != null) spr.blend = _blendFromString(blend); } catch(e:Dynamic) {}
        });
        set("makeGraphic",        function(tag:String, ?w:Null<Int>, ?h:Null<Int>, ?color:Dynamic) {
            try {
                var gw:Int = (w == null) ? 256 : w;
                var gh:Int = (h == null) ? 256 : h;
                var gc:Int = color == null ? FlxColor.WHITE : _parseColor(color);
                // Sesión 9: Psych (FunkinLua.makeGraphic) opera sobre el sprite YA
                // creado con makeLuaSprite(tag, nil, x, y) — conserva su posición,
                // escala, alpha y scrollFactor. Antes siempre creaba un sprite nuevo
                // en (0,0) y reemplazaba al existente, perdiendo esas propiedades.
                var existing:FlxSprite = (PlayState.instance != null) ? PlayState.instance.getLuaSprite(tag) : null;
                // Psych: getObjectDirectly -> también objetos del juego / rutas con puntos.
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

        // ===================== TEXTOS LUA =====================
        set("makeLuaText", function(tag:String, text:String, width:Float = 0, x:Float = 0, y:Float = 0) {
            try {
                if (tag != null) tag = tag.replace('.', ''); // Psych
                // Ronda 103: reutiliza un FlxText del pool (ver PlayState.takePooledLuaText) con estado de fábrica.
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
                // Psych real (TextFunctions.makeLuaText): CENTER + borde OUTLINE negro 2px,
                // scrollFactor 0 y camHUD por default.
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
        // Ronda 54: Psych addLuaText(tag) agrega SIEMPRE al frente (getTargetInstance().add). Con
        // front=false el texto quedaba detrás de los personajes si el mod lo pasaba a camGame.
        set("addLuaText", function(tag:String, front:Bool = true) {
            try { if (PlayState.instance != null) HScriptManager.instance.addLuaSpriteNow(tag, front); } catch(e:Dynamic) {}
        });
        set("setTextString", function(tag:String, text:Dynamic) {
            // Ronda 104: Psych acepta números (ARMJK.lua: setTextString('hitsText', hitsNeeded)).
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
        // Portado de TextFunctions.hx (Psych Engine) — setters/getters que
        // faltaban en la implementación original de Chimera.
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
                // Psych real (TextFunctions + CoolUtil.setTextBorderFromString): size <= 0 quita el
                // borde (NONE) aunque se pase un estilo -- patrón común setTextBorder(tag, 0, color).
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

        // ===================== SAVE DATA / ARCHIVOS / INPUT GENÉRICO =====================
        // Portado de ExtraFunctions.hx (Psych Engine) — sistema de guardado
        // persistente por mod, gestión de archivos, y helpers de input que
        // no existían en absoluto en la implementación original de Chimera.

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

        // ── Archivos ──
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
        // Ronda 44: firma de Psych (path, ?ignoreModFolders, ?absolute). Antes el 2do argumento se
        // tomaba como "absolute": deleteFile(path, true) (ignoreModFolders) borraba una ruta relativa
        // al ejecutable en vez de la del mod.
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

        // ── Input genérico por nombre (gamepad — el equivalente de teclado
        // ya existe más abajo con FlxKey.fromString, más robusto) ──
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

        // ── Randomización con exclusiones (útil para variar animaciones/eventos sin repetir el último resultado) ──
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

        // ===================== UTILIDADES LUA =====================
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

        // ===================== TWEENS =====================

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

        // Causa real confirmada de crashes "does not have the property X"
        // que aparecían en frames POSTERIORES a la llamada de doTween*,
        // fuera de cualquier try/catch nuestro: si _resolveTweenTarget
        // devuelve un objeto no-null pero que NO tiene el campo real que
        // se va a animar (ej. un mod pide animar 'healthBarBG.alpha' pero
        // ese nombre no coincide con ningún campo público real de
        // PlayState, y getNestedProperty terminó resolviendo algo
        // inesperado), FlxTween.tween() crea el tween sin error
        // inmediato, pero explota en su propio update() interno más
        // adelante — un error que ningún try/catch alrededor de la
        // CREACIÓN del tween puede atrapar, porque ocurre después, en
        // código de Flixel que nosotros no controlamos directamente.
        // Se valida acá que el campo realmente exista antes de crear
        // cualquier tween.
        function hasRealField(obj:Dynamic, field:String):Bool
        {
            if (obj == null) return false;
            try { Reflect.getProperty(obj, field); return true; }
            catch (e:Dynamic) { return false; }
        }


        // Note tweens (strum notes)
        // Psych-style: mueve el strum en X/Y y rota simultáneamente según ángulo de dirección
        // Psych-style: desliza todo el HUD (barra de vida, iconos, contadores) lateral/vertical
        // Nota: si el engine no tiene un grupo HUD unificado, esto es un no-op seguro.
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
                if (grp != null) FlxTween.tween(grp, {y: toY}, duration, {ease: _buildEase(ease)});
            } catch(e:Dynamic) {}
        });
        // Get strum position helpers
        set("getStrumX",    function(note:Int):Float { try { var s = getStrum(note); return s != null ? s.x : 0; } catch(e:Dynamic) { return 0; } });
        set("getStrumY",    function(note:Int):Float { try { var s = getStrum(note); return s != null ? s.y : 0; } catch(e:Dynamic) { return 0; } });
        set("setStrumX",    function(note:Int, x:Float) { try { var s = getStrum(note); if (s != null) s.x = x; } catch(e:Dynamic) {} });
        set("setStrumY",    function(note:Int, y:Float) { try { var s = getStrum(note); if (s != null) s.y = y; } catch(e:Dynamic) {} });
        set("setStrumAlpha",function(note:Int, a:Float) { try { var s = getStrum(note); if (s != null) s.alpha = a; } catch(e:Dynamic) {} });
        set("setStrumAngle",function(note:Int, a:Float) { try { var s = getStrum(note); if (s != null) s.angle = a; } catch(e:Dynamic) {} });

        // ===================== SHADERS =====================

        // ── setShadersEnabled ──
        // CRÍTICO: setHealthBarColors real — gap confirmado con
        // evidencia directa real (hud.lua). Reutiliza createFilledBar
        // ya existente y el parseo de color hex real de doTweenColor.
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
            ShaderManager.instance.shadersEnabled = enabled;
        });

        // NOTA real: initLuaShader/setShaderFloat/setShaderInt/
        // setShaderBool/setShaderFloatArray/removeSpriteShader/
        // applyShaderToCamera/removeShaderFromCamera ya se registran
        // más arriba en esta misma función (con todas las correcciones
        // reales de sesiones anteriores: tolerancia de tipo string/
        // número, resolución por objeto según API oficial de Psych,
        // auto-escalado a pantalla completa). Se quitaron los
        // duplicados reales que vivían acá — confirmado como bug real
        // de arquitectura: al estar en la MISMA función registerAPI,
        // estas versiones tardías (más simples, sin las correcciones)
        // sobrescribían silenciosamente a las correctas, dejando TODAS
        // esas correcciones reales sin efecto alguno en producción.
        set("getShaderFloat", function(shaderName:String, prop:String):Float {
            try {
                var s = ShaderManager.instance.getShader(shaderName);
                if (s == null) return 0;
                var field = Reflect.field(s.data, prop);
                if (field != null && Reflect.hasField(field, "value")) return cast(Reflect.getProperty(s.data, prop).value[0], Float);
            } catch(e:Dynamic) {}
            return 0;
        });
        // Getters faltantes de shader (portados de ShaderFunctions.hx de
        // Psych) — antes solo existía el setter y getShaderFloat.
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

        // ── setActorShader / resetActorShader (nombres de Psych Engine) ──
        set("setActorShader", function(tag:String, shaderName:String) {
            try {
                var spr = _getSpr(tag);
                if (spr != null) ShaderManager.instance.applyShaderToSprite(shaderName, spr);
            } catch(e:Dynamic) { trace('[HScript:$scriptId] setActorShader error: $e'); }
        });
        set("resetActorShader", function(tag:String) {
            try { var spr = _getSpr(tag); if (spr != null) spr.shader = null; } catch(e:Dynamic) {}
        });

        // ── setCameraShader / removeCameraShader (aliases únicos) ──
        set("setCameraShader", function(?camName:Null<String>, shaderName:String) {
            if (camName == null) camName = "game";
            ShaderManager.instance.applyShaderToCamera(shaderName, getCamera(camName), false);
        });
        set("removeCameraShader", function(?camName:Null<String>, shaderName:String) {
            if (camName == null) camName = "game";
            ShaderManager.instance.removeShaderFromCamera(shaderName, getCamera(camName));
        });

        // ── Ronda 55x: API de shaders de Voiid Chronicles / VS Matt ──
        // initShader(nombre, ClaseEffect) / setShaderProperty(nombre, prop, valor) /
        // tweenShaderProperty(nombre, prop, valor, tiempo, ease = "linear", ?inicio). La cámara/actor se asigna con
        // setCameraShader/setActorShader (ya existentes, resuelven la instancia por nombre). Sin .frag en el mod ->
        // no-op silencioso (antes: "attempt to call nil" cortaba el resto del callback, p.ej. onCreatePost).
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

        // ── loadShader (alias para initLuaShader) ──
        set("loadShader", function(name:String):Bool {
            return ShaderManager.instance.initLuaShader(name);
        });

        // ── updateShader / reapplyShader ──
        set("updateShader", function(?name:Null<String>) {
            try { if (PlayState.instance != null) PlayState.instance.reapplyGameShader(); } catch(e:Dynamic) {}
        });
        set("reapplyShader", function() {
            try { if (PlayState.instance != null) PlayState.instance.reapplyGameShader(); } catch(e:Dynamic) {}
        });

        // ===================== PRECACHE =====================

        // Sistema real de calidad adaptativa — expone el nivel de
        // rendimiento real actual a cualquier script real, para que
        // stages con muchas partículas (ej. NY-Nigth.lua, 300+ sprites
        // reciclados) o efectos costosos puedan reducir su propio costo
        // real dinámicamente cuando el framerate cae de forma sostenida,
        // sin necesitar implementar su propia detección de rendimiento.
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
        // Ronda 55x: precacheAnimatedSprite(imagen) del engine Voiid (1VOIID PreLoad.lua). No existía: el error cortaba
        // onCreate y se perdían los addCharacterToList siguientes (tirón al cambiar de personaje). Precarga atlas + gráfico.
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
        // getSoundTime(tag): con tag vacío/"" devuelve el tiempo real de
        // reproducción del instrumental principal (patrón real de Psych),
        // usado por mods que auto-corrigen drift de sincronización entre
        // el audio y el Conductor.
        // close(?stopScript): patrón real de Psych — un stage/script llama
        // close(true) al final de su propio onCreate() cuando no necesita
        // lógica continua (solo montar el fondo una vez), para dejar de
        // recibir onUpdate/onBeatHit y ahorrar el costo de llamarlo cada
        // frame. Diferido con FlxTimer(0) porque no es seguro destruir el
        // intérprete/runtime del script MIENTRAS ese mismo script sigue
        // ejecutándose en la pila de llamada actual (onCreate en curso).
        set("close", function(?stopScript:Bool = true) {
            if (!stopScript) return;
            // currentLuaScriptId (no scriptId capturado): la API Lua es
            // compartida entre todos los scripts (buildSharedLuaApi), así
            // que scriptId capturado en el closure sería siempre el id
            // fijo del registro compartido, no el script real que llamó a
            // close() — currentLuaScriptId se resuelve en tiempo real.
            var idToClose = (currentLuaScriptId != null) ? currentLuaScriptId : scriptId;
            new flixel.util.FlxTimer().start(0, function(_) {
                try { HScriptManager.instance.unloadScript(idToClose); }
                catch(e:Dynamic) {}
            });
        });
        // addCharacterToList(charName, role): en Psych real pre-registra un
        // personaje para poder cambiarlo con "Change Character" sin hitch.
        // Nuestro Change Character ya carga el personaje al vuelo
        // (Character.loadCharacter), así que esto no es estrictamente
        // necesario para que funcione — pero se implementa igual como
        // precarga real del atlas, para evitar el frame-drop de cargar el
        // spritesheet la primera vez que el mod cambia de personaje.
        // addCharacterToList", ...
        // runHaxeCode/runHaxeFunction/addHaxeLibrary: el bloque de código
        // Haxe embebido que runHaxeCode normalmente ejecutaría se recorta
        // del script antes de cargarlo (ver stripRunHaxeCodeBlocks) — así
        // que cualquier función que ese bloque pretendía registrar (ej.
        // "trailTick") nunca llega a existir. Estas 3 funciones quedan
        // como no-ops seguros para que llamadas posteriores del mismo
        // script no fallen con "función indefinida" en tiempo de
        // ejecución; simplemente no hacen nada.
        set("runHaxeCode", function(?code:String) {
            // CRÍTICO: patrón real confirmado en mods avanzados de
            // producción (Stage Change Manager.lua) — código generado
            // DINÁMICAMENTE en runtime (no recortado por el
            // preprocesador estático, que solo actúa sobre el código
            // fuente fijo del .lua) SÍ llega completo acá. Se reconoce
            // el patrón real específico "game.setOnLuas(a, b)" (los 2
            // argumentos reales siempre vienen de getVar(...)[0]/[1] en
            // este patrón real conocido) y se redirige a la
            // implementación real nativa — antes esto era un no-op
            // total, dejando variables reales compartidas (ej.
            // "stageOffsets") siempre en nil, causando errores reales en
            // cascada dentro del script ("attempt to index a nil value")
            // que podían escalar a comportamiento indefinido/crash real.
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
            // Redirección conocida: el bloque runHaxeCode real de un mod de
            // trail (rastro de post-imágenes) fue transcripto 1:1 a Haxe
            // nativo en chimera.scripts.FixRHC — estas 4 llamadas se
            // reconocen por firma exacta (mismo nombre y cantidad de
            // argumentos que el bloque original registraba) y se
            // redirigen ahí, sin que el mod necesite cambiar una sola
            // línea de su script Lua.
            var handled = _tryFixRHC(funcName, args);
            if (handled) return null;

            trace('[HScript:$scriptId] runHaxeFunction("$funcName"): sin efecto — el bloque runHaxeCode que la hubiera definido fue recortado al cargar el script (no soportado por este engine, salvo los casos conocidos ya redirigidos a FixRHC).');
            return null;
        });
        // Ronda 55j: Psych addHaxeLibrary(libName, libPackage): importa la clase al intérprete de runHaxeCode
        // del script Lua (o al propio .hx). Antes no hacía nada.
        set("addHaxeLibrary", function(libName:String, ?libPackage:String) {
            try {
                if (libName == null || libName.length == 0) return;
                var full = (libPackage != null && libPackage.length > 0) ? libPackage + "." + libName : libName;
                var v:Dynamic = _psychShimFor(full); // Ronda 178: shims (vlc.MP4Handler...) también acá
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
        });

        // ===================== TRAIL DE PERSONAJE =====================
        // Expone el sistema nativo CharacterTrail (rastro de post-imágenes
        // sincronizado con la animación) al scripting. Antes no existía
        // ningún acceso desde Lua/HScript — mods que lo necesitaban
        // recurrían a runHaxeCode reimplementando el mismo concepto desde
        // cero en Haxe embebido, algo que este engine no soporta (no hay
        // compilador/eval de Haxe en runtime). Con esto, ese patrón de mod
        // puede usar el trail nativo real en su lugar.
        set("setTrailEnabled", function(role:String, enabled:Bool) {
            try {
                var t = _getTrailByRole(role);
                if (t != null) t.setEnabled(enabled);
            } catch(e:Dynamic) {}
        });
        set("setTrailConfig", function(role:String, alpha:Float = 0.27, life:Float = 0.2, delay:Float = 0.05) {
            try {
                var t = _getTrailByRole(role);
                if (t != null) { t.alpha = alpha; t.life = life; t.delay = delay; }
            } catch(e:Dynamic) {}
        });
        set("clearTrail", function(role:String) {
            try {
                var t = _getTrailByRole(role);
                if (t != null) t.clear();
            } catch(e:Dynamic) {}
        });

        // ===================== TEXT / HUD =====================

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

        // ===================== VIDEO CUTSCENES =====================

        // startVideo(name, forMidSong, canSkip, loop, playOnLoad) — API real
        // de Psych Engine (gap #4 de 6.11/6.12, confirmado en Bob&Bosip
        // script.lua x3 y Sarvente/Repented dialogue.lua). Firma real
        // verificada contra shadowmario.github.io/psychengine.lua y el
        // código fuente real de PlayState.hx (ShadowMario/FNF-PsychEngine).
        // Implementación real en PlayState.startVideo (VideoSprite.hx, ya
        // completo, ver 6.6) — acá solo se delega.
        // Ronda 54: orden de argumentos de la API LUA de Psych 1.0.4:
        // startVideo(videoFile, canSkip = true, forMidSong = false, shouldLoop = false, playOnLoad = true).
        // Antes estaba en el orden de PlayState.startVideo (forMidSong, canSkip): startVideo('x', false)
        // (no saltable) quedaba saltable y startVideo('x', true, true) invertía ambos flags.
        // 0.7.3 solo recibe videoFile (los defaults coinciden). Devuelve true como Psych.
        set("startVideo", function(name:String, ?canSkip:Dynamic, ?forMidSong:Dynamic, ?loop:Dynamic, ?playOnLoad:Dynamic):Bool {
            try {
                if (PlayState.instance == null) return false;
                PlayState.instance.startVideo(name, forMidSong == true, canSkip != false, loop == true, playOnLoad != false);
                return true;
            } catch(e:Dynamic) { trace('[HScriptManager] Error en startVideo("$name"): $e'); }
            return false;
        });

        // markCutsceneSeen() -- gap real "seenCutscene" (6.11, Bob&Bosip
        // script.lua x3). Funcion real que el propio script puede llamar
        // para marcar como vista la cutscene de la cancion actual (ademas
        // de marcarse automaticamente al terminar/saltear una cutscene real
        // de startVideo con forMidSong=false, ver PlayState.
        // finishVideoCutscene) -- expuesta tambien manual por si el mod
        // necesita marcarla en un punto distinto (ej. tras el dialogo
        // completo, no solo tras el video). Idempotente, sin argumentos.
        set("markCutsceneSeen", function() {
            try {
                PlayState.seenCutscene = true; // Ronda 178: de sesión, como Psych (antes se guardaba para siempre)
            } catch(e:Dynamic) { trace('[HScriptManager] Error en markCutsceneSeen(): $e'); }
        });

        // ===================== TIMERS =====================

        set("createTimer", function(duration:Float, onComplete:Dynamic, ?loops:Null<Int>) {
            if (loops == null) loops = 1;
            try {
                var t = new FlxTimer();
                t.start(duration, function(_) { if (onComplete != null) Reflect.callMethod(null, onComplete, []); }, loops);
            } catch(e:Dynamic) {}
        });
        set("runTimer", function(tag:String, durationRaw:Dynamic, loopsRaw:Dynamic = 1) {
            try {
                // CRÍTICO: tolerancia real — muchos scripts de mods reales
                // (confirmado con Image Flash.lua, que usa su propia
                // función split casera y nunca convierte el resultado a
                // número) pasan duration/loops como STRING en vez de
                // número real. Antes, con el parámetro tipado
                // estrictamente Float/Int, esto fallaba en silencio o
                // lanzaba una excepción de tipo real, dejando el timer
                // sin dispararse NUNCA — y por lo tanto, cualquier sprite
                // que dependiera de ese timer para destruirse (patrón
                // real muy común: crear sprite → runTimer → onTimerCompleted
                // → removeLuaSprite) quedaba visible en pantalla para
                // siempre.
                var duration:Float = Std.isOfType(durationRaw, String) ? Std.parseFloat(cast durationRaw) : cast durationRaw;
                if (Math.isNaN(duration)) duration = 0;
                var parsedLoops:Null<Int> = Std.isOfType(loopsRaw, String) ? Std.parseInt(cast loopsRaw) : cast loopsRaw;
                var loops:Int = (parsedLoops == null) ? 1 : parsedLoops;
                // CRÍTICO: se captura currentLuaScriptId AHORA (en el
                // momento real de la llamada a runTimer), no se usa el
                // "scriptId" fijo del closure — bug real y transversal
                // confirmado con certeza absoluta: el "scriptId" de este
                // closure quedaba fijo en "__lua_shared__" para SIEMPRE
                // (por diseño documentado del propio código: la API
                // compartida se registra una sola vez con ese id fijo),
                // así que onTimerCompleted SIEMPRE se llamaba con
                // scriptId="__lua_shared__" — un id que NUNCA existe como
                // script real registrado (ni en luaRuntimes ni en
                // scripts), haciendo que call() retornara null en
                // silencio total, sin ningún error, para CUALQUIER script
                // Lua de CUALQUIER mod que usara runTimer. Confirmado
                // real con un log de diagnóstico: NY-Nigth.lua armaba
                // sus 32 timers reales correctamente, pero
                // onTimerCompleted NUNCA se ejecutaba ni una sola vez en
                // toda la sesión — las gotas de lluvia se acumulaban
                // hasta el máximo real y ahí se detenían para siempre,
                // ya que el reciclado real nunca podía dispararse.
                var realScriptId = (chimera.scripts.LuaRuntime.activeRuntime != null)
                    ? chimera.scripts.LuaRuntime.activeRuntime.scriptId
                    : (currentLuaScriptId != null ? currentLuaScriptId : scriptId);
                // Ronda 54 (Psych 0.7.3 runTimer): en Lua el tag es GLOBAL (game.modchartTimers) y
                // onTimerCompleted va a TODOS los scripts Lua (callOnLuas). El timer solo se quita del
                // registro cuando termina (tmr.finished): antes se quitaba en el 1er disparo y
                // cancelTimer ya no podía detener timers con loops > 1 o infinitos (loops = 0).
                // Firma onTimerCompleted(tag, loops, loopsLeft) verificada contra flixel 6.1.2.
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
        // cancelTimer(tag): detiene y descarta un timer creado con
        // runTimer(tag, ...) — faltaba por completo (runTimer no
        // registraba sus timers en ningún lado, así que no había forma de
        // cancelarlos; mods reales como punch.lua dependen de esto para
        // reiniciar cooldowns de ataque).
        set("cancelTimer", function(tag:String) {
            var realScriptId = (chimera.scripts.LuaRuntime.activeRuntime != null)
                ? chimera.scripts.LuaRuntime.activeRuntime.scriptId
                : (currentLuaScriptId != null ? currentLuaScriptId : scriptId);
            cancelNamedTimer(luaRuntimes.exists(realScriptId) ? LUA_TIMER_OWNER : realScriptId, tag);
        });

        // ===================== RANDOM / MATH UTILS =====================

        // getRandomInt/Float/Bool ya definidos arriba (con soporte de "exclude")

        // ===================== REFLEXIÓN AVANZADA =====================
        // Portado de ReflectionFunctions.hx (Psych Engine). Permite a mods
        // crear instancias de clases Haxe arbitrarias, invocar métodos por
        // reflexión, y manipular grupos/arrays por nombre — features de
        // bajo uso frecuente pero necesarias para mods que integran
        // objetos/lógica custom más allá de lo cubierto por las funciones
        // dedicadas (sprites, texto, shaders, etc.).
        //
        // Estas funciones evalúan strings arbitrarios de nombre de clase
        // (Type.resolveClass) y ejecutan lo que el mod indique — igual que
        // en Psych, la seguridad depende de qué mods decida instalar el
        // usuario, no de una sandbox adicional acá.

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
                // Psych: se guarda en variables globales (visible para runHaxeCode game.variables y getVar).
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
                    // Psych real: addInstance agrega el objeto al estado (inFront -> arriba, si no
                    // detrás de los personajes). Antes solo se registraba y nunca se dibujaba.
                    HScriptManager.instance.addLuaSpriteNow(objectName, inFront);
                }
            } catch(e:Dynamic) { trace('[HScript:$scriptId] addInstance error: $e'); }
        });

        set("callMethod", function(funcToRun:String, ?args:Array<Dynamic>):Dynamic {
            try {
                var split = funcToRun.split(".");
                var parent:Dynamic = PlayState.instance;
                // Si el primer segmento nombra una instancia creada por
                // createInstance, se usa esa como raíz en vez de PlayState.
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
                    // Ronda 44: llamada dinámica directa como Psych. Reflect.hasField sobre instancias
                    // de clase (FlxGroup) no detecta métodos en cpp -> antes no agregaba nada.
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
                    // Ronda 44: idem addToGroup (Reflect.hasField no ve métodos/propiedades de clase en cpp).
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
        // keyJustPressed/keyPressed/keyJustReleased: en Psych Engine real
        // estas funciones aceptan TANTO un nombre de dirección ("left",
        // "down", etc.) COMO un índice numérico de columna (0-8, según los
        // binds reales del jugador para esa canción) — patrón muy usado en
        // note types que revisan "¿el jugador tocó la columna de esta
        // nota?" con keyJustPressed(noteData). La implementación anterior
        // solo aceptaba String y usaba FlxKey.fromString, así que pasarle
        // un número (típico en mods reales, ej. Sword.lua) siempre
        // devolvía false silenciosamente, rompiendo esos mods.
        set("keyJustPressed", function(key:Dynamic):Bool { return _resolveKeyCheck(key, "justPressed"); });
        set("keyPressed", function(key:Dynamic):Bool { return _resolveKeyCheck(key, "pressed"); });
        set("keyJustReleased", function(key:Dynamic):Bool { return _resolveKeyCheck(key, "justReleased"); });
        // Alias real — confirmado gap real con evidencia directa de
        // log (mod__5thkey.lua espera "keyReleased" sin "Just").
        set("keyReleased", function(key:Dynamic):Bool { return _resolveKeyCheck(key, "justReleased"); });
        set("getColorFromRGB", function(r:Int, g:Int, b:Int):Int    { return FlxColor.fromRGB(r, g, b);     });
        set("getColorFromString", function(str:String):Int          { return colorFromStringPsych(str);     });
        set("lerpVal",         function(a:Float, b:Float, t:Float):Float { return FlxMath.lerp(a, b, t);   });
        set("clampVal",        function(v:Float, min:Float, max:Float):Float { return FlxMath.bound(v, min, max); });
        set("roundDecimal",    function(v:Float, decimals:Int):Float { return FlxMath.roundDecimal(v, decimals); });
        // Lua math stubs
        set("mathFmod",        function(a:Float, b:Float):Float { return a - Math.floor(a / b) * b; });
        set("mathModf",        function(a:Float):Array<Dynamic> { var i = Math.floor(a); return [i, a - i]; });
        set("osClock",         function():Float { return haxe.Timer.stamp(); });
        set("osTime",          function():Float { return Date.now().getTime() / 1000; });

        // ===================== TABLE / STRING HELPERS =====================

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
            return s.indexOf(pattern, start) + 1;  // Lua 1-based, -1->0 means not found
        });
        set("stringFormat",  function(fmt:String, ?args:Array<Dynamic>):String {
            // Basic %s / %d / %f support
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

        // Lua error / control stubs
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
        // ipairs/pairs: NO se sobrescriben — son funciones reales de la
        // librería base de Lua, ya correctamente expuestas por
        // LuaL.openlibs(state) al inicializar el intérprete. Un intento
        // anterior de "exponerlas" con versiones custom en Haxe rompía
        // por completo el protocolo real de iteradores de Lua (ipairs
        // real devuelve 3 valores: función iteradora + tabla + índice
        // inicial; nuestra versión devolvía directamente un Array, que
        // Lua trataba como una tabla en vez de la función esperada por
        // "for _, v in ipairs(t) do" — la sintaxis de iteración MÁS
        // COMÚN en cualquier script Lua real). Esto causaba "attempt to
        // call a table value" en absolutamente cualquier mod que usara
        // ipairs/pairs, confirmado real con NY-Nigth.lua (falla en la
        // línea del "for _,drop in ipairs(rainDrops) do", bloqueando por
        // completo el onUpdate del stage — ninguna gota de lluvia se
        // movía ni spawneaba nunca).

        // ===================== GLOBAL / SCRIPT UTILS =====================

        set("setGlobal", function(key:String, value:Dynamic) {
            if (scriptGlobals.exists(scriptId)) scriptGlobals.get(scriptId).set(key, value);
        });
        set("getGlobal", function(key:String):Dynamic {
            if (scriptGlobals.exists(scriptId)) return scriptGlobals.get(scriptId).get(key);
            return null;
        });
        // Ronda 38: global como Psych (ver api.set("setVar") en buildSharedLuaApi).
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
        // Funciones reales faltantes, confirmadas por documentación
        // oficial de Psych Engine y un error real en producción
        // (event_cinematics de un mod real, "Cage Fight": "attempt to
        // call global 'stringStartsWith' (a nil value)") — shortcuts
        // reales y documentados de StringTools.startsWith/endsWith,
        // usados en el patrón real muy común de chequeo de versión
        // ("if stringStartsWith(version, '0.6') then ...") y
        // comparaciones de prefijo/sufijo en general.
        set("stringStartsWith", function(s:String, start:String):Bool { return s != null && start != null && StringTools.startsWith(s, start); });
        set("stringEndsWith", function(s:String, end:String):Bool { return s != null && end != null && StringTools.endsWith(s, end); });
        set("luaSpriteExists", function(tag:String):Bool {
            return PlayState.instance != null && PlayState.instance.getLuaSprite(tag) != null;
        });
        // luaTextExists: alias real de luaSpriteExists — los textos Lua
        // (makeLuaText) se guardan en el mismo Map interno que los
        // sprites normales (vía addLuaSprite), así que la comprobación es
        // idéntica. Faltaba por completo, causando "attempt to call
        // global 'luaTextExists' (a nil value)" en mods reales.
        set("luaTextExists", function(tag:String):Bool {
            return PlayState.instance != null && PlayState.instance.getLuaSprite(tag) != null;
        });
        // Ronda 41: + startFrame (4to argumento de Psych: animation.play(name, forced, false, startFrame)).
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
                // Mismo tipo real de tolerancia de disparo — gap real
                // confirmado en este camino específico (usado directo
                // por reflection.lua real).
                var realMatch = _findRegisteredAnimNormalizedForSprite(spr, anim);
                if (realMatch != null) spr.animation.play(realMatch, forced, false, sf);
            } catch(e:Dynamic) {}
        });
        // Ronda 41: Psych real acepta ruta con puntos ("scale.x", "offset.y"); antes era un
        // Reflect.setProperty plano (setPropertyLuaSprite('t', 'scale.x', 2) no hacía nada).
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
                // Ronda 37: Psych real (FunkinLua 1.0) -- con 'gf'/'girlfriend'/'dad'/'opponent'/
                // cualquier otro string NO se fija la cámara al personaje: solo mueve camFollow al
                // punto de foco (moveCameraToGirlfriend / moveCamera(true|false)) y la siguiente
                // sección vuelve a mover normal. Antes se hacía follow() permanente al personaje
                // (sin offsets y sin volver nunca). Sprites Lua / objetos siguen el camino viejo.
                if (Std.isOfType(target, String) && PlayState.instance != null && PlayState.instance.getLuaSprite(Std.string(target)) == null)
                {
                    var ps = PlayState.instance;
                    if (ps.cameraFollowOverride)
                    {
                        ps.cameraFollowOverride = false;
                        ps.camGame.follow(ps.camFollowPos, LOCKON, ps.camGameFollowLerp);
                    }
                    // Psych 0.7: devuelve isDad (true si el objetivo es 'dad').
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
                    // CRÍTICO: bug real confirmado — muchos scripts reales
                    // pasan el NOMBRE del personaje (string), no un
                    // FlxObject directo (patrón real muy común, ej.
                    // "cameraSetTarget('boyfriend')"). Se resuelve el
                    // string real contra los 3 personajes conocidos del
                    // PlayState actual.
                    var name:String = cast target;
                    obj = switch (name.toLowerCase())
                    {
                        case "boyfriend", "bf": PlayState.instance.boyfriend;
                        case "dad", "opponent": PlayState.instance.dad;
                        case "gf", "girlfriend": PlayState.instance.gf;
                        default: cast _getSpr(name); // fallback real: quizás sea un sprite Lua con ese tag
                    }
                }
                else obj = cast target;
                if (obj != null)
                {
                    // CRÍTICO: bug real definitivo confirmado con
                    // certeza matemática — antes esto reemplazaba POR
                    // COMPLETO el follow real original (camFollowPos,
                    // actualizado cada sección por moveCameraSection()
                    // con el offset correcto de "quién canta"),
                    // dejando la cámara siguiendo la posición BASE del
                    // personaje real para siempre — sin ningún camino
                    // real de vuelta. Confirmado como la causa exacta
                    // de "la cámara se deja de mover y vuelve a la
                    // posición default de los personajes". Se activa
                    // cameraFollowOverride real (ya existía como
                    // infraestructura, pero nunca se conectaba a nada)
                    // mientras dure este target manual, para que
                    // moveCameraSection() sepa que no debe competir.
                    if (PlayState.instance != null) PlayState.instance.cameraFollowOverride = true;
                    getCamera(cam != null ? cam : "game").follow(obj, LOCKON, lerp);
                }
            } catch(e:Dynamic) {}
            return false;
        });
        // CRÍTICO: función real nueva — restaura el seguimiento normal
        // real de cámara (camFollowPos, con el offset de sección
        // correcto), desactivando el override real que cameraSetTarget
        // activa. Necesaria para que un mod real pueda "devolver" el
        // control después de un efecto puntual de cámara — sin esto,
        // no había NINGUNA forma real de revertir cameraSetTarget.
        set("restoreCameraFollow", function(?cam:Null<String>, ?lerp:Null<Float>) {
            try {
                if (PlayState.instance == null) return;
                PlayState.instance.cameraFollowOverride = false;
                // Ronda 41: default = lerp del modo activo (Psych 1 / Chimera 0.08).
                getCamera(cam != null ? cam : "game").follow(PlayState.instance.camFollowPos, LOCKON, lerp != null ? lerp : PlayState.instance.camGameFollowLerp);
            } catch(e:Dynamic) {}
        });
        set("snapCameraToTarget", function(?cam:Null<String>) {
            try { getCamera(cam != null ? cam : "game").snapToTarget(); } catch(e:Dynamic) {}
        });
        set("closeScript", function() { unloadScript(scriptId); });

        // ===================== SESIÓN 9: API PSYCH FALTANTE / CORREGIDA =====================
        // Auditoría de FunkinLua.hx / DeprecatedFunctions.hx / TextFunctions.hx (Psych main)
        // contra los nombres registrados en esta clase. Se define al FINAL de registerAPI
        // para sobrescribir versiones anteriores del mismo nombre (HScript y Lua).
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

        // ----- Sonidos con tag (playSound(sound, volume, tag, loop) de Psych) -----
        // Firma legacy Chimera playSound(sound, volume, loop:Bool) sigue soportada:
        // el 3er argumento Bool se interpreta como loop, String como tag.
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
        // getSoundTime('') = instrumental de la canción (AudioManager) si no hay FlxG.sound.music.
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
            // Ronda 105: sin tag = instrumental de la canción -> resync casero de mods, bloqueado (sonidos Lua sí).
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

        // ----- Mouse (FunkinLua: getMouseX/Y, mouseClicked/Pressed/Released) -----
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

        // ----- Cámara (setCameraScroll/FollowPoint, getCameraScroll/Follow) -----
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

        // ----- Consultas sobre objetos -----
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

        // ----- Animaciones / gráficos sobre objetos existentes -----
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
        // addOffset(obj, anim, x, y): solo Character tiene tabla de offsets por animación.
        set("addOffset", function(tag:String, anim:String, ?x:Dynamic, ?y:Dynamic):Bool {
            try {
                var c = getCharacter(tag);
                if (c == null)
                {
                    var spr = _resolveObjectRef(tag);
                    if (spr != null && Std.isOfType(spr, chimera.objects.Character)) c = cast spr;
                }
                if (c != null) { c.addOffset(anim, _n(x, 0), _n(y, 0)); return true; }
                // Ronda 53: Psych ModchartSprite.addOffset -> playAnim aplica offset.set(x, y).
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
        // loadGraphic(obj, image, gridX=0, gridY=0) / loadFrames(obj, image, spriteType='auto')
        set("loadGraphic", function(tag:String, image:String, ?gridX:Dynamic, ?gridY:Dynamic) {
            try {
                var spr = _resolveObjectRef(tag);
                if (spr == null || image == null || image.length == 0) return;
                var gx:Int = Std.int(_n(gridX, 0));
                var gy:Int = Std.int(_n(gridY, 0));
                var g = Paths.image(image, null, chimera.backend.ModContext.activeModDir);
                if (g == null) return;
                // Ronda 110: grilla más grande que la imagen (o imagen faltante = gráfico por defecto de 100 px) dejaba el
                // sprite sin frames ("frameWidth:150 is larger than the graphic's width:100"). Se limita al tamaño real.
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

        // ----- Funciones "deprecated" de Psych (DeprecatedFunctions.hx), usadas por mods viejos -----
        // Psych: addAnimationByIndices/luaSpriteAddAnimationByIndices NO hacen loop por default;
        // addAnimationByIndicesLoop sí. (El registro anterior de addAnimationByIndices tenía loop=true.)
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

        // ----- Gameplay: endSong / restartSong (FunkinLua) -----
        // Diferidos con FlxTimer(0), igual que close(): endSong()/resetSong() terminan llamando a
        // HScriptManager.unloadAll(), que cierra el estado Lua del script que aún está ejecutando.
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

        // Ronda 50: 3 callbacks reales de Psych (FunkinLua.hx) que no existian -- cualquier mod
        // que los llamara recibia "attempt to call a nil value".
        //
        // startCountdown(): fuerza el countdown real (game.startCountdown()). PlayState.startCountdown
        // ya existia pero era privado (solo se llamaba desde dentro de la clase); se expuso como
        // "public function" para que HScriptManager pueda invocarlo. Uso real de Psych: reanudar
        // el countdown despues de una cutscene/dialogo manejado por el propio mod.
        set("startCountdown", function():Bool {
            try {
                if (PlayState.instance == null) return false;
                PlayState.instance.startCountdown();
                return true;
            } catch(e:Dynamic) {}
            return false;
        });

        // Ronda 51: loadSong / startDialogue de Psych (FunkinLua.hx) -- no existian (nil value).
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
                var songPath = Song.formatToSongPath(PlayState.SONG != null ? PlayState.SONG.song : "");
                var path = 'data/$songPath/$dialogueFile.json';
                trace('[HScript:$scriptId] startDialogue: intentando cargar $path');
                if (Paths.exists(path))
                {
                    var shit = chimera.cutscenes.DialogueBox.parseDialogue(path);
                    if (shit != null && shit.dialogue != null && shit.dialogue.length > 0)
                    {
                        game.startDialogue(shit, music);
                        return true;
                    }
                    trace('[HScript:$scriptId] startDialogue: archivo mal formado');
                }
                else
                {
                    trace('[HScript:$scriptId] startDialogue: archivo no encontrado');
                    game.startAndEnd();
                }
            } catch(e:Dynamic) { trace('[HScript:$scriptId] startDialogue error: $e'); }
            return false;
        });

        // loadMultipleFrames(variable, images): combina varios atlas (sparrow/packer/texture packer)
        // en un solo FlxAtlasFrames -- Paths.getMultiAtlas(keys) ya existe en Chimera (misma firma real
        // que Psych) y ya resuelve mods via ModContext.activeModDir internamente (ronda 45), no hacia
        // falta portar nada de resolucion de rutas, solo exponer el callback y convertir la tabla Lua
        // (Array<Dynamic>) a Array<String>.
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

        // exitSong(?skipTransition): Psych real sale de la canción a StoryMenuState/FreeplayState
        // segun isStoryMode, restaura la musica de menu y actualiza Mods.loadTopMod(). Chimera no tiene
        // "MusicBeatState.switchState" ni los campos changedDifficulty/chartingMode (propios del
        // editor de Psych, sin equivalente real en este motor) -- se omiten (diferencia de
        // comportamiento cero: nunca existieron acá). El patron isStoryMode ? StoryMenuState :
        // FreeplayState ya es real en ResultsState.hx; se replica igual. Diferido con FlxTimer(0)
        // como endSong/restartSong (cambia de estado mientras el script Lua/HScript llamador
        // todavia esta en su propio stack).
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

        // ----- Broadcast entre scripts: callOnLuas/callOnHScript/callOnScripts, setOnLuas/... -----
        // Psych: ignoreSelf=true por default (el script que llama NO se llama a sí mismo).
        // Antes se comparaba contra scriptId, que en la API Lua compartida es siempre
        // "__lua_shared__" -> el llamador SÍ se recibía a sí mismo (recursión posible).
        // Además call() deja currentLuaScriptId apuntando al ÚLTIMO script llamado: se restaura
        // al terminar para que las llamadas posteriores del script llamador (getProperty,
        // runTimer, etc.) sigan resolviendo contra el script correcto.
        // mode: 0 = todos (callOnScripts), 1 = solo Lua (callOnLuas), 2 = solo no-Lua (callOnHScript).
        function _broadcastCall(funcName:String, args:Array<Dynamic>, ignoreSelf:Bool, mode:Int):Void
        {
            var caller:String = (interp == null) ? currentLuaScriptId : scriptId;
            var callerSaved:String = currentLuaScriptId;
            // Ronda 55f: por formato. ignoreSelf excluye solo la mitad que llama (su gemela .lua/.hx sí recibe).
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
        // callScript(luaFile, funcName, args): busca el script activo por nombre/ruta de archivo.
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
        // Ronda 54: CustomSubstate de Psych (no existía).
        set("openCustomSubstate", function(name:String, ?pauseGame:Dynamic) {
            try { chimera.substates.CustomSubstate.openCustomSubstate(name, pauseGame == true); }
            catch(e:Dynamic) { trace('[HScript:$scriptId] openCustomSubstate error: $e'); }
        });
        set("closeCustomSubstate", function():Bool {
            try { return chimera.substates.CustomSubstate.closeCustomSubstate(); } catch(e:Dynamic) { return false; }
        });
        set("insertToCustomSubstate", function(tag:String, ?pos:Dynamic):Bool {
            try { return chimera.substates.CustomSubstate.insertToCustomSubstate(tag, pos == null ? -1 : Std.int(_n(pos, -1))); }
            catch(e:Dynamic) { return false; }
        });
        // Psych 0.7.3 getGlobalFromScript / setGlobalFromScript (solo primitivos, como Psych).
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
        // setOnLuas/setOnHScript/setOnScripts(varName, value, ignoreSelf=false, exclusions): como Psych,
        // setOnLuas solo Lua, setOnHScript solo HScript. exclusions = scriptName (id en Chimera) o ruta.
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


        // ===================== SESIÓN 11: TWEENS CON TAG, SCORE/RATING, GESTIÓN DE SCRIPTS =====================
        // Auditoría de FunkinLua.hx / LuaUtils.hx (Psych main). Este bloque va al final de registerAPI para
        // sobrescribir las versiones anteriores del mismo nombre (HScript y Lua).
        //
        // Tweens (Psych: LuaUtils.tweenPrepare/cancelTween, FunkinLua.oldTweenFunction/noteTweenFunction/startTween).
        // Antes: cancelTween(tag) trataba el tag como NOMBRE DE OBJETO (con un tag normal no cancelaba nada),
        // un doTween* con el mismo tag no cancelaba el anterior (dos tweens peleando por la misma propiedad),
        // noteTween* nunca disparaba onTweenCompleted, doTweenColor forzaba alpha=1 al empezar (obj.color trae
        // alpha 255 y ColorTween también anima alpha), y onTweenCompleted solo llegaba al script que creó el
        // tween (Psych: callOnLuas -> todos). onTweenCompleted recibe (tag, vars) como en Psych.
        function _twKey(tag:String):String
        {
            return "tween_" + StringTools.trim(tag).split(" ").join("_").split(".").join("");
        }
        // Ronda 97: Pibby "Cinematics.lua" (8 canciones) y similares relanzan en CADA frame los mismos 18 tweens (mismo tag,
        // objeto, destino, duración y ease) mientras dura la cinemática: ~1000 FlxTween/s -> basura y micro-tirones.
        // Si ya hay un tween activo idéntico se deja correr en vez de cancelarlo y crear otro. Diferencia visible: el
        // movimiento termina en la duración pedida (en Psych, al reiniciarse cada frame, se acerca en forma asintótica).
        // No se aplica si algún script con onTweenCompleted menciona el tag (su momento de disparo cambiaría).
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
            return !HScriptManager.instance.tweenTagHasListener(Std.string(tag));
        }
        function _twCancel(tag:Dynamic):Void
        {
            if (tag == null) return;
            var s:String = Std.string(tag);
            var key:String = StringTools.startsWith(s, "tween_") ? s : _twKey(s);
            var t:FlxTween = HScriptManager.luaTweens.get(key);
            if (t != null)
            {
                try { t.cancel(); } catch (e:Dynamic) {}
                HScriptManager.luaTweens.remove(key);
            }
        }
        // callOnLuas de Psych: a todos los scripts activos; se restaura currentLuaScriptId porque call()
        // lo deja apuntando al último script llamado.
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
            // Ronda 55v: sin fallback por Type.getInstanceFields a propósito: VarTween (Flixel 5.7) valida con
            // Reflect.getProperty en su update() (fuera de try) -> si aquí da null, allá lanzaría y crashearía.
            return false;
        }
        // Filtra los campos a animar: descarta los que el objeto no tiene (FlxTween los reventaría en su
        // propio update(), fuera de cualquier try/catch nuestro) y los valores NaN/null. Números en string
        // ("100") se convierten. Devuelve null si no queda ningún campo.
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
                // Ronda 54: nil -> 0 como Psych (doTweenAlpha(tag, obj, nil, ...) en hxcpp tweenea a 0).
                // Caso real: rejVIP VIPSLASH/WhiteSlash.lua hacen doTweenAlpha(..., nil, 0.3) para
                // ocultar los ecos; antes se ignoraba y los ecos quedaban en pantalla para siempre.
                if (v == null) v = 0.0;
                if (Std.isOfType(v, Float) && Math.isNaN(v))
                {
                    trace('[HScript:$scriptId] tween: valor inválido para "$f", se ignora');
                    continue;
                }
                if (!_twHas(obj, f.split(".")[0]))
                {
                    var cn:String = "?";
                    try { var c = Type.getClass(obj); if (c != null) cn = Type.getClassName(c); } catch (e:Dynamic) {}
                    trace('[HScript:$scriptId] tween: el objeto ($cn) no tiene el campo "$f"');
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
        function _twRun(tag:Dynamic, obj:Dynamic, values:Dynamic, duration:Float, easeName:Dynamic, vars:String, lo:Dynamic, colorTo:Dynamic):Dynamic
        {
            var key:String = (tag != null) ? _twKey(Std.string(tag)) : null;
            var hasLo:Bool = (lo != null);
            var ty:FlxTweenType = hasLo ? _twType(Reflect.field(lo, "type")) : FlxTweenType.ONESHOT;
            var reportTag:Dynamic = hasLo ? key : (tag != null ? Std.string(tag) : null);
            var cbStart:String = _twOptName(lo, "onStart");
            var cbUpdate:String = _twOptName(lo, "onUpdate");
            var cbComplete:String = hasLo ? _twOptName(lo, "onComplete") : (tag != null ? "onTweenCompleted" : null); // Ronda 98: Psych sin tag no notifica (NoteBump: string.find(nil))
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
                    HScriptManager.luaTweens.remove(key);
                if (cbComplete != null) _twNotify(cbComplete, cbArgs);
            };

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
                if (_twPendingSig != null && !hasLo && colorTo == null) { HScriptManager.luaTweenSig.set(key, _twPendingSig); HScriptManager.luaTweenObj.set(key, obj); }
                else { HScriptManager.luaTweenSig.remove(key); HScriptManager.luaTweenObj.remove(key); }
            }
            _twPendingSig = null;
            return key;
        }
        function _twOld(fn:String, tag:Dynamic, target:Dynamic, values:Dynamic, duration:Dynamic, ease:Dynamic):Dynamic
        {
            try
            {
                if (!_twHasSigned(tag)) _twCancel(tag); // Ronda 97: si hay un tween firmado, se decide más abajo
                if (target == null) return null;
                // Sesión 19: HUD nativo protegido -- ver PROTECTED_HUD_TAGS.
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
                // Ronda 104: tween hacia donde el objeto YA está = no-op visual (igual que noteTween, ronda 82). Pibby
                // "bounce you little shit, bounce!!.lua" relanza 6 doTweenY/Angle en CADA frame hacia el mismo destino
                // (camHUD/camGame a 0): ~360 FlxTween/s de basura. Solo si ningún script escucha ese tag.
                if (tag != null && !HScriptManager.instance.tweenTagHasListener(Std.string(tag)))
                {
                    var noop = true;
                    for (f in Reflect.fields(v))
                    {
                        var cur:Dynamic = Reflect.getProperty(obj, f);
                        var dst:Dynamic = Reflect.field(v, f);
                        if (cur == null || dst == null || !Std.isOfType(cur, Float) || !Std.isOfType(dst, Float) || Math.abs((cur:Float) - (dst:Float)) > 0.0001) { noop = false; break; }
                    }
                    if (noop) { _twPendingSig = null; return _twKey(Std.string(tag)); }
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
                if (!_twHasSigned(tag)) _twCancel(tag); // Ronda 97: si hay un tween firmado, se decide más abajo
                // Psych noteTweenFunction: strumLineNotes.members[note % length] (0.7.3: note < 0 -> 0).
                // Índices de sobra (Wavy Arrows usa hasta 24) se envuelven en vez de ignorarse.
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
                // Sesión 19: HUD nativo protegido -- strumLineNotes tiene posición/escala fija.
                if (_isProtectedHudGroup("strumLineNotes") && (scaleTarget || (values != null && (Reflect.hasField(values, "x") || Reflect.hasField(values, "y")))))
                {
                    trace('[HScript:$scriptId] noteTween: bloqueado -- la posición/escala del strum está protegida (solo textura/alpha/angle).');
                    return null;
                }
                var obj:Dynamic = strum;
                if (scaleTarget) obj = strum.scale;
                var v:Dynamic = _twValues(obj, values);
                if (v == null) return null;
                var sig = _twSig(duration, ease, v);
                if (_twSameRunning(tag, obj, sig)) return Std.string(tag);
                _twCancel(tag);
                _twPendingSig = sig;
                // Ronda 82: tween a donde el strum YA está = no-op visual. Scripts como rejVIP "Wavy Arrows.lua" llaman
                // 35 noteTweenY por frame (índices envueltos sobre 8 strums): cada uno creaba un FlxTween nuevo ->
                // basura para el GC y picos de ~63 ms. Se omite solo si TODOS los campos ya valen el destino.
                // (Diferencia menor con Psych: ese tween no dispara onTweenCompleted; en uso por frame nunca llega a terminar.)
                var noop = true;
                for (f in Reflect.fields(v))
                {
                    var cur:Dynamic = Reflect.getProperty(obj, f);
                    var dst:Dynamic = Reflect.field(v, f);
                    if (cur == null || dst == null || !Std.isOfType(cur, Float) || !Std.isOfType(dst, Float) || Math.abs((cur:Float) - (dst:Float)) > 0.0001) { noop = false; break; }
                }
                if (noop) { _twPendingSig = null; return Std.string(tag); }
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
            // Psych: 'camgame'/'game', 'camhud'/'hud', 'camother'/'other' (case-insensitive).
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
                // Sesión 19: HUD nativo protegido -- ver PROTECTED_HUD_TAGS.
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
        // Ronda 54: como Psych, tweenea StrumNote.direction (ángulo de viaje de las notas; ver
        // PlayState.updateNotes). Antes rotaba la flecha (angle) porque direction no existía.
        set("noteTweenDirection", function(tag:Dynamic, note:Dynamic, value:Dynamic, duration:Dynamic, ?ease:Dynamic):Dynamic {
            return _twNote(tag, note, {direction: value}, false, duration, ease);
        });
        // startTween(tag, vars, values, duration, options): tween genérico de Psych. options = {ease, type,
        // startDelay, loopDelay, onStart, onUpdate, onComplete} (los on* son NOMBRES de función Lua).
        set("startTween", function(tag:Dynamic, vars:Dynamic, ?values:Dynamic, ?duration:Dynamic, ?options:Dynamic):Dynamic {
            try
            {
                _twCancel(tag);
                if (vars == null) return null;
                // Sesión 19: HUD nativo protegido -- ver PROTECTED_HUD_TAGS.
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

        // ----- Score / rating (FunkinLua: addScore/addMisses/addHits/setScore/setMisses/setHits + RecalculateRating) -----
        // Psych llama RecalculateRating() (que refresca el texto de score y dispara onUpdateScore) tras cada
        // cambio; antes acá solo se tocaba el contador y el HUD no se enteraba hasta el siguiente hit.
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
        // setTimeBarColors(left, right): left = parte ya recorrida de la barra, right = parte restante.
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

        // ----- Gestión de scripts (addLuaScript/addHScript/removeLuaScript/removeHScript) -----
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

        // ----- Stubs seguros de funciones de Psych sin equivalente en Chimera -----
        // Sin estas funciones el script Lua aborta con "attempt to call a nil value" y pierde el resto de su
        // función. Logros: Chimera tiene su propio sistema (Achievements.hx, ids distintos a los .json de Psych).
        // Ronda 12: achievementExists/isAchievementUnlocked eran no-op
        // total (return false fijo) pese a que chimera.backend.Achievements
        // SÍ existe y persiste logros reales (8 logros base, condiciones
        // sobre Highscore.globalStats) -- conectadas ahora a ese sistema
        // real, así que un mod que solo CONSULTA (no intenta definir
        // logros propios) recibe una respuesta real en vez de false fijo.
        set("achievementExists", function(?name:Dynamic):Bool {
            if (name == null) return false;
            var id = Std.string(name);
            for (a in chimera.backend.Achievements.getAll()) if (a.id == id) return true;
            return false;
        });
        set("isAchievementUnlocked", function(?name:Dynamic):Bool {
            return (name != null) ? chimera.backend.Achievements.isUnlocked(Std.string(name)) : false;
        });
        // unlockAchievement/get|set|addAchievementScore SIGUEN como no-op a
        // propósito (NO es un simple "conectar el field" como pasó con
        // Discord arriba) -- la API real de Psych asume logros DEFINIDOS
        // POR EL MOD (JSON en achievements/, con un score numérico por
        // logro que sube hasta un umbral); chimera.backend.Achievements es
        // un diseño DISTINTO y deliberado (lista fija de 8 logros del
        // propio motor, condición pura sobre stats globales, sin score por
        // logro, sin logros custom de mod) -- ver el comentario real en el
        // encabezado de Achievements.hx: "pedido explícito, con la
        // advertencia del usuario de mantenerlo simple". Conectar estas 4
        // funciones a ese sistema requeriría soportar logros custom de mod
        // (id nuevo no presente en la lista fija) y un score por logro que
        // hoy no existe -- decisión de diseño real pendiente de confirmar
        // con el usuario antes de tocarlo, no un bug simple.
        set("unlockAchievement", function(?name:Dynamic):Dynamic { return null; });
        set("getAchievementScore", function(?name:Dynamic):Float { return 0; });
        set("setAchievementScore", function(?name:Dynamic, ?value:Dynamic, ?saveIfNotUnlocked:Dynamic):Dynamic { return null; });
        set("addAchievementScore", function(?name:Dynamic, ?value:Dynamic):Dynamic { return null; });
        // Ronda 12: changeDiscordPresence/changeDiscordClientID eran no-op
        // total pese a que DiscordClient YA tiene toda la infraestructura
        // real funcionando (usada por 8 puntos internos del motor) --
        // conectadas ahora a DiscordClient.setLuaPresence/changeClientID
        // (firmas y semántica real verificadas contra Discord.hx de Psych,
        // WebFetch directo, ver faltantes_pgm28engine.txt ronda 12).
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
        // Traducciones: sin sistema de idiomas; devuelve el texto por defecto reemplazando {1}, {2}...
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
        // Deprecated de Psych: updateHitboxFromGroup(group, index).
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
        // Shaders: variantes con arreglo (FlxRuntimeShader.setIntArray/setBoolArray existen en flixel-addons 3.2.2).
        set("setShaderIntArray", function(obj:String, prop:String, values:Dynamic):Bool {
            try
            {
                var shader = _getShaderFromTarget(obj);
                if (shader == null) return false;
                var out:Array<Int> = _toIntArray(values);
                shader.setIntArray(prop, out);
                return true;
            }
            catch (e:Dynamic) { return false; }
        });
        set("setShaderBoolArray", function(obj:String, prop:String, values:Dynamic):Bool {
            try
            {
                var shader = _getShaderFromTarget(obj);
                if (shader == null) return false;
                var out:Array<Bool> = [];
                if (Std.isOfType(values, Array))
                {
                    var arr:Array<Dynamic> = cast values;
                    for (x in arr) out.push(x == true || Std.string(x) == "true");
                }
                shader.setBoolArray(prop, out);
                return true;
            }
            catch (e:Dynamic) { return false; }
        });

        set("import", function(className:String) {
            var cls = resolveClassSafe(className);
            if (cls != null) set(className.split(".").pop(), cls);
        });
    }

    // -------------------------------------------------------
    //  Private helpers
    // -------------------------------------------------------

    // Ronda 160: clases de Psych 1.0 con otra forma en Chimera (ver PsychShims.hx). Solo para imports y
    // presets de HScript; la API Lua (callMethodFromClass, etc.) sigue usando las clases reales.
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
                // Ronda 178: video de otras librerías sobre hxCodec 3 (ver VideoShims)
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

    // Ronda 160: getModSetting de Psych 1.0 (LuaUtils.getModSetting): valor guardado en
    // FlxG.save.data.modSettings[mod][tag] si existe; si no, "value" de mods/<mod>/data/settings.json
    // (type key/keybind -> {keyboard, gamepad}). modName por defecto = mod activo.
    // Sin settings.json se mantiene el fallback anterior (setting de gameplay) para no romper mods ya probados.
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

    // Ronda 159: nombres de HUD de otras versiones de Psych que Chimera no tiene como objeto propio.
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
        // Sesión 10: objetos propios del HUD (scoreTxt, healthBar, iconP1, timeTxt, botplayTxt...) como
        // en Psych, donde setTextString('scoreTxt', ...)/setObjectOrder/etc. los resuelven por nombre.
        try
        {
            var f:Dynamic = Reflect.getProperty(PlayState.instance, tag);
            if (f != null && Std.isOfType(f, FlxSprite)) return cast f;
        }
        catch (e:Dynamic) {}
        // Ronda 36: ruta con puntos como Psych (LuaUtils.getPropertyLoop + getVarInArray):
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
     * Resuelve keyJustPressed/keyPressed/keyJustReleased aceptando tanto
     * un nombre de dirección ("left"/"down"/"up"/"right") como un índice
     * numérico de columna (0-8) — igual que Psych Engine real. El índice
     * numérico se resuelve contra los binds REALES configurados para la
     * canción actual (incluye 4K legacy y multikey 5K-9K), no una tecla
     * fija, para que el resultado coincida con lo que el jugador
     * realmente tiene mapeado.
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
                    // Ronda 44: Psych 0.6.3 acepta "space"; 0.7/1.0 cae a controls.justPressed(name)
                    // con nombres de control ("accept", "back", "pause", "reset", "ui_left", "note_up"...).
                    // Antes esos nombres se buscaban como tecla física -> NONE -> siempre false.
                    case "space": [flixel.input.keyboard.FlxKey.SPACE];
                    default:
                        if (ClientPrefs.keyBinds.exists(name)) ClientPrefs.keyBinds.get(name) else {
                        // Fallback: nombre de tecla física real (ej. "a")
                        var fk = flixel.input.keyboard.FlxKey.fromString(name.toUpperCase());
                        (fk != flixel.input.keyboard.FlxKey.NONE) ? [fk] : null;
                        }
                }
            }

            // Ronda 55m: Psych keyJustPressed/keyPressed/keyReleased usan "controls" (teclado + gamepad).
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

    /**
     * Resuelve "obj.subObj.metodo" navegando por reflexión desde `root`,
     * y ejecuta el último segmento como método con `args`. Usado por
     * callMethod/callMethodFromClass.
     */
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
            // Reflect.field funciona tanto para acceder a un campo estático
            // de una Class<Dynamic> (caso callMethodFromClass) como a una
            // propiedad de instancia — evita depender de Std.isOfType con
            // el valor especial Class, que no es una comprobación válida
            // en Haxe para este propósito.
            obj = Reflect.field(obj, seg);
            if (obj == null) obj = Reflect.getProperty(owner, seg);
        }
        var func:Dynamic = obj;
        if (func == null || !Reflect.isFunction(func)) return null;
        return Reflect.callMethod(owner, func, args);
    }

    /**
     * Resuelve un "tag" a un FlxSprite, buscando primero entre los
     * sprites Lua registrados por el mod y, si no hay match, entre los
     * campos públicos conocidos de PlayState (gfGroup, dadGroup,
     * boyfriendGroup, boyfriend, dad, gf, etc.) — necesario porque mods
     * reales llaman getObjectOrder('gfGroup') esperando el grupo interno
     * del engine, no un sprite que ellos mismos crearon.
     */
    /**
     * Resuelve un objeto real (sprite O cámara) desde su nombre —
     * equivalente real exacto de getShader(obj) oficial de Psych, pero
     * separado en 2 pasos (resolver objeto, luego leer shader) para
     * poder reutilizarlo también en setSpriteShader/removeSpriteShader
     * (que necesitan el objeto real, no solo su shader).
     */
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

    /**
     * Equivalente real exacto de getShader(obj) oficial de Psych —
     * resuelve el objeto real y lee su .shader ya asignado (vía
     * setSpriteShader/applyShaderToCamera previamente). Devuelve null
     * si el objeto no existe o no tiene ningún shader real asignado
     * todavía.
     */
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

    /**
     * Normaliza un nombre real de animación para comparación tolerante
     * — mismo criterio real exacto que Character.
     * normalizeAnimNameForMatch / BGSprite.normalizeAnimNameForMatch.
     */
    static function _normalizeAnimNameForMatch(name:String):String
    {
        if (name == null) return "";
        return name.toLowerCase().split(" ").join("").split("-").join("").split("_").join("");
    }

    /**
     * Busca, entre animaciones YA registradas en un sprite CUALQUIERA
     * (no solo Character/BGSprite), una cuyo nombre normalizado
     * coincida — pedido explícito ("stage, generadas por notas o
     * eventos"). Gap real crítico confirmado: sprites Lua genéricos
     * creados por makeAnimatedLuaSprite (patrón real de "echo"/sprites
     * temporales, ej. SwordRiv.lua) nunca tenían ninguna tolerancia.
     */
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

    // ===================== HUD NATIVO PROTEGIDO (sesión 19, pedido =====================
    // explícito del usuario) =====================
    // Decisión de diseño: iconP1/iconP2 (iconos de vida), healthBar/healthBarBG (barra de
    // vida) y las flechas del strumline/las notas NO pueden moverse, reescalarse ni
    // reposicionarse desde mods — solo se les puede cambiar TEXTURA (skin), alpha y angle.
    // La barra de tiempo (timeBar) queda fuera de esta lista a propósito: un mod puede
    // reemplazarla del todo (crear sus propios sprites, bajar el alpha de la nativa a 0)
    // sin que el motor se lo impida. Esto es best-effort: cubre los caminos reales que
    // usan los mods (setProperty, setPropertyFromGroup(+Ex), doTweenX/Y/Scale,
    // noteTweenX/Y/Scale, scaleObject, startTween) — un mod que use runHaxeCode para tocar
    // el campo directo (ej. "game.iconP1.x = 100") sigue sin poder bloquearse desde acá.
    // Ronda 54 (pedido del usuario: "libera el hud"): listas vacías = sin protección, como Psych.
    // Los chequeos quedan para poder volver a activarla agregando nombres acá.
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

    /** true si "path" (ej. "x", "y", "scale", "scale.x", "scaleX") toca posición o escala. */
    static function _isBlockedHudFieldPath(path:String):Bool
    {
        if (path == null || path.length == 0) return false;
        var first = path.split(".")[0];
        // Corrección real (error de compilación real: "Cannot access _stepPropFieldName in
        // static function" -- _stepPropFieldName es de instancia, esta función es static).
        // Misma lógica exacta que _stepPropFieldName: cortar en el primer "[" si trae índice.
        var br:Int = first.indexOf("[");
        if (br != -1) first = first.substr(0, br);
        return first == "x" || first == "y" || first == "scale" || first == "scaleX" || first == "scaleY";
    }

    /** true si el objeto "values" (usado por doTweenX/Y/startTween, etc.) trae x/y/scale*. */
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

    /**
     * Resuelve el prefijo real EXACTO tal como aparece en el atlas de
     * un sprite CUALQUIERA — mismo sistema real exacto ya validado en
     * Character.resolveActualPrefix / BGSprite.resolveActualPrefix
     * (normalización de separadores tras fallar la coincidencia exacta
     * case-insensitive).
     */
    static function _resolveActualPrefixForSprite(sprite:FlxSprite, prefix:String):String
    {
        if (sprite == null || sprite.frames == null || sprite.frames.frames == null) return null;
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
     * Ronda 48: raíz de callMethod/addInstance/getInstance como Psych (MusicBeatState.getVariables:
     * instancias de createInstance, variables globales de setVar y, en 1.0, sprites Lua).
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

    /** Ronda 48: Psych parseInstances -- instanceArg('x') dentro de los args se resuelve a la instancia real. */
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

    /** Ronda 53: offset por animación de sprite Lua (Psych ModchartSprite.playAnim). Sin entrada -> no toca offset. */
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

        // Antes solo probaba getLuaSprite(target) con el string COMPLETO
        // (ej. "lens_5.scale"), que nunca existe como tag — un sprite Lua
        // siempre se registra por su nombre simple ("lens_5"). Esto hacía
        // que doTweenX/Y/etc. apuntando a una sub-propiedad de un sprite
        // Lua (ej. animar sprite.scale.x, patrón real y común para
        // efectos de "encogimiento"/crecimiento) nunca resolviera nada.
        // Ahora se separa el primer segmento (tag real) del resto de la
        // ruta, igual que ya hace getContextual para getProperty/setProperty.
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

    /** Id del script cargado desde luaFile (mismo criterio que callScript: ruta o sufijo, .lua implícito). */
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

    /** "boyfriend"|"bf" -> trailBF, "dad"|"opponent" -> trailDAD, "gf"|"girlfriend" -> trailGF. */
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
     * Reconoce las 4 llamadas runHaxeFunction del bloque de trail
     * transcripto en FixRHC (trailInit, trailTick, trailRebuild,
     * trailClear) por nombre y cantidad de argumentos, y las ejecuta sobre
     * una instancia FixRHC del rol correspondiente (creada bajo demanda).
     * Devuelve true si reconoció y manejó la llamada, false si no aplica
     * (para que el llamador caiga al mensaje de "sin efecto" genérico).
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

    /**
     * Resuelve el nombre real pedido por instanceArg() a la instancia
     * real correspondiente — confirmado con documentación oficial de
     * Psych Engine (patrón real: instanceArg('camHUD'), instanceArg
     * ('playerStrums.members[0]')). Prioridad real: cámaras conocidas,
     * personajes reales (boyfriend/dad/gf), y como último recurso
     * cualquier sprite Lua ya registrado (_getSpr) — cubre el caso real
     * más común confirmado en producción (asignar cámaras a sprites/
     * scripts de mods reales).
     */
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

    /** Psych (parseSingleInstance/getVarInArray): sprite Lua, luego variables globales (setVar), luego cualquier campo de PlayState con ruta. */
    private function _resolveInstanceFallback(name:String):Dynamic
    {
        var spr = _getSpr(name);
        if (spr != null) return spr;
        if (PlayState.instance == null) return null;
        if (PlayState.instance.variables.exists(name)) return PlayState.instance.variables.get(name);
        try { return getNestedProperty(name, PlayState.instance); } catch(e:Dynamic) { return null; }
    }

    /**
     * Sesión 9: igual que CoolUtil.colorFromString de Psych — acepta nombre ("white"), "#RRGGBB",
     * "0xAARRGGBB" (usa los últimos 6 dígitos) y hex SIN prefijo ("FFFFFF"). Si no se puede
     * interpretar devuelve blanco.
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
        // Sesión 9: Psych (LuaUtils.cameraFromString) acepta tanto "camhud"/
        // "camother"/"camgame" (nombres documentados en la API oficial:
        // cameraShake('camHUD',...), setObjectCamera(tag,'camOther')) como
        // los alias cortos "hud"/"other"/"game". Antes solo se reconocían
        // los cortos: 'camHUD'/'camOther' caían al default camGame.
        return switch(StringTools.trim(name).toLowerCase()) {
            case "camhud", "hud":     PlayState.instance.camHUD;
            case "camother", "other": PlayState.instance.camOther;
            case "camgame", "game":   PlayState.instance.camGame;
            default:
                // Ronda 54: Psych 1.0 LuaUtils.cameraFromString -> cámara custom guardada en
                // variables (setVar / game.variables.set desde runHaxeCode). Si no, camGame.
                var custom:Dynamic = PlayState.instance.variables.get(name);
                (custom != null && Std.isOfType(custom, FlxCamera)) ? cast custom : PlayState.instance.camGame;
        };
    }

    /**
     * Type.resolveClass requiere el nombre COMPLETO con paquete
     * (ej. "chimera.backend.Conductor") — pero mods reales de Psych
     * (getPropertyFromClass/setPropertyFromClass/callMethodFromClass)
     * siempre pasan el nombre corto ("Conductor", "ClientPrefs",
     * "PlayState"), ya que en Psych esas clases viven accesibles así.
     * Sin este fallback, Type.resolveClass('Conductor') devolvía null
     * SIEMPRE, y getPropertyFromClass('Conductor','songPosition') caía
     * silenciosamente a null — causa real confirmada de mods reales
     * (shakey_arrows.lua) leyendo songPosition como nil/corrupto y
     * generando movimiento errático de las flechas del HUD.
     */
    private static var classNameCache:Map<String, Class<Dynamic>> = new Map();

    // Sesión 11: tweens con tag (Psych guarda cada tween como "tween_<tag>" en el mapa de variables
    // para poder cancelarlo con cancelTween(tag) y para que un doTween* con el mismo tag reemplace
    // al anterior). Se limpia en unloadAll().
    public static var luaTweens:Map<String, FlxTween> = new Map();
    // Ronda 97: firma (objeto + valores + duración + ease) del tween activo de cada tag (doTween*/noteTween*).
    public static var luaTweenSig:Map<String, String> = new Map();
    public static var luaTweenObj:Map<String, Dynamic> = new Map();
    // Contador para ids únicos de addHScript/addLuaScript(..., ignoreAlreadyRunning=true).
    static var _extraScriptCounter:Int = 0;

    // Sesión 11: Psych 1.0 escribe nombres de clase con su paquete ("backend.ClientPrefs",
    // "states.PlayState", "substates.GameOverSubstate"); Chimera vive bajo "chimera.*" y usa
    // "GameOverSubState" (S mayúscula). Alias de nombre corto -> clase Chimera.
    // Ronda 96: clases que solo piden los scripts por reflexión (addHaxeLibrary/callMethodFromClass/import) y que el
    // engine no referencia: sin esta referencia Haxe no las compila y Type.resolveClass devuelve null
    // (log de Cage Fight: addHaxeLibrary('StageData', 'backend') -> "no encontrada").
    static var _reflectionOnlyClasses:Array<Dynamic> = [chimera.backend.StageData];

    static var CLASS_NAME_ALIASES:Map<String, String> = [
        "GameOverSubstate" => "GameOverSubState",
        // Ronda 55n: states de Psych con otro nombre (o inexistentes) en Chimera.
        "MusicBeatSubstate" => "MusicBeatSubState",
        "PauseSubstate" => "PauseSubState",
        "MainMenuState" => "TitleState",
        "CreditsState" => "AboutState"
    ];

    // Sesión 11: campos de ClientPrefs de Psych (0.7: directos; 1.0: vía "data.") con otro
    // nombre en Chimera.
    static var CLIENT_PREFS_ALIASES:Map<String, String> = [
        "middleScroll" => "middlescroll",
        "shaders" => "shadersEnabled",
        "cacheOnGPU" => "gpuCaching",
        "camZooms" => "cameraZoomOnBeat",
        // Psych 0.7+ "antialiasing" = Chimera globalAntialiasing (ClientPrefs.antialiasing de Chimera
        // es un campo muerto: se guarda pero el motor nunca lo lee).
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

    // Paquetes/clases reales explícitamente PROHIBIDos para scripts de
    // mods — bloquea acceso real al sistema de archivos, ejecución de
    // procesos, red, y reflexión insegura, sin importar cómo se intente
    // llegar a ellos (new ClassName(), ClassName.staticMethod(), etc.).
    // Gap de seguridad real confirmado: antes resolveClassSafe no
    // filtraba NADA — un script malicioso podía en teoría resolver
    // 'sys.io.File' o 'Sys' y actuar directo sobre el sistema real del
    // usuario. Patrón real confirmado en Codename Engine (Config.hx: uso
    // real de allowlist/denylist de paquetes para HScript).
    static var DISALLOWED_CLASS_PREFIXES:Array<String> = [
        "sys.io.",       // lectura/escritura de archivos reales
        "sys.FileSystem", // listar/crear/borrar archivos y carpetas reales
        "sys.net.",      // sockets de red reales
        "sys.Http",
        "haxe.Http",
        "sys.thread.",   // crear hilos reales fuera de nuestro control
        "cpp.",          // acceso a punteros/memoria cruda real de C++
        "cs.",
        "java.",
        "python.",
        "js.Lib",        // eval/acceso a JS real (si algún día se compila a ese target)
        "openfl.filesystem.",
        "openfl.net.URLLoader",
        "openfl.desktop.NativeProcess",
    ];
    static var DISALLOWED_EXACT_CLASSES:Array<String> = [
        "Sys",              // Sys.command() ejecuta procesos reales del sistema operativo
    ];

    /**
     * Confirma si una clase real puede resolverse desde un script de mod.
     * Devuelve false para cualquier clase que coincida con un prefijo o
     * nombre exacto de la lista de bloqueo real de arriba.
     */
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
        if (className == "haxe.Json") return JsonShim; // Ronda 137: import haxe.Json -> métodos no inline
        if (classNameCache.exists(className)) return classNameCache.get(className);

        // Ronda 55r (pedido usuario): los editores no son accesibles desde gameplay/scripts de mods
        // (ni por ruta de Psych "states.editors.X" ni por la de Chimera).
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
            // Sesión 11: con nombre calificado de Psych ("backend.ClientPrefs") los candidatos de
            // abajo armaban "chimera.backend.backend.ClientPrefs" y nunca resolvían. Ahora se prueba
            // "chimera.<ruta completa>" y luego el nombre corto (último segmento) contra la lista.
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

    /**
     * Sesión 11: un paso de la ruta de propiedades de Psych (LuaUtils.getVarInArray): campo simple o
     * "campo[i][j]" con índices de Array.
     */
    /**
     * Nombre real de campo de una parte de ruta que puede traer índice
     * de array pegado (ej. "cameraPosition[0]" -> "cameraPosition") —
     * usado para lookups (sprite Lua, scriptContext) ANTES de bajar al
     * valor real vía _stepProp, que sí resuelve el índice.
     */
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
            // Ronda 52: 'length' de Array/String directo (Psych: getProperty('eventNotes.length')).
            // Reflect sobre un Array de hxcpp no garantiza exponer length -> nil y
            // "attempt to perform arithmetic on a nil value" (Stage Change Manager.lua:129).
            if (field == "length" && Std.isOfType(obj, Array)) cur = (obj : Array<Dynamic>).length;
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

    /** Sesión 11: normaliza la ruta de ClientPrefs de Psych ("data.downScroll", "middleScroll") a la de Chimera. */
    private function _normalizePrefsPath(parts:Array<String>):Void
    {
        if (parts.length > 1 && parts[0] == "data") parts.shift();
        if (parts.length > 0 && CLIENT_PREFS_ALIASES.exists(parts[0])) parts[0] = CLIENT_PREFS_ALIASES.get(parts[0]);
    }

    /**
     * Sesión 11: getPropertyFromClass con ruta de puntos, como Psych (ReflectionFunctions.hx):
     * getPropertyFromClass('states.PlayState', 'SONG.notes'), ('flixel.FlxG', 'sound.music.time'),
     * ('backend.ClientPrefs', 'data.downScroll'). Antes solo se leía UN campo directo de la clase.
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

    /** Sesión 11: setPropertyFromClass con ruta de puntos (ver _getFromClass). */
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
        var parts:Array<String> = variable.split(".");
        if (Type.getClassName(cls) == "chimera.backend.ClientPrefs")
        {
            _normalizePrefsPath(parts);
            if (parts.length == 1)
            {
                // Ronda 98: no pisar métodos (settings-mod.lua: 'saveSettings' = true) ni campos inexistentes.
                var curVal:Dynamic = null;
                try { curVal = Reflect.getProperty(cls, parts[0]); } catch (e:Dynamic) {}
                if (curVal == null || Reflect.isFunction(curVal)) return;
                // Ronda 107: escribir el mismo valor = nada que hacer (Pibby forceSettings() lo repite cada frame).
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
            // "campo[i]" al final: asigna el elemento del Array.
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

    /** Sesión 2026-09-20 (ronda 9): expuesta pública -- reusada por EventSystem.handleSetProperty (evento nativo "Set Property") en vez de duplicar el parser de rutas bracket-aware acá. */
    public function getNestedProperty(variable:String, obj:Dynamic):Dynamic
    {
        if (variable == null || obj == null) return null;
        var parts   = variable.split(".");
        var current = obj;
        // Bug real corregido (sesión 2026-09-20): usa _stepProp en vez de
        // Reflect.getProperty plano — soporta "campo[i]" en cualquier
        // parte de la ruta (ver getContextual para el detalle completo
        // y los 2 mods reales que confirmaron el gap). _stepProp ya
        // captura sus propios errores de Reflect internamente.
        for (p in parts)
        {
            if (current == null) return null;
            current = _stepProp(current, p);
        }
        return current;
    }

    /** Sesión 2026-09-20 (ronda 9): expuesta pública, mismo motivo que getNestedProperty arriba. */
    public function setNestedProperty(variable:String, value:Dynamic, obj:Dynamic):Void
    {
        if (variable == null || obj == null) return;
        var parts   = variable.split(".");
        var current = obj;
        // Bug real corregido (sesión 2026-09-20): traversal bracket-aware
        // (ver getNestedProperty/getContextual) — antes "campo[i]" en una
        // parte intermedia de la ruta rompía la navegación completa.
        for (i in 0...parts.length - 1) { if (current == null) return; current = _stepProp(current, parts[i]); }
        if (current == null) return;
        var field = parts[parts.length - 1];
        var br:Int = field.indexOf("[");
        if (br != -1)
        {
            // "campo[i]" al final de la ruta: asigna el elemento del
            // Array real, mismo patrón real ya usado por
            // setPropertyFromClass (_setToClass) — antes setProperty NO
            // tenía este caso en absoluto (solo getPropertyFromClass lo
            // soportaba), así que setProperty('x.campo[0]', v) no hacía
            // nada real.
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
        if (!Reflect.hasField(current, field) && !Reflect.isObject(current))
        {
            trace('[HScriptManager] setNestedProperty ignorado (campo inexistente): $field');
            return;
        }
        try { Reflect.setProperty(current, field, value); }
        catch(e:Dynamic) { trace('[HScriptManager] Error setNestedProperty ${field}: $e'); }
    }
}
