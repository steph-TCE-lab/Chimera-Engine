package chimera.scripts;

import flixel.FlxG;
import chimera.backend.ClientPrefs;
import chimera.backend.Paths;
import chimera.states.PlayState;
import chimera.scripts.VideoShims.HxvlcVideoSprite;

/**
 * Funciones Lua de video de PlusEngine/P-Slice (psychlua/LuaVideo.hx) sobre HxvlcVideoSprite (hxCodec 3).
 * El video queda en PlayState.variables con su tag, en camHUD; al terminar llama onVideoFinished(tag) y se destruye.
 */
class LuaVideoApi
{
	static var _videos:Map<String, HxvlcVideoSprite> = new Map();
	static var _volumes:Map<String, Float> = new Map();
	static var _fronts:Map<String, Bool> = new Map();

	public static function register(set:(String, Dynamic)->Void, callerId:Void->String):Void
	{
		set("precacheLuaVideoSprite", function(tag:String, path:String, ?x:Dynamic, ?y:Dynamic, ?volumeOrFront:Dynamic, ?front:Dynamic) {
			try
			{
				if (tag == null || StringTools.trim(tag) == '' || path == null || StringTools.trim(path) == '')
				{
					trace('[LuaVideo] precacheLuaVideoSprite: tag y path no pueden estar vacíos');
					return;
				}
				var opt = parseArgs(volumeOrFront, front);
				removeNow(tag);
				create(tag, path, num(x), num(y), opt.volume, opt.front, callerId(), false);
			}
			catch (e:Dynamic) { trace('[LuaVideo] precacheLuaVideoSprite("$tag"): $e'); }
		});
		set("playLuaVideoSprite", function(tag:String, ?path:String, ?x:Dynamic, ?y:Dynamic, ?volumeOrFront:Dynamic, ?front:Dynamic) {
			try
			{
				if (tag == null || StringTools.trim(tag) == '') { trace('[LuaVideo] playLuaVideoSprite: tag vacío'); return; }
				var opt = parseArgs(volumeOrFront, front);
				var existing = _videos.get(tag);
				if (existing != null)
				{
					var playFront = _fronts.exists(tag) ? _fronts.get(tag) : opt.front;
					if (path != null && StringTools.trim(path) != '')
					{
						_volumes.set(tag, opt.volume);
						_fronts.set(tag, opt.front);
						existing.x = num(x);
						existing.y = num(y);
						playFront = opt.front;
					}
					playStored(tag, existing, playFront);
					return;
				}
				if (path == null || StringTools.trim(path) == '') { trace('[LuaVideo] playLuaVideoSprite: path vacío'); return; }
				create(tag, path, num(x), num(y), opt.volume, opt.front, callerId(), true);
			}
			catch (e:Dynamic) { trace('[LuaVideo] playLuaVideoSprite("$tag"): $e'); }
		});
		set("pauseLuaVideo", function(tag:String) { var v = get(tag); if (v != null) v.pause(); });
		set("resumeLuaVideo", function(tag:String) { var v = get(tag); if (v != null) v.resume(); });
		set("removeLuaVideo", function(tag:String) { removeNow(tag); });
		set("forceRemoveLuaVideo", function(tag:String) { removeNow(tag); });
		set("luaVideoExists", function(tag:String):Bool { return _videos.exists(tag); });
		set("isLuaVideoPlaying", function(tag:String):Bool {
			#if (desktop && hxCodec)
			var v = get(tag);
			return v != null && v.bitmap != null && v.bitmap.isPlaying;
			#else
			return false;
			#end
		});
		set("setLuaVideoVolume", function(tag:String, volume:Dynamic) {
			var v = get(tag);
			if (v == null) return;
			var vol = clampVolume(num(volume, 1));
			_volumes.set(tag, vol);
			v.volumeMult = vol;
		});
		set("getLuaVideoVolume", function(tag:String):Float {
			return _volumes.exists(tag) ? _volumes.get(tag) : 0;
		});
		set("getLuaVideoDuration", function(tag:String):Float {
			#if (desktop && hxCodec)
			var v = get(tag);
			if (v != null && v.bitmap != null) try { return v.bitmap.length / 1000.0; } catch (e:Dynamic) {}
			#end
			return 0;
		});
		set("getLuaVideoTime", function(tag:String):Float {
			#if (desktop && hxCodec)
			var v = get(tag);
			if (v != null && v.bitmap != null) try { return v.bitmap.time / 1000.0; } catch (e:Dynamic) {}
			#end
			return 0;
		});
	}

	/** Llamar al destruir PlayState: los sprites se destruyen con el estado, acá solo se limpian las tablas. */
	public static function reset():Void
	{
		_videos = new Map();
		_volumes = new Map();
		_fronts = new Map();
	}

	static function create(tag:String, path:String, x:Float, y:Float, volume:Float, front:Bool, ownerId:String, autoPlay:Bool):Void
	{
		var ps = PlayState.instance;
		if (ps == null) return;
		var resolved = Paths.video(path);
		if (resolved == null || resolved.length == 0)
		{
			trace('[LuaVideo] no se encontró el video "$path"');
			return;
		}
		var spr = new HxvlcVideoSprite(x, y);
		spr.visible = autoPlay;
		spr.antialiasing = ClientPrefs.globalAntialiasing;
		if (ps.camHUD != null) spr.cameras = [ps.camHUD];
		spr.volumeMult = volume;
		#if (desktop && hxCodec)
		if (spr.bitmap != null)
		{
			spr.bitmap.onTextureSetup.add(function() { spr.updateHitbox(); spr.x = x; spr.y = y; });
			spr.bitmap.onEndReached.add(function() {
				// el Video no se puede liberar dentro de su propio evento: se difiere un frame
				FlxG.signals.postUpdate.addOnce(function() {
					if (ownerId != null && chimera.scripts.HScriptManager.instance != null)
						try { chimera.scripts.HScriptManager.instance.call(ownerId, "onVideoFinished", [tag]); } catch (e:Dynamic) {}
					if (_videos.get(tag) == spr) removeNow(tag);
				});
			});
		}
		#end
		var opts = [':drop-late-frames', ':skip-frames'];
		if (volume <= 0) opts.push(':no-audio');
		spr.load(resolved, opts);
		_videos.set(tag, spr);
		_volumes.set(tag, volume);
		_fronts.set(tag, front);
		ps.variables.set(tag, spr);
		if (autoPlay) playStored(tag, spr, front);
	}

	static function playStored(tag:String, spr:HxvlcVideoSprite, front:Bool):Void
	{
		var ps = PlayState.instance;
		if (ps == null || spr == null) return;
		spr.visible = true;
		if (ps.members.indexOf(spr) == -1)
		{
			if (front) ps.add(spr);
			else
			{
				// PlusEngine: detrás del grupo de personajes más bajo
				var pos = -1;
				for (g in [ps.gfGroup, ps.dadGroup, ps.boyfriendGroup])
				{
					if (g == null) continue;
					var gi = ps.members.indexOf(g);
					if (gi != -1 && (pos == -1 || gi < pos)) pos = gi;
				}
				if (pos != -1) ps.insert(pos, spr); else ps.add(spr);
			}
		}
		spr.play();
	}

	static function removeNow(tag:String):Void
	{
		var spr = _videos.get(tag);
		_videos.remove(tag);
		_volumes.remove(tag);
		_fronts.remove(tag);
		if (spr == null) return;
		var ps = PlayState.instance;
		if (ps != null)
		{
			if (ps.variables.get(tag) == spr) ps.variables.remove(tag);
			if (ps.members.indexOf(spr) != -1) ps.remove(spr, true);
		}
		try { spr.stop(); } catch (e:Dynamic) {}
		spr.destroy();
	}

	static function get(tag:String):HxvlcVideoSprite
	{
		var v = _videos.get(tag);
		if (v == null) trace('[LuaVideo] el video "$tag" no existe');
		return v;
	}

	static function parseArgs(volumeOrFront:Dynamic, front:Dynamic):{volume:Float, front:Bool}
	{
		var vol:Float = 1;
		var fr:Bool = (front == true);
		if (Std.isOfType(volumeOrFront, Bool)) fr = (volumeOrFront == true);
		else if (volumeOrFront != null)
		{
			vol = Std.parseFloat(Std.string(volumeOrFront));
			if (Math.isNaN(vol)) vol = 1;
		}
		return {volume: clampVolume(vol), front: fr};
	}

	static inline function clampVolume(v:Float):Float return v < 0 ? 0 : (v > 1 ? 1 : v);

	static function num(v:Dynamic, def:Float = 0):Float
	{
		if (v == null) return def;
		var f = Std.parseFloat(Std.string(v));
		return Math.isNaN(f) ? def : f;
	}
}
