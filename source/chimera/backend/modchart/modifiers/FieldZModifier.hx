package chimera.backend.modchart.modifiers;

import chimera.backend.modchart.ModManager.Modifier;

class FieldZModifier extends Modifier
{
    override public function getCurrentValue():Float return offsetZ;
    override public function setCurrentValue(v:Float):Void offsetZ = v;
}
