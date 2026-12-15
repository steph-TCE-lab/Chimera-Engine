// Depth of Field simple (blur radial con foco central)
// Uso: ShaderManager.instance.loadShader("dof", "dof.frag");
//      ShaderManager.instance.applyShaderToCamera("dof", camGame, false);
//      ShaderManager.instance.setShaderFloat("dof", "u_focusRadius", 0.65);
//      ShaderManager.instance.setShaderFloat("dof", "u_blurStrength", 0.8);
// Valores recomendados para un efecto SUTIL: focusRadius alto (0.6-0.8),
// blurStrength bajo (0.5-1.0). Los defaults anteriores (0.35 / 2.0) hacían
// que casi toda la pantalla quedara borrosa salvo un círculo pequeño.

uniform float u_focusRadius;   // 0.0 - 1.0, radio nítido desde el centro (default 0.65)
uniform float u_blurStrength;  // fuerza del blur en los bordes (default 0.8)

vec4 mainImage(vec4 color, vec2 texcoord)
{
    vec2 center = vec2(0.5, 0.5);
    vec2 diff = texcoord - center;
    // Corrección simple de aspecto para que el "foco" sea circular, no elíptico
    diff.x *= 1.777778; // asumiendo 16:9; ajustar si tu resolución es distinta
    float dist = length(diff);

    float focusR = (u_focusRadius > 0.0) ? u_focusRadius : 0.65;
    float strength = (u_blurStrength > 0.0) ? u_blurStrength : 0.8;

    // Cuánto blur aplicar: 0 dentro del radio de foco, crece hacia afuera.
    // Divisor (1.0 - focusR) normaliza la transición para que SIEMPRE
    // termine de crecer justo en el borde de pantalla, sin importar focusR.
    float falloffRange = max(1.0 - focusR, 0.05);
    float blurAmount = clamp(((dist - focusR) / falloffRange) * strength, 0.0, 1.0);

    if (blurAmount <= 0.01)
        return color;

    // Blur simple de 9 muestras (box blur), escalado por blurAmount
    float texelSize = 0.0018 * blurAmount;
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
