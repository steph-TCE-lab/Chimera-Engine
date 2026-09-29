package chimera.ui;

import flixel.FlxG;

/**
 * Manager estático de DebugLuaText — apila los textos de error activos
 * verticalmente, para que varios errores seguidos (común con mods rotos
 * que fallan cada frame antes de que el anti-spam los silencie) no se
 * superpongan.
 *
 * Archivo separado de DebugLuaText.hx a propósito — ver el comentario en
 * ese archivo para el motivo real.
 */
class DebugLuaTextManager
{
    static var active:Array<DebugLuaText> = [];
    static inline var LINE_HEIGHT:Float = 22;
    static inline var MAX_VISIBLE:Int = 6;

    public static function show(msg:String):Void
    {
        if (FlxG.state == null) return;
        try
        {
            if (active.length >= MAX_VISIBLE)
            {
                var oldest = active.shift();
                if (oldest != null) oldest.kill();
            }

            var txt = new DebugLuaText(10, 10 + active.length * LINE_HEIGHT, msg);
            FlxG.state.add(txt);
            active.push(txt);
        }
        catch (e:Dynamic) {}
    }

    public static function cleanup():Void
    {
        active = active.filter(function(t) return t != null && t.alive);
    }
}
