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
import chimera.ui.PsychUIBox;
import chimera.ui.PsychUITab;
import chimera.ui.PsychUIButton;
import chimera.ui.PsychUIInputText;
import chimera.ui.PsychUINumericStepper;
import chimera.ui.PsychUICheckBox;
import chimera.ui.PsychUIEventHandler;
import chimera.states.editors.EditorsMenuState;
import chimera.ui.CustomFadeTransition;
using StringTools;

typedef MenuCharacterFile = {
    var image:String;
    var scale:Float;
    var position:Array<Float>;
    var idle_anim:String;
    var confirm_anim:String;
    var flipX:Bool;
    var antialiasing:Bool;
}

/**
 * ════════════════════════════════════════════════════════════════════
 *  EDITOR DE PERSONAJES DE MENÚ (Story Mode) — MIGRADO A PsychUIBox
 * ════════════════════════════════════════════════════════════════════
 *
 * Los 3 roles (Oponente/BF/GF) tienen cada uno su propia pestaña con
 * campos independientes — al cambiar de pestaña se resalta el personaje
 * correspondiente en el preview y se atenúan los otros dos.
 */
class MenuCharacterEditorState extends FlxState implements PsychUIEvent
{
    static var roleNames:Array<String> = ["Oponente", "Boyfriend", "Girlfriend"];
    static var defaultImages:Array<String> = ["Menu_Dad", "Menu_BF", "Menu_GF"];

    var camHUD:FlxCamera;
    var previewSprites:Array<FlxSprite> = [];
    var characterFiles:Array<MenuCharacterFile> = [];
    var roleLabels:Array<FlxText> = [];

    var box:PsychUIBox;
    var txtStatus:FlxText;
    var txtOffsetBig:FlxText;
    var statusTimer:Float = 0;

    // Widgets por rol, indexados [0]=oponente [1]=bf [2]=gf
    var inputImage:Array<PsychUIInputText> = [];
    var inputIdle:Array<PsychUIInputText> = [];
    var inputConfirm:Array<PsychUIInputText> = [];
    var stepperScale:Array<PsychUINumericStepper> = [];
    var stepperOffX:Array<PsychUINumericStepper> = [];
    var stepperOffY:Array<PsychUINumericStepper> = [];
    var checkFlipX:Array<PsychUICheckBox> = [];
    var checkAA:Array<PsychUICheckBox> = [];

    override public function create():Void
    {
        super.create();
        FlxG.autoPause = false;
        FlxG.mouse.visible = true;

        camHUD = new FlxCamera();
        camHUD.bgColor.alpha = 0;
        FlxG.cameras.add(camHUD, false);

        characterFiles = [for (i in 0...3) makeDefaultFile(defaultImages[i])];

        add(EditorTheme.buildBackground());

        buildTopBar();
        buildPreviews();
        buildBox();

        for (i in 0...3) reloadSprite(i);
        refreshHighlight();
    }

    function makeDefaultFile(image:String):MenuCharacterFile
    {
        return { image: image, scale: 1, position: [0, 0], idle_anim: "idle", confirm_anim: "idle", flipX: false, antialiasing: true };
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

        var title = new FlxText(20, 12, 700, "EDITOR DE PERSONAJES DE MENÚ", 26);
        title.setFormat(font, 26, EditorTheme.COL_TEXT, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.fromRGB(70, 20, 110));
        title.cameras = [camHUD];
        add(title);

        var subtitle = new FlxText(0, 16, FlxG.width - 30, "Los personajes que aparecen al elegir una semana en Story Mode", 15);
        subtitle.setFormat(font, 15, EditorTheme.COL_TEXT_DIM, FlxTextAlign.RIGHT);
        subtitle.cameras = [camHUD];
        add(subtitle);

        txtOffsetBig = new FlxText(0, 62, FlxG.width, "", 18);
        txtOffsetBig.setFormat(font, 18, EditorTheme.COL_ACCENT, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        txtOffsetBig.cameras = [camHUD];
        add(txtOffsetBig);

        txtStatus = new FlxText(20, FlxG.height - 30, FlxG.width - 40, "", 16);
        txtStatus.setFormat(font, 16, EditorTheme.COL_OK, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        txtStatus.cameras = [camHUD];
        add(txtStatus);

        var btnSave = new PsychUIButton(FlxG.width - 260, 16, "💾 Guardar", saveCharacter, 120, 30);
        btnSave.cameras = [camHUD];
        add(btnSave);

        var btnExit = new PsychUIButton(FlxG.width - 130, 16, "🚪 Salir", function() {
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() { FlxG.switchState(() -> new EditorsMenuState()); });
        }, 120, 30);
        btnExit.cameras = [camHUD];
        add(btnExit);
    }

    function buildPreviews():Void
    {
        var font = Paths.font("vcr.ttf");
        for (i in 0...3)
        {
            var x = FlxG.width * (0.18 + i * 0.28);
            var spr = new FlxSprite(x, 100);
            spr.cameras = [camHUD];
            add(spr);
            previewSprites.push(spr);

            var label = new FlxText(x - 60, 400, 260, roleNames[i], 20);
            label.setFormat(font, 20, EditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
            label.cameras = [camHUD];
            add(label);
            roleLabels.push(label);
        }
    }

    function buildBox():Void
    {
        box = new PsychUIBox(20, 440, FlxG.width - 40, 220, roleNames);
        box.cameras = [camHUD];
        add(box);
        box.tabHeight = 26;
        box.updateTabs();

        for (i in 0...3) buildRoleTab(i, box.tabs[i]);

        box.selectedIndex = 1; // Boyfriend por defecto
    }

    function buildRoleTab(role:Int, tab:PsychUITab):Void
    {
        var data = characterFiles[role];

        var lbl1 = new FlxText(10, 10, 140, "Imagen/atlas:", 14);
        lbl1.color = FlxColor.WHITE;
        tab.menu.add(lbl1);
        var imgInput = new PsychUIInputText(150, 6, 220, data.image, 14);
        imgInput.onChange = function(_, cur) { data.image = cur; reloadSprite(role); };
        tab.menu.add(imgInput);
        inputImage.push(imgInput);

        var lbl2 = new FlxText(10, 44, 140, "Animación idle:", 14);
        lbl2.color = FlxColor.WHITE;
        tab.menu.add(lbl2);
        var idleInput = new PsychUIInputText(150, 40, 220, data.idle_anim, 14);
        idleInput.onChange = function(_, cur) { data.idle_anim = cur; reloadSprite(role); };
        tab.menu.add(idleInput);
        inputIdle.push(idleInput);

        var lbl3 = new FlxText(10, 78, 140, "Animación confirm:", 14);
        lbl3.color = FlxColor.WHITE;
        tab.menu.add(lbl3);
        var confirmInput = new PsychUIInputText(150, 74, 220, data.confirm_anim, 14);
        confirmInput.onChange = function(_, cur) { data.confirm_anim = cur; reloadSprite(role); };
        tab.menu.add(confirmInput);
        inputConfirm.push(confirmInput);

        var btnTest = new PsychUIButton(380, 74, "▶ Probar confirm", function() {
            var spr = previewSprites[role];
            if (spr.animation.getByName("confirm") != null) spr.animation.play("confirm", true);
        }, 140, 22);
        tab.menu.add(btnTest);

        var lbl4 = new FlxText(10, 112, 80, "Escala:", 14);
        lbl4.color = FlxColor.WHITE;
        tab.menu.add(lbl4);
        var scaleStepper = new PsychUINumericStepper(90, 108, 0.05, data.scale, 0.1, 5, 2, 70);
        scaleStepper.onValueChange = function() { data.scale = scaleStepper.value; reloadSprite(role); };
        tab.menu.add(scaleStepper);
        stepperScale.push(scaleStepper);

        var flipCheck = new PsychUICheckBox(200, 112, "FlipX", 60);
        flipCheck.checked = data.flipX;
        flipCheck.onClick = function() { data.flipX = flipCheck.checked; previewSprites[role].flipX = data.flipX; };
        tab.menu.add(flipCheck);
        checkFlipX.push(flipCheck);

        var aaCheck = new PsychUICheckBox(340, 112, "Antialiasing", 100);
        aaCheck.checked = data.antialiasing;
        aaCheck.onClick = function() { data.antialiasing = aaCheck.checked; previewSprites[role].antialiasing = data.antialiasing; };
        tab.menu.add(aaCheck);
        checkAA.push(aaCheck);

        var lbl5 = new FlxText(10, 150, 90, "Offset X:", 14);
        lbl5.color = FlxColor.WHITE;
        tab.menu.add(lbl5);
        var offXStepper = new PsychUINumericStepper(100, 146, 1, data.position[0], -500, 500, 0, 70);
        offXStepper.onValueChange = function() { data.position[0] = offXStepper.value; updateOffset(role); };
        tab.menu.add(offXStepper);
        stepperOffX.push(offXStepper);

        var lbl6 = new FlxText(210, 150, 90, "Offset Y:", 14);
        lbl6.color = FlxColor.WHITE;
        tab.menu.add(lbl6);
        var offYStepper = new PsychUINumericStepper(300, 146, 1, data.position[1], -500, 500, 0, 70);
        offYStepper.onValueChange = function() { data.position[1] = offYStepper.value; updateOffset(role); };
        tab.menu.add(offYStepper);
        stepperOffY.push(offYStepper);

        var btnLoad = new PsychUIButton(420, 146, "📂 Cargar otro", function() { loadCharacter(role); }, 130, 24);
        tab.menu.add(btnLoad);
    }

    public function UIEvent(id:String, sender:Dynamic):Void
    {
        if (id == PsychUIBox.CLICK_EVENT && sender == box) refreshHighlight();
    }

    function refreshHighlight():Void
    {
        var curRole = box.selectedIndex;
        if (curRole < 0) return;

        updateOffset(curRole);

        for (i in 0...3)
        {
            previewSprites[i].alpha = (i == curRole) ? 1 : 0.35;
            roleLabels[i].color = (i == curRole) ? FlxColor.fromRGB(255, 220, 100) : EditorTheme.COL_TEXT_DIM;
        }
    }

    function reloadSprite(role:Int):Void
    {
        var spr = previewSprites[role];
        var data = characterFiles[role];

        var atlas = Paths.getSparrowAtlas('menucharacters/${data.image}');
        spr.animation.destroyAnimations();
        if (atlas != null)
        {
            spr.frames = atlas;
            spr.animation.addByPrefix("idle", data.idle_anim, 24, true);
            spr.animation.addByPrefix("confirm", data.confirm_anim, 24, false);
        }
        else
        {
            spr.makeGraphic(150, 150, FlxColor.MAGENTA);
        }
        spr.antialiasing = data.antialiasing;
        spr.flipX = data.flipX;
        spr.scale.set(data.scale, data.scale);
        spr.updateHitbox();
        if (spr.animation.getByName("idle") != null) spr.animation.play("idle");
        updateOffset(role);
    }

    function updateOffset(role:Int):Void
    {
        var spr = previewSprites[role];
        var pos = characterFiles[role].position;
        spr.offset.set(pos[0], pos[1]);
        if (role == box.selectedIndex) txtOffsetBig.text = 'OFFSET DE "${roleNames[role]}":  X=${pos[0]}   Y=${pos[1]}';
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
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() { FlxG.switchState(() -> new EditorsMenuState()); });
            return;
        }

        // El cambio de pestaña puede ocurrir sin pasar por UIEvent en
        // algún caso de borde (minimizado, etc.) — se refresca el
        // resaltado igual cada frame que cambie el índice seleccionado.
        if (box.selectedIndex != _lastRole)
        {
            _lastRole = box.selectedIndex;
            refreshHighlight();
        }

        var role = box.selectedIndex;
        if (role >= 0)
        {
            var spr = previewSprites[role];
            if (spr.animation.curAnim != null && spr.animation.curAnim.name == "confirm" && spr.animation.curAnim.finished)
                spr.animation.play("idle", true);
        }
    }

    var _lastRole:Int = -1;

    function saveCharacter():Void
    {
        try
        {
            var role = box.selectedIndex;
            if (role < 0) return;
            var dir = "characters_export";
            if (!FileSystem.exists(dir)) FileSystem.createDirectory(dir);
            var data = characterFiles[role];
            var cleanName = data.image.trim().split("_").pop().toLowerCase();
            if (cleanName.length == 0) cleanName = roleNames[role].toLowerCase();
            var path = '$dir/$cleanName.json';
            File.saveContent(path, Json.stringify(data, null, "\t"));
            showStatus('✓ Guardado (${roleNames[role]}): $path', false);
        }
        catch (e:Dynamic)
        {
            showStatus('✗ Error al guardar: $e', true);
        }
    }

    function loadCharacter(role:Int):Void
    {
        try
        {
            var dir = "characters_export";
            if (!FileSystem.exists(dir)) { showStatus("✗ No hay personajes exportados para cargar.", true); return; }
            var files = FileSystem.readDirectory(dir);
            if (files.length == 0) { showStatus("✗ Carpeta characters_export vacía.", true); return; }

            var content = File.getContent(dir + "/" + files[0]);
            var loaded:MenuCharacterFile = cast Json.parse(content);
            if (loaded.idle_anim != null)
            {
                characterFiles[role] = loaded;
                inputImage[role].text = loaded.image;
                inputIdle[role].text = loaded.idle_anim;
                inputConfirm[role].text = loaded.confirm_anim;
                stepperScale[role].value = loaded.scale;
                stepperOffX[role].value = loaded.position[0];
                stepperOffY[role].value = loaded.position[1];
                checkFlipX[role].checked = loaded.flipX;
                checkAA[role].checked = loaded.antialiasing;
                reloadSprite(role);
                showStatus('✓ Cargado en ${roleNames[role]}: ${files[0]}', false);
            }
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
