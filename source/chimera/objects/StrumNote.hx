package chimera.objects;

import chimera.backend.*;
import flixel.FlxSprite;
import flixel.util.FlxColor;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import StringTools;

class StrumNote extends FlxSprite
{
    public static var swagWidth:Float = 100;

    // Escala de los strums; Note.hx la usa para dimensionar las notas que caen.
    public static var realScale:Float = 0.62;

    public var noteData:Int = 0;
    public var getPressed:Dynamic = null;
    public var getJustPressed:Dynamic = null;
    public var getJustReleased:Dynamic = null;
    public var player:Int = 0;
    public var sustainReduce:Bool = true;
    public var rgbShader:ColorSwap = null;
    public var resetAnim:Float = 0;
    // Psych: dirección de scroll de las notas de esta columna, en grados (90 = vertical normal).
    public var direction:Float = 90;
    public var noteSpiralRadius:Float = 0;
    public var noteSpiralPhase:Float = 0;
    var _cachedNoteDirection:Float = 0;
    var _noteDirectionCacheValid:Bool = false;
    public var noteDirectionCos(default, null):Float = 1;
    public var noteDirectionSin(default, null):Float = 0;
    /** modAngle de Leather/Voiid (StrumNote.update: angle = modAngle). null = sin uso (Psych). */
    public var modAngle:Null<Float> = null;
    // Psych StrumNote.downScroll (por columna): las notas y el clip de sustains lo leen de su strum.
    public var downScroll:Bool = ClientPrefs.downScroll;
    // Posición/escala base, capturadas al final del constructor. ModManager.apply() suma sus offsets sobre esta base
    // cada frame, no sobre la posición ya modificada del frame anterior.
    public var baseX:Float = 0;
    public var baseY:Float = 0;
    public var baseScaleX:Float = 1;
    public var defaultX(get, set):Float;
    function get_defaultX():Float return baseX;
    function set_defaultX(v:Float):Float return baseX = v;
    public var defaultY(get, set):Float;
    function get_defaultY():Float return baseY;
    function set_defaultY(v:Float):Float return baseY = v;
    public var baseScaleY:Float = 1;

    public function updateNoteDirectionCache():Void
    {
        if (_noteDirectionCacheValid && _cachedNoteDirection == direction) return;

        _cachedNoteDirection = direction;
        _noteDirectionCacheValid = true;
        var radians:Float = direction * Math.PI / 180;
        noteDirectionCos = Math.cos(radians);
        noteDirectionSin = Math.sin(radians);
    }

    public function new(x:Float, y:Float, leData:Int, player:Int)
    {
        super(x, y);
        noteData = leData;
        this.player = player;
        antialiasing = ClientPrefs.globalAntialiasing;

        var atlas = loadAtlas();
        var loaded = false;

        if (atlas != null && atlas.frames.length > 0)
        {
            frames = atlas;
            var dirNames = ["left", "down", "up", "right"];
            var safeData = Note.skinData(noteData);
            var arrowFrames = framesMatchingPrefix(atlas, "arrow" + dirNames[safeData]);
            var staticFrames = arrowFrames.length > 0 ? arrowFrames : framesMatchingPrefix(atlas, dirNames[safeData] + " static");
            if (staticFrames.length > 0)
            {
                animation.addByNames("static", staticFrames, 0, false);
                loaded = true;
            }
            var pressName = dirNames[safeData] + " press";
            var confirmName = dirNames[safeData] + " confirm";
            var pressFrames = framesMatchingPrefix(atlas, pressName);
            var confirmFrames = framesMatchingPrefix(atlas, confirmName);
            // Cada animación se registra una sola vez: addByNames reemplaza la definición
            // anterior si se llama repetidamente con el mismo nombre.
            if (pressFrames.length == 0) pressFrames = confirmFrames.copy();
            if (confirmFrames.length == 0) confirmFrames = pressFrames.copy();
            if (pressFrames.length == 0) pressFrames = staticFrames.copy();
            if (confirmFrames.length == 0) confirmFrames = staticFrames.copy();
            if (pressFrames.length > 0) animation.addByNames("pressed", pressFrames, 24, false);
            if (confirmFrames.length > 0) animation.addByNames("confirm", confirmFrames, 24, false);
        }

        if (!loaded)
        {
            var colors = [FlxColor.PURPLE, FlxColor.BLUE, FlxColor.GREEN, FlxColor.RED];
            makeGraphic(Std.int(swagWidth), Std.int(swagWidth), colors[Note.skinData(noteData)]);
            animation.add("static", [0], 0, false);
            animation.add("pressed", [0], 0, false);
            animation.add("confirm", [0], 0, false);
        }

        scale.set(realScale, realScale);
        updateHitbox();
        scrollFactor.set();

        // Tamaño del frame "static": referencia para recentrar pressed/confirm. Se fija primero porque playAnim ya lo usa.
        baseFrameWidth = frameWidth;
        baseFrameHeight = frameHeight;
        _anchored = true;

        baseX = x;
        baseY = y;
        baseScaleX = scale.x;
        baseScaleY = scale.y;

        if (animation.getByName("static") != null) playAnim("static");
        if (Note.mkAngle != null && noteData >= 0 && noteData < Note.mkAngle.length) visualAngle = Note.mkAngle[noteData];
        Note.applyMkTint(this, noteData);
    }

    /** Giro visual multikey, aplicado solo al dibujar; los scripts siguen viendo angle sin cambios. */
    public var visualAngle:Float = 0;

    /** Returns all atlas frame names matching a prefix without depending on atlas name casing. */
    static function framesMatchingPrefix(atlas:FlxAtlasFrames, prefix:String):Array<String>
    {
        var result:Array<String> = [];
        if (atlas == null || atlas.frames == null || prefix == null) return result;
        var lowerPrefix = prefix.toLowerCase();
        for (frame in atlas.frames)
            if (frame.name != null && StringTools.startsWith(frame.name.toLowerCase(), lowerPrefix))
                result.push(frame.name);
        return result;
    }

    override public function draw():Void
    {
        if (visualAngle == 0) { super.draw(); return; }
        angle += visualAngle;
        super.draw();
        angle -= visualAngle;
    }

    /**
     * Skin de strum del mod (onStrumCreation de Codename: event.sprite). Acepta atlas con "arrowLEFT" (Psych) o
     * "left static"/"left press"/"left confirm" (Codename). Mantiene posición y escala.
     */
    public function reloadSkin(path:String):Bool
    {
        var atlas = Paths.getSparrowAtlas(path);
        if (atlas == null || atlas.frames.length == 0) return false;
        var dirNames = ["left", "down", "up", "right"];
        var d = dirNames[Note.skinData(noteData)];
        var staticFrames = framesMatchingPrefix(atlas, "arrow" + d);
        if (staticFrames.length == 0) staticFrames = framesMatchingPrefix(atlas, d + " static");
        if (staticFrames.length == 0) return false;
        var pressFrames = framesMatchingPrefix(atlas, d + " press");
        var confirmFrames = framesMatchingPrefix(atlas, d + " confirm");
        if (pressFrames.length == 0) pressFrames = confirmFrames.copy();
        if (confirmFrames.length == 0) confirmFrames = pressFrames.copy();
        if (pressFrames.length == 0) pressFrames = staticFrames.copy();
        if (confirmFrames.length == 0) confirmFrames = staticFrames.copy();
        var sx = scale.x, sy = scale.y;
        var cx = x + width / 2, cy = y + height / 2;
        frames = atlas;
        animation.destroyAnimations();
        animation.addByNames("static", staticFrames, 0, false);
        animation.addByNames("pressed", pressFrames, 24, false);
        animation.addByNames("confirm", confirmFrames, 24, false);
        playAnim("static", true);
        scale.set(sx, sy);
        updateHitbox();
        baseFrameWidth = frameWidth;
        baseFrameHeight = frameHeight;
        x = cx - width / 2;
        y = cy - height / 2;
        baseX = x;
        baseY = y;
        centerOrigin();
        recenterToLockedAnchor();
        return true;
    }

    public var texture(get, set):String;
    var _texture:String = null;
    function get_texture():String
    {
        if (_texture != null) return _texture;
        var sk:String = (chimera.states.PlayState.SONG != null) ? chimera.states.PlayState.SONG.arrowSkin : null;
        return (sk != null && sk.length > 0) ? sk : "NOTE_assets";
    }
    function set_texture(value:String):String
    {
        if (value == null || value.length == 0 || value == _texture) return value;
        try
        {
            if (reloadSkin(value)) _texture = value;
            else trace('[StrumNote] texture "$value": atlas sin frames de strum');
        }
        catch (e:Dynamic) { trace('[StrumNote] texture "$value": $e'); }
        return value;
    }

    public var baseFrameWidth(default, null):Float = 100;
    public var baseFrameHeight(default, null):Float = 100;

    function loadAtlas():FlxAtlasFrames
    {
        var skin:String = (Note.noteSkin != null && Note.noteSkin.length > 0) ? Note.noteSkin : "NOTE_assets";
        if (skin != "NOTE_assets")
        {
            var custom = Paths.getSparrowAtlas(skin);
            if (custom != null)
            {
                var dirs = ["left", "down", "up", "right"];
                var currentDir = dirs[Note.skinData(noteData)];
                var hasStrum = framesMatchingPrefix(custom, "arrow" + currentDir).length > 0
                    || framesMatchingPrefix(custom, currentDir + " static").length > 0;
                if (hasStrum) { _texture = skin; return custom; }
            }
        }
        var atlas = Paths.getSparrowAtlas('NOTE_assets');
        if (atlas != null) return atlas;
        var image = Paths.image('NOTE_assets');
        if (image == null) return null;
        var paths = [
            'assets/images/NOTE_assets.xml',
            'assets/NOTE_assets.xml',
            'images/NOTE_assets.xml',
            Paths.modFolderPath('images/NOTE_assets.xml')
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

    public function playAnim(name:String, forced:Bool = false)
    {
        if (animation.getByName(name) == null) return;
        animation.play(name, forced);
        // Sin centerOffsets(): los frames pressed/confirm son más grandes y el strum se desplazaría al cambiar de animación.
        // Se recentra sobre el punto medio del frame base.
        centerOrigin();
        recenterToLockedAnchor();
        if (name == "confirm" || name == "pressed")
            resetAnim = 0.25;
    }

    var _anchored:Bool = false;

    /**
     * updateHitbox() deja el offset de FlxSprite (centrado por tamaño escalado), distinto al que fija playAnim(); el strum
     * se dibujaba unos píxeles más arriba/izquierda hasta la primera animación (primer golpe) y entonces saltaba a su sitio.
     * Con el ancla activa, updateHitbox() deja el mismo offset que playAnim().
     */
    override public function updateHitbox():Void
    {
        super.updateHitbox();
        if (_anchored)
        {
            centerOrigin();
            recenterToLockedAnchor();
        }
    }

    function recenterToLockedAnchor():Void
    {
        offset.x = (frameWidth  - baseFrameWidth)  * 0.5;
        offset.y = (frameHeight - baseFrameHeight) * 0.5;
    }

    override public function update(elapsed:Float):Void
    {
        if (modAngle != null) angle = modAngle;
        if (resetAnim > 0)
        {
            resetAnim -= elapsed;
            if (resetAnim <= 0 && animation.getByName("static") != null)
                playAnim("static");
        }
        super.update(elapsed);
    }
}
