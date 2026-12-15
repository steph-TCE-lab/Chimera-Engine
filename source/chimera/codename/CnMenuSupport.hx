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

/** funkin.backend.system.Controls.Control de Codename, disponible en runtime para imports de HScript. */
enum CnControl
{
    UP;
    LEFT;
    RIGHT;
    DOWN;
    NOTE_UP;
    NOTE_LEFT;
    NOTE_RIGHT;
    NOTE_DOWN;
    RESET;
    ACCEPT;
    BACK;
    PAUSE;
    CHANGE_MODE;
    SWITCHMOD;
    DEV_ACCESS;
    DEV_CONSOLE;
    DEV_RELOAD;
}

class CnChart
{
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

class CnFunkinSave
{
    public static function getSongHighscore(name:String, diff:String, ?changes:Dynamic):Dynamic
    {
        var d = chimera.backend.CoolUtil.difficultyToInt(diff);
        var fmt = Song.formatToSongPath(name);
        return {score: Highscore.getScore(fmt, d), accuracy: Highscore.getRating(fmt, d), misses: 0, hits: {}, date: null};
    }
    public static function save():Void
    {
        chimera.backend.ClientPrefs.saveSettings();
        Highscore.flush();
    }
}

/** funkin.backend.utils.AudioAnalyzer de Codename (nivel 0..1 por ventana de tiempo, aproximado). */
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

/** Controles de MusicBeatState de Codename (campos escribibles, se recalculan cada frame). */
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

    public function listFiles(?folder:String = ""):Array<String>
    {
        var base = Mods.getModsFolder() + root + "/";
        var relative = folder == null ? "" : folder.replace("\\", "/");
        if (relative.startsWith("assets/")) relative = relative.substr(7);
        while (relative.startsWith("/")) relative = relative.substr(1);
        var start = base + relative;
        if (relative.length > 0 && !relative.endsWith("/")) start += "/";
        if (!FileSystem.exists(start) || !FileSystem.isDirectory(start)) return [];
        var out:Array<String> = [];
        function walk(dir:String):Void
        {
            for (entry in FileSystem.readDirectory(dir))
            {
                var path = dir + entry;
                if (FileSystem.isDirectory(path)) walk(path + "/");
                else
                {
                    var rel = path.substr(base.length).replace("\\", "/");
                    out.push("assets/" + rel);
                }
            }
        }
        try { walk(start); } catch (e:Dynamic) { trace('[CnLibrary] listFiles ${root}: $e'); }
        return out;
    }
}

/** Adaptador de ModsFolder de Codename para las capas de contenido del mod activo. */
class CnModsFolder
{
    public static var currentModFolder(get, set):String;
    static function get_currentModFolder():String return ModContext.activeModDir != null ? ModContext.activeModDir : Mods.currentModDirectory;
    static function set_currentModFolder(v:String):String { ModContext.setActive(v); return v; }
    public static var modsPath(get, never):String;
    static function get_modsPath():String return Mods.getModsFolder();
    public static function loadModLib(path:String, force:Bool = false, ?modName:String):CnLibrary
    {
        var root = modName;
        if (root == null || root.length == 0)
        {
            var base = Mods.getModsFolder();
            root = path != null && path.startsWith(base) ? path.substr(base.length) : path;
        }
        return root != null ? new CnLibrary(root) : null;
    }
}

class CnPlayerSettings
{
    static var _player1:Dynamic = null;
    static var _player2:Dynamic = null;
    public static var player1(get, never):Dynamic;
    public static var player2(get, never):Dynamic;
    static function get_player1():Dynamic { if (_player1 == null) _player1 = {controls: chimera.backend.Controls.getInstance()}; return _player1; }
    static function get_player2():Dynamic { if (_player2 == null) _player2 = {controls: chimera.backend.Controls.getInstance()}; return _player2; }
}

class CnDiscordUtil
{
    public static var currentID(get, set):String;
    static function get_currentID():String return chimera.backend.DiscordClient.clientID;
    static function set_currentID(v:String):String { chimera.backend.DiscordClient.changeClientID(v); return v; }
    public static function changePresence(details:String, ?state:String, ?smallImageKey:String):Void
        chimera.backend.DiscordClient.setCodenamePresence(details, state, smallImageKey);

    public static function changePresenceSince(details:String, ?state:String, ?smallImageKey:String, ?time:Float):Void
        chimera.backend.DiscordClient.setCodenamePresence(details, state, smallImageKey, time != null ? time : Date.now().getTime());

    public static function changeSongPresence(details:String, state:String, ?audio:Dynamic, ?smallImageKey:String):Void
    {
        var start:Null<Float> = null;
        var end:Null<Float> = null;
        if (audio != null)
        {
            try
            {
                if (Reflect.getProperty(audio, "playing") == true)
                {
                    var length:Float = Reflect.getProperty(audio, "length");
                    var position:Float = Reflect.getProperty(audio, "time");
                    if (length > position)
                    {
                        var now = Date.now().getTime();
                        start = now;
                        end = now + (length - position);
                    }
                }
            }
            catch (e:Dynamic) {}
        }
        chimera.backend.DiscordClient.setCodenamePresence(details, state, smallImageKey, start, end);
    }
}

class CnWindowUtils
{
    public static var winTitle(get, set):String;
    static function get_winTitle():String
    {
        try { return lime.app.Application.current.window.title; } catch (e:Dynamic) { return ""; }
    }
    static function set_winTitle(v:String):String
    {
        try { lime.app.Application.current.window.title = v; } catch (e:Dynamic) {}
        return v;
    }
}

/** Paths.assetsTree de Codename (lista de librerías: mod + content/ en orden). */
class CnAssetsTree
{
    public static var instance(get, never):CnAssetsTree;
    static var _inst:CnAssetsTree;
    static function get_instance():CnAssetsTree { if (_inst == null) _inst = new CnAssetsTree(); return _inst; }
    var addedLibraries:Array<CnLibrary> = [];

    public var libraries(get, never):Array<CnLibrary>;
    function get_libraries():Array<CnLibrary>
    {
        var mod = ModContext.activeModDir;
        if (mod == null) mod = Mods.currentModDirectory;
        var roots = mod != null && mod.length > 0 ? [mod].concat(Mods.getContentLayers(mod)) : [];
        var out = addedLibraries.copy();
        for (root in roots)
            if (!Lambda.exists(out, function(lib) return lib != null && lib.root == root)) out.push(new CnLibrary(root));
        return out;
    }

    public function new() {}
    public function getSpecificPath(key:String):String return CnStatics.CnAssets.toFile(key);

    public function addLibrary(value:Dynamic):Dynamic
    {
        if (!Std.isOfType(value, CnLibrary)) return value;
        var library:CnLibrary = cast value;
        addedLibraries.remove(library);
        for (existing in addedLibraries.copy()) if (existing != null && existing.root == library.root) addedLibraries.remove(existing);
        addedLibraries.unshift(library);
        return library;
    }

    public function removeLibrary(value:Dynamic):Dynamic
    {
        if (value == null) return value;
        var root:String = null;
        if (Std.isOfType(value, CnLibrary)) root = (cast value : CnLibrary).root;
        for (library in addedLibraries.copy())
            if (library == value || (root != null && library.root == root)) addedLibraries.remove(library);
        return value;
    }

    public function list(?type:Dynamic):Array<String>
    {
        var requested = type != null ? Std.string(type).toLowerCase() : "";
        var out:Array<String> = [];
        var seen:Map<String, Bool> = new Map();
        for (library in libraries)
        {
            if (library == null) continue;
            for (path in library.listFiles())
            {
                var key = path.toLowerCase();
                if (seen.exists(key)) continue;
                seen.set(key, true);
                var ext = haxe.io.Path.extension(path).toLowerCase();
                var matches = requested.length == 0 || switch (requested)
                {
                    case "image": ["png", "jpg", "jpeg", "gif", "webp", "astc"].contains(ext);
                    case "sound": ["ogg", "wav", "mp3", "flac"].contains(ext);
                    case "music": ["ogg", "wav", "mp3", "flac"].contains(ext);
                    case "font": ["ttf", "otf"].contains(ext);
                    case "text": ["txt", "json", "xml", "hx", "hscript", "hxs", "ini"].contains(ext);
                    case "binary": !["png", "jpg", "jpeg", "gif", "webp", "astc", "ogg", "wav", "mp3", "flac", "ttf", "otf", "txt", "json", "xml", "hx", "hscript", "hxs", "ini"].contains(ext);
                    default: true;
                };
                if (matches) out.push(path);
            }
        }
        return out;
    }
}

/** voiid.Leaderboards (build propio de Voiid Chronicles, online): stub, sin servidor en Chimera. */
class CnLeaderboards
{
    public static function getLeaderboard(song:String, diff:String, speed:Dynamic, ?opponent:Dynamic, ?callback:Dynamic):Void
    {
        if (callback != null && Reflect.isFunction(callback)) try Reflect.callMethod(null, callback, ["noScores"]) catch (e:Dynamic) {}
    }
    public static function parseLeaderboardString(str:String):Dynamic return {scores: []};
    public static function submitScore(?a:Dynamic, ?b:Dynamic, ?c:Dynamic, ?d:Dynamic, ?e:Dynamic):Void {}
}
