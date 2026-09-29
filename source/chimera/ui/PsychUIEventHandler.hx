package chimera.ui;

import flixel.FlxG;

/**
 * Sistema de eventos global para el sistema de UI PsychUIBox/Button/etc.
 * Cualquier state (o substate) que implemente PsychUIEvent recibe
 * automáticamente todos los clicks/cambios de todos los widgets activos
 * en el state actual (o el substate más profundo abierto).
 */
class PsychUIEventHandler
{
    public static function event(id:String, sender:Dynamic):Void
    {
        var state:Dynamic = cast FlxG.state;
        if (state == null) return;

        while (state.subState != null)
            state = cast state.subState;

        if (state != null && state.UIEvent != null)
            state.UIEvent(id, sender);
    }
}

interface PsychUIEvent
{
    public function UIEvent(id:String, sender:Dynamic):Void;
}
