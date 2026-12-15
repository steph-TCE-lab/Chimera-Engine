package chimera.objects;

import chimera.backend.Paths;
import chimera.backend.ClientPrefs;
import flixel.FlxSprite;
using StringTools;

class BGSprite extends FlxSprite
{
	var danceLeft:Bool  = false;
	var danceEvery:Int  = 1;
	var beatCount:Int   = 0;

	public function new(image:String, x:Float = 0, y:Float = 0,
		scrollX:Float = 1, scrollY:Float = 1,
		?animsToPrefixLoop:Array<String>)
	{
		super(x, y);
		antialiasing = ClientPrefs.globalAntialiasing;
		scrollFactor.set(scrollX, scrollY);

		if (image == null || image.length == 0)
		{
			makeGraphic(1, 1, 0x00000000);
			active = false;
			return;
		}

		var atlas = Paths.getSparrowAtlas(image);
		if (atlas != null)
		{
			frames = atlas;

			if (animsToPrefixLoop != null)
			{
				for (anim in animsToPrefixLoop)
					animation.addByPrefix(anim, anim, 24, true);

				if (animsToPrefixLoop.length > 0 && animation.getByName(animsToPrefixLoop[0]) != null)
					animation.play(animsToPrefixLoop[0]);
			}
			else
			{
				var guesses = ["idle", "Idle", "anim", "bg", "dance"];
				var played  = false;
				for (g in guesses)
				{
					animation.addByPrefix(g, g, 24, true);
					if (animation.getByName(g) != null && !played)
					{
						animation.play(g);
						played = true;
					}
				}
				if (!played) active = false;
			}
		}
		else
		{
			var graphic = Paths.image(image);
			if (graphic != null)
				loadGraphic(graphic);
			else
			{
				makeGraphic(1, 1, 0x00000000);
				active = false;
			}
		}
	}

	public function dance(beatNum:Int = 0, everyBeats:Int = 1):Void
	{
		danceEvery = everyBeats > 0 ? everyBeats : 1;
		beatCount  = beatNum;

		if (beatCount % danceEvery != 0) return;

		if (animation.getByName("danceLeft") != null && animation.getByName("danceRight") != null)
		{
			danceLeft = !danceLeft;
			animation.play(danceLeft ? "danceLeft" : "danceRight");
		}
		else if (animation.getByName("idle") != null)
		{
			animation.play("idle");
		}
	}

	public function playAnim(name:String, force:Bool = false):Void
	{
		if (animation.getByName(name) != null)
		{
			animation.play(name, force);
			return;
		}
		var realMatch = findRegisteredAnimNormalized(name);
		if (realMatch != null) animation.play(realMatch, force);
	}

	public function addAnimByPrefix(name:String, prefix:String, fps:Int = 24, loop:Bool = false):Void
	{
		if (animation.getByName(name) != null) return;
		var realPrefix = resolveActualPrefix(prefix);
		if (!chimera.objects.Character.addByPrefixSorted(this, name, realPrefix != null ? realPrefix : prefix, fps, loop))
			animation.addByPrefix(name, realPrefix != null ? realPrefix : prefix, fps, loop);
	}

	public function addAnimByIndices(name:String, prefix:String, indices:Array<Int>, fps:Int = 24, loop:Bool = false):Void
	{
		if (animation.getByName(name) != null) return;
		var realPrefix = resolveActualPrefix(prefix);
		animation.addByIndices(name, realPrefix != null ? realPrefix : prefix, indices, "", fps, loop);
	}

	static function normalizeAnimNameForMatch(name:String):String
	{
		if (name == null) return "";
		return name.toLowerCase().split(" ").join("").split("-").join("").split("_").join("");
	}

	function findRegisteredAnimNormalized(animName:String):String
	{
		var target = normalizeAnimNameForMatch(animName);
		if (target.length == 0) return null;
		var names = animation.getNameList();
		if (names == null) return null;
		for (n in names)
			if (normalizeAnimNameForMatch(n) == target) return n;
		return null;
	}

	function resolveActualPrefix(prefix:String):String
	{
		if (frames == null || frames.frames == null) return null;
		var lp = prefix.toLowerCase();
		for (f in frames.frames)
		{
			if (f.name == null) continue;
			var lname = f.name.toLowerCase();
			if (StringTools.startsWith(lname, lp))
				return f.name.substr(0, prefix.length);
		}
		var normalizedPrefix = normalizeAnimNameForMatch(prefix);
		if (normalizedPrefix.length == 0) return null;
		for (f in frames.frames)
		{
			if (f.name == null) continue;
			var normalizedFrameStart = normalizeAnimNameForMatch(f.name.substr(0, Std.int(Math.min(f.name.length, prefix.length + 10))));
			if (StringTools.startsWith(normalizedFrameStart, normalizedPrefix))
			{
				var realChars = 0;
				var cutAt = 0;
				for (i in 0...f.name.length)
				{
					var ch = f.name.charAt(i);
					if (ch != " " && ch != "-" && ch != "_") realChars++;
					cutAt = i + 1;
					if (realChars >= normalizedPrefix.length) break;
				}
				return f.name.substr(0, cutAt);
			}
		}
		return null;
	}
}
