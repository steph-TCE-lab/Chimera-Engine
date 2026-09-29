package chimera.backend;

import flixel.addons.display.FlxRuntimeShader;

/**
 * Efecto de distorsión ondulante — 5 modos (dreamy, wavy, heat wave
 * horizontal/vertical, flag), útil para fondos de menú, efectos de
 * "sueño"/calor, o banderas ondeando.
 *
 * REESCRITO: igual que ColorSwap/OverlayShader, el original usaba
 * @:glFragmentSource + FlxShader (compile-time) — migrado a
 * FlxRuntimeShader real. La lógica GLSL en sí ya era válida, así que la
 * migración es directa. También se simplificó set_effectType: la versión
 * original convertía el enum a nombre de string y lo buscaba en
 * getConstructors() para hallar su índice — funciona pero es indirecto;
 * un switch directo es más simple y evita cualquier ambigüedad si el
 * orden de declaración del enum cambia en el futuro.
 */
enum WiggleEffectType
{
    DREAMY;
    WAVY;
    HEAT_WAVE_HORIZONTAL;
    HEAT_WAVE_VERTICAL;
    FLAG;
}

class WiggleEffect
{
    public var shader(default, null):FlxRuntimeShader;
    public var effectType(default, set):WiggleEffectType = DREAMY;
    public var waveSpeed(default, set):Float = 0;
    public var waveFrequency(default, set):Float = 0;
    public var waveAmplitude(default, set):Float = 0;

    static var FRAGMENT_SOURCE:String = "
        #pragma header

        uniform float uTime;
        uniform int effectType;
        uniform float uSpeed;
        uniform float uFrequency;
        uniform float uWaveAmplitude;

        const int EFFECT_TYPE_DREAMY = 0;
        const int EFFECT_TYPE_WAVY = 1;
        const int EFFECT_TYPE_HEAT_WAVE_HORIZONTAL = 2;
        const int EFFECT_TYPE_HEAT_WAVE_VERTICAL = 3;
        const int EFFECT_TYPE_FLAG = 4;

        vec2 sineWave(vec2 pt)
        {
            float x = 0.0;
            float y = 0.0;

            if (effectType == EFFECT_TYPE_DREAMY)
            {
                float offsetX = sin(pt.y * uFrequency + uTime * uSpeed) * uWaveAmplitude;
                pt.x += offsetX;
            }
            else if (effectType == EFFECT_TYPE_WAVY)
            {
                float offsetY = sin(pt.x * uFrequency + uTime * uSpeed) * uWaveAmplitude;
                pt.y += offsetY;
            }
            else if (effectType == EFFECT_TYPE_HEAT_WAVE_HORIZONTAL)
            {
                x = sin(pt.x * uFrequency + uTime * uSpeed) * uWaveAmplitude;
            }
            else if (effectType == EFFECT_TYPE_HEAT_WAVE_VERTICAL)
            {
                y = sin(pt.y * uFrequency + uTime * uSpeed) * uWaveAmplitude;
            }
            else if (effectType == EFFECT_TYPE_FLAG)
            {
                y = sin(pt.y * uFrequency + 10.0 * pt.x + uTime * uSpeed) * uWaveAmplitude;
                x = sin(pt.x * uFrequency + 5.0 * pt.y + uTime * uSpeed) * uWaveAmplitude;
            }

            return vec2(pt.x + x, pt.y + y);
        }

        void main()
        {
            vec2 uv = sineWave(openfl_TextureCoordv);
            gl_FragColor = flixel_texture2D(bitmap, uv);
        }
    ";

    public function new():Void
    {
        shader = new FlxRuntimeShader(FRAGMENT_SOURCE);
        setValue(0);
        set_effectType(DREAMY);
        set_waveSpeed(0);
        set_waveFrequency(0);
        set_waveAmplitude(0);
    }

    public function update(elapsed:Float):Void
    {
        try { shader.setFloat("uTime", getTime() + elapsed); } catch (e:Dynamic) {}
        _time += elapsed;
    }

    var _time:Float = 0;

    public function setValue(value:Float):Void
    {
        _time = value;
        try { shader.setFloat("uTime", value); } catch (e:Dynamic) {}
    }

    function getTime():Float return _time;

    function set_effectType(v:WiggleEffectType):WiggleEffectType
    {
        effectType = v;
        var index = switch (v)
        {
            case DREAMY: 0;
            case WAVY: 1;
            case HEAT_WAVE_HORIZONTAL: 2;
            case HEAT_WAVE_VERTICAL: 3;
            case FLAG: 4;
        };
        try { shader.setInt("effectType", index); } catch (e:Dynamic) {}
        return v;
    }

    function set_waveSpeed(v:Float):Float
    {
        waveSpeed = v;
        try { shader.setFloat("uSpeed", v); } catch (e:Dynamic) {}
        return v;
    }

    function set_waveFrequency(v:Float):Float
    {
        waveFrequency = v;
        try { shader.setFloat("uFrequency", v); } catch (e:Dynamic) {}
        return v;
    }

    function set_waveAmplitude(v:Float):Float
    {
        waveAmplitude = v;
        try { shader.setFloat("uWaveAmplitude", v); } catch (e:Dynamic) {}
        return v;
    }
}
