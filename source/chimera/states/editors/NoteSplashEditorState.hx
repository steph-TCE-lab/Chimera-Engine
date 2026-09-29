package chimera.states.editors;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSprite;
import flixel.FlxCamera;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import haxe.Json;
import sys.FileSystem;
import sys.io.File;
import chimera.backend.Paths;
import chimera.backend.Mods;
import chimera.objects.NoteSplash;
import chimera.objects.NoteSplash.NoteSplashConfig;
import chimera.ui.PsychUIBox;
import chimera.ui.PsychUITab;
import chimera.ui.PsychUIButton;
import chimera.ui.PsychUIInputText;
import chimera.ui.PsychUINumericStepper;
import chimera.ui.PsychUIEventHandler;
import chimera.states.editors.EditorsMenuState;
import chimera.ui.CustomFadeTransition;
using StringTools;

/**
 * ════════════════════════════════════════════════════════════════════
 *  EDITOR DE NOTE SPLASH — MIGRADO A PsychUIBox
 * ════════════════════════════════════════════════════════════════════
 *
 * IMPORTANTE — hay 2 sistemas de splash distintos, y este editor los
 * separa en 2 pestañas reales de PsychUIBox:
 *
 *  "Simple" (real del gameplay): PlayState carga la imagen "note" (o
 *  "NOTE_assets") y la rota/escala según la columna — sin atlas.
 *
 *  "Atlas Sparrow" (custom, chimera.objects.NoteSplash): animación real y
 *  tinte RGB por columna, detectado automáticamente en assets/mods.
 */
class NoteSplashEditorState extends FlxState implements PsychUIEvent
{
    static inline var STRUM_Y:Int = 300;

    var camHUD:FlxCamera;
    var strumRow:Array<FlxSprite> = [];
    var strumLabels:Array<FlxText> = [];

    var mode:String = "simple";
    var availableAtlasSkins:Array<String> = [];
    var curSkinIdx:Int = -1;

    var simpleImageName:String = "note";

    var skinName:String = "noteSplashes";
    var scale:Float = 0.9;
    var offsetX:Float = 58;
    var offsetY:Float = 55;
    var fps:Int = 24;
    var alpha:Float = 1;
    var colorNames:Array<String> = ["purple", "blue", "green", "red"];
    var framePrefix:String = "note splash " + "$" + "colorName 1";
    var tintColors:Array<Int> = [0xFFFFFF, 0xFFFFFF, 0xFFFFFF, 0xFFFFFF];

    var box:PsychUIBox;
    var tabSimple:PsychUITab;
    var tabAtlas:PsychUITab;

    var inputSimpleImage:PsychUIInputText;
    var inputSkinName:PsychUIInputText;
    var stepperScale:PsychUINumericStepper;
    var stepperFps:PsychUINumericStepper;
    var stepperAlpha:PsychUINumericStepper;
    var stepperOffsetX:PsychUINumericStepper;
    var stepperOffsetY:PsychUINumericStepper;
    var colorInputs:Array<PsychUIInputText> = [];
    var tintInputs:Array<PsychUIInputText> = [];

    var txtStatus:FlxText;
    var statusTimer:Float = 0;
    var txtDetectedSkins:FlxText;

    override public function create():Void
    {
        super.create();
        FlxG.autoPause = false;
        FlxG.mouse.visible = true;

        camHUD = new FlxCamera();
        camHUD.bgColor.alpha = 0;
        FlxG.cameras.add(camHUD, false);

        add(EditorTheme.buildBackground());

        scanForAtlasSkins();
        buildTopBar();
        buildBox();
        rebuildStrumRow();
        loadSkin();
    }

    function buildTopBar():Void
    {
        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        var topBar = new FlxSprite(0, 0).makeGraphic(FlxG.width, 56, FlxColor.fromRGB(20, 16, 30, 235));
        topBar.cameras = [camHUD];
        add(topBar);
        var topLine = new FlxSprite(0, 56).makeGraphic(FlxG.width, 3, EditorTheme.COL_PANEL_EDGE);
        topLine.cameras = [camHUD];
        add(topLine);

        var title = new FlxText(20, 12, 700, "EDITOR DE NOTE SPLASH", 28);
        title.setFormat(font, 28, EditorTheme.COL_TEXT, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.fromRGB(70, 20, 110));
        title.cameras = [camHUD];
        add(title);

        var strumHint = new FlxText(0, STRUM_Y - 40, FlxG.width, "▼ Referencia visual — click en un marcador para tintarlo (pestaña Atlas) ▼", 15);
        strumHint.setFormat(font, 15, EditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
        strumHint.cameras = [camHUD];
        add(strumHint);

        txtStatus = new FlxText(20, FlxG.height - 40, FlxG.width - 40, "", 17);
        txtStatus.setFormat(font, 17, EditorTheme.COL_OK, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        txtStatus.cameras = [camHUD];
        add(txtStatus);

        var btnSave = new PsychUIButton(FlxG.width - 260, 16, "💾 Guardar", saveSkin, 120, 30);
        btnSave.cameras = [camHUD];
        add(btnSave);

        var btnExit = new PsychUIButton(FlxG.width - 130, 16, "🚪 Salir", function() {
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                FlxG.switchState(() -> new EditorsMenuState());
            });
        }, 120, 30);
        btnExit.cameras = [camHUD];
        add(btnExit);
    }

    function buildBox():Void
    {
        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        box = new PsychUIBox(20, 400, 900, 260, ["Simple (gameplay real)", "Atlas Sparrow"]);
        box.cameras = [camHUD];
        add(box);
        box.tabHeight = 26;
        box.updateTabs();

        tabSimple = box.tabs[0];
        tabAtlas = box.tabs[1];

        buildSimpleTab(font);
        buildAtlasTab(font);

        box.selectedIndex = 0;
    }

    function buildSimpleTab(font:String):Void
    {
        var info = new FlxText(10, 10, 860, "Sistema real que PlayState usa al jugar — una sola imagen rotada según la dirección de la nota, sin animación ni color por columna.", 14);
        info.color = FlxColor.WHITE;
        tabSimple.menu.add(info);

        var lbl1 = new FlxText(10, 50, 200, "Imagen usada (assets/images/):", 14);
        lbl1.color = FlxColor.WHITE;
        tabSimple.menu.add(lbl1);

        inputSimpleImage = new PsychUIInputText(10, 72, 300, simpleImageName, 14);
        inputSimpleImage.onChange = function(_, cur) { simpleImageName = cur; };
        tabSimple.menu.add(inputSimpleImage);

        var btnApply = new PsychUIButton(320, 72, "Aplicar / Recargar", function() { rebuildStrumRow(); }, 160, 24);
        tabSimple.menu.add(btnApply);

        var btnTest = new PsychUIButton(10, 110, "▶ Probar en las 4 direcciones", function() {
            for (s in strumRow)
            {
                s.scale.set(0.9, 0.9);
                flixel.tweens.FlxTween.tween(s.scale, {x: 1.0, y: 1.0}, 0.15, {ease: flixel.tweens.FlxEase.quadOut});
            }
        }, 260, 26);
        tabSimple.menu.add(btnTest);

        txtDetectedSkins = new FlxText(10, 150, 860, "", 14);
        txtDetectedSkins.color = EditorTheme.COL_TEXT_DIM;
        tabSimple.menu.add(txtDetectedSkins);
        refreshDetectedSkinsText();
    }

    function refreshDetectedSkinsText():Void
    {
        if (txtDetectedSkins == null) return;
        if (availableAtlasSkins.length == 0)
        {
            txtDetectedSkins.text = "No se detectó ningún atlas Sparrow real (imagen 'splash*.png' + 'splash*.xml') en assets/ ni en tus mods.\nSi tenés uno, andá a la pestaña 'Atlas Sparrow' para editarlo.";
        }
        else
        {
            txtDetectedSkins.text = '${availableAtlasSkins.length} atlas detectado(s): ${availableAtlasSkins.join(", ")}\nAndá a la pestaña "Atlas Sparrow" para editarlos.';
        }
    }

    function buildAtlasTab(font:String):Void
    {
        var y = 10;

        var lbl1 = new FlxText(10, y, 150, "Nombre del skin:", 14);
        lbl1.color = FlxColor.WHITE;
        tabAtlas.menu.add(lbl1);
        inputSkinName = new PsychUIInputText(170, y - 4, 200, skinName, 14);
        inputSkinName.onChange = function(_, cur) { skinName = cur; };
        tabAtlas.menu.add(inputSkinName);

        var btnPrev = new PsychUIButton(380, y - 4, "◀", function() { cycleSkin(-1); }, 30, 22);
        tabAtlas.menu.add(btnPrev);
        var btnNext = new PsychUIButton(414, y - 4, "▶", function() { cycleSkin(1); }, 30, 22);
        tabAtlas.menu.add(btnNext);

        y += 34;
        var lbl2 = new FlxText(10, y, 100, "Escala:", 14);
        lbl2.color = FlxColor.WHITE;
        tabAtlas.menu.add(lbl2);
        stepperScale = new PsychUINumericStepper(170, y - 4, 0.05, scale, 0.1, 5, 2, 70);
        stepperScale.onValueChange = function() { scale = stepperScale.value; rebuildStrumRow(); };
        tabAtlas.menu.add(stepperScale);

        var lbl3 = new FlxText(280, y, 60, "FPS:", 14);
        lbl3.color = FlxColor.WHITE;
        tabAtlas.menu.add(lbl3);
        stepperFps = new PsychUINumericStepper(380, y - 4, 1, fps, 1, 60, 0, 70);
        stepperFps.onValueChange = function() { fps = Std.int(stepperFps.value); rebuildStrumRow(); };
        tabAtlas.menu.add(stepperFps);

        var lbl4 = new FlxText(490, y, 90, "Alpha:", 14);
        lbl4.color = FlxColor.WHITE;
        tabAtlas.menu.add(lbl4);
        stepperAlpha = new PsychUINumericStepper(580, y - 4, 0.05, alpha, 0, 1, 2, 70);
        stepperAlpha.onValueChange = function() { alpha = stepperAlpha.value; rebuildStrumRow(); };
        tabAtlas.menu.add(stepperAlpha);

        y += 34;
        var lbl5 = new FlxText(10, y, 100, "Offset X:", 14);
        lbl5.color = FlxColor.WHITE;
        tabAtlas.menu.add(lbl5);
        stepperOffsetX = new PsychUINumericStepper(170, y - 4, 1, offsetX, -500, 500, 0, 70);
        stepperOffsetX.onValueChange = function() { offsetX = stepperOffsetX.value; };
        tabAtlas.menu.add(stepperOffsetX);

        var lbl6 = new FlxText(280, y, 100, "Offset Y:", 14);
        lbl6.color = FlxColor.WHITE;
        tabAtlas.menu.add(lbl6);
        stepperOffsetY = new PsychUINumericStepper(380, y - 4, 1, offsetY, -500, 500, 0, 70);
        stepperOffsetY.onValueChange = function() { offsetY = stepperOffsetY.value; };
        tabAtlas.menu.add(stepperOffsetY);

        y += 40;
        var lblColors = new FlxText(10, y, 400, "Colores por columna (nombre real del prefijo en el atlas):", 14);
        lblColors.color = EditorTheme.COL_ACCENT;
        tabAtlas.menu.add(lblColors);

        y += 24;
        colorInputs = [];
        tintInputs = [];
        for (i in 0...colorNames.length)
        {
            var idx = i;
            var lblCol = new FlxText(10, y, 90, 'Columna ${i + 1}:', 13);
            lblCol.color = FlxColor.WHITE;
            tabAtlas.menu.add(lblCol);

            var inputColor = new PsychUIInputText(100, y - 3, 100, colorNames[i], 13);
            inputColor.onChange = function(_, cur) { colorNames[idx] = cur; rebuildStrumRow(); };
            tabAtlas.menu.add(inputColor);
            colorInputs.push(inputColor);

            var lblTint = new FlxText(210, y, 45, "Tinte:", 13);
            lblTint.color = FlxColor.WHITE;
            tabAtlas.menu.add(lblTint);

            var inputTint = new PsychUIInputText(260, y - 3, 90, StringTools.hex(tintColors[i] & 0xFFFFFF, 6), 13);
            inputTint.customFilterPattern = ~/[^0-9a-fA-F]*/g;
            inputTint.maxLength = 6;
            inputTint.onChange = function(_, cur) {
                if (cur.length == 6)
                {
                    var parsed = Std.parseInt("0x" + cur);
                    if (parsed != null) { tintColors[idx] = parsed & 0xFFFFFF; rebuildStrumRow(); }
                }
            };
            tabAtlas.menu.add(inputTint);
            tintInputs.push(inputTint);

            var btnClear = new PsychUIButton(360, y - 3, "Quitar", function() {
                tintColors[idx] = 0xFFFFFF;
                tintInputs[idx].text = "FFFFFF";
                rebuildStrumRow();
            }, 60, 20);
            tabAtlas.menu.add(btnClear);

            y += 26;
        }

        y += 10;
        var btnTestAll = new PsychUIButton(10, y, "▶ Probar todas las columnas", function() {
            for (i in 0...colorNames.length) spawnPreview(i);
        }, 220, 26);
        tabAtlas.menu.add(btnTestAll);

        var btnLoad = new PsychUIButton(240, y, "📂 Cargar skin", loadSkin, 140, 26);
        tabAtlas.menu.add(btnLoad);
    }

    function cycleSkin(dir:Int):Void
    {
        if (availableAtlasSkins.length == 0) return;
        curSkinIdx = (curSkinIdx + dir + availableAtlasSkins.length) % availableAtlasSkins.length;
        skinName = availableAtlasSkins[curSkinIdx];
        inputSkinName.text = skinName;
        loadSkin();
    }

    /** Implementación de PsychUIEvent — recibe clicks/cambios de TODOS los widgets activos del state. */
    public function UIEvent(id:String, sender:Dynamic):Void
    {
        // La mayoría de widgets ya tienen su callback específico
        // (onChange/onClick/onValueChange) conectado directo al crearlos
        // — este método queda disponible para lógica global adicional si
        // hiciera falta a futuro (ej. loguear todos los cambios).
    }

    // ════════════════════════════════════════════════════════════
    //  ESCANEO DE SKINS DISPONIBLES
    // ════════════════════════════════════════════════════════════

    function scanForAtlasSkins():Void
    {
        availableAtlasSkins = [];
        var found = new Map<String, Bool>();

        var foldersToScan:Array<String> = ["assets/images/", "assets/shared/images/"];
        for (mod in Mods.getModsList())
        {
            foldersToScan.push(Mods.getModsFolder() + mod + "/images/");
            foldersToScan.push(Mods.getModsFolder() + mod + "/noteSplashes/");
        }
        foldersToScan.push("assets/noteSplashes/");

        for (folder in foldersToScan)
        {
            if (!FileSystem.exists(folder)) continue;
            try
            {
                for (file in FileSystem.readDirectory(folder))
                {
                    if (!file.toLowerCase().endsWith(".png")) continue;
                    if (file.toLowerCase().indexOf("splash") == -1) continue;

                    var baseName = file.substr(0, file.length - 4);
                    var xmlPath = folder + baseName + ".xml";
                    if (FileSystem.exists(xmlPath) && !found.exists(baseName))
                    {
                        found.set(baseName, true);
                        availableAtlasSkins.push(baseName);
                    }
                }
            }
            catch (e:Dynamic) {}
        }

        availableAtlasSkins.sort(function(a, b) return a < b ? -1 : (a > b ? 1 : 0));

        if (availableAtlasSkins.length > 0)
        {
            curSkinIdx = 0;
            skinName = availableAtlasSkins[0];
        }
    }

    // ════════════════════════════════════════════════════════════
    //  FILA DE REFERENCIA VISUAL
    // ════════════════════════════════════════════════════════════

    function rebuildStrumRow():Void
    {
        for (s in strumRow) remove(s);
        for (l in strumLabels) remove(l);
        strumRow = [];
        strumLabels = [];

        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        if (box != null && box.selectedIndex == 0) rebuildSimpleRow(font);
        else rebuildAtlasRow(font);

        refreshDetectedSkinsText();
    }

    function rebuildSimpleRow(font:String):Void
    {
        var graphic = Paths.image(simpleImageName);
        if (graphic == null) graphic = Paths.image("NOTE_assets");

        var dirNames = ["Izquierda", "Abajo", "Arriba", "Derecha"];
        var angles = [-90.0, 180.0, 0.0, 90.0];
        var spacing = 110;
        var startX = FlxG.width / 2 - (4 * spacing) / 2 + spacing / 2;

        for (i in 0...4)
        {
            var s = new FlxSprite(startX + i * spacing - 30, STRUM_Y - 30);
            if (graphic != null) s.loadGraphic(graphic);
            s.setGraphicSize(60, 60);
            s.updateHitbox();
            s.angle = angles[i];
            s.cameras = [camHUD];
            add(s);
            strumRow.push(s);

            var lbl = new FlxText(startX + i * spacing - 55, STRUM_Y + 40, 110, '${i + 1}\n${dirNames[i]}', 13);
            lbl.setFormat(font, 13, EditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
            lbl.cameras = [camHUD];
            add(lbl);
            strumLabels.push(lbl);
        }
    }

    function rebuildAtlasRow(font:String):Void
    {
        writeTempSkinFile();
        NoteSplash.clearConfigCache();

        while (tintColors.length < colorNames.length) tintColors.push(0xFFFFFF);

        var n = colorNames.length;
        var spacing = 90;
        var startX = FlxG.width / 2 - (n * spacing) / 2 + spacing / 2;

        for (i in 0...n)
        {
            var splash = new NoteSplash(startX + i * spacing - 40, STRUM_Y - 40, i, "__editor_preview_splash");
            splash.cameras = [camHUD];
            if (splash.animation.curAnim != null) splash.animation.curAnim.curFrame = 0;
            splash.animation.pause();
            add(splash);
            strumRow.push(splash);

            var lbl = new FlxText(startX + i * spacing - 45, STRUM_Y + 60, 90, '${i + 1}\n${colorNames[i]}', 13);
            lbl.setFormat(font, 13, EditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
            lbl.cameras = [camHUD];
            add(lbl);
            strumLabels.push(lbl);
        }
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        if (statusTimer > 0)
        {
            statusTimer -= elapsed;
            if (statusTimer <= 0) txtStatus.text = "";
        }

        if (FlxG.keys.justPressed.ESCAPE)
        {
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                FlxG.switchState(() -> new EditorsMenuState());
            });
            return;
        }

        // Al cambiar de pestaña, la fila de referencia visual debe
        // reflejar el modo correspondiente.
        var newMode = (box.selectedIndex == 0) ? "simple" : "atlas";
        if (newMode != mode)
        {
            mode = newMode;
            rebuildStrumRow();
        }

        for (i in 0...strumRow.length)
        {
            if (mode != "atlas") continue;
            if (FlxG.mouse.justPressed && FlxG.mouse.overlaps(strumRow[i], camHUD))
                spawnPreview(i);
        }
    }

    function spawnPreview(col:Int):Void
    {
        writeTempSkinFile();
        NoteSplash.clearConfigCache();

        var strum = strumRow[col % strumRow.length];
        var splash = new NoteSplash(strum.x, strum.y, col, "__editor_preview_splash");
        splash.cameras = [camHUD];
        add(splash);
    }

    function writeTempSkinFile():Void
    {
        try
        {
            if (!FileSystem.exists("noteSplashes")) FileSystem.createDirectory("noteSplashes");
            File.saveContent("noteSplashes/__editor_preview_splash.json", Json.stringify(buildConfig(), null, "\t"));
        }
        catch (e:Dynamic) { trace('[NoteSplashEditorState] Error preview: $e'); }
    }

    function buildConfig():NoteSplashConfig
    {
        return {
            scale: scale,
            offset: [offsetX, offsetY],
            colorNames: colorNames,
            framePrefix: framePrefix,
            fps: fps,
            alpha: alpha,
            tintColors: tintColors
        };
    }

    // ════════════════════════════════════════════════════════════
    //  GUARDADO / CARGA
    // ════════════════════════════════════════════════════════════

    function saveSkin():Void
    {
        try
        {
            if (!FileSystem.exists("noteSplashes")) FileSystem.createDirectory("noteSplashes");
            var safeName = skinName.trim().length > 0 ? skinName.trim() : "noteSplashes";
            var path = 'noteSplashes/$safeName.json';
            File.saveContent(path, Json.stringify(buildConfig(), null, "\t"));
            showStatus('✓ Guardado en $path', false);
        }
        catch (e:Dynamic)
        {
            showStatus('✗ Error al guardar: $e', true);
        }
    }

    function loadSkin():Void
    {
        try
        {
            var path = 'noteSplashes/${skinName.trim()}.json';
            if (!Paths.exists(path))
            {
                rebuildStrumRow();
                return;
            }
            var content = Paths.getTextFromFile(path);
            var config:NoteSplashConfig = cast Json.parse(content);

            scale = config.scale != null ? config.scale : 0.9;
            offsetX = (config.offset != null && config.offset.length >= 1) ? config.offset[0] : 58;
            offsetY = (config.offset != null && config.offset.length >= 2) ? config.offset[1] : 55;
            fps = config.fps != null ? config.fps : 24;
            alpha = config.alpha != null ? config.alpha : 1;
            colorNames = (config.colorNames != null && config.colorNames.length > 0) ? config.colorNames.copy() : ["purple", "blue", "green", "red"];
            framePrefix = config.framePrefix != null ? config.framePrefix : "note splash " + "$" + "colorName 1";
            tintColors = (config.tintColors != null && config.tintColors.length > 0)
                ? config.tintColors.copy()
                : [for (i in 0...colorNames.length) 0xFFFFFF];
            while (tintColors.length < colorNames.length) tintColors.push(0xFFFFFF);

            if (stepperScale != null)
            {
                stepperScale.value = scale;
                stepperFps.value = fps;
                stepperAlpha.value = alpha;
                stepperOffsetX.value = offsetX;
                stepperOffsetY.value = offsetY;
                for (i in 0...colorInputs.length)
                {
                    if (i < colorNames.length) colorInputs[i].text = colorNames[i];
                    if (i < tintColors.length) tintInputs[i].text = StringTools.hex(tintColors[i] & 0xFFFFFF, 6);
                }
            }

            rebuildStrumRow();
            showStatus('✓ Cargado: $path', false);
        }
        catch (e:Dynamic)
        {
            showStatus('✗ Error al cargar: $e', true);
        }
    }

    function showStatus(msg:String, isError:Bool):Void
    {
        txtStatus.text = msg;
        txtStatus.color = isError ? EditorTheme.COL_WARN : EditorTheme.COL_OK;
        statusTimer = 4.0;
    }
}
