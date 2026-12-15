package chimera.states.editors;

import flixel.FlxG;
import flixel.sound.FlxSound;
import chimera.backend.Paths;

/** Bounded voices, shared settings for board playback and captured heads. */
class ChartHitsounds
{
    public static var playerVolume:Float=.35;
    public static var opponentVolume:Float=.35;
    var pools:Array<Array<FlxSound>>=[[],[]];
    var cursor:Array<Int>=[0,0];
    var asset:openfl.media.Sound;
    var checked:Bool=false;
    var failed:Bool=false;

    public function new() {}

    public function play(player:Bool):Void
    {
        var volume=player ? playerVolume : opponentVolume;
        if(volume<=0 || failed) return;
        try {
            if(!checked) {checked=true;asset=Paths.sound("hitsound");}
            if(asset==null) return;
            var side=player ? 1 : 0;var pool=pools[side];var voice:FlxSound=null;
            for(sound in pool) if(!sound.playing) {voice=sound;break;}
            if(voice==null && pool.length<9) {
                voice=new FlxSound().load(asset);pool.push(voice);FlxG.sound.list.add(voice);
            }
            if(voice==null) {voice=pool[cursor[side]%pool.length];cursor[side]++;}
            voice.revive();voice.volume=volume;voice.pan=player ? .2 : -.2;
            #if FLX_PITCH
            voice.pitch=player ? 1.1 : .9;
            #end
            voice.play(true);
        } catch(e:Dynamic) {failed=true;stop();}
    }

    public function stop():Void {for(pool in pools) for(sound in pool) sound.stop();}

    public function destroy():Void
    {
        for(pool in pools) for(sound in pool) {sound.stop();FlxG.sound.list.remove(sound,true);sound.destroy();}
        pools=[[],[]];asset=null;
    }
}
