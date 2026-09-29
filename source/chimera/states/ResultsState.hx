package chimera.states;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.math.FlxMath;
import flixel.util.FlxTimer;
import chimera.backend.*;
import chimera.ui.CustomFadeTransition;
import flixel.group.FlxGroup;
using StringTools;

typedef ResultsData = {
    var songName:String;
    var difficulty:String;
    var score:Int;
    var accuracy:Float;
    var sick:Int;
    var good:Int;
    var bad:Int;
    var shit:Int;
    var misses:Int;
    var maxCombo:Int;
    var totalNotes:Int;
    var isBotplay:Bool;
    var isPractice:Bool;
    var isStoryMode:Bool;
}

class ResultsState extends FlxState
{
    var data:ResultsData;
    var bg:FlxSprite;
    var darkOverlay:FlxSprite;
    var panel:FlxSprite;
    var allTexts:Array<FlxText> = [];
    var continueText:FlxText;

    // Ronda 74: modo historia -> "libro" con una página por canción de la week + página de total.
    var pages:Array<ResultsData> = [];
    var pageTitles:Array<String> = [];
    var curPage:Int = 0;
    var pageGroup:FlxGroup;
    var pageText:FlxText;
    var font:String;

    static inline var PANEL_W:Int = 700;
    static inline var PANEL_H:Int = 500;

    public function new(data:ResultsData)
    {
        super();
        this.data = data;
    }

    override public function create():Void
    {
        super.create();
        FlxG.autoPause = false;

        bg = new FlxSprite();
        var img = Paths.image("MenuR");
        if (img != null)
        {
            bg.loadGraphic(img);
            var scaleX = FlxG.width / bg.width;
            var scaleY = FlxG.height / bg.height;
            bg.scale.set(scaleX, scaleY);
            bg.updateHitbox();
            bg.setPosition(0, 0);
        }
        else
        {
            bg.makeGraphic(FlxG.width, FlxG.height, FlxColor.fromRGB(20, 20, 35));
        }
        bg.antialiasing = ClientPrefs.globalAntialiasing;
        add(bg);

        darkOverlay = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
        darkOverlay.alpha = 0.4;
        add(darkOverlay);

        panel = new FlxSprite();
        panel.makeGraphic(PANEL_W, PANEL_H, FlxColor.fromRGB(10, 10, 20, 230));
        panel.x = (FlxG.width - PANEL_W) / 2;
        panel.y = (FlxG.height - PANEL_H) / 2;
        panel.alpha = 0;
        panel.scale.set(0.8, 0.8);
        add(panel);

        var border = new FlxSprite(panel.x, panel.y).makeGraphic(PANEL_W, 4, FlxColor.fromRGB(180, 80, 255));
        border.alpha = 0;
        add(border);

        font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        // Páginas: en historia, una por canción jugada (PlayState.campaignResults) + total de la week.
        var campaign = PlayState.campaignResults;
        if (data.isStoryMode && campaign != null && campaign.length > 1)
        {
            for (r in campaign) { pages.push(r); pageTitles.push("RESULTADOS"); }
            pages.push(buildWeekTotal(campaign));
            pageTitles.push("TOTAL DE LA SEMANA");
        }
        else
        {
            pages.push(data);
            pageTitles.push("RESULTADOS");
        }

        pageGroup = new FlxGroup();
        add(pageGroup);

        pageText = new FlxText(panel.x + 20, panel.y + PANEL_H - 32, PANEL_W - 40, "", 16);
        pageText.setFormat(font, 16, FlxColor.fromRGB(200, 170, 255), FlxTextAlign.CENTER);
        pageText.visible = pages.length > 1;
        add(pageText);

        var hint = (pages.length > 1) ? "< > PASAR PÁGINA   ·   ENTER CONTINUAR" : "PRESIONA ENTER O ESPACIO PARA CONTINUAR";
        continueText = new FlxText(panel.x + 20, panel.y + PANEL_H - 60, PANEL_W - 40, hint, 20);
        continueText.setFormat(font, 20, FlxColor.fromRGB(160, 100, 220), FlxTextAlign.CENTER);
        add(continueText);

        buildPage(0, 0);

        FlxTween.tween(panel, {alpha: 1, "scale.x": 1, "scale.y": 1}, 0.3, {ease: FlxEase.backOut});
        FlxTween.tween(border, {alpha: 1}, 0.3, {startDelay: 0.1});
    }

    /** Suma de la week: puntaje/notas/misses sumados, precisión ponderada por notas, mejor combo = máximo. */
    function buildWeekTotal(list:Array<ResultsData>):ResultsData
    {
        var t:ResultsData = {
            songName: "SEMANA COMPLETA", difficulty: list[0].difficulty, score: 0, accuracy: 0, sick: 0, good: 0,
            bad: 0, shit: 0, misses: 0, maxCombo: 0, totalNotes: 0, isBotplay: false, isPractice: false, isStoryMode: true
        };
        var accWeighted:Float = 0;
        for (r in list)
        {
            t.score += r.score; t.sick += r.sick; t.good += r.good; t.bad += r.bad; t.shit += r.shit;
            t.misses += r.misses; t.totalNotes += r.totalNotes;
            if (r.maxCombo > t.maxCombo) t.maxCombo = r.maxCombo;
            accWeighted += r.accuracy * r.totalNotes;
            if (r.isBotplay) t.isBotplay = true;
            if (r.isPractice) t.isPractice = true;
        }
        t.accuracy = (t.totalNotes > 0) ? FlxMath.roundDecimal(accWeighted / t.totalNotes, 2) : 0;
        return t;
    }

    function addPageText(txt:FlxText):Void
    {
        allTexts.push(txt);
        pageGroup.add(txt);
    }

    /** Arma la página idx. dir: -1/1 = desliza desde ese lado, 0 = fade inicial. */
    function buildPage(idx:Int, dir:Int):Void
    {
        for (m in pageGroup.members) if (m != null) { FlxTween.cancelTweensOf(m); m.destroy(); }
        pageGroup.clear();
        allTexts = [];
        curPage = idx;
        var d:ResultsData = pages[idx];
        if (pageText != null) pageText.text = 'PÁGINA ${idx + 1} / ${pages.length}';

        var title = new FlxText(panel.x + 20, panel.y + 20, PANEL_W - 40, pageTitles[idx], 36);
        title.setFormat(font, 36, FlxColor.WHITE, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.fromRGB(100, 0, 180));
        addPageText(title);

        var songName = (d.songName != null) ? d.songName.toUpperCase() : "???";
        var songTitleText = new FlxText(panel.x + 20, panel.y + 75, PANEL_W - 40, songName, 32);
        songTitleText.setFormat(font, 32, FlxColor.fromRGB(255, 200, 255), FlxTextAlign.CENTER);
        addPageText(songTitleText);

        var diffText = new FlxText(panel.x + 20, panel.y + 115, PANEL_W - 40, (d.difficulty != null ? d.difficulty : "").toUpperCase(), 22);
        diffText.setFormat(font, 22, FlxColor.fromRGB(200, 200, 200), FlxTextAlign.CENTER);
        addPageText(diffText);

        var scoreText = new FlxText(panel.x + 20, panel.y + 165, PANEL_W - 40, 'PUNTAJE: ${d.score}', 36);
        scoreText.setFormat(font, 36, FlxColor.WHITE, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        addPageText(scoreText);

        var accStr = (d.isBotplay) ? "0%" : '${FlxMath.roundDecimal(d.accuracy, 2)}%';
        var accuracyText = new FlxText(panel.x + 20, panel.y + 210, PANEL_W - 40, 'PRECISIÓN: $accStr', 28);
        accuracyText.setFormat(font, 28, FlxColor.fromRGB(200, 200, 200), FlxTextAlign.CENTER);
        addPageText(accuracyText);

        var grade = getGrade(d);
        var gradeText = new FlxText(panel.x + 20, panel.y + 255, PANEL_W - 40, grade, 48);
        gradeText.setFormat(font, 48, getGradeColor(grade), FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        addPageText(gradeText);

        #if DISCORD_ALLOWED
        if (idx == pages.length - 1) chimera.backend.DiscordClient.setResultsPresence(d.songName, grade);
        #end

        var extra = "";
        if (!d.isBotplay && d.misses == 0 && d.totalNotes > 0)
        {
            extra = "FULL COMBO!";
            if (d.sick == d.totalNotes) extra = "ALL SICK!";
        }
        var fcText = new FlxText(panel.x + 20, panel.y + 310, PANEL_W - 40, extra, 24);
        fcText.setFormat(font, 24, FlxColor.fromRGB(255, 220, 50), FlxTextAlign.CENTER);
        fcText.visible = (extra != "");
        addPageText(fcText);

        var statsY = panel.y + 345;
        var statLabels = ["SICK", "GOOD", "BAD", "SHIT", "MISSES"];
        var statValues = [d.sick, d.good, d.bad, d.shit, d.misses];
        var colors = [
            FlxColor.fromRGB(51, 32, 93),
            FlxColor.fromRGB(80, 50, 130),
            FlxColor.fromRGB(130, 80, 180),
            FlxColor.fromRGB(180, 120, 220),
            FlxColor.fromRGB(200, 80, 80)
        ];
        var spacing = 120;
        var startX = panel.x + (PANEL_W - (statLabels.length * spacing)) / 2 + 20;
        for (i in 0...statLabels.length)
        {
            var label = new FlxText(startX + i * spacing, statsY, spacing, statLabels[i], 16);
            label.setFormat(font, 16, colors[i], FlxTextAlign.CENTER);
            addPageText(label);

            var val = (d.isBotplay) ? 0 : statValues[i];
            var valTxt = new FlxText(startX + i * spacing, statsY + 22, spacing, Std.string(val), 24);
            valTxt.setFormat(font, 24, FlxColor.WHITE, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
            addPageText(valTxt);
        }

        var comboText = new FlxText(panel.x + 20, panel.y + 415, PANEL_W - 40, 'MEJOR COMBO: ${d.isBotplay ? 0 : d.maxCombo}', 22);
        comboText.setFormat(font, 22, FlxColor.fromRGB(200, 200, 200), FlxTextAlign.CENTER);
        addPageText(comboText);

        for (txt in allTexts)
        {
            txt.alpha = 0;
            if (dir == 0) FlxTween.tween(txt, {alpha: 1}, 0.2, {startDelay: 0.15});
            else
            {
                var tx = txt.x;
                txt.x += 60 * dir;
                FlxTween.tween(txt, {alpha: 1, x: tx}, 0.18, {ease: FlxEase.quadOut});
            }
        }
    }

    function changePage(delta:Int):Void
    {
        if (pages.length <= 1) return;
        var next = curPage + delta;
        if (next < 0 || next >= pages.length) return;
        var snd = Paths.sound("scrollMenu");
        if (snd != null) FlxG.sound.play(snd, 0.4);
        buildPage(next, delta);
    }

    function isFullCombo(data:ResultsData):Bool
    {
        return data.misses == 0 && data.bad == 0 && data.shit == 0 && data.totalNotes > 0;
    }

    function getGrade(data:ResultsData):String
    {
        if (data.isBotplay || data.isPractice) return "N/A";
        if (data.totalNotes == 0) return "N/A";

        var acc = data.accuracy;
        if (acc <= 65) return "N/A";

        var grade:String;
        if (acc >= 98)      grade = "S";
        else if (acc >= 90) grade = "A";
        else if (acc >= 85) grade = "B";
        else if (acc >= 75) grade = "C";
        else                grade = "E"; // 65 < acc < 75

        // S+ es exclusivo: solo aparece si además de llegar a S (98%+)
        // la partida fue Full Combo (sin bad/shit/miss). Un S normal sin
        // FC se queda en S — no hay escalón SS por encima.
        if (grade == "S" && isFullCombo(data)) return "S+";
        return grade;
    }

    function getGradeColor(grade:String):FlxColor
    {
        return switch (grade)
        {
            case "S+": FlxColor.fromRGB(255, 180, 50);
            case "S": FlxColor.fromRGB(0, 255, 100);
            case "A": FlxColor.fromRGB(100, 200, 255);
            case "B": FlxColor.fromRGB(100, 255, 200);
            case "C": FlxColor.fromRGB(255, 200, 100);
            case "E": FlxColor.fromRGB(255, 80, 80);
            default: FlxColor.GRAY; // N/A
        };
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        if (FlxG.keys.anyJustPressed([LEFT, A])) changePage(-1);
        if (FlxG.keys.anyJustPressed([RIGHT, D])) changePage(1);

        if (FlxG.keys.anyJustPressed([ENTER, SPACE]))
        {
            // Ronda 74: con varias páginas, ESPACIO/ENTER en una página que no es la última avanza de página.
            if (pages.length > 1 && curPage < pages.length - 1 && FlxG.keys.justPressed.SPACE)
            {
                changePage(1);
                return;
            }
            var snd = Paths.sound("confirmMenu");
            if (snd != null) FlxG.sound.play(snd, 0.5);

            // Ronda 66: como Psych, botplay/práctica en modo historia NO corta la week.
            // Ronda 74: las canciones intermedias ya no pasan por acá (PlayState.showResults va directo a la
            // siguiente); este camino queda como respaldo si la carga directa falló.
            if (data.isStoryMode)
            {
                if (PlayState.storyPlaylist != null && PlayState.storyPlaylist.length > 0 && PlayState.loadNextStorySong())
                    return;
                PlayState.campaignResults = [];
                CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                    FlxG.switchState(() -> new StoryMenuState());
                });
            }
            else
            {
                CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                    FlxG.switchState(() -> new FreeplayState());
                });
            }
        }

        continueText.alpha = 0.5 + 0.5 * Math.sin(FlxG.game.ticks / 1000 * 3);
    }
}
