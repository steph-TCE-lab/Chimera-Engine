// Sharpen (unsharp mask simple) - realza bordes/detalle
// Uso: ShaderManager.instance.loadShader("sharpen", "sharpen.frag");
//      ShaderManager.instance.applyShaderToCamera("sharpen", camGame, false);
//      ShaderManager.instance.setShaderFloat("sharpen", "u_amount", 0.5);

uniform float u_amount; // 0.0 = sin efecto, 1.0 = fuerte (default 0.5)
uniform float u_texelSize; // tamaño de texel, default 0.0015

vec4 mainImage(vec4 color, vec2 texcoord)
{
    float amount = (u_amount > 0.0) ? u_amount : 0.5;
    float texel = (u_texelSize > 0.0) ? u_texelSize : 0.0015;

    vec4 center = flixel_texture2D(bitmap, texcoord);
    vec4 up     = flixel_texture2D(bitmap, texcoord + vec2(0.0, -texel));
    vec4 down   = flixel_texture2D(bitmap, texcoord + vec2(0.0,  texel));
    vec4 left   = flixel_texture2D(bitmap, texcoord + vec2(-texel, 0.0));
    vec4 right  = flixel_texture2D(bitmap, texcoord + vec2( texel, 0.0));

    vec4 blur = (up + down + left + right) * 0.25;
    vec4 sharpened = center + (center - blur) * amount;

    return vec4(clamp(sharpened.rgb, 0.0, 1.0), color.a);
}
