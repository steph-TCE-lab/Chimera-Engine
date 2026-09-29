package chimera.codename;

import flixel.FlxG;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.sound.FlxSound;
import flixel.text.FlxText;
import chimera.backend.AudioManager;
import chimera.backend.ClientPrefs;
import chimera.backend.Conductor;
import chimera.objects.Character;
import chimera.objects.Note;
import chimera.objects.StrumNote;
import chimera.states.PlayState;

/**
 * Ronda 88: "this" de los scripts de Codename durante el gameplay. Expone los nombres de PlayState de Codename
 * (strumLines, cpuStrums, scrollSpeed, downscroll, inst, vocals, events, scripts...) mapeados a Chimera; todo
 * lo que no esté acá lo resuelve CustomInterp contra PlayState.instance (camGame, boyfriend, add, insert...).
 */
class CnGame
{
    public static var current:CnGame = null;

    public var ps:PlayState;
    public var pack:CnScriptPack;
    public var strumLines:FlxTypedGroup<CnStrumLine> = new FlxTypedGroup<CnStrumLine>();
    /** Eventos de Codename {name, time, params} ordenados de mayor a menor tiempo (se consumen con pop()). */
    public var events:Array<Dynamic> = [];
    public var allowGitaroo:Bool = true;
    public var defaultHudZoom:Float = 1;
    public var camZoomingInterval:Int = 4;
    public var camZoomingStrength:Float = 1;
    public var opponentMode:Bool = false;
    public var coopMode:Bool = false;
    public var canPause:Bool = true;
    public var missesTxt:FlxText;
    public var accuracyTxt:FlxText;
    public var strumLineSides:Array<Int> = [];
    /** Ronda 127: countdown de Codename (PlayState.introSprites/introSounds). null en introSprites = tick solo sonido. */
    public var introSprites:Array<String> = [null, "game/ready", "game/set", "game/go"];
    public var introSounds:Array<String> = ["intro3", "intro2", "intro1", "introGo"];

    public function new(ps:PlayState, pack:CnScriptPack, sides:Array<Int>)
    {
        this.ps = ps;
        this.pack = pack;
        current = this;
        strumLineSides = (sides != null && sides.length > 0) ? sides : [1, 0];
        for (i in 0...strumLineSides.length) strumLines.add(new CnStrumLine(i, strumLineSides[i]));
        missesTxt = new FlxText(0, 0, 0, "");
        missesTxt.visible = false;
        accuracyTxt = new FlxText(0, 0, 0, "");
        accuracyTxt.visible = false;
        sync();
    }

    /** Refresca strums y personajes de cada StrumLine con el estado actual del motor. */
    public function sync():Void
    {
        if (ps == null) return;
        for (line in strumLines.members)
        {
            if (line == null) continue;
            switch (line.side)
            {
                case 0:
                    line.syncStrums(ps.playerStrums);
                    line.characters = ps.slotCharacters(0); // Ronda 161: + extras
                case 2:
                    line.syncStrums(ps.opponentStrums);
                    line.characters = ps.slotCharacters(2);
                    line.visible = false;
                default:
                    line.syncStrums(ps.opponentStrums);
                    line.characters = ps.slotCharacters(1);
            }
            if (line.side == 0 && AudioManager.vocalsChannel != null) line.vocals = AudioManager.vocalsChannel;
        }
    }

    public static function strumLineForNote(n:Note):CnStrumLine
    {
        if (current == null || n == null) return null;
        var want = n.mustPress ? 0 : (n.gfNote ? 2 : 1);
        for (l in current.strumLines.members) if (l != null && l.side == want) return l;
        for (l in current.strumLines.members) if (l != null && (l.side == 0) == n.mustPress) return l;
        return null;
    }

    public static function strumForNote(n:Note):StrumNote
    {
        var ps = PlayState.instance;
        if (ps == null || n == null) return null;
        var g = n.mustPress ? ps.playerStrums : ps.opponentStrums;
        return (g != null && n.noteData >= 0 && n.noteData < g.members.length) ? g.members[n.noteData] : null;
    }

    function lineBySide(side:Int):CnStrumLine
    {
        for (l in strumLines.members) if (l != null && l.side == side) return l;
        return null;
    }

    public var playerStrums(get, never):CnStrumLine;
    function get_playerStrums():CnStrumLine { sync(); return lineBySide(0); }
    public var cpuStrums(get, never):CnStrumLine;
    function get_cpuStrums():CnStrumLine { sync(); return lineBySide(1); }

    public var scripts(get, never):CnScriptPack;
    function get_scripts():CnScriptPack return pack;

    public var scrollSpeed(get, set):Float;
    function get_scrollSpeed():Float
    {
        var sp:Null<Float> = PlayState.SONG != null ? PlayState.SONG.speed : 1;
        return (sp != null ? sp : 1) * ps.eventScrollMult;
    }
    function set_scrollSpeed(v:Float):Float
    {
        var sp:Null<Float> = PlayState.SONG != null ? PlayState.SONG.speed : 1;
        if (sp != null && sp > 0) ps.eventScrollMult = v / sp;
        return v;
    }

    public var downscroll(get, never):Bool;
    function get_downscroll():Bool return ClientPrefs.downScroll;

    public var inst(get, never):FlxSound;
    function get_inst():FlxSound return FlxG.sound.music;

    var _dummyVocals:FlxSound;
    public var vocals(get, never):FlxSound;
    function get_vocals():FlxSound
    {
        if (AudioManager.vocalsChannel != null) return AudioManager.vocalsChannel;
        if (_dummyVocals == null) _dummyVocals = new FlxSound();
        return _dummyVocals;
    }

    public var health(get, set):Float;
    function get_health():Float return ps.targetHealth;
    function set_health(v:Float):Float { ps.targetHealth = v; return v; }

    public var misses(get, set):Int;
    function get_misses():Int return ps.songMisses;
    function set_misses(v:Int):Int { ps.songMisses = v; return v; }

    public var accuracy(get, never):Float;
    function get_accuracy():Float return ps.ratingPercent;

    public var curStepFloat(get, never):Float;
    function get_curStepFloat():Float return Conductor.getStepFromTime(Conductor.songPosition);
    public var curBeatFloat(get, never):Float;
    function get_curBeatFloat():Float return Conductor.getStepFromTime(Conductor.songPosition) / 4;
    public var curMeasure(get, never):Int;
    function get_curMeasure():Int return ps.curSection;

    public var curSong(get, never):String;
    function get_curSong():String return PlayState.SONG != null ? PlayState.SONG.song.toLowerCase() : "";

    public var isStoryMode(get, never):Bool;
    function get_isStoryMode():Bool return PlayState.isStoryMode;

    public var difficulty(get, never):String;
    function get_difficulty():String return PlayState.difficultyName;

    public var SONG(get, never):Dynamic;
    function get_SONG():Dynamic return CnStatics.CnPlayState.SONG;

    public var comboGroup(get, never):Dynamic;
    function get_comboGroup():Dynamic return ps;

    public function getStrumlineFromCharacter(c:Character):CnStrumLine
    {
        sync();
        for (l in strumLines.members) if (l != null && l.characters.contains(c)) return l;
        return null;
    }

    public function importScript(path:String):Dynamic return pack.importScript(path);

    // Ronda 161: en Codename los personajes son miembros directos de PlayState; en Chimera viven en
    // boyfriendGroup/dadGroup/gfGroup. Scripts como v2echos (insert(members.indexOf(boyfriend)+1, eco)) o
    // wiik3punching (remove(dad); insert(members.indexOf(boyfriend), dad)) dependen de eso:
    // antes el eco quedaba en el índice 0 (detrás del stage) y dad se agregaba dos veces.
    // members.indexOf(personaje) -> índice de su grupo (CustomInterp.fcall); remove/insert lo sacan del grupo.
    public function remove(obj:flixel.FlxBasic, splice:Bool = false):flixel.FlxBasic
    {
        if (obj != null && Std.isOfType(obj, Character) && detachCharacter(cast obj)) return obj;
        return ps.remove(obj, splice);
    }

    public function insert(pos:Int, obj:flixel.FlxBasic):flixel.FlxBasic
    {
        if (obj == null) return null;
        if (Std.isOfType(obj, Character)) detachCharacter(cast obj);
        if (ps.members.indexOf(obj) != -1) ps.remove(obj, true);
        if (pos < 0) pos = 0;
        return ps.insert(pos, obj);
    }

    public function add(obj:flixel.FlxBasic):flixel.FlxBasic
    {
        if (obj == null) return null;
        if (Std.isOfType(obj, Character)) detachCharacter(cast obj);
        return ps.add(obj);
    }

    /** Saca al personaje de su grupo (si está en uno). true si lo sacó. */
    public function detachCharacter(c:Character):Bool
    {
        for (g in [ps.boyfriendGroup, ps.dadGroup, ps.gfGroup])
            if (g != null && g.members.indexOf(c) != -1)
            {
                g.remove(c, true);
                return true;
            }
        return false;
    }

    /** Índice en ps.members del grupo que contiene al personaje (-1 si no está en ninguno). */
    public static function groupIndexOf(ps:PlayState, obj:Dynamic):Int
    {
        if (ps == null || obj == null) return -1;
        for (g in [ps.boyfriendGroup, ps.dadGroup, ps.gfGroup])
            if (g != null && g.members.indexOf(obj) != -1) return ps.members.indexOf(g);
        return -1;
    }
}
