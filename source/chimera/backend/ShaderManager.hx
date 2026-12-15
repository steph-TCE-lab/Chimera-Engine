// Modificado por m28KING para Chimera Engine. Contiene código derivado de Psych Engine (source/shaders/ErrorHandledShader.hx) (Apache License 2.0); ver THIRD_PARTY_NOTICES.md.
package chimera.backend;

import flixel.FlxG;
import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.addons.display.FlxRuntimeShader;
import openfl.display.BitmapData;
import openfl.display.ShaderInput;
import openfl.display.ShaderParameter;
import openfl.display.ShaderParameterType;
import openfl.filters.ShaderFilter;
import openfl.filters.BitmapFilter;
import sys.io.File;
import sys.FileSystem;
using StringTools;

class ShaderManager
{
    static inline var MAX_SHADER_NAME_LENGTH:Int = 256;
    static inline var MAX_SHADER_SOURCE_CHARS:Int = 1048576;
    static inline var MAX_EXPANDED_SHADER_CHARS:Int = 2097152;
    static inline var MAX_IMPORT_SOURCE_CHARS:Int = 8388608;
    static inline var MAX_IMPORT_DEPTH:Int = 32;
    static inline var MAX_UNIFORM_ARRAY_VALUES:Int = 4096;

    public static var instance(default, null):ShaderManager = new ShaderManager();

    private var shaders:Map<String, FlxRuntimeShader> = new Map();
    private var pathCache:Map<String, String> = new Map();
    private var codeCache:Map<String, String> = new Map();
    private var rawCodeCache:Map<String, String> = new Map();
    private var activeShaderRefs:Map<String, Int> = new Map();
    private var cameraShaderRefs:haxe.ds.ObjectMap<FlxCamera, Array<ManagedShaderRef>> = new haxe.ds.ObjectMap();
    private var spriteShaderRefs:haxe.ds.ObjectMap<FlxSprite, ManagedShaderRef> = new haxe.ds.ObjectMap();
    private var activeInstanceRefs:haxe.ds.ObjectMap<FlxRuntimeShader, Int> = new haxe.ds.ObjectMap();

    static inline var SHARED_SHADER_BUDGET = "chimeraReducedShaderBudget";
    private var sharedShaderBudgetApplied:Bool = false;
    private var globalTime:Float = 0;
    private var lastResolutionWidth:Int = 0;
    private var lastResolutionHeight:Int = 0;
    public var shadersEnabled:Bool = true;

    private static var EXTENSIONS:Array<String> = [".frag", ".glsl", ".vert"];

    // Filtros de cámara neutros: para .frag conocidos (md5 del código sin comentarios ni espacios) se sabe cuándo
    // la salida es igual a la entrada y SwagCamera los omite ese frame. Los shaders desconocidos nunca se omiten.
    static var ruleByCode:Map<String, Dynamic->Bool> = new Map();
    static var flatDepthCode:String;
    static var ruleByShader:haxe.ds.ObjectMap<Dynamic, Dynamic->Bool> = new haxe.ds.ObjectMap();
    static var IDENTITY_RULES:Map<String, Dynamic->Bool> = [
        // ChromAbEffect: offsets ±strength y col *= 1 - strength*0.5
        "0fef79ae82" => function(d:Dynamic) return _u(d, "strength") == 0,
        // greyScale: mix(col, grey, strength)
        "7dae4bd0a1" => function(d:Dynamic) return _u(d, "strength") == 0,
        // MosaicEffect: if (strength == 0.0) salida = textura
        "5c7c47d357" => function(d:Dynamic) return _u(d, "strength") == 0,
        // SobelEffect: if (strength <= 0) salida = textura
        "e26fa1f516" => function(d:Dynamic) return _u(d, "strength") <= 0,
        // VignetteEffect: solo actúa si size != 0 && strength != 0
        "06816f41a1" => function(d:Dynamic) return _u(d, "size") == 0 || _u(d, "strength") == 0,
        // ColorOverrideEffect: rgb *= (red, green, blue)
        "695fdcf5cd" => function(d:Dynamic) return _u(d, "red") == 1 && _u(d, "green") == 1 && _u(d, "blue") == 1,
        // bloom: rgb*contrast + brightness; el blur solo si effect > 0
        "888b5b7bbc" => function(d:Dynamic) return _u(d, "effect") <= 0 && _u(d, "contrast") == 1 && _u(d, "brightness") == 0,
        // BlurEffect: pesos 0.2941 + 2*0.3529 = 1 con offset (strengthX, strengthY) * 1.333
        "9f703c692b" => function(d:Dynamic) return _u(d, "strengthX") == 0 && _u(d, "strengthY") == 0,
        // mirrorRepeat: con zoom 1, angle 0, x 0, y 0 el uv resultante es el original (aspect 0.5625 = 1080/1920)
        "a3d40e2669" => function(d:Dynamic) return _u(d, "zoom") == 1 && _u(d, "angle") == 0 && _u(d, "x") == 0 && _u(d, "y") == 0,
        // Variantes de Cage Fight (zshadTONICO.lua).
        // ChromAbEffect: if (strength != 0.0) {...} ; salida = textura
        "c59e0e9ba2" => function(d:Dynamic) return _u(d, "strength") == 0,
        // SobelEffect: if (strength <= 0.0) salida = textura
        "06a3e78af5" => function(d:Dynamic) return _u(d, "strength") <= 0,
        // bloom: rgb*contrast + brightness; blur solo si effect > 0
        "9c15e26fc3" => function(d:Dynamic) return _u(d, "effect") <= 0 && _u(d, "contrast") == 1 && _u(d, "brightness") == 0,
        // mirrorRepeat: zoom 1, angle 0, x 0, y 0 -> uv original
        "8bbe091e1d" => function(d:Dynamic) return _u(d, "zoom") == 1 && _u(d, "angle") == 0 && _u(d, "x") == 0 && _u(d, "y") == 0,
        // barrelblur: uv como mirrorRepeat y el barrel solo si barrel != 0
        "df4b7e17ec" => function(d:Dynamic) return _u(d, "barrel") == 0 && _u(d, "zoom") == 1 && _u(d, "angle") == 0 && _u(d, "x") == 0 && _u(d, "y") == 0,
        // Gaussian Blur: if (strength != 0.0) {...}
        "99943aeea1" => function(d:Dynamic) return _u(d, "strength") == 0,
        // EyeFishEffect: power == 0 -> uv = coordenada original
        "75994b8671" => function(d:Dynamic) return _u(d, "power") == 0,
        // WaveBurstEffect: desplazamiento = (sin(...) + rand) * strength
        "e8c2604b15" => function(d:Dynamic) return _u(d, "strength") == 0,
        // scanline: mix(col, scanline, strength)
        "d0ad994726" => function(d:Dynamic) return _u(d, "strength") == 0
    ];

    /** Valor float de un uniform; sin asignar = 0 (default GLSL); uniform inexistente = NaN (nunca neutro). */
    static function _u(d:Dynamic, name:String):Float
    {
        var p:Dynamic = Reflect.field(d, name);
        if (p == null) return Math.NaN;
        var v:Array<Dynamic> = p.value;
        if (v == null || v.length == 0) return 0;
        var x:Dynamic = v[0];
        if (x == null) return 0;
        if (Std.isOfType(x, Bool)) return x ? 1 : 0;
        return x;
    }

    static function _fingerprint(raw:String):String
    {
        var s = ~/\/\*[\s\S]*?\*\//g.replace(raw, "");
        s = ~/\/\/[^\n]*/g.replace(s, "");
        s = ~/\s+/g.replace(s, "");
        return haxe.crypto.Md5.encode(s).substr(0, 10);
    }

    static function _registerRule(shader:Dynamic, code:String):Void
    {
        if (shader == null || code == null) return;
        if (flatDepthCode != null && code == flatDepthCode)
            (cast shader : ErrorHandledShader.ErrorHandledRuntimeShader).retryFragment = useOriginalDepth;
        _aliasReservedUniforms(shader, code);
        if (code.contains(SHARED_SHADER_BUDGET)) applySharedShaderBudget(shader, ClientPrefs.sharedGraphicsMemory);
        var r = ruleByCode.get(code);
        if (r != null) ruleByShader.set(shader, r);
    }

    public static function isIdentityShader(shader:Dynamic):Bool
    {
        if (shader == null) return false;
        if (Std.isOfType(shader, chimera.backend.ErrorHandledShader.ErrorHandledRuntimeShader)
            && (cast shader : chimera.backend.ErrorHandledShader.ErrorHandledRuntimeShader).compileFailed) return true;
        var r = ruleByShader.get(shader);
        if (r == null) return false;
        try { var d:Dynamic = shader.data; return d != null && r(d); }
        catch (e:Dynamic) { return false; }
    }

    public function new() {}

    public function isEnabled():Bool
    {
        return shadersEnabled && ClientPrefs.shadersEnabled;
    }

    public function setEnabled(enabled:Bool):Void
    {
        shadersEnabled = enabled;
        if (!isEnabled())
        {
            clearManagedEffects();
            LegacyShaderEffects.clearActiveEffects();
        }
    }

    public function syncEnabledState():Void
    {
        if (!isEnabled())
        {
            clearManagedEffects();
            LegacyShaderEffects.clearActiveEffects();
        }
    }

    public function initLuaShader(name:String, ?glslVersion:Int = 120):Bool
    {
        if (name == null || name.length == 0 || !isEnabled()) return false;
        if (shaders.exists(name)) return true;

        var code = getShaderCode(name);
        if (code == null)
        {
            trace('[ShaderManager] initLuaShader: No se encontró el shader "$name"');
            return false;
        }

        return compileAndStore(name, code);
    }

    public function loadShader(id:String, pathOrName:String):FlxRuntimeShader
    {
        if (!isEnabled() || id == null || id.length == 0) return null;
        if (shaders.exists(id)) return shaders.get(id);

        var code:String = null;
        if (pathOrName != null)
        {
            var raw = readAllowedShaderFile(pathOrName);
            if (raw != null)
            {
                code = preprocessShaderCode(raw, [id], 0);
            }
            else
            {
                code = getShaderCode(pathOrName);
                if (code == null) code = getShaderCode(id);
            }
        }
        else
        {
            code = getShaderCode(id);
        }

        if (code == null)
        {
            trace('[ShaderManager] loadShader: No se encontró el shader para "$pathOrName"');
            return null;
        }

        compileAndStore(id, code);
        return shaders.get(id);
    }

    /** Registra un shader desde código embebido (sin buscar archivos ni nombres en mods). */
    public function loadBuiltin(id:String, code:String):FlxRuntimeShader
    {
        if (!isEnabled()) return null;
        if (shaders.exists(id)) return shaders.get(id);
        if (code == null || code.length > MAX_SHADER_SOURCE_CHARS) return null;
        var processed = preprocessShaderCode(code, [id], 0);
        if (processed == null || !compileAndStore(id, processed)) return null;
        return shaders.get(id);
    }

    /** Instancia nueva por objeto (Psych setSpriteShader): cada sprite tiene sus propios uniforms. null si no existe. */
    public function createInstance(name:String):FlxRuntimeShader
    {
        if (!isEnabled() || name == null) return null;
        var code = getShaderCode(name);
        if (code == null) return null;
        try
        {
            var shader = new chimera.backend.ErrorHandledShader.ErrorHandledRuntimeShader(name, code);
            shader.onError = function(error:Dynamic) {
                trace('[ShaderManager] Fallo real de compilación GLSL en "$name": $error');
            };
            _registerRule(shader, code);
            return shader;
        }
        catch (e:Dynamic)
        {
            trace('[ShaderManager] Error creando instancia de "$name": $e');
            return null;
        }
    }

    /**
     * initShader(nombre, clase) de forks de Psych (Voiid Chronicles, VS Matt): la clase Haxe del efecto no existe acá;
     * se usa el .frag del mod con ese nombre (exacto, sin "Effect" o en minúsculas), con las propiedades como uniforms.
     */
    public function initEffectShader(id:String, effectClass:String):Bool
    {
        if (!isEnabled() || id == null || id.length == 0 || effectClass == null) return false;
        if (shaders.exists(id)) return true;
        var base = effectClass;
        var dot = base.lastIndexOf(".");
        if (dot != -1) base = base.substr(dot + 1);
        var cands:Array<String> = [base];
        if (base.endsWith("Effect") && base.length > 6)
        {
            var s = base.substr(0, base.length - 6);
            cands.push(s.charAt(0).toLowerCase() + s.substr(1));
            cands.push(s);
            cands.push(s.toLowerCase());
        }
        cands.push(base.toLowerCase());
        for (c in cands)
        {
            var code = getShaderCode(c);
            if (code != null) return compileAndStore(id, code);
        }
        return false;
    }

    public function setUniform(id:String, prop:String, value:Dynamic):Bool
    {
        return setShaderValueOn(shaders.get(id), prop, value);
    }

    public function getUniformFloat(id:String, prop:String):Null<Float>
    {
        var s = shaders.get(id);
        if (s == null || s.data == null || prop == null) return null;
        try
        {
            var p = getShaderParameter(s, prop);
            if (p == null) return null;
            var cur:Array<Dynamic> = p.value;
            if (cur == null || cur.length == 0) return null;
            if (Std.isOfType(cur[0], Bool)) return cur[0] ? 1.0 : 0.0;
            var f:Float = cur[0];
            return Math.isNaN(f) || !Math.isFinite(f) ? null : f;
        }
        catch (e:Dynamic) { return null; }
    }

    public function getShader(id:String):FlxRuntimeShader
    {
        return shaders.get(id);
    }

    public function hasShader(id:String):Bool
    {
        return shaders.exists(id);
    }

    public function setShaderFloat(name:String, prop:String, value:Float):Bool
    {
        return setShaderFloatOn(shaders.get(name), prop, value);
    }

    public function setShaderInt(name:String, prop:String, value:Int):Bool
    {
        return setShaderIntOn(shaders.get(name), prop, value);
    }

    public function setShaderBool(name:String, prop:String, value:Bool):Bool
    {
        return setShaderBoolOn(shaders.get(name), prop, value);
    }

    public function setShaderFloatArray(name:String, prop:String, values:Array<Float>):Bool
    {
        return setShaderFloatArrayOn(shaders.get(name), prop, cast values);
    }

    public static function setShaderValueOn(shader:FlxRuntimeShader, prop:String, value:Dynamic):Bool
    {
        if (shader == null || prop == null || shader.data == null) return false;
        if (Std.isOfType(value, Bool)) return writeShaderValue(shader, prop, [value]);
        var numeric = toFiniteFloat(value);
        if (numeric == null) return false;
        var field = getShaderParameter(shader, prop);
        if (field == null) return false;
        var current:Array<Dynamic> = null;
        try current = Reflect.getProperty(field, "value") catch (e:Dynamic) return false;
        var isBool = current != null && current.length > 0 && Std.isOfType(current[0], Bool);
        return writeShaderValue(shader, prop, [isBool ? numeric != 0 : numeric]);
    }

    public static function setShaderFloatOn(shader:FlxRuntimeShader, prop:String, value:Float):Bool
    {
        if (!Math.isFinite(value)) return false;
        return writeShaderValue(shader, prop, [value]);
    }

    public static function setShaderIntOn(shader:FlxRuntimeShader, prop:String, value:Int):Bool
    {
        return setShaderIntValueOn(shader, prop, value);
    }

    public static function setShaderIntValueOn(shader:FlxRuntimeShader, prop:String, value:Dynamic):Bool
    {
        var number = toFiniteFloat(value);
        if (number == null || number < -2147483648.0 || number > 2147483647.0) return false;
        return writeShaderValue(shader, prop, [Std.int(number)]);
    }

    public static function setShaderBoolOn(shader:FlxRuntimeShader, prop:String, value:Bool):Bool
    {
        return writeShaderValue(shader, prop, [value]);
    }

    public static function setShaderFloatArrayOn(shader:FlxRuntimeShader, prop:String, values:Array<Dynamic>):Bool
    {
        return setShaderArrayOn(shader, prop, values, "float");
    }

    public static function setShaderIntArrayOn(shader:FlxRuntimeShader, prop:String, values:Array<Dynamic>):Bool
    {
        return setShaderArrayOn(shader, prop, values, "int");
    }

    public static function setShaderBoolArrayOn(shader:FlxRuntimeShader, prop:String, values:Array<Dynamic>):Bool
    {
        return setShaderArrayOn(shader, prop, values, "bool");
    }

    public static function setShaderSampler2DOn(shader:FlxRuntimeShader, prop:String, bitmap:openfl.display.BitmapData):Bool
    {
        if (shader == null || shader.data == null || prop == null || bitmap == null) return false;
        var field = getShaderParameter(shader, prop);
        if (field == null) return false;
        try
        {
            if (chimera.codename.CodenameShader.paramKind(field) != "input") return false;
            var input:ShaderInput<BitmapData> = cast field;
            input.input = bitmap;
            return true;
        }
        catch (e:Dynamic) return false;
    }

    private static function setShaderArrayOn(shader:FlxRuntimeShader, prop:String, values:Array<Dynamic>, kind:String):Bool
    {
        if (values == null || values.length == 0 || values.length > MAX_UNIFORM_ARRAY_VALUES) return false;
        var checked:Array<Dynamic> = [];
        for (value in values)
        {
            switch (kind)
            {
                case "bool":
                    if (Std.isOfType(value, Bool)) checked.push(value);
                    else if (Std.isOfType(value, String) && (cast(value, String).toLowerCase() == "true" || cast(value, String).toLowerCase() == "false"))
                        checked.push(cast(value, String).toLowerCase() == "true");
                    else
                    {
                        var f = toFiniteFloat(value);
                        if (f == null) return false;
                        checked.push(f != 0);
                    }
                case "int":
                    var f = toFiniteFloat(value);
                    if (f == null || f < -2147483648.0 || f > 2147483647.0) return false;
                    checked.push(Std.int(f));
                default:
                    var f = toFiniteFloat(value);
                    if (f == null) return false;
                    checked.push(f);
            }
        }
        return writeShaderValue(shader, prop, checked);
    }

    private static function writeShaderValue(shader:FlxRuntimeShader, prop:String, values:Array<Dynamic>):Bool
    {
        if (shader == null || shader.data == null || prop == null || values == null || values.length == 0 || values.length > MAX_UNIFORM_ARRAY_VALUES) return false;
        var field = getShaderParameter(shader, prop);
        if (field == null) return false;
        try
        {
            // hxcpp does not implement Reflect.hasField on OpenFL's typed ShaderParameter.
            var type:ShaderParameterType = Reflect.field(field, "type");
            if (type == null) return false;
            Reflect.setProperty(field, "value", values);
            var flag = automaticUniformFlag(prop);
            if (flag != 0 && Std.isOfType(shader, ErrorHandledShader.ErrorHandledRuntimeShader))
                (cast shader : ErrorHandledShader.ErrorHandledRuntimeShader).manualUniformMask |= flag;
            return true;
        }
        catch (e:Dynamic) return false;
    }

    private static function getShaderParameter(shader:FlxRuntimeShader, prop:String):Dynamic
    {
        if (shader == null || shader.data == null || prop == null) return null;
        try return Reflect.field(shader.data, uniformName(shader, prop)) catch (e:Dynamic) return null;
    }

    private static function toFiniteFloat(value:Dynamic):Null<Float>
    {
        try
        {
            var result:Float;
            if (Std.isOfType(value, String)) result = Std.parseFloat(cast value);
            else if (Std.isOfType(value, Int) || Std.isOfType(value, Float)) result = value;
            else return null;
            return Math.isNaN(result) || !Math.isFinite(result) ? null : result;
        }
        catch (e:Dynamic) return null;
    }

    public function applyShaderToCamera(shaderId:String, ?camera:FlxCamera, clearOthers:Bool = true):Void
    {
        var shader = isEnabled() ? getOrLoadShader(shaderId) : null;
        applyShaderInstanceToCamera(shaderId, shader, camera, clearOthers, false);
    }

    public function applyShaderInstanceToCamera(shaderId:String, shader:FlxRuntimeShader, ?camera:FlxCamera, clearOthers:Bool = true, isInstance:Bool = true):Void
    {
        if (!isEnabled() || shader == null) return;
        if (camera == null) camera = FlxG.camera;
        if (camera == null) return;

        if (clearOthers)
        {
            releaseCameraRefs(camera);
            var filter = new ShaderFilter(shader);
            camera.filters = [filter];
            registerCameraRef(camera, { id: shaderId, shader: shader, filter: filter, isInstance: isInstance });
            return;
        }

        var filters = camera.filters != null ? camera.filters.copy() : [];
        var alreadyExists = false;
        for (filter in filters)
        {
            if (Std.isOfType(filter, ShaderFilter))
            {
                var sf:ShaderFilter = cast filter;
                if (sf.shader == shader) { alreadyExists = true; break; }
            }
        }
        if (!alreadyExists)
        {
            var filter = new ShaderFilter(shader);
            filters.push(filter);
            camera.filters = filters;
            registerCameraRef(camera, { id: shaderId, shader: shader, filter: filter, isInstance: isInstance });
        }
    }

    public function removeShaderFromCamera(shaderId:String, ?camera:FlxCamera):Void
    {
        if (camera == null) camera = FlxG.camera;
        if (camera == null) return;
        var shader = shaders.get(shaderId);
        var filters = camera.filters;
        if (filters == null) return;
        var tracked = cameraShaderRefs.get(camera);
        var refsToRelease:Array<ManagedShaderRef> = [];
        if (tracked != null)
            for (ref in tracked)
                if (ref.id == shaderId) refsToRelease.push(ref);

        var matches:Array<FlxRuntimeShader> = [];
        if (shader != null) matches.push(shader);
        for (ref in refsToRelease)
            if (matches.indexOf(ref.shader) == -1) matches.push(ref.shader);

        var changed = false;
        var kept:Array<BitmapFilter> = [];
        for (filter in filters)
        {
            var remove = false;
            for (ref in refsToRelease)
                if (filter == ref.filter) { remove = true; break; }
            if (!remove && Std.isOfType(filter, ShaderFilter))
            {
                var sf:ShaderFilter = cast filter;
                if (matches.indexOf(cast sf.shader) != -1) remove = true;
            }
            if (remove) changed = true;
            else kept.push(filter);
        }
        if (changed) camera.filters = kept;
        for (ref in refsToRelease) releaseManagedRef(ref);
        if (tracked != null && refsToRelease.length > 0)
        {
            for (ref in refsToRelease) tracked.remove(ref);
            if (tracked.length == 0) cameraShaderRefs.remove(camera);
        }
    }

    public function clearShadersFromCamera(?camera:FlxCamera):Void
    {
        if (camera == null) camera = FlxG.camera;
        if (camera == null) return;
        camera.filters = [];
        releaseCameraRefs(camera);
    }

    public function applyShaderToSprite(shaderId:String, sprite:FlxSprite):Bool
    {
        if (!isEnabled() || sprite == null) return false;
        var shader = getOrLoadShader(shaderId);
        if (shader == null) return false;
        releaseSpriteRef(sprite);
        sprite.shader = shader;
        incrementRef(shaderId);
        spriteShaderRefs.set(sprite, { id: shaderId, shader: shader, filter: null, isInstance: false });
        return true;
    }

    public function applyShaderInstanceToSprite(shaderId:String, sprite:FlxSprite, shader:FlxRuntimeShader):Bool
    {
        if (!isEnabled() || sprite == null || shader == null) return false;
        releaseSpriteRef(sprite);
        sprite.shader = shader;
        retainInstance(shader);
        spriteShaderRefs.set(sprite, { id: shaderId, shader: shader, filter: null, isInstance: true });
        return true;
    }

    public function removeShaderFromSprite(sprite:FlxSprite):Void
    {
        if (sprite == null) return;
        releaseSpriteRef(sprite);
        sprite.shader = null;
    }

    // Individual shaders opt in with a scalar uniform. Third-party shaders keep their original path.
    private static function applySharedShaderBudget(shader:FlxRuntimeShader, shared:Bool):Void
    {
        var parameter = getShaderParameter(shader, SHARED_SHADER_BUDGET);
        if (parameter != null && parameter.type == ShaderParameterType.FLOAT)
        {
            var typed:ShaderParameter<Float> = cast parameter;
            typed.value = [shared ? 1.0 : 0.0];
        }
    }

    public function update(elapsed:Float):Void
    {
        if (!isEnabled())
        {
            clearManagedEffects();
            LegacyShaderEffects.clearActiveEffects();
            return;
        }
        if (!Math.isFinite(elapsed) || elapsed < 0) elapsed = 0;
        pruneManagedEffects();
        if (sharedShaderBudgetApplied != ClientPrefs.sharedGraphicsMemory)
        {
            sharedShaderBudgetApplied = ClientPrefs.sharedGraphicsMemory;
            for (shader in shaders) applySharedShaderBudget(shader, sharedShaderBudgetApplied);
            for (shader in activeInstanceRefs.keys()) applySharedShaderBudget(shader, sharedShaderBudgetApplied);
        }
        var previousTime = globalTime;
        globalTime += elapsed;
        for (id in activeShaderRefs.keys())
        {
            var shader = shaders.get(id);
            if (shader != null) updateShaderUniforms(shader, previousTime);
        }
        for (shader in activeInstanceRefs.keys()) updateShaderUniforms(shader, previousTime);
        lastResolutionWidth = FlxG.width;
        lastResolutionHeight = FlxG.height;
    }

    private function updateShaderUniforms(shader:FlxRuntimeShader, previousTime:Float):Void
    {
        try
        {
            var data = shader.data;
            if (data == null) return;
            var managed:ErrorHandledShader.ErrorHandledRuntimeShader = Std.downcast(shader, ErrorHandledShader.ErrorHandledRuntimeShader);
            var manual = managed != null ? managed.manualUniformMask : 0;
            var lastTime = managed != null ? managed.lastAutomaticTime : previousTime;
            if ((manual & automaticUniformFlag("iTime")) == 0) updateTimeUniform(Reflect.field(data, "iTime"), lastTime);
            if ((manual & automaticUniformFlag("time")) == 0) updateTimeUniform(Reflect.field(data, "time"), lastTime);
            if ((manual & automaticUniformFlag("uTime")) == 0) updateTimeUniform(Reflect.field(data, "uTime"), lastTime);
            if ((manual & automaticUniformFlag("iResolution")) == 0)
                updateResolutionUniform(Reflect.field(data, "iResolution"), managed != null ? managed.lastAutomaticWidth : lastResolutionWidth,
                    managed != null ? managed.lastAutomaticHeight : lastResolutionHeight);
            if (managed != null)
            {
                managed.lastAutomaticTime = globalTime;
                managed.lastAutomaticWidth = FlxG.width;
                managed.lastAutomaticHeight = FlxG.height;
            }
        }
        catch(e:Dynamic) {}
    }

    static inline function automaticUniformFlag(name:String):Int
    {
        return switch (name)
        {
            case "iTime": 1;
            case "time": 2;
            case "uTime": 4;
            case "iResolution": 8;
            default: 0;
        }
    }

    // Advance defaults only while they still hold the previous automatic values.
    inline function updateTimeUniform(parameter:Dynamic, previousTime:Float):Void
    {
        if (parameter == null || parameter.type != ShaderParameterType.FLOAT) return;
        var typed:ShaderParameter<Float> = cast parameter;
        var values = typed.value;
        if (values == null || values.length == 0) typed.value = [globalTime];
        else if (values.length == 1 && values[0] == previousTime) values[0] = globalTime;
    }

    function updateResolutionUniform(parameter:Dynamic, lastWidth:Int, lastHeight:Int):Void
    {
        if (parameter == null) return;
        var type:ShaderParameterType = parameter.type;
        if (type != ShaderParameterType.FLOAT2 && type != ShaderParameterType.FLOAT3) return;
        var typed:ShaderParameter<Float> = cast parameter;
        var values = typed.value;
        var dimensions = type == ShaderParameterType.FLOAT3 ? 3 : 2;
        if (values == null || values.length == 0)
            typed.value = dimensions == 3 ? [FlxG.width, FlxG.height, 1.0] : [FlxG.width, FlxG.height];
        else if (values.length == dimensions && values[0] == lastWidth && values[1] == lastHeight
            && (dimensions == 2 || values[2] == 1.0))
        {
            values[0] = FlxG.width;
            values[1] = FlxG.height;
        }
    }

    private function pruneManagedEffects():Void
    {
        var emptyCameras:Array<FlxCamera> = null;
        for (camera in cameraShaderRefs.keys())
        {
            var refs = cameraShaderRefs.get(camera);
            if (refs == null) continue;
            var filters = camera.filters;
            var i = refs.length;
            while (i > 0)
            {
                var ref = refs[--i];
                if (filters == null || filters.indexOf(ref.filter) == -1)
                {
                    refs.splice(i, 1);
                    releaseManagedRef(ref);
                }
            }
            if (refs.length == 0)
            {
                if (emptyCameras == null) emptyCameras = [];
                emptyCameras.push(camera);
            }
        }
        if (emptyCameras != null) for (camera in emptyCameras) cameraShaderRefs.remove(camera);
        var detached:Array<FlxSprite> = null;
        for (sprite in spriteShaderRefs.keys())
        {
            var ref = spriteShaderRefs.get(sprite);
            if (sprite != null && ref != null && sprite.shader != ref.shader)
            {
                if (detached == null) detached = [];
                detached.push(sprite);
            }
        }
        if (detached != null) for (sprite in detached) releaseSpriteRef(sprite);
    }

    public function clearInstancesOnly():Void
    {
        clearManagedEffects();
        ruleByShader = new haxe.ds.ObjectMap();
        shaders.clear();
        activeShaderRefs.clear();
    }

    public function clearAll():Void
    {
        flatDepthCode = null;
        clearManagedEffects();
        ruleByShader = new haxe.ds.ObjectMap();
        shaders.clear();
        pathCache.clear();
        codeCache.clear();
        rawCodeCache.clear();
        activeShaderRefs.clear();
    }

    private function getOrLoadShader(id:String):FlxRuntimeShader
    {
        if (!isEnabled() || id == null || id.length == 0) return null;
        if (shaders.exists(id)) return shaders.get(id);
        if (initLuaShader(id)) return shaders.get(id);
        return null;
    }

    private function registerCameraRef(camera:FlxCamera, ref:ManagedShaderRef):Void
    {
        var refs = cameraShaderRefs.get(camera);
        if (refs == null) { refs = []; cameraShaderRefs.set(camera, refs); }
        refs.push(ref);
        retainManagedRef(ref);
    }

    private function releaseCameraRefs(camera:FlxCamera):Void
    {
        var refs = cameraShaderRefs.get(camera);
        if (refs == null) return;
        cameraShaderRefs.remove(camera);
        for (ref in refs) releaseManagedRef(ref);
    }

    private function retainManagedRef(ref:ManagedShaderRef):Void
    {
        if (ref == null || ref.shader == null) return;
        if (ref.isInstance) retainInstance(ref.shader);
        else incrementRef(ref.id);
    }

    private function releaseManagedRef(ref:ManagedShaderRef):Void
    {
        if (ref == null || ref.shader == null) return;
        if (ref.isInstance) releaseInstance(ref.shader);
        else decrementRef(ref.id);
    }

    private function releaseSpriteRef(sprite:FlxSprite):Void
    {
        var ref = spriteShaderRefs.get(sprite);
        if (ref == null) return;
        spriteShaderRefs.remove(sprite);
        if (sprite.shader == ref.shader) sprite.shader = null;
        releaseManagedRef(ref);
    }

    private function clearManagedEffects():Void
    {
        for (camera in [for (camera in cameraShaderRefs.keys()) camera])
        {
            var refs = cameraShaderRefs.get(camera);
            if (camera != null && camera.filters != null && refs != null)
            {
                var filters:Array<BitmapFilter> = [];
                for (filter in camera.filters)
                {
                    var owned = false;
                    for (ref in refs)
                        if (filter == ref.filter) { owned = true; break; }
                    if (!owned) filters.push(filter);
                }
                camera.filters = filters;
            }
            releaseCameraRefs(camera);
        }
        for (sprite in [for (sprite in spriteShaderRefs.keys()) sprite])
            if (sprite != null) releaseSpriteRef(sprite);
        activeShaderRefs.clear();
        activeInstanceRefs = new haxe.ds.ObjectMap();
    }

    private function retainInstance(shader:FlxRuntimeShader):Void
    {
        if (shader == null) return;
        var count = activeInstanceRefs.exists(shader) ? activeInstanceRefs.get(shader) : 0;
        activeInstanceRefs.set(shader, count + 1);
    }

    private function releaseInstance(shader:FlxRuntimeShader):Void
    {
        if (shader == null || !activeInstanceRefs.exists(shader)) return;
        var count = activeInstanceRefs.get(shader) - 1;
        if (count <= 0) activeInstanceRefs.remove(shader);
        else activeInstanceRefs.set(shader, count);
    }

    private function getShaderCode(name:String):String
    {
        var baseName = normalizeShaderName(name);
        if (baseName == null) return null;
        baseName = stripShaderExtension(baseName);
        if (codeCache.exists(baseName))
            return codeCache.get(baseName);

        return loadShaderCode(baseName, [], 0);
    }

    private function loadShaderCode(baseName:String, includedKeys:Array<String>, depth:Int):String
    {
        if (baseName == null || depth > MAX_IMPORT_DEPTH || containsShaderName(includedKeys, baseName))
        {
            if (baseName != null && containsShaderName(includedKeys, baseName)) trace('[ShaderManager] Import GLSL circular rechazado: "$baseName"');
            return null;
        }
        if (codeCache.exists(baseName)) return codeCache.get(baseName);

        var rawCode = getRawShaderCode(baseName);
        if (rawCode == null || rawCode.length > MAX_SHADER_SOURCE_CHARS) return null;
        var stack = includedKeys.copy();
        stack.push(baseName);
        var renderCode = rawCode;
        if (baseName.toLowerCase() == "raymarchdeptheffect")
            renderCode = optimizeFlatDepth(rawCode);
        var expanded = resolveShaderImports(renderCode, stack, depth, [0]);
        if (expanded == null || expanded.length > MAX_EXPANDED_SHADER_CHARS) return null;
        var processedCode = preprocessShaderCode(expanded, stack, depth, true);
        if (processedCode == null || processedCode.length > MAX_EXPANDED_SHADER_CHARS) return null;

        codeCache.set(baseName, processedCode);
        if (renderCode != rawCode) flatDepthCode = processedCode;
        try { var fp = _fingerprint(rawCode); if (IDENTITY_RULES.exists(fp)) ruleByCode.set(processedCode, IDENTITY_RULES.get(fp)); } catch (e:Dynamic) {}
        return processedCode;
    }

    private function getRawShaderCode(baseName:String):String
    {
        if (baseName == null) return null;
        if (rawCodeCache.exists(baseName)) return rawCodeCache.get(baseName);
        var path = findShaderPath(baseName);
        if (path == null) return null;
        var raw = readFile(path);
        if (raw == null || raw.length > MAX_SHADER_SOURCE_CHARS) return null;
        rawCodeCache.set(baseName, raw);
        return raw;
    }

    // In the flat box the texture changes the returned color/alpha only. March to the
    // same last point, then ask the original scene function for its exact surface color.
    static function optimizeFlatDepth(raw:String):String
    {
        var source = raw.replace("\r\n", "\n");
        if (haxe.crypto.Sha256.encode(source) != "37ab54f85a30baf0c4249afbda4147467371379a09921f480873e19fc575a631")
            return raw;
        var start = "Surface rayMarch(vec3 ro, vec3 rd) {";
        return source.replace(start, start + "
            #ifndef CHIMERA_ORIGINAL_DEPTH
            if (boxDepth == 0.0) {
                float rad = PI / 180.0;
                mat3 rot = rotateZ(boxAngleZ0*rad) * rotateX(boxAngleX0*rad) * rotateY(boxAngleY0*rad);
                vec3 offset = vec3(boxX0, boxY0, boxZ0);
                float depth = MIN_DIST;
                vec3 p = ro;
                for (int i = 0; i < MAX_MARCHING_STEPS; i++) {
                    p = ro + depth * rd;
                    vec3 local = (p - offset) * rot;
                    local.z *= g;
                    vec3 q = abs(local) - vec3(1.0, ASPECTRATIOINV, 0.01);
                    float d = length(max(q,0.0)) + min(max(q.x,max(q.y,q.z)),0.0);
                    depth += d;
                    if (d < PRECISION || depth > MAX_DIST) break;
                }
                Surface hit = scene(p);
                hit.sd = depth;
                return hit;
            }
            #endif
        ");
    }

    static function useOriginalDepth(fragment:String):String
        return "#define CHIMERA_ORIGINAL_DEPTH\n" + fragment;

    public function resolveEditorShaderPath(baseName:String):String return findShaderPath(baseName);

    private function findShaderPath(baseName:String):String
    {
        baseName = normalizeShaderName(baseName);
        if (baseName == null) return null;
        if (pathCache.exists(baseName))
        {
            var cached = pathCache.get(baseName);
            if (cached != null && FileSystem.exists(cached))
                return cached;
        }

        var folders:Array<String> = [];
        var activeMod = chimera.backend.ModContext.activeModDir;
        if (activeMod != null && activeMod.length > 0 && normalizeShaderName(activeMod) != null)
        {
            folders.push(Mods.getModsFolder() + activeMod + "/shaders/");
            for (l in Mods.getContentLayers(activeMod))
                if (normalizeShaderName(l) != null) folders.push(Mods.getModsFolder() + l + "/shaders/");
            // Los .frag de eventos y notas custom viven junto a su script, no en shaders/.
            folders.push(Mods.getModsFolder() + activeMod + "/custom_events/");
            folders.push(Mods.getModsFolder() + activeMod + "/custom_notetypes/");
        }
        folders.push("assets/shaders/");
        folders.push("shaders/");

        for (folder in folders)
        {
            for (ext in EXTENSIONS)
            {
                var path = folder + baseName + ext;
                if (FileSystem.exists(path))
                {
                    pathCache.set(baseName, path);
                    return path;
                }
            }

            // Fallback sin distinguir mayúsculas: FileSystem.exists() puede ser case-sensitive según el target.
            if (FileSystem.exists(folder))
            {
                try
                {
                    for (file in FileSystem.readDirectory(folder))
                    {
                        var lowerFile = file.toLowerCase();
                        for (ext in EXTENSIONS)
                        {
                            if (lowerFile == (baseName.toLowerCase() + ext))
                            {
                                var realPath = folder + file;
                                pathCache.set(baseName, realPath);
                                trace('[ShaderManager] Encontrado por búsqueda case-insensitive: "$baseName" -> "$realPath"');
                                return realPath;
                            }
                        }
                    }
                }
                catch (e:Dynamic) {}
            }
        }

        var p = Paths.shader(baseName + ".frag");
        if (p != null && FileSystem.exists(p))
        {
            pathCache.set(baseName, p);
            return p;
        }
        return null;
    }

    private function readFile(path:String):String
    {
        if (path == null) return null;
        try
        {
            #if sys
            if (FileSystem.exists(path))
            {
                if (FileSystem.stat(path).size > MAX_SHADER_SOURCE_CHARS) return null;
                return File.getContent(path);
            }
            #end
        }
        catch(e:Dynamic) {}
        return null;
    }

    private function readAllowedShaderFile(path:String):String
    {
        var normalized = normalizeShaderName(path);
        if (normalized == null) return null;
        var lower = normalized.toLowerCase();
        var modsFolder = Mods.getModsFolder();
        var modsRoot = modsFolder != null ? StringTools.replace(modsFolder, "\\", "/").toLowerCase() : "";
        while (modsRoot.startsWith("./")) modsRoot = modsRoot.substr(2);
        if (modsRoot.length > 0 && !modsRoot.endsWith("/")) modsRoot += "/";
        var hasShaderExtension = false;
        for (ext in EXTENSIONS)
            if (lower.endsWith(ext)) { hasShaderExtension = true; break; }
        if (!hasShaderExtension) return null;
        var allowed = lower.startsWith("assets/shaders/") || lower.startsWith("shaders/")
            || (modsRoot.length > 0 && lower.startsWith(modsRoot));
        if (!allowed) return null;
        return readFile(normalized);
    }

    public static function normalizeShaderName(name:String):String
    {
        if (name == null || name.length == 0 || name.length > MAX_SHADER_NAME_LENGTH) return null;
        var normalized = StringTools.replace(name, "\\", "/");
        if (normalized.startsWith("/") || new EReg("^[A-Za-z]:", "").match(normalized)) return null;
        if (new EReg("[\\x00-\\x1F<>:\"|?*]", "").match(normalized)) return null;
        var parts = normalized.split("/");
        for (part in parts)
            if (part.length == 0 || part == "." || part == "..") return null;
        return normalized;
    }

    private static function stripShaderExtension(name:String):String
    {
        for (ext in EXTENSIONS)
            if (name.endsWith(ext)) return name.substr(0, name.length - ext.length);
        return name;
    }

    private function compileAndStore(id:String, code:String):Bool
    {
        if (id == null || id.length == 0 || code == null || code.length > MAX_EXPANDED_SHADER_CHARS) return false;
        try
        {
            // ErrorHandledRuntimeShader (portado de Psych Engine): captura los fallos de compilación GLSL que ocurren dentro de
            // __createGLProgram, que un try/catch de Haxe no garantiza atrapar.
            var shader = new chimera.backend.ErrorHandledShader.ErrorHandledRuntimeShader(id, code);
            shader.onError = function(error:Dynamic) {
                trace('[ShaderManager] Fallo real de compilación GLSL en "$id": $error');
            };
            shaders.set(id, shader);
            _registerRule(shader, code);
            return true;
        }
        catch(e:Dynamic)
        {
            trace('[ShaderManager] Error compilando shader "$id": $e');
            return false;
        }
    }

    /**
     * Resuelve #import/#include en GLSL (patrón de Codename, FunkinShaderSourceAssembler.__appendIncludes).
     * Acepta "archivo", 'archivo', <archivo> o sin delimitador; includedKeys evita los imports circulares.
     */
    private function resolveShaderImports(code:String, includedKeys:Array<String>, depth:Int, totalChars:Array<Int>):String
    {
        if (code == null || depth > MAX_IMPORT_DEPTH || totalChars == null || totalChars.length == 0) return null;
        totalChars[0] += code.length;
        if (code.length > MAX_SHADER_SOURCE_CHARS || totalChars[0] > MAX_IMPORT_SOURCE_CHARS) return null;
        if (code.indexOf("#import") == -1 && code.indexOf("#include") == -1) return code;

        var importRe = ~/#(?:import|include)\s+(?:"([^"]+)"|'([^']+)'|<([^>]+)>|(\S+))/;
        var result = code;
        var maxIterations = 50;
        while (importRe.match(result))
        {
            if (maxIterations-- <= 0) return null;
            var key = importRe.matched(1);
            if (key == null || key.length == 0) key = importRe.matched(2);
            if (key == null || key.length == 0) key = importRe.matched(3);
            if (key == null || key.length == 0) key = importRe.matched(4);

            var replacement:String;
            if (key == null || key.length == 0)
            {
                replacement = "/* import inválido */";
            }
            else if (normalizeShaderName(key) == null)
            {
                trace('[ShaderManager] Import GLSL con ruta insegura rechazado: "$key"');
                replacement = "/* import inseguro rechazado */";
            }
            else
            {
                var importedName = stripShaderExtension(normalizeShaderName(key));
                if (containsShaderName(includedKeys, importedName))
                {
                    trace('[ShaderManager] Import GLSL circular rechazado: "$importedName"');
                    return null;
                }
                else
                {
                    var importedRaw = getRawShaderCode(importedName);
                    if (importedRaw == null)
                    {
                        trace('[ShaderManager] #import: no se encontró el shader "$importedName"');
                        replacement = "/* import no encontrado */";
                    }
                    else
                    {
                        var newIncluded = includedKeys.copy();
                        newIncluded.push(importedName);
                        var importedCode = resolveShaderImports(importedRaw, newIncluded, depth + 1, totalChars);
                        if (importedCode == null) return null;
                        importedCode = new EReg("(?m)^\\s*#pragma\\s+header\\s*$\\r?\\n?", "g").replace(importedCode, "");
                        replacement = "/* import */\n" + importedCode;
                    }
                }
            }

            result = importRe.matchedLeft() + replacement + importRe.matchedRight();
            if (result.length > MAX_EXPANDED_SHADER_CHARS) return null;
        }
        return result;
    }

    private static function containsShaderName(names:Array<String>, name:String):Bool
    {
        if (names == null || name == null) return false;
        var lower = name.toLowerCase();
        for (entry in names)
            if (entry != null && entry.toLowerCase() == lower) return true;
        return false;
    }

    private function preprocessShaderCode(code:String, ?includedKeys:Array<String>, depth:Int = 0, importsResolved:Bool = false):String
    {
        if (code == null || code.length > (importsResolved ? MAX_EXPANDED_SHADER_CHARS : MAX_SHADER_SOURCE_CHARS)) return null;
        if (!importsResolved)
        {
            var stack = includedKeys != null ? includedKeys : [];
            code = resolveShaderImports(code, stack, depth, [0]);
            if (code == null || code.length > MAX_EXPANDED_SHADER_CHARS) return null;
        }

        if (code.indexOf("#pragma header") == -1)
        {
            code = "#pragma header\n" + code;
        }

        var lines = code.split("\n");
        var filtered:Array<String> = [];
        var inPrecisionBlock = false;
        var isGLSL3 = false;

        for (line in lines)
        {
            var trimmed = line.trim();

            // "#version" debe ser la primera línea y OpenFL antepone su propio header: se quita y el GLSL 3xx se traduce abajo.
            if (trimmed.startsWith("#version"))
            {
                if (trimmed.indexOf(" 3") != -1) isGLSL3 = true;
                continue;
            }

            if (trimmed.indexOf("#ifdef GL_ES") != -1 || trimmed.indexOf("#ifndef GL_ES") != -1)
            {
                inPrecisionBlock = true;
                continue;
            }
            if (trimmed.indexOf("#endif") != -1 && inPrecisionBlock)
            {
                inPrecisionBlock = false;
                continue;
            }
            if (inPrecisionBlock) continue;

            if (trimmed.startsWith("precision ") || trimmed.startsWith("precision\t"))
                continue;

            // El header de OpenFL ya declara los varying/uniform openfl_*.
            if (trimmed.startsWith("varying ") || trimmed.startsWith("uniform "))
            {
                if (trimmed.indexOf("openfl_") != -1)
                    continue;
            }

            filtered.push(line);
        }
        code = filtered.join("\n");

        // En el fragment shader de OpenFL los varying se llaman openfl_TextureCoordv y openfl_Alphav.
        code = new EReg("\\bopenfl_TextureCoord\\b", "g").replace(code, "openfl_TextureCoordv");
        code = new EReg("\\bopenfl_Alpha\\b", "g").replace(code, "openfl_Alphav");

        // mainImage(out vec4 C, in vec2 P) de Shadertoy -> main() conservando los nombres de los parámetros.
        // Si el .frag ya trae un main() que llama a mainImage (ports de Psych) no se toca: quedarían dos main().
        var hasOwnMain = new EReg("void\\s+main\\s*\\(", "").match(code);
        if (!hasOwnMain)
        code = new EReg("void\\s+mainImage\\s*\\(\\s*out\\s+vec4\\s+(\\w+)\\s*,\\s*in\\s+vec2\\s+(\\w+)\\s*\\)\\s*\\{", "g")
            .map(code, function(r:EReg):String {
                var outName = r.matched(1);
                var coordName = r.matched(2);
                var pre = (outName != "gl_FragColor" && code.indexOf("#define " + outName) == -1) ? "#define " + outName + " gl_FragColor\n" : "";
                return pre + "void main() {\n    vec2 " + coordName + " = openfl_TextureCoordv * openfl_TextureSize;";
            });
        if (!hasOwnMain)
        code = new EReg("void\\s+mainImage\\s*\\(\\s*out\\s+vec4\\s+\\w+\\s*,\\s*in\\s+vec2\\s+\\w+\\s*\\)", "g")
            .replace(code, "void main()");

        // GLSL 3xx -> GLSL de OpenFL: "out vec4 X;" global = gl_FragColor; texture() -> texture2D().
        var outDecl = new EReg("^[ \\t]*(?:layout\\s*\\([^)]*\\)\\s*)?out\\s+(?:(?:highp|mediump|lowp)\\s+)?vec4\\s+(\\w+)\\s*;[ \\t]*$", "m");
        while (outDecl.match(code))
        {
            var name = outDecl.matched(1);
            var rep = (name == "gl_FragColor" || code.indexOf("#define " + name) != -1) ? "" : "#define " + name + " gl_FragColor";
            code = outDecl.matchedLeft() + rep + outDecl.matchedRight();
            isGLSL3 = true;
        }
        if (isGLSL3)
            code = new EReg("\\btexture\\s*\\(", "g").replace(code, "texture2D(");

        // Uniforms de Shadertoy usados sin declarar (iTime lo actualizan los scripts; iResolution = tamaño).
        var hasDecl = function(n:String):Bool {
            return new EReg("(uniform|#define|vec[234]|float)\\s+" + n + "\\b", "").match(code);
        };
        if (new EReg("\\biResolution\\b", "").match(code) && !hasDecl("iResolution"))
            code = code.replace("#pragma header", "#pragma header\n#define iResolution vec3(openfl_TextureSize, 0.0)");
        if (new EReg("\\biTime\\b", "").match(code) && !hasDecl("iTime"))
            code = code.replace("#pragma header", "#pragma header\nuniform float iTime;");

        // iChannel0 -> bitmap. El \b evita que "flixel_texture2D(iChannel0, ...)" quede como "flixel_flixel_texture2D".
        code = new EReg("\\btexture\\s*\\(\\s*iChannel0\\s*,\\s*([^)]+)\\)", "g")
            .replace(code, "flixel_texture2D(bitmap, $1)");
        code = new EReg("\\btexture2D\\s*\\(\\s*iChannel0\\s*,\\s*([^)]+)\\)", "g")
            .replace(code, "flixel_texture2D(bitmap, $1)");
        code = code.replace("uniform sampler2D iChannel0;", "");
        code = code.replace("uniform sampler2D iChannel1;", "");

        // Nombres del header GLSL de OpenFL 9.3+/Flixel 5.8+ (Psych 1.0) que el header de OpenFL de Flixel 5.7 no define.
        // Solo se traducen si el propio código no los declara.
        if (code.indexOf("ofl_FragColor") != -1 && code.indexOf("#define ofl_FragColor") == -1 && code.indexOf("out vec4 ofl_FragColor") == -1)
            code = new EReg("\\bofl_FragColor\\b", "g").replace(code, "gl_FragColor");
        if (code.indexOf("ofl_TextureCoordv") != -1 && code.indexOf("#define ofl_TextureCoordv") == -1)
            code = new EReg("\\bofl_TextureCoordv\\b", "g").replace(code, "openfl_TextureCoordv");
        if (code.indexOf("ofl_texture2D") != -1 && code.indexOf("#define ofl_texture2D") == -1)
            code = new EReg("\\bofl_texture2D\\b", "g").replace(code, "texture2D");

        if (code.indexOf("glsl_FragColor") != -1 && !hasDecl("glsl_FragColor"))
            code = new EReg("\\bglsl_FragColor\\b", "g").replace(code, "gl_FragColor");

        // Uniform con nombre de un atributo del vertex shader de Flixel (alpha, colorMultiplier, colorOffset): OpenFL guarda
        // los parámetros por nombre y Flixel pisaría su valor en cada dibujo. Se renombra en el .frag (ver uniformName).
        for (n in RESERVED_UNIFORMS)
            if (new EReg("\\buniform\\s+(?:\\w+\\s+)+" + n + "\\s*[;,=\\[]", "").match(code))
                code = new EReg("(?<![\\w.])" + n + "\\b", "g").replace(code, RESERVED_PREFIX + n);

        return code.length <= MAX_EXPANDED_SHADER_CHARS ? code : null;
    }

    static final RESERVED_UNIFORMS:Array<String> = ["alpha", "colorMultiplier", "colorOffset"];
    static inline var RESERVED_PREFIX:String = "chimeraU_";

    /**
     * shader.data.<nombre original> apunta al uniform renombrado: shader.setFloat("alpha", v) desde HScript sigue
     * funcionando. Flixel usa el campo tipado (shader.alpha, el atributo), que no se toca.
     */
    static function _aliasReservedUniforms(shader:Dynamic, code:String):Void
    {
        if (code.indexOf(RESERVED_PREFIX) == -1) return;
        try
        {
            var data:Dynamic = Reflect.getProperty(shader, "data");
            if (data == null) return;
            for (n in RESERVED_UNIFORMS)
            {
                var p:Dynamic = Reflect.field(data, RESERVED_PREFIX + n);
                if (p != null) Reflect.setField(data, n, p);
            }
        }
        catch (e:Dynamic) { trace('[ShaderManager] alias de uniforms reservados: $e'); }
    }

    /** Nombre efectivo del uniform dentro del shader (los de RESERVED_UNIFORMS se renombran en preprocessShaderCode). */
    public static function uniformName(shader:FlxRuntimeShader, name:String):String
    {
        if (shader == null || name == null || !RESERVED_UNIFORMS.contains(name)) return name;
        var src:String = shader.glFragmentSource;
        return (src != null && src.indexOf(RESERVED_PREFIX + name) != -1) ? RESERVED_PREFIX + name : name;
    }

    private function incrementRef(id:String):Void
    {
        var count = activeShaderRefs.exists(id) ? activeShaderRefs.get(id) : 0;
        activeShaderRefs.set(id, count + 1);
    }

    private function decrementRef(id:String):Void
    {
        if (!activeShaderRefs.exists(id)) return;
        var count = activeShaderRefs.get(id) - 1;
        if (count <= 0) activeShaderRefs.remove(id);
        else activeShaderRefs.set(id, count);
    }

    public function getActiveShaderIds():Array<String>
    {
        var ids = [for (id in activeShaderRefs.keys()) id];
        for (camera in cameraShaderRefs.keys())
        {
            var refs = cameraShaderRefs.get(camera);
            if (refs == null) continue;
            for (ref in refs)
                if (!ids.contains(ref.id)) ids.push(ref.id);
        }
        for (sprite in spriteShaderRefs.keys())
        {
            var ref = spriteShaderRefs.get(sprite);
            if (ref != null && !ids.contains(ref.id)) ids.push(ref.id);
        }
        return ids;
    }
}

private typedef ManagedShaderRef = {
    var id:String;
    var shader:FlxRuntimeShader;
    var filter:ShaderFilter;
    var isInstance:Bool;
}
