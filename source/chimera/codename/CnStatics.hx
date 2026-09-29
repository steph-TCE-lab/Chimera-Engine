package chimera.codename;

import flixel.FlxG;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.math.FlxMath;
import flixel.tweens.FlxEase;
import chimera.backend.ClientPrefs;
import chimera.backend.Conductor;
import chimera.backend.Mods;
import chimera.backend.ModContext;
import chimera.backend.Paths;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/** Ronda 88: funkin.game.PlayState (estáticos) para scripts de Codename. */
class CnPlayState
{
    public static var SONG:Dynamic = null;
    public static var coopMode:Bool = false;
    public static var opponentMode:Bool = false;
    public static var chartingMode:Bool = false;
    public static var instance(get, never):Dynamic;
    static function get_instance():Dynamic return CnGame.current;
    public static var difficulty(get, never):String;
    static function get_difficulty():String return chimera.states.PlayState.difficultyName;
    public static var isStoryMode(get, never):Bool;
    static function get_isStoryMode():Bool return chimera.states.PlayState.isStoryMode;
    public static var storyPlaylist(get, never):Array<String>;
    static function get_storyPlaylist():Array<String> return chimera.states.PlayState.storyPlaylist;

    /** Chart original de Codename (meta + strumLines + events) para PlayState.SONG. */
    public static function buildSong(folder:String, diff:String):Dynamic
    {
        var rel = chimera.backend.Song.codenameSongRel(folder, null);
        if (rel == null) return null;
        var meta:Dynamic = {};
        var chart:Dynamic = {};
        try
        {
            var mp = Paths.modFolderPath(rel + "meta.json");
            if (mp != null && FileSystem.exists(mp)) meta = chimera.backend.CoolUtil.parseJsonLenient(File.getContent(mp));
            var cd = Paths.modFolderPath(rel + "charts");
            if (cd != null && FileSystem.exists(cd))
                for (f in FileSystem.readDirectory(cd))
                    if (f.toLowerCase() == (diff + ".json").toLowerCase())
                        chart = chimera.backend.CoolUtil.parseJsonLenient(File.getContent(cd + "/" + f));
        }
        catch (e:Dynamic) { trace('[CnPlayState] Error leyendo chart Codename: $e'); }
        if (meta == null) meta = {};
        if (chart == null) chart = {};
        if (meta.name == null) meta.name = chimera.states.PlayState.SONG != null ? chimera.states.PlayState.SONG.song : folder;
        Reflect.setField(chart, "meta", meta);
        if (chart.strumLines == null) chart.strumLines = [];
        if (chart.events == null) chart.events = [];
        chart.events = chimera.backend.Song.mergeCodenameEventsFile(folder, chart.events);
        if (chart.noteTypes == null) chart.noteTypes = [];
        return chart;
    }
}

/** Ronda 88: funkin.options.Options. Lo que no esté acá cae a ClientPrefs (CustomInterp.classFallbacks). */
class CnOptions
{
    public static var gameplayShaders(get, never):Bool;
    static function get_gameplayShaders():Bool return ClientPrefs.shadersEnabled;
    public static var downscroll(get, never):Bool;
    static function get_downscroll():Bool return ClientPrefs.downScroll;
    public static var ghostTapping(get, never):Bool;
    static function get_ghostTapping():Bool return ClientPrefs.ghostTapping;
    public static var antialiasing(get, never):Bool;
    static function get_antialiasing():Bool return ClientPrefs.globalAntialiasing;
    public static var flashingMenu(get, never):Bool;
    static function get_flashingMenu():Bool return ClientPrefs.gameplaySettings.get("flashingLights") != false;
    public static var lowMemoryMode(get, never):Bool;
    static function get_lowMemoryMode():Bool return ClientPrefs.lowQuality;
    public static var camZoomOnBeat(get, never):Bool;
    static function get_camZoomOnBeat():Bool return ClientPrefs.cameraZoomOnBeat;
    public static var songOffset(get, never):Float;
    static function get_songOffset():Float return ClientPrefs.noteOffset;
    public static var framerate(get, never):Int;
    static function get_framerate():Int return ClientPrefs.framerate;
    public static var botplay(get, never):Bool;
    static function get_botplay():Bool return chimera.states.PlayState.botplayMode;
    public static var devMode:Bool = false;
    public static var freeplayLastSong:String = null;
    public static var freeplayLastDifficulty:String = "normal";
    public static var betaUpdates:Bool = false;
    public static var autoPause:Bool = true;
    public static var colorHealthBar:Bool = true;
    public static var splashesEnabled:Bool = true;
    public static var streamedMusic:Bool = true;
    public static var streamedVocals:Bool = false;
    public static function save():Void ClientPrefs.saveSettings();
    public static function load():Void {}
}

/** Ronda 88: funkin.backend.scripting.Script (estáticos). */
class CnScript
{
    public static var staticVariables:Map<String, Dynamic> = new Map();
}

/** Ronda 88: funkin.backend.system.Conductor. Lo demás cae a chimera Conductor. */
class CnConductor
{
    public static var curStepFloat(get, never):Float;
    static function get_curStepFloat():Float return Conductor.getStepFromTime(Conductor.songPosition);
    public static var curBeatFloat(get, never):Float;
    static function get_curBeatFloat():Float return Conductor.getStepFromTime(Conductor.songPosition) / 4;
    public static var curStep(get, never):Int;
    static function get_curStep():Int return Math.floor(Conductor.getStepFromTime(Conductor.songPosition));
    public static var curBeat(get, never):Int;
    static function get_curBeat():Int return Math.floor(Conductor.getStepFromTime(Conductor.songPosition) / 4);
    public static var curMeasure(get, never):Int;
    static function get_curMeasure():Int return Math.floor(Conductor.getStepFromTime(Conductor.songPosition) / 16);
    // Ronda 128: (get, set) -- Codename permite asignar Conductor.songPosition (VC liu.hx onPostStartCountdown).
    public static var songPosition(get, set):Float;
    static function get_songPosition():Float return Conductor.songPosition;
    static function set_songPosition(v:Float):Float return Conductor.songPosition = v;
    public static var bpm(get, never):Float;
    static function get_bpm():Float return Conductor.bpm;
    public static var crochet(get, never):Float;
    static function get_crochet():Float return Conductor.crochet;
    public static var stepCrochet(get, never):Float;
    static function get_stepCrochet():Float return Conductor.stepCrochet;
    public static var stepsPerBeat:Int = 4;
    public static var beatsPerMeasure:Int = 4;
    public static function getTimeForStep(step:Float):Float return Conductor.getTimeFromStep(step);
    public static function changeBPM(bpm:Float, ?beatsPerMeasure:Dynamic, ?stepsPerBeat:Dynamic):Void Conductor.changeBPM(bpm);
    public static function getStepForTime(time:Float):Float return Conductor.getStepFromTime(time);
    public static function getTimeForBeat(beat:Float):Float return Conductor.getTimeFromStep(beat * 4);
    public static function getBeatForTime(time:Float):Float return Conductor.getStepFromTime(time) / 4;
}

/** Ronda 88: funkin.backend.utils.CoolUtil (lo que usan los mods). Lo demás cae a chimera CoolUtil. */
class CnCoolUtil
{
    static var _eases:Map<String, Float->Float> = null;

    public static function flxeaseFromString(mainEase:String, ?suffix:String = ""):Float->Float
    {
        if (_eases == null)
        {
            _eases = new Map();
            for (f in Type.getClassFields(FlxEase))
            {
                var fn:Dynamic = Reflect.field(FlxEase, f);
                if (Reflect.isFunction(fn)) _eases.set(f.toLowerCase(), cast fn);
            }
        }
        var key = ((mainEase != null ? mainEase : "") + (suffix != null ? suffix : "")).trim().toLowerCase();
        var e = _eases.get(key);
        if (e == null && mainEase != null) e = _eases.get(mainEase.trim().toLowerCase() + "inout");
        return e != null ? e : FlxEase.linear;
    }

    public static function fpsRatio(ratio:Float):Float
        return 1 - Math.pow(1 - ratio, FlxG.elapsed * 60);
    public static function getFPSRatio(ratio:Float):Float return fpsRatio(ratio);
    public static function fpsLerp(v1:Float, v2:Float, ratio:Float):Float
        return FlxMath.lerp(v1, v2, fpsRatio(ratio));
    public static function getDefault<T>(v:Null<T>, defaultValue:T):T return v != null ? v : defaultValue;
    public static function maxInt(a:Int, b:Int):Int return a > b ? a : b;
    public static function minInt(a:Int, b:Int):Int return a < b ? a : b;
    public static function bound(v:Float, min:Float, max:Float):Float return Math.max(min, Math.min(max, v));
    public static function parseJson(text:String):Dynamic return chimera.backend.CoolUtil.parseJsonLenient(text);
    public static function playMenuSong(?fadeIn:Bool = false):Void
    {
        if (FlxG.sound.music == null || !FlxG.sound.music.playing)
            try { FlxG.sound.playMusic(Paths.music("freakyMenu"), fadeIn ? 0 : 0.7); } catch (e:Dynamic) {}
    }
    public static function coolTextFile(path:String):Array<String> return chimera.backend.CoolUtil.coolTextFile(CnAssets.toFile(path));
}

/**
 * Ronda 88: openfl/lime Assets + funkin.backend.assets.Paths con claves "assets/..." de Codename,
 * resueltas contra el mod activo y sus librerías content/.
 */
class CnAssets
{
    /** "assets/images/x.png" -> ruta real del mod (o null). */
    public static function toFile(key:String):String
    {
        if (key == null) return null;
        var k = key;
        var colon = k.indexOf(":");
        if (colon > 0 && colon < 10) k = k.substr(colon + 1);
        if (k.startsWith("assets/")) k = k.substr(7);
        if (FileSystem.exists(key)) return key;
        var p = Paths.modFolderPath(k);
        if (p != null && FileSystem.exists(p)) return p;
        var a = "assets/" + k;
        if (FileSystem.exists(a)) return a;
        return null;
    }

    public static function exists(key:String, ?type:Dynamic):Bool return toFile(key) != null;

    public static function getText(key:String):String
    {
        var f = toFile(key);
        if (f == null) return null;
        try { return File.getContent(f); } catch (e:Dynamic) { return null; }
    }

    public static function getBytes(key:String):haxe.io.Bytes
    {
        var f = toFile(key);
        return f == null ? null : File.getBytes(f);
    }

    public static function list(?type:Dynamic):Array<String> return [];
}

/** Ronda 88: funkin.backend.assets.Paths de Codename (claves de asset). */
class CnPaths
{
    public static var assetsTree(get, never):Dynamic;
    static function get_assetsTree():Dynamic return CnMenuSupport.CnAssetsTree.instance;

    public static function getPath(file:String, ?library:String):String return "assets/" + file;
    public static function xml(key:String, ?library:String):String return 'assets/data/$key.xml';
    public static function json(key:String, ?library:String):String return 'assets/data/$key.json';
    public static function txt(key:String, ?library:String):String return 'assets/data/$key.txt';
    public static function ini(key:String, ?library:String):String return 'assets/data/$key.ini';
    public static function fragShader(key:String, ?library:String):String return 'assets/shaders/$key.frag';
    public static function vertShader(key:String, ?library:String):String return 'assets/shaders/$key.vert';
    public static function script(key:String, ?library:String):String return 'assets/$key.hx';
    public static function font(key:String):String
    {
        var f = CnAssets.toFile('assets/fonts/$key');
        return f != null ? f : 'assets/fonts/$key';
    }
    public static function image(key:String, ?library:String, ?checkForAtlas:Bool, ?ext:String):FlxGraphic return Paths.image(key);
    public static function getSparrowAtlas(key:String, ?library:String):FlxAtlasFrames return Paths.getSparrowAtlas(key);
    public static function getFrames(key:String, ?assetsPath:Bool, ?library:String):FlxAtlasFrames
    {
        if (key == null) return null;
        var k = key;
        if (k.startsWith("assets/images/")) k = k.substr(14);
        if (k.endsWith(".png")) k = k.substr(0, k.length - 4);
        return Paths.getSparrowAtlas(k);
    }
    public static function sound(key:String, ?library:String):Dynamic return Paths.sound(key);
    public static function music(key:String, ?library:String):Dynamic return Paths.music(key);
    public static function video(key:String, ?ext:String = "mp4"):String
    {
        var f = CnAssets.toFile('assets/videos/$key.$ext');
        return f != null ? f : 'assets/videos/$key.$ext';
    }

    /** Carpetas dentro de <folder> en el mod activo y sus content/. */
    public static function getFolderDirectories(folder:String, ?addPath:Bool = false, ?source:Dynamic):Array<String>
    {
        var out:Array<String> = [];
        for (root in roots())
        {
            var d = Mods.getModsFolder() + root + "/" + folder;
            if (!d.endsWith("/")) d += "/";
            if (!FileSystem.exists(d) || !FileSystem.isDirectory(d)) continue;
            for (e in FileSystem.readDirectory(d))
                if (FileSystem.isDirectory(d + e))
                {
                    var v = addPath ? folder + (folder.endsWith("/") ? "" : "/") + e : e;
                    if (!out.contains(v)) out.push(v);
                }
        }
        return out;
    }

    /** Archivos dentro de <folder> en el mod activo y sus content/. */
    public static function getFolderContent(folder:String, ?addPath:Bool = false, ?source:Dynamic, ?noExtension:Bool = false):Array<String>
    {
        var out:Array<String> = [];
        for (root in roots())
        {
            var d = Mods.getModsFolder() + root + "/" + folder;
            if (!d.endsWith("/")) d += "/";
            if (!FileSystem.exists(d) || !FileSystem.isDirectory(d)) continue;
            for (e in FileSystem.readDirectory(d))
                if (!FileSystem.isDirectory(d + e))
                {
                    var name = noExtension && e.lastIndexOf(".") > 0 ? e.substr(0, e.lastIndexOf(".")) : e;
                    var v = addPath ? folder + (folder.endsWith("/") ? "" : "/") + name : name;
                    if (!out.contains(v)) out.push(v);
                }
        }
        return out;
    }

    public static function roots():Array<String>
    {
        var mod = ModContext.activeModDir;
        if (mod == null) mod = Mods.currentModDirectory;
        if (mod == null || mod.length == 0) return [];
        return [mod].concat(Mods.getContentLayers(mod));
    }
}
