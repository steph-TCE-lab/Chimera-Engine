package chimera.substates;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxSubState;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.input.keyboard.FlxKey;
import openfl.filters.BlurFilter;
import chimera.backend.Paths;
import chimera.backend.ClientPrefs;

/**
 * Substate dedicada para configurar las teclas de Multikey (5K-9K).
 * Cada keyCount tiene su propio layout completo, independiente de los
 * demás — el chart activa automáticamente el set correcto según su
 * cantidad real de columnas (PlayState.getNoteBind), esta pantalla solo
 * permite editar cada set por separado con una vista clara tipo "mapa de
 * teclas" en vez de una lista plana de opciones.
 */
class MultikeyBindsSubState extends FlxSubState
{
    static inline var PANEL_W:Int = 620;
    static inline var ACCENT:Int = 0xFFB432FF;
    static inline var BG_PANEL:Int = 0xFF15101F;

    var keyCounts:Array<Int> = [5, 6, 7, 8, 9];
    var curTab:Int = 0;

    var tabBgs:Array<FlxSprite> = [];
    var tabTxts:Array<FlxText> = [];
    var colRows:Array<FlxSprite> = [];
    var colLabels:Array<FlxText> = [];
    var colKeys:Array<FlxText> = [];
    var curCol:Int = 0;

    var hintText:FlxText;
    var titleText:FlxText;

    var capturingKey:Bool = false;
    var captureStep:Int = 0;
    var captureFirst:FlxKey = NONE;

    var panelX:Float;
    var panelY:Float;

    // Cámara propia para todo el contenido de esta substate — así el blur
    // de fondo (aplicado solo a las cámaras que ya existían antes de abrir
    // la substate) nunca afecta al panel/texto de esta pantalla.
    var camUI:flixel.FlxCamera;
    var blurredCameras:Array<flixel.FlxCamera> = [];

    override public function create():Void
    {
        super.create();

        // Capturar las cámaras existentes ANTES de agregar la propia, para
        // aplicarles el blur solo a ellas (el fondo real: PlayState u
        // OptionsState detrás), nunca a esta substate.
        blurredCameras = FlxG.cameras.list.copy();
        applyBackgroundBlur();

        camUI = new flixel.FlxCamera();
        camUI.bgColor.alpha = 0;
        FlxG.cameras.add(camUI, false);
        this.cameras = [camUI];

        var overlay = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
        overlay.alpha = 0;
        add(overlay);
        FlxTween.tween(overlay, {alpha: 0.7}, 0.25);

        var panelH = 460;
        panelX = (FlxG.width - PANEL_W) / 2;
        panelY = (FlxG.height - panelH) / 2;

        var panel = new FlxSprite(panelX, panelY).makeGraphic(PANEL_W, panelH, BG_PANEL);
        panel.alpha = 0;
        add(panel);
        FlxTween.tween(panel, {alpha: 0.97}, 0.25);

        var topLine = new FlxSprite(panelX, panelY).makeGraphic(PANEL_W, 3, ACCENT);
        topLine.alpha = 0;
        add(topLine);
        FlxTween.tween(topLine, {alpha: 1}, 0.25);

        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        titleText = new FlxText(panelX, panelY + 14, PANEL_W, "TECLAS MULTIKEY", 28);
        titleText.setFormat(font, 28, FlxColor.WHITE, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.fromRGB(80, 0, 150));
        add(titleText);

        // Tabs de keyCount
        var tabY = panelY + 56;
        var tabW = Std.int(PANEL_W / keyCounts.length);
        for (i in 0...keyCounts.length)
        {
            var tx = panelX + i * tabW;
            var tbg = new FlxSprite(tx, tabY).makeGraphic(tabW - 2, 40, FlxColor.fromRGB(30, 20, 45));
            add(tbg);
            tabBgs.push(tbg);

            var ttxt = new FlxText(tx, tabY + 8, tabW - 2, '${keyCounts[i]}K', 22);
            ttxt.setFormat(font, 22, FlxColor.WHITE, FlxTextAlign.CENTER);
            add(ttxt);
            tabTxts.push(ttxt);
        }

        // Filas de columnas (máximo 9, se ocultan las que no aplican al tab actual)
        var rowsY = tabY + 56;
        var rowH = 32;
        for (i in 0...9)
        {
            var ry = rowsY + i * rowH;
            var rowBg = new FlxSprite(panelX + 20, ry).makeGraphic(PANEL_W - 40, rowH - 4, FlxColor.fromRGB(25, 16, 38));
            add(rowBg);
            colRows.push(rowBg);

            var lbl = new FlxText(panelX + 30, ry + 4, 200, 'Columna ${i + 1}', 18);
            lbl.setFormat(font, 18, FlxColor.WHITE, FlxTextAlign.LEFT);
            add(lbl);
            colLabels.push(lbl);

            var keyTxt = new FlxText(panelX + PANEL_W - 240, ry + 4, 210, "---", 18);
            keyTxt.setFormat(font, 18, FlxColor.fromRGB(255, 215, 80), FlxTextAlign.RIGHT);
            add(keyTxt);
            colKeys.push(keyTxt);
        }

        hintText = new FlxText(panelX, panelY + panelH - 60, PANEL_W,
            "TAB: cambiar Keycount   ↑↓: seleccionar columna   ENTER: reasignar\nR: resetear keycount actual   ESC: volver", 16);
        hintText.setFormat(font, 16, FlxColor.fromRGB(180, 150, 220), FlxTextAlign.CENTER);
        add(hintText);

        refreshTabs();
        refreshRows();
    }

    function applyBackgroundBlur():Void
    {
        var blur = new BlurFilter(5, 5, 1);
        for (cam in blurredCameras)
        {
            try { cam.filters = (cam.filters != null ? cam.filters.copy() : []).concat([blur]); }
            catch (e:Dynamic) {}
        }
    }

    function removeBackgroundBlur():Void
    {
        for (cam in blurredCameras)
        {
            try { cam.filters = []; } catch (e:Dynamic) {}
        }
    }

    function currentKeyCount():Int return keyCounts[curTab];

    function refreshTabs():Void
    {
        for (i in 0...keyCounts.length)
        {
            var sel = i == curTab;
            tabBgs[i].color = sel ? ACCENT : FlxColor.fromRGB(30, 20, 45);
            tabTxts[i].color = sel ? FlxColor.WHITE : FlxColor.fromRGB(160, 140, 190);
        }
    }

    function refreshRows():Void
    {
        var kc = currentKeyCount();
        for (i in 0...9)
        {
            var active = i < kc;
            colRows[i].visible = active;
            colLabels[i].visible = active;
            colKeys[i].visible = active;
            if (!active) continue;

            var sel = i == curCol;
            colRows[i].color = sel ? FlxColor.fromRGB(90, 30, 140) : FlxColor.fromRGB(25, 16, 38);
            colLabels[i].color = sel ? FlxColor.fromRGB(255, 220, 255) : FlxColor.WHITE;
            colKeys[i].text = getKeyName(kc, i);
        }
        if (curCol >= kc) curCol = kc - 1;
    }

    function getKeyName(kc:Int, col:Int):String
    {
        var binds = ClientPrefs.getMultikeyBind(kc, col);
        if (binds == null || binds.length == 0) return "---";
        var names:Array<String> = [];
        for (k in binds) if (k != FlxKey.NONE) names.push(k.toString());
        return names.length > 0 ? names.join(" / ") : "---";
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        if (capturingKey) { handleCapture(); return; }

        if (FlxG.keys.justPressed.ESCAPE)
        {
            ClientPrefs.saveSettings();
            close();
            return;
        }

        if (FlxG.keys.justPressed.TAB)
        {
            var dir = FlxG.keys.pressed.SHIFT ? -1 : 1;
            curTab = (curTab + dir + keyCounts.length) % keyCounts.length;
            curCol = 0;
            refreshTabs();
            refreshRows();
            return;
        }

        var kc = currentKeyCount();

        if (FlxG.keys.justPressed.UP)   { curCol = (curCol - 1 + kc) % kc; refreshRows(); }
        if (FlxG.keys.justPressed.DOWN) { curCol = (curCol + 1) % kc; refreshRows(); }

        if (FlxG.keys.justPressed.ENTER)
        {
            capturingKey = true;
            captureStep = 0;
            captureFirst = NONE;
            hintText.text = 'Presiona la 1ª tecla para Columna ${curCol + 1} (${kc}K)\nESC = cancelar';
        }

        if (FlxG.keys.justPressed.R)
        {
            ClientPrefs.resetMultikeyBinds(kc);
            refreshRows();
        }
    }

    function handleCapture():Void
    {
        if (FlxG.keys.justPressed.ESCAPE)
        {
            capturingKey = false;
            restoreHint();
            return;
        }

        var code = FlxG.keys.firstJustPressed();
        if (code == -1) return;

        var key:FlxKey = cast code;
        if (captureStep == 0)
        {
            captureFirst = key;
            captureStep = 1;
            hintText.text = 'Primera: ${key.toString()}\nPresiona 2ª tecla o ENTER para confirmar\nESC = cancelar';
        }
        else
        {
            var second:FlxKey = (key == FlxKey.ENTER) ? NONE : key;
            var binds:Array<FlxKey> = second == NONE ? [captureFirst] : [captureFirst, second];
            ClientPrefs.setMultikeyBind(currentKeyCount(), curCol, binds);
            ClientPrefs.saveSettings();
            capturingKey = false;
            restoreHint();
            refreshRows();
        }
    }

    function restoreHint():Void
    {
        hintText.text = "TAB: cambiar Keycount   ↑↓: seleccionar columna   ENTER: reasignar\nR: resetear keycount actual   ESC: volver";
    }

    override public function destroy():Void
    {
        removeBackgroundBlur();
        if (camUI != null)
        {
            FlxG.cameras.remove(camUI);
            camUI = null;
        }
        super.destroy();
    }
}
