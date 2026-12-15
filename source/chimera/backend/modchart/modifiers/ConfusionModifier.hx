package chimera.backend.modchart.modifiers;

import chimera.backend.modchart.ModManager.Modifier;

/**
 * Se instancia una vez por columna ("confusion0".."confusion3") con el índice de columna como param, pero
 * ModManager.apply() aplica el offset al strumline completo, sin distinguir columnas.
 */
class ConfusionModifier extends Modifier
{
    override public function getCurrentValue():Float return offsetAngle;
    override public function setCurrentValue(v:Float):Void offsetAngle = v;
}
