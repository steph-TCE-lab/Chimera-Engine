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
 * GIF animado. AnimatedGif (haxe-gif) es un Sprite de openfl que nunca se agrega al stage: solo decodifica;
 * cada frame se copia a los pixels de este FlxSprite para que funcione con cámaras, shaders, alpha y scale.
 */
class GifSprite extends FlxSprite
{
    #if GIF_ALLOWED
    var gifChild:AnimatedGif;
    var frameBuffer:BitmapData;
    var frameTimer:Float = 0;
    static inline var FRAME_CHECK_INTERVAL:Float = 1 / 30;
    #end

    public var isAnimatedGif(default, null):Bool = false;

    public function new(x:Float = 0, y:Float = 0)
    {
        super(x, y);
    }

    /**
     * `key` como en Paths.image(). Devuelve false si cayó al modo estático (sin librería o archivo inválido);
     * en ese caso quien llama debe usar loadGraphic() como respaldo.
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
