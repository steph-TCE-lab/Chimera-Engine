#pragma header

void main() {
    vec2 uv = openfl_TextureCoordv;
    vec2 p = 1.0 / openfl_TextureSize;

    vec4 c = flixel_texture2D(bitmap, uv);
    vec4 l = flixel_texture2D(bitmap, uv + vec2(-p.x, 0.0));
    vec4 r = flixel_texture2D(bitmap, uv + vec2(p.x, 0.0));
    vec4 u = flixel_texture2D(bitmap, uv + vec2(0.0, -p.y));
    vec4 d = flixel_texture2D(bitmap, uv + vec2(0.0, p.y));

    vec4 s = (c * 12.0 + l + r + u + d) / 16.0;

    vec2 mbDir = vec2(p.x * 1.25, p.y * 0.75);
    vec4 b = s;
    b += flixel_texture2D(bitmap, uv - mbDir);
    b += flixel_texture2D(bitmap, uv - mbDir * 2.0);
    
    b /= 3.0; // PGM28 r98: 3 muestras (s + 2 de motion blur); /5 dejaba color y alpha al 60%

    b.rgb = (b.rgb - 0.5 * b.a) * 1.05 + 0.5 * b.a;

    gl_FragColor = b;
}