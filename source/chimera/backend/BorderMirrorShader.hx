package chimera.backend;

import flixel.addons.display.FlxRuntimeShader;

/** Refleja los bordes de la imagen tras un pequeño zoom, sin renders auxiliares ni muestras múltiples. */
class BorderMirrorShader extends FlxRuntimeShader
{
    static final FRAGMENT_SOURCE:String = "
        #pragma header

        vec2 mirrorRepeat(vec2 uv)
        {
            vec2 cell = floor(uv);
            vec2 localUV = fract(uv);
            vec2 oddCell = mod(abs(cell), 2.0);
            if (oddCell.x > 0.5) localUV.x = 1.0 - localUV.x;
            if (oddCell.y > 0.5) localUV.y = 1.0 - localUV.y;
            return localUV;
        }

        void main()
        {
            vec2 uv = (openfl_TextureCoordv - 0.5) * 1.08 + 0.5;
            gl_FragColor = flixel_texture2D(bitmap, mirrorRepeat(uv));
        }
    ";

    public function new()
    {
        super(FRAGMENT_SOURCE);
    }
}
