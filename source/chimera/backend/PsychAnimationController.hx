package chimera.backend;

import flixel.animation.FlxAnimationController;
import flixel.FlxG;

/** Aplica FlxG.animationTimeScale a las animaciones; se asigna a sprite.animation en el constructor del sprite. */
class PsychAnimationController extends FlxAnimationController
{
    public var followGlobalSpeed:Bool = true;

    override public function update(elapsed:Float):Void
    {
        if (curAnim != null)
        {
            var speed:Float = timeScale;
            if (followGlobalSpeed) speed *= FlxG.animationTimeScale;
            curAnim.update(elapsed * speed);
        }
    }
}
