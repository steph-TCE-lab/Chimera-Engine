package chimera.states;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.util.FlxSpriteUtil;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.util.FlxTimer;
import lime.system.System;
import chimera.backend.*;
import chimera.ui.CustomFadeTransition;

class TitleState extends FlxState
{
    var bg:FlxSprite;
    var bgOverlay:FlxSprite;
    var leftPanel:FlxSprite;
    var leftLine:FlxSprite;
    var accentBar:FlxSprite;

    var titleText:FlxText;
    var glitchText:FlxText;
    var versionText:FlxText;
    var menuItems:Array<FlxText> = [];
    var menuBgs:Array<FlxSprite> = [];
    var menuIcons:Array<FlxText> = [];
    var menuMarkers:Array<FlxSprite> = [];

    var curSelected:Int = 0;
    // Constante real compartida — usada tanto en el loop de
    // construcción de items como en el cálculo de descY, evitando que
    // ambos vuelvan a desincronizarse (mismo tipo de bug real recién
    // corregido: descText se superponía con el último botón real).
    static inline var ITEM_SPACING:Float = 68;
    static inline var ITEM_H:Float = 68;
    static inline var MENU_TOP:Float = 150;
    var options:Array<String> = ["Historia", "Freeplay", "Opciones", "Mods", "Discord", "YouTube"];
    var icons:Array<String> = ["▶", "♪", "⚙", "◈", "◆", "▷"];
    var descs:Array<String> = [
        "Juega semanas en orden",
        "Elige cualquier canción",
        "Configura el engine",
        "Activa o desactiva mods instalados",
        "Únete al servidor",
        "Visita el canal"
    ];

    var descText:FlxText;
    var modText:FlxText;
    var menuMusicPaused:Bool = false;

    // glitch
    var glitchTimer:Float = 0;
    var titlePulse:Float = 0;
    var liveBg:chimera.ui.LiveBackground;
    var pill:FlxSprite;
    var inputCooldown:Float = 1.5;
    var glitchInterval:Float = 3.5;
    var glitchChars:String = "█▓▒░#@!&%?";
    var originalTitle:String;

    override public function create():Void
    {
        super.create();
        FlxG.autoPause = false;
        ClientPrefs.applyFramerate();
        FlxG.mouse.visible = false;
        WeekData.reloadWeeks();

        #if DISCORD_ALLOWED
        DiscordClient.setDefaultPresence();
        #end

        chimera.backend.ModContext.clear();

        bg = new FlxSprite();
        var bgGraphic = Paths.image("Menu");
        if (bgGraphic != null) {
            bg.loadGraphic(bgGraphic);
            bg.setGraphicSize(FlxG.width, FlxG.height);
            bg.updateHitbox();
        } else {
            bg.makeGraphic(FlxG.width, FlxG.height, FlxColor.fromRGB(20, 20, 35));
        }
        bg.antialiasing = true;
        add(bg);

        bgOverlay = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.fromRGB(0, 0, 0, 120));
        add(bgOverlay);

        // Ronda 89: fondo vivo (nebulosa, grilla, polvo de luz, viñeta)
        liveBg = new chimera.ui.LiveBackground(false);
        add(liveBg);

        leftPanel = new FlxSprite().makeGraphic(480, FlxG.height, FlxColor.fromRGB(8, 8, 15, 210));
        add(leftPanel);

        leftLine = new FlxSprite(480, 0).makeGraphic(3, FlxG.height, FlxColor.fromRGB(180, 80, 255));
        add(leftLine);

        accentBar = new FlxSprite(0, 0).makeGraphic(480, 4, FlxColor.fromRGB(180, 80, 255));
        add(accentBar);

        var fontName:String = Paths.font("vcr.ttf");
        if (fontName == null) fontName = "_sans";

        originalTitle = Main.engineName;

        // Glitch ghost (offset copy for glitch effect)
        glitchText = new FlxText(22, 43, 440, originalTitle, 36);
        glitchText.setFormat(fontName, 36, FlxColor.fromRGB(255, 50, 200), LEFT);
        glitchText.updateHitbox();
        glitchText.alpha = 0;
        add(glitchText);

        titleText = new FlxText(20, 45, 440, originalTitle, 36);
        titleText.setFormat(fontName, 36, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.fromRGB(100, 0, 180));
        titleText.updateHitbox();
        titleText.alpha = 0;
        add(titleText);

        versionText = new FlxText(20, 95, 440, 'v${Main.engineVersion}', 18);
        versionText.setFormat(fontName, 18, FlxColor.fromRGB(160, 100, 220), LEFT);
        versionText.updateHitbox();
        versionText.alpha = 0;
        add(versionText);

        var divider = new FlxSprite(20, 122).makeGraphic(440, 2, FlxColor.fromRGB(80, 40, 120));
        add(divider);

        for (i in 0...options.length)
        {
            // Espaciado real ajustado de 82 a 74px — con 7 opciones
            // reales (tras agregar "Acerca de"), el espaciado anterior
            // dejaba el último item a 716px de los 720px reales de
            // altura de pantalla, prácticamente pegado al borde.
            var yPos = MENU_TOP + i * ITEM_SPACING;

            // Marcador lateral izquierdo (barra de color)
            var marker = new FlxSprite(0, yPos + 10).makeGraphic(5, 54, FlxColor.fromRGB(180, 80, 255));
            marker.alpha = 0;
            menuMarkers.push(marker);
            add(marker);

            var itemBg = new FlxSprite(0, yPos).makeGraphic(480, Std.int(ITEM_H), FlxColor.fromRGB(20, 10, 35, 200));
            itemBg.alpha = 0;
            menuBgs.push(itemBg);
            add(itemBg);

            var iconTxt = new FlxText(18, yPos + 20, 40, icons[i], 30);
            iconTxt.setFormat(fontName, 30, FlxColor.fromRGB(180, 80, 255), LEFT);
            iconTxt.updateHitbox();
            iconTxt.y = yPos + (ITEM_H - iconTxt.height) / 2;
            iconTxt.alpha = 0;
            menuIcons.push(iconTxt);
            add(iconTxt);

            var item = new FlxText(62, yPos + 18, 400, options[i], 36);
            item.setFormat(fontName, 36, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
            item.updateHitbox();
            // CRÍTICO: bug real confirmado ("el texto no está centrado
            // en los rectángulos") — antes usaba un offset fijo real
            // (yPos+18) sin relación a la altura real del texto ni de
            // la caja. Se centra usando la altura REAL del texto (ya
            // calculada por updateHitbox arriba) contra la altura real
            // de la caja (ITEM_H).
            item.y = yPos + (ITEM_H - item.height) / 2;
            item.alpha = 0;
            // Entrada desde la izquierda con delay escalonado
            item.x = -200;
            menuItems.push(item);
            add(item);

            var delay = 0.3 + i * 0.09;
            FlxTween.tween(itemBg, {alpha: 1}, 0.4, {startDelay: delay, ease: FlxEase.quadOut});
            FlxTween.tween(iconTxt, {alpha: 1}, 0.4, {startDelay: delay, ease: FlxEase.quadOut});
            FlxTween.tween(item, {x: 62, alpha: 1}, 0.45, {startDelay: delay, ease: FlxEase.backOut});
        }

        // CRÍTICO: posición real DINÁMICA de descText — bug real
        // confirmado matemáticamente: con un valor fijo (FlxG.height -
        // 90), agregar más opciones al menú (ej. "Acerca de") hacía que
        // el último botón se superpusiera con este texto, tapando
        // visualmente su propia descripción (confirmado real: "YouTube"
        // ocupaba 594-668px, descText fijo en 630px, quedando DENTRO
        // del botón). Se calcula ahora según la cantidad real de
        // opciones y el espaciado real usado en el loop de arriba, con
        // un margen real de 20px de separación — el layout ya no se
        // rompe sin importar cuántas opciones haya.
        pill = chimera.ui.MenuFX.makePill(480, Std.int(ITEM_H));
        pill.alpha = 0;
        pill.y = MENU_TOP;
        add(pill);

        var lastItemBottom = MENU_TOP + (options.length - 1) * ITEM_SPACING + ITEM_H;
        var descY = Math.max(FlxG.height - 90, lastItemBottom + 20);
        descText = new FlxText(20, descY, 440, "", 22);
        descText.setFormat(fontName, 22, FlxColor.fromRGB(200, 160, 255), LEFT);
        descText.updateHitbox();
        add(descText);

        modText = new FlxText(20, FlxG.height - 55, 440, "", 18);
        modText.setFormat(fontName, 18, FlxColor.fromRGB(130, 100, 180), LEFT);
        modText.updateHitbox();
        add(modText);

        var modsList = Mods.getModsList();
        modText.text = modsList.length > 0 ? '${modsList.length} mod(s) activo(s)' : "Sin mods";

        // Ícono real independiente de "Acerca de" — pedido explícito,
        // separado de la lista principal de botones (esquina inferior
        // derecha). Se activa con F1 (tecla dedicada).
        // CRÍTICO: corregido tras feedback visual real del usuario — el
        // carácter "ⓘ" no renderizaba en la fuente pixel-art real
        // (vcr.ttf probablemente no tiene ese glyph unicode, mostrando
        // un cuadrado vacío), y el color se perdía contra el fondo de
        // la caja (tonos demasiado similares). Se usa "i" simple
        // (glyph básico presente en cualquier fuente real), con mucho
        // más contraste de color real y tamaño más grande, y el texto
        // de ayuda subido/agrandado para que sea legible.
        var iconSize = 56;
        var aboutIconBg = new FlxSprite(FlxG.width - 70, FlxG.height - 110);
        // CRÍTICO: pedido explícito — ícono redondo, no cuadrado.
        // Confirmado con documentación oficial de Flixel (cheat sheet):
        // fondo real TRANSPARENTE con Unique=true (4to parámetro real,
        // evita que el caché de gráficos confunda este sprite con otro
        // makeGraphic del mismo tamaño), y FlxSpriteUtil.drawCircle
        // real dibuja el círculo encima.
        aboutIconBg.makeGraphic(iconSize, iconSize, FlxColor.TRANSPARENT, true);
        FlxSpriteUtil.drawCircle(aboutIconBg, iconSize / 2, iconSize / 2, iconSize / 2, FlxColor.fromRGB(60, 30, 90, 230));
        add(aboutIconBg);
        var aboutIcon = new FlxText(FlxG.width - 70, FlxG.height - 106, 56, "i", 36);
        aboutIcon.setFormat(fontName, 36, FlxColor.WHITE, CENTER);
        add(aboutIcon);
        var aboutHint = new FlxText(FlxG.width - 220, FlxG.height - 46, 200, "F1: Acerca de", 16);
        aboutHint.setFormat(fontName, 16, FlxColor.fromRGB(220, 190, 255), RIGHT);
        add(aboutHint);

        // Entrada del título con efecto slide+fade
        titleText.y = 65;
        FlxTween.tween(titleText, {alpha: 1, y: 40}, 0.7, {ease: FlxEase.backOut, startDelay: 0.1});
        FlxTween.tween(versionText, {alpha: 1}, 0.5, {startDelay: 0.5});

        new FlxTimer().start(0.3 + options.length * 0.09 + 0.5, function(_) { changeSelection(0); });
        curSelected = 0;
        descText.text = descs[0];

        if (FlxG.bitmap != null) FlxG.bitmap.clearUnused();

        if (FreeplayState.previewMusicRef != null && FreeplayState.previewMusicRef.playing)
        {
            if (AudioManager.isMusicPlaying()) { AudioManager.pauseMusic(); menuMusicPaused = true; }
        }
        else
        {
            AudioManager.stopMusic();
            AudioManager.playMusic("music/menu", 0.7, true);
            menuMusicPaused = false;
        }
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        // Ícono real independiente "Acerca de" — pedido explícito,
        // fuera de la lista principal de opciones.
        if (FlxG.keys.justPressed.F1)
        {
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                FlxG.switchState(() -> new chimera.states.AboutState());
            });
            return;
        }

        // CRÍTICO: bug real confirmado visualmente por el usuario — el
        // fondo se rotaba indefinidamente cada frame sin ningún límite
        // (bg.angle += elapsed * 0.15 real, sin reset ni tope), dejando
        // el fondo en cualquier ángulo aleatorio con el tiempo (visto
        // en captura real: fondo notoriamente torcido). Se quita el
        // incremento continuo — el fondo ahora se mantiene recto.
        // bg.angle += elapsed * 0.15;

        // Ronda 89: píldora que se desliza al ítem elegido y título que "respira"
        if (pill != null && menuBgs.length > curSelected)
        {
            var target = menuBgs[curSelected];
            pill.y = chimera.ui.UITheme.damp(pill.y, target.y, 18, elapsed);
            pill.alpha = chimera.ui.UITheme.damp(pill.alpha, 1, 8, elapsed);
        }
        if (chimera.ui.UITheme.effects > 0)
        {
            var breathe = 1 + 0.02 * (Math.sin(titlePulse * 1.2) + 1) * 0.5;
            titleText.scale.set(breathe, breathe);
        }

        // Pulso de color "baddie" (rosa <-> violeta <-> rojo) cuando no está glitcheando
        titlePulse += elapsed * 1.6;
        var pulseT = (Math.sin(titlePulse) + 1) * 0.5;
        var baddieColor = FlxColor.interpolate(
            FlxColor.fromRGB(255, 20, 147),
            FlxColor.fromRGB(180, 40, 255),
            pulseT
        );
        titleText.color = baddieColor;
        titleText.borderColor = FlxColor.fromRGB(60, 0, 40);

        // Efecto glitch en el título
        glitchTimer += elapsed;
        if (glitchTimer >= glitchInterval)
        {
            glitchTimer = 0;
            glitchInterval = FlxG.random.float(2.5, 5.0);
            doGlitch();
        }

        if (inputCooldown > 0) { inputCooldown -= elapsed; return; }

        if (FlxG.keys.justPressed.UP || FlxG.keys.justPressed.W) changeSelection(-1);
        if (FlxG.keys.justPressed.DOWN || FlxG.keys.justPressed.S) changeSelection(1);
        if (FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.SPACE) selectOption();
        if (FlxG.keys.justPressed.F11) ClientPrefs.toggleFullscreen();
        if (FlxG.keys.justPressed.DELETE)
        {
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                FlxG.switchState(() -> new chimera.states.editors.EditorsMenuState());
            });
        }
    }

    // ───── Efecto glitch ─────
    var glitchTimers:Array<FlxTimer> = [];

    function doGlitch():Void
    {
        for (t in glitchTimers) { if (t != null) t.cancel(); }
        glitchTimers = [];

        var title = originalTitle;
        var frames = FlxG.random.int(4, 7);
        var frameDelay = 0.06;
        for (f in 0...frames)
        {
            var delay = f * frameDelay;
            var t = new FlxTimer();
            glitchTimers.push(t);
            t.start(delay, function(_)
            {
                var scrambled = "";
                for (ci in 0...title.length)
                {
                    if (FlxG.random.bool(35))
                        scrambled += glitchChars.charAt(FlxG.random.int(0, glitchChars.length - 1));
                    else
                        scrambled += title.charAt(ci);
                }
                titleText.text = scrambled;
                titleText.updateHitbox();
                glitchText.text = scrambled;
                glitchText.updateHitbox();
                glitchText.x = 20 + FlxG.random.float(-6, 6);
                glitchText.y = 40 + FlxG.random.float(-3, 3);
                glitchText.alpha = FlxG.random.float(0.15, 0.5);
                glitchText.color = FlxG.random.getObject([
                    FlxColor.fromRGB(255, 0, 150),
                    FlxColor.fromRGB(0, 255, 255),
                    FlxColor.fromRGB(255, 255, 0)
                ]);
            });
        }
        var restoreT = new FlxTimer();
        glitchTimers.push(restoreT);
        restoreT.start(frames * frameDelay + 0.05, function(_)
        {
            titleText.text = originalTitle;
            titleText.updateHitbox();
            glitchText.alpha = 0;
        });
    }

    // ───── Selección con animaciones ─────
    function changeSelection(change:Int):Void
    {
        curSelected = (curSelected + change + options.length) % options.length;

        for (i in 0...menuItems.length)
        {
            var sel = i == curSelected;
            var item = menuItems[i];
            var bg2 = menuBgs[i];
            var icon = menuIcons[i];
            var marker = menuMarkers[i];

            FlxTween.cancelTweensOf(item);
            FlxTween.cancelTweensOf(item.scale);
            FlxTween.cancelTweensOf(bg2);
            FlxTween.cancelTweensOf(icon);
            FlxTween.cancelTweensOf(marker);

            if (sel)
            {
                bg2.color = FlxColor.fromRGB(80, 20, 130);
                FlxTween.tween(bg2, {alpha: 1}, 0.12, {ease: FlxEase.quadOut});
                item.color = FlxColor.fromRGB(255, 200, 255);
                // Scale bump
                item.scale.set(1.0, 1.0);
                FlxTween.tween(item.scale, {x: 1.08, y: 1.08}, 0.12, {ease: FlxEase.backOut,
                    onComplete: function(_) { FlxTween.tween(item.scale, {x: 1.0, y: 1.0}, 0.1); }});
                FlxTween.tween(item, {alpha: 1}, 0.1);
                icon.color = FlxColor.fromRGB(255, 255, 100);
                FlxTween.tween(icon, {alpha: 1}, 0.1);
                // Marcador slide in
                marker.x = -5;
                FlxTween.tween(marker, {x: 0, alpha: 1}, 0.15, {ease: FlxEase.expoOut});
            }
            else
            {
                bg2.color = FlxColor.fromRGB(20, 10, 35);
                FlxTween.tween(bg2, {alpha: 0.6}, 0.12, {ease: FlxEase.quadOut});
                item.color = FlxColor.WHITE;
                item.scale.set(1.0, 1.0);
                FlxTween.tween(item, {alpha: 0.55}, 0.12);
                icon.color = FlxColor.fromRGB(180, 80, 255);
                FlxTween.tween(icon, {alpha: 0.55}, 0.12);
                FlxTween.tween(marker, {alpha: 0}, 0.1);
            }
        }

        // Descripción con fade
        FlxTween.cancelTweensOf(descText);
        FlxTween.tween(descText, {alpha: 0}, 0.07, {onComplete: function(_) {
            descText.text = descs[curSelected];
            FlxTween.tween(descText, {alpha: 1}, 0.15);
        }});
    }

    function selectOption():Void
    {
        // Animación de "press" antes de cambiar de estado
        var item = menuItems[curSelected];
        if (pill != null) { chimera.ui.MenuFX.flash(this, pill); chimera.ui.MenuFX.ring(this, 240, pill.y + pill.height / 2); }
        FlxTween.cancelTweensOf(item.scale);
        FlxTween.tween(item.scale, {x: 0.92, y: 0.92}, 0.06, {ease: FlxEase.quadIn,
            onComplete: function(_) {
                switch (curSelected)
                {
                    case 0: CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() { FlxG.switchState(() -> new StoryMenuState()); });
                    case 1: CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() { FlxG.switchState(() -> new FreeplayState()); });
                    case 2: CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() { FlxG.switchState(() -> new OptionsState()); });
                    case 3: CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() { FlxG.switchState(() -> new chimera.states.ModsMenuState()); });
                    case 4: System.openURL("https://discord.gg/cavk5AFwfF");
                    case 5: System.openURL("https://youtube.com/@m28king");
                }
            }
        });
    }

    override public function destroy():Void
    {
        if (FreeplayState.previewMusicRef != null)
        {
            FreeplayState.previewMusicRef.stop();
            FreeplayState.previewMusicRef.destroy();
            FreeplayState.previewMusicRef = null;
        }
        if (!menuMusicPaused) AudioManager.stopMusic();
        for (item in menuItems) FlxTween.cancelTweensOf(item);
        for (bg2 in menuBgs) FlxTween.cancelTweensOf(bg2);
        if (FlxG.bitmap != null) FlxG.bitmap.clearUnused();
        super.destroy();
    }
}
