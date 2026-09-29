package chimera.objects;

import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.graphics.FlxGraphic;
import flixel.math.FlxPoint;
import chimera.backend.ClientPrefs;
import chimera.backend.Paths;
import sys.FileSystem;
import sys.io.File;

class TrailPiece extends FlxSprite
{
	public var inUse:Bool = false;

	public function new()
	{
		super();
		visible = false;
		alpha = 0;
		active = false;
	}

	public function resetPiece():Void
	{
		inUse = false;
		visible = false;
		FlxTween.cancelTweensOf(this);
		alpha = 0;
	}
}

class CharacterTrail
{
	public var enabled:Bool = true;
	public var delay:Float = 0.025;
	public var alpha:Float = 0.35;
	public var life:Float = 0.16;
	public var maxPieces:Int = 10;
	public var motionBlurStrength:Int = 3;
	// Si true, el trail spawnea por tiempo fijo (más denso y fluido, no
	// depende de la cadencia de la animación del sprite). Si false, usa el
	// comportamiento clásico ligado a cambio de frame.
	public var timeBased:Bool = true;

	var target:Character;
	var container:FlxSpriteGroup;
	var pool:Array<TrailPiece> = [];
	var timer:Float = 0;
	var lastFrameKey:String = "";
	var immediateRequest:Bool = false;
	var lastCharName:String = "";

	var pieceGraphic:FlxGraphic = null;
	var pieceFrames:Dynamic = null;

	public function new(target:Character, container:FlxSpriteGroup, maxPieces:Int = 6)
	{
		this.target = target;
		this.container = container;
		this.maxPieces = maxPieces;
		var insertAt = container.members.indexOf(target);
		for (i in 0...maxPieces)
		{
			var piece = new TrailPiece();
			pool.push(piece);
			if (insertAt >= 0)
				container.insert(insertAt, piece);
			else
				container.add(piece);
		}
		if (target != null) lastCharName = target.curCharacter;
	}

	public function spawnImmediate():Void
	{
		if (!enabled) return;
		immediateRequest = true;
	}

	function getFrameKey():String
	{
		if (target == null || target.animation == null) return "";
		var anim = target.animation.curAnim;
		if (anim == null) return "";
		return anim.name + "|" + anim.curFrame;
	}

	function getFreeSlot():TrailPiece
	{
		for (p in pool) if (!p.inUse) return p;
		return pool[0];
	}

	function syncPiece(piece:TrailPiece):Void
	{
		if (target == null) return;

		if (lastCharName != target.curCharacter)
		{
			lastCharName = target.curCharacter;
			pieceGraphic = null;
			pieceFrames = null;
		}

		if (piece.graphic != target.graphic)
		{
			if (target.graphic != null)
				piece.loadGraphic(target.graphic);
			else
				piece.pixels = null;
		}

		if (piece.frames != target.frames)
			piece.frames = target.frames;

		piece.animation.copyFrom(target.animation);
		if (target.animation.curAnim != null)
		{
			var anim = target.animation.curAnim;
			piece.animation.play(anim.name, true, false, anim.curFrame);
			piece.animation.pause();
		}
		else if (target.animation.getByName(target.animation.name) != null)
		{
			piece.animation.play(target.animation.name, true, false, target.animation.frameIndex);
			piece.animation.pause();
		}

		if (target.frame != null)
			piece.frame = target.frame;

		piece.setPosition(target.drawX(), target.drawY()); // Ronda 139: incluye globalOffset (Codename/VC)
		piece.scale.set(target.scale.x, target.scale.y);
		piece.angle = target.angle;
		piece.flipX = target.flipX;
		piece.flipY = target.flipY;
		piece.antialiasing = target.antialiasing;
		piece.color = target.color;
		piece.cameras = target.cameras;
		// Ronda 141: mismo shader que el personaje (colorswap / perspectiva de modcharts) -> la copia se transforma igual
		piece.shader = target.shader;
		piece.scrollFactor.set(target.scrollFactor.x, target.scrollFactor.y);
		piece.updateHitbox();
		piece.offset.set(target.offset.x, target.offset.y);
		piece.origin.set(target.origin.x, target.origin.y);
	}

	function spawnPiece():Void
	{
		if (target == null || !target.visible || target.alpha < 0.01) return;
		var piece = getFreeSlot();
		piece.inUse = true;
		syncPiece(piece);

		piece.visible = true;
		piece.alpha = alpha;
		FlxTween.cancelTweensOf(piece);
		FlxTween.tween(piece, {alpha: 0}, life, {
			ease: FlxEase.quadOut,
			onComplete: function(_) { piece.resetPiece(); }
		});
	}

	public function update(elapsed:Float):Void
	{
		if (!enabled || target == null || !target.visible) return;
		if (immediateRequest)
		{
			immediateRequest = false;
			spawnPiece();
			return;
		}

		if (timeBased)
		{
			// Trail denso por tiempo fijo, independiente de la cadencia de la
			// animación del sprite — así el trail no queda "atado" a los 24fps
			// típicos de la animación y se percibe mucho más fluido.
			timer += elapsed;
			if (timer < delay) return;
			timer = 0;
			spawnPiece();
			return;
		}

		var key = getFrameKey();
		if (key == "" || key == lastFrameKey) return;
		lastFrameKey = key;
		timer += elapsed;
		if (timer < delay) return;
		timer = 0;
		spawnPiece();
	}

	public function clear():Void
	{
		for (p in pool) p.resetPiece();
		lastFrameKey = "";
		timer = 0;
		immediateRequest = false;
	}

	public function setEnabled(v:Bool):Void
	{
		enabled = v;
		if (!v) clear();
	}

	public function destroy():Void
	{
		for (p in pool) p.destroy();
		pool = [];
		target = null;
		container = null;
		pieceGraphic = null;
		pieceFrames = null;
	}
}
