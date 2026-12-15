package chimera.scripts;

import flixel.FlxSprite;
import flixel.FlxG;
import flixel.group.FlxSpriteGroup;
import chimera.backend.Conductor;
import chimera.backend.Paths;
import chimera.states.PlayState;

/**
 * Transcripción nativa de punchstufflol.hx (Wii-Funkim-bside): declara una clase y hscript.Interp no las soporta.
 * Ecos de White/Purple Punch visibles en [strumTime-animTime, strumTime); Purple dispara un proyectil en el frame 8.
 */
class PunchEchoNoteType
{
    var echos:FlxSpriteGroup;

    public function new() {}

    public function onCreatePost():Void
    {
        if (PlayState.instance == null || PlayState.instance.boyfriendGroup == null) return;

        // Posición Psych del grupo de BF (en Chimera el grupo está en 0,0; ver CustomInterp._groupPsychPos).
        var bf = PlayState.instance.boyfriend;
        var gx:Float = 0, gy:Float = 0;
        if (bf != null)
        {
            var pa = bf.positionArray;
            gx = bf.x - ((pa != null && pa.length > 0) ? pa[0] : 0);
            gy = bf.y - ((pa != null && pa.length > 1) ? pa[1] : 0);
        }
        echos = new FlxSpriteGroup(gx - 500, gy + 250);
        PlayState.instance.add(echos);

        for (note in PlayState.instance.unspawnNotes)
        {
            if (note.noteType == "White Punch")
            {
                var echo = addEcho("Wiik2BSideECHO", "punch", note.strumTime);
                echo.x -= 250;
                echo.y -= 75;
            }
            else if (note.noteType == "Purple Punch")
            {
                var echo = addEcho("RejectedBSideECHO", "echo_punch_final", note.strumTime);
                echo.animTime = 1000 / 3;
                echo.x -= 300;
                echo.animation.onFrameChange.add(function(name:String, frameNumber:Int, frameIndex:Int)
                {
                    if (frameNumber == 8)
                    {
                        var proj = new EchoSprite(echo.x - 2450, echo.y - 850, -1);
                        try { proj.frames = Paths.getSparrowAtlas("projectile"); }
                        catch (e:Dynamic) { return; }
                        proj.animation.addByPrefix("proj", "echo_proj", 24, false);
                        proj.animation.play("proj");
                        proj.velocity.set(5000, 0);
                        echos.add(proj);
                        proj.animation.onFinish.add(function(_) { invalidateEcho(proj); });
                    }
                });
            }
        }
    }

    public function onUpdatePost(elapsed:Float):Void
    {
        if (echos == null) return;
        echos.forEachAlive(function(sprRaw:FlxSprite)
        {
            var echo:EchoSprite = cast sprRaw;
            if (echo.strumTime > 0
                && Math.floor(echo.strumTime) - echo.animTime <= Math.floor(Conductor.songPosition)
                && Math.floor(echo.strumTime) > Math.floor(Conductor.songPosition))
            {
                echo.visible = true;
                echo.animation.play("punch");
            }
        });
    }

    function addEcho(spritesheet:String, prefix:String, strumTime:Float):EchoSprite
    {
        var echo = new EchoSprite(FlxG.random.int(-50, 50), FlxG.random.int(-50, 50), strumTime);
        try { echo.frames = Paths.getSparrowAtlas(spritesheet); }
        catch (e:Dynamic) {}
        echo.animation.addByPrefix("punch", prefix, 24, false);
        echo.visible = false;
        echo.animTime = 1000 - ((((24 - 9) - 2) / 24) * 1000);
        echos.add(echo);
        echo.animation.onFinish.add(function(_) { invalidateEcho(echo); });
        return echo;
    }

    function invalidateEcho(echo:EchoSprite):Void
    {
        echo.kill();
        echos.remove(echo);
        echo.destroy();
    }
}

class EchoSprite extends FlxSprite
{
    public var strumTime:Float = 0.0;
    public var animTime:Float;

    public function new(x:Float, y:Float, _strumTime:Float)
    {
        super(x, y);
        strumTime = _strumTime;
    }
}
