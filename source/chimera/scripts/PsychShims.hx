package chimera.scripts;

import chimera.backend.Paths;
import chimera.backend.WeekData;
import chimera.backend.Highscore;
import chimera.backend.CoolUtil;
import chimera.states.PlayState;
import flixel.FlxBasic;
import flixel.FlxG;
import flixel.FlxSprite;
import sys.FileSystem;
import sys.io.File;

/**
 * Ronda 160: clases de Psych 1.0 que Chimera no tiene con la misma forma. Se entregan a scripts
 * (import backend.WeekData / animate.FlxAnimate / sys.FileSystem ...) desde HScriptManager.resolveClassSafe.
 * Lo que no esté acá cae a la clase real de Chimera (CustomInterp.classFallbacks).
 * Caso real: "Base Game 0.4.0 (Result Screen)" (results_substate.hx, FNF Voyage Musclé V1).
 */

/** Marcador que devuelve Paths.getTextureAtlas: la carpeta del atlas se carga al asignarlo a .frames de un PsychAnimate. */
@:keep
class PsychAtlasToken
{
	public var key:String;
	public function new(key:String) this.key = key;
	public function toString():String return 'PsychAtlasToken($key)';
}

/** animate.FlxAnimate (flixel-animate de Psych 1.0) sobre flxanimate 4.0.0. */
@:keep
class PsychAnimate extends flxanimate.FlxAnimate
{
	public var library(get, never):Dynamic;
	var _psychLib:Dynamic = null;
	var _hooked:Bool = false;

	public function new(x:Float = 0, y:Float = 0, ?path:String)
	{
		super(x, y);
		if (path != null) loadPsychAtlas(path);
		_hookComplete();
	}

	/** key relativo a images/ (como Paths.getTextureAtlas de Psych). */
	public function loadPsychAtlas(key:String):Bool
	{
		var dir = PsychAnimate.resolveAtlasDir(key);
		if (dir == null) { trace('[PsychAnimate] atlas no encontrado: images/$key'); return false; }
		var built = HScriptManager._buildAnimateFramesSys(dir);
		if (built == null) return false;
		loadSeparateAtlas(built.anim, built.frames);
		_psychLib = null;
		_hookComplete();
		return true;
	}

	public static function resolveAtlasDir(key:String):String
	{
		if (key == null) return null;
		for (c in [Paths.modFolderPath('images/$key'), 'assets/images/$key', 'assets/shared/images/$key'])
			if (c != null && FileSystem.exists(c + '/Animation.json')) return c;
		return null;
	}

	// flixel-animate: FlxAnimateController hereda de FlxAnimationController -> animation.finishCallback(name) se dispara al terminar. flxanimate 4.0.0 solo tiene anim.onComplete (sin nombre).
	function _hookComplete():Void
	{
		if (_hooked || anim == null) return;
		_hooked = true;
		anim.onComplete.add(function() {
			var name = _curAnimName();
			try { if (animation != null && animation.finishCallback != null) animation.finishCallback(name); }
			catch (e:Dynamic) { trace('[PsychAnimate] finishCallback: $e'); }
		});
	}

	@:access(flxanimate.animate.FlxAnim)
	function _curAnimName():String
	{
		try
		{
			for (k in anim.animsMap.keys())
				if (anim.animsMap.get(k).instance == anim.curInstance) return k;
		}
		catch (e:Dynamic) {}
		return "";
	}

	function get_library():Dynamic
	{
		if (_psychLib != null) return _psychLib;
		var self = this;
		_psychLib = {
			getSymbol: function(name:String):Dynamic {
				var s:flxanimate.animate.FlxSymbol = (self.anim != null && self.anim.symbolDictionary != null) ? self.anim.symbolDictionary.get(name) : null;
				if (s == null) return null;
				return {name: name, timeline: {frameCount: s.timeline.totalFrames}};
			},
			existsSymbol: function(name:String):Bool
				return self.anim != null && self.anim.symbolDictionary != null && self.anim.symbolDictionary.exists(name)
		};
		return _psychLib;
	}
}

/** animate.FlxAnimateFrames: solo fromAnimate(path) -> token para .frames. */
@:keep
class PsychAnimateFrames
{
	public static function fromAnimate(path:String, ?a:Dynamic, ?b:Dynamic):PsychAtlasToken
	{
		if (path == null) return null;
		var key = path;
		for (pre in ['assets/shared/images/', 'assets/images/', 'images/'])
		{
			var i = key.indexOf(pre);
			if (i != -1) { key = key.substr(i + pre.length); break; }
		}
		return new PsychAtlasToken(key);
	}
}

/** backend.WeekData de Psych 1.0: weeksList = nombres de archivo, getCurrentWeek/getWeekFileName. */
@:keep
class PsychWeekData
{
	public static var weeksList(get, never):Array<String>;
	static function get_weeksList():Array<String>
		return [for (i in 0...WeekData.storyWeeksList.length) WeekData.getWeekKey(WeekData.storyWeeksList[i], i)];

	public static function getCurrentWeek():Dynamic
		return WeekData.getStoryWeek(PlayState.storyWeek);

	public static function getWeekFileName():String
		return WeekData.getWeekKey(WeekData.getStoryWeek(PlayState.storyWeek), PlayState.storyWeek);
}

/** backend.Highscore de Psych 1.0: getWeekScore -> Int, saveScore(song, score, diff, rating). */
@:keep
class PsychHighscore
{
	public static function getWeekScore(week:String, diff:Int = 0):Int
	{
		var s = Highscore.getWeekScore(week, diff);
		return s != null ? s.score : 0;
	}

	public static function saveScore(song:String, score:Int = 0, ?diff:Int = 0, ?rating:Float = -1):Void
		Highscore.saveSongScore(song, score, diff, rating < 0 ? 0 : rating);
}

/** backend.Difficulty de Psych 1.0. */
@:keep
class PsychDifficulty
{
	public static function getString(?num:Null<Int> = null, ?canTranslate:Bool = true):String
		return CoolUtil.difficultyDisplayName(num == null ? PlayState.storyDifficulty : num);

	public static function getFilePath(?num:Null<Int> = null):String
		return CoolUtil.getDifficultyFilePath(num == null ? PlayState.storyDifficulty : num);
}

/**
 * sys.FileSystem / sys.io.File de Psych (HScript los expone con #if sys). Chimera los bloquea por seguridad;
 * esto da la parte de LECTURA restringida a la carpeta del juego (sin rutas absolutas ajenas ni "..").
 * Escrituras: no-op con aviso.
 */
@:keep
class PsychFileSystem
{
	public static function safe(path:String):String
	{
		if (path == null) return null;
		var p = StringTools.replace(path, "\\", "/");
		if (p.indexOf("..") != -1) return null;
		var cwd = StringTools.replace(Sys.getCwd(), "\\", "/");
		if (p.length > 1 && (p.charAt(0) == "/" || p.charAt(1) == ":"))
		{
			if (!StringTools.startsWith(p.toLowerCase(), cwd.toLowerCase())) return null;
		}
		return p;
	}
	public static function exists(path:String):Bool { var p = safe(path); return p != null && FileSystem.exists(p); }
	public static function isDirectory(path:String):Bool { var p = safe(path); return p != null && FileSystem.exists(p) && FileSystem.isDirectory(p); }
	public static function readDirectory(path:String):Array<String> { var p = safe(path); return (p != null && FileSystem.exists(p) && FileSystem.isDirectory(p)) ? FileSystem.readDirectory(p) : []; }
	public static function fullPath(path:String):String { var p = safe(path); return p != null ? FileSystem.fullPath(p) : null; }
	public static function absolutePath(path:String):String { var p = safe(path); return p != null ? FileSystem.absolutePath(p) : null; }
	public static function createDirectory(path:String):Void _denied("FileSystem.createDirectory", path);
	public static function deleteFile(path:String):Void _denied("FileSystem.deleteFile", path);
	public static function deleteDirectory(path:String):Void _denied("FileSystem.deleteDirectory", path);
	public static function rename(path:String, newPath:String):Void _denied("FileSystem.rename", path);
	static var _warned:Map<String, Bool> = new Map();
	public static function _denied(fn:String, path:String):Void
	{
		if (_warned.exists(fn)) return;
		_warned.set(fn, true);
		trace('[PsychFileSystem] $fn("$path") ignorado: los scripts solo pueden leer archivos');
	}
}

@:keep
class PsychFile
{
	public static function getContent(path:String):String
	{
		var p = PsychFileSystem.safe(path);
		return (p != null && FileSystem.exists(p) && !FileSystem.isDirectory(p)) ? File.getContent(p) : null;
	}
	public static function getBytes(path:String):haxe.io.Bytes
	{
		var p = PsychFileSystem.safe(path);
		return (p != null && FileSystem.exists(p) && !FileSystem.isDirectory(p)) ? File.getBytes(p) : null;
	}
	public static function saveContent(path:String, content:String):Void PsychFileSystem._denied("File.saveContent", path);
	public static function saveBytes(path:String, bytes:Dynamic):Void PsychFileSystem._denied("File.saveBytes", path);
	public static function append(path:String, ?binary:Bool):Dynamic { PsychFileSystem._denied("File.append", path); return null; }
	public static function write(path:String, ?binary:Bool):Dynamic { PsychFileSystem._denied("File.write", path); return null; }
	public static function copy(src:String, dst:String):Void PsychFileSystem._denied("File.copy", src);
}

/**
 * game.noteGroup / game.uiGroup de Psych 1.0. Chimera no agrupa el HUD: este proxy aplica visible/alpha
 * a los objetos equivalentes y add/insert/remove al PlayState con camHUD.
 */
@:keep
class PsychHudGroupProxy
{
	public var kind:String;
	public var visible(get, set):Bool;
	public var alpha(get, set):Float;
	public var members(get, never):Array<FlxBasic>;
	var _alpha:Float = 1;
	var _visible:Bool = true;

	public function new(kind:String) this.kind = kind;

	function get_members():Array<FlxBasic>
	{
		var ps = PlayState.instance;
		if (ps == null) return [];
		var out:Array<FlxBasic> = [];
		function push(o:FlxBasic):Void { if (o != null) out.push(o); }
		if (kind == "note")
		{
			push(ps.strumLineNotes); push(ps.notes); push(ps.grpNoteSplashes);
		}
		else
		{
			push(ps.healthBarBG); push(ps.healthBar); push(ps.iconP1); push(ps.iconP2);
			push(ps.scoreTxt); push(ps.timeBar); push(ps.timeTxt); push(ps.botplayTxt);
		}
		return out;
	}
	function get_visible():Bool return _visible;
	function set_visible(v:Bool):Bool
	{
		_visible = v;
		for (m in members) m.visible = v;
		return v;
	}
	function get_alpha():Float return _alpha;
	function set_alpha(v:Float):Float
	{
		_alpha = v;
		for (m in members) try { Reflect.setProperty(m, "alpha", v); } catch (e:Dynamic) {}
		return v;
	}
	/** game.remove(game.uiGroup): se oculta (no se destruye: el motor sigue usando esos objetos). */
	public function detach():Void set_visible(false);
	public function add(obj:FlxBasic):FlxBasic
	{
		var ps = PlayState.instance;
		if (ps == null || obj == null) return obj;
		obj.cameras = [ps.camHUD];
		return ps.add(obj);
	}
	public function insert(pos:Int, obj:FlxBasic):FlxBasic
	{
		var ps = PlayState.instance;
		if (ps == null || obj == null) return obj;
		obj.cameras = [ps.camHUD];
		return ps.insert(pos, obj);
	}
	public function remove(obj:FlxBasic, ?splice:Bool = false):FlxBasic
	{
		var ps = PlayState.instance;
		return (ps == null || obj == null) ? obj : ps.remove(obj, splice);
	}
	public function forEach(fn:Dynamic, ?recurse:Bool = false):Void
		for (m in members) fn(m);
}

/**
 * game.controls de Psych (MusicBeatState.controls): ACCEPT/BACK/PAUSE/RESET = justPressed,
 * UI_X/NOTE_X = pressed, sufijo _P = justPressed, _R = justReleased. Resuelto desde CustomInterp.get.
 */
@:keep
class PsychControlsProxy
{
	public static var instance(get, never):PsychControlsProxy;
	static var _inst:PsychControlsProxy = null;
	static function get_instance():PsychControlsProxy { if (_inst == null) _inst = new PsychControlsProxy(); return _inst; }
	function new() {}

	public function field(f:String):Dynamic
	{
		var c = chimera.backend.Controls.getInstance();
		switch (f)
		{
			case "justPressed": return function(a:String):Bool return c.justPressed(Std.string(a).toLowerCase());
			case "pressed": return function(a:String):Bool return c.pressed(Std.string(a).toLowerCase());
			case "justReleased": return function(a:String):Bool return c.justReleased(Std.string(a).toLowerCase());
			case "ACCEPT" | "BACK" | "PAUSE" | "RESET": return c.justPressed(f.toLowerCase());
		}
		var mode = 0;
		var name = f;
		if (StringTools.endsWith(f, "_P")) { mode = 1; name = f.substr(0, f.length - 2); }
		else if (StringTools.endsWith(f, "_R")) { mode = 2; name = f.substr(0, f.length - 2); }
		var action = name.toLowerCase();
		if (!StringTools.startsWith(action, "ui_") && !StringTools.startsWith(action, "note_")) return false;
		return switch (mode) { case 1: c.justPressed(action); case 2: c.justReleased(action); default: c.pressed(action); };
	}
}
