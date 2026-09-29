package chimera.codename;

import flixel.FlxSprite;
import flixel.math.FlxPoint;
import flixel.addons.effects.FlxSkewedSprite;

/**
 * Ronda 161: funkin.backend.FunkinSprite de Codename (extiende FlxAnimate -> FlxSkewedSprite). Antes se mapeaba a
 * FlxSprite: sin "skew" -> v2echos.hx (VC, ecos de Wiik3Punch/Wiik4Sword) lanzaba al poner skew en el 2º/3er eco
 * seguido y el eco se perdía; FunkinSprite.copyFrom (wiik3punching makeTrail) no existía.
 * Subconjunto usado por mods: offsets por animación, playAnim/hasAnim/getAnimName/isAnimFinished, copyFrom.
 */
@:keep
class CnFunkinSprite extends FlxSkewedSprite
{
	public var animOffsets:Map<String, FlxPoint> = new Map();
	public var zoomFactor:Float = 1;
	public var angleFactor:Float = 1;

	public function new(?X:Float = 0, ?Y:Float = 0, ?SimpleGraphic:Dynamic)
	{
		super(X, Y, SimpleGraphic);
	}

	public static function copyFrom(source:FlxSprite):CnFunkinSprite
	{
		var spr = new CnFunkinSprite();
		if (source == null) return spr;
		spr.setPosition(source.x, source.y);
		spr.frames = source.frames;
		try { spr.animation.copyFrom(source.animation); } catch (e:Dynamic) {}
		if (source.animation != null && source.animation.curAnim != null)
			try { spr.animation.play(source.animation.curAnim.name, true, source.animation.curAnim.reversed, source.animation.curAnim.curFrame); spr.animation.pause(); } catch (e:Dynamic) {}
		spr.visible = source.visible;
		spr.alpha = source.alpha;
		spr.antialiasing = source.antialiasing;
		spr.scale.set(source.scale.x, source.scale.y);
		spr.scrollFactor.set(source.scrollFactor.x, source.scrollFactor.y);
		// Chimera guarda el offset de la animación actual en "offset" (Character.playAnim)
		spr.offset.set(source.offset.x, source.offset.y);
		spr.origin.set(source.origin.x, source.origin.y);
		spr.flipX = source.flipX;
		spr.flipY = source.flipY;
		spr.angle = source.angle;
		if (Std.isOfType(source, CnFunkinSprite))
		{
			var c:CnFunkinSprite = cast source;
			spr.skew.set(c.skew.x, c.skew.y);
			for (k => p in c.animOffsets) spr.addOffset(k, p.x, p.y);
			spr.zoomFactor = c.zoomFactor;
			spr.angleFactor = c.angleFactor;
		}
		return spr;
	}

	public function loadSprite(path:String, Unique:Bool = false, ?Key:String):CnFunkinSprite
	{
		var atlas = chimera.backend.Paths.getSparrowAtlas(path);
		if (atlas != null) frames = atlas;
		else loadGraphic(chimera.backend.Paths.image(path), false, 0, 0, Unique, Key);
		return this;
	}

	public function addOffset(name:String, x:Float = 0, y:Float = 0):Void
	{
		var p = animOffsets.get(name);
		if (p == null) animOffsets.set(name, FlxPoint.get(x, y)); else p.set(x, y);
	}

	public function playAnim(AnimName:String, ?Force:Null<Bool>, ?Context:Dynamic, Reversed:Bool = false, Frame:Int = 0):Void
	{
		if (AnimName == null || animation.getByName(AnimName) == null) return;
		animation.play(AnimName, Force == true, Reversed, Frame);
		var p = animOffsets.get(AnimName);
		if (p != null) offset.set(p.x, p.y);
	}

	public function addAnim(name:String, prefix:String, frameRate:Float = 24, ?looped:Bool, ?forced:Bool, ?indices:Array<Int>, x:Float = 0, y:Float = 0, ?animType:Dynamic, ?animateAtlasLabel:Bool):Void
	{
		var loop = looped == true;
		if (indices != null && indices.length > 0) animation.addByIndices(name, prefix, indices, "", frameRate, loop);
		else animation.addByPrefix(name, prefix, frameRate, loop);
		addOffset(name, x, y);
	}

	public function removeAnim(name:String):Void animation.remove(name);
	public function hasAnim(name:String):Bool return name != null && animation.getByName(name) != null;
	public function hasAnimation(name:String):Bool return hasAnim(name);
	public function getAnimName():String return animation.curAnim != null ? animation.curAnim.name : null;
	public function isAnimFinished():Bool return animation.curAnim != null ? animation.curAnim.finished : true;
	public function isAnimAtEnd():Bool return animation.curAnim != null ? animation.curAnim.curFrame >= animation.curAnim.numFrames - 1 : true;
	public function isAnimReversed():Bool return animation.curAnim != null && animation.curAnim.reversed;
	public function stopAnim():Void animation.stop();
	public function stopAnimation():Void animation.stop();
	public function removeAnimation(name:String):Void animation.remove(name);
	public function getNameList():Array<String> return animation.getNameList();
	public function getAnimOffset(name:String):FlxPoint return animOffsets.get(name);
	public function beatHit(curBeat:Int):Void {}
	public function stepHit(curStep:Int):Void {}
	public function measureHit(curMeasure:Int):Void {}

	override public function destroy():Void
	{
		for (p in animOffsets) p.put();
		animOffsets = null;
		super.destroy();
	}
}
