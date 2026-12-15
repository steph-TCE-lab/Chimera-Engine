// Depth of Field simple (blur radial con foco central)
// Uso: ShaderManager.instance.loadShader("dof", "dof.frag");
//      ShaderManager.instance.applyShaderToCamera("dof", camGame, false);
//      ShaderManager.instance.setShaderFloat("dof", "u_focusRadius", 0.35);
//      ShaderManager.instance.setShaderFloat("dof", "u_blurStrength", 2.0);

uniform float u_focusRadius;   // 0.0 - 1.0, radio nítido desde el centro (default 0.35)
uniform float u_blurStrength;  // fuerza del blur en los bordes (default 2.0)
uniform float u_aspectFix;     // 1.0 = auto-corregido abajo, dejar en 0 si no se setea

vec4 mainImage(vec4 color, vec2 texcoord)
{
    vec2 center = vec2(0.5, 0.5);
    vec2 diff = texcoord - center;
    // Corrección simple de aspecto para que el "foco" sea circular, no elíptico
    diff.x *= 1.777778; // asumiendo 16:9; ajustar si tu resolución es distinta
    float dist = length(diff);

    float focusR = (u_focusRadius > 0.0) ? u_focusRadius : 0.35;
    float strength = (u_blurStrength > 0.0) ? u_blurStrength : 2.0;

    // Cuánto blur aplicar: 0 dentro del radio de foco, crece hacia afuera
    float blurAmount = clamp((dist - focusR) * strength, 0.0, 1.0);

    if (blurAmount <= 0.001)
        return color;

    // Blur simple de 9 muestras (box blur), escalado por blurAmount
    float texelSize = 0.0025 * blurAmount * strength;
    vec4 sum = vec4(0.0);
    sum += flixel_texture2D(bitmap, texcoord + vec2(-texelSize, -texelSize));
    sum += flixel_texture2D(bitmap, texcoord + vec2( 0.0,       -texelSize));
    sum += flixel_texture2D(bitmap, texcoord + vec2( texelSize, -texelSize));
    sum += flixel_texture2D(bitmap, texcoord + vec2(-texelSize,  0.0));
    sum += flixel_texture2D(bitmap, texcoord);
    sum += flixel_texture2D(bitmap, texcoord + vec2( texelSize,  0.0));
    sum += flixel_texture2D(bitmap, texcoord + vec2(-texelSize,  texelSize));
    sum += flixel_texture2D(bitmap, texcoord + vec2( 0.0,        texelSize));
    sum += flixel_texture2D(bitmap, texcoord + vec2( texelSize,  texelSize));
    sum /= 9.0;

    return mix(color, sum, blurAmount);
}
