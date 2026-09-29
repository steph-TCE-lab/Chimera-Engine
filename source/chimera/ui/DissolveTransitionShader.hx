package chimera.ui;

#if (!flash && sys)
import flixel.addons.display.FlxRuntimeShader;

/**
 * Shader de "desvanecimiento en partes" (dissolve tipo malla/red) para la
 * transición de escena — pedido explícito: "un shader que desvanezca en
 * partes, para dar una estética más bonita, tipo mallas o similares".
 *
 * Usa un patrón de ruido pseudo-aleatorio (celdas de tamaño variable) que
 * se revela/oculta progresivamente según uProgress — a diferencia de un
 * fade uniforme (toda la pantalla igual de transparente a la vez), acá
 * distintas "celdas" de la malla desaparecen en momentos ligeramente
 * distintos, dando la sensación real de disolución orgánica en vez de un
 * simple desvanecimiento plano.
 *
 * Mismo patrón real confirmado que el resto de shaders del proyecto
 * (GlitchTransitionShader.hx): fragment shader único con "#pragma
 * header", sin vertex shader explícito (FlxRuntimeShader resuelve el
 * vertex stage internamente a partir de ese pragma).
 */
class DissolveTransitionShader extends FlxRuntimeShader
{
    static var FRAGMENT_SOURCE:String = "
        #pragma header

        uniform float uProgress;  // 0 = totalmente visible, 1 = totalmente disuelto
        uniform float uCellSize;  // tamaño real de cada celda de la malla (en unidades UV)
        uniform vec3 uEdgeColor;  // color real del borde de disolución (brillo del filo)

        float rand(vec2 co)
        {
            return fract(sin(dot(co.xy, vec2(12.9898, 78.233))) * 43758.5453);
        }

        // Ruido real suavizado entre celdas vecinas — evita que la malla
        // se vea como cuadrados perfectos, dando bordes más orgánicos.
        float smoothNoise(vec2 uv)
        {
            vec2 cell = floor(uv);
            vec2 f = fract(uv);
            float a = rand(cell);
            float b = rand(cell + vec2(1.0, 0.0));
            float c = rand(cell + vec2(0.0, 1.0));
            float d = rand(cell + vec2(1.0, 1.0));
            vec2 u = f * f * (3.0 - 2.0 * f);
            return mix(a, b, u.x) + (c - a) * u.y * (1.0 - u.x) + (d - b) * u.x * u.y;
        }

        void main()
        {
            vec2 uv = openfl_TextureCoordv;
            vec4 texColor = flixel_texture2D(bitmap, uv);

            if (uProgress <= 0.001)
            {
                gl_FragColor = texColor;
                return;
            }
            if (uProgress >= 0.999)
            {
                gl_FragColor = vec4(0.0, 0.0, 0.0, 0.0);
                return;
            }

            // Ruido real de malla — cada punto de la pantalla tiene un
            // valor de 'umbral de disolución' propio, determinado por su
            // celda real en la grilla (tamaño configurable vía uCellSize).
            float noiseVal = smoothNoise(uv * uCellSize);

            // Un punto real desaparece cuando el progreso supera su
            // umbral individual — como distintas celdas tienen distinto
            // umbral (por el ruido), no todas desaparecen a la vez.
            float dissolveMask = step(noiseVal, uProgress);

            // Borde real de disolución: un filo brillante justo en el
            // límite entre lo que ya desapareció y lo que no, dando
            // sensación de 'energía' en el borde de la malla que se
            // deshace (similar al glowEdge de la transición de línea).
            float edgeWidth = 0.06;
            float edgeMask = step(noiseVal, uProgress) - step(noiseVal, uProgress - edgeWidth);

            vec3 finalColor = mix(texColor.rgb, uEdgeColor, edgeMask);
            float finalAlpha = texColor.a * (1.0 - dissolveMask);

            gl_FragColor = vec4(finalColor, finalAlpha);
        }
    ";

    public function new()
    {
        // Un solo argumento real: FlxRuntimeShader lo toma como fragment
        // source y resuelve el vertex internamente — mismo patrón
        // confirmado que el resto de shaders reales del proyecto.
        super(FRAGMENT_SOURCE);
        setFloat("uProgress", 0.0);
        setFloat("uCellSize", 24.0);
        setFloatArray("uEdgeColor", [1.0, 1.0, 1.0]);
    }

    /** 0 = totalmente visible, 1 = totalmente disuelto/invisible. */
    public function setProgress(value:Float):Void
    {
        setFloat("uProgress", value < 0 ? 0 : (value > 1 ? 1 : value));
    }

    /** Tamaño real de cada celda de la malla — valores más altos = celdas más chicas/finas. */
    public function setCellSize(value:Float):Void
    {
        setFloat("uCellSize", value);
    }

    /** Color real del borde brillante de disolución, en RGB 0-1. */
    public function setEdgeColor(r:Float, g:Float, b:Float):Void
    {
        setFloatArray("uEdgeColor", [r, g, b]);
    }
}
#end
