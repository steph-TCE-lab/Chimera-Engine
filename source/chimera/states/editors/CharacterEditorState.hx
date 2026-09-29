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
import chimera.objects.Character;
import chimera.objects.Character.AnimData;
import chimera.objects.Character.CharacterData;
import chimera.ui.PsychUIBox;
import chimera.ui.PsychUITab;
import chimera.ui.PsychUIButton;
import chimera.ui.PsychUIInputText;
import chimera.ui.PsychUINumericStepper;
import chimera.ui.PsychUICheckBox;
import chimera.ui.PsychUIRadioGroup;
import chimera.ui.PsychUIEventHandler;
import chimera.states.editors.EditorsMenuState;
import chimera.ui.CustomFadeTransition;
using StringTools;

/**
 * ════════════════════════════════════════════════════════════════════
 *  EDITOR DE PERSONAJES (characters/*.json) — MIGRADO A PsychUIBox
 * ════════════════════════════════════════════════════════════════════
 *
 * 2 pestañas: "Propiedades" (identidad/apariencia/gameplay) y
 * "Animaciones" (lista real con PsychUIRadioGroup + detalle editable de
 * la seleccionada). El preview del personaje usa su propia cámara
 * (camPreview), movible con IJKL, independiente de la UI.
 */
class CharacterEditorState extends FlxState implements PsychUIEvent
{
    var character:Character;
    var camHUD:FlxCamera;
    var camPreview:FlxCamera;

    var charName:String = "bf";
    var imageName:String = "bf";
    var scale:Float = 1;
    var singDuration:Float = 4;
    var healthIcon:String = "face";
    var cameraPosition:Array<Float> = [0, 0];
    var positionArray:Array<Float> = [0, 0];
    var flipX:Bool = false;
    var noAntialiasing:Bool = false;
    var isPlayerRole:Bool = true;
    var animations:Array<AnimData> = [];
    var curAnim:Int = 0;

    var box:PsychUIBox;
    var tabProps:PsychUITab;
    var tabAnims:PsychUITab;

    var radioAnims:PsychUIRadioGroup;
    var inputAnimName:PsychUIInputText;
    var inputAnimPrefix:PsychUIInputText;
    var stepperAnimFps:PsychUINumericStepper;
    var checkAnimLoop:PsychUICheckBox;
    var stepperOffX:PsychUINumericStepper;
    var stepperOffY:PsychUINumericStepper;

    var txtPreviewLabel:FlxText;
    var txtOffsetBig:FlxText;
    var txtStatus:FlxText;
    var statusTimer:Float = 0;

    override public function create():Void
    {
        super.create();
        FlxG.autoPause = false;
        FlxG.mouse.visible = true;

        camHUD = new FlxCamera();
        camHUD.bgColor.alpha = 0;
        FlxG.cameras.add(camHUD, false);

        camPreview = new FlxCamera();
        camPreview.bgColor.alpha = 0;
        FlxG.cameras.add(camPreview, false);

        add(EditorTheme.buildBackground());

        loadCharacterData(charName);

        buildTopBar();
        buildBox();

        rebuildCharacter();
        refreshAll();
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

        var title = new FlxText(20, 12, 600, "EDITOR DE PERSONAJES", 26);
        title.setFormat(font, 26, EditorTheme.COL_TEXT, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.fromRGB(70, 20, 110));
        title.cameras = [camHUD];
        add(title);

        txtPreviewLabel = new FlxText(0, 16, FlxG.width, "", 16);
        txtPreviewLabel.setFormat(font, 16, EditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
        txtPreviewLabel.cameras = [camHUD];
        add(txtPreviewLabel);

        txtOffsetBig = new FlxText(0, 62, FlxG.width, "", 18);
        txtOffsetBig.setFormat(font, 18, EditorTheme.COL_ACCENT, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        txtOffsetBig.cameras = [camHUD];
        add(txtOffsetBig);

        var hintBg = new FlxSprite(0, FlxG.height - 40).makeGraphic(FlxG.width, 40, FlxColor.fromRGB(15, 12, 22, 235));
        hintBg.cameras = [camHUD];
        add(hintBg);
        var hint = new FlxText(20, FlxG.height - 34, FlxG.width - 40, "IJKL: mover cámara del preview (0 recentra)   FLECHAS: mover offset de la animación seleccionada (SHIFT x10)   ESC: salir", 14);
        hint.setFormat(font, 14, EditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
        hint.cameras = [camHUD];
        add(hint);

        txtStatus = new FlxText(20, FlxG.height - 66, FlxG.width - 40, "", 16);
        txtStatus.setFormat(font, 16, EditorTheme.COL_OK, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        txtStatus.cameras = [camHUD];
        add(txtStatus);

        var btnSave = new PsychUIButton(FlxG.width - 320, 16, "💾 Guardar", saveCharacter, 110, 30);
        btnSave.cameras = [camHUD];
        add(btnSave);

        var btnLoad = new PsychUIButton(FlxG.width - 200, 16, "📂 Cargar", loadExistingPrompt, 110, 30);
        btnLoad.cameras = [camHUD];
        add(btnLoad);

        var btnExit = new PsychUIButton(FlxG.width - 80, 16, "🚪", function() {
            cleanupTempFile();
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() { FlxG.switchState(() -> new EditorsMenuState()); });
        }, 60, 30);
        btnExit.cameras = [camHUD];
        add(btnExit);
    }

    function buildBox():Void
    {
        box = new PsychUIBox(20, 400, FlxG.width - 40, 260, ["Propiedades", "Animaciones"]);
        box.cameras = [camHUD];
        add(box);
        box.tabHeight = 26;
        box.updateTabs();

        tabProps = box.tabs[0];
        tabAnims = box.tabs[1];

        buildPropsTab();
        buildAnimsTab();

        box.selectedIndex = 0;
    }

    function buildPropsTab():Void
    {
        var lbl1 = new FlxText(10, 10, 130, "Nombre (ID):", 14);
        lbl1.color = FlxColor.WHITE;
        tabProps.menu.add(lbl1);
        var nameInput = new PsychUIInputText(140, 6, 150, charName, 14);
        nameInput.onChange = function(_, cur) { charName = cur; };
        tabProps.menu.add(nameInput);

        var lbl2 = new FlxText(310, 10, 130, "Imagen/atlas:", 14);
        lbl2.color = FlxColor.WHITE;
        tabProps.menu.add(lbl2);
        var imgInput = new PsychUIInputText(440, 6, 150, imageName, 14);
        imgInput.onChange = function(_, cur) { imageName = cur; rebuildPreviewKeepAnim(); };
        tabProps.menu.add(imgInput);

        var lbl3 = new FlxText(10, 44, 100, "Escala:", 14);
        lbl3.color = FlxColor.WHITE;
        tabProps.menu.add(lbl3);
        var scaleStepper = new PsychUINumericStepper(90, 40, 0.05, scale, 0.1, 5, 2, 70);
        scaleStepper.onValueChange = function() { scale = scaleStepper.value; rebuildPreviewKeepAnim(); };
        tabProps.menu.add(scaleStepper);

        var lbl4 = new FlxText(220, 44, 130, "Sing duration:", 14);
        lbl4.color = FlxColor.WHITE;
        tabProps.menu.add(lbl4);
        var singStepper = new PsychUINumericStepper(340, 40, 0.5, singDuration, 1, 20, 1, 70);
        singStepper.onValueChange = function() { singDuration = singStepper.value; };
        tabProps.menu.add(singStepper);

        var lbl5 = new FlxText(470, 44, 100, "Health icon:", 14);
        lbl5.color = FlxColor.WHITE;
        tabProps.menu.add(lbl5);
        var iconInput = new PsychUIInputText(570, 40, 130, healthIcon, 14);
        iconInput.onChange = function(_, cur) { healthIcon = cur; };
        tabProps.menu.add(iconInput);

        var flipCheck = new PsychUICheckBox(10, 78, "FlipX (espejado)", 130);
        flipCheck.checked = flipX;
        flipCheck.onClick = function() { flipX = flipCheck.checked; rebuildPreviewKeepAnim(); };
        tabProps.menu.add(flipCheck);

        var aaCheck = new PsychUICheckBox(220, 78, "Antialiasing", 100);
        aaCheck.checked = !noAntialiasing;
        aaCheck.onClick = function() { noAntialiasing = !aaCheck.checked; rebuildPreviewKeepAnim(); };
        tabProps.menu.add(aaCheck);

        var roleCheck = new PsychUICheckBox(400, 78, "Rol: Jugador (BF)", 160);
        roleCheck.checked = isPlayerRole;
        roleCheck.onClick = function() { isPlayerRole = roleCheck.checked; };
        tabProps.menu.add(roleCheck);

        var lbl6 = new FlxText(10, 116, 200, "Cámara (offset al cantar):", 14);
        lbl6.color = EditorTheme.COL_ACCENT;
        tabProps.menu.add(lbl6);
        var camXStepper = new PsychUINumericStepper(10, 140, 5, cameraPosition[0], -500, 500, 0, 70);
        camXStepper.onValueChange = function() { cameraPosition[0] = camXStepper.value; refreshOffsetText(); };
        tabProps.menu.add(camXStepper);
        var camYStepper = new PsychUINumericStepper(90, 140, 5, cameraPosition[1], -500, 500, 0, 70);
        camYStepper.onValueChange = function() { cameraPosition[1] = camYStepper.value; refreshOffsetText(); };
        tabProps.menu.add(camYStepper);

        var lbl7 = new FlxText(200, 116, 200, "Posición base del personaje:", 14);
        lbl7.color = EditorTheme.COL_ACCENT;
        tabProps.menu.add(lbl7);
        var posXStepper = new PsychUINumericStepper(200, 140, 5, positionArray[0], -1000, 1000, 0, 70);
        posXStepper.onValueChange = function() { positionArray[0] = posXStepper.value; rebuildPreviewKeepAnim(); };
        tabProps.menu.add(posXStepper);
        var posYStepper = new PsychUINumericStepper(280, 140, 5, positionArray[1], -1000, 1000, 0, 70);
        posYStepper.onValueChange = function() { positionArray[1] = posYStepper.value; rebuildPreviewKeepAnim(); };
        tabProps.menu.add(posYStepper);
    }

    function buildAnimsTab():Void
    {
        var labels = [for (a in animations) a.anim];
        radioAnims = new PsychUIRadioGroup(10, 10, labels, 22, 6, false, 150);
        radioAnims.onClick = function() { onAnimChange(); };
        tabAnims.menu.add(radioAnims);

        var btnNew = new PsychUIButton(10, 170, "+ Nueva animación", function() {
            animations.push({anim: "newAnim", name: "newAnim", fps: 24, loop: false, offsets: [0, 0]});
            curAnim = animations.length - 1;
            refreshAnimList();
            onAnimChange();
        }, 170, 24);
        tabAnims.menu.add(btnNew);

        var btnDel = new PsychUIButton(190, 170, "Borrar seleccionada", function() {
            if (animations.length <= 1) return;
            animations.splice(curAnim, 1);
            if (curAnim >= animations.length) curAnim = animations.length - 1;
            refreshAnimList();
            onAnimChange();
        }, 170, 24);
        tabAnims.menu.add(btnDel);

        var lbl1 = new FlxText(190, 10, 100, "Nombre interno:", 13);
        lbl1.color = FlxColor.WHITE;
        tabAnims.menu.add(lbl1);
        inputAnimName = new PsychUIInputText(190, 30, 160, "", 13);
        inputAnimName.onChange = function(_, cur) { if (animations.length > 0) { animations[curAnim].anim = cur; refreshAnimList(); } };
        tabAnims.menu.add(inputAnimName);

        var lbl2 = new FlxText(190, 60, 130, "Prefijo del atlas:", 13);
        lbl2.color = FlxColor.WHITE;
        tabAnims.menu.add(lbl2);
        inputAnimPrefix = new PsychUIInputText(190, 80, 160, "", 13);
        inputAnimPrefix.onChange = function(_, cur) { if (animations.length > 0) { animations[curAnim].name = cur; rebuildPreviewKeepAnim(); } };
        tabAnims.menu.add(inputAnimPrefix);

        var lbl3 = new FlxText(370, 60, 60, "FPS:", 13);
        lbl3.color = FlxColor.WHITE;
        tabAnims.menu.add(lbl3);
        stepperAnimFps = new PsychUINumericStepper(370, 80, 1, 24, 1, 60, 0, 60);
        stepperAnimFps.onValueChange = function() { if (animations.length > 0) animations[curAnim].fps = Std.int(stepperAnimFps.value); };
        tabAnims.menu.add(stepperAnimFps);

        checkAnimLoop = new PsychUICheckBox(450, 80, "Loop", 50);
        checkAnimLoop.onClick = function() { if (animations.length > 0) animations[curAnim].loop = checkAnimLoop.checked; };
        tabAnims.menu.add(checkAnimLoop);

        var lbl4 = new FlxText(190, 112, 200, "Offset de esta animación:", 13);
        lbl4.color = EditorTheme.COL_ACCENT;
        tabAnims.menu.add(lbl4);
        stepperOffX = new PsychUINumericStepper(190, 134, 1, 0, -500, 500, 0, 70);
        stepperOffX.onValueChange = function() { applyOffset(0, stepperOffX.value); };
        tabAnims.menu.add(stepperOffX);
        stepperOffY = new PsychUINumericStepper(270, 134, 1, 0, -500, 500, 0, 70);
        stepperOffY.onValueChange = function() { applyOffset(1, stepperOffY.value); };
        tabAnims.menu.add(stepperOffY);

        var btnPlay = new PsychUIButton(390, 134, "▶ Reproducir", function() {
            if (animations.length > 0) character.playAnim(animations[curAnim].anim, true);
        }, 130, 24);
        tabAnims.menu.add(btnPlay);
    }

    public function UIEvent(id:String, sender:Dynamic):Void {}

    function refreshAnimList():Void
    {
        radioAnims.labels = [for (a in animations) a.anim];
        radioAnims.checked = curAnim;
    }

    function onAnimChange():Void
    {
        if (animations.length == 0) return;
        curAnim = radioAnims.checked >= 0 ? radioAnims.checked : 0;

        var a = animations[curAnim];
        inputAnimName.text = a.anim;
        inputAnimPrefix.text = a.name;
        stepperAnimFps.value = a.fps;
        checkAnimLoop.checked = a.loop;
        stepperOffX.value = a.offsets[0];
        stepperOffY.value = a.offsets[1];

        character.playAnim(a.anim, true);
        refreshOffsetText();
    }

    function applyOffset(axis:Int, value:Float):Void
    {
        if (animations.length == 0) return;
        animations[curAnim].offsets[axis] = Std.int(value);
        var off = animations[curAnim].offsets;
        character.addOffset(animations[curAnim].anim, off[0], off[1]);
        character.playAnim(animations[curAnim].anim, true);
        refreshOffsetText();
    }

    function refreshOffsetText():Void
    {
        txtPreviewLabel.text = 'Personaje: $charName   |   Imagen: $imageName';
        if (animations.length > 0)
        {
            var off = animations[curAnim].offsets;
            txtOffsetBig.text = 'OFFSET DE "${animations[curAnim].anim}":  X=${off[0]}   Y=${off[1]}';
        }
        else txtOffsetBig.text = "";
    }

    function refreshAll():Void
    {
        refreshAnimList();
        if (animations.length > 0) onAnimChange();
        refreshOffsetText();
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
            cleanupTempFile();
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() { FlxG.switchState(() -> new EditorsMenuState()); });
            return;
        }

        var camSpeed = 300 * elapsed * (FlxG.keys.pressed.SHIFT ? 2.5 : 1);
        if (FlxG.keys.pressed.J) camPreview.scroll.x -= camSpeed;
        if (FlxG.keys.pressed.L) camPreview.scroll.x += camSpeed;
        if (FlxG.keys.pressed.I) camPreview.scroll.y -= camSpeed;
        if (FlxG.keys.pressed.K) camPreview.scroll.y += camSpeed;
        if (FlxG.keys.justPressed.ZERO) camPreview.scroll.set(0, 0);

        if (animations.length > 0)
        {
            var shiftHeld = FlxG.keys.pressed.SHIFT;
            var step = shiftHeld ? 10 : 1;
            var off = animations[curAnim].offsets;
            var changed = false;
            if (FlxG.keys.justPressed.LEFT)  { off[0] -= step; changed = true; }
            if (FlxG.keys.justPressed.RIGHT) { off[0] += step; changed = true; }
            if (FlxG.keys.justPressed.UP)    { off[1] -= step; changed = true; }
            if (FlxG.keys.justPressed.DOWN)  { off[1] += step; changed = true; }
            if (changed)
            {
                stepperOffX.value = off[0];
                stepperOffY.value = off[1];
                applyOffset(0, off[0]);
            }
        }
    }

    // ════════════════════════════════════════════════════════════
    //  CARGA / RECONSTRUCCIÓN
    // ════════════════════════════════════════════════════════════

    function loadCharacterData(name:String):Void
    {
        var data = Character.getCharacterDataPublic(name);
        if (data == null)
        {
            imageName = name;
            scale = 1;
            singDuration = 4;
            healthIcon = "face";
            cameraPosition = [0, 0];
            positionArray = [0, 0];
            flipX = false;
            noAntialiasing = false;
            isPlayerRole = true;
            animations = [
                {anim: "idle", name: "idle", fps: 24, loop: true, offsets: [0, 0]},
                {anim: "singLEFT", name: "singLEFT", fps: 24, loop: false, offsets: [0, 0]},
                {anim: "singDOWN", name: "singDOWN", fps: 24, loop: false, offsets: [0, 0]},
                {anim: "singUP", name: "singUP", fps: 24, loop: false, offsets: [0, 0]},
                {anim: "singRIGHT", name: "singRIGHT", fps: 24, loop: false, offsets: [0, 0]}
            ];
            showStatus('"$name" no existe todavía — se creó una plantilla nueva.', false);
            return;
        }

        imageName = (data.tex != null && data.tex.length > 0) ? data.tex : (data.image != null ? data.image : name);
        scale = (data.scale != null) ? data.scale : 1;
        singDuration = (data.sing_duration != null) ? data.sing_duration : 4;
        healthIcon = (data.healthicon != null) ? data.healthicon : name;
        cameraPosition = (data.camera_position != null) ? data.camera_position.copy() : [0, 0];
        positionArray = (data.position != null) ? data.position.copy() : [0, 0];
        flipX = data.flip_x == true;
        noAntialiasing = data.no_antialiasing == true;
        isPlayerRole = (data._editor_isPlayer != null) ? data._editor_isPlayer : true;
        animations = (data.animations != null) ? [for (a in data.animations) copyAnim(a)] : [];
        if (animations.length == 0)
            animations.push({anim: "idle", name: "idle", fps: 24, loop: true, offsets: [0, 0]});

        curAnim = 0;
        showStatus('Personaje "$name" cargado — ${animations.length} animaciones.', false);
    }

    function copyAnim(a:AnimData):AnimData
    {
        var offs = (a.offsets != null && a.offsets.length >= 2) ? a.offsets.copy() : [0, 0];
        return { anim: a.anim != null ? a.anim : "anim", name: a.name != null ? a.name : (a.anim != null ? a.anim : "anim"), fps: a.fps, loop: a.loop, offsets: offs };
    }

    function rebuildCharacter():Void
    {
        if (character != null) { remove(character); character.destroy(); character = null; }

        writeTempPreviewFile();

        try { character = new Character(FlxG.width / 2 - 75, FlxG.height / 2 - 20, "__editor_preview", false); }
        catch (e:Dynamic)
        {
            trace('[CharacterEditorState] Error creando Character: $e');
            showStatus('No se pudo crear la vista previa: $e', true);
            character = new Character(FlxG.width / 2 - 75, FlxG.height / 2 - 20, "bf", false);
        }

        character.debugMode = true;
        character.cameras = [camPreview];
        add(character);

        if (animations.length > 0 && curAnim < animations.length)
            character.playAnim(animations[curAnim].anim, true);
    }

    function writeTempPreviewFile():Void
    {
        try
        {
            if (!FileSystem.exists("characters")) FileSystem.createDirectory("characters");
            File.saveContent("characters/__editor_preview.json", Json.stringify(buildCharacterData(), null, "\t"));
        }
        catch (e:Dynamic) { trace('[CharacterEditorState] Error escribiendo preview: $e'); }
    }

    function buildCharacterData():CharacterData
    {
        return {
            animations: animations, image: imageName, scale: scale, sing_duration: singDuration,
            healthicon: healthIcon, position: positionArray, camera_position: cameraPosition,
            flip_x: flipX, no_antialiasing: noAntialiasing, _editor_isPlayer: isPlayerRole
        };
    }

    function rebuildPreviewKeepAnim():Void
    {
        var animName = (animations.length > 0) ? animations[curAnim].anim : null;
        rebuildCharacter();
        if (animName != null && character.hasAnimation(animName)) character.playAnim(animName, true);
        refreshOffsetText();
    }

    function saveCharacter():Void
    {
        try
        {
            if (!FileSystem.exists("characters")) FileSystem.createDirectory("characters");
            var safeName = charName.trim().length > 0 ? charName.trim() : "character";
            var path = 'characters/$safeName.json';
            File.saveContent(path, Json.stringify(buildCharacterData(), null, "\t"));
            showStatus('✓ Guardado en $path — ${animations.length} animaciones, escala $scale', false);
        }
        catch (e:Dynamic) { showStatus('✗ Error al guardar: $e', true); }
    }

    function loadExistingPrompt():Void
    {
        var data = Character.getCharacterDataPublic(charName);
        if (data == null) { showStatus('✗ No existe "characters/$charName.json".', true); return; }
        loadCharacterData(charName);
        rebuildCharacter();
        refreshAnimList();
        refreshAll();
    }

    function cleanupTempFile():Void
    {
        try
        {
            var tmp = "characters/__editor_preview.json";
            if (FileSystem.exists(tmp)) FileSystem.deleteFile(tmp);
        }
        catch (e:Dynamic) {}
    }

    function showStatus(msg:String, isError:Bool):Void
    {
        if (txtStatus == null) return;
        txtStatus.text = msg;
        txtStatus.color = isError ? EditorTheme.COL_WARN : EditorTheme.COL_OK;
        statusTimer = 4.5;
    }

    override public function destroy():Void
    {
        cleanupTempFile();
        super.destroy();
    }
}
