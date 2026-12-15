package chimera.backend;

import flixel.FlxSprite;
import flixel.addons.display.FlxRuntimeShader;

class ColorSwap
{
    public var hue:Float = 0;
    public var saturation:Float = 1;
    public var brightness:Float = 1;

    private var shader:FlxRuntimeShader;

    public function new()
    {
        var fragSource = "
            #pragma header

            uniform float u_hue;
            uniform float u_saturation;
            uniform float u_brightness;

            vec3 hueShift(vec3 color, float hueAngle)
            {
                vec3 k = vec3(0.57735, 0.57735, 0.57735);
                float cosAngle = cos(hueAngle);
                float sinAngle = sin(hueAngle);
                return color * cosAngle + cross(k, color) * sinAngle + k * dot(k, color) * (1.0 - cosAngle);
            }

            void main()
            {
                vec4 texColor = flixel_texture2D(bitmap, openfl_TextureCoordv);
                vec3 col = texColor.rgb;
                col = hueShift(col, u_hue);
                col = col * u_brightness;
                float gray = dot(col, vec3(0.3, 0.59, 0.11));
                col = mix(vec3(gray), col, u_saturation);
                gl_FragColor = vec4(col, texColor.a);
            }
        ";

        try
        {
            var handled = new ErrorHandledShader.ErrorHandledRuntimeShader("ColorSwap", fragSource);
            handled.onError = function(error:Dynamic) trace('[ColorSwap] Fallo GLSL: $error');
            shader = handled;
            setShaderFloat("u_hue", hue);
            setShaderFloat("u_saturation", saturation);
            setShaderFloat("u_brightness", brightness);
        }
        catch (e:Dynamic)
        {
            trace('[ColorSwap] Error compilando shader: $e');
            shader = null;
        }
    }

    public function update(sprite:FlxSprite):Void
    {
        if (sprite == null || shader == null) return;
        setShaderFloat("u_hue", hue);
        setShaderFloat("u_saturation", saturation);
        setShaderFloat("u_brightness", brightness);
        sprite.shader = shader;
    }

    public function applyToSprite(sprite:FlxSprite):Void
    {
        update(sprite);
    }

    private function setShaderFloat(name:String, value:Float):Void
    {
        if (shader == null) return;
        try { shader.setFloat(name, value); } catch (e:Dynamic) {}
    }
}
