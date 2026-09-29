package chimera.backend;

import flixel.addons.display.FlxRuntimeShader;
import lime.graphics.opengl.GLProgram;
import lime.app.Application;
import sys.io.File;
import sys.FileSystem;

/**
 * Subclase real de FlxRuntimeShader con manejo de errores de compilación
 * GLSL — pedido explícito del usuario ("mejorar nuestro sistema de
 * shaders viendo Psych/Codename"). Portado del código fuente oficial
 * real de Psych Engine (ErrorHandledShader.hx).
 *
 * CRÍTICO: un fallo real de compilación GLSL (sintaxis inválida en un
 * shader .frag de un mod de terceros, muy común en shaders
 * experimentales) ocurre DENTRO de __createGLProgram, un método nativo
 * de OpenGL — un try/catch de Haxe alrededor del CONSTRUCTOR de
 * FlxRuntimeShader (nuestro enfoque anterior) no garantiza capturar
 * este tipo de error real, ya que puede propagarse de forma distinta a
 * una excepción Haxe normal. Overrideando __createGLProgram
 * directamente (mismo patrón real que Psych), el fallo se captura
 * exactamente donde ocurre, dejando el shader como null (sin aplicar)
 * en vez de arriesgar un crash real de toda la aplicación.
 */
class ErrorHandledRuntimeShader extends FlxRuntimeShader implements IErrorHandler
{
    public var shaderName:String = '';
    public dynamic function onError(error:Dynamic):Void {}

    public function new(?shaderName:String, ?fragmentSource:String, ?vertexSource:String)
    {
        this.shaderName = shaderName;
        super(fragmentSource, vertexSource);
    }

    override function __createGLProgram(vertexSource:String, fragmentSource:String):GLProgram
    {
        try
        {
            final res = super.__createGLProgram(vertexSource, fragmentSource);
            return res;
        }
        catch (error)
        {
            ErrorHandledRuntimeShader.crashSave(this.shaderName, error, onError);
            return null;
        }
    }

    /**
     * Guarda un log real del error de shader real (en release) y
     * muestra una alerta real al usuario, en vez de dejar que la
     * excepción se propague y crashee la aplicación completa —
     * mismo patrón real exacto de Psych Engine.
     */
    static var _alerted:Map<String, Bool> = new Map();

    public static function crashSave(shaderName:String, error:Dynamic, onError:Dynamic):Void
    {
        if (shaderName == null) shaderName = 'unnamed';
        var alertTitle:String = 'Error real en Shader: "$shaderName"';

        trace('[ErrorHandledShader] $error');
        try { EffectReport.note('shader|' + shaderName, 'Shader "$shaderName" no compiló y no se aplica: ' + StringTools.replace(Std.string(error), "\n", " ").substr(0, 300)); } catch (e:Dynamic) {}

        // Ronda 55s: una sola alerta modal por shader y sesión (varios shaders rotos = varias ventanas
        // bloqueando el juego). El log se guarda igual.
        var firstTime = !_alerted.exists(shaderName);
        _alerted.set(shaderName, true);
        #if !debug
        try
        {
            var dateNow:String = Date.now().toString().split(" ").join("_").split(":").join("'");
            if (!FileSystem.exists('./crash/')) FileSystem.createDirectory('./crash/');
            var crashLogPath:String = './crash/shader_${shaderName}_${dateNow}.txt';
            File.saveContent(crashLogPath, Std.string(error));
            if (firstTime) Application.current.window.alert('Log real guardado en: $crashLogPath', alertTitle);
        }
        catch (e:Dynamic) { trace('[ErrorHandledShader] No se pudo guardar el log real: $e'); }
        #else
        if (firstTime) Application.current.window.alert("Los logs reales no se generan en builds de debug — revisar la traza en consola.", alertTitle);
        #end

        if (onError != null) onError(error);
    }
}

interface IErrorHandler
{
    public var shaderName:String;
    public dynamic function onError(error:Dynamic):Void;
}
