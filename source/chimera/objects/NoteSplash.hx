package chimera.objects;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.graphics.frames.FlxAtlasFrames;
import haxe.Json;
import chimera.backend.Paths;
import chimera.backend.ClientPrefs;
import StringTools;

/**
 * Config opcional de un noteSplash skin, leída de
 * noteSplashes/<skin>.json si existe. Sin este archivo, se usa el
 * comportamiento hardcodeado original (colores purple/blue/green/red,
 * escala 0.9, offset [58,55]) — compatibilidad total con mods viejos que
 * no traen config.
 */
typedef NoteSplashConfig = {
    var ?scale:Float;
    var ?offset:Array<Float>;
    var ?colorNames:Array<String>; // orden: [col0, col1, col2, col3, ...]
    var ?framePrefix:String; // default "note splash $colorName 1"
    var ?fps:Int;
    var ?alpha:Float;
    // tintColors: color RGB real (0xRRGGBB) aplicado como multiplicador
    // sobre el frame del atlas — opcional. Permite recolorear un splash
    // existente sin necesitar un frame separado por color en el atlas
    // (útil para packs que traen un solo frame "blanco"/genérico y
    // quieren variar el color final por código, no por arte).
    var ?tintColors:Array<Int>;
}

class NoteSplash extends FlxSprite
{
    public var animPlayed:Bool = false;
    // Ronda 55b: usados por centerOnStrum (gameplay). Solo valen si el JSON del skin los trae.
    var _cfgOffset:Array<Float> = null;
    var _cfgAlpha:Null<Float> = null;

    static var configCache:Map<String, NoteSplashConfig> = new Map();
    static var defaultColorNames:Array<String> = ["purple", "blue", "green", "red"];

    public function new(x:Float, y:Float, noteData:Int, ?skin:String = "noteSplashes")
    {
        super(x, y);
        loadSplash(noteData, skin);
    }

    static function getConfig(skin:String):NoteSplashConfig
    {
        if (configCache.exists(skin)) return configCache.get(skin);

        var config:NoteSplashConfig = null;
        var path = 'noteSplashes/$skin.json';
        if (Paths.exists(path))
        {
            try
            {
                var content = Paths.getTextFromFile(path);
                if (content != null && content.trim().length > 0)
                    config = cast Json.parse(content);
            }
            catch (e:Dynamic) { config = null; }
        }
        configCache.set(skin, config);
        return config;
    }

    function loadSplash(noteData:Int, skin:String = "noteSplashes"):Void
    {
        var atlas = Paths.getSparrowAtlas(skin);
        if (atlas == null)
        {
            var image = Paths.image(skin);
            if (image != null)
            {
                var xmlPath = Paths.getPreloadPath('images/$skin.xml');
                if (xmlPath == null) xmlPath = Paths.getPreloadPath('$skin.xml');
                if (xmlPath != null && Paths.exists(xmlPath))
                {
                    var xmlContent = Paths.getTextFromFile(xmlPath);
                    if (xmlContent != null)
                        atlas = FlxAtlasFrames.fromSparrow(image, xmlContent);
                }
            }
        }
        if (atlas == null) return;

        frames = atlas;
        antialiasing = ClientPrefs.globalAntialiasing;

        var config = getConfig(skin);
        var colorNames = (config != null && config.colorNames != null && config.colorNames.length > 0)
            ? config.colorNames : defaultColorNames;
        var colorName = colorNames[Note.skinData(noteData) % colorNames.length];

        var fps = (config != null && config.fps != null) ? config.fps : 24;
        var prefixTemplate = (config != null && config.framePrefix != null) ? config.framePrefix : 'note splash $colorName 1';
        // Si framePrefix viene de un JSON externo (texto literal, no
        // interpolado por Haxe), reemplazamos el placeholder "$colorName"
        // manualmente. Si viene del default de arriba, ya está resuelto
        // por la interpolación de Haxe y este replace no hace nada.
        var prefix = prefixTemplate.replace("$colorName", colorName);

        // Psych: variante aleatoria "note splash <color> 1" / "2" si el atlas trae ambas.
        if ((config == null || config.framePrefix == null) && FlxG.random.bool(50))
        {
            var alt = 'note splash $colorName 2';
            if (checkFramePrefix(alt)) prefix = alt;
        }

        var animName = colorName;
        animPlayed = false;
        if (checkFramePrefix(prefix))
        {
            animation.addByPrefix(animName, prefix, fps, false);
            animation.play(animName, true);
            animPlayed = true;
        }

        var scale = (config != null && config.scale != null) ? config.scale : 0.9;
        // Ronda 55b: frameWidth (no width) para que reusar el splash (recycle) no acumule escala.
        setGraphicSize(Std.int(frameWidth * scale));
        updateHitbox();

        var off:Array<Float> = (config != null && config.offset != null && config.offset.length >= 2) ? config.offset : [58.0, 55.0];
        offset.set(off[0], off[1]);
        _cfgOffset = (config != null && config.offset != null && config.offset.length >= 2) ? config.offset : null;

        alpha = (config != null && config.alpha != null) ? config.alpha : 1;
        _cfgAlpha = (config != null && config.alpha != null) ? config.alpha : null;

        // Tinte RGB opcional: se aplica como multiplicador de color sobre
        // el frame ya cargado del atlas (0xFFFFFF = sin cambio real).
        if (config != null && config.tintColors != null && noteData % colorNames.length < config.tintColors.length)
            color = config.tintColors[Note.skinData(noteData) % colorNames.length];
        else
            color = 0xFFFFFF;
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

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        if (animation.curAnim != null && animation.curAnim.finished)
            kill();
    }

    public function setup(x:Float, y:Float, noteData:Int, ?skin:String = "noteSplashes"):Void
    {
        this.x = x;
        this.y = y;
        loadSplash(noteData, skin);
    }

    /**
     * Ronda 55b (gameplay): centra el splash sobre el strum (equivale a la posición de Psych
     * strum.x - swagWidth*0.95 con el atlas default) y usa alpha 0.6 de Psych salvo que el JSON
     * del skin traiga offset/alpha propios.
     */
    public function centerOnStrum(strum:FlxSprite):Void
    {
        updateHitbox();
        x = strum.x + (strum.width - width) / 2;
        y = strum.y + (strum.height - height) / 2;
        if (_cfgOffset != null) { x -= _cfgOffset[0]; y -= _cfgOffset[1]; }
        alpha = (_cfgAlpha != null) ? _cfgAlpha : 0.6;
    }

    /** Limpia el cache de configs — llamar tras editar/guardar un skin en el editor. */
    public static function clearConfigCache():Void
    {
        configCache = new Map();
    }
}