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
    /** Campos de Note de Codename. avoid: la nota no se debe tocar. */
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
    /** Columnas >= este valor (columna extra de charts Leather/Voiid) usan la skin de UP. */
    public static var extraColumnFrom:Int = 99;
    public static inline function skinData(d:Int):Int
        return (d >= extraColumnFrom) ? 2 : ((mkSkin != null && d >= 0 && d < mkSkin.length) ? mkSkin[d] : d % 4);
    // Multikey (!=4K): skin (0-3) y giro visual por columna; los fija PlayState.
    public static var mkSkin:Array<Int> = null;
    public static var mkAngle:Array<Float> = null;
    /** Columna multikey con tono propio (centro de 9K); -1 = ninguna. */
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
    public var animSuffix:String = "";
    public var multAlpha:Float = 1;
    public var player:Int = 0;
    public var sustainReduce:Bool = true;
    public var rgbShader:ColorSwap = null;
    public var isLastSustainPiece:Bool = false;
    public var noAnimation:Bool = false;
    public var noMissAnimation:Bool = false;
    /** Codename: Note.gapFix adds a small sustain overlap to prevent filtering seams. */
    public var gapFix:Float = 0;
    public var useAntialiasingFix(get, set):Bool;
    inline function get_useAntialiasingFix():Bool return gapFix > 0;
    inline function set_useAntialiasingFix(value:Bool):Bool { gapFix = value ? 1 : 0; return value; }
    /** Codename: NoteHitEvent.preventStrumGlow(). */
    public var cnNoStrumGlow:Bool = false;
    public var hitCausesMiss:Bool = false;
    // Psych: con true, dejar pasar la nota no genera miss (notas de esquiva, hurt notes).
    public var ignoreNote:Bool = false;
    public var rating:String = "unknown";
    public var ratingMod:Float = 0;
    // Psych: vida que resta el miss de esta nota; null = default de cada camino (noteMiss / hitCausesMiss).
    public var missHealth:Null<Float> = null;
    // hitHealth null = vida por rating de Chimera; con valor = Psych (health += hitHealth * healthGain).
    public var hitHealth:Null<Float> = null;
    public var lowPriority:Bool = false;
    public var offsetX:Float = 0;
    public var offsetY:Float = 0;
    // Psych followStrumNote: copy* copia x/y/angle/alpha del strum; multAlpha lo multiplica (sustains 0.8; Psych 0.6).
    // multSpeed escala la velocidad; offsetAngle se suma al ángulo; distance = distancia firmada al strum (lectura).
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
    // Campos de splash HSV de Psych 0.6: solo se guardan (el splash no los usa) para que los note types los asignen.
    public var noteSplashHue:Float = 0;
    public var noteSplashSat:Float = 0;
    public var noteSplashBrt:Float = 0;

    public var segmentIndex:Int = 0;
    public var totalSegments:Int = 1;
    public var segmentHeight:Float = 0;
    public var segmentLengthMs:Float = 0;
    public var scriptId:String = null;
    // Psych: los note types lo asignan después del constructor; el setter recarga el atlas al asignarlo.
    public var texture(get, set):String;
    var _texture:String = null;
    function get_texture():String return _texture;
    function set_texture(value:String):String
    {
        _texture = value;
        if (value != null && !_texDiagDone.exists("set|" + value)) { _texDiagDone.set("set|" + value, true); trace('[Note] texture asignada por script/motor: "$value" (nota tipo "$noteType")'); }
        if (value != null && value.length > 0) reloadWithCustomTexture(value);
        return value;
    }

    var resetAnim:Float = 0;
    var holdAnimTimer:Float = 0;
    var holdAnimDuration:Float = 0;

    public function new(strumTime:Float, noteData:Int, isSustain:Bool = false, ?parentNote:Note, ?segIndex:Int = 0, ?totalSeg:Int = 1, ?segmentLength:Float = 0)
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
        this.segmentLengthMs = segmentLength;
        antialiasing = ClientPrefs.globalAntialiasing;

        var safeData:Int = skinData(noteData);
        var dir:String = directionArray[safeData];
        var color:String = colorArray[safeData];
        var dirUp:String = dir.toUpperCase();

        if (isSustain && parentNote != null && parentNote.sustainLength > 0)
        {
            var endTime:Float = parentNote.strumTime + parentNote.sustainLength;
            isLastSustainPiece = totalSeg > 0 ? segIndex >= totalSeg - 1 : (strumTime + Conductor.stepCrochet * 0.75 >= endTime);
        }

        var loadedFromScript = loadNoteTexture();
        var atlas = !loadedFromScript ? loadAtlas() : null;
        var fallback = false;

        if (atlas != null && atlas.frames != null && atlas.frames.length > 0)
        {
            frames = atlas;

            if (isSustain)
            {
                fallback = !setupSustainAnimations(color, dir);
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

        // Note type scripts can supply an atlas or a flat image before the regular
        // skin loader runs. Sustain notes still need real hold-piece frames.
        if (isSustain && loadedFromScript)
        {
            fallback = !setupSustainAnimations(color, dir);
            alpha = 0.6 + 0.2 * multAlpha;
        }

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
     * Recarga el atlas base con Note.noteSkin actual; lo llama setNoteSkin sobre las notas ya creadas.
     * No aplica a notas con textura propia de note type (esas usan reloadWithCustomTexture).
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
            setupSustainAnimations(color, directionArray[safeData]);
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

    // Como Psych Note.reloadNote: conserva la escala (y la del sustain), recalcula el hitbox con los frames nuevos y
    // vuelve a la animación previa; si no, width/height quedan del atlas anterior y la X de la nota sale mal.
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

    static var _texDiagDone:Map<String, Bool> = new Map();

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
                setupSustainAnimations(color, dir);
            }
            else
            {
                // Atlas de note types custom: el prefijo puede venir sin número ("blue") y sin "confirm"; se prueban ambos.
                var staticPrefix = color + "0";
                if (!checkFramePrefix(staticPrefix) && checkExactFrameExists(color))
                    staticPrefix = color;
                var confirmPrefix = color + " confirm";
                if (!checkFramePrefix(staticPrefix) && checkFramePrefix(dir.toLowerCase() + "0")) staticPrefix = dir.toLowerCase() + "0";
                else if (!checkFramePrefix(staticPrefix) && checkExactFrameExists(dir.toLowerCase())) staticPrefix = dir.toLowerCase();
                if (checkFramePrefix(staticPrefix))
                    animation.addByPrefix("static", staticPrefix, 24, false);
                if (checkFramePrefix(confirmPrefix))
                    animation.addByPrefix("confirm", confirmPrefix, 24, false);
                if (animation.getByName("static") != null) animation.play("static");
            }
            var diagKey = texturePath + (isSustainNote ? "|hold" : "|note");
            if (!_texDiagDone.exists(diagKey))
            {
                _texDiagDone.set(diagKey, true);
                var hasAnim = isSustainNote ? (animation.getByName("holdPiece") != null) : (animation.getByName("static") != null);
                var sample:Array<String> = [];
                for (fr in atlas.frames) { if (sample.length >= 6) break; sample.push(fr.name); }
                trace('[Note] textura "$texturePath" (${isSustainNote ? "sustain" : "nota"}, dir=$dir): ${atlas.frames.length} frames, anim ' + (hasAnim ? "OK" : "NO CREADA") + ' — ej: ' + sample.join(", "));
            }
            finishSkinReload(_prevAnim, _prevSX, _prevSY);
        }
        // Si falta la imagen, Paths.image devuelve el gráfico invisible por defecto (no null); cargarlo oculta la nota.
        // En ese caso se conserva la skin actual.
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

    public static var noteSkin:String = "NOTE_assets";

    /** Textura de sostenidas aparte (holdNote del notestyle V-Slice); null = la de noteSkin. */
    public static var holdSkin:String = null;

    function loadAtlas():FlxAtlasFrames
    {
        if (isSustainNote && holdSkin != null)
        {
            var hold = Paths.getSparrowAtlas(holdSkin);
            if (hold != null) return hold;
        }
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

        // getTexture() de un script Lua puede devolver cualquier tipo; hxcpp revienta al castear Dynamic->String
        // si no es un string, por eso se valida el tipo antes de asignar.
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

    /** Frame names for a complete Sparrow animation prefix, compared case-insensitively. */
    function frameNamesForBase(prefix:String):Array<String>
    {
        var result:Array<String> = [];
        if (frames == null || frames.frames == null || prefix == null) return result;
        var lowerPrefix = prefix.toLowerCase();
        for (frame in frames.frames)
        {
            if (frame.name == null) continue;
            var lowerName = frame.name.toLowerCase();
            if (!StringTools.startsWith(lowerName, lowerPrefix)) continue;
            var suffix = lowerName.substr(lowerPrefix.length);
            var numericSuffix = true;
            for (i in 0...suffix.length)
                if (suffix.charCodeAt(i) < 48 || suffix.charCodeAt(i) > 57) { numericSuffix = false; break; }
            if (numericSuffix) result.push(frame.name);
        }
        return result;
    }

    function firstFrameSet(prefixes:Array<String>):Array<String>
    {
        for (prefix in prefixes)
        {
            var found = frameNamesForBase(prefix);
            if (found.length > 0) return found;
        }
        return [];
    }

    function sustainPieceFrames(color:String, dir:String):Array<String>
    {
        return firstFrameSet([
            color + " hold piece", dir + " hold piece",
            color + " hold0", dir + " hold0",
            color + " hold", dir + " hold"
        ]);
    }

    function sustainEndFrames(color:String, dir:String):Array<String>
    {
        var prefixes = [color + " hold end", dir + " hold end", color + " end hold", dir + " end hold"];
        // Psych and Codename both shipped the purple tail with this historical typo.
        if (color == "purple") prefixes.push("pruple end hold");
        return firstFrameSet(prefixes);
    }

    /** Register sustain animations from either Psych color names or Codename lane names. */
    function setupSustainAnimations(color:String, dir:String):Bool
    {
        animation.destroyAnimations();
        var pieceFrames = sustainPieceFrames(color, dir);
        var endFrames = sustainEndFrames(color, dir);

        // Custom note skins often contain tap arrows but omit sustain art. Reuse the
        // engine's standard segmented art instead of replacing the whole sustain with
        // a flat colored rectangle.
        if (pieceFrames.length == 0 || endFrames.length == 0)
        {
            var currentFrames = frames;
            var defaultAtlas = Paths.getSparrowAtlas("NOTE_assets");
            if (defaultAtlas != null && defaultAtlas.frames != null && defaultAtlas.frames.length > 0)
            {
                frames = defaultAtlas;
                var defaultPieces = sustainPieceFrames(color, dir);
                var defaultEnds = sustainEndFrames(color, dir);
                if (defaultPieces.length > 0 && (pieceFrames.length == 0 || defaultEnds.length > 0))
                {
                    pieceFrames = defaultPieces;
                    endFrames = defaultEnds;
                }
                else frames = currentFrames;
            }
        }

        if (pieceFrames.length == 0) return false;
        if (endFrames.length == 0) endFrames = pieceFrames.copy();
        animation.addByNames("hold", pieceFrames, 24, true);
        animation.addByNames("holdend", endFrames, 24, false);

        var animName = (isLastSustainPiece && endFrames.length > 0) ? "holdend" : "hold";
        animation.play(animName, true);
        cacheHoldDuration(animName);
        return true;
    }

    /**
     * Coincidencia exacta del nombre base de frame sin el sufijo numérico de Sparrow ("blue0001" cuenta como "blue").
     * A diferencia de checkFramePrefix (startsWith), no captura "blue hold" ni "blue hold end".
     */
    function checkExactFrameExists(baseName:String):Bool
    {
        if (frames == null || frames.frames == null) return false;
        var lb = baseName.toLowerCase();
        for (f in frames.frames)
        {
            if (f.name == null) continue;
            var lname = f.name.toLowerCase();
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
            if (StringTools.startsWith(rest, " end")) continue;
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
        if (strum == null || !isSustainNote || !wasHit) return;

        if (scale.y <= 0) return;
        var travelled = Math.max(0, strum.downScroll ? distance : -distance);
        var cut = Math.min(frameHeight, travelled / scale.y);
        var clip = clipRect;
        if (clip == null) clip = new FlxRect();
        clip.set(0, cut, frameWidth, frameHeight - cut);
        clipRect = clip;
    }

    public function executeNoteHit():Void
    {
        NoteType.onNoteHit(this);
    }

    public function executeNoteMiss():Void
    {
        NoteType.onNoteMiss(this);
    }

    public function resetNote(strumTime:Float, noteData:Int, isSustain:Bool = false, ?parentNote:Note, ?segIndex:Int = 0, ?totalSeg:Int = 1, ?segmentLength:Float = 0):Void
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
        this.color = FlxColor.WHITE;
        this.visible = true;
        this.exists = true;
        this.x = 0;
        this.y = 0;
        this.angle = 0;
        this.scale.set(1, 1);
        this.offset.set(0, 0);
        this.sustainLength = 0;
        this.gapFix = 0;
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
        this.segmentIndex = segIndex;
        this.totalSegments = totalSeg;
        this.segmentHeight = 0;
        this.segmentLengthMs = segmentLength;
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
            this.isLastSustainPiece = totalSeg > 0 ? segIndex >= totalSeg - 1 : false;
        }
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
