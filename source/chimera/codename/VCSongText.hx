package chimera.codename;

import flixel.FlxG;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import openfl.display.BitmapData;
import openfl.geom.ColorTransform;
import openfl.geom.Matrix;
import openfl.text.TextFieldAutoSize;

/**
 * Título de canción con dos aros de color alrededor del relleno, compatible con los scripts que crean
 * `new VCSongText(...)` y ajustan border1Size/border1Color/border2Size/border2Color/borderIterations/childText.
 * Implementación propia de Chimera: FlxText dibuja solo el relleno y los aros se componen después
 * estampando copias teñidas de esa silueta en círculo.
 */
class VCSongText extends FlxText
{
    /** Aro exterior. */
    public var border1Size:Float = 10;
    public var border1Color:FlxColor = 0xFF0000FF;
    /** Aro interior, dibujado encima del exterior. */
    public var border2Size:Float = 5;
    public var border2Color:FlxColor = 0xFFFF0000;
    /** Copias por aro; más copias dan un contorno más redondo. */
    public var borderIterations:Int = 25;
    /** Subtítulo opcional que se dibuja centrado bajo el título. */
    public var childText:VCSongText;

    /** Desplazamiento a la izquierda (fracción del ancho de pantalla) que compensa el ancho medido de más del TextField. */
    static inline var CENTER_SHIFT:Float = 0.10;
    static inline var SUB_SCALE:Float = 0.75;
    static inline var SUB_ANCHOR_X:Float = 0.45;
    static inline var SUB_ANCHOR_Y:Float = 0.2;

    var _stamp:Matrix;
    var _widenForSpacing:Bool = false;

    public function new(x:Float = 0, y:Float = 0, fieldWidth:Float = 0, ?text:String, size:Int = 8, embeddedFont:Bool = true)
    {
        super(x, y, fieldWidth, text, size, embeddedFont);
    }

    override function regenGraphic():Void
    {
        if (textField == null || !_regen) return;

        widenForSpacing();

        final style = borderStyle;
        @:bypassAccessor borderStyle = NONE;
        super.regenGraphic();
        @:bypassAccessor borderStyle = style;

        if (graphic == null || textField.text == null || textField.text.length == 0) return;
        composeRings();
    }

    /** openfl no suma letterSpacing al ancho medido con autoSize: se ensancha el campo para no cortar la última letra. */
    function widenForSpacing():Void
    {
        if (letterSpacing == 0 || text == null || text.length == 0 || !(autoSize || _widenForSpacing)) return;
        _widenForSpacing = true;
        textField.autoSize = TextFieldAutoSize.NONE;
        textField.width = textField.textWidth + 4 + Math.abs(letterSpacing) * text.length;
    }

    function composeRings():Void
    {
        if (_stamp == null) _stamp = new Matrix();
        final fill:BitmapData = graphic.bitmap.clone();
        final ring:Float = Math.max(0, border1Size) + Math.max(0, border2Size);
        final inset:Float = ring * 2;

        makeGraphic(Math.ceil(fill.width + ring * 5), Math.ceil(fill.height + ring * 5), FlxColor.TRANSPARENT, false,
            FlxG.bitmap.getUniqueKey("vcsongtext"));
        final canvas = graphic.bitmap;

        stampRing(canvas, fill, inset, border1Size, border1Color);
        stampRing(canvas, fill, inset, border2Size, border2Color);
        _stamp.identity();
        _stamp.translate(inset, inset);
        canvas.draw(fill, _stamp, null, null, null, true);

        fill.dispose();
        resetFrame();
    }

    function stampRing(canvas:BitmapData, fill:BitmapData, inset:Float, radius:Float, tint:FlxColor):Void
    {
        if (radius <= 0) return;
        final paint = new ColorTransform(0, 0, 0, tint.alphaFloat, tint.red, tint.green, tint.blue, 0);
        final copies:Int = borderIterations > 0 ? borderIterations : 1;
        final step:Float = Math.PI * 2 / copies;
        for (k in 0...copies)
        {
            _stamp.identity();
            _stamp.translate(inset + Math.cos(step * k) * radius, inset + Math.sin(step * k) * radius);
            canvas.draw(fill, _stamp, paint, null, null, true);
        }
    }

    override public function draw():Void
    {
        final restoreX:Float = x;
        if (childText != null || letterSpacing != 0) x -= FlxG.width * CENTER_SHIFT;
        super.draw();
        if (childText != null) drawSubtitle();
        x = restoreX;
    }

    /** Bajo el centro del título también con downscroll: el HUD de Chimera no se invierte. */
    function drawSubtitle():Void
    {
        final sub = childText;
        sub.cameras = cameras;
        sub.scale.set(scale.x * SUB_SCALE, scale.y * SUB_SCALE);
        sub.updateHitbox();
        sub.setPosition(x + width * 0.5 - sub.width * SUB_ANCHOR_X, y + height * 0.5 - sub.height * SUB_ANCHOR_Y);
        sub.draw();
    }

    override public function destroy():Void
    {
        childText = null;
        _stamp = null;
        super.destroy();
    }
}
