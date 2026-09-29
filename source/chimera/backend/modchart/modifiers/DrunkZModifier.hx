package chimera.backend.modchart.modifiers;

import chimera.backend.modchart.ModManager.Modifier;

/** Distorsión de profundidad Z tipo "borracho" — offsetZ real (simula alejamiento/acercamiento en ModManager.apply). */
class DrunkZModifier extends Modifier
{
    override public function getCurrentValue():Float return offsetZ;
    override public function setCurrentValue(v:Float):Void offsetZ = v;
}
