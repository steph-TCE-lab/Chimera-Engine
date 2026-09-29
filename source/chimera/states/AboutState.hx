package chimera.states;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import chimera.backend.Paths;
import chimera.backend.Highscore;
import chimera.ui.CustomFadeTransition;

/**
 * Pantalla real "Acerca de" — pedido documentado en pendientes
 * ("Pantalla de créditos 'Acerca de'"). Muestra información real del
 * motor (nombre, versión, tecnologías) y las estadísticas globales
 * reales acumuladas del jugador (sistema implementado en Highscore.hx
 * en esta misma sesión), dándole al jugador una vista real de su
 * progreso histórico total, no solo por canción.
 */
class AboutState extends FlxState
{
    override public function create():Void
    {
        super.create();
        FlxG.mouse.visible = true;

        var bg = new FlxSprite(0, 0);
        var graphic = Paths.image("MenuMS");
        var isRealImage = graphic != null && graphic.bitmap != null &&
            !(graphic.bitmap.width == 100 && graphic.bitmap.height == 100);
        if (graphic != null && isRealImage)
        {
            bg.loadGraphic(graphic);
            bg.scale.set(FlxG.width / bg.width, FlxG.height / bg.height);
            bg.updateHitbox();
            bg.antialiasing = true;
        }
        else bg.makeGraphic(FlxG.width, FlxG.height, FlxColor.fromRGB(25, 15, 40));
        bg.alpha = 0.4;
        add(bg);

        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        var title = new FlxText(0, 40, FlxG.width, Main.engineName, 48);
        title.setFormat(font, 48, FlxColor.fromRGB(200, 140, 255), FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        add(title);

        var version = new FlxText(0, 95, FlxG.width, 'v${Main.engineVersion}', 22);
        version.setFormat(font, 22, FlxColor.WHITE, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        add(version);

        // ── Columna izquierda real: sobre el motor ──
        var aboutLines = [
            "── SOBRE EL MOTOR ──",
            "",
            "Motor de Friday Night Funkin' construido para",
            "correr mods de cualquier origen, sin importar",
            "para qué engine fueron hechos originalmente.",
            "",
            "Compatibilidad real:",
            "  · Psych Engine (0.6.x / 0.7.x / 1.0.x)",
            "  · Scripts Lua y HScript",
            "  · Note types y eventos custom",
            "  · Shaders (.frag) por cámara y sprite",
            "  · Multikey real 1K-9K",
            "  · Song Variations (V-Slice)",
            "",
            "Construido con:",
            "  Haxe · HaxeFlixel · OpenFL · Lime",
            "  LuaJIT (linc_luajit) · hxCodec · FlxAnimate",
        ];
        var aboutText = new FlxText(60, 150, Std.int(FlxG.width / 2 - 90), aboutLines.join("\n"), 16);
        aboutText.setFormat(font, 16, FlxColor.WHITE, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        add(aboutText);

        // ── Columna derecha real: estadísticas globales ──
        var stats = Highscore.getStats();
        var accuracy = Highscore.getGlobalAccuracy();
        var hours = Math.floor(stats.totalPlayTimeMs / 3600000);
        var minutes = Math.floor((stats.totalPlayTimeMs % 3600000) / 60000);

        var statLines = [
            "── TUS ESTADÍSTICAS ──",
            "",
            'Canciones jugadas:     ${stats.songsPlayed}',
            'Canciones completadas: ${stats.songsCleared}',
            "",
            'Notas acertadas:  ${stats.totalNotesHit}',
            'Notas falladas:   ${stats.totalMisses}',
            'Precisión global: ${Math.round(accuracy * 100) / 100}%',
            "",
            'Mejor combo:      ${stats.bestCombo}',
            'Puntaje total:    ${stats.totalScore}',
            'Game overs:       ${stats.gameOvers}',
            "",
            'Tiempo jugado:    ${hours}h ${minutes}m',
        ];
        var statsText = new FlxText(Std.int(FlxG.width / 2 + 30), 150, Std.int(FlxG.width / 2 - 90), statLines.join("\n"), 16);
        statsText.setFormat(font, 16, FlxColor.fromRGB(255, 220, 150), FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        add(statsText);

        var hint = new FlxText(0, FlxG.height - 50, FlxG.width, "ESC : Volver al menú", 18);
        hint.setFormat(font, 18, FlxColor.fromRGB(180, 180, 200), FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        add(hint);
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.BACKSPACE)
        {
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                FlxG.switchState(() -> new TitleState());
            });
        }
    }
}
