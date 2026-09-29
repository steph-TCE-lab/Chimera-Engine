package chimera.backend.modchart.modifiers;

import chimera.backend.modchart.ModManager.Modifier;

/** Pulso de escala real — scaleMult, con 1.0 como valor neutro real (no 0, ya que es un multiplicador). */
class ScaleModifier extends Modifier
{
    override public function getCurrentValue():Float return scaleMult;
    override public function setCurrentValue(v:Float):Void scaleMult = v;

    override public function startEase(duration:Int, targetValue:Float, ease:Float->Float, amplitude:Float):Void
    {
        // ScaleModifier real parte siempre de 1.0 (escala normal) si es
        // la primera vez que se anima — evita heredar un 0 inicial real
        // (valor por default de la clase base, pensado para offsets
        // aditivos, no para un multiplicador).
        if (scaleMult == 0) scaleMult = 1;
        super.startEase(duration, targetValue, ease, amplitude);
    }
}
