package chimera.ui;

import openfl.display.Sprite;
import openfl.filters.BitmapFilter;
import openfl.filters.ShaderFilter;
import openfl.geom.Rectangle;

/** Composición final: contiene FlxGame sin capturas de CPU ni una segunda pasada de sus cámaras. */
class CamMS extends Sprite
{
    var current:BitmapFilter;
    var viewport:Rectangle = new Rectangle();

    public function new()
    {
        super();
        name = "camMS";
        mouseEnabled = false;
    }

    public function setEffect(effect:BitmapFilter):Void
    {
        if (current == effect) return;
        current = effect;
        filters = effect == null ? null : [effect];
        updateViewport();
    }

    public function invalidateEffect():Void
    {
        // DisplayObject.filters clona al asignar: invalidar la instancia que OpenFL realmente dibuja.
        @:privateAccess var applied = this.__filters;
        if (applied == null) return;
        for (filter in applied)
            if (Std.isOfType(filter, ShaderFilter)) (cast filter:ShaderFilter).invalidate();
    }

    public function updateViewport():Void
    {
        if (current == null)
        {
            if (scrollRect != null) scrollRect = null;
            return;
        }
        if (stage == null || stage.stageWidth <= 0 || stage.stageHeight <= 0) return;
        var width = stage.stageWidth, height = stage.stageHeight;
        if (viewport.width == width && viewport.height == height && scrollRect != null) return;
        viewport.setTo(0, 0, width, height);
        // Coordenadas de ventana: conserva el centrado y las bandas de FlxG.scaleMode, sin mover cámaras.
        scrollRect = viewport;
    }
}
