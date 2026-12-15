package chimera.backend;

import flixel.addons.display.FlxRuntimeShader;

/** Overlay de color con blend "Lighten": mezcla un color uniforme sobre el sprite, aclarando en vez de oscurecer. */
class OverlayShader extends FlxRuntimeShader
{
    static var FRAGMENT_SOURCE:String = "
        #pragma header

        uniform float uBlendR;
        uniform float uBlendG;
        uniform float uBlendB;
        uniform float uBlendA;

        vec3 blendLighten(vec3 base, vec3 blend)
        {
            return mix(
                1.0 - 2.0 * (1.0 - base) * (1.0 - blend),
                2.0 * base * blend,
                step(base, vec3(0.5))
            );
        }

        vec4 blendLightenA(vec4 base, vec4 blend, float opacity)
        {
            vec3 blended = blendLighten(base.rgb, blend.rgb);
            return vec4(blended * opacity + base.rgb * (1.0 - opacity), base.a);
        }

        void main()
        {
            vec4 base = flixel_texture2D(bitmap, openfl_TextureCoordv);
            vec4 blendColor = vec4(uBlendR, uBlendG, uBlendB, uBlendA);
            gl_FragColor = blendLightenA(base, blendColor, uBlendA);
        }
    ";

    public function new()
    {
        super(FRAGMENT_SOURCE);
        setBlendColor(1, 1, 1, 0);
    }

    /** a = intensidad de la mezcla (0 = sin efecto). */
    public function setBlendColor(r:Float, g:Float, b:Float, a:Float):Void
    {
        try
        {
            setFloat("uBlendR", r);
            setFloat("uBlendG", g);
            setFloat("uBlendB", b);
            setFloat("uBlendA", a);
        }
        catch (e:Dynamic) { trace('[OverlayShader] Error seteando color: $e'); }
    }
}
