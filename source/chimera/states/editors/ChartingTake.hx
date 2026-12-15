package chimera.states.editors;

import flixel.FlxG;
import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.input.keyboard.FlxKey;
import haxe.Json;
import sys.FileSystem;
import chimera.states.PlayState;
import chimera.backend.AudioManager;
import chimera.backend.ClientPrefs;
import chimera.backend.Conductor;
import chimera.backend.Paths;
import chimera.objects.Note;
import chimera.ui.PsychUIButton;

/** One additive take: timestamps are in the original audio timeline, independently of playback speed. */
class ChartingTake
{
    public var owner(default,null):PlayState;
    public var editorState(default,null):Dynamic;
    public var song(default,null):Dynamic;
    public var count(default,null):Int=0;
    public var currentRate(default,null):Float;
    public var finished(default,null):Bool=false;
    var hitSounds:ChartHitsounds = new ChartHitsounds();
    var record:Dynamic;
    var id:String;
    var player:Bool;
    var latency:Float;
    var alignToGrid:Bool;
    var snapDivision:Int;
    var keys:Int;
    var bindings:Array<Array<FlxKey>>=[];
    var held:Array<Array<Dynamic>>=[];
    var heldRawStart:Array<Float>=[];
    var blocked:Array<Bool>=[];
    var dirty:Bool=false;
    var elapsedSave:Float=0;
    var sinceSave:Int=0;
    var lastTime:Float=-1;
    var lastAudio:Float=-1;
    var hud:FlxText;
    var banner:FlxSprite;
    var camera:FlxCamera;
    var feedback:String="";
    var oldPractice:Bool;
    var controls:Array<PsychUIButton>=[];
    var pauseButton:PsychUIButton;
    public static final RATES:Array<Float>=[.25,.5,.75,1,1.25,1.5,2];

    public function new(editorDraft:Dynamic,rate:Float,player:Bool,latency:Float,alignToGrid:Bool=true)
    {
        this.player=player;this.latency=latency;this.alignToGrid=alignToGrid;currentRate=rate;
        id=ChartRecoveryStore.newId();
        editorState=Json.parse(editorDraft.state);
        song=Json.parse(editorDraft.song);song.notes=editorState.s;
        record={song:"",state:"",document:editorDraft.document,path:editorDraft.path!=null ? FileSystem.absolutePath(editorDraft.path) : null,mod:editorDraft.mod,
            diff:editorDraft.diff,status:"draft",updated:"",mode:"charting-preview",zoom:editorDraft.zoom,
            snap:editorDraft.snap,step:editorDraft.step,rate:rate,takeSide:player ? "player" : "opponent",takeLatency:latency,noteCount:0};
        keys=Std.int(editorState.m);
        snapDivision=editorDraft.snap != null ? Std.int(editorDraft.snap) : 4;
        if(snapDivision<1 || snapDivision>48) snapDivision=4;
        for(lane in 0...keys) {
            var configured=keys==4 ? ClientPrefs.keyBinds["note_"+Note.directionArray[lane]] : ClientPrefs.getMultikeyBind(keys,lane);
            bindings.push(configured!=null ? configured.filter(function(key) return key!=FlxKey.NONE && key!=FlxKey.ESCAPE) : []);held.push(null);heldRawStart.push(0);blocked.push(true);
        }
    }

    public function attach(state:PlayState):Void
    {
        owner=state;oldPractice=PlayState.practiceMode;
        PlayState.practiceMode=true;state.cpuControlled=true;state.playbackRate=currentRate;currentRate=state.playbackRate;record.rate=currentRate;AudioManager.applyVolumes();
        FlxG.mouse.visible=true;
        camera=new FlxCamera();camera.bgColor.alpha=0;FlxG.cameras.add(camera,false);
        banner=new FlxSprite().makeGraphic(FlxG.width,84,ChartEditorTheme.COL_BG);banner.cameras=[camera];banner.scrollFactor.set();banner.active=false;state.add(banner);
        hud=new FlxText(16,8,FlxG.width-32,"",16);hud.setFormat(Paths.font("vcr.ttf"),16,ChartEditorTheme.COL_ACCENT);hud.cameras=[camera];hud.scrollFactor.set();state.add(hud);
        pauseButton=addButton(16,44,"Pausa",function() setPaused(!owner.paused),100);
        for(i in 0...RATES.length) {
            var index=i;
            #if FLX_PITCH
            addButton(136+i*76,44,Std.string(RATES[i])+"x",function() changeRate(RATES[index]),68);
            #else
            if(RATES[i]==1) addButton(136,44,"1x",function() changeRate(1),68);
            #end

        }
        addButton(FlxG.width-230,44,"Volver al Charting",function() PlayState.finishEditorTest(),214);
        FlxG.signals.focusLost.add(onFocusLost);
        updateHUD();
    }

    function addButton(x:Float,y:Float,label:String,action:Void->Void,width:Int):PsychUIButton
    {
        var button=new PsychUIButton(x,y,label,action,width,28);button.cameras=[camera];button.scrollFactor.set();
        ChartEditorTheme.styleWidget(button);owner.add(button);controls.push(button);return button;
    }

    function updateHUD():Void
    {
        if(pauseButton!=null) pauseButton.label=owner.paused ? "Seguir" : "Pausa";
        if(hud!=null) hud.text='CHARTING-PREVIEW / ${player ? "Jugador" : "Oponente"} / ${currentRate}x / $count notas / ${owner.paused ? "PAUSA" : "Grabando con tus teclas"} / ESC: volver'+(feedback.length>0 ? " / "+feedback : "");
    }

    function timestamp():Float return AudioManager.getMusicTime()-Conductor.offset-ClientPrefs.noteOffset-latency*currentRate;

    function changeRate(value:Float):Void
    {
        if(finished) return;
        owner.playbackRate=value;currentRate=owner.playbackRate;record.rate=currentRate;dirty=count>0;AudioManager.applyVolumes();updateHUD();
    }

    public function updatePaused(elapsed:Float):Void
    {
        for(button in controls) if(button.exists && button.active) button.update(elapsed);
    }

    public function fail(error:Dynamic):Void
    {
        closeHolds(lastTime);blockKeys();owner.paused=true;
        AudioManager.pauseMusic();AudioManager.pauseVocals();flush();
        feedback="Captura detenida: "+Std.string(error);updateHUD();
    }

    function onFocusLost():Void {if(owner!=null && !finished) setPaused(true);}

    function setPaused(value:Bool):Void
    {
        if(finished || !owner.hasSongStarted()) return;
        closeHolds(lastTime);blockKeys();owner.paused=value;
        if(value) {hitSounds.stop();AudioManager.pauseMusic();AudioManager.pauseVocals();flush();}
        else {AudioManager.resumeMusic();AudioManager.resumeVocals();AudioManager.setSongPlaybackRate(currentRate);AudioManager.applyVolumes();}
        updateHUD();
    }

    function blockKeys():Void {for(i in 0...keys) blocked[i]=true;}

    public function update(elapsed:Float):Void
    {
        if(finished || owner==null) return;
        // Scripts must not turn the take into a judged run or write a score.
        owner.cpuControlled=true;PlayState.practiceMode=true;
        if(owner.paused || owner.subState!=null || owner.inCutscene || !owner.hasSongStarted() || !AudioManager.isMusicPlaying()) {
            closeHolds(lastTime);blockKeys();return;
        }
        var audio=AudioManager.getMusicTime();var time=timestamp();
        if(!Math.isFinite(time) || time<0) {blockKeys();return;}
        var jumped=false;
        if(lastAudio>=0 && (audio<lastAudio-20 || audio-lastAudio>elapsed*1000*currentRate+500)) {
            closeHolds(lastTime);blockKeys();jumped=true;
        }
        lastAudio=audio;lastTime=time;
        if(jumped) return;
        var overUI=FlxG.mouse.overlaps(banner,camera) && (FlxG.mouse.pressed || FlxG.mouse.justPressed || FlxG.mouse.justReleased);
        for(lane in 0...keys) {
            var down=bindings[lane].length>0 && FlxG.keys.anyPressed(bindings[lane]);
            var fresh=bindings[lane].length>0 && FlxG.keys.anyJustPressed(bindings[lane]);
            if(blocked[lane]) {if(down && !fresh) continue;blocked[lane]=false;}
            if(held[lane]!=null) {
                if(down) setLength(held[lane],time,heldRawStart[lane]);else {setLength(held[lane],time,heldRawStart[lane]);held[lane]=null;}
            }
            if(!overUI && fresh) {
                if(held[lane]!=null) {setLength(held[lane],time,heldRawStart[lane]);held[lane]=null;}
                addNote(lane,time);
            }
        }
        elapsedSave+=elapsed;
        if(dirty && (elapsedSave>=5 || (sinceSave>=15 && elapsedSave>=2))) flush();
    }

    function sectionAt(time:Float):Int
    {
        var start=0.0;var tempo:Float=editorState.b;var sections:Array<Dynamic>=cast editorState.s;
        var index=0;var limit=sections.length+1024;
        while(index<limit) {
            if(index>=sections.length) sections.push({sectionNotes:[],lengthInSteps:16,sectionBeats:4,mustHitSection:sections.length>0 ? sections[sections.length-1].mustHitSection : true,sectionEvents:[]});
            var section=sections[index];if(section.changeBPM==true) tempo=section.bpm;
            var steps:Float=section.sectionBeats!=null ? section.sectionBeats*4 : section.lengthInSteps!=null ? section.lengthInSteps : 16;
            var end=start+steps*15000/tempo;
            if(!Math.isFinite(end) || end<=start) throw "Duración de sección inválida para grabar.";
            if(time<end) return index;
            start=end;index++;
        }
        throw "La toma excede las secciones disponibles; revisa el BPM y la duración del chart.";
    }

    function alignTime(time:Float):Float
    {
        if(!alignToGrid || time<0) return time;
        var targetSection=sectionAt(time);
        var sections:Array<Dynamic>=cast editorState.s;
        var start=0.0;var step=0.0;var tempo:Float=editorState.b;
        for(index in 0...(targetSection+1))
        {
            var section=sections[index];
            if(section.changeBPM==true) tempo=section.bpm;
            var steps:Float=section.sectionBeats!=null ? section.sectionBeats*4 : section.lengthInSteps!=null ? section.lengthInSteps : 16;
            var end=start+steps*15000/tempo;
            if(index==targetSection)
            {
                var rawStep=step+(time-start)*tempo/15000;
                var unit=4.0/snapDivision;
                var snappedStep=Math.max(0,Math.round(rawStep/unit)*unit);
                return timeAtStep(snappedStep);
            }
            start=end;step+=steps;
        }
        return time;
    }

    function timeAtStep(target:Float):Float
    {
        if(target<=0) return 0;
        var sections:Array<Dynamic>=cast editorState.s;
        var start=0.0;var step=0.0;var tempo:Float=editorState.b;
        for(section in sections)
        {
            if(section.changeBPM==true) tempo=section.bpm;
            var steps:Float=section.sectionBeats!=null ? section.sectionBeats*4 : section.lengthInSteps!=null ? section.lengthInSteps : 16;
            if(target<step+steps) return start+(target-step)*15000/tempo;
            start+=steps*15000/tempo;step+=steps;
        }
        return start+(target-step)*15000/tempo;
    }

    function currentTempoAt(time:Float):Float
    {
        var targetSection=sectionAt(time);
        var sections:Array<Dynamic>=cast editorState.s;
        var tempo:Float=editorState.b;
        for(index in 0...(targetSection+1))
            if(sections[index].changeBPM==true) tempo=sections[index].bpm;
        return tempo;
    }

    function addNote(lane:Int,time:Float):Void
    {
        var rawTime=time;
        if(alignToGrid) time=alignTime(time);
        var index=sectionAt(time);var section=editorState.s[index];
        var column=lane+(player==(section.mustHitSection==true) ? 0 : keys);
        // Suppress accidental duplicates without modifying an existing note's sustain or type.
        for(note in (cast section.sectionNotes:Array<Array<Dynamic>>)) if(note[1]==column && Math.abs(note[0]-time)<8) return;
        var note:Array<Dynamic>=[time,column,0,""];
        section.sectionNotes.push(note);hitSounds.play(player);held[lane]=note;heldRawStart[lane]=rawTime;count++;sinceSave++;dirty=true;feedback="Cambios pendientes";
        var strums=player ? owner.playerStrums : owner.opponentStrums;
        if(strums!=null && lane<strums.members.length && strums.members[lane]!=null) {strums.members[lane].playAnim("confirm",true);strums.members[lane].resetAnim=.15;}
        var character=player ? owner.boyfriend : owner.dad;
        if(character!=null) {character.playAnim(["singLEFT","singDOWN","singUP","singRIGHT"][Note.skinData(lane)],true);character.lastHit=Conductor.songPosition;character.holdTimer=0;}
        updateHUD();
    }

    function setLength(note:Array<Dynamic>,time:Float,rawStart:Float):Void
    {
        var rawDuration=Math.max(0,time-rawStart);
        var length=0.0;
        if(rawDuration>=Math.max(60,Conductor.stepCrochet*.5))
        {
            var end=alignToGrid ? alignTime(time) : time;
            length=Math.max(0,end-note[0]);
            if(alignToGrid && length<=0) length=15000 / currentTempoAt(note[0]) * (4 / snapDivision);
        }
        if(note[2]!=length) {note[2]=length;if(!dirty) {feedback="Cambios pendientes";updateHUD();}dirty=true;}
    }

    function closeHolds(time:Float):Void
    {
        for(i in 0...keys) if(held[i]!=null) {setLength(held[i],Math.max(heldRawStart[i],time),heldRawStart[i]);held[i]=null;}
    }

    public function flush():Bool
    {
        if(count==0) return true;
        try {
            record.song=Json.stringify(song);record.state=Json.stringify(editorState);record.updated=Date.now().toString();record.noteCount=count;
            ChartRecoveryStore.write(id,record);dirty=false;elapsedSave=0;sinceSave=0;feedback="Toma protegida";updateHUD();return true;
        } catch(e:Dynamic) {elapsedSave=0;feedback="ERROR al proteger toma: "+Std.string(e);updateHUD();return false;}
    }

    public function finish():Void
    {
        if(finished) return;
        if(AudioManager.isMusicPlaying()) lastTime=Math.max(lastTime,timestamp());
        closeHolds(lastTime);flush();finished=true;
        FlxG.signals.focusLost.remove(onFocusLost);
        hitSounds.destroy();
        if(owner!=null) PlayState.practiceMode=oldPractice;
        owner=null;controls=[];bindings=[];held=[];heldRawStart=[];blocked=[];
        camera=null;hud=null;banner=null;pauseButton=null;
    }
}
