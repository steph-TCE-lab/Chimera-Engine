package chimera.objects;

import chimera.backend.*;
import chimera.scripts.HScriptManager;
import flixel.FlxSprite;
import flixel.math.FlxRect;
import flixel.util.FlxColor;
import flixel.graphics.frames.FlxAtlasFrames;
using StringTools;

class Note extends FlxSprite
{
    public static var swagWidth:Float = 100;
    public static var hitWindow:Array<Float> = [166.0, 135.0, 90.0, 45.0];
    public static var directionArray:Array<String> = ["left", "down", "up", "right"];
    public static var colorArray:Array<String> = ["purple", "blue", "green", "red"];

    public var strumTime:Float = 0;
    public var noteData:Int = 0;
    /** Ronda 88: campos de Note de Codename (scripts de Voiid Chronicles/Codename). avoid = no se debe tocar. */
    public var avoid:Bool = false;
    public var earlyPressWindow:Float = 0.5;
    public var latePressWindow:Float = 1;
    public var strumID(get, never):Int;
    function get_strumID():Int return noteData;
    public var strumLine(get, never):Dynamic;
    function get_strumLine():Dynamic return chimera.codename.CnGame.strumLineForNote(this);
    public var __strum(get, never):StrumNote;
    function get___strum():StrumNote return chimera.codename.CnGame.strumForNote(this);
    public var nextNote(get, never):Note;
    function get_nextNote():Note return null;
    public var nextSustain(get, never):Note;
    function get_nextSustain():Note return isLastSustainPiece ? null : this;
    /** Ronda 85: columnas >= este valor (columna extra de charts Leather/Voiid, ej. espacio de King Hit) usan la skin de UP. */
    public static var extraColumnFrom:Int = 99;
    public static inline function skinData(d:Int):Int
        return (d >= extraColumnFrom) ? 2 : ((mkSkin != null && d >= 0 && d < mkSkin.length) ? mkSkin[d] : d % 4);
    // Ronda 98: multikey (!=4K). Skin (0-3) y giro visual por columna; los fija PlayState.
    public static var mkSkin:Array<Int> = null;
    public static var mkAngle:Array<Float> = null;
    /** Ronda 107: columna multikey con tono propio (centro de 9K), -1 = ninguna. */
    public static var mkTintCol:Int = -1;
    public static inline function applyMkTint(s:flixel.FlxSprite, col:Int):Void
    {
        if (mkTintCol < 0) return;
        if (col == mkTintCol) s.setColorTransform(0.45, 0.45, 0.45, s.alpha, 140, 140, 140);
        else if (s.colorTransform != null && s.colorTransform.redOffset != 0) s.setColorTransform(1, 1, 1, s.alpha, 0, 0, 0);
    }
    static inline function mkAngleFor(d:Int, sus:Bool):Float
        return (sus || mkAngle == null || d < 0 || d >= mkAngle.length) ? 0 : mkAngle[d];
    /** Giro extra solo de dibujo (no altera `angle`, que siguen controlando scripts/copyAngle). */
    public var visualAngle:Float = 0;

    override public function draw():Void
    {
        if (visualAngle == 0) { super.draw(); return; }
        angle += visualAngle;
        super.draw();
        angle -= visualAngle;
    }
    public var mustPress:Bool = false;
    public var wasHit:Bool = false;
    public var tooLate:Bool = false;
    public var isSustainNote:Bool = false;
    public var sustainLength:Float = 0;
    public var parent:Note = null;
    public var noteType:String = "Normal";
    public var gfNote:Bool = false;
    // Sesión 9: animSuffix — campo estándar de Psych ("" | "-alt" | custom) que los scripts
    // asignan (setPropertyFromGroup('unspawnNotes', i, 'animSuffix', '-alt')) para elegir la
    // variante de la animación de canto. PlayState.getSingSuffix() lo consulta al cantar.
    public var animSuffix:String = "";
    public var multAlpha:Float = 1;
    public var player:Int = 0;
    public var sustainReduce:Bool = true;
    public var rgbShader:ColorSwap = null;
    public var isLastSustainPiece:Bool = false;
    public var noAnimation:Bool = false;
    public var noMissAnimation:Bool = false;
    public var hitCausesMiss:Bool = false;
    // ignoreNote: campo estándar de Psych Engine que faltaba por completo.
    // Cuando está en true, la nota NO cuenta para el score/combo ni genera
    // miss al no tocarla — el note type se encarga de su propia lógica por
    // fuera del sistema normal de scoring (patrón usado por mods de
    // "esquiva" tipo Sword.lua, donde la nota es un disparador visual/de
    // gameplay custom, no una nota puntuable convencional).
    public var ignoreNote:Bool = false;
    // Ronda 50: rating/ratingMod de Psych -- getPropertyFromGroup('notes', id, 'rating') en goodNoteHit.
    public var rating:String = "unknown";
    public var ratingMod:Float = 0;
    // Ronda 31: campo real "missHealth" de Psych (Note.hx real) -- gap real
    // confirmado contra la guía real de compatibilidad de Custom Events &
    // Note Types subida por el usuario (sección 1.2, set_noteType real):
    // permite que un note type real (built-in o custom) fije un costo de
    // vida real DISTINTO al default real (0.0475 en un miss normal real,
    // o al valor real fijo que ya usaba Chimera para hitCausesMiss). null real
    // = usar el default real de cada camino (PlayState.noteMiss()/rama
    // hitCausesMiss de PlayState.noteHit()). No existía en absoluto --
    // "Hurt Note" real, por ejemplo, usa 0.1 real en Psych real, muy
    // distinto del -0.3 real fijo que Chimera ya usaba para TODO hit con
    // hitCausesMiss (ver NoteType.hx, aplicado esta misma ronda).
    public var missHealth:Null<Float> = null;
    // Ronda 66: campos de Psych que los scripts setean por setPropertyFromGroup (antes "Invalid field").
    // hitHealth null = vida por rating de Chimera; con valor = Psych (health += hitHealth * healthGain).
    public var hitHealth:Null<Float> = null;
    public var lowPriority:Bool = false;
    // Sesión 11: campos de Psych que usan los note types (ParryNote, etc.). offsetX/offsetY se suman a la
    // posición calculada en PlayState.updateNotes; noteSplashDisabled evita el splash al acertar "sick".
    public var offsetX:Float = 0;
    public var offsetY:Float = 0;
    // Ronda 54: campos de Psych Note.followStrumNote (PlayState.updateNotes los aplica cada frame).
    // copy*: la nota copia x/y/angle/alpha de su strum. multAlpha multiplica el alpha del strum
    // (sustains 0.8 = look de Chimera; Psych usa 0.6). multSpeed escala la velocidad de esta nota.
    // offsetAngle se suma al ángulo. distance = distancia firmada al strum (solo lectura para mods).
    public var copyX:Bool = true;
    public var copyY:Bool = true;
    public var copyAngle:Bool = true;
    public var copyAlpha:Bool = true;
    public var multSpeed:Float = 1;
    public var offsetAngle:Float = 0;
    public var correctionOffset:Float = 0;
    public var distance:Float = 2000;
    public static inline var SUSTAIN_MULT_ALPHA:Float = 0.8;
    public var noteSplashDisabled:Bool = false;
    public var noteSplashTexture:String = null;
    // Ronda 98: campos de splash de Psych 0.6 (HSV). Solo se guardan (el splash de Chimera no los usa);
    // evitan "Invalid field" en note types que los asignan (Pibby Glitch.lua).
    public var noteSplashHue:Float = 0;
    public var noteSplashSat:Float = 0;
    public var noteSplashBrt:Float = 0;

    public var segmentIndex:Int = 0;
    public var totalSegments:Int = 1;
    public var segmentHeight:Float = 0;
    public var scriptId:String = null;
    // texture: campo real de Psych Engine que faltaba por completo. Los
    // note types lo asignan vía setPropertyFromGroup('unspawnNotes', i,
    // 'texture', 'NombreAtlas') típicamente en onCreate(), DESPUÉS de que
    // el constructor de Note ya decidió qué atlas cargar — por eso este
    // campo tiene un setter (get/set) que dispara la recarga real del
    // atlas en cuanto se asigna, en vez de guardarlo sin efecto.
    public var texture(get, set):String;
    var _texture:String = null;
    function get_texture():String return _texture;
    function set_texture(value:String):String
    {
        _texture = value;
        if (value != null && value.length > 0) reloadWithCustomTexture(value);
        return value;
    }

    var resetAnim:Float = 0;
    var holdAnimTimer:Float = 0;
    var holdAnimDuration:Float = 0;

    public function new(strumTime:Float, noteData:Int, isSustain:Bool = false, ?parentNote:Note, ?segIndex:Int = 0, ?totalSeg:Int = 1)
    {
        super(0, 0);
        this.strumTime = strumTime;
        this.noteData = noteData;
        this.isSustainNote = isSustain;
        this.parent = parentNote;
        visualAngle = mkAngleFor(noteData, isSustain);
        if (isSustain) { multAlpha = SUSTAIN_MULT_ALPHA; copyAngle = false; }
        this.segmentIndex = segIndex;
        this.totalSegments = totalSeg;
        antialiasing = ClientPrefs.globalAntialiasing;

        var safeData:Int = skinData(noteData);
        var dir:String = directionArray[safeData];
        var color:String = colorArray[safeData];
        var dirUp:String = dir.toUpperCase();

        if (isSustain && parentNote != null && parentNote.sustainLength > 0)
        {
            var endTime:Float = parentNote.strumTime + parentNote.sustainLength;
            isLastSustainPiece = (strumTime + Conductor.stepCrochet * 0.75 >= endTime);
        }

        var loadedFromScript = loadNoteTexture();
        var atlas = !loadedFromScript ? loadAtlas() : null;
        var fallback = false;

        if (atlas != null && atlas.frames != null && atlas.frames.length > 0)
        {
            frames = atlas;

            if (isSustain)
            {
                var hasHold = false;
                var holdPrefix = color + " hold piece";
                var holdEndPrefix = color + " hold end";

                if (checkFramePrefix(holdPrefix))
                {
                    animation.addByPrefix("hold", holdPrefix, 24, true);
                    hasHold = true;
                }
                if (checkFramePrefix(holdEndPrefix))
                {
                    animation.addByPrefix("holdend", holdEndPrefix, 24, false);
                    hasHold = true;
                }

                if (hasHold)
                {
                    if (isLastSustainPiece && animation.getByName("holdend") != null)
                    {
                        animation.play("holdend", true);
                        cacheHoldDuration("holdend");
                    }
                    else if (animation.getByName("hold") != null)
                    {
                        animation.play("hold", true);
                        cacheHoldDuration("hold");
                    }
                    else if (animation.getByName("holdend") != null)
                    {
                        animation.play("holdend", true);
                        cacheHoldDuration("holdend");
                    }
                }
                else fallback = true;

                alpha = 0.6 + 0.2 * multAlpha;
            }
            else
            {
                var arrowName = "arrow" + dirUp;
                if (checkFramePrefix(arrowName))
                    animation.addByPrefix("static", arrowName, 24, false);
                if (checkFramePrefix(dir + " press"))
                    animation.addByPrefix("pressed", dir + " press", 24, false);
                if (checkFramePrefix(dir + " confirm"))
                    animation.addByPrefix("confirm", dir + " confirm", 24, false);

                if (animation.getByName("static") != null)
                    playAnim("static");
                else fallback = true;
            }
        }
        else if (!loadedFromScript) fallback = true;

        if (fallback)
        {
            var colors:Array<FlxColor> = [FlxColor.PURPLE, FlxColor.BLUE, FlxColor.GREEN, FlxColor.RED];
            var base:FlxColor = colors[safeData];
            if (isSustain)
            {
                var segH:Float;
                if (parentNote != null && parentNote.sustainLength > 0 && totalSegments > 0)
                    segH = (parentNote.sustainLength / totalSegments) * 1.02;
                else
                    segH = Conductor.stepCrochet * 0.9;
                if (segH < 20) segH = 20;
                segmentHeight = segH;
                var w:Int = Math.floor(swagWidth * 0.8);
                var h:Int = Math.floor(segH);
                makeGraphic(w, h, base);
            }
            else
            {
                makeGraphic(Std.int(swagWidth), Std.int(swagWidth), base);
            }
        }
        else
        {
            setGraphicSize(Std.int(swagWidth));
        }

        if (isSustainNote)
            scale.set(chimera.objects.StrumNote.realScale, 1.0);
        else
        {
            // CRÍTICO: antes esto era un valor fijo (0.7, 0.7) sin ninguna
            // relación real al tamaño del strum — Note.hx y StrumNote.hx
            // tenían cada uno su propia constante "swagWidth" (100), pero
            // NUNCA sincronizadas entre sí, y StrumNote además aplica su
            // propia escala real (definida en su constructor) por encima
            // de ese ancho base. Con el strum encogido de 0.70 a 0.62
            // (pedido explícito del usuario), las notas quedaban
            // visualmente más grandes en proporción, ya que su escala
            // fija (0.7) nunca se enteró del cambio real del strum.
            // Ahora se usa la escala REAL y actual del strum como fuente
            // de verdad única, para que ambos siempre coincidan sin
            // importar qué valor se use en el futuro.
            var realScale = chimera.objects.StrumNote.realScale;
            scale.set(realScale, realScale);
        }

        updateHitbox();
        centerOffsets();
        centerOrigin();
        scrollFactor.set();
        applyMkTint(this, noteData);
        applyNoteType();
        loadNoteScript();
    }

    function cacheHoldDuration(animName:String):Void
    {
        var anim = animation.getByName(animName);
        if (anim == null || anim.numFrames == 0)
        {
            holdAnimDuration = 0;
            return;
        }
        var fps:Float = (anim.frameRate > 0) ? anim.frameRate : 24;
        holdAnimDuration = anim.numFrames / fps;
        holdAnimTimer = 0;
    }

    /**
     * Recarga el atlas/gráfico de la nota con una textura custom asignada
     * DESPUÉS del constructor (típicamente por un note type en su
     * onCreate(), vía setPropertyFromGroup('unspawnNotes', i, 'texture',
     * 'NombreAtlas')). Sin esto, asignar `texture` no tenía ningún efecto
     * porque el atlas ya se había resuelto al crear la nota.
     */
    /**
     * Recarga el atlas base real de esta nota usando Note.noteSkin
     * actual — llamado por setNoteSkin (HScriptManager) sobre cada nota
     * ya existente en pantalla, para que el cambio de skin real se
     * refleje de inmediato (patrón oficial confirmado de Psych/
     * Codename). Solo aplica a notas SIN note type custom (esas siguen
     * usando su propia textura real vía reloadWithCustomTexture).
     */
    public function reloadNoteSkin():Void
    {
        var atlas = loadAtlas();
        if (atlas == null) return;
        captureSkinState();
        frames = atlas;
        animation.destroyAnimations();
        var safeData:Int = skinData(noteData);
        var color:String = colorArray[safeData];
        if (isSustainNote)
        {
            var holdPrefix = color + " hold piece";
            if (!checkFramePrefix(holdPrefix) && checkHoldWithoutPiece(color)) holdPrefix = color + " hold";
            if (checkFramePrefix(holdPrefix)) animation.addByPrefix("holdPiece", holdPrefix, 24, true);
            if (checkFramePrefix(color + " hold end")) animation.addByPrefix("holdEnd", color + " hold end", 24, true);
            if (animation.getByName("holdPiece") != null) animation.play("holdPiece");
        }
        else
        {
            var staticPrefix = color + "0";
            if (!checkFramePrefix(staticPrefix) && checkExactFrameExists(color)) staticPrefix = color;
            if (checkFramePrefix(staticPrefix)) animation.addByPrefix("static", staticPrefix, 24, false);
            if (checkFramePrefix(color + " confirm")) animation.addByPrefix("confirm", color + " confirm", 24, false);
            if (animation.getByName("static") != null) animation.play("static");
        }
        finishSkinReload(_prevAnim, _prevSX, _prevSY);
    }

    // Ronda 153: como Psych Note.reloadNote: conservar escala (y la de sustain), recalcular hitbox con los frames nuevos y
    // volver a la animación que tenía. Antes solo centerOffsets/centerOrigin -> width/height quedaban del atlas anterior;
    // la X de la nota (strum.x + strum.width/2 - note.width/2) y el tamaño salían mal hasta el próximo cambio de animación.
    var _prevAnim:String = null;
    var _prevSX:Float = 1;
    var _prevSY:Float = 1;

    function captureSkinState():Void
    {
        _prevAnim = (animation != null && animation.curAnim != null) ? animation.curAnim.name : null;
        _prevSX = scale.x;
        _prevSY = scale.y;
    }

    function finishSkinReload(prevAnim:String, sx:Float, sy:Float):Void
    {
        scale.set(sx, sy);
        updateHitbox();
        centerOffsets();
        centerOrigin();
        if (prevAnim != null && animation.getByName(prevAnim) != null) animation.play(prevAnim, true);
    }

    function reloadWithCustomTexture(texturePath:String):Void
    {
        captureSkinState();
        var safeData:Int = skinData(noteData);
        var dir:String = directionArray[safeData];
        var color:String = colorArray[safeData];
        var dirUp:String = dir.toUpperCase();

        var graphic = Paths.image(texturePath);
        var atlas = Paths.getSparrowAtlas(texturePath);

        if (atlas != null && atlas.frames != null && atlas.frames.length > 0)
        {
            frames = atlas;
            animation.destroyAnimations();

            if (isSustainNote)
            {
                // Mismo tipo real de tolerancia — el atlas real de
                // SwordRiv usa "color hold" (sin la palabra "piece"),
                // formato real alternativo confirmado con evidencia
                // visual directa.
                var holdPrefix = color + " hold piece";
                if (!checkFramePrefix(holdPrefix) && checkHoldWithoutPiece(color))
                    holdPrefix = color + " hold";
                var holdEndPrefix = color + " hold end";
                // Ronda 88: atlas con nombres por dirección (Voiid Chronicles/Codename: "left hold", "left hold end")
                var dl = dir.toLowerCase();
                if (!checkFramePrefix(holdPrefix) && checkFramePrefix(dl + " hold0")) holdPrefix = dl + " hold0";
                else if (!checkFramePrefix(holdPrefix) && checkHoldWithoutPiece(dl)) holdPrefix = dl + " hold";
                if (!checkFramePrefix(holdEndPrefix) && checkFramePrefix(dl + " hold end")) holdEndPrefix = dl + " hold end";
                if (checkFramePrefix(holdPrefix))
                    animation.addByPrefix("holdPiece", holdPrefix, 24, true);
                if (checkFramePrefix(holdEndPrefix))
                    animation.addByPrefix("holdEnd", holdEndPrefix, 24, true);
                if (animation.getByName("holdPiece") != null) animation.play("holdPiece");
            }
            else
            {
                // CRÍTICO: bug real confirmado con evidencia visual
                // directa (atlas real de SwordRiv, mod Rivalry) — antes
                // se buscaba estrictamente "color0" (ej. "blue0") y
                // "color confirm", pero muchos atlas reales de note
                // types custom usan el prefijo SIN número (solo "blue",
                // "purple", etc.), y pueden no tener ningún frame
                // "confirm" en absoluto. Sin ningún prefijo real
                // coincidente, la nota quedaba sin NINGUNA animación
                // asignada — exactamente "no generan sprites" reportado.
                // Se prueban ambos formatos reales conocidos antes de
                // rendirse.
                var staticPrefix = color + "0";
                if (!checkFramePrefix(staticPrefix) && checkExactFrameExists(color))
                    staticPrefix = color; // formato real alternativo: sin número (frame exacto, no solo "empieza con")
                var confirmPrefix = color + " confirm";
                // Ronda 88: atlas con nombres por dirección ("left0000")
                if (!checkFramePrefix(staticPrefix) && checkFramePrefix(dir.toLowerCase() + "0")) staticPrefix = dir.toLowerCase() + "0";
                else if (!checkFramePrefix(staticPrefix) && checkExactFrameExists(dir.toLowerCase())) staticPrefix = dir.toLowerCase();
                if (checkFramePrefix(staticPrefix))
                    animation.addByPrefix("static", staticPrefix, 24, false);
                if (checkFramePrefix(confirmPrefix))
                    animation.addByPrefix("confirm", confirmPrefix, 24, false);
                if (animation.getByName("static") != null) animation.play("static");
            }
            finishSkinReload(_prevAnim, _prevSX, _prevSY);
        }
        // Ronda 112: Paths.image no devuelve null si falta la imagen sino el gráfico invisible por defecto; cargarlo
        // dejaba la nota INVISIBLE (Pibby "GF Sing Alt": texture 'pNotes2i', que el mod no trae -> "no spawnean las
        // flechas"). Si no hay textura real se conserva la skin actual.
        else if (graphic != null && graphic != Paths.getDefaultGraphic() && graphic.bitmap != null && graphic.bitmap.width > 1)
        {
            loadGraphic(graphic);
            finishSkinReload(_prevAnim, _prevSX, _prevSY);
        }
        else
        {
            trace('[Note] reloadWithCustomTexture: no se encontró atlas ni imagen para "$texturePath"');
        }
    }

    // Sistema real de note skins — patrón oficial confirmado de Psych/
    // Codename: un skin GLOBAL aplicable a todas las notas normales
    // (distinto del sistema de "texture" ya existente, que es específico
    // de note types custom individuales vía setPropertyFromGroup). Antes
    // el nombre del atlas ('NOTE_assets') estaba hardcodeado en
    // loadAtlas(), sin ninguna forma real de cambiarlo.
    public static var noteSkin:String = "NOTE_assets";

    function loadAtlas():FlxAtlasFrames
    {
        var skinName = (noteSkin != null && noteSkin.length > 0) ? noteSkin : "NOTE_assets";
        var atlas = Paths.getSparrowAtlas(skinName);
        if (atlas != null) return atlas;
        var image = Paths.image(skinName);
        if (image == null) return null;
        var paths = [
            'assets/images/$skinName.xml',
            'assets/$skinName.xml',
            'images/$skinName.xml',
            Paths.modFolderPath('images/$skinName.xml')
        ];
        for (path in paths)
        {
            if (Paths.exists(path))
            {
                var xmlContent = Paths.getTextFromFile(path);
                if (xmlContent != null)
                    return FlxAtlasFrames.fromSparrow(image, xmlContent);
            }
        }
        return null;
    }

    function loadNoteTexture():Bool
    {
        #if HSCRIPT_ALLOWED
        if (noteType == null || noteType.length == 0) return false;
        var id = "notetype_" + HScriptManager.sanitizeScriptId(noteType);
        if (!HScriptManager.instance.isActive(id)) return false;

        // Sesión 21: antes un script Lua con getTexture() SIEMPRE devolvía null acá
        // (bug real de LuaRuntime, ver HScriptManager.callOnAllScriptsCancelable) --
        // con el fix, un mod real puede devolver cualquier valor Lua real, no
        // necesariamente un string. hxcpp castea Dynamic->String implícitamente al
        // asignar y revienta si el valor no es realmente un string -- se valida el
        // tipo real antes de asignar en vez de confiar en el tipo declarado.
        var texRetRaw:Dynamic = null;
        try { texRetRaw = HScriptManager.instance.call(id, "getTexture"); } catch (e:Dynamic) {}
        var texturePath:String = (texRetRaw != null && Std.isOfType(texRetRaw, String)) ? cast texRetRaw : null;
        if (texturePath == null || texturePath.length == 0) {
            var texVarRaw:Dynamic = null;
            try { texVarRaw = HScriptManager.instance.get(id, "texture"); } catch (e:Dynamic) {}
            texturePath = (texVarRaw != null && Std.isOfType(texVarRaw, String)) ? cast texVarRaw : null;
        }

        if (texturePath != null && texturePath.length > 0) {
            var graphic = Paths.image(texturePath);
            if (graphic != null) {
                loadGraphic(graphic);
                return true;
            }
            var atlas = Paths.getSparrowAtlas(texturePath);
            if (atlas != null) {
                frames = atlas;
                return true;
            }
        }

        var fallbackPath = "notetypes/" + noteType.toLowerCase();
        var g = Paths.image(fallbackPath);
        if (g != null) {
            loadGraphic(g);
            return true;
        }
        #end
        return false;
    }

    public function applyNoteType():Void
    {
        // NoteType.applyCustomNoteType aplica built-ins Y luego el script
        NoteType.applyCustomNoteType(this);
    }

    public function loadNoteScript():Void
    {
        #if HSCRIPT_ALLOWED
        if (noteType == null || noteType.length == 0) return;
        var id = "notetype_" + HScriptManager.sanitizeScriptId(noteType);
        if (HScriptManager.instance.isActive(id))
        {
            scriptId = id;
            try {
                HScriptManager.instance.set(id, "note", this);
            } catch(e:Dynamic) {
                trace('[Note] No se pudo establecer variable "note" en script $id: $e');
            }
        }
        #end
    }

    function checkFramePrefix(prefix:String):Bool
    {
        if (frames == null || frames.frames == null) return false;
        var lp = prefix.toLowerCase();
        for (f in frames.frames)
            if (f.name != null && StringTools.startsWith(f.name.toLowerCase(), lp))
                return true;
        return false;
    }

    /**
     * Coincidencia EXACTA de nombre base de frame (sin el sufijo numérico
     * de frame de Sparrow, ej. "blue0001" cuenta como "blue") — necesaria
     * para el fallback real de formato alternativo de atlas (algunos
     * mods usan "blue" solo, sin número, como prefijo estático), evitando
     * el problema real de checkFramePrefix (startsWith) que capturaría
     * por error grupos relacionados como "blue hold"/"blue hold end".
     */
    function checkExactFrameExists(baseName:String):Bool
    {
        if (frames == null || frames.frames == null) return false;
        var lb = baseName.toLowerCase();
        for (f in frames.frames)
        {
            if (f.name == null) continue;
            var lname = f.name.toLowerCase();
            // Un frame real de Sparrow es "baseName" + dígitos opcionales
            // (ej. "blue0001") — se acepta como coincidencia exacta si,
            // tras quitar el nombre base real, solo quedan dígitos (o
            // nada).
            if (StringTools.startsWith(lname, lb))
            {
                var rest = lname.substr(lb.length);
                var onlyDigits = true;
                for (i in 0...rest.length)
                    if (rest.charCodeAt(i) < 48 || rest.charCodeAt(i) > 57) { onlyDigits = false; break; }
                if (onlyDigits) return true;
            }
        }
        return false;
    }

    /**
     * Confirma si existe el formato real alternativo "color hold"+dígitos
     * (sin la palabra "piece", confirmado real con el atlas de SwordRiv),
     * excluyendo explícitamente frames que continúan con " end" (para no
     * mezclar por error el grupo real "hold" con "hold end" — ambos
     * serían capturados por un simple startsWith).
     */
    function checkHoldWithoutPiece(color:String):Bool
    {
        if (frames == null || frames.frames == null) return false;
        var target = (color + " hold").toLowerCase();
        for (f in frames.frames)
        {
            if (f.name == null) continue;
            var lname = f.name.toLowerCase();
            if (!StringTools.startsWith(lname, target)) continue;
            var rest = lname.substr(target.length);
            if (StringTools.startsWith(rest, " end")) continue; // es "hold end" real, no el grupo que buscamos
            return true;
        }
        return false;
    }

    public function playAnim(name:String, forced:Bool = false):Void
    {
        if (animation.getByName(name) == null) return;
        animation.play(name, forced);
        centerOffsets();
        centerOrigin();
        if (name == "confirm") resetAnim = 0.25;
    }

    public function clipToStrumNote(strum:StrumNote):Void
    {
        if (strum == null || !isSustainNote) return;

        var mid:Float = strum.y + strum.height * 0.5;

        if (clipRect == null)
            clipRect = new FlxRect(0, 0, frameWidth, frameHeight);

        var clip:FlxRect = clipRect;
        var dynamicCut:Float = (scale.y > 0) ? (frameHeight * 0.40 / scale.y) : 0;

        if (strum.downScroll)
        {
            clip.x = 0;
            clip.width = frameWidth;
            var rawH:Float = ((mid - y) / scale.y) - dynamicCut;
            clip.height = Math.max(0, Math.min(rawH, frameHeight));
            // Ronda 102: con flipY el recorte se aplica al frame antes de voltear -> lo que queda arriba en
            // pantalla es la parte de ABAJO del frame (mismo cálculo que Psych: y = frameHeight - height).
            clip.y = flipY ? frameHeight - clip.height : 0;
        }
        else
        {
            clip.x = 0;
            clip.width = frameWidth;
            var rawY:Float = ((mid - y) / scale.y) + dynamicCut;
            clip.y = Math.max(0, Math.min(rawY, frameHeight));
            clip.height = frameHeight - clip.y;
        }

        clipRect = clip;
    }

    public function executeNoteHit():Void
    {
        #if HSCRIPT_ALLOWED
        if (scriptId != null && HScriptManager.instance.isActive(scriptId))
            HScriptManager.instance.call(scriptId, "onNoteHit", [noteData, strumTime, sustainLength]);
        #end
        NoteType.onNoteHit(this);
        ModScriptManager.onNoteHit(noteType, noteData, strumTime, "unknown");
    }

    public function executeNoteMiss():Void
    {
        #if HSCRIPT_ALLOWED
        if (scriptId != null && HScriptManager.instance.isActive(scriptId))
            HScriptManager.instance.call(scriptId, "onNoteMiss", [noteData, strumTime, sustainLength]);
        #end
        NoteType.onNoteMiss(this);
        ModScriptManager.onNoteMiss(noteType, noteData, strumTime);
    }

    public function resetNote(strumTime:Float, noteData:Int, isSustain:Bool = false, ?parentNote:Note):Void
    {
        this.strumTime = strumTime;
        this.noteData = noteData;
        this.isSustainNote = isSustain;
        this.parent = parentNote;
        visualAngle = mkAngleFor(noteData, isSustain);
        this.avoid = false;
        this.wasHit = false;
        this.tooLate = false;
        this.alpha = 1;
        this.visible = true;
        this.exists = true;
        this.x = 0;
        this.y = 0;
        this.angle = 0;
        this.scale.set(1, 1);
        this.offset.set(0, 0);
        this.sustainLength = 0;
        this.noteType = "Normal";
        this.gfNote = false;
        this.animSuffix = "";
        this.multAlpha = 1;
        this.player = 0;
        this.sustainReduce = true;
        this.isLastSustainPiece = false;
        this.noAnimation = false;
        this.noMissAnimation = false;
        this.hitCausesMiss = false;
        this.ignoreNote = false;
        this.rating = "unknown";
        this.ratingMod = 0;
        this.missHealth = null;
        this.hitHealth = null;
        this.lowPriority = false;
        this.offsetX = 0;
        this.offsetY = 0;
        this.copyX = true;
        this.copyY = true;
        this.copyAngle = !isSustain;
        this.copyAlpha = true;
        this.multSpeed = 1;
        this.offsetAngle = 0;
        this.correctionOffset = 0;
        this.distance = 2000;
        if (isSustain) this.multAlpha = SUSTAIN_MULT_ALPHA;
        this.noteSplashDisabled = false;
        this.noteSplashTexture = null;
        this.segmentIndex = 0;
        this.totalSegments = 1;
        this.segmentHeight = 0;
        this.scriptId = null;
        this.resetAnim = 0;
        this.holdAnimTimer = 0;
        this.holdAnimDuration = 0;
        if (clipRect != null)
        {
            clipRect.x = 0;
            clipRect.y = 0;
            clipRect.width = frameWidth;
            clipRect.height = frameHeight;
        }
        if (isSustain && parentNote != null)
        {
            this.noteData = parentNote.noteData;
            this.strumTime = strumTime;
            this.sustainLength = parentNote.sustainLength;
            this.noteType = parentNote.noteType;
            this.mustPress = parentNote.mustPress;
            this.player = parentNote.player;
            this.gfNote = parentNote.gfNote;
            this.animSuffix = parentNote.animSuffix;
            var endTime:Float = parentNote.strumTime + parentNote.sustainLength;
            this.isLastSustainPiece = (strumTime + Conductor.stepCrochet * 0.75 >= endTime);
        }
        // Ronda 147: nota del pool que tenía textura propia (note kind / note type) -> volver al skin normal.
        if (_texture != null)
        {
            _texture = null;
            try { reloadNoteSkin(); } catch (e:Dynamic) {}
        }
        if (animation.getByName("static") != null)
            playAnim("static");
        applyMkTint(this, this.noteData);
    }

    override public function update(elapsed:Float):Void
    {
        if (isSustainNote && animation.curAnim != null)
        {
            var animName:String = animation.curAnim.name;

            if (animName == "hold")
            {
                if (holdAnimDuration > 0)
                {
                    holdAnimTimer += elapsed;
                    if (holdAnimTimer >= holdAnimDuration)
                    {
                        holdAnimTimer -= holdAnimDuration;
                        animation.play("hold", true);
                    }
                }
                else
                {
                    if (animation.curAnim.finished)
                        animation.play("hold", true);
                }
            }
            else if (animName == "holdend")
            {
                if (animation.curAnim.finished)
                    animation.curAnim.curFrame = animation.curAnim.numFrames - 1;
            }
        }
        else if (isSustainNote && animation.curAnim == null)
        {
            if (animation.getByName("hold") != null)
            {
                animation.play("hold", true);
                cacheHoldDuration("hold");
            }
            else if (animation.getByName("holdend") != null)
                animation.play("holdend", true);
        }

        if (!isSustainNote && resetAnim > 0)
        {
            resetAnim -= elapsed;
            if (resetAnim <= 0 && animation.getByName("static") != null)
                playAnim("static");
        }

        super.update(elapsed);
    }
}