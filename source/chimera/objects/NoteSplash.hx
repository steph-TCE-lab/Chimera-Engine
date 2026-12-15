package chimera.objects;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.graphics.frames.FlxAtlasFrames;
import haxe.Json;
import chimera.backend.Paths;
import chimera.backend.ClientPrefs;
import StringTools;

/**
 * Config opcional del skin, leída de noteSplashes/<skin>.json. Sin archivo: colores purple/blue/green/red,
 * escala 0.9, offset [58,55].
 */
typedef NoteSplashColumnConfig = {
    var ?prefix:String;
    var ?offset:Array<Float>;
    var ?fpsRange:Array<Int>;
    var ?indices:Array<Int>;
}

typedef NoteSplashConfig = {
    var ?scale:Float;
    var ?offset:Array<Float>;
    var ?colorNames:Array<String>;
    var ?framePrefix:String;
    var ?fps:Int;
    var ?alpha:Float;
    var ?tintColors:Array<Int>;
    var ?columns:Array<NoteSplashColumnConfig>;
    var ?tintMix:Float;
}

class NoteSplash extends FlxSprite
{
    public var animPlayed:Bool = false;
    var _cfgOffset:Array<Float> = null;
    var _cfgAlpha:Null<Float> = null;

    var _tintColor:Int=0xFFFFFF;
    var _tintMix:Float=0;
    public static var previewConfig:NoteSplashConfig=null;
    public static var previewModDir:String=null;
    public static function configPath(skin:String,?modDir:String):String return modDir!=null && modDir.length>0 ? 'noteSplashes/$modDir/$skin.json' : 'noteSplashes/$skin.json';
    static var configCache:Map<String, NoteSplashConfig> = new Map();
    static var defaultColorNames:Array<String> = ["purple", "blue", "green", "red"];

    public function new(x:Float, y:Float, noteData:Int, ?skin:String = "noteSplashes", ?editorConfig:NoteSplashConfig)
    {
        super(x, y);
        loadSplash(noteData, skin, false, editorConfig);
    }

    static function getConfig(skin:String):NoteSplashConfig
    {
        if(previewConfig!=null) return previewConfig;
        var cacheKey = chimera.backend.ModContext.activeModDir + "|" + chimera.backend.Mods.currentModDirectory + "|" + skin;
        if (configCache.exists(cacheKey)) return configCache.get(cacheKey);

        var config:NoteSplashConfig = null;
        var path = configPath(skin,chimera.backend.ModContext.activeModDir);
        if(!Paths.exists(path)) path=configPath(skin);
        if (Paths.exists(path))
        {
            try
            {
                var content = Paths.getTextFromFile(path);
                if (content != null && content.trim().length > 0)
                    config = validateConfig(Json.parse(content));
            }
            catch (e:Dynamic) { config = null; }
        }
        configCache.set(cacheKey, config);
        return config;
    }

    static function numeric(value:Dynamic, fallback:Float, label:String):Float
    {
        if (value == null) return fallback;
        if ((!Std.isOfType(value, Int) && !Std.isOfType(value, Float)) || !Math.isFinite(cast value)) throw label + ": número inválido.";
        return cast value;
    }

    static function validOffset(value:Dynamic, fallback:Array<Float>):Array<Float>
    {
        if (value == null) return fallback.copy();
        if (!Std.isOfType(value, Array) || (cast value:Array<Dynamic>).length != 2) throw "Offset: se requieren X e Y.";
        return [numeric(value[0], 0, "Offset X"), numeric(value[1], 0, "Offset Y")];
    }

    /** Normaliza una copia: los metadatos adicionales se conservan al editar/exportar. */
    public static function validateConfig(raw:Dynamic):NoteSplashConfig
    {
        if (raw == null || !Reflect.isObject(raw) || Std.isOfType(raw, Array) || Std.isOfType(raw, String)) throw "El archivo no es un config de splash.";
        if (Reflect.hasField(raw, "animations")) throw "Este formato avanzado de Psych necesita conversión; no se importó.";
        var result:Dynamic = Json.parse(Json.stringify(raw));
        result.scale = numeric(result.scale, 0.9, "Escala");
        if (result.scale <= 0 || result.scale > 16) throw "Escala fuera de rango (0–16).";
        var rate = numeric(result.fps, 24, "FPS");
        if (rate < 1 || rate > 240 || rate != Math.floor(rate)) throw "FPS debe ser entero entre 1 y 240.";
        result.fps = Std.int(rate);
        result.alpha = numeric(result.alpha, 1, "Alpha");
        if (result.alpha < 0 || result.alpha > 1) throw "Alpha debe estar entre 0 y 1.";
        result.offset = validOffset(result.offset, [58, 55]);
        if (result.framePrefix == null) result.framePrefix = "note splash " + "$" + "colorName 1";
        if (!Std.isOfType(result.framePrefix, String) || StringTools.trim(result.framePrefix).length == 0) throw "Prefijo vacío o inválido.";
        if (result.colorNames == null) result.colorNames = defaultColorNames.copy();
        if (!Std.isOfType(result.colorNames, Array) || (cast result.colorNames:Array<Dynamic>).length < 1
            || (cast result.colorNames:Array<Dynamic>).length > 16) throw "Se requieren entre 1 y 16 nombres de color.";
        for (name in (cast result.colorNames:Array<Dynamic>))
            if (!Std.isOfType(name, String) || StringTools.trim(name).length == 0) throw "Nombre de color inválido.";
        if (result.tintColors == null) result.tintColors = [];
        if (!Std.isOfType(result.tintColors, Array)) throw "Tintes: se requiere una lista.";
        var tints:Array<Int> = [];
        for (tint in (cast result.tintColors:Array<Dynamic>)) tints.push(Std.int(numeric(tint, 0xFFFFFF, "Tinte")) & 0xFFFFFF);
        while (tints.length < (cast result.colorNames:Array<Dynamic>).length) tints.push(0xFFFFFF);
        result.tintColors = tints;
        if (result.columns != null)
        {
            if (!Std.isOfType(result.columns, Array) || (cast result.columns:Array<Dynamic>).length > 16) throw "Columnas inválidas.";
            for (column in (cast result.columns:Array<Dynamic>))
            {
                if (column == null) continue;
                if (!Reflect.isObject(column) || Std.isOfType(column, Array) || Std.isOfType(column, String)) throw "Columna inválida.";
                if (column.prefix != null && (!Std.isOfType(column.prefix, String) || StringTools.trim(column.prefix).length == 0)) throw "Prefijo de columna inválido.";
                if (column.offset != null) column.offset = validOffset(column.offset, [0, 0]);
                if (column.fpsRange != null)
                {
                    if (!Std.isOfType(column.fpsRange, Array) || (cast column.fpsRange:Array<Dynamic>).length != 2) throw "FPS: se requieren mínimo y máximo.";
                    var min = numeric(column.fpsRange[0], 24, "FPS mínimo");
                    var max = numeric(column.fpsRange[1], 24, "FPS máximo");
                    if (min < 1 || max > 240 || min > max || min != Math.floor(min) || max != Math.floor(max)) throw "Rango de FPS inválido.";
                    column.fpsRange = [Std.int(min), Std.int(max)];
                }
                if (column.indices != null)
                {
                    if (!Std.isOfType(column.indices, Array) || (cast column.indices:Array<Dynamic>).length > 512) throw "Índices inválidos (máximo 512).";
                    var parsedIndices:Array<Int> = [];
                    for (index in (cast column.indices:Array<Dynamic>))
                    {
                        var n = numeric(index, -1, "Índice");
                        if (n < 0 || n > 100000 || n != Math.floor(n)) throw "Índice de frame inválido.";
                        parsedIndices.push(Std.int(n));
                    }
                    column.indices = parsedIndices;
                }
            }
        }
        // Missing optional fields must keep gameplay defaults (random variant and automatic centering).
        for (key in ["offset", "alpha", "framePrefix"])
            if (Reflect.field(raw, key) == null) Reflect.deleteField(result, key);
        return cast result;
    }

    static inline var DEFAULT_SKIN:String = "noteSplashes";

    static function atlasUsable(a:FlxAtlasFrames):Bool
    {
        return a != null && a.parent != null && !a.parent.isDestroyed && a.frames != null && a.frames.length > 0;
    }

    function loadSplash(noteData:Int, skin:String = "noteSplashes", ?fallbackDone:Bool = false, ?editorConfig:NoteSplashConfig):Void
    {
        animPlayed = false;
        animation.destroyAnimations();
        var atlas = Paths.getSparrowAtlas(skin,null,previewModDir);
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
        if (!atlasUsable(atlas))
        {
            if (editorConfig == null && !fallbackDone && skin != DEFAULT_SKIN)
            {
                trace('[NoteSplash] atlas de "$skin" inutilizable, usando $DEFAULT_SKIN');
                loadSplash(noteData, DEFAULT_SKIN, true);
            }
            return;
        }

        frames = atlas;
        antialiasing = ClientPrefs.globalAntialiasing;

        var config = editorConfig != null ? editorConfig : getConfig(skin);
        var colorNames = (config != null && config.colorNames != null && config.colorNames.length > 0)
            ? config.colorNames : defaultColorNames;
        var colorIndex = ((Note.skinData(noteData) % colorNames.length) + colorNames.length) % colorNames.length;
        var colorName = colorNames[colorIndex];
        var column:NoteSplashColumnConfig = config != null && config.columns != null && colorIndex < config.columns.length ? config.columns[colorIndex] : null;

        var fps = (config != null && config.fps != null) ? config.fps : 24;
        if (column != null && column.fpsRange != null) fps = FlxG.random.int(column.fpsRange[0], column.fpsRange[1]);
        var prefixTemplate = (config != null && config.framePrefix != null) ? config.framePrefix : 'note splash $colorName 1';
        // Un framePrefix leído de JSON trae "$colorName" literal (Haxe no lo interpola): se reemplaza a mano.
        if (column != null && column.prefix != null) prefixTemplate = column.prefix;
        var prefix = prefixTemplate.replace("$colorName", colorName);

        // Psych: variante aleatoria "note splash <color> 1" / "2" si el atlas trae ambas.
        if ((column == null && (config == null || config.framePrefix == null)) && FlxG.random.bool(50))
        {
            var alt = 'note splash $colorName 2';
            if (checkFramePrefix(alt)) prefix = alt;
        }

        if (!checkFramePrefix(prefix) && (column == null && (config == null || config.framePrefix == null)))
        {
            var v = FlxG.random.bool(50) ? 2 : 1;
            for (cand in ['note impact $v $colorName', 'note impact 1 $colorName', 'note impact $v  $colorName', 'note impact 1  $colorName'])
                if (checkFramePrefix(cand)) { prefix = cand; break; }
        }

        if (editorConfig == null && !fallbackDone && skin != DEFAULT_SKIN && !checkFramePrefix(prefix))
        {
            trace('[NoteSplash] "$skin" sin frames "$prefix", usando $DEFAULT_SKIN');
            loadSplash(noteData, DEFAULT_SKIN, true);
            return;
        }

        var animName = colorName;
        animPlayed = false;
        if (checkFramePrefix(prefix))
        {
            if (column != null && column.indices != null && column.indices.length > 0)
                animation.addByIndices(animName, prefix, column.indices, "", fps, false);
            else animation.addByPrefix(animName, prefix, fps, false);
            if (animation.getByName(animName) != null)
            {
                animation.play(animName, true);
                animPlayed = true;
            }
        }

        var scale = (config != null && config.scale != null) ? config.scale : 0.9;
        // frameWidth (no width) para que reciclar el splash no acumule escala.
        setGraphicSize(Std.int(frameWidth * scale));
        updateHitbox();

        var off:Array<Float> = (config != null && config.offset != null && config.offset.length >= 2) ? config.offset : [58.0, 55.0];
        if (column != null && column.offset != null) off = column.offset;
        offset.set(off[0], off[1]);
        _cfgOffset = column != null && column.offset != null ? column.offset : (config != null && config.offset != null && config.offset.length >= 2) ? config.offset : null;

        alpha = (config != null && config.alpha != null) ? config.alpha : 1;
        _cfgAlpha = (config != null && config.alpha != null) ? config.alpha : null;

        if (config != null && config.tintColors != null && colorIndex < config.tintColors.length)
            color = config.tintColors[colorIndex];
        else
            color = 0xFFFFFF;
        _tintColor=color;_tintMix=config!=null && config.tintMix!=null ? Math.max(0,Math.min(1,config.tintMix)) : 0;
        updateColorTransform();
    }

    override function updateColorTransform():Void
    {
        super.updateColorTransform();
        if (colorTransform == null) return;
        var m = _tintMix;
        colorTransform.redMultiplier *= 1 - m;
        colorTransform.greenMultiplier *= 1 - m;
        colorTransform.blueMultiplier *= 1 - m;
        colorTransform.redOffset = ((_tintColor >> 16) & 0xFF) * m;
        colorTransform.greenOffset = ((_tintColor >> 8) & 0xFF) * m;
        colorTransform.blueOffset = (_tintColor & 0xFF) * m;
    }

    function checkFramePrefix(prefix:String):Bool
    {
        if (frames == null || frames.frames == null) return false;
        for (f in frames.frames)
            if (f.name != null && StringTools.startsWith(f.name, prefix))
                return true;
        return false;
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        if (animation.curAnim != null && animation.curAnim.finished)
            kill();
    }

    public function setup(x:Float, y:Float, noteData:Int, ?skin:String = "noteSplashes", ?editorConfig:NoteSplashConfig):Void
    {
        this.x = x;
        this.y = y;
        loadSplash(noteData, skin, false, editorConfig);
    }

    /**
     * Centra el splash sobre el strum (equivale a Psych strum.x - swagWidth*0.95 con el atlas default) y usa
     * alpha 0.6 de Psych salvo que el JSON del skin traiga offset/alpha propios.
     */
    public function centerOnStrum(strum:FlxSprite):Void
    {
        updateHitbox();
        x = strum.x + (strum.width - width) / 2;
        y = strum.y + (strum.height - height) / 2;
        if (_cfgOffset != null) { x -= _cfgOffset[0]; y -= _cfgOffset[1]; }
        alpha = (_cfgAlpha != null) ? _cfgAlpha : 0.6;
    }

    public static function clearConfigCache():Void
    {
        configCache = new Map();
    }
}