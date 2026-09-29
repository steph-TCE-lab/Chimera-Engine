package chimera.scripts;

import flixel.FlxG;
import flixel.sound.FlxSound;
import chimera.backend.Paths;
using StringTools;

/**
 * LuaSounds -- sonidos con tag de la API Lua de Psych Engine:
 *   playSound(sound, volume, tag, loop)   stopSound(tag)   pauseSound(tag)
 *   resumeSound(tag)  soundFadeIn/Out/Cancel(tag, ...)  get/setSoundVolume(tag)
 *   get/setSoundTime(tag)  get/setSoundPitch(tag)  luaSoundExists(tag)
 *   callback onSoundFinished(tag) al terminar un sonido no-loop.
 *
 * Portado de FunkinLua.hx (Psych main). Tag vacio = FlxG.sound.music, igual
 * que Psych (el instrumental de Chimera vive en AudioManager, no en
 * FlxG.sound.music: esos casos solo aplican si algun mod reprodujo musica
 * propia con playMusic).
 */
class LuaSounds
{
    static var sounds:Map<String, FlxSound> = new Map();

    static inline function formatTag(tag:String):String
        return 'sound_' + tag.trim().replace(' ', '_').replace('.', '');

    static inline function isMusicTag(tag:String):Bool
        return tag == null || tag.length == 0;

    /** Devuelve el tag (formateado, como Psych) o null si no se pidio tag. */
    public static function play(soundName:String, volume:Float, tag:String, loop:Bool):String
    {
        var asset = Paths.sound(soundName);
        if (asset == null)
        {
            trace('[LuaSounds] playSound: no encontrado "$soundName"');
            return null;
        }

        if (isMusicTag(tag))
        {
            FlxG.sound.play(asset, volume, loop);
            return null;
        }

        var originalTag:String = tag;
        var key:String = formatTag(tag);
        var old = sounds.get(key);
        if (old != null)
        {
            try { old.stop(); old.destroy(); } catch (e:Dynamic) {}
            sounds.remove(key);
        }

        var snd:FlxSound = null;
        snd = FlxG.sound.play(asset, volume, loop, null, true, function() {
            if (!loop && sounds.get(key) == snd) sounds.remove(key);
            try { HScriptManager.instance.callOnAllScripts("onSoundFinished", [originalTag]); }
            catch (e:Dynamic) { trace('[LuaSounds] Error en onSoundFinished("$originalTag"): $e'); }
        });
        sounds.set(key, snd);
        return key;
    }

    static function get(tag:String):FlxSound
    {
        if (isMusicTag(tag)) return FlxG.sound.music;
        return sounds.get(formatTag(tag));
    }

    public static function exists(tag:String):Bool
        return !isMusicTag(tag) && sounds.exists(formatTag(tag));

    public static function stop(tag:String):Void
    {
        var snd = get(tag);
        if (snd == null) return;
        snd.stop();
        if (!isMusicTag(tag)) sounds.remove(formatTag(tag));
    }

    public static function pause(tag:String):Void
    {
        var snd = get(tag);
        if (snd != null) snd.pause();
    }

    public static function resume(tag:String):Void
    {
        var snd = get(tag);
        if (snd != null) snd.resume();
    }

    public static function fadeIn(tag:String, duration:Float, from:Float, to:Float):Void
    {
        var snd = get(tag);
        if (snd != null) snd.fadeIn(duration, from, to);
    }

    public static function fadeOut(tag:String, duration:Float, to:Float):Void
    {
        var snd = get(tag);
        if (snd != null) snd.fadeOut(duration, to);
    }

    public static function fadeCancel(tag:String):Void
    {
        var snd = get(tag);
        if (snd != null && snd.fadeTween != null) snd.fadeTween.cancel();
    }

    public static function getVolume(tag:String):Float
    {
        var snd = get(tag);
        return snd != null ? snd.volume : 0;
    }

    public static function setVolume(tag:String, value:Float):Void
    {
        var snd = get(tag);
        if (snd != null) snd.volume = value;
    }

    public static function getTime(tag:String):Float
    {
        var snd = get(tag);
        return snd != null ? snd.time : 0;
    }

    public static function setTime(tag:String, value:Float):Void
    {
        var snd = get(tag);
        if (snd != null) snd.time = value;
    }

    public static function getPitch(tag:String):Float
    {
        #if FLX_PITCH
        var snd = get(tag);
        return snd != null ? snd.pitch : 1;
        #else
        return 1;
        #end
    }

    public static function setPitch(tag:String, value:Float, doPause:Bool):Void
    {
        #if FLX_PITCH
        var snd = get(tag);
        if (snd == null) return;
        var wasPlaying:Bool = snd.playing;
        if (doPause) snd.pause();
        snd.pitch = value;
        if (doPause && wasPlaying) snd.resume();
        #end
    }

    /** Detiene y libera todos los sonidos con tag (fin de cancion / reinicio / unloadAll). */
    public static function clear():Void
    {
        for (snd in sounds)
        {
            try { snd.stop(); snd.destroy(); } catch (e:Dynamic) {}
        }
        sounds = new Map();
    }
}
