package chimera.states.editors;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import openfl.display.BitmapData;
import openfl.display.Shape;
import openfl.geom.Matrix;
import chimera.backend.Paths;

/**
 * Flecha del editor de charts (nota o receptor). No usa Note/StrumNote: esas clases dependen de PlayState
 * (mania, skins de mod, note types) y el editor solo necesita el dibujo.
 */
class ChartEditorArrow extends FlxSprite
{
    public static final DIRS:Array<String> = ["left", "down", "up", "right"];
    public static final COLORS:Array<String> = ["purple", "blue", "green", "red"];
    public static final TINTS:Array<Int> = [0xFFC24B99, 0xFF00FFFF, 0xFF12FA05, 0xFFF9393F];
    public static inline var FLASH_TIME:Float = 0.16;

    public var skin(default, null):Int = -1;
    public var receptor(default, null):Bool = false;
    /** Giro solo de dibujo (columnas diagonales de multikey). */
    public var visualAngle:Float = 0;
    /** Tiempo restante del destello del receptor (0 = en reposo). */
    public var flashT:Float = 0;

    var baseSize:Float = 1;
    var hasConfirm:Bool = false;

    public function new()
    {
        super();
        antialiasing = true;
        active = false;
    }

    /** Carga el dibujo de la dirección indicada; no hace nada si ya lo tiene. */
    public function setup(skinIdx:Int, isReceptor:Bool):Void
    {
        if (skinIdx < 0) skinIdx = 0;
        skinIdx = skinIdx % 4;
        if (skinIdx == skin && isReceptor == receptor && graphic != null) return;
        skin = skinIdx;
        receptor = isReceptor;
        active = isReceptor;
        hasConfirm = false;

        var loaded = false;
        var atlas:FlxAtlasFrames = null;
        try { atlas = Paths.getSparrowAtlas("NOTE_assets"); }
        catch (e:Dynamic) { trace('[ChartEditorArrow] NOTE_assets: $e'); }
        if (atlas != null && atlas.frames != null && atlas.frames.length > 0)
        {
            var staticPrefix = isReceptor ? "arrow" + DIRS[skin].toUpperCase() : COLORS[skin] + "0";
            if (hasPrefix(atlas, staticPrefix))
            {
                frames = atlas;
                animation.addByPrefix("static", staticPrefix, 24, false);
                var confirmPrefix = DIRS[skin] + " confirm";
                if (isReceptor && hasPrefix(atlas, confirmPrefix))
                {
                    animation.addByPrefix("confirm", confirmPrefix, 24, false);
                    hasConfirm = true;
                }
                animation.play("static", true);
                loaded = true;
            }
        }
        if (!loaded) loadGraphic(fallbackGraphic(skin, isReceptor));
        baseSize = Math.max(1, Math.max(frameWidth, frameHeight));
    }

    static function hasPrefix(atlas:FlxAtlasFrames, prefix:String):Bool
    {
        for (f in atlas.frames)
            if (f != null && f.name != null && StringTools.startsWith(f.name, prefix)) return true;
        return false;
    }

    /** Escala para que el lado mayor del frame de reposo mida px. */
    public function fit(px:Float):Void
    {
        var s = px / baseSize;
        scale.set(s, s);
        updateHitbox();
    }

    public inline function setCenter(cx:Float, cy:Float):Void
    {
        x = cx - width / 2;
        y = cy - height / 2;
    }

    public function flash():Void
    {
        flashT = FLASH_TIME;
        if (hasConfirm) animation.play("confirm", true);
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        if (flashT > 0)
        {
            flashT -= elapsed;
            if (flashT <= 0)
            {
                flashT = 0;
                if (hasConfirm) animation.play("static", true);
            }
        }
    }

    override public function draw():Void
    {
        if (visualAngle == 0) { super.draw(); return; }
        angle += visualAngle;
        super.draw();
        angle -= visualAngle;
    }

    // Skin sin los nombres estándar (o sin NOTE_assets): flecha dibujada por código.
    static function fallbackGraphic(skinIdx:Int, isReceptor:Bool):FlxGraphic
    {
        var key = 'chimera_chart_arrow_${skinIdx}_${isReceptor ? 1 : 0}';
        var cached = FlxG.bitmap.get(key);
        if (cached != null && cached.bitmap != null) return cached;

        var shape = new Shape();
        var g = shape.graphics;
        if (isReceptor) g.lineStyle(5, 0x9A9AB0, 1);
        else
        {
            g.lineStyle(4, 0x101018, 1);
            g.beginFill(TINTS[skinIdx] & 0xFFFFFF, 1);
        }
        g.moveTo(6, 32);
        g.lineTo(32, 6);
        g.lineTo(32, 20);
        g.lineTo(58, 20);
        g.lineTo(58, 44);
        g.lineTo(32, 44);
        g.lineTo(32, 58);
        g.lineTo(6, 32);
        if (!isReceptor) g.endFill();

        // La forma apunta a la izquierda; se gira alrededor del centro para el resto.
        var degrees:Array<Float> = [0, -90, 90, 180];
        var m = new Matrix();
        m.translate(-32, -32);
        m.rotate(degrees[skinIdx] * Math.PI / 180);
        m.translate(32, 32);
        var bmp = new BitmapData(64, 64, true, 0x00000000);
        bmp.draw(shape, m, null, null, null, true);
        return FlxGraphic.fromBitmapData(bmp, false, key);
    }
}
