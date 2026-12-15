package chimera.backend;

import flixel.graphics.frames.FlxAtlasFrames;
import flixel.graphics.frames.FlxFramesCollection;
import flixel.graphics.frames.FlxFrame;
import flixel.graphics.frames.FlxFrame.FlxFrameType;
import flixel.graphics.FlxGraphic;
import flixel.FlxG;
import openfl.display.BitmapData;
import openfl.geom.Matrix;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import openfl.media.Sound;
import openfl.utils.Assets as OpenFlAssets;
import sys.FileSystem;
import sys.io.File;
import lime.utils.Assets;
import haxe.Json;
using StringTools;

class Paths
{
    public static final SOUND_EXT:String = #if web "mp3" #else "ogg" #end;
    public static final VIDEO_EXT:String = "mp4";

    public static var currentLevel:String = "preload";
    public static var ignoreModFolders:Array<String> = [
        "_append", "_merge", "fonts", "songs", "sounds", "music", "images",
        "stages", "weeks", "characters", "events", "notetypes", "custom_events", "custom_notetypes", "scripts"
    ];

    static var currentTrackedAssets:Map<String, FlxGraphic> = new Map();
    // Caché de FlxAtlasFrames: evita releer el XML/TXT y reconstruir el atlas en cada llamada. Clave: path + xmlPath.
    static var atlasFramesCache:Map<String, FlxAtlasFrames> = new Map();
    static var sparrowArgsCache:Map<String, FlxAtlasFrames> = new Map();
    static var imagePathCache:Map<String, String> = new Map();
    static var imageSources:Map<String, String> = new Map();
    static var imageResizeRatios:Map<String, Float> = new Map();
    static var mirrorGraphics:Map<String, FlxGraphic> = new Map();
    static var mirrorFramesCache:haxe.ds.ObjectMap<FlxFramesCollection, FlxFramesCollection> = new haxe.ds.ObjectMap();

    // Las cachés por argumentos se invalidan al cambiar cualquier fuente de recursos.
    static function _pathArgsKey(key:String, library:String, modDir:String):String
    {
        _ensurePathContext();
        return key + '|' + library + '|' + modDir;
    }
    static var pathContext:String = null;
    static var modRootsCache:Map<String, Array<String>> = new Map();

    static function _ensurePathContext():Void
    {
        Mods.getRunsGloballyMods();
        var gameplay = (FlxG.state != null) && (Std.isOfType(FlxG.state, chimera.states.PlayState) || Std.isOfType(FlxG.state, chimera.states.LoadingState));
        var context = ModContext.activeModDir + '|' + Mods.currentModDirectory + '|' + currentLevel
            + '|' + gameplay + '|' + Mods.strictIsolation + '|' + Mods.assetRevision;
        if (context == pathContext) return;
        pathContext = context;
        modRootsCache = new Map();
        imagePathCache = new Map();
        sparrowArgsCache = new Map();
        cachedJSON = new Map();
    }

    static function _modRoots(?modDir:String):Array<String>
    {
        _ensurePathContext();
        var cacheKey = modDir == null ? "" : modDir;
        var cached = modRootsCache.get(cacheKey);
        if (cached != null) return cached;
        var roots:Array<String> = [];
        var owners:Array<String> = [];
        if (modDir != null && modDir.length > 0 && modDir != "base") owners.push(modDir);
        var gameplay = (FlxG.state != null) && (Std.isOfType(FlxG.state, chimera.states.PlayState) || Std.isOfType(FlxG.state, chimera.states.LoadingState));
        var current = gameplay ? ModContext.activeModDir : Mods.currentModDirectory;
        if ((current == null || current.length == 0) && !gameplay) current = ModContext.activeModDir;
        if ((modDir == null || modDir.length == 0) && current != null && current.length > 0 && !owners.contains(current)) owners.push(current);
        if (modDir != "base")
            for (global in Mods.getRunsGloballyMods())
                if (!owners.contains(global)) owners.push(global);
        for (owner in owners)
        {
            var base = mods(owner + '/');
            if (!roots.contains(base)) roots.push(base);
            for (layer in Mods.getContentLayers(owner))
            {
                var prefix = mods(layer + '/');
                if (!roots.contains(prefix)) roots.push(prefix);
            }
        }
        roots.push(mods());
        modRootsCache.set(cacheKey, roots);
        return roots;
    }

    static function _diskExists(file:String, directories:Bool = false):Bool
    {
        #if sys
        try { return FileSystem.exists(file) && (directories || !FileSystem.isDirectory(file)); }
        catch (e:Dynamic) { return false; }
        #else
        return false;
        #end
    }

    static function _resolveModCandidates(candidates:Array<String>, ?modDir:String, directories:Bool = false):Null<String>
    {
        #if sys
        // La fuente tiene prioridad sobre las variantes de ruta y extensión.
        for (prefix in _modRoots(modDir))
            for (relative in candidates)
            {
                var candidate = prefix + relative;
                if (_diskExists(candidate, directories)) return candidate;
            }
        for (relative in candidates)
        {
            var custom = _customAssetPath(relative);
            if (custom != null && _diskExists(custom, directories)) return custom;
        }
        #end
        return null;
    }

    static function _resolveCandidates(candidates:Array<String>, ?modDir:String, allowMods:Bool = true, ?library:String):Null<String>
    {
        if (allowMods)
        {
            var modded = _resolveModCandidates(candidates, modDir);
            if (modded != null) return modded;
        }
        var prefixes:Array<String> = [];
        if (library != null && library.length > 0 && library != "preload" && library != "default")
        {
            prefixes.push('assets/$library/');
            prefixes.push('$library:assets/$library/');
        }
        if (currentLevel != null && currentLevel.length > 0 && currentLevel != "preload" && currentLevel != "default" && currentLevel != "shared")
            prefixes.push('assets/$currentLevel/');
        prefixes.push('assets/shared/');
        prefixes.push('assets/');
        prefixes.push('');
        var checked:Map<String, Bool> = new Map();
        for (prefix in prefixes)
            for (relative in candidates)
            {
                // Las rutas físicas y los IDs de librería se prueban sin prefijos adicionales.
                var explicit = relative.startsWith("assets/") || relative.startsWith("mods/") || relative.indexOf(":") != -1;
                if (explicit && prefix.length > 0) continue;
                var candidate = prefix + relative;
                if (checked.exists(candidate)) continue;
                checked.set(candidate, true);
                if (_diskExists(candidate) || OpenFlAssets.exists(candidate)) return candidate;
            }
        return null;
    }

    static var currentTrackedSounds:Map<String, Sound> = new Map();
    static var localTrackedAssets:Map<String, Bool> = new Map();
    static var dumpExclusions:Array<String> = [
        "assets/shared/music/freakyMenu.ogg",
        "assets/shared/music/breakfast.ogg",
        "music/freakyMenu.ogg",
        "music/breakfast.ogg",
        "assets/music/freakyMenu.ogg",
        "assets/music/breakfast.ogg"
    ];

    /** Excluidos + overrides de mods (mods/<mod>/music/freakyMenu.ogg, etc.). */
    static function _isDumpExcluded(key:String):Bool
    {
        if (key == null) return false;
        if (dumpExclusions.contains(key)) return true;
        var k = key.replace('\\', '/');
        return k.endsWith('/music/freakyMenu.ogg') || k.endsWith('/music/breakfast.ogg');
    }

    static var cachedJSON:Map<String, Dynamic> = new Map();
    static var defaultGraphic:FlxGraphic = null;

    public static function getDefaultGraphic():FlxGraphic
    {
        if (defaultGraphic == null)
        {
            // Transparente: un asset faltante no tapa la pantalla; el trace de Paths.image()/getImagePath avisa cuál faltó.
            var bmd = new BitmapData(100, 100, true, 0x00000000);
            defaultGraphic = FlxGraphic.fromBitmapData(bmd, false, "__default");
            defaultGraphic.persist = true;
        }
        return defaultGraphic;
    }

    public static function excludeAsset(key:String):Void
    {
        if (!dumpExclusions.contains(key))
            dumpExclusions.push(key);
    }

    public static function setCurrentLevel(name:String):Void
    {
        if (name != null)
            currentLevel = name.toLowerCase();
    }

    public static function mods(key:String = ""):String
    {
        return 'mods/$key';
    }

    public static function modsImages(key:String):String { return mods('images/$key.png'); }
    public static function modsSounds(key:String):String { return mods('sounds/$key.$SOUND_EXT'); }
    public static function modsJson(key:String):String { return mods('data/$key.json'); }
    public static function modsXml(key:String):String { return mods('images/$key.xml'); }
    public static function getPreloadPath(file:String = ""):String { return 'assets/$file'; }

    public static function formatToSongPath(path:String):String
    {
        if (path == null) return "";
        var invalid = ~/[~&\\;:<>#]/;
        var hide = ~/[.,'"%?!]/;
        var p = invalid.split(path.replace(' ', '-')).join("-");
        return hide.split(p).join("").toLowerCase();
    }

    public static function modFolderPath(key:String, ?modDir:String):String
    {
        var found = resolveModPath(key, modDir);
        return found != null ? found : mods(key);
    }


    static function resolveModPath(relativePath:String, ?modDir:String):Null<String>
    {
        return _resolveModCandidates([relativePath], modDir, true);
    }

    static function _customAssetPath(relativePath:String):Null<String>
    {
        #if sys
        var customPaths = [
            'assets/custom_chars/$relativePath',
            'assets/custom_stages/$relativePath',
            'assets/custom_events/$relativePath',
            'assets/custom_ui/$relativePath',
            'assets/custom_sounds/$relativePath',
            'assets/custom_music/$relativePath',
            'custom_assets/$relativePath',
            'custom_chars/$relativePath',
            'custom_stages/$relativePath'
        ];

        for (custom in customPaths)
        {
            if (FileSystem.exists(custom)) return custom;
        }
        #end
        return null;
    }

    static function getRootOrAssetsPath(file:String):String
    {
        try
        {
            if (FileSystem.exists(file)) return file;
            var assetsPath = 'assets/$file';
            if (FileSystem.exists(assetsPath)) return assetsPath;
            var sharedPath = 'assets/shared/$file';
            if (FileSystem.exists(sharedPath)) return sharedPath;
            if (OpenFlAssets.exists(file)) return file;
            if (OpenFlAssets.exists(assetsPath)) return assetsPath;
            if (OpenFlAssets.exists(sharedPath)) return sharedPath;
        }
        catch (e:Dynamic) {}
        return null;
    }

    static function getVanillaPath(file:String, library:Null<String>):String
    {
        var found = _resolveCandidates([file], null, false, library);
        if (found != null) return found;
        var legacy:Array<String> = [];
        if (library != null && library.length > 0) legacy.push('$library/$file');
        if (currentLevel != null && currentLevel.length > 0) legacy.push('$currentLevel/$file');
        legacy.push('shared/$file');
        for (candidate in legacy)
            if (_diskExists(candidate) || OpenFlAssets.exists(candidate)) return candidate;
        return 'assets/$file';
    }

    static function getPath(file:String, library:Null<String>):Null<String>
    {
        var candidates = (library != null && library.length > 0 && library != "preload" && library != "default")
            ? ['$library/$file', file] : [file];
        var modded = _resolveModCandidates(candidates);
        return modded != null ? modded : getVanillaPath(file, library);
    }

    public static function exists(path:String, ?modDir:String):Bool
    {
        try
        {
            #if sys
            var modPath = resolveModPath(path, modDir);
            if (modPath != null && FileSystem.exists(modPath)) return true;
            #end
            var vanilla = _resolveCandidates([path], null, false);
            if (vanilla != null) return true;
            #if sys
            var folder = getRootOrAssetsPath(path);
            return folder != null && FileSystem.isDirectory(folder);
            #else
            return false;
            #end
        }
        catch (e:Dynamic) { return false; }
    }

    /**
     * "GPU Caching" de Psych 0.7.3 (Paths.cacheBitmap): sube la textura a la GPU y libera los píxeles en RAM.
     * El bitmap deja de ser legible en CPU (getPixel sobre esa imagen devuelve 0).
     */
    @:access(openfl.display.BitmapData)
    static function uploadToGPU(bitmap:BitmapData):Void
    {
        try
        {
            if (FlxG.stage == null || FlxG.stage.context3D == null || bitmap.image == null) return;
            bitmap.lock();
            if (bitmap.__texture == null)
            {
                bitmap.image.premultiplied = true;
                bitmap.getTexture(FlxG.stage.context3D);
            }
            bitmap.getSurface();
            bitmap.disposeImage();
            bitmap.image.data = null;
            bitmap.image = null;
            bitmap.readable = true;
        }
        catch (e:Dynamic) { trace('[Paths] uploadToGPU falló (se mantiene en RAM): $e'); }
    }

    @:access(openfl.display.BitmapData)
    static function backgroundBitmap(path:String):BitmapData
    {
        #if sys
        try
        {
            if (path != null && FileSystem.exists(path))
                return StringTools.endsWith(path.toLowerCase(), ".astc") ? AstcDecoder.loadBitmap(path) : BitmapData.fromFile(path);
        }
        catch (e:Dynamic) { trace('[Paths] No se pudo leer textura de fondo "$path": $e'); }
        #end
        try
        {
            if (path != null && OpenFlAssets.exists(path, IMAGE))
            {
                var embedded = OpenFlAssets.getBitmapData(path);
                return embedded != null ? embedded.clone() : null;
            }
        }
        catch (e:Dynamic) { trace('[Paths] No se pudo duplicar textura embebida "$path": $e'); }
        return null;
    }

    @:access(openfl.display.BitmapData)
    static function imageWithMaxDimension(path:String, maxDimension:Int):FlxGraphic
    {
        if (path == null || maxDimension <= 0) return null;
        var variantKey = path + "::chimera_bg_" + maxDimension;
        var cached = currentTrackedAssets.get(variantKey);
        if (cached != null && cached.bitmap != null && !cached.isDestroyed) return cached;

        var original = currentTrackedAssets.get(path);
        if (original != null && original.bitmap != null && !original.isDestroyed
            && (original.width <= maxDimension && original.height <= maxDimension)) return original;

        var bitmap:BitmapData = null;
        var ownsBitmap = false;
        if (original != null && original.bitmap != null && original.bitmap.image != null)
            bitmap = original.bitmap;
        if (bitmap == null)
        {
            bitmap = backgroundBitmap(path);
            ownsBitmap = bitmap != null;
        }
        if (bitmap == null && OpenFlAssets.exists(path, IMAGE))
        {
            var embedded = FlxG.bitmap.add(path);
            if (embedded != null && embedded.bitmap != null)
            {
                original = embedded;
                if (embedded.width <= maxDimension && embedded.height <= maxDimension)
                {
                    currentTrackedAssets.set(path, embedded);
                    imageSources.set(embedded.key, path);
                    return embedded;
                }
                if (embedded.bitmap.image != null) bitmap = embedded.bitmap;
            }
        }
        if (bitmap == null) return null;

        var sourceWidth = bitmap.width;
        var sourceHeight = bitmap.height;
        var ratio = Math.min(1, maxDimension / Math.max(sourceWidth, sourceHeight));
        if (ratio >= 1)
        {
            if (original != null && original.bitmap != null && !original.isDestroyed)
            {
                if (ownsBitmap) try { bitmap.dispose(); } catch (e:Dynamic) {}
                return original;
            }
            if (ClientPrefs.useGpuCache()) uploadToGPU(bitmap);
            var full = FlxGraphic.fromBitmapData(bitmap, false, path);
            full.persist = true;
            currentTrackedAssets.set(path, full);
            imageSources.set(full.key, path);
            localTrackedAssets.set(path, true);
            return full;
        }

        var width = Std.int(Math.max(1, Math.round(sourceWidth * ratio)));
        var height = Std.int(Math.max(1, Math.round(sourceHeight * ratio)));
        var resized = new BitmapData(width, height, bitmap.transparent, 0x00000000);
        resized.draw(bitmap, new Matrix(width / sourceWidth, 0, 0, height / sourceHeight), null, null, null, true);
        var actualRatio = width / sourceWidth;
        if (ownsBitmap) try { bitmap.dispose(); } catch (e:Dynamic) {}
        if (ClientPrefs.useGpuCache()) uploadToGPU(resized);

        var graphic = FlxGraphic.fromBitmapData(resized, false, variantKey);
        graphic.persist = true;
        currentTrackedAssets.set(variantKey, graphic);
        imageSources.set(graphic.key, path);
        imageResizeRatios.set(graphic.key, actualRatio);
        localTrackedAssets.set(variantKey, true);
        if (original != null && original != graphic && currentTrackedAssets.get(path) == original && original.useCount <= 0)
            destroyGraphic(original);
        trace('[Paths] Fondo reducido ${sourceWidth}x${sourceHeight} -> ${width}x${height} (${Math.round(actualRatio * 100)}%): $path');
        return graphic;
    }

    public static inline function imageResizeRatio(graphic:FlxGraphic):Float
        return graphic != null && imageResizeRatios.exists(graphic.key) ? imageResizeRatios.get(graphic.key) : 1.0;

    /** True only for generated lower-resolution variants; lets their display path smooth the upscale. */
    public static inline function needsResizeSmoothing(graphic:FlxGraphic):Bool
        return imageResizeRatio(graphic) < 1.0;

    @:access(openfl.display.BitmapData)
    static function mirrorGraphic(source:FlxGraphic):FlxGraphic
    {
        if (source == null || source.width <= 1 || source.height <= 1) return null;
        var cacheKey = source.key + "::chimera_mirror_70";
        var cached = mirrorGraphics.get(cacheKey);
        if (cached != null && cached.bitmap != null && !cached.isDestroyed) return cached;

        var sourceBitmap:BitmapData = source.bitmap != null && source.bitmap.image != null ? source.bitmap : null;
        var ownsBitmap = false;
        var sourcePath = imageSources.get(source.key);
        if (sourceBitmap == null && sourcePath != null)
        {
            sourceBitmap = backgroundBitmap(sourcePath);
            ownsBitmap = sourceBitmap != null;
        }
        if (sourceBitmap == null) return null;

        var quality = chimera.backend.PerformanceManager.BORDER_MIRROR_SCALE;
        var width = Std.int(Math.max(1, Math.round(source.width * quality)));
        var height = Std.int(Math.max(1, Math.round(source.height * quality)));
        var resized = new BitmapData(width, height, sourceBitmap.transparent, 0x00000000);
        resized.draw(sourceBitmap, new Matrix(width / sourceBitmap.width, 0, 0, height / sourceBitmap.height), null, null, null, true);
        if (ownsBitmap) try { sourceBitmap.dispose(); } catch (e:Dynamic) {}
        if (ClientPrefs.useGpuCache()) uploadToGPU(resized);

        var graphic = FlxGraphic.fromBitmapData(resized, false, cacheKey);
        graphic.persist = false;
        mirrorGraphics.set(cacheKey, graphic);
        currentTrackedAssets.set(graphic.key, graphic);
        if (sourcePath != null) imageSources.set(graphic.key, sourcePath);
        return graphic;
    }

    public static function mirrorFrames(source:FlxFramesCollection):FlxFramesCollection
    {
        if (source == null || source.parent == null) return null;
        var cached = mirrorFramesCache.get(source);
        if (cached != null && cached.parent != null && cached.parent.bitmap != null && !cached.parent.isDestroyed) return cached;
        var graphic = mirrorGraphic(source.parent);
        if (graphic == null) return null;
        var ratio = chimera.backend.PerformanceManager.BORDER_MIRROR_SCALE;
        var result = new FlxAtlasFrames(graphic);
        try
        {
            for (frame in source.frames)
            {
                if (frame == null) continue;
                var rect = FlxRect.get(frame.frame.x * ratio, frame.frame.y * ratio, frame.frame.width * ratio, frame.frame.height * ratio);
                var sourceSize = FlxPoint.get(frame.sourceSize.x * ratio, frame.sourceSize.y * ratio);
                var offset = FlxPoint.get(frame.offset.x * ratio, frame.offset.y * ratio);
                if (frame.type == FlxFrameType.EMPTY)
                {
                    var emptySize = FlxRect.get(0, 0, sourceSize.x, sourceSize.y);
                    var empty = result.addEmptyFrame(emptySize);
                    empty.name = frame.name;
                    empty.offset.copyFrom(offset);
                    rect.put(); emptySize.put(); sourceSize.put(); offset.put();
                }
                else result.addAtlasFrame(rect, sourceSize, offset, frame.name, frame.angle, frame.flipX, frame.flipY, frame.duration);
            }
            mirrorFramesCache.set(source, result);
            return result;
        }
        catch (e:Dynamic)
        {
            result.destroy();
            trace('[Paths] No se pudieron reducir los frames del espejo: $e');
            return null;
        }
    }

    public static function image(key:String, ?library:String, ?modDir:String, maxDimension:Int = 0):FlxGraphic
    {
        // Caché de ruta resuelta, aciertos y fallos ("" = no existe): getImagePath prueba ~40 candidatos en disco.
        // Se vacía en clearStoredMemory (cada carga de canción).
        var imgArgsKey = _pathArgsKey(key, library, modDir);
        var cachedPath = imagePathCache.get(imgArgsKey);
        var path:String = null;
        if (cachedPath == null)
        {
            path = getImagePath(key, library, modDir);
            imagePathCache.set(imgArgsKey, path != null ? path : "");
        }
        else if (cachedPath == "") return getDefaultGraphic();
        else path = cachedPath;
        if (path == null)
        {
            trace('[Paths] Imagen no encontrada (usando gráfico invisible): "$key"' + (library != null ? ' library="$library"' : '') + (modDir != null ? ' modDir="$modDir"' : ''));
            // Clave con punto: probablemente el script pasó una expresión sin resolver (ej. 'boyfriend.imageFile')
            // en vez del resultado de getProperty; se avisa con un mensaje específico.
            if (key.indexOf(".") != -1)
            {
                var prefix = key.split(".")[0].toLowerCase();
                if (prefix == "boyfriend" || prefix == "dad" || prefix == "gf" || prefix == "bf")
                    trace('[Paths] ⚠ "$key" contiene un punto y empieza con un nombre de personaje conocido — es muy probable que un script del mod haya pasado esta EXPRESIÓN sin resolver (ej. debió llamar getProperty("$key") primero y usar el resultado real, en vez de pasar el string literal "$key" directo).');
            }
            return getDefaultGraphic();
        }
        if (maxDimension > 0)
        {
            var resized = imageWithMaxDimension(path, maxDimension);
            if (resized != null) return resized;
        }
        if (currentTrackedAssets.exists(path))
        {
            // FlxG.bitmap.clearUnused() destruye gráficos sin sacarlos de este mapa; devolver uno destruido deja
            // los atlas cacheados apuntando a frames muertos.
            var tracked = currentTrackedAssets.get(path);
            if (tracked != null && tracked.bitmap != null && !tracked.isDestroyed)
            {
                imageSources.set(tracked.key, path);
                return tracked;
            }
            currentTrackedAssets.remove(path);
        }
        #if sys
        try
        {
            if (FileSystem.exists(path))
            {
                var bitmap = StringTools.endsWith(path.toLowerCase(), ".astc") ? AstcDecoder.loadBitmap(path) : BitmapData.fromFile(path);
                // >= 1: los mods usan imágenes 1x1 transparentes para ocultar ratings/combos (patrón de Psych).
                if (bitmap != null && bitmap.width >= 1)
                {
                    if (ClientPrefs.useGpuCache()) uploadToGPU(bitmap);
                    var graphic = FlxGraphic.fromBitmapData(bitmap, false, path);
                    graphic.persist = true;
                    currentTrackedAssets.set(path, graphic);
                    imageSources.set(graphic.key, path);
                    localTrackedAssets.set(path, true);
                    return graphic;
                }
            }
        }
        catch (e:Dynamic) {}
        #end
        try
        {
            if (OpenFlAssets.exists(path, IMAGE))
            {
                var graphic = FlxG.bitmap.add(path);
                if (graphic != null)
                {
                    graphic.persist = true;
                    currentTrackedAssets.set(path, graphic);
                    imageSources.set(graphic.key, path);
                    localTrackedAssets.set(path, true);
                    return graphic;
                }
            }
        }
        catch (e:Dynamic) {}
        trace('[Paths] Imagen encontrada en ruta pero no pudo cargarse (usando gráfico invisible): "$path"');
        return getDefaultGraphic();
    }

    static function getImagePath(key:String, ?library:String, ?modDir:String):String
    {
        // .astc (ports móviles de V-Slice) se decodifica en software con AstcDecoder.
        var extensions = [".png", ".jpg", ".jpeg", ".gif", ".astc", ""];
        var candidates:Array<String> = [];
        var basePaths:Array<String> = [];

        if (library != null && library != "")
        {
            basePaths.push('$library/images/$key');
            basePaths.push('images/$library/$key');
        }
        basePaths.push('images/$key');
        // Los mods ponen el atlas de sus note types/eventos custom junto al script, no en images/.
        basePaths.push('custom_notetypes/$key');
        basePaths.push('custom_events/$key');
        basePaths.push('assets/images/$key');
        basePaths.push('assets/shared/images/$key');
        basePaths.push('shared/images/$key');
        basePaths.push('$key');
        basePaths.push('assets/$key');
        for (base in basePaths)
        {
            for (ext in extensions)
                candidates.push(base + ext);
        }

        #if sys
        // Mods V-Slice: sus NOTE_assets/noteSplashes (notestyle) no reemplazan las skins predeterminadas de Chimera.
        var skipMod = false;
        if (key == "NOTE_assets" || key == "noteSplashes" || key == "noteSplashes/noteSplashes")
        {
            try
            {
                var eng = ModContext.activeModDir;
                if (modDir != null && modDir.length > 0) eng = modDir;
                skipMod = eng != null && eng.length > 0 && Mods.getDetectedEngine(eng) == "vslice";
            }
            catch (e:Dynamic) {}
        }
        return _resolveCandidates(candidates, modDir, !skipMod, library);
        #else
        return _resolveCandidates(candidates, modDir, false, library);
        #end
    }

    public static function sound(key:String, ?library:String, ?modDir:String):Sound
    {
        var sndArgsKey = 'snd|' + _pathArgsKey(key, library, modDir);
        var cachedPath = imagePathCache.get(sndArgsKey);
        var path:String = null;
        if (cachedPath == null)
        {
            path = getSoundPath(key, library, modDir);
            imagePathCache.set(sndArgsKey, path != null ? path : "");
        }
        else if (cachedPath == "") return null; // "" = no encontrado en una búsqueda previa
        else path = cachedPath;
        if (path == null) {
            trace('[Paths] sound() - No se encontró la ruta para: $key');
            return null;
        }
        var cacheKey = path;
        if (currentTrackedSounds.exists(cacheKey)) return currentTrackedSounds.get(cacheKey);

        #if sys
        try {
            if (FileSystem.exists(path)) {
                var snd = AudioEQ.loadSound(path); // EQ propio (= Sound.fromFile si está apagado)
                if (snd != null) {
                    currentTrackedSounds.set(cacheKey, snd);
                    localTrackedAssets.set(cacheKey, true);
                    return snd;
                }
            }
        } catch (e:Dynamic) {
            trace('[Paths] Error al cargar desde archivo: $e');
        }
        #end

        try {
            if (OpenFlAssets.exists(path, SOUND)) {
                var snd = AudioEQ.prepareSound(OpenFlAssets.getSound(path));
                if (snd != null) {
                    currentTrackedSounds.set(cacheKey, snd);
                    localTrackedAssets.set(cacheKey, true);
                    return snd;
                }
            }
        } catch (e:Dynamic) {
            trace('[Paths] Error al cargar desde OpenFlAssets: $e');
        }
        return null;
    }



    static function getSoundPath(key:String, ?library:String, ?modDir:String):String
    {
        // Un mod que trae scrollMenu/confirmMenu/cancelMenu sigue reemplazando el sonido propio del motor.
        if (library != "songs")
        {
            var slash = key.lastIndexOf("/");
            var classic = ENGINE_SOUND_CLASSIC_NAMES.get(key.substr(slash + 1));
            if (classic != null)
            {
                var modded = _resolveModCandidates(_soundCandidates(key.substr(0, slash + 1) + classic, library), modDir);
                if (modded != null) return modded;
            }
        }
        var resolved = _resolveCandidates(_soundCandidates(key, library), modDir, true, library == "songs" ? null : library);
        // Los sonidos propios del motor usan otro nombre; los mods que piden el nombre clásico (y no traen el suyo) reciben el del motor.
        if (resolved == null && library != "songs")
        {
            var slash = key.lastIndexOf("/");
            var alias = legacySoundAlias(key.substr(slash + 1));
            if (alias != null) resolved = getSoundPath(key.substr(0, slash + 1) + alias, library, modDir);
        }
        return resolved;
    }

    static function _soundCandidates(key:String, ?library:String):Array<String>
    {
        var relative = key;
        if (library == "songs") relative = 'songs/$key';
        else if (library != null && library.length > 0) relative = '$library/sounds/$key';
        else if (!key.startsWith("songs/") && !key.startsWith("music/") && !key.startsWith("sounds/")) relative = 'sounds/$key';
        var full = '$relative.$SOUND_EXT';
        var candidates = [full];
        if (library != null && library != "songs" && library.length > 0) candidates.push('sounds/$key.$SOUND_EXT');
        // Compatibilidad con paquetes que omiten songs/ en la raíz del audio.
        if (full.startsWith("songs/")) candidates.push(full.substr(6));
        return candidates;
    }

    static final LEGACY_SOUND_ALIASES:Map<String, String> = [
        "scrollMenu" => "chimeraScroll",
        "confirmMenu" => "chimeraConfirm",
        "cancelMenu" => "chimeraCancel"
    ];
    static final ENGINE_SOUND_CLASSIC_NAMES:Map<String, String> = [
        "chimeraScroll" => "scrollMenu",
        "chimeraConfirm" => "confirmMenu",
        "chimeraCancel" => "cancelMenu"
    ];

    /** Nombre propio del motor para un sonido pedido con su nombre clásico; null si no tiene alias. */
    public static function legacySoundAlias(name:String):Null<String>
        return LEGACY_SOUND_ALIASES.get(name);

    public static function soundRandom(key:String, min:Int, max:Int, ?library:String):Sound
    {
        return sound(key + FlxG.random.int(min, max), library);
    }

    public static function music(key:String, ?library:String):Sound
    {
        var musicKey = key;
        if (!key.startsWith("music/")) {
            musicKey = 'music/$key';
        }
        return sound(musicKey, library);
    }

    /** Base de audio; las canciones Codename guardan el audio en songs/<Canción>/song/. */
    static function _songAudioBase(song:String, file:String, ?modDir:String):String
    {
        var fmt = formatToSongPath(song);
        var base = 'songs/$fmt/$file';
        var cn = chimera.backend.Song.codenameSongRel(fmt, modDir);
        if (cn == null) return base;
        if (getSoundPath(base, null, modDir) != null) return base;
        return cn + 'song/$file';
    }

    public static function inst(song:String, ?postfix:String = null, ?modDir:String):String
    {
        if (song == null) return null;
        var base = _songAudioBase(song, "Inst", modDir);
        if (postfix != null && postfix.length > 0)
        {
            var withPostfix = base + '-$postfix';
            if (getSoundPath(withPostfix, null, modDir) != null) return withPostfix;
        }
        return base;
    }

    public static function voices(song:String, ?postfix:String = null, ?modDir:String, ?variation:String = null):String
    {
        if (song == null) return null;
        var base = _songAudioBase(song, "Voices", modDir);
        var varSuffix = (variation != null && variation.length > 0) ? '-$variation' : '';

        if (postfix != null)
        {
            if (varSuffix.length > 0)
            {
                var withBoth = base + '-$postfix' + varSuffix;
                if (getSoundPath(withBoth, null, modDir) != null) return withBoth;
            }
            var withPostfix = base + '-$postfix';
            if (getSoundPath(withPostfix, null, modDir) != null) return withPostfix;
        }

        if (varSuffix.length > 0)
        {
            var withVar = base + varSuffix;
            if (getSoundPath(withVar, null, modDir) != null) return withVar;
        }

        if (getSoundPath(base, null, modDir) != null) return base;

        // Voces separadas por lado (Voices-Player, Voices-bf...): se devuelve la del jugador;
        // la del oponente se resuelve con voicesOpponent().
        for (suffix in ["-Player", "-player", "-Voices", "-bf", "-BF"])
        {
            if (varSuffix.length > 0)
            {
                var candidateWithVar = base + suffix + varSuffix;
                if (getSoundPath(candidateWithVar, null, modDir) != null) return candidateWithVar;
            }
            var candidate = base + suffix;
            if (getSoundPath(candidate, null, modDir) != null) return candidate;
        }

        return null;
    }

    /**
     * Voces del oponente cuando el mod las separa por personaje (Voices-Opponent.ogg, Voices-dad.ogg).
     * Devuelve null si solo hay un Voices.ogg único.
     */
    public static function voicesOpponent(song:String, ?modDir:String, ?variation:String = null):String
    {
        if (song == null) return null;
        var base = _songAudioBase(song, "Voices", modDir);
        var varSuffix = (variation != null && variation.length > 0) ? '-$variation' : '';
        for (suffix in ["-Opponent", "-opponent", "-dad", "-Dad"])
        {
            if (varSuffix.length > 0)
            {
                var candidateWithVar = base + suffix + varSuffix;
                if (getSoundPath(candidateWithVar, null, modDir) != null) return candidateWithVar;
            }
            var candidate = base + suffix;
            if (getSoundPath(candidate, null, modDir) != null) return candidate;
        }
        return null;
    }

    // Psych 1.0 Paths.getTextureAtlas(key): devuelve un marcador; el atlas se carga al asignarlo a .frames
    // de un FlxAnimate (CustomInterp).
    public static function getTextureAtlas(key:String, ?library:String):Dynamic
        return new chimera.scripts.PsychShims.PsychAtlasToken(key);

    public static function modFolders(key:String):String
        return modFolderPath(key);

    static function scaleSparrowXml(xmlContent:String, ratio:Float):String
    {
        if (xmlContent == null || ratio >= 1) return xmlContent;
        try
        {
            var xml = Xml.parse(xmlContent);
            var root = xml.firstElement();
            if (root == null) return xmlContent;
            for (subTexture in root.elementsNamed("SubTexture"))
                for (field in ["x", "y", "width", "height", "frameX", "frameY", "frameWidth", "frameHeight"])
                {
                    var value = subTexture.get(field);
                    if (value == null) continue;
                    var number = Std.parseFloat(value);
                    if (!Math.isNaN(number)) subTexture.set(field, Std.string(Math.round(number * ratio)));
                }
            return xml.toString();
        }
        catch (e:Dynamic) { trace('[Paths] No se pudo adaptar el XML del atlas a textura reducida: $e'); return xmlContent; }
    }

    public static function getSparrowAtlas(key:String, ?library:String, ?modDir:String, maxDimension:Int = 0):FlxAtlasFrames
    {
        var argsKey = _pathArgsKey(key, library, modDir) + (maxDimension > 0 ? '|bg=' + maxDimension : '');
        var byArgs = sparrowArgsCache.get(argsKey);
        if (byArgs != null && byArgs.parent != null && byArgs.parent.bitmap != null) return byArgs;

        var graphic = image(key, library, modDir, maxDimension);
        if (graphic == null || graphic == getDefaultGraphic()) return null;
        var xmlPath = getXMLPath(key, library, modDir);
        if (xmlPath == null) return holdStrips.exists(key) ? buildHoldStrip(key, graphic, argsKey) : null;

        var cacheKey = 'sparrow:$xmlPath|bg=$maxDimension';
        // Solo vale si el atlas cacheado pertenece al gráfico actual: clearUnusedMemory puede haber destruido
        // el anterior y image() recargado uno nuevo.
        if (atlasFramesCache.exists(cacheKey))
        {
            var cachedFrames = atlasFramesCache.get(cacheKey);
            if (cachedFrames != null && cachedFrames.parent == graphic)
            {
                sparrowArgsCache.set(argsKey, cachedFrames);
                return cachedFrames;
            }
            atlasFramesCache.remove(cacheKey);
        }

        var xmlContent = getTextFromFile(xmlPath, true);
        if (xmlContent == null) return null;
        var frames = FlxAtlasFrames.fromSparrow(graphic, scaleSparrowXml(xmlContent, imageResizeRatio(graphic)));
        atlasFramesCache.set(cacheKey, frames);
        if (frames != null) sparrowArgsCache.set(argsKey, frames);
        return frames;
    }

    static var holdStrips:Map<String, Bool> = new Map();
    public static function registerHoldStrip(key:String, isPixel:Bool):Void holdStrips.set(key, isPixel);

    /**
     * Tira de sostenidas V-Slice de 8 columnas: 2d = pieza, 2d+1 = final de la dirección d (recorte inferior 0.9
     * salvo pixel). Arma un atlas con los nombres de NOTE_assets ("purple hold piece0000"...).
     */
    static function buildHoldStrip(key:String, graphic:FlxGraphic, argsKey:String):FlxAtlasFrames
    {
        var cacheKey = 'holdstrip:$key';
        var cached = atlasFramesCache.get(cacheKey);
        if (cached != null && cached.parent == graphic) { sparrowArgsCache.set(argsKey, cached); return cached; }
        var atlas = new FlxAtlasFrames(graphic);
        var cw:Float = graphic.width / 8;
        var h:Float = graphic.height;
        var endH:Float = holdStrips.get(key) ? h : Math.max(1, Math.floor(h * 0.9));
        var colors = ["purple", "blue", "green", "red"];
        for (d in 0...4)
        {
            flxanimate.frames.FlxAnimateFrames.sliceFrame(colors[d] + " hold piece0000", false, flixel.math.FlxRect.get(Math.floor(cw * 2 * d), 0, Math.floor(cw), h), atlas);
            flxanimate.frames.FlxAnimateFrames.sliceFrame(colors[d] + " hold end0000", false, flixel.math.FlxRect.get(Math.floor(cw * (2 * d + 1)), 0, Math.floor(cw), endH), atlas);
        }
        atlasFramesCache.set(cacheKey, atlas);
        sparrowArgsCache.set(argsKey, atlas);
        trace('[Paths] Tira de sostenidas V-Slice "$key" -> atlas sintético (${Math.floor(cw)}x$h por columna)');
        return atlas;
    }

    public static function getPackerAtlas(key:String, ?library:String, ?modDir:String):FlxAtlasFrames
    {
        var graphic = image(key, library, modDir);
        if (graphic == null || graphic == getDefaultGraphic()) return null;
        var txtPath = getTxtPath(key, library, modDir);
        if (txtPath == null) return null;

        var cacheKey = 'packer:$txtPath';
        if (atlasFramesCache.exists(cacheKey))
        {
            var cachedPacker = atlasFramesCache.get(cacheKey);
            if (cachedPacker != null && cachedPacker.parent == graphic) return cachedPacker;
            atlasFramesCache.remove(cacheKey);
        }

        var txtContent = getTextFromFile(txtPath, true);
        if (txtContent == null) return null;
        var frames = FlxAtlasFrames.fromSpriteSheetPacker(graphic, txtContent);
        atlasFramesCache.set(cacheKey, frames);
        return frames;
    }

    public static function getTexturePackerAtlas(key:String, ?library:String):FlxAtlasFrames
    {
        var graphic = image(key, library);
        if (graphic == null || graphic == getDefaultGraphic()) return null;
        var jsonPath = getJsonPath(key, library);
        if (jsonPath == null) return null;
        var jsonContent = getTextFromFile(jsonPath, true);
        if (jsonContent == null) return null;
        return FlxAtlasFrames.fromTexturePackerJson(graphic, jsonContent);
    }

    public static function getMultiAtlas(keys:Array<String>, ?library:String):FlxAtlasFrames
    {
        if (keys.length == 0) return null;
        var parent = getSparrowAtlas(keys[0], library);
        if (parent == null) parent = getPackerAtlas(keys[0], library);
        if (parent == null) parent = getTexturePackerAtlas(keys[0], library);
        if (parent == null) return null;
        if (keys.length > 1)
        {
            var combined = new FlxAtlasFrames(parent.parent);
            combined.addAtlas(parent, true);
            for (i in 1...keys.length)
            {
                var extra = getSparrowAtlas(keys[i], library);
                if (extra == null) extra = getPackerAtlas(keys[i], library);
                if (extra == null) extra = getTexturePackerAtlas(keys[i], library);
                if (extra != null) combined.addAtlas(extra, true);
            }
            return combined;
        }
        return parent;
    }

    static function getXMLPath(key:String, ?library:String, ?modDir:String):String
    {
        var candidates:Array<String> = [];
        var basePaths:Array<String> = [];

        if (library != null && library != "")
        {
            basePaths.push('$library/images/$key.xml');
            basePaths.push('images/$library/$key.xml');
        }
        basePaths.push('images/$key.xml');
        // El .xml del atlas de un note type/evento custom vive junto a su script, no en images/.
        basePaths.push('custom_notetypes/$key.xml');
        basePaths.push('custom_events/$key.xml');
        basePaths.push('assets/images/$key.xml');
        basePaths.push('assets/shared/images/$key.xml');
        basePaths.push('shared/images/$key.xml');
        basePaths.push('$key.xml');
        basePaths.push('assets/$key.xml');
        for (rel in basePaths)
            candidates.push(rel);
        #if sys
        // Mismo criterio que getImagePath: xml ajeno del mod V-Slice + png base = textura corrupta.
        var skipModXml = false;
        if (key == "NOTE_assets" || key == "noteSplashes" || key == "noteSplashes/noteSplashes")
        {
            try
            {
                var eng = ModContext.activeModDir;
                if (modDir != null && modDir.length > 0) eng = modDir;
                skipModXml = eng != null && eng.length > 0 && Mods.getDetectedEngine(eng) == "vslice";
            }
            catch (e:Dynamic) {}
        }
        return _resolveCandidates(candidates, modDir, !skipModXml, library);
        #else
        return _resolveCandidates(candidates, modDir, false, library);
        #end
    }

    static function getTxtPath(key:String, ?library:String, ?modDir:String):String
    {
        var candidates:Array<String> = [];
        var basePaths:Array<String> = [];

        if (library != null && library != "")
        {
            basePaths.push('$library/images/$key.txt');
            basePaths.push('images/$library/$key.txt');
        }
        basePaths.push('images/$key.txt');
        basePaths.push('assets/images/$key.txt');
        basePaths.push('assets/shared/images/$key.txt');
        basePaths.push('shared/images/$key.txt');
        basePaths.push('$key.txt');
        basePaths.push('assets/$key.txt');
        for (rel in basePaths)
            candidates.push(rel);
        return _resolveCandidates(candidates, modDir, true, library);
    }

    static function getJsonPath(key:String, ?library:String):String
    {
        var candidates:Array<String> = [];
        var basePaths:Array<String> = [];

        if (library != null && library != "")
        {
            basePaths.push('$library/images/$key.json');
            basePaths.push('images/$library/$key.json');
        }
        basePaths.push('images/$key.json');
        basePaths.push('assets/images/$key.json');
        basePaths.push('assets/shared/images/$key.json');
        basePaths.push('shared/images/$key.json');
        basePaths.push('$key.json');
        basePaths.push('assets/$key.json');
        for (rel in basePaths)
            candidates.push(rel);
        return _resolveCandidates(candidates, null, true, library);
    }

    public static function font(key:String):String
    {
        var candidates = [
            'fonts/$key',
            'assets/fonts/$key',
            'assets/shared/fonts/$key',
            'shared/fonts/$key',
            '$key'
        ];
        return _resolveCandidates(candidates, null);
    }

    public static function video(key:String):String
    {
        return _resolveCandidates(['videos/$key.$VIDEO_EXT']);
    }

    public static function getTextFromFile(key:String, ?ignoreMods:Bool = false):String
    {
        try
        {
            var found = _resolveCandidates([key], null, !ignoreMods);
            if (found == null) return null;
            #if sys
            if (_diskExists(found)) return File.getContent(found);
            #end
            if (OpenFlAssets.exists(found, TEXT)) return Assets.getText(found);
        }
        catch (e:Dynamic) {}
        return null;
    }

    public static function loadJSON(key:String, ?library:String):Dynamic
    {
        var cacheKey = _pathArgsKey(key, library, null);
        if (cachedJSON.exists(cacheKey)) return cachedJSON.get(cacheKey);

        var candidates = ['data/$key.json', '$key.json'];
        if (library != null && library.length > 0 && library != "preload" && library != "default")
            candidates = ['$library/data/$key.json', '$library/$key.json'].concat(candidates);
        var path = _resolveCandidates(candidates, null, true, library);
        if (path == null) return null;

        var content = getTextFromFile(path, true);
        if (content == null || content.trim().length == 0) return null;
        try
        {
            var parsed = Json.parse(content);
            if (parsed == null) return null;
            cachedJSON.set(cacheKey, parsed);
            return parsed;
        }
        catch (e:Dynamic) { return null; }
    }

    public static function preloadJSONsFromFolder(folder:String, ?library:String):Void
    {
        var basePath = 'data/$folder/';
        #if sys
        var modPath = resolveModPath(basePath);
        if (modPath != null && FileSystem.exists(modPath) && FileSystem.isDirectory(modPath))
        {
            var files = FileSystem.readDirectory(modPath);
            for (file in files)
            {
                if (file.endsWith(".json"))
                {
                    var name = file.substr(0, file.length - 5);
                    loadJSON('$folder/$name', library);
                }
            }
        }
        #end
        var vanillaPath = getRootOrAssetsPath(basePath);
        if (vanillaPath != null && FileSystem.exists(vanillaPath) && FileSystem.isDirectory(vanillaPath))
        {
            var files = FileSystem.readDirectory(vanillaPath);
            for (file in files)
            {
                if (file.endsWith(".json"))
                {
                    var name = file.substr(0, file.length - 5);
                    loadJSON('$folder/$name', library);
                }
            }
        }
    }

    static var pendingMenuGraphics:Array<FlxGraphic> = [];
    static var menuReleaseActive:Bool = false;

    /** Se ejecuta después de destruir PlayState; libera texturas persistentes en lotes sin forzar el GC. */
    public static function scheduleMenuGraphicRelease():Void
    {
        pendingMenuGraphics = [];
        for (key in currentTrackedAssets.keys())
        {
            var graphic = currentTrackedAssets.get(key);
            if (graphic != null && graphic != defaultGraphic && graphic.useCount <= 0 && !_isDumpExcluded(key))
                pendingMenuGraphics.push(graphic);
        }
        if (pendingMenuGraphics.length == 0 || menuReleaseActive) return;
        menuReleaseActive = true;
        FlxG.signals.postUpdate.add(releaseMenuGraphicsStep);
    }

    static function releaseMenuGraphicsStep():Void
    {
        // LoadingState puede estar precargando un atlas sin sprites todavía: su limpieza conserva la propiedad de esos recursos.
        if (Std.isOfType(FlxG.state, chimera.states.LoadingState) || Std.isOfType(FlxG.state, chimera.states.PlayState))
            pendingMenuGraphics = [];
        var start = haxe.Timer.stamp();
        var count = 0;
        while (pendingMenuGraphics.length > 0 && count < 4 && haxe.Timer.stamp() - start < 0.0015)
        {
            var graphic = pendingMenuGraphics.pop();
            // El nuevo menú puede haber reutilizado la imagen desde que se encoló.
            if (graphic != null && graphic.useCount <= 0) destroyGraphic(graphic);
            count++;
        }
        if (pendingMenuGraphics.length > 0) return;
        FlxG.signals.postUpdate.remove(releaseMenuGraphicsStep);
        menuReleaseActive = false;
        for (key in [for (key in atlasFramesCache.keys()) key])
        {
            var frames = atlasFramesCache.get(key);
            if (frames == null || frames.parent == null || frames.parent.isDestroyed) atlasFramesCache.remove(key);
        }
        for (key in [for (key in sparrowArgsCache.keys()) key])
        {
            var frames = sparrowArgsCache.get(key);
            if (frames == null || frames.parent == null || frames.parent.isDestroyed) sparrowArgsCache.remove(key);
        }
        for (frames in [for (frames in mirrorFramesCache.keys()) frames])
        {
            var reduced = mirrorFramesCache.get(frames);
            if (frames.parent == null || frames.parent.isDestroyed || reduced == null || reduced.parent == null || reduced.parent.isDestroyed)
                mirrorFramesCache.remove(frames);
        }
    }

    public static function clearUnusedMemory():Void
    {
        // Limpia también con gpuCaching (como Psych). Solo destruye gráficos que ningún sprite vivo usa
        // (useCount <= 0) para no romper transiciones/UI creadas en el menú.
        for (key in currentTrackedAssets.keys())
        {
            if (localTrackedAssets.exists(key) || _isDumpExcluded(key)) continue;
            var g = currentTrackedAssets.get(key);
            if (g == null) { currentTrackedAssets.remove(key); continue; }
            if (g.useCount <= 0) destroyGraphic(g);
        }
        #if cpp
        cpp.vm.Gc.run(true);
        #end
    }

    public static function freeGraphicsFromMemory():Void
    {
        var protectedGfx:Array<FlxGraphic> = [];
        function checkForGraphics(spr:Dynamic)
        {
            try
            {
                var grp:Array<Dynamic> = Reflect.getProperty(spr, 'members');
                if (grp != null)
                {
                    for (member in grp)
                        checkForGraphics(member);
                    return;
                }
            }
            catch (e:Dynamic) {}
            try
            {
                var gfx:FlxGraphic = Reflect.getProperty(spr, 'graphic');
                if (gfx != null)
                    protectedGfx.push(gfx);
            }
            catch (e:Dynamic) {}
        }

        if (FlxG.state != null)
        {
            for (member in FlxG.state.members)
                checkForGraphics(member);
            if (FlxG.state.subState != null)
                for (member in FlxG.state.subState.members)
                    checkForGraphics(member);
        }

        for (key in currentTrackedAssets.keys())
        {
            if (!_isDumpExcluded(key))
            {
                var graphic = currentTrackedAssets.get(key);
                if (!protectedGfx.contains(graphic))
                    destroyGraphic(graphic);
            }
        }
    }

    static function destroyGraphic(graphic:FlxGraphic):Void
    {
        FlxG.bitmap.remove(graphic);
        currentTrackedAssets.remove(graphic.key);
        mirrorGraphics.remove(graphic.key);
        imageSources.remove(graphic.key);
        imageResizeRatios.remove(graphic.key);
    }

    public static function returnGraphic(key:String, ?library:String):FlxGraphic { return image(key, library); }
    public static function json(key:String, ?library:String):String { return getPath('data/$key.json', library); }

    public static function invalidateSoundCache():Void
    {
        currentTrackedSounds = new Map();
        CacheManager.invalidateSounds();
    }

    public static function clearStoredMemory(cleanUnused:Bool = false):Void
    {
        imagePathCache = new Map();
        modRootsCache = new Map();
        sparrowArgsCache = new Map();
        cachedJSON = new Map();
        for (key in currentTrackedSounds.keys())
        {
            if (!localTrackedAssets.exists(key) && !_isDumpExcluded(key))
            {
                var snd = currentTrackedSounds.get(key);
                if (snd != null) snd.close();
                currentTrackedSounds.remove(key);
            }
        }
        for (key in currentTrackedAssets.keys())
        {
            if (cleanUnused && !localTrackedAssets.exists(key) && !_isDumpExcluded(key))
            {
                destroyGraphic(currentTrackedAssets.get(key));
            }
        }
        localTrackedAssets = new Map();
        if (cleanUnused)
        {
            atlasFramesCache = new Map();
            sparrowArgsCache = new Map();
            mirrorFramesCache = new haxe.ds.ObjectMap();
        }
        #if cpp
        cpp.vm.Gc.run(true);
        cpp.vm.Gc.compact();
        #end
    }

    public static function shader(key:String):String
    {
        return _resolveCandidates(['shaders/$key', 'shared/shaders/$key', key]);
    }

    public static function scriptPath(name:String, ?ext:String = "hx"):String
    {
        var song = formatToSongPath(name);
        return _resolveCandidates([
            'scripts/$name.$ext', '$name.$ext',
            'events/$name.$ext', 'notetypes/$name.$ext',
            'custom_events/$name.$ext', 'custom_notetypes/$name.$ext',
            'songs/$song/$song.$ext'
        ]);
    }

    public static function scriptContent(name:String, ?ext:String = "hx"):String
    {
        var path = scriptPath(name, ext);
        if (path == null) return null;
        return getTextFromFile(path, true);
    }
}
