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

	// CRÍTICO: caché de segunda capa real — confirmado contra Codename
	// Engine (FunkinCache.hx real: "moveToSecondLayer"/
	// "clearSecondLayer") como optimización significativa: evita
	// recargar del disco assets reales compartidos entre transiciones
	// de State consecutivas. Ciclo real de 3 pasos: (1) moveToSecondLayer
	// ANTES de cargar el nuevo contenido (ej. antes de resetSong()/
	// loadAndSwitch real), (2) cacheBitmap/cacheSound real recuperan
	// automáticamente de la segunda capa si el nuevo contenido pide lo
	// mismo (sin recargar de disco), (3) clearSecondLayer real DESPUÉS
	// de que el nuevo contenido ya cargó todo lo que necesitaba, libera
	// de verdad lo que sobró (nunca más se usó).
	private static var bitmapCache2:Map<String, FlxGraphic> = new Map();
	private static var soundCache2:Map<String, Sound> = new Map();

	public static var memoryLimit:Int = 512;

	/**
	 * Mueve toda la caché real actual a la segunda capa — llamar ANTES
	 * de empezar a cargar contenido nuevo (ej. antes de
	 * LoadingState.loadAndSwitch real) para dar oportunidad real de
	 * reutilizar assets compartidos sin recargar del disco.
	 */
	public static function moveToSecondLayer():Void
	{
		bitmapCache2 = bitmapCache;
		soundCache2 = soundCache;
		bitmapCache = new Map();
		soundCache = new Map();
	}

	/**
	 * Libera de verdad todo lo que quedó en la segunda capa real (no
	 * fue reutilizado por el contenido nuevo) — llamar DESPUÉS de que
	 * el nuevo contenido ya terminó de cargar todo lo que necesitaba.
	 */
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

		// CRÍTICO: recuperación real de la segunda capa — si este
		// asset real ya estaba cargado (del State anterior) y el
		// nuevo contenido lo vuelve a pedir, se reutiliza SIN
		// recargar del disco ni recrear la textura real.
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

		// Misma recuperación real de segunda capa que cacheBitmap.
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
			return null;

		var sound = AudioEQ.loadSound(path);
		soundCache.set(key, sound);
		trackedSounds.push(key);
		return sound;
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