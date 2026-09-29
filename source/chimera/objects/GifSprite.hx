package chimera.objects;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.util.FlxColor;
import chimera.backend.Paths;

#if GIF_ALLOWED
import gif.AnimatedGif;
import haxe.io.Bytes;
import openfl.display.BitmapData;
#end

/**
 * GifSprite — reproduce un archivo .gif animado real (todos sus frames,
 * con la velocidad/loop original del archivo), no solo el primer frame
 * estático que Paths.image() cargaría normalmente.
 *
 * DISEÑO: AnimatedGif (de haxe-gif) es un flash.display.Sprite
 * tradicional — mezclarlo directo con la jerarquía de display de Flixel
 * (que dibuja sprites via quads/blit interno, no addChild real) no
 * funciona de forma confiable. En cambio, esta clase mantiene el
 * AnimatedGif "invisible" (fuera de la jerarquía de display real, nunca
 * agregado a un stage) solo como MOTOR DE DECODIFICACIÓN, y en cada
 * frame extrae su BitmapData actual (renderizándolo internamente a un
 * BitmapData propio con draw()) para aplicarlo como pixels reales de este
 * FlxSprite — así el GIF se integra 100% con cámaras/shaders/alpha/scale
 * de Flixel como cualquier sprite normal, en vez de ser una capa aparte
 * con su propio sistema de transformaciones.
 *
 * Por qué esto importa para mods: crear un GIF animado es mucho más
 * rápido y accesible para un creador de mods que armar un atlas Sparrow
 * con XML — cualquier editor de GIF (incluso online) sirve. Con esto, un
 * fondo de stage animado (nubes moviéndose, luces parpadeando, etc.) deja
 * de requerir conocimientos de spritesheets.
 */
class GifSprite extends FlxSprite
{
    #if GIF_ALLOWED
    var gifChild:AnimatedGif;
    var frameBuffer:BitmapData;
    var frameTimer:Float = 0;
    static inline var FRAME_CHECK_INTERVAL:Float = 1 / 30; // 30 chequeos/seg alcanza para cualquier gif real
    #end

    public var isAnimatedGif(default, null):Bool = false;

    public function new(x:Float = 0, y:Float = 0)
    {
        super(x, y);
    }

    /**
     * Carga un .gif animado real. `key` acepta el mismo tipo de string
     * que Paths.image() (ej. "stages/miGifDeFondo"). Devuelve true si se
     * cargó como GIF animado real; false si cayó al modo estático
     * (librería no disponible o archivo inválido) — en ese caso, quien
     * llama debería usar Paths.image()/loadGraphic() como respaldo.
     */
    public function loadAnimatedGif(key:String):Bool
    {
        #if GIF_ALLOWED
        try
        {
            var rawPath = resolveRealPath(key);
            if (rawPath == null) return false;

            var bytes = Bytes.ofData(sys.io.File.getBytes(rawPath).getData());
            gifChild = new AnimatedGif(bytes);
            gifChild.play();

            var w = Std.int(Math.max(1, gifChild.width));
            var h = Std.int(Math.max(1, gifChild.height));
            frameBuffer = new BitmapData(w, h, true, 0x00000000);
            captureCurrentFrame();
            loadGraphic(frameBuffer);

            isAnimatedGif = true;
            return true;
        }
        catch (e:Dynamic)
        {
            trace('[GifSprite] No se pudo cargar como GIF animado ("$key"): $e — usando fallback estático.');
            return false;
        }
        #else
        trace('[GifSprite] haxe-gif no está instalada (GIF_ALLOWED no definido) — usando fallback estático para "$key".');
        return false;
        #end
    }

    #if GIF_ALLOWED
    function resolveRealPath(key:String):String
    {
        var candidates = [
            key,
            key + ".gif",
            'assets/images/$key.gif',
            'assets/shared/images/$key.gif'
        ];
        for (c in candidates)
            if (sys.FileSystem.exists(c)) return c;
        return null;
    }

    function captureCurrentFrame():Void
    {
        frameBuffer.fillRect(frameBuffer.rect, 0x00000000);
        frameBuffer.draw(gifChild);
        pixels = frameBuffer;
    }
    #end

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        #if GIF_ALLOWED
        if (gifChild != null)
        {
            frameTimer += elapsed;
            if (frameTimer >= FRAME_CHECK_INTERVAL)
            {
                frameTimer = 0;
                captureCurrentFrame();
            }
        }
        #end
    }

    override public function destroy():Void
    {
        #if GIF_ALLOWED
        if (gifChild != null) { gifChild.stop(); gifChild = null; }
        if (frameBuffer != null) { frameBuffer.dispose(); frameBuffer = null; }
        #end
        super.destroy();
    }
}
