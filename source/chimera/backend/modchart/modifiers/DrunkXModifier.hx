package chimera.backend.modchart.modifiers;

import chimera.backend.modchart.ModManager.Modifier;

class DrunkXModifier extends Modifier
{
    override public function getCurrentValue():Float return offsetX;
    override public function setCurrentValue(v:Float):Void offsetX = v;
}
