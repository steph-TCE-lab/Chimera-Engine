package chimera.backend;

import flixel.animation.FlxAnimationController;
import flixel.FlxG;

/**
 * Controlador de animación que respeta FlxG.animationTimeScale — permite
 * ralentizar/acelerar TODAS las animaciones del juego a la vez (efectos
 * de cámara lenta, "bullet time", etc.) simplemente cambiando un único
 * valor global, sin tener que tocar cada sprite individualmente.
 *
 * Uso: reemplazar sprite.animation por una instancia de esta clase en el
 * constructor de Character/Note/cualquier sprite que deba responder al
 * time scale global. Ejemplo real de uso desde un evento/script:
 *   FlxG.animationTimeScale = 0.3; // todo se anima a 30% de velocidad
 *   FlxG.animationTimeScale = 1.0; // vuelta a la normalidad
 */
class PsychAnimationController extends FlxAnimationController
{
    /** Si false, esta instancia ignora FlxG.animationTimeScale y siempre anima a velocidad normal (útil para UI que no debe verse afectada por cámara lenta). */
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
