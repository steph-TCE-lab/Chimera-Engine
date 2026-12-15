package chimera.backend;

import flixel.FlxG;
import flixel.sound.FlxSound;
import flixel.math.FlxMath;

class AudioManager
{
    public static var musicChannel:FlxSound = null;
    public static var vocalsChannel:FlxSound = null; // Alias de compatibilidad: último canal de voces reproducido.
    // Todos los canales de voces activos (p. ej. Voices-Player + Voices-Opponent);
    // pauseVocals/resumeVocals/stopVocals operan sobre todos.
    public static var vocalsChannels:Array<FlxSound> = [];
    public static var previewChannel:FlxSound = null;
    public static var songPlaybackRate:Float = 1;

    public static var masterVolume:Float = 0.6;
    public static var musicVolume:Float = 0.8;
    public static var vocalsVolume:Float = 0.8;
    public static var previewVolume:Float = 0.7;
    public static var volumeStep:Float = 0.05;
    private static var vocalsMutedByMiss:Bool = false;

    private static var initialized:Bool = false;

    public static function init():Void
    {
        if (initialized) return;
        initialized = true;
        AudioOutputRecovery.start();
        trace('[AudioManager] Inicializado con control de volumen.');
        try {
            if (FlxG.sound != null) {
                FlxG.sound.volumeUpKeys = [];
                FlxG.sound.volumeDownKeys = [];
                FlxG.sound.muteKeys = [];
            }
        } catch (e:Dynamic) {}
    }

    public static function applyVolumes():Void
    {
        try {
            if (musicChannel != null) musicChannel.volume = musicVolume * masterVolume;
            for (ch in vocalsChannels)
                if (ch != null && ch.exists) ch.volume = vocalsMutedByMiss ? 0 : vocalsVolume * masterVolume;
            if (previewChannel != null) previewChannel.volume = previewVolume * masterVolume;
            if (FlxG.sound != null && FlxG.sound.music != null && FlxG.sound.music != musicChannel) {
                FlxG.sound.music.volume = musicVolume * masterVolume;
            }
        } catch (e:Dynamic) {}
    }

    public static function setSongPlaybackRate(rate:Float):Void
    {
        #if FLX_PITCH
        if (Math.isNaN(rate) || !Math.isFinite(rate) || rate <= 0) rate = 1;
        songPlaybackRate = rate;
        try
        {
            if (musicChannel != null && musicChannel.exists) musicChannel.pitch = rate;
            for (ch in vocalsChannels)
                if (ch != null && ch.exists) ch.pitch = rate;
        }
        catch (e:Dynamic) { trace('[AudioManager] No se pudo aplicar Playback Rate: $e'); }
        #else
        songPlaybackRate = 1;
        #end
    }

    public static function changeMasterVolume(delta:Float):Void
    {
        masterVolume = FlxMath.bound(masterVolume + delta, 0, 1);
        applyVolumes();
        trace('[AudioManager] Master volume: ' + Math.round(masterVolume * 100) + '%');
    }

    public static function changeMusicVolume(delta:Float):Void
    {
        musicVolume = FlxMath.bound(musicVolume + delta, 0, 1);
        applyVolumes();
        trace('[AudioManager] Music volume: ' + Math.round(musicVolume * 100) + '%');
    }

    public static function changeVocalsVolume(delta:Float):Void
    {
        vocalsVolume = FlxMath.bound(vocalsVolume + delta, 0, 1);
        applyVolumes();
        trace('[AudioManager] Vocals volume: ' + Math.round(vocalsVolume * 100) + '%');
    }

    public static function changePreviewVolume(delta:Float):Void
    {
        previewVolume = FlxMath.bound(previewVolume + delta, 0, 1);
        applyVolumes();
        trace('[AudioManager] Preview volume: ' + Math.round(previewVolume * 100) + '%');
    }

    /**
     * Recupera la reproducción si una fuente se detiene mientras el dispositivo está disponible.
     */
    static var watchdogEnabled:Bool = false;
    static var lastKnownKey:String = null;
    static var lastKnownTime:Float = 0;
    static var lastKnownVolume:Float = 1;
    static var lastKnownLoop:Bool = false;
    static var expectedPlaying:Bool = false;

    public static function armWatchdog(key:String, volume:Float, loop:Bool):Void
    {
        watchdogEnabled = true;
        lastKnownKey = key;
        lastKnownVolume = volume;
        lastKnownLoop = loop;
        expectedPlaying = true;
        watchdogRetryCount = 0;
        knownSongLength = 0;
        try
        {
            if (musicChannel != null && musicChannel.length > 0) knownSongLength = musicChannel.length;
            else if (FlxG.sound != null && FlxG.sound.music != null && FlxG.sound.music.length > 0) knownSongLength = FlxG.sound.music.length;
        }
        catch (e:Dynamic) {}
    }

    public static function disarmWatchdog():Void
    {
        watchdogEnabled = false;
        expectedPlaying = false;
    }

    /** Reintentos consecutivos fallidos; al llegar a MAX_WATCHDOG_RETRIES el watchdog se apaga para esta canción. */
    static var watchdogRetryCount:Int = 0;
    static inline var MAX_WATCHDOG_RETRIES:Int = 5;

    // Duración del audio cargado: distingue un corte por error de un fin natural.
    static var knownSongLength:Float = 0;

    // Fin natural marcado por FlxSound.onComplete de la música (sin loop). Comparar tiempos falla con un hitch
    // al final o un length impreciso.
    static var musicCompleted:Bool = false;

    public static function checkAudioWatchdog():Void
    {
        if (!watchdogEnabled || !expectedPlaying || AudioOutputRecovery.waitingForDevice()) return;

        try
        {
            var reallyPlaying = (musicChannel != null && musicChannel.playing) ||
                (FlxG.sound != null && FlxG.sound.music != null && FlxG.sound.music.playing);

            if (reallyPlaying)
            {
                lastKnownTime = getMusicTime();
                watchdogRetryCount = 0;
                // Queda en 0 si OpenAL no había decodificado el header al armar el watchdog: se reintenta con el audio ya sonando.
                if (knownSongLength <= 0)
                {
                    try
                    {
                        if (musicChannel != null && musicChannel.length > 0) knownSongLength = musicChannel.length;
                        else if (FlxG.sound != null && FlxG.sound.music != null && FlxG.sound.music.length > 0) knownSongLength = FlxG.sound.music.length;
                    }
                    catch (e:Dynamic) {}
                }
                return;
            }

            if (musicCompleted)
            {
                watchdogEnabled = false;
                return;
            }

            // Silencio en el último segundo = fin natural de la canción, no un corte: no se reintenta.
            if (knownSongLength > 0 && lastKnownTime >= knownSongLength - 1000)
            {
                watchdogEnabled = false;
                return;
            }

            if (watchdogRetryCount >= MAX_WATCHDOG_RETRIES)
            {
                if (watchdogRetryCount == MAX_WATCHDOG_RETRIES)
                {
                    trace('[AudioManager] Watchdog: $MAX_WATCHDOG_RETRIES intentos fallidos consecutivos — desactivando para esta canción (evita loop infinito de reintentos).');
                    watchdogRetryCount++; // avanzar una vez más para no repetir este trace
                }
                return;
            }
            watchdogRetryCount++;

            trace('[AudioManager] Fuente detenida inesperadamente; reintentando reproducción. (intento $watchdogRetryCount/$MAX_WATCHDOG_RETRIES)');
            if (lastKnownKey != null)
            {
                var restored = restoreMusic(lastKnownKey, lastKnownVolume, lastKnownLoop);
                if (restored != null)
                {
                    // No reposicionar más allá de la duración: el audio se detendría de inmediato y dispararía otro ciclo del watchdog.
                    var safeTime = lastKnownTime;
                    try
                    {
                        if (restored.length > 0 && safeTime >= restored.length)
                            safeTime = Math.max(0, restored.length - 100);
                    }
                    catch (e:Dynamic) {}

                    try { restored.time = safeTime; } catch (e:Dynamic) {}
                    for (ch in vocalsChannels)
                    {
                        if (ch == null || !ch.exists) continue;
                        try { if (ch.playing) ch.time = safeTime; else ch.play(true, safeTime); } catch (e:Dynamic) {}
                    }
                    trace('[AudioManager] Audio recuperado, retomando desde ${Math.round(safeTime)}ms.');
                }
            }
        }
        catch (e:Dynamic)
        {
            trace('[AudioManager] Error en checkAudioWatchdog: $e');
        }
    }

    /** Pista de menú sonando (null si la música actual es otra: canción, preview de freeplay...). */
    static var _menuMusicKey:String = null;

    /** Marca la música actual como pista de menú (para quien la arranca con playMusic, p. ej. la tienda al volver). */
    public static function markMenuMusic(key:String):Void _menuMusicKey = key;

    public static function ensureMenuMusic(key:String = "music/menu", volume:Float = 0.7):Void
    {
        try
        {
            var m = FlxG.sound.music;
            if (_menuMusicKey == key && m != null && m.playing)
            {
                // Flixel cancela todos los tweens al cambiar de estado (FlxTween: preStateSwitch -> clear); un fade interrumpido
                // deja la música a volumen ~0, así que se restaura.
                if ((m.fadeTween == null || !m.fadeTween.active) && m.volume < musicVolume * masterVolume * 0.5) applyVolumes();
                return;
            }
            playMusic(key, volume, true);
            _menuMusicKey = key;
        }
        catch (e:Dynamic) { trace('[AudioManager] ensureMenuMusic("$key"): $e'); }
    }

    public static function playMusic(key:String, volume:Float = 1, loop:Bool = false):FlxSound
    {
        if (key == null) return null;
        vocalsMutedByMiss = false;
        _menuMusicKey = null;
        var sound = Paths.sound(key);
        if (sound == null) { trace('[AudioManager] No se pudo cargar "' + key + '"'); return null; }
        try {
            if (FlxG.sound != null && FlxG.sound.music != null)
            {
                // FlxG.sound.playMusic reutiliza el mismo FlxSound: un fadeOut pendiente bajaría o cortaría la música nueva.
                if (FlxG.sound.music.fadeTween != null) FlxG.sound.music.fadeTween.cancel();
                FlxG.sound.music.stop();
            }
            // playMusic arranca cada canción: se detienen las voces de la anterior antes de que playVocals registre las nuevas.
            for (ch in vocalsChannels) if (ch != null && ch.exists) ch.stop();
            vocalsChannels = [];
            vocalsChannel = null;
            AudioAnalyzer.clearInstrumentalBass();
            FlxG.sound.playMusic(sound, volume, loop);
            musicChannel = FlxG.sound.music;
            #if FLX_PITCH
            if (musicChannel != null) musicChannel.pitch = songPlaybackRate;
            #end
            musicCompleted = false;
            if (musicChannel != null) musicChannel.onComplete = function() { musicCompleted = true; };
            applyVolumes();
            return musicChannel;
        } catch (e:Dynamic) { return null; }
    }

    /** Re-reproduce solo la música (watchdog) sin tocar los canales de voces; playMusic los detendría. */
    static function restoreMusic(key:String, volume:Float, loop:Bool):FlxSound
    {
        if (key == null) return null;
        var sound = Paths.sound(key);
        if (sound == null) return null;
        try {
            AudioAnalyzer.clearInstrumentalBass();
            FlxG.sound.playMusic(sound, volume, loop);
            musicChannel = FlxG.sound.music;
            #if FLX_PITCH
            if (musicChannel != null) musicChannel.pitch = songPlaybackRate;
            #end
            musicCompleted = false;
            if (musicChannel != null) musicChannel.onComplete = function() { musicCompleted = true; };
            applyVolumes();
            return musicChannel;
        } catch (e:Dynamic) { return null; }
    }

    public static function isMusicCompleted():Bool return musicCompleted;

    public static function playVocals(key:String, volume:Float = 1, loop:Bool = false):FlxSound
    {
        if (key == null) return null;
        var sound = Paths.sound(key);
        if (sound == null) return null;
        try {
            var ch = FlxG.sound.play(sound, volume, loop);
            vocalsChannel = ch;
            vocalsChannels.push(ch);
            #if FLX_PITCH
            if (ch != null) ch.pitch = songPlaybackRate;
            #end
            applyVolumes();
            return ch;
        } catch (e:Dynamic) { return null; }
    }

    public static function playPreview(key:String, volume:Float = 0, loop:Bool = true):FlxSound
    {
        if (key == null) return null;
        var sound = Paths.sound(key);
        if (sound == null) return null;
        try {
            var ch = FlxG.sound.play(sound, volume, loop);
            previewChannel = ch;
            applyVolumes();
            return ch;
        } catch (e:Dynamic) { return null; }
    }

    public static function stopMusic():Void
    {
        disarmWatchdog();
        AudioAnalyzer.clearInstrumentalBass();
        try {
            if (musicChannel != null) { musicChannel.stop(); musicChannel = null; }
            if (FlxG.sound != null && FlxG.sound.music != null) FlxG.sound.music.stop();
        } catch (e:Dynamic) {}
    }
    public static function stopVocals():Void
    {
        try {
            for (ch in vocalsChannels)
                if (ch != null && ch.exists) ch.stop();
            vocalsChannels = [];
            vocalsChannel = null;
        } catch (e:Dynamic) {}
    }

    /**
     * Realinea todos los canales de voces al tiempo dado (como resyncVocals de Kade Engine). Son canales OpenAL con
     * reloj propio y pueden derivar del instrumental tras un frame drop o una pausa.
     */
    public static function resyncVocals(targetTimeMs:Float, toleranceMs:Float = 0):Void
    {
        if (!Math.isFinite(targetTimeMs)) return;
        try {
            for (ch in vocalsChannels)
            {
                if (ch == null || !ch.exists) continue;
                // A frame hitch desynchronizes the chart clock, not necessarily the audio sources.
                // Seeking an already synchronized voice introduces an audible discontinuity.
                if (toleranceMs > 0 && ch.playing && Math.abs(ch.time - targetTimeMs) <= toleranceMs) continue;
                ch.time = targetTimeMs;
            }
        } catch (e:Dynamic) {}
    }

    /**
     * Si el instrumental suena pero un canal de voces está parado (terminó el watchdog, se perdió el contexto de audio o
     * time= sobre un canal no activo), lo relanza en el tiempo dado. No toca canales cuya pista ya terminó.
     */
    public static function ensureVocalsPlaying(targetTimeMs:Float):Void
    {
        try {
            for (ch in vocalsChannels)
            {
                if (ch == null || !ch.exists || ch.playing) continue;
                if (ch.length > 0 && targetTimeMs >= ch.length - 100) continue;
                ch.play(true, targetTimeMs);
                trace('[AudioManager] Voces estaban paradas con el Inst sonando: relanzadas en ${Math.round(targetTimeMs)}ms');
            }
        } catch (e:Dynamic) { trace('[AudioManager] ensureVocalsPlaying: $e'); }
    }
    public static function stopPreview():Void
    {
        try {
            if (previewChannel != null) { previewChannel.stop(); previewChannel = null; }
        } catch (e:Dynamic) {}
    }

    public static function pauseMusic():Void
    {
        try {
            if (musicChannel != null) musicChannel.pause();
            else if (FlxG.sound != null && FlxG.sound.music != null) FlxG.sound.music.pause();
        } catch (e:Dynamic) {}
    }
    public static function resumeMusic():Void
    {
        try {
            if (musicChannel != null) musicChannel.resume();
            else if (FlxG.sound != null && FlxG.sound.music != null) FlxG.sound.music.resume();
        } catch (e:Dynamic) {}
    }
    public static function pauseVocals():Void
    {
        try {
            for (ch in vocalsChannels)
                if (ch != null && ch.exists) ch.pause();
        } catch (e:Dynamic) {}
    }
    public static function resumeVocals():Void
    {
        try {
            for (ch in vocalsChannels)
                if (ch != null && ch.exists) ch.resume();
        } catch (e:Dynamic) {}
    }

    public static function getMusicTime():Float
    {
        try {
            if (musicChannel != null) return musicChannel.time;
            if (FlxG.sound != null && FlxG.sound.music != null) return FlxG.sound.music.time;
        } catch (e:Dynamic) {}
        return 0;
    }

    public static function getMusicLength():Float
    {
        try {
            if (musicChannel != null) return musicChannel.length;
            if (FlxG.sound != null && FlxG.sound.music != null) return FlxG.sound.music.length;
        } catch (e:Dynamic) {}
        return 0;
    }

    public static function isMusicPlaying():Bool
    {
        try {
            return (musicChannel != null && musicChannel.playing) ||
                   (FlxG.sound != null && FlxG.sound.music != null && FlxG.sound.music.playing);
        } catch (e:Dynamic) { return false; }
    }

    public static function isPreviewPlaying():Bool
    {
        try {
            return previewChannel != null && previewChannel.playing;
        } catch (e:Dynamic) { return false; }
    }

    public static function setMusicVolume(vol:Float):Void
    {
        musicVolume = FlxMath.bound(vol, 0, 1);
        applyVolumes();
    }
    public static function setVocalsVolume(vol:Float):Void
    {
        vocalsVolume = FlxMath.bound(vol, 0, 1);
        applyVolumes();
    }
    public static function setPreviewVolume(vol:Float):Void
    {
        previewVolume = FlxMath.bound(vol, 0, 1);
        applyVolumes();
    }

    /** El silencio por fallo es temporal y no altera el nivel de voces configurado. */
    public static function muteVocalsAfterMiss():Void
    {
        vocalsMutedByMiss = true;
        applyVolumes();
    }

    /** Psych: cualquier nota acertada vuelve a habilitar las voces. */
    public static function restoreVocalsAfterHit():Void
    {
        var targetVolume = vocalsVolume * masterVolume;
        var needsRestore = vocalsMutedByMiss;
        if (!needsRestore)
        {
            for (ch in vocalsChannels)
                if (ch != null && ch.exists && ch.volume != targetVolume) { needsRestore = true; break; }
        }
        if (!needsRestore) return;

        vocalsMutedByMiss = false;
        for (ch in vocalsChannels)
            if (ch != null && ch.exists) ch.volume = targetVolume;
    }

    /** Limpia el mute temporal al iniciar una canción, incluso si no hay instrumental. */
    public static function resetVocalsForSong():Void
    {
        vocalsMutedByMiss = false;
        applyVolumes();
    }
}
