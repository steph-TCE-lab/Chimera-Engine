package chimera.backend;

import flixel.graphics.frames.FlxAtlasFrames;
import flixel.graphics.FlxGraphic;
import flixel.FlxG;
import openfl.display.BitmapData;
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
    // CRÍTICO: caché real de atlas de sprites (FlxAtlasFrames) —
    // pedido explícito del usuario ("mejorar reutilización de imágenes
    // como las gotas"). Confirmado que getSparrowAtlas/getPackerAtlas
    // reales SIEMPRE releían el XML/TXT del disco Y reconstruían el
    // objeto FlxAtlasFrames desde cero en cada llamada real, pese a que
    // la IMAGEN ya estaba cacheada por separado — trabajo genuinamente
    // redundante, confirmado con evidencia real de esta sesión (45+
    // llamadas repetidas a makeAnimatedLuaSprite para el mismo atlas
    // real, ej. echoSlash de SwordRiv.lua). Clave real: path completo
    // + xmlPath, para invalidar correctamente si cualquiera cambia.
    static var atlasFramesCache:Map<String, FlxAtlasFrames> = new Map();
    static var sparrowArgsCache:Map<String, FlxAtlasFrames> = new Map();
    static var imagePathCache:Map<String, String> = new Map();

    // La resolución depende también de si se está en gameplay (resolveModPath prioriza el mod activo ahí).
    static function _pathArgsKey(key:String, library:String, modDir:String):String
    {
        var inGameplay:Bool = (FlxG.state != null) && (Std.isOfType(FlxG.state, chimera.states.PlayState) || Std.isOfType(FlxG.state, chimera.states.LoadingState));
        return key + '|' + library + '|' + modDir + '|' + ModContext.activeModDir + '|' + (inGameplay ? 1 : 0);
    }
    static var currentTrackedSounds:Map<String, Sound> = new Map();
    static var localTrackedAssets:Array<String> = [];
    static var dumpExclusions:Array<String> = [
        "assets/shared/music/freakyMenu.ogg",
        "assets/shared/music/breakfast.ogg",
        "music/freakyMenu.ogg",
        "music/breakfast.ogg",
        // Ronda 129: ruta real que devuelve getSoundPath para los assets base (candidato 'assets/$fullPath').
        "assets/music/freakyMenu.ogg",
        "assets/music/breakfast.ogg"
    ];

    /** Ronda 129: excluidos + overrides de mods (mods/<mod>/music/freakyMenu.ogg, etc.). */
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
            // Antes era magenta sólido (0xFFFF00FF) — útil para detectar
            // rápido qué sprite tiene un asset faltante durante desarrollo,
            // pero con mods grandes (100+ assets, muchos específicos de
            // otras canciones del mismo pack) esto saturaba la pantalla de
            // cuadros violetas superpuestos, tapando todo lo demás.
            // Ahora es transparente: el sprite sigue existiendo (su
            // posición/escala/lógica no cambian), pero simplemente no se
            // ve — el trace de diagnóstico en Paths.image()/getImagePath
            // sigue avisando en consola qué imagen faltó, sin ensuciar el
            // juego visualmente.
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

    public static function modFolderPath(key:String, ?modDir:String):String {
        if (modDir != null && modDir.length > 0) {
            var p = _inModOrLayers(modDir, key);
            if (p != null) return p;
        }
        var f = resolveModPath(key);
        return f != null ? f : mods(key);
    }

    /** Ronda 87: ruta dentro del mod o de sus librerías content/<pack> (Codename). */
    static function _inModOrLayers(mod:String, relativePath:String):Null<String>
    {
        #if sys
        var p = mods('$mod/$relativePath');
        if (FileSystem.exists(p)) return p;
        for (l in Mods.getContentLayers(mod))
        {
            var lp = mods('$l/$relativePath');
            if (FileSystem.exists(lp)) return lp;
        }
        #end
        return null;
    }

    static function resolveModPath(relativePath:String, ?modDir:String):Null<String>
    {
        #if sys
        if (modDir != null && modDir.length > 0)
        {
            var path = _inModOrLayers(modDir, relativePath);
            if (path != null) return path;
        }
        
        // Ronda 45: pedido del usuario -- los mods son únicos y separados, nunca vienen juntos.
        // Con un mod activo (gameplay de ese mod) SOLO se busca en: ese mod, los mods con
        // "runsGlobally": true, la raíz mods/ y las carpetas custom del motor. Antes se caía a
        // Mods.currentModDirectory (= el PRIMER mod de la lista, no el activo) y luego a TODOS
        // los mods instalados: imágenes/sonidos/scripts de otro mod con el mismo nombre se
        // mezclaban. Si no existe en ningún lado, Paths.image devuelve el gráfico invisible y
        // el resto de los loaders su fallback normal (base del motor o null).
        // Solo durante carga/gameplay (LoadingState/PlayState): ModContext.activeModDir queda fijado
        // también al volver a menús, donde se necesita ver assets de todos los mods (freeplay, etc.).
        var activeMod = ModContext.activeModDir;
        var inGameplay:Bool = (FlxG.state != null) && (Std.isOfType(FlxG.state, chimera.states.PlayState) || Std.isOfType(FlxG.state, chimera.states.LoadingState));
        if (inGameplay && activeMod != null && activeMod.length > 0)
        {
            var ap = _inModOrLayers(activeMod, relativePath);
            if (ap != null) return ap;
            for (gm in Mods.getRunsGloballyMods())
            {
                if (gm == activeMod) continue;
                var gp = mods('$gm/$relativePath');
                if (FileSystem.exists(gp)) return gp;
            }
            var rootPath = mods(relativePath);
            if (FileSystem.exists(rootPath)) return rootPath;
            return _customAssetPath(relativePath);
        }

        var currentMod = Mods.currentModDirectory;
        if (currentMod != null && currentMod.length > 0)
        {
            var path = _inModOrLayers(currentMod, relativePath);
            if (path != null) return path;
        }
        
        var globalMods = Mods.getGlobalMods();
        if (globalMods == null || globalMods.length == 0) {
            globalMods = Mods.getModsList();
        }
        if (globalMods != null && globalMods.length > 0)
        {
            for (mod in globalMods)
            {
                if (mod == currentMod) continue;
                var path = _inModOrLayers(mod, relativePath);
                if (path != null) return path;
            }
        }
        
        var legacyPath = mods(relativePath);
        if (FileSystem.exists(legacyPath)) return legacyPath;

        var customPath = _customAssetPath(relativePath);
        if (customPath != null) return customPath;
        #end
        return null;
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
        try
        {
            if (library != null && library != "preload" && library != "default")
            {
                var libPath = '$library:assets/$library/$file';
                if (OpenFlAssets.exists(libPath)) return libPath;
                var rootLibPath = '$library/$file';
                if (FileSystem.exists(rootLibPath)) return rootLibPath;
            }
            if (currentLevel != null)
            {
                var levelRoot = '$currentLevel/$file';
                var found = getRootOrAssetsPath(levelRoot);
                if (found != null) return found;
            }
            var sharedRoot = 'shared/$file';
            var foundShared = getRootOrAssetsPath(sharedRoot);
            if (foundShared != null) return foundShared;
        }
        catch (e:Dynamic) {}
        return 'assets/$file';
    }

    static function getPath(file:String, library:Null<String>):Null<String>
    {
        try
        {
            #if sys
            var modPath = resolveModPath(file);
            if (modPath != null) return modPath;
            #end
            return getVanillaPath(file, library);
        }
        catch(e:Dynamic) { return null; }
    }

    public static function exists(path:String, ?modDir:String):Bool
    {
        try
        {
            #if sys
            var modPath = resolveModPath(path, modDir);
            if (modPath != null && FileSystem.exists(modPath)) return true;
            #end
            var vanilla = getRootOrAssetsPath(path);
            return vanilla != null && FileSystem.exists(vanilla);
        }
        catch (e:Dynamic) { return false; }
    }

    /**
     * Ronda 54: "GPU Caching" de Psych 0.7.3 (Paths.cacheBitmap, cacheOnGPU): sube la textura a
     * la GPU y libera la copia de píxeles en RAM. Solo con ClientPrefs.gpuCaching (opción "GPU
     * Cache"). Limitación igual a Psych: el bitmap deja de ser legible en CPU (getPixel/
     * getPixelColor sobre esa imagen devuelve 0).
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

    public static function image(key:String, ?library:String, ?modDir:String):FlxGraphic
    {
        // Ronda 54: caché de resolución de ruta, aciertos Y fallos ("" = no existe). getImagePath
        // prueba 40 candidatos x resolveModPath (varios FileSystem.exists). Caso real rejVIP:
        // ManiaCat.lua pide ~8 imágenes inexistentes POR FRAME -> 72ms/frame solo en disco + traces.
        // Se vacía en clearStoredMemory (cada carga de canción).
        var imgArgsKey = _pathArgsKey(key, library, modDir);
        var cachedPath = imagePathCache.get(imgArgsKey);
        var path:String = null;
        if (cachedPath == null)
        {
            path = getImagePath(key, library, modDir);
            imagePathCache.set(imgArgsKey, path != null ? path : "");
        }
        else if (cachedPath == "") return getDefaultGraphic(); // ya reportada como no encontrada
        else path = cachedPath;
        if (path == null)
        {
            trace('[Paths] Imagen no encontrada (usando gráfico invisible): "$key"' + (library != null ? ' library="$library"' : '') + (modDir != null ? ' modDir="$modDir"' : ''));
            // CRÍTICO: detección real de un patrón de bug muy común en
            // scripts de mods (confirmado real hace sesiones con
            // 'boyfriend.animation.frameName') — si el "nombre de
            // imagen" pedido contiene un punto Y empieza con un nombre
            // real de personaje/objeto conocido, es casi seguro que el
            // script pasó una EXPRESIÓN sin resolver (ej.
            // 'boyfriend.imageFile') en vez de resolverla primero con
            // getProperty('boyfriend.imageFile') y pasar el resultado
            // real. Esto no es un bug de nuestro motor — es del propio
            // script del mod — pero el mensaje ayuda a diagnosticarlo
            // rápido en vez de verlo como "imagen no encontrada" genérico.
            if (key.indexOf(".") != -1)
            {
                var prefix = key.split(".")[0].toLowerCase();
                if (prefix == "boyfriend" || prefix == "dad" || prefix == "gf" || prefix == "bf")
                    trace('[Paths] ⚠ "$key" contiene un punto y empieza con un nombre de personaje conocido — es muy probable que un script del mod haya pasado esta EXPRESIÓN sin resolver (ej. debió llamar getProperty("$key") primero y usar el resultado real, en vez de pasar el string literal "$key" directo).');
            }
            return getDefaultGraphic();
        }
        if (currentTrackedAssets.exists(path))
        {
            // Ronda 110: FlxG.bitmap.clearUnused() (fin de PlayState/menús) destruye gráficos sin sacarlos de este mapa.
            // Devolver uno destruido hacía que los atlas cacheados apuntaran a frames muertos: splashes de Psych rotos
            // al volver a jugar ("Attempting to use frames that belong to a destroyed graphic").
            var tracked = currentTrackedAssets.get(path);
            if (tracked != null && tracked.bitmap != null && !tracked.isDestroyed) return tracked;
            currentTrackedAssets.remove(path);
        }
        #if sys
        try
        {
            if (FileSystem.exists(path))
            {
                var bitmap = StringTools.endsWith(path.toLowerCase(), ".astc") ? AstcDecoder.loadBitmap(path) : BitmapData.fromFile(path);
                // Ronda 45: >= 1 (antes > 1): las imágenes 1x1 transparentes que los mods usan para
                // OCULTAR ratings/combos (patrón documentado de Psych) se descartaban y se mostraba
                // el placeholder en su lugar.
                if (bitmap != null && bitmap.width >= 1)
                {
                    if (ClientPrefs.gpuCaching) uploadToGPU(bitmap);
                    var graphic = FlxGraphic.fromBitmapData(bitmap, false, path);
                    graphic.persist = true;
                    currentTrackedAssets.set(path, graphic);
                    localTrackedAssets.push(path);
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
                    localTrackedAssets.push(path);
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
        // Ronda 119: .astc (ports móviles de V-Slice) se decodifica en software con AstcDecoder.
        var extensions = [".png", ".jpg", ".jpeg", ".gif", ".astc", ""];
        var candidates:Array<String> = [];
        var basePaths:Array<String> = [];

        if (library != null && library != "")
        {
            basePaths.push('$library/images/$key');
            basePaths.push('images/$library/$key');
        }
        basePaths.push('images/$key');
        // CRÍTICO: gap real confirmado — mods reales colocan el atlas de
        // sus note types/eventos custom junto al script correspondiente
        // (ej. mods/<mod>/custom_notetypes/SwordRiv.png junto a
        // SwordRiv.hx), no en images/. Sin esta ruta, reloadWithCustomTexture
        // (Note.hx) nunca encontraba el atlas real de notas custom,
        // dejándolas sin sprite visible pese a que el resto de la lógica
        // del note type (goodNoteHit, onUpdate, etc.) sí funcionaba.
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
        for (rel in candidates)
        {
            var modPath = resolveModPath(rel, modDir);
            if (modPath != null && FileSystem.exists(modPath))
                return modPath;
        }
        #end
        for (rel in candidates)
        {
            var found = getRootOrAssetsPath(rel);
            if (found != null) return found;
        }
        return null;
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
        else if (cachedPath == "") return null; // ya reportado como no encontrado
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
                var snd = AudioEQ.loadSound(path); // Ronda 133: EQ propio (= Sound.fromFile si está apagado)
                if (snd != null) {
                    currentTrackedSounds.set(cacheKey, snd);
                    localTrackedAssets.push(cacheKey);
                    return snd;
                }
            }
        } catch (e:Dynamic) {
            trace('[Paths] Error al cargar desde archivo: $e');
        }
        #end

        try {
            if (OpenFlAssets.exists(path, SOUND)) {
                var snd = OpenFlAssets.getSound(path);
                if (snd != null) {
                    currentTrackedSounds.set(cacheKey, snd);
                    localTrackedAssets.push(cacheKey);
                    return snd;
                }
            }
        } catch (e:Dynamic) {
            trace('[Paths] Error al cargar desde OpenFlAssets: $e');
        }
        return null;
    }

    static function _gameplayModLocked():Bool
    {
        var activeMod = ModContext.activeModDir;
        if (activeMod == null || activeMod.length == 0 || FlxG.state == null) return false;
        return Std.isOfType(FlxG.state, chimera.states.PlayState) || Std.isOfType(FlxG.state, chimera.states.LoadingState);
    }

    static function getSoundPath(key:String, ?library:String, ?modDir:String):String
    {
        var relativePath = key;
        if (library == "songs") {
            relativePath = 'songs/$key';
        } else if (library != null && library != "") {
            relativePath = '$library/sounds/$key';
        } else {
            if (key.startsWith("songs/") || key.startsWith("music/") || key.startsWith("sounds/")) {
                relativePath = key;
            } else {
                relativePath = 'sounds/$key';
            }
        }

        var fullPath = '$relativePath.$SOUND_EXT';

        var found = resolveModPath(fullPath, modDir);
        if (found != null) {
            return found;
        }

        #if sys
        var candidates:Array<String> = [];
        // Ronda 98: en carga/gameplay de un mod no buscar el sonido en los demás mods (aislamiento).
        var modsList = _gameplayModLocked() ? null : Mods.getModsList();
        if (modsList != null && modsList.length > 0) {
            for (mod in modsList) {
                candidates.push(mods('$mod/$fullPath'));
            }
        }
        var currentMod = (modsList == null) ? null : Mods.currentModDirectory;
        if (currentMod != null && currentMod.length > 0 && !candidates.contains(mods('$currentMod/$fullPath'))) {
            candidates.push(mods('$currentMod/$fullPath'));
        }
        candidates.push(mods(fullPath));
        candidates.push('assets/$fullPath');
        candidates.push('assets/shared/$fullPath');
        candidates.push('shared/$fullPath');
        candidates.push(fullPath);

        if (fullPath.startsWith("songs/")) {
            var withoutSongs = fullPath.substr(6);
            candidates.push(mods(withoutSongs));
            candidates.push('assets/$withoutSongs');
            candidates.push('assets/shared/$withoutSongs');
        }

        for (candidate in candidates) {
            if (FileSystem.exists(candidate)) {
                return candidate;
            }
        }
        #end

        return null;
    }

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

    /** Ronda 87: base de audio; canciones Codename guardan el audio en songs/<Canción>/song/. */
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
            // Verificación real de existencia, con fallback a la base —
            // bug real confirmado: sin esto, seleccionar una variación
            // real (sistema "Song Variations") cuyo Inst-<variación>.ogg
            // no existiera de verdad (ej. metadata.json la declara pero
            // el archivo real falta) rompía la reproducción por completo,
            // en vez de simplemente usar el Inst.ogg base como fallback
            // seguro.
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
            // Combinación real completa primero (formato real documentado
            // de FunkinCrew: "Voices-bf-erect.ogg") — lado + variación.
            if (varSuffix.length > 0)
            {
                var withBoth = base + '-$postfix' + varSuffix;
                if (getSoundPath(withBoth, null, modDir) != null) return withBoth;
            }
            var withPostfix = base + '-$postfix';
            if (getSoundPath(withPostfix, null, modDir) != null) return withPostfix;
        }

        // Sin sufijo de lado, pero con variación real (mods que separan
        // por variación sin separar por lado).
        if (varSuffix.length > 0)
        {
            var withVar = base + varSuffix;
            if (getSoundPath(withVar, null, modDir) != null) return withVar;
        }

        // Antes esta función siempre devolvía la key optimistamente, sin
        // comprobar si el archivo de voces realmente existe — muy común
        // en mods "fan-made" que declaran needsVoices:true en el chart
        // pero nunca incluyen el Voices.ogg real (o directamente cantan
        // todo por el Inst). Sin esta comprobación, PlayState intentaba
        // reproducir voces igual, generando trabajo/logs de error
        // innecesarios por algo que ya sabíamos que iba a fallar.
        if (getSoundPath(base, null, modDir) != null) return base;

        // CRÍTICO: bug real confirmado con un mod de producción real
        // (Garcello Relit Psych Port) — voces separadas reales por lado
        // (patrón real y moderno, confirmado con documentación oficial
        // de Codename Engine y múltiples issues reales de Psych Engine:
        // "Voices-Player.ogg"/"Voices-Opponent.ogg", o variantes reales
        // como "Voices-bf.ogg"/"Voices-dad.ogg"). Sin este fallback, un
        // mod real con voces separadas simplemente nunca las encontraba,
        // aunque el archivo SÍ existiera en disco — el juego seguía
        // solo con el instrumental sin ningún error visible que lo
        // explicara. Se devuelve la variante "Player" real como
        // principal (la voz real del jugador es la más relevante para
        // sincronización de gameplay); si el mod real separa ambos
        // lados, AudioManager.playVocals ya soporta reproducir un
        // segundo canal real si se llama de nuevo con el otro nombre.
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
     * Variante real de voices() específicamente para el lado del
     * oponente — usada cuando un mod real separa las voces por
     * personaje (patrón confirmado real: Voices-Opponent.ogg,
     * Voices-dad.ogg). Devuelve null si el mod solo tiene un Voices.ogg
     * único (ya cubierto por voices() real de arriba).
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

    // ============================================================
    //  RESTO DE FUNCIONES (atlas, texto, JSON, memoria)
    // ============================================================
    /** Ronda 160: Psych 1.0 Paths.getTextureAtlas(key) -> marcador; se carga al asignarlo a .frames de un FlxAnimate (CustomInterp). */
    public static function getTextureAtlas(key:String, ?library:String):Dynamic
        return new chimera.scripts.PsychShims.PsychAtlasToken(key);

    /** Ronda 160: Psych Paths.modFolders(key): ruta en el mod activo (o mods/key). */
    public static function modFolders(key:String):String
        return modFolderPath(key);

    public static function getSparrowAtlas(key:String, ?library:String, ?modDir:String):FlxAtlasFrames
    {
        // Ronda 54: atajo por argumentos. Sprites creados en runtime por scripts (trails, ecos)
        // repetían getImagePath+getXMLPath (~20 FileSystem.exists) por cada sprite.
        var argsKey = _pathArgsKey(key, library, modDir);
        var byArgs = sparrowArgsCache.get(argsKey);
        if (byArgs != null && byArgs.parent != null && byArgs.parent.bitmap != null) return byArgs;

        var graphic = image(key, library, modDir);
        if (graphic == null || graphic == getDefaultGraphic()) return null;
        var xmlPath = getXMLPath(key, library, modDir);
        if (xmlPath == null) return null;

        // CRÍTICO: recuperación real de caché — ver comentario completo
        // real en la declaración de atlasFramesCache.
        var cacheKey = 'sparrow:$xmlPath';
        // Ronda 55d: solo si el atlas cacheado pertenece al gráfico actual (clearUnusedMemory puede
        // haber destruido el anterior y image() recargado uno nuevo).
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
        var frames = FlxAtlasFrames.fromSparrow(graphic, xmlContent);
        atlasFramesCache.set(cacheKey, frames);
        if (frames != null) sparrowArgsCache.set(argsKey, frames);
        return frames;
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

        // Si se conoce el mod activo real, probar PRIMERO ahí — evita
        // que resolveModPath (más abajo, sin restricción de mod) termine
        // encontrando un archivo con el mismo nombre en OTRO mod
        // instalado en paralelo, causa real confirmada de una colisión
        // grave entre mods (ver taskLoadStageScript en LoadingState.hx).
        if (modDir != null && modDir.length > 0)
        {
            basePaths.push('$modDir/images/$key.xml');
            basePaths.push('$modDir/$key.xml');
            basePaths.push('$modDir/assets/$key.xml');
        }

        if (library != null && library != "")
        {
            basePaths.push('$library/images/$key.xml');
            basePaths.push('images/$library/$key.xml');
        }
        basePaths.push('images/$key.xml');
        // Mismo fix real que getImagePath — el .xml del atlas de un note
        // type/evento custom vive junto a su script, no en images/.
        basePaths.push('custom_notetypes/$key.xml');
        basePaths.push('custom_events/$key.xml');
        basePaths.push('assets/images/$key.xml');
        basePaths.push('assets/shared/images/$key.xml');
        basePaths.push('shared/images/$key.xml');
        basePaths.push('$key.xml');
        // Faltaba este candidato — asimetría real confirmada respecto a
        // getImagePath (que sí prueba 'assets/$key' además de '$key').
        // Causa real de un bug grave: si el PNG del personaje vivía en
        // assets/characters/<nombre>.png (encontrado por getImagePath vía
        // este mismo patrón), pero el .xml correspondiente nunca se
        // probaba con esa misma ruta, getSparrowAtlas fallaba (requiere
        // AMBOS archivos), cayendo al fallback de imagen simple sin
        // ningún dato de animación — dejando al personaje completamente
        // sin animar pese a que el atlas real (imagen+XML) sí existía y
        // tenía todos los prefijos correctos.
        basePaths.push('assets/$key.xml');
        for (rel in basePaths)
            candidates.push(rel);
        #if sys
        for (rel in candidates)
        {
            var modPath = resolveModPath(rel);
            if (modPath != null && FileSystem.exists(modPath))
                return modPath;
        }
        #end
        for (rel in candidates)
        {
            var found = getRootOrAssetsPath(rel);
            if (found != null) return found;
        }
        return null;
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
        #if sys
        for (rel in candidates)
        {
            var modPath = resolveModPath(rel, modDir);
            if (modPath != null && FileSystem.exists(modPath))
                return modPath;
        }
        #end
        for (rel in candidates)
        {
            var found = getRootOrAssetsPath(rel);
            if (found != null) return found;
        }
        return null;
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
        #if sys
        for (rel in candidates)
        {
            var modPath = resolveModPath(rel);
            if (modPath != null && FileSystem.exists(modPath))
                return modPath;
        }
        #end
        for (rel in candidates)
        {
            var found = getRootOrAssetsPath(rel);
            if (found != null) return found;
        }
        return null;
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
        #if sys
        for (rel in candidates)
        {
            var modPath = resolveModPath(rel);
            if (modPath != null && FileSystem.exists(modPath))
                return modPath;
        }
        #end
        for (rel in candidates)
        {
            var found = getRootOrAssetsPath(rel);
            if (found != null) return found;
        }
        return null;
    }

    public static function video(key:String):String
    {
        var path = 'videos/$key.$VIDEO_EXT';
        #if sys
        var modPath = resolveModPath(path);
        if (modPath != null && FileSystem.exists(modPath))
            return modPath;
        #end
        var vanilla = getRootOrAssetsPath(path);
        if (vanilla != null) return vanilla;
        return null;
    }

    public static function getTextFromFile(key:String, ?ignoreMods:Bool = false):String
    {
        try
        {
            #if sys
            if (!ignoreMods)
            {
                var p = resolveModPath(key);
                if (p != null && FileSystem.exists(p)) return File.getContent(p);
            }
            if (FileSystem.exists(key)) return File.getContent(key);
            #end
            if (OpenFlAssets.exists(key, TEXT)) return Assets.getText(key);
        }
        catch (e:Dynamic) {}
        return null;
    }

    public static function loadJSON(key:String, ?library:String):Dynamic
    {
        var cacheKey = key + (library != null ? "@" + library : "");
        if (cachedJSON.exists(cacheKey)) return cachedJSON.get(cacheKey);

        var path = getPath('data/$key.json', library);
        if (path == null) path = getPath('$key.json', library);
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

    public static function clearUnusedMemory():Void
    {
        // GPU Cache (ClientPrefs.gpuCaching): cuando está activo, el
        // usuario prefiere mantener más texturas cargadas para evitar
        // recargas/hitches entre transiciones, a costa de más RAM/VRAM.
        // Antes este flag no tenía ningún efecto real en el motor — se
        // guardaba pero nunca se consultaba, dando la sensación de que
        // "no hacía nada" o "se desactivaba solo" (en realidad ni
        // siquiera se persistía entre sesiones, ver ClientPrefs).
        // Ronda 55d: sin retorno anticipado con gpuCaching (Psych limpia siempre; con GPU Cache las
        // texturas de canciones anteriores quedaban en VRAM para siempre). Solo se destruyen gráficos
        // que ningún sprite vivo usa (useCount <= 0): evita romper transiciones/UI creadas en el menú.
        for (key in currentTrackedAssets.keys())
        {
            if (localTrackedAssets.contains(key) || _isDumpExcluded(key)) continue;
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
    }

    public static function returnGraphic(key:String, ?library:String):FlxGraphic { return image(key, library); }
    public static function json(key:String, ?library:String):String { return getPath('data/$key.json', library); }

    /** Ronda 133: al cambiar el EQ, los sonidos se vuelven a cargar (sin cerrar los que suenan ahora). */
    public static function invalidateSoundCache():Void
    {
        currentTrackedSounds = new Map();
    }

    public static function clearStoredMemory(cleanUnused:Bool = false):Void
    {
        imagePathCache = new Map();
        for (key in currentTrackedSounds.keys())
        {
            if (!localTrackedAssets.contains(key) && !_isDumpExcluded(key))
            {
                var snd = currentTrackedSounds.get(key);
                if (snd != null) snd.close();
                currentTrackedSounds.remove(key);
            }
        }
        for (key in currentTrackedAssets.keys())
        {
            if (cleanUnused && !localTrackedAssets.contains(key) && !_isDumpExcluded(key))
            {
                destroyGraphic(currentTrackedAssets.get(key));
            }
        }
        localTrackedAssets = [];
        // Limpieza real del caché de atlas — ver comentario completo
        // real en la declaración de atlasFramesCache. Se vacía junto
        // con la limpieza agresiva real (cleanUnused=true) — es un
        // objeto liviano real (solo referencias a frames, no duplica
        // la textura de imagen en sí), así que reconstruirlo cuando
        // haga falta de nuevo es barato comparado con mantener un
        // mapeo complejo de dependencias entre atlas e imagen.
        if (cleanUnused) { atlasFramesCache = new Map(); sparrowArgsCache = new Map(); }
        #if cpp
        cpp.vm.Gc.run(true);
        cpp.vm.Gc.compact();
        #end
    }

    public static function shader(key:String):String
    {
        var path = 'shaders/$key';
        #if sys
        var modPath = resolveModPath(path);
        if (modPath != null && FileSystem.exists(modPath))
            return modPath;
        #end
        var candidates = [
            'assets/shaders/$key',
            'assets/shared/shaders/$key',
            'shared/shaders/$key',
            '$key'
        ];
        for (rel in candidates)
        {
            var found = getRootOrAssetsPath(rel);
            if (found != null) return found;
        }
        return null;
    }

    public static function scriptPath(name:String, ?ext:String = "hx"):String
    {
        var base = 'scripts/$name.$ext';
        #if sys
        var modPath = resolveModPath(base);
        if (modPath != null && FileSystem.exists(modPath)) return modPath;
        var directModPath = resolveModPath('$name.$ext');
        if (directModPath != null && FileSystem.exists(directModPath)) return directModPath;
        #end
        var candidates = [
            'assets/scripts/$name.$ext',
            'assets/shared/scripts/$name.$ext',
            'shared/scripts/$name.$ext',
            'scripts/$name.$ext',
            'events/$name.$ext',
            'notetypes/$name.$ext',
            'custom_events/$name.$ext',
            'custom_notetypes/$name.$ext',
            'songs/${formatToSongPath(name)}/${formatToSongPath(name)}.$ext'
        ];
        for (rel in candidates)
        {
            var found = getRootOrAssetsPath(rel);
            if (found != null) return found;
        }
        return null;
    }

    public static function scriptContent(name:String, ?ext:String = "hx"):String
    {
        var path = scriptPath(name, ext);
        if (path == null) return null;
        return getTextFromFile(path, true);
    }
}