package chimera.scripts;

/**
 * Ronda 88: StringTools para scripts. Varias funciones de StringTools son "inline" (contains, startsWith en
 * algunos targets...) y no existen en runtime para Reflect: desde hscript daban "Cannot call null".
 * Esta clase las expone como funciones reales.
 */
@:keep
class ScriptStringTools
{
    public static function contains(s:String, value:String):Bool return s != null && value != null && s.indexOf(value) != -1;
    public static function startsWith(s:String, start:String):Bool return s != null && start != null && StringTools.startsWith(s, start);
    public static function endsWith(s:String, end:String):Bool return s != null && end != null && StringTools.endsWith(s, end);
    public static function replace(s:String, sub:String, by:String):String return s == null ? null : StringTools.replace(s, sub, by);
    public static function trim(s:String):String return s == null ? null : StringTools.trim(s);
    public static function ltrim(s:String):String return s == null ? null : StringTools.ltrim(s);
    public static function rtrim(s:String):String return s == null ? null : StringTools.rtrim(s);
    public static function lpad(s:String, c:String, l:Int):String return StringTools.lpad(s, c, l);
    public static function rpad(s:String, c:String, l:Int):String return StringTools.rpad(s, c, l);
    public static function isSpace(s:String, pos:Int):Bool return StringTools.isSpace(s, pos);
    public static function hex(n:Int, ?digits:Int):String return StringTools.hex(n, digits);
    public static function urlEncode(s:String):String return StringTools.urlEncode(s);
    public static function urlDecode(s:String):String return StringTools.urlDecode(s);
    public static function htmlEscape(s:String, ?quotes:Bool):String return StringTools.htmlEscape(s, quotes);
    public static function htmlUnescape(s:String):String return StringTools.htmlUnescape(s);
    public static function fastCodeAt(s:String, index:Int):Int return s.charCodeAt(index);
    public static function unsafeCodeAt(s:String, index:Int):Int return s.charCodeAt(index);
    public static function isEof(c:Int):Bool return StringTools.isEof(c);
    public static function quoteUnixArg(s:String):String return haxe.SysTools.quoteUnixArg(s);
    public static function quoteWinArg(s:String, escapeMetaCharacters:Bool):String return haxe.SysTools.quoteWinArg(s, escapeMetaCharacters);
}
