package chimera.backend.modchart.modifiers;

import chimera.backend.modchart.ModManager.Modifier;

/** Inclinación Y tipo "mareado" — offsetY real. */
class TipsyYModifier extends Modifier
{
    override public function getCurrentValue():Float return offsetY;
    override public function setCurrentValue(v:Float):Void offsetY = v;
}
