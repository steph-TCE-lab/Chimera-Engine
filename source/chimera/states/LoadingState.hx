package chimera.states;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.util.FlxTimer;
import flixel.math.FlxMath;
import chimera.backend.Paths;
import chimera.backend.Mods;
import chimera.backend.Song;
import chimera.backend.Song.SwagSong;
import chimera.backend.Conductor;
import chimera.backend.ClientPrefs;
import chimera.scripts.HScriptManager;
import sys.FileSystem;
import sys.io.File;
import haxe.Json;
using StringTools;

typedef PreloadedSongData =
{
    var characters:Array<String>;
    var stage:String;
    var instPath:String;
    var voicesPath:String;

    var events:Array<SongEvent>;

    var usedNoteTypes:Array<String>;

    var loadedScriptIds:Array<String>;

    var bpmChanges:Array<{step:Int, bpm:Float}>;

    var precacheImages:Array<String>;
    var precacheSounds:Array<String>;
}

typedef SongEvent =
{
    var time:Float;
    var section:Int;
    var name:String;
    var value1:String;
    var value2:String;
    @:optional var params:Array<String>;
}

class LoadingState extends MusicBeatState
{
    public static var nextSong:SwagSong         = null;
    public static var preloadedData:PreloadedSongData = null;
    // Scripts de canción con onCreate/onCreatePost pendientes: PlayState los dispara después de spawnCharacters().
    public static var pendingSongScriptOnCreates:Array<String> = [];
    // Carpetas de donde salieron los scripts de la canción (startDialogue busca ahí su .json).
    public static var songScriptFolders:Array<String> = [];
    // Reinicio de la misma canción: conserva gráficos, atlas, sonidos y fuentes de shaders; solo se recrean instancias.
    // Se consume al empezar la carga.
    public static var isRestart:Bool = false;

    var loadingText:FlxText;
    var statusText:FlxText;
    var progressBar:FlxSprite;
    var progressBarFill:FlxSprite;

    var dotTimer:Float  = 0;
    var dots:Int        = 0;

    var targetProgress:Float = 0;
    var shownProgress:Float = 0;
    var barFillW:Int = 1;
    var barGlow:FlxSprite;
    var percentText:FlxText;
    var halo:FlxSprite;
    var cornerLogo:FlxSprite;
    var cornerLogoY:Float = 0;
    var fxTime:Float = 0;
    var particles:Array<FlxSprite> = [];
    var pSpeed:Array<Float> = [];
    var pPhase:Array<Float> = [];
    var pBaseX:Array<Float> = [];

    var tasks:Array<{label:String, fn:Void->Void}> = [];
    var taskIndex:Int   = 0;
    var taskTimer:Float = 0;
    var queuedPrecacheActions:Array<Void->Void> = [];
    var queuedPrecacheIndex:Int = 0;
    var queuedPrecacheActive:Bool = false;
    var queuedPrecacheKeys:Map<String, Bool> = new Map();
    static inline var TASK_INTERVAL:Float = 0.02; // tiempo entre tareas (segundos)

    var readyToSwitch:Bool  = false;
    var errorOccurred:Bool  = false;

    override public function create():Void
    {
        super.create();

        try
        {
            buildUI();
            buildTaskPipeline();
        }
        catch(e:Dynamic)
        {
            trace('[LoadingState] Error en create(): $e');
            errorOccurred = true;
            readyToSwitch = true;
        }
    }

    function buildUI():Void
    {
        add(new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.fromRGB(8, 8, 18)));
        buildBackdrop();

        add(new FlxSprite(0, 0).makeGraphic(FlxG.width, 3, FlxColor.fromRGB(180, 80, 255)));
        add(new FlxSprite(0, FlxG.height - 3).makeGraphic(FlxG.width, 3, FlxColor.fromRGB(180, 80, 255)));

        var font     = Paths.font("RetronoidItalic");
        var safeW    = Math.max(FlxG.width, 1);
        var songName = (nextSong != null && nextSong.song != null) ? nextSong.song.toUpperCase() : "...";

        var songLabel = new FlxText(0, FlxG.height * 0.35, safeW, songName, 58);
        if (font != null) songLabel.setFormat(font, 58, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.fromRGB(100, 0, 180));
        else              songLabel.setFormat(null,  58, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.fromRGB(100, 0, 180));
        songLabel.updateHitbox();
        songLabel.alpha = 0;
        add(songLabel);
        FlxTween.tween(songLabel, {y: FlxG.height * 0.33, alpha: 1}, 0.5, {ease: FlxEase.backOut});

        try
        {
            var parts:Array<String> = [];
            var am = chimera.backend.ModContext.activeModDir;
            if (am != null && am.length > 0)
            {
                var md = Mods.getModData(am);
                parts.push((md != null && md.title != null && md.title.length > 0) ? md.title : am);
            }
            var diff = chimera.backend.CoolUtil.difficultyFromInt(PlayState.storyDifficulty);
            if (diff != null && diff.length > 0) parts.push(diff.toUpperCase());
            if (parts.length > 0)
            {
                var sub = new FlxText(0, FlxG.height * 0.33 + 70, safeW, parts.join("  ·  "), 20);
                if (font != null) sub.setFormat(font, 20, FlxColor.fromRGB(190, 160, 240), CENTER);
                else              sub.setFormat(null,  20, FlxColor.fromRGB(190, 160, 240), CENTER);
                sub.alpha = 0;
                add(sub);
                FlxTween.tween(sub, {alpha: 1}, 0.5, {startDelay: 0.15});
            }
        }
        catch (e:Dynamic) {}

        loadingText = new FlxText(0, FlxG.height * 0.56, safeW, "CARGANDO", 28);
        if (font != null) loadingText.setFormat(font, 28, FlxColor.fromRGB(180, 80, 255), CENTER);
        else              loadingText.setFormat(null,  28, FlxColor.fromRGB(180, 80, 255), CENTER);
        loadingText.updateHitbox();
        add(loadingText);

        var barW = Std.int(safeW * 0.6);
        var barX = Std.int((safeW - barW) / 2);
        var barY = Std.int(FlxG.height * 0.64);
        progressBar     = new FlxSprite(barX - 2, barY - 2).makeGraphic(barW + 4, 12, FlxColor.fromRGB(40, 20, 70));
        progressBarFill = new FlxSprite(barX, barY).makeGraphic(barW, 8, FlxColor.fromRGB(180, 80, 255));
        progressBarFill.origin.set(0, 4);
        progressBarFill.scale.x = 0;
        barFillW = barW;
        add(progressBar);
        add(progressBarFill);
        try
        {
            barGlow = new FlxSprite().loadGraphic(SplashState.glowGraphic(64));
            barGlow.color = FlxColor.fromRGB(200, 140, 255);
            barGlow.blend = openfl.display.BlendMode.ADD;
            barGlow.scale.set(0.9, 0.5);
            barGlow.updateHitbox();
            barGlow.y = barY + 4 - barGlow.height / 2;
            barGlow.x = barX - barGlow.width / 2;
            add(barGlow);
        }
        catch (e:Dynamic) { barGlow = null; }
        percentText = new FlxText(barX, barY + 14, barW, "0%", 14);
        if (font != null) percentText.setFormat(font, 14, FlxColor.fromRGB(200, 170, 255), RIGHT);
        else              percentText.setFormat(null,  14, FlxColor.fromRGB(200, 170, 255), RIGHT);
        add(percentText);

        statusText = new FlxText(0, FlxG.height * 0.70, safeW, "", 16);
        if (font != null) statusText.setFormat(font, 16, FlxColor.fromRGB(100, 80, 140), CENTER);
        else              statusText.setFormat(null,  16, FlxColor.fromRGB(100, 80, 140), CENTER);
        statusText.updateHitbox();
        add(statusText);

        var version = new FlxText(0, FlxG.height - 28, safeW, Main.engineName + " v" + Main.engineVersion, 14);
        if (font != null) version.setFormat(font, 14, FlxColor.fromRGB(60, 60, 90), CENTER);
        else              version.setFormat(null,  14, FlxColor.fromRGB(60, 60, 90), CENTER);
        version.updateHitbox();
        add(version);

        try
        {
            var am = chimera.backend.ModContext.activeModDir;
            if (am != null && am.length > 0)
            {
                var md = Mods.getModData(am);
                if (md != null && md.heavyWarning != null)
                {
                    var hw = new FlxText(0, FlxG.height * 0.76, safeW, "Mod pesado: la carga puede tardar y puede haber tirones (detalle en el Gestor de Mods)", 16);
                    hw.setFormat(font, 16, FlxColor.fromRGB(255, 190, 90), CENTER);
                    add(hw);
                }
            }
        }
        catch (e:Dynamic) {}
    }

    function setProgress(ratio:Float):Void
    {
        targetProgress = FlxMath.bound(ratio, 0, 1);
    }

    function buildBackdrop():Void
    {
        try
        {
            var g = Paths.image("menuI");
            if (g != null && g != Paths.getDefaultGraphic())
            {
                var bg = new FlxSprite().loadGraphic(g);
                bg.setGraphicSize(Std.int(FlxG.width * 1.08), Std.int(FlxG.height * 1.08));
                bg.updateHitbox();
                bg.screenCenter();
                bg.alpha = 0.22;
                bg.color = FlxColor.fromRGB(150, 110, 220);
                bg.antialiasing = true;
                add(bg);
                FlxTween.tween(bg.scale, {x: bg.scale.x * 1.05, y: bg.scale.y * 1.05}, 6, {type: flixel.tweens.FlxTweenType.PINGPONG, ease: FlxEase.sineInOut});
            }
        }
        catch (e:Dynamic) {}

        var glowTex = SplashState.glowGraphic(256);
        halo = new FlxSprite().loadGraphic(glowTex);
        halo.scale.set(3.2, 1.6);
        halo.updateHitbox();
        halo.screenCenter();
        halo.y = FlxG.height * 0.40 - halo.height / 2;
        halo.color = FlxColor.fromRGB(123, 44, 240);
        halo.blend = openfl.display.BlendMode.ADD;
        halo.alpha = 0.3;
        add(halo);

        var small = SplashState.glowGraphic(32);
        var count = ClientPrefs.lowQuality ? 10 : 26;
        for (i in 0...count)
        {
            var p = new FlxSprite().loadGraphic(small);
            p.blend = openfl.display.BlendMode.ADD;
            var sz = FlxG.random.float(0.15, 0.45);
            p.scale.set(sz, sz);
            p.color = FlxG.random.bool(30) ? FlxColor.WHITE : FlxColor.fromRGB(176, 124, 255);
            pBaseX.push(FlxG.random.float(0, FlxG.width));
            pSpeed.push(FlxG.random.float(25, 70));
            pPhase.push(FlxG.random.float(0, Math.PI * 2));
            p.y = FlxG.random.float(0, FlxG.height);
            p.alpha = 0;
            add(p);
            particles.push(p);
        }

        try
        {
            var lg = Paths.image("chimeraLogo");
            if (lg != null && lg != Paths.getDefaultGraphic())
            {
                cornerLogo = new FlxSprite().loadGraphic(lg);
                var ls = 78 / cornerLogo.frameHeight;
                cornerLogo.scale.set(ls, ls);
                cornerLogo.updateHitbox();
                cornerLogo.antialiasing = true;
                cornerLogo.x = FlxG.width - cornerLogo.width - 18;
                cornerLogoY = FlxG.height - cornerLogo.height - 18;
                cornerLogo.y = cornerLogoY;
                cornerLogo.alpha = 0.85;
                add(cornerLogo);
            }
        }
        catch (e:Dynamic) { cornerLogo = null; }
    }

    function updateFx(elapsed:Float):Void
    {
        fxTime += elapsed;
        shownProgress += (targetProgress - shownProgress) * Math.min(1, elapsed * 10);
        if (progressBarFill != null)
        {
            progressBarFill.scale.x = shownProgress;
            if (barGlow != null) barGlow.x = progressBarFill.x + barFillW * shownProgress - barGlow.width / 2;
        }
        if (percentText != null) percentText.text = Std.int(shownProgress * 100 + 0.5) + "%";
        if (halo != null) halo.alpha = 0.26 + 0.08 * Math.sin(fxTime * 2.2);
        if (cornerLogo != null) cornerLogo.y = cornerLogoY + Math.sin(fxTime * 1.6) * 4;
        for (i in 0...particles.length)
        {
            var p = particles[i];
            p.y -= pSpeed[i] * elapsed;
            if (p.y < -30) { p.y = FlxG.height + 10; pBaseX[i] = FlxG.random.float(0, FlxG.width); }
            p.x = pBaseX[i] + Math.sin(fxTime * 1.3 + pPhase[i]) * 14;
            var edge = FlxMath.bound(Math.min(p.y / 120, (FlxG.height - p.y) / 120), 0, 1);
            p.alpha = edge * (0.55 + 0.35 * Math.sin(fxTime * 6 + pPhase[i]));
        }
    }

    function setStatus(msg:String):Void
    {
        if (statusText != null) statusText.text = msg;
    }

    function buildTaskPipeline():Void
    {
        tasks = [];

        tasks.push({ label: "Preparando...", fn: taskInit });

        tasks.push({ label: "Leyendo JSON de la canción...", fn: taskReadSongJSON });

        tasks.push({ label: "Pre-cacheando assets de audio...", fn: taskPrecacheAudio });
        tasks.push({ label: "Pre-cacheando personajes...",      fn: taskPrecacheCharacters });

        tasks.push({ label: "Cargando scripts de canción...",  fn: taskLoadSongScripts });

        tasks.push({ label: "Cargando scripts de eventos...",  fn: taskLoadEventScripts });
        tasks.push({ label: "Cargando tipos de nota...",       fn: taskLoadNoteTypeScripts });

        tasks.push({ label: "Cargando script de stage...",     fn: taskLoadStageScript });

        tasks.push({ label: "Cargando scripts del mod...",     fn: taskLoadModScripts });

        tasks.push({ label: "Pre-cacheando recursos de scripts...", fn: taskPrecacheScriptAssets });

        tasks.push({ label: "Preparando el escenario...", fn: taskFinish });
    }

    function taskInit():Void
    {
        resetOnDemandCache();
        chimera.objects.Character.clearDataCache();
        // Limpieza defensiva: la canción nueva arranca sin scripts de un mod anterior aunque PlayState.destroy() no corra.
        chimera.scripts.HScriptManager.instance.unloadAll();
        // Paths.clearStoredMemory() va antes de que la canción nueva registre sus assets:
        // localTrackedAssets todavía refleja la canción anterior.
        var restartFast:Bool = isRestart;
        isRestart = false;
        if (!restartFast) chimera.backend.Paths.clearStoredMemory(true);
        else trace('[LoadingState] Reinicio rápido: se conserva la caché de assets');
        // ShaderManager cachea shaders compilados por id: sin limpiar, un mod reutiliza el de otro mod con el mismo id.
        // Va antes de que la canción cargue sus shaders; en reinicio solo se descartan las instancias.
        if (restartFast) chimera.backend.ShaderManager.instance.clearInstancesOnly();
        else chimera.backend.ShaderManager.instance.clearAll();

        preloadedData = {
            characters:      [],
            stage:           "stage",
            instPath:        "",
            voicesPath:      "",
            events:          [],
            usedNoteTypes:   [],
            loadedScriptIds: [],
            bpmChanges:      [],
            precacheImages:  [],
            precacheSounds:  []
        };
    }

    public static var changeCharTargets:Array<String> = [];

    function taskReadSongJSON():Void
    {
        if (nextSong == null) return;

        var song = nextSong;

        if (song.player1   != null) preloadedData.characters.push(song.player1);
        if (song.player2   != null) preloadedData.characters.push(song.player2);
        if (song.gfVersion != null) preloadedData.characters.push(song.gfVersion);
        // Como Psych (eventPushed -> addCharacterToList): precachea los personajes de "Change Character"
        // para que el cambio no congele al cargar el atlas en caliente.
        try
        {
            var evs:Array<Dynamic> = song.events;
            if (evs != null)
                for (ev in evs)
                {
                    var list:Array<Dynamic> = (ev != null && ev.length > 1) ? ev[1] : null;
                    if (list == null) continue;
                    for (e in list)
                    {
                        if (e == null || e.length < 3 || Std.string(e[0]) != "Change Character") continue;
                        var n:String = StringTools.trim(Std.string(e[2]));
                        if (n.length > 0 && preloadedData.characters.indexOf(n) < 0 && preloadedData.characters.length < 12)
                            preloadedData.characters.push(n);
                    }
                }
        }
        catch (e:Dynamic) { trace('[LoadingState] Error leyendo Change Character: $e'); }

        preloadedData.stage = (song.stage != null && song.stage != "") ? song.stage : "stage";

        var songFmt = Paths.formatToSongPath(song.song);
        preloadedData.instPath   = 'songs/$songFmt/Inst';
        preloadedData.voicesPath = song.needsVoices ? 'songs/$songFmt/Voices' : "";

        if (song.notes != null)
        {
            var curBPM     = song.bpm;
            var totalSteps = 0;

            for (secIdx in 0...song.notes.length)
            {
                var sec = song.notes[secIdx];
                if (sec == null) continue;

                if (sec.changeBPM == true && sec.bpm != null && sec.bpm != curBPM)
                {
                    curBPM = sec.bpm;
                    preloadedData.bpmChanges.push({ step: totalSteps, bpm: curBPM });
                }

                var sectionBeats = (sec.sectionBeats != null) ? sec.sectionBeats : 4;
                totalSteps += sectionBeats * 4;

                var rawEvents:Array<Dynamic> = Reflect.getProperty(sec, "sectionEvents");
                if (rawEvents != null)
                {
                    for (ev in rawEvents)
                    {
                        if (ev == null || ev.length < 1) continue;
                        var evTime:Float = (ev.length >= 4 && ev[3] != null) ? ev[3] : 0;
                        var allParams:Array<String> = [];
                        var paramEnd = Std.int(Math.min(ev.length, 3));
                        for (i in 1...paramEnd) allParams.push(Std.string(ev[i]));
                        preloadedData.events.push({
                            time:    evTime,
                            section: secIdx,
                            name:    Std.string(ev[0]),
                            value1:  allParams.length > 0 ? allParams[0] : "",
                            value2:  allParams.length > 1 ? allParams[1] : "",
                            params:  allParams
                        });
                    }
                }

                var rawEvents2:Array<Dynamic> = Reflect.getProperty(sec, "events");
                if (rawEvents2 != null)
                {
                    for (ev in rawEvents2)
                    {
                        if (ev == null || ev.length < 2) continue;
                        var allParams2:Array<String> = [];
                        for (i in 2...ev.length) allParams2.push(Std.string(ev[i]));
                        preloadedData.events.push({
                            time:    ev[0] != null ? ev[0] : 0,
                            section: secIdx,
                            name:    Std.string(ev[1]),
                            value1:  allParams2.length > 0 ? allParams2[0] : "",
                            value2:  allParams2.length > 1 ? allParams2[1] : "",
                            params:  allParams2
                        });
                    }
                }

                var rawNotes:Array<Dynamic> = sec.sectionNotes;
                if (rawNotes != null)
                {
                    for (n in rawNotes)
                    {
                        if (n == null || n.length < 4) continue;
                        var nt:String = n[3] != null ? Std.string(n[3]) : "";
                        if (nt.length > 0 && nt != "Normal" && !preloadedData.usedNoteTypes.contains(nt))
                            preloadedData.usedNoteTypes.push(nt);
                    }
                }
            }
        }

        // Eventos a nivel raíz (SONG.events, V-Slice/Codename): [[strumTime, [[nombre, v1, v2], ...]], ...]
        if (song.events != null)
        {
            for (entry in song.events)
            {
                var arr:Array<Dynamic> = cast entry;
                if (arr == null || arr.length < 2) continue;
                var time:Float = Std.parseFloat(Std.string(arr[0]));
                if (Math.isNaN(time)) time = 0;
                var rawList:Array<Dynamic> = cast arr[1];
                if (rawList == null) continue;
                for (ev in rawList)
                {
                    var evArr:Array<Dynamic> = cast ev;
                    if (evArr == null || evArr.length < 1) continue;
                    var allParams3:Array<String> = [];
                    for (i in 1...evArr.length) allParams3.push(Std.string(evArr[i]));
                    preloadedData.events.push({
                        time: time,
                        section: -1,
                        name: Std.string(evArr[0]),
                        value1: allParams3.length > 0 ? allParams3[0] : "",
                        value2: allParams3.length > 1 ? allParams3[1] : "",
                        params: allParams3
                    });
                }
            }
        }

        tryLoadSeparateEventsJSON(song.song);

        // Destinos de "Change Character" de todos los eventos (secciones, song.events y events.json).
        // PlayState los pre-crea (prewarmChangeCharacters) y acá se precachea su atlas.
        changeCharTargets = [];
        for (ev in preloadedData.events)
        {
            if (ev == null || ev.name != "Change Character") continue;
            var n:String = (ev.value2 != null) ? StringTools.trim(ev.value2) : "";
            if (n.length > 0 && changeCharTargets.indexOf(n) < 0) changeCharTargets.push(n);
        }
        for (n in changeCharTargets)
            if (preloadedData.characters.indexOf(n) < 0 && preloadedData.characters.length < 16) preloadedData.characters.push(n);

        trace('[LoadingState] JSON leído: ${preloadedData.events.length} evento(s), ${preloadedData.bpmChanges.length} cambio(s) de BPM');
    }

    function tryLoadSeparateEventsJSON(songName:String):Void
    {
        var songFmt  = Paths.formatToSongPath(songName);
        var activeModDir = chimera.backend.ModContext.activeModDir;
        var candidates = [
            Paths.modFolderPath('songs/$songFmt/events.json', activeModDir),
            Paths.getPreloadPath('songs/$songFmt/events.json'),
            Paths.modFolderPath('songs/$songFmt/Events.json', activeModDir),
            Paths.getPreloadPath('songs/$songFmt/Events.json'),
            Paths.modFolderPath('data/$songFmt/events.json', activeModDir),
            Paths.getPreloadPath('data/$songFmt/events.json'),
            Paths.modFolderPath('data/$songFmt/Events.json', activeModDir),
            Paths.getPreloadPath('data/$songFmt/Events.json')
        ];
        for (path in candidates)
        {
            if (path == null || !FileSystem.exists(path)) continue;
            try
            {
                var content = File.getContent(path);
                var data:Dynamic = Json.parse(content);
                var evList:Array<Dynamic> = null;

                // Formato Psych: { events: [[time, [[name,v1,v2], ...]]] }
                if (Reflect.hasField(data, "events"))
                    evList = cast data.events;
                // events.json envuelto en "song" (mismo wrapper que el .json principal de la canción).
                else if (Reflect.hasField(data, "song") && data.song != null && Reflect.hasField(data.song, "events"))
                    evList = cast data.song.events;
                else if (Std.isOfType(data, Array))
                    evList = cast data;

                if (evList != null)
                {
                    for (entry in evList)
                    {
                        if (entry == null) continue;
                        var time:Float = 0;
                        var evName  = "";
                        var v1 = "";
                        var v2 = "";

                        if (Std.isOfType(entry, Array))
                        {
                            var arr:Array<Dynamic> = cast entry;
                            time = arr.length > 0 && arr[0] != null ? arr[0] : 0;
                            if (arr.length > 1 && Std.isOfType(arr[1], Array))
                            {
                                var inner:Array<Dynamic> = cast arr[1];
                                for (ie in inner)
                                {
                                    if (ie == null || ie.length < 1) continue;
                                    var allParams4:Array<String> = [];
                                    for (i in 1...ie.length) allParams4.push(Std.string(ie[i]));
                                    preloadedData.events.push({
                                        time:    time,
                                        section: -1,
                                        name:    Std.string(ie[0]),
                                        value1:  allParams4.length > 0 ? allParams4[0] : "",
                                        value2:  allParams4.length > 1 ? allParams4[1] : "",
                                        params:  allParams4
                                    });
                                }
                                continue;
                            }
                            evName = arr.length > 1 ? Std.string(arr[1]) : "";
                            v1     = arr.length > 2 ? Std.string(arr[2]) : "";
                            v2     = arr.length > 3 ? Std.string(arr[3]) : "";
                        }
                        else
                        {
                            time   = Reflect.hasField(entry, "time")   ? entry.time   : 0;
                            evName = Reflect.hasField(entry, "name")   ? entry.name   : "";
                            v1     = Reflect.hasField(entry, "value1") ? entry.value1 : "";
                            v2     = Reflect.hasField(entry, "value2") ? entry.value2 : "";
                        }

                        if (evName.length > 0)
                            preloadedData.events.push({ time: time, section: -1, name: evName, value1: v1, value2: v2, params: [v1, v2] });
                    }
                }
                trace('[LoadingState] events.json cargado desde $path');
                return;
            }
            catch(e:Dynamic) { trace('[LoadingState] Error leyendo events.json: $e'); }
        }
    }

    function taskPrecacheAudio():Void
    {
        if (nextSong == null) return;
        try { Paths.inst(nextSong.song);    } catch(e:Dynamic) {}
        try { if (nextSong.needsVoices) Paths.voices(nextSong.song); } catch(e:Dynamic) {}
    }

    function taskPrecacheCharacters():Void
    {
        for (char in preloadedData.characters)
        {
            if (char == null || char.length == 0) continue;
            // Usa el image/tex del JSON (mismo criterio que Character.loadCharacter), no 'characters/<nombre>'.
            var tex:String = char;
            try
            {
                var data = chimera.objects.Character.getCharacterDataPublic(char);
                if (data != null)
                {
                    if (data.tex != null && data.tex.length > 0) tex = data.tex;
                    else if (data.image != null && data.image.length > 0) tex = data.image;
                }
            }
            catch(e:Dynamic) {}
            queuePrecacheCharacterTexture(tex);
        }
    }

    function precacheCharacterTexture(tex:String):Void
    {
        // V-Slice multisparrow llega como "a,b,c" (Character.vsliceToData): se precarga cada atlas.
        if (tex.indexOf(",") != -1)
        {
            for (part in tex.split(",")) if (part.trim().length > 0) precacheCharacterTexture(part.trim());
            return;
        }
        var texPath:String = tex.startsWith("characters/") ? tex : 'characters/$tex';
        var modDir:String = chimera.backend.ModContext.activeModDir;
        try
        {
            var atlas = Paths.getSparrowAtlas(texPath, null, modDir);
            // Mismos argumentos que Character.loadCharacter -> hit en sparrowArgsCache al spawnear.
            if (atlas == null) atlas = Paths.getSparrowAtlas(tex, null, modDir);
        }
        catch(e:Dynamic) {}
    }

    /**
     * Scripts .hxc de V-Slice (<mod>/scripts/**) que mencionan la canción o el stage: precarga sus personajes
     * (fetchCharacter/addCharacter) e imágenes literales (Paths.image/loadTexture/loadSparrow). Máximo 20 imágenes.
     */
    function precacheVSliceScriptAssets():Void
    {
        #if sys
        try
        {
            var modDir = chimera.backend.ModContext.activeModDir;
            if (modDir == null || modDir == "" || modDir == "base" || nextSong == null) return;
            var modRoot = chimera.backend.Mods.getModsFolder() + modDir + "/";
            var root = modRoot + "scripts";
            if (!FileSystem.exists(root) || !FileSystem.isDirectory(root)) return;
            var files:Array<String> = [];
            function collect(dir:String, depth:Int):Void
            {
                if (depth > 6) return;
                for (n in FileSystem.readDirectory(dir))
                {
                    var full = dir + "/" + n;
                    if (FileSystem.isDirectory(full)) collect(full, depth + 1);
                    else if (n.toLowerCase().endsWith(".hxc")) files.push(full);
                }
            }
            collect(root, 0);
            if (files.length == 0) return;

            var songId = Paths.formatToSongPath(nextSong.song).toLowerCase();
            var stageId = (nextSong.stage != null) ? Std.string(nextSong.stage).toLowerCase() : "";
            var reChar = ~/(?:fetchCharacter|addCharacter|changeCharacter)\s*\(\s*["']([^"']+)["']/g;
            var reStyle = ~/fetchEntry\s*\(\s*["']([^"']+)["']/g;
            var reImg = ~/(?:Paths\.image|loadTexture|loadSparrow|getSparrowAtlas)\s*\(\s*["']([^"']+)["']/g;
            function scan(re:EReg, src:String, out:Array<String>):Void
            {
                var pos = 0;
                while (pos < src.length && re.matchSub(src, pos))
                {
                    var v = re.matched(1);
                    if (v.length > 0 && !out.contains(v)) out.push(v);
                    var mp = re.matchedPos();
                    pos = mp.pos + mp.len;
                }
            }
            var chars:Array<String> = [], styles:Array<String> = [], imgs:Array<String> = [];
            for (f in files)
            {
                var src = File.getContent(f);
                var low = src.toLowerCase();
                if (low.indexOf('"$songId"') == -1 && low.indexOf("'" + songId + "'") == -1
                    && (stageId.length == 0 || (low.indexOf('"$stageId"') == -1 && low.indexOf("'" + stageId + "'") == -1)))
                    continue;
                scan(reChar, src, chars);
                scan(reStyle, src, styles);
                scan(reImg, src, imgs);
            }
            var n = 0;
            for (c in chars)
            {
                if (n >= 20) break;
                if (preloadedData.characters.contains(c)) continue;
                try
                {
                    var data = chimera.objects.Character.getCharacterDataPublic(c);
                    if (data == null || data.image == null) continue;
                    queuePrecacheCharacterTexture(data.image);
                    n++;
                }
                catch (e:Dynamic) {}
            }
            // Las skins de notas de V-Slice no se precargan: siempre se usan las de Chimera.
            for (img in imgs)
            {
                if (n >= 20) break;
                var key = img.indexOf(":") > 0 ? img.substr(img.indexOf(":") + 1) : img;
                queuePrecacheImage(key);
                n++;
            }
            if (n > 0) trace('[LoadingState] V-Slice: $n assets de scripts en cola (personajes ${chars.length}, skins ${styles.length}, imágenes ${imgs.length})');
        }
        catch (e:Dynamic) { trace('[LoadingState] precacheVSliceScriptAssets: $e'); }
        #end
    }

    function taskLoadSongScripts():Void
    {
        if (nextSong == null) return;

        var songFmt = Paths.formatToSongPath(nextSong.song);

        chimera.codename.CnScriptPack.current = null;
        chimera.codename.CnGame.current = null;
        chimera.codename.CnStatics.CnPlayState.SONG = null;
        try { loadCodenameSongScripts(songFmt); }
        catch (e:Dynamic) { trace('[LoadingState] Error cargando scripts de Codename: $e'); }

        var folders:Array<String> = [];

        // Solo los mods relevantes (ModContext): no se mezclan scripts de otros mods instalados.
        for (mod in chimera.backend.ModContext.getRelevantMods())
        {
            var pData = Mods.getModsFolder() + mod + '/data/$songFmt/';
            if (FileSystem.exists(pData)) folders.push(pData);
            var pSongs = Mods.getModsFolder() + mod + '/songs/$songFmt/';
            if (FileSystem.exists(pSongs)) folders.push(pSongs);
        }
        var baseDataPath = Paths.getPreloadPath('data/$songFmt/');
        if (FileSystem.exists(baseDataPath)) folders.push(baseDataPath);
        var basePath = Paths.getPreloadPath('songs/$songFmt/');
        if (FileSystem.exists(basePath)) folders.push(basePath);

        var loaded:Array<String> = [];
        songScriptFolders = folders.copy();

        for (folder in folders)
        {
            try
            {
                var files = FileSystem.readDirectory(folder);
                for (file in files)
                {
                    var lowerFile = file.toLowerCase();
                    var isLua = lowerFile.endsWith(".lua");
                    var isHx  = lowerFile.endsWith(".hx");
                    if (!isLua && !isHx) continue;
                    if (lowerFile == "modchart.lua" && PlayState.modchartSession != null && PlayState.modchartSession.editsLua()) continue;

                    var fullPath = folder + file;
                    var name     = file.substr(0, file.length - (isLua ? 4 : 3));
                    var id       = "song_" + HScriptManager.sanitizeScriptId(songFmt)
                                 + "_" + HScriptManager.sanitizeScriptId(name);

                    if (HScriptManager.instance.isActive(id)) continue;

                    // callOnCreate=false: LoadingState corre antes de spawnCharacters(); PlayState dispara onCreate/onCreatePost
                    // cuando boyfriend/dad/gf ya existen (pendingSongScriptOnCreates).
                    var ok = HScriptManager.instance.loadScript(id, fullPath, false);
                    if (ok)
                    {
                        loaded.push(id);
                        preloadedData.loadedScriptIds.push(id);
                        pendingSongScriptOnCreates.push(id);
                        trace('[LoadingState] Script cargado: $id  ($fullPath)');
                    }
                    else
                    {
                        trace('[LoadingState] Fallo al cargar: $fullPath');
                    }
                }
            }
            catch(e:Dynamic) { trace('[LoadingState] Error escaneando $folder: $e'); }
        }

        trace('[LoadingState] ${loaded.length} script(s) de canción cargados.');
    }

    function loadCodenameSongScripts(songFmt:String):Void
    {
        var mod = chimera.backend.ModContext.activeModDir;
        var rel = chimera.backend.Song.codenameSongRel(songFmt, mod);
        if (rel == null || mod == null) return;

        var pack = new chimera.codename.CnScriptPack();
        var diff = PlayState.difficultyName != null && PlayState.difficultyName.length > 0 ? PlayState.difficultyName : "normal";
        var song:Dynamic = chimera.codename.CnStatics.CnPlayState.buildSong(songFmt, diff);
        chimera.codename.CnStatics.CnPlayState.SONG = song;
        var sides:Array<Int> = [];
        var rawSides:Array<Dynamic> = Reflect.field(nextSong, "codenameStrumSides");
        if (rawSides != null) for (x in rawSides) sides.push(Std.int(x));
        var game = new chimera.codename.CnGame(null, pack, sides);
        pack.game = game;

        var names:Array<String> = [];
        var evs:Array<Dynamic> = (song != null && song.events != null) ? song.events : [];
        for (e in evs)
        {
            if (e == null) continue;
            var n = Std.string(e.name);
            if (!names.contains(n)) names.push(n);
            game.events.push({name: e.name, time: e.time, params: e.params != null ? e.params : []});
        }
        game.events.sort(function(a, b) { var ta:Float = a.time, tb:Float = b.time; return ta < tb ? 1 : (ta > tb ? -1 : 0); });

        // Reemplazos nativos de Chimera: modchart.xml (VCModchart) y multikey (motor).
        pack.skipFiles = ["vcModcharts.hx", "modchartManager.hx", "multikey.hx", "controlsCheck.hx", "characterAndStageChanges.hx", "Set Key Count.hx"];
        // Créditos: si la canción trae credits.json los muestra el popup nativo (chimera.ui.SongCredits) y se omite el script del mod.
        if (chimera.ui.SongCredits.exists(songFmt, diff, mod)) pack.skipFiles.push("vcSongCredits.hx");
        pack.installSkippedShims();

        var mgr = HScriptManager.instance;
        var nts:Array<String> = [];
        var rawNts:Array<Dynamic> = (song != null && song.noteTypes != null) ? song.noteTypes : [];
        for (x in rawNts) if (x != null) nts.push(Std.string(x));
        var files = chimera.codename.CnScriptPack.collectSongScripts(mod, rel, nextSong.stage, names, nts);
        var loaded = 0;
        for (f in files)
        {
            if (pack.isSkipped(f)) { trace('[LoadingState] Codename: $f reemplazado por Chimera (nativo)'); continue; }
            var relPath = StringTools.replace(f, Mods.getModsFolder(), "");
            var id = "cn_" + HScriptManager.sanitizeScriptId(relPath);
            if (mgr.loadCodenameScript(id, f, pack))
            {
                loaded++;
                preloadedData.loadedScriptIds.push(id);
                pendingSongScriptOnCreates.push(id);
            }
            else trace('[LoadingState] Codename: fallo al cargar $f');
        }
        mgr.importingCodenameDone(pack);
        trace('[LoadingState] Codename: $loaded script(s) de canción (${files.length} encontrados, ${game.events.length} eventos)');
    }

    // Psych carga los scripts de eventos en create(): reciben onCreate, onCreatePost, onCountdownStarted y onSongStart.
    // Con carga lazy se re-entregan acá, en orden y sincrónicamente, los que ya pasaron.
    static function _loadEventScriptLate(id:String, path:String):Void
    {
        var ps = chimera.states.PlayState.instance;
        if (ps == null) { HScriptManager.instance.loadScript(id, path); return; }
        var mgr = HScriptManager.instance;
        if (!mgr.loadScript(id, path, false) || !mgr.isActive(id)) return;
        try { mgr.call(id, "onCreate", HScriptManager.EMPTY_ARGS); } catch (e:Dynamic) { trace('[LoadingState] onCreate tardío de $id: $e'); }
        try { mgr.call(id, "onCreatePost", HScriptManager.EMPTY_ARGS); } catch (e:Dynamic) { trace('[LoadingState] onCreatePost tardío de $id: $e'); }
        if (ps.hasStartedCountdown())
            try { mgr.call(id, "onCountdownStarted", HScriptManager.EMPTY_ARGS); } catch (e:Dynamic) {}
        if (ps.hasSongStarted())
            try { mgr.call(id, "onSongStart", HScriptManager.EMPTY_ARGS); } catch (e:Dynamic) {}
    }

    // Caché negativa de la carga on-demand: evita volver a sondear el disco por cada evento o nota sin script propio.
    // Se limpia en taskInit.
    static var _onDemandMissing:Map<String, Bool> = new Map();

    public static function resetOnDemandCache():Void
        _onDemandMissing = new Map();

    public static function loadEventScriptOnDemand(eventName:String):Bool
    {
        if (eventName == null || eventName.length == 0) return false;
        var id = "event_" + HScriptManager.sanitizeScriptId(eventName);
        if (HScriptManager.instance.isActive(id)) return true;
        if (_onDemandMissing.exists(id)) return false;

        var folders = buildFolderList(['events/', 'scripts/events/', 'custom_events/']);
        var variants = buildNameVariants(eventName);

        for (folder in folders)
        {
            var folderFull = folder.endsWith("/") ? folder : folder + "/";
            if (!FileSystem.exists(folderFull)) continue;

            for (variant in variants)
            {
                for (ext in [".hx", ".lua"])
                {
                    var path = folderFull + variant + ext;
                    if (FileSystem.exists(path))
                    {
                        _loadEventScriptLate(id, path);
                        trace('[LoadingState] Event script cargado ON-DEMAND real: $id <- $path');
                        break;
                    }
                }
                if (HScriptManager.instance.isActive(id)) break;
            }
            if (HScriptManager.instance.isActive(id)) break;

            if (!HScriptManager.instance.isActive(id))
            {
                try
                {
                    var targetId = HScriptManager.sanitizeScriptId(eventName);
                    for (file in FileSystem.readDirectory(folderFull))
                    {
                        var lowerFile = file.toLowerCase();
                        var isLua = lowerFile.endsWith(".lua");
                        var isHx  = lowerFile.endsWith(".hx");
                        if (!isLua && !isHx) continue;
                        var fname = file.substr(0, file.length - (isLua ? 4 : 3));
                        if (HScriptManager.sanitizeScriptId(fname) == targetId)
                        {
                            _loadEventScriptLate(id, folderFull + file);
                            trace('[LoadingState] Event cargado ON-DEMAND (match normalizado) real: $id <- ${folderFull}${file}');
                            break;
                        }
                    }
                }
                catch(e:Dynamic) {}
            }
            if (HScriptManager.instance.isActive(id)) break;

            if (!HScriptManager.instance.isActive(id))
            {
                try
                {
                    var rawPrefix = eventName;
                    var sepIdx = -1;
                    for (sep in ["-", "_", " "])
                    {
                        var idx = rawPrefix.indexOf(sep);
                        if (idx > 0 && (sepIdx == -1 || idx < sepIdx)) sepIdx = idx;
                    }
                    if (sepIdx > 0)
                    {
                        var prefixTargetId = HScriptManager.sanitizeScriptId(rawPrefix.substr(0, sepIdx));
                        for (file in FileSystem.readDirectory(folderFull))
                        {
                            var lowerFile = file.toLowerCase();
                            var isLua = lowerFile.endsWith(".lua");
                            var isHx  = lowerFile.endsWith(".hx");
                            if (!isLua && !isHx) continue;
                            var fname = file.substr(0, file.length - (isLua ? 4 : 3));
                            if (HScriptManager.sanitizeScriptId(fname) == prefixTargetId)
                            {
                                _loadEventScriptLate(id, folderFull + file);
                                trace('[LoadingState] Event cargado ON-DEMAND (match por prefijo real "${rawPrefix.substr(0, sepIdx)}"): $id <- ${folderFull}${file}');
                                break;
                            }
                        }
                    }
                }
                catch(e:Dynamic) {}
            }
            if (HScriptManager.instance.isActive(id)) break;
        }

        if (!HScriptManager.instance.isActive(id)) _onDemandMissing.set(id, true);
        return HScriptManager.instance.isActive(id);
    }

    /**
     * Note types con onCreate pendiente: se dispara con el chart completo (PlayState.flushPendingNoteTypeOnCreates),
     * porque hay scripts que recorren unspawnNotes entero en onCreate.
     */
    public static var pendingNoteTypeOnCreates:Array<String> = [];

    public static function loadNoteTypeScriptOnDemand(noteType:String):Bool
    {
        if (noteType == null || noteType.length == 0 || noteType == "Normal") return false;
        var id = "notetype_" + HScriptManager.sanitizeScriptId(noteType);
        if (_onDemandMissing.exists(id)) return false;
        if (HScriptManager.instance.isActive(id))
        {
            return true;
        }

        var folders = buildFolderList(['notetypes/', 'scripts/notetypes/', 'custom_notetypes/']);
        var variants = buildNameVariants(noteType);

        for (folder in folders)
        {
            var folderFull = folder.endsWith("/") ? folder : folder + "/";
            if (!FileSystem.exists(folderFull)) continue;

            for (variant in variants)
            {
                for (ext in [".hx", ".lua"])
                {
                    var path = folderFull + variant + ext;
                    if (FileSystem.exists(path))
                    {
                        // callOnCreate=false: onCreate se dispara después, vía flushPendingNoteTypeOnCreates.
                        HScriptManager.instance.loadScript(id, path, false);
                        if (HScriptManager.instance.isActive(id) && !pendingNoteTypeOnCreates.contains(id))
                            pendingNoteTypeOnCreates.push(id);
                        trace('[LoadingState] NoteType cargado ON-DEMAND real: $id <- $path');
                        break;
                    }
                }
                if (HScriptManager.instance.isActive(id)) break;
            }
            if (HScriptManager.instance.isActive(id)) break;

            if (!HScriptManager.instance.isActive(id))
            {
                try
                {
                    var targetId = HScriptManager.sanitizeScriptId(noteType);
                    for (file in FileSystem.readDirectory(folderFull))
                    {
                        var lowerFile = file.toLowerCase();
                        var isLua = lowerFile.endsWith(".lua");
                        var isHx  = lowerFile.endsWith(".hx");
                        if (!isLua && !isHx) continue;
                        var fname = file.substr(0, file.length - (isLua ? 4 : 3));
                        if (HScriptManager.sanitizeScriptId(fname) == targetId)
                        {
                            HScriptManager.instance.loadScript(id, folderFull + file, false);
                            if (HScriptManager.instance.isActive(id) && !pendingNoteTypeOnCreates.contains(id))
                                pendingNoteTypeOnCreates.push(id);
                            trace('[LoadingState] NoteType cargado ON-DEMAND (match normalizado) real: $id <- ${folderFull}${file}');
                            break;
                        }
                    }
                }
                catch(e:Dynamic) {}
            }
            if (HScriptManager.instance.isActive(id)) break;
        }

        if (!HScriptManager.instance.isActive(id))
        {
            _onDemandMissing.set(id, true);
            trace('[LoadingState] NoteType sin script: "$noteType" (se usa el comportamiento nativo si existe)');
        }

        return HScriptManager.instance.isActive(id);
    }

    function taskLoadEventScripts():Void
    {
        // Sin precarga: los scripts de evento se cargan con loadEventScriptOnDemand(), que PlayState.triggerEvent()
        // llama la primera vez que aparece cada evento (como Psych).
    }

    function taskLoadNoteTypeScripts():Void
    {
        // Sin precarga: loadNoteTypeScriptOnDemand() carga el script cuando aparece la primera nota de ese tipo
        // (goodNoteHit/noteMiss en PlayState).
    }

    function taskLoadStageScript():Void
    {
        var stageName = preloadedData.stage;
        var exts      = [".hx", ".lua"];
        var bases     = [
            'stages/$stageName/$stageName',
            'stages/$stageName',
            // otherScripts/$stageName puede contener el script completo del stage; el de stages/ puede ser solo un stub.
            'otherScripts/$stageName',
            'data/stages/$stageName' // Codename: script de stage junto a su .xml
        ];

        // Se restringe al mod activo: sin modDir, Paths.modFolderPath recorre todos los mods instalados y puede
        // cargar el script de stage de otro mod con el mismo nombre.
        var activeModDir = chimera.backend.ModContext.activeModDir;

        for (base in bases)
        {
            var foundForThisBase = false;
            for (ext in exts)
            {
                if (foundForThisBase) break;
                var candidates = [
                    Paths.modFolderPath(base + ext, activeModDir),
                    Paths.getPreloadPath(base + ext)
                ];
                for (path in candidates)
                {
                    if (path == null || !FileSystem.exists(path)) continue;
                    // El id incluye la carpeta base: stages/X.hx y otherScripts/X.lua pueden coexistir y se cargan ambos.
                    var idSuffix = base.indexOf("otherScripts") != -1 ? "_other" : "";
                    var id = "stage_" + HScriptManager.sanitizeScriptId(stageName) + idSuffix;
                    if (!HScriptManager.instance.isActive(id))
                    {
                        // callOnCreate=false: PlayState dispara onCreate/onCreatePost del stage después de spawnCharacters()
                        // (sin personajes, getObjectOrder("boyfriend") devuelve -1 y los setObjectOrder relativos quedan mal).
                        if (HScriptManager.instance.loadScript(id, path, false))
                        {
                            preloadedData.loadedScriptIds.push(id);
                            pendingSongScriptOnCreates.push(id);
                        }
                    }
                    foundForThisBase = true;
                    break;
                }
            }
        }
    }

    function queuePrecacheAction(key:String, action:Void->Void):Void
    {
        if (key == null || key.length == 0 || action == null || queuedPrecacheKeys.exists(key)) return;
        queuedPrecacheKeys.set(key, true);
        queuedPrecacheActions.push(action);
        queuedPrecacheActive = true;
    }

    function queuePrecacheImage(key:String):Void
    {
        if (key == null || key.length == 0) return;
        var asset = key;
        queuePrecacheAction("image:" + asset, function() {
            try { Paths.image(asset); } catch (e:Dynamic) {}
        });
    }

    function queuePrecacheSound(key:String):Void
    {
        if (key == null || key.length == 0) return;
        var asset = key;
        queuePrecacheAction("sound:" + asset, function() {
            try { Paths.sound(asset); } catch (e:Dynamic) {}
        });
    }

    function queuePrecacheCharacterTexture(key:String):Void
    {
        if (key == null || key.length == 0) return;
        var texture = key;
        queuePrecacheAction("character:" + texture, function() {
            try { precacheCharacterTexture(texture); } catch (e:Dynamic) {}
        });
    }

    function taskLoadModScripts():Void
    {
        var folders = buildFolderList(['scripts/']);
        #if debug trace('[taskLoadModScripts DEBUG] folders reales a procesar: $folders'); #end
        // onCreate se difiere a PlayState: sin él, makeLuaText/makeLuaSprite no crean nada.
        // Orden de Psych: scripts/ globales -> stage -> canción; onCreatePost al final.
        var globalIds:Array<String> = [];
        for (folder in folders)
        {
            var existsReal = FileSystem.exists(folder);
            #if debug trace('[taskLoadModScripts DEBUG] ¿existe "$folder"? -> $existsReal'); #end
            if (existsReal)
                for (id in HScriptManager.instance.loadAllScriptsFromFolder(folder, "mod_", false))
                    if (!globalIds.contains(id)) globalIds.push(id);
        }
        if (globalIds.length > 0)
        {
            for (id in globalIds) pendingSongScriptOnCreates.remove(id);
            pendingSongScriptOnCreates = globalIds.concat(pendingSongScriptOnCreates);
            if (preloadedData != null) for (id in globalIds) if (!preloadedData.loadedScriptIds.contains(id)) preloadedData.loadedScriptIds.push(id);
        }
    }

    // Precarga las imágenes literales de makeLuaSprite/makeAnimatedLuaSprite de los eventos del chart (máx. 20):
    // esos scripts crean el sprite recién en onEvent y decodificar en pleno gameplay da tirones.
    function precacheEventScriptImages():Void
    {
        try
        {
            var names = new Map<String, Bool>();
            for (ev in preloadedData.events) if (ev != null && ev.name != null) names.set(Std.string(ev.name), true);
            var re = ~/make(?:Animated)?LuaSprite\s*\(\s*['"][^'"]*['"]\s*,\s*['"]([^'"]+)['"]/g;
            var imgs:Array<String> = [];
            var folders = buildFolderList(['custom_events/']);
            for (name in names.keys())
            {
                for (folder in folders)
                {
                    var base = folder.endsWith("/") ? folder : folder + "/";
                    var found:String = null;
                    for (ext in [".lua", ".hx"]) if (FileSystem.exists(base + name + ext)) { found = base + name + ext; break; }
                    if (found == null) continue;
                    var src = File.getContent(found);
                    var pos = 0;
                    while (re.matchSub(src, pos))
                    {
                        var img = re.matched(1);
                        if (img.length > 0 && !imgs.contains(img)) imgs.push(img);
                        var mp = re.matchedPos();
                        pos = mp.pos + mp.len;
                    }
                    break;
                }
                if (imgs.length >= 20) break;
            }
            var n = 0;
            for (img in imgs)
            {
                if (n >= 20) break;
                queuePrecacheImage(img);
                n++;
            }
            if (n > 0) trace('[LoadingState] Imágenes de eventos en cola de precarga: $n');
        }
        catch (e:Dynamic) { trace('[LoadingState] precacheEventScriptImages: $e'); }
    }

    function taskPrecacheScriptAssets():Void
    {
        if (nextSong == null) return;

        var songFmt = Paths.formatToSongPath(nextSong.song);

        // Límite de seguridad: precacheImages/precacheSounds los pueblan los scripts del mod y pueden crecer mucho.
        var maxAutoPrecache = 30;
        var precachedCount = 0;
        for (img in preloadedData.precacheImages)
        {
            if (precachedCount >= maxAutoPrecache)
            {
                trace('[LoadingState] taskPrecacheScriptAssets: límite real de $maxAutoPrecache imágenes alcanzado en precacheImages (poblado dinámicamente por scripts del mod) — se detiene el precacheo automático (protección real contra picos de carga).');
                break;
            }
            trace('[LoadingState] taskPrecacheScriptAssets: precacheImages en cola "$img"...');
            queuePrecacheImage(img);
            precachedCount++;
        }
        for (snd in preloadedData.precacheSounds)
            queuePrecacheSound(snd);

        precacheEventScriptImages();
        precacheVSliceScriptAssets();

        var imgFolders = buildFolderList(['songs/$songFmt/images/', 'songs/$songFmt/']);
        // Máximo por carpeta: decodificar de una vez todas las imágenes de la canción provoca un pico de memoria
        // que puede terminar en crash nativo con mods pesados.
        var maxImagesPerFolder = 20;
        for (folder in imgFolders)
        {
            if (!FileSystem.exists(folder)) continue;
            try
            {
                var imgCount = 0;
                for (file in FileSystem.readDirectory(folder))
                {
                    if (imgCount >= maxImagesPerFolder)
                    {
                        trace('[LoadingState] taskPrecacheScriptAssets: límite real de $maxImagesPerFolder imágenes alcanzado en "$folder" — se detiene el precacheo automático para esta carpeta (protección real contra picos de carga con mods muy pesados).');
                        break;
                    }

                    // Los creadores de mods desactivan archivos renombrándolos ("fondo.png.disabled", ".old"): no se precachean.
                    var lowerName = file.toLowerCase();
                    if (lowerName.indexOf("disabled") != -1 || lowerName.indexOf(".old") != -1 || lowerName.indexOf(".bak") != -1 || lowerName.indexOf("backup") != -1)
                    {
                        trace('[LoadingState] taskPrecacheScriptAssets: archivo real "$file" parece desactivado/de respaldo — omitido del precacheo automático.');
                        continue;
                    }

                    if (file.endsWith(".png") || file.endsWith(".jpg"))
                    {
                        var fullPath = folder + file;

                        // Se descartan archivos de menos de 100 bytes: una imagen corrupta/truncada puede crashear el decodificador
                        // nativo de PNG/JPG, fuera del alcance de try/catch.
                        try
                        {
                            var fileSize = FileSystem.stat(fullPath).size;
                            if (fileSize < 100)
                            {
                                trace('[LoadingState] taskPrecacheScriptAssets: archivo real "$file" con tamaño sospechoso (${fileSize} bytes) — probablemente corrupto/vacío, omitido del precacheo automático.');
                                continue;
                            }
                        }
                        catch (e:Dynamic)
                        {
                            trace('[LoadingState] taskPrecacheScriptAssets: no se pudo leer el tamaño real de "$file" — omitido del precacheo automático por seguridad.');
                            continue;
                        }

                        var key = folder + file.substr(0, file.lastIndexOf("."));
                        trace('[LoadingState] taskPrecacheScriptAssets: imagen real en cola "$fullPath" (tamaño: ${FileSystem.stat(fullPath).size} bytes)...');
                        queuePrecacheImage(key);
                        imgCount++;
                    }
                }
            }
            catch(e:Dynamic) {}
        }
    }

    function taskFinish():Void
    {
        trace('[LoadingState] Pipeline completo. Scripts activos: ${HScriptManager.instance.getActiveScripts().length}');
        // Pequeño delay visual para que la barra llegue al 100%
        new FlxTimer().start(0.3, function(_) { readyToSwitch = true; });
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        try { updateFx(elapsed); } catch (e:Dynamic) {}

        if (!errorOccurred && loadingText != null)
        {
            dotTimer += elapsed;
            if (dotTimer >= 0.35)
            {
                dotTimer = 0;
                dots = (dots + 1) % 4;
                var d = ""; for (i in 0...dots) d += ".";
                loadingText.text = "CARGANDO" + d;
            }
        }

        if (!readyToSwitch && !errorOccurred && taskIndex < tasks.length)
        {
            taskTimer += elapsed;
            if (taskTimer >= TASK_INTERVAL)
            {
                taskTimer = 0;
                if (queuedPrecacheActive)
                {
                    var totalQueued = queuedPrecacheActions.length;
                    if (queuedPrecacheIndex < totalQueued)
                    {
                        var action = queuedPrecacheActions[queuedPrecacheIndex++];
                        try { action(); }
                        catch (e:Dynamic) { trace('[LoadingState] Error en recurso precargado: $e'); }
                        setProgress((taskIndex + queuedPrecacheIndex / totalQueued) / tasks.length);
                    }
                    if (queuedPrecacheIndex >= queuedPrecacheActions.length)
                    {
                        queuedPrecacheActions = [];
                        queuedPrecacheIndex = 0;
                        queuedPrecacheKeys = new Map();
                        queuedPrecacheActive = false;
                        taskIndex++;
                        setProgress(taskIndex / tasks.length);
                    }
                }
                else
                {
                    var task = tasks[taskIndex];
                    setStatus(task.label);
                    try { task.fn(); }
                    catch(e:Dynamic)
                    {
                        trace('[LoadingState] Error en tarea "${task.label}": $e');
                    }
                    if (!queuedPrecacheActive) taskIndex++;

                    setProgress(taskIndex / tasks.length);
                }
            }
        }

        if (readyToSwitch)
        {
            readyToSwitch = false;
            _switchInProgress = false;
            // Libera la segunda capa de caché (lo que esta carga no reutilizó), como FunkinCache de Codename.
            chimera.backend.CacheManager.clearSecondLayer();
            try
            {
                if (errorOccurred || nextSong == null)
                {
                    if (!PlayState.finishEditorTest()) FlxG.switchState(() -> new FreeplayState());
                }
                else
                    FlxG.switchState(() -> new PlayState());
            }
            catch(e:Dynamic)
            {
                trace('[LoadingState] Error cambiando a PlayState: $e');
                if (!PlayState.finishEditorTest()) FlxG.switchState(() -> new FreeplayState());
            }
        }
    }

    static function buildFolderList(relatives:Array<String>):Array<String>
    {
        var result:Array<String> = [];
        for (rel in relatives)
        {
            for (mod in chimera.backend.ModContext.getRelevantMods())
            {
                var p = Mods.getModsFolder() + mod + '/' + rel;
                if (!result.contains(p)) result.push(p);
            }
            var base = Paths.getPreloadPath(rel);
            if (!result.contains(base)) result.push(base);
        }
        return result;
    }

    /**
     * Genera variantes plausibles de nombre de archivo a partir de un noteType/evento
     * del chart, para tolerar diferencias de espacios/guiones entre el JSON y el archivo.
     * Ej: "Hurt Note" -> ["Hurt Note", "HurtNote", "Hurt_Note", "Hurt-Note", "hurtnote", ...]
     */
    static function buildNameVariants(raw:String):Array<String>
    {
        var variants:Array<String> = [];
        function addUnique(s:String) if (s.length > 0 && !variants.contains(s)) variants.push(s);

        addUnique(raw);
        addUnique(raw.replace(" ", ""));
        addUnique(raw.replace(" ", "_"));
        addUnique(raw.replace(" ", "-"));
        addUnique(raw.toLowerCase());
        addUnique(raw.toLowerCase().replace(" ", ""));
        addUnique(raw.toLowerCase().replace(" ", "_"));
        addUnique(raw.toLowerCase().replace(" ", "-"));
        addUnique(raw.toUpperCase());

        return variants;
    }

    public static var nextSongModDir:String = null;

    static var _switchInProgress:Bool = false;
    /** Libera el candado de carga: un reinicio explícito no debe ser ignorado por una carga anterior colgada. */
    public static function releaseSwitchLock():Void
    {
        if (_switchInProgress) trace('[LoadingState] Candado de carga liberado para reiniciar.');
        _switchInProgress = false;
    }

    public static function loadAndSwitch(song:SwagSong, ?modDir:String):Void
    {
        // loadAndSwitch es el único punto de entrada: el lock evita que el pipeline corra dos veces para una canción.
        if (_switchInProgress)
        {
            trace('[LoadingState] loadAndSwitch: ya hay una carga en curso real, ignorando llamada duplicada.');
            return;
        }
        _switchInProgress = true;

        if (song == null)
        {
            trace('[LoadingState] loadAndSwitch: song es null!');
            _switchInProgress = false;
            FlxG.switchState(() -> new FreeplayState());
            return;
        }

        preloadedData = null;

        nextSong      = song;
        nextSongModDir = modDir;
        PlayState.SONG = song;

        // Limita toda la búsqueda posterior de scripts/assets al mod de esta canción (evita colisiones entre mods).
        chimera.backend.ModContext.setActive(modDir);

        FlxG.switchState(() -> new LoadingState());

        // Watchdog: si tras 8 s el lock sigue activo (pipeline fallido o colgado), se libera para permitir reiniciar.
        // Una carga normal termina en 1-3 s.
        haxe.Timer.delay(function() {
            if (_switchInProgress)
            {
                trace('[LoadingState] Watchdog real: _switchInProgress seguía true tras 8s — forzando reset para evitar bloqueo permanente.');
                _switchInProgress = false;
            }
        }, 8000);
    }

    public static function requestPrecacheImage(path:String):Void
    {
        if (preloadedData != null && !preloadedData.precacheImages.contains(path))
            preloadedData.precacheImages.push(path);
    }

    public static function requestPrecacheSound(path:String):Void
    {
        if (preloadedData != null && !preloadedData.precacheSounds.contains(path))
            preloadedData.precacheSounds.push(path);
    }

    public static function getEventsByName(name:String):Array<SongEvent>
    {
        if (preloadedData == null) return [];
        return preloadedData.events.filter(function(e) return e.name == name);
    }

    public static function getAllEvents():Array<SongEvent>
    {
        if (preloadedData == null) return [];
        var copy = preloadedData.events.copy();
        copy.sort(function(a, b) return Std.int(a.time - b.time));
        return copy;
    }
}
