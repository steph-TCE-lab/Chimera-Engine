package chimera.backend;

import flixel.FlxSprite;
import flixel.FlxG;
import flixel.graphics.FlxGraphic;

/**
 * Sprite invisible real que precarga y fuerza gráficos a permanecer en
 * memoria/GPU — portado de Codename Engine (GraphicCacheSprite.hx),
 * confirmado real como el mecanismo que evita el lag real de "primera
 * carga" cuando un stage con muchos sprites reciclados del mismo gráfico
 * (ej. NY-Nigth.lua: 'splash', 'raindrop', 'lensDrop' compartidos entre
 * 200+ instancias) necesita decodificar y subir la textura a GPU en
 * tiempo real DURANTE el gameplay, en vez de pagarlo una sola vez al
 * cargar el stage.
 *
 * Mecanismo real: incrementUseCount() + destroyOnNoUse=false evita que
 * Flixel libere el gráfico automáticamente por bajo uso entre frames;
 * draw() fuerza la subida real a GPU (loadGraphic + drawComplex) antes
 * de que el sprite real se necesite en gameplay.
 */
class GraphicCacheSprite extends FlxSprite
{
    public var cachedGraphics:Array<FlxGraphic> = [];
    public var nonRenderedCachedGraphics:Array<FlxGraphic> = [];

    public function new()
    {
        super();
        alpha = 0.00001; // prácticamente invisible, pero sigue en el ciclo de draw() real
    }

    public function cache(path:Dynamic):Void
    {
        // Ronda 136: en Codename Paths.image devuelve un String; en Chimera un FlxGraphic -> "graphicCache.cache(
        // Paths.image(x))" (VC vcNoteTypes) llegaba como texto "FlxGraphic" ("Could not find a image asset").
        if (Std.isOfType(path, FlxGraphic)) { cacheGraphic(cast path); return; }
        try { cacheGraphic(FlxG.bitmap.add(Std.string(path))); }
        catch (e:Dynamic) { trace('[GraphicCacheSprite] Error cacheando "$path": $e'); }
    }

    public function cacheGraphic(graphic:FlxGraphic):Void
    {
        if (graphic == null) return;
        // Evitar duplicados reales — sin esto, cachear el mismo gráfico
        // repetidamente (patrón real confirmado: un stage creando 200+
        // sprites del mismo 'splash') agregaba una referencia idéntica
        // al array por cada llamada, desperdiciando memoria real sin
        // ningún beneficio (el useCount ya quedó incrementado
        // correctamente desde la primera vez que se cacheó).
        if (cachedGraphics.indexOf(graphic) != -1) return;

        // useCount +1 real evita que se libere automáticamente por bajo
        // uso entre frames — mientras este sprite exista, el gráfico
        // real se mantiene forzosamente en memoria/GPU.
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
        // Fuerza la subida real a GPU de cada gráfico cacheado, una sola
        // vez, ANTES de que el gameplay real los necesite — el costo de
        // decodificar/subir la textura se paga acá (durante la carga del
        // stage), no repartido en cada frame real de gameplay.
        while (nonRenderedCachedGraphics.length > 0)
        {
            loadGraphic(nonRenderedCachedGraphics.shift());
            super.draw();
        }
    }
}
