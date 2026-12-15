package chimera.states;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSprite;
import flixel.group.FlxGroup;
import flixel.group.FlxSpriteGroup;
import flixel.sound.FlxSound;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.math.FlxMath;
import chimera.ui.HealthIcon;
import chimera.backend.*;
import chimera.ui.CustomFadeTransition;
using StringTools;

typedef FreeplaySongInfo = {
    var name:String;
    var modDir:String;
    var difficulties:Array<String>;
    var baseJsonExists:Bool;
    // Variaciones de V-Slice leídas de metadata.json ("erect", "pico"); la primera siempre es "" (variación base).
    var variations:Array<String>;
}

class FreeplayState extends FlxState
{
    public static var previewMusicRef:FlxSound = null;
    public static var keepPreviewForTitle:Bool = false;
    public static var previewSongRef:String = "";
    public static var previewModRef:String = "";
    public static var focusSong:String = null;
    public static var focusMod:String = null;

    var menuF:FlxSprite;
    var darkOverlay:FlxSprite;
    var bgGradient:FlxSprite;

    var detailBg:FlxSprite;
    var songTitle:FlxText;
    var bpmText:FlxText;
    var diffText:FlxText;
    var scoreText:FlxText;
    var accuracyText:FlxText;
    var fcText:FlxText;
    var instructionsText:FlxText;
    var modText:FlxText;
    var modStatsText:FlxText;
    var noSongsText:FlxText;

    var songs:Array<FreeplaySongInfo> = [];
    var curSelected:Int = 0;
    var curDifficulty:Int = 0;
    /** Última dificultad elegida con izquierda/derecha; sobrevive al cambio de canción y a salir de Freeplay. */
    static var lastDifficultyName:String = null;
    var difficulties:Array<String> = ["easy", "normal", "hard"];
    var availableDifficulties:Array<String> = [];
    // "difficulties" de la week de cada canción (clave nombre@mod), con los nombres de Psych.
    var songWeekDiffs:Map<String, String> = new Map();
    var curVariation:Int = 0;
    var availableVariations:Array<String> = [""];
    var variationText:FlxText;

    var previewMusic:FlxSound;
    var previewTimer:FlxTimer;
    var previewMusicTween:FlxTween = null;
    var targetColor:FlxColor = FlxColor.fromRGB(20, 20, 35);

    // Carrusel vertical de tarjetas. Las posiciones no se envuelven (scrollTarget puede pasar de songs.length o ser
    // negativo): así el paso de la última canción a la primera se desliza un lugar en vez de recorrer toda la lista.
    var cardLayer:FlxGroup;
    var cards:Map<Int, chimera.ui.FreeplaySongCard> = new Map();
    var particles:chimera.ui.RoundParticles;
    var scrollPos:Float = 0;
    var scrollTarget:Int = 0;
    var settleT:Float = 0;
    var pendingIcon:Bool = false;
    var modLabel:FlxText;
    var counterText:FlxText;
    var cardFont:String = "_sans";
    var curSongColor:FlxColor = FlxColor.fromRGB(180, 80, 255);
    var holdDir:Int = 0;
    var holdT:Float = 0;
    var kickFired:Bool = false;
    var audioLevel:Float = 0;
    var ambientT:Float = 0;
    static inline var CAR_X:Float = 430;
    static inline var CAR_Y:Float = 404;
    static inline var CAR_SPACING:Float = 228;
    static inline var SEL_SCALE:Float = 1.6;
    static inline var NB_SCALE:Float = 0.9;

    var visualizer:chimera.ui.AudioVisualizer;
    var lineWidth:Float = 5;
    var lineSpacing:Float = 1.8;

    var bassKickIntensity:Float = 0;
    var bassAvg:Float = 0;
    var kickCooldown:Float = 0;
    var bigIcon:HealthIcon;
    var bigIconBase:Float = 1;
    var bigIconHalo:FlxSprite;
    var nowPlayingText:FlxText;
    var detailAccent:FlxSprite;
    var fxT:Float = 0;
    static inline var BIG_ICON_SIZE:Int = 104;
    var chartInfoLabel:FlxText;
    var chartInfoText1:FlxText;
    var chartInfoText2:FlxText;
    var chartInfoTimer:FlxTimer;
    static var chartInfoCache:Map<String, {bpm:String, notes:Int, secs:Float, level:Int}> = new Map();
    var liveBg:chimera.ui.LiveBackground;
    var entranceT:Float = 0;
    var bassKickDecay:Float = 0.93;
    var lastBassKick:Float = 0;

    var previewDelayTimer:FlxTimer;
    var currentPreviewSong:String = "";
    var currentPreviewMod:String = "";
    var pendingSongName:String = "";
    var pendingModDir:String = "";
    var isWaitingForPreview:Bool = false;

    override public function create():Void
    {
        super.create();
        FlxG.autoPause = false;

        #if DISCORD_ALLOWED
        DiscordClient.setFreeplayPresence();
        #end

        // Freeplay solo usa la preview: se corta la música de menú persistente que viene de otros estados.
        chimera.backend.AudioManager.stopMusic();
        if (previewMusicRef != null && previewMusicRef.playing)
        {
            previewMusic = previewMusicRef;
            previewMusic.persist = false;
            currentPreviewSong = previewSongRef;
            currentPreviewMod = previewModRef;
        }
        else previewMusicRef = null;

        Mods.loadAllMods();
        WeekData.ensureWeeksLoaded();
        buildSongListFromMods();

        curSelected = ClientPrefs.lastFreeplaySongIndex;
        if (curSelected < 0 || curSelected >= songs.length) curSelected = 0;
        if (focusSong != null)
        {
            var fs = focusSong.toLowerCase();
            for (i in 0...songs.length)
                if (songs[i].name.toLowerCase() == fs && (focusMod == null || songs[i].modDir == focusMod)) { curSelected = i; break; }
            focusSong = null;
            focusMod = null;
        }
        else if (focusMod != null)
        {
            for (i in 0...songs.length) if (songs[i].modDir == focusMod) { curSelected = i; break; }
            focusMod = null;
        }

        menuF = new FlxSprite();
        var img = Paths.image("MenuF");
        if (img != null) {
            menuF.loadGraphic(img);
            menuF.setGraphicSize(FlxG.width, FlxG.height);
            menuF.updateHitbox();
        } else {
            menuF.makeGraphic(FlxG.width, FlxG.height, FlxColor.fromRGB(20, 20, 35));
        }
        menuF.scrollFactor.set();
        menuF.antialiasing = ClientPrefs.globalAntialiasing;
        add(menuF);

        darkOverlay = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
        darkOverlay.alpha = 0.25;
        darkOverlay.scrollFactor.set();
        add(darkOverlay);

        liveBg = new chimera.ui.LiveBackground(false);
        add(liveBg);

        bgGradient = new FlxSprite(0, FlxG.height - 200);
        bgGradient.makeGraphic(FlxG.width, 200, FlxColor.fromRGB(0, 0, 0, 180));
        bgGradient.scrollFactor.set();
        add(bgGradient);

        // Tarjetas y partículas debajo de la barra superior y del panel de detalle.
        cardLayer = new FlxGroup();
        add(cardLayer);
        particles = new chimera.ui.RoundParticles(ClientPrefs.lowQuality ? 28 : 56);
        add(particles);

        var topBar = new FlxSprite().makeGraphic(FlxG.width, 60, FlxColor.fromRGB(15, 15, 25, 220));
        add(topBar);
        var topLine = new FlxSprite(0, 60).makeGraphic(FlxG.width, 3, FlxColor.fromRGB(180, 80, 255));
        add(topLine);

        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";
        cardFont = font;

        var titleLabel = new FlxText(30, 5, 400, "FREEPLAY", 42);
        titleLabel.setFormat(font, 42, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.fromRGB(100, 0, 180));
        titleLabel.updateHitbox();
        add(titleLabel);

        var infoX = FlxG.width - 440;
        modText = new FlxText(infoX, 18, 420, " ", 16);
        modText.setFormat(font, 16, FlxColor.fromRGB(130, 100, 180), RIGHT);
        modText.updateHitbox();
        add(modText);
        modStatsText = new FlxText(infoX, 36, 420, " ", 16);
        modStatsText.setFormat(font, 16, FlxColor.fromRGB(130, 100, 180), RIGHT);
        modStatsText.updateHitbox();
        add(modStatsText);

        detailBg = new FlxSprite(FlxG.width - 420, 80).makeGraphic(420, FlxG.height - 80, FlxColor.fromRGB(10, 10, 20, 200));
        add(detailBg);
        var detailLine = new FlxSprite(FlxG.width - 420, 80).makeGraphic(3, FlxG.height - 80, FlxColor.WHITE);
        detailLine.color = FlxColor.fromRGB(180, 80, 255);
        add(detailLine);
        detailAccent = detailLine;

        try
        {
            bigIconHalo = new FlxSprite().loadGraphic(SplashState.glowGraphic(128));
            bigIconHalo.blend = openfl.display.BlendMode.ADD;
            bigIconHalo.alpha = 0.35;
            bigIconHalo.color = FlxColor.fromRGB(180, 80, 255);
            bigIconHalo.scale.set(1.5, 1.5);
            bigIconHalo.updateHitbox();
            bigIconHalo.x = FlxG.width - 410 + BIG_ICON_SIZE / 2 - bigIconHalo.width / 2;
            bigIconHalo.y = 90 + BIG_ICON_SIZE / 2 - bigIconHalo.height / 2;
            add(bigIconHalo);
        }
        catch (e:Dynamic) { bigIconHalo = null; }

        var safeWidth = Math.max(FlxG.width, 1);
        songTitle = new FlxText(FlxG.width - 410 + BIG_ICON_SIZE + 14, 96, 410 - BIG_ICON_SIZE - 24, " ", 30);
        songTitle.setFormat(font, 30, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
        songTitle.wordWrap = true;
        songTitle.updateHitbox();
        add(songTitle);

        createFullWidthSpectrum();

        bpmText = new FlxText(FlxG.width - 410, 165, safeWidth, " ", 22);
        bpmText.setFormat(font, 22, FlxColor.fromRGB(200, 200, 200), LEFT);
        bpmText.updateHitbox();
        bpmText.visible = false; // sin uso: lo reemplaza nowPlayingText
        add(bpmText);

        nowPlayingText = new FlxText(FlxG.width - 410 + BIG_ICON_SIZE + 14, 170, 410 - BIG_ICON_SIZE - 24, " ", 16);
        nowPlayingText.setFormat(font, 16, FlxColor.fromRGB(200, 150, 255), LEFT);
        add(nowPlayingText);

        var divider1 = new FlxSprite(FlxG.width - 410, 200).makeGraphic(390, 2, FlxColor.fromRGB(80, 80, 100));
        add(divider1);

        var scoreLabel = new FlxText(FlxG.width - 410, 215, 400, "MEJOR PUNTAJE", 18);
        scoreLabel.setFormat(font, 18, FlxColor.fromRGB(180, 80, 255), LEFT);
        scoreLabel.updateHitbox();
        add(scoreLabel);

        scoreText = new FlxText(FlxG.width - 410, 240, 400, "0", 32);
        scoreText.setFormat(font, 32, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
        scoreText.updateHitbox();
        add(scoreText);

        accuracyText = new FlxText(FlxG.width - 410, 285, safeWidth, " ", 24);
        accuracyText.setFormat(font, 24, FlxColor.fromRGB(200, 200, 200), LEFT);
        accuracyText.updateHitbox();
        add(accuracyText);

        fcText = new FlxText(FlxG.width - 410, 318, safeWidth, " ", 24);
        fcText.setFormat(font, 24, FlxColor.fromRGB(255, 220, 50), LEFT);
        fcText.updateHitbox();
        add(fcText);

        var divider2 = new FlxSprite(FlxG.width - 410, 355).makeGraphic(390, 2, FlxColor.fromRGB(80, 80, 100));
        add(divider2);

        var diffLabel = new FlxText(FlxG.width - 410, 370, 400, "DIFICULTAD", 18);
        diffLabel.setFormat(font, 18, FlxColor.fromRGB(180, 80, 255), LEFT);
        diffLabel.updateHitbox();
        add(diffLabel);

        diffText = new FlxText(FlxG.width - 410, 395, 400, "NORMAL", 30);
        diffText.setFormat(font, 30, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
        diffText.updateHitbox();
        add(diffText);

        // Solo visible cuando la canción seleccionada tiene más de una variación.
        variationText = new FlxText(FlxG.width - 410, 435, 400, "", 20);
        variationText.setFormat(font, 20, FlxColor.fromRGB(200, 200, 255), LEFT, OUTLINE, FlxColor.BLACK);
        variationText.updateHitbox();
        add(variationText);

        var divider3 = new FlxSprite(FlxG.width - 410, 462).makeGraphic(390, 2, FlxColor.fromRGB(80, 80, 100));
        add(divider3);
        chartInfoLabel = new FlxText(FlxG.width - 410, 472, 400, "INFO DEL CHART", 18);
        chartInfoLabel.setFormat(font, 18, FlxColor.fromRGB(180, 80, 255), LEFT);
        add(chartInfoLabel);
        chartInfoText1 = new FlxText(FlxG.width - 410, 496, 400, "...", 22);
        chartInfoText1.setFormat(font, 22, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
        add(chartInfoText1);
        chartInfoText2 = new FlxText(FlxG.width - 410, 524, 400, " ", 22);
        chartInfoText2.setFormat(font, 22, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
        add(chartInfoText2);

        instructionsText = new FlxText(FlxG.width - 410, FlxG.height - 138, 400,
            "ARRIBA / ABAJO / RUEDA : Navegar\nIZQ / DER : Dificultad\nV : Variación\nF5 : Regenerar miniaturas\nENTER : Jugar\nESC : Volver", 18);
        instructionsText.setFormat(font, 18, FlxColor.fromRGB(150, 150, 150), LEFT);
        instructionsText.updateHitbox();
        add(instructionsText);

        updateModText();

        if (songs.length == 0) {
            noSongsText = new FlxText(0, FlxG.height / 2, FlxG.width,
                "No hay canciones disponibles.\nAgrega mods con carpetas 'songs' y 'weeks'.", 32);
            noSongsText.setFormat(font, 32, FlxColor.YELLOW, CENTER, OUTLINE, FlxColor.BLACK);
            noSongsText.updateHitbox();
            add(noSongsText);
        } else {
            counterText = new FlxText(24, 140, 250, " ", 16);
            counterText.setFormat(font, 16, FlxColor.fromRGB(150, 130, 190), LEFT);
            add(counterText);
            modLabel = new FlxText(24, 162, 250, " ", 18);
            modLabel.setFormat(font, 18, FlxColor.fromRGB(255, 200, 100), LEFT, OUTLINE, FlxColor.BLACK);
            add(modLabel);
            scrollTarget = curSelected;
            scrollPos = curSelected;
            changeSelection(0);
            pendingIcon = false;
            refreshBigIcon(songs[curSelected]);
        }
        add(new chimera.ui.PenSnake());
    }

    function createFullWidthSpectrum():Void
    {
        var margin:Float = 2;
        var totalWidth = FlxG.width - margin * 2;
        var count = Math.floor((totalWidth + lineSpacing) / (lineWidth + lineSpacing));
        visualizer = new chimera.ui.AudioVisualizer(margin, totalWidth, 62, count, 65, lineWidth, true);
        add(visualizer);
    }

    function buildSongListFromMods():Void
    {
        songs = [];
        var processed:Map<String, Bool> = new Map();

        if (WeekData.weeksList != null) {
            for (week in WeekData.weeksList) {
                if (week == null || week.hideFreeplay == true || week.songs == null) continue;
                var modDir = week.modDirectory != null ? week.modDirectory : "base";
                for (songArr in week.songs) {
                    if (songArr == null || songArr.length == 0) continue;
                    var songName:String = Std.string(songArr[0]).toLowerCase();
                    var key = songName + "@" + modDir;
                    if (processed.exists(key)) continue;
                    processed.set(key, true);
                    songWeekDiffs.set(key, week.difficulties);
                    var diffs = Song.getAvailableDifficulties(songName, modDir);
                    var vars = Song.getAvailableVariations(songName, modDir);
                    songs.push({
                        name: songName,
                        modDir: modDir,
                        difficulties: diffs,
                        variations: vars,
                        baseJsonExists: diffs.contains("normal")
                    });
                }
            }
        }

        // Como Psych: dentro de cada mod se respeta el orden de weekList.txt y de "songs" de cada week.
        // Se agrupa por mod con un orden estable.
        var order:Map<String, Int> = new Map();
        for (i in 0...songs.length) order.set(songs[i].name + "@" + songs[i].modDir, i);
        songs.sort(function(a, b) {
            if (a.modDir != b.modDir) return Reflect.compare(a.modDir, b.modDir);
            return order.get(a.name + "@" + a.modDir) - order.get(b.name + "@" + b.modDir);
        });
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        if (FlxG.keys.justPressed.TAB)
        {
            FlxG.camera.zoom = 1;
            openSubState(new chimera.states.QuickOptionsSubState());
            return;
        }

        entranceT += elapsed;
        settleT += elapsed;
        var fx = chimera.ui.UITheme.effects;
        updateCarousel(elapsed, fx);
        if (liveBg != null && bassKickIntensity > 0.35) liveBg.pulse(bassKickIntensity);
        updateNowPlayingCard(elapsed);

        updateSpectrumVisualizer(elapsed);
        updateAudioFx(elapsed, fx);

        if (bassKickIntensity > 0) {
            bassKickIntensity *= Math.pow(bassKickDecay, elapsed * 60); // mismo decaimiento a cualquier FPS
            if (bassKickIntensity < 0.01) bassKickIntensity = 0;
        }

        if (songs.length == 0) {
            if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.BACKSPACE) {
                keepPreviewForTitle = true;
                CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                    FlxG.switchState(() -> new TitleState());
                });
            }
            return;
        }

        // Un toque = un paso; mantenida, repite tras 0.38 s.
        var dir:Int = (FlxG.keys.justPressed.UP || FlxG.keys.justPressed.W) ? -1 : ((FlxG.keys.justPressed.DOWN || FlxG.keys.justPressed.S) ? 1 : 0);
        if (dir != 0) { changeSelection(dir); holdDir = dir; holdT = 0; }
        else if (holdDir != 0 && (holdDir < 0 ? (FlxG.keys.pressed.UP || FlxG.keys.pressed.W) : (FlxG.keys.pressed.DOWN || FlxG.keys.pressed.S)))
        {
            holdT += elapsed;
            if (holdT > 0.38) { holdT -= 0.075; changeSelection(holdDir); }
        }
        else holdDir = 0;
        if (FlxG.mouse.wheel != 0) changeSelection(FlxG.mouse.wheel > 0 ? -1 : 1);
        if (FlxG.keys.justPressed.F5)
        {
            for (c in cards) { cardLayer.remove(c, true); c.destroy(); }
            cards = new Map();
            chimera.ui.FreeplayCardArt.purgeDisk();
            settleT = 0;
        }
        if (FlxG.keys.justPressed.LEFT || FlxG.keys.justPressed.A) changeDifficulty(-1);
        if (FlxG.keys.justPressed.RIGHT || FlxG.keys.justPressed.D) changeDifficulty(1);
        if (FlxG.keys.justPressed.V) changeVariation();
        if (FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.SPACE) selectSong();
        if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.BACKSPACE) {
            keepPreviewForTitle = true;
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                FlxG.switchState(() -> new TitleState());
            });
        }
    }

    function updateCarousel(elapsed:Float, fx:Int):Void
    {
        var n = songs.length;
        if (n == 0 || cardLayer == null) return;
        scrollPos = chimera.ui.UITheme.damp(scrollPos, scrollTarget, 12, elapsed);
        if (Math.abs(scrollPos - scrollTarget) < 0.002) scrollPos = scrollTarget;

        // Ventana viva: hasta 2 tarjetas a cada lado, sin repetir canción cuando la lista es corta.
        var before = Std.int(Math.min(2, (n - 1) >> 1));
        var after = Std.int(Math.min(2, n - 1 - before));
        var center = Math.round(scrollPos);
        var lo = center - before, hi = center + after;
        for (p in lo...hi + 1)
        {
            if (cards.exists(p)) continue;
            var song = songs[((p % n) + n) % n];
            var c = new chimera.ui.FreeplaySongCard(song.name, song.modDir, WeekData.getSongColor(song.name), cardFont);
            if (fx > 0 && entranceT < 0.4) c.appearDelay = Math.abs(p - scrollTarget) * 0.06;
            cardLayer.add(c);
            cards.set(p, c);
        }

        var kick = fx > 0 ? Math.min(1, bassKickIntensity) : 0;
        var stale:Array<Int> = null;
        for (p => c in cards)
        {
            if (p < lo || p > hi) { if (stale == null) stale = []; stale.push(p); continue; }
            var d = p - scrollPos;
            var ad = Math.abs(d);
            // La seleccionada al centro y grande; las vecinas se achican, se apagan y se corren en arco hacia la izquierda.
            c.cardScale = ad <= 1 ? FlxMath.lerp(SEL_SCALE, NB_SCALE, ad) : NB_SCALE * Math.max(0.6, 1 - 0.15 * (ad - 1));
            c.cx = CAR_X - 46 * Math.pow(Math.min(ad, 2.5), 1.4);
            c.cy = CAR_Y + (ad <= 1 ? d * CAR_SPACING : (d > 0 ? 1 : -1) * (CAR_SPACING + (ad - 1) * 190));
            c.cardAlpha = ad <= 1 ? FlxMath.lerp(1, 0.6, ad) : Math.max(0, 0.6 - (ad - 1) * 0.45);
            c.selected = (p == scrollTarget);
            c.kick = kick;
        }
        if (stale != null)
            for (p in stale)
            {
                var c = cards.get(p);
                cards.remove(p);
                cardLayer.remove(c, true);
                c.destroy();
            }

        // Con la selección quieta: ícono grande y miniaturas pendientes (leen charts e imágenes).
        if (settleT > 0.12)
        {
            if (pendingIcon) { pendingIcon = false; refreshBigIcon(songs[curSelected]); }
            // request() pone lo último pedido al frente de la cola: la seleccionada se pide al final.
            for (p => c in cards)
                if (p != scrollTarget)
                {
                    var song = songs[((p % n) + n) % n];
                    chimera.ui.FreeplayCardArt.request(song.name, song.modDir, song.difficulties);
                }
            chimera.ui.FreeplayCardArt.request(songs[curSelected].name, songs[curSelected].modDir, songs[curSelected].difficulties);
            chimera.ui.FreeplayCardArt.tick();
        }
    }

    function updateAudioFx(elapsed:Float, fx:Int):Void
    {
        // Zoom con retorno: sube con el golpe de graves y vuelve solo a 1 cuando el golpe decae.
        var zoomTarget = fx > 0 ? 1 + Math.min(1, bassKickIntensity) * 0.022 : 1;
        FlxG.camera.zoom = chimera.ui.UITheme.damp(FlxG.camera.zoom, zoomTarget, 14, elapsed);
        if (fx == 0 || particles == null) { kickFired = false; return; }
        if (kickFired)
        {
            kickFired = false;
            var sel = cards.get(scrollTarget);
            if (sel != null)
                particles.burst(sel.cx, sel.cy, 240 * sel.cardScale, 135 * sel.cardScale, fx > 1 ? 12 : 6, curSongColor, 0.7 + bassKickIntensity * 0.6);
        }
        // Polvo ambiente que sube por la zona del carrusel; más denso cuanto más fuerte suena la preview.
        ambientT += elapsed * (1 + audioLevel * 5);
        if (ambientT > 0.3)
        {
            ambientT = 0;
            particles.spawn(20 + Math.random() * (FlxG.width - 460), FlxG.height + 8, (Math.random() - 0.5) * 30,
                -(60 + Math.random() * 90), 2.2 + Math.random() * 1.6, 4 + Math.random() * 6, curSongColor, 0.35 + audioLevel * 0.4, 0.15);
        }
    }

    function updateSpectrumVisualizer(elapsed:Float):Void
    {
        var hasAudio = (previewMusic != null && previewMusic.playing);
        var spectrum:Array<Float> = null;
        if (hasAudio) {
            spectrum = AudioAnalyzer.getRealSpectrum(previewMusic);
            // Golpe de graves = energía del primer 1/8 del espectro por encima de su promedio móvil.
            if (spectrum != null && spectrum.length > 8)
            {
                var lowN = Std.int(Math.max(2, spectrum.length / 8));
                var bass = 0.0;
                for (k in 0...lowN) bass += FlxMath.bound(spectrum[k], 0, 1);
                bass /= lowN;
                kickCooldown -= elapsed;
                if (kickCooldown <= 0 && bass > 0.18 && bass > bassAvg * 1.3)
                {
                    bassKickIntensity = Math.min(1, 0.6 + (bass - bassAvg) * 2);
                    kickCooldown = 0.16;
                    kickFired = true;
                }
                bassAvg += (bass - bassAvg) * Math.min(1, elapsed * 4);
                var total = 0.0;
                for (k in 0...spectrum.length) total += FlxMath.bound(spectrum[k], 0, 1);
                audioLevel += (total / spectrum.length - audioLevel) * Math.min(1, elapsed * 6);
            }
        }
        else audioLevel *= Math.exp(-elapsed * 3);
        if (visualizer != null) visualizer.tick(elapsed, spectrum, bassKickIntensity);
    }

    function schedulePreview():Void
    {
        if (songs.length == 0) return;
        var song = songs[curSelected];
        var songName = song.name;
        var modDir = song.modDir;

        if (previewMusic != null && previewMusic.playing &&
            currentPreviewSong == songName && currentPreviewMod == modDir) {
            return;
        }

        if (previewDelayTimer != null) {
            previewDelayTimer.cancel();
            previewDelayTimer = null;
        }

        pendingSongName = songName;
        pendingModDir = modDir;
        isWaitingForPreview = true;

        previewDelayTimer = new FlxTimer().start(5.0, function(timer:FlxTimer) {
            isWaitingForPreview = false;
            if (songs.length > 0 && curSelected >= 0 && curSelected < songs.length) {
                var currentSong = songs[curSelected];
                if (currentSong.name == pendingSongName && currentSong.modDir == pendingModDir) {
                    stopPreviewMusic();
                    playSongPreview(pendingSongName, pendingModDir);
                    currentPreviewSong = pendingSongName;
                    currentPreviewMod = pendingModDir;
                }
            }
            previewDelayTimer = null;
        });
    }

    function stopPreviewMusic():Void
    {
        if (previewTimer != null) { previewTimer.cancel(); previewTimer.destroy(); previewTimer = null; }
        if (previewMusicTween != null) { previewMusicTween.cancel(); previewMusicTween = null; }
        if (previewMusic != null) {
            FlxTween.cancelTweensOf(previewMusic);
            previewMusic.stop();
            previewMusic.destroy();
            previewMusic = null;
            previewMusicRef = null;
        }
        if (visualizer != null) { visualizer.soften(); visualizer.nextStyle(); }
        bassKickIntensity = 0;
        currentPreviewSong = "";
        currentPreviewMod = "";
    }

    /**
     * Devuelve el campo song.song del chart (carpeta real del audio, puede diferir del nombre usado en la week).
     * Prueba "normal" y luego cualquier dificultad; null si no hay chart.
     */
    function resolveRealAudioName(songName:String, ?modDir:String):String
    {
        try
        {
            var jsonFile = Song.formatToSongPath(songName);
            var diffsToTry = ["normal"];
            for (s in songs)
                if (s.name == songName && s.difficulties != null)
                    for (d in s.difficulties)
                        if (!diffsToTry.contains(d)) diffsToTry.push(d);

            for (diff in diffsToTry)
            {
                var suffix = (diff != "normal") ? "-" + diff : "";
                var chart = Song.loadFromJson(jsonFile + suffix, jsonFile, modDir);
                if (chart != null && chart.song != null && chart.song.length > 0)
                    return chart.song;
            }
        }
        catch (e:Dynamic) { trace('[FreeplayState] resolveRealAudioName error: $e'); }
        return null;
    }

    function playSongPreview(songName:String, ?modDir:String):Void
    {
        trace('[FreeplayState] playSongPreview: intentando cargar "' + songName + '" modDir="' + modDir + '"');

        var instKey:String = Paths.inst(songName, null, modDir);
        trace('[FreeplayState] playSongPreview: instKey = "' + instKey + '"');

        if (instKey == null && modDir != null) {
            instKey = Paths.inst(songName);
            trace('[FreeplayState] playSongPreview: fallback sin modDir = "' + instKey + '"');
        }

        var sound = (instKey != null) ? Paths.sound(instKey, null, modDir) : null;
        if (sound == null && instKey != null) sound = Paths.sound(instKey);

        if (sound == null)
        {
            trace('[FreeplayState] playSongPreview: audio no encontrado con "$songName", probando resolver desde el chart real...');
            var realAudioName = resolveRealAudioName(songName, modDir);
            if (realAudioName != null && realAudioName.toLowerCase() != songName.toLowerCase())
            {
                trace('[FreeplayState] playSongPreview: chart indica song real = "$realAudioName"');
                instKey = Paths.inst(realAudioName, null, modDir);
                if (instKey == null) instKey = Paths.inst(realAudioName);
                sound = (instKey != null) ? Paths.sound(instKey, null, modDir) : null;
                if (sound == null && instKey != null) sound = Paths.sound(instKey);
            }
        }

        if (sound == null) {
            trace('[FreeplayState] playSongPreview: No se pudo cargar el sonido de "' + songName + '"');
            return;
        }

        previewMusic = FlxG.sound.play(sound, 0, true);
        if (previewMusic != null && previewMusic.active) {
            previewMusicRef = previewMusic;
            currentPreviewSong = songName;
            currentPreviewMod = modDir != null ? modDir : "";
            previewSongRef = currentPreviewSong;
            previewModRef = currentPreviewMod;
            if (visualizer != null) visualizer.nextStyle();
            trace('[FreeplayState] playSongPreview: reproduciendo instKey="$instKey" (pedido original: "$songName")');

            var soundRef = previewMusic;
            previewMusicTween = FlxTween.num(0, 0.7, 1.5, {
                ease: FlxEase.quadIn,
                onComplete: function(_) { previewMusicTween = null; }
            }, function(v:Float) {
                if (soundRef != null) soundRef.volume = v;
            });
        } else {
            trace('[FreeplayState] playSongPreview: FlxG.sound.play devolvió null o no activo');
        }
    }

    // Icono: 1) el de la week, 2) player2 del chart, 3) el predeterminado ("face").
    static var chartIconCache:Map<String, String> = new Map();
    static function songIconChar(song:FreeplaySongInfo):String
    {
        var fromWeek = WeekData.getSongCharacter(song.name);
        if (fromWeek != null && fromWeek != "face" && fromWeek != "") return fromWeek;
        var key = song.modDir + "|" + song.name;
        var cached = chartIconCache.get(key);
        if (cached != null) return cached;
        var res = "face";
        try
        {
            var chart = chimera.backend.Song.loadFromJson(song.name, song.name, song.modDir);
            if (chart != null && chart.player2 != null && chart.player2 != "") res = chart.player2;
        }
        catch (e:Dynamic) { trace('[FreeplayState] icono desde chart falló (${song.name}): $e'); }
        chartIconCache.set(key, res);
        return res;
    }

    function refreshBigIcon(song:FreeplaySongInfo):Void
    {
        try
        {
            if (bigIcon != null) { FlxTween.cancelTweensOf(bigIcon); remove(bigIcon); bigIcon.destroy(); bigIcon = null; }
            bigIcon = new HealthIcon(songIconChar(song), false, song.modDir);
            bigIcon.setGraphicSize(BIG_ICON_SIZE, BIG_ICON_SIZE);
            bigIcon.updateHitbox();
            bigIconBase = bigIcon.scale.x;
            bigIcon.x = FlxG.width - 410;
            bigIcon.y = 90;
            bigIcon.angle = -12;
            bigIcon.alpha = 0;
            bigIcon.scale.set(bigIconBase * 0.6, bigIconBase * 0.6);
            add(bigIcon);
            FlxTween.tween(bigIcon, {alpha: 1, angle: 0}, 0.25, {ease: FlxEase.backOut});
            var col:FlxColor = WeekData.getSongColor(song.name);
            if (bigIconHalo != null) { FlxTween.cancelTweensOf(bigIconHalo); FlxTween.color(bigIconHalo, 0.3, bigIconHalo.color, col); }
            if (detailAccent != null) { FlxTween.cancelTweensOf(detailAccent); FlxTween.color(detailAccent, 0.3, detailAccent.color, col); }
        }
        catch (e:Dynamic) { trace('[FreeplayState] ícono grande: $e'); }
    }

    function updateNowPlayingCard(elapsed:Float):Void
    {
        fxT += elapsed;
        var kick = Math.min(1, bassKickIntensity);
        if (bigIcon != null)
        {
            var target = bigIconBase * (1 + kick * 0.22);
            var cur = chimera.ui.UITheme.damp(bigIcon.scale.x, target, 14, elapsed);
            bigIcon.scale.set(cur, cur);
            bigIcon.y = 90 + Math.sin(fxT * 2.1) * 3;
        }
        if (bigIconHalo != null) bigIconHalo.alpha = 0.22 + kick * 0.45 + Math.sin(fxT * 1.7) * 0.05;
        if (songTitle != null && songTitle.alpha > 0.99)
        {
            var ts = 1 + kick * 0.05;
            songTitle.scale.set(ts, ts);
        }
        if (nowPlayingText != null)
        {
            var playing = previewMusic != null && previewMusic.playing;
            var txt = playing ? "SONANDO AHORA" : (isWaitingForPreview ? "PREVIEW EN BREVE..." : "SIN PREVIEW");
            if (nowPlayingText.text != txt) nowPlayingText.text = txt;
            nowPlayingText.alpha = playing ? 0.75 + 0.25 * Math.sin(fxT * 4) : 0.5;
        }
    }

    function changeSelection(change:Int):Void
    {
        if (songs.length == 0) return;
        scrollTarget += change;
        curSelected = ((scrollTarget % songs.length) + songs.length) % songs.length;
        ClientPrefs.lastFreeplaySongIndex = curSelected;
        settleT = 0;

        var song = songs[curSelected];
        curSongColor = WeekData.getSongColor(song.name);
        animateTextChange(songTitle, song.name.toUpperCase());
        if (modLabel != null) animateTextChange(modLabel, song.modDir.toUpperCase());
        if (counterText != null) counterText.text = '${curSelected + 1} / ${songs.length}';
        if (liveBg != null) try { liveBg.tint(curSongColor); } catch (e:Dynamic) {}
        // El ícono grande puede leer el chart: se refresca cuando la selección deja de moverse (updateCarousel).
        pendingIcon = true;

        availableDifficulties = song.difficulties.copy();
        if (availableDifficulties.length == 0) availableDifficulties = ["normal"];

        // curDifficulty es índice directo sobre availableDifficulties (las dificultades del chart, admite nombres custom).
        // Se mantiene la dificultad elegida a mano; si la canción no la tiene, usa normal (o la primera) sin olvidar la elegida.
        var preferredIdx = (lastDifficultyName != null) ? availableDifficulties.indexOf(lastDifficultyName) : -1;
        if (preferredIdx == -1) preferredIdx = availableDifficulties.indexOf("normal");
        if (preferredIdx == -1) preferredIdx = 0;
        curDifficulty = preferredIdx;

        animateTextChange(diffText, availableDifficulties[curDifficulty].toUpperCase());
        applyDifficultyStyle(false);

        // Variaciones: el índice 0 es siempre "" (la base).
        availableVariations = song.variations != null && song.variations.length > 0 ? song.variations.copy() : [""];
        curVariation = 0;
        updateVariationText();

        updateScore();

        schedulePreview();
    }

    function changeDifficulty(change:Int):Void
    {
        var song = songs[curSelected];
        if (availableDifficulties.length <= 1) return;
        curDifficulty = (curDifficulty + change + availableDifficulties.length) % availableDifficulties.length;
        lastDifficultyName = availableDifficulties[curDifficulty];
        animateTextChange(diffText, availableDifficulties[curDifficulty].toUpperCase());
        applyDifficultyStyle(true);
        updateScore();
    }

    var diffBaseX:Float = -1;

    /** Color propio de la dificultad y, al cambiar a mano, una sacudida corta proporcional a su dureza. */
    function applyDifficultyStyle(shake:Bool):Void
    {
        if (diffText == null || availableDifficulties.length <= curDifficulty) return;
        var name = availableDifficulties[curDifficulty];
        diffText.color = CoolUtil.difficultyColor(name);
        if (diffBaseX < 0) diffBaseX = diffText.x;
        var k = CoolUtil.difficultyIntensity(name);
        if (!shake || k <= 0.2) { diffText.x = diffBaseX; return; }
        try
        {
            // num() y no tween sobre diffText: animateTextChange cancela los tweens del texto a mitad del cambio.
            var amp = 10 * k;
            FlxTween.num(amp, 0, 0.28, {ease: FlxEase.elasticOut}, function(v:Float) { if (diffText != null && diffText.alive) diffText.x = diffBaseX + v; });
        }
        catch (e:Dynamic) { trace('[Freeplay] applyDifficultyStyle: $e'); }
    }

    function changeVariation():Void
    {
        if (availableVariations.length <= 1) return;
        curVariation = (curVariation + 1) % availableVariations.length;
        updateVariationText();
    }

    function updateVariationText():Void
    {
        if (variationText == null) return;
        if (availableVariations.length <= 1)
        {
            variationText.text = "";
            return;
        }
        var label = availableVariations[curVariation];
        variationText.text = (label == null || label.length == 0)
            ? "Variación: BASE"
            : 'Variación: ${label.toUpperCase()}';
    }

    function animateTextChange(text:FlxText, newText:String):Void
    {
        if (text == null || text.text == newText) return;
        FlxTween.cancelTweensOf(text);
        text.scale.set(1, 1);

        FlxTween.tween(text, {alpha: 0}, 0.08, {
            ease: FlxEase.quadOut,
            onComplete: function(_) {
                if (text == null || !text.alive) return;
                text.text = newText;
                text.scale.set(1.1, 1.1);
                FlxTween.cancelTweensOf(text);
                FlxTween.tween(text, {alpha: 1}, 0.12, {ease: FlxEase.quadIn});
                FlxTween.num(1.1, 1.0, 0.1, {ease: FlxEase.backOut}, function(v:Float) {
                    if (text != null && text.alive) text.scale.set(v, v);
                });
            }
        });
    }

    /**
     * BPM, notas (ambos lados, sin eventos ni sustains), duración (última nota + sustain) y nivel = round(notas/seg * 1.5).
     * Se calcula 0.25 s después de dejar de moverse y se cachea por canción+dificultad+mod.
     */
    function scheduleChartInfo():Void
    {
        if (chartInfoText1 == null || songs.length == 0) return;
        var song = songs[curSelected];
        var diff = (availableDifficulties.length > curDifficulty) ? availableDifficulties[curDifficulty] : "normal";
        var key = song.modDir + "|" + song.name + "|" + diff;
        if (chartInfoTimer != null) chartInfoTimer.cancel();
        var cached = chartInfoCache.get(key);
        if (cached == null) { cached = _diskInfoGet(key); if (cached != null) chartInfoCache.set(key, cached); }
        if (cached != null) { showChartInfo(cached); return; }
        chartInfoText1.text = "...";
        chartInfoText2.text = " ";
        chartInfoTimer = new FlxTimer().start(0.25, function(_) {
            var info = computeChartInfo(song, diff);
            chartInfoCache.set(key, info);
            _diskInfoSet(key, info);
            if (songs.length > 0 && songs[curSelected] == song) showChartInfo(info);
        });
    }

    // Caché en disco de la info del chart: convertir un chart grande de Codename congela un instante.
    static var _infoSave:flixel.util.FlxSave = null;
    static function _diskSave():flixel.util.FlxSave
    {
        if (_infoSave == null) { _infoSave = new flixel.util.FlxSave(); _infoSave.bind("chartinfo", "chimera"); }
        return _infoSave;
    }
    static function _diskInfoGet(key:String):{bpm:String, notes:Int, secs:Float, level:Int}
    {
        try
        {
            var m:Dynamic = _diskSave().data.info;
            if (m == null) return null;
            var v:Dynamic = Reflect.field(m, key);
            if (v == null || v.notes == null || v.notes <= 0) return null;
            return {bpm: Std.string(v.bpm), notes: Std.int(v.notes), secs: v.secs, level: Std.int(v.level)};
        }
        catch (e:Dynamic) { return null; }
    }
    static function _diskInfoSet(key:String, info:{bpm:String, notes:Int, secs:Float, level:Int}):Void
    {
        if (info == null || info.notes <= 0) return;
        try
        {
            var sv = _diskSave();
            if (sv.data.info == null) sv.data.info = {};
            Reflect.setField(sv.data.info, key, {bpm: info.bpm, notes: info.notes, secs: info.secs, level: info.level});
            sv.flush();
        }
        catch (e:Dynamic) {}
    }

    function computeChartInfo(song:FreeplaySongInfo, diff:String):{bpm:String, notes:Int, secs:Float, level:Int}
    {
        var out = {bpm: "?", notes: 0, secs: 0.0, level: 0};
        try
        {
            var jsonFile = Song.formatToSongPath(song.name);
            var diffSuffix = (diff != "normal") ? "-" + diff : "";
            var sw = Song.loadFromJson(jsonFile + diffSuffix, jsonFile, song.modDir);
            if (sw == null || sw.notes == null) return out;
            var minB = sw.bpm, maxB = sw.bpm;
            var notes = 0, endMs = 0.0;
            for (sec in sw.notes)
            {
                if (sec == null) continue;
                if (sec.changeBPM == true && sec.bpm != null && sec.bpm > 0) { if (sec.bpm < minB) minB = sec.bpm; if (sec.bpm > maxB) maxB = sec.bpm; }
                if (sec.sectionNotes == null) continue;
                for (n in sec.sectionNotes)
                {
                    if (n == null || n.length < 2) continue;
                    var d:Float = n[1];
                    if (d < 0) continue; // eventos viejos (noteData -1)
                    notes++;
                    var t:Float = n[0];
                    var l:Float = (n.length > 2 && n[2] != null && !Math.isNaN(n[2])) ? n[2] : 0;
                    if (t + l > endMs) endMs = t + l;
                }
            }
            out.notes = notes;
            out.secs = endMs / 1000;
            var r = (x:Float) -> Std.string(Math.round(x));
            out.bpm = (Math.abs(maxB - minB) > 0.5) ? r(minB) + "-" + r(maxB) : r(sw.bpm);
            out.level = (out.secs > 0) ? Math.round(notes / out.secs * 1.5) : 0;
        }
        catch (e:Dynamic) { trace('[FreeplayState] info del chart "${song.name}": $e'); }
        return out;
    }

    function showChartInfo(info:{bpm:String, notes:Int, secs:Float, level:Int}):Void
    {
        if (chartInfoText1 == null) return;
        var m = Std.int(info.secs / 60), sc = Std.int(info.secs % 60);
        animateTextChange(chartInfoText1, 'BPM: ${info.bpm}   NOTAS: ${info.notes}');
        animateTextChange(chartInfoText2, 'DURACION: $m:${sc < 10 ? "0" : ""}$sc   NIVEL: ${info.level}');
        chartInfoText2.color = info.level < 15 ? FlxColor.fromRGB(120, 255, 140) : info.level < 30 ? FlxColor.fromRGB(255, 230, 90)
            : info.level < 50 ? FlxColor.fromRGB(255, 150, 60) : FlxColor.fromRGB(255, 80, 80);
    }

    function updateScore():Void
    {
        scheduleChartInfo();
        var songName = songs[curSelected].name;
        var diffName = (availableDifficulties.length > curDifficulty) ? availableDifficulties[curDifficulty] : "normal";
        var highscore = Highscore.getSongScore(songName, CoolUtil.difficultyToInt(diffName));
        var newScoreText = Std.string(highscore.score);
        if (scoreText.text != newScoreText) animateTextChange(scoreText, newScoreText);
        else scoreText.text = newScoreText;
        if (highscore.cleared) {
            // Highscore guarda accuracy en 0..1 (como Psych); valores > 1 son saves de scripts que ya vienen en 0..100.
            var accPct:Float = (highscore.accuracy <= 1) ? highscore.accuracy * 100 : highscore.accuracy;
            var newAcc = 'Accuracy: ${FlxMath.roundDecimal(accPct, 2)}%';
            if (accuracyText.text != newAcc) animateTextChange(accuracyText, newAcc);
            else accuracyText.text = newAcc;
            var newFc = highscore.fullClearType != "" ? highscore.fullClearType : "";
            if (fcText.text != newFc) animateTextChange(fcText, newFc);
            else fcText.text = newFc;
        } else {
            var newAcc = "Sin completar";
            if (accuracyText.text != newAcc) animateTextChange(accuracyText, newAcc);
            else accuracyText.text = newAcc;
            var newFc = "";
            if (fcText.text != newFc) animateTextChange(fcText, newFc);
            else fcText.text = newFc;
        }
    }

    function updateModText():Void
    {
        var modsList = Mods.getModsList();
        var activeMod = Mods.currentModDirectory;
        if (activeMod != null && activeMod.length > 0) modText.text = 'Mod activo: $activeMod';
        else modText.text = 'Sin mod activo';
        modStatsText.text = '${modsList.length} mod(s) | ${songs.length} canción(es)';
    }

    var _selectingSong:Bool = false;

    function selectSong():Void
    {
        if (songs.length == 0) return;
        // Evita la doble ejecución: dos selectSong() seguidos lanzan dos pipelines de carga y duplican los scripts.
        if (_selectingSong) return;
        _selectingSong = true;

        ClientPrefs.lastFreeplaySongIndex = curSelected;
        ClientPrefs.saveSettings();
        if (previewDelayTimer != null) {
            previewDelayTimer.cancel();
            previewDelayTimer = null;
            isWaitingForPreview = false;
        }
        var song = songs[curSelected];
        var diff = (availableDifficulties.length > curDifficulty) ? availableDifficulties[curDifficulty] : "normal";
        if (!song.difficulties.contains(diff)) diff = song.difficulties[0];
        stopPreviewMusic();
        if (FlxG.sound.music != null) FlxG.sound.music.stop();
        FlxG.sound.list.forEach(function(s) { if (s != null) s.stop(); });
        var jsonFile = Song.formatToSongPath(song.name);
        var diffSuffix = (diff != "normal") ? "-" + diff : "";
        PlayState.SONG = Song.loadFromJson(jsonFile + diffSuffix, jsonFile, song.modDir);

        // PlayState usa la variación como sufijo de audio (Inst-<variación>.ogg, Voices-<lado>-<variación>.ogg).
        PlayState.currentSongVariation = (availableVariations.length > curVariation) ? availableVariations[curVariation] : "";

        // El nombre de la week puede diferir de la carpeta del chart: se reintenta con el nombre interno (song.song).
        if (PlayState.SONG == null || PlayState.SONG.notes.length == 0)
        {
            var realAudioName = resolveRealAudioName(song.name, song.modDir);
            if (realAudioName != null && realAudioName.toLowerCase() != song.name.toLowerCase())
            {
                var realJsonFile = Song.formatToSongPath(realAudioName);
                trace('[FreeplayState] selectSong: "$jsonFile" no encontrado — reintentando con nombre real del chart: "$realJsonFile"');
                PlayState.SONG = Song.loadFromJson(realJsonFile + diffSuffix, realJsonFile, song.modDir);
                if (PlayState.SONG != null && PlayState.SONG.notes.length > 0) jsonFile = realJsonFile;
            }
        }

        if (PlayState.SONG == null || PlayState.SONG.notes.length == 0)
        {
            var triedPaths = Song.debugPossiblePaths(jsonFile + diffSuffix, jsonFile, song.modDir);
            trace('[FreeplayState] No se pudo cargar chart: "$jsonFile$diffSuffix" (mod: ${song.modDir}).');
            trace('[FreeplayState] Rutas probadas (ninguna existe o está vacía):');
            for (p in triedPaths) trace('  - $p');
            trace('[FreeplayState] Si el archivo real usa mayúsculas distintas o un sufijo de dificultad no estándar, revisá findChartCaseInsensitive en Song.hx.');
            return;
        }
        PlayState.isStoryMode = false;
        PlayState.storyDifficulty = CoolUtil.difficultyToInt(diff);
        PlayState.difficultyName = diff;
        CoolUtil.setDifficultyDisplayFromWeek(songWeekDiffs.get(song.name + "@" + song.modDir));
        var selCard = cards.get(scrollTarget);
        if (selCard != null) { selCard.punch(); chimera.ui.MenuFX.ring(this, selCard.cx, selCard.cy); }
        LoadingState.loadAndSwitch(PlayState.SONG, song.modDir);
    }

    override public function destroy():Void
    {
        if (previewDelayTimer != null) {
            previewDelayTimer.cancel();
            previewDelayTimer = null;
        }
        if (!keepPreviewForTitle) stopPreviewMusic();
        keepPreviewForTitle = false;
        cards = new Map();
        if (FlxG.camera != null) FlxG.camera.zoom = 1;
        if (FlxG.bitmap != null) FlxG.bitmap.clearUnused();
        super.destroy();
        // Después de destruir las tarjetas: las miniaturas ya no tienen quien las use.
        chimera.ui.FreeplayCardArt.clearMemory();
    }
}