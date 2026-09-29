package chimera.cutscenes;

import haxe.Json;
import flixel.FlxSprite;
import flixel.FlxG;
import chimera.backend.Paths;
import chimera.backend.ClientPrefs;
using StringTools;

/**
 * Personaje de diálogo — distinto del Character de gameplay (canto), este
 * es el retrato/sprite que aparece a un costado durante una cutscene de
 * diálogo, con animaciones de "loop" (hablando) e "idle" (en silencio).
 *
 * Formato JSON real (dialogue/<personaje>.json):
 *   {
 *     "image": "bf-dialogue",           // atlas en dialogue/<esto>.png+xml
 *     "dialogue_pos": "left",           // "left" | "center" | "right"
 *     "no_antialiasing": false,
 *     "scale": 1.0,
 *     "position": [0, 0],
 *     "animations": [
 *       { "anim": "talk", "loop_name": "bf talk", "loop_offsets": [0,0],
 *         "idle_name": "bf idle", "idle_offsets": [0,0] }
 *     ]
 *   }
 */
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
        // Ronda 55i: Psych lee images/dialogue/<personaje>.json. 'dialogue/...' (sin images/) resolvía a
        // mods/<mod>/dialogue/, carpeta que los mods no usan -> nunca cargaba el JSON (sin animaciones).
        // Se mantiene 'dialogue/' como segunda opción por compatibilidad con assets propios.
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
            // Fallback mínimo si ni siquiera existe el personaje default —
            // evita crashear con un jsonFile null en el resto de la clase.
            jsonFile = {
                image: character,
                dialogue_pos: "left",
                no_antialiasing: false,
                animations: [],
                position: [0, 0],
                scale: 1
            };
            return;
        }

        jsonFile = cast Json.parse(raw);
        if (jsonFile.position == null) jsonFile.position = [0, 0];
        if (jsonFile.scale == null) jsonFile.scale = 1;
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

    /**
     * Reproduce una expresión (ej. "talk", "angry") — si no existe o es
     * null, elige una al azar entre las disponibles. playIdle fuerza la
     * variante silenciosa en vez de la de "hablando".
     */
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

    /** true si la animación actual es la variante "loop" (hablando), no "idle". */
    public function animationIsLoop():Bool
    {
        if (animation.curAnim == null) return false;
        return !animation.curAnim.name.endsWith(IDLE_POSTFIX);
    }
}
