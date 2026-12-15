package chimera.ui;

import flixel.FlxSprite;
import flixel.group.FlxGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import chimera.backend.ClientPrefs;
import chimera.ui.FreeplayCardArt.CardArtEntry;

/**
 * Tarjeta 16:9 de Freeplay (240 x 135 a escala 1): fondo del stage, silueta del rival, doble marco, resplandor
 * al seleccionar y el nombre de la canción debajo.
 * No es un FlxSpriteGroup: escalar un grupo no mueve a sus miembros, así que la tarjeta ubica cada pieza a mano
 * desde su centro (cx, cy) y su escala (cardScale). FreeplayState fija esos valores cada frame.
 */
class FreeplaySongCard extends FlxGroup
{
    public static inline var CARD_W:Int = 240;
    public static inline var CARD_H:Int = 135;
    // Área interior (detrás del borde interior) y altura de la silueta: 75 % de esa área.
    static inline var INNER_X:Float = 11;
    static inline var INNER_Y:Float = 11;
    static inline var INNER_W:Float = 218;
    static inline var INNER_H:Float = 113;
    static inline var SIL_UNITS:Float = 84.75;
    static inline var TITLE_GAP:Float = 8;

    public var songName:String;
    public var modDir:String;

    public var cx:Float = 0;
    public var cy:Float = 0;
    public var cardScale:Float = 1;
    public var cardAlpha:Float = 1;
    /** Golpe de graves 0-1 que le pasa FreeplayState. */
    public var kick:Float = 0;
    /** Segundos que espera antes de aparecer (entrada escalonada). */
    public var appearDelay:Float = 0;
    public var selected(default, set):Bool = false;

    var back:FlxSprite;
    var bg:FlxSprite;
    var sil:FlxSprite;
    var frame:FlxSprite;
    var glow:FlxSprite;
    var title:FlxText;

    var art:CardArtEntry;
    var appliedRev:Int = -1;
    var hasBg:Bool = false;
    var hasSil:Bool = false;

    var t:Float = 0;
    var phase:Float = 0;
    var appear:Float = 0;
    var artFade:Float = 0;
    var pop:Float = 0;
    var glowA:Float = 0;

    public function new(songName:String, modDir:String, tint:FlxColor, font:String)
    {
        super();
        this.songName = songName;
        this.modDir = modDir;
        phase = Math.random() * Math.PI * 2;

        back = piece(new FlxSprite().loadGraphic(FreeplayCardArt.placeholder()));
        back.color = FlxColor.interpolate(FlxColor.WHITE, tint, 0.65);
        bg = piece(new FlxSprite());
        bg.visible = false;
        sil = piece(new FlxSprite());
        sil.visible = false;
        sil.color = FlxColor.BLACK;
        frame = piece(new FlxSprite().loadGraphic(FreeplayCardArt.frameGraphic()));
        glow = piece(new FlxSprite().loadGraphic(FreeplayCardArt.glowGraphic()));
        glow.blend = openfl.display.BlendMode.ADD;
        glow.color = FreeplayCardArt.FRAME_COLOR;
        glow.alpha = 0;

        title = new FlxText(0, 0, 0, songName.toUpperCase(), 16);
        title.setFormat(font, 16, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
        title.borderSize = 2;
        title.scrollFactor.set();
        title.antialiasing = ClientPrefs.globalAntialiasing;
        fitTitle();
        add(title);

        art = FreeplayCardArt.entry(songName, modDir);
        applyArt();
        layout();
    }

    function piece(s:FlxSprite):FlxSprite
    {
        s.scrollFactor.set();
        s.antialiasing = ClientPrefs.globalAntialiasing;
        add(s);
        return s;
    }

    /** Baja de 16 a 11 px; si todavía no entra en el ancho de la tarjeta, corta con "...". */
    function fitTitle():Void
    {
        var size = 16;
        while (size > 11 && title.width > CARD_W)
        {
            size--;
            title.size = size;
        }
        var w = title.width;
        if (w <= CARD_W) return;
        var str = title.text;
        var keep = Std.int(Math.max(3, Math.floor(str.length * CARD_W / w) - 2));
        title.text = str.substr(0, keep) + "...";
        while (keep > 3 && title.width > CARD_W)
        {
            keep--;
            title.text = str.substr(0, keep) + "...";
        }
    }

    function applyArt():Void
    {
        if (art == null || art.rev == appliedRev) return;
        appliedRev = art.rev;
        if (art.state != 2) return;
        try
        {
            // graphic() puede devolver null mientras el PNG se lee en segundo plano: al llegar sube art.rev y se reaplica.
            var wasBg = hasBg, wasSil = hasSil;
            var g = FreeplayCardArt.graphic(art.bg);
            hasBg = g != null;
            if (hasBg) bg.loadGraphic(g);
            bg.visible = hasBg;
            var gs = FreeplayCardArt.graphic(art.sil);
            hasSil = gs != null;
            if (hasSil) sil.loadGraphic(gs);
            sil.visible = hasSil;
            if ((hasBg && !wasBg) || (hasSil && !wasSil)) artFade = 0;
        }
        catch (e:Dynamic) { trace('[FreeplaySongCard] arte de $songName: $e'); }
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        t += elapsed;
        applyArt();
        if (appearDelay > 0) appearDelay -= elapsed;
        else appear = UITheme.damp(appear, 1, 9, elapsed);
        artFade = UITheme.damp(artFade, 1, 7, elapsed);
        pop = UITheme.damp(pop, 0, 11, elapsed);
        var glowTarget = selected ? 0.5 + Math.sin(t * 1.4 + phase) * 0.2 + kick * 0.3 : 0.0;
        glowA = UITheme.damp(glowA, glowTarget, 6, elapsed);
        layout();
    }

    function set_selected(v:Bool):Bool
    {
        if (selected == v) return v;
        selected = v;
        if (v) pop = 1;
        if (sil != null) sil.color = v ? 0xFF160626 : FlxColor.BLACK;
        if (title != null) title.color = v ? 0xFFFFC8FF : FlxColor.WHITE;
        return v;
    }

    /** Pulso fuerte al confirmar la canción. */
    public function punch():Void
    {
        pop = 1.8;
        glowA = 1;
    }

    function layout():Void
    {
        var s = cardScale * (1 + pop * 0.05) * (1 + kick * (selected ? 0.035 : 0.012));
        var a = cardAlpha * appear;
        var ox = cx - (1 - appear) * 24;
        var left = ox - CARD_W / 2 * s;
        var top = cy - CARD_H / 2 * s;

        place(back, left + INNER_X * s, top + INNER_Y * s, INNER_W * s, a);
        if (hasBg) place(bg, left + INNER_X * s, top + INNER_Y * s, INNER_W * s, a * artFade);
        if (hasSil)
        {
            // Respira (y rebota con los graves) con los pies anclados al borde inferior del área interior.
            var breath = 1 + Math.sin(t * 1.2 + phase) * 0.015 + kick * (selected ? 0.05 : 0.015);
            var k = SIL_UNITS * s / sil.frameHeight;
            sil.origin.set(0, 0);
            sil.scale.set(k, k * breath);
            sil.x = ox - sil.frameWidth * k / 2;
            sil.y = top + (INNER_Y + INNER_H) * s - SIL_UNITS * s * breath;
            sil.alpha = a * artFade;
        }
        place(frame, left, top, CARD_W * s, a);
        place(glow, left - FreeplayCardArt.GLOW_PAD * s, top - FreeplayCardArt.GLOW_PAD * s, (CARD_W + FreeplayCardArt.GLOW_PAD * 2) * s, a * glowA);

        // El getter de width regenera el texto si hace falta (y eso recentra el origen): se lee antes de fijarlo.
        var tw = title.width;
        title.origin.set(0, 0);
        title.scale.set(s, s);
        title.x = ox - tw * s / 2;
        title.y = top + (CARD_H + TITLE_GAP) * s;
        title.alpha = a;
    }

    inline function place(spr:FlxSprite, x:Float, y:Float, w:Float, alpha:Float):Void
    {
        var k = w / spr.frameWidth;
        spr.origin.set(0, 0);
        spr.scale.set(k, k);
        spr.x = x;
        spr.y = y;
        spr.alpha = alpha;
    }
}
