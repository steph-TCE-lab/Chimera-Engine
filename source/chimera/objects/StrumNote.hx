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

    // Fuente de verdad única del tamaño real de los strums — usada por
    // Note.hx para sincronizar el tamaño de las notas que caen, en vez de
    // tener 2 constantes desconectadas (bug real confirmado: antes cada
    // archivo tenía su propio valor fijo sin relación entre sí).
    public static var realScale:Float = 0.62;

    public var noteData:Int = 0;
    public var player:Int = 0;
    public var sustainReduce:Bool = true;
    public var rgbShader:ColorSwap = null;
    public var resetAnim:Float = 0;
    // Psych: dirección de scroll de las notas de esta columna (90 = vertical normal).
    // noteTweenDirection / setPropertyFromGroup('strumLineNotes', i, 'direction', v).
    public var direction:Float = 90;
    /** Ronda 84: modAngle de Leather/Voiid (StrumNote.update: angle = modAngle). null = sin uso (Psych). */
    public var modAngle:Null<Float> = null;
    // Ronda 55z: Psych StrumNote.downScroll (por columna). Notas y clip de sustains lo leen de su strum;
    // mods tipo 5thKey.lua lo cambian con setPropertyFromGroup('opponentStrums', i, 'downScroll', v).
    public var downScroll:Bool = ClientPrefs.downScroll;
    // Posición/escala real BASE — capturadas una vez que el strum ya
    // está completamente posicionado (fin del constructor), necesarias
    // para el sistema real de Modcharts (ModManager.apply()), que
    // aplica offsets sobre esta base real cada frame, en vez de
    // acumular el offset sobre la posición ya modificada del frame
    // anterior (lo cual causaría un desplazamiento real descontrolado).
    public var baseX:Float = 0;
    public var baseY:Float = 0;
    public var baseScaleX:Float = 1;
    // Ronda 112: alias de la posición base (scripts como Pibby FIGHT-BACK amb.lua leen 'defaultX'/'defaultY' del strum).
    public var defaultX(get, set):Float;
    function get_defaultX():Float return baseX;
    function set_defaultX(v:Float):Float return baseX = v;
    public var defaultY(get, set):Float;
    function get_defaultY():Float return baseY;
    function set_defaultY(v:Float):Float return baseY = v;
    public var baseScaleY:Float = 1;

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
            var arrowName = "arrow" + dirNames[safeData].toUpperCase();
            
            var foundFrame:String = null;
            for (f in atlas.frames)
            {
                if (f.name != null && StringTools.startsWith(f.name, arrowName))
                {
                    foundFrame = f.name;
                    break;
                }
            }
            if (foundFrame != null)
            {
                animation.addByNames("static", [foundFrame], 0, false);
                loaded = true;
            }
            var pressName = dirNames[safeData] + " press";
            var confirmName = dirNames[safeData] + " confirm";
            for (f in atlas.frames)
            {
                if (f.name != null && StringTools.startsWith(f.name, pressName))
                    animation.addByNames("pressed", [f.name], 0, false);
                if (f.name != null && StringTools.startsWith(f.name, confirmName))
                    animation.addByNames("confirm", [f.name], 0, false);
            }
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

        // Referencia real de tamaño para recentrar frames de distinto
        // tamaño (pressed/confirm) sin desplazar el strum. Se toma del
        // frame "static" recién cargado (frameWidth/frameHeight reales del
        // atlas) ANTES de llamar playAnim, para que el primer recentrado
        // ya use el valor correcto en vez del default de 100.
        baseFrameWidth = frameWidth;
        baseFrameHeight = frameHeight;

        // Captura real de posición/escala BASE — ver comentario real en
        // la declaración de los campos. Se hace acá, al final del
        // constructor, con la posición/escala ya completamente
        // establecida (x/y vienen del constructor real, scale ya fue
        // fijada arriba).
        baseX = x;
        baseY = y;
        baseScaleX = scale.x;
        baseScaleY = scale.y;

        if (animation.getByName("static") != null) playAnim("static");
        if (Note.mkAngle != null && noteData >= 0 && noteData < Note.mkAngle.length) visualAngle = Note.mkAngle[noteData];
        Note.applyMkTint(this, noteData);
    }

    /** Ronda 98: giro visual multikey, solo al dibujar (scripts siguen viendo `angle` sin cambios). */
    public var visualAngle:Float = 0;

    override public function draw():Void
    {
        if (visualAngle == 0) { super.draw(); return; }
        angle += visualAngle;
        super.draw();
        angle -= visualAngle;
    }

    /**
     * Ronda 88: skin de strum del mod (onStrumCreation de Codename: event.sprite). Atlas con "arrowLEFT"
     * (Psych) o "left static"/"left press"/"left confirm" (Codename/Voiid Chronicles). Mantiene posición y escala.
     */
    public function reloadSkin(path:String):Bool
    {
        var atlas = Paths.getSparrowAtlas(path);
        if (atlas == null || atlas.frames.length == 0) return false;
        var dirNames = ["left", "down", "up", "right"];
        var d = dirNames[Note.skinData(noteData)];
        function has(prefix:String):Bool
        {
            var lp = prefix.toLowerCase();
            for (f in atlas.frames) if (f.name != null && StringTools.startsWith(f.name.toLowerCase(), lp)) return true;
            return false;
        }
        var staticP = has(d + " static") ? d + " static" : (has("arrow" + d.toUpperCase()) ? "arrow" + d.toUpperCase() : null);
        if (staticP == null) return false;
        var sx = scale.x, sy = scale.y;
        var cx = x + width / 2, cy = y + height / 2;
        frames = atlas;
        animation.destroyAnimations();
        animation.addByPrefix("static", staticP, 24, false);
        if (has(d + " press")) animation.addByPrefix("pressed", d + " press", 24, false);
        if (has(d + " confirm")) animation.addByPrefix("confirm", d + " confirm", 24, false);
        playAnim("static", true);
        scale.set(sx, sy);
        updateHitbox();
        baseFrameWidth = frameWidth;
        baseFrameHeight = frameHeight;
        x = cx - width / 2;
        y = cy - height / 2;
        baseX = x;
        baseY = y;
        return true;
    }

    /**
     * Ronda 98: Psych StrumNote.texture (setPropertyFromGroup('playerStrums', i, 'texture', 'CorruptedNotes')
     * en eventos tipo noteskinchange). Antes "Invalid field:texture". El set recarga con reloadSkin
     * (formato Psych arrowLEFT / "left press" / "left confirm"); el get devuelve la skin actual.
     */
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
        // Ronda 107: los strums siguen el mismo skin que las notas (SONG.arrowSkin -> Note.noteSkin), como Psych.
        // Antes siempre NOTE_assets: con arrowSkin las notas cambiaban y las flechas del HUD no.
        var skin:String = (Note.noteSkin != null && Note.noteSkin.length > 0) ? Note.noteSkin : "NOTE_assets";
        if (skin != "NOTE_assets")
        {
            var custom = Paths.getSparrowAtlas(skin);
            if (custom != null)
            {
                var hasStrum = false;
                for (f in custom.frames) if (f.name != null && StringTools.startsWith(f.name, "arrow")) { hasStrum = true; break; }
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
        // NO se llama centerOffsets()/centerOrigin() acá: eso recalcularía
        // el offset según el frame de ESTA animación, y como distintos
        // frames de un noteskin real suelen tener tamaños distintos
        // (pressed/confirm más anchos por el "brillo"), el punto visual de
        // dibujo (x - offset.x) cambiaría cada vez, haciendo que el strum
        // parezca moverse hacia los lados sin que ningún script lo mueva.
        // En su lugar, cada frame se recentra respecto al mismo punto medio
        // que ocupaba el frame base (swagWidth x swagWidth), sin importar
        // su tamaño real — el centro visual queda siempre fijo.
        centerOrigin();
        recenterToLockedAnchor();
        if (name == "confirm" || name == "pressed")
            resetAnim = 0.25;
    }

    /**
     * Centra el frame actual respecto al mismo punto medio que ocupaba el
     * frame base (swagWidth x swagWidth), sin importar si el frame real
     * (pressed/confirm) es más ancho o alto. Evita que el strum "salte"
     * lateralmente al cambiar de animación.
     */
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