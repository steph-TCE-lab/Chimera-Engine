// Modificado por m28KING para Chimera Engine. Deriva de source/cutscenes/DialogueCharacter.hx de Psych Engine (Apache License 2.0); ver THIRD_PARTY_NOTICES.md.
package chimera.cutscenes;

import haxe.Json;
import flixel.FlxSprite;
import flixel.FlxG;
import chimera.backend.Paths;
import chimera.backend.ClientPrefs;
using StringTools;

typedef DialogueAnimArray = {
    var anim:String;
    var loop_name:String;
    var loop_offsets:Array<Int>;
    var idle_name:String;
    var idle_offsets:Array<Int>;
}

typedef DialogueCharacterFile = {
    var image:String;
    var dialogue_pos:String;
    var ?no_antialiasing:Bool;
    var animations:Array<DialogueAnimArray>;
    var ?position:Array<Float>;
    var ?scale:Float;
}

class DialogueCharacter extends FlxSprite
{
    static inline var IDLE_POSTFIX:String = "-IDLE";
    public static var DEFAULT_CHARACTER:String = "bf";
    public static var DEFAULT_SCALE:Float = 0.7;

    public var jsonFile:DialogueCharacterFile = null;
    public var dialogueAnimations:Map<String, DialogueAnimArray> = new Map();

    /** Para personajes centrados actúa como Y inicial; para left/right, como X inicial. */
    public var startingPos:Float = 0;
    public var curCharacter:String = "bf";

    public function new(x:Float = 0, y:Float = 0, ?character:String)
    {
        super(x, y);

        if (character == null) character = DEFAULT_CHARACTER;
        curCharacter = character;

        reloadCharacterJson(character);

        var atlas = Paths.getSparrowAtlas('dialogue/${jsonFile.image}');
        if (atlas != null) frames = atlas;
        reloadAnimations();

        antialiasing = ClientPrefs.globalAntialiasing;
        if (jsonFile.no_antialiasing == true) antialiasing = false;
    }

    public function reloadCharacterJson(character:String):Void
    {
        jsonFile = loadJson(character);
    }

    public static function loadJson(character:String):DialogueCharacterFile
    {
        var jsonFile:DialogueCharacterFile = null;
        // Psych lee images/dialogue/<personaje>.json; 'dialogue/' (sin images/) queda como segunda opción para assets propios.
        var path = 'images/dialogue/$character.json';
        var raw:String = null;

        try
        {
            for (p in ['images/dialogue/$character.json', 'dialogue/$character.json',
                       'images/dialogue/${DEFAULT_CHARACTER}.json', 'dialogue/${DEFAULT_CHARACTER}.json'])
            {
                if (Paths.exists(p)) { path = p; raw = Paths.getTextFromFile(p); break; }
            }
        }
        catch (e:Dynamic) { trace('[DialogueCharacter] Error cargando $path: $e'); }

        if (raw == null)
        {
            return fallbackJson(character);
        }

        try { jsonFile = cast Json.parse(raw); }
        catch (e:Dynamic) { trace('[DialogueCharacter] JSON inválido $path: $e'); return fallbackJson(character); }
        if (jsonFile == null) return fallbackJson(character);
        if (jsonFile.image == null) jsonFile.image = character;
        if (jsonFile.dialogue_pos == null) jsonFile.dialogue_pos = "left";
        if (jsonFile.position == null) jsonFile.position = [0, 0];
        if (jsonFile.scale == null) jsonFile.scale = 1;
        return jsonFile;
    }

    static function fallbackJson(character:String):DialogueCharacterFile
    {
        return {
            image: character,
            dialogue_pos: "left",
            no_antialiasing: false,
            animations: [],
            position: [0, 0],
            scale: 1
        };
    }

    public function reloadAnimations():Void
    {
        dialogueAnimations.clear();
        if (jsonFile.animations == null) return;

        for (anim in jsonFile.animations)
        {
            animation.addByPrefix(anim.anim, anim.loop_name, 24, false);
            animation.addByPrefix(anim.anim + IDLE_POSTFIX, anim.idle_name, 24, true);
            dialogueAnimations.set(anim.anim, anim);
        }
    }

    /** Si animName es null o no existe elige una expresión al azar. playIdle fuerza la variante silenciosa. */
    public function playAnim(?animName:String, playIdle:Bool = false):Void
    {
        var leAnim = animName;
        if (leAnim == null || !dialogueAnimations.exists(leAnim))
        {
            var keys = [for (k in dialogueAnimations.keys()) k];
            if (keys.length > 0) leAnim = keys[FlxG.random.int(0, keys.length - 1)];
        }
        if (leAnim == null) return;

        var data = dialogueAnimations.get(leAnim);
        if (data != null && (data.loop_name == null || data.loop_name.length < 1 || data.loop_name == data.idle_name))
            playIdle = true;

        animation.play(playIdle ? leAnim + IDLE_POSTFIX : leAnim, false);

        if (data != null)
        {
            var offs = playIdle ? data.idle_offsets : data.loop_offsets;
            if (offs != null && offs.length >= 2) offset.set(offs[0], offs[1]);
            else offset.set(0, 0);
        }
        else offset.set(0, 0);
    }

    public function animationIsLoop():Bool
    {
        if (animation.curAnim == null) return false;
        return !animation.curAnim.name.endsWith(IDLE_POSTFIX);
    }
}
