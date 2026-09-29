package chimera.codename;

import flixel.FlxG;
import flixel.sound.FlxSound;
import flixel.input.keyboard.FlxKey;
import chimera.backend.Highscore;
import chimera.backend.Mods;
import chimera.backend.ModContext;
import chimera.backend.Paths;
import chimera.backend.Song;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/** Ronda 88: funkin.backend.chart.Chart (lo que usan los menús de mods). */
class CnChart
{
    /** meta.json de songs/<nombre>/ (mod activo + content/) con los defaults de Codename. */
    public static function loadChartMeta(songName:String, ?difficulty:String = "normal", ?fromMods:Bool = true):Dynamic
    {
        var meta:Dynamic = null;
        var folder = Song.formatToSongPath(songName);
        var rel = Song.codenameSongRel(folder, null);
        if (rel == null) rel = Song.codenameSongRel(Paths.formatToSongPath(songName), null);
        if (rel != null)
        {
            var p = Paths.modFolderPath(rel + "meta.json");
            if (p != null && FileSystem.exists(p))
                try { meta = chimera.backend.CoolUtil.parseJsonLenient(File.getContent(p)); } catch (e:Dynamic) {}
        }
        if (meta == null) meta = {};
        if (meta.name == null) meta.name = songName;
        if (meta.displayName == null) meta.displayName = meta.name;
        if (meta.icon == null) meta.icon = "face";
        if (meta.bpm == null) meta.bpm = 100;
        if (meta.beatsPerMeasure == null) meta.beatsPerMeasure = 4;
        if (meta.stepsPerBeat == null) meta.stepsPerBeat = 4;
        if (meta.needsVoices == null) meta.needsVoices = true;
        if (meta.coopAllowed == null) meta.coopAllowed = false;
        if (meta.opponentModeAllowed == null) meta.opponentModeAllowed = false;
        var diffs:Array<String> = Song.getCodenameDifficulties(Song.formatToSongPath(Std.string(meta.name)), null);
        if (diffs == null) diffs = ["normal"];
        var declared:Array<Dynamic> = meta.difficulties;
        if (declared == null || declared.length == 0) meta.difficulties = diffs;
        if (meta.color != null && Std.isOfType(meta.color, String))
        {
            var hex = Std.string(meta.color).replace("#", "");
            var v = Std.parseInt("0x" + hex);
            meta.parsedColor = v != null ? (0xFF000000 | v) : 0xFFFFFFFF;
        }
        else if (meta.parsedColor == null) meta.parsedColor = 0xFFFFFFFF;
        return meta;
    }
}

/** Ronda 88: funkin.savedata.FunkinSave (puntajes -> Highscore de Chimera). */
class CnFunkinSave
{
    public static function getSongHighscore(name:String, diff:String, ?changes:Dynamic):Dynamic
    {
        var d = chimera.backend.CoolUtil.difficultyToInt(diff);
        var fmt = Song.formatToSongPath(name);
        return {score: Highscore.getScore(fmt, d), accuracy: Highscore.getRating(fmt, d), misses: 0, hits: {}, date: null};
    }
    public static function save():Void {}
}

/** Ronda 88: funkin.backend.utils.AudioAnalyzer (nivel 0..1 por ventana de tiempo, aproximado). */
class CnAudioAnalyzer
{
    var sound:FlxSound;
    var frame:Int = -1;
    var spectrum:Array<Float> = [];
    var baseTime:Float = 0;

    public function new(sound:FlxSound, ?byteSize:Int) this.sound = sound;

    public function analyze(startTime:Float, endTime:Float, ?outOfRange:Float = 0):Float
    {
        var f = FlxG.game.ticks;
        if (f != frame || spectrum.length == 0)
        {
            frame = f;
            try { spectrum = chimera.backend.AudioAnalyzer.getRealSpectrum(sound); } catch (e:Dynamic) { spectrum = []; }
            baseTime = startTime;
        }
        if (spectrum.length == 0) return 0;
        var idx = Std.int(Math.abs(startTime - baseTime) / 10) % spectrum.length;
        var v = spectrum[idx];
        return Math.isNaN(v) ? 0 : v;
    }

    public function getLevels(?startTime:Float, ?endTime:Float, ?barCount:Int):Array<Float> return spectrum;
}

/** Ronda 88: controles de MusicBeatState de Codename (campos escribibles, se recalculan cada frame). */
class CnControls
{
    public var UP:Bool = false; public var DOWN:Bool = false; public var LEFT:Bool = false; public var RIGHT:Bool = false;
    public var UP_P:Bool = false; public var DOWN_P:Bool = false; public var LEFT_P:Bool = false; public var RIGHT_P:Bool = false;
    public var UP_R:Bool = false; public var DOWN_R:Bool = false; public var LEFT_R:Bool = false; public var RIGHT_R:Bool = false;
    public var ACCEPT:Bool = false; public var BACK:Bool = false; public var PAUSE:Bool = false; public var RESET:Bool = false;
    public var SWITCHMOD:Bool = false; public var CHEAT:Bool = false;

    public function new() {}

    public function refresh():Void
    {
        var k = FlxG.keys;
        UP = k.anyPressed([FlxKey.W, FlxKey.UP]); DOWN = k.anyPressed([FlxKey.S, FlxKey.DOWN]); LEFT = k.anyPressed([FlxKey.A, FlxKey.LEFT]); RIGHT = k.anyPressed([FlxKey.D, FlxKey.RIGHT]);
        UP_P = k.anyJustPressed([FlxKey.W, FlxKey.UP]); DOWN_P = k.anyJustPressed([FlxKey.S, FlxKey.DOWN]); LEFT_P = k.anyJustPressed([FlxKey.A, FlxKey.LEFT]); RIGHT_P = k.anyJustPressed([FlxKey.D, FlxKey.RIGHT]);
        UP_R = k.anyJustReleased([FlxKey.W, FlxKey.UP]); DOWN_R = k.anyJustReleased([FlxKey.S, FlxKey.DOWN]); LEFT_R = k.anyJustReleased([FlxKey.A, FlxKey.LEFT]); RIGHT_R = k.anyJustReleased([FlxKey.D, FlxKey.RIGHT]);
        ACCEPT = k.anyJustPressed([FlxKey.ENTER, FlxKey.SPACE]);
        BACK = k.anyJustPressed([FlxKey.ESCAPE, FlxKey.BACKSPACE]);
        PAUSE = k.anyJustPressed([FlxKey.ENTER, FlxKey.ESCAPE]);
        RESET = k.justPressed.R;
        SWITCHMOD = k.justPressed.TAB;
        var pad = FlxG.gamepads.firstActive;
        if (pad != null)
        {
            UP_P = UP_P || pad.justPressed.DPAD_UP; DOWN_P = DOWN_P || pad.justPressed.DPAD_DOWN;
            LEFT_P = LEFT_P || pad.justPressed.DPAD_LEFT; RIGHT_P = RIGHT_P || pad.justPressed.DPAD_RIGHT;
            ACCEPT = ACCEPT || pad.justPressed.A; BACK = BACK || pad.justPressed.B;
        }
    }
}

/** Ronda 88: una librería content/<pack> (Codename AssetsLibrary) para Paths.assetsTree.libraries. */
class CnLibrary
{
    public var root:String;
    public function new(root:String) this.root = root;

    function file(key:String):String
    {
        var k = key;
        if (k.startsWith("assets/")) k = k.substr(7);
        var p = Mods.getModsFolder() + root + "/" + k;
        return FileSystem.exists(p) ? p : null;
    }
    public function exists(key:String, ?type:Dynamic):Bool return file(key) != null;
    public function getText(key:String):String { var f = file(key); return f != null ? File.getContent(f) : null; }
    public function getPath(key:String):String return file(key);
}

/** Ronda 88: Paths.assetsTree de Codename (lista de librerías: mod + content/ en orden). */
class CnAssetsTree
{
    public static var instance(get, never):CnAssetsTree;
    static var _inst:CnAssetsTree;
    static function get_instance():CnAssetsTree { if (_inst == null) _inst = new CnAssetsTree(); return _inst; }

    public var libraries(get, never):Array<CnLibrary>;
    function get_libraries():Array<CnLibrary>
    {
        var mod = ModContext.activeModDir;
        if (mod == null) mod = Mods.currentModDirectory;
        if (mod == null || mod.length == 0) return [];
        return [for (r in [mod].concat(Mods.getContentLayers(mod))) new CnLibrary(r)];
    }

    public function new() {}
    public function getSpecificPath(key:String):String return CnStatics.CnAssets.toFile(key);
    public function addLibrary(lib:Dynamic):Dynamic return lib;
    public function removeLibrary(lib:Dynamic):Dynamic return lib;
}

/** Ronda 88: voiid.Leaderboards (build propio de Voiid Chronicles, online): sin servidor en Chimera. */
class CnLeaderboards
{
    public static function getLeaderboard(song:String, diff:String, speed:Dynamic, ?opponent:Dynamic, ?callback:Dynamic):Void
    {
        if (callback != null && Reflect.isFunction(callback)) try Reflect.callMethod(null, callback, [""]) catch (e:Dynamic) {}
    }
    public static function parseLeaderboardString(str:String):Array<Dynamic> return [];
    public static function submitScore(?a:Dynamic, ?b:Dynamic, ?c:Dynamic, ?d:Dynamic, ?e:Dynamic):Void {}
}
