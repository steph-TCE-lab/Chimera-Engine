package chimera.codename;

import flixel.FlxG;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import openfl.display.BitmapData;
import chimera.backend.ClientPrefs;

/**
 * Ronda 88: port nativo de source/VCSongText.hx de Voiid Chronicles (texto con doble borde suave). El original
 * sobreescribe métodos privados de FlxText (regenGraphic/drawTextFieldTo/applyBorderStyle), cosa que un script
 * no puede hacer en Chimera: acá es una subclase real con la misma lógica, sobre FlxText de flixel 6.1.2.
 */
class VCSongText extends FlxText
{
    public var border1Size:Float = 10;
    public var border1Color:FlxColor = 0xFF0000FF;
    public var border2Size:Float = 5;
    public var border2Color:FlxColor = 0xFFFF0000;
    public var borderIterations:Int = 25;
    public var childText:VCSongText;

    public function new(x:Float = 0, y:Float = 0, fieldWidth:Float = 0, ?text:String, size:Int = 8, embeddedFont:Bool = true)
    {
        super(x, y, fieldWidth, text, size, embeddedFont);
    }

    override function regenGraphic():Void
    {
        if (textField == null || !_regen) return;

        var oldWidth:Int = 0;
        var oldHeight:Int = 4;
        if (graphic != null) { oldWidth = graphic.width; oldHeight = graphic.height; }

        var pad = (border1Size + border2Size) * 5;
        var newWidth:Int = Math.ceil(textField.width + pad);
        var textfieldHeight = _autoHeight ? textField.textHeight : textField.height;
        var vertGutter = _autoHeight ? 4 : 0;
        var newHeight:Int = Math.ceil(textfieldHeight + pad) + vertGutter;
        if (textField.textHeight == 0) newHeight = oldHeight;

        if (oldWidth != newWidth || oldHeight != newHeight)
        {
            height = newHeight;
            var key:String = FlxG.bitmap.getUniqueKey("text");
            makeGraphic(newWidth, newHeight, FlxColor.TRANSPARENT, false, key);
            if (_hasBorderAlpha) _borderPixels = graphic.bitmap.clone();
            if (_autoHeight) textField.height = newHeight;
            _flashRect.x = 0;
            _flashRect.y = 0;
            _flashRect.width = newWidth;
            _flashRect.height = newHeight;
        }
        else
        {
            graphic.bitmap.fillRect(_flashRect, FlxColor.TRANSPARENT);
            if (_hasBorderAlpha)
            {
                if (_borderPixels == null) _borderPixels = new BitmapData(frameWidth, frameHeight, true);
                else _borderPixels.fillRect(_flashRect, FlxColor.TRANSPARENT);
            }
        }

        if (textField != null && textField.text != null && textField.text.length > 0)
        {
            copyTextFormat(_defaultFormat, _formatAdjusted);
            _matrix.identity();

            borderColor = border1Color;
            borderSize = border1Size;
            applyBorderStyle();
            applyBorderTransparency();

            borderColor = border2Color;
            borderSize = border2Size;
            applyBorderStyle();
            applyBorderTransparency();
            applyFormats(_formatAdjusted, false);

            drawTextFieldTo(graphic.bitmap);
        }

        _regen = false;
        resetFrame();
    }

    override function drawTextFieldTo(graphic:BitmapData):Void
    {
        var off = (border1Size + border2Size) * 2;
        _matrix.translate(off, off);
        graphic.draw(textField, _matrix);
        _matrix.translate(-off, -off);
    }

    override function applyBorderStyle():Void
    {
        applyFormats(_formatAdjusted, true);
        var target:BitmapData = _hasBorderAlpha ? _borderPixels : graphic.bitmap;
        var iterations = borderIterations > 0 ? borderIterations : 1;
        for (i in 0...iterations)
        {
            var ang = (360 / iterations) * i * (Math.PI / 180);
            var bx = Math.cos(ang) * borderSize;
            var by = Math.sin(ang) * borderSize;
            _matrix.translate(-bx, -by);
            drawTextFieldTo(target);
            _matrix.translate(bx, by);
        }
    }

    override public function draw():Void
    {
        super.draw();
        if (childText != null)
        {
            childText.cameras = cameras;
            childText.scale.set(scale.x * 0.75, scale.y * 0.75);
            childText.updateHitbox();
            childText.x = x + (width * 0.5) - (childText.width * 0.45);
            var yOffset = (height * 0.5) - (childText.height * 0.2);
            if (ClientPrefs.downScroll) yOffset = 0;
            childText.y = y + yOffset;
            childText.draw();
        }
    }
}
