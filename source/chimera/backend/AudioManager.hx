package chimera.backend;

import flixel.FlxG;
import flixel.sound.FlxSound;
import flixel.math.FlxMath;

class AudioManager
{
    public static var musicChannel:FlxSound = null;
    public static var vocalsChannel:FlxSound = null; // alias real de compatibilidad — apunta al ÚLTIMO canal de voces reproducido
    // CRÍTICO: array real de TODOS los canales de voces activos — bug
    // real confirmado con el pedido explícito del usuario: al pausar en
    // gameplay, si una canción real tiene múltiples pistas de voces (ej.
    // Voices-Player + Voices-Opponent, o variaciones reales con varios
    // canales), solo el ÚLTIMO reproducido (referenciado por
    // vocalsChannel) se pausaba/reanudaba — los demás seguían sonando
    // sin ningún control real. pauseVocals/resumeVocals/stopVocals ahora
    // operan sobre TODOS los canales reales de este array.
    public static var vocalsChannels:Array<FlxSound> = [];
    public static var previewChannel:FlxSound = null;

    public static var masterVolume:Float = 0.6;
    public static var musicVolume:Float = 0.8;
    public static var vocalsVolume:Float = 0.8;
    public static var previewVolume:Float = 0.7;
    public static var volumeStep:Float = 0.05;

    private static var initialized:Bool = false;

    public static function init():Void
    {
        if (initialized) return;
        initialized = true;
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
                if (ch != null && ch.exists) ch.volume = vocalsVolume * masterVolume;
            if (previewChannel != null) previewChannel.volume = previewVolume * masterVolume;
            if (FlxG.sound != null && FlxG.sound.music != null && FlxG.sound.music != musicChannel) {
                FlxG.sound.music.volume = musicVolume * masterVolume;
            }
        } catch (e:Dynamic) {}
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
     * Watchdog de reconexión de audio. Cuando el dispositivo de audio
     * predeterminado del sistema se desconecta en pleno uso (ej. sacar
     * los auriculares), la especificación de OpenAL (ALC_EXT_disconnect)
     * establece que TODAS las fuentes en reproducción pasan a detenidas
     * automáticamente — y no hay API expuesta en Lime/OpenFL para
     * "reconectar" el contexto existente, ni siquiera si el usuario
     * vuelve a enchufar el dispositivo. La música se queda muda para
     * siempre hasta reiniciar el juego.
     *
     * Solución: se detecta que la música "debería" estar sonando (según
     * nuestro propio estado, no dependiendo de isMusicPlaying real) pero
     * dejó de estarlo sin que nosotros la hayamos pausado — señal
     * inequívoca de desconexión forzada — y se recrea la reproducción
     * desde cero (nuevo FlxSound real), lo cual obliga a OpenFL/Lime a
     * volver a abrir el dispositivo de audio activo del sistema en ese
     * momento (el mismo si sigue conectado, o cualquier otro disponible
     * si cambió — es el comportamiento estándar del sistema operativo al
     * abrir un nuevo stream de audio).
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
        watchdogRetryCount = 0; // canción nueva, resetear el límite de reintentos
        // Duración real conocida — se lee del canal real si ya está
        // disponible en este punto (normalmente sí, justo después de
        // playMusic real); si no, queda en 0 y el chequeo de "fin
        // natural" simplemente no aplica hasta que se confirme un valor
        // real (comportamiento seguro: en el peor caso, se comporta
        // igual que antes de este fix).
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

    /** Llamar una vez por frame (ej. desde PlayState.update) mientras haya música que deba seguir sonando. */
    // Límite real de reintentos consecutivos — sin esto, si el audio
    // real no podía recuperarse (ej. lastKnownTime apuntando más allá de
    // la duración real del archivo, o cualquier otra causa persistente),
    // el watchdog reintentaba PARA SIEMPRE, generando el mismo tipo de
    // lag por spam de log que ya se resolvió para errores de Lua —
    // confirmado real por el usuario: "miles de estos, el gameplay no
    // termina". Tras MAX_WATCHDOG_RETRIES intentos fallidos consecutivos,
    // se apaga el watchdog para esta canción en vez de seguir intentando
    // indefinidamente — el jugador se queda sin música recuperada, pero
    // el juego deja de trabarse por esto.
    static var watchdogRetryCount:Int = 0;
    static inline var MAX_WATCHDOG_RETRIES:Int = 5;

    // Duración real conocida del audio actualmente cargado — el
    // watchdog la usa para distinguir "se cortó por error" de "terminó
    // naturalmente porque llegó a su fin real". Se registra al armar el
    // watchdog para cada canción nueva.
    static var knownSongLength:Float = 0;

    // Ronda 43: marca REAL de fin natural -- FlxSound.onComplete de la música (no loop) se dispara
    // al llegar al final del archivo. El chequeo por tiempo (lastKnownTime vs knownSongLength-250)
    // fallaba con un hitch de frames al final o un length impreciso: el watchdog creía que el
    // audio se "cortó", lo volvía a reproducir y la canción seguía/reiniciaba en vez de terminar.
    static var musicCompleted:Bool = false;

    public static function checkAudioWatchdog():Void
    {
        if (!watchdogEnabled || !expectedPlaying) return;

        try
        {
            var reallyPlaying = (musicChannel != null && musicChannel.playing) ||
                (FlxG.sound != null && FlxG.sound.music != null && FlxG.sound.music.playing);

            if (reallyPlaying)
            {
                lastKnownTime = getMusicTime();
                watchdogRetryCount = 0; // reproduciendo bien, resetear el contador de fallos
                // Reintento perezoso real de knownSongLength — bug real
                // confirmado: si quedó en 0 porque OpenAL aún no había
                // terminado de decodificar el header del archivo justo
                // en el instante de armWatchdog() (justo después de
                // playMusic real), nunca se volvía a intentar, dejando
                // el chequeo de "fin natural" inútil para TODA la
                // canción. Con el audio ya reproduciéndose de verdad acá
                // (reallyPlaying=true), el header real ya debería estar
                // disponible — se aprovecha este chequeo real, que ya
                // corre cada frame de todas formas, sin costo adicional.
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
                watchdogEnabled = false; // terminó de verdad (onComplete): nada que recuperar
                return;
            }

            // CRÍTICO: bug real y grave confirmado matemáticamente — si
            // lastKnownTime ya está cerca o más allá del final real
            // conocido de la canción (knownSongLength), el silencio real
            // detectado es porque la canción TERMINÓ NATURALMENTE, no
            // porque "se cortó por error". Sin este chequeo, el watchdog
            // reintentaba reproducir desde el final una y otra vez (el
            // audio volvía a terminar de inmediato cada vez), agotando
            // los 5 reintentos mientras el juego seguía "vivo" sin
            // disparar endSong()/Results — y terminaba generando una
            // recarga real completa del estado por efectos secundarios
            // reales del propio proceso de reintento repetido de audio.
            // Ronda 43: margen 250ms -> 1000ms (un corte real en el último segundo no vale un reintento).
            if (knownSongLength > 0 && lastKnownTime >= knownSongLength - 1000)
            {
                watchdogEnabled = false; // la canción terminó de verdad — no hay nada que "recuperar"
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

            trace('[AudioManager] Audio detenido inesperadamente (¿dispositivo desconectado?) — reintentando reproducción en el dispositivo activo del sistema. (intento $watchdogRetryCount/$MAX_WATCHDOG_RETRIES)');
            if (lastKnownKey != null)
            {
                // Ronda 43: restoreMusic NO detiene las voces (playMusic las borraba: tras recuperar, la canción seguía sin voces).
                var restored = restoreMusic(lastKnownKey, lastKnownVolume, lastKnownLoop);
                if (restored != null)
                {
                    // No intentar posicionar más allá de la duración real
                    // del audio — causa real probable del loop: si
                    // lastKnownTime quedó registrado cerca o más allá del
                    // final real del archivo, reposicionar ahí podía
                    // hacer que el audio se detuviera de inmediato de
                    // nuevo, disparando otro ciclo del watchdog.
                    var safeTime = lastKnownTime;
                    try
                    {
                        if (restored.length > 0 && safeTime >= restored.length)
                            safeTime = Math.max(0, restored.length - 100);
                    }
                    catch (e:Dynamic) {}

                    try { restored.time = safeTime; } catch (e:Dynamic) {}
                    // Resincronizar voces a la misma posición.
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

    public static function playMusic(key:String, volume:Float = 1, loop:Bool = false):FlxSound
    {
        if (key == null) return null;
        var sound = Paths.sound(key);
        if (sound == null) { trace('[AudioManager] No se pudo cargar "' + key + '"'); return null; }
        try {
            if (FlxG.sound != null && FlxG.sound.music != null) FlxG.sound.music.stop();
            // Limpieza real de canales de voces de la canción anterior —
            // playMusic se llama una vez al arrancar cada canción nueva,
            // punto correcto real para resetear vocalsChannels antes de
            // que playVocals registre los canales reales de esta canción.
            for (ch in vocalsChannels) if (ch != null && ch.exists) ch.stop();
            vocalsChannels = [];
            vocalsChannel = null;
            FlxG.sound.playMusic(sound, volume, loop);
            musicChannel = FlxG.sound.music;
            musicCompleted = false;
            if (musicChannel != null) musicChannel.onComplete = function() { musicCompleted = true; };
            applyVolumes();
            return musicChannel;
        } catch (e:Dynamic) { return null; }
    }

    /** Ronda 43: re-reproduce solo la música (watchdog), sin tocar los canales de voces. */
    static function restoreMusic(key:String, volume:Float, loop:Bool):FlxSound
    {
        if (key == null) return null;
        var sound = Paths.sound(key);
        if (sound == null) return null;
        try {
            FlxG.sound.playMusic(sound, volume, loop);
            musicChannel = FlxG.sound.music;
            musicCompleted = false;
            if (musicChannel != null) musicChannel.onComplete = function() { musicCompleted = true; };
            applyVolumes();
            return musicChannel;
        } catch (e:Dynamic) { return null; }
    }

    /** Ronda 43: true si la música de la canción llegó a su final real (onComplete). */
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
     * Realinea TODOS los canales de voces reales activos al tiempo real
     * dado — mismo patrón real confirmado que usa Kade Engine
     * (resyncVocals), llamado cuando se detecta drift real entre el
     * instrumental (musicChannel) y Conductor.songPosition. Las voces
     * son canales de audio OpenAL independientes del instrumental, con
     * su propio reloj interno real, que puede derivar por separado
     * (especialmente tras un frame drop real o una pausa/resume).
     */
    public static function resyncVocals(targetTimeMs:Float):Void
    {
        try {
            for (ch in vocalsChannels)
                if (ch != null && ch.exists) ch.time = targetTimeMs;
        } catch (e:Dynamic) {}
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
}