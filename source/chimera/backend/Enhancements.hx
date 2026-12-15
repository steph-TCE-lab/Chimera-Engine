package chimera.backend;

import flixel.FlxG;
import flixel.FlxCamera;
import flixel.addons.display.FlxRuntimeShader;
import flixel.sound.FlxSound;
import flixel.util.FlxColor;
import openfl.filters.ColorMatrixFilter;
import openfl.filters.ShaderFilter;
import chimera.ui.CamMS;
import chimera.ui.EnhancementShader;
#if (cpp && lime_openal && CHIMERA_EFX)
import lime.media.openal.AL;
import lime.media.openal.ALAuxiliaryEffectSlot;
import lime.media.openal.ALEffect;
#end

/** Ajustes persistentes de audio y composición global en camMS. */
class Enhancements
{
    public static inline var KEY_BASS:String = "enhBass";
    public static inline var KEY_CLARITY:String = "enhClarity";
    public static inline var KEY_SAT:String = "enhSaturation";
    public static inline var KEY_CONTRAST:String = "enhContrast";
    public static inline var KEY_BRIGHT:String = "enhBrightness";
    public static inline var KEY_FOCUS:String = "enhFocus";
    public static inline var KEY_BLOOM:String = "enhBloom";
    public static inline var KEY_BLUR:String = "enhBlur";
    public static inline var KEY_GRAIN:String = "enhGrain";
    public static inline var KEY_SHARP:String = "enhSharpness";
    public static inline var KEY_VIGNETTE:String = "enhVignette";

    static var inited:Bool = false;
    static var tick:Float = 0;
    static var grainTick:Float = 0;
    static var grainFrame:Int = 0;
    static var grainActive:Bool = false;
    static var lastSignature:String = "";
    static var output:CamMS;
    static var gradeShader:FlxRuntimeShader;
    static var gradeFilter:ShaderFilter;
    static var gradeFailed:Bool = false;
    static var focus:Float = 0;
    static var focusCamera:FlxCamera;
    static var focusBase:FlxColor = FlxColor.WHITE;
    static var focusApplied:FlxColor = FlxColor.WHITE;

    #if (cpp && lime_openal && CHIMERA_EFX)
    static var efxEffect:ALEffect;
    static var efxSlot:ALAuxiliaryEffectSlot;
    static var efxFailed:Bool = false;
    static var lastBass:Float = -1;
    static var lastClarity:Float = -1;
    static var attached:haxe.ds.ObjectMap<Dynamic, Bool> = new haxe.ds.ObjectMap();
    #end

    static function bound(key:String, value:Float, fallback:Float):Float
    {
        if (Math.isNaN(value) || !Math.isFinite(value)) value = fallback;
        return switch (key)
        {
            case KEY_SAT: Math.max(0, Math.min(2, value));
            case KEY_CONTRAST, KEY_BRIGHT: Math.max(0.5, Math.min(1.5, value));
            case KEY_FOCUS: Math.max(0, Math.min(0.9, value));
            default: Math.max(0, Math.min(1, value));
        };
    }

    public static function get(key:String, def:Float):Float
    {
        var value:Dynamic = ClientPrefs.getGameplaySetting(key, def);
        if (value == null) return bound(key, def, def);
        if (Std.isOfType(value, Float)) return bound(key, cast value, def);
        return bound(key, Std.parseFloat(Std.string(value)), def);
    }

    public static function set(key:String, value:Float):Void
    {
        var fallback = key == KEY_SAT || key == KEY_CONTRAST || key == KEY_BRIGHT ? 1.0 : 0.0;
        var v = bound(key, value, fallback);
        if (get(key, fallback) == v) return;
        ClientPrefs.gameplaySettings.set(key, v);
        if (key == KEY_BASS || key == KEY_CLARITY) Paths.invalidateSoundCache();
        refresh();
    }

    public static function resetAll():Void
    {
        for (key in [KEY_BASS, KEY_CLARITY, KEY_FOCUS, KEY_BLOOM, KEY_BLUR, KEY_GRAIN, KEY_SHARP, KEY_VIGNETTE])
            ClientPrefs.gameplaySettings.set(key, 0.0);
        for (key in [KEY_SAT, KEY_CONTRAST, KEY_BRIGHT]) ClientPrefs.gameplaySettings.set(key, 1.0);
        Paths.invalidateSoundCache();
        refresh();
    }

    public static function init(layer:CamMS):Void
    {
        output = layer;
        if (inited) return;
        inited = true;
        FlxG.signals.postUpdate.add(onPostUpdate);
        FlxG.signals.preStateSwitch.add(clearFocus);
        FlxG.signals.postStateSwitch.add(refresh);
        FlxG.signals.preDraw.add(prepareFrame);
        refresh();
    }

    public static function refresh():Void
    {
        try { updateGrade(); updateFocus(); } catch (e:Dynamic) trace('[Enhancements] visual: $e');
        try { updateAudio(true); } catch (e:Dynamic) trace('[Enhancements] audio: $e');
    }

    static function onPostUpdate():Void
    {
        updateFocus();
        if (!Std.isOfType(FlxG.state, chimera.states.PlayState)) PerformanceManager.update(FlxG.elapsed);
        tick += FlxG.elapsed;
        if (tick < 0.25) return;
        tick = 0;
        try { updateGrade(); } catch (e:Dynamic) trace('[Enhancements] visual: $e');
        try { updateAudio(false); } catch (e:Dynamic) trace('[Enhancements] audio: $e');
    }

    static function prepareFrame():Void
    {
        if (output == null) return;
        output.updateViewport();
        if (!grainActive || gradeShader == null) return;
        grainTick += FlxG.elapsed;
        if (grainTick < 0.05) return;
        grainTick = 0;
        grainFrame = (grainFrame + 1) % 4096;
        gradeShader.setFloat("msTime", grainFrame);
        output.invalidateEffect();
    }

    static function updateGrade():Void
    {
        focus = get(KEY_FOCUS, 0);
        if (output == null) return;
        var sat = get(KEY_SAT, 1), con = get(KEY_CONTRAST, 1), bri = get(KEY_BRIGHT, 1);
        var bloom = get(KEY_BLOOM, 0), blur = get(KEY_BLUR, 0), grain = get(KEY_GRAIN, 0);
        var sharp = get(KEY_SHARP, 0), vignette = get(KEY_VIGNETTE, 0);
        var level = PerformanceManager.fixedLevel();
        if (level < 0) level = PerformanceManager.qualityLevel;
        if (ClientPrefs.lowQuality) level = 2;
        var shaders = ClientPrefs.shadersEnabled && !ClientPrefs.lowQuality && !gradeFailed;
        if (!shaders || level >= 2) { bloom = 0; blur = 0; sharp = 0; }
        if (!shaders) { grain = 0; vignette = 0; }
        var signature = [sat, con, bri, bloom, blur, grain, sharp, vignette, level].join("|") + "|" + shaders;
        if (signature == lastSignature) return;
        lastSignature = signature;
        grainActive = false;
        var colorNeutral = Math.abs(sat-1) < 0.001 && Math.abs(con-1) < 0.001 && Math.abs(bri-1) < 0.001;
        if (colorNeutral && bloom + blur + grain + sharp + vignette < 0.001)
        {
            output.setEffect(null);
            return;
        }
        if (shaders)
        {
            if (gradeShader == null)
            {
                try
                {
                    var shader = new EnhancementShader();
                    shader.onError = function(error:Dynamic) { gradeFailed = true; lastSignature = ""; };
                    gradeShader = shader;
                    gradeFilter = new ShaderFilter(shader);
                }
                catch (error:Dynamic)
                {
                    gradeFailed = true;
                    lastSignature = "";
                    trace('[Enhancements] camMS usa correccion nativa: $error');
                    updateGrade();
                    return;
                }
            }
            gradeShader.setFloat("msSaturation", sat);
            gradeShader.setFloat("msContrast", con);
            gradeShader.setFloat("msBrightness", bri);
            gradeShader.setFloat("msBloom", bloom);
            gradeShader.setFloat("msBlur", blur);
            gradeShader.setFloat("msGrain", grain);
            gradeShader.setFloat("msSharpness", sharp);
            gradeShader.setFloat("msVignette", vignette);
            gradeShader.setFloat("msQuality", level);
            gradeShader.setFloat("msTime", grainFrame);
            output.setEffect(gradeFilter);
            output.invalidateEffect();
            grainActive = grain > 0.001;
        }
        else
        {
            // Sin shaders de mods, la corrección básica sigue disponible mediante el filtro nativo de OpenFL.
            var gain = con * bri;
            var r = (1-sat)*0.2126*gain, g = (1-sat)*0.7152*gain, b = (1-sat)*0.0722*gain;
            var diagonal = sat*gain, offset = 127.5*(1-con)*bri;
            output.setEffect(new ColorMatrixFilter([
                r+diagonal,g,b,0,offset, r,g+diagonal,b,0,offset, r,g,b+diagonal,0,offset, 0,0,0,1,0
            ]));
        }
    }

    static function clearFocus():Void
    {
        if (focusCamera != null && focusCamera.flashSprite != null && focusCamera.color == focusApplied)
            focusCamera.color = focusBase;
        focusCamera = null;
    }

    static function updateFocus():Void
    {
        var camera:FlxCamera = null;
        if (focus > 0.001 && Std.isOfType(FlxG.state, chimera.states.PlayState))
        {
            var play:chimera.states.PlayState = cast FlxG.state;
            camera = play.camGame;
        }
        if (focusCamera != null && focusCamera != camera)
        {
            clearFocus();
        }
        if (camera == null || camera.flashSprite == null) return;
        if (focusCamera != camera) { focusCamera = camera; focusBase = camera.color; }
        else if (camera.color != focusApplied) focusBase = camera.color;
        var amount = 1-focus;
        focusApplied = FlxColor.fromRGB(Std.int(focusBase.red*amount), Std.int(focusBase.green*amount), Std.int(focusBase.blue*amount));
        if (camera.color != focusApplied) camera.color = focusApplied;
    }

    public static function focusColor():FlxColor return FlxColor.fromRGBFloat(1-get(KEY_FOCUS, 0), 1-get(KEY_FOCUS, 0), 1-get(KEY_FOCUS, 0));
    public static function focusActive():Bool return get(KEY_FOCUS, 0) > 0.001;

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
