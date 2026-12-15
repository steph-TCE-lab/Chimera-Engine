package chimera.backend.modchart.modifiers;

import chimera.backend.modchart.ModManager.Modifier;

class ScaleModifier extends Modifier
{
    override public function getCurrentValue():Float return scaleMult;
    override public function setCurrentValue(v:Float):Void scaleMult = v;

    override public function startEase(duration:Int, targetValue:Float, ease:Float->Float, amplitude:Float):Void
    {
        // Parte de 1.0 la primera vez: el 0 por defecto de la clase base es para offsets aditivos, no para un multiplicador.
        if (scaleMult == 0) scaleMult = 1;
        super.startEase(duration, targetValue, ease, amplitude);
    }
}
