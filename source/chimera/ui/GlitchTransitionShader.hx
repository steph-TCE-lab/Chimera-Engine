package chimera.ui;

#if (!flash && sys)
import flixel.addons.display.FlxRuntimeShader;

/**
 * Shader de glitch tipo "corrupción digital" para aplicar al panel de la
 * transición de escena — RGB split horizontal, desplazamiento de bloques
 * por franjas, y ruido de scanlines, todo modulado por un uniform de
 * intensidad para que crezca/decrezca junto con el avance de la cortina.
 *
 * Sigue el mismo patrón que los shaders .frag reales del proyecto
 * (ShaderManager.compileAndStore): un único string de fragment shader con
 * "#pragma header", pasado como ÚNICO argumento a FlxRuntimeShader — sin
 * proveer un vertex shader propio, ya que Flixel resuelve el vertex stage
 * internamente a partir de ese mismo pragma (proveer un vertex shader
 * custom en este build específico causaba "must write to gl_Position").
 *
 * Uso típico: crear una instancia, asignarla a sprite.shader, y llamar
 * setIntensity(0..1) desde un tween a lo largo de la transición.
 */
class GlitchTransitionShader extends FlxRuntimeShader
{
    static var FRAGMENT_SOURCE:String = "
        #pragma header

        uniform float uIntensity; // 0 = sin efecto, 1 = glitch máximo
        uniform float uTime;      // segundos transcurridos, para animar el ruido

        // Pseudo-random determinístico, barato, sin necesidad de textura de ruido.
        float rand(vec2 co)
        {
            return fract(sin(dot(co.xy, vec2(12.9898, 78.233))) * 43758.5453);
        }

        void main()
        {
            vec2 uv = openfl_TextureCoordv;

            if (uIntensity <= 0.001)
            {
                gl_FragColor = flixel_texture2D(bitmap, uv);
                return;
            }

            // ── Desplazamiento de bloques horizontales ──
            // La pantalla se corta en franjas horizontales de alto variable;
            // cada franja se desplaza en X una cantidad pseudoaleatoria que
            // cambia varias veces por segundo (glitch 'a saltos', no suave).
            float blockSeed = floor(uv.y * 28.0 + floor(uTime * 9.0));
            float blockShift = (rand(vec2(blockSeed, 1.0)) - 0.5) * 0.06 * uIntensity;
            // Solo una fracción de las franjas glitchea en un instante dado,
            // para que no se vea como un desplazamiento uniforme constante.
            float blockActive = step(0.72, rand(vec2(blockSeed, 2.0)));
            vec2 blockUv = vec2(uv.x + blockShift * blockActive, uv.y);

            // ── RGB split horizontal ──
            // Cada canal de color muestrea con un offset distinto en X,
            // proporcional a la intensidad — efecto clásico de aberración
            // cromática de VHS/CRT corrupto.
            float split = 0.010 * uIntensity;
            float r = flixel_texture2D(bitmap, blockUv + vec2(split, 0.0)).r;
            float g = flixel_texture2D(bitmap, blockUv).g;
            float b = flixel_texture2D(bitmap, blockUv - vec2(split, 0.0)).b;
            float a = flixel_texture2D(bitmap, blockUv).a;

            vec3 color = vec3(r, g, b);

            // ── Scanlines de ruido ──
            // Líneas horizontales finas de ruido, parpadeando rápido, que
            // se atenúan cuando uIntensity baja — dan textura de señal
            // corrupta sin taparlo todo de estática.
            float scanline = sin(uv.y * 800.0 + uTime * 40.0) * 0.5 + 0.5;
            float noise = rand(uv * uTime) * 0.15 * uIntensity * scanline;
            color += noise;

            // ── Corte de bloque ocasional (glitch tearing) ──
            // Una franja muy delgada y aleatoria queda completamente
            // desplazada/con color invertido, simulando un frame corrupto.
            float tearSeed = floor(uTime * 14.0);
            float tearY = rand(vec2(tearSeed, 3.0));
            float tearHeight = 0.015 * uIntensity;
            if (abs(uv.y - tearY) < tearHeight && rand(vec2(tearSeed, 4.0)) > 0.6)
            {
                color = 1.0 - color;
            }

            gl_FragColor = vec4(color, a);
        }
    ";

    var elapsedTime:Float = 0;

    public function new()
    {
        // Un solo argumento: FlxRuntimeShader lo toma como fragment source
        // y resuelve el vertex internamente — mismo patrón que
        // ShaderManager.compileAndStore usa con los .frag reales del
        // proyecto (ej. S.frag). Pasar un vertex shader explícito acá
        // rompía la compilación en este build.
        super(FRAGMENT_SOURCE);
        setFloat("uIntensity", 0.0);
        setFloat("uTime", 0.0);
    }

    public function setIntensity(value:Float):Void
    {
        setFloat("uIntensity", value < 0 ? 0 : (value > 1 ? 1 : value));
    }

    public function tick(elapsed:Float):Void
    {
        elapsedTime += elapsed;
        setFloat("uTime", elapsedTime);
    }
}
#end
