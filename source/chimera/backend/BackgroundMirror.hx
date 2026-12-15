package chimera.backend;

import flixel.FlxBasic;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxPoint;
import flixel.text.FlxText;
import chimera.objects.Character;
import chimera.objects.SwagCamera;
import openfl.display.Bitmap;
import openfl.display.BitmapData;
import openfl.display.Sprite;
import openfl.display3D.Context3D;
import openfl.display3D.Context3DTextureFormat;
import openfl.display3D.textures.RectangleTexture;
import openfl.geom.Matrix;
import openfl.geom.Rectangle;

/** Una captura de camGame compartida por las teselas visibles de un patrón reflejado. */
class BackgroundMirror extends FlxBasic
{
    static inline var CHARACTER_PADDING:Float = 32;
    static inline var TEXTURE_IDLE_SECONDS:Float = 5;
    static inline var MAX_TILES_PER_AXIS:Int = 32;
    public var source:FlxSprite;
    public var joinOverlapPixels:Float = 0;
    public var captureReady(default, null):Bool = false;
    public var captureCulling(default, null):Bool = false;
    public var captureBounds(default, null):Rectangle = new Rectangle();
    var sceneCamera:SwagCamera;
    var layer:Sprite = new Sprite();
    var background:Sprite = new Sprite();
    var tiles:Array<Bitmap> = [];
    var matrices:Array<Matrix> = [];
    var tileColumns:Array<Int> = [];
    var tileRows:Array<Int> = [];
    var tileCount:Int = 0;
    var basis:Matrix = new Matrix();
    var spriteBasis:Matrix = new Matrix();
    var frameInverse:Matrix = new Matrix();
    var captureMatrix:Matrix = new Matrix();
    var position:FlxPoint = FlxPoint.get();
    var bounds:Rectangle = new Rectangle();
    var frameLeft:Float = 0;
    var frameTop:Float = 0;
    var frameRight:Float = 1;
    var frameBottom:Float = 1;
    var data:BitmapData;
    var texture:RectangleTexture;
    var context:Context3D;
    var textureQuality:Int = -1;
    var lastCaptureTime:Float = 0;
    var failed:Bool = false;
    var disposed:Bool = false;

    public function new(source:FlxSprite, sceneCamera:SwagCamera)
    {
        super();
        this.source = source;
        this.sceneCamera = sceneCamera;
        active = false;
        layer.mouseEnabled = layer.mouseChildren = false;
        background.mouseEnabled = background.mouseChildren = false;
        layer.visible = false;
        sceneCamera.sceneMirror = this;
    }

    /** Antes de encolar sprites: incluye en el culling lo que puede aparecer dentro del reflejo. */
    public function prepare(?entries:Array<FlxBasic>, ?backdrop:FlxSprite, ?frameSprites:Array<FlxSprite>):Void
    {
        captureReady = false;
        captureCulling = false;
        layer.visible = false;
        var s = source;
        if (disposed || failed || sceneCamera == null || !sceneCamera.exists || !sceneCamera.visible || sceneCamera.alpha <= 0
            || !FlxG.renderTile || FlxG.stage == null || FlxG.stage.context3D == null
            || s == null || !s.exists || !s.visible || s.alpha <= 0 || s.frame == null
            || s.frames == null || s.graphic == null || s.graphic.isDestroyed || !s.cameras.contains(sceneCamera)) return;

        if (!buildSpriteBasis(s, basis, 0, 0) || Math.abs(basis.a * basis.d - basis.b * basis.c) < 0.001) return;

        frameInverse.copyFrom(basis);
        frameInverse.invert();
        frameLeft = frameTop = 0;
        frameRight = frameBottom = 1;
        if (frameSprites != null)
        {
            for (sprite in frameSprites) includeSprite(sprite, 0, 0, 0);
        }
        else if (entries != null) for (entry in entries) includeMember(entry, backdrop, 0);
        // Las capas físicas definen el marco; la captura conserva todos los objetos que caen dentro.
        basis.tx += basis.a * frameLeft + basis.c * frameTop;
        basis.ty += basis.b * frameLeft + basis.d * frameTop;
        basis.a *= frameRight - frameLeft;
        basis.b *= frameRight - frameLeft;
        basis.c *= frameBottom - frameTop;
        basis.d *= frameBottom - frameTop;
        if (!validMatrix(basis)) return;
        tileBounds(0, 0, captureBounds);
        // Dentro del marco central ningún vecino puede verse; la capa ya está oculta.
        if (basis.b == 0 && basis.c == 0
            && sceneCamera.viewMarginLeft >= captureBounds.x && sceneCamera.viewMarginRight <= captureBounds.right
            && sceneCamera.viewMarginTop >= captureBounds.y && sceneCamera.viewMarginBottom <= captureBounds.bottom)
            return;
        selectVisibleTiles();
        captureReady = tileCount > 0;
        captureCulling = captureReady;
    }

    function selectVisibleTiles():Void
    {
        var left = sceneCamera.viewMarginLeft, right = sceneCamera.viewMarginRight;
        var top = sceneCamera.viewMarginTop, bottom = sceneCamera.viewMarginBottom;
        frameInverse.copyFrom(basis);
        frameInverse.invert();
        var a = frameInverse.a, b = frameInverse.b, c = frameInverse.c, d = frameInverse.d;
        var x0 = a * left + c * top + frameInverse.tx;
        var y0 = b * left + d * top + frameInverse.ty;
        var dx = right - left, dy = bottom - top;
        var minX = x0 + Math.min(0, a * dx) + Math.min(0, c * dy);
        var maxX = x0 + Math.max(0, a * dx) + Math.max(0, c * dy);
        var minY = y0 + Math.min(0, b * dx) + Math.min(0, d * dy);
        var maxY = y0 + Math.max(0, b * dx) + Math.max(0, d * dy);
        var previousCount = tileCount;
        tileCount = 0;
        if (finite(minX) && finite(maxX) && finite(minY) && finite(maxY))
        {
            var firstCol = Math.floor(minX), endCol = Math.ceil(maxX);
            var firstRow = Math.floor(minY), endRow = Math.ceil(maxY);
            if (endCol - firstCol > MAX_TILES_PER_AXIS)
            {
                firstCol = Math.floor((minX + maxX - MAX_TILES_PER_AXIS) * 0.5);
                endCol = firstCol + MAX_TILES_PER_AXIS;
            }
            if (endRow - firstRow > MAX_TILES_PER_AXIS)
            {
                firstRow = Math.floor((minY + maxY - MAX_TILES_PER_AXIS) * 0.5);
                endRow = firstRow + MAX_TILES_PER_AXIS;
            }
            for (row in firstRow...endRow) for (col in firstCol...endCol)
            {
                if (row == 0 && col == 0) continue;
                tileBounds(col, row, bounds);
                if (bounds.right <= left || bounds.x >= right || bounds.bottom <= top || bounds.y >= bottom) continue;
                var index = tileCount++;
                if (index >= tiles.length)
                {
                    var tile = new Bitmap(data);
                    tile.smoothing = true;
                    tiles.push(tile);
                    matrices.push(new Matrix());
                    layer.addChild(tile);
                }
                tiles[index].visible = true;
                tileColumns[index] = col;
                tileRows[index] = row;
            }
        }
        for (i in tileCount...previousCount) tiles[i].visible = false;
    }

    public function finishDraw():Void
    {
        captureCulling = false;
        // Conserva la textura durante movimientos breves de cámara y libera la VRAM si deja de usarse.
        if (!captureReady && texture != null && haxe.Timer.stamp() - lastCaptureTime >= TEXTURE_IDLE_SECONDS)
            releaseTexture();
    }

    inline function finite(value:Float):Bool return !Math.isNaN(value) && Math.isFinite(value);

    function validMatrix(matrix:Matrix):Bool
    {
        return finite(matrix.a) && finite(matrix.b) && finite(matrix.c) && finite(matrix.d)
            && finite(matrix.tx) && finite(matrix.ty);
    }

    function buildSpriteBasis(sprite:FlxSprite, result:Matrix, shiftX:Float, shiftY:Float):Bool
    {
        if (sprite.frameWidth <= 0 || sprite.frameHeight <= 0) return false;
        // Coincide con FlxSprite.prepareComplexMatrix, incluido origen, offset y escala con signo.
        result.identity();
        result.translate(-sprite.origin.x, -sprite.origin.y);
        result.scale(sprite.scale.x, sprite.scale.y);
        if (sprite.bakedRotationAngle <= 0 && sprite.angle != 0) result.rotate(sprite.angle * Math.PI / 180);
        sprite.getScreenPosition(position, sceneCamera);
        result.translate(position.x + shiftX - sprite.offset.x + sprite.origin.x,
            position.y + shiftY - sprite.offset.y + sprite.origin.y);
        if (sprite.isPixelPerfectRender(sceneCamera)) { result.tx = Math.round(result.tx); result.ty = Math.round(result.ty); }
        result.a *= sprite.frameWidth; result.b *= sprite.frameWidth;
        result.c *= sprite.frameHeight; result.d *= sprite.frameHeight;
        return validMatrix(result);
    }

    function includeMember(basic:FlxBasic, backdrop:FlxSprite, depth:Int):Void
    {
        if (basic == null || basic == backdrop || !basic.exists || !basic.visible || depth > 8) return;
        if (Std.isOfType(basic, FlxSpriteGroup))
        {
            var group:FlxSpriteGroup = cast basic;
            if (group.alpha <= 0) return;
            for (child in group.members) includeMember(child, backdrop, depth + 1);
            return;
        }
        if (!Std.isOfType(basic, FlxSprite) || Std.isOfType(basic, FlxText)) return;
        var sprite:FlxSprite = cast basic;
        if (sprite.alpha <= 0 || !sprite.cameras.contains(sceneCamera)) return;
        if (Std.isOfType(sprite, Character))
        {
            var character:Character = cast sprite;
            includeSprite(sprite, character.drawX() - sprite.x, character.drawY() - sprite.y, CHARACTER_PADDING);
            if (character.atlasSprite != null)
                includeSprite(character.atlasSprite, character.drawX() - character.atlasSprite.x,
                    character.drawY() - character.atlasSprite.y, CHARACTER_PADDING);
            return;
        }
        // Luces y velos de pantalla no representan el borde físico del escenario.
        if (sprite.blend != null && sprite.blend != openfl.display.BlendMode.NORMAL) return;
        if (sprite.graphic == null || sprite.graphic.isDestroyed || sprite.graphic.width <= 16 || sprite.graphic.height <= 16
            || (sprite.scrollFactor.x == 0 && sprite.scrollFactor.y == 0)) return;
        includeSprite(sprite, 0, 0, 1);
    }

    function includeSprite(sprite:FlxSprite, shiftX:Float, shiftY:Float, padding:Float):Void
    {
        if (!buildSpriteBasis(sprite, spriteBasis, shiftX, shiftY)) return;
        tileBounds(0, 0, bounds, spriteBasis);
        var left = bounds.x - padding, top = bounds.y - padding;
        var right = bounds.right + padding, bottom = bounds.bottom + padding;
        if (!finite(left) || !finite(top) || !finite(right) || !finite(bottom) || right <= left || bottom <= top) return;
        var localX = frameInverse.a * ((left + right) * 0.5) + frameInverse.c * ((top + bottom) * 0.5) + frameInverse.tx;
        var localY = frameInverse.b * ((left + right) * 0.5) + frameInverse.d * ((top + bottom) * 0.5) + frameInverse.ty;
        if (!finite(localX) || !finite(localY) || Math.abs(localX - 0.5) > 8 || Math.abs(localY - 0.5) > 8) return;
        includePoint(left, top);
        includePoint(right, top);
        includePoint(left, bottom);
        includePoint(right, bottom);
    }

    function includePoint(x:Float, y:Float):Void
    {
        var localX = frameInverse.a * x + frameInverse.c * y + frameInverse.tx;
        var localY = frameInverse.b * x + frameInverse.d * y + frameInverse.ty;
        frameLeft = Math.min(frameLeft, localX);
        frameTop = Math.min(frameTop, localY);
        frameRight = Math.max(frameRight, localX);
        frameBottom = Math.max(frameBottom, localY);
    }

    function tileBounds(col:Int, row:Int, result:Rectangle, ?transform:Matrix):Void
    {
        var matrix = transform != null ? transform : basis;
        var x = matrix.tx + matrix.a * col + matrix.c * row;
        var y = matrix.ty + matrix.b * col + matrix.d * row;
        var x2 = x + matrix.a, y2 = y + matrix.b;
        var x3 = x + matrix.c, y3 = y + matrix.d;
        var x4 = x2 + matrix.c, y4 = y2 + matrix.d;
        var left = Math.min(Math.min(x, x2), Math.min(x3, x4));
        var top = Math.min(Math.min(y, y2), Math.min(y3, y4));
        result.setTo(left, top, Math.max(Math.max(x, x2), Math.max(x3, x4)) - left,
            Math.max(Math.max(y, y2), Math.max(y3, y4)) - top);
    }

    function attachLayers():Bool
    {
        if (sceneCamera == null || sceneCamera.canvas == null || sceneCamera.canvas.parent == null) return false;
        var canvas = sceneCamera.canvas;
        var parent = canvas.parent;
        if (background.parent != parent) parent.addChildAt(background, parent.getChildIndex(canvas));
        if (layer.parent != parent) parent.addChildAt(layer, parent.getChildIndex(canvas));
        if (parent.getChildIndex(layer) != parent.getChildIndex(canvas) - 1)
        {
            parent.removeChild(layer);
            parent.addChildAt(layer, parent.getChildIndex(canvas));
        }
        if (parent.getChildIndex(background) != parent.getChildIndex(layer) - 1)
        {
            parent.removeChild(background);
            parent.addChildAt(background, parent.getChildIndex(layer));
        }
        return true;
    }

    function syncLayer(sprite:Sprite):Void
    {
        var canvas = sceneCamera.canvas;
        sprite.transform.matrix = canvas.transform.matrix;
        sprite.transform.colorTransform = canvas.transform.colorTransform;
        sprite.alpha = canvas.alpha;
        sprite.blendMode = canvas.blendMode;
    }

    /** El color de cámara queda detrás del espejo; flashes y fades siguen en canvas.graphics. */
    public function fillBackground(color:flixel.util.FlxColor, blendAlpha:Bool, fxAlpha:Float):Bool
    {
        if (disposed || !attachLayers()) return false;
        background.graphics.clear();
        sceneCamera.fill(color, blendAlpha, fxAlpha, background.graphics);
        syncLayer(background);
        return true;
    }

    /** Después de FlxCamera.render: canvas contiene ya todos los lotes, sin incluir esta capa hermana. */
    public function renderScene():Void
    {
        if (sceneCamera == null || sceneCamera.canvas == null || sceneCamera.canvas.parent == null) return;
        syncLayer(background);
        if (!captureReady) return;
        try
        {
            ensureTexture();
            if (data == null) return;
            var canvas = sceneCamera.canvas;
            if (!attachLayers()) return;

            captureMatrix.copyFrom(basis);
            captureMatrix.invert();
            captureMatrix.scale(data.width, data.height);
            // fromTexture mantiene readable=false: draw y fillRect trabajan en GPU, sin readback ni copia de píxeles CPU.
            data.fillRect(data.rect, sceneCamera.bgColor);
            // El espejo siempre se captura por debajo de la resolución del canvas.
            data.draw(canvas, captureMatrix, null, null, null, true);
            lastCaptureTime = haxe.Timer.stamp();

            syncLayer(layer);
            var overlap = joinOverlapPixels / Math.max(sceneCamera.zoom, 0.01);
            var joinX = Math.min(0.003, overlap / Math.max(1, Math.sqrt(basis.a * basis.a + basis.b * basis.b)));
            var joinY = Math.min(0.003, overlap / Math.max(1, Math.sqrt(basis.c * basis.c + basis.d * basis.d)));
            for (index in 0...tileCount)
            {
                var col = tileColumns[index], row = tileRows[index];
                var tile = tiles[index];
                var matrix = matrices[index];
                var flipX = (col & 1) != 0, flipY = (row & 1) != 0;
                var dx = col + (flipX ? 1 + joinX * 0.5 : -joinX * 0.5);
                var dy = row + (flipY ? 1 + joinY * 0.5 : -joinY * 0.5);
                var sx = (flipX ? -1 : 1) * (1 + joinX) / data.width;
                var sy = (flipY ? -1 : 1) * (1 + joinY) / data.height;
                matrix.setTo(basis.a * sx, basis.b * sx, basis.c * sy, basis.d * sy,
                    basis.tx + basis.a * dx + basis.c * dy, basis.ty + basis.b * dx + basis.d * dy);
                tile.transform.matrix = matrix;
            }
            layer.visible = true;
        }
        catch (e:Dynamic)
        {
            failed = true;
            captureReady = false;
            captureCulling = false;
            layer.visible = false;
            releaseTexture();
            trace('[BackgroundMirror] Espejo de escena desactivado: $e');
            try { EffectReport.note('sceneMirror', 'Espejo de escena desactivado tras un error de GPU: ' + Std.string(e)); }
            catch (logError:Dynamic) {}
        }
    }

    function ensureTexture():Void
    {
        var nextContext = FlxG.stage.context3D;
        var quality = PerformanceManager.qualityLevel;
        var scale = PerformanceManager.getMirrorScale();
        // Con memoria compartida basta con la densidad que alcanza cada reflejo en pantalla.
        var captureZoom = ClientPrefs.sharedGraphicsMemory
            ? Math.min(Math.abs(sceneCamera.zoom), Math.abs(sceneCamera.initialZoom))
            : Math.abs(sceneCamera.initialZoom);
        var densityX = captureZoom * Math.abs(FlxG.scaleMode.scale.x) * scale;
        var densityY = captureZoom * Math.abs(FlxG.scaleMode.scale.y) * scale;
        var width = Math.max(1, Math.sqrt(basis.a * basis.a + basis.b * basis.b) * densityX);
        var height = Math.max(1, Math.sqrt(basis.c * basis.c + basis.d * basis.d) * densityY);
        var limit = PerformanceManager.getMirrorMaxSize();
        if (ClientPrefs.sharedGraphicsMemory && limit > 1280) limit = 1280;
        var ratio = Math.min(1, Math.min(limit / width, limit / height));
        ratio = Math.min(ratio, Math.sqrt(limit * limit * 0.5 / (width * height)));
        var desiredWidth = Std.int(Math.max(1, Math.floor(width * ratio)));
        var desiredHeight = Std.int(Math.max(1, Math.floor(height * ratio)));
        if (data != null && context == nextContext && textureQuality == quality
            && (!ClientPrefs.sharedGraphicsMemory || (data.width <= limit && data.height <= limit && data.width * data.height <= limit * limit * 0.5))
            && desiredWidth <= data.width * 1.25 && desiredWidth >= data.width * 0.75
            && desiredHeight <= data.height * 1.25 && desiredHeight >= data.height * 0.75) return;

        releaseTexture();
        context = nextContext;
        texture = context.createRectangleTexture(desiredWidth, desiredHeight, Context3DTextureFormat.BGRA, true);
        data = BitmapData.fromTexture(texture);
        if (data == null || data.readable) throw 'No se pudo crear la textura de escena GPU';
        textureQuality = quality;
        for (tile in tiles) tile.bitmapData = data;
    }

    function releaseTexture():Void
    {
        for (tile in tiles) tile.bitmapData = null;
        if (data != null) try { data.dispose(); } catch (e:Dynamic) {}
        if (texture != null) try { texture.dispose(); } catch (e:Dynamic) {}
        data = null;
        texture = null;
        context = null;
        textureQuality = -1;
    }

    override public function destroy():Void
    {
        if (disposed) return;
        disposed = true;
        captureReady = false;
        captureCulling = false;
        if (sceneCamera != null && sceneCamera.sceneMirror == this) sceneCamera.sceneMirror = null;
        if (background.parent != null)
        {
            // Si se desactiva después del fill de cámara, restaura el color en ese mismo frame.
            if (sceneCamera != null && sceneCamera.canvas != null)
                sceneCamera.fill(sceneCamera.bgColor.rgb, sceneCamera.useBgAlphaBlending,
                    sceneCamera.bgColor.alphaFloat, sceneCamera.canvas.graphics);
            background.parent.removeChild(background);
        }
        background.graphics.clear();
        if (layer.parent != null) layer.parent.removeChild(layer);
        releaseTexture();
        layer.removeChildren();
        tiles = [];
        matrices = [];
        position.put();
        source = null;
        sceneCamera = null;
        super.destroy();
    }
}
