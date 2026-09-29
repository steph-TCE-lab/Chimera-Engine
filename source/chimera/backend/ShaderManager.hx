package chimera.backend;

import flixel.FlxG;
import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.addons.display.FlxRuntimeShader;
import openfl.filters.ShaderFilter;
import openfl.filters.BitmapFilter;
import sys.io.File;
import sys.FileSystem;
using StringTools;

class ShaderManager
{
    public static var instance(default, null):ShaderManager = new ShaderManager();

    private var shaders:Map<String, FlxRuntimeShader> = new Map();
    private var pathCache:Map<String, String> = new Map();
    private var codeCache:Map<String, String> = new Map();
    private var activeShaderRefs:Map<String, Int> = new Map();

    private var globalTime:Float = 0;
    public var shadersEnabled:Bool = true;

    private static var EXTENSIONS:Array<String> = [".frag", ".glsl", ".vert"];

    // ── Ronda 55y: filtros de cámara neutros ──
    // Los mods Voiid (uftShaders.lua de 1VOIID/2SHAGGY/3EXTRA/rejVIP...) ponen ~10 ShaderFilter en camGame Y camHUD
    // (≈20 pasadas de pantalla completa por frame) aunque casi siempre estén en su valor neutro. Para .frag
    // conocidos (huella md5 del código sin comentarios ni espacios, verificada a mano) se sabe cuándo la salida es
    // exactamente la entrada; SwagCamera los omite ese frame. Shaders desconocidos: nunca se omiten.
    static var ruleByCode:Map<String, Dynamic->Bool> = new Map();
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
        // Ronda 96: variantes de Cage Fight (zshadTONICO.lua: 17 filtros en camGame + 8 en camHUD). Verificadas leyendo cada .frag.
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
        var r = ruleByCode.get(code);
        if (r != null) ruleByShader.set(shader, r);
    }

    /** true si el shader es de un .frag conocido y con sus uniforms actuales su salida = entrada. */
    public static function isIdentityShader(shader:Dynamic):Bool
    {
        if (shader == null) return false;
        var r = ruleByShader.get(shader);
        if (r == null) return false;
        try { var d:Dynamic = shader.data; return d != null && r(d); }
        catch (e:Dynamic) { return false; }
    }

    public function new() {}

    // ------------------- CARGA Y COMPILACIÓN -------------------

    public function initLuaShader(name:String, ?glslVersion:Int = 120):Bool
    {
        if (name == null || name.length == 0 || !shadersEnabled) return false;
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
        if (!shadersEnabled) return null;
        if (shaders.exists(id)) return shaders.get(id);

        var code:String = null;
        if (pathOrName != null)
        {
            // Intentar leer como archivo
            var raw = readFile(pathOrName);
            if (raw != null)
            {
                code = preprocessShaderCode(raw); // ¡Siempre preprocesar!
            }
            else
            {
                // Si no es un archivo, buscar por nombre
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

    /**
     * Ronda 54: instancia NUEVA del shader (Psych setSpriteShader: new FlxRuntimeShader(frag, vert)
     * por objeto). Cada sprite tiene sus propios uniforms: setShaderFloat('a', ...) no cambia 'b'.
     * Reusa el código ya leído/preprocesado. null si el shader no existe.
     */
    public function createInstance(name:String):FlxRuntimeShader
    {
        if (!shadersEnabled || name == null) return null;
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
     * Ronda 55x: initShader(nombre, clase) de Voiid Chronicles / VS Matt (fork de Psych). La clase Haxe del
     * engine original (MirrorRepeatEffect, ChromAbEffect...) no existe acá: se usa el .frag del mod activo
     * con ese nombre -- exacto, sin "Effect" (mirrorRepeat / MirrorRepeat / mirrorrepeat) o en minúsculas.
     * Los ports a Psych de esos mods conservan los nombres de las propiedades como uniforms.
     */
    public function initEffectShader(id:String, effectClass:String):Bool
    {
        if (!shadersEnabled || id == null || id.length == 0 || effectClass == null) return false;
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

    /** Ronda 55x: setea un uniform de la instancia id. Respeta uniforms bool (valor numérico -> != 0). */
    public function setUniform(id:String, prop:String, value:Dynamic):Bool
    {
        var s = shaders.get(id);
        if (s == null || s.data == null || prop == null) return false;
        try
        {
            var p:Dynamic = Reflect.field(s.data, prop);
            if (p == null) return false;
            var cur:Array<Dynamic> = p.value;
            var curIsBool:Bool = (cur != null && cur.length > 0 && Std.isOfType(cur[0], Bool));
            if (Std.isOfType(value, Bool)) { p.value = [value]; return true; }
            var f:Float = Std.isOfType(value, String) ? Std.parseFloat(value) : value;
            if (Math.isNaN(f)) return false;
            p.value = curIsBool ? [f != 0] : [f];
            return true;
        }
        catch (e:Dynamic) { return false; }
    }

    /** Ronda 55x: valor actual (float) de un uniform, o null. */
    public function getUniformFloat(id:String, prop:String):Null<Float>
    {
        var s = shaders.get(id);
        if (s == null || s.data == null || prop == null) return null;
        try
        {
            var p:Dynamic = Reflect.field(s.data, prop);
            if (p == null) return null;
            var cur:Array<Dynamic> = p.value;
            if (cur == null || cur.length == 0) return null;
            if (Std.isOfType(cur[0], Bool)) return cur[0] ? 1.0 : 0.0;
            var f:Float = cur[0];
            return Math.isNaN(f) ? null : f;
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

    // ------------------- SETTERS DE UNIFORMES -------------------

    public function setShaderFloat(name:String, prop:String, value:Float):Bool
    {
        var s = shaders.get(name);
        if (s == null) return false;
        try
        {
            var field = Reflect.field(s.data, prop);
            if (field != null && Reflect.hasField(field, "value"))
                Reflect.getProperty(s.data, prop).value = [value];
            else
                Reflect.setProperty(s, prop, value);
            return true;
        }
        catch(e:Dynamic) { return false; }
    }

    public function setShaderInt(name:String, prop:String, value:Int):Bool
    {
        return setShaderFloat(name, prop, value);
    }

    public function setShaderBool(name:String, prop:String, value:Bool):Bool
    {
        return setShaderFloat(name, prop, value ? 1.0 : 0.0);
    }

    public function setShaderFloatArray(name:String, prop:String, values:Array<Float>):Bool
    {
        var s = shaders.get(name);
        if (s == null) return false;
        try
        {
            var field = Reflect.field(s.data, prop);
            if (field != null && Reflect.hasField(field, "value"))
                Reflect.getProperty(s.data, prop).value = values;
            else
                Reflect.setProperty(s, prop, values);
            return true;
        }
        catch(e:Dynamic) { return false; }
    }

    // ------------------- APLICACIÓN A CÁMARAS -------------------

    public function applyShaderToCamera(shaderId:String, ?camera:FlxCamera, clearOthers:Bool = true):Void
    {
        if (!shadersEnabled) return;
        if (camera == null) camera = FlxG.camera;
        if (camera == null) return;

        var shader = getOrLoadShader(shaderId);
        if (shader == null) return;

        if (clearOthers)
        {
            camera.filters = [new ShaderFilter(shader)];
            incrementRef(shaderId);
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
            filters.push(new ShaderFilter(shader));
            camera.filters = filters;
            incrementRef(shaderId);
        }
    }

    public function removeShaderFromCamera(shaderId:String, ?camera:FlxCamera):Void
    {
        if (camera == null) camera = FlxG.camera;
        if (camera == null) return;
        var shader = shaders.get(shaderId);
        if (shader == null) return;
        var filters = camera.filters;
        if (filters == null) return;
        var removed = false;
        for (i in 0...filters.length)
        {
            if (Std.isOfType(filters[i], ShaderFilter))
            {
                var sf:ShaderFilter = cast filters[i];
                if (sf.shader == shader)
                {
                    filters.splice(i, 1);
                    removed = true;
                    break;
                }
            }
        }
        if (removed)
        {
            camera.filters = filters;
            decrementRef(shaderId);
        }
    }

    public function clearShadersFromCamera(?camera:FlxCamera):Void
    {
        if (camera == null) camera = FlxG.camera;
        if (camera == null) return;
        camera.filters = [];
    }

    // ------------------- APLICACIÓN A SPRITES -------------------

    public function applyShaderToSprite(shaderId:String, sprite:FlxSprite):Bool
    {
        if (!shadersEnabled || sprite == null) return false;
        var shader = getOrLoadShader(shaderId);
        if (shader == null) return false;
        sprite.shader = shader;
        incrementRef(shaderId);
        return true;
    }

    public function removeShaderFromSprite(sprite:FlxSprite):Void
    {
        if (sprite != null) sprite.shader = null;
    }

    // ------------------- ACTUALIZACIÓN SELECTIVA -------------------

    public function update(elapsed:Float):Void
    {
        if (!shadersEnabled) return;
        globalTime += elapsed;
        for (id in activeShaderRefs.keys())
        {
            var shader = shaders.get(id);
            if (shader == null) continue;
            try
            {
                if (shader.data == null) continue;
                if (Reflect.hasField(shader.data, "iTime"))
                    shader.data.iTime.value = [globalTime];
                if (Reflect.hasField(shader.data, "iResolution"))
                    shader.data.iResolution.value = [FlxG.width, FlxG.height, 1.0];
                if (Reflect.hasField(shader.data, "time"))
                    shader.data.time.value = [globalTime];
                if (Reflect.hasField(shader.data, "uTime"))
                    shader.data.uTime.value = [globalTime];
            }
            catch(e:Dynamic) {}
        }
    }

    /** Ronda 75: reinicio de la misma canción: instancias nuevas (uniforms en su valor inicial) pero conserva
     *  rutas y código ya leído/preprocesado (sin volver al disco). */
    public function clearInstancesOnly():Void
    {
        ruleByShader = new haxe.ds.ObjectMap();
        shaders.clear();
        activeShaderRefs.clear();
    }

    public function clearAll():Void
    {
        ruleByShader = new haxe.ds.ObjectMap();
        shaders.clear();
        pathCache.clear();
        codeCache.clear();
        activeShaderRefs.clear();
    }

    // ------------------- MÉTODOS PRIVADOS -------------------

    private function getOrLoadShader(id:String):FlxRuntimeShader
    {
        if (shaders.exists(id)) return shaders.get(id);
        if (initLuaShader(id)) return shaders.get(id);
        return null;
    }

    private function getShaderCode(name:String):String
    {
        if (name == null) return null;
        var baseName = name;
        for (ext in EXTENSIONS)
        {
            if (baseName.endsWith(ext))
                baseName = baseName.substr(0, baseName.length - ext.length);
        }

        if (codeCache.exists(baseName))
            return codeCache.get(baseName);

        var path = findShaderPath(baseName);
        if (path == null) return null;

        var rawCode = readFile(path);
        if (rawCode == null) return null;

        var processedCode = preprocessShaderCode(rawCode);
        codeCache.set(baseName, processedCode);
        try { var fp = _fingerprint(rawCode); if (IDENTITY_RULES.exists(fp)) ruleByCode.set(processedCode, IDENTITY_RULES.get(fp)); } catch (e:Dynamic) {}
        return processedCode;
    }

    private function findShaderPath(baseName:String):String
    {
        if (pathCache.exists(baseName))
        {
            var cached = pathCache.get(baseName);
            if (cached != null && FileSystem.exists(cached))
                return cached;
        }

        var folders:Array<String> = [];
        // CRÍTICO: mismo bug real definitivo ya corregido en
        // ModScriptManager.hx — antes iteraba TODOS los mods instalados
        // (Mods.getModsList()), sin filtrar por mod activo real, buscando
        // shaders de cualquier mod presente en la carpeta mods/.
        var activeMod = chimera.backend.ModContext.activeModDir;
        if (activeMod != null && activeMod.length > 0)
        {
            folders.push(Mods.getModsFolder() + activeMod + "/shaders/");
            for (l in Mods.getContentLayers(activeMod)) folders.push(Mods.getModsFolder() + l + "/shaders/"); // Ronda 88
            // Gap real confirmado: los .frag de eventos reales (ej.
            // mirrorRepeat.frag, usado por mirrorRepeat.lua) viven junto
            // al script del evento en custom_events/, no en shaders/.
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

            // Fallback case-insensitive: FileSystem.exists() con el nombre
            // exacto puede fallar si la capitalización real del archivo en
            // disco no coincide con la que el mod pide (ej. mod pide
            // "chromaticAbber" pero el archivo real es
            // "ChromaticAbber.frag") — en Windows normalmente no importa,
            // pero en ciertos builds/hxcpp targets la comparación es
            // case-sensitive real. Se escanea el directorio y se compara
            // en minúsculas como último recurso.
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
            if (FileSystem.exists(path)) return File.getContent(path);
            #end
        }
        catch(e:Dynamic) {}
        return null;
    }

    private function compileAndStore(id:String, code:String):Bool
    {
        try
        {
            // CRÍTICO: ErrorHandledRuntimeShader real (portado de Psych
            // Engine) en vez de FlxRuntimeShader directo — captura
            // fallos reales de compilación GLSL a nivel nativo de
            // OpenGL (dentro de __createGLProgram), que este try/catch
            // de Haxe por sí solo no garantiza atrapar. Pedido
            // explícito del usuario ("mejorar nuestro sistema de
            // shaders viendo Psych/Codename").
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
     * Preprocesador definitivo para garantizar compatibilidad con Flixel.
     * - Añade #pragma header si no existe.
     * - Elimina TODAS las declaraciones de varying/uniform de openfl_* que ya están en el header.
     * - Reemplaza openfl_TextureCoord -> openfl_TextureCoordv.
     * - Reemplaza openfl_Alpha -> openfl_Alphav.
     * - Elimina precision y #ifdef GL_ES.
     * - Convierte mainImage a main.
     * - Reemplaza iChannel0 por bitmap.
     */
    /**
     * Resuelve directivas #import/#include reales dentro de código GLSL
     * — mismo patrón real confirmado de Codename Engine
     * (FunkinShaderSourceAssembler.__appendIncludes). Soporta 4
     * sintaxis reales: #import "archivo", #import 'archivo',
     * #import <archivo>, #import archivo (sin delimitador). Protección
     * real contra imports circulares vía includedKeys — un archivo real
     * que ya fue importado en esta cadena no se vuelve a importar
     * (se reemplaza por un comentario real indicándolo), evitando
     * recursión infinita.
     */
    private function resolveShaderImports(code:String, includedKeys:Array<String>):String
    {
        if (code.indexOf("#import") == -1 && code.indexOf("#include") == -1) return code;

        var importRe = ~/#(?:import|include)\s+(?:"([^"]+)"|'([^']+)'|<([^>]+)>|(\S+))/;
        var result = code;
        var maxIterations = 50; // real: límite de seguridad contra loops inesperados
        while (importRe.match(result) && maxIterations-- > 0)
        {
            var key = importRe.matched(1);
            if (key == null || key.length == 0) key = importRe.matched(2);
            if (key == null || key.length == 0) key = importRe.matched(3);
            if (key == null || key.length == 0) key = importRe.matched(4);

            var replacement:String;
            if (key == null || key.length == 0)
            {
                replacement = "/* import real inválido */";
            }
            else if (includedKeys.contains(key))
            {
                replacement = '/* import circular real evitado: $key */';
            }
            else
            {
                var importedCode = getShaderCode(key);
                if (importedCode == null)
                {
                    trace('[ShaderManager] #import real: no se encontró el shader "$key"');
                    replacement = '/* import real no encontrado: $key */';
                }
                else
                {
                    var newIncluded = includedKeys.copy();
                    newIncluded.push(key);
                    // Recursión real: el archivo importado puede a su
                    // vez importar otros — se resuelve antes de
                    // insertarlo, con la lista real de includes ya
                    // vistos actualizada.
                    replacement = '/* import real: $key */\n' + resolveShaderImports(importedCode, newIncluded);
                }
            }

            result = importRe.matchedLeft() + replacement + importRe.matchedRight();
        }
        return result;
    }

    private function preprocessShaderCode(code:String):String
    {
        // CRÍTICO: soporte real de #import/#include — pedido explícito
        // del usuario ("mejorar nuestro sistema de shaders viendo
        // Codename Engine"). Confirmado con código fuente real de
        // Codename (FunkinShaderSourceAssembler.__appendIncludes) que
        // este patrón permite reutilizar funciones GLSL comunes entre
        // shaders distintos (ej. un shader de ruido/noise común
        // reutilizado por varios efectos), evitando duplicar el mismo
        // código GLSL en cada archivo .frag real. Se resuelve ANTES del
        // resto del preprocesamiento real, para que el código
        // importado también pase por las mismas transformaciones de
        // compatibilidad (mainImage->main, iChannel0->bitmap, etc.).
        code = resolveShaderImports(code, []);

        // 1. Añadir #pragma header si no está presente
        if (code.indexOf("#pragma header") == -1)
        {
            code = "#pragma header\n" + code;
        }

        // 2. Dividir en líneas y filtrar
        var lines = code.split("\n");
        var filtered:Array<String> = [];
        var inPrecisionBlock = false;
        var isGLSL3 = false;

        for (line in lines)
        {
            var trimmed = line.trim();

            // Ronda 73: "#version" (shaders GLSL 3xx de Codename/V-Slice/Shadertoy) debe ser la 1ª línea y
            // OpenFL antepone su propio header -> error de compilación. Se quita y se traduce abajo.
            if (trimmed.startsWith("#version"))
            {
                if (trimmed.indexOf(" 3") != -1) isGLSL3 = true;
                continue;
            }

            // Saltar bloques de precisión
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

            // Eliminar líneas de precisión
            if (trimmed.startsWith("precision ") || trimmed.startsWith("precision\t"))
                continue;

            // ELIMINAR TODAS las declaraciones de varying/uniform que usen openfl_*
            // (porque el header ya las define con nombres ligeramente diferentes)
            if (trimmed.startsWith("varying ") || trimmed.startsWith("uniform "))
            {
                if (trimmed.indexOf("openfl_") != -1)
                    continue; // saltar
            }

            filtered.push(line);
        }
        code = filtered.join("\n");

        // 3. Reemplazar variables problemáticas
        // openfl_TextureCoord -> openfl_TextureCoordv
        code = new EReg("\\bopenfl_TextureCoord\\b", "g").replace(code, "openfl_TextureCoordv");
        // openfl_Alpha -> openfl_Alphav
        code = new EReg("\\bopenfl_Alpha\\b", "g").replace(code, "openfl_Alphav");

        // 4. Convertir mainImage a main
        // Ronda 73: mainImage(out vec4 C, in vec2 P) de Shadertoy -> main() conservando los nombres: antes C y P
        // quedaban sin declarar (error de compilación salvo que el .frag ya trajera sus #define).
        // Si el .frag ya trae su propio main() que llama a mainImage (patrón de los ports de Psych: 18 shaders en
        // rivalry/Wii-Funkim/Hello2021) NO se toca: antes se renombraba igual y quedaban DOS main() -> error.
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

        // Ronda 73: GLSL 3xx -> GLSL de OpenFL: "out vec4 X;" global = gl_FragColor; texture() -> texture2D().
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

        // Ronda 73: uniforms de Shadertoy usados sin declarar (iTime lo actualizan los scripts; iResolution = tamaño).
        var hasDecl = function(n:String):Bool {
            return new EReg("(uniform|#define|vec[234]|float)\\s+" + n + "\\b", "").match(code);
        };
        if (new EReg("\\biResolution\\b", "").match(code) && !hasDecl("iResolution"))
            code = code.replace("#pragma header", "#pragma header\n#define iResolution vec3(openfl_TextureSize, 0.0)");
        if (new EReg("\\biTime\\b", "").match(code) && !hasDecl("iTime"))
            code = code.replace("#pragma header", "#pragma header\nuniform float iTime;");

        // 5. Reemplazar texturas iChannel0 por bitmap. Ronda 159: con \b (antes "flixel_texture2D(iChannel0,...)" quedaba
        //    "flixel_flixel_texture2D(bitmap,...)" -> no compilaba, Glitchy.frag).
        code = new EReg("\\btexture\\s*\\(\\s*iChannel0\\s*,\\s*([^)]+)\\)", "g")
            .replace(code, "flixel_texture2D(bitmap, $1)");
        code = new EReg("\\btexture2D\\s*\\(\\s*iChannel0\\s*,\\s*([^)]+)\\)", "g")
            .replace(code, "flixel_texture2D(bitmap, $1)");
        code = code.replace("uniform sampler2D iChannel0;", "");
        code = code.replace("uniform sampler2D iChannel1;", "");

        // 6. Ronda 55s: nombres del header GLSL de OpenFL 9.3+/Flixel 5.8+ (Psych 1.0) que el header
        // instalado (OpenFL de Flixel 5.7) no define -> "undefined variable ofl_FragColor" y el shader no
        // compila (crash/shader_*.txt de ChromAbEffect, BarrelBlurEffect, BlurEffect, MosaicEffect, SobelEffect).
        // Solo se traducen si el propio código no los declara.
        if (code.indexOf("ofl_FragColor") != -1 && code.indexOf("#define ofl_FragColor") == -1 && code.indexOf("out vec4 ofl_FragColor") == -1)
            code = new EReg("\\bofl_FragColor\\b", "g").replace(code, "gl_FragColor");
        if (code.indexOf("ofl_TextureCoordv") != -1 && code.indexOf("#define ofl_TextureCoordv") == -1)
            code = new EReg("\\bofl_TextureCoordv\\b", "g").replace(code, "openfl_TextureCoordv");
        if (code.indexOf("ofl_texture2D") != -1 && code.indexOf("#define ofl_texture2D") == -1)
            code = new EReg("\\bofl_texture2D\\b", "g").replace(code, "texture2D");

        return code;
    }

    // ------------------- GESTIÓN DE REFERENCIAS -------------------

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
        return [for (id in activeShaderRefs.keys()) id];
    }
}