package chimera.vslice;

import flixel.FlxCamera;
import flixel.FlxG;
import flixel.addons.display.FlxRuntimeShader;
import flixel.util.FlxColor;
import openfl.display.BitmapData;

/**
 * Shaders de V-Slice que usan los stages .hxc: GLSL propio, misma API pública que llaman los scripts.
 * Constructores con bloque (ShaderMacro de openfl 9.5.2).
 */

class VSWiggleEffectType
{
    public static var DREAMY:Int = 0;
    public static var WAVY:Int = 1;
    public static var HEAT_WAVE_HORIZONTAL:Int = 2;
    public static var HEAT_WAVE_VERTICAL:Int = 3;
    public static var FLAG:Int = 4;

    public static function toId(v:Dynamic):Int
    {
        if (v == null) return 0;
        if (Std.isOfType(v, Int)) return v;
        try { if (Reflect.isEnumValue(v)) return Type.enumIndex(v); } catch (e:Dynamic) {}
        return switch (Std.string(v).toUpperCase())
        {
            case "WAVY": 1;
            case "HEAT_WAVE_HORIZONTAL": 2;
            case "HEAT_WAVE_VERTICAL": 3;
            case "FLAG": 4;
            default: 0;
        };
    }
}

class VSWiggleEffectRuntime extends FlxRuntimeShader
{
    static var FRAG:String = "
#pragma header
uniform float uTime;
uniform int effectType;
uniform float uSpeed;
uniform float uFrequency;
uniform float uWaveAmplitude;
vec2 wave(vec2 p)
{
    vec2 px = 1.0 / openfl_TextureSize;
    if (effectType == 0)
    {
        p.x = floor(p.x / px.x) * px.x;
        p.y += floor(sin(p.x * uFrequency + uTime * uSpeed) * uWaveAmplitude / px.y) * px.y;
        p.y = floor(p.y / px.y) * px.y;
        p.x += floor(sin(p.y * uFrequency * 0.5 + uTime * uSpeed * 0.5) * uWaveAmplitude * 0.5 / px.x) * px.x;
    }
    else if (effectType == 1) p.y += sin(p.x * uFrequency + uTime * uSpeed) * uWaveAmplitude;
    else if (effectType == 2) p.x += sin(p.x * uFrequency + uTime * uSpeed) * uWaveAmplitude;
    else if (effectType == 3) p.y += sin(p.y * uFrequency + uTime * uSpeed) * uWaveAmplitude;
    else if (effectType == 4)
    {
        vec2 q = p;
        p.y += sin(q.y * uFrequency + 10.0 * q.x + uTime * uSpeed) * uWaveAmplitude;
        p.x += sin(q.x * uFrequency + 5.0 * q.y + uTime * uSpeed) * uWaveAmplitude;
    }
    return p;
}
void main()
{
    gl_FragColor = flixel_texture2D(bitmap, wave(openfl_TextureCoordv));
}";

    public var effectType(default, set):Dynamic = 0;
    public var waveSpeed(default, set):Float = 0;
    public var waveFrequency(default, set):Float = 0;
    public var waveAmplitude(default, set):Float = 0;
    var time:Float = 0;

    public function new(speed:Float = 0, freq:Float = 0, amplitude:Float = 0, ?effect:Dynamic)
    {
        super(FRAG);
        setFloat("uTime", 0);
        waveSpeed = speed;
        waveFrequency = freq;
        waveAmplitude = amplitude;
        effectType = effect;
    }

    public function update(elapsed:Float):Void
    {
        time += elapsed;
        try { setFloat("uTime", time); } catch (e:Dynamic) {}
    }

    function set_effectType(v:Dynamic):Dynamic { effectType = v; try { setInt("effectType", VSWiggleEffectType.toId(v)); } catch (e:Dynamic) {} return v; }
    function set_waveSpeed(v:Float):Float { waveSpeed = v; try { setFloat("uSpeed", v); } catch (e:Dynamic) {} return v; }
    function set_waveFrequency(v:Float):Float { waveFrequency = v; try { setFloat("uFrequency", v); } catch (e:Dynamic) {} return v; }
    function set_waveAmplitude(v:Float):Float { waveAmplitude = v; try { setFloat("uWaveAmplitude", v); } catch (e:Dynamic) {} return v; }
}

/**
 * funkin.graphics.shaders.OverlayBlend: mezcla "overlay" del sprite con una textura (limoRide).
 * El script asigna skyOverlay.funnyShit.input = bitmapData.
 */
class VSOverlayBlend extends FlxRuntimeShader
{
    static var FRAG:String = "
#pragma header
uniform float alphaShit;
uniform float xPos;
uniform float yPos;
uniform sampler2D funnyShit;
void main()
{
    vec4 base = flixel_texture2D(bitmap, openfl_TextureCoordv);
    vec4 over = texture2D(funnyShit, openfl_TextureCoordv + vec2(0.1, 0.2) + vec2(xPos, yPos));
    vec4 lo = 2.0 * base * over;
    vec4 hi = 1.0 - 2.0 * (1.0 - base) * (1.0 - over);
    gl_FragColor = mix(hi, lo, step(base, vec4(0.5)));
}";

    public var funnyX(default, set):Float = 0;
    public var funnyY(default, set):Float = 0;
    /** ShaderInput del sampler (V-Slice: campo generado por macro; acá el de data). */
    public var funnyShit(get, never):Dynamic;

    public function new()
    {
        super(FRAG);
        setFloat("xPos", 0);
        setFloat("yPos", 0);
        setFloat("alphaShit", 1);
    }

    function get_funnyShit():Dynamic return Reflect.field(data, "funnyShit");
    function set_funnyX(v:Float):Float { funnyX = v; try { setFloat("xPos", v); } catch (e:Dynamic) {} return v; }
    function set_funnyY(v:Float):Float { funnyY = v; try { setFloat("yPos", v); } catch (e:Dynamic) {} return v; }
}

/**
 * Lluvia de pantalla (filtro de cámara) o de sprite (spriteMode); sigue a la cámara vía updateViewInfo.
 * puddle/mask/lightMap/blurredScreen/lights solo se guardan (V-Slice los tiene comentados en su shader).
 */
class VSRuntimeRainShader extends FlxRuntimeShader
{
    static var FRAG:String = "
#pragma header
uniform vec2 uScreenResolution;
uniform vec4 uCameraBounds;
uniform vec4 uFrameBounds;
uniform float uTime;
uniform float uScale;
uniform float uIntensity;
uniform vec3 uRainColor;
uniform bool uSpriteMode;
float hash(vec2 a) { return fract(sin(dot(mod(a, vec2(1000.0)), vec2(12.9898, 78.233))) * 43758.5453); }
float drop(vec2 p, float layerScale)
{
    p *= 0.1;
    p.x += p.y * 0.1;
    p.y -= uTime * 500.0 / layerScale;
    p.y *= 0.03;
    float col = floor(p.x);
    p.y += mod(col, 2.0) * 0.5 + (hash(vec2(col)) - 0.5) * 0.3;
    vec2 cell = vec2(col, floor(p.y));
    p -= cell;
    p.x += (hash(cell.yx) * 2.0 - 1.0) * 0.35;
    vec2 d = abs(p - 0.5);
    float dist = max(d.x * 0.8, d.y * 0.5) - 0.1;
    return hash(cell) < mix(1.0, 0.1, uIntensity) ? 1.0 : dist;
}
void main()
{
    vec2 uv = openfl_TextureCoordv;
    vec2 view = uCameraBounds.zw - uCameraBounds.xy;
    vec2 world = uCameraBounds.xy + uv * view;
    vec2 shift = vec2(0.0);
    vec3 add = vec3(0.0);
    float amount = 0.0;
    float scales[4];
    scales[0] = 1.0; scales[1] = 1.8; scales[2] = 2.6; scales[3] = 4.8;
    for (int i = 0; i < 4; i++)
    {
        float s = scales[i];
        float r = drop((world + shift) * s / max(uScale, 0.0001) + 500.0 * float(i), s);
        if (r < 0.0)
        {
            float v = (1.0 - exp(r * 5.0)) / s * 2.0;
            shift += vec2(v * 10.0, -v * 2.0) * uScale;
            add += vec3(0.1, 0.15, 0.2) * v;
            amount += (1.0 - amount) * 0.75;
        }
    }
    vec4 tex = flixel_texture2D(bitmap, uv + shift / max(view, vec2(1.0)));
    vec3 c = tex.rgb + add * tex.a;
    c = mix(c, uRainColor * tex.a, 0.1 * amount);
    gl_FragColor = vec4(c, tex.a);
}";

    public var time(default, set):Float = 1;
    public var spriteMode(default, set):Bool = false;
    public var scale(default, set):Float = 1;
    public var intensity(default, set):Float = 0.5;
    public var puddleY:Float = 0;
    public var puddleScaleY:Float = 0;
    public var blurredScreen:BitmapData;
    public var mask:BitmapData;
    public var lightMap:BitmapData;
    public var numLightsSwag:Int = 0;
    public var rainColor(default, set):FlxColor = 0xFF6680CC;
    public var lights:Array<Dynamic> = [for (i in 0...8) {position: {value: [0.0, 0.0]}, color: {value: [0.0, 0.0, 0.0]}, radius: {value: [0.0]}}];

    public function new()
    {
        super(FRAG);
        try
        {
            setFloatArray("uScreenResolution", [FlxG.width, FlxG.height]);
            setFloatArray("uCameraBounds", [0, 0, FlxG.width, FlxG.height]);
            setFloatArray("uFrameBounds", [0, 0, 1, 1]);
        }
        catch (e:Dynamic) {}
        time = 1;
        scale = 1;
        intensity = 0.5;
        spriteMode = false;
        rainColor = 0xFF6680CC;
    }

    public function update(elapsed:Float):Void time += elapsed;

    public function updateViewInfo(screenWidth:Float, screenHeight:Float, camera:FlxCamera):Void
    {
        try
        {
            setFloatArray("uScreenResolution", [screenWidth, screenHeight]);
            if (camera != null) setFloatArray("uCameraBounds", [camera.viewLeft, camera.viewTop, camera.viewRight, camera.viewBottom]);
        }
        catch (e:Dynamic) {}
    }

    public function updateFrameInfo(frame:Dynamic):Void
    {
        try
        {
            var uv:Dynamic = frame.uv;
            setFloatArray("uFrameBounds", [uv.left, uv.top, uv.right, uv.bottom]);
        }
        catch (e:Dynamic) {}
    }

    function set_time(v:Float):Float { time = v; try { setFloat("uTime", v); } catch (e:Dynamic) {} return v; }
    function set_spriteMode(v:Bool):Bool { spriteMode = v; try { setBool("uSpriteMode", v); } catch (e:Dynamic) {} return v; }
    function set_scale(v:Float):Float { scale = v; try { setFloat("uScale", v); } catch (e:Dynamic) {} return v; }
    function set_intensity(v:Float):Float { intensity = v; try { setFloat("uIntensity", v); } catch (e:Dynamic) {} return v; }
    function set_rainColor(c:FlxColor):FlxColor
    {
        rainColor = c;
        try { setFloatArray("uRainColor", [c.red / 255, c.green / 255, c.blue / 255]); } catch (e:Dynamic) {}
        return c;
    }
}
