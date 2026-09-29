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
    // Sesión 20: declarado para poder leer el campo real "indices" del JSON (ver
    // addAnimByPrefixTolerant/addAnimByIndices más abajo) -- antes ni existía en el
    // typedef, así que "anim.indices" ni compilaba y el campo quedaba sin usar en ningún
    // lado del archivo.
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
    // vocals_file: presente en prácticamente todo character.json real
    // (formato estándar Psych/Codename) pero nunca se leía. Reservado para
    // voces por-personaje individuales (BF y Dad con streams de audio
    // separados) — el sistema de audio actual solo soporta un Voices.ogg
    // único para toda la canción, así que este campo por ahora se
    // preserva en el typedef sin aplicar efecto real, evitando al menos
    // que Json.parse lo descarte silenciosamente del tipado estático.
    var ?vocals_file:String;
    // _editor_isPlayer: metadato informativo real de Psych/Codename —
    // indica si el personaje fue diseñado como jugador u oponente, para
    // que el editor de personajes pre-seleccione el rol correcto al
    // cargarlo. No afecta el gameplay real (eso ya lo decide isPlayer, el
    // parámetro real pasado al construir el Character según a quién
    // representa en el chart), solo el estado inicial del editor.
    var ?_editor_isPlayer:Bool;
}

class Character extends FlxSprite
{
    public var animOffsets:Map<String, Array<Dynamic>>;
    /** Ronda 88: Codename Character.globalOffset (desplazamiento de dibujo; scripts de Voiid Chronicles lo ajustan). */
    public var globalOffset:FlxPoint = new FlxPoint();
    /** Ronda 139: posición real de dibujo (x/y + globalOffset). Copias visuales (trails, ghost notes) deben usar esto. */
    public function drawX():Float return x + (globalOffset != null ? (cnFlippedOffsets ? -globalOffset.x : globalOffset.x) : 0);
    /** Ronda 161: personaje XML de Codename usado del lado contrario al que declara (isPlayer != playerOffsets):
     *  Codename lo dibuja en x - globalOffset.x y espeja los offsets de animación (Character.playAnim/preDraw). */
    public var cnFlippedOffsets:Bool = false;
    public var isCodenameChar:Bool = false;
    public function drawY():Float return y + (globalOffset != null ? globalOffset.y : 0);
    public var debugMode:Bool = false;
    public var isPlayer:Bool = false;
    public var curCharacter:String = "bf";
    // Sesión 10: imageFile (Psych) — textura del personaje; scripts la usan con
    // getProperty('boyfriend.imageFile') para crear ghosts/trails (ej. trailDoubleNote.lua).
    public var imageFile:String = "";
    public var colorSwap:ColorSwap = null;
    public var barColor:FlxColor = FlxColor.WHITE;
    public var holdTimer:Float = 0; // se mantiene por compatibilidad con mods/scripts externos que lo consulten, ya no se usa internamente para decidir el sustain
    // Timestamp real de Conductor.songPosition la última vez que se
    // reprodujo una animación de canto — mecanismo real portado de
    // Codename Engine, reemplaza el holdTimer acumulado por elapsed.
    public var lastHit:Float = -999999;

    // Sistema real de loop de últimos frames durante sustain — pedido
    // explícito del usuario: en vez de congelar en un único frame
    // estático, se alterna manualmente entre los últimos N frames reales
    // de la animación de canto mientras dure la nota larga, dando
    // sensación de "sostenido con vida". Configurable por personaje real
    // vía este campo público (por si algún atlas necesita más/menos
    // frames de "hold" real para verse bien).
    public var sustainLoopFrameCount:Int = 2;
    var sustainLoopTimer:Float = 0;
    var sustainLoopIndex:Int = 0;
    public var heyTimer:Float = 0;
    public var specialAnim:Bool = false;
    public var animationsArray:Array<AnimData> = [];
    public var positionArray:Array<Float> = [0, 0];
    public var cameraPosition:Array<Float> = [0, 0];
    public var originalFlipX:Bool = false;
    // true si este personaje fue diseñado para un rol (jugador/oponente)
    // distinto al que realmente está cumpliendo ahora — playAnim()
    // consulta esto para invertir left<->right en el nombre real de
    // animación que reproduce.
    public var needsDirectionSwap:Bool = false;
    // Ronda 55g: true para el personaje del slot de GF. GF nunca invierte singLEFT/singRIGHT aunque su
    // JSON diga _editor_isPlayer:true (personaje "playable" usado como GF); Psych no invierte nada.
    public var isGirlfriendSlot(default, set):Bool = false;
    function set_isGirlfriendSlot(v:Bool):Bool
    {
        isGirlfriendSlot = v;
        if (v) needsDirectionSwap = false;
        return v;
    }
    public var singDuration:Float = 4;
    public var stunned:Bool = false;
    public var charHealthColor:FlxColor = FlxColor.WHITE;
    public var healthIcon:String = "face";
    public var healthColorArray:Array<Int> = [161, 161, 161];
    // vocals_file (Psych 1.0.4+): override real de archivo de voces
    // específico de este personaje, ruta relativa a songs/<song>/ sin
    // extensión. null/vacío = sin override (sigue la convención de
    // nombres Voices-<lado> ya soportada por Paths.voices()).
    public var vocalsFile:String = null;

    private var charData:CharacterData;
    public var trail:CharacterTrail = null;
    var danceLeft:Bool = false;
    public var layers:Map<String, FlxSprite> = new Map<String, FlxSprite>();
    public var layerAnimOffsets:Map<String, Map<String, Array<Dynamic>>> = new Map();
    public var danceIdle:Bool = false;
    // Ronda 56b: Psych Character.danceEveryNumBeats (1 con danceLeft/danceRight, 2 con idle). Lo leen scripts
    // de personajes extra (count % char.danceEveryNumBeats == 0). El bopper de Chimera no lo usa.
    public var danceEveryNumBeats:Int = 2;
    /** Ronda 150: <character interval="N"> de Codename (0 = sin especificar -> bopper normal). */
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
            // Reset real del loop de últimos frames al empezar un
            // sustain nuevo — evita arrastrar el índice/timer real de
            // una nota larga anterior.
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
        var json:CharacterData = getCharacterData(character);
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
        // Algunos mods reales guardan el campo image/tex YA con el
        // prefijo "characters/" incluido (ej. "characters/BOYFRIEND"),
        // otros solo el nombre ("BOYFRIEND") — antes siempre se anteponía
        // "characters/" sin chequear, duplicando la ruta a
        // "characters/characters/BOYFRIEND" para el primer caso, lo cual
        // Paths.getSparrowAtlas/image nunca encuentra (cae al placeholder
        // magenta). Se normaliza acá antes de construir la ruta real.
        imageFile = texture;
        var texturePath = texture.startsWith("characters/") ? texture : 'characters/$texture';
        var activeModDir = chimera.backend.ModContext.activeModDir;
        var atlas = Paths.getSparrowAtlas(texturePath, null, activeModDir);

        if (atlas == null) atlas = Paths.getSparrowAtlas(texture, null, activeModDir);

        if (atlas != null)
        {
            frames = atlas;
        }
        else
        {
            // CRÍTICO: si llegamos acá, el atlas Sparrow real (imagen +
            // XML) NO se pudo cargar con ninguna de las 2 rutas probadas
            // — pero el código históricamente seguía adelante intentando
            // cargar solo la imagen SIN el XML (loadGraphic), y si esa
            // imagen suelta SÍ existía en algún lado, el sprite quedaba
            // con una textura cargada pero SIN frames.frames real, así
            // que el loop de animaciones de abajo (addAnimByPrefixTolerant)
            // no podía encontrar NINGÚN prefijo — no porque el atlas no
            // los tuviera, sino porque nunca hubo un atlas real cargado
            // en absoluto. Esto se veía solo como una cascada de warnings
            // genéricos de Flixel sin ninguna pista real de la causa.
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
                var success = addAnimByPrefixTolerant(this, anim.anim, anim.name, sanitizeFps(anim.fps), anim.loop, anim.indices);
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

            // Si NINGUNA animación cargó, hay 2 explicaciones reales
            // distintas, y esto NO siempre es un error:
            //   1) Personaje "invisible" intencional: un patrón real y
            //      común en mods sin scripting — se declara un JSON con
            //      prefijos que NO existen en el atlas a propósito (o se
            //      reutiliza un atlas de otro personaje con nombres de
            //      frame distintos), para volver invisible a un
            //      personaje obligatorio en el chart (normalmente gf)
            //      sin tener que tocar código. Confirmado con un caso
            //      real: daddyinvis.json declara "name":"left" pero el
            //      atlas real (EPIC.xml) solo tiene "BF NOTE LEFT" —
            //      el mismatch es A PROPÓSITO.
            //   2) Colisión real de archivos: 2 assets del mismo mod
            //      compartiendo nombre de archivo por accidente, cargando
            //      el atlas equivocado (confirmado con Pico_Retake en
            //      otra sesión — ahí SÍ era un bug real).
            // Como no hay forma de distinguir automáticamente cuál de los
            // 2 casos es, el mensaje queda como información neutral, no
            // como advertencia alarmante — un "personaje invisible"
            // funcionando exactamente como el autor del mod quería no
            // debería verse como un error en el log.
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

        danceIdle = (animation.getByName("danceLeft") != null && animation.getByName("danceRight") != null);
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

        // Sesión 12: healthbar_colors ([r,g,b], Psych) nunca se leía: charHealthColor quedaba en BLANCO y la
        // barra de vida (PlayState.setupHUD) salía sin color de personaje. Default de Psych: 161,161,161.
        healthColorArray = (json.healthbar_colors != null && json.healthbar_colors.length >= 3)
            ? [json.healthbar_colors[0], json.healthbar_colors[1], json.healthbar_colors[2]]
            : [161, 161, 161];
        charHealthColor = FlxColor.fromRGB(healthColorArray[0], healthColorArray[1], healthColorArray[2]);
        barColor = charHealthColor;

        // Ronda 161: en Codename x/y del XML son globalOffset (se suman al DIBUJAR, x queda = posición del stage).
        // Scripts de VC ubican cosas relativas a boyfriend.x (v2echos) y ajustan globalOffset (vc.hx).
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
            // CRÍTICO: bug real confirmado — antes esto SUMABA el offset
            // real del nuevo personaje sobre x/y YA EXISTENTES (que ya
            // incluían el offset del personaje ANTERIOR, si loadCharacter
            // se llama una segunda vez real — ej. evento "Change
            // Character" real, patrón confirmado con Garcello volviéndose
            // "garcelloGhost" a mitad de canción). Esto acumulaba el
            // offset doblemente, causando posicionamiento incorrecto real
            // tras cualquier cambio de personaje en runtime. Se resta
            // primero el offset VIEJO (positionArray actual, del
            // personaje anterior) antes de aplicar el nuevo — dejando
            // siempre la posición BASE real (sin ningún offset de
            // personaje) como punto de partida limpio.
            x -= positionArray[0];
            y -= positionArray[1];
            positionArray = json.position;
            x += json.position[0];
            y += json.position[1];
        }
        else if (positionArray[0] != 0 || positionArray[1] != 0)
        {
            // Ronda 55g: el personaje nuevo no trae "position": quitar el offset del anterior (Change Character).
            x -= positionArray[0];
            y -= positionArray[1];
            positionArray = [0, 0];
        }
        if (json.camera_position != null && json.camera_position.length >= 2)
            cameraPosition = json.camera_position;

        // vocals_file: solo Psych 1.0.4+ lo trae; en 0.6.3/0.7.x el campo
        // no existe y json.vocals_file da null (Reflect-safe, no excepción).
        vocalsFile = (json.vocals_file != null && json.vocals_file.length > 0) ? json.vocals_file : null;
            
        if (json.flip_x != null && json.flip_x) flipX = !flipX;
        originalFlipX = flipX;
        if (isPlayer) flipX = !originalFlipX;

        // CRÍTICO: bug real confirmado — cuando un personaje diseñado
        // como jugador (_editor_isPlayer:true en su JSON, ej. Stephanie)
        // se usa en la posición de OPONENTE (isPlayer:false real actual),
        // o viceversa, el sprite completo SÍ se espeja visualmente
        // (flipX, línea de arriba), pero las animaciones singLEFT/
        // singRIGHT seguían reproduciéndose sin invertir — el personaje
        // "cantaba" con el brazo visualmente equivocado respecto a la
        // nota real que estaba respondiendo (una nota "left" real seguía
        // disparando literalmente "singLEFT", sin importar que el
        // personaje ya esté espejado). Se detecta acá, una sola vez al
        // cargar, si el rol real actual difiere del rol para el que el
        // personaje fue diseñado originalmente — playAnim() usa este
        // dato para invertir left<->right en la resolución final de
        // nombre de animación.
        var declaredAsPlayer:Bool = (json._editor_isPlayer != null) ? json._editor_isPlayer : isPlayer;
        needsDirectionSwap = !isGirlfriendSlot && (declaredAsPlayer != isPlayer);
        cnFlippedOffsets = isCodenameChar && (declaredAsPlayer != isPlayer);
        var cnIv:Dynamic = Reflect.field(json, "_cnInterval");
        cnBeatInterval = (cnIv != null) ? Std.int(cnIv) : 0;

        hasMissAnimations = hasAnimation('singLEFTmiss') || hasAnimation('singDOWNmiss') || hasAnimation('singUPmiss') || hasAnimation('singRIGHTmiss');
        recalculateDanceIdle();
        setupIdleLoop();
        
        if (animation.getByName("idle") != null)
            playAnim("idle", true);
        else if (animation.getByName("danceLeft") != null)
            playAnim("danceLeft", true);
    }

    /**
     * Devuelve el prefijo REAL (case exacto tal como está en el atlas)
     * que coincide con `prefix` de forma case-insensitive, o null si no
     * hay ningún frame que empiece así. Necesario porque
     * FlxAnimationController.addByPrefix es case-sensitive real — antes
     * se comprobaba la existencia con framePrefixExists (case-insensitive)
     * pero se llamaba addByPrefix con el prefix original del JSON, así
     * que un atlas con mayúsculas distintas (ej. frame real "Idle0000"
     * contra JSON con "name":"idle") pasaba la comprobación pero fallaba
     * silenciosamente al crear la animación, generando el warning de
     * Flixel "no frames were found with the prefix ...".
     */
    function resolveActualPrefix(sprite:FlxSprite, prefix:String):String
    {
        if (sprite.frames == null || sprite.frames.frames == null) return null;
        var lp = prefix.toLowerCase();
        // CRÍTICO: gap real genuino confirmado — antes solo comparaba
        // en minúsculas (case-insensitive OK), pero SIN normalizar
        // separadores (espacio/guion/underscore). Un JSON real con
        // prefix="sing_left" nunca coincidía con un atlas real que
        // tuviera frames "sing left0001" (espacio en vez de underscore)
        // — patrón real MUY común entre mods, ya que distintos
        // exportadores (Adobe Animate, TexturePacker, herramientas
        // custom) usan convenciones de separador distintas para el
        // mismo nombre semántico real de animación. Se prueba primero
        // la coincidencia exacta real (más rápida, caso común), y si
        // falla, se normaliza AMBOS lados (quitando espacios/guiones/
        // underscores) antes de comparar — sin modificar nunca el
        // nombre real que se usa para leer el atlas (frames.frames),
        // solo la comparación.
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
                // Reconstruir el prefijo real EXACTO (con su separador
                // original tal cual está en el atlas, no el normalizado)
                // recorriendo el nombre real del frame carácter por
                // carácter hasta acumular la misma cantidad real de
                // caracteres "significativos" (no espacio/guion/
                // underscore) que tiene normalizedPrefix.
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

    /**
     * Normaliza un nombre real de animación real para comparación
     * tolerante — quita espacios, guiones y guiones bajos, y pasa todo a
     * minúsculas. Usado exclusivamente para el fallback real de
     * findRegisteredAnimNormalized; el nombre real registrado en Flixel
     * nunca se modifica, solo se usa para encontrar la coincidencia real
     * correcta antes de reproducirla con su nombre exacto real.
     */
    static function normalizeAnimNameForMatch(name:String):String
    {
        if (name == null) return "";
        return name.toLowerCase()
            .split(" ").join("")
            .split("-").join("")
            .split("_").join("");
    }

    /**
     * Busca, entre TODAS las animaciones reales ya registradas en este
     * sprite, una cuyo nombre normalizado coincida con animName
     * normalizado — tolerancia real en el DISPARO de animaciones
     * (complementa addAnimByPrefixTolerant, que ya daba tolerancia en el
     * REGISTRO). Devuelve el nombre real EXACTO tal cual está registrado
     * (necesario para animation.play()), o null si no hay ninguna
     * coincidencia real ni siquiera normalizada.
     */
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

    /**
     * Resuelve el nombre real de animación de "miss" para una dirección,
     * probando los formatos reales conocidos (sing<DIR>miss, <dir>Miss,
     * sing<DIR>Miss) y, como último recurso, coincidencia normalizada —
     * mismo mecanismo real ya usado en PlayState.noteMiss(), extraído acá
     * para reutilizarlo también en el camino de Hurt Note/mina
     * (PlayState.hitCausesMiss), que antes construía el nombre a mano
     * sin tolerancia y nunca disparaba la animación en personajes con
     * formato "singLEFTmiss" (el más común real).
     */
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

    // Sesión 20: agregado el parámetro "indices" (opcional, default null) -- gap real
    // confirmado (JBL-NG.hx real, mod "Encounter V2", Psych 0.6.x): el campo "indices" del
    // JSON de animación NUNCA se leía en ningún lado de este archivo (confirmado con grep,
    // cero coincidencias) -- animaciones que comparten UN mismo prefijo de atlas pero
    // seleccionan subconjuntos de frames distintos por índice (patrón real y común: una
    // sola hoja combinada, ej. "GF Dancing Beat0000".."0029", con danceLeft usando los
    // índices 0-14 y danceRight los 15-29) siempre se agregaban con TODOS los frames del
    // prefijo en vez del subconjunto real -- se ve mal (mezcla ambas direcciones) en el
    // mejor caso, y en el peor deja animaciones idénticas/pisadas entre sí si el prefijo es
    // compartido y solo los índices las distinguen.
    /**
     * Extrae el ULTIMO bloque numerico real al final de un nombre de
     * frame, tolerando texto descriptivo entre el prefijo y el numero
     * real y una extension real opcional al final (ej. "walk0007.png").
     * Devuelve null si no hay ningun digito al final real.
     *
     * CRITICO: reemplazo real del patron "substring despues del
     * prefijo + parseInt" que usa FlxFrame.sortByName de HaxeFlixel
     * real (confirmado leyendo flixel/graphics/frames/FlxFrame.hx real,
     * rama de HaxeFlixel 5.7.0):
     *   Std.parseInt(name.substring(prefixLength, name.length - suffixLength))
     * Con un nombre real como "GF Dancing Beat Hair blowing0024" y
     * prefijo real "GF Dancing Beat", ese substring da
     * " Hair blowing0024" -- Std.parseInt real de eso da null (no
     * arranca con digito) y FlxFrame real cae al warning real
     * "Could not parse frame number..." asignando ORDEN 0 a ESE frame
     * -- sin excepcion, pero mezclando el orden real de reproduccion de
     * cualquier familia de frames reales que use texto descriptivo real
     * entre el prefijo corto y el numero real (patron real MUY comun en
     * mods: exports de Adobe Animate con nombres de capa/efecto reales
     * tipo "Hair blowing", "Sweat", "Mouth open" antes del numero).
     * Gap real confirmado contra guia de compatibilidad real subida por
     * el usuario (PsychEngine_Animation_Compatibility_Guide.md,
     * secciones 1/50/51).
     */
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
     * Reemplazo real de sprite.animation.addByPrefix() -- evita el bug
     * real de FlxFrame.sortByName (ver extractTrailingFrameNumber)
     * ordenando nosotros mismos los frames reales que empiezan con
     * "prefix" usando el numero final real tolerante, y registrando la
     * animacion con addByNames() -- API real confirmada de
     * FlxAnimationController en HaxeFlixel 5.7.0 real (firma real:
     * "addByNames(Name:String, FrameNames:Array<String>, FrameRate:Float,
     * Looped:Bool, FlipX:Bool, FlipY:Bool):Void"), en vez de
     * addByPrefix real (que delega en el sort real roto). Con nombres
     * de frame "normales" (prefijo + solo digitos) el orden resultante
     * es IDENTICO al de addByPrefix real -- cambio de comportamiento
     * CERO en el caso comun, solo se arregla el caso con texto
     * descriptivo real entre el prefijo y el numero. Empates reales
     * (mismo numero final, ej. dos familias distintas con el mismo
     * prefijo corto) se resuelven preservando el orden real del atlas
     * (estable), igual que un sort estable real haria con order=0 para
     * todos ellos.
     */
    /**
     * Sesion 30 (tarea sugerida ronda 28): valida fps invalido del JSON de
     * animacion -- un JSON corrupto/editado a mano (o convertido desde otro
     * engine) puede traer fps 0, negativo, null o NaN. Sin esto, FlxAnimation
     * real (delay = 1 / frameRate) queda con delay Infinity (fps 0) o NaN
     * (fps NaN) -- la animacion se congela en el primer frame en vez de fallar
     * con un error visible. "fps:Dynamic" a proposito: el campo llega desde
     * "cast Json.parse(...)" (sin validacion estatica real pese al typedef
     * AnimData.fps:Int), asi que puede ser null/Float/NaN en tiempo real pese
     * a estar declarado como Int. Fallback a 24 (mismo default real que ya
     * usa este archivo para "idle" cuando no hay json, ver mas abajo).
     */
    static inline function sanitizeFps(fps:Dynamic):Int
    {
        // Fix real de compilación (reportado por el usuario, hxcpp real):
        // "On static platforms, null can't be used as basic type Float" --
        // esta función es "inline", así que el warning real aparecía
        // repetido en CADA call site real (Character.hx:236 y 314) además
        // de acá. Causa real: "var f:Float = fps;" ya convierte el
        // Dynamic real a Float ANTES de chequear null -- en un target
        // static real (cpp) un Float real nunca es null, así que
        // "f == null" era una comparación real inválida (aunque
        // inofensiva en la práctica). Fix: chequear null sobre "fps"
        // (todavía Dynamic real acá) ANTES de convertir a Float.
        if (fps == null) return 24;
        var f:Float = fps;
        if (Math.isNaN(f) || f <= 0) return 24;
        return Std.int(f);
    }

    /**
     * Sesion 30 (tarea sugerida ronda 28): normaliza "offsets" incompleto del
     * JSON de animacion. Antes, un offsets real con un solo elemento (ej.
     * "offsets":[5], typo real comun de mods hechos a mano) se descartaba
     * COMPLETO por el chequeo "offsets.length >= 2" -- se perdia el valor X
     * real que el autor del mod SI puso, cayendo a [0,0] como si no hubiera
     * offset alguno. Ahora [5] -> [5,0] (mismo criterio que Psych real:
     * offsets[1] por defecto 0 si falta). offsets null o vacio sigue dando
     * [0,0] (comportamiento identico a antes en ese caso).
     */
    static inline function normalizeOffsets(offsets:Array<Int>):Array<Int>
    {
        if (offsets == null || offsets.length == 0) return [0, 0];
        if (offsets.length == 1) return [offsets[0], 0];
        return [offsets[0], offsets[1]];
    }

    // Ronda 50: public static -> reusado por addAnimationByPrefix (Lua) y BGSprite.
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

        // Último recurso: variaciones de nombre reales comunes entre
        // distintos exportadores/convenciones de mods (ej. "left" vs
        // "arrowLEFT" vs "note_left" vs "singLEFT"). Solo se prueba para
        // las 4 direcciones + idle/confirm, que son las animaciones que
        // más varían de nombre entre packs de personajes reales.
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
            // Sesión 9: cualquier animación especial que termina libera specialAnim y vuelve a
            // idle (Psych: Character.update -> "specialAnim && curAnim.finished"). Antes solo
            // hey/cheer/miss: una animación especial disparada por script/evento (playAnim +
            // setProperty('x.specialAnim', true), patrón muy común: dodge, attack, cough) dejaba
            // al personaje congelado en el último frame hasta el siguiente sing.
            if (specialAnim)
            {
                specialAnim = false;
                dance();
                return;
            }

            if (animName == "idle" || animName == "danceLeft" || animName == "danceRight")
                return;
                
            if (animName.startsWith("sing") || animName.endsWith("Sing"))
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

    /** Wrapper público de getCharacterData, para herramientas/editores externos. */
    public static function getCharacterDataPublic(character:String):CharacterData
    {
        return getCharacterData(character);
    }

    // Ronda 106: texto del JSON/XML por personaje+mod. Un cambio de personaje ya no vuelve a buscar en disco
    // (5 rutas + lectura) en pleno gameplay. Se limpia en cada carga de canción (LoadingState).
    static var _dataTextCache:Map<String, {text:String, xml:Bool}> = new Map();
    public static function clearDataCache():Void _dataTextCache = new Map();

    static function getCharacterData(character:String):CharacterData
    {
        var cacheKey:String = chimera.backend.ModContext.activeModDir + "|" + character;
        var cached = _dataTextCache.get(cacheKey);
        if (cached != null)
        {
            try { return cached.xml ? codenameXmlToData(cached.text, character) : cast Json.parse(cached.text); }
            catch (e:Dynamic) { _dataTextCache.remove(cacheKey); }
        }
        var data:CharacterData = getCharacterDataUncached(character, cacheKey);
        return data;
    }

    static function getCharacterDataUncached(character:String, cacheKey:String):CharacterData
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
                        var parsed:CharacterData = cast Json.parse(content);
                        _dataTextCache.set(cacheKey, {text: content, xml: false});
                        return parsed;
                    } catch(e:Dynamic) {
                        continue;
                    }
                }
            }
        }
        // Ronda 40: Codename Engine (prioridad 3) -- si no hay JSON, probar el XML de Codename
        // (data/characters/<nombre>.xml). Antes caía directo a "bf".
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
                var data = codenameXmlToData(content, character);
                if (data != null) { _dataTextCache.set(cacheKey, {text: content, xml: true}); trace('[Character] "$character": cargado desde XML de Codename ($path).'); return data; }
            }
            catch (e:Dynamic) { trace('[Character] XML de Codename inválido "$path": $e'); }
        }
        return null;
    }

    /**
     * Convierte un <character> de Codename al CharacterData de Psych/Chimera.
     * Mapeo (guía "Character JSON avanzado", sección 3): sprite->image, flipX->flip_x,
     * isPlayer->_editor_isPlayer, holdTime->sing_duration, color #RRGGBB->healthbar_colors,
     * x/y->position, camx/camy->camera_position, scale, antialiasing->!no_antialiasing, icon->healthicon.
     * <anim name anim fps loop x y indices> -> {anim, name, fps, loop, offsets, indices};
     * indices acepta "0,1,2" y rangos "0..5".
     */
    static function codenameXmlToData(content:String, character:String):CharacterData
    {
        var root:Xml = Xml.parse(content).firstElement();
        if (root == null || root.nodeName.toLowerCase() != "character") return null;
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
            sing_duration: fnum(attr(root, "holdTime"), 4), // Ronda 150: default de Codename (Character.holdTime = 4)
            healthicon: attr(root, "icon") != null ? attr(root, "icon") : character,
            position: [fnum(attr(root, "x"), 0), fnum(attr(root, "y"), 0)],
            camera_position: [fnum(attr(root, "camx"), 0), fnum(attr(root, "camy"), 0)],
            flip_x: fbool(attr(root, "flipX"), false),
            no_antialiasing: !fbool(attr(root, "antialiasing"), true),
            _editor_isPlayer: fbool(attr(root, "isPlayer"), false)
        };
        Reflect.setField(data, "_cnXml", true); // Ronda 161: x/y -> globalOffset (ver loadCharacter)
        if (colors != null) data.healthbar_colors = colors;
        // Ronda 150: interval (Codename beatInterval: cada cuántos beats baila)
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

    // Ronda 161: API de Character de Codename usada por scripts (VC wiik3punching: dad.playSingAnim(dir, "-block")
    // al pegar BF; boyfriend.getAnimName()). Antes: "Null Function Pointer" y el oponente no reaccionaba.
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
        // Invierte left<->right en el nombre real si este personaje fue
        // diseñado para el rol contrario al que realmente cumple ahora
        // — bug real confirmado: sin esto, un personaje jugador (ej.
        // Stephanie) puesto de oponente cantaba con el brazo visualmente
        // equivocado, porque el sprite se espeja (flipX) pero el nombre
        // de animación reproducido seguía siendo literal (singLEFT para
        // una nota "left" real, sin importar el espejado visual).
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
            // CRÍTICO: tolerancia real en el DISPARO — bug real confirmado
            // y muy probablemente la causa de "solo se aplican las
            // animaciones normales, no las especiales". Las animaciones
            // idle/singLEFT/etc. siempre se llaman internamente con el
            // nombre EXACTO tal cual está hardcodeado en nuestro propio
            // código — nunca fallan la comparación exacta. Pero las
            // animaciones especiales reales (llamadas por scripts/
            // eventos de mods, con el nombre tal cual el creador lo
            // escribió en un chart/evento/JSON) tienen mucho más margen
          // real de error tipográfico (mayúsculas distintas, espacios,
            // guiones vs guiones bajos) — un simple "Cough" vs "cough"
            // ya rompía todo el disparo sin ningún aviso. Se busca una
            // coincidencia real normalizada (case-insensitive, sin
            // espacios/guiones/guiones_bajos) contra TODAS las
            // animaciones ya registradas en este sprite antes de rendirse.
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

        if (!force && animation.curAnim != null && animation.curAnim.name == animName) return;

        if (animName.endsWith("miss") || animName == "sad" || animName == "hey" || animName == "cheer")
            specialAnim = true;
        else
            specialAnim = false;

        _lastPlayedAnimation = animName;
        animation.play(animName, force, reversed, frame);

        // CRÍTICO: actualizar lastHit real — mecanismo portado de
        // Codename Engine, punto exacto donde su playAnim() lo hace
        // (context == SING). Este timestamp real es la base completa
        // del nuevo mecanismo de sustain: mientras sigan llegando piezas
        // reales de la nota larga, cada una refresca lastHit, y
        // tryDance() (llamado cada frame) nunca decide volver a idle
        // hasta que realmente pasó singDuration steps sin ningún hit
        // nuevo — sin necesitar ninguna bandera isSustaining por separado.
        if (isSingAnimName(animName) && !animName.toLowerCase().endsWith("miss"))
            lastHit = Conductor.songPosition;

        if (animation.curAnim != null && (animName.startsWith("sing") || animName.endsWith("Sing")))
        {
            animation.curAnim.looped = false;
        }

        var off = getOffset(animName);
        // Ronda 167: se quitó la negación de offsets X de r161 (BF de VC quedaba desalineado; dad bien).
        offset.set(off[0], off[1]);

        holdTimer = 0;
    }

    public function playSpecialAnim(animName:String, force:Bool = true):Void
    {
        if (!hasAnimation(animName)) return;
        specialAnim = true;
        playAnim(animName, force);
        if (animName.endsWith("miss")) holdTimer = 0;
    }

    override public function draw():Void
    {
        if (globalOffset == null || (globalOffset.x == 0 && globalOffset.y == 0)) { super.draw(); return; }
        var gx = cnFlippedOffsets ? -globalOffset.x : globalOffset.x;
        x += gx; y += globalOffset.y;
        super.draw();
        x -= gx; y -= globalOffset.y;
    }

    override public function update(elapsed:Float):Void
    {
        if (!debugMode)
        {
            // CRÍTICO — mecanismo REAL portado de Codename Engine
            // (confirmado con su código fuente real: lastHit + tryDance).
            // Reemplaza por completo el sistema anterior de holdTimer
            // acumulado por elapsed — ese sistema tenía redundancia real
            // entre 2 bloques casi idénticos (uno específico para
            // !isPlayer, otro genérico) y dependía de un guard interno
            // en dance() que ya causó un bug real grave (oponente
            // congelado para siempre por no resetear isSustaining en el
            // orden correcto). El mecanismo real de Codename es más
            // simple: lastHit se actualiza a Conductor.songPosition CADA
            // VEZ que se reproduce una animación de canto (ver playAnim
            // más abajo), y tryDance() —llamado cada frame— solo compara
            // ese timestamp contra la posición actual de la canción. Sin
            // necesitar ningún holdTimer acumulado ni ninguna bandera
            // isSustaining para decidir cuándo volver a idle.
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
                // NOTA: con el re-play real por segmento ahora como
                // mecanismo principal (PlayState.opponentNoteHit
                // reinicia la animación de canto en cada segmento real
                // de la nota larga, pedido explícito del usuario tras
                // probar el loop manual y no funcionar bien), este
                // bloque rara vez se activa en la práctica — solo actúa
                // como red de seguridad real para el caso poco común de
                // que pase más tiempo del esperado entre segmentos.
                animation.curAnim.paused = true;
            }
        }

        if (trail != null) trail.update(elapsed);
        
        super.update(elapsed);

        for (layer in layers)
        {
            layer.setPosition(drawX(), drawY()); // Ronda 161: incluye globalOffset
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

    public function enableTrail(?container:flixel.group.FlxSpriteGroup, maxPieces:Int = 6):Void
    {
        if (trail != null) trail.destroy();
        if (container == null) return;
        trail = new CharacterTrail(this, container, maxPieces);
    }

    public function recalculateDanceIdle():Void
    {
        var lastDanceIdle:Bool = danceIdle;
        danceIdle = hasAnimation("danceLeft" + idleSuffix) && hasAnimation("danceRight" + idleSuffix);
        // Psych: al cambiar entre idle y danceLeft/Right se reescala danceEveryNumBeats.
        if (lastDanceIdle != danceIdle)
        {
            var calc:Float = danceEveryNumBeats;
            if (danceIdle) calc /= 2; else calc *= 2;
            danceEveryNumBeats = Math.round(Math.max(calc, 1));
        }
    }

    /**
     * Decide si corresponde volver a idle en este momento — mecanismo
     * real portado de Codename Engine, llamado cada frame desde
     * update(). Reemplaza la lógica vieja de holdTimer acumulado: si el
     * personaje está cantando (animación real empieza con "sing"), solo
     * vuelve a idle cuando pasó singDuration steps reales SIN ningún hit
     * nuevo (lastHit se actualiza en cada playAnim de contexto canto,
     * ver más abajo) — si no está cantando, simplemente respeta el
     * mecanismo real de "solo reiniciar si terminó" ya en dance().
     */
    /**
     * Confirma si un nombre real de animación corresponde a un gesto de
     * canto — cubre AMBOS formatos reales usados por mods (confirmado
     * real en PlayState.opponentNoteHit, que puede construir cualquiera
     * de los 2): "singLEFT" (prefijo) y "leftSing" (sufijo). Sin cubrir
     * ambos, tryDance()/playAnim() no detectaban correctamente que un
     * personaje seguía cantando si su atlas usaba el segundo formato,
     * causando el bug real confirmado de "no mantiene la animación
     * durante sustains" — lastHit nunca se actualizaba, y tryDance()
     * llamaba dance() de inmediato en cada frame.
     */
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
     * Decide si corresponde volver a idle/dance tras un sustain —
     * mecanismo real portado de Codename Engine (lastHit vs
     * Conductor.songPosition). Este NO es el disparador real del baile
     * "normal" por beat (eso es responsabilidad de PlayState.
     * characterBopper, llamado una vez por beat real) — tryDance() solo
     * actúa cuando el personaje TERMINÓ de cantar y corresponde
     * liberar la pose de sustain. Bug real grave confirmado y corregido:
     * una versión anterior de esta función llamaba dance() también
     * cuando el personaje simplemente no estaba cantando, sin ningún
     * concepto real de "beat" — como se llama CADA FRAME desde update(),
     * esto invertía danceLeft/danceRight 60 veces por segundo (GF se
     * veía "congelada"), o —tras un primer intento de arreglo— dejaba de
     * bailar directamente. Ahora tryDance() solo se ocupa de sustains;
     * el baile normal es 100% responsabilidad real de characterBopper.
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

        // CRÍTICO — mecanismo REAL portado de Codename Engine (patrón
        // tryDance/isAnimFinished, confirmado con su código fuente real):
        // en vez de FORZAR SIEMPRE el reinicio de una animación sin loop
        // nativo (nuestro enfoque anterior), solo se reinicia si
        // realmente terminó de reproducirse (o si no hay ninguna
        // animación actual todavía). Esto resuelve el problema de raíz
        // para CUALQUIER BPM sin necesitar ningún umbral arbitrario (se
        // confirmó real con casos extremos mencionados por el usuario:
        // mods con 400 BPM como "Rejected", o 250-300 BPM como
        // "Camelia") — si la animación real todavía no terminó cuando
        // llega el siguiente beat, simplemente se la deja continuar en
        // vez de cortarla a mitad de camino sin necesidad real.
        // El chequeo de "esperar a que termine" solo aplica al idle
        // simple (una sola animación, reiniciada manualmente en cada
        // beat) — el patrón danceLeft/danceRight alternado SIEMPRE debe
        // cambiar en cada beat real, sin importar si la anterior ya
        // terminó, ya que su propósito real es la alternancia en sí.
        if (!danceIdle)
        {
            var curName = getAnimationName();
            var alreadyDancing = (curName == "idle" + idleSuffix || curName == "idle");
            if (alreadyDancing && !isAnimationFinished()) return;
        }

        if (danceIdle)
        {
            danceLeft = !danceLeft;
            playAnim(danceLeft ? "danceLeft" + idleSuffix : "danceRight" + idleSuffix, true);
        }
        else if (hasAnimation("idle" + idleSuffix))
            playAnim("idle" + idleSuffix, true);
        else if (hasAnimation("idle"))
            playAnim("idle", true);
    }

    /**
     * Confirma si una animación fue declarada con loop real (loop:true en
     * el JSON del personaje) — si NO lo es, dance() debe forzar su
     * reinicio en cada llamada (patrón real y común: personajes con
     * "idle" sin loop nativo, esperando que el motor la reinicie
     * manualmente en cada beat). Sin este chequeo, playAnim(name, false)
     * (el default) nunca reiniciaba una animación ya activa, dejándola
     * congelada en su último frame para siempre tras la primera vez que
     * terminaba — bug real confirmado con personajes reales de mods.
     */
    function isAnimationLooping(animName:String):Bool
    {
        if (animationsArray == null) return true; // sin datos, asumir seguro (comportamiento previo)
        for (a in animationsArray)
            if (a.anim == animName) return a.loop == true;
        return true;
    }

    override public function destroy():Void
    {
        if (trail != null) {
            trail.destroy();
            trail = null;
        }

        for (layer in layers) layer.destroy();
        layers.clear();

        layerAnimOffsets = null;
        animOffsets = null;
        animationsArray = null;
        charData = null;

        super.destroy();
    }
}