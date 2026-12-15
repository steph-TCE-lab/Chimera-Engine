package chimera.backend;

import flixel.FlxG;
import openfl.display.Shader;
import openfl.filters.BitmapFilter;
import openfl.filters.ShaderFilter;
import openfl.geom.Rectangle;

/**
 * "Core-CAM": el filtro final de imagen se aplica una sola vez sobre FlxG.game (todas las cámaras, stages, HUD y substates
 * dentro del gameplay), no sobre cada cámara. Los scripts no ven ni pueden quitar este filtro con camera.filters.
 * scrollRect = área visible del juego: sprites con escala gigante no inflan el bitmap del filtro.
 */
class CoreLayer
{
    static var filter:ShaderFilter = null;
    static var clipped:Bool = false;

    public static function install(shader:Shader):Void
    {
        if (shader == null) return;
        remove();
        try
        {
            filter = new ShaderFilter(shader);
            var cur:Array<BitmapFilter> = FlxG.game.filters != null ? FlxG.game.filters.copy() : [];
            cur.push(filter);
            FlxG.game.filters = cur;
            update();
        }
        catch (e:Dynamic) { trace('[CoreLayer] install error: $e'); filter = null; }
    }

    public static inline function active():Bool return filter != null;

    static function owns(candidate:BitmapFilter):Bool
    {
        return filter != null && Std.isOfType(candidate, ShaderFilter)
            && (cast candidate:ShaderFilter).shader == filter.shader;
    }

    /** Reinstala si algo (otro script, cambio de estado) dejó el juego sin el filtro. */
    public static function ensure():Void
    {
        if (filter == null) return;
        var cur:Array<BitmapFilter> = FlxG.game.filters;
        if (cur == null || !hasOwnFilter(cur))
        {
            cur = cur != null ? cur.copy() : [];
            cur.push(filter);
            FlxG.game.filters = cur;
        }
    }

    static function hasOwnFilter(filters:Array<BitmapFilter>):Bool
    {
        for (candidate in filters) if (owns(candidate)) return true;
        return false;
    }

    public static function update():Void
    {
        if (filter == null) return;
        try
        {
            var gs = FlxG.scaleMode.gameSize;
            var w:Float = Math.round(gs.x), h:Float = Math.round(gs.y);
            if (w <= 0 || h <= 0) return;
            var r = FlxG.game.scrollRect;
            if (r == null || r.x != 0 || r.y != 0 || r.width != w || r.height != h)
                FlxG.game.scrollRect = new Rectangle(0, 0, w, h);
            clipped = true;
        }
        catch (e:Dynamic) {}
    }

    public static function remove():Void
    {
        if (filter == null) return;
        try
        {
            var cur:Array<BitmapFilter> = FlxG.game.filters;
            if (cur != null)
            {
                cur = [for (f in cur) if (!owns(f)) f];
                FlxG.game.filters = cur.length > 0 ? cur : null;
            }
            if (clipped) FlxG.game.scrollRect = null;
        }
        catch (e:Dynamic) {}
        filter = null;
        clipped = false;
    }
}
