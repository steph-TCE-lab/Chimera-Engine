package chimera.backend;

import flixel.FlxG;
import flixel.addons.display.FlxRuntimeShader;
import flixel.sound.FlxSound;
import flixel.util.FlxColor;
import openfl.filters.BitmapFilter;
import openfl.filters.ShaderFilter;
#if (cpp && lime_openal && CHIMERA_EFX)
import lime.media.openal.AL;
import lime.media.openal.ALAuxiliaryEffectSlot;
import lime.media.openal.ALEffect;
#end

/**
 * Ronda 117: submenú "Mejoras" de Opciones.
 *  - Visual: saturación / contraste / brillo con un ShaderFilter en FlxG.game (todo el juego, menús incluidos).
 *    Se agrega AL FINAL de los filtros existentes y se re-agrega si un mod los reemplaza; con valores neutros se quita.
 *  - Modo Focus: oscurece camGame (color de cámara) en PlayState para leer mejor las flechas.
 *  - Audio: realce de bajos y claridad con OpenAL EFX (ecualizador en envío auxiliar). Si EFX no está
 *    disponible (no OpenAL Soft) queda desactivado sin error.
 *    Ronda 131: DESACTIVADO por defecto (solo con -D CHIMERA_EFX). El hilo mezclador de OpenAL Soft (lime.ndll)
 *    crasheaba con access violation en el ecualizador (mulps sobre memoria no alineada) al arrancar.
 *    Ronda 133: las mismas opciones ahora usan AudioEQ (filtro al cargar, sin EFX).
 * Valores en ClientPrefs.gameplaySettings (enh*), guardados con saveSettings().
 */
class Enhancements
{
    public static inline var KEY_BASS:String = "enhBass";
    public static inline var KEY_CLARITY:String = "enhClarity";
    public static inline var KEY_SAT:String = "enhSaturation";
    public static inline var KEY_CONTRAST:String = "enhContrast";
    public static inline var KEY_BRIGHT:String = "enhBrightness";
    public static inline var KEY_FOCUS:String = "enhFocus";

    static var inited:Bool = false;
    static var tick:Float = 0;

    static var gradeShader:FlxRuntimeShader;
    static var gradeFilter:ShaderFilter;
    static var gradeFailed:Bool = false;

    #if (cpp && lime_openal && CHIMERA_EFX)
    static var efxEffect:ALEffect;
    static var efxSlot:ALAuxiliaryEffectSlot;
    static var efxFailed:Bool = false;
    static var lastBass:Float = -1;
    static var lastClarity:Float = -1;
    static var attached:haxe.ds.ObjectMap<Dynamic, Bool> = new haxe.ds.ObjectMap();
    #end

    static inline var GRADE_FRAG:String = "
        #pragma header
        uniform float u_sat;
        uniform float u_con;
        uniform float u_bri;
        void main()
        {
            vec4 c = texture2D(bitmap, openfl_TextureCoordv);
            vec3 rgb = c.rgb;
            float l = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
            rgb = mix(vec3(l), rgb, u_sat);
            rgb = (rgb - 0.5 * c.a) * u_con + 0.5 * c.a;
            rgb *= u_bri;
            gl_FragColor = vec4(clamp(rgb, 0.0, c.a), c.a);
        }
    ";

    public static function get(key:String, def:Float):Float
    {
        var v:Dynamic = ClientPrefs.getGameplaySetting(key, def);
        var f:Float = (v == null) ? def : Std.parseFloat(Std.string(v));
        return Math.isNaN(f) ? def : f;
    }

    public static function set(key:String, v:Float):Void
    {
        ClientPrefs.gameplaySettings.set(key, v);
        if (key == KEY_BASS || key == KEY_CLARITY) Paths.invalidateSoundCache();
        refresh();
    }

    public static function resetAll():Void
    {
        ClientPrefs.gameplaySettings.set(KEY_BASS, 0.0);
        ClientPrefs.gameplaySettings.set(KEY_CLARITY, 0.0);
        ClientPrefs.gameplaySettings.set(KEY_SAT, 1.0);
        ClientPrefs.gameplaySettings.set(KEY_CONTRAST, 1.0);
        ClientPrefs.gameplaySettings.set(KEY_BRIGHT, 1.0);
        ClientPrefs.gameplaySettings.set(KEY_FOCUS, 0.0);
        Paths.invalidateSoundCache();
        refresh();
    }

    public static function init():Void
    {
        if (inited) return;
        inited = true;
        FlxG.signals.postUpdate.add(onPostUpdate);
        refresh();
    }

    /** Aplica de inmediato (al cambiar una opción). */
    public static function refresh():Void
    {
        try { updateGrade(); } catch (e:Dynamic) trace('[Enhancements] grade: $e');
        try { updateAudio(true); } catch (e:Dynamic) trace('[Enhancements] audio: $e');
    }

    static function onPostUpdate():Void
    {
        tick += FlxG.elapsed;
        if (tick < 0.25) return;
        tick = 0;
        try { updateGrade(); } catch (e:Dynamic) {}
        try { updateAudio(false); } catch (e:Dynamic) {}
    }

    // ------------------------------------------------------------------
    //  Visual
    // ------------------------------------------------------------------
    static function updateGrade():Void
    {
        if (FlxG.game == null) return;
        var sat = get(KEY_SAT, 1), con = get(KEY_CONTRAST, 1), bri = get(KEY_BRIGHT, 1);
        var neutral = Math.abs(sat - 1) < 0.001 && Math.abs(con - 1) < 0.001 && Math.abs(bri - 1) < 0.001;
        var cur:Array<BitmapFilter> = FlxG.game.filters;
        var has = cur != null && gradeFilter != null && cur.indexOf(gradeFilter) >= 0;

        if (neutral || gradeFailed)
        {
            if (has) { cur.remove(gradeFilter); FlxG.game.filters = cur.length > 0 ? cur : null; }
            return;
        }
        if (gradeShader == null)
        {
            try
            {
                gradeShader = new FlxRuntimeShader(GRADE_FRAG);
                gradeFilter = new ShaderFilter(gradeShader);
            }
            catch (e:Dynamic)
            {
                gradeFailed = true;
                trace('[Enhancements] No se pudo crear el shader de color: $e');
                return;
            }
        }
        gradeShader.setFloat("u_sat", sat);
        gradeShader.setFloat("u_con", con);
        gradeShader.setFloat("u_bri", bri);
        if (!has)
        {
            if (cur == null) cur = [];
            cur.push(gradeFilter);
            FlxG.game.filters = cur;
        }
    }

    /** Multiplicador de color para camGame (Modo Focus). */
    public static function focusColor():FlxColor
    {
        var f = Math.max(0, Math.min(0.9, get(KEY_FOCUS, 0)));
        return FlxColor.fromRGBFloat(1 - f, 1 - f, 1 - f);
    }

    public static function focusActive():Bool return get(KEY_FOCUS, 0) > 0.001;

    // ------------------------------------------------------------------
    //  Audio (OpenAL EFX)
    // ------------------------------------------------------------------
    static function updateAudio(force:Bool):Void
    {
        #if (cpp && lime_openal && CHIMERA_EFX)
        if (efxFailed) return;
        var bass = get(KEY_BASS, 0), clarity = get(KEY_CLARITY, 0);
        var on = bass > 0.001 || clarity > 0.001;
        if (!on)
        {
            if (attached.keys().hasNext()) detachAll();
            lastBass = lastClarity = -1;
            return;
        }
        if (efxSlot == null && !createEfx()) return;
        if (force || bass != lastBass || clarity != lastClarity)
        {
            lastBass = bass;
            lastClarity = clarity;
            AL.effectf(efxEffect, AL.EQUALIZER_LOW_GAIN, 0.126 + bass * 1.6);
            AL.effectf(efxEffect, AL.EQUALIZER_LOW_CUTOFF, 180);
            AL.effectf(efxEffect, AL.EQUALIZER_MID1_GAIN, 0.126);
            AL.effectf(efxEffect, AL.EQUALIZER_MID2_GAIN, 0.126);
            AL.effectf(efxEffect, AL.EQUALIZER_HIGH_GAIN, 0.126 + clarity * 1.2);
            AL.effectf(efxEffect, AL.EQUALIZER_HIGH_CUTOFF, 5000);
            // EFX: los cambios del efecto se aplican al volver a cargarlo en el slot.
            AL.auxi(efxSlot, AL.EFFECTSLOT_EFFECT, efxEffect);
        }
        var seen = new haxe.ds.ObjectMap<Dynamic, Bool>();
        if (FlxG.sound.music != null) attachSound(FlxG.sound.music, seen);
        for (s in FlxG.sound.list) if (s != null) attachSound(s, seen);
        attached = seen;
        #end
    }

    #if (cpp && lime_openal && CHIMERA_EFX)
    static function createEfx():Bool
    {
        try
        {
            efxEffect = AL.createEffect();
            efxSlot = AL.createAux();
            if (efxEffect == null || efxSlot == null) throw "EFX no disponible";
            AL.effecti(efxEffect, AL.EFFECT_TYPE, AL.EFFECT_EQUALIZER);
            AL.auxf(efxSlot, AL.EFFECTSLOT_GAIN, 1.0);
            AL.auxi(efxSlot, AL.EFFECTSLOT_EFFECT, efxEffect);
            return true;
        }
        catch (e:Dynamic)
        {
            efxFailed = true;
            efxEffect = null;
            efxSlot = null;
            trace('[Enhancements] OpenAL EFX no disponible, mejoras de audio desactivadas: $e');
            return false;
        }
    }

    static function audioSource(s:FlxSound):Dynamic
    {
        @:privateAccess {
            var ch = s._channel;
            return ch != null ? ch.__audioSource : null;
        }
    }

    static function handleOf(src:Dynamic):Dynamic
    {
        if (src == null) return null;
        @:privateAccess {
            var a:lime.media.AudioSource = src;
            var be = a.__backend;
            return be != null ? be.handle : null;
        }
    }

    static function attachSound(s:FlxSound, seen:haxe.ds.ObjectMap<Dynamic, Bool>):Void
    {
        var src = audioSource(s);
        if (src == null || seen.exists(src)) return;
        seen.set(src, true);
        if (attached.exists(src)) return;
        var h:Dynamic = handleOf(src);
        if (h == null) return;
        try AL.source3i(h, AL.AUXILIARY_SEND_FILTER, efxSlot, 0, AL.FILTER_NULL) catch (e:Dynamic) {}
    }

    static function detachAll():Void
    {
        if (FlxG.sound.music != null) detachSound(FlxG.sound.music);
        for (s in FlxG.sound.list) if (s != null) detachSound(s);
        attached = new haxe.ds.ObjectMap();
    }

    static function detachSound(s:FlxSound):Void
    {
        var h:Dynamic = handleOf(audioSource(s));
        if (h == null) return;
        try AL.removeSend(h, 0) catch (e:Dynamic) {}
    }
    #end
}
