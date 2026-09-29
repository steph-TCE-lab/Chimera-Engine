package chimera.states;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.math.FlxMath;
import flixel.sound.FlxSound;
import chimera.ui.HealthIcon;
import chimera.backend.*;
import chimera.ui.CustomFadeTransition;
import flixel.effects.particles.FlxEmitter;
import flixel.effects.particles.FlxParticle;
using StringTools;

class StoryMenuState extends FlxState
{
    // Ronda 160: Psych StoryMenuState.weekCompleted (scripts lo marcan tras terminar una week).
    public static var weekCompleted:Map<String, Bool> = new Map();
    var menuH:FlxSprite;
    var darkOverlay:FlxSprite;

    var weekBg:FlxSprite;
    var targetColor:FlxColor = FlxColor.fromRGB(20, 20, 35);

    var weekItems:Array<FlxSprite> = [];
    var weekLabels:Array<FlxText> = [];
    // Ronda 107: transición suave de selección (alpha, color, desplazamiento) en vez de saltos.
    var weekTargetAlpha:Array<Float> = [];
    var weekHl:Array<Float> = [];
    var weekScoreTexts:Array<FlxText> = [];

    var topBar:FlxSprite;
    var titleLabel:FlxText;
    var topLine:FlxSprite;

    var detailBg:FlxSprite;
    var weekNameText:FlxText;
    var songsListText:FlxText;
    var diffText:FlxText;
    var scoreText:FlxText;
    var instructionsText:FlxText;
    var modText:FlxText;
    var modStatsText:FlxText;
    var arrowLeft:FlxText;
    var arrowRight:FlxText;
    var noWeeksText:FlxText;

    var curSelected:Int = 0;
    var curDifficulty:Int = 1;
    var difficulties:Array<String> = ["easy", "normal", "hard"];
    var availableDifficulties:Array<String> = [];

    // Ronda 174: animaciones por frame (entrada, cambio de semana/dificultad, puntaje, confirmar, bloqueada).
    var _introT:Float = 0;
    var _rightObjs:Array<FlxSprite> = [];
    var _rightBaseX:Array<Float> = [];
    var _topObjs:Array<FlxSprite> = [];
    var _topBaseY:Array<Float> = [];
    var _nameAnim:Float = 0;
    var _diffAnim:Float = 0;
    var _diffDir:Int = 0;
    var _lerpScore:Float = 0;
    var _targetScore:Float = 0;
    var _shownScore:Int = -1;
    var _lockShake:Float = 0;
    var _confirmT:Float = -1;
    var _parallax:chimera.ui.MenuDepth.MenuParallax; // Ronda 176

    var diffColors:Array<FlxColor> = [
        FlxColor.fromRGB(100, 200, 100),
        FlxColor.fromRGB(255, 200, 50),
        FlxColor.fromRGB(255, 80, 80)
    ];

    override public function create():Void
    {
        super.create();
        FlxG.autoPause = false;

        #if DISCORD_ALLOWED
        DiscordClient.setStoryMenuPresence();
        #end

        WeekData.reloadWeeks();

        menuH = new FlxSprite();
        var img = Paths.image("MenuH");
        if (img != null)
        {
            menuH.loadGraphic(img);
            var scaleX = FlxG.width / menuH.width;
            var scaleY = FlxG.height / menuH.height;
            menuH.scale.set(scaleX, scaleY);
            menuH.updateHitbox();
            menuH.setPosition(0, 0);
        }
        else
        {
            menuH.makeGraphic(FlxG.width, FlxG.height, FlxColor.fromRGB(20, 20, 35));
        }
        menuH.scrollFactor.set();
        menuH.antialiasing = ClientPrefs.globalAntialiasing;
        add(menuH);
        _parallax = new chimera.ui.MenuDepth.MenuParallax(menuH, 20, 12);

        darkOverlay = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
        darkOverlay.alpha = 0.25;
        darkOverlay.scrollFactor.set();
        add(darkOverlay);
        add(new chimera.ui.LiveBackground(false, 24)); // Ronda 89: fondo vivo
        add(chimera.ui.MenuDepth.vignette(0.65)); // Ronda 176

        weekBg = new FlxSprite(0, 70).makeGraphic(FlxG.width - 420, Std.int(FlxG.height * 0.35), FlxColor.fromRGB(10, 10, 25, 180));
        add(weekBg);

        topBar = new FlxSprite().makeGraphic(FlxG.width, 70, FlxColor.fromRGB(15, 15, 25, 220));
        addTop(topBar);

        topLine = new FlxSprite(0, 70).makeGraphic(FlxG.width, 3, FlxColor.fromRGB(180, 80, 255));
        addTop(topLine);

        // Ambientación real — pedido explícito ("mejor ambientación
        // para historystate"). Mismo sistema real de partículas ya
        // confirmado funcional en ModsMenuState — chispas cálidas
        // subiendo de fondo, dando vida visual sin tocar ninguna
        // lógica funcional existente del menú.
        add(buildAmbientParticles());

        // Glow real pulsante sutil sobre la línea superior — un
        // pequeño detalle de vida visual real, con FlxTween (mismo
        // patrón ya usado en el resto del archivo para animaciones).
        topLine.alpha = 0.7;
        FlxTween.tween(topLine, {alpha: 1}, 1.2, {type: flixel.tweens.FlxTweenType.PINGPONG, ease: FlxEase.quadInOut});

        var font = Paths.font("vcr");
        if (font == null) font = "_sans";

        titleLabel = new FlxText(30, 10, 600, "MODO HISTORIA", 42);
        titleLabel.setFormat(font, 42, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.fromRGB(100, 0, 180));
        titleLabel.updateHitbox();
        addTop(titleLabel);

        detailBg = new FlxSprite(FlxG.width - 420, 70).makeGraphic(420, FlxG.height - 70, FlxColor.fromRGB(10, 10, 20, 200));
        addRight(detailBg);

        var detailLine = new FlxSprite(FlxG.width - 420, 70).makeGraphic(3, FlxG.height - 70, FlxColor.fromRGB(180, 80, 255));
        addRight(detailLine);

        var safeWidth = Math.max(FlxG.width, 1);
        weekNameText = new FlxText(FlxG.width - 410, 100, safeWidth, " ", 38);
        weekNameText.setFormat(font, 38, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
        weekNameText.updateHitbox();
        addRight(weekNameText);

        var divider1 = new FlxSprite(FlxG.width - 410, 155).makeGraphic(390, 2, FlxColor.fromRGB(80, 80, 100));
        addRight(divider1);

        var songsLabel = new FlxText(FlxG.width - 410, 168, 400, "CANCIONES", 18);
        songsLabel.setFormat(font, 18, FlxColor.fromRGB(180, 80, 255), LEFT);
        songsLabel.updateHitbox();
        addRight(songsLabel);

        songsListText = new FlxText(FlxG.width - 410, 195, safeWidth, " ", 26);
        songsListText.setFormat(font, 26, FlxColor.fromRGB(220, 220, 220), LEFT);
        songsListText.updateHitbox();
        addRight(songsListText);

        var divider2 = new FlxSprite(FlxG.width - 410, 360).makeGraphic(390, 2, FlxColor.fromRGB(80, 80, 100));
        addRight(divider2);

        var scoreLabel = new FlxText(FlxG.width - 410, 373, 400, "MEJOR PUNTAJE", 18);
        scoreLabel.setFormat(font, 18, FlxColor.fromRGB(180, 80, 255), LEFT);
        scoreLabel.updateHitbox();
        addRight(scoreLabel);

        scoreText = new FlxText(FlxG.width - 410, 398, 400, "0", 32);
        scoreText.setFormat(font, 32, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
        scoreText.updateHitbox();
        addRight(scoreText);

        var divider3 = new FlxSprite(FlxG.width - 410, 445).makeGraphic(390, 2, FlxColor.fromRGB(80, 80, 100));
        addRight(divider3);

        var diffLabel = new FlxText(FlxG.width - 410, 458, 400, "DIFICULTAD", 18);
        diffLabel.setFormat(font, 18, FlxColor.fromRGB(180, 80, 255), LEFT);
        diffLabel.updateHitbox();
        addRight(diffLabel);

        arrowLeft = new FlxText(FlxG.width - 410, 488, 30, "<", 30);
        arrowLeft.setFormat(font, 30, FlxColor.WHITE, LEFT);
        arrowLeft.updateHitbox();
        addRight(arrowLeft);

        diffText = new FlxText(FlxG.width - 372, 488, 300, "NORMAL", 30);
        diffText.setFormat(font, 30, diffColors[1], LEFT, OUTLINE, FlxColor.BLACK);
        diffText.updateHitbox();
        addRight(diffText);

        arrowRight = new FlxText(FlxG.width - 100, 488, 30, ">", 30);
        arrowRight.setFormat(font, 30, FlxColor.WHITE, LEFT);
        arrowRight.updateHitbox();
        addRight(arrowRight);

        instructionsText = new FlxText(FlxG.width - 410, FlxG.height - 110, 400, "ARRIBA / ABAJO : Semana\nIZQ / DER : Dificultad\nENTER : Jugar   ESC : Volver", 18);
        instructionsText.setFormat(font, 18, FlxColor.fromRGB(150, 150, 150), LEFT);
        instructionsText.updateHitbox();
        addRight(instructionsText);

        modText = new FlxText(30, 44, 600, " ", 16);
        modText.setFormat(font, 16, FlxColor.fromRGB(130, 100, 180), LEFT);
        modText.updateHitbox();
        addTop(modText);

        modStatsText = new FlxText(30, 64, 600, " ", 16);
        modStatsText.setFormat(font, 16, FlxColor.fromRGB(130, 100, 180), LEFT);
        modStatsText.updateHitbox();
        addTop(modStatsText);

        updateModText();
        buildWeekList();

        if (WeekData.storyWeeksList == null || WeekData.storyWeeksList.length == 0)
        {
            noWeeksText = new FlxText(0, FlxG.height / 2, FlxG.width, "No hay semanas disponibles.\nAgrega mods con weeks jugables.", 32);
            noWeeksText.setFormat(font, 32, FlxColor.YELLOW, CENTER, OUTLINE, FlxColor.BLACK);
            noWeeksText.updateHitbox();
            add(noWeeksText);
        }
        else
        {
            changeSelection(0);
        }
    }

    function addTop(o:FlxSprite):Void
    {
        _topObjs.push(o);
        _topBaseY.push(o.y);
        o.y -= 90;
        add(o);
    }

    function addRight(o:FlxSprite):Void
    {
        _rightObjs.push(o);
        _rightBaseX.push(o.x);
        o.x += 440;
        add(o);
    }

    static inline function prog(t:Float, start:Float, dur:Float):Float
    {
        var p = (t - start) / dur;
        return p < 0 ? 0 : (p > 1 ? 1 : p);
    }

    /** Ronda 174: posiciona barra superior y panel derecho (entrada + desplazamientos de selección/dificultad). */
    function animatePanels(elapsed:Float):Void
    {
        _introT += elapsed;
        _nameAnim = Math.max(0, _nameAnim - elapsed * 4.5);
        _diffAnim = Math.max(0, _diffAnim - elapsed * 6);

        if (_introT < 1)
        {
            var pt = FlxEase.expoOut(prog(_introT, 0, 0.6));
            for (i in 0..._topObjs.length) _topObjs[i].y = _topBaseY[i] - 90 * (1 - pt);
        }
        var rOff = 440 * (1 - FlxEase.expoOut(prog(_introT, 0.08, 0.65)));
        var nameE = FlxEase.cubeOut(1 - _nameAnim);
        var diffE = FlxEase.cubeOut(1 - _diffAnim);
        for (i in 0..._rightObjs.length)
        {
            var o = _rightObjs[i];
            var x = _rightBaseX[i] + rOff;
            if (o == weekNameText) { x += 50 * (1 - nameE); o.alpha = nameE; }
            else if (o == songsListText) { x += 80 * (1 - nameE); o.alpha = nameE; }
            else if (o == diffText) { x += _diffDir * 24 * (1 - diffE); o.alpha = 0.3 + 0.7 * diffE; }
            else if (o == arrowLeft || o == arrowRight)
            {
                var dir = o == arrowLeft ? -1 : 1;
                var push = (_diffDir == dir) ? 8 * (1 - diffE) : 0;
                x += dir * (push + (Math.sin(_introT * 4) + 1) * 2);
            }
            o.x = x;
        }

        // Puntaje que cuenta hasta el valor real (como el lerpScore de Psych).
        _lerpScore += (_targetScore - _lerpScore) * (1 - Math.exp(-elapsed * 12));
        if (Math.abs(_targetScore - _lerpScore) < 1) _lerpScore = _targetScore;
        var shown = Math.round(_lerpScore);
        if (shown != _shownScore) { _shownScore = shown; scoreText.text = Std.string(shown); }
    }

    function updateModText():Void
    {
        var modsList = Mods.getModsList();
        var activeMod = Mods.currentModDirectory;
        if (activeMod != null && activeMod.length > 0)
            modText.text = 'Mod activo: $activeMod';
        else
            modText.text = 'Sin mod activo';
        modStatsText.text = '${modsList.length} mod(s) cargado(s)';
    }

    function buildWeekList():Void
    {
        if (WeekData.storyWeeksList == null) return;
        for (i in 0...WeekData.storyWeeksList.length)
        {
            var itemBg = new FlxSprite(0, 0).makeGraphic(Std.int(FlxG.width - 440), 70, FlxColor.fromRGB(30, 30, 50, 200));
            weekItems.push(itemBg);
            weekTargetAlpha.push(0.3);
            weekHl.push(0);
            add(itemBg);

            var label = new FlxText(20, 0, FlxG.width - 480, " ", 36);
            label.setFormat(Paths.font("vcr.ttf"), 36, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
            label.updateHitbox();
            weekLabels.push(label);
            add(label);

            var scoreSmall = new FlxText(0, 0, FlxG.width - 460, " ", 18);
            scoreSmall.setFormat(Paths.font("vcr"), 18, FlxColor.fromRGB(200, 200, 200), RIGHT);
            scoreSmall.updateHitbox();
            weekScoreTexts.push(scoreSmall);
            add(scoreSmall);
        }
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        animatePanels(elapsed);
        var nW = WeekData.storyWeeksList != null ? WeekData.storyWeeksList.length : 0;
        _parallax.selY = chimera.ui.MenuDepth.MenuParallax.frac(curSelected, nW);
        _parallax.update(elapsed);
        if (_confirmT != -1)
        {
            if (_confirmT >= 0) updateConfirm(elapsed);
            return; // -2: ya se pidió la carga, sin más input
        }

        // CRÍTICO: pedido explícito del usuario — sub-state de ajustes
        // rápidos, mismo acceso real que en Freeplay.
        if (FlxG.keys.justPressed.TAB)
        {
            openSubState(new chimera.states.QuickOptionsSubState());
            return;
        }

        if (WeekData.storyWeeksList == null || WeekData.storyWeeksList.length == 0)
        {
            if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.BACKSPACE)
            {
                CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                    FlxG.switchState(() -> new TitleState());
                });
            }
            return;
        }

        if (FlxG.keys.justPressed.UP || FlxG.keys.justPressed.W)
            changeSelection(-1);
        if (FlxG.keys.justPressed.DOWN || FlxG.keys.justPressed.S)
            changeSelection(1);

        if (FlxG.keys.justPressed.LEFT || FlxG.keys.justPressed.A)
            changeDifficulty(-1);
        if (FlxG.keys.justPressed.RIGHT || FlxG.keys.justPressed.D)
            changeDifficulty(1);

        if (_introT >= 0.3 && (FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.SPACE))
            startWeek();
        if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.BACKSPACE)
        {
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                FlxG.switchState(() -> new TitleState());
            });
        }

        var fMove:Float = 1 - Math.exp(-elapsed * 10);
        var fHl:Float = 1 - Math.exp(-elapsed * 14);
        for (i in 0...weekItems.length)
        {
            var targetY:Float = 80 + (i - curSelected) * 76 + FlxG.height / 2 - 108;
            weekItems[i].y = FlxMath.lerp(weekItems[i].y, targetY, fMove); // Ronda 100
            // Ronda 107: resaltado que se desvanece + la semana elegida se adelanta un poco.
            var t:Float = (i == curSelected) ? 1 : 0;
            weekHl[i] += (t - weekHl[i]) * fHl;
            weekItems[i].alpha += (weekTargetAlpha[i] - weekItems[i].alpha) * fHl;
            weekItems[i].color = FlxColor.interpolate(FlxColor.fromRGB(30, 30, 50), FlxColor.fromRGB(80, 20, 120), weekHl[i]);
            // Ronda 174: entrada escalonada desde la izquierda.
            var introOff:Float = -FlxG.width * 0.7 * (1 - FlxEase.expoOut(prog(_introT, 0.1 + Math.min(i, 8) * 0.06, 0.55)));
            weekItems[i].x = 18 * weekHl[i] + introOff;
            if (i == curSelected && _lockShake > 0) weekItems[i].x += Math.sin(_lockShake * 70) * 10 * _lockShake;
            weekLabels[i].x = weekItems[i].x + 20 + 8 * weekHl[i];
            weekLabels[i].y = weekItems[i].y + 14;
            weekScoreTexts[i].x = weekItems[i].x;
            weekScoreTexts[i].y = weekItems[i].y + 50;
        }
        _lockShake = Math.max(0, _lockShake - elapsed * 2.5);
    }

    function getWeekAvailableDifficulties(week:Dynamic):Array<String>
    {
        if (week == null) return ["normal"];
        var songsArray:Array<Array<Dynamic>> = week.songs;
        if (songsArray == null || songsArray.length == 0) return ["normal"];

        var commonDiffs:Array<String> = null;
        var modDir = week.modDirectory != null ? week.modDirectory : "base";
        for (songArr in songsArray)
        {
            if (songArr == null || songArr.length == 0) continue;
            var songName = Std.string(songArr[0]).toLowerCase();
            var diffs = Song.getAvailableDifficulties(songName, modDir);
            if (diffs.length == 0) diffs = ["normal"];
            if (commonDiffs == null)
                commonDiffs = diffs.copy();
            else
            {
                var newCommon:Array<String> = [];
                for (d in commonDiffs)
                    if (diffs.contains(d))
                        newCommon.push(d);
                commonDiffs = newCommon;
                if (commonDiffs.length == 0) break;
            }
        }
        if (commonDiffs == null || commonDiffs.length == 0) commonDiffs = ["normal"];
        return commonDiffs;
    }

    function changeSelection(change:Int):Void
    {
        if (WeekData.storyWeeksList == null || WeekData.storyWeeksList.length == 0) return;
        curSelected = (curSelected + change + WeekData.storyWeeksList.length) % WeekData.storyWeeksList.length;

        for (i in 0...WeekData.storyWeeksList.length)
        {
            var week = WeekData.getStoryWeek(i);
            if (week == null) continue;

            var selected = i == curSelected;
            var dist = Math.abs(i - curSelected);
            var weekKey = WeekData.getWeekKey(week, i);
            var baseLabel = (week.storyName != null && week.storyName != "") ? week.storyName.toUpperCase() : weekKey.toUpperCase();
            var locked = !WeekData.isWeekUnlocked(week);
            weekLabels[i].text = locked ? "🔒 " + baseLabel : baseLabel;
            weekTargetAlpha[i] = locked ? (selected ? 0.5 : 0.25) : (selected ? 1.0 : (dist == 1 ? 0.6 : 0.3));
            weekLabels[i].color = selected ? FlxColor.fromRGB(255, 200, 255) : FlxColor.WHITE;

            var ws = Highscore.getWeekScore(weekKey, curDiffInt());
            weekScoreTexts[i].text = ws.cleared ? 'Score: ${ws.score}' : '';
            weekScoreTexts[i].x = weekItems[i].x;
            weekScoreTexts[i].fieldWidth = weekItems[i].width - 20;
        }

        var selWeek = WeekData.getStoryWeek(curSelected);
        if (selWeek != null)
        {
            weekNameText.text = (selWeek.storyName != null && selWeek.storyName != "") ? selWeek.storyName.toUpperCase() : selWeek.weekName.toUpperCase();

            var songList = "";
            var songsArray:Array<Array<Dynamic>> = selWeek.songs;
            if (songsArray != null)
            {
                for (song in songsArray)
                {
                    if (song != null && song.length > 0)
                        songList += "• " + Std.string(song[0]).toUpperCase() + "\n";
                }
            }
            songsListText.text = songList;

            var weekKey = WeekData.getWeekKey(selWeek, curSelected);
            var ws = Highscore.getWeekScore(weekKey, curDiffInt());
            _targetScore = ws.score;

            if (selWeek.modDirectory != null && selWeek.modDirectory.length > 0)
                modText.text = 'Mod: ${selWeek.modDirectory}';

            availableDifficulties = getWeekAvailableDifficulties(selWeek);
            // Ronda 57: dificultades custom de la week (erect, soft...) se agregan después de easy/normal/hard.
            for (d in availableDifficulties) if (!difficulties.contains(d)) difficulties.push(d);
            if (availableDifficulties.length > 0)
            {
                if (!availableDifficulties.contains(difficulties[curDifficulty]))
                {
                    if (availableDifficulties.contains("normal"))
                        curDifficulty = difficulties.indexOf("normal");
                    else
                        curDifficulty = difficulties.indexOf(availableDifficulties[0]);
                    if (curDifficulty < 0) curDifficulty = 0;
                }
            }
            updateDifficultyDisplay();
        }

        if (change != 0)
        {
            _nameAnim = 1;
            var snd = Paths.sound("scrollMenu");
            if (snd != null) FlxG.sound.play(snd, 0.4);
        }
    }

    function changeDifficulty(change:Int):Void
    {
        if (availableDifficulties == null || availableDifficulties.length == 0) return;
        var currentIdx = curDifficulty;
        var newIdx = currentIdx + change;
        if (newIdx < 0) newIdx = difficulties.length - 1;
        if (newIdx >= difficulties.length) newIdx = 0;
        var attempts = 0;
        while (!availableDifficulties.contains(difficulties[newIdx]) && attempts < difficulties.length)
        {
            newIdx = (newIdx + change + difficulties.length) % difficulties.length;
            attempts++;
            if (newIdx == currentIdx) break;
        }
        curDifficulty = newIdx;
        _diffDir = change < 0 ? -1 : 1;
        _diffAnim = 1;
        updateDifficultyDisplay();
    }

    /** Ronda 57: índice real de la dificultad (0/1/2 o custom 3+ de CoolUtil); Highscore la guarda por nombre. */
    function curDiffInt():Int
        return CoolUtil.difficultyToInt(difficulties[curDifficulty]);

    function updateDifficultyDisplay():Void
    {
        var diffName = difficulties[curDifficulty];
        var available = (availableDifficulties != null) ? availableDifficulties.contains(diffName) : true;
        diffText.text = diffName.toUpperCase();
        if (available)
            diffText.color = (curDifficulty < diffColors.length) ? diffColors[curDifficulty] : FlxColor.fromRGB(190, 120, 255);
        else
            diffText.color = FlxColor.GRAY;


        var selWeek = WeekData.getStoryWeek(curSelected);
        if (selWeek != null)
        {
            var weekKey = WeekData.getWeekKey(selWeek, curSelected);
            var ws = Highscore.getWeekScore(weekKey, curDiffInt());
            _targetScore = ws.score;
        }
    }

    function startWeek():Void
    {
        if (WeekData.storyWeeksList == null || WeekData.storyWeeksList.length == 0) return;
        var week = WeekData.getStoryWeek(curSelected);
        if (week == null) return;

        if (!WeekData.isWeekUnlocked(week))
        {
            var lockedSnd = Paths.sound("cancelMenu");
            if (lockedSnd != null) FlxG.sound.play(lockedSnd, 0.5);
            _lockShake = 1;
            return;
        }

        var songsArray:Array<Array<Dynamic>> = week.songs;
        if (songsArray == null || songsArray.length == 0) return;

        // Ronda 174: parpadeo de confirmación (~0.9 s, como Psych) antes de cargar.
        var conf = Paths.sound("confirmMenu");
        if (conf != null) FlxG.sound.play(conf, 0.7);
        _confirmT = 0;
    }

    function updateConfirm(elapsed:Float):Void
    {
        _confirmT += elapsed;
        var on = Std.int(_confirmT / 0.07) % 2 == 0;
        for (i in 0...weekItems.length)
        {
            if (i == curSelected)
            {
                weekItems[i].color = on ? FlxColor.fromRGB(200, 120, 255) : FlxColor.fromRGB(80, 20, 120);
                weekLabels[i].color = on ? FlxColor.WHITE : FlxColor.fromRGB(255, 200, 255);
                var sc = 1 + 0.05 * FlxEase.backOut(prog(_confirmT, 0, 0.3));
                weekLabels[i].scale.set(sc, sc);
            }
            else
            {
                weekItems[i].alpha = Math.max(0, weekItems[i].alpha - elapsed * 2);
                weekLabels[i].alpha = weekItems[i].alpha;
                weekScoreTexts[i].alpha = weekItems[i].alpha;
            }
        }
        if (_confirmT >= 0.9)
        {
            _confirmT = -2; // ya disparado
            if (!doStartWeek()) resetConfirm();
        }
    }

    function resetConfirm():Void
    {
        _confirmT = -1;
        for (i in 0...weekItems.length)
        {
            weekLabels[i].alpha = 1;
            weekScoreTexts[i].alpha = 1;
            weekLabels[i].scale.set(1, 1);
        }
        changeSelection(0);
    }

    function doStartWeek():Bool
    {
        var week = WeekData.getStoryWeek(curSelected);
        if (week == null) return false;
        var songsArray:Array<Array<Dynamic>> = week.songs;
        if (songsArray == null || songsArray.length == 0) return false;

        var diff = difficulties[curDifficulty];
        if (!availableDifficulties.contains(diff))
            diff = availableDifficulties[0];

        if (FlxG.sound.music != null) FlxG.sound.music.stop();
        FlxG.sound.list.forEach(function(s:FlxSound) { if (s != null) s.stop(); });

        PlayState.isStoryMode = true;
        // Ronda 56: índice de la dificultad realmente cargada (diff puede caer a availableDifficulties[0]).
        PlayState.storyDifficulty = CoolUtil.difficultyToInt(diff);
        CoolUtil.setDifficultyDisplayFromWeek(week.difficulties);
        PlayState.storyWeek = curSelected;
        PlayState.storyPlaylist = [];
        PlayState.campaignScore = 0;
        PlayState.campaignMisses = 0;
        PlayState.campaignResults = [];     // Ronda 74
        PlayState.storyWaitForStart = false;
        for (song in songsArray)
        {
            if (song != null && song.length > 0)
                PlayState.storyPlaylist.push(song[0]);
        }

        var firstSong = Std.string(songsArray[0][0]).toLowerCase();
        var formattedName = Song.formatToSongPath(firstSong);
        var diffSuffix = (diff != "normal") ? "-" + diff : "";
        var weekModDir = week.modDirectory != null ? week.modDirectory : null;
        PlayState.SONG = Song.loadFromJson(formattedName + diffSuffix, formattedName, weekModDir);
        if (PlayState.SONG == null || PlayState.SONG.notes.length == 0)
        {
            FlxG.log.warn("No se pudo cargar la canción o no tiene notas");
            return false;
        }
        LoadingState.loadAndSwitch(PlayState.SONG, weekModDir);
        return true;
    }

    /**
     * Partículas ambientales tipo "embers" — mismo sistema real ya
     * confirmado funcional en ModsMenuState (chispas cálidas subiendo
     * con movimiento lateral errático). Pedido explícito ("mejor
     * ambientación para historystate").
     */
    function buildAmbientParticles():FlxTypedEmitter<FlxParticle>
    {
        var emitter = new FlxTypedEmitter<FlxParticle>(0, FlxG.height + 20);
        emitter.width = FlxG.width;

        for (i in 0...30)
        {
            var p = new FlxParticle();
            var size = 2 + Std.int(FlxG.random.float(0, 3));
            p.makeGraphic(size, size, FlxColor.WHITE);
            emitter.add(p);
        }

        emitter.velocity.set(-25, -70, 25, -25, -25, -90, 25, -40);
        emitter.acceleration.set(-15, 0, 15, 0, -15, 0, 15, 0);
        emitter.alpha.set(0.7, 0.8, 0, 0);
        emitter.scale.set(0.5, 0.5, 1.2, 1.2, 0.5, 0.5, 1.2, 1.2);
        emitter.lifespan.set(3.5, 6.5);
        emitter.color.set(FlxColor.fromRGB(200, 140, 255), FlxColor.fromRGB(255, 180, 220));

        emitter.start(false, 0.22, 0);
        return emitter;
    }
}   