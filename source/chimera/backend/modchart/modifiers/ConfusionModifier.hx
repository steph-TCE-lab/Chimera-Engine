package chimera.backend.modchart.modifiers;

import chimera.backend.modchart.ModManager.Modifier;

/**
 * Confusión rotacional por columna — offsetAngle real. Confirmado con
 * evidencia real (modchart.disabledhx) que se instancia UNA VEZ POR
 * COLUMNA ("confusion0".."confusion3"), cada una con su propio param
 * real (el índice de columna) — aunque en esta implementación real el
 * offset se aplica de forma global al strumline completo (ModManager.
 * apply() no distingue por columna individual todavía), el param se
 * conserva para que un futuro refinamiento real pueda aplicar el
 * offset columna por columna si hiciera falta.
 */
class ConfusionModifier extends Modifier
{
    override public function getCurrentValue():Float return offsetAngle;
    override public function setCurrentValue(v:Float):Void offsetAngle = v;
}
