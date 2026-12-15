package chimera.backend;

import flixel.FlxG;
import flixel.graphics.FlxGraphic;
import openfl.display.BitmapData;
import openfl.media.Sound;
import sys.io.File;
import sys.FileSystem;

class CacheManager
{
	private static var bitmapCache:Map<String, FlxGraphic> = new Map();
	private static var soundCache:Map<String, Sound> = new Map();
	private static var trackedBitmaps:Array<String> = [];
	private static var trackedSounds:Array<String> = [];
	private static var persistentBitmaps:Array<String> = [];

	// Segunda capa de caché (como FunkinCache de Codename): moveToSecondLayer antes de cargar, cacheBitmap/cacheSound
	// recuperan de ella sin leer disco, y clearSecondLayer libera lo que no se reutilizó.
	private static var bitmapCache2:Map<String, FlxGraphic> = new Map();
	private static var soundCache2:Map<String, Sound> = new Map();

	public static var memoryLimit:Int = 512;

	public static function moveToSecondLayer():Void
	{
		bitmapCache2 = bitmapCache;
		soundCache2 = soundCache;
		bitmapCache = new Map();
		soundCache = new Map();
	}

	public static function clearSecondLayer():Void
	{
		for (key in bitmapCache2.keys())
		{
			var graphic = bitmapCache2.get(key);
			if (graphic != null)
			{
				graphic.persist = false;
				graphic.destroyOnNoUse = true;
				if (graphic.bitmap != null) graphic.bitmap.dispose();
				FlxG.bitmap.remove(graphic);
			}
		}
		for (key in soundCache2.keys())
		{
			var snd = soundCache2.get(key);
			if (snd != null) snd.close();
		}
		bitmapCache2 = new Map();
		soundCache2 = new Map();
		runGC();
	}

	public static function cacheBitmap(key:String, ?bitmap:BitmapData):FlxGraphic
	{
		if (bitmapCache.exists(key)) return bitmapCache.get(key);

		if (bitmapCache2.exists(key))
		{
			var recovered = bitmapCache2.get(key);
			bitmapCache2.remove(key);
			bitmapCache.set(key, recovered);
			if (!trackedBitmaps.contains(key)) trackedBitmaps.push(key);
			return recovered;
		}

		if (bitmap == null)
		{
			var path = key;
			if (!FileSystem.exists(path))
				path = Paths.modsImages(key);
			if (path == null || !FileSystem.exists(path))
				path = Paths.getPreloadPath('images/$key.png');
			if (path == null || !FileSystem.exists(path))
				return null;
			bitmap = BitmapData.fromFile(path);
		}
		if (bitmap == null) return null;

		var graphic = FlxGraphic.fromBitmapData(bitmap, false, key);
		graphic.persist = true;
		bitmapCache.set(key, graphic);
		trackedBitmaps.push(key);
		return graphic;
	}

	public static function getBitmapData(key:String):FlxGraphic
	{
		return bitmapCache.get(key);
	}

	public static function cacheSound(key:String):Sound
	{
		if (soundCache.exists(key)) return soundCache.get(key);

		if (soundCache2.exists(key))
		{
			var recovered = soundCache2.get(key);
			soundCache2.remove(key);
			soundCache.set(key, recovered);
			if (!trackedSounds.contains(key)) trackedSounds.push(key);
			return recovered;
		}

		var path:String = null;
		if (FileSystem.exists(key)) path = key;
		if (path == null) path = Paths.modsSounds(key);
		if (path == null || !FileSystem.exists(path))
			path = Paths.getPreloadPath('sounds/$key.' + Paths.SOUND_EXT);
		if (path == null || !FileSystem.exists(path))
			path = Paths.getPreloadPath('music/$key.' + Paths.SOUND_EXT);
		if (path == null || !FileSystem.exists(path))
		{
			var alias = Paths.legacySoundAlias(key);
			return alias != null ? cacheSound(alias) : null;
		}

		var sound = AudioEQ.loadSound(path);
		soundCache.set(key, sound);
		trackedSounds.push(key);
		return sound;
	}

	public static function invalidateSounds():Void
	{
		// Los canales activos conservan su Sound; las próximas cargas deben usar el EQ actual.
		soundCache = new Map();
		soundCache2 = new Map();
		trackedSounds = [];
	}

	public static function getSound(key:String):Sound
	{
		return soundCache.get(key);
	}

	public static function setPersistent(key:String, persist:Bool = true):Void
	{
		if (persist && !persistentBitmaps.contains(key))
			persistentBitmaps.push(key);
		else if (!persist)
			persistentBitmaps.remove(key);
	}

	public static function clearUnused():Void
	{
		for (key in bitmapCache.keys())
			if (!persistentBitmaps.contains(key))
				removeBitmap(key);
		for (key in soundCache.keys())
			removeSound(key);
		runGC();
	}

	public static function clearAll():Void
	{
		for (key in bitmapCache.keys()) removeBitmap(key);
		for (key in soundCache.keys()) removeSound(key);
		trackedBitmaps = [];
		trackedSounds = [];
		runGC();
	}

	public static function removeBitmap(key:String):Void
	{
		var graphic = bitmapCache.get(key);
		if (graphic != null)
		{
			graphic.persist = false;
			graphic.destroyOnNoUse = true;
			if (graphic.bitmap != null) graphic.bitmap.dispose();
			FlxG.bitmap.remove(graphic);
			bitmapCache.remove(key);
			trackedBitmaps.remove(key);
		}
	}

	public static function removeSound(key:String):Void
	{
		var snd = soundCache.get(key);
		if (snd != null) snd.close();
		soundCache.remove(key);
		trackedSounds.remove(key);
	}

	public static function runGC():Void
	{
		#if cpp
		cpp.vm.Gc.run(true);
		cpp.vm.Gc.compact();
		#end
	}

	public static function getMemoryUsage():Float
	{
		#if cpp
		return cpp.vm.Gc.memInfo(1) / 1024 / 1024;
		#else
		return 0;
		#end
	}

	public static function getCachedBitmapCount():Int
	{
		var c = 0;
		for (k in bitmapCache.keys()) c++;
		return c;
	}

	public static function getCachedSoundCount():Int
	{
		var c = 0;
		for (k in soundCache.keys()) c++;
		return c;
	}
}