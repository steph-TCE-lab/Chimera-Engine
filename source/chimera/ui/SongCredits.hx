package chimera.ui;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import openfl.display.BitmapData;
import openfl.geom.ColorTransform;
import openfl.geom.Matrix;
import chimera.backend.ClientPrefs;
import chimera.backend.Conductor;
import chimera.backend.CoolUtil;
import chimera.backend.ModContext;
import chimera.backend.Paths;
import chimera.backend.Song;
import chimera.states.PlayState;
#if sys
import sys.FileSystem;
import sys.io.File;
#end

/**
 * Popup de créditos de canción (formato credits.json de Voiid Chronicles), nativo: no depende de ningún script del mod.
 * Lee credits-<dificultad>.json o credits.json de la carpeta de la canción (Codename: songs/<canción>/; Psych: songs/ o data/).
 * Campos: composer, charter, originalComposer, startTime, songFont, songFontSize, infoFontSize, outerBorder, midBorder e innerBorder
 * (sufijos Top/Bot), outerBorderSize, midBorderSize, mixGap, y las variantes *VIP para el sufijo " VIP".
 * Si el mod trae images/songPopupThingy.png se usa de fondo; si no, se dibuja uno.
 */
class SongCredits
{
    static inline var SLIDE:Float = 2000;
    // Ajuste del titulo respecto al script original: tamano, desplazamiento a la izquierda (fraccion del ancho) y hacia abajo (px).
    static inline var TITLE_SCALE:Float = 1.12;
    static inline var TITLE_SHIFT_X:Float = 0;
    static inline var TITLE_SHIFT_Y:Float = 36;

    public static function findFile(folder:String, diff:String, ?modDir:String):String
    {
        #if sys
        if (folder == null || folder.length == 0) return null;
        var mod = (modDir != null && modDir.length > 0 && modDir != "base") ? modDir : ModContext.activeModDir;
        if (mod == null) return null;
        var bases:Array<String> = [];
        var rel = Song.codenameSongRel(folder, mod);
        if (rel != null) bases.push(rel);
        bases.push('songs/$folder/');
        bases.push('data/$folder/');
        for (b in bases)
        {
            var names = (diff != null && diff.length > 0) ? ['credits-$diff.json', 'credits.json'] : ['credits.json'];
            for (n in names)
            {
                var p = Paths.modFolderPath(b + n, mod);
                if (p != null && FileSystem.exists(p)) return p;
            }
        }
        #end
        return null;
    }

    public static function exists(folder:String, diff:String, ?modDir:String):Bool return findFile(folder, diff, modDir) != null;

    /** Devuelve el popup de la canción actual o null si no tiene credits.json. */
    public static function create(ps:PlayState):SongCredits
    {
        #if sys
        if (ps == null || PlayState.SONG == null || ps.camHUD == null) return null;
        var folder = StringTools.replace(Std.string(PlayState.SONG.song).toLowerCase(), ' ', '-');
        var path = findFile(folder, PlayState.difficultyName);
        if (path == null) return null;
        var data:Dynamic = CoolUtil.parseJsonLenient(File.getContent(path));
        if (data == null) return null;
        var title:String = StringTools.replace(Std.string(PlayState.SONG.song), '-', ' ');
        var rel = Song.codenameSongRel(folder, null);
        if (rel != null)
        {
            var mp = Paths.modFolderPath(rel + "meta.json");
            if (mp != null && FileSystem.exists(mp))
            {
                try
                {
                    var meta:Dynamic = CoolUtil.parseJsonLenient(File.getContent(mp));
                    var dn:Dynamic = (meta != null) ? Reflect.field(meta, "displayName") : null;
                    if (dn != null && Std.string(dn).length > 0) title = Std.string(dn);
                }
                catch (e:Dynamic) {}
            }
        }
        var sc = new SongCredits(ps, data, title);
        trace('[SongCredits] ' + path + ' -> "' + title + '"');
        return sc;
        #else
        return null;
        #end
    }

    var ps:PlayState;
    var data:Dynamic;
    var bg:FlxSprite;
    var titleSpr:FlxSprite;
    var vipSpr:FlxSprite;
    var info:FlxText;
    var showed:Bool = false;
    var hidden:Bool = false;
    var killed:Bool = false;

    function new(ps:PlayState, data:Dynamic, title:String)
    {
        this.ps = ps;
        this.data = data;
        build(title);
    }

    static function field(d:Dynamic, name:String, def:Dynamic):Dynamic
    {
        var v:Dynamic = (d != null) ? Reflect.field(d, name) : null;
        return (v != null) ? v : def;
    }

    function build(title:String):Void
    {
        var down:Bool = ClientPrefs.downScroll;
        var isVip = StringTools.endsWith(title, " VIP");
        if (isVip) title = StringTools.replace(title, " VIP", "");

        bg = makeBackground();
        bg.screenCenter();

        var size:Float = field(data, "songFontSize", 128) * TITLE_SCALE;
        titleSpr = makeText(title.toUpperCase(), field(data, "songFont", "dumbnerd.ttf"), size, 16, data, "");
        titleSpr.screenCenter();
        titleSpr.x -= FlxG.width * TITLE_SHIFT_X;
        titleSpr.y += TITLE_SHIFT_Y;

        if (isVip)
        {
            vipSpr = makeText("VIP", "dumbnerd.ttf", size, 80, data, "VIP");
            vipSpr.scale.set(0.75, 0.75);
            vipSpr.updateHitbox();
            vipSpr.x = titleSpr.x + (titleSpr.width * 0.5) - (vipSpr.width * 0.45);
            vipSpr.y = titleSpr.y + (down ? 0 : (titleSpr.height * 0.5) - (vipSpr.height * 0.2));
        }

        var line = "Composer: " + field(data, "composer", "") + "      Charter: " + field(data, "charter", "");
        var og:String = Std.string(field(data, "originalComposer", ""));
        if (og.length > 0) line += "      Original Song: " + og;
        info = new FlxText(0, 0, 0, line, Std.int(field(data, "infoFontSize", 24)));
        info.font = Paths.font("Contb___.ttf");
        info.screenCenter();
        info.y -= 60 * (down ? 1 : -1);
        info.color = 0xFF000000;
        info.borderStyle = OUTLINE;
        info.borderColor = 0xFFFFFFFF;
        info.borderSize = 1;
        info.antialiasing = true;

        var list:Array<FlxSprite> = [bg, titleSpr];
        if (vipSpr != null) list.push(vipSpr);
        list.push(info);
        var i = 0;
        for (o in list)
        {
            o.cameras = [ps.camHUD];
            o.scrollFactor.set(0, 0);
            o.x += SLIDE;
            ps.insert(i++, o);
        }
    }

    function makeBackground():FlxSprite
    {
        var spr = new FlxSprite();
        var usedFile = false;
        #if sys
        var p = Paths.modFolderPath("images/songPopupThingy.png", ModContext.activeModDir);
        if (p != null && FileSystem.exists(p))
        {
            var g = Paths.image("songPopupThingy", null, ModContext.activeModDir);
            if (g != null && g.bitmap != null && g.bitmap.width > 1) { spr.loadGraphic(g); usedFile = true; }
        }
        #end
        if (!usedFile)
        {
            var bmp = new BitmapData(FlxG.width, 190, true, 0x00000000);
            var topC:FlxColor = parseColor(field(data, "midBorderTop", "#c735ff"), 0xFFC735FF);
            var botC:FlxColor = parseColor(field(data, "midBorderBot", "#6414ea"), 0xFF6414EA);
            for (y in 0...190)
            {
                var a = Std.int(150 * Math.sin(Math.PI * (y + 0.5) / 190)) + 40;
                bmp.fillRect(new openfl.geom.Rectangle(0, y, FlxG.width, 1), FlxColor.fromRGB(0, 0, 0, a));
            }
            bmp.fillRect(new openfl.geom.Rectangle(0, 0, FlxG.width, 4), topC);
            bmp.fillRect(new openfl.geom.Rectangle(0, 186, FlxG.width, 4), botC);
            spr.loadGraphic(FlxGraphic.fromBitmapData(bmp));
        }
        spr.antialiasing = true;
        return spr;
    }

    static function parseColor(v:Dynamic, def:Int):FlxColor
    {
        var c:Null<FlxColor> = (v != null) ? FlxColor.fromString(Std.string(v)) : null;
        return (c != null) ? c : FlxColor.fromInt(def);
    }

    static inline function _mix(a:Float, b:Float, t:Float):Float return a + (b - a) * t;
    static inline function _ch(v:Float):Int return Std.int(Math.max(0, Math.min(1, v)) * 255);

    static function colorArr(d:Dynamic, name:String, def:String, offset:Float):Array<Float>
    {
        var c:FlxColor = parseColor(field(d, name, def), 0xFF000000);
        var k = 1 + offset;
        return [c.red / 255 * k, c.green / 255 * k, c.blue / 255 * k];
    }

    /**
     * Título con tres capas (réplica del VCSongText + TextShader del mod): aro exterior, aro medio y relleno, cada uno con
     * degradado vertical arriba/abajo. Se dibuja una sola vez a un BitmapData codificando capas por canal (azul, rojo, verde)
     * y se convierte a color en CPU.
     */
    static function makeText(text:String, fontFile:String, size:Float, spacing:Float, d:Dynamic, sfx:String):FlxSprite
    {
        var b1:Float = (sfx == "") ? field(d, "outerBorderSize", 10) : 10;
        var b2:Float = (sfx == "") ? field(d, "midBorderSize", 5) : 5;
        var mixGap:Float = field(d, "mixGap", 2.0);

        var ft = new FlxText(0, 0, 0, text, Std.int(size));
        ft.font = Paths.font(fontFile);
        ft.letterSpacing = spacing;
        ft.antialiasing = true;
        var tf = ft.textField;
        var pad:Float = (b1 + b2) * 2;
        var w = Math.ceil(tf.width + (b1 + b2) * 5);
        var h = Math.ceil(tf.height + (b1 + b2) * 5);
        var bmp = new BitmapData(w, h, true, 0x00000000);
        var m = new Matrix();

        function pass(r:Float, rgb:Int):Void
        {
            var ct = new ColorTransform(0, 0, 0, 1, (rgb >> 16) & 0xFF, (rgb >> 8) & 0xFF, rgb & 0xFF, 0);
            if (r <= 0) { m.identity(); m.translate(pad, pad); bmp.draw(tf, m, ct); return; }
            for (i in 0...25)
            {
                var ang = (360 / 25) * i * (Math.PI / 180);
                m.identity();
                m.translate(pad + Math.cos(ang) * r, pad + Math.sin(ang) * r);
                bmp.draw(tf, m, ct);
            }
        }
        pass(b1, 0x0000FF);
        pass(b2, 0xFF0000);
        pass(0, 0x00FF00);
        ft.destroy();

        var outT = colorArr(d, "outerBorderTop" + sfx, "#000000", 0);
        var outB = colorArr(d, "outerBorderBot" + sfx, "#000000", 0);
        var midT = colorArr(d, "midBorderTop" + sfx, "#c735ff", -0.1);
        var midB = colorArr(d, "midBorderBot" + sfx, "#6414ea", 0.1);
        var inT = colorArr(d, "innerBorderTop" + sfx, "#3f3f3f", -0.3);
        var inB = colorArr(d, "innerBorderBot" + sfx, "#121617", 0.3);

        for (y in 0...h)
        {
            var t:Float = (((y + 0.5) / h - 0.5) * mixGap) + 0.5;
            for (x in 0...w)
            {
                var p:Int = bmp.getPixel32(x, y);
                var a:Int = (p >>> 24) & 0xFF;
                if (a == 0) continue;
                var cr:Float = ((p >> 16) & 0xFF) / 255;
                var cg:Float = ((p >> 8) & 0xFF) / 255;
                var cb:Float = (p & 0xFF) / 255;
                var R = cr * _mix(midT[0], midB[0], t) + cg * _mix(inT[0], inB[0], t) + cb * _mix(outT[0], outB[0], t);
                var G = cr * _mix(midT[1], midB[1], t) + cg * _mix(inT[1], inB[1], t) + cb * _mix(outT[1], outB[1], t);
                var B = cr * _mix(midT[2], midB[2], t) + cg * _mix(inT[2], inB[2], t) + cb * _mix(outT[2], outB[2], t);
                bmp.setPixel32(x, y, (a << 24) | (_ch(R) << 16) | (_ch(G) << 8) | _ch(B));
            }
        }

        var spr = new FlxSprite();
        spr.loadGraphic(FlxGraphic.fromBitmapData(bmp));
        spr.antialiasing = true;
        return spr;
    }

    function slide(dist:Float, time:Float, ease:Float->Float):Void
    {
        for (o in [bg, titleSpr, vipSpr, info])
            if (o != null) FlxTween.tween(o, {x: o.x + dist}, time, {ease: ease});
    }

    /** Entra a startTime (ms), sale 5 s después y se destruye a los 10 s (mismos tiempos que el script de Voiid Chronicles). */
    public function update():Void
    {
        if (killed) return;
        var pos:Float = Conductor.songPosition;
        var delay:Float = field(data, "startTime", 0);
        var step:Float = Conductor.stepCrochet * 0.001;
        if (!showed && pos >= delay) { showed = true; slide(-SLIDE, step * 8, FlxEase.expoOut); }
        if (showed && !hidden && pos > 5000 + delay) { hidden = true; slide(-SLIDE, step * 4, FlxEase.expoIn); }
        if (pos > 10000 + delay) destroy();
    }

    public function destroy():Void
    {
        if (killed) return;
        killed = true;
        for (o in [bg, titleSpr, vipSpr, info])
        {
            if (o == null) continue;
            FlxTween.cancelTweensOf(o);
            if (ps != null) ps.remove(o, true);
            o.destroy();
        }
        bg = null; titleSpr = null; vipSpr = null; info = null;
    }
}
