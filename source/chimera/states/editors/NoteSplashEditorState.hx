package chimera.states.editors;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSprite;
import flixel.FlxCamera;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import haxe.Json;
import sys.FileSystem;
import sys.io.File;
import chimera.backend.Paths;
import chimera.backend.Mods;
import chimera.objects.Note;
import chimera.objects.StrumNote;
import chimera.objects.NoteSplash;
import chimera.objects.NoteSplash.NoteSplashConfig;
import chimera.objects.NoteSplash.NoteSplashColumnConfig;
import chimera.ui.PsychUIBox;
import chimera.ui.PsychUITab;
import chimera.ui.PsychUIButton;
import chimera.ui.PsychUIInputText;
import chimera.ui.PsychUINumericStepper;
import chimera.ui.PsychUICheckBox;
import chimera.ui.CustomFadeTransition;
using StringTools;

class NoteSplashEditorState extends FlxState
{
    var camHUD:FlxCamera;
    var camPreview:FlxCamera;
    var box:PsychUIBox;
    var tabGeneral:PsychUITab;
    var tabColumn:PsychUITab;
    var tabSimple:PsychUITab;
    var markers:Array<FlxSprite> = [];
    var markerLabels:Array<FlxText> = [];
    var splashes:Array<NoteSplash> = [];
    var simplePreviews:Array<{sprite:FlxSprite,time:Float,sx:Float,sy:Float,baseY:Float,jump:Float,angle:Float}> = [];
    var skinName:String = "noteSplashes";
    var simpleImageName:String = "note";
    var scale:Float = 0.9;
    var fps:Int = 24;
    var alpha:Float = 1;
    var offset:Array<Float> = [58,55];
    var colorNames:Array<String> = ["purple","blue","green","red"];
    var tintColors:Array<Int> = [0xFFFFFF,0xFFFFFF,0xFFFFFF,0xFFFFFF];
    var framePrefix:String = "note splash " + "$" + "colorName 1";
    var columns:Array<NoteSplashColumnConfig> = [];
    var originalConfig:Dynamic = null;
    var baseline:String = "";
    var currentColumn:Int = 0;
    var skins:Array<String> = [];
    var markerSimple:Bool = false;
    var lastTab:Int = -1;
    var widgetSync:Bool = false;
    var previewDelay:Float = -1;
    var paused:Bool = false;
    var leaving:Bool = false;
    var copiedOffset:Array<Float> = null;
    var indicesError:String = null;
    var statusTime:Float = 0;
    var txtStatus:FlxText;
    var txtSelection:FlxText;
    var txtColumn:FlxText;
    var txtScan:FlxText;
    var inputSkin:PsychUIInputText;
    var inputPrefix:PsychUIInputText;
    var stepScale:PsychUINumericStepper;
    var stepFPS:PsychUINumericStepper;
    var stepAlpha:PsychUINumericStepper;
    var stepX:PsychUINumericStepper;
    var stepY:PsychUINumericStepper;
    var ownColumn:PsychUICheckBox;
    var inputColor:PsychUIInputText;
    var inputTint:PsychUIInputText;
    var inputColumnPrefix:PsychUIInputText;
    var inputIndices:PsychUIInputText;
    var colX:PsychUINumericStepper;
    var colY:PsychUINumericStepper;
    var minFPS:PsychUINumericStepper;
    var maxFPS:PsychUINumericStepper;
    static final DIRECTIONS = ["Izquierda","Abajo","Arriba","Derecha"];

    override public function create():Void
    {
        super.create();
        chimera.backend.AudioManager.ensureMenuMusic("music/Tea Time",0.6);
        FlxG.mouse.visible = true;
        FlxG.autoPause = false;
        var boxY = Std.int(Math.max(390,FlxG.height-308));
        camPreview = new FlxCamera(20,104,FlxG.width-40,boxY-126,1);
        camPreview.bgColor = 0xFF514A55;
        camHUD = new FlxCamera();
        camHUD.bgColor.alpha = 0;
        FlxG.cameras.add(camPreview,false);
        FlxG.cameras.add(camHUD,false);
        add(ChartEditorTheme.buildBackground());
        addHUD(new FlxSprite().makeGraphic(FlxG.width,76,ChartEditorTheme.COL_BG));
        label(20,32,FlxG.width-410,"EDITOR DE NOTE SPLASH",28,true);
        txtSelection = label(20,80,FlxG.width-40,"",13);
        txtStatus = label(20,FlxG.height-55,FlxG.width-40,"",14);
        label(20,FlxG.height-26,FlxG.width-40,"1-4: dirección   ESPACIO: probar   FLECHAS: offset   CTRL C/V/R: copiar/pegar/reset   P: pausa   F1: ayuda",12);
        button(null,FlxG.width-380,28,"Guardar",saveSkin,110);
        button(null,FlxG.width-260,28,"Cargar",function() loadSkin(),110);
        button(null,FlxG.width-140,28,"Salir",requestExit,120);
        box = new PsychUIBox(20,boxY,FlxG.width-40,248,["Atlas / general","Animación por columna","Referencia simple"]);
        box.cameras = [camHUD];
        box.canMove = false; box.canMinimize = false;
        box.tabHeight = 26;
        box.updateTabs();
        add(box);
        tabGeneral = box.tabs[0]; tabColumn = box.tabs[1]; tabSimple = box.tabs[2];
        buildGeneral(); buildColumn(); buildSimple();
        scanSkins();
        loadSkin(false);
        box.selectedIndex = skins.length==0 ? 2 : 0;
        rebuildMarkers();
        ChartEditorTheme.styleState(this);
    }

    function addHUD<T:FlxSprite>(sprite:T):T { sprite.cameras=[camHUD]; add(sprite); return sprite; }
    function label(x:Float,y:Float,width:Float,value:String,size:Int,heading:Bool=false):FlxText
    {
        var t = new FlxText(x,y,width,value,size);
        t.setFormat(Paths.font(heading ? "vcr.ttf" : "vcr.ttf"),size,heading ? ChartEditorTheme.COL_ACCENT : ChartEditorTheme.COL_TEXT);
        t.bold = heading;
        return addHUD(t);
    }
    function text(tab:PsychUITab,x:Float,y:Float,width:Float,value:String,size:Int=13):FlxText
    {
        var t = new FlxText(x,y,width,value,size);
        t.setFormat(Paths.font("vcr.ttf"),size,0xFF161216); tab.menu.add(t); return t;
    }
    function button(tab:PsychUITab,x:Float,y:Float,value:String,action:Void->Void,width:Int=130):Void
    {
        var b = new PsychUIButton(x,y,value,action,width,26);
        if(tab==null) addHUD(b); else tab.menu.add(b);
    }
    function input(tab:PsychUITab,x:Float,y:Float,width:Int,value:String,change:String->Void):PsychUIInputText
    {
        var field = new PsychUIInputText(x,y,width,value,13);
        field.onChange=function(_,current) { if(!widgetSync) change(current); };
        tab.menu.add(field); return field;
    }
    function step(tab:PsychUITab,x:Float,y:Float,value:Float,amount:Float,min:Float,max:Float,decimals:Int,change:Float->Void):PsychUINumericStepper
    {
        var field = new PsychUINumericStepper(x,y,amount,value,min,max,decimals,70);
        field.onValueChange=function() { if(!widgetSync) change(field.value); };
        tab.menu.add(field); return field;
    }
    function buildGeneral():Void
    {
        text(tabGeneral,12,10,140,"Atlas (ruta imagen):");
        inputSkin=input(tabGeneral,160,6,400,skinName,function(s) skinName=s);
        button(tabGeneral,580,6,"< Atlas",function() cycleSkin(-1),100);
        button(tabGeneral,690,6,"Atlas >",function() cycleSkin(1),100);
        button(tabGeneral,810,6,"Detectar prefijo",function() detectPrefix(),180);
        text(tabGeneral,12,46,70,"Escala:"); stepScale=step(tabGeneral,90,40,scale,.05,.01,16,2,function(v) {scale=v; queuePreview();});
        text(tabGeneral,220,46,50,"FPS:"); stepFPS=step(tabGeneral,275,40,fps,1,1,240,0,function(v) {fps=Std.int(v); queuePreview();});
        text(tabGeneral,405,46,70,"Alpha:"); stepAlpha=step(tabGeneral,480,40,alpha,.05,0,1,2,function(v) {alpha=v; queuePreview();});
        text(tabGeneral,12,82,80,"Offset X:"); stepX=step(tabGeneral,100,76,offset[0],1,-100000,100000,0,function(v) {offset[0]=v; queuePreview();});
        text(tabGeneral,235,82,80,"Offset Y:"); stepY=step(tabGeneral,325,76,offset[1],1,-100000,100000,0,function(v) {offset[1]=v; queuePreview();});
        text(tabGeneral,12,118,140,"Prefijo general:"); inputPrefix=input(tabGeneral,160,112,610,framePrefix,function(s) {framePrefix=s; queuePreview();});
        txtScan=text(tabGeneral,12,150,FlxG.width-80,"",12);
        button(tabGeneral,12,184,"Probar dirección",function() spawnPreview(currentColumn),170);
        button(tabGeneral,194,184,"Probar todas",testAll,140);
        button(tabGeneral,346,184,"Pausa / seguir",togglePause,150);
        button(tabGeneral,508,184,"Frame -",function() stepFrame(-1),100);
        button(tabGeneral,620,184,"Frame +",function() stepFrame(1),100);
    }
    function buildColumn():Void
    {
        button(tabColumn,12,6,"<",function() selectColumn(currentColumn-1),40);
        button(tabColumn,60,6,">",function() selectColumn(currentColumn+1),40);
        txtColumn=text(tabColumn,115,10,310,"",15);
        ownColumn=new PsychUICheckBox(450,8,"Usar ajustes propios",220);
        ownColumn.onClick=function() {
            if(widgetSync) return;
            if(ownColumn.checked) ensureColumn(); else {while(columns.length<=colorIndex()) columns.push(null); columns[colorIndex()]=null;}
            syncColumn(); queuePreview();
        };
        tabColumn.menu.add(ownColumn);
        text(tabColumn,12,46,130,"Nombre de color:"); inputColor=input(tabColumn,150,40,180,"",function(s) {colorNames[colorIndex()]=s; queuePreview();});
        text(tabColumn,360,46,90,"Tinte RGB:"); inputTint=input(tabColumn,450,40,100,"FFFFFF",function(s) {
            if(s.length==6 && ~/^[0-9a-fA-F]{6}$/.match(s)) {tintColors[colorIndex()]=Std.parseInt("0x"+s); queuePreview();}
        }); inputTint.customFilterPattern=~/[^0-9a-fA-F]/g; inputTint.maxLength=6;
        button(tabColumn,570,40,"Sin tinte",function() {tintColors[colorIndex()]=0xFFFFFF; syncColumn(); queuePreview();},130);
        text(tabColumn,12,82,130,"Prefijo propio:"); inputColumnPrefix=input(tabColumn,150,76,550,"",function(s) {ensureColumn().prefix=s; queuePreview();});
        text(tabColumn,12,118,70,"FPS min:"); minFPS=step(tabColumn,90,112,24,1,1,240,0,function(v) setRange(0,Std.int(v)));
        text(tabColumn,225,118,80,"FPS max:"); maxFPS=step(tabColumn,315,112,24,1,1,240,0,function(v) setRange(1,Std.int(v)));
        text(tabColumn,450,118,80,"Offset X:"); colX=step(tabColumn,540,112,58,1,-100000,100000,0,function(v) {ensureColumn().offset[0]=v; queuePreview();});
        text(tabColumn,675,118,80,"Offset Y:"); colY=step(tabColumn,765,112,55,1,-100000,100000,0,function(v) {ensureColumn().offset[1]=v; queuePreview();});
        text(tabColumn,12,154,130,"Índices (opcional):"); inputIndices=input(tabColumn,150,148,550,"",function(s) {
            try {var parsed=parseIndices(s); ensureColumn().indices=parsed; indicesError=null; queuePreview();}
            catch(e:Dynamic) {indicesError=Std.string(e); showStatus(indicesError,true);}
        });
        button(tabColumn,12,184,"Probar",function() spawnPreview(currentColumn),100);
        button(tabColumn,124,184,"Copiar offset",copyOffset,150);
        button(tabColumn,286,184,"Pegar offset",pasteOffset,150);
        button(tabColumn,448,184,"Reset offset",resetOffset,150);
        text(tabColumn,620,188,550,"Vacío = todos los frames del prefijo.",12);
    }
    function buildSimple():Void
    {
        text(tabSimple,12,10,FlxG.width-80,"Referencia del efecto simple de una imagen. No exporta un skin animado; usa las otras pestañas para configurar un atlas.",14);
        text(tabSimple,12,64,160,"Imagen de referencia:");
        input(tabSimple,185,58,400,simpleImageName,function(s) simpleImageName=s);
        button(tabSimple,610,58,"Aplicar imagen",rebuildMarkers,170);
        text(tabSimple,12,112,FlxG.width-80,"El preview reproduce escala, salto, giro y desvanecido del efecto simple de PlayState; no exporta ajustes de atlas.",13);
        button(tabSimple,12,160,"Probar las cuatro",testAll,180);
        button(tabSimple,204,160,"Pausa / seguir",togglePause,160);
    }
    function colorIndex():Int return ((Note.skinData(currentColumn)%colorNames.length)+colorNames.length)%colorNames.length;
    function ensureColumn():NoteSplashColumnConfig
    {
        var i=colorIndex(); while(columns.length<=i) columns.push(null);
        if(columns[i]==null) columns[i]={prefix:framePrefix,offset:offset.copy(),fpsRange:[fps,fps],indices:[]};
        var c=columns[i];
        if(c.offset==null) c.offset=offset.copy();
        if(c.fpsRange==null) c.fpsRange=[fps,fps];
        if(c.indices==null) c.indices=[];
        if(ownColumn!=null) ownColumn.checked=true;
        return c;
    }
    function setRange(index:Int,value:Int):Void
    {
        var range=ensureColumn().fpsRange; range[index]=value;
        if(range[0]>range[1]) range[1-index]=value;
        syncColumn(); queuePreview();
    }
    function parseIndices(value:String):Array<Int>
    {
        var list:Array<Int>=[]; if(value.trim().length==0) return list;
        for(token in value.split(",")) {
            var clean=token.trim(); var pattern=~/^[0-9]+$/; if(!pattern.match(clean)) throw "Índices: usa enteros separados por comas.";
            var n=Std.parseInt(clean); if(n==null || n<0 || n>100000 || list.length>=512) throw "Índice fuera de rango.";
            list.push(n);
        }
        return list;
    }
    function syncColumn():Void
    {
        if(txtColumn==null) return;
        widgetSync=true; indicesError=null;
        var i=colorIndex(); var c=i<columns.length ? columns[i] : null;
        txtColumn.text='${currentColumn+1}: ${DIRECTIONS[currentColumn]}';
        ownColumn.checked=c!=null;
        inputColor.text=colorNames[i]; inputTint.text=StringTools.hex(tintColors[i],6);
        inputColumnPrefix.text=c!=null && c.prefix!=null ? c.prefix : framePrefix;
        var off=c!=null && c.offset!=null ? c.offset : offset;
        var range=c!=null && c.fpsRange!=null ? c.fpsRange : [fps,fps];
        colX.value=off[0]; colY.value=off[1]; minFPS.value=range[0]; maxFPS.value=range[1];
        inputIndices.text=c!=null && c.indices!=null ? c.indices.join(",") : "";
        widgetSync=false; refreshSelection();
    }
    function selectColumn(value:Int):Void {currentColumn=(value%4+4)%4; syncColumn();}
    function effectiveOffset():Array<Float> {
        var i=colorIndex(); var c=i<columns.length ? columns[i] : null;
        return c!=null && c.offset!=null ? c.offset : offset;
    }
    function copyOffset():Void {copiedOffset=effectiveOffset().copy(); showStatus("Offset copiado.",false);}
    function pasteOffset():Void {if(copiedOffset==null) return; ensureColumn().offset=copiedOffset.copy(); syncColumn(); queuePreview();}
    function resetOffset():Void {ensureColumn().offset=[0,0]; syncColumn(); queuePreview();}
    function queuePreview():Void {previewDelay=0.15;}
    function buildConfig():NoteSplashConfig {
        return cast EditorFileTools.merge(originalConfig,{scale:scale,fps:fps,alpha:alpha,offset:offset.copy(),
            framePrefix:framePrefix,colorNames:colorNames.copy(),tintColors:tintColors.copy(),columns:columns});
    }
    function snapshot():String return skinName+"|"+Json.stringify(buildConfig());
    function pathForSkin():String {
        var clean=skinName.trim().replace("\\","/"); if(clean.length==0) throw "Escribe la ruta del atlas.";
        for(part in clean.split("/")) EditorFileTools.safeName(part);
        return 'noteSplashes/$clean.json';
    }
    function applyConfig(config:NoteSplashConfig):Void {
        originalConfig=Json.parse(Json.stringify(config));
        scale=config.scale!=null ? config.scale : .9; fps=config.fps!=null ? config.fps : 24;
        alpha=config.alpha!=null ? config.alpha : 1; offset=config.offset!=null ? config.offset.copy() : [58,55];
        framePrefix=config.framePrefix!=null ? config.framePrefix : "note splash "+"$"+"colorName 1";
        colorNames=config.colorNames.copy(); tintColors=config.tintColors.copy(); columns=config.columns!=null ? config.columns : [];
        widgetSync=true; inputSkin.text=skinName; inputPrefix.text=framePrefix;
        stepScale.value=scale; stepFPS.value=fps; stepAlpha.value=alpha; stepX.value=offset[0]; stepY.value=offset[1];
        widgetSync=false; syncColumn(); previewDelay=-1; killPreviews(); baseline=snapshot();
    }
    function loadSkin(guard:Bool=true):Void {
        if(guard) {protectChanges(function() loadSkin(false)); return;}
        try {
            var path=pathForSkin();
            var content=FileSystem.exists(path) ? File.getContent(path) : Paths.exists(path) ? Paths.getTextFromFile(path) : null;
            var config=NoteSplash.validateConfig(content!=null ? Json.parse(content) : {});
            applyConfig(config);
            if(config.framePrefix==null) {detectPrefix(true);baseline=snapshot();}
            NoteSplash.clearConfigCache();
            showStatus(content==null ? "Sin JSON: se preparó una configuración nueva para este atlas." : 'Configuración cargada: $path',false);
        } catch(e:Dynamic) {showStatus('No se cargó el archivo: $e',true);}
    }
    function saveSkin():Void {
        if(box.selectedIndex==2) {showStatus("La referencia simple no se exporta como atlas.",true);return;}
        try {
            if(indicesError!=null) throw indicesError;
            var path=pathForSkin(); var data=NoteSplash.validateConfig(buildConfig()); validateAtlas(data); var contents=Json.stringify(data,null,"\t");
            function write():Void {
                try {FileSystem.createDirectory(haxe.io.Path.directory(path)); File.saveContent(path,contents);
                    NoteSplash.clearConfigCache(); baseline=snapshot(); showStatus('Guardado: $path',false);}
                catch(e:Dynamic) showStatus('Error al guardar: $e',true);
            }
            if(FileSystem.exists(path)) {
                var panel=new EditorQuickPanel("Reemplazar configuración"); panel.setSaveStyle(path);
                panel.addButton("Reemplazar",ChartEditorTheme.COL_WARN,function() {closeSubState();write();});
                panel.addButton("Cancelar",ChartEditorTheme.COL_TEXT_DIM,function() closeSubState()); openPanel(panel);
            } else write();
        } catch(e:Dynamic) showStatus('No se guardó: $e',true);
    }
    function protectChanges(action:Void->Void):Void {
        if(baseline=="" || snapshot()==baseline) {action();return;}
        var panel=new EditorQuickPanel("Hay cambios sin guardar"); panel.setSaveStyle("Puedes cancelar y guardar antes de continuar.");
        panel.addButton("Descartar y continuar",ChartEditorTheme.COL_WARN,function() {closeSubState();action();});
        panel.addButton("Cancelar",ChartEditorTheme.COL_OK,function() closeSubState()); openPanel(panel);
    }
    function requestExit():Void {protectChanges(function() {leaving=true; CustomFadeTransition.fadeOutIn(.3,.3,0xFF292337,function() FlxG.switchState(()->new EditorsMenuState()));});}
    function openPanel(panel:EditorQuickPanel):Void {panel.setOpener(this);panel.setCamera(camHUD);openSubState(panel);}
    function cycleSkin(direction:Int):Void {
        if(skins.length==0) return;
        var index=skins.indexOf(skinName); if(index<0) index=direction>0 ? -1 : 0; var target=skins[((index+direction)%skins.length+skins.length)%skins.length];
        protectChanges(function() {skinName=target;loadSkin(false);});
    }
    function scanSkins():Void {
        var found:Map<String,Bool>=new Map();
        function walk(folder:String,prefix:String,depth:Int):Void {
            if(depth>7 || !FileSystem.exists(folder) || !FileSystem.isDirectory(folder)) return;
            for(name in FileSystem.readDirectory(folder)) {
                var full=folder+"/"+name; var key=prefix+name;
                if(FileSystem.isDirectory(full)) walk(full,key+"/",depth+1);
                else if(name.toLowerCase().endsWith(".xml") && (key.toLowerCase().indexOf("splash")>=0 || key.toLowerCase().indexOf("impact")>=0)) {
                    var asset=key.substr(0,key.length-4);
                    if(FileSystem.exists(folder+"/"+name.substr(0,name.length-4)+".png")) {
                        var usable=key.toLowerCase().indexOf("splash")>=0;
                        if(!usable) try {
                            var xml=File.getContent(full).toLowerCase();
                            usable=xml.indexOf("note impact")>=0 || xml.indexOf("note splash")>=0;
                        } catch(e:Dynamic) {}
                        if(usable) found.set(asset,true);
                    }
                }
            }
        }
        for(root in ["assets/images","assets/shared/images","assets/preload/images"]) try walk(root,"",0) catch(e:Dynamic) {}
        for(mod in Mods.getModsList()) try walk(Mods.getModsFolder()+mod+"/images","",0) catch(e:Dynamic) {}
        skins=[for(key in found.keys()) key]; skins.sort(Reflect.compare);
        if(skins.length>0 && Paths.getSparrowAtlas(skinName)==null) skinName=skins[0];
        txtScan.text='${skins.length} atlas detectados en assets/mods. También puedes escribir una ruta de imagen personalizada.';
    }
    function killPreviews():Void {for(splash in splashes) if(splash!=null) splash.kill(); for(preview in simplePreviews) if(preview!=null) preview.sprite.kill();}
    function rebuildMarkers():Void {
        killPreviews();
        for(marker in markers) {remove(marker,true);marker.destroy();}
        for(label in markerLabels) {remove(label,true);label.destroy();}
        markers=[];markerLabels=[];
        markerSimple=box!=null && box.selectedIndex==2;
        var spacing=Math.min(210,(camPreview.width-60)/4);var first=camPreview.width/2-spacing*1.5;
        var y=camPreview.height*.45;
        for(i in 0...4) {
            var x=first+spacing*i;var marker:FlxSprite;
            marker=new StrumNote(x-32,y,i,0);
            marker.cameras=[camPreview];add(marker);markers.push(marker);
            var title=new FlxText(x-65,y+88,130,'${i+1}: ${DIRECTIONS[i]}',13);
            title.setFormat(Paths.font("vcr.ttf"),13,FlxColor.WHITE,CENTER);title.cameras=[camPreview];title.active=false;
            add(title);markerLabels.push(title);
        }
        refreshSelection();
    }
    function refreshSelection():Void {
        var off=effectiveOffset();
        if(txtSelection!=null) txtSelection.text='${currentColumn+1}: ${DIRECTIONS[currentColumn]} / ${colorNames[colorIndex()]}   Offset: ${off[0]}, ${off[1]}   ${paused ? "PAUSA" : "ESPACIO: probar"}';
        for(i in 0...markerLabels.length) markerLabels[i].color=i==currentColumn ? ChartEditorTheme.COL_ACCENT : FlxColor.WHITE;
    }
    function detectPrefix(quiet:Bool=false):Void {
        var atlas=Paths.getSparrowAtlas(skinName.trim());
        if(atlas==null) {if(!quiet) showStatus("Atlas no encontrado.",true);return;}
        var token="$"+"colorName";
        for(candidate in ["note splash "+token+" 1","note splash "+token+" 2","note impact 1 "+token,"note impact 2 "+token,"note impact 1  "+token,token]) {
            var valid=true;
            for(direction in 0...4) {
                var index=((Note.skinData(direction)%colorNames.length)+colorNames.length)%colorNames.length;
                var prefix=candidate.replace(token,colorNames[index]);var found=false;
                for(frame in atlas.frames) if(frame.name!=null && frame.name.startsWith(prefix)) {found=true;break;}
                if(!found) {valid=false;break;}
            }
            if(valid) {framePrefix=candidate;inputPrefix.text=framePrefix;syncColumn();queuePreview();if(!quiet) showStatus('Prefijo general detectado: $candidate',false);return;}
        }
        if(!quiet) showStatus("No se detectó un prefijo común; escribe los prefijos por columna.",true);
    }
    function validateAtlas(data:NoteSplashConfig):Void {
        var atlas=Paths.getSparrowAtlas(skinName.trim());
        if(atlas==null || atlas.parent==null || atlas.parent.isDestroyed) throw "Atlas no encontrado.";
        for(direction in 0...4) {
            var index=((Note.skinData(direction)%data.colorNames.length)+data.colorNames.length)%data.colorNames.length;
            var column=data.columns!=null && index<data.columns.length ? data.columns[index] : null;
            var prefix=column!=null && column.prefix!=null ? column.prefix : data.framePrefix;
            prefix=prefix.replace("$"+"colorName",data.colorNames[index]);
            var count=0;for(frame in atlas.frames) if(frame.name!=null && frame.name.startsWith(prefix)) count++;
            if(count==0) throw 'Dirección ${direction+1}: prefijo "$prefix" no encontrado.';
            validateIndices(atlas,prefix,column);
        }
    }
    function validateIndices(atlas:flixel.graphics.frames.FlxAtlasFrames,prefix:String,column:NoteSplashColumnConfig):Void {
        if(column==null || column.indices==null) return;
        for(index in column.indices) {
            var found=false;
            for(frame in atlas.frames) if(frame.name!=null && frame.name.startsWith(prefix)
                && Std.parseInt(frame.name.substr(prefix.length))==index) {found=true;break;}
            if(!found) throw 'No existe el frame $index con el prefijo "$prefix".';
        }
    }
    function testAll():Void {for(i in 0...4) spawnPreview(i);}
    function spawnPreview(direction:Int):Void {
        if(markers.length!=4) return;
        if(markerSimple) {spawnSimple(direction);return;}
        try {
            if(indicesError!=null) throw indicesError;
            var data=NoteSplash.validateConfig(buildConfig());
            var atlas=Paths.getSparrowAtlas(skinName.trim());
            if(atlas==null || atlas.parent==null || atlas.parent.isDestroyed) throw "Atlas no encontrado.";
            var index=((Note.skinData(direction)%colorNames.length)+colorNames.length)%colorNames.length;
            var column=index<columns.length ? columns[index] : null;
            var prefix=column!=null && column.prefix!=null ? column.prefix : framePrefix;
            prefix=prefix.replace("$"+"colorName",colorNames[index]);
            var matching=0;for(frame in atlas.frames) if(frame.name!=null && frame.name.startsWith(prefix)) matching++;
            if(matching==0) throw 'No hay frames con el prefijo "$prefix".';
            validateIndices(atlas,prefix,column);
            while(splashes.length<=direction) splashes.push(null);
            var splash=splashes[direction];
            if(splash==null) {splash=new NoteSplash(0,0,direction,skinName.trim(),data);splash.cameras=[camPreview];add(splash);splashes[direction]=splash;}
            else {splash.revive();splash.setup(0,0,direction,skinName.trim(),data);}
            if(!splash.animPlayed) {splash.kill();throw "La animación no pudo reproducirse.";}
            var marker:StrumNote=cast markers[direction];marker.playAnim("confirm",true);marker.resetAnim=.15;
            splash.centerOnStrum(marker);
            splash.active=!paused;if(paused) splash.animation.pause();
            refreshSelection();
        } catch(e:Dynamic) showStatus(Std.string(e),true);
    }
    function spawnSimple(direction:Int):Void {
        try {
            var graphic=Paths.image(simpleImageName.trim());
            if(graphic==null || graphic==Paths.getDefaultGraphic()) graphic=Paths.image("NOTE_assets");
            if(graphic==null || graphic==Paths.getDefaultGraphic()) throw "Imagen de referencia no encontrada.";
            while(simplePreviews.length<=direction) simplePreviews.push(null);
            var preview=simplePreviews[direction];
            if(preview==null) {
                var sprite=new FlxSprite();sprite.cameras=[camPreview];sprite.active=false;add(sprite);
                preview={sprite:sprite,time:0,sx:1,sy:1,baseY:0,jump:0,angle:0};simplePreviews[direction]=preview;
            }
            var sp=preview.sprite;sp.revive();sp.active=false;sp.loadGraphic(graphic);
            var marker:StrumNote=cast markers[direction];
            sp.setGraphicSize(Std.int(marker.width*.8*1.4),Std.int(marker.height*.8*1.4));sp.updateHitbox();
            preview.sx=sp.scale.x;preview.sy=sp.scale.y;preview.jump=marker.height*.12;preview.time=0;
            preview.angle=[-90.0,180.0,0.0,90.0][Note.skinData(direction)]+marker.visualAngle;
            sp.x=marker.x+marker.width/2+30-sp.width/2;
            preview.baseY=marker.y+marker.height/2+30-sp.height/2;
            marker.playAnim("confirm",true);marker.resetAnim=.15;
            drawSimple(preview);
        } catch(e:Dynamic) showStatus(Std.string(e),true);
    }
    function drawSimple(preview:{sprite:FlxSprite,time:Float,sx:Float,sy:Float,baseY:Float,jump:Float,angle:Float}):Void {
        var sp=preview.sprite;var time=preview.time;
        var grow=Math.min(1,time/.15);grow=1-(1-grow)*(1-grow);
        sp.scale.set(preview.sx*(.5+.5*grow),preview.sy*(.5+.5*grow));
        if(time<.12) {var rise=time/.12;sp.y=preview.baseY-preview.jump*(1-(1-rise)*(1-rise));sp.alpha=1;sp.angle=preview.angle;}
        else {var fall=Math.min(1,(time-.12)/.28);fall*=fall;
            sp.y=preview.baseY-preview.jump+2*preview.jump*fall;sp.alpha=1-fall;sp.angle=preview.angle+15*fall;}
        if(time>=.4) sp.kill();
    }
    function togglePause():Void {
        paused=!paused;
        for(splash in splashes) if(splash!=null && splash.exists) {splash.active=!paused;if(paused) splash.animation.pause();else splash.animation.resume();}
        refreshSelection();
    }
    function stepFrame(direction:Int):Void {
        if(markerSimple) return;
        if(currentColumn>=splashes.length || splashes[currentColumn]==null || !splashes[currentColumn].exists) spawnPreview(currentColumn);
        if(currentColumn>=splashes.length) return;
        var splash=splashes[currentColumn];if(splash==null || !splash.exists || splash.animation.curAnim==null) return;
        if(!paused) togglePause();
        var anim=splash.animation.curAnim;anim.curFrame=Std.int(Math.max(0,Math.min(anim.numFrames-1,anim.curFrame+direction)));
        showStatus('Frame ${anim.curFrame+1}/${anim.numFrames}',false);
    }
    function showHelp():Void {
        var panel=new EditorQuickPanel("Ayuda de Note Splash");panel.setSaveStyle("Controles inspirados en Psych; configuración de Chimera.");
        panel.addInfo("1-4 o clic: elegir dirección y probar. Espacio: repetir.\nP: pausa; coma/punto: frame anterior/siguiente.");
        panel.addInfo("Flechas: offset de la dirección (SHIFT x10).\nCTRL+C/V/R: copiar, pegar y poner el offset a cero.");
        panel.addInfo("Los ajustes propios sustituyen prefijo, offset, FPS e índices.\nSin marcar, se usan los valores de Atlas/general.");
        panel.addInfo("Guardar exporta noteSplashes/<ruta-del-atlas>.json.\nNo instala el archivo en el mod fuente automáticamente.");
        panel.addButton("Cerrar",ChartEditorTheme.COL_OK,function() closeSubState());openPanel(panel);
    }
    override public function update(elapsed:Float):Void {
        if(leaving) return;
        super.update(elapsed);
        if(subState!=null) return;
        if(statusTime>0) {statusTime-=elapsed;if(statusTime<=0) txtStatus.text="";}
        if((box.selectedIndex==2)!=markerSimple) rebuildMarkers();
        if(box.selectedIndex!=lastTab) {lastTab=box.selectedIndex;if(lastTab==1) syncColumn();}
        if(previewDelay>=0) {previewDelay-=elapsed;if(previewDelay<0) {spawnPreview(currentColumn);refreshSelection();}}
        if(!paused) for(preview in simplePreviews) if(preview!=null && preview.sprite.exists) {preview.time+=elapsed;drawSimple(preview);}
        if(PsychUIInputText.focusOn!=null) return;
        if(FlxG.keys.justPressed.ESCAPE) {requestExit();return;}
        if(FlxG.keys.justPressed.F1) {showHelp();return;}
        if(FlxG.keys.pressed.CONTROL) {
            if(FlxG.keys.justPressed.S) {saveSkin();return;}
            if(FlxG.keys.justPressed.C) copyOffset();
            if(FlxG.keys.justPressed.V) pasteOffset();
            if(FlxG.keys.justPressed.R) resetOffset();
        } else {
            if(FlxG.keys.justPressed.ONE) selectColumn(0);if(FlxG.keys.justPressed.TWO) selectColumn(1);
            if(FlxG.keys.justPressed.THREE) selectColumn(2);if(FlxG.keys.justPressed.FOUR) selectColumn(3);
            if(FlxG.keys.justPressed.SPACE) spawnPreview(currentColumn);
            if(FlxG.keys.justPressed.P) togglePause();
            if(FlxG.keys.justPressed.COMMA) stepFrame(-1);if(FlxG.keys.justPressed.PERIOD) stepFrame(1);
            var dx=(FlxG.keys.justPressed.LEFT?1:0)-(FlxG.keys.justPressed.RIGHT?1:0);
            var dy=(FlxG.keys.justPressed.UP?1:0)-(FlxG.keys.justPressed.DOWN?1:0);
            if(!markerSimple && (dx!=0 || dy!=0)) {var off=ensureColumn().offset;var mult=FlxG.keys.pressed.SHIFT?10:1;off[0]+=dx*mult;off[1]+=dy*mult;syncColumn();queuePreview();}
        }
        if(FlxG.mouse.justPressed) for(i in 0...markers.length) if(FlxG.mouse.overlaps(markers[i],camPreview)) {selectColumn(i);spawnPreview(i);break;}
    }
    function showStatus(message:String,error:Bool):Void {txtStatus.text=message;txtStatus.color=error?ChartEditorTheme.COL_WARN:ChartEditorTheme.COL_OK;statusTime=5;}
}
