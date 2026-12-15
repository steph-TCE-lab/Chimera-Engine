package chimera.objects;

import flixel.graphics.frames.FlxFrame;

class CharacterTrail
{
	// Valores por defecto; setTrailConfig los cambia por personaje.
	// Opacidad máxima del blur de posición.
	public static inline var DEFAULT_ALPHA:Float = 0.32;
	// Tiempo de exposición simulado (s). La estela cubre el recorrido de este intervalo sea cual sea el fps.
	public static inline var DEFAULT_EXPOSURE:Float = 0.018;
	// Longitud máxima de la estela en píxeles visuales.
	public static inline var DEFAULT_MAX_BLUR:Float = 18;
	// Opacidad inicial de la pose anterior dibujada bajo el cuerpo al cambiar de cuadro de animación.
	public static inline var DEFAULT_POSE_ALPHA:Float = 0.42;
	// Duración (s) del desvanecimiento de la pose anterior. 0 la desactiva.
	public static inline var DEFAULT_POSE_LIFE:Float = 0.07;

	// Largo (px) a partir del cual el blur alcanza su opacidad completa.
	static inline var FULL_OPACITY_LENGTH:Float = 4;
	// Velocidad (px/s) sobre la que el movimiento se trata como salto: se reinicia el historial.
	static inline var CONTINUITY_SPEED:Float = 3840;
	// Velocidad (px/s) bajo la que la estela decae en lugar de recalcularse.
	static inline var STILL_SPEED:Float = 18;
	static inline var DECAY_TIME:Float = 0.022;
	static inline var MAX_FRAME_TIME:Float = 0.085;
	static inline var HISTORY_SIZE:Int = 16;

	public var enabled:Bool = true;
	public var alpha:Float = DEFAULT_ALPHA;
	public var exposure:Float = DEFAULT_EXPOSURE;
	public var maxBlur:Float = DEFAULT_MAX_BLUR;
	public var poseAlpha:Float = DEFAULT_POSE_ALPHA;
	public var poseLife:Float = DEFAULT_POSE_LIFE;

	var target:Character;
	var clock:Float = 0;
	var histT:Array<Float>;
	var histX:Array<Float>;
	var histY:Array<Float>;
	var head:Int = 0;
	var count:Int = 0;
	var lastCharName:String = "";
	var lastFlipX:Bool = false;
	var lastFlipY:Bool = false;
	var blurX:Float = 0;
	var blurY:Float = 0;
	var sampleX:Float = 0;
	var sampleY:Float = 0;

	var shownFrame:FlxFrame = null;
	var shownOffX:Float = 0;
	var shownOffY:Float = 0;
	var poseFrame:FlxFrame = null;
	var poseOffX:Float = 0;
	var poseOffY:Float = 0;
	var poseAge:Float = 0;

	public function new(target:Character)
	{
		histT = [for (i in 0...HISTORY_SIZE) 0.0];
		histX = [for (i in 0...HISTORY_SIZE) 0.0];
		histY = [for (i in 0...HISTORY_SIZE) 0.0];
		bindMotionTarget(target);
	}

	public function bindMotionTarget(character:Character):Void
	{
		if (target == character) return;
		if (target != null && target.motionTrail == this) target.motionTrail = null;
		clear();
		target = character;
		if (target != null) target.motionTrail = this;
	}

	// Valores nulos conservan el actual.
	public function configure(?alpha:Float, ?exposure:Float, ?maxBlur:Float, ?poseAlpha:Float, ?poseLife:Float):Void
	{
		if (alpha != null) this.alpha = clampValue(alpha, 0, 1);
		if (exposure != null) this.exposure = clampValue(exposure, 0, 0.05);
		if (maxBlur != null) this.maxBlur = clampValue(maxBlur, 0, 64);
		if (poseAlpha != null) this.poseAlpha = clampValue(poseAlpha, 0, 1);
		if (poseLife != null) this.poseLife = clampValue(poseLife, 0, 0.25);
		if (this.poseLife <= 0 || this.poseAlpha <= 0) poseFrame = null;
	}

	public function resetConfig():Void
	{
		configure(DEFAULT_ALPHA, DEFAULT_EXPOSURE, DEFAULT_MAX_BLUR, DEFAULT_POSE_ALPHA, DEFAULT_POSE_LIFE);
	}

	static inline function clampValue(v:Float, lo:Float, hi:Float):Float
	{
		return Math.isNaN(v) ? lo : (v < lo ? lo : (v > hi ? hi : v));
	}

	function record(time:Float, x:Float, y:Float):Void
	{
		head = (head + 1) % HISTORY_SIZE;
		histT[head] = time;
		histX[head] = x;
		histY[head] = y;
		if (count < HISTORY_SIZE) count++;
	}

	// Posición visual en el instante pedido, interpolada linealmente entre muestras del historial.
	function samplePast(time:Float):Void
	{
		if (time >= histT[head])
		{
			sampleX = histX[head];
			sampleY = histY[head];
			return;
		}
		for (k in 1...count)
		{
			var older = (head - k + HISTORY_SIZE) % HISTORY_SIZE;
			if (histT[older] <= time)
			{
				var newer = (older + 1) % HISTORY_SIZE;
				var span = histT[newer] - histT[older];
				var f = span > 0 ? (time - histT[older]) / span : 1;
				sampleX = histX[older] + (histX[newer] - histX[older]) * f;
				sampleY = histY[older] + (histY[newer] - histY[older]) * f;
				return;
			}
		}
		var oldest = (head - count + 1 + HISTORY_SIZE) % HISTORY_SIZE;
		sampleX = histX[oldest];
		sampleY = histY[oldest];
	}

	// Al cambiar el cuadro de animación guarda el anterior con el offset con que se mostró.
	function trackPose(elapsed:Float):Void
	{
		var current = target.frame;
		if (poseLife <= 0 || poseAlpha <= 0 || target.atlasSprite != null || current == null)
		{
			shownFrame = poseFrame = null;
			return;
		}
		poseAge += elapsed;
		if (current != shownFrame)
		{
			if (shownFrame != null)
			{
				poseFrame = shownFrame;
				poseOffX = shownOffX;
				poseOffY = shownOffY;
				poseAge = 0;
			}
			shownFrame = current;
		}
		shownOffX = target.offset.x;
		shownOffY = target.offset.y;
		if (poseFrame != null && poseAge >= poseLife) poseFrame = null;
	}

	public function update(elapsed:Float):Void
	{
		if (!enabled || target == null || !target.exists || !target.visible || target.alpha < 0.01
			|| elapsed <= 0 || elapsed > MAX_FRAME_TIME)
		{
			clear();
			return;
		}
		clock += elapsed;
		var x = target.drawX() - target.offset.x;
		var y = target.drawY() - target.offset.y;
		var moveX:Float = 0;
		var moveY:Float = 0;
		var continuous = count > 0 && target.flipX == lastFlipX && target.flipY == lastFlipY
			&& target.curCharacter == lastCharName;
		if (continuous)
		{
			moveX = x - histX[head];
			moveY = y - histY[head];
			var maxMove = CONTINUITY_SPEED * elapsed;
			continuous = moveX * moveX + moveY * moveY < maxMove * maxMove;
		}
		lastFlipX = target.flipX;
		lastFlipY = target.flipY;
		lastCharName = target.curCharacter;
		if (!continuous)
		{
			count = 0;
			record(clock, x, y);
			blurX = blurY = 0;
			shownFrame = poseFrame = null;
			trackPose(elapsed);
			return;
		}
		trackPose(elapsed);
		record(clock, x, y);
		var speed = Math.sqrt(moveX * moveX + moveY * moveY) / elapsed;
		if (speed < STILL_SPEED)
		{
			var decay = Math.exp(-elapsed / DECAY_TIME);
			blurX *= decay;
			blurY *= decay;
			return;
		}
		samplePast(clock - exposure);
		var backX = sampleX - x;
		var backY = sampleY - y;
		var length = Math.sqrt(backX * backX + backY * backY);
		if (length > maxBlur)
		{
			var scale = length > 0 ? maxBlur / length : 0;
			backX *= scale;
			backY *= scale;
		}
		blurX = backX;
		blurY = backY;
	}

	@:allow(chimera.objects.Character)
	function drawSamples():Void
	{
		if (!enabled || target.alpha <= 0 || chimera.backend.PerformanceManager.isMinimal()) return;
		var originalAlpha = target.alpha;
		if (poseFrame != null && poseFrame != target.frame && poseAge < poseLife)
		{
			var u = poseAge / poseLife;
			var fade = 1 - u * u * (3 - 2 * u);
			target.drawPoseSample(poseFrame, poseOffX, poseOffY, originalAlpha * poseAlpha * fade);
		}
		var lengthSquared = blurX * blurX + blurY * blurY;
		if (lengthSquared >= 0.36)
		{
			var opacity = originalAlpha * alpha * Math.min(1, Math.sqrt(lengthSquared) / FULL_OPACITY_LENGTH);
			if (chimera.backend.PerformanceManager.isReducedOrWorse())
			{
				drawStep(0.5, 0.65, opacity);
			}
			else
			{
				drawStep(1.0, 0.2, opacity);
				drawStep(2.0 / 3.0, 0.3, opacity);
				drawStep(1.0 / 3.0, 0.5, opacity);
			}
		}
		target.alpha = originalAlpha;
	}

	function drawStep(fraction:Float, weight:Float, opacity:Float):Void
	{
		target.drawMotionSample(blurX * fraction, blurY * fraction, opacity * weight);
	}

	public function clear():Void
	{
		count = 0;
		blurX = blurY = 0;
		shownFrame = poseFrame = null;
		poseAge = 0;
	}

	public function setEnabled(v:Bool):Void
	{
		enabled = v;
		if (!v) clear();
	}

	public function destroy():Void
	{
		bindMotionTarget(null);
	}
}
