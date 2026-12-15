// Modificado por m28KING para Chimera Engine. Deriva de source/shaders/ErrorHandledShader.hx de Psych Engine (Apache License 2.0); ver THIRD_PARTY_NOTICES.md.
package chimera.backend;

import flixel.addons.display.FlxRuntimeShader;
import lime.graphics.opengl.GLProgram;
import sys.io.File;
import sys.FileSystem;

/**
 * Portado de ErrorHandledShader.hx de Psych Engine. El fallo de compilación GLSL ocurre en __createGLProgram:
 * se captura ahí porque un try/catch alrededor del constructor no garantiza atraparlo.
 */
@:access(openfl.display.Shader)
@:access(openfl.display3D.Context3D)
class ErrorHandledRuntimeShader extends FlxRuntimeShader implements IErrorHandler
{
    public var shaderName:String = '';
    public var compileFailed(default, null):Bool = false;
    public var fallbackUsed(default, null):Bool = false;
    public var retryFragment:String->String;
    @:allow(chimera.backend.ShaderManager) var manualUniformMask:Int = 0;
    @:allow(chimera.backend.ShaderManager) var lastAutomaticTime:Float = Math.NaN;
    @:allow(chimera.backend.ShaderManager) var lastAutomaticWidth:Int = 0;
    @:allow(chimera.backend.ShaderManager) var lastAutomaticHeight:Int = 0;
    public dynamic function onError(error:Dynamic):Void {}

    static var _fallbackVertexSource:String;
    static var _fallbackFragmentSource:String;

    public function new(?shaderName:String, ?fragmentSource:String, ?vertexSource:String)
    {
        this.shaderName = shaderName;
        super(fragmentSource, vertexSource);
    }

    override function __createGLProgram(vertexSource:String, fragmentSource:String):GLProgram
    {
        try
        {
            return validateProgram(super.__createGLProgram(vertexSource, fragmentSource));
        }
        catch (error)
        {
            if (retryFragment != null)
            {
                try
                {
                    var recovered = validateProgram(super.__createGLProgram(vertexSource, retryFragment(fragmentSource)));
                    trace('[ErrorHandledShader] "$shaderName": se usa el GLSL original del mod.');
                    return recovered;
                }
                catch (retryError:Dynamic) { trace('[ErrorHandledShader] Falló también el original: $retryError'); }
            }
            compileFailed = true;
            ErrorHandledRuntimeShader.crashSave(this.shaderName, error, onError);
            try
            {
                if (_fallbackVertexSource == null || _fallbackFragmentSource == null)
                {
                    var fallback = new FlxRuntimeShader();
                    _fallbackVertexSource = fallback.glVertexSource;
                    _fallbackFragmentSource = fallback.glFragmentSource;
                }

                var prefix = "#ifdef GL_ES\n#ifdef GL_FRAGMENT_PRECISION_HIGH\nprecision highp float;\n#else\nprecision mediump float;\n#endif\n#endif\n\n";
                fallbackUsed = true;
                return validateProgram(super.__createGLProgram(prefix + _fallbackVertexSource, prefix + _fallbackFragmentSource));
            }
            catch (fallbackError)
            {
                ErrorHandledRuntimeShader.crashSave(this.shaderName, fallbackError, null);
                return null;
            }
        }
    }

    private function validateProgram(program:GLProgram):GLProgram
    {
        if (program == null) throw "OpenFL retornó un programa GL nulo";
        var gl = __context != null ? __context.gl : null;
        if (gl != null && gl.getProgramParameter(program, gl.LINK_STATUS) == 0)
        {
            var detail = gl.getProgramInfoLog(program);
            try gl.deleteProgram(program) catch (e:Dynamic) {}
            throw 'No se pudo enlazar el programa GLSL: $detail';
        }
        return program;
    }

    static var _reported:Map<String, Bool> = new Map();

    public static function crashSave(shaderName:String, error:Dynamic, onError:Dynamic):Void
    {
        if (shaderName == null) shaderName = 'unnamed';
        trace('[ErrorHandledShader] $error');
        try { EffectReport.note('shader|' + shaderName, 'Shader "$shaderName" falló; se intenta usar el shader neutro: ' + StringTools.replace(Std.string(error), "\n", " ").substr(0, 300)); } catch (e:Dynamic) {}

        var firstTime = !_reported.exists(shaderName);
        _reported.set(shaderName, true);
        try
        {
            var safeName = new EReg("[^A-Za-z0-9_.-]", "g").replace(shaderName, "_");
            while (safeName.indexOf("..") != -1) safeName = StringTools.replace(safeName, "..", "_");
            if (safeName.length > 80) safeName = safeName.substr(0, 80);
            if (safeName.length == 0) safeName = "unnamed";
            var dateNow:String = Date.now().toString().split(" ").join("_").split(":").join("-");
            if (!FileSystem.exists('./crash/')) FileSystem.createDirectory('./crash/');
            if (firstTime)
            {
                var crashLogPath:String = './crash/shader_${safeName}_${dateNow}.txt';
                File.saveContent(crashLogPath, Std.string(error));
            }
        }
        catch (e:Dynamic) { trace('[ErrorHandledShader] No se pudo guardar el log real: $e'); }

        if (onError != null)
        {
            try
            {
                onError(error);
            }
            catch (callbackError:Dynamic)
            {
                trace('[ErrorHandledShader] Error en callback de shader: $callbackError');
            }
        }
    }
}

interface IErrorHandler
{
    public var shaderName:String;
    public dynamic function onError(error:Dynamic):Void;
}
