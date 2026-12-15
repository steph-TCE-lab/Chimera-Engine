package chimera.states.editors;
import flixel.graphics.FlxGraphic;
import chimera.backend.Paths;
import flixel.util.FlxColor;
class EditorHubTheme {
 public static inline var PINK:FlxColor=EditorTheme.COL_ACCENT;
 public static inline var PINK_DEEP:FlxColor=EditorTheme.COL_PANEL_EDGE;
 public static inline var PINK_SOFT:FlxColor=0xFFC8AAFF;
 public static inline var PAPER:FlxColor=EditorTheme.COL_TEXT;
 public static inline var INK:FlxColor=EditorTheme.COL_BG;
 public static inline var INK_DIM:FlxColor=0xFF65537E;
 public static function font(name:String,fallback:String):String {var f=Paths.font(name);return f!=null ? f : fallback;}
 public static function image(key:String):FlxGraphic {var g=Paths.image(key);return g!=null && g!=Paths.getDefaultGraphic() ? g : null;}
}
