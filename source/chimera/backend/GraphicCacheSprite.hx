// Modificado por m28KING para Chimera Engine. Deriva de source/funkin/backend/system/GraphicCacheSprite.hx de Codename Engine (Apache License 2.0); ver THIRD_PARTY_NOTICES.md.
package chimera.backend;

import flixel.FlxSprite;
import flixel.FlxG;
import flixel.graphics.FlxGraphic;

/**
 * Precarga gráficos y los retiene en memoria/GPU. Portado de Codename Engine (GraphicCacheSprite.hx).
 * incrementUseCount() + destroyOnNoUse=false evita que Flixel libere el gráfico; draw() fuerza la subida a GPU.
 */
class GraphicCacheSprite extends FlxSprite
{
    public var cachedGraphics:Array<FlxGraphic> = [];
    public var nonRenderedCachedGraphics:Array<FlxGraphic> = [];

    public function new()
    {
        super();
        alpha = 0.00001; // Casi invisible, pero sigue en el ciclo de draw().
    }

    public function cache(path:Dynamic):Void
    {
        // Codename: Paths.image devuelve un String; en Chimera, un FlxGraphic. Se aceptan ambos.
        if (Std.isOfType(path, FlxGraphic)) { cacheGraphic(cast path); return; }
        try { cacheGraphic(FlxG.bitmap.add(Std.string(path))); }
        catch (e:Dynamic) { trace('[GraphicCacheSprite] Error cacheando "$path": $e'); }
    }

    public function cacheGraphic(graphic:FlxGraphic):Void
    {
        if (graphic == null) return;
        if (cachedGraphics.indexOf(graphic) != -1) return;

        graphic.incrementUseCount();
        graphic.destroyOnNoUse = false;
        cachedGraphics.push(graphic);
        nonRenderedCachedGraphics.push(graphic);
    }

    override public function destroy():Void
    {
        for (g in cachedGraphics)
        {
            g.destroyOnNoUse = true;
            g.decrementUseCount();
        }
        graphic = null;
        super.destroy();
    }

    override public function draw():Void
    {
        // Sube a GPU cada gráfico cacheado una sola vez, durante la carga del stage y no en pleno gameplay.
        while (nonRenderedCachedGraphics.length > 0)
        {
            loadGraphic(nonRenderedCachedGraphics.shift());
            super.draw();
        }
    }
}
