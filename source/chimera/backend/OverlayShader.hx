package chimera.backend;

import flixel.addons.display.FlxRuntimeShader;

/**
 * Shader de overlay de color con blend mode "Lighten" — mezcla un color
 * uniforme sobre el sprite, aclarando en vez de oscurecer.
 *
 * REESCRITO: el original tenía 2 problemas que impedían que compilara:
 *  1) Usaba @:glFragmentSource + FlxShader (sistema compile-time), pero
 *     este proyecto usa FlxRuntimeShader en todos lados — necesita GLSL
 *     puro sin ese metadato.
 *  2) La función blendLighten(base:Vec3, blend:Vec3) usaba sintaxis de
 *     tipos anotados al estilo Haxe (":Vec3") — GLSL real no acepta esa
 *     sintaxis, se escribe "vec3 base, vec3 blend". Esto es un error de
 *     sintaxis GLSL real que hubiera fallado al compilar sin importar el
 *     sistema de shader usado.
 */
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

    /** Cambia el color y la intensidad del overlay (a = qué tan fuerte se mezcla, 0 = sin efecto). */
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
