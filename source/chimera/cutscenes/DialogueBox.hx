// Modificado por m28KING para Chimera Engine. Deriva de source/cutscenes/DialogueBoxPsych.hx de Psych Engine (Apache License 2.0); ver THIRD_PARTY_NOTICES.md.
package chimera.cutscenes;

import haxe.Json;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import chimera.backend.Paths;
import chimera.backend.ClientPrefs;
import chimera.backend.Controls;
import chimera.ui.TypedAlphabet;
import chimera.backend.GameplayCallbacks;
using StringTools;

/**
 * Formato dialogue/<nombre>.json de Psych. boxState: "normal" | "angry"; portrait: dialogue/<portrait>.json.
 * Requiere images/speech_bubble con las animaciones de Psych (normal, loud/AHH y variantes "middle").
 */
typedef DialogueFile = {
    var dialogue:Array<DialogueLine>;
}

typedef DialogueLine = {
    var ?portrait:String;
    var ?expression:String;
    var ?text:String;
    var ?boxState:String;
    var ?speed:Float;
    var ?sound:String;
}

class DialogueBox extends FlxSpriteGroup
{
    public static var DEFAULT_TEXT_X:Float = 175;
    public static var DEFAULT_TEXT_Y:Float = 460;
    public static var LONG_TEXT_ADD:Float = 24;
    public static var LEFT_CHAR_X:Float = -60;
    public static var RIGHT_CHAR_X:Float = -100;
    public static var DEFAULT_CHAR_Y:Float = 60;

    var scrollSpeed:Float = 4000;
    var offsetPos:Float = -600;

    var dialogueList:DialogueFile;
    var arrayCharacters:Array<DialogueCharacter> = [];
    var currentText:Int = 0;
    var lastCharacter:Int = -1;
    var lastBoxType:String = "";

    var bgFade:FlxSprite;
    var box:FlxSprite;
    var daText:TypedAlphabet;
    var skipText:FlxText;

    var textBoxTypes:Array<String> = ["normal", "angry"];

    public var finishThing:Void->Void;
    public var nextDialogueThing:Void->Void;
    public var skipDialogueThing:Void->Void;
    public var closeSound:String = "dialogueClose";
    public var closeVolume:Float = 1;

    var _ownsMusic:Bool = false;
    var dialogueEnded:Bool = false;
    var ignoreThisFrame:Bool = true;

    public function new(dialogueList:DialogueFile, ?song:String)
    {
        super();

        try { Paths.sound("dialogue"); Paths.sound("dialogueClose"); } catch (e:Dynamic) {}

        if (song != null && song.length > 0)
        {
            try
            {
                var snd = Paths.music(song);
                if (snd != null) { FlxG.sound.playMusic(snd, 0); FlxG.sound.music.fadeIn(2, 0, 1); _ownsMusic = true; }
            }
            catch (e:Dynamic) {}
        }

        bgFade = new FlxSprite(-500, -500).makeGraphic(Std.int(FlxG.width * 2), Std.int(FlxG.height * 2), FlxColor.WHITE);
        bgFade.scrollFactor.set();
        bgFade.alpha = 0;
        add(bgFade);

        this.dialogueList = dialogueList;
        spawnCharacters();

        box = new FlxSprite(70, 370);
        box.antialiasing = ClientPrefs.globalAntialiasing;
        var atlas = Paths.getSparrowAtlas("speech_bubble");
        if (atlas != null)
        {
            box.frames = atlas;
            box.animation.addByPrefix("normal", "speech bubble normal", 24);
            box.animation.addByPrefix("normalOpen", "Speech Bubble Normal Open", 24, false);
            box.animation.addByPrefix("angry", "AHH speech bubble", 24);
            box.animation.addByPrefix("angryOpen", "speech bubble loud open", 24, false);
            box.animation.addByPrefix("center-normal", "speech bubble middle", 24);
            box.animation.addByPrefix("center-normalOpen", "Speech Bubble Middle Open", 24, false);
            box.animation.addByPrefix("center-angry", "AHH Speech Bubble middle", 24);
            box.animation.addByPrefix("center-angryOpen", "speech bubble Middle loud open", 24, false);
            box.animation.play("normal", true);
        }
        else box.makeGraphic(1, 1, FlxColor.TRANSPARENT); // Sin atlas: gráfico transparente para no mostrar el logo por defecto de flixel
        box.visible = false;
        box.setGraphicSize(Std.int(box.width * 0.9));
        box.updateHitbox();
        add(box);

        daText = new TypedAlphabet(Std.int(DEFAULT_TEXT_X), Std.int(DEFAULT_TEXT_Y), "");
        daText.scale.set(0.7, 0.7);
        add(daText);

        var font = Paths.font("vcr.ttf");
        skipText = new FlxText(FlxG.width - 320, FlxG.height - 30, 300, "Mantené ATRÁS para saltear", 16);
        skipText.setFormat(font, 16, FlxColor.WHITE, FlxTextAlign.RIGHT, FlxTextBorderStyle.OUTLINE_FAST, FlxColor.BLACK);
        skipText.borderSize = 2;
        add(skipText);

        startNextDialog();
    }

    function spawnCharacters():Void
    {
        var seen = new Map<String, Bool>();
        for (line in dialogueList.dialogue)
        {
            if (line == null || line.portrait == null) continue;
            if (!seen.exists(line.portrait)) seen.set(line.portrait, true);
        }

        for (name in seen.keys())
        {
            var x = LEFT_CHAR_X;
            var y = DEFAULT_CHAR_Y;
            var char = new DialogueCharacter(x + offsetPos, y, name);
            char.setGraphicSize(Std.int(char.width * DialogueCharacter.DEFAULT_SCALE * char.jsonFile.scale));
            char.updateHitbox();
            char.scrollFactor.set();
            char.alpha = 0.00001;
            add(char);

            var saveY = false;
            switch (char.jsonFile.dialogue_pos)
            {
                case "center":
                    char.x = FlxG.width / 2 - char.width / 2;
                    y = char.y;
                    char.y = FlxG.height + 50;
                    saveY = true;
                case "right":
                    x = FlxG.width - char.width + RIGHT_CHAR_X;
                    char.x = x - offsetPos;
                default:
            }

            x += char.jsonFile.position[0];
            y += char.jsonFile.position[1];
            char.x += char.jsonFile.position[0];
            char.y += char.jsonFile.position[1];
            char.startingPos = saveY ? y : x;
            arrayCharacters.push(char);
        }
    }

    override public function update(elapsed:Float):Void
    {
        if (ignoreThisFrame) { ignoreThisFrame = false; super.update(elapsed); return; }

        if (!dialogueEnded)
        {
            bgFade.alpha += 0.5 * elapsed;
            if (bgFade.alpha > 0.5) bgFade.alpha = 0.5;

            var back = Controls.back();
            if (Controls.accept() || back)
            {
                if (!daText.finishedText && !back)
                {
                    daText.finishText();
                    if (skipDialogueThing != null) skipDialogueThing();
                }
                else if (back || currentText >= dialogueList.dialogue.length)
                {
                    endDialogue();
                }
                else
                {
                    startNextDialog();
                }
                try { var s = Paths.sound(closeSound); if (s != null) FlxG.sound.play(s, closeVolume); } catch (e:Dynamic) {}
            }
            else if (daText.finishedText)
            {
                var char = (lastCharacter >= 0 && lastCharacter < arrayCharacters.length) ? arrayCharacters[lastCharacter] : null;
                if (char != null && char.animation.curAnim != null && char.animationIsLoop() && char.animation.finished)
                    char.playAnim(char.animation.curAnim.name, true);
            }
            else
            {
                var char = (lastCharacter >= 0 && lastCharacter < arrayCharacters.length) ? arrayCharacters[lastCharacter] : null;
                if (char != null && char.animation.curAnim != null && char.animation.finished)
                    char.animation.curAnim.restart();
            }

            if (box.animation.curAnim != null && box.animation.curAnim.finished)
            {
                for (t in textBoxTypes)
                {
                    var animName = box.animation.curAnim.name;
                    for (prefix in ["", "center-"])
                        if (animName == prefix + t || animName == prefix + t + "Open")
                            box.animation.play(prefix + t, true);
                }
                updateBoxOffsets(box);
            }

            updateCharacterMovement(elapsed);
        }
        else
        {
            updateEndingAnimation(elapsed);
        }

        super.update(elapsed);
    }

    function endDialogue():Void
    {
        dialogueEnded = true;
        for (t in textBoxTypes)
        {
            var animName = box.animation.curAnim != null ? box.animation.curAnim.name : "";
            for (prefix in ["", "center-"])
                if (animName == prefix + t || animName == prefix + t + "Open")
                    box.animation.play(prefix + t + "Open", true);
        }
        if (box.animation.curAnim != null)
        {
            box.animation.curAnim.curFrame = box.animation.curAnim.frames.length - 1;
            box.animation.curAnim.reverse();
        }
        if (daText != null) { daText.kill(); remove(daText); daText.destroy(); daText = null; }
        skipText.visible = false;
        updateBoxOffsets(box);
        // Solo desvanece la música que puso el diálogo: FlxG.sound.music puede ser el Inst.
        if (_ownsMusic && FlxG.sound.music != null)
        {
            var mus = FlxG.sound.music;
            mus.fadeOut(1, 0, function(_) { if (FlxG.sound.music == mus && mus.volume <= 0.01) mus.stop(); });
        }
    }

    function updateCharacterMovement(elapsed:Float):Void
    {
        if (lastCharacter == -1 || arrayCharacters.length == 0) return;

        for (i in 0...arrayCharacters.length)
        {
            var char = arrayCharacters[i];
            if (char == null) continue;

            if (i != lastCharacter)
            {
                switch (char.jsonFile.dialogue_pos)
                {
                    case "left":
                        char.x -= scrollSpeed * elapsed;
                        if (char.x < char.startingPos + offsetPos) char.x = char.startingPos + offsetPos;
                    case "center":
                        char.y += scrollSpeed * elapsed;
                        if (char.y > char.startingPos + FlxG.height) char.y = char.startingPos + FlxG.height;
                    case "right":
                        char.x += scrollSpeed * elapsed;
                        if (char.x > char.startingPos - offsetPos) char.x = char.startingPos - offsetPos;
                    default:
                }
                char.alpha -= 3 * elapsed;
                if (char.alpha < 0.00001) char.alpha = 0.00001;
            }
            else
            {
                switch (char.jsonFile.dialogue_pos)
                {
                    case "left":
                        char.x += scrollSpeed * elapsed;
                        if (char.x > char.startingPos) char.x = char.startingPos;
                    case "center":
                        char.y -= scrollSpeed * elapsed;
                        if (char.y < char.startingPos) char.y = char.startingPos;
                    case "right":
                        char.x -= scrollSpeed * elapsed;
                        if (char.x < char.startingPos) char.x = char.startingPos;
                    default:
                }
                char.alpha += 3 * elapsed;
                if (char.alpha > 1) char.alpha = 1;
            }
        }
    }

    function updateEndingAnimation(elapsed:Float):Void
    {
        // Sin speech_bubble la caja no tiene animación: se cierra igual para que finishThing se llame y la canción siga.
        if (box != null && (box.animation.curAnim == null || box.animation.curAnim.curFrame <= 0))
        {
            box.kill(); remove(box); box.destroy(); box = null;
        }

        if (bgFade != null)
        {
            bgFade.alpha -= 0.5 * elapsed;
            if (bgFade.alpha <= 0) { bgFade.kill(); remove(bgFade); bgFade.destroy(); bgFade = null; }
        }

        for (char in arrayCharacters)
        {
            if (char == null) continue;
            switch (char.jsonFile.dialogue_pos)
            {
                case "left": char.x -= scrollSpeed * elapsed;
                case "center": char.y += scrollSpeed * elapsed;
                case "right": char.x += scrollSpeed * elapsed;
                default:
            }
            char.alpha -= elapsed * 10;
        }

        if (box == null && bgFade == null)
        {
            while (arrayCharacters.length > 0)
            {
                var char = arrayCharacters.shift();
                if (char != null) { char.kill(); remove(char); char.destroy(); }
            }
            if (finishThing != null) finishThing();
            kill();
        }
    }

    function startNextDialog():Void
    {
        var curDialogue:DialogueLine = null;
        while (currentText < dialogueList.dialogue.length && curDialogue == null)
        {
            curDialogue = dialogueList.dialogue[currentText];
            if (curDialogue == null) currentText++;
        }
        if (curDialogue == null) { endDialogue(); return; }

        if (curDialogue.text == null || curDialogue.text.length < 1) curDialogue.text = " ";
        if (curDialogue.boxState == null) curDialogue.boxState = "normal";
        if (curDialogue.speed == null || Math.isNaN(curDialogue.speed)) curDialogue.speed = 0.05;

        var boxType = textBoxTypes[0];
        for (t in textBoxTypes) if (t == curDialogue.boxState) boxType = curDialogue.boxState;

        var character = 0;
        box.visible = true;
        for (i in 0...arrayCharacters.length)
            if (arrayCharacters[i].curCharacter == curDialogue.portrait) { character = i; break; }

        var centerPrefix = "";
        var position = arrayCharacters.length > 0 ? arrayCharacters[character].jsonFile.dialogue_pos : "left";
        if (position == "center") centerPrefix = "center-";

        if (character != lastCharacter)
        {
            box.animation.play(centerPrefix + boxType + "Open", true);
            updateBoxOffsets(box);
            box.flipX = (position == "left");
        }
        else if (boxType != lastBoxType)
        {
            box.animation.play(centerPrefix + boxType, true);
            updateBoxOffsets(box);
        }
        lastCharacter = character;
        lastBoxType = boxType;

        daText.sound = (curDialogue.sound != null && curDialogue.sound.trim().length > 0) ? curDialogue.sound : "dialogue";
        daText.delay = curDialogue.speed;
        daText.setText(curDialogue.text);
        daText.y = DEFAULT_TEXT_Y;
        if (daText.rows > 2) daText.y -= LONG_TEXT_ADD;

        var char = arrayCharacters.length > 0 ? arrayCharacters[character] : null;
        if (char != null)
        {
            char.playAnim(curDialogue.expression, daText.finishedText);
            if (char.animation.curAnim != null)
            {
                var rate = 24 - ((curDialogue.speed - 0.05) / 5) * 480;
                if (rate < 12) rate = 12;
                else if (rate > 48) rate = 48;
                char.animation.curAnim.frameRate = rate;
            }
        }
        currentText++;

        // onNextDialogue(lineIndex) de Psych: currentText ya está incrementado, es el índice 1-based de la línea mostrada.
        GameplayCallbacks.onNextDialogue(currentText);

        if (nextDialogueThing != null) nextDialogueThing();
    }

    /**
     * Psych: data/<canción>/<archivo>.json. Prueba los dos formatos de nombre de carpeta, el nombre crudo, data/songs/,
     * songs/ y por último las carpetas de donde LoadingState cargó los scripts de la canción.
     */
    public static function resolveSongDialogue(dialogueFile:String, songName:String):String
    {
        if (dialogueFile == null || dialogueFile.length == 0) return null;
        var file = dialogueFile.endsWith(".json") ? dialogueFile : dialogueFile + ".json";
        if (songName == null) songName = "";
        var tried:Array<String> = [];
        for (n in [Paths.formatToSongPath(songName), chimera.backend.Song.formatToSongPath(songName), songName])
        {
            if (n == "") continue;
            for (d in ['data/$n/', 'data/songs/$n/', 'songs/$n/'])
            {
                var p = d + file;
                if (tried.indexOf(p) != -1) continue;
                tried.push(p);
                if (Paths.exists(p)) return p;
            }
        }
        #if sys
        for (folder in chimera.states.LoadingState.songScriptFolders)
            if (sys.FileSystem.exists(folder + file)) return folder + file;
        #end
        trace('[DialogueBox] "$dialogueFile" no encontrado (' + tried.join(', ') + ')');
        return null;
    }

    static var _parsed:Map<String, DialogueFile> = new Map();

    public static function loadDialogueFile(path:String):DialogueFile
    {
        if (path == null) return null;
        var cached = _parsed.get(path);
        if (cached != null) { _parsed.remove(path); return cached; }
        try
        {
            var raw:String = null;
            if (Paths.exists(path)) raw = Paths.getTextFromFile(path);
            #if sys
            else if (sys.FileSystem.exists(path)) raw = sys.io.File.getContent(path);
            #end
            if (raw != null) return cast Json.parse(raw);
        }
        catch (e:Dynamic) { trace('[DialogueBox] Error parseando $path: $e'); }
        return null;
    }

    public static function preload(dialogueFile:String, songName:String, ?music:String):Void
    {
        var t0 = haxe.Timer.stamp();
        var path = resolveSongDialogue(dialogueFile, songName);
        if (path == null) return;
        var data = loadDialogueFile(path);
        if (data == null || data.dialogue == null) return;
        _parsed.set(path, data);
        var seen = new Map<String, Bool>();
        for (line in data.dialogue)
        {
            if (line == null || line.portrait == null || seen.exists(line.portrait)) continue;
            seen.set(line.portrait, true);
            try
            {
                var js = DialogueCharacter.loadJson(line.portrait);
                if (js != null && js.image != null) Paths.getSparrowAtlas('dialogue/${js.image}');
            }
            catch (e:Dynamic) {}
            if (line.sound != null && line.sound.trim().length > 0) try { Paths.sound(line.sound); } catch (e:Dynamic) {}
        }
        try { Paths.getSparrowAtlas("speech_bubble"); Paths.sound("dialogue"); Paths.sound("dialogueClose"); } catch (e:Dynamic) {}
        if (music != null && music.length > 0) try { Paths.music(music); } catch (e:Dynamic) {}
        trace('[DialogueBox] precargado "$path" en ${Math.round((haxe.Timer.stamp() - t0) * 1000)} ms');
    }

    public static function clearPreloaded():Void _parsed = new Map();

    public static function parseDialogue(path:String):DialogueFile
    {
        try
        {
            if (Paths.exists(path)) return cast Json.parse(Paths.getTextFromFile(path));
        }
        catch (e:Dynamic) { trace('[DialogueBox] Error parseando $path: $e'); }
        return dummy();
    }

    public static function dummy():DialogueFile
    {
        return { dialogue: [{ expression: "talk", text: "DIÁLOGO NO ENCONTRADO", boxState: "normal", speed: 0.05, portrait: "bf" }] };
    }

    public static function updateBoxOffsets(box:FlxSprite):Void
    {
        box.centerOffsets();
        box.updateHitbox();
        var animName = (box.animation.curAnim != null) ? box.animation.curAnim.name : "";
        if (animName.startsWith("angry")) box.offset.set(50, 65);
        else if (animName.startsWith("center-angry")) box.offset.set(50, 30);
        else box.offset.set(10, 0);

        if (!box.flipX) box.offset.y += 10;
    }
}
