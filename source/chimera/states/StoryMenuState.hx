package chimera.states;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.math.FlxMath;
import flixel.sound.FlxSound;
import flixel.graphics.FlxGraphic;
import openfl.display.BitmapData;
import openfl.display.BlendMode;
import openfl.filters.ColorMatrixFilter;
import openfl.geom.Point;
import chimera.ui.HealthIcon;
import chimera.backend.*;
import chimera.ui.CustomFadeTransition;
import flixel.effects.particles.FlxEmitter;
import flixel.effects.particles.FlxParticle;
using StringTools;

/**
 * Modo Historia estilo Psych: título de cada semana en images/storymenu/<archivo de la week>.png (base 400x100)
 * y fondo en images/menubackgrounds/menu_<nombre>.png; sin imagen se muestra el nombre en texto.
 */
class StoryMenuState extends FlxState
{
    // Psych StoryMenuState.weekCompleted (los scripts lo marcan al terminar una week).
    public static var weekCompleted:Map<String, Bool> = new Map();

    static inline var PANEL_W:Int = 420;
    static inline var BAR_H:Int = 110;
    static inline var TITLE_W:Float = 400;   // medida base de las imágenes de semana (casi todas 400x100)
    static inline var TITLE_H:Float = 100;
    static inline var SEL_SCALE:Float = 1.5;
    static inline var SIDE_SCALE:Float = 0.9;
    static inline var TITLE_GAP:Float = 120;

    var weekBgSpr:FlxSprite;
    var _weekBgKey:String = null;
    var _bgFade:Float = 1;
    var darkOverlay:FlxSprite;

    var titles:Array<FlxSprite> = [];
    var titleFit:Array<Float> = [];
    var titleCurScale:Array<Float> = [];
    var titleCy:Array<Float> = [];
    var titleLocked:Array<Bool> = [];
    var lockText:FlxText;

    var bottomBar:FlxSprite;
    var bottomLine:FlxSprite;
    var weekStoryText:FlxText;
    var weekModText:FlxText;
    var _bottomObjs:Array<FlxSprite> = [];
    var _bottomBaseY:Array<Float> = [];

    var weekNameText:FlxText;
    var songsListText:FlxText;
    var weekLevelText:FlxText;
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

    var _introT:Float = 0;
    var _rightObjs:Array<FlxSprite> = [];
    var _rightBaseX:Array<Float> = [];
    var _nameAnim:Float = 0;
    var _diffAnim:Float = 0;
    var _diffDir:Int = 0;
    var _lerpScore:Float = 0;
    var _targetScore:Float = 0;
    var _shownScore:Int = -1;
    var _lockShake:Float = 0;
    var _confirmT:Float = -1;

    var _bop:Float = 0;
    var _bassAvg:Float = 0;
    var _kickCooldown:Float = 0;
    var _levelTimer:FlxTimer = null;
    var _songLines:Array<String> = [];

    var rays:FlxSprite;
    var glow:FlxSprite;
    var burst:FlxTypedEmitter<FlxParticle>;
    var frontEmbers:FlxTypedEmitter<FlxParticle>;
    var barShine:FlxSprite;
    var panelShine:FlxSprite;
    var _fxT:Float = 0;
    var weekIcon:HealthIcon = null;
    var _weekIconKey:String = null;
    var _iconBase:Float = 1;
    var _bOff:Float = 0;
    var aura:FlxSprite;
    var _auraFor:Int = -1;
    var orbit:Array<FlxSprite> = [];
    var streak:FlxSprite;
    var leftFlash:FlxSprite;
    var _streakT:Float = 1;
    var visualizer:chimera.ui.AudioVisualizer;
    var _spec:Array<Float> = null;
    var _bgBaseScale:Float = 1;
    static inline var VIS_N:Int = 44;
    var _lastImgKey:String = null;   // última imagen resuelta por imageOrNull (para releer el archivo si la textura está solo en GPU)
    var _lastImgMod:String = null;
    static var _raysG:FlxGraphic;
    static var _glowG:FlxGraphic;
    static var _dotG:FlxGraphic;

    static function dotGraphic():FlxGraphic
    {
        if (_dotG != null && _dotG.bitmap != null) return _dotG;
        var n = 16;
        var b = new BitmapData(n, n, true, 0);
        var c = n / 2;
        for (yy in 0...n) for (xx in 0...n)
        {
            var dx = xx - c + 0.5, dy = yy - c + 0.5;
            var r = Math.sqrt(dx * dx + dy * dy) / c;
            if (r > 1) continue;
            var a = r < 0.55 ? 1.0 : Math.max(0, 1 - (r - 0.55) / 0.45);
            b.setPixel32(xx, yy, (Std.int(a * 255) << 24) | 0xFFFFFF);
        }
        _dotG = FlxGraphic.fromBitmapData(b, false, "chimera_story_dot");
        _dotG.persist = true;
        _dotG.destroyOnNoUse = false;
        return _dotG;
    }

    var diffColors:Array<FlxColor> = [
        FlxColor.fromRGB(100, 200, 100),
        FlxColor.fromRGB(192, 132, 252),
        FlxColor.fromRGB(255, 80, 80)
    ];

    override public function create():Void
    {
        super.create();
        chimera.backend.AudioManager.ensureMenuMusic();
        FlxG.autoPause = false;

        #if DISCORD_ALLOWED
        DiscordClient.setStoryMenuPresence();
        #end

        WeekData.ensureWeeksLoaded();
        var leftW:Int = FlxG.width - PANEL_W;

        add(new chimera.ui.LiveBackground(true, 40));

        weekBgSpr = new FlxSprite();
        weekBgSpr.antialiasing = ClientPrefs.globalAntialiasing;
        weekBgSpr.visible = false;
        add(weekBgSpr);

        darkOverlay = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
        darkOverlay.alpha = 0.12;
        darkOverlay.scrollFactor.set();
        add(darkOverlay);
        add(chimera.ui.MenuDepth.vignette(0.65));
        add(buildAmbientParticles());

        var font = Paths.font("vcr");
        if (font == null) font = "_sans";

        buildTitleFx();
        aura = new FlxSprite();
        aura.antialiasing = true;
        aura.visible = false;
        add(aura);
        buildWeekList(font);
        buildOrbitAndStreak();
        burst = buildBurst();
        add(burst);
        frontEmbers = buildFrontEmbers();
        add(frontEmbers);

        lockText = new FlxText(0, 0, leftW, "BLOQUEADA", 28);
        lockText.setFormat(font, 28, FlxColor.fromRGB(255, 120, 120), CENTER, OUTLINE, FlxColor.BLACK);
        lockText.visible = false;
        add(lockText);

        bottomBar = new FlxSprite(0, FlxG.height - BAR_H).makeGraphic(leftW, BAR_H, FlxColor.fromRGB(15, 10, 30, 215));
        addBottom(bottomBar);
        var visGap = 3.0;
        var visBw = (leftW - visGap * (VIS_N + 1)) / VIS_N;
        visualizer = new chimera.ui.AudioVisualizer(visGap, leftW - visGap * 2, FlxG.height - BAR_H, VIS_N, 46, visBw, false);
        add(visualizer);
        bottomLine = new FlxSprite(0, FlxG.height - BAR_H).makeGraphic(leftW, 3, FlxColor.fromRGB(180, 80, 255));
        addBottom(bottomLine);
        weekStoryText = new FlxText(10, FlxG.height - BAR_H + 8, leftW - 20, " ", 34);
        weekStoryText.setFormat(font, 34, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
        addBottom(weekStoryText);
        weekModText = new FlxText(10, FlxG.height - BAR_H + 52, leftW - 20, " ", 18);
        weekModText.setFormat(font, 18, FlxColor.fromRGB(200, 170, 255), CENTER);
        addBottom(weekModText);
        barShine = new FlxSprite(0, FlxG.height - BAR_H).makeGraphic(140, 3, FlxColor.WHITE);
        barShine.blend = BlendMode.ADD;
        barShine.alpha = 0.8;
        addBottom(barShine);

        var px:Float = FlxG.width - PANEL_W;
        addRight(new FlxSprite(px, 0).makeGraphic(PANEL_W, FlxG.height, FlxColor.fromRGB(58, 22, 96, 235)));
        addRight(new FlxSprite(px, 0).makeGraphic(3, FlxG.height, FlxColor.fromRGB(190, 110, 255)));

        var header = new FlxText(px + 12, 10, PANEL_W - 24, "MODO HISTORIA", 22);
        header.setFormat(font, 22, FlxColor.fromRGB(230, 200, 255), LEFT, OUTLINE, FlxColor.fromRGB(60, 0, 110));
        addRight(header);

        weekNameText = new FlxText(px + 12, 40, PANEL_W - 24, " ", 32);
        weekNameText.setFormat(font, 32, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
        addRight(weekNameText);

        addRight(new FlxSprite(px + 12, 86).makeGraphic(PANEL_W - 24, 2, FlxColor.fromRGB(150, 90, 210)));
        addRight(label(px + 12, 94, "CANCIONES", font));

        songsListText = new FlxText(px + 12, 118, PANEL_W - 24, " ", 20);
        songsListText.setFormat(font, 20, FlxColor.fromRGB(235, 225, 245), LEFT);
        addRight(songsListText);

        addRight(new FlxSprite(px + 12, 330).makeGraphic(PANEL_W - 24, 2, FlxColor.fromRGB(150, 90, 210)));
        addRight(label(px + 12, 338, "NIVEL DE LA SEMANA (promedio)", font));
        weekLevelText = new FlxText(px + 12, 362, PANEL_W - 24, "...", 30);
        weekLevelText.setFormat(font, 30, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
        addRight(weekLevelText);

        addRight(new FlxSprite(px + 12, 404).makeGraphic(PANEL_W - 24, 2, FlxColor.fromRGB(150, 90, 210)));
        addRight(label(px + 12, 412, "MEJOR PUNTAJE", font));
        scoreText = new FlxText(px + 12, 436, PANEL_W - 24, "0", 30);
        scoreText.setFormat(font, 30, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
        addRight(scoreText);

        addRight(new FlxSprite(px + 12, 478).makeGraphic(PANEL_W - 24, 2, FlxColor.fromRGB(150, 90, 210)));
        addRight(label(px + 12, 486, "DIFICULTAD", font));
        arrowLeft = new FlxText(px + 12, 512, 30, "<", 30);
        arrowLeft.setFormat(font, 30, FlxColor.WHITE, LEFT);
        addRight(arrowLeft);
        diffText = new FlxText(px + 50, 512, PANEL_W - 110, "NORMAL", 30);
        diffText.setFormat(font, 30, diffColors[1], LEFT, OUTLINE, FlxColor.BLACK);
        addRight(diffText);
        arrowRight = new FlxText(FlxG.width - 44, 512, 30, ">", 30);
        arrowRight.setFormat(font, 30, FlxColor.WHITE, LEFT);
        addRight(arrowRight);

        modText = new FlxText(px + 12, 562, PANEL_W - 24, " ", 16);
        modText.setFormat(font, 16, FlxColor.fromRGB(200, 170, 240), LEFT);
        addRight(modText);
        modStatsText = new FlxText(px + 12, 582, PANEL_W - 24, " ", 16);
        modStatsText.setFormat(font, 16, FlxColor.fromRGB(200, 170, 240), LEFT);
        addRight(modStatsText);

        instructionsText = new FlxText(px + 12, FlxG.height - 70, PANEL_W - 24, "ARRIBA / ABAJO : Semana   IZQ / DER : Dificultad\nENTER : Jugar   ESC : Volver   TAB : Ajustes", 16);
        instructionsText.setFormat(font, 16, FlxColor.fromRGB(190, 170, 215), LEFT);
        addRight(instructionsText);
        panelShine = new FlxSprite(px, 0).makeGraphic(PANEL_W, 60, FlxColor.WHITE);
        panelShine.blend = BlendMode.ADD;
        panelShine.alpha = 0.05;
        add(panelShine);

        updateModText();

        if (WeekData.storyWeeksList == null || WeekData.storyWeeksList.length == 0)
        {
            noWeeksText = new FlxText(0, FlxG.height / 2 - 40, leftW, "No hay semanas disponibles.\nAgrega mods con weeks jugables.", 32);
            noWeeksText.setFormat(font, 32, FlxColor.fromRGB(216, 180, 254), CENTER, OUTLINE, FlxColor.BLACK);
            add(noWeeksText);
        }
        else changeSelection(0);
        add(new chimera.ui.PenSnake());
    }

    function label(x:Float, y:Float, txt:String, font:String):FlxText
    {
        var t = new FlxText(x, y, PANEL_W - 24, txt, 16);
        t.setFormat(font, 16, FlxColor.fromRGB(255, 190, 255), LEFT);
        return t;
    }

    function addRight(o:FlxSprite):Void
    {
        _rightObjs.push(o);
        _rightBaseX.push(o.x);
        o.x += PANEL_W + 20;
        add(o);
    }

    function addBottom(o:FlxSprite):Void
    {
        _bottomObjs.push(o);
        _bottomBaseY.push(o.y);
        o.y += BAR_H + 20;
        add(o);
    }

    static inline function prog(t:Float, start:Float, dur:Float):Float
    {
        var p = (t - start) / dur;
        return p < 0 ? 0 : (p > 1 ? 1 : p);
    }

    function buildWeekList(font:String):Void
    {
        if (WeekData.storyWeeksList == null) return;
        for (i in 0...WeekData.storyWeeksList.length)
        {
            var week = WeekData.getStoryWeek(i);
            var spr:FlxSprite = null;
            var g = weekTitleGraphic(week, i);
            if (g != null)
            {
                spr = new FlxSprite().loadGraphic(g);
                spr.antialiasing = ClientPrefs.globalAntialiasing;
            }
            else
            {
                var name = week == null ? 'WEEK $i' : weekDisplayName(week, i);
                var t = new FlxText(0, 0, 0, name.toUpperCase(), 64);
                t.setFormat(font, 64, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.fromRGB(90, 0, 160));
                t.borderSize = 3;
                t.drawFrame(true); // FlxText genera su gráfico recién al dibujar: forzarlo para medir frameWidth/Height
                spr = t;
            }
            var w = Math.max(1, spr.frameWidth);
            var h = Math.max(1, spr.frameHeight);
            titleFit.push(Math.min(TITLE_W / w, TITLE_H / h));
            titleCurScale.push(0);
            titleCy.push((FlxG.height - BAR_H) / 2 + i * TITLE_GAP);
            titleLocked.push(week != null && !WeekData.isWeekUnlocked(week));
            spr.scale.set(0, 0);
            spr.updateHitbox();
            titles.push(spr);
            add(spr);
        }
    }

    /** Psych: Paths.image('storymenu/' + weekFileName). Devuelve null si no existe (Paths devuelve un gráfico vacío). */
    function weekTitleGraphic(week:Dynamic, index:Int):FlxGraphic
    {
        if (week == null) return null;
        var keys:Array<String> = [];
        if (week.fileName != null && week.fileName != "") keys.push(Std.string(week.fileName));
        var k = WeekData.getWeekKey(week, index);
        if (!keys.contains(k)) keys.push(k);
        for (key in keys)
        {
            var g = imageOrNull('storymenu/' + key, week.modDirectory);
            if (g != null) return g;
        }
        return null;
    }

    function imageOrNull(key:String, ?modDir:String):FlxGraphic
    {
        try
        {
            var g = Paths.image(key, null, modDir);
            if (g == null || g == Paths.getDefaultGraphic() || g.bitmap == null || g.bitmap.width <= 1) return null;
            _lastImgKey = key;
            _lastImgMod = modDir;
            return g;
        }
        catch (e:Dynamic) { return null; }
    }

    /** weekBackground de Psych (menubackgrounds/menu_<nombre>) o la variable "WeekBG"/"weekBG" -> imagen directa. */
    function weekBackgroundGraphic(week:Dynamic):FlxGraphic
    {
        if (week == null) return null;
        var modDir:String = week.modDirectory;
        for (field in ["WeekBG", "weekBG"])
        {
            var v:Dynamic = Reflect.field(week, field);
            if (v != null && Std.string(v) != "")
            {
                var name = Std.string(v);
                var g = imageOrNull(name, modDir);
                if (g == null) g = imageOrNull('menubackgrounds/' + name, modDir);
                if (g == null) g = imageOrNull('menubackgrounds/menu_' + name, modDir);
                if (g != null) return g;
            }
        }
        var bg:String = week.weekBackground;
        if (bg != null && bg != "")
        {
            var g = imageOrNull('menubackgrounds/menu_' + bg, modDir);
            if (g == null) g = imageOrNull('menubackgrounds/' + bg, modDir);
            return g;
        }
        return null;
    }

    function weekDisplayName(week:Dynamic, index:Int):String
    {
        if (week.storyName != null && week.storyName != "") return Std.string(week.storyName);
        if (week.weekName != null && week.weekName != "") return Std.string(week.weekName);
        return WeekData.getWeekKey(week, index);
    }

    function setWeekBackground(week:Dynamic):Void
    {
        var g = weekBackgroundGraphic(week);
        var key = g != null ? g.key : null;
        if (key == _weekBgKey) return;
        _weekBgKey = key;
        if (g == null) { weekBgSpr.visible = false; return; }
        weekBgSpr.loadGraphic(purpleIfYellow(g));
        var leftW = FlxG.width - PANEL_W;
        var sc = Math.max(leftW / weekBgSpr.frameWidth, FlxG.height / weekBgSpr.frameHeight);
        weekBgSpr.scale.set(sc, sc);
        weekBgSpr.updateHitbox();
        _bgBaseScale = sc;
        weekBgSpr.setPosition((leftW - weekBgSpr.width) / 2, (FlxG.height - weekBgSpr.height) / 2);
        weekBgSpr.visible = true;
        weekBgSpr.alpha = 0;
        _bgFade = 0;
    }

    function animatePanels(elapsed:Float):Void
    {
        _introT += elapsed;
        _nameAnim = Math.max(0, _nameAnim - elapsed * 4.5);
        _diffAnim = Math.max(0, _diffAnim - elapsed * 6);

        var rOff = (PANEL_W + 20) * (1 - FlxEase.expoOut(prog(_introT, 0.08, 0.65)));
        var nameE = FlxEase.cubeOut(1 - _nameAnim);
        var diffE = FlxEase.cubeOut(1 - _diffAnim);
        for (i in 0..._rightObjs.length)
        {
            var o = _rightObjs[i];
            var x = _rightBaseX[i] + rOff;
            if (o == weekNameText) { x += 50 * (1 - nameE); o.alpha = nameE; }
            else if (o == songsListText || o == weekLevelText) { x += 80 * (1 - nameE); o.alpha = nameE; }
            else if (o == diffText)
            {
                // Sacudida que se apaga con la animación, proporcional a la dureza de la dificultad.
                var k = (difficulties != null && curDifficulty < difficulties.length) ? CoolUtil.difficultyIntensity(difficulties[curDifficulty]) : 0;
                x += _diffDir * 24 * (1 - diffE) + Math.sin(_diffAnim * 42) * 9 * k * _diffAnim;
                o.alpha = 0.3 + 0.7 * diffE;
            }
            else if (o == arrowLeft || o == arrowRight)
            {
                var dir = o == arrowLeft ? -1 : 1;
                var push = (_diffDir == dir) ? 8 * (1 - diffE) : 0;
                x += dir * (push + (Math.sin(_introT * 4) + 1) * 2);
            }
            o.x = x;
        }

        var bOff = (BAR_H + 20) * (1 - FlxEase.expoOut(prog(_introT, 0.15, 0.6)));
        _bOff = bOff;
        for (i in 0..._bottomObjs.length)
        {
            var o = _bottomObjs[i];
            var y = _bottomBaseY[i] + bOff;
            if (o == weekStoryText || o == weekModText) { y += 18 * (1 - nameE); o.alpha = nameE; }
            o.y = y;
        }

        _bgFade = Math.min(1, _bgFade + elapsed * 3);
        if (weekBgSpr.visible) weekBgSpr.alpha = FlxEase.quadOut(_bgFade) * FlxEase.quadOut(prog(_introT, 0, 0.5));

        _lerpScore += (_targetScore - _lerpScore) * (1 - Math.exp(-elapsed * 12));
        if (Math.abs(_targetScore - _lerpScore) < 1) _lerpScore = _targetScore;
        var shown = Math.round(_lerpScore);
        if (shown != _shownScore) { _shownScore = shown; scoreText.text = Std.string(shown); }
    }

    /** Golpe de graves de la música del menú (mismo criterio que FreeplayState: primer 1/8 del espectro sobre su promedio). */
    function updateBass(elapsed:Float):Void
    {
        _bop *= Math.pow(0.93, elapsed * 60);
        if (_bop < 0.01) _bop = 0;
        if (FlxG.sound.music == null || !FlxG.sound.music.playing) { _spec = null; return; }
        var spectrum = AudioAnalyzer.getRealSpectrum(FlxG.sound.music);
        _spec = spectrum;
        if (spectrum == null || spectrum.length <= 8) return;
        var lowN = Std.int(Math.max(2, spectrum.length / 8));
        var bass = 0.0;
        for (k in 0...lowN) bass += FlxMath.bound(spectrum[k], 0, 1);
        bass /= lowN;
        _kickCooldown -= elapsed;
        if (_kickCooldown <= 0 && bass > 0.18 && bass > _bassAvg * 1.3)
        {
            _bop = Math.min(1, 0.6 + (bass - _bassAvg) * 2);
            _kickCooldown = 0.16;
            emitBurst(4, 180, 320);
        }
        _bassAvg += (bass - _bassAvg) * Math.min(1, elapsed * 4);
    }

    function updateTitles(elapsed:Float):Void
    {
        var leftW = FlxG.width - PANEL_W;
        var cx = leftW / 2;
        var cy = (FlxG.height - BAR_H) / 2;
        var f = 1 - Math.exp(-elapsed * 10);
        var fx = chimera.ui.UITheme.effects;
        for (i in 0...titles.length)
        {
            var spr = titles[i];
            var rel = i - curSelected;
            var sel = rel == 0;
            var intro = FlxEase.backOut(prog(_introT, 0.12 + Math.min(Math.abs(rel), 4) * 0.06, 0.5));
            var target = (sel ? SEL_SCALE : SIDE_SCALE) * titleFit[i];
            titleCurScale[i] += (target - titleCurScale[i]) * f;
            var sc = titleCurScale[i] * intro;
            if (sel && fx > 0 && _confirmT == -1) sc *= 1 + _bop * 0.08;
            if (sel && _confirmT >= 0) sc *= 1 + 0.06 * FlxEase.backOut(prog(_confirmT, 0, 0.3));
            spr.scale.set(sc, sc);
            spr.updateHitbox();
            spr.angle = (sel && fx > 0) ? Math.sin(_introT * 1.1) * 1.5 : 0;
            var ty = cy + rel * TITLE_GAP + (sel ? Math.sin(_introT * 2) * 4 : 0);
            titleCy[i] += (ty - titleCy[i]) * f;
            var y = titleCy[i];
            var x = cx;
            if (sel && _lockShake > 0) x += Math.sin(_lockShake * 70) * 10 * _lockShake;
            spr.x = x - spr.width / 2;
            spr.y = y - spr.height / 2;
            var aT = sel ? 1.0 : 0.0;
            spr.alpha += (aT - spr.alpha) * (1 - Math.exp(-elapsed * (sel ? 9 : 16)));
            spr.visible = spr.alpha > 0.01;
            var base = titleLocked[i] ? FlxColor.fromRGB(90, 90, 110) : FlxColor.WHITE;
            if (sel && _confirmT >= 0) base = (Std.int(_confirmT / 0.07) % 2 == 0) ? FlxColor.fromRGB(210, 150, 255) : FlxColor.WHITE;
            spr.color = base;
        }
        var selLocked = titles.length > 0 && titleLocked[curSelected];
        lockText.visible = selLocked;
        if (selLocked)
        {
            var s = titles[curSelected];
            lockText.y = s.y + s.height + 6;
            lockText.alpha = 0.7 + 0.3 * Math.sin(_introT * 5);
        }
    }

    function updateModText():Void
    {
        var modsList = Mods.getModsList();
        var activeMod = Mods.currentModDirectory;
        modText.text = (activeMod != null && activeMod.length > 0) ? 'Mod activo: $activeMod' : 'Sin mod activo';
        modStatsText.text = '${modsList.length} mod(s) cargado(s)';
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        animatePanels(elapsed);
        updateBass(elapsed);
        updateTitles(elapsed);
        updateFx(elapsed);
        var nW = WeekData.storyWeeksList != null ? WeekData.storyWeeksList.length : 0;
        _lockShake = Math.max(0, _lockShake - elapsed * 2.5);
        if (_confirmT != -1)
        {
            if (_confirmT >= 0) updateConfirm(elapsed);
            return; // -2: ya se pidió la carga, sin más input
        }

        if (FlxG.keys.justPressed.TAB)
        {
            openSubState(new chimera.states.QuickOptionsSubState());
            return;
        }

        if (WeekData.storyWeeksList == null || WeekData.storyWeeksList.length == 0)
        {
            if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.BACKSPACE)
                CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() { FlxG.switchState(() -> new TitleState()); });
            return;
        }

        if (FlxG.keys.justPressed.UP || FlxG.keys.justPressed.W) changeSelection(-1);
        if (FlxG.keys.justPressed.DOWN || FlxG.keys.justPressed.S) changeSelection(1);
        if (FlxG.keys.justPressed.LEFT || FlxG.keys.justPressed.A) changeDifficulty(-1);
        if (FlxG.keys.justPressed.RIGHT || FlxG.keys.justPressed.D) changeDifficulty(1);
        if (_introT >= 0.3 && (FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.SPACE)) startWeek();
        if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.BACKSPACE)
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() { FlxG.switchState(() -> new TitleState()); });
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
        if (change != 0 && visualizer != null) visualizer.nextStyle();

        for (i in 0...WeekData.storyWeeksList.length)
        {
            var w = WeekData.getStoryWeek(i);
            if (w != null && i < titleLocked.length) titleLocked[i] = !WeekData.isWeekUnlocked(w);
        }

        var selWeek = WeekData.getStoryWeek(curSelected);
        if (selWeek != null)
        {
            var display = weekDisplayName(selWeek, curSelected);
            weekNameText.text = display.toUpperCase();
            weekStoryText.text = display.toUpperCase();
            weekModText.text = (selWeek.modDirectory != null && selWeek.modDirectory.length > 0) ? selWeek.modDirectory : " ";
            setWeekBackground(selWeek);
            setWeekIcon(selWeek);

            _songLines = [];
            var songsArray:Array<Array<Dynamic>> = selWeek.songs;
            if (songsArray != null)
                for (song in songsArray)
                    if (song != null && song.length > 0) _songLines.push(Std.string(song[0]).toUpperCase());
            songsListText.text = [for (n in _songLines) "• " + n].join("\n");

            if (selWeek.modDirectory != null && selWeek.modDirectory.length > 0)
                modText.text = 'Mod: ${selWeek.modDirectory}';

            availableDifficulties = getWeekAvailableDifficulties(selWeek);
            for (d in availableDifficulties) if (!difficulties.contains(d)) difficulties.push(d);
            if (availableDifficulties.length > 0 && !availableDifficulties.contains(difficulties[curDifficulty]))
            {
                curDifficulty = availableDifficulties.contains("normal") ? difficulties.indexOf("normal") : difficulties.indexOf(availableDifficulties[0]);
                if (curDifficulty < 0) curDifficulty = 0;
            }
            updateDifficultyDisplay();
        }

        if (change != 0)
        {
            _nameAnim = 1;
            emitBurst(14, 200, 420);
            _streakT = 0;
            chimera.ui.MenuFX.ring(this, (FlxG.width - PANEL_W) / 2, (FlxG.height - BAR_H) / 2, FlxColor.fromRGB(200, 130, 255));
            var snd = Paths.sound("chimeraScroll");
            if (snd != null) FlxG.sound.play(snd, 0.4);
        }
    }

    /**
     * Nivel de la semana: nivel de Freeplay de cada canción (notas/seg * 1.5, misma caché en disco) sumado y dividido
     * por la cantidad de canciones. Se calcula 0.25 s después de dejar de moverse (leer charts cuesta).
     */
    function scheduleWeekLevel():Void
    {
        if (_levelTimer != null) _levelTimer.cancel();
        var week = WeekData.getStoryWeek(curSelected);
        if (week == null) return;
        var diff = difficulties[curDifficulty];
        var sel = curSelected;
        weekLevelText.text = "...";
        weekLevelText.color = FlxColor.WHITE;
        _levelTimer = new FlxTimer().start(0.25, function(_) {
            if (sel != curSelected) return;
            var modDir = week.modDirectory != null ? week.modDirectory : "base";
            var total = 0.0, count = 0;
            var lines:Array<String> = [];
            var songsArray:Array<Array<Dynamic>> = week.songs;
            if (songsArray != null)
                for (song in songsArray)
                {
                    if (song == null || song.length == 0) continue;
                    var name = Std.string(song[0]);
                    var info = chartLevelCached(name, modDir, diff);
                    var lvl = info != null ? info.level : 0;
                    if (info != null && info.notes > 0) { total += lvl; count++; }
                    lines.push("• " + name.toUpperCase() + ((info != null && info.notes > 0) ? "   Nv " + lvl : ""));
                }
            if (lines.length > 0) songsListText.text = lines.join("\n");
            if (count == 0) { weekLevelText.text = "?"; return; }
            var avg = Math.round(total / count);
            weekLevelText.text = 'NIVEL $avg   (${count} canción' + (count == 1 ? ")" : "es)");
            weekLevelText.color = avg < 15 ? FlxColor.WHITE : avg < 30 ? FlxColor.fromRGB(216, 180, 254)
                : avg < 50 ? FlxColor.fromRGB(192, 132, 252) : FlxColor.fromRGB(232, 121, 249);
        });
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

    /** Índice de la dificultad (0/1/2 o custom 3+ de CoolUtil); Highscore la guarda por nombre. */
    function curDiffInt():Int
        return CoolUtil.difficultyToInt(difficulties[curDifficulty]);

    function updateDifficultyDisplay():Void
    {
        var diffName = difficulties[curDifficulty];
        var available = (availableDifficulties != null) ? availableDifficulties.contains(diffName) : true;
        diffText.text = diffName.toUpperCase();
        if (available)
            diffText.color = CoolUtil.difficultyColor(diffName);
        else
            diffText.color = FlxColor.GRAY;

        var selWeek = WeekData.getStoryWeek(curSelected);
        if (selWeek != null)
        {
            var weekKey = WeekData.getWeekKey(selWeek, curSelected);
            var ws = Highscore.getWeekScore(weekKey, curDiffInt());
            _targetScore = ws.score;
        }
        scheduleWeekLevel();
    }

    function startWeek():Void
    {
        if (WeekData.storyWeeksList == null || WeekData.storyWeeksList.length == 0) return;
        var week = WeekData.getStoryWeek(curSelected);
        if (week == null) return;

        if (!WeekData.isWeekUnlocked(week))
        {
            var lockedSnd = Paths.sound("chimeraCancel");
            if (lockedSnd != null) FlxG.sound.play(lockedSnd, 0.5);
            _lockShake = 1;
            return;
        }

        var songsArray:Array<Array<Dynamic>> = week.songs;
        if (songsArray == null || songsArray.length == 0) return;

        // Parpadeo de confirmación (~0.9 s, como Psych) antes de cargar.
        var conf = Paths.sound("chimeraConfirm");
        if (conf != null) FlxG.sound.play(conf, 0.7);
        _confirmT = 0;
        emitBurst(40, 300, 700);
        chimera.ui.MenuFX.ring(this, (FlxG.width - PANEL_W) / 2, (FlxG.height - BAR_H) / 2, FlxColor.WHITE);
    }

    function updateConfirm(elapsed:Float):Void
    {
        _confirmT += elapsed;
        if (_confirmT >= 0.9)
        {
            _confirmT = -2;
            if (!doStartWeek()) resetConfirm();
        }
    }

    function resetConfirm():Void
    {
        _confirmT = -1;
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
        // Índice de la dificultad realmente cargada (diff puede caer a availableDifficulties[0]).
        PlayState.storyDifficulty = CoolUtil.difficultyToInt(diff);
        CoolUtil.setDifficultyDisplayFromWeek(week.difficulties);
        PlayState.storyWeek = curSelected;
        PlayState.storyPlaylist = [];
        PlayState.campaignScore = 0;
        PlayState.campaignMisses = 0;
        PlayState.campaignResults = [];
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

    function buildAmbientParticles():FlxTypedEmitter<FlxParticle>
    {
        var emitter = new FlxTypedEmitter<FlxParticle>(0, FlxG.height + 20);
        emitter.width = FlxG.width;

        for (i in 0...30)
        {
            var p = new FlxParticle();
            var size = 2 + Std.int(FlxG.random.float(0, 3));
            p.loadGraphic(dotGraphic()); p.scale.set(size / 16, size / 16); p.antialiasing = true;
            emitter.add(p);
        }

        emitter.velocity.set(-25, -70, 25, -25, -25, -90, 25, -40);
        emitter.acceleration.set(-15, 0, 15, 0, -15, 0, 15, 0);
        emitter.alpha.set(0.7, 0.8, 0, 0);
        emitter.scale.set(0.15, 0.15, 0.35, 0.35, 0.1, 0.1, 0.25, 0.25);
        emitter.lifespan.set(3.5, 6.5);
        emitter.color.set(chimera.ui.UITheme.ACCENT_GLOW, FlxColor.WHITE);

        emitter.start(false, 0.22, 0);
        return emitter;
    }

    function buildTitleFx():Void
    {
        if (_raysG == null || _raysG.bitmap == null)
        {
            var n = 384;
            var b = new BitmapData(n, n, true, 0);
            var c = n / 2;
            for (yy in 0...n) for (xx in 0...n)
            {
                var dx = xx - c + 0.5, dy = yy - c + 0.5;
                var r = Math.sqrt(dx * dx + dy * dy) / c;
                if (r > 1) continue;
                var ang = Math.atan2(dy, dx);
                var ray = Math.pow(Math.max(0, Math.cos(ang * 7)), 6);
                var a = ray * (1 - r) * (r > 0.08 ? 1 : r / 0.08);
                b.setPixel32(xx, yy, (Std.int(a * 255) << 24) | 0xFFFFFF);
            }
            _raysG = FlxGraphic.fromBitmapData(b, false, "chimera_story_rays");
            _raysG.persist = true;
            _raysG.destroyOnNoUse = false;
        }
        if (_glowG == null || _glowG.bitmap == null)
        {
            var n = 256;
            var b = new BitmapData(n, n, true, 0);
            var c = n / 2;
            for (yy in 0...n) for (xx in 0...n)
            {
                var dx = xx - c + 0.5, dy = yy - c + 0.5;
                var r = Math.sqrt(dx * dx + dy * dy) / c;
                if (r > 1) continue;
                var a = Math.pow(1 - r, 2.2);
                b.setPixel32(xx, yy, (Std.int(a * 255) << 24) | 0xFFFFFF);
            }
            _glowG = FlxGraphic.fromBitmapData(b, false, "chimera_story_glow");
            _glowG.persist = true;
            _glowG.destroyOnNoUse = false;
        }
        rays = new FlxSprite().loadGraphic(_raysG);
        // Mezcla NORMAL: ADD sobre fondos cálidos da un brillo amarillo detrás del nombre de la semana.
        rays.blend = BlendMode.NORMAL;
        rays.color = FlxColor.fromRGB(190, 120, 255);
        rays.alpha = 0;
        rays.antialiasing = true;
        add(rays);
        glow = new FlxSprite().loadGraphic(_glowG);
        glow.blend = BlendMode.NORMAL;
        glow.color = FlxColor.fromRGB(170, 90, 255);
        glow.alpha = 0;
        glow.antialiasing = true;
        add(glow);
    }

    function buildBurst():FlxTypedEmitter<FlxParticle>
    {
        var e = new FlxTypedEmitter<FlxParticle>(0, 0, 60);
        for (i in 0...60)
        {
            var p = new FlxParticle();
            var sz = 3 + Std.int(FlxG.random.float(0, 4));
            p.loadGraphic(dotGraphic()); p.antialiasing = true;
            p.blend = BlendMode.NORMAL;
            e.add(p);
        }
        e.launchMode = FlxEmitterMode.CIRCLE;
        e.lifespan.set(0.5, 1.1);
        e.alpha.set(1, 1, 0, 0);
        e.scale.set(0.25, 0.25, 0.55, 0.55, 0.03, 0.03, 0.1, 0.1);
        e.color.set(FlxColor.WHITE, chimera.ui.UITheme.ACCENT_GLOW, chimera.ui.UITheme.ACCENT, chimera.ui.UITheme.ACCENT_DEEP);
        e.drag.set(120, 120, 220, 220);
        return e;
    }

    function emitBurst(count:Int, minSpeed:Float, maxSpeed:Float):Void
    {
        if (burst == null || chimera.ui.UITheme.effects == 0 || titles.length == 0) return;
        var t = titles[curSelected];
        burst.width = t.width * 0.6;
        burst.height = t.height * 0.4;
        burst.x = t.x + t.width / 2 - burst.width / 2;
        burst.y = t.y + t.height / 2 - burst.height / 2;
        burst.speed.set(minSpeed, maxSpeed, 0, 0);
        for (i in 0...count) burst.emitParticle();
    }

    function buildFrontEmbers():FlxTypedEmitter<FlxParticle>
    {
        var e = new FlxTypedEmitter<FlxParticle>(0, FlxG.height + 30, 14);
        e.width = FlxG.width - PANEL_W;
        for (i in 0...14)
        {
            var p = new FlxParticle();
            var sz = 6 + Std.int(FlxG.random.float(0, 6));
            p.loadGraphic(dotGraphic()); p.antialiasing = true;
            p.blend = BlendMode.NORMAL;
            e.add(p);
        }
        e.velocity.set(-15, -45, 15, -20, -15, -60, 15, -30);
        e.scale.set(0.45, 0.45, 0.9, 0.9, 0.3, 0.3, 0.6, 0.6);
        e.alpha.set(0.35, 0.5, 0, 0);
        e.lifespan.set(6, 10);
        e.color.set(chimera.ui.UITheme.ACCENT, FlxColor.WHITE);
        e.start(false, 0.7, 0);
        return e;
    }

    function updateFx(elapsed:Float):Void
    {
        _fxT += elapsed;
        updateFx196(elapsed);
        if (weekIcon != null)
        {
            var sc = _iconBase * (1 + _bop * 0.18) * FlxEase.backOut(prog(_introT, 0.3, 0.5));
            weekIcon.scale.set(sc, sc);
            weekIcon.angle = Math.sin(_fxT * 2.4) * 6 - _bop * 8;
            weekIcon.x = 22;
            weekIcon.y = FlxG.height - BAR_H + (BAR_H - weekIcon.height) / 2 + _bOff + Math.sin(_fxT * 3) * 3;
            weekIcon.alpha = FlxEase.cubeOut(1 - _nameAnim);
        }
        var fx = chimera.ui.UITheme.effects;
        if (titles.length == 0 || fx == 0)
        {
            if (rays != null) rays.visible = false;
            if (glow != null) glow.visible = false;
            return;
        }
        var t = titles[curSelected];
        var cx = t.x + t.width / 2;
        var cy = t.y + t.height / 2;
        var intro = FlxEase.quadOut(prog(_introT, 0.2, 0.6));
        var locked = titleLocked[curSelected];
        var tint = locked ? FlxColor.fromRGB(120, 120, 140) : chimera.ui.UITheme.ACCENT;
        if (_confirmT >= 0) tint = FlxColor.WHITE;

        rays.angle += elapsed * (12 + _bop * 40);
        var rs = (Math.max(t.width, 300) / rays.frameWidth) * (1.9 + _bop * 0.25 + Math.sin(_fxT * 1.3) * 0.05);
        rays.scale.set(rs, rs);
        rays.updateHitbox();
        rays.setPosition(cx - rays.width / 2, cy - rays.height / 2);
        rays.color = tint;
        rays.alpha = intro * (0.16 + _bop * 0.14 + (_confirmT >= 0 ? 0.25 : 0));

        var gsx = (t.width * 1.6) / glow.frameWidth;
        var gsy = (t.height * 3.2 + 80) / glow.frameHeight;
        var gb = 1 + _bop * 0.18;
        glow.scale.set(gsx * gb, gsy * gb);
        glow.updateHitbox();
        glow.setPosition(cx - glow.width / 2, cy - glow.height / 2);
        glow.color = tint;
        glow.alpha = intro * (0.28 + _bop * 0.25 + Math.sin(_fxT * 2.2) * 0.04);

        var leftW = FlxG.width - PANEL_W;
        var cyc = (_fxT % 3.2) / 3.2;
        barShine.x = -140 + (leftW + 140) * FlxEase.sineInOut(cyc);
        barShine.alpha = 0.8 * Math.sin(cyc * Math.PI);
        var pc = (_fxT % 5.0) / 5.0;
        panelShine.x = _rightObjs.length > 0 ? _rightObjs[0].x : FlxG.width - PANEL_W;
        panelShine.y = -60 + (FlxG.height + 60) * pc;
        panelShine.alpha = 0.06 * Math.sin(pc * Math.PI);
    }

    /**
     * Nivel de Freeplay de una canción (notas/seg * 1.5). Usa la misma caché en disco que FreeplayState
     * (FlxSave "chartinfo", clave modDir|canción|dificultad).
     */
    static var _infoSave:flixel.util.FlxSave = null;
    function chartLevelCached(name:String, modDir:String, diff:String):{notes:Int, level:Int}
    {
        var key = modDir + "|" + name + "|" + diff;
        try
        {
            if (_infoSave == null) { _infoSave = new flixel.util.FlxSave(); _infoSave.bind("chartinfo", "chimera"); }
            var m:Dynamic = _infoSave.data.info;
            if (m != null)
            {
                var v:Dynamic = Reflect.field(m, key);
                if (v != null && v.notes != null && v.notes > 0) return {notes: Std.int(v.notes), level: Std.int(v.level)};
            }
        }
        catch (e:Dynamic) {}
        var out = {notes: 0, level: 0};
        try
        {
            var jsonFile = Song.formatToSongPath(name);
            var sw = Song.loadFromJson(jsonFile + (diff != "normal" ? "-" + diff : ""), jsonFile, modDir);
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
                    if (d < 0) continue;
                    notes++;
                    var t:Float = n[0];
                    var l:Float = (n.length > 2 && n[2] != null && !Math.isNaN(n[2])) ? n[2] : 0;
                    if (t + l > endMs) endMs = t + l;
                }
            }
            var secs = endMs / 1000;
            out.notes = notes;
            out.level = secs > 0 ? Math.round(notes / secs * 1.5) : 0;
            if (notes > 0 && _infoSave != null)
            {
                var r = (x:Float) -> Std.string(Math.round(x));
                var bpm = (Math.abs(maxB - minB) > 0.5) ? r(minB) + "-" + r(maxB) : r(sw.bpm);
                if (_infoSave.data.info == null) _infoSave.data.info = {};
                Reflect.setField(_infoSave.data.info, key, {bpm: bpm, notes: notes, secs: secs, level: out.level});
                _infoSave.flush();
            }
        }
        catch (e:Dynamic) { trace('[StoryMenuState] nivel de "$name": $e'); }
        return out;
    }

    /** Ícono de la primera canción de la semana (songs[0][1] del json, como Freeplay). Se recrea si cambia de mod. */
    function setWeekIcon(week:Dynamic):Void
    {
        var songsArray:Array<Array<Dynamic>> = week.songs;
        var ch:String = (songsArray != null && songsArray.length > 0 && songsArray[0] != null && songsArray[0].length > 1) ? Std.string(songsArray[0][1]) : null;
        var modDir:String = week.modDirectory;
        var key = ch == null ? null : ch + "@" + modDir;
        if (key == _weekIconKey) return;
        _weekIconKey = key;
        if (weekIcon != null) { remove(weekIcon, true); weekIcon.destroy(); weekIcon = null; }
        if (ch == null || ch.length == 0) return;
        try
        {
            weekIcon = new HealthIcon(ch, false, modDir);
            weekIcon.cameras = null;
            weekIcon.setGraphicSize(96, 96);
            weekIcon.updateHitbox();
            _iconBase = weekIcon.scale.x;
            weekIcon.antialiasing = ClientPrefs.globalAntialiasing;
            var at = members.indexOf(weekModText);
            if (at >= 0) insert(at + 1, weekIcon); else add(weekIcon);
        }
        catch (e:Dynamic) { trace('[StoryMenuState] ícono "$ch": $e'); weekIcon = null; }
    }

    /**
     * Pasa a morado los fondos amarillos/naranjas (color típico del menú de Psych) girando el tono con
     * ColorMatrixFilter sobre una copia; conserva los detalles del dibujo. Otros fondos quedan igual.
     */
    function purpleIfYellow(g:FlxGraphic):FlxGraphic
    {
        try
        {
            var bmp = g.bitmap;
            // Con "GPU Cache" (ClientPrefs.gpuCaching) la imagen ya no es legible en CPU: se relee el archivo para analizarla.
            if (@:privateAccess bmp.image == null && _lastImgKey != null)
            {
                var path = @:privateAccess Paths.getImagePath(_lastImgKey, null, _lastImgMod);
                if (path != null && sys.FileSystem.exists(path)) bmp = BitmapData.fromFile(path);
                if (bmp == null) return g;
            }
            var rs = 0.0, gs = 0.0, bs = 0.0, n = 0;
            var stepX = Std.int(Math.max(1, bmp.width / 24)), stepY = Std.int(Math.max(1, bmp.height / 24));
            var yy = 0;
            while (yy < bmp.height)
            {
                var xx = 0;
                while (xx < bmp.width)
                {
                    var c = bmp.getPixel32(xx, yy);
                    if (((c >> 24) & 0xFF) > 128) { rs += (c >> 16) & 0xFF; gs += (c >> 8) & 0xFF; bs += c & 0xFF; n++; }
                    xx += stepX;
                }
                yy += stepY;
            }
            if (n == 0) return g;
            var avg = FlxColor.fromRGB(Std.int(rs / n), Std.int(gs / n), Std.int(bs / n));
            if (avg.saturation < 0.25 || avg.hue < 20 || avg.hue > 75) return g;
            var key = "chimera_story_purple_" + g.key;
            var cached = FlxG.bitmap.get(key);
            if (cached != null && cached.bitmap != null) return cached;
            var deg = 275 - avg.hue; // 275° = tono morado del tema (~A855F7)
            var out = new BitmapData(bmp.width, bmp.height, true, 0);
            out.applyFilter(bmp, bmp.rect, new Point(0, 0), new ColorMatrixFilter(hueMatrix(deg)));
            var ng = FlxGraphic.fromBitmapData(out, false, key);
            return ng != null ? ng : g;
        }
        catch (e:Dynamic) { trace('[StoryMenuState] recolor de fondo: $e'); return g; }
    }

    static function hueMatrix(deg:Float):Array<Float>
    {
        var r = deg * Math.PI / 180, c = Math.cos(r), s = Math.sin(r);
        var lr = 0.213, lg = 0.715, lb = 0.072;
        return [
            lr + c * (1 - lr) + s * (-lr), lg + c * (-lg) + s * (-lg), lb + c * (-lb) + s * (1 - lb), 0, 0,
            lr + c * (-lr) + s * 0.143, lg + c * (1 - lg) + s * 0.140, lb + c * (-lb) + s * (-0.283), 0, 0,
            lr + c * (-lr) + s * (-(1 - lr)), lg + c * (-lg) + s * lg, lb + c * (1 - lb) + s * lb, 0, 0,
            0, 0, 0, 1, 0
        ];
    }

    function buildOrbitAndStreak():Void
    {
        for (i in 0...8)
        {
            var d = new FlxSprite().loadGraphic(dotGraphic());
            d.antialiasing = true;
            d.color = (i % 2 == 0) ? FlxColor.WHITE : chimera.ui.UITheme.ACCENT_GLOW;
            d.alpha = 0;
            orbit.push(d);
            add(d);
        }
        var w = 256, h = 10;
        var bd = new BitmapData(w, h, true, 0);
        for (xx in 0...w) for (yy in 0...h)
        {
            var ax = Math.sin(xx / (w - 1) * Math.PI);
            var ay = 1 - Math.abs((yy - (h - 1) / 2) / ((h - 1) / 2));
            bd.setPixel32(xx, yy, (Std.int(Math.pow(ax, 2) * ay * 255) << 24) | 0xFFFFFF);
        }
        streak = new FlxSprite().loadGraphic(FlxGraphic.fromBitmapData(bd, false, null, false));
        streak.antialiasing = true;
        streak.alpha = 0;
        add(streak);
        leftFlash = new FlxSprite().makeGraphic(FlxG.width - PANEL_W, FlxG.height, FlxColor.WHITE);
        leftFlash.alpha = 0;
        add(leftFlash);
    }

    function updateFx196(elapsed:Float):Void
    {
        var fx = chimera.ui.UITheme.effects;
        var has = titles.length > 0 && fx > 0;
        var t:FlxSprite = titles.length > 0 ? titles[curSelected] : null;
        var cx = t != null ? t.x + t.width / 2 : 0;
        var cy = t != null ? t.y + t.height / 2 : 0;
        var intro = FlxEase.quadOut(prog(_introT, 0.3, 0.6));

        aura.visible = has && t != null && t.graphic != null;
        if (aura.visible)
        {
            if (_auraFor != curSelected) { aura.loadGraphic(t.graphic); _auraFor = curSelected; }
            var sc = t.scale.x * (1.07 + _bop * 0.06 + Math.sin(_fxT * 2.6) * 0.012);
            aura.scale.set(sc, sc);
            aura.updateHitbox();
            aura.angle = t.angle;
            aura.setPosition(cx - aura.width / 2, cy - aura.height / 2);
            aura.color = titleLocked[curSelected] ? FlxColor.fromRGB(90, 90, 110) : chimera.ui.UITheme.ACCENT;
            aura.alpha = t.alpha * intro * (0.45 + _bop * 0.3);
        }

        for (i in 0...orbit.length)
        {
            var d = orbit[i];
            d.visible = has && t != null;
            if (!d.visible) continue;
            var ang = _fxT * (1.1 + _bop * 0.8) + i * Math.PI * 2 / orbit.length;
            var depth = (Math.sin(ang) + 1) / 2; // 0 atrás, 1 adelante
            var rx = t.width / 2 + 34, ry = t.height / 2 + 26;
            var sc = 0.25 + 0.35 * depth + _bop * 0.12;
            d.scale.set(sc, sc);
            d.updateHitbox();
            d.x = cx + Math.cos(ang) * rx - d.width / 2;
            d.y = cy + Math.sin(ang) * ry - d.height / 2;
            d.alpha = t.alpha * intro * (0.25 + 0.65 * depth);
        }

        _streakT = Math.min(1, _streakT + elapsed / 0.45);
        if (has && t != null && _streakT < 1)
        {
            var p = FlxEase.cubeInOut(_streakT);
            streak.scale.set(Math.max(1, t.width * 0.9) / 256, (t.height * 0.9) / 10 * (1 - Math.abs(p - 0.5)));
            streak.updateHitbox();
            streak.x = t.x - streak.width / 2 + (t.width + streak.width * 0.2) * p;
            streak.y = cy - streak.height / 2;
            streak.alpha = 0.55 * Math.sin(_streakT * Math.PI);
            leftFlash.alpha = 0.12 * (1 - _streakT);
        }
        else { streak.alpha = 0; leftFlash.alpha = 0; }

        if (weekBgSpr.visible)
        {
            var leftW = FlxG.width - PANEL_W;
            var k = _bgBaseScale * (fx > 0 ? 1.05 + Math.sin(_fxT * 0.18) * 0.02 + _bop * 0.012 : 1);
            weekBgSpr.scale.set(k, k);
            weekBgSpr.updateHitbox();
            var panX = fx > 0 ? Math.sin(_fxT * 0.11) * 14 : 0;
            var panY = fx > 0 ? Math.cos(_fxT * 0.09) * 9 : 0;
            weekBgSpr.setPosition((leftW - weekBgSpr.width) / 2 + panX, (FlxG.height - weekBgSpr.height) / 2 + panY);
        }

        visualizer.baseY = FlxG.height - BAR_H + _bOff;
        visualizer.visible = fx > 0;
        if (fx > 0) visualizer.tick(elapsed, _spec, _bop);
    }
}   