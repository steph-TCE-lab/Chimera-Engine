package chimera.backend;

#if windows
import openfl.display.BitmapData;
import openfl.display.IBitmapDrawable;
import openfl.display.OpenGLRenderer;
import openfl.display.Stage;
import openfl.display3D.Context3DClearMask;
import openfl.display3D.textures.RectangleTexture;
import openfl.display3D.textures.TextureBase;
import openfl.geom.Matrix;

/** Render scale for the final OpenFL composition, independent of the game and window sizes. */
@:access(openfl.display.BitmapData)
@:access(openfl.display.DisplayObjectRenderer)
@:access(openfl.display.OpenGLRenderer)
@:access(openfl.display.Stage)
@:access(openfl.display3D.Context3D)
@:access(openfl.display3D.textures.TextureBase)
class DesktopRenderResolution extends OpenGLRenderer
{
    static inline var MAX_WIDTH = 1280;
    static inline var MAX_HEIGHT = 720;

    final sceneTransform = new Matrix();
    final presentTransform = new Matrix();
    var texture:RectangleTexture;
    var composition:BitmapData;
    var targetUnavailable = false;

    public static function install(stage:Stage):Void
    {
        replaceRenderer(stage);
        stage.window.onRenderContextRestored.add(_ -> replaceRenderer(stage));
    }

    static function replaceRenderer(stage:Stage):Void
    {
        var nativeRenderer = Std.downcast(stage.__renderer, OpenGLRenderer);
        if (nativeRenderer == null || nativeRenderer is DesktopRenderResolution) return;
        stage.__renderer = new DesktopRenderResolution(stage, nativeRenderer);
    }

    function new(stage:Stage, nativeRenderer:OpenGLRenderer)
    {
        super(stage.context3D);
        __stage = stage;
        __worldTransform = nativeRenderer.__worldTransform;
        __allowSmoothing = nativeRenderer.__allowSmoothing;
        __pixelRatio = nativeRenderer.__pixelRatio;
        __resize(nativeRenderer.__width, nativeRenderer.__height);
    }

    override function __render(object:IBitmapDrawable):Void
    {
        var width = __width;
        var height = __height;
        if (!ClientPrefs.render720p) targetUnavailable = false;
        if (object != __stage || !ClientPrefs.render720p || targetUnavailable || width <= 0 || height <= 0
            || (width <= MAX_WIDTH && height <= MAX_HEIGHT) || hasStage3DContent())
        {
            disposeTarget();
            super.__render(object);
            return;
        }

        var scale = Math.min(MAX_WIDTH / width, MAX_HEIGHT / height);
        var targetWidth = Std.int(Math.max(1, Math.floor(width * scale)));
        var targetHeight = Std.int(Math.max(1, Math.floor(height * scale)));
        if (!prepareTarget(targetWidth, targetHeight))
        {
            super.__render(object);
            return;
        }

        var nativeTransform = __worldTransform;
        var nativeUpscaled = (nativeTransform.a != 1 || nativeTransform.d != 1);
        sceneTransform.copyFrom(nativeTransform);
        sceneTransform.scale(targetWidth / width, targetHeight / height);
        __worldTransform = sceneTransform;
        __upscaled = nativeUpscaled;
        __setRenderTarget(composition);
        __context3D.setRenderToTexture(texture, true);

        try
        {
            // Bitmap and camera filter caches retain their native DPI and bounds.
            var color = __stage.__colorSplit;
            __context3D.clear(color[0], color[1], color[2], __stage.__transparent ? 0 : 1, 1, 0, Context3DClearMask.ALL);
            super.__render(object);
        }
        catch (error:Dynamic)
        {
            restoreBackBuffer(width, height, nativeTransform);
            throw error;
        }

        restoreBackBuffer(width, height, nativeTransform);
        presentTransform.setTo(width / targetWidth, 0, 0, height / targetHeight, 0, 0);
        var allowSmoothing = __allowSmoothing;
        __worldTransform = presentTransform;
        __allowSmoothing = true;
        try super.__render(composition)
        catch (error:Dynamic)
        {
            __worldTransform = nativeTransform;
            __allowSmoothing = allowSmoothing;
            __upscaled = nativeUpscaled;
            throw error;
        }
        __worldTransform = nativeTransform;
        __allowSmoothing = allowSmoothing;
        __upscaled = nativeUpscaled;
    }

    function restoreBackBuffer(width:Int, height:Int, transform:Matrix):Void
    {
        __context3D.setRenderToBackBuffer();
        __setRenderTarget(null);
        __resize(width, height);
        __worldTransform = transform;
    }

    function hasStage3DContent():Bool
    {
        // OpenFL draws Stage3D before the display list. Keep their shared native backbuffer.
        for (layer in __stage.stage3Ds)
        {
            var context = layer.context3D;
            if (layer.visible && context != null && context.__frontBufferTexture != null) return true;
        }
        return false;
    }

    function prepareTarget(width:Int, height:Int):Bool
    {
        if (composition != null && composition.width == width && composition.height == height) return true;
        disposeTarget();
        @:privateAccess var previousFramebuffer = __context3D.__contextState.__currentGLFramebuffer;
        try
        {
            texture = __context3D.createRectangleTexture(width, height, BGRA, false);
            var framebuffer = (texture : TextureBase).__getGLFramebuffer(true, 0, 0);
            __context3D.__bindGLFramebuffer(framebuffer);
            if (framebuffer == null || gl.checkFramebufferStatus(gl.FRAMEBUFFER) != gl.FRAMEBUFFER_COMPLETE)
                throw 'OpenGL could not create the ${width}×${height} render target';
            composition = BitmapData.fromTexture(texture);
        }
        catch (error:Dynamic)
        {
            __context3D.__bindGLFramebuffer(previousFramebuffer);
            disposeTarget();
            targetUnavailable = true;
            trace('[720p] Native render fallback: $error');
            return false;
        }
        __context3D.__bindGLFramebuffer(previousFramebuffer);
        return true;
    }

    function disposeTarget():Void
    {
        if (composition != null)
        {
            if (composition.__vertexBuffer != null) composition.__vertexBuffer.dispose();
            if (composition.__indexBuffer != null) composition.__indexBuffer.dispose();
            composition.dispose();
            composition = null;
        }
        if (texture != null)
        {
            texture.dispose();
            texture = null;
        }
    }
}
#end
