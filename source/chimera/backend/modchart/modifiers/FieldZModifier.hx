package chimera.backend.modchart.modifiers;

import chimera.backend.modchart.ModManager.Modifier;

/** Profundidad Z de campo/strumline completo — offsetZ real, mismo campo que DrunkZ pero pensado para un movimiento real más amplio y sostenido (no oscilante). */
class FieldZModifier extends Modifier
{
    override public function getCurrentValue():Float return offsetZ;
    override public function setCurrentValue(v:Float):Void offsetZ = v;
}
