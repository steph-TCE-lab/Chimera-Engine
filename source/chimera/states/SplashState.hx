package chimera.states;

import flixel.FlxG;
import flixel.FlxState;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.util.FlxTimer;
import flixel.FlxSprite;
import chimera.backend.Paths;
import chimera.ui.CustomFadeTransition;
import chimera.backend.ClientPrefs;
import flixel.graphics.FlxGraphic;
import openfl.display.BitmapData;
import openfl.display.BlendMode;

/**
 * Pantalla de inicio. Ronda 120: logo de Chimera Engine (assets/images/chimeraLogo.png) con entrada
 * escalada + fundido, subtítulo escrito letra a letra y créditos. ENTER / ESPACIO / click saltan la intro.
 * Ronda 130: el logo se arma por partes (buildParts / animateParts).
 */
class SplashState extends FlxState
{
    var bg:FlxSprite;
    var logo:FlxSprite;
    var subText:FlxText;
    var creditText:FlxText;
    var versionText:FlxText;
    var parts:Array<FlxSprite> = [];

    // Ronda 134: partículas que suben con brillo (blend ADD) + halo pulsante detrás del logo.
    var glow:FlxSprite;
    var glowBase:Float = 0;
    var particles:Array<FlxSprite> = [];
    var pData:Array<{baseX:Float, speed:Float, amp:Float, freq:Float, phase:Float, life:Float, maxLife:Float, maxAlpha:Float}> = [];
    var particlesOn:Bool = false;
    var fxTime:Float = 0;
    var areaLeft:Float = 0;
    var areaWidth:Float = FlxG.width;
    var logoCenterY:Float = 0;
    static inline var PARTICLE_COLORS_LEN:Int = 3;
    static final PARTICLE_COLORS:Array<FlxColor> = [0xFF7B2CF0, 0xFFB07CFF, 0xFFFFFFFF];

    // Tamaño de chimeraLogo.png y esquina superior izquierda de cada recorte en ese PNG.
    static inline var LOGO_W:Float = 1100;
    static inline var LOGO_H:Float = 901;
    static inline var FIRST_TITLE_PART:Int = 4;
    static inline var LAST_TITLE_PART:Int = 9;
    static inline var FIRST_ENGINE_PART:Int = 11;
    static final PARTS:Array<{name:String, x:Int, y:Int}> = [
        {name: "hornL", x: 300, y: 33}, {name: "hornR", x: 617, y: 33},
        {name: "mane", x: 295, y: 46}, {name: "face", x: 413, y: 176},
        {name: "c", x: 138, y: 621}, {name: "h", x: 263, y: 623}, {name: "i", x: 403, y: 623},
        {name: "m", x: 465, y: 621}, {name: "e", x: 624, y: 620}, {name: "ra", x: 732, y: 619},
        {name: "pen", x: 151, y: 736},
        {name: "e2", x: 349, y: 823}, {name: "n", x: 417, y: 823}, {name: "g", x: 497, y: 823},
        {name: "i2", x: 575, y: 823}, {name: "n2", x: 630, y: 823}, {name: "e3", x: 710, y: 823}
    ];

    var fullSub:String = "Engine dedicado a ejecutar y administrar mods de FNF";
    var fullCredit:String = "Creador: m28KING";
    var fullVersion:String = "v1.0.0";

    var currentChar:Int = 0;
    var writingTimer:FlxTimer;
    var delayBetweenChars:Float = 0.035;
    var leaving:Bool = false;

    override public function create():Void
    {
        super.create();
        FlxG.autoPause = false;

        bg = new FlxSprite();
        var bgGraphic = Paths.image("menuI");
        if (bgGraphic != null) {
            bg.loadGraphic(bgGraphic);
            bg.setGraphicSize(FlxG.width, FlxG.height);
            bg.updateHitbox();
        } else {
            bg.makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
        }
        bg.screenCenter();
        bg.alpha = 0;
        add(bg);

        var font = Paths.font("HTF.ttf");
        if (font == null) font = "_sans";

        // Ronda 130: el logo se arma por partes (assets/images/splash/logo_*.png, recortes de chimeraLogo.png).
        // Si falta alguna parte se usa el logo entero con la animación anterior.
        var sc = Math.min(520 / LOGO_H, (FlxG.width * 0.6) / LOGO_W);
        var logoLeft = (FlxG.width - LOGO_W * sc) / 2;
        var logoTop = (FlxG.height - LOGO_H * sc) / 2 - 40;
        var logoBottom = logoTop + LOGO_H * sc;
        areaLeft = logoLeft - 60;
        areaWidth = LOGO_W * sc + 120;
        logoCenterY = logoTop + LOGO_H * sc * 0.32;
        createFx(sc);
        var assembled = buildParts(sc, logoLeft, logoTop);

        logo = new FlxSprite();
        var baseScale:Float = 1;
        if (!assembled)
        {
            var logoGraphic = Paths.image("chimeraLogo");
            if (logoGraphic != null && logoGraphic.width > 1)
            {
                logo.loadGraphic(logoGraphic);
                var lsc = Math.min(520 / logo.frameHeight, (FlxG.width * 0.6) / logo.frameWidth);
                logo.scale.set(lsc, lsc);
                logo.updateHitbox();
            }
            else
            {
                trace('[SplashState] assets/images/chimeraLogo.png no encontrado');
                logo.makeGraphic(1, 1, FlxColor.TRANSPARENT);
            }
            logo.antialiasing = true;
            logo.screenCenter();
            logo.y -= 40;
            logo.alpha = 0;
            baseScale = logo.scale.x;
            logo.scale.set(baseScale * 0.82, baseScale * 0.82);
            add(logo);
            logoBottom = logo.y + logo.height;
        }

        subText = new FlxText(0, logoBottom + 18, FlxG.width, "", 24);
        subText.setFormat(font, 24, FlxColor.fromString("#7B2CF0"), CENTER);
        add(subText);

        creditText = new FlxText(20, FlxG.height - 36, FlxG.width - 40, "", 16);
        creditText.setFormat(font, 16, FlxColor.fromString("#7B2CF0"), RIGHT);
        add(creditText);

        versionText = new FlxText(20, FlxG.height - 36, FlxG.width - 40, "", 16);
        versionText.setFormat(font, 16, FlxColor.fromString("#7B2CF0"), LEFT);
        add(versionText);

        // Ronda 123: el sonido "mit" acompaña la aparición del logo (antes sonaba al salir de la pantalla).
        var snd = Paths.sound("mit");
        if (snd != null) FlxG.sound.play(snd);
        FlxTween.tween(bg, {alpha: 1}, 0.6, {ease: FlxEase.quadOut});
        if (assembled)
            animateParts(sc);
        else
        {
            FlxTween.tween(logo, {alpha: 1}, 0.7, {ease: FlxEase.quadOut, startDelay: 0.15});
            FlxTween.tween(logo.scale, {x: baseScale, y: baseScale}, 0.9, {ease: FlxEase.backOut, startDelay: 0.15,
                onComplete: function(_) startTyping()});
        }
    }

    /** Crea las partes en su posición final (escala sc). Devuelve false si falta alguna imagen. */
    function buildParts(sc:Float, left:Float, top:Float):Bool
    {
        var graphics = [];
        for (p in PARTS)
        {
            var g = Paths.image('splash/logo_' + p.name);
            if (g == null || g == Paths.getDefaultGraphic())
            {
                trace('[SplashState] falta splash/logo_${p.name}.png; se usa el logo entero');
                return false;
            }
            graphics.push(g);
        }
        for (i in 0...PARTS.length)
        {
            var p = PARTS[i];
            var s = new FlxSprite().loadGraphic(graphics[i]);
            s.antialiasing = true;
            // la pluma crece de izquierda a derecha
            if (p.name == "pen") s.origin.set(0, s.frameHeight / 2);
            // con scale != 1 el dibujo se desplaza origin * (1 - scale): compensar para que la esquina caiga en (x, y) del original
            s.x = left + p.x * sc - s.origin.x * (1 - sc);
            s.y = top + p.y * sc - s.origin.y * (1 - sc);
            s.scale.set(sc, sc);
            s.alpha = 0;
            add(s);
            parts.push(s);
        }
        return true;
    }

    /** Arma el logo: melena (giro), cara, cuernos, letras CHIMERA, pluma y ENGINE. ~2.2 s en total. */
    function animateParts(sc:Float):Void
    {
        for (i in 0...parts.length)
        {
            var s = parts[i];
            var name = PARTS[i].name;
            var fx = s.x, fy = s.y;
            switch (name)
            {
                case "mane":
                    s.scale.set(0.01, 0.01);
                    s.angle = -180;
                    FlxTween.tween(s, {alpha: 1, angle: 0}, 0.8, {ease: FlxEase.backOut, startDelay: 0.1});
                    FlxTween.tween(s.scale, {x: sc, y: sc}, 0.8, {ease: FlxEase.backOut, startDelay: 0.1});
                case "face":
                    s.scale.set(sc * 1.6, sc * 1.6);
                    FlxTween.tween(s, {alpha: 1}, 0.3, {ease: FlxEase.quadOut, startDelay: 0.55});
                    FlxTween.tween(s.scale, {x: sc, y: sc}, 0.45, {ease: FlxEase.backOut, startDelay: 0.55});
                case "hornL" | "hornR":
                    var dir = name == "hornL" ? -1 : 1;
                    s.x = fx + 260 * dir;
                    s.angle = 40 * dir;
                    FlxTween.tween(s, {x: fx, angle: 0, alpha: 1}, 0.55, {ease: FlxEase.backOut, startDelay: 0.8});
                case "pen":
                    s.scale.x = 0.01;
                    FlxTween.tween(s, {alpha: 1}, 0.2, {startDelay: 1.45});
                    FlxTween.tween(s.scale, {x: sc}, 0.5, {ease: FlxEase.quartOut, startDelay: 1.45});
                default:
                    if (i <= LAST_TITLE_PART)
                    {
                        var k = i - FIRST_TITLE_PART;
                        s.y = fy - 180;
                        FlxTween.tween(s, {y: fy, alpha: 1}, 0.45, {ease: FlxEase.backOut, startDelay: 1.0 + k * 0.07});
                    }
                    else
                    {
                        var k = i - FIRST_ENGINE_PART;
                        s.y = fy + 30;
                        FlxTween.tween(s, {y: fy, alpha: 1}, 0.35, {ease: FlxEase.quadOut, startDelay: 1.6 + k * 0.05});
                    }
            }
        }
        new FlxTimer().start(2.25, function(_) startTyping());
        // destello final: el halo sube y vuelve a su pulso
        new FlxTimer().start(2.15, function(_) {
            if (glow == null || leaving) return;
            FlxTween.num(1.0, 0.0, 0.7, {ease: FlxEase.quadOut}, function(v) { glowBase = 0.35 + v * 0.55; });
            for (i in 0...Std.int(particles.length / 3)) respawn(i, true);
        });
    }

    /** Textura circular con caída suave (blanca, se tiñe con color). */
    public static function glowGraphic(size:Int):FlxGraphic
    {
        var key = 'chimeraSplashGlow$size';
        var cached = FlxG.bitmap.get(key);
        if (cached != null) return cached;
        var bmd = new BitmapData(size, size, true, 0);
        var r = size / 2;
        for (y in 0...size)
            for (x in 0...size)
            {
                var dx = (x + 0.5 - r) / r, dy = (y + 0.5 - r) / r;
                var d = Math.sqrt(dx * dx + dy * dy);
                if (d < 1)
                {
                    var a = (1 - d) * (1 - d);
                    bmd.setPixel32(x, y, (Std.int(a * 255) << 24) | 0xFFFFFF);
                }
            }
        return FlxGraphic.fromBitmapData(bmd, false, key);
    }

    function createFx(sc:Float):Void
    {
        glow = new FlxSprite().loadGraphic(glowGraphic(256));
        var gs = (LOGO_W * sc * 0.95) / 256;
        glow.scale.set(gs, gs);
        glow.updateHitbox();
        glow.x = (FlxG.width - glow.width) / 2;
        glow.y = logoCenterY - glow.height / 2;
        glow.color = 0xFF7B2CF0;
        glow.blend = BlendMode.ADD;
        glow.antialiasing = true;
        glow.alpha = 0;
        add(glow);
        FlxTween.num(0, 0.35, 0.8, {startDelay: 0.1, ease: FlxEase.quadOut}, function(v) { glowBase = v; });

        var count = ClientPrefs.lowQuality ? 18 : 46;
        var tex = glowGraphic(32);
        for (i in 0...count)
        {
            var p = new FlxSprite().loadGraphic(tex);
            p.blend = BlendMode.ADD;
            p.antialiasing = true;
            p.alpha = 0;
            add(p);
            particles.push(p);
            pData.push({baseX: 0, speed: 0, amp: 0, freq: 0, phase: 0, life: 0, maxLife: 1, maxAlpha: 0});
            respawn(i, false);
            // arranque escalonado: cada partícula empieza en un punto distinto de su vida
            pData[i].life = FlxG.random.float(0, pData[i].maxLife);
        }
        new FlxTimer().start(0.3, function(_) particlesOn = true);
    }

    function respawn(i:Int, burst:Bool):Void
    {
        var p = particles[i], d = pData[i];
        var size = FlxG.random.float(0.18, burst ? 0.75 : 0.55);
        p.scale.set(size, size);
        p.color = PARTICLE_COLORS[FlxG.random.int(0, PARTICLE_COLORS_LEN - 1)];
        d.baseX = areaLeft + FlxG.random.float(0, areaWidth);
        d.speed = FlxG.random.float(burst ? 90 : 35, burst ? 170 : 95);
        d.amp = FlxG.random.float(6, 22);
        d.freq = FlxG.random.float(0.8, 2.2);
        d.phase = FlxG.random.float(0, Math.PI * 2);
        d.maxLife = FlxG.random.float(2.2, 4.2);
        d.life = 0;
        d.maxAlpha = FlxG.random.float(0.45, 1.0);
        p.y = burst ? logoCenterY + FlxG.random.float(-60, 120) : FlxG.height - FlxG.random.float(0, FlxG.height * 0.35);
    }

    function updateFx(elapsed:Float):Void
    {
        fxTime += elapsed;
        if (glow != null) glow.alpha = glowBase * (0.85 + 0.15 * Math.sin(fxTime * 2.4));
        if (!particlesOn) return;
        for (i in 0...particles.length)
        {
            var p = particles[i], d = pData[i];
            d.life += elapsed;
            if (d.life >= d.maxLife || p.y < -40) { respawn(i, false); continue; }
            p.y -= d.speed * elapsed;
            p.x = d.baseX + Math.sin(fxTime * d.freq + d.phase) * d.amp - p.frameWidth / 2;
            // aparece y se apaga en su vida + titileo
            var k = Math.sin(Math.PI * d.life / d.maxLife);
            p.alpha = d.maxAlpha * k * (0.75 + 0.25 * Math.sin(fxTime * 9 + d.phase));
        }
    }

    function startTyping():Void
    {
        if (leaving) return;
        currentChar = 0;
        var total = fullSub.length + fullCredit.length + fullVersion.length;
        writingTimer = new FlxTimer();
        writingTimer.start(delayBetweenChars, function(timer:FlxTimer)
        {
            if (currentChar < fullSub.length)
                subText.text += fullSub.charAt(currentChar);
            else if (currentChar < fullSub.length + fullCredit.length)
                creditText.text += fullCredit.charAt(currentChar - fullSub.length);
            else if (currentChar < total)
                versionText.text += fullVersion.charAt(currentChar - fullSub.length - fullCredit.length);
            currentChar++;
            if (currentChar >= total)
            {
                timer.cancel();
                new FlxTimer().start(1.6, function(_) leave());
            }
        }, 0);
    }

    function leave():Void
    {
        if (leaving) return;
        leaving = true;
        if (writingTimer != null) writingTimer.cancel();
        CustomFadeTransition.fadeOutIn(0.5, 0.5, 0xFF292337, function() {
            FlxG.switchState(() -> new TitleState());
        });
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        updateFx(elapsed);
        if (!leaving && (FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.SPACE || FlxG.mouse.justPressed))
            leave();
    }

    override public function destroy():Void
    {
        if (writingTimer != null) writingTimer.cancel();
        super.destroy();
    }
}
