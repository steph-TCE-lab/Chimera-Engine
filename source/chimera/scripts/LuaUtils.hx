// Modificado por m28KING para Chimera Engine. Contiene código derivado de Psych Engine (source/psychlua/LuaUtils.hx) (Apache License 2.0); ver THIRD_PARTY_NOTICES.md.
package chimera.scripts;

import flixel.tweens.FlxEase;

/**
 * Stub mínimo de psychlua.LuaUtils para scripts que lo importan y llaman getTweenEaseByString.
 * El resto de LuaUtils está portado como métodos de HScriptManager; los métodos que falten se agregan acá.
 */
class LuaUtils
{
    /** Resuelve el nombre como campo estático de FlxEase ("quadOut" -> FlxEase.quadOut); linear si no existe o está vacío. */
    public static function getTweenEaseByString(ease:String):Dynamic
    {
        if (ease == null || ease.length == 0) return FlxEase.linear;
        var fn = Reflect.field(FlxEase, ease);
        return (fn != null) ? fn : FlxEase.linear;
    }
}
