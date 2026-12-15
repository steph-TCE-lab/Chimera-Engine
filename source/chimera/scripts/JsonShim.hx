package chimera.scripts;

/**
 * haxe.Json.parse/stringify son inline: en hxcpp no existen por reflexión y un script que llama Json.parse(...)
 * recibe "Null Function Pointer". Se expone esta clase como "Json".
 */
@:keep
class JsonShim
{
    public static function parse(text:String):Dynamic
        return haxe.Json.parse(text);

    public static function stringify(value:Dynamic, ?replacer:Dynamic->Dynamic->Dynamic, ?space:String):String
        return haxe.Json.stringify(value, replacer, space);
}
