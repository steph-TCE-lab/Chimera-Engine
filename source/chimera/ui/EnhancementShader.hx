package chimera.ui;

import chimera.backend.ErrorHandledShader.ErrorHandledRuntimeShader;

/** Un solo pase; los vecinos solo se muestrean al activar bloom, blur o nitidez. */
class EnhancementShader extends ErrorHandledRuntimeShader
{
    public static final SOURCE:String = "
        #pragma header
        uniform float msSaturation;
        uniform float msContrast;
        uniform float msBrightness;
        uniform float msBloom;
        uniform float msBlur;
        uniform float msGrain;
        uniform float msSharpness;
        uniform float msVignette;
        uniform float msQuality;
        uniform float msTime;
        void main()
        {
            vec2 uv = openfl_TextureCoordv;
            vec4 c = texture2D(bitmap, uv);
            vec3 rgb = c.rgb;
            if (msQuality < 1.5 && (msBloom > 0.001 || msBlur > 0.001 || msSharpness > 0.001))
            {
                float radius = max(1.0 + msBlur * 5.0, msBloom > 0.001 ? 3.0 : 1.0);
                vec2 p = radius / openfl_TextureSize;
                vec2 lo = vec2(0.5) / openfl_TextureSize;
                vec2 hi = vec2(1.0) - lo;
                vec3 a = texture2D(bitmap, clamp(uv + vec2(p.x, 0.0), lo, hi)).rgb;
                vec3 b = texture2D(bitmap, clamp(uv - vec2(p.x, 0.0), lo, hi)).rgb;
                vec3 d = texture2D(bitmap, clamp(uv + vec2(0.0, p.y), lo, hi)).rgb;
                vec3 e = texture2D(bitmap, clamp(uv - vec2(0.0, p.y), lo, hi)).rgb;
                vec3 average = (rgb * 4.0 + a + b + d + e) / 8.0;
                vec3 glow = max(a - vec3(0.72), vec3(0.0)) + max(b - vec3(0.72), vec3(0.0))
                    + max(d - vec3(0.72), vec3(0.0)) + max(e - vec3(0.72), vec3(0.0));
                if (msQuality < 0.5)
                {
                    vec3 f = texture2D(bitmap, clamp(uv + p, lo, hi)).rgb;
                    vec3 g = texture2D(bitmap, clamp(uv - p, lo, hi)).rgb;
                    vec3 h = texture2D(bitmap, clamp(uv + vec2(p.x, -p.y), lo, hi)).rgb;
                    vec3 j = texture2D(bitmap, clamp(uv + vec2(-p.x, p.y), lo, hi)).rgb;
                    average = (average * 8.0 + f + g + h + j) / 12.0;
                    glow += max(f - vec3(0.72), vec3(0.0)) + max(g - vec3(0.72), vec3(0.0))
                        + max(h - vec3(0.72), vec3(0.0)) + max(j - vec3(0.72), vec3(0.0));
                    glow *= 0.125;
                }
                else glow *= 0.25;
                rgb = mix(rgb, average, msBlur);
                rgb += (c.rgb - average) * msSharpness;
                rgb += glow * msBloom * 0.65 * c.a;
            }
            float luma = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
            rgb = mix(vec3(luma), rgb, msSaturation);
            rgb = ((rgb - vec3(0.5 * c.a)) * msContrast + vec3(0.5 * c.a)) * msBrightness;
            if (msVignette > 0.001)
            {
                vec2 edge = (uv - 0.5) * 2.0;
                rgb *= 1.0 - smoothstep(0.25, 1.5, dot(edge, edge)) * msVignette * 0.65;
            }
            if (msGrain > 0.001)
            {
                float noise = fract(sin(dot(floor(uv * openfl_TextureSize) + msTime, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
                rgb += noise * msGrain * 0.12 * c.a;
            }
            gl_FragColor = vec4(clamp(rgb, vec3(0.0), vec3(c.a)), c.a);
        }
    ";

    public function new()
    {
        super("camMS", SOURCE);
    }
}
