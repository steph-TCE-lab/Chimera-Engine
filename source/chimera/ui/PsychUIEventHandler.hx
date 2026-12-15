// Modificado por m28KING para Chimera Engine. Deriva de source/backend/ui/PsychUIEventHandler.hx de Psych Engine (Apache License 2.0); ver THIRD_PARTY_NOTICES.md.
package chimera.ui;

import flixel.FlxG;

/**
 * Reenvía los eventos de todos los widgets al state actual (o al substate más profundo abierto)
 * si implementa PsychUIEvent.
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
