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
    // Variaciones reales disponibles (sistema "Song Variations" de
    // V-Slice/FunkinCrew) — siempre incluye "" (variación base/default)
    // como primera opción real, más cualquier variación adicional real
    // (ej. "erect", "pico") leída de metadata.json.
    var variations:Array<String>;
}

typedef ListItem = {
    var type:String;
    var y:Float;
    var targetY:Float;
    var sprite:FlxSprite;
    var text:FlxText;
    var icon:HealthIcon;
    var songIndex:Int;
    @:optional var iconBase:Float;
}

class FreeplayState extends FlxState
{
    public static var previewMusicRef:FlxSound = null;
    public static var keepPreviewForTitle:Bool = false;
    // Ronda 93: canción a seleccionar al abrir (desde el Gestor de Mods: lista de canciones / búsqueda).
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
    var difficulties:Array<String> = ["easy", "normal", "hard"];
    var availableDifficulties:Array<String> = [];
    // Ronda 56: "difficulties" de la week de cada canción (clave nombre@mod) -> nombres de Psych (difficultyName).
    var songWeekDiffs:Map<String, String> = new Map();
    // Sistema real de "Song Variations" — mismo patrón real que
    // dificultad, pero para variantes de audio/chart completas (ej.
    // "erect", "pico"). curVariation=0 siempre es "" (variación base).
    var curVariation:Int = 0;
    var availableVariations:Array<String> = [""];
    var variationText:FlxText;

    var previewMusic:FlxSound;
    var previewTimer:FlxTimer;
    var previewMusicTween:FlxTween = null;
    var targetColor:FlxColor = FlxColor.fromRGB(20, 20, 35);

    var listItems:Array<ListItem> = [];
    var scrollOffset:Float = 0;
    var targetScrollOffset:Float = 0;
    static inline var START_Y:Float = 150;
    static inline var ROW_HEIGHT:Int = 130;
    static inline var HEADER_HEIGHT:Int = 40;

    // VISUALIZADOR DE ESPECTRO
    var musicLines:Array<FlxSprite> = [];
    var lineCount:Int = 0;
    var lineWidth:Float = 5;
    var lineSpacing:Float = 1.8;
    var linePhases:Array<Float> = [];
    var targetLineHeights:Array<Float> = [];
    var currentLineHeights:Array<Float> = [];
    var velocityHeights:Array<Float> = [];
    var peakHeights:Array<Float> = [];
    var peakTimers:Array<Float> = [];
    var overshotThisPeak:Array<Bool> = [];
    var lineContainer:FlxSpriteGroup;
    var glowContainer:FlxSpriteGroup;
    var glowLines:Array<FlxSprite> = [];

    // Bass kick
    var bassKickIntensity:Float = 0;
    // Ronda 154: detección de golpes de graves (antes bassKickIntensity nunca subía de 0 -> sin bop)
    var bassAvg:Float = 0;
    var kickCooldown:Float = 0;
    // Ronda 154: tarjeta "sonando ahora" (ícono grande con zoom de retorno, halo, estado del preview)
    var bigIcon:HealthIcon;
    var bigIconBase:Float = 1;
    var bigIconHalo:FlxSprite;
    var nowPlayingText:FlxText;
    var detailAccent:FlxSprite;
    var fxT:Float = 0;
    static inline var BIG_ICON_SIZE:Int = 104;
    // Ronda 155: info del chart (BPM, notas, duración, nivel), calculada en diferido y cacheada
    var chartInfoLabel:FlxText;
    var chartInfoText1:FlxText;
    var chartInfoText2:FlxText;
    var chartInfoTimer:FlxTimer;
    static var chartInfoCache:Map<String, {bpm:String, notes:Int, secs:Float, level:Int}> = new Map();
    // Ronda 89: diseño premium (fondo vivo, píldora de selección, entrada escalonada, tinte por canción)
    var liveBg:chimera.ui.LiveBackground;
    var pill:FlxSprite;
    var entranceT:Float = 0;
    var bassKickDecay:Float = 0.93;
    var lastBassKick:Float = 0;

    // TIMER PARA ESPERAR 5 SEGUNDOS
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

        Mods.loadAllMods();
        WeekData.reloadWeeks();
        buildSongListFromMods();

        // Restaurar la última posición real seleccionada — pedido
        // explícito del usuario: sin esto, volver de una canción o de
        // Results a Freeplay/History siempre reiniciaba el cursor a la
        // primera canción de la lista. Se valida contra el límite real
        // actual de la lista, por si cambió (mods deshabilitados/
        // instalados entre sesiones).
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
            // Ronda 112: desde el CÓDEX ("Freeplay" de un mod): primera canción de ese mod.
            for (i in 0...songs.length) if (songs[i].modDir == focusMod) { curSelected = i; break; }
            focusMod = null;
        }

        // --- UI ---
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

        var topBar = new FlxSprite().makeGraphic(FlxG.width, 60, FlxColor.fromRGB(15, 15, 25, 220));
        add(topBar);
        var topLine = new FlxSprite(0, 60).makeGraphic(FlxG.width, 3, FlxColor.fromRGB(180, 80, 255));
        add(topLine);

        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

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

        // Ronda 154: halo + ícono grande de la canción seleccionada (se crea en changeSelection)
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
        bpmText.visible = false; // Ronda 154: nunca se llenaba; reemplazado por nowPlayingText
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

        // Sistema real de "Song Variations" — texto real de UI, solo
        // visible cuando la canción real seleccionada tiene más de una
        // variación disponible (la mayoría de canciones reales solo
        // tienen la base, sin ningún control adicional visible en ese
        // caso).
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

        instructionsText = new FlxText(FlxG.width - 410, FlxG.height - 120, 400,
            "ARRIBA / ABAJO : Navegar\nIZQ / DER : Dificultad\nV : Variación\nENTER : Jugar\nESC : Volver", 18);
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
            pill = chimera.ui.MenuFX.makePill(Std.int(FlxG.width - 440), ROW_HEIGHT - 6);
            pill.x = 20;
            pill.alpha = 0;
            createVisualList();
            add(pill); // encima de las filas (relleno 18 % + borde): efecto vidrio sobre la seleccionada
            changeSelection(0);
        }
    }

    // ============================================================
    //  BARRAS DE ANCHO COMPLETO
    // ============================================================
    function createFullWidthSpectrum():Void
    {
        lineContainer = new FlxSpriteGroup();
        glowContainer = new FlxSpriteGroup();

        var margin:Float = 2;
        var totalWidth = FlxG.width - margin * 2;
        var barWidth = lineWidth + lineSpacing;
        lineCount = Math.floor((totalWidth + lineSpacing) / barWidth);
        if (lineCount < 1) lineCount = 1;

        var realSpacing = (FlxG.width - margin * 2 - lineCount * lineWidth) / (lineCount - 1);
        if (realSpacing < 0) realSpacing = 0;

        var startX = margin;
        var baseY = 62;

        linePhases = [for (i in 0...lineCount) FlxG.random.float(0, Math.PI * 2)];
        targetLineHeights = [for (i in 0...lineCount) 0.0];
        currentLineHeights = [for (i in 0...lineCount) 0.0];
        velocityHeights = [for (i in 0...lineCount) 0.0];
        peakHeights = [for (i in 0...lineCount) 0.0];
        peakTimers = [for (i in 0...lineCount) 0.0];
        overshotThisPeak = [for (i in 0...lineCount) false];

        for (i in 0...lineCount)
        {
            var x = startX + i * (lineWidth + realSpacing);
            var line = new FlxSprite(x, baseY);
            line.makeGraphic(Std.int(lineWidth), 2, FlxColor.fromRGB(51, 32, 93));
            line.origin.y = 1;
            line.scale.y = 0;
            line.alpha = 0.5;
            line.cameras = [FlxG.camera];
            lineContainer.add(line);
            musicLines.push(line);

            var glow = new FlxSprite(x, baseY);
            glow.makeGraphic(Std.int(lineWidth), 2, FlxColor.fromRGB(102, 51, 153));
            glow.origin.y = 1;
            glow.scale.y = 0;
            glow.alpha = 0.15;
            glow.blend = ADD;
            glow.cameras = [FlxG.camera];
            glowContainer.add(glow);
            glowLines.push(glow);
        }
        add(lineContainer);
        add(glowContainer);
    }

    // ============================================================
    //  LISTA DE CANCIONES
    // ============================================================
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

        // Ronda 55k: como Psych, dentro de cada mod se respeta el orden de weekList.txt y de "songs" en
        // cada week (antes se ordenaba alfabéticamente). Se agrupa por mod con un orden estable.
        var order:Map<String, Int> = new Map();
        for (i in 0...songs.length) order.set(songs[i].name + "@" + songs[i].modDir, i);
        songs.sort(function(a, b) {
            if (a.modDir != b.modDir) return Reflect.compare(a.modDir, b.modDir);
            return order.get(a.name + "@" + a.modDir) - order.get(b.name + "@" + b.modDir);
        });
    }

    function createVisualList():Void
    {
        for (item in listItems) {
            if (item.sprite != null) { FlxTween.cancelTweensOf(item.sprite); remove(item.sprite); item.sprite.destroy(); }
            if (item.text != null)   { FlxTween.cancelTweensOf(item.text); FlxTween.cancelTweensOf(item.text.scale); remove(item.text); item.text.destroy(); }
            if (item.icon != null)   { FlxTween.cancelTweensOf(item.icon); remove(item.icon); item.icon.destroy(); }
        }
        listItems = [];

        var currentMod:String = "";
        var row:Int = 0;
        var songIndex:Int = 0;
        for (i in 0...songs.length) {
            var song = songs[i];
            if (song.modDir != currentMod) {
                currentMod = song.modDir;
                var headerBg = new FlxSprite(20, START_Y + row * ROW_HEIGHT).makeGraphic(Std.int(FlxG.width - 440), HEADER_HEIGHT, FlxColor.fromRGB(60, 20, 100));
                add(headerBg);
                var headerText = new FlxText(40, START_Y + row * ROW_HEIGHT + 8, FlxG.width - 480, currentMod.toUpperCase(), 28);
                headerText.setFormat(Paths.font("vcr.ttf"), 28, FlxColor.fromRGB(255, 200, 100), LEFT, OUTLINE, FlxColor.BLACK);
                add(headerText);
                listItems.push({
                    type: "header", y: START_Y + row * ROW_HEIGHT, targetY: START_Y + row * ROW_HEIGHT,
                    sprite: headerBg, text: headerText, icon: null, songIndex: -1
                });
                row++;
            }

            var scoreBg = new FlxSprite(20, START_Y + row * ROW_HEIGHT).makeGraphic(Std.int(FlxG.width - 440), ROW_HEIGHT - 6, FlxColor.fromRGB(30, 30, 50, 180));
            add(scoreBg);
            var itemText = new FlxText(80, START_Y + row * ROW_HEIGHT + 18, FlxG.width - 480, song.name.toUpperCase(), 38);
            itemText.setFormat(Paths.font("vcr.ttf"), 38, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
            add(itemText);
            // Bug real reportado por el usuario: iconos mezclados entre
            // mods en Freeplay -- esta lista combina canciones de VARIOS
            // mods (WeekData.weeksList), así que cada icono debe resolver
            // su imagen real desde el mod real de ESA fila (song.modDir),
            // no desde un mod "activo" global (que en Freeplay ni
            // siquiera tiene sentido, no hay un solo mod jugándose).
            var icon = new HealthIcon(WeekData.getSongCharacter(song.name), false, song.modDir);
            icon.setGraphicSize(52, 52);
            icon.updateHitbox();
            var iconBase = icon.scale.x;
            icon.x = 24;
            icon.y = START_Y + row * ROW_HEIGHT + 18;
            add(icon);

            listItems.push({
                type: "song", y: START_Y + row * ROW_HEIGHT, targetY: START_Y + row * ROW_HEIGHT,
                sprite: scoreBg, text: itemText, icon: icon, songIndex: songIndex, iconBase: iconBase
            });
            songIndex++;
            row++;
        }

        targetScrollOffset = 0;
        scrollOffset = 0;
        entranceT = 0;
        updateScrollOffset();
    }

    function updateScrollOffset():Void
    {
        if (songs.length == 0) return;
        var selectedRow = -1;
        var songCounter = 0;
        for (i in 0...listItems.length) {
            if (listItems[i].type == "song") {
                if (songCounter == curSelected) { selectedRow = i; break; }
                songCounter++;
            }
        }
        if (selectedRow == -1) return;
        var centerY = FlxG.height / 2;
        var itemY = START_Y + selectedRow * ROW_HEIGHT;
        targetScrollOffset = centerY - (itemY + ROW_HEIGHT/2);
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        // CRÍTICO: pedido explícito del usuario — sub-state de ajustes
        // rápidos (práctica/botplay/velocidad de scroll), accesible
        // desde Freeplay con TAB.
        // Ronda 88: CÓDEX (menús propios de los mods)
        if (FlxG.keys.justPressed.ALT && !_selectingSong)
        {
            stopPreviewMusic();
            FlxG.switchState(() -> new CodexState());
            return;
        }
        if (FlxG.keys.justPressed.TAB)
        {
            openSubState(new chimera.states.QuickOptionsSubState());
            return;
        }

        scrollOffset = FlxMath.lerp(scrollOffset, targetScrollOffset, 1 - Math.exp(-elapsed * 8)); // Ronda 100: igual a cualquier FPS
        if (Math.abs(scrollOffset - targetScrollOffset) < 0.5) scrollOffset = targetScrollOffset;
        // Ronda 89: entrada escalonada (20 px + curva, 35 ms entre ítems), desplazamiento +12 px del elegido,
        // píldora que se desliza y bop del ícono con los graves del preview.
        entranceT += elapsed;
        var fx = chimera.ui.UITheme.effects;
        var bop = Math.min(1, bassKickIntensity);
        var selItem:ListItem = null;
        for (idx in 0...listItems.length) {
            var item = listItems[idx];
            var enter = fx == 0 ? 1.0 : Math.max(0, Math.min(1, (entranceT - idx * 0.035) / 0.28));
            var off = (1 - FlxEase.expoOut(enter)) * 20;
            var newY = item.targetY + scrollOffset + off;
            item.y = newY;
            var sel = item.type == "song" && item.songIndex == curSelected;
            if (sel) selItem = item;
            if (item.sprite != null) item.sprite.y = newY;
            if (item.text != null)
            {
                item.text.y = newY + (item.type == "header" ? 8 : 18);
                if (item.type == "song") item.text.x = chimera.ui.UITheme.damp(item.text.x, sel ? 92 : 80, 16, elapsed);
            }
            if (item.icon != null)
            {
                item.icon.y = newY + 18;
                item.icon.x = chimera.ui.UITheme.damp(item.icon.x, sel ? 36 : 24, 16, elapsed);
                if (item.iconBase != null)
                {
                    var sc = item.iconBase * (sel && fx > 0 ? 1 + bop * 0.14 : 1);
                    item.icon.scale.set(sc, sc);
                }
            }
        }
        if (pill != null && selItem != null)
        {
            if (pill.alpha < 0.01) pill.y = selItem.y;
            pill.y = chimera.ui.UITheme.damp(pill.y, selItem.y, 18, elapsed);
            pill.alpha = chimera.ui.UITheme.damp(pill.alpha, 1, 10, elapsed);
        }
        if (liveBg != null && bassKickIntensity > 0.35) liveBg.pulse(bassKickIntensity);
        updateNowPlayingCard(elapsed);

        updateSpectrumVisualizer(elapsed);

        if (bassKickIntensity > 0) {
            bassKickIntensity *= bassKickDecay;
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

        if (FlxG.keys.justPressed.UP || FlxG.keys.justPressed.W) changeSelection(-1);
        if (FlxG.keys.justPressed.DOWN || FlxG.keys.justPressed.S) changeSelection(1);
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

    // ============================================================
    //  ESPECTRO VISUAL CON AUDIO REAL (usando AudioAnalyzer)
    // ============================================================
    function updateSpectrumVisualizer(elapsed:Float):Void
    {
        var hasAudio = (previewMusic != null && previewMusic.playing);

        if (hasAudio) {
            var spectrum = AudioAnalyzer.getRealSpectrum(previewMusic);
            var n = musicLines.length;
            // Ronda 154: golpe de graves = energía del primer 1/8 del espectro por encima de su promedio móvil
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
                }
                bassAvg += (bass - bassAvg) * Math.min(1, elapsed * 4);
            }

            // Paso 1: calcular alturas objetivo crudas con mapeo log
            // sobre el espectro real (ya separado en graves/agudos reales
            // por AudioAnalyzer — primera mitad del array = graves reales,
            // segunda mitad = agudos reales, sin necesitar ya un peso
            // artificial adicional como antes).
            var rawTargets = new Array<Float>();
            for (i in 0...n) {
                var t:Float = 0;
                if (spectrum != null && spectrum.length > 0) {
                    var logIndex = Math.pow(i / n, 0.85) * (spectrum.length - 1);
                    var idx = Std.int(FlxMath.bound(logIndex, 0, spectrum.length - 1));
                    var raw = FlxMath.bound(spectrum[idx], 0, 1);
                    t = raw * 60;
                }
                rawTargets.push(FlxMath.bound(t, 0, 60));
            }

            // Paso 2: suavizado espacial entre barras vecinas (evita aspecto "dentado")
            var smoothed = new Array<Float>();
            for (i in 0...n) {
                var l = i > 0 ? rawTargets[i - 1] : rawTargets[i];
                var c = rawTargets[i];
                var r = i < n - 1 ? rawTargets[i + 1] : rawTargets[i];
                smoothed.push(l * 0.2 + c * 0.6 + r * 0.2);
            }

            for (i in 0...n) {
                var targetHeight = smoothed[i];

                // CRÍTICO: variación real de física por barra — antes
                // TODAS las barras compartían exactamente la misma
                // velocidad de ataque/decaimiento, lo que hacía que el
                // visualizador se sintiera "simple"/sincronizado en
                // bloque aunque los datos de entrada tuvieran variación
                // real (graves/agudos separados). Se usa una variación
                // determinística por índice (no random puro, para que no
                // "tiemble" de forma errática frame a frame) que le da a
                // cada barra su propia inercia física — algunas
                // reaccionan un poco más rápido/lento que sus vecinas,
                // como en un visualizador de audio real donde cada banda
                // de frecuencia tiene su propia respuesta.
                var barSeed = Math.sin(i * 12.9898) * 43758.5453;
                barSeed = barSeed - Math.floor(barSeed); // fracción real 0-1, determinística por índice
                var attackVariance = 0.85 + barSeed * 0.3;   // 0.85x a 1.15x velocidad de ataque
                var decayVariance = 0.8 + (1 - barSeed) * 0.4; // 0.8x a 1.2x velocidad de decaimiento

                var diff = targetHeight - currentLineHeights[i];
                var decaySpeed = 0.07 * decayVariance;
                if (currentLineHeights[i] > targetHeight) {
                    peakTimers[i] += elapsed;
                    decaySpeed = (peakTimers[i] < 0.07) ? 0.012 * decayVariance : 0.08 * decayVariance;
                } else {
                    peakTimers[i] = 0;
                }
                currentLineHeights[i] += (diff > 0)
                    ? diff * 0.5 * attackVariance * elapsed * 60
                    : diff * decaySpeed * elapsed * 60;

                // Leve overshoot real: al superar el 90% del objetivo tras
                // subir, un pequeño rebote elástico da sensación de
                // "golpe" real en vez de solo detenerse seco al llegar —
                // patrón real de ecualizadores gráficos con inercia.
                if (diff > 0 && currentLineHeights[i] >= targetHeight * 0.9 && !overshotThisPeak[i]) {
                    overshotThisPeak[i] = true;
                    currentLineHeights[i] = targetHeight * (1.0 + barSeed * 0.08);
                } else if (targetHeight < 1) {
                    overshotThisPeak[i] = false;
                }

                currentLineHeights[i] = FlxMath.bound(currentLineHeights[i], 0, 65);

                // Barra espejada: crece desde el centro (baseY) hacia arriba Y hacia abajo
                var half = currentLineHeights[i] / 2;
                musicLines[i].scale.y = half / 1.0;
                musicLines[i].updateHitbox();
                glowLines[i].scale.y = half * 1.3;
                glowLines[i].updateHitbox();

                // Color "pro": gradiente cian → magenta según intensidad, con boost de brillo en picos
                var intensity = Math.min(1.0, currentLineHeights[i] / 55);
                var isPeak = peakTimers[i] > 0 && peakTimers[i] < 0.07;
                var hue = 0.52 - intensity * 0.42; // cian (0.52) -> magenta/rosa (~0.10)
                var saturation = 0.75 + intensity * 0.25;
                var brightness = 0.45 + intensity * 0.55 + (isPeak ? 0.15 : 0.0);
                var color = FlxColor.fromHSB(hue, saturation, FlxMath.bound(brightness, 0, 1));
                musicLines[i].color = color;
                glowLines[i].color = color;
                glowLines[i].alpha = 0.08 + intensity * 0.35 + (isPeak ? 0.1 : 0.0);
                musicLines[i].alpha = 0.55 + intensity * 0.45;
            }
        } else {
            for (i in 0...musicLines.length) {
                currentLineHeights[i] *= Math.pow(0.93, elapsed * 60); // Ronda 100: antes 0.93 por frame (más FPS = caída más rápida)
                if (currentLineHeights[i] < 0.1) currentLineHeights[i] = 0;
                musicLines[i].scale.y = currentLineHeights[i] / 2;
                musicLines[i].updateHitbox();
                glowLines[i].scale.y = currentLineHeights[i] / 2;
                glowLines[i].updateHitbox();
                musicLines[i].color = FlxColor.fromRGB(45, 25, 80);
                glowLines[i].alpha = 0.08;
                musicLines[i].alpha = 0.5;
            }
        }
    }

    // ============================================================
    //  PREVISUALIZACIÓN INTELIGENTE (sin reinicio si es la misma)
    // ============================================================
    function schedulePreview():Void
    {
        if (songs.length == 0) return;
        var song = songs[curSelected];
        var songName = song.name;
        var modDir = song.modDir;

        // Si la canción seleccionada es la misma que ya está sonando, NO HACER NADA
        if (previewMusic != null && previewMusic.playing &&
            currentPreviewSong == songName && currentPreviewMod == modDir) {
            return;
        }

        // Si es diferente, programar el cambio (pero NO detener la música actual)
        if (previewDelayTimer != null) {
            previewDelayTimer.cancel();
            previewDelayTimer = null;
        }

        pendingSongName = songName;
        pendingModDir = modDir;
        isWaitingForPreview = true;

        previewDelayTimer = new FlxTimer().start(5.0, function(timer:FlxTimer) {
            isWaitingForPreview = false;
            // Verificar que la canción no haya cambiado mientras esperábamos
            if (songs.length > 0 && curSelected >= 0 && curSelected < songs.length) {
                var currentSong = songs[curSelected];
                if (currentSong.name == pendingSongName && currentSong.modDir == pendingModDir) {
                    // Si la canción actual sigue siendo la misma, cambiar la previsualización
                    stopPreviewMusic(); // Detener la anterior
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
        for (i in 0...musicLines.length) {
            currentLineHeights[i] *= 0.5;
            if (currentLineHeights[i] < 0.5) currentLineHeights[i] = 0;
            peakTimers[i] = 0;
            overshotThisPeak[i] = false;
        }
        bassKickIntensity = 0;
        currentPreviewSong = "";
        currentPreviewMod = "";
    }

    /**
     * Carga el chart real de `songName` (probando "normal" y luego
     * cualquier dificultad disponible) y devuelve el campo interno
     * `song.song` — el nombre real de carpeta de audio, que puede diferir
     * del nombre "externo" usado en la week/lista de Freeplay. Devuelve
     * null si no se pudo cargar ningún chart real.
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

        // Fallback real: el nombre "externo" (el que aparece en la lista
        // de Freeplay/week) no siempre coincide con la carpeta física de
        // audio — algunos mods declaran un nombre "bonito" en la week
        // pero el chart interno trae su propio campo "song" apuntando a
        // la carpeta real (ej. week dice "tutorial-pico-mix" pero el
        // chart trae song:"TPMIX", que es donde el Inst/Voices realmente
        // viven). Si el intento directo falló, se carga el chart real
        // (cualquier dificultad disponible) para leer ese nombre interno
        // y reintentar la resolución de audio con él.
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

    // ============================================================
    //  NAVEGACIÓN
    // ============================================================
    /** Ronda 154: ícono grande de la canción (entra con escala + giro corto), color de acento según la canción. */
    function refreshBigIcon(song:FreeplaySongInfo):Void
    {
        try
        {
            if (bigIcon != null) { FlxTween.cancelTweensOf(bigIcon); remove(bigIcon); bigIcon.destroy(); bigIcon = null; }
            bigIcon = new HealthIcon(WeekData.getSongCharacter(song.name), false, song.modDir);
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

    /** Ronda 154: zoom con retorno del ícono en cada golpe de graves, flotación suave, halo y estado del preview. */
    function updateNowPlayingCard(elapsed:Float):Void
    {
        fxT += elapsed;
        var kick = Math.min(1, bassKickIntensity);
        if (bigIcon != null)
        {
            // escala: vuelve sola a la base (damp) y salta con cada golpe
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
        curSelected = (curSelected + change + songs.length) % songs.length;
        ClientPrefs.lastFreeplaySongIndex = curSelected;
        updateSelectionHighlight();

        var song = songs[curSelected];
        animateTextChange(songTitle, song.name.toUpperCase());
        if (liveBg != null) try { liveBg.tint(WeekData.getSongColor(song.name)); } catch (e:Dynamic) {}
        refreshBigIcon(song);

        availableDifficulties = song.difficulties.copy();
        if (availableDifficulties.length == 0) availableDifficulties = ["normal"];

        // curDifficulty pasa a ser índice DIRECTO sobre availableDifficulties
        // (las dificultades reales del chart), no sobre el array fijo
        // ["easy","normal","hard"] — así se soportan nombres custom
        // (erect, nightmare, hard-2, etc.) que antes eran imposibles de elegir.
        var preferredIdx = availableDifficulties.indexOf("normal");
        if (preferredIdx == -1) preferredIdx = 0;
        curDifficulty = preferredIdx;

        animateTextChange(diffText, availableDifficulties[curDifficulty].toUpperCase());
        diffText.color = FlxColor.WHITE;

        // Sistema real de "Song Variations" — se resetea a la base (índice
        // 0, siempre "") cada vez que se cambia de canción real.
        availableVariations = song.variations != null && song.variations.length > 0 ? song.variations.copy() : [""];
        curVariation = 0;
        updateVariationText();

        updateScore();

        schedulePreview();
        updateScrollOffset();
    }

    function changeDifficulty(change:Int):Void
    {
        var song = songs[curSelected];
        if (availableDifficulties.length <= 1) return;
        curDifficulty = (curDifficulty + change + availableDifficulties.length) % availableDifficulties.length;
        animateTextChange(diffText, availableDifficulties[curDifficulty].toUpperCase());
        diffText.color = FlxColor.WHITE;
        updateScore();
        // Al cambiar dificultad, la canción es la misma, así que no hacemos nada con la preview
        // (ya está sonando o no, pero no se reinicia)
    }

    /**
     * Cicla a la siguiente variación real disponible — mismo patrón que
     * changeDifficulty, pero para el sistema de "Song Variations". Solo
     * hace algo real si la canción actual tiene más de una variación
     * (la base "" más al menos una adicional real).
     */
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

    function updateSelectionHighlight():Void
    {
        var songCounter = 0;
        for (item in listItems) {
            if (item.type == "song") {
                var selected = songCounter == curSelected;
                var dist = Math.abs(songCounter - curSelected);
                if (item.text != null) {
                    FlxTween.cancelTweensOf(item.text);
                    FlxTween.cancelTweensOf(item.text.scale);
                    item.text.color = selected ? FlxColor.fromRGB(255, 200, 255) : FlxColor.WHITE;
                    if (selected) {
                        item.text.alpha = 1.0;
                        item.text.scale.set(1.0, 1.0);
                        FlxTween.tween(item.text.scale, {x: 1.06, y: 1.06}, 0.1, {ease: FlxEase.backOut,
                            onComplete: function(_) { FlxTween.tween(item.text.scale, {x: 1.0, y: 1.0}, 0.08); }});
                    } else {
                        item.text.alpha = dist == 1 ? 0.6 : 0.3;
                        item.text.scale.set(1.0, 1.0);
                    }
                }
                if (item.sprite != null && item.sprite.alive) {
                    item.sprite.color = selected ? FlxColor.fromRGB(80, 20, 120) : FlxColor.fromRGB(30, 30, 50);
                    FlxTween.cancelTweensOf(item.sprite);
                    FlxTween.tween(item.sprite, {alpha: selected ? 0.95 : 0.5}, 0.15, {ease: FlxEase.quadOut});
                }
                songCounter++;
            }
        }
    }

    /**
     * Ronda 155: BPM, notas totales (ambos lados, sin eventos ni sustains), duración (última nota + sustain) y
     * NIVEL = round(notas / segundos * 1.5). Se calcula 0.25 s después de dejar de moverse (leer el chart cuesta) y se
     * guarda en caché por canción+dificultad+mod.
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

    // Ronda 167: caché en disco de la info del chart. Convertir un chart de Codename grande (Rejected VIP: 10402 notas) al
    // pasar por la canción daba un micro congelamiento cada vez que se abría el freeplay; ahora solo la primera vez.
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
            // Ronda 157 (elegido por el usuario): nivel = notas por segundo * 1.5 (densidad; no depende del BPM)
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
            var newAcc = 'Accuracy: ${FlxMath.roundDecimal(highscore.accuracy, 1)}%';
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
        // CRÍTICO: protección real contra doble ejecución — bug real
        // confirmado en un log: LoadingState corría su pipeline completo
        // 2 veces seguidas para la misma canción real, indicando que
        // selectSong() se disparó 2 veces en sucesión rápida (causa
        // exacta no confirmada con certeza — posible rebote real de
        // input), cada una llamando LoadingState.loadAndSwitch por
        // separado y creando 2 instancias reales del pipeline de carga
        // casi simultáneas. Esto explica el comportamiento errático real
        // de scripts de stage cargados por duplicado (ej. lensDrops de
        // NY-Nigth.lua con 2 instancias paralelas del mismo script,
        // interfiriendo entre sí en el reciclado de sprites).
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

        // Sistema real de "Song Variations" — se propaga el ID de
        // variación real seleccionado (o "" si es la base) para que
        // PlayState arme las rutas reales de audio (Inst-<variación>.ogg,
        // Voices-<lado>-<variación>.ogg) con el sufijo correcto.
        PlayState.currentSongVariation = (availableVariations.length > curVariation) ? availableVariations[curVariation] : "";

        // Mismo fallback real que playSongPreview ya usaba solo para el
        // audio de preview — faltaba acá, en el punto que de verdad
        // importa (arrancar el gameplay). Algunos mods declaran un
        // nombre "bonito" en la week (ej. "tutorial-pico-mix") distinto
        // al nombre interno real de la carpeta del chart (ej. "TPMIX"),
        // y sin este fallback el chart NUNCA se encontraba al intentar
        // jugar, aunque el preview de audio en la lista sí funcionara
        // (por tener su propio mecanismo de resolución aparte) — esto
        // bloqueaba por completo la entrada a cualquier canción con esta
        // discrepancia de nombres.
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
        if (pill != null) { chimera.ui.MenuFX.flash(this, pill); chimera.ui.MenuFX.ring(this, pill.x + pill.width * 0.25, pill.y + pill.height / 2); }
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
        for (item in listItems) {
            if (item.sprite != null) { FlxTween.cancelTweensOf(item.sprite); item.sprite.destroy(); }
            if (item.text != null)   { FlxTween.cancelTweensOf(item.text); item.text.destroy(); }
            if (item.icon != null)   { FlxTween.cancelTweensOf(item.icon); item.icon.destroy(); }
        }
        listItems = [];
        if (FlxG.bitmap != null) FlxG.bitmap.clearUnused();
        super.destroy();
    }
}