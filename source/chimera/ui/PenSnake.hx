package chimera.ui;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import flixel.group.FlxGroup.FlxTypedGroup;
import openfl.display.BitmapData;
import openfl.geom.Point;
import openfl.geom.Rectangle;
import chimera.backend.Paths;

/**
 * La pluma del logo (828x60, cabeza a la derecha) cortada en tiras verticales que siguen una onda de cabeza
 * a cola. Cruza el borde inferior cada PERIOD segundos, alternando el sentido (espejada).
 */
class PenSnake extends FlxTypedGroup<FlxSprite>
{
	static inline var SLICES:Int = 28;
	static inline var SCALE:Float = 0.55;
	static inline var SPEED:Float = 170;
	static inline var AMP:Float = 9;

	var srcW:Int = 0;
	var srcH:Int = 0;
	var sliceW:Int = 0;
	var bodyLen:Float = 0;
	var t:Float = 0;
	// Estáticos: el contador y el sentido sobreviven al cambio de menú (cada menú crea su propia instancia).
	static var dir:Int = 1;
	var headX:Float = 0;   // x del borde izquierdo del cuerpo en pantalla
	static inline var PERIOD:Float = 600;
	static var wait:Float = PERIOD;
	var _lastStamp:Float = -1;
	var _passT:Float = 0;
	var baseY:Float = 0;

	public function new()
	{
		super();
		var g:FlxGraphic = null;
		try { g = Paths.image("splash/logo_pen"); } catch (e:Dynamic) {}
		if (g == null || g == Paths.getDefaultGraphic() || g.bitmap == null || g.bitmap.width <= 1) return;
		// Con GPU Cache la imagen puede estar solo en GPU (bitmap.image == null) y copyPixels copia píxeles vacíos:
		// se usa una copia legible leída del archivo.
		var src:BitmapData = g.bitmap;
		if (@:privateAccess src.image == null)
		{
			var path = @:privateAccess Paths.getImagePath("splash/logo_pen");
			#if sys
			if (path != null && sys.FileSystem.exists(path)) src = BitmapData.fromFile(path);
			#end
			if (src == null || @:privateAccess src.image == null) { trace('[PenSnake] logo_pen no legible (GPU); sin serpiente'); return; }
		}
		srcW = src.width;
		srcH = src.height;
		sliceW = Std.int(Math.ceil(srcW / SLICES));
		bodyLen = srcW * SCALE;
		baseY = FlxG.height - srcH * SCALE / 2 - 14;
		for (i in 0...SLICES)
		{
			var key = 'chimera_pen_slice_$i';
			var sg = FlxG.bitmap.get(key);
			if (sg == null || sg.bitmap == null || @:privateAccess sg.bitmap.image == null && sg.bitmap.width <= 1)
			{
				var w = Std.int(Math.min(sliceW + 2, srcW - i * sliceW)); // +2 px de solape para que no se vean cortes al curvarse
				if (w <= 0) w = 1;
				var bd = new BitmapData(w, srcH, true, 0);
				bd.copyPixels(src, new Rectangle(i * sliceW, 0, w, srcH), new Point(0, 0));
				sg = FlxGraphic.fromBitmapData(bd, false, key);
				sg.persist = true;
				sg.destroyOnNoUse = false;
			}
			var s = new FlxSprite().loadGraphic(sg);
			s.scale.set(SCALE, SCALE);
			s.updateHitbox();
			s.antialiasing = true;
			s.scrollFactor.set();
			s.visible = false;
			add(s);
		}
		headX = dir > 0 ? -bodyLen - 20 : FlxG.width + 20;
		trace('[PenSnake] lista: ${srcW}x${srcH}, sale cada ${PERIOD}s (primera a los ${PERIOD}s)');
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (length == 0) return;
		// tiempo real (elapsed de flixel está topado a maxElapsed)
		var now = haxe.Timer.stamp();
		var dt = _lastStamp < 0 ? elapsed : Math.min(now - _lastStamp, 1.0);
		_lastStamp = now;
		t += elapsed;
		if (wait > 0)
		{
			wait -= dt;
			for (s in members) if (s != null) s.visible = false;
			return;
		}
		if (_passT == 0) trace('[PenSnake] sale (' + (dir > 0 ? "izq->der" : "der->izq") + ')');
		_passT += dt;
		headX += dir * SPEED * elapsed * (1 + 0.35 * Math.sin(t * 6));
		if ((dir > 0 && headX > FlxG.width + 20) || (dir < 0 && headX + bodyLen < -20))
		{
			dir = -dir;
			wait = Math.max(0, PERIOD - _passT);
			headX = dir > 0 ? -bodyLen - 20 : FlxG.width + 20;
			_passT = 0;
			return;
		}
		var n = members.length;
		var step = sliceW * SCALE;
		for (i in 0...n)
		{
			var s = members[i];
			if (s == null) continue;
			s.visible = true;
			s.flipX = dir < 0;
			var d = (n - 1 - i) / (n - 1);                 // 0 = cabeza, 1 = cola
			var a = AMP * (0.3 + 0.7 * d);
			var ph = t * 7 + d * 9;
			var localX = (dir > 0 ? i : (n - 1 - i)) * step;
			s.x = headX + localX;
			s.y = baseY - s.height / 2 + Math.sin(ph) * a;
			var slope = Math.cos(ph) * a * 9 / bodyLen;
			s.angle = Math.atan(slope) * 180 / Math.PI * (dir > 0 ? -1 : 1);
			s.alpha = 0.92;
		}
	}
}
