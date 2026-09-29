package chimera.substates;

import flixel.FlxG;
import flixel.FlxBasic;
import chimera.backend.AudioManager;
import chimera.backend.GameplayCallbacks;
import chimera.states.PlayState;
import chimera.states.MusicBeatSubState;

/**
 * Ronda 54: CustomSubstate de Psych 0.7.3 / 1.0.4 (psychlua/CustomSubstate.hx).
 * API Lua: openCustomSubstate(name, pauseGame = false), closeCustomSubstate(),
 * insertToCustomSubstate(tag, pos = -1). Callbacks: onCustomSubstateCreate(name),
 * onCustomSubstateCreatePost(name), onCustomSubstateUpdate(name, elapsed),
 * onCustomSubstateUpdatePost(name, elapsed), onCustomSubstateDestroy(name).
 * Al cerrarse con el juego pausado se reanuda como la pausa normal (onResume).
 */
class CustomSubstate extends MusicBeatSubState
{
    public static var name:String = 'unnamed';
    public static var instance:CustomSubstate = null;

    public static function openCustomSubstate(name:String, ?pauseGame:Bool = false):Void
    {
        var ps = PlayState.instance;
        if (ps == null) return;
        if (pauseGame)
        {
            FlxG.camera.followLerp = 0;
            ps.persistentUpdate = false;
            ps.persistentDraw = true;
            ps.paused = true;
            AudioManager.pauseMusic();
            AudioManager.pauseVocals();
        }
        else
        {
            // Sin pausa el gameplay debe seguir corriendo debajo (Psych: PlayState.persistentUpdate = true).
            ps.persistentUpdate = true;
            ps.persistentDraw = true;
        }
        ps.openSubState(new CustomSubstate(name));
        GameplayCallbacks.setGlobal('customSubstateName', name);
    }

    public static function closeCustomSubstate():Bool
    {
        if (instance == null) return false;
        var ps = PlayState.instance;
        instance.close();
        instance = null;
        if (ps != null && ps.paused) ps.resumeAfterPause();
        return true;
    }

    public static function insertToCustomSubstate(tag:String, ?pos:Int = -1):Bool
    {
        if (instance == null || PlayState.instance == null || tag == null) return false;
        var obj:FlxBasic = PlayState.instance.getLuaSprite(tag);
        if (obj == null)
        {
            var v:Dynamic = PlayState.instance.variables.get(tag);
            if (v != null && Std.isOfType(v, FlxBasic)) obj = cast v;
        }
        if (obj == null) return false;
        if (pos == null || pos < 0) instance.add(obj);
        else instance.insert(pos, obj);
        return true;
    }

    public function new(name:String)
    {
        CustomSubstate.name = name;
        super();
        cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];
    }

    override public function create():Void
    {
        instance = this;
        GameplayCallbacks.call('onCustomSubstateCreate', [name]);
        super.create();
        GameplayCallbacks.call('onCustomSubstateCreatePost', [name]);
    }

    override public function update(elapsed:Float):Void
    {
        GameplayCallbacks.call('onCustomSubstateUpdate', [name, elapsed]);
        super.update(elapsed);
        GameplayCallbacks.call('onCustomSubstateUpdatePost', [name, elapsed]);
    }

    override public function destroy():Void
    {
        GameplayCallbacks.call('onCustomSubstateDestroy', [name]);
        // Los objetos insertados pertenecen al estado/tags Lua: se sacan sin destruir (el tag sigue vivo).
        for (m in members.copy()) if (m != null) remove(m, true);
        name = 'unnamed';
        if (instance == this) instance = null;
        GameplayCallbacks.setGlobal('customSubstateName', name);
        super.destroy();
    }
}
