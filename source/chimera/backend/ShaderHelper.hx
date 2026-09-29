package chimera.backend;

import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.addons.display.FlxRuntimeShader;

/**
 * Helper estático para usar ShaderManager de forma sencilla y mantener la compatibilidad.
 */
class ShaderHelper
{
    static var shaderManager(get, never):ShaderManager;
    static function get_shaderManager():ShaderManager return ShaderManager.instance;

    public static function applyShaderToSprite(sprite:FlxSprite, shaderId:String):Void
    {
        if (sprite == null) return;
        shaderManager.applyShaderToSprite(shaderId, sprite);
    }

    public static function removeShaderFromSprite(sprite:FlxSprite):Void
    {
        if (sprite == null) return;
        shaderManager.removeShaderFromSprite(sprite);
    }

    public static function addShaderToCamera(camera:FlxCamera, shaderId:String):Void
    {
        if (camera == null) return;
        shaderManager.applyShaderToCamera(shaderId, camera, false);
    }

    public static function setShaderOnCamera(camera:FlxCamera, shaderId:String):Void
    {
        if (camera == null) return;
        shaderManager.applyShaderToCamera(shaderId, camera, true);
    }

    public static function removeShaderFromCamera(camera:FlxCamera, shaderId:String):Void
    {
        if (camera == null) return;
        shaderManager.removeShaderFromCamera(shaderId, camera);
    }

    public static function removeAllShadersFromCamera(camera:FlxCamera):Void
    {
        if (camera == null) return;
        shaderManager.clearShadersFromCamera(camera);
    }

    public static function loadShader(id:String, path:String):FlxRuntimeShader
    {
        return shaderManager.loadShader(id, path);
    }

    public static function getShader(id:String):FlxRuntimeShader
    {
        return shaderManager.getShader(id);
    }

    public static function hasShader(id:String):Bool
    {
        return shaderManager.hasShader(id);
    }

    public static function setShaderFloat(id:String, prop:String, value:Float):Bool
    {
        return shaderManager.setShaderFloat(id, prop, value);
    }

    public static function setShaderInt(id:String, prop:String, value:Int):Bool
    {
        return shaderManager.setShaderInt(id, prop, value);
    }

    public static function setShaderBool(id:String, prop:String, value:Bool):Bool
    {
        return shaderManager.setShaderBool(id, prop, value);
    }

    public static function setShaderFloatArray(id:String, prop:String, values:Array<Float>):Bool
    {
        return shaderManager.setShaderFloatArray(id, prop, values);
    }

    /**
     * Actualiza el tiempo de los shaders. Debe llamarse en el bucle update de tu juego.
     */
    public static function update(elapsed:Float):Void
    {
        shaderManager.update(elapsed);
    }
}