package chimera.codename;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import chimera.backend.Conductor;
import chimera.backend.CoolUtil;
import chimera.backend.ModContext;
import chimera.backend.Mods;
import chimera.backend.Paths;
import chimera.backend.Song;
import chimera.scripts.HScriptManager;
import chimera.states.LoadingState;
import chimera.states.MusicBeatState;
import chimera.states.PlayState;
import chimera.ui.HealthIcon;
import sys.FileSystem;

using StringTools;

/**
 * Ronda 88: state host para scripts de state de Codename (data/states/<Nombre>.hx = ModState). El script
 * corre con "this" = este state (add/insert/remove/members/controls/curBeat...) y recibe create, postCreate,
 * update, postUpdate, beatHit, stepHit y destroy. Se abre desde el Códex (ALT en Freeplay).
 */
class CnMenuHost extends MusicBeatState
{
    public var modDir:String;
    public var scriptPath:String;
    public var pack:CnScriptPack;
    public var controls:CnMenuSupport.CnControls = new CnMenuSupport.CnControls();
    var scriptId:String;

    public function new(modDir:String, scriptPath:String)
    {
        super();
        this.modDir = modDir;
        this.scriptPath = scriptPath;
    }

    override public function create():Void
    {
        ModContext.setActive(modDir);
        Mods.currentModDirectory = modDir;
        CnScriptPack.current = null;
        CnGame.current = null;
        pack = new CnScriptPack();
        CnScriptPack.current = null; // el pack del menú no debe activar la ruta de gameplay de Codename
        scriptId = "cnmenu_" + HScriptManager.sanitizeScriptId(scriptPath.replace(Mods.getModsFolder(), ""));
        var ok = false;
        HScriptManager.instance.codenameParentOverride = this;
        try { ok = HScriptManager.instance.loadCodenameScript(scriptId, scriptPath, pack); }
        catch (e:Dynamic) { trace('[CnMenuHost] Error cargando $scriptPath: $e'); }
        HScriptManager.instance.codenameParentOverride = null;
        if (ok) HScriptManager.instance.attachCodenameParent(pack, this);
        else trace('[CnMenuHost] El script $scriptPath no cargó: se muestra solo la base');
        call("create", []);
        buildBase();
        super.create();
        call("postCreate", []);
    }

    /** Contenido base del state (FreeplayState lo sobreescribe). */
    function buildBase():Void {}

    public function call(name:String, args:Array<Dynamic>):Dynamic
    {
        if (pack == null) return null;
        try { return pack.call(name, args); }
        catch (e:Dynamic) { trace('[CnMenuHost] Error en $name: $e'); return null; }
    }

    public function event(name:String, ev:CnEvent):CnEvent
    {
        if (pack == null) return ev;
        try { pack.event(name, ev); } catch (e:Dynamic) { trace('[CnMenuHost] Error en $name: $e'); }
        return ev;
    }

    override public function update(elapsed:Float):Void
    {
        controls.refresh();
        if (FlxG.sound.music != null && FlxG.sound.music.playing) Conductor.songPosition = FlxG.sound.music.time;
        call("update", [elapsed]);
        baseUpdate(elapsed);
        super.update(elapsed);
        call("postUpdate", [elapsed]);
    }

    function baseUpdate(elapsed:Float):Void
    {
        if (controls.BACK) exitToFreeplay();
    }

    public function exitToFreeplay():Void
    {
        FlxG.switchState(() -> new chimera.states.FreeplayState());
    }

    override public function beatHit():Void
    {
        super.beatHit();
        call("beatHit", [curBeat]);
    }

    override public function stepHit():Void
    {
        super.stepHit();
        call("stepHit", [curStep]);
    }

    override public function destroy():Void
    {
        call("destroy", []);
        if (scriptId != null) try { HScriptManager.instance.unloadScript(scriptId); } catch (e:Dynamic) {}
        if (pack != null) for (id in pack.ids) if (id != scriptId) try { HScriptManager.instance.unloadScript(id); } catch (e:Dynamic) {}
        super.destroy();
    }
}

/**
 * Ronda 88: FreeplayState de Codename (base) para scripts que lo extienden (data/states/FreeplayState.hx,
 * p. ej. Voiid Chronicles). Campos y métodos con los nombres de Codename: songs, curSelected, curDifficulty,
 * bg, scoreBG, scoreText, diffText, coopText, grpSongs, iconArray, curPlayingInst, changeSelection,
 * changeDiff, select. Eventos: onChangeSelection, onChangeDiff, onSelect.
 */
class CnFreeplayHost extends CnMenuHost
{
    public var songs:Array<Dynamic> = [];
    public var curSelected:Int = 0;
    public var curDifficulty:Int = 0;
    public var curCoopMode:Int = 0;
    public var bg:FlxSprite;
    public var scoreBG:FlxSprite;
    public var scoreText:FlxText;
    public var diffText:FlxText;
    public var coopText:FlxText;
    public var grpSongs:FlxTypedGroup<FlxText>;
    public var iconArray:Array<HealthIcon> = [];
    public var curPlayingInst:String = null;
    public var intendedScore:Int = 0;
    public var lerpScore:Int = 0;
    public var canSelect:Bool = true;
    public var autoplayElapsed:Float = 0;
    public var autoplayShouldPlay:Bool = true;
    public var timeUntilAutoplay:Float = 1;
    var _selectedOnce:Bool = false;

    override public function create():Void
    {
        songs = collectSongs();
        super.create();
    }

    function collectSongs():Array<Dynamic>
    {
        var out:Array<Dynamic> = [];
        var seen = new Map<String, Bool>();
        for (root in [modDir].concat(Mods.getContentLayers(modDir)))
        {
            var dir = Mods.getModsFolder() + root + "/songs/";
            if (!FileSystem.exists(dir)) continue;
            for (e in FileSystem.readDirectory(dir))
            {
                if (!FileSystem.isDirectory(dir + e) || !FileSystem.exists(dir + e + "/meta.json")) continue;
                var k = e.toLowerCase();
                if (seen.exists(k)) continue;
                seen.set(k, true);
                out.push(CnMenuSupport.CnChart.loadChartMeta(e, "normal", true));
            }
        }
        return out;
    }

    override function buildBase():Void
    {
        bg = new FlxSprite().loadGraphic(Paths.image("menuDesat"));
        if (bg.graphic == null || bg.width <= 1) bg.makeGraphic(FlxG.width, FlxG.height, 0xFF222233);
        bg.setGraphicSize(FlxG.width, FlxG.height);
        bg.updateHitbox();
        bg.screenCenter();
        add(bg);

        grpSongs = new FlxTypedGroup<FlxText>();
        add(grpSongs);
        for (i in 0...songs.length)
        {
            var t = new FlxText(90, 320 + i * 70, 0, Std.string(songs[i].displayName), 36);
            t.setFormat(null, 36, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
            t.ID = i;
            grpSongs.add(t);
            var icon = new HealthIcon(Std.string(songs[i].icon), false, modDir);
            icon.sprTracker = t;
            iconArray.push(icon);
            add(icon);
        }

        scoreBG = new FlxSprite(FlxG.width * 0.7 - 6, 0).makeGraphic(1, 1, 0xFF000000);
        scoreBG.alpha = 0.6;
        add(scoreBG);
        scoreText = new FlxText(FlxG.width * 0.7, 5, 0, "PERSONAL BEST:0", 32);
        add(scoreText);
        diffText = new FlxText(scoreText.x, scoreText.y + 36, 0, "", 24);
        add(diffText);
        coopText = new FlxText(diffText.x, diffText.y + 36, 0, "", 24);
        add(coopText);

        if (songs.length > 0)
        {
            changeSelection(0, true);
            changeDiff(0, true);
        }
    }

    public function changeSelection(change:Int = 0, force:Bool = false):Void
    {
        if (songs.length == 0) return;
        if (change == 0 && !force) return;
        var value = (curSelected + change) % songs.length;
        if (value < 0) value += songs.length;
        var ev = event("onChangeSelection", new CnEvent({change: change, value: value, playSFX: true}));
        if (ev.cancelled) return;
        var v:Dynamic = ev.get("value");
        curSelected = v != null ? Std.int(v) : value;
        if (ev.get("playSFX") == true && change != 0) try { FlxG.sound.play(Paths.sound("scrollMenu"), 0.7); } catch (e:Dynamic) {}
        if (grpSongs != null)
            for (t in grpSongs.members) if (t != null) t.alpha = (t.ID == curSelected) ? 1 : 0.6;
        autoplayElapsed = 0;
        _selectedOnce = false;
        changeDiff(0, true);
    }

    public function changeDiff(change:Int = 0, force:Bool = false):Void
    {
        if (songs.length == 0) return;
        var diffs:Array<Dynamic> = songs[curSelected].difficulties;
        if (diffs == null || diffs.length == 0) diffs = ["normal"];
        var value = (curDifficulty + change) % diffs.length;
        if (value < 0) value += diffs.length;
        if (change == 0 && !force && value == curDifficulty) return;
        var ev = event("onChangeDiff", new CnEvent({change: change, value: value}));
        if (ev.cancelled) return;
        var v:Dynamic = ev.get("value");
        curDifficulty = v != null ? Std.int(v) : value;
        if (curDifficulty >= diffs.length) curDifficulty = diffs.length - 1;
        if (diffText != null) diffText.text = diffs.length > 1 ? "< " + Std.string(diffs[curDifficulty]).toUpperCase() + " >" : Std.string(diffs[curDifficulty]).toUpperCase();
        updateScore();
    }

    public function changeCoopMode(change:Int = 0, force:Bool = false):Void {}

    public function updateScore():Void
    {
        if (songs.length == 0) return;
        var meta = songs[curSelected];
        var diffs:Array<Dynamic> = meta.difficulties;
        var d = (diffs != null && diffs.length > curDifficulty) ? Std.string(diffs[curDifficulty]) : "normal";
        var hs:Dynamic = CnMenuSupport.CnFunkinSave.getSongHighscore(meta.name, d, null);
        intendedScore = hs.score;
    }

    public function select():Void
    {
        if (songs.length == 0 || !canSelect) return;
        var meta = songs[curSelected];
        var diffs:Array<Dynamic> = meta.difficulties;
        var diff = (diffs != null && diffs.length > curDifficulty) ? Std.string(diffs[curDifficulty]).toLowerCase() : "normal";
        var ev = event("onSelect", new CnEvent({song: meta.name, difficulty: diff, opponentMode: false, coopMode: false}));
        if (ev.cancelled) return;
        CnStatics.CnOptions.freeplayLastSong = meta.name;
        CnStatics.CnOptions.freeplayLastDifficulty = diff;
        var fmt = Song.formatToSongPath(Std.string(meta.name));
        var suffix = (diff == "normal") ? "" : "-" + diff;
        PlayState.SONG = Song.loadFromJson(fmt + suffix, fmt, modDir);
        if (PlayState.SONG == null || PlayState.SONG.notes == null || PlayState.SONG.notes.length == 0)
        {
            trace('[CnFreeplayHost] No se pudo cargar "${meta.name}" ($diff)');
            return;
        }
        canSelect = false;
        PlayState.isStoryMode = false;
        PlayState.storyDifficulty = CoolUtil.difficultyToInt(diff);
        PlayState.difficultyName = diff;
        if (FlxG.sound.music != null) FlxG.sound.music.stop();
        LoadingState.loadAndSwitch(PlayState.SONG, modDir);
    }

    override function baseUpdate(elapsed:Float):Void
    {
        if (canSelect)
        {
            if (controls.UP_P) changeSelection(-1);
            if (controls.DOWN_P) changeSelection(1);
            if (controls.LEFT_P) changeDiff(-1);
            if (controls.RIGHT_P) changeDiff(1);
            if (controls.ACCEPT) select();
            if (controls.BACK) exitToFreeplay();
        }
        lerpScore = Math.floor(lerpScore + (intendedScore - lerpScore) * Math.min(1, elapsed * 20));
        if (scoreText != null) scoreText.text = "PERSONAL BEST:" + lerpScore;

        // autoplay del instrumental de la canción seleccionada (como Codename)
        if (autoplayShouldPlay && songs.length > 0 && !_selectedOnce)
        {
            autoplayElapsed += elapsed;
            if (autoplayElapsed > timeUntilAutoplay)
            {
                _selectedOnce = true;
                playInst(songs[curSelected]);
            }
        }
    }

    function playInst(meta:Dynamic):Void
    {
        var name = Std.string(meta.name);
        if (curPlayingInst == name) return;
        try
        {
            var key = Paths.inst(name, null, modDir);
            var snd = key != null ? Paths.sound(key, null, modDir) : null;
            if (snd == null) return;
            FlxG.sound.playMusic(snd, 0, true);
            FlxG.sound.music.fadeIn(1, 0, 0.7);
            curPlayingInst = name;
            Conductor.changeBPM(meta.bpm != null ? meta.bpm : 100);
        }
        catch (e:Dynamic) { trace('[CnFreeplayHost] preview de "$name": $e'); }
    }
}
