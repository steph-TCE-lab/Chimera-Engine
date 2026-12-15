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

class WeekEditorState extends FlxState implements PsychUIEvent
{
    var fileName:String = "week1";
    var baseline:String = "";
    var syncing:Bool = false;
    var songColorInput:PsychUIInputText;
    var alternateIconInput:PsychUIInputText;
    var freeplayColorInput:PsychUIInputText;
    var songColorPreview:FlxSprite;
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

    var songs:Array<{name:String, character:String, color:Array<Int>, ?raw:Array<Dynamic>, ?colorSlot:Int}> = [];
    var curSong:Int = 0;
    var originalWeek:Dynamic = null;
    var weekCharacters:Array<String> = ["", "", ""];

    var box:PsychUIBox;
    var tabData:PsychUITab;
    var tabSongs:PsychUITab;

    var radioSongs:PsychUIRadioGroup;
    var lastSongScroll:Int = -1;
    var inputSongName:PsychUIInputText;
    var inputSongChar:PsychUIInputText;

    var txtStatus:FlxText;
    var statusTimer:Float = 0;

    override public function create():Void
    {
        super.create();
        chimera.backend.AudioManager.ensureMenuMusic("music/Tea Time", 0.6);
        FlxG.autoPause = false;
        FlxG.mouse.visible = true;

        add(ChartEditorTheme.buildBackground());

        songs.push({name: "song1", character: "bf", color: [255, 255, 255]});

        buildTopBar();
        buildBox();
        ChartEditorTheme.styleState(this);
        baseline = snapshot();
    }

    function buildTopBar():Void
    {
        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        var topBar = new FlxSprite(0, 0).makeGraphic(FlxG.width, 56, ChartEditorTheme.COL_BG);
        add(topBar);
        var topLine = new FlxSprite(0, 56).makeGraphic(FlxG.width, 3, ChartEditorTheme.COL_PANEL_EDGE);
        add(topLine);

        var title = new FlxText(20, 8, 900, "EDITOR DE SEMANAS", 28);
        title.setFormat(Paths.font("vcr.ttf"), 28, ChartEditorTheme.COL_ACCENT, FlxTextAlign.LEFT);
        title.bold = true;
        add(title);

        var subtitle = new FlxText(20, FlxG.height - 22, FlxG.width - 40, "Define una semana de Story Mode / grupo de canciones para Freeplay", 15);
        subtitle.setFormat(font, 12, ChartEditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
        add(subtitle);

        txtStatus = new FlxText(20, FlxG.height - 54, FlxG.width - 40, "", 16);
        txtStatus.setFormat(font, 16, ChartEditorTheme.COL_OK, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        add(txtStatus);

        var btnSave = new PsychUIButton(FlxG.width - 320, 16, "Guardar", saveWeek, 130, 30);
        add(btnSave);
        var btnLoad = new PsychUIButton(FlxG.width - 180, 16, "Cargar", loadWeek, 90, 30);
        add(btnLoad);
        var btnExit = new PsychUIButton(FlxG.width - 80, 16, "Salir", requestExit, 60, 30);
        add(btnExit);
    }

    function buildBox():Void
    {
        box = new PsychUIBox(20, 76, FlxG.width - 40, FlxG.height - 130, ["Datos de la Semana", "Canciones"]);
        add(box);
        box.canMove = false; box.canMinimize = false;
        box.tabHeight = 28;
        box.updateTabs();

        tabData = box.tabs[0];
        tabSongs = box.tabs[1];

        buildDataTab();
        buildSongsTab();

        box.selectedIndex = 0;
        onSongSelect();
    }

    function buildDataTab():Void
    {
        var lbl1 = new FlxText(10, 10, 130, "Nombre semana:", 14);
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

        addField(tabData,10,204,"Archivo (sin .json):",fileName,function(value) fileName=value);
        freeplayColorInput=addField(tabData,10,252,"Color Freeplay RGB:",hexColor(freeplayColor),function(value) {
            var color=parseColor(value); if(color!=null) freeplayColor=color;
        });
        for(i in 0...3) {
            var index=i;
            addField(tabData,10,300+i*48,["Personaje oponente:","Personaje jugador:","Personaje acompañante:"][i],weekCharacters[i],function(value) weekCharacters[index]=value);
        }
        addField(tabData,530,300,"Arte Historia (ID):",originalWeek!=null && Reflect.hasField(originalWeek,"characterName") ? Std.string(originalWeek.characterName) : "",function(value) {
            if(originalWeek==null) originalWeek={};Reflect.setField(originalWeek,"characterName",value);
        });
        var info = new FlxText(10,458,FlxG.width-100,"Exporta una copia a weeks_export. Para instalarla, cópiala a weeks/ del mod source.\nLos personajes son IDs de Historia; un campo vacío los oculta según el menú del mod.",13);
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
        inputSongName.onChange = function(_, cur) { if (!syncing && songs.length > 0) { songs[curSong].name = cur; refreshSongList(); } };
        tabSongs.menu.add(inputSongName);

        var lbl2 = new FlxText(240, 66, 220, "Personaje (ícono en Freeplay):", 14);
        lbl2.color = FlxColor.WHITE;
        tabSongs.menu.add(lbl2);
        inputSongChar = new PsychUIInputText(240, 88, 220, "", 14);
        inputSongChar.onChange = function(_, cur) { if (!syncing && songs.length > 0) songs[curSong].character = cur; };
        tabSongs.menu.add(inputSongChar);

        var note = new FlxText(240,122,600,"El orden de esta lista es el orden de juego en Historia.",13);
        tabSongs.menu.add(note);
        button(tabSongs,240,160,"Subir",function() moveSong(-1));
        button(tabSongs,390,160,"Bajar",function() moveSong(1));
        songColorInput=addField(tabSongs,240,240,"Color canción RGB:","FFFFFF",function(value) {
            var color=parseColor(value);
            if(!syncing && color!=null && curSong<songs.length) {songs[curSong].color=color; songColorPreview.color=FlxColor.fromRGB(color[0],color[1],color[2]);}
        });
        alternateIconInput=addField(tabSongs,240,300,"Icono alterno:","",function(value) {
            if(curSong>=songs.length) return;var song=songs[curSong];
            if(song.raw==null) song.raw=[song.name,song.character];
            song.raw[2]=value;song.colorSlot=3;
        });
        songColorPreview=new FlxSprite(730,240).makeGraphic(90,32,FlxColor.WHITE);
        tabSongs.menu.add(songColorPreview);
    }

    public function UIEvent(id:String, sender:Dynamic):Void {}

    function refreshSongList():Void
    {
        radioSongs.labels = [for (s in songs) s.name];
        if (curSong < radioSongs.curScroll) radioSongs.curScroll = curSong;
        else if (curSong >= radioSongs.curScroll + radioSongs.radios.length)
            radioSongs.curScroll = curSong - radioSongs.radios.length + 1;
        radioSongs.checked = curSong - radioSongs.curScroll;
        ChartEditorTheme.styleWidget(radioSongs);
    }

    function onSongSelect():Void
    {
        if (songs.length == 0) return;
        curSong = radioSongs.checked >= 0 ? radioSongs.curScroll + radioSongs.checked : curSong;
        if (curSong < 0 || curSong >= songs.length) return;
        syncing = true;
        inputSongName.text = songs[curSong].name;
        inputSongChar.text = songs[curSong].character;
        alternateIconInput.text=songs[curSong].colorSlot==3 ? Std.string(songs[curSong].raw[2]) : "";
        songColorInput.text=hexColor(songs[curSong].color);
        var c=songs[curSong].color; songColorPreview.color=FlxColor.fromRGB(c[0],c[1],c[2]);
        syncing = false;
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        if (radioSongs != null && radioSongs.curScroll != lastSongScroll)
        {
            lastSongScroll = radioSongs.curScroll;
            var selectedRow = curSong - radioSongs.curScroll;
            radioSongs.checked = selectedRow >= 0 && selectedRow < radioSongs.radios.length ? selectedRow : -1;
        }
        if (subState != null || PsychUIInputText.focusOn != null) return;

        if (statusTimer > 0)
        {
            statusTimer -= elapsed;
            if (statusTimer <= 0) txtStatus.text = "";
        }

        if (FlxG.keys.justPressed.ESCAPE) requestExit();
        if (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S) saveWeek();
    }

    function buildWeekData():WeekDataFile
    {
        var songsArr:Array<Array<Dynamic>> = [];
        for (s in songs) {
            var entry:Array<Dynamic> = s.raw!=null ? cast Json.parse(Json.stringify(s.raw)) : [];
            entry[0]=s.name;entry[1]=s.character;entry[s.colorSlot==3 ? 3 : 2]=s.color.copy();songsArr.push(entry);
        }

        var edited:WeekDataFile = {
            weekName: weekName, storyName: storyName, songs: songsArr, weekBackground: weekBackground,
            weekCharacters: weekCharacters.copy(), difficulties: difficulties, hideStoryMode: hideStoryMode,
            hideFreeplay: hideFreeplay, hiddenUntilUnlocked: hiddenUntilUnlocked, startUnlocked: startUnlocked,
            weekBefore: weekBefore, freeplayColor: freeplayColor
        };
        return cast EditorFileTools.merge(originalWeek, edited);
    }

    function saveWeek():Void
    {
        try
        {
            var dir = "weeks_export";
            if (!FileSystem.exists(dir)) FileSystem.createDirectory(dir);
            var safeName = EditorFileTools.safeName(fileName);
            var path = '$dir/$safeName.json';
            if(parseColor(songColorInput.text)==null || parseColor(freeplayColorInput.text)==null) throw "Color RGB: escribe seis dígitos hexadecimales (ejemplo FF66AA).";
            validateWeek(buildWeekData());
            for(song in songs) if(song.name.trim().length==0) throw "Hay una canción sin nombre.";
            var contents=Json.stringify(buildWeekData(),null,"\t");
            function write():Void {
                try {File.saveContent(path,contents);baseline=snapshot();showStatus('Guardado: $path (${songs.length} canciones)',false);}
                catch(e:Dynamic) showStatus('Error al guardar: $e',true);
            }
            if(FileSystem.exists(path)) {
                var panel=new EditorQuickPanel("Reemplazar semana");panel.setSaveStyle(path);
                panel.addButton("Reemplazar",ChartEditorTheme.COL_WARN,function() {closeSubState();write();});
                panel.addButton("Cancelar",ChartEditorTheme.COL_TEXT_DIM,function() closeSubState());openPanel(panel);
            } else write();
        }
        catch (e:Dynamic) { showStatus('✗ Error al guardar: $e', true); }
    }

    function loadWeek():Void
    {
        protectChanges(chooseWeek);
    }

    function chooseWeek():Void
    {
        EditorFileTools.choose(this, "Cargar semana", ["weeks_export", "weeks", "assets/weeks", "assets/data/weeks",
            Paths.modFolderPath("weeks"), Paths.modFolderPath("data/weeks")], loadWeekFile,
            function(message) showStatus(message, true));
    }

    function loadWeekFile(path:String):Void
    {
        try
        {
            var content = File.getContent(path);
            var data:WeekDataFile = validateWeek(Json.parse(content));

            if (data == null || !Std.isOfType(data.songs, Array) || !Std.isOfType(data.weekName, String)) throw "El archivo no es una semana válida.";
            var parsedSongs:Array<{name:String, character:String, color:Array<Int>, ?raw:Array<Dynamic>, ?colorSlot:Int}> = [];
            for (entry in data.songs)
            {
                if (entry == null || entry.length == 0 || !Std.isOfType(entry[0], String)) throw "Canción inválida.";
                var color:Array<Int> = [255, 255, 255];
                var slot=entry.length>2 && Std.isOfType(entry[2],String) ? 3 : 2;
                if (entry.length > slot && Std.isOfType(entry[slot], Array) && (cast entry[slot]:Array<Dynamic>).length >= 3)
                    color = [for (i in 0...3) Std.int(Math.max(0, Math.min(255, EditorFileTools.number(entry[slot][i], "Color"))))];
                parsedSongs.push({name: entry[0], character: entry.length > 1 && Std.isOfType(entry[1], String) ? entry[1] : "bf", color:color, raw:cast Json.parse(Json.stringify(entry)), colorSlot:slot});
            }
            if (data.weekCharacters != null && !Std.isOfType(data.weekCharacters, Array)) throw "weekCharacters debe ser una lista.";
            originalWeek = Json.parse(content);
            fileName=haxe.io.Path.withoutExtension(haxe.io.Path.withoutDirectory(path));
            weekCharacters = data.weekCharacters != null ? data.weekCharacters.copy() : ["", "", ""];
            weekName = data.weekName;
            storyName = data.storyName != null ? data.storyName : data.weekName;
            weekBackground = data.weekBackground != null ? data.weekBackground : "";
            weekBefore = data.weekBefore != null ? data.weekBefore : "";
            difficulties = data.difficulties != null ? data.difficulties : "Normal";
            hideStoryMode = data.hideStoryMode == true;
            hideFreeplay = data.hideFreeplay == true;
            hiddenUntilUnlocked = data.hiddenUntilUnlocked == true;
            startUnlocked = data.startUnlocked != false;
            freeplayColor = (data.freeplayColor != null && data.freeplayColor.length >= 3) ? data.freeplayColor : [255, 255, 255];

            songs = parsedSongs;
            if (songs.length == 0) songs.push({name: "song1", character: "bf", color: [255, 255, 255]});
            curSong = 0;

            refreshSongList();
            onSongSelect();
            rebuildDataFields();
            baseline=snapshot();
            showStatus('✓ Cargado: $path', false);
        }
        catch (e:Dynamic) { showStatus('✗ Error al cargar: $e', true); }
    }

    function rebuildDataFields():Void
    {
        // FlxTypedGroup.clear() solo saca los miembros del grupo, no los destruye: se destruyen a mano para no dejarlos huérfanos.
        for (child in tabData.menu.members)
            if (child != null) child.destroy();
        tabData.menu.clear();
        buildDataTab();
        ChartEditorTheme.styleWidget(box);
    }

    function addField(tab:PsychUITab,x:Float,y:Float,label:String,value:String,change:String->Void):PsychUIInputText {
        var title=new FlxText(x,y,210,label,14);title.font=Paths.font("vcr.ttf");tab.menu.add(title);
        var field=new PsychUIInputText(x+215,y-4,230,value,14);
        field.onChange=function(_,text) {if(!syncing) change(text);};tab.menu.add(field);return field;
    }
    function button(tab:PsychUITab,x:Float,y:Float,label:String,action:Void->Void):Void {
        tab.menu.add(new PsychUIButton(x,y,label,action,140,28));
    }
    function hexColor(color:Array<Int>):String return StringTools.hex((color[0]<<16)|(color[1]<<8)|color[2],6);
    function parseColor(value:String):Array<Int> {
        var pattern=~/^[0-9a-fA-F]{6}$/;
        if(!pattern.match(value)) return null;
        var color=Std.parseInt("0x"+value);return [(color>>16)&255,(color>>8)&255,color&255];
    }
    function moveSong(direction:Int):Void {
        var target=curSong+direction;if(target<0 || target>=songs.length) return;
        var song=songs[curSong];songs[curSong]=songs[target];songs[target]=song;curSong=target;
        refreshSongList();onSongSelect();
    }
    function snapshot():String return fileName+"|"+Json.stringify(buildWeekData())+"|"+(songColorInput!=null && parseColor(songColorInput.text)==null ? songColorInput.text : "")+"|"+(freeplayColorInput!=null && parseColor(freeplayColorInput.text)==null ? freeplayColorInput.text : "");
    function openPanel(panel:EditorQuickPanel):Void {panel.setOpener(this);openSubState(panel);}
    function protectChanges(action:Void->Void):Void {
        if(snapshot()==baseline) {action();return;}
        var panel=new EditorQuickPanel("Cambios sin guardar");panel.setSaveStyle("Cancela para guardar una copia antes de continuar.");
        panel.addButton("Descartar y continuar",ChartEditorTheme.COL_WARN,function() {closeSubState();action();});
        panel.addButton("Cancelar",ChartEditorTheme.COL_OK,function() closeSubState());openPanel(panel);
    }
    function requestExit():Void {
        protectChanges(function() CustomFadeTransition.fadeOutIn(.3,.3,0xFF292337,function() FlxG.switchState(()->new EditorsMenuState())));
    }
    static function validateWeek(raw:Dynamic):WeekDataFile {
        if(raw==null || !Std.isOfType(raw.weekName,String) || !Std.isOfType(raw.songs,Array)) throw "Semana inválida.";
        for(key in ["storyName","weekBackground","weekBefore","difficulties"])
            if(Reflect.field(raw,key)!=null && !Std.isOfType(Reflect.field(raw,key),String)) throw key+": se esperaba texto.";
        for(key in ["hideStoryMode","hideFreeplay","hiddenUntilUnlocked","startUnlocked"])
            if(Reflect.field(raw,key)!=null && !Std.isOfType(Reflect.field(raw,key),Bool)) throw key+": se esperaba booleano.";
        if((cast raw.songs:Array<Dynamic>).length==0) throw "La semana no contiene canciones.";
        for(entry in (cast raw.songs:Array<Dynamic>)) {
            if(!Std.isOfType(entry,Array) || (cast entry:Array<Dynamic>).length==0 || !Std.isOfType(entry[0],String) || StringTools.trim(entry[0]).length==0) throw "Canción inválida.";
            if(entry[1]!=null && !Std.isOfType(entry[1],String)) throw "Icono de canción inválido.";
            if(Std.isOfType(entry[2],String)) {if(entry[3]!=null) validateColor(entry[3]);}
            else if(entry[2]!=null) validateColor(entry[2]);
        }
        if(raw.freeplayColor!=null) validateColor(raw.freeplayColor);
        if(raw.weekCharacters!=null) {
            if(!Std.isOfType(raw.weekCharacters,Array) || (cast raw.weekCharacters:Array<Dynamic>).length<3) throw "weekCharacters necesita tres IDs.";
            for(value in (cast raw.weekCharacters:Array<Dynamic>)) if(!Std.isOfType(value,String)) throw "ID de personaje inválido.";
        }
        return cast raw;
    }
    static function validateColor(value:Dynamic):Void {
        if(!Std.isOfType(value,Array) || (cast value:Array<Dynamic>).length<3) throw "Color RGB inválido.";
        for(i in 0...3) {var n=EditorFileTools.number(value[i],"Color");if(n<0 || n>255 || n!=Math.floor(n)) throw "Color: usa enteros de 0 a 255.";}
    }

    function showStatus(msg:String, isError:Bool):Void
    {
        txtStatus.text = msg;
        txtStatus.color = isError ? ChartEditorTheme.COL_WARN : ChartEditorTheme.COL_OK;
        statusTimer = 4.0;
    }
}
