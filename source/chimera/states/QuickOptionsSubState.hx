package chimera.states;

import flixel.FlxG;
import flixel.FlxSubState;
import flixel.FlxSprite;
import flixel.FlxCamera;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import chimera.backend.Paths;
import chimera.backend.ClientPrefs;
import chimera.states.editors.EditorTheme;
import chimera.ui.PsychUISlider;

/**
 * Sub-state real de ajustes rápidos — pedido explícito del usuario,
 * accesible desde Freeplay y Story Mode. Reescrita completa (segunda
 * versión) con más detalle visual — pedido explícito: "las opciones
 * salen muy pequenas y hay que colocarles colores para saber si estan
 * activas o no". En vez de PsychUICheckBox (componente compartido muy
 * chico, sin color de estado propio), se implementan toggles reales
 * personalizados: fondo verde brillante cuando está activo, gris
 * oscuro cuando no, con texto "ACTIVADO"/"DESACTIVADO" explícito
 * además del color.
 */
class QuickOptionsSubState extends FlxSubState
{
    var camOptions:FlxCamera;
    var font:String;
    var mouseWasVisible:Bool;

    var practiceOn:Bool;
    var botplayOn:Bool;

    var practiceToggleBg:FlxSprite;
    var practiceToggleText:FlxText;
    var botplayToggleBg:FlxSprite;
    var botplayToggleText:FlxText;

    static inline var COL_ON:Int  = 0xFF3DDB6E;
    static inline var COL_OFF:Int = 0xFF4A4A55;

    override public function create():Void
    {
        super.create();

        // CRÍTICO: pedido explícito del usuario — la sub-state activa
        // el mouse al aparecer y lo restaura (a su estado previo real,
        // no siempre a "oculto") al salir, en vez de modificar los
        // menús que la abren.
        mouseWasVisible = FlxG.mouse.visible;
        FlxG.mouse.visible = true;

        practiceOn = ClientPrefs.practiceModeSaved;
        botplayOn  = ClientPrefs.botplaySaved;

        camOptions = new FlxCamera();
        camOptions.bgColor.alpha = 0;
        FlxG.cameras.add(camOptions, false);
        // Ronda 89: el panel sube con resorte y aparece con fade (el menú sigue vivo detrás)
        if (chimera.ui.UITheme.effects > 0)
        {
            camOptions.y = 60;
            camOptions.alpha = 0;
            FlxTween.tween(camOptions, {y: 0}, chimera.ui.UITheme.T_SPRING, {ease: chimera.ui.UITheme.E_SPRING});
            FlxTween.tween(camOptions, {alpha: 1}, chimera.ui.UITheme.T_FAST, {ease: chimera.ui.UITheme.E_FAST});
        }

        font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        var overlay = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.fromRGB(0, 0, 0, 190));
        overlay.cameras = [camOptions];
        add(overlay);

        var panelW = 620;
        var panelH = 460;
        var panelX = Std.int((FlxG.width - panelW) / 2);
        var panelY = Std.int((FlxG.height - panelH) / 2);

        var panelBg = new FlxSprite(panelX, panelY).makeGraphic(panelW, panelH, EditorTheme.COL_PANEL);
        panelBg.cameras = [camOptions];
        add(panelBg);
        var edge = new FlxSprite(panelX, panelY).makeGraphic(panelW, 6, EditorTheme.COL_PANEL_EDGE);
        edge.cameras = [camOptions];
        add(edge);

        var title = new FlxText(panelX, panelY + 20, panelW, "AJUSTES RAPIDOS", 32);
        title.setFormat(font, 32, EditorTheme.COL_TEXT, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        title.cameras = [camOptions];
        add(title);

        var subtitle = new FlxText(panelX, panelY + 62, panelW, "Se aplican a la proxima cancion que inicies", 15);
        subtitle.setFormat(font, 15, EditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
        subtitle.cameras = [camOptions];
        add(subtitle);

        var rowY = panelY + 110;

        var practiceLabel = new FlxText(panelX + 40, rowY, 300, "Modo Practica", 22);
        practiceLabel.setFormat(font, 22, EditorTheme.COL_TEXT, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        practiceLabel.cameras = [camOptions];
        add(practiceLabel);

        var practiceDesc = new FlxText(panelX + 40, rowY + 30, 300, "Sin Game Over aunque falles todo", 14);
        practiceDesc.setFormat(font, 14, EditorTheme.COL_TEXT_DIM, FlxTextAlign.LEFT);
        practiceDesc.cameras = [camOptions];
        add(practiceDesc);

        var toggleW = 200, toggleH = 56;
        var toggleX = panelX + panelW - toggleW - 40;

        practiceToggleBg = new FlxSprite(toggleX, rowY - 6).makeGraphic(toggleW, toggleH, COL_OFF);
        practiceToggleBg.cameras = [camOptions];
        add(practiceToggleBg);

        practiceToggleText = new FlxText(toggleX, rowY - 6 + (toggleH - 22) / 2, toggleW, "", 22);
        practiceToggleText.setFormat(font, 22, FlxColor.BLACK, FlxTextAlign.CENTER);
        practiceToggleText.cameras = [camOptions];
        add(practiceToggleText);

        rowY += 100;
        var botplayLabel = new FlxText(panelX + 40, rowY, 300, "Botplay", 22);
        botplayLabel.setFormat(font, 22, EditorTheme.COL_TEXT, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        botplayLabel.cameras = [camOptions];
        add(botplayLabel);

        var botplayDesc = new FlxText(panelX + 40, rowY + 30, 300, "El juego toca las notas solo", 14);
        botplayDesc.setFormat(font, 14, EditorTheme.COL_TEXT_DIM, FlxTextAlign.LEFT);
        botplayDesc.cameras = [camOptions];
        add(botplayDesc);

        botplayToggleBg = new FlxSprite(toggleX, rowY - 6).makeGraphic(toggleW, toggleH, COL_OFF);
        botplayToggleBg.cameras = [camOptions];
        add(botplayToggleBg);

        botplayToggleText = new FlxText(toggleX, rowY - 6 + (toggleH - 22) / 2, toggleW, "", 22);
        botplayToggleText.setFormat(font, 22, FlxColor.BLACK, FlxTextAlign.CENTER);
        botplayToggleText.cameras = [camOptions];
        add(botplayToggleText);

        rowY += 100;
        var scrollLabel = new FlxText(panelX + 40, rowY, 400, "Velocidad de Scroll", 22);
        scrollLabel.setFormat(font, 22, EditorTheme.COL_TEXT, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        scrollLabel.cameras = [camOptions];
        add(scrollLabel);

        var currentScrollSpeed:Float = ClientPrefs.getGameplaySetting("scrollspeed", 1.0);

        var scrollValueText = new FlxText(panelX + panelW - 130, rowY, 90, "", 24);
        scrollValueText.setFormat(font, 24, EditorTheme.COL_ACCENT, FlxTextAlign.RIGHT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        scrollValueText.cameras = [camOptions];
        add(scrollValueText);
        scrollValueText.text = Std.string(Math.round(currentScrollSpeed * 100) / 100) + "x";

        var scrollSlider = new PsychUISlider(panelX + 40, rowY + 36, function(value:Float) {
            ClientPrefs.setGameplaySetting("scrollspeed", value);
            scrollValueText.text = Std.string(Math.round(value * 100) / 100) + "x";
        }, currentScrollSpeed, 0.5, 3.0, panelW - 80);
        scrollSlider.cameras = [camOptions];
        add(scrollSlider);

        var hintBg = new FlxSprite(panelX, panelY + panelH - 50).makeGraphic(panelW, 50, FlxColor.fromRGB(15, 12, 22, 220));
        hintBg.cameras = [camOptions];
        add(hintBg);
        var hint = new FlxText(panelX, panelY + panelH - 40, panelW, "CLICK: alternar toggle   |   ESC / TAB: Guardar y cerrar", 15);
        hint.setFormat(font, 15, EditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
        hint.cameras = [camOptions];
        add(hint);

        refreshToggleVisuals();
    }

    function refreshToggleVisuals():Void
    {
        practiceToggleBg.makeGraphic(Std.int(practiceToggleBg.width), Std.int(practiceToggleBg.height), practiceOn ? COL_ON : COL_OFF);
        practiceToggleText.text = practiceOn ? "ACTIVADO" : "DESACTIVADO";
        practiceToggleText.color = practiceOn ? FlxColor.BLACK : FlxColor.WHITE;

        botplayToggleBg.makeGraphic(Std.int(botplayToggleBg.width), Std.int(botplayToggleBg.height), botplayOn ? COL_ON : COL_OFF);
        botplayToggleText.text = botplayOn ? "ACTIVADO" : "DESACTIVADO";
        botplayToggleText.color = botplayOn ? FlxColor.BLACK : FlxColor.WHITE;
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        if (FlxG.mouse.justPressed)
        {
            if (FlxG.mouse.overlaps(practiceToggleBg, camOptions))
            {
                practiceOn = !practiceOn;
                refreshToggleVisuals();
            }
            else if (FlxG.mouse.overlaps(botplayToggleBg, camOptions))
            {
                botplayOn = !botplayOn;
                refreshToggleVisuals();
            }
        }

        if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.TAB)
        {
            ClientPrefs.practiceModeSaved = practiceOn;
            ClientPrefs.botplaySaved = botplayOn;
            ClientPrefs.saveSettings();
            close();
        }
    }

    override public function destroy():Void
    {
        FlxG.mouse.visible = mouseWasVisible;
        if (camOptions != null) FlxG.cameras.remove(camOptions);
        super.destroy();
    }
}
