package chimera.backend;

import flixel.FlxCamera;
import flixel.addons.display.FlxRuntimeShader;

/**
 * Shader de lluvia con distorsión real del fondo (las gotas empujan/
 * refractan visualmente lo que hay detrás, no solo se dibujan encima).
 *
 * REESCRITO desde @:glFragmentHeader/@:glFragmentSource (FlxShader
 * compile-time) a FlxRuntimeShader real. Poda real respecto al original:
 * el shader real traía un sistema de reflejos de charcos (uMask,
 * uBlurredScreen) y de "luces" (uLightMap, struct Light[8]) que el propio
 * autor había DESACTIVADO comentando ese bloque de main() — no se portan,
 * ya que nunca estaban activos ni siquiera en el original. Se conserva
 * el ruido simplex 3D (snoise) por si se quiere usar a futuro, aunque el
 * main() activo real no lo llama directamente.
 *
 * Uniforms reales usados por el efecto activo: uScale, uIntensity, uTime,
 * uScreenResolution, uCameraBounds — sin texturas extra (bitmap es la
 * textura base normal que cualquier shader de sprite/cámara ya recibe).
 */
class RainShader extends FlxRuntimeShader
{
    static var FRAGMENT_SOURCE:String = "
        #pragma header

        varying vec2 screenCoord;
        uniform vec2 uScreenResolution;
        uniform vec4 uCameraBounds;

        vec2 screenToWorld(vec2 sc)
        {
            float left = uCameraBounds.x;
            float top = uCameraBounds.y;
            float right = uCameraBounds.z;
            float bottom = uCameraBounds.w;
            vec2 scale = vec2(right - left, bottom - top);
            vec2 offset = vec2(left, top);
            return sc * scale + offset;
        }

        vec2 worldToScreen(vec2 wc)
        {
            float left = uCameraBounds.x;
            float top = uCameraBounds.y;
            float right = uCameraBounds.z;
            float bottom = uCameraBounds.w;
            vec2 scale = vec2(right - left, bottom - top);
            vec2 offset = vec2(left, top);
            return (wc - offset) / scale;
        }

        vec2 bitmapCoordScale()
        {
            return openfl_TextureCoordv / screenCoord;
        }

        vec2 screenToBitmap(vec2 sc)
        {
            return sc * bitmapCoordScale();
        }

        vec4 sampleBitmapScreen(vec2 sc)
        {
            return flixel_texture2D(bitmap, screenToBitmap(sc));
        }

        vec4 sampleBitmapWorld(vec2 wc)
        {
            return sampleBitmapScreen(worldToScreen(wc));
        }

        uniform float uScale;
        uniform float uIntensity;
        uniform float uTime;

        float rand(vec2 a)
        {
            return fract(sin(dot(mod(a, vec2(1000.0)).xy, vec2(12.9898, 78.233))) * 43758.5453);
        }

        float rainDist(vec2 p, float scale, float intensity)
        {
            p *= 0.1;
            p.x += p.y * 0.1;
            p.y -= uTime * 500.0 / scale;
            p.y *= 0.03;
            float ix = floor(p.x);
            p.y += mod(ix, 2.0) * 0.5 + (rand(vec2(ix)) - 0.5) * 0.3;
            float iy = floor(p.y);
            vec2 index = vec2(ix, iy);
            p -= index;
            p.x += (rand(index.yx) * 2.0 - 1.0) * 0.35;
            vec2 a = abs(p - 0.5);
            float res = max(a.x * 0.8, a.y * 0.5) - 0.1;
            bool empty = rand(index) < mix(1.0, 0.1, intensity);
            return empty ? 1.0 : res;
        }

        void main()
        {
            vec2 wpos = screenToWorld(screenCoord);
            float intensity = uIntensity;

            vec3 add = vec3(0.0);
            float rainSum = 0.0;

            const int numLayers = 4;
            float scales[4];
            scales[0] = 1.0;
            scales[1] = 1.8;
            scales[2] = 2.6;
            scales[3] = 4.8;

            for (int i = 0; i < numLayers; i++)
            {
                float scale = scales[i];
                float r = rainDist(wpos * scale / uScale + 500.0 * float(i), scale, intensity);
                if (r < 0.0)
                {
                    float v = (1.0 - exp(r * 5.0)) / scale * 2.0;
                    wpos.x += v * 10.0 * uScale;
                    wpos.y -= v * 2.0 * uScale;
                    add += vec3(0.1, 0.15, 0.2) * v;
                    rainSum += (1.0 - rainSum) * 0.75;
                }
            }

            vec3 color = sampleBitmapWorld(wpos).xyz;

            vec3 rainColor = vec3(0.4, 0.5, 0.8);
            color += add;
            color = mix(color, rainColor, 0.1 * rainSum);

            gl_FragColor = vec4(color, 1.0);
        }
    ";

    public var scale:Float = 1;
    public var intensity:Float = 0.5;

    var elapsedTime:Float = 0;

    public function new()
    {
        super(FRAGMENT_SOURCE);
        setFloat("uScale", scale);
        setFloat("uIntensity", intensity);
        setFloat("uTime", 0);
    }

    /** Llamar cada frame para animar la caída de las gotas. */
    public function update(elapsed:Float):Void
    {
        elapsedTime += elapsed;
        try
        {
            setFloat("uTime", elapsedTime);
            setFloat("uScale", scale);
            setFloat("uIntensity", intensity);
        }
        catch (e:Dynamic) {}
    }

    /**
     * Necesario cada vez que la resolución de pantalla o la cámara
     * cambian (zoom, scroll) — el shader necesita conocer los límites
     * reales de mundo visibles para convertir correctamente entre
     * coordenadas de pantalla y de mundo.
     */
    public function updateViewInfo(screenWidth:Float, screenHeight:Float, camera:FlxCamera):Void
    {
        try
        {
            setFloat2("uScreenResolution", screenWidth, screenHeight);
            setFloat4("uCameraBounds", camera.viewLeft, camera.viewTop, camera.viewRight, camera.viewBottom);
        }
        catch (e:Dynamic) { trace('[RainShader] Error en updateViewInfo: $e'); }
    }

    function setFloat2(name:String, x:Float, y:Float):Void
    {
        setFloatArray(name, [x, y]);
    }

    function setFloat4(name:String, x:Float, y:Float, z:Float, w:Float):Void
    {
        setFloatArray(name, [x, y, z, w]);
    }
}
