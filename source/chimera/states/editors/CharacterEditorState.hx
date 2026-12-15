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

class CharacterEditorState extends FlxState implements PsychUIEvent
{
    var character:Character;
    var camHUD:FlxCamera;
    var camPreview:FlxCamera;
    var controlsX:Float;
    var controlsY:Float;
    var controlsWidth:Int;
    var controlsHeight:Int;
    var previewCardWidth:Int;
    var previewCardHeight:Int;
    var previewWidth:Int;
    var previewHeight:Int;
    var txtZoom:FlxText;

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
    var originalData:Dynamic = null;
    var previewDelay:Float = -1;

    var box:PsychUIBox;
    var tabProps:PsychUITab;
    var tabAnims:PsychUITab;
    var tabCharacters:PsychUITab;

    var radioAnims:PsychUIRadioGroup;
    var lastAnimScroll:Int = -1;
    var radioCharacters:PsychUIRadioGroup;
    var txtCharacterCount:FlxText;
    var txtCharacterRange:FlxText;
    var txtPreviewImage:FlxText;
    var lastCharacterScroll:Int = -1;
    var characterNames:Array<String> = [];
    var characterSources:Map<String, String> = new Map();
    var characterSourcePriority:Map<String, Int> = new Map();
    var characterOwner:String = "base";
    var previousModDirectory:String = "";
    var previousActiveMod:String = null;
    var modContextCaptured:Bool = false;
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
        chimera.backend.AudioManager.ensureMenuMusic("music/Tea Time", 0.6);
        FlxG.autoPause = false;
        FlxG.mouse.visible = true;
        previousModDirectory = chimera.backend.Mods.currentModDirectory;
        previousActiveMod = chimera.backend.ModContext.activeModDir;
        modContextCaptured = true;

        camHUD = new FlxCamera();
        camHUD.bgColor.alpha = 0;

        controlsX = FlxG.width - 760;
        controlsY = 96;
        controlsWidth = 740;
        controlsHeight = FlxG.height - 160;
        previewCardWidth = Std.int(controlsX - 40);
        previewCardHeight = FlxG.height - 160;
        if (FlxG.width < 1180)
        {
            controlsX = 20;
            controlsY = Math.max(330, FlxG.height - 312);
            controlsWidth = FlxG.width - 40;
            controlsHeight = Std.int(FlxG.height - controlsY - 64);
            previewCardWidth = FlxG.width - 40;
            previewCardHeight = Std.int(controlsY - 108);
        }
        previewWidth = previewCardWidth - 24;
        previewHeight = Std.int(Math.max(80, previewCardHeight - 98));
        camPreview = new FlxCamera(32, 146, previewWidth, previewHeight, 1);
        camPreview.bgColor = 0xFF514A55;
        FlxG.cameras.add(camPreview, false);
        FlxG.cameras.add(camHUD, false);

        add(ChartEditorTheme.buildBackground());

        ChartEditorTheme.addWorkspace(this, 20, 96, previewCardWidth, previewCardHeight, "");
        refreshCharacterNames();
        var initialOwner = characterSources.get(charName);
        if (initialOwner != null) setCharacterOwner(initialOwner);
        loadCharacterData(charName);

        buildTopBar();
        buildBox();

        rebuildCharacter();
        refreshAll();
        ChartEditorTheme.styleState(this);
        refreshCharacterBrowser();
    }

    function buildTopBar():Void
    {
        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        var topBar = new FlxSprite(0, 0).makeGraphic(FlxG.width, 76, ChartEditorTheme.COL_BG);
        topBar.cameras = [camHUD];
        add(topBar);
        var topLine = new FlxSprite(0, 76).makeGraphic(FlxG.width, 3, ChartEditorTheme.COL_PANEL_EDGE);
        topLine.cameras = [camHUD];
        add(topLine);

        var title = new FlxText(20, 36, FlxG.width - 360, "EDITOR DE PERSONAJES", 30);
        title.setFormat(Paths.font("vcr.ttf"), 30, ChartEditorTheme.COL_ACCENT, FlxTextAlign.LEFT);
        title.bold = true;
        title.cameras = [camHUD];
        add(title);

        txtPreviewLabel = new FlxText(32, 101, previewWidth, "", 13);
        txtPreviewLabel.setFormat(Paths.font("vcr.ttf"), 18, ChartEditorTheme.COL_TEXT, FlxTextAlign.CENTER);
        txtPreviewLabel.bold = true;
        txtPreviewLabel.wordWrap = false;
        txtPreviewLabel.cameras = [camHUD];
        add(txtPreviewLabel);
        txtPreviewImage = new FlxText(32, 126, previewWidth, "", 11);
        txtPreviewImage.setFormat(font, 11, ChartEditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
        txtPreviewImage.wordWrap = false;
        txtPreviewImage.cameras = [camHUD];
        add(txtPreviewImage);

        var hintBg = new FlxSprite(0, FlxG.height - 60).makeGraphic(FlxG.width, 60, ChartEditorTheme.COL_BG);
        hintBg.cameras = [camHUD];
        add(hintBg);
        txtOffsetBig = new FlxText(20, FlxG.height - 56, FlxG.width - 40, "", 16);
        txtOffsetBig.setFormat(font, 16, ChartEditorTheme.COL_ACCENT, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        txtOffsetBig.cameras = [camHUD];
        add(txtOffsetBig);


        var hint = new FlxText(20, FlxG.height - 27, FlxG.width - 40, "Z/X: zoom (SHIFT rápido, CTRL fino)   0: encuadrar   IJKL: cámara   FLECHAS: offset (SHIFT x10)   ESC: salir", 12);
        hint.setFormat(font, 12, ChartEditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
        hint.cameras = [camHUD];
        add(hint);

        txtStatus = new FlxText(20, 78, FlxG.width - 40, "", 12);
        txtStatus.setFormat(font, 12, ChartEditorTheme.COL_OK, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        txtStatus.cameras = [camHUD];
        add(txtStatus);

        txtZoom = new FlxText(32, 96 + previewCardHeight - 28, previewWidth, "", 13);
        txtZoom.setFormat(font, 13, ChartEditorTheme.COL_TEXT, FlxTextAlign.CENTER);
        txtZoom.cameras = [camHUD];
        add(txtZoom);

        var btnSave = new PsychUIButton(FlxG.width - 320, 28, "Guardar", saveCharacter, 110, 30);
        btnSave.cameras = [camHUD];
        add(btnSave);

        var btnLoad = new PsychUIButton(FlxG.width - 200, 28, "Cargar", loadExistingPrompt, 110, 30);
        btnLoad.cameras = [camHUD];
        add(btnLoad);

        var btnExit = new PsychUIButton(FlxG.width - 80, 28, "Salir", function() {
            cleanupTempFile();
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() { FlxG.switchState(() -> new EditorsMenuState()); });
        }, 60, 30);
        btnExit.cameras = [camHUD];
        add(btnExit);
    }

    function buildBox():Void
    {
        box = new PsychUIBox(controlsX, controlsY, controlsWidth, controlsHeight, ["Personajes", "Propiedades", "Animaciones"]);
        box.cameras = [camHUD];
        add(box);
        box.tabHeight = 26;
        box.updateTabs();

        tabCharacters = box.tabs[0];
        tabProps = box.tabs[1];
        tabAnims = box.tabs[2];

        buildCharactersTab();
        buildPropsTab();
        buildAnimsTab();

        box.selectedIndex = 0;
    }

    function buildCharactersTab():Void
    {
        txtCharacterCount = new FlxText(12, 8, controlsWidth - 24, "", 16);
        txtCharacterCount.color = FlxColor.WHITE;
        tabCharacters.menu.add(txtCharacterCount);
        var hint = new FlxText(12, 34, controlsWidth - 24, "Selecciona un ID para cargar su JSON y su vista previa.", 12);
        hint.color = ChartEditorTheme.COL_TEXT_DIM;
        tabCharacters.menu.add(hint);

        var visibleRows = Std.int(Math.max(2, Math.floor((controlsHeight - 148) / 34)));
        radioCharacters = new PsychUIRadioGroup(12, 66, characterNames, 34, visibleRows, false, controlsWidth - 60);
        radioCharacters.onClick = loadSelectedCharacter;
        tabCharacters.menu.add(radioCharacters);
        var pagerY = controlsHeight - 62;
        tabCharacters.menu.add(new PsychUIButton(12, pagerY, "< Anterior", function() {
            radioCharacters.curScroll -= radioCharacters.maxItems;
            refreshCharacterBrowser();
        }, 130, 26));
        tabCharacters.menu.add(new PsychUIButton(controlsWidth - 142, pagerY, "Siguiente >", function() {
            radioCharacters.curScroll += radioCharacters.maxItems;
            refreshCharacterBrowser();
        }, 130, 26));
        txtCharacterRange = new FlxText(154, pagerY + 3, controlsWidth - 308, "", 13);
        txtCharacterRange.alignment = FlxTextAlign.CENTER;
        tabCharacters.menu.add(txtCharacterRange);
        syncCharacterSelection();
    }

    function selectAbsoluteRadio(radio:PsychUIRadioGroup, index:Int):Void
    {
        if (index < 0) { radio.checked = -1; return; }
        if (index < radio.curScroll) radio.curScroll = index;
        else if (index >= radio.curScroll + radio.radios.length)
            radio.curScroll = index - radio.radios.length + 1;
        radio.checked = index - radio.curScroll;
    }

    function refreshCharacterBrowser():Void
    {
        if (radioCharacters == null) return;
        lastCharacterScroll = radioCharacters.curScroll;
        var selectedRow = characterNames.indexOf(charName) - radioCharacters.curScroll;
        radioCharacters.checked = selectedRow >= 0 && selectedRow < radioCharacters.radios.length ? selectedRow : -1;
        var font = Paths.font("vcr.ttf");
        if (font == null) font = Paths.font("vcr.ttf");
        for (radio in radioCharacters.radios)
        {
            radio.text.setFormat(font, 18, 0xFF241C24);
            radio.text.bold = true;
            radio.text.wordWrap = false;
            radio.text.updateHitbox();
            radio.text.y = radio.box.y + (radio.box.height - radio.text.height) / 2;
        }
        radioCharacters.arrowUp.color = radioCharacters.arrowDown.color = 0xFF241C24;
        if (txtCharacterCount != null) txtCharacterCount.text = 'Personajes encontrados: ${characterNames.length}';
        if (txtCharacterRange != null) txtCharacterRange.text = characterNames.length == 0 ? "Lista vacía"
            : '${radioCharacters.curScroll + 1}-${Std.int(Math.min(characterNames.length, radioCharacters.curScroll + radioCharacters.radios.length))} / ${characterNames.length}';
    }

    function refreshCharacterNames():Void
    {
        var found:Array<String> = [];
        characterSources = new Map();
        characterSourcePriority = new Map();
        var modsRoot = chimera.backend.Mods.getModsFolder();
        var preferredOwner = chimera.backend.ModContext.activeModDir;
        if (preferredOwner == null || preferredOwner.length == 0) preferredOwner = chimera.backend.Mods.currentModDirectory;

        registerCharacterDirectory("assets/characters", "base", preferredOwner, found);
        registerCharacterDirectory("assets/data/characters", "base", preferredOwner, found);
        registerCharacterDirectory("characters", "base", preferredOwner, found);
        registerCharacterDirectory("mods/characters", "base", preferredOwner, found);

        try
        {
            for (mod in chimera.backend.Mods.getAllInstalledMods())
            {
                var modRoot = modsRoot + mod + "/";
                registerCharacterDirectory(modRoot + "characters", mod, preferredOwner, found);
                registerCharacterDirectory(modRoot + "data/characters", mod, preferredOwner, found);
                try
                {
                    for (layer in chimera.backend.Mods.getContentLayers(mod))
                    {
                        var layerRoot = modsRoot + layer + "/";
                        registerCharacterDirectory(layerRoot + "characters", mod, preferredOwner, found);
                        registerCharacterDirectory(layerRoot + "data/characters", mod, preferredOwner, found);
                    }
                }
                catch (e:Dynamic) trace('[CharacterEditorState] No se pudieron revisar capas de "$mod": $e');
            }
        }
        catch (e:Dynamic) trace('[CharacterEditorState] No se pudo recorrer mods instalados: $e');

        found.sort(function(a, b) return Reflect.compare(a.toLowerCase(), b.toLowerCase()));
        characterNames = found;
        if (radioCharacters != null)
        {
            radioCharacters.labels = characterNames;
            ChartEditorTheme.styleWidget(radioCharacters);
            syncCharacterSelection();
            refreshCharacterBrowser();
        }
    }

    function registerCharacterDirectory(dir:String, owner:String, preferredOwner:String, found:Array<String>):Void
    {
        try
        {
            if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) return;
            for (file in FileSystem.readDirectory(dir))
            {
                if (!file.toLowerCase().endsWith(".json")) continue;
                var name = file.substr(0, file.length - 5);
                if (name.length == 0 || name == "__editor_preview") continue;
                var priority = owner == "base" ? 0 : 1;
                if (owner == preferredOwner) priority = 2;
                var previousPriority = characterSourcePriority.get(name);
                if (previousPriority == null || priority > previousPriority)
                {
                    characterSources.set(name, owner);
                    characterSourcePriority.set(name, priority);
                }
                if (!found.contains(name)) found.push(name);
            }
        }
        catch (e:Dynamic) trace('[CharacterEditorState] No se pudo leer "$dir": $e');
    }

    function setCharacterOwner(owner:String):Void
    {
        characterOwner = owner != null && owner.length > 0 ? owner : "base";
        if (characterOwner == "base")
        {
            chimera.backend.Mods.currentModDirectory = "";
            chimera.backend.ModContext.clear();
        }
        else
        {
            chimera.backend.Mods.currentModDirectory = characterOwner;
            chimera.backend.ModContext.setActive(characterOwner);
        }
        Character.clearDataCache();
    }

    function syncCharacterSelection():Void
    {
        if (radioCharacters == null) return;
        selectAbsoluteRadio(radioCharacters, characterNames.indexOf(charName));
        refreshCharacterBrowser();
    }

    function loadSelectedCharacter():Void
    {
        if (radioCharacters == null || radioCharacters.checked < 0) return;
        var selectedIndex = radioCharacters.curScroll + radioCharacters.checked;
        if (selectedIndex >= characterNames.length) return;
        var selectedName = characterNames[selectedIndex];
        try
        {
            var source = characterSources.get(selectedName);
            if (source != null) setCharacterOwner(source);
            var data = Character.getCharacterDataPublic(selectedName);
            if (data == null)
            {
                showStatus('No se pudo leer "$selectedName" desde "${source != null ? source : "el mod activo"}". Revisa la traza [Character] para distinguir ruta y JSON.', true);
                syncCharacterSelection();
                return;
            }
            charName = selectedName;
            loadCharacterData(selectedName);
            rebuildPropsFields();
            rebuildCharacter();
            refreshAnimList();
            refreshAll();
            syncCharacterSelection();
            showStatus('Personaje "$selectedName" cargado.', false);
        }
        catch (e:Dynamic)
        {
            trace('[CharacterEditorState] Error al cargar "$selectedName": $e');
            showStatus('Error al cargar "$selectedName": $e', true);
            syncCharacterSelection();
        }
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
        roleCheck.onClick = function() { isPlayerRole = roleCheck.checked; rebuildPreviewKeepAnim(); };
        tabProps.menu.add(roleCheck);

        var lbl6 = new FlxText(10, 116, 240, "Cámara (offset al cantar):", 14);
        lbl6.color = ChartEditorTheme.COL_ACCENT;
        tabProps.menu.add(lbl6);
        var camXStepper = new PsychUINumericStepper(10, 140, 5, cameraPosition[0], -500, 500, 0, 70);
        camXStepper.onValueChange = function() { cameraPosition[0] = camXStepper.value; refreshOffsetText(); };
        tabProps.menu.add(camXStepper);
        var camYStepper = new PsychUINumericStepper(130, 140, 5, cameraPosition[1], -500, 500, 0, 70);
        camYStepper.onValueChange = function() { cameraPosition[1] = camYStepper.value; refreshOffsetText(); };
        tabProps.menu.add(camYStepper);

        var lbl7 = new FlxText(270, 116, 240, "Posición base del personaje:", 14);
        lbl7.color = ChartEditorTheme.COL_ACCENT;
        tabProps.menu.add(lbl7);
        var posXStepper = new PsychUINumericStepper(270, 140, 5, positionArray[0], -1000, 1000, 0, 70);
        posXStepper.onValueChange = function() { positionArray[0] = posXStepper.value; rebuildPreviewKeepAnim(); };
        tabProps.menu.add(posXStepper);
        var posYStepper = new PsychUINumericStepper(390, 140, 5, positionArray[1], -1000, 1000, 0, 70);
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
            rebuildPreviewKeepAnim();
            onAnimChange();
        }, 170, 24);
        tabAnims.menu.add(btnNew);

        var btnDel = new PsychUIButton(190, 170, "Borrar seleccionada", function() {
            if (animations.length <= 1) return;
            animations.splice(curAnim, 1);
            if (curAnim >= animations.length) curAnim = animations.length - 1;
            refreshAnimList();
            rebuildPreviewKeepAnim();
            onAnimChange();
        }, 170, 24);
        tabAnims.menu.add(btnDel);

        var lbl1 = new FlxText(190, 10, 170, "Nombre interno:", 13);
        lbl1.color = FlxColor.WHITE;
        tabAnims.menu.add(lbl1);
        inputAnimName = new PsychUIInputText(190, 30, 160, "", 13);
        inputAnimName.onChange = function(_, cur) { if (animations.length > 0) { animations[curAnim].anim = cur; refreshAnimList(); rebuildPreviewKeepAnim(); } };
        tabAnims.menu.add(inputAnimName);

        var lbl2 = new FlxText(190, 60, 170, "Prefijo del atlas:", 13);
        lbl2.color = FlxColor.WHITE;
        tabAnims.menu.add(lbl2);
        inputAnimPrefix = new PsychUIInputText(190, 80, 160, "", 13);
        inputAnimPrefix.onChange = function(_, cur) { if (animations.length > 0) { animations[curAnim].name = cur; rebuildPreviewKeepAnim(); } };
        tabAnims.menu.add(inputAnimPrefix);

        var lbl3 = new FlxText(370, 60, 60, "FPS:", 13);
        lbl3.color = FlxColor.WHITE;
        tabAnims.menu.add(lbl3);
        stepperAnimFps = new PsychUINumericStepper(370, 80, 1, 24, 1, 60, 0, 60);
        stepperAnimFps.onValueChange = function() { if (animations.length > 0) { animations[curAnim].fps = Std.int(stepperAnimFps.value); rebuildPreviewKeepAnim(); } };
        tabAnims.menu.add(stepperAnimFps);

        checkAnimLoop = new PsychUICheckBox(490, 80, "Loop", 50);
        checkAnimLoop.onClick = function() { if (animations.length > 0) { animations[curAnim].loop = checkAnimLoop.checked; rebuildPreviewKeepAnim(); } };
        tabAnims.menu.add(checkAnimLoop);

        var lbl4 = new FlxText(190, 112, 200, "Offset de esta animación:", 13);
        lbl4.color = ChartEditorTheme.COL_ACCENT;
        tabAnims.menu.add(lbl4);
        stepperOffX = new PsychUINumericStepper(190, 134, 1, 0, -500, 500, 0, 70);
        stepperOffX.onValueChange = function() { applyOffset(0, stepperOffX.value); };
        tabAnims.menu.add(stepperOffX);
        stepperOffY = new PsychUINumericStepper(310, 134, 1, 0, -500, 500, 0, 70);
        stepperOffY.onValueChange = function() { applyOffset(1, stepperOffY.value); };
        tabAnims.menu.add(stepperOffY);

        var btnPlay = new PsychUIButton(450, 134, "> Reproducir", function() {
            if (previewDelay >= 0) applyPendingPreview();
            if (animations.length > 0) character.playAnim(animations[curAnim].anim, true);
        }, 130, 24);
        tabAnims.menu.add(btnPlay);
    }

    public function UIEvent(id:String, sender:Dynamic):Void {}

    function refreshAnimList():Void
    {
        radioAnims.labels = [for (a in animations) a.anim];
        selectAbsoluteRadio(radioAnims, curAnim);
        ChartEditorTheme.styleWidget(radioAnims);
    }

    function onAnimChange():Void
    {
        if (animations.length == 0) return;
        curAnim = radioAnims.checked >= 0 ? radioAnims.curScroll + radioAnims.checked : curAnim;
        if (curAnim < 0 || curAnim >= animations.length) return;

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
        txtPreviewLabel.text = charName;
        txtPreviewImage.text = 'Atlas: $imageName';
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
        if (radioAnims != null && radioAnims.curScroll != lastAnimScroll)
        {
            lastAnimScroll = radioAnims.curScroll;
            var selectedRow = curAnim - radioAnims.curScroll;
            radioAnims.checked = selectedRow >= 0 && selectedRow < radioAnims.radios.length ? selectedRow : -1;
        }
        if (subState != null) return;
        if (radioCharacters != null && radioCharacters.curScroll != lastCharacterScroll) refreshCharacterBrowser();
        if (previewDelay >= 0)
        {
            previewDelay -= elapsed;
            if (previewDelay < 0) applyPendingPreview();
        }
        if (PsychUIInputText.focusOn != null) return;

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

        var zoomDirection = (FlxG.keys.pressed.X ? 1 : 0) - (FlxG.keys.pressed.Z ? 1 : 0);
        if (zoomDirection != 0)
        {
            camPreview.zoom = Math.max(0.01, Math.min(8, camPreview.zoom * Math.exp(zoomDirection * elapsed * 1.5 * (FlxG.keys.pressed.SHIFT ? 4 : 1) * (FlxG.keys.pressed.CONTROL ? 0.25 : 1))));
            refreshZoomLabel();
        }
        var camSpeed = 300 * elapsed * (FlxG.keys.pressed.SHIFT ? 2.5 : 1) / camPreview.zoom;
        if (FlxG.keys.pressed.J) camPreview.scroll.x -= camSpeed;
        if (FlxG.keys.pressed.L) camPreview.scroll.x += camSpeed;
        if (FlxG.keys.pressed.I) camPreview.scroll.y -= camSpeed;
        if (FlxG.keys.pressed.K) camPreview.scroll.y += camSpeed;
        if (FlxG.keys.justPressed.ZERO) fitPreview();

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

    function loadCharacterData(name:String):Void
    {
        Character.clearDataCache();
        var data = Character.getCharacterDataPublic(name);
        originalData = data == null ? null : Json.parse(Json.stringify(data));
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
        return cast EditorFileTools.merge(a, { anim: a.anim != null ? a.anim : "anim", name: a.name != null ? a.name : (a.anim != null ? a.anim : "anim"), fps: a.fps, loop: a.loop, offsets: offs, indices: a.indices != null ? a.indices.copy() : null });
    }

    function rebuildCharacter(autoFrame:Bool = true):Void
    {
        if (character != null) { remove(character); character.destroy(); character = null; }

        previewDelay = -1;
        writeTempPreviewFile();
        Character.clearDataCache();

        try { character = new Character(0, 0, "__editor_preview", isPlayerRole); }
        catch (e:Dynamic)
        {
            trace('[CharacterEditorState] Error creando Character: $e');
            showStatus('No se pudo crear la vista previa: $e', true);
            character = new Character(0, 0, "bf", false);
        }

        character.debugMode = true;
        character.cameras = [camPreview];
        character.scrollFactor.set(1, 1);
        add(character);

        if (animations.length > 0 && curAnim < animations.length)
            character.playAnim(animations[curAnim].anim, true);
        if (autoFrame) fitPreview();
    }

    function refreshZoomLabel():Void
    {
        if (txtZoom != null) txtZoom.text = 'Zoom: ${Math.round(camPreview.zoom * 100)}%   Z - / X +   0: encuadrar';
    }

    function fitPreview():Void
    {
        if (character == null) return;
        camPreview.scroll.set(0, 0);
        var rect = new flixel.math.FlxRect();
        character.getScreenBounds(rect, camPreview);
        rect.x += character.drawX() - character.x;
        rect.y += character.drawY() - character.y;
        var width = Math.max(1, rect.width);
        var height = Math.max(1, rect.height);
        if (!Math.isFinite(width) || !Math.isFinite(height) || !Math.isFinite(rect.x) || !Math.isFinite(rect.y)) return;
        camPreview.zoom = Math.max(0.01, Math.min(1, Math.min((previewWidth - 40) / width, (previewHeight - 40) / height)));
        camPreview.scroll.set(rect.x + width * 0.5 - previewWidth * 0.5, rect.y + height * 0.5 - previewHeight * 0.5);
        refreshZoomLabel();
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
        var edited:CharacterData = {
            animations: animations, image: imageName, scale: scale, sing_duration: singDuration,
            healthicon: healthIcon, position: positionArray, camera_position: cameraPosition,
            flip_x: flipX, no_antialiasing: noAntialiasing, _editor_isPlayer: isPlayerRole
        };
        var result = EditorFileTools.merge(originalData, edited);
        if (originalData != null && Reflect.field(originalData, "tex") != null) Reflect.setField(result, "tex", imageName);
        return cast result;
    }

    function rebuildPropsFields():Void
    {
        for (child in tabProps.menu.members) if (child != null) child.destroy();
        tabProps.menu.clear();
        buildPropsTab();
        ChartEditorTheme.styleWidget(box);
    }

    function rebuildPreviewKeepAnim():Void previewDelay = 0.2;

    function applyPendingPreview():Void
    {
        var animName = (animations.length > 0) ? animations[curAnim].anim : null;
        rebuildCharacter(false);
        if (animName != null && character.hasAnimation(animName)) character.playAnim(animName, true);
        refreshOffsetText();
    }

    function saveCharacter():Void
    {
        try
        {
            var safeName = EditorFileTools.safeName(charName);
            var modsRoot = chimera.backend.Mods.getModsFolder();
            if (modsRoot == null || modsRoot.length == 0) throw "No se encontró la carpeta de mods.";
            if (!FileSystem.exists(modsRoot)) FileSystem.createDirectory(modsRoot);

            var ownerRoot = characterOwner != null && characterOwner.length > 0 && characterOwner != "base"
                ? modsRoot + characterOwner + "/" : modsRoot;
            if (!FileSystem.exists(ownerRoot)) FileSystem.createDirectory(ownerRoot);

            var directory = ownerRoot + "characters";
            if (!FileSystem.exists(directory)) FileSystem.createDirectory(directory);
            var path = directory + "/" + safeName + ".json";
            var content = Json.stringify(buildCharacterData(), null, "\t");
            File.saveContent(path, content);

            var savedContent = File.getContent(path);
            if (savedContent != content) throw "La verificación de escritura falló para " + path + ".";
            originalData = Json.parse(savedContent);
            Character.clearDataCache();
            refreshCharacterNames();
            showStatus("Guardado y verificado en " + path + " - " + Std.string(animations.length) + " animaciones, escala " + Std.string(scale), false);
        }
        catch (e:Dynamic)
        {
            trace("[CharacterEditorState] Error guardando JSON: " + Std.string(e));
            showStatus("No se pudo guardar el JSON: " + Std.string(e), true);
        }
    }

    function loadExistingPrompt():Void
    {
        var source = characterSources.get(charName);
        if (source != null) setCharacterOwner(source);
        var data = Character.getCharacterDataPublic(charName);
        if (data == null) { showStatus('✗ No se pudo leer "$charName". Revisa la traza [Character] para ver la ruta y el error.', true); return; }
        Character.clearDataCache();
        loadCharacterData(charName);
        rebuildPropsFields();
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
        txtStatus.color = isError ? ChartEditorTheme.COL_WARN : ChartEditorTheme.COL_OK;
        statusTimer = 4.5;
    }

    override public function destroy():Void
    {
        cleanupTempFile();
        super.destroy();
        if (modContextCaptured)
        {
            chimera.backend.Mods.currentModDirectory = previousModDirectory;
            if (previousActiveMod == null || previousActiveMod.length == 0) chimera.backend.ModContext.clear();
            else chimera.backend.ModContext.setActive(previousActiveMod);
            modContextCaptured = false;
        }
    }
}
