// Modificado por m28KING para Chimera Engine. Deriva de source/shaders/RGBPalette.hx de Psych Engine (Apache License 2.0); ver THIRD_PARTY_NOTICES.md.
package chimera.backend;

import flixel.FlxSprite;
import flixel.util.FlxColor;
import flixel.math.FlxMath;
import flixel.addons.display.FlxRuntimeShader;

/**
 * Recoloreo por matriz RGB: cada canal del sprite se reemplaza por una combinación ponderada de r, g y b.
 * FlxRuntimeShader acepta un único fragment: el header y el source del shader de Psych van fusionados.
 */
class RGBPalette
{
    public var shader(default, null):FlxRuntimeShader;
    public var r(default, set):FlxColor;
    public var g(default, set):FlxColor;
    public var b(default, set):FlxColor;
    public var mult(default, set):Float;

    static var FRAGMENT_SOURCE:String = "
        #pragma header

        uniform float rR;
        uniform float rG;
        uniform float rB;
        uniform float gR;
        uniform float gG;
        uniform float gB;
        uniform float bR;
        uniform float bG;
        uniform float bB;
        uniform float mult;

        void main()
        {
            vec4 color = flixel_texture2D(bitmap, openfl_TextureCoordv);

            if (color.a == 0.0 || mult == 0.0)
            {
                gl_FragColor = color;
                return;
            }

            vec3 rVec = vec3(rR, rG, rB);
            vec3 gVec = vec3(gR, gG, gB);
            vec3 bVec = vec3(bR, bG, bB);

            vec3 newRgb = min(color.r * rVec + color.g * gVec + color.b * bVec, vec3(1.0));
            vec3 finalRgb = mix(color.rgb, newRgb, mult);

            gl_FragColor = vec4(finalRgb, color.a);
        }
    ";

    public function new()
    {
        try
        {
            var handled = new ErrorHandledShader.ErrorHandledRuntimeShader("RGBPalette", FRAGMENT_SOURCE);
            handled.onError = function(error:Dynamic) trace('[RGBPalette] Fallo GLSL: $error');
            shader = handled;
        }
        catch (e:Dynamic)
        {
            trace('[RGBPalette] Error creando shader: $e');
            shader = null;
        }
        r = 0xFFFF0000;
        g = 0xFF00FF00;
        b = 0xFF0000FF;
        mult = 1.0;
    }

    public function copyValues(other:RGBPalette):Void
    {
        if (other != null)
        {
            r = other.r;
            g = other.g;
            b = other.b;
            mult = other.mult;
        }
        else mult = 0.0;
    }

    function set_r(color:FlxColor):FlxColor
    {
        r = color;
        setVec3("rR", "rG", "rB", color.redFloat, color.greenFloat, color.blueFloat);
        return color;
    }

    function set_g(color:FlxColor):FlxColor
    {
        g = color;
        setVec3("gR", "gG", "gB", color.redFloat, color.greenFloat, color.blueFloat);
        return color;
    }

    function set_b(color:FlxColor):FlxColor
    {
        b = color;
        setVec3("bR", "bG", "bB", color.redFloat, color.greenFloat, color.blueFloat);
        return color;
    }

    function set_mult(value:Float):Float
    {
        mult = FlxMath.bound(value, 0, 1);
        try { shader.setFloat("mult", mult); } catch (e:Dynamic) {}
        return mult;
    }

    function setVec3(nameX:String, nameY:String, nameZ:String, x:Float, y:Float, z:Float):Void
    {
        try
        {
            shader.setFloat(nameX, x);
            shader.setFloat(nameY, y);
            shader.setFloat(nameZ, z);
        }
        catch (e:Dynamic) {}
    }
}

/**
 * Referencia a una paleta compartida (mismo shader); clona una copia privada solo cuando el sprite
 * cambia alguno de sus valores.
 */
class RGBShaderReference
{
    public var r(default, set):FlxColor;
    public var g(default, set):FlxColor;
    public var b(default, set):FlxColor;
    public var mult(default, set):Float;
    public var enabled(default, set):Bool = true;

    public var parent:RGBPalette;
    var _owner:FlxSprite;
    var _original:RGBPalette;
    var allowClone:Bool = true;

    public function new(owner:FlxSprite, ref:RGBPalette)
    {
        parent = ref;
        _owner = owner;
        _original = ref;
        owner.shader = ref.shader;

        r = ref.r;
        g = ref.g;
        b = ref.b;
        mult = ref.mult;
    }

    function set_r(value:FlxColor):FlxColor
    {
        if (allowClone && value != _original.r) cloneOriginal();
        r = value;
        parent.r = value;
        return value;
    }

    function set_g(value:FlxColor):FlxColor
    {
        if (allowClone && value != _original.g) cloneOriginal();
        g = value;
        parent.g = value;
        return value;
    }

    function set_b(value:FlxColor):FlxColor
    {
        if (allowClone && value != _original.b) cloneOriginal();
        b = value;
        parent.b = value;
        return value;
    }

    function set_mult(value:Float):Float
    {
        if (allowClone && value != _original.mult) cloneOriginal();
        mult = value;
        parent.mult = value;
        return value;
    }

    function set_enabled(value:Bool):Bool
    {
        _owner.shader = value ? parent.shader : null;
        enabled = value;
        return value;
    }

    function cloneOriginal():Void
    {
        if (!allowClone) return;
        allowClone = false;
        if (_original != parent) return;

        parent = new RGBPalette();
        parent.r = _original.r;
        parent.g = _original.g;
        parent.b = _original.b;
        parent.mult = _original.mult;
        _owner.shader = parent.shader;
    }
}
