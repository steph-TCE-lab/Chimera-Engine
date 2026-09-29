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
import chimera.backend.WeekData;
import chimera.backend.WeekData.WeekDataFile;
import chimera.ui.PsychUIBox;
import chimera.ui.PsychUITab;
import chimera.ui.PsychUIButton;
import chimera.ui.PsychUIInputText;
import chimera.ui.PsychUICheckBox;
import chimera.ui.PsychUIRadioGroup;
import chimera.ui.PsychUIEventHandler;
import chimera.states.editors.EditorsMenuState;
import chimera.ui.CustomFadeTransition;
using StringTools;

/**
 * ════════════════════════════════════════════════════════════════════
 *  EDITOR DE SEMANAS (week.json) — MIGRADO A PsychUIBox
 * ════════════════════════════════════════════════════════════════════
 *
 * 2 pestañas: "Datos de la Semana" (identidad, visibilidad, desbloqueo) y
 * "Canciones" (lista real con PsychUIRadioGroup + campos de la
 * seleccionada: nombre y personaje).
 */
class WeekEditorState extends FlxState implements PsychUIEvent
{
    var weekName:String = "week1";
    var storyName:String = "Nueva Semana";
    var weekBackground:String = "";
    var difficulties:String = "Normal";
    var hideStoryMode:Bool = false;
    var hideFreeplay:Bool = false;
    var hiddenUntilUnlocked:Bool = false;
    var startUnlocked:Bool = true;
    var weekBefore:String = "";
    var freeplayColor:Array<Int> = [255, 255, 255];

    var songs:Array<{name:String, character:String, color:Array<Int>}> = [];
    var curSong:Int = 0;

    var box:PsychUIBox;
    var tabData:PsychUITab;
    var tabSongs:PsychUITab;

    var radioSongs:PsychUIRadioGroup;
    var inputSongName:PsychUIInputText;
    var inputSongChar:PsychUIInputText;

    var txtStatus:FlxText;
    var statusTimer:Float = 0;

    override public function create():Void
    {
        super.create();
        FlxG.autoPause = false;
        FlxG.mouse.visible = true;

        add(EditorTheme.buildBackground());

        songs.push({name: "song1", character: "bf", color: [255, 255, 255]});

        buildTopBar();
        buildBox();
    }

    function buildTopBar():Void
    {
        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        var topBar = new FlxSprite(0, 0).makeGraphic(FlxG.width, 56, FlxColor.fromRGB(20, 16, 30, 235));
        add(topBar);
        var topLine = new FlxSprite(0, 56).makeGraphic(FlxG.width, 3, EditorTheme.COL_PANEL_EDGE);
        add(topLine);

        var title = new FlxText(20, 12, 700, "EDITOR DE SEMANAS", 28);
        title.setFormat(font, 28, EditorTheme.COL_TEXT, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.fromRGB(70, 20, 110));
        add(title);

        var subtitle = new FlxText(0, 16, FlxG.width - 30, "Define una semana de Story Mode / grupo de canciones para Freeplay", 15);
        subtitle.setFormat(font, 15, EditorTheme.COL_TEXT_DIM, FlxTextAlign.RIGHT);
        add(subtitle);

        txtStatus = new FlxText(20, FlxG.height - 40, FlxG.width - 40, "", 16);
        txtStatus.setFormat(font, 16, EditorTheme.COL_OK, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        add(txtStatus);

        var btnSave = new PsychUIButton(FlxG.width - 320, 16, "💾 Guardar", saveWeek, 130, 30);
        add(btnSave);
        var btnLoad = new PsychUIButton(FlxG.width - 180, 16, "📂 Cargar", loadWeek, 90, 30);
        add(btnLoad);
        var btnExit = new PsychUIButton(FlxG.width - 80, 16, "🚪", function() {
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() { FlxG.switchState(() -> new EditorsMenuState()); });
        }, 60, 30);
        add(btnExit);
    }

    function buildBox():Void
    {
        box = new PsychUIBox(20, 76, FlxG.width - 40, FlxG.height - 130, ["Datos de la Semana", "Canciones"]);
        add(box);
        box.tabHeight = 28;
        box.updateTabs();

        tabData = box.tabs[0];
        tabSongs = box.tabs[1];

        buildDataTab();
        buildSongsTab();

        box.selectedIndex = 0;
    }

    function buildDataTab():Void
    {
        var lbl1 = new FlxText(10, 10, 130, "ID interno:", 14);
        lbl1.color = FlxColor.WHITE;
        tabData.menu.add(lbl1);
        var nameInput = new PsychUIInputText(140, 6, 180, weekName, 14);
        nameInput.onChange = function(_, cur) { weekName = cur; };
        tabData.menu.add(nameInput);

        var lbl2 = new FlxText(340, 10, 130, "Título mostrado:", 14);
        lbl2.color = FlxColor.WHITE;
        tabData.menu.add(lbl2);
        var storyInput = new PsychUIInputText(480, 6, 220, storyName, 14);
        storyInput.onChange = function(_, cur) { storyName = cur; };
        tabData.menu.add(storyInput);

        var lbl3 = new FlxText(10, 44, 130, "Fondo del menú:", 14);
        lbl3.color = FlxColor.WHITE;
        tabData.menu.add(lbl3);
        var bgInput = new PsychUIInputText(140, 40, 180, weekBackground, 14);
        bgInput.onChange = function(_, cur) { weekBackground = cur; };
        tabData.menu.add(bgInput);

        var lbl4 = new FlxText(340, 44, 200, "Semana requerida antes:", 14);
        lbl4.color = FlxColor.WHITE;
        tabData.menu.add(lbl4);
        var beforeInput = new PsychUIInputText(480, 40, 220, weekBefore, 14);
        beforeInput.onChange = function(_, cur) { weekBefore = cur; };
        tabData.menu.add(beforeInput);

        var startUnlockedCheck = new PsychUICheckBox(10, 84, "Desbloqueada desde el inicio", 220);
        startUnlockedCheck.checked = startUnlocked;
        startUnlockedCheck.onClick = function() { startUnlocked = startUnlockedCheck.checked; };
        tabData.menu.add(startUnlockedCheck);

        var hiddenCheck = new PsychUICheckBox(280, 84, "Oculta hasta desbloquear", 200);
        hiddenCheck.checked = hiddenUntilUnlocked;
        hiddenCheck.onClick = function() { hiddenUntilUnlocked = hiddenCheck.checked; };
        tabData.menu.add(hiddenCheck);

        var hideStoryCheck = new PsychUICheckBox(10, 116, "Ocultar en Story Mode", 200);
        hideStoryCheck.checked = hideStoryMode;
        hideStoryCheck.onClick = function() { hideStoryMode = hideStoryCheck.checked; };
        tabData.menu.add(hideStoryCheck);

        var hideFreeplayCheck = new PsychUICheckBox(280, 116, "Ocultar en Freeplay", 200);
        hideFreeplayCheck.checked = hideFreeplay;
        hideFreeplayCheck.onClick = function() { hideFreeplay = hideFreeplayCheck.checked; };
        tabData.menu.add(hideFreeplayCheck);

        var lbl5 = new FlxText(10, 156, 200, "Dificultades declaradas:", 14);
        lbl5.color = FlxColor.WHITE;
        tabData.menu.add(lbl5);
        var diffInput = new PsychUIInputText(220, 152, 180, difficulties, 14);
        diffInput.onChange = function(_, cur) { difficulties = cur; };
        tabData.menu.add(diffInput);

        var info = new FlxText(10, 190, 700, "El color de Freeplay y weekCharacters se pueden ajustar directo en el JSON exportado — no editables acá por simplicidad.", 13);
        info.color = EditorTheme.COL_TEXT_DIM;
        tabData.menu.add(info);
    }

    function buildSongsTab():Void
    {
        var labels = [for (s in songs) s.name];
        radioSongs = new PsychUIRadioGroup(10, 10, labels, 22, 8, false, 200);
        radioSongs.onClick = function() { onSongSelect(); };
        tabSongs.menu.add(radioSongs);

        var btnAdd = new PsychUIButton(10, 200, "+ Agregar canción", function() {
            songs.push({name: "newsong", character: "bf", color: [255, 255, 255]});
            curSong = songs.length - 1;
            refreshSongList();
            onSongSelect();
        }, 170, 24);
        tabSongs.menu.add(btnAdd);

        var btnDel = new PsychUIButton(190, 200, "Quitar seleccionada", function() {
            if (songs.length <= 1) return;
            songs.splice(curSong, 1);
            if (curSong >= songs.length) curSong = songs.length - 1;
            refreshSongList();
            onSongSelect();
        }, 170, 24);
        tabSongs.menu.add(btnDel);

        var lbl1 = new FlxText(240, 10, 200, "Nombre (carpeta del chart):", 14);
        lbl1.color = FlxColor.WHITE;
        tabSongs.menu.add(lbl1);
        inputSongName = new PsychUIInputText(240, 32, 220, "", 14);
        inputSongName.onChange = function(_, cur) { if (songs.length > 0) { songs[curSong].name = cur; refreshSongList(); } };
        tabSongs.menu.add(inputSongName);

        var lbl2 = new FlxText(240, 66, 220, "Personaje (ícono en Freeplay):", 14);
        lbl2.color = FlxColor.WHITE;
        tabSongs.menu.add(lbl2);
        inputSongChar = new PsychUIInputText(240, 88, 220, "", 14);
        inputSongChar.onChange = function(_, cur) { if (songs.length > 0) songs[curSong].character = cur; };
        tabSongs.menu.add(inputSongChar);

        var note = new FlxText(240, 122, 400, "El orden de esta lista es el orden real en que se juegan en Story Mode.", 13);
        note.color = EditorTheme.COL_TEXT_DIM;
        tabSongs.menu.add(note);
    }

    public function UIEvent(id:String, sender:Dynamic):Void {}

    function refreshSongList():Void
    {
        radioSongs.labels = [for (s in songs) s.name];
        radioSongs.checked = curSong;
    }

    function onSongSelect():Void
    {
        if (songs.length == 0) return;
        curSong = radioSongs.checked >= 0 ? radioSongs.checked : 0;
        inputSongName.text = songs[curSong].name;
        inputSongChar.text = songs[curSong].character;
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
        }
    }

    function buildWeekData():WeekDataFile
    {
        var songsArr:Array<Array<Dynamic>> = [];
        for (s in songs) songsArr.push([s.name, s.character, s.color]);

        return {
            weekName: weekName, storyName: storyName, songs: songsArr, weekBackground: weekBackground,
            weekCharacters: ["", "", ""], difficulties: difficulties, hideStoryMode: hideStoryMode,
            hideFreeplay: hideFreeplay, hiddenUntilUnlocked: hiddenUntilUnlocked, startUnlocked: startUnlocked,
            weekBefore: weekBefore, freeplayColor: freeplayColor
        };
    }

    function saveWeek():Void
    {
        try
        {
            var dir = "weeks_export";
            if (!FileSystem.exists(dir)) FileSystem.createDirectory(dir);
            var safeName = weekName.trim().length > 0 ? weekName.trim() : "week1";
            var path = '$dir/$safeName.json';
            File.saveContent(path, Json.stringify(buildWeekData(), null, "\t"));
            showStatus('✓ Guardado en $path — ${songs.length} canciones', false);
        }
        catch (e:Dynamic) { showStatus('✗ Error al guardar: $e', true); }
    }

    function loadWeek():Void
    {
        try
        {
            var dir = "weeks_export";
            if (!FileSystem.exists(dir)) { showStatus("No hay semanas exportadas para cargar.", true); return; }
            var files = FileSystem.readDirectory(dir);
            if (files.length == 0) { showStatus("Carpeta weeks_export vacía.", true); return; }

            var content = File.getContent(dir + "/" + files[0]);
            var data:WeekDataFile = cast Json.parse(content);

            weekName = data.weekName != null ? data.weekName : weekName;
            storyName = data.storyName != null ? data.storyName : storyName;
            weekBackground = data.weekBackground != null ? data.weekBackground : "";
            weekBefore = data.weekBefore != null ? data.weekBefore : "";
            difficulties = data.difficulties != null ? data.difficulties : "Normal";
            hideStoryMode = data.hideStoryMode == true;
            hideFreeplay = data.hideFreeplay == true;
            hiddenUntilUnlocked = data.hiddenUntilUnlocked == true;
            startUnlocked = data.startUnlocked != false;
            freeplayColor = (data.freeplayColor != null && data.freeplayColor.length >= 3) ? data.freeplayColor : [255, 255, 255];

            songs = [];
            if (data.songs != null)
                for (s in data.songs)
                {
                    var name = s.length > 0 ? Std.string(s[0]) : "song";
                    var character = s.length > 1 ? Std.string(s[1]) : "bf";
                    var color = (s.length > 2 && Std.isOfType(s[2], Array)) ? cast(s[2], Array<Dynamic>).map(function(v) return Std.int(v)) : [255, 255, 255];
                    songs.push({name: name, character: character, color: color});
                }
            if (songs.length == 0) songs.push({name: "song1", character: "bf", color: [255, 255, 255]});
            curSong = 0;

            refreshSongList();
            onSongSelect();
            rebuildDataFields();
            showStatus('✓ Cargado: ${files[0]}', false);
        }
        catch (e:Dynamic) { showStatus('✗ Error al cargar: $e', true); }
    }

    /** Reconstruye la pestaña de Datos con los valores recién cargados — más simple que sincronizar cada widget individualmente. */
    function rebuildDataFields():Void
    {
        // clear() de FlxTypedGroup NO acepta parámetros y NO destruye los
        // objetos que contenía (solo los saca del grupo) — sin destruir
        // cada widget manualmente antes, quedarían huérfanos en memoria
        // (fuga real cada vez que se cargara otra semana).
        for (child in tabData.menu.members)
            if (child != null) child.destroy();
        tabData.menu.clear();
        buildDataTab();
    }

    function showStatus(msg:String, isError:Bool):Void
    {
        txtStatus.text = msg;
        txtStatus.color = isError ? EditorTheme.COL_WARN : EditorTheme.COL_OK;
        statusTimer = 4.0;
    }
}
