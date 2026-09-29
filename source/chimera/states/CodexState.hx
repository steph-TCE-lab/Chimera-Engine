package chimera.states;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import chimera.backend.Mods;
import chimera.backend.Paths;
import sys.FileSystem;
import sys.io.File;

using StringTools;

typedef CodexEntry = {
    var mod:String;
    var title:String;
    var desc:String;
    var kind:String;
    var path:String;
}

typedef CodexBook = {
    var mod:String;
    var engine:String;
    var entries:Array<CodexEntry>;
}

/**
 * Ronda 88: CÓDEX — "otro freeplay" con los menús propios de los mods (ALT desde Freeplay). Un libro con una
 * página por mod: izquierda el mod (ícono, nombre, motor), derecha sus menús. ←/→ pasan página, ↑/↓ eligen,
 * ENTER abre, ALT/ESC vuelven. Solo se listan menús que parsean bien ("bien hechos").
 *  - Codename: data/states/<Nombre>.hx (y en content/<pack>/) -> CnFreeplayHost / CnMenuHost.
 */
class CodexState extends MusicBeatState
{
    static final SKIP_STATES = ["charter", "charactereditor", "editorpicker", "modcharteditor", "modcharteditsongselectstate", "modcharteditorsongselectstate", // Ronda 165: nombre real del archivo de VC
        "modcharteditdatasubstate", "modcharteventeditsubstate", "multikeychangebindsubstate", "musicbeattransition",
        "pausesubstate", "stageeditor", "debugstate", "optionsmenu"];
    static var lastBook:Int = 0;

    var books:Array<CodexBook> = [];
    var curBook:Int = 0;
    var curEntry:Int = 0;
    var flipping:Bool = false;
    var live:chimera.ui.LiveBackground;

    var bookGroup:FlxTypedGroup<FlxSprite>;
    var leftPage:FlxSprite;
    var rightPage:FlxSprite;
    var spine:FlxSprite;
    var icon:FlxSprite;
    var modName:FlxText;
    var engineTag:FlxText;
    var pageNum:FlxText;
    var entryTexts:Array<FlxText> = [];
    var descText:FlxText;
    var hintText:FlxText;
    var emptyText:FlxText;

    override public function create():Void
    {
        books = scan();
        curBook = (lastBook >= 0 && lastBook < books.length) ? lastBook : 0;

        live = new chimera.ui.LiveBackground(true);
        add(live);

        var font = Paths.font("vcr.ttf");
        var title = new FlxText(0, 24, FlxG.width, "CÓDEX", 54);
        title.setFormat(font, 54, 0xFFE9D8FF, CENTER, OUTLINE, 0xFF2A0F45);
        title.borderSize = 3;
        add(title);
        var sub = new FlxText(0, 84, FlxG.width, "Menús propios de los mods", 20);
        sub.setFormat(font, 20, 0xFFB79CE0, CENTER);
        add(sub);

        bookGroup = new FlxTypedGroup<FlxSprite>();
        add(bookGroup);

        var pw = 520, ph = 460, top = 130;
        leftPage = new FlxSprite(FlxG.width / 2 - pw, top).makeGraphic(pw, ph, 0xFF1C1428);
        rightPage = new FlxSprite(FlxG.width / 2, top).makeGraphic(pw, ph, 0xFF211830);
        spine = new FlxSprite(FlxG.width / 2 - 3, top).makeGraphic(6, ph, 0xFF6C3FB0);
        bookGroup.add(leftPage);
        bookGroup.add(rightPage);
        bookGroup.add(spine);

        icon = new FlxSprite();
        bookGroup.add(icon);
        modName = new FlxText(leftPage.x + 20, top + 250, pw - 40, "", 30);
        modName.setFormat(font, 30, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
        bookGroup.add(modName);
        engineTag = new FlxText(leftPage.x + 20, top + 330, pw - 40, "", 18);
        engineTag.setFormat(font, 18, 0xFFC9A8FF, CENTER);
        bookGroup.add(engineTag);
        pageNum = new FlxText(leftPage.x + 20, top + ph - 34, pw - 40, "", 16);
        pageNum.setFormat(font, 16, 0xFF8E78B5, CENTER);
        bookGroup.add(pageNum);

        descText = new FlxText(rightPage.x + 24, top + ph - 110, pw - 48, "", 16);
        descText.setFormat(font, 16, 0xFFB9A8D6, LEFT);
        bookGroup.add(descText);

        hintText = new FlxText(0, FlxG.height - 40, FlxG.width, "←/→ página   ↑/↓ menú   ENTER abrir   ALT/ESC volver", 18);
        hintText.setFormat(font, 18, 0xFF9A86C0, CENTER);
        add(hintText);

        emptyText = new FlxText(0, FlxG.height / 2 - 20, FlxG.width, "Ningún mod instalado trae menús propios compatibles.", 24);
        emptyText.setFormat(font, 24, FlxColor.WHITE, CENTER);
        emptyText.visible = books.length == 0;
        add(emptyText);
        bookGroup.visible = books.length > 0;

        refreshPage();
        super.create();
    }

    /** Mods con menús propios que parsean bien. */
    public static function scan():Array<CodexBook>
    {
        var out:Array<CodexBook> = [];
        for (mod in Mods.getModsList())
        {
            var entries:Array<CodexEntry> = [];
            var seen = new Map<String, Bool>();
            for (root in [mod].concat(Mods.getContentLayers(mod)))
            {
                var dir = Mods.getModsFolder() + root + "/data/states/";
                if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) continue;
                for (f in FileSystem.readDirectory(dir))
                {
                    if (!f.toLowerCase().endsWith(".hx")) continue;
                    var name = f.substr(0, f.length - 3);
                    var low = name.toLowerCase();
                    if (SKIP_STATES.contains(low) || seen.exists(low)) continue;
                    seen.set(low, true);
                    var path = dir + f;
                    if (!parsesOk(path)) { trace('[Códex] $mod: $f no parsea, no se lista'); continue; }
                    // Ronda 165: menús que dependen de la UI de editores de Codename (funkin.editors.*) no funcionan en Chimera
                    // (editores bloqueados para scripts) y quedaban en negro.
                    if (low != "freeplaystate" && usesEditorUi(path)) { trace('[Códex] $mod: $f usa la UI de editores de Codename, no se lista'); continue; }
                    entries.push({
                        mod: mod, path: path,
                        kind: low == "freeplaystate" ? "codename-freeplay" : "codename-state",
                        title: prettyName(name),
                        desc: low == "freeplaystate" ? "El freeplay base del engine con las canciones de este mod." : "Menú del mod (" + name + ")."
                    });
                }
            }
            if (entries.length > 0)
            {
                entries.sort(function(a, b) return a.kind == "codename-freeplay" ? -1 : (b.kind == "codename-freeplay" ? 1 : Reflect.compare(a.title, b.title)));
                out.push({mod: mod, engine: "Codename", entries: entries});
            }
        }
        return out;
    }

    static function prettyName(n:String):String
    {
        return switch (n.toLowerCase())
        {
            case "freeplaystate": "Freeplay";
            case "mainmenustate": "Menú principal";
            case "storymenustate": "Modo historia";
            case "creditsstate": "Créditos";
            default: n.replace("State", "");
        }
    }

    static function usesEditorUi(path:String):Bool
    {
        try { return File.getContent(path).indexOf("funkin.editors.") != -1; }
        catch (e:Dynamic) { return false; }
    }

    static function parsesOk(path:String):Bool
    {
        try
        {
            var info = chimera.codename.CodenameSyntax.preprocess(File.getContent(path));
            var p = new hscript.Parser();
            p.allowTypes = true; p.allowJSON = true; p.allowMetadata = true;
            var code = ~/^\s*import\s+[^;]+;/gm.replace(info.code, "");
            code = ~/^\s*package\s+[^;]*;/gm.replace(code, "");
            p.parseString(code);
            return true;
        }
        catch (e:Dynamic) { return false; }
    }

    function refreshPage():Void
    {
        for (t in entryTexts) { bookGroup.remove(t, true); t.destroy(); }
        entryTexts = [];
        if (books.length == 0) return;
        var b = books[curBook];
        modName.text = b.mod;
        engineTag.text = "Motor: " + b.engine + "  ·  " + b.entries.length + (b.entries.length == 1 ? " menú" : " menús");
        pageNum.text = (curBook + 1) + " / " + books.length;

        var iconPath = Mods.getModIconPath(b.mod);
        var ok = false;
        if (iconPath != null && FileSystem.exists(iconPath))
        {
            try { icon.loadGraphic(openfl.display.BitmapData.fromFile(iconPath)); ok = true; } catch (e:Dynamic) {}
        }
        if (!ok) icon.makeGraphic(150, 150, 0xFF3A2A55);
        icon.setGraphicSize(180, 180);
        icon.updateHitbox();
        icon.x = leftPage.x + (leftPage.width - icon.width) / 2;
        icon.y = leftPage.y + 40;

        var font = Paths.font("vcr.ttf");
        for (i in 0...b.entries.length)
        {
            var t = new FlxText(rightPage.x + 30, rightPage.y + 40 + i * 52, rightPage.width - 60, b.entries[i].title, 32);
            t.setFormat(font, 32, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
            entryTexts.push(t);
            bookGroup.add(t);
        }
        if (curEntry >= b.entries.length) curEntry = 0;
        refreshSelection();
    }

    function refreshSelection():Void
    {
        if (books.length == 0) return;
        var b = books[curBook];
        for (i in 0...entryTexts.length)
        {
            entryTexts[i].color = (i == curEntry) ? 0xFFFFE08A : FlxColor.WHITE;
            entryTexts[i].alpha = (i == curEntry) ? 1 : 0.6;
            entryTexts[i].text = (i == curEntry ? "> " : "  ") + b.entries[i].title;
        }
        descText.text = b.entries.length > 0 ? b.entries[curEntry].desc : "";
    }

    function flip(dir:Int):Void
    {
        if (books.length < 2 || flipping) return;
        flipping = true;
        try { FlxG.sound.play(Paths.sound("scrollMenu"), 0.6); } catch (e:Dynamic) {}
        for (m in bookGroup.members) if (m != null) FlxTween.tween(m.scale, {x: 0.02}, 0.12, {ease: FlxEase.quadIn});
        new flixel.util.FlxTimer().start(0.12, function(_) {
            curBook = (curBook + dir + books.length) % books.length;
            curEntry = 0;
            refreshPage();
            for (m in bookGroup.members) if (m != null) { m.scale.x = 0.02; FlxTween.tween(m.scale, {x: m == icon ? icon.scale.y : 1}, 0.14, {ease: FlxEase.quadOut}); }
            new flixel.util.FlxTimer().start(0.15, function(_) flipping = false);
        });
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        if (flipping) return;
        var k = FlxG.keys;
        if (k.justPressed.ALT || k.justPressed.ESCAPE || k.justPressed.BACKSPACE)
        {
            lastBook = curBook;
            FlxG.switchState(() -> new FreeplayState());
            return;
        }
        if (books.length == 0) return;
        if (k.justPressed.LEFT || k.justPressed.A) flip(-1);
        if (k.justPressed.RIGHT || k.justPressed.D) flip(1);
        var n = books[curBook].entries.length;
        if (n > 0 && (k.justPressed.UP || k.justPressed.W)) { curEntry = (curEntry - 1 + n) % n; refreshSelection(); }
        if (n > 0 && (k.justPressed.DOWN || k.justPressed.S)) { curEntry = (curEntry + 1) % n; refreshSelection(); }
        if (n > 0 && (k.justPressed.ENTER || k.justPressed.SPACE)) open(books[curBook].entries[curEntry]);
    }

    function open(e:CodexEntry):Void
    {
        lastBook = curBook;
        try { FlxG.sound.play(Paths.sound("confirmMenu"), 0.7); } catch (ex:Dynamic) {}
        trace('[Códex] Abriendo ${e.title} de ${e.mod}: ${e.path}');
        switch (e.kind)
        {
            // Ronda 112: el freeplay propio de mods pesados (Voiid Chronicles: shaders 3D + todo en .hx) quedaba en negro.
            // Se abre el freeplay base del engine enfocado en las canciones de ese mod.
            case "codename-freeplay":
                FreeplayState.focusMod = e.mod;
                FlxG.switchState(() -> new FreeplayState());
            default:
                if (FlxG.sound.music != null) FlxG.sound.music.stop();
                FlxG.switchState(() -> new chimera.codename.CnMenuHost(e.mod, e.path));
        }
    }
}
