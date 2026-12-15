// Modificado por m28KING para Chimera Engine. Contiene código derivado de Codename Engine (source/funkin/game/Character.hx) (Apache License 2.0); ver THIRD_PARTY_NOTICES.md.
package chimera.objects;

import flixel.FlxG;
import chimera.backend.*;
import flixel.FlxSprite;
import flixel.math.FlxPoint;
import flixel.util.FlxColor;
import haxe.Json;
import sys.FileSystem;
import sys.io.File;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.group.FlxSpriteGroup;
using StringTools;

typedef AnimData = {
    var anim:String;
    var name:String;
    var fps:Int;
    var loop:Bool;
    var offsets:Array<Int>;
    var ?indices:Array<Int>;
}

typedef LayerData = {
    var name:String;
    var image:String;
    var ?animations:Array<AnimData>;
    var ?scale:Float;
    var ?scaleX:Float;
    var ?scaleY:Float;
    var ?position:Array<Float>;
    var ?flip_x:Bool;
}

typedef CharacterData = {
    var ?animations:Array<AnimData>;
    var ?layers:Array<LayerData>;
    var ?image:String;
    var ?scale:Float;
    var ?scaleX:Float;
    var ?scaleY:Float;
    var ?scrollFactor:Array<Float>;
    var ?sing_duration:Float;
    var ?healthicon:String;
    var ?position:Array<Float>;
    var ?camera_position:Array<Float>;
    var ?flip_x:Bool;
    var ?no_antialiasing:Bool;
    var ?healthbar_colors:Array<Int>;
    var ?tex:String;
    var ?notitles:Bool;
    var ?vocals_file:String;
    var ?_editor_isPlayer:Bool;
}

class Character extends FlxSprite
{
    public var animOffsets:Map<String, Array<Dynamic>>;
    /** Codename Character.globalOffset: desplazamiento de dibujo; no altera x/y. */
    public var globalOffset:FlxPoint = new FlxPoint();
    /** Posición visual X con el mismo globalOffset que usa el seguimiento de cámara Codename. */
    public function drawX():Float return x + (globalOffset != null ? globalOffset.x : 0);
    // Si el rol del personaje difiere del slot, adapta los offsets de animación a la orientación de ese slot.
    public var mirrorOffsets:Bool = false;
    var _mirrorIdle:String = null;

    function animSrcWidth(name:String):Float
    {
        try
        {
            var a = animation.getByName(name);
            if (a == null || a.frames == null || a.frames.length == 0 || frames == null) return frameWidth;
            var f = frames.frames[a.frames[0]];
            return f != null ? f.sourceSize.x : frameWidth;
        }
        catch (e:Dynamic) { return frameWidth; }
    }

    // o'x = (wA - oA.x) + (2*oIdle.x - wIdle): espejo respecto al centro del idle; y no cambia.
    function mirroredOffset(name:String, off:Array<Dynamic>):Array<Dynamic>
    {
        try
        {
            if (_mirrorIdle == null)
                _mirrorIdle = hasAnimation("idle") ? "idle" : (hasAnimation("danceLeft") ? "danceLeft" : "");
            if (_mirrorIdle == "") return off;
            var oi = getOffset(_mirrorIdle);
            var ox:Float = (animSrcWidth(name) - off[0]) + (2 * oi[0] - animSrcWidth(_mirrorIdle));
            return [ox, off[1]];
        }
        catch (e:Dynamic) { trace('[Character] mirroredOffset "$curCharacter": $e'); return off; }
    }
    public var isCodenameChar:Bool = false;
    public var isVSliceChar:Bool = false;
    public var vsStageScale:Float = 1; // escala del stage V-Slice ya aplicada
    /**
     * FlxSprite.updateHitbox deja offset = 0.5 * (frameSize - hitboxSize), que centra el sprite escalado en su caja.
     * V-Slice (Bopper.getScreenPosition) lo conserva además del offset de animación; se suma en cada playAnim.
     */
    public var vsCenter:Array<Float> = [0, 0];

    /** Mide el centrado con el idle puesto (V-Slice: resetCharacter = dance + updateHitbox) y recoloca el offset. */
    public function vsRefreshCenter():Void
    {
        var idle = hasAnimation("idle") ? "idle" : (hasAnimation("danceLeft") ? "danceLeft" : null);
        if (idle == null) return;
        try
        {
            vsCenter = [0, 0];
            animation.play(idle, true);
            updateHitbox();
            vsCenter = [0.5 * (frameWidth - width), 0.5 * (frameHeight - height)];
            var o = getOffset(idle);
            offset.set(o[0] + vsCenter[0], o[1] + vsCenter[1]);
        }
        catch (e:Dynamic) { trace('[Character] vsRefreshCenter "$curCharacter": $e'); }
    }
    public function drawY():Float return y + (globalOffset != null ? globalOffset.y : 0);
    public var debugMode:Bool = false;
    public var isPlayer:Bool = false;
    public var curCharacter:String = "bf";
    // Psych: textura del personaje; scripts la leen con getProperty('boyfriend.imageFile') para crear ghosts/trails.
    public var imageFile:String = "";
    public var colorSwap:ColorSwap = null;
    public var barColor:FlxColor = FlxColor.WHITE;
    public var holdTimer:Float = 0; // solo para scripts que lo consultan; el sustain se decide con lastHit
    // Conductor.songPosition de la última animación de canto (portado de Codename Engine).
    public var lastHit:Float = -999999;

    // Cantidad de frames finales de la animación de canto que se alternan mientras dura un sustain.
    public var sustainLoopFrameCount:Int = 2;
    var sustainLoopTimer:Float = 0;
    var sustainLoopIndex:Int = 0;
    public var heyTimer:Float = 0;
    public var specialAnim:Bool = false;
    public var animationsArray:Array<AnimData> = [];
    public var positionArray:Array<Float> = [0, 0];
    public var cameraPosition:Array<Float> = [0, 0];
    public var originalFlipX:Bool = false;
    // true si el personaje cumple el rol contrario al que declara su JSON; playAnim invierte left<->right.
    public var needsDirectionSwap:Bool = false;
    // Slot de GF: nunca invierte singLEFT/singRIGHT aunque su JSON diga _editor_isPlayer:true (Psych no invierte nada).
    public var isGirlfriendSlot(default, set):Bool = false;
    function set_isGirlfriendSlot(v:Bool):Bool
    {
        isGirlfriendSlot = v;
        if (v) { needsDirectionSwap = false; mirrorOffsets = false; }
        return v;
    }
    public var singDuration:Float = 4;
    public var stunned:Bool = false;
    public var charHealthColor:FlxColor = FlxColor.WHITE;
    public var healthIcon:String = "face";
    public var healthColorArray:Array<Int> = [161, 161, 161];
    // vocals_file (Psych 1.0.4+): archivo de voces de este personaje, relativo a songs/<song>/ y sin extensión.
    // null = convención Voices-<lado> de Paths.voices().
    public var vocalsFile:String = null;

    private var charData:CharacterData;
    public var motionTrail:CharacterTrail = null;
    var danceLeft:Bool = false;
    public var layers:Map<String, FlxSprite> = new Map<String, FlxSprite>();
    public var layerAnimOffsets:Map<String, Map<String, Array<Dynamic>>> = new Map();
    public var danceIdle:Bool = false;
    // Psych danceEveryNumBeats (1 con danceLeft/danceRight, 2 con idle). Solo lo leen scripts; el bopper no lo usa.
    public var danceEveryNumBeats:Int = 2;
    /** <character interval="N"> de Codename (0 = sin especificar -> bopper normal). */
    public var cnBeatInterval:Int = 0;
    public var skipDance:Bool = false;
    public var idleSuffix:String = '';
    public var hasMissAnimations:Bool = false;
    var _lastPlayedAnimation:String = '';

    private var _isSustaining:Bool = false;
    public var isSustaining(get, set):Bool;
    public function get_isSustaining():Bool return _isSustaining;
    public function set_isSustaining(val:Bool):Bool {
        _isSustaining = val;
        if (val)
        {
            sustainLoopTimer = 0;
            sustainLoopIndex = 0;
        }
        if (!val && animation.curAnim != null && (animation.curAnim.name.startsWith("sing") || animation.curAnim.name.endsWith("Sing"))) {
            if (animation.curAnim.looped) {
                animation.curAnim.looped = false;
                animation.play(animation.curAnim.name, true);
                holdTimer = 0;
            }
        }
        return _isSustaining;
    }

    public function new(x:Float, y:Float, character:String = "bf", isPlayer:Bool = false)
    {
        super(x, y);
        animOffsets = new Map();
        curCharacter = character;
        this.isPlayer = isPlayer;
        loadCharacter(character);
        if (graphic == null && !layers.iterator().hasNext()) createFallbackSprite();
    }

    public function loadCharacter(character:String):Void
    {
        var json:CharacterData = getCharacterData(character, this);
        if (json == null)
        {
            if (character == "bf")
            {
                createFallbackSprite();
            }
            else
            {
                loadCharacter("bf");
            }
            return;
        }

        charData = json;
        antialiasing = (json.no_antialiasing != null) ? !json.no_antialiasing : ClientPrefs.globalAntialiasing;

        var texture:String = (json.tex != null && json.tex.length > 0) ? json.tex : (json.image != null && json.image.length > 0) ? json.image : character;
        imageFile = texture;
        var texturePath = texture.startsWith("characters/") ? texture : 'characters/$texture';
        var activeModDir = chimera.backend.ModContext.activeModDir;
        var atlas:FlxAtlasFrames = null;
        if (atlasSprite != null) { atlasSprite.destroy(); atlasSprite = null; }
        var atlasChar = false;
        var animPath:Dynamic = Reflect.field(json, "_animateAtlas");
        // Psych 1.0: images/<image>/Animation.json -> personaje de atlas de Animate.
        if (animPath == null && texture.indexOf(",") == -1 && _animateDir(texturePath) != null) animPath = texturePath;
        if (animPath != null) atlasChar = setupAnimateAtlas(Std.string(animPath), json);
        // Varias imágenes "a,b,c" (Psych 0.7 multi-atlas; V-Slice multisparrow convertido) -> un solo atlas.
        if (!atlasChar && texture.indexOf(",") != -1)
        {
            var keys = [for (t in texture.split(",")) { var k = t.trim(); k.startsWith("characters/") ? k : 'characters/$k'; }];
            try { atlas = Paths.getMultiAtlas(keys); } catch (e:Dynamic) { trace('[Character] multi-atlas "$texture": $e'); }
            imageFile = keys[0];
        }
        if (atlas == null && !atlasChar) atlas = Paths.getSparrowAtlas(texturePath, null, activeModDir);

        if (atlas == null && !atlasChar) atlas = Paths.getSparrowAtlas(texture, null, activeModDir);

        if (atlasChar) {}
        else if (atlas != null)
        {
            frames = atlas;
        }
        else
        {
            trace('[Character] ⚠ "$character": no se encontró el ATLAS SPARROW (imagen+XML) en "$texturePath" ni "$texture" — cayendo a imagen simple sin animaciones reales.');
            trace('[Character] Si esperabas animaciones aquí, confirmá que exista tanto el .png COMO el .xml con el mismo nombre exacto en la carpeta real del mod.');

            var simple = Paths.image(texturePath, null, activeModDir);
            if (simple == null) simple = Paths.image(texture, null, activeModDir);

            if (simple != null)
                loadGraphic(simple);
            else
            {
                if (json.layers == null || json.layers.length == 0)
                {
                    createFallbackSprite();
                    return;
                }
            }
        }

        if (json.animations != null && json.animations.length > 0)
        {
            animationsArray = json.animations;
            var successCount = 0;
            for (anim in json.animations)
            {
                var success = atlasChar ? addAtlasAnim(anim) : addAnimByPrefixTolerant(this, anim.anim, anim.name, sanitizeFps(anim.fps), anim.loop, anim.indices);
                if (success)
                {
                    successCount++;
                    var off = normalizeOffsets(anim.offsets);
                    addOffset(anim.anim, off[0], off[1]);
                }
                else
                {
                    addOffset(anim.anim, 0, 0);
                }
            }

            if (!atlasChar) doubleSparseFrames();

            // No siempre es error: hay mods que declaran prefijos inexistentes para ocultar un personaje (p. ej. gf).
            if (successCount == 0)
            {
                trace('[Character] "$character": ninguna animación coincidió con el atlas "$texture" — si es intencional (personaje invisible obligatorio en el chart), ignorá este mensaje. Si no lo es, revisá que no haya otro archivo con este mismo nombre en otra carpeta del mod.');
            }
        }
        else
        {
            if (frames != null && framePrefixExists(this, "idle"))
                addAnimByPrefixTolerant(this, "idle", "idle", 24, true);
        }

        danceIdle = findDanceAnim("danceLeft") != null && findDanceAnim("danceRight") != null;
        danceEveryNumBeats = danceIdle ? 1 : 2;

        if (json.layers != null && json.layers.length > 0)
        {
            for (layerDef in json.layers)
            {
                var layerSprite = new FlxSprite(0, 0);
                var layerTexture = layerDef.image;

                if (layerTexture == null) layerTexture = texture;
                var layerTexturePath = layerTexture.startsWith("characters/") ? layerTexture : 'characters/$layerTexture';
                var layerAtlas = Paths.getSparrowAtlas(layerTexturePath, null, activeModDir);
                if (layerAtlas == null) layerAtlas = Paths.getSparrowAtlas(layerTexture, null, activeModDir);

                if (layerAtlas != null)
                {
                    layerSprite.frames = layerAtlas;
                }
                else
                {
                    var layerImage = Paths.image(layerTexturePath, null, activeModDir);
                    if (layerImage == null) layerImage = Paths.image(layerTexture, null, activeModDir);
                    if (layerImage != null)
                        layerSprite.loadGraphic(layerImage);
                }

                if (layerSprite.frames == null && layerSprite.graphic == null) continue;

                var layerAnimOff = new Map<String, Array<Dynamic>>();
                if (layerDef.animations != null)
                {
                    for (anim in layerDef.animations)
                    {
                        var success = addAnimByPrefixTolerant(layerSprite, anim.anim, anim.name, sanitizeFps(anim.fps), anim.loop, anim.indices);
                        if (success)
                        {
                            layerAnimOff.set(anim.anim, normalizeOffsets(anim.offsets));
                        }
                        else
                        {
                            layerAnimOff.set(anim.anim, [0, 0]);
                        }
                    }
                }
                layerAnimOffsets.set(layerDef.name, layerAnimOff);

                if (layerDef.scale != null && layerDef.scale > 0)
                    layerSprite.scale.set(layerDef.scale, layerDef.scale);
                else if (layerDef.scaleX != null && layerDef.scaleY != null)
                    layerSprite.scale.set(layerDef.scaleX, layerDef.scaleY);
                else if (layerDef.scaleX != null)
                    layerSprite.scale.set(layerDef.scaleX, layerDef.scaleX);
                else if (layerDef.scaleY != null)
                    layerSprite.scale.set(layerDef.scaleY, layerDef.scaleY);
                else if (json.scale != null)
                    layerSprite.scale.set(json.scale, json.scale);

                layerSprite.updateHitbox();

                if (layerDef.position != null && layerDef.position.length >= 2)
                    layerSprite.setPosition(layerDef.position[0], layerDef.position[1]);

                if (layerDef.flip_x != null && layerDef.flip_x) layerSprite.flipX = true;
                layerSprite.antialiasing = antialiasing;
                layerSprite.scrollFactor.set(scrollFactor.x, scrollFactor.y);
                layers.set(layerDef.name, layerSprite);
                setupLayerIdleLoop(layerSprite);
            }
        }

        if (json.scale != null && json.scale > 0)
        {
            scale.set(json.scale, json.scale);
            updateHitbox();
        }
        else if (json.scaleX != null && json.scaleY != null)
        {
            scale.set(json.scaleX, json.scaleY);
            updateHitbox();
        }
        else if (json.scaleX != null)
        {
            scale.set(json.scaleX, json.scaleX);
            updateHitbox();
        }
        else if (json.scaleY != null)
        {
            scale.set(json.scaleY, json.scaleY);
            updateHitbox();
        }

        if (json.scrollFactor != null && json.scrollFactor.length >= 2)
            scrollFactor.set(json.scrollFactor[0], json.scrollFactor[1]);

        if (json.sing_duration != null && json.sing_duration > 0)
            singDuration = json.sing_duration;
        else if (singDuration <= 0)
            singDuration = 4;

        healthIcon = (json.healthicon != null) ? json.healthicon : character;

        healthColorArray = (json.healthbar_colors != null && json.healthbar_colors.length >= 3)
            ? [json.healthbar_colors[0], json.healthbar_colors[1], json.healthbar_colors[2]]
            : [161, 161, 161];
        charHealthColor = FlxColor.fromRGB(healthColorArray[0], healthColorArray[1], healthColorArray[2]);
        barColor = charHealthColor;

        // Codename: x/y del XML son globalOffset; se suman al dibujar y x queda en la posición del stage.
        isCodenameChar = (Reflect.field(json, "_cnXml") == true);
        if (isCodenameChar)
        {
            x -= positionArray[0];
            y -= positionArray[1];
            positionArray = [0, 0];
            var cp:Dynamic = json.position;
            globalOffset.set((cp != null && cp.length > 0) ? cp[0] : 0, (cp != null && cp.length > 1) ? cp[1] : 0);
        }
        else if (json.position != null && json.position.length >= 2)
        {
            // Se resta el offset del personaje anterior antes de aplicar el nuevo; si no, se acumulan (Change Character).
            x -= positionArray[0];
            y -= positionArray[1];
            positionArray = json.position;
            x += json.position[0];
            y += json.position[1];
        }
        else if (positionArray[0] != 0 || positionArray[1] != 0)
        {
            x -= positionArray[0];
            y -= positionArray[1];
            positionArray = [0, 0];
        }
        if (json.camera_position != null && json.camera_position.length >= 2)
            cameraPosition = json.camera_position;

        vocalsFile = (json.vocals_file != null && json.vocals_file.length > 0) ? json.vocals_file : null;

        if (json.flip_x != null && json.flip_x) flipX = !flipX;
        originalFlipX = flipX;
        // V-Slice (Stage.addCharacter): BF flipX = !data.flipX, GF/DAD flipX = data.flipX; misma regla que Psych.
        isVSliceChar = (Reflect.field(json, "_vslice") == true);
        if (isPlayer) flipX = !originalFlipX;
        vsCenter = [0, 0];
        if (isVSliceChar) vsRefreshCenter();

        var declaredAsPlayer:Bool = (json._editor_isPlayer != null) ? json._editor_isPlayer : isPlayer;
        needsDirectionSwap = !isGirlfriendSlot && !isVSliceChar && (declaredAsPlayer != isPlayer);
        mirrorOffsets = needsDirectionSwap && json._editor_isPlayer != null;
        // La compensación de rol queda en globalOffset para que dibujo y cámara compartan el mismo ancla.
        if (isCodenameChar && needsDirectionSwap && json.position != null && json.position.length > 0)
        {
            var rolePositionCorrection:Float = (isPlayer ? 2 : -2) * json.position[0];
            globalOffset.x += rolePositionCorrection;
            if (rolePositionCorrection != 0)
                trace('[Character] Codename "$character": ajuste horizontal de rol ${rolePositionCorrection}px.');
        }
        var cnIv:Dynamic = Reflect.field(json, "_cnInterval");
        cnBeatInterval = (cnIv != null) ? Std.int(cnIv) : 0;

        hasMissAnimations = hasAnimation('singLEFTmiss') || hasAnimation('singDOWNmiss') || hasAnimation('singUPmiss') || hasAnimation('singRIGHTmiss');
        recalculateDanceIdle();
        setupIdleLoop();

        var initialIdle = findDanceAnim("idle");
        if (initialIdle == null) initialIdle = findDanceAnim("danceLeft");
        if (initialIdle == null) initialIdle = findDanceAnim("danceRight");
        if (initialIdle != null) playAnim(initialIdle, true);

        if (isCodenameChar)
        {
            var pack = chimera.codename.CnScriptPack.current;
            if (pack != null) pack.finishCharacterScriptLoad(this);
        }
    }

    /**
     * Devuelve el prefijo con el case exacto del atlas que coincide con `prefix` sin distinguir mayúsculas, o null.
     * Necesario porque FlxAnimationController.addByPrefix distingue mayúsculas.
     */
    function resolveActualPrefix(sprite:FlxSprite, prefix:String):String
    {
        if (sprite.frames == null || sprite.frames.frames == null) return null;
        var lp = prefix.toLowerCase();
        // Coincidencia exacta primero; si falla, se compara sin espacios, guiones ni underscores (varían por exportador).
        for (f in sprite.frames.frames)
        {
            if (f.name == null) continue;
            var lname = f.name.toLowerCase();
            if (StringTools.startsWith(lname, lp))
                return f.name.substr(0, prefix.length);
        }
        var normalizedPrefix = normalizeAnimNameForMatch(prefix);
        if (normalizedPrefix.length == 0) return null;
        for (f in sprite.frames.frames)
        {
            if (f.name == null) continue;
            var normalizedFrameStart = normalizeAnimNameForMatch(f.name.substr(0, Std.int(Math.min(f.name.length, prefix.length + 10))));
            if (StringTools.startsWith(normalizedFrameStart, normalizedPrefix))
            {
                // Reconstruye el prefijo con los separadores originales del atlas: avanza por el nombre del frame hasta
                // acumular tantos caracteres significativos como tiene normalizedPrefix.
                var realChars = 0;
                var cutAt = 0;
                for (i in 0...f.name.length)
                {
                    var ch = f.name.charAt(i);
                    if (ch != " " && ch != "-" && ch != "_") realChars++;
                    cutAt = i + 1;
                    if (realChars >= normalizedPrefix.length) break;
                }
                return f.name.substr(0, cutAt);
            }
        }
        return null;
    }

    function framePrefixExists(sprite:FlxSprite, prefix:String):Bool
    {
        if (sprite.frames == null || sprite.frames.frames == null) return false;
        var lp = prefix.toLowerCase();
        for (f in sprite.frames.frames)
            if (f.name != null && StringTools.startsWith(f.name.toLowerCase(), lp))
                return true;
        return false;
    }

    static function normalizeAnimNameForMatch(name:String):String
    {
        if (name == null) return "";
        return name.toLowerCase()
            .split(" ").join("")
            .split("-").join("")
            .split("_").join("");
    }

    public function findRegisteredAnimNormalized(animName:String):String
    {
        var target = normalizeAnimNameForMatch(animName);
        if (target.length == 0) return null;
        var names = animation.getNameList();
        if (names == null) return null;
        for (n in names)
            if (normalizeAnimNameForMatch(n) == target) return n;
        return null;
    }

    /** Prueba sing<DIR>miss, <dir>Miss y sing<DIR>Miss; como último recurso, coincidencia normalizada. */
    public function resolveMissAnim(dirName:String):String
    {
        var candidates = [
            'sing${dirName.toUpperCase()}miss',
            dirName + "Miss",
            'sing${dirName.toUpperCase()}Miss',
        ];
        for (candidate in candidates)
            if (hasAnimation(candidate)) return candidate;
        return findRegisteredAnimNormalized('sing${dirName}miss');
    }

    // Último bloque numérico al final del nombre de frame (tolera extensión, p. ej. "walk0007.png"); null si no hay.
    // FlxFrame.sortByName hace parseInt de lo que sigue al prefijo: " Hair blowing0024" da null y queda con orden 0.
    static function extractTrailingFrameNumber(name:String):Null<Int>
    {
        if (name == null || name.length == 0) return null;
        var end = name.length;
        var lastDot = name.lastIndexOf(".");
        if (lastDot > 0) end = lastDot;
        var i = end;
        while (i > 0 && name.charCodeAt(i - 1) >= "0".code && name.charCodeAt(i - 1) <= "9".code) i--;
        if (i == end) return null;
        return Std.parseInt(name.substring(i, end));
    }

    /**
     * fps llega de Json.parse sin validar (null, Float, 0 o NaN pese al typedef). Con fps <= 0 o NaN la animación
     * se congela en el primer frame (delay = 1 / frameRate). Fallback: 24.
     */
    static inline function sanitizeFps(fps:Dynamic):Int
    {
        // El null se comprueba sobre el Dynamic: en targets estáticos (cpp) un Float nunca es null.
        if (fps == null) return 24;
        var f:Float = fps;
        if (Math.isNaN(f) || f <= 0) return 24;
        return Std.int(f);
    }

    /** Completa offsets incompletos: [5] -> [5,0] (Psych: offsets[1] vale 0 si falta); null o vacío -> [0,0]. */
    static inline function normalizeOffsets(offsets:Array<Int>):Array<Int>
    {
        if (offsets == null || offsets.length == 0) return [0, 0];
        if (offsets.length == 1) return [offsets[0], 0];
        return [offsets[0], offsets[1]];
    }

    // Sustituye a addByPrefix: ordena los frames por número final (extractTrailingFrameNumber) y usa addByNames.
    // También lo usan addAnimationByPrefix (Lua) y BGSprite.
    public static function addByPrefixSorted(sprite:FlxSprite, animName:String, prefix:String, fps:Int, loop:Bool):Bool
    {
        if (sprite.frames == null || sprite.frames.frames == null) return false;
        var matches:Array<{name:String, order:Int, seq:Int}> = [];
        var seq = 0;
        for (f in sprite.frames.frames)
        {
            if (f.name != null && StringTools.startsWith(f.name, prefix))
            {
                var num = extractTrailingFrameNumber(f.name);
                matches.push({name: f.name, order: (num != null ? num : 0), seq: seq});
                seq++;
            }
        }
        if (matches.length == 0) return false;
        matches.sort(function(a, b) {
            if (a.order != b.order) return a.order - b.order;
            return a.seq - b.seq;
        });
        var names:Array<String> = [for (m in matches) m.name];
        sprite.animation.addByNames(animName, names, fps, loop);
        return sprite.animation.getByName(animName) != null;
    }

    // Animaciones de 2-4 frames: cada frame se repite y el fps se duplica (misma duración) para que el trail tenga más muestras.
    function doubleSparseFrames():Void
    {
        try
        {
            for (name in animation.getNameList())
            {
                var a = animation.getByName(name);
                if (a == null || a.frames == null || a.frames.length < 2 || a.frames.length > 4) continue;
                var dup:Array<Int> = [];
                for (fr in a.frames) { dup.push(fr); dup.push(fr); }
                a.frames = dup;
                a.frameRate = a.frameRate * 2;
            }
        }
        catch (e:Dynamic) { trace('[Character] doubleSparseFrames: $e'); }
    }

    function addAnimByPrefixTolerant(sprite:FlxSprite, animName:String, prefix:String, fps:Int, loop:Bool, ?indices:Array<Int>):Bool
    {
        if (sprite.frames == null || sprite.frames.frames == null) return false;
        if (sprite.animation.getByName(animName) != null) return true;
        var useIndices:Bool = (indices != null && indices.length > 0);

        var realPrefix = resolveActualPrefix(sprite, prefix);
        if (realPrefix != null)
        {
            if (useIndices) sprite.animation.addByIndices(animName, realPrefix, indices, "", fps, loop);
            else addByPrefixSorted(sprite, animName, realPrefix, fps, loop);
            return sprite.animation.getByName(animName) != null;
        }

        var search = prefix.replace(" ", "");
        for (f in sprite.frames.frames)
        {
            if (f.name != null && f.name.toLowerCase().indexOf(search.toLowerCase()) != -1)
            {
                var actualPrefix = f.name;
                for (i in 0...actualPrefix.length)
                {
                    var ch = actualPrefix.charAt(actualPrefix.length - 1 - i);
                    if (ch >= '0' && ch <= '9')
                        actualPrefix = actualPrefix.substr(0, actualPrefix.length - 1 - i);
                    else
                        break;
                }
                if (actualPrefix.length > 0 && framePrefixExists(sprite, actualPrefix))
                {
                    var finalPrefix = resolveActualPrefix(sprite, actualPrefix);
                    if (finalPrefix != null)
                    {
                        if (useIndices) sprite.animation.addByIndices(animName, finalPrefix, indices, "", fps, loop);
                        else addByPrefixSorted(sprite, animName, finalPrefix, fps, loop);
                        return sprite.animation.getByName(animName) != null;
                    }
                }
            }
        }

        var aliasGroups:Map<String, Array<String>> = [
            "left"    => ["left", "arrowleft", "note_left", "singleft", "notesleft"],
            "down"    => ["down", "arrowdown", "note_down", "singdown", "notesdown"],
            "up"      => ["up", "arrowup", "note_up", "singup", "notesup"],
            "right"   => ["right", "arrowright", "note_right", "singright", "notesright"],
            "idle"    => ["idle", "bfidle", "danceidle", "idledance"],
            "confirm" => ["confirm", "arrowconfirm", "note_confirm", "press"]
        ];

        var lowerPrefix = prefix.toLowerCase().replace(" ", "").replace("-", "").replace("_", "");
        for (group in aliasGroups.keys())
        {
            var variants = aliasGroups.get(group);
            if (!variants.contains(lowerPrefix) && lowerPrefix.indexOf(group) == -1) continue;

            for (variant in variants)
            {
                var realPrefixAlias = resolveActualPrefix(sprite, variant);
                if (realPrefixAlias != null)
                {
                    if (useIndices) sprite.animation.addByIndices(animName, realPrefixAlias, indices, "", fps, loop);
                    else addByPrefixSorted(sprite, animName, realPrefixAlias, fps, loop);
                    if (sprite.animation.getByName(animName) != null)
                    {
                        trace('[Character] Animación "$animName" resuelta por variación de nombre: "$prefix" -> "$realPrefixAlias"');
                        return true;
                    }
                }
            }
        }

        return false;
    }

    var _idleLoopSetup:Bool = false;
    function setupIdleLoop():Void
    {
        if (_idleLoopSetup) return;
        _idleLoopSetup = true;
        animation.onFinish.add(function(animName:String):Void
        {
            // Psych (Character.update): toda animación con specialAnim que termina libera specialAnim y vuelve a idle.
            if (specialAnim)
            {
                specialAnim = false;
                dance();
                return;
            }

            if (animName == "idle" || animName == "danceLeft" || animName == "danceRight")
                return;

            if (isSingAnimName(animName))
            {
                if (_isSustaining)
                {
                    var anim = animation.getByName(animName);
                    if (anim != null && !anim.looped)
                        animation.play(animName, true);
                }
                else
                {
                    dance();
                }
                return;
            }

            dance();
        });
    }

    var _layerIdleLoopSetup:Map<FlxSprite, Bool> = new Map();
    function setupLayerIdleLoop(layer:FlxSprite):Void
    {
        if (_layerIdleLoopSetup.exists(layer)) return;
        _layerIdleLoopSetup.set(layer, true);
        layer.animation.onFinish.add(function(animName:String):Void
        {
            if (specialAnim)
            {
                if (layer.animation.getByName("idle") != null)
                    layer.animation.play("idle", true);
                else if (layer.animation.getByName("danceLeft") != null)
                    layer.animation.play("danceLeft", true);
                return;
            }

            if (animName == "idle" || animName == "danceLeft" || animName == "danceRight")
                return;

            if (animName.startsWith("sing") || animName.endsWith("Sing"))
            {
                if (_isSustaining)
                {
                    var anim = layer.animation.getByName(animName);
                    if (anim != null && !anim.looped)
                        layer.animation.play(animName, true);
                }
                else
                {
                    if (layer.animation.getByName("idle") != null)
                        layer.animation.play("idle", true);
                    else if (layer.animation.getByName("danceLeft") != null)
                        layer.animation.play("danceLeft", true);
                }
                return;
            }

            if (layer.animation.getByName("idle") != null)
                layer.animation.play("idle", true);
            else if (layer.animation.getByName("danceLeft") != null)
                layer.animation.play("danceLeft", true);
        });
    }

    public function getLayers():Array<FlxSprite>
    {
        var arr:Array<FlxSprite> = [];
        for (layer in layers) arr.push(layer);
        return arr;
    }

    function createFallbackSprite():Void
    {
        makeGraphic(150, 150, FlxColor.MAGENTA);
        alpha = 1;
        healthIcon = "face";
        animation.add("idle", [0], 1, false);
        animation.play("idle");
    }

    public static function getCharacterDataPublic(character:String):CharacterData
    {
        return getCharacterData(character);
    }

    // Texto del JSON/XML por personaje+mod: evita releer disco al cambiar de personaje en pleno gameplay.
    // Se limpia en cada carga de canción (LoadingState).
    static var _dataTextCache:Map<String, {text:String, xml:Bool}> = new Map();
    public static function clearDataCache():Void _dataTextCache = new Map();

    static function getCharacterData(character:String, ?instance:Character):CharacterData
    {
        var cacheKey:String = chimera.backend.ModContext.activeModDir + "|" + character;
        var cached = _dataTextCache.get(cacheKey);
        if (cached != null)
        {
            try { return cached.xml ? codenameXmlToData(cached.text, character, instance) : parseCharJson(cached.text, character); }
            catch (e:Dynamic) { _dataTextCache.remove(cacheKey); }
        }
        var data:CharacterData = getCharacterDataUncached(character, cacheKey, instance);
        return data;
    }

    static function getCharacterDataUncached(character:String, cacheKey:String, ?instance:Character):CharacterData
    {
        var paths:Array<String> = [
            Paths.modFolderPath('characters/$character.json'),
            Paths.modFolderPath('data/characters/$character.json'),
            'assets/characters/$character.json',
            'assets/data/characters/$character.json',
            'characters/$character.json'
        ];

        for (path in paths)
        {
            if (Paths.exists(path))
            {
                var content = Paths.getTextFromFile(path);
                if (content != null && content.trim().length > 0)
                {
                    try {
                        var parsed:CharacterData = parseCharJson(content, character);
                        _dataTextCache.set(cacheKey, {text: content, xml: false});
                        return parsed;
                    } catch(e:Dynamic) {
                        trace('[Character] No se pudo cargar JSON de "$character" desde "$path": $e');
                        continue;
                    }
                }
            }
        }
        var xmlPaths:Array<String> = [
            Paths.modFolderPath('data/characters/$character.xml'),
            Paths.modFolderPath('characters/$character.xml'),
            'assets/data/characters/$character.xml',
            'assets/characters/$character.xml'
        ];
        for (path in xmlPaths)
        {
            if (path == null || !Paths.exists(path)) continue;
            var content = Paths.getTextFromFile(path);
            if (content == null || content.trim().length == 0) continue;
            try
            {
                var data = codenameXmlToData(content, character, instance);
                if (data != null) { _dataTextCache.set(cacheKey, {text: content, xml: true}); trace('[Character] "$character": cargado desde XML de Codename ($path).'); return data; }
            }
            catch (e:Dynamic) { trace('[Character] XML de Codename inválido "$path": $e'); }
        }
        return null;
    }

    static function parseCharJson(content:String, character:String):CharacterData
    {
        var raw:Dynamic = Json.parse(content);
        if (raw != null && raw.image == null && (raw.renderType != null || raw.assetPath != null)) return vsliceToData(raw, character);
        return cast raw;
    }

    /**
     * Personaje de V-Slice -> CharacterData de Psych. assetPath->image (sin "shared:"), prefix->name, name->anim,
     * frameIndices->indices, offsets->position, singTime->sing_duration, isPixel->no_antialiasing, multisparrow->"a,b,c".
     */
    static function vsliceToData(raw:Dynamic, character:String):CharacterData
    {
        inline function stripLib(p:String):String { var i = p.indexOf(":"); return (i > 0 && i < 12) ? p.substr(i + 1) : p; }
        var render:String = raw.renderType != null ? Std.string(raw.renderType).toLowerCase() : "sparrow";
        var isAtlas = render.indexOf("animateatlas") != -1;
        var images:Array<String> = [];
        if (raw.assetPath != null) images.push(stripLib(Std.string(raw.assetPath)));
        // V-Slice dibuja en -(animOffsets - offsets) * scale (Bopper.getScreenPosition); Psych en -offset.
        var sc:Float = (raw.scale != null) ? raw.scale : 1;
        var gOff:Array<Float> = (raw.offsets != null && (raw.offsets:Array<Dynamic>).length >= 2) ? [raw.offsets[0], raw.offsets[1]] : [0, 0];
        var anims:Array<AnimData> = [];
        var list:Array<Dynamic> = raw.animations != null ? raw.animations : [];
        for (a in list)
        {
            if (a == null || a.name == null) continue;
            if (a.assetPath != null)
            {
                var ap = stripLib(Std.string(a.assetPath));
                if (images.indexOf(ap) == -1) images.push(ap);
            }
            var idx:Array<Int> = (a.frameIndices != null && (a.frameIndices:Array<Int>).length > 0) ? a.frameIndices : null;
            var off:Array<Int> = [0, 0];
            if (a.offsets != null && (a.offsets:Array<Dynamic>).length >= 2) off = [Math.round((a.offsets[0] - gOff[0]) * sc), Math.round((a.offsets[1] - gOff[1]) * sc)];
            else off = [Math.round(-gOff[0] * sc), Math.round(-gOff[1] * sc)];
            anims.push({
                anim: Std.string(a.name),
                name: a.prefix != null ? Std.string(a.prefix) : Std.string(a.name),
                fps: a.frameRate != null ? Std.int(a.frameRate) : 24,
                loop: a.looped == true,
                offsets: off,
                indices: idx
            });
        }
        var off:Array<Float> = gOff;
        var cam:Array<Float> = (raw.cameraOffsets != null && (raw.cameraOffsets:Array<Dynamic>).length >= 2) ? [raw.cameraOffsets[0], raw.cameraOffsets[1]] : [0, 0];
        var data:CharacterData = {
            image: images.length > 0 ? images.join(",") : 'characters/$character',
            scale: raw.scale != null ? raw.scale : 1,
            sing_duration: raw.singTime != null ? raw.singTime : 8,
            healthicon: (raw.healthIcon != null && raw.healthIcon.id != null) ? Std.string(raw.healthIcon.id) : character,
            position: off,
            camera_position: cam,
            flip_x: raw.flipX == true,
            no_antialiasing: raw.isPixel == true,
            animations: anims
        };
        Reflect.setField(data, "_vslice", true);
        if (isAtlas && images.length > 0) Reflect.setField(data, "_animateAtlas", images[0]);
        return data;
    }

    /**
     * <character> de Codename -> CharacterData: sprite->image, isPlayer->_editor_isPlayer, holdTime->sing_duration,
     * color #RRGGBB->healthbar_colors, x/y->position, camx/camy->camera_position; indices acepta "0,1,2" y "0..5".
     */
    static function codenameXmlToData(content:String, character:String, ?instance:Character):CharacterData
    {
        var root:Xml = Xml.parse(content).firstElement();
        if (root == null || root.nodeName.toLowerCase() != "character") return null;
        var pack = instance != null ? chimera.codename.CnScriptPack.current : null;
        if (pack != null)
        {
            try { pack.loadCharacterScripts([instance], true); }
            catch (e:Dynamic) { trace('[Character] script Codename de "$character": $e'); }

            var xmlEvent = new chimera.codename.CnEvent({character: instance, xml: new haxe.xml.Access(root)});
            pack.characterEvent(character, "onCharacterXMLParsed", xmlEvent);
            var changedXml:Dynamic = xmlEvent.get("xml");
            if (changedXml != null)
                try { root = (cast changedXml : haxe.xml.Access).x; } catch (e:Dynamic) {}

            for (node in root.elements())
            {
                var nodeEvent = new chimera.codename.CnEvent({
                    character: instance, node: new haxe.xml.Access(node), name: node.nodeName
                });
                pack.characterEvent(character, "onCharacterNodeParsed", nodeEvent);
            }
        }
        inline function attr(x:Xml, n:String):String return x.exists(n) ? x.get(n) : null;
        inline function fnum(v:String, d:Float):Float { var f = (v == null) ? Math.NaN : Std.parseFloat(v); return Math.isNaN(f) ? d : f; }
        inline function fbool(v:String, d:Bool):Bool return (v == null) ? d : (StringTools.trim(v).toLowerCase() == "true");

        var anims:Array<AnimData> = [];
        for (a in root.elementsNamed("anim"))
        {
            var idx:Array<Int> = null;
            var rawIdx = attr(a, "indices");
            if (rawIdx != null && StringTools.trim(rawIdx).length > 0)
            {
                idx = [];
                for (part in rawIdx.split(","))
                {
                    var p = StringTools.trim(part);
                    var dots = p.indexOf("..");
                    if (dots != -1)
                    {
                        var from:Null<Int> = Std.parseInt(p.substr(0, dots));
                        var to:Null<Int> = Std.parseInt(p.substr(dots + 2));
                        if (from != null && to != null)
                        {
                            if (from <= to) for (i in from...(to + 1)) idx.push(i);
                            else { var i = from; while (i >= to) { idx.push(i); i--; } }
                        }
                    }
                    else
                    {
                        var n:Null<Int> = Std.parseInt(p);
                        if (n != null) idx.push(n);
                    }
                }
            }
            if (attr(a, "name") == null || attr(a, "anim") == null) continue;
            anims.push({
                anim: attr(a, "name"),
                name: attr(a, "anim"),
                fps: Std.int(fnum(attr(a, "fps"), 24)),
                loop: fbool(attr(a, "loop"), false),
                offsets: [Std.int(fnum(attr(a, "x"), 0)), Std.int(fnum(attr(a, "y"), 0))],
                indices: idx
            });
        }

        var colors:Array<Int> = null;
        var col = attr(root, "color");
        if (col != null)
        {
            var parsed:Null<FlxColor> = FlxColor.fromString(StringTools.trim(col));
            if (parsed != null)
            {
                var c:FlxColor = cast parsed;
                colors = [c.red, c.green, c.blue];
            }
        }
        var sprite = attr(root, "sprite");
        var data:CharacterData = {
            animations: anims,
            image: (sprite != null && sprite.length > 0) ? sprite : character,
            scale: fnum(attr(root, "scale"), 1),
            sing_duration: fnum(attr(root, "holdTime"), 4), // default de Codename (Character.holdTime = 4)
            healthicon: attr(root, "icon") != null ? attr(root, "icon") : character,
            position: [fnum(attr(root, "x"), 0), fnum(attr(root, "y"), 0)],
            camera_position: [fnum(attr(root, "camx"), 0), fnum(attr(root, "camy"), 0)],
            flip_x: fbool(attr(root, "flipX"), false),
            no_antialiasing: !fbool(attr(root, "antialiasing"), true),
            _editor_isPlayer: fbool(attr(root, "isPlayer"), false)
        };
        Reflect.setField(data, "_cnXml", true);
        if (colors != null) data.healthbar_colors = colors;
        var iv = attr(root, "interval");
        if (iv != null && Std.parseInt(iv) != null && Std.parseInt(iv) > 0) Reflect.setField(data, "_cnInterval", Std.parseInt(iv));
        return data;
    }

    public function addOffset(name:String, x:Float = 0, y:Float = 0):Void
    {
        animOffsets.set(name, [x, y]);
    }

    public function getOffset(name:String):Array<Dynamic>
    {
        return animOffsets.exists(name) ? animOffsets.get(name) : [0.0, 0.0];
    }

    public function hasAnimation(anim:String):Bool
    {
        return animation.getByName(anim) != null;
    }

    // API de Character de Codename que usan scripts (dad.playSingAnim(dir, "-block"), boyfriend.getAnimName()).
    public var singAnims:Array<String> = ["singLEFT", "singDOWN", "singUP", "singRIGHT"];
    public function getSingAnim(direction:Int, suffix:String = ""):String
        return singAnims[Std.int(Math.abs(direction)) % singAnims.length] + (suffix != null ? suffix : "");

    /** Codename: si no existe la animación con sufijo, usa la base. Context se ignora (Chimera no lo usa). */
    public function playSingAnim(direction:Int, suffix:String = "", ?context:Dynamic, ?force:Null<Bool>, reversed:Bool = false, frame:Int = 0):Void
    {
        var name = getSingAnim(direction, suffix);
        if (!hasAnimation(name)) name = getSingAnim(direction, "");
        playAnim(name, force != false, reversed, frame);
    }

    public function playSingAnimUnsafe(direction:Int, suffix:String = "", ?context:Dynamic, force:Bool = true, reversed:Bool = false, frame:Int = 0):Void
        playAnim(getSingAnim(direction, suffix), force, reversed, frame);

    public function getAnimName():String return animation.curAnim != null ? animation.curAnim.name : null;
    public function hasAnim(anim:String):Bool return hasAnimation(anim);
    public function isAnimFinished():Bool return animation.curAnim == null || animation.curAnim.finished;

    public function isAnimationFinished():Bool
    {
        if (animation.curAnim == null) return false;
        return animation.curAnim.finished;
    }

    public function finishAnimation():Void
    {
        if (animation.curAnim == null) return;
        animation.curAnim.finish();
    }

    public function getAnimationName():String
    {
        return _lastPlayedAnimation;
    }

    public function playAnim(animName:String, force:Bool = false, reversed:Bool = false, frame:Int = 0):Void
    {
        if (isCodenameChar)
        {
            var pack = chimera.codename.CnScriptPack.current;
            if (pack != null)
            {
                var event = new chimera.codename.CnEvent({animName: animName, force: force, reverse: reversed,
                    reversed: reversed, startingFrame: frame, frame: frame, context: "NONE"});
                pack.characterEvent(curCharacter, "onPlayAnim", event);
                if (event.cancelled) return;
                var changedAnim:Dynamic = event.get("animName");
                var changedForce:Dynamic = event.get("force");
                var changedReverse:Dynamic = event.get("reverse");
                if (changedReverse == null) changedReverse = event.get("reversed");
                var changedFrame:Dynamic = event.get("startingFrame");
                if (changedFrame == null) changedFrame = event.get("frame");
                if (changedAnim != null) animName = Std.string(changedAnim);
                if (Std.isOfType(changedForce, Bool)) force = changedForce;
                if (Std.isOfType(changedReverse, Bool)) reversed = changedReverse;
                if (Std.isOfType(changedFrame, Int)) frame = changedFrame;
            }
        }
        if (needsDirectionSwap)
        {
            if (animName.indexOf("LEFT") != -1) animName = StringTools.replace(animName, "LEFT", "RIGHT");
            else if (animName.indexOf("RIGHT") != -1) animName = StringTools.replace(animName, "RIGHT", "LEFT");
            else if (animName.indexOf("left") != -1) animName = StringTools.replace(animName, "left", "right");
            else if (animName.indexOf("right") != -1) animName = StringTools.replace(animName, "right", "left");
        }

        var layerPart:Array<String> = animName.split(":");
        var targetLayer:String = null;
        var localAnim:String = animName;

        if (layerPart.length >= 2)
        {
            targetLayer = layerPart[0];
            localAnim = layerPart[1];
        }

        if (targetLayer != null && layers.exists(targetLayer))
        {
            var layer = layers.get(targetLayer);
            if (layer.animation.getByName(localAnim) == null)
            {
                if (localAnim.toLowerCase().indexOf("miss") != -1)
                {
                    if (layer.animation.getByName("idle" + idleSuffix) != null)
                        layer.animation.play("idle" + idleSuffix, force, reversed, frame);
                    else if (layer.animation.getByName("idle") != null)
                        layer.animation.play("idle", force, reversed, frame);
                }
                return;
            }

            if (!force && layer.animation.curAnim != null && layer.animation.curAnim.name == localAnim) return;

            layer.animation.play(localAnim, force, reversed, frame);
            var offMap = layerAnimOffsets.get(targetLayer);
            if (offMap != null && offMap.exists(localAnim))
            {
                var off = offMap.get(localAnim);
                layer.offset.set(off[0], off[1]);
            }
            else
            {
                layer.offset.set(0, 0);
            }
            _lastPlayedAnimation = localAnim;
            return;
        }

        if (animation.getByName(animName) == null)
        {
            var realMatch = findRegisteredAnimNormalized(animName);
            if (realMatch != null)
            {
                animName = realMatch;
            }
            else if (animName.toLowerCase().indexOf("miss") != -1)
            {
                dance();
                return;
            }
            else return;
        }

        // `specialAnim` solo impide que el baile automático la reemplace; una solicitud distinta puede interrumpirla.
        if (!force && animation.curAnim != null && animation.curAnim.name == animName) return;

        if (animName.endsWith("miss") || animName == "sad" || animName == "hey" || animName == "cheer")
            specialAnim = true;
        else
            specialAnim = false;

        _lastPlayedAnimation = animName;
        animation.play(animName, force, reversed, frame);
        if (atlasSprite != null && atlasSprite.anim != null) try { atlasSprite.anim.play(animName, true, reversed, frame); } catch (e:Dynamic) {}

        // Codename: cada animación de canto refresca lastHit; tryDance vuelve a idle tras singDuration steps sin hits.
        if (isSingAnimName(animName) && !animName.toLowerCase().endsWith("miss"))
            lastHit = Conductor.songPosition;

        if (animation.curAnim != null && (animName.startsWith("sing") || animName.endsWith("Sing")))
        {
            animation.curAnim.looped = false;
        }

        var off = getOffset(animName);
        if (mirrorOffsets && !debugMode) off = mirroredOffset(animName, off);
        offset.set(off[0] + vsCenter[0], off[1] + vsCenter[1]); // vsCenter es 0 salvo en personajes V-Slice

        holdTimer = 0;
    }

    // Atlas de Adobe Animate: se dibuja con un FlxAnimate interno. El Character conserva un gráfico transparente y
    // animaciones "fantasma" con los mismos nombres, fps, loop y frames, así dance/canto/finished siguen funcionando.
    public var atlasSprite:flxanimate.FlxAnimate = null;
    var _atlasMainSymbol:String = null;
    var _atlasLabels:Map<String, {start:Int, len:Int}> = null;

    static function _animateDir(path:String):String
    {
        var p = path;
        var ci = p.indexOf(":");
        if (ci > 0 && ci < 12) p = p.substr(ci + 1);
        for (c in [Paths.modFolderPath('images/$p'), Paths.modFolderPath('shared/images/$p'), 'assets/images/$p', 'assets/shared/images/$p'])
            if (c != null && sys.FileSystem.exists(c + "/Animation.json")) return c;
        return null;
    }

    function setupAnimateAtlas(path:String, json:CharacterData):Bool
    {
        var dir = _animateDir(path);
        if (dir == null) { trace('[Character] "$curCharacter": atlas de Animate no encontrado ($path/Animation.json)'); return false; }
        var built = chimera.scripts.HScriptManager._buildAnimateFramesSys(dir);
        if (built == null) return false;
        try
        {
            var a = new flxanimate.FlxAnimate(0, 0);
            a.loadSeparateAtlas(built.anim, built.frames);
            atlasSprite = a;
            _readAtlasLabels(built.anim);
            // tamaño: el mayor recorte del spritemap como mínimo (flxanimate no da bounds confiables sin dibujar)
            var w:Float = 1, h:Float = 1;
            for (f in built.frames.frames) if (f != null) { if (f.sourceSize.x > w) w = f.sourceSize.x; if (f.sourceSize.y > h) h = f.sourceSize.y; }
            try { a.updateHitbox(); if (a.frameWidth > w) w = a.frameWidth; if (a.frameHeight > h) h = a.frameHeight; } catch (e:Dynamic) {}
            loadGraphic(flixel.FlxG.bitmap.create(Std.int(w), Std.int(h), 0x00000000, false, 'chimera_atlas_${Std.int(w)}x${Std.int(h)}'));
            trace('[Character] "$curCharacter": atlas de Animate $dir (${Std.int(w)}x${Std.int(h)}, ${Lambda.count(_atlasLabels)} etiquetas)');
            return true;
        }
        catch (e:Dynamic)
        {
            trace('[Character] "$curCharacter": error cargando atlas de Animate: $e');
            atlasSprite = null;
            return false;
        }
    }

    /** Etiquetas del timeline principal (AN.TL.L[].FR[].N / I / DU; también con nombres largos). */
    function _readAtlasLabels(animTxt:String):Void
    {
        _atlasLabels = new Map();
        _atlasMainSymbol = null;
        try
        {
            var j:Dynamic = haxe.Json.parse(animTxt);
            var an:Dynamic = j.AN != null ? j.AN : j.ANIMATION;
            if (an == null) return;
            _atlasMainSymbol = an.SN != null ? Std.string(an.SN) : (an.SYMBOL_name != null ? Std.string(an.SYMBOL_name) : null);
            var tl:Dynamic = an.TL != null ? an.TL : an.TIMELINE;
            var layers:Array<Dynamic> = tl != null ? (tl.L != null ? tl.L : tl.LAYERS) : null;
            if (layers == null) return;
            for (l in layers)
            {
                var frs:Array<Dynamic> = l.FR != null ? l.FR : l.Frames;
                if (frs == null) continue;
                for (fr in frs)
                {
                    var n:Dynamic = fr.N != null ? fr.N : fr.name;
                    if (n == null || Std.string(n).length == 0) continue;
                    var i:Int = Std.int(fr.I != null ? fr.I : fr.index);
                    var du:Int = Std.int(fr.DU != null ? fr.DU : fr.duration);
                    if (!_atlasLabels.exists(Std.string(n))) _atlasLabels.set(Std.string(n), {start: i, len: du > 0 ? du : 1});
                }
            }
        }
        catch (e:Dynamic) { trace('[Character] etiquetas de Animate: $e'); }
    }

    function addAtlasAnim(anim:AnimData):Bool
    {
        if (atlasSprite == null || atlasSprite.anim == null || anim == null || anim.anim == null || anim.name == null) return false;
        var fa = atlasSprite.anim;
        var fps = sanitizeFps(anim.fps);
        var idx:Array<Int> = (anim.indices != null && anim.indices.length > 0) ? anim.indices : null;
        var len = 0;
        try
        {
            var byIdx:Dynamic = Reflect.field(fa, "addBySymbolIndices");
            if (fa.symbolDictionary != null && fa.symbolDictionary.exists(anim.name))
            {
                if (idx != null && byIdx != null) { Reflect.callMethod(fa, byIdx, [anim.anim, anim.name, idx, fps, anim.loop == true]); len = idx.length; }
                else { fa.addBySymbol(anim.anim, anim.name, fps, anim.loop == true); len = fa.symbolDictionary.get(anim.name).timeline.totalFrames; }
            }
            else if (_atlasLabels != null && _atlasLabels.exists(anim.name) && _atlasMainSymbol != null && byIdx != null)
            {
                var lb = _atlasLabels.get(anim.name);
                var frames:Array<Int> = idx != null ? [for (k in idx) lb.start + k] : [for (k in 0...lb.len) lb.start + k];
                Reflect.callMethod(fa, byIdx, [anim.anim, _atlasMainSymbol, frames, fps, anim.loop == true]);
                len = frames.length;
            }
            else
            {
                var byLabel:Dynamic = Reflect.field(fa, "addByFrameLabel");
                if (byLabel == null) { trace('[Character] "$curCharacter": "${anim.name}" no es símbolo ni etiqueta del atlas'); return false; }
                Reflect.callMethod(fa, byLabel, [anim.anim, anim.name, fps, anim.loop == true]);
                len = idx != null ? idx.length : 12;
            }
        }
        catch (e:Dynamic) { trace('[Character] "$curCharacter": anim de atlas "${anim.anim}": $e'); return false; }
        if (len <= 0) len = 1;
        animation.add(anim.anim, [for (k in 0...len) 0], fps, anim.loop == true);
        return true;
    }

    function drawAtlas(dx:Float, dy:Float):Void
    {
        var a = atlasSprite;
        if (!visible || alpha <= 0) return;
        a.x = drawX() + dx; a.y = drawY() + dy;
        a.offset.set(offset.x, offset.y);
        a.scale.set(scale.x, scale.y);
        a.flipX = flipX; a.flipY = flipY;
        a.angle = angle;
        a.alpha = alpha;
        a.color = color;
        a.antialiasing = antialiasing;
        a.scrollFactor.set(scrollFactor.x, scrollFactor.y);
        a.cameras = cameras;
        a.shader = shader;
        try { a.draw(); } catch (e:Dynamic) {}
    }

    public function playSpecialAnim(animName:String, force:Bool = true):Void
    {
        if (animName == null) return;
        var resolvedAnim = hasAnimation(animName) ? animName : findRegisteredAnimNormalized(animName);
        if (resolvedAnim == null) return;
        var previousAnim = animation.curAnim != null ? animation.curAnim.name : null;
        playAnim(resolvedAnim, force);
        var currentAnim = animation.curAnim != null ? animation.curAnim.name : null;
        if (currentAnim != null && (currentAnim == resolvedAnim || currentAnim != previousAnim))
            specialAnim = true;
        if (animName.endsWith("miss")) holdTimer = 0;
    }

    override public function draw():Void
    {
        if (motionTrail != null) motionTrail.drawSamples();
        drawBody(0, 0);
    }

    @:allow(chimera.objects.CharacterTrail)
    function drawMotionSample(dx:Float, dy:Float, opacity:Float):Void
    {
        alpha = opacity;
        drawBody(dx, dy);
    }

    // Dibuja otro cuadro de animación en la posición actual con su propio offset, sin cambiar frame ni _frame.
    @:allow(chimera.objects.CharacterTrail)
    function drawPoseSample(poseFrame:flixel.graphics.frames.FlxFrame, offX:Float, offY:Float, opacity:Float):Void
    {
        if (poseFrame == null || atlasSprite != null || clipRect != null || opacity <= 0.004) return;
        var originalX = x;
        var originalY = y;
        var originalOffX = offset.x;
        var originalOffY = offset.y;
        alpha = opacity;
        x = drawX();
        y = drawY();
        offset.set(offX, offY);
        for (camera in getCamerasLegacy())
        {
            if (!camera.visible || !camera.exists || !isOnScreen(camera)) continue;
            drawFrameComplex(poseFrame, camera);
        }
        offset.set(originalOffX, originalOffY);
        x = originalX;
        y = originalY;
    }

    function drawBody(dx:Float, dy:Float):Void
    {
        if (atlasSprite != null) { drawAtlas(dx, dy); return; }
        var drawPosX = drawX() + dx;
        var drawPosY = drawY() + dy;
        if (drawPosX == x && drawPosY == y) { super.draw(); return; }
        var originalX = x;
        var originalY = y;
        x = drawPosX;
        y = drawPosY;
        super.draw();
        x = originalX;
        y = originalY;
    }

    override public function update(elapsed:Float):Void
    {
        if (!debugMode)
        {
            // tryDance (Codename): vuelve a idle comparando lastHit, que playAnim fija en cada animación de canto, contra songPosition.
            if (!specialAnim) tryDance();

            if (heyTimer > 0)
            {
                var rate:Float = 1.0;
                heyTimer -= elapsed * rate;
                if (heyTimer <= 0)
                {
                    var anim = getAnimationName();
                    if (specialAnim && (anim == "hey" || anim == "cheer"))
                    {
                        specialAnim = false;
                        dance();
                    }
                    heyTimer = 0;
                }
            }

            if (animation.curAnim != null && isSingAnimName(animation.curAnim.name) && isAnimationFinished())
            {
                animation.curAnim.paused = true;
            }
        }

        super.update(elapsed);
        if (atlasSprite != null) atlasSprite.update(elapsed);

        for (layer in layers)
        {
            layer.setPosition(drawX(), drawY());
            layer.angle = angle;
            layer.scale.set(scale.x, scale.y);
            layer.flipX = flipX;
            layer.flipY = flipY;
            layer.alpha = alpha;
            layer.color = color;
            layer.antialiasing = antialiasing;
            layer.scrollFactor.set(scrollFactor.x, scrollFactor.y);
        }
    }

    public function recalculateDanceIdle():Void
    {
        var lastDanceIdle:Bool = danceIdle;
        danceIdle = findDanceAnim("danceLeft") != null && findDanceAnim("danceRight") != null;
        // Psych: al cambiar entre idle y danceLeft/Right se reescala danceEveryNumBeats.
        if (lastDanceIdle != danceIdle)
        {
            var calc:Float = danceEveryNumBeats;
            if (danceIdle) calc /= 2; else calc *= 2;
            danceEveryNumBeats = Math.round(Math.max(calc, 1));
        }
    }

    /** Reconoce los dos formatos de animación de canto que usan los mods: "singLEFT" (prefijo) y "leftSing" (sufijo). */
    public static function isSingAnimNamePublic(name:String):Bool
    {
        return isSingAnimName(name);
    }

    static function isSingAnimName(name:String):Bool
    {
        if (name == null) return false;
        var lower = name.toLowerCase();
        if (StringTools.startsWith(lower, "sing")) return true;
        return StringTools.endsWith(lower, "sing");
    }

    /**
     * Solo libera la pose de canto al terminar un sustain. Se llama cada frame: no debe llamar dance() en otro caso;
     * el baile por beat es de PlayState.characterBopper.
     */
    public function tryDance():Void
    {
        if (debugMode) return;
        if (skipDance) return;

        var curName = animation.curAnim != null ? animation.curAnim.name : null;
        var isSinging = curName != null && isSingAnimName(curName) && !curName.toLowerCase().endsWith("miss");

        if (isSinging && lastHit + (Conductor.stepCrochet * singDuration) < Conductor.songPosition)
            dance();
    }

    public function dance():Void
    {
        if (debugMode) return;
        if (specialAnim) return;
        if (skipDance) return;

        if (isCodenameChar)
        {
            var pack = chimera.codename.CnScriptPack.current;
            if (pack != null)
            {
                var event = new chimera.codename.CnEvent({danced: danceLeft});
                pack.characterEvent(curCharacter, "onDance", event);
                if (event.cancelled) return;
                var changed:Dynamic = event.get("danced");
                if (Std.isOfType(changed, Bool)) danceLeft = changed;
            }
        }

        // Codename: el idle simple solo se reinicia si ya terminó (vale para cualquier BPM);
        // danceLeft/danceRight alterna en cada beat aunque la anterior no haya terminado.
        var leftAnim = findDanceAnim("danceLeft");
        var rightAnim = findDanceAnim("danceRight");
        var idleAnim = findDanceAnim("idle");

        if (!danceIdle)
        {
            var curName = animation.curAnim != null ? animation.curAnim.name : null;
            var alreadyDancing = curName != null && (curName == idleAnim || curName == leftAnim || curName == rightAnim);
            if (alreadyDancing && !isAnimationFinished()) return;
        }

        if (danceIdle && leftAnim != null && rightAnim != null)
        {
            danceLeft = !danceLeft;
            playAnim(danceLeft ? leftAnim : rightAnim, true);
        }
        else if (idleAnim != null)
            playAnim(idleAnim, true);
        else if (leftAnim != null)
            playAnim(leftAnim, true);
        else if (rightAnim != null)
            playAnim(rightAnim, true);
    }

    function findDanceAnim(base:String):String
    {
        if (base == null || base.length == 0) return null;
        if (idleSuffix != null && idleSuffix.length > 0)
        {
            var suffixed = findRegisteredAnimNormalized(base + idleSuffix);
            if (suffixed != null) return suffixed;
        }
        return findRegisteredAnimNormalized(base);
    }

    function isAnimationLooping(animName:String):Bool
    {
        if (animationsArray == null) return true;
        for (a in animationsArray)
            if (a.anim == animName) return a.loop == true;
        return true;
    }

    override public function destroy():Void
    {
        if (atlasSprite != null) { atlasSprite.destroy(); atlasSprite = null; }

        for (layer in layers) layer.destroy();
        layers.clear();

        layerAnimOffsets = null;
        animOffsets = null;
        animationsArray = null;
        charData = null;

        super.destroy();
    }
}
