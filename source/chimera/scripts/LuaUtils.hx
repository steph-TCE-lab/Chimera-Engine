package chimera.scripts;

import flixel.tweens.FlxEase;

/**
 * LuaUtils -- bug real confirmado (auditoria Wii Funkim b-side,
 * custom_events/"Split Screen.hx" de kornelbut): ese script real usa
 * "import psychlua.LuaUtils;" y despues llama
 * LuaUtils.getTweenEaseByString(ease) directo, asumiendo (como en
 * Psych real) que el import deja "LuaUtils" resuelto como clase real.
 *
 * Chimera NO tenia ninguna clase chimera.scripts.LuaUtils -- el nombre
 * solo aparecia en comentarios de HScriptManager.hx citando de donde
 * viene cada funcion real ya PORTADA DIRECTO ahi adentro (resetSpriteTag,
 * loadFrames, addAnimByIndices, setVarInArray/getVarInArray,
 * cameraFromString, tweenPrepare/cancelTween, etc. -- todos ya
 * implementados, solo que como funciones locales/metodos de
 * HScriptManager, no como una clase LuaUtils separada). Portar TODO
 * LuaUtils.hx real como clase aparte es tarea de alcance grande sin
 * necesidad real confirmada todavia (nada more alla de este script
 * puntual lo pidio) -- esta clase es un STUB MINIMO, con solo el
 * metodo que este script real necesita (getTweenEaseByString), para
 * no bloquear el script por un "Variable not found: LuaUtils" real.
 * Si otro mod real necesita mas metodos reales de LuaUtils, agregarlos
 * aca (no crear una clase nueva).
 */
class LuaUtils
{
    /**
     * Mismo criterio real ya usado por HScriptManager._buildEase()
     * (doTweenX/Y/Angle/etc.): resuelve el nombre de ease como campo
     * estatico real de FlxEase (ej. "quadOut" -> FlxEase.quadOut),
     * con fallback real a FlxEase.linear si no existe o viene vacio.
     */
    public static function getTweenEaseByString(ease:String):Dynamic
    {
        if (ease == null || ease.length == 0) return FlxEase.linear;
        var fn = Reflect.field(FlxEase, ease);
        return (fn != null) ? fn : FlxEase.linear;
    }
}
