package chimera.backend;

import flixel.FlxG;

/**
 * Monitorea el rendimiento real del juego frame a frame, y expone niveles
 * reales de calidad adaptativa que otros sistemas (stages, shaders,
 * partículas, AudioAnalyzer) pueden consultar para reducir su propio
 * costo automáticamente cuando el framerate cae de forma sostenida —
 * sin necesitar que el usuario ajuste nada manualmente en Opciones.
 *
 * Diseño real: promedia el "elapsed" de una ventana móvil de frames
 * (no reacciona a un solo pico aislado, que sería ruido real), y solo
 * cambia de nivel de calidad después de mantenerse fuera de rango por
 * un tiempo real sostenido (evita oscilar constantemente entre niveles,
 * un problema real conocido como "quality thrashing" en sistemas
 * adaptativos mal diseñados).
 */
class PerformanceManager
{
    // Niveles reales de calidad, de mejor a peor. Cada sistema real que
    // consulte esto decide qué hacer en cada nivel (ej: un stage con
    // muchas partículas podría reducir su cantidad real de sprites al
    // pasar a REDUCED, y aún más en MINIMAL).
    public static var qualityLevel(default, null):Int = 0; // 0 = FULL, 1 = REDUCED, 2 = MINIMAL
    public static inline var QUALITY_FULL:Int = 0;
    public static inline var QUALITY_REDUCED:Int = 1;
    public static inline var QUALITY_MINIMAL:Int = 2;

    // Ventana móvil real de los últimos N frames — promediar evita
    // reaccionar a un solo frame lento aislado (ej. un GC real puntual),
    // que no representa un problema real sostenido de rendimiento.
    static var frameTimes:Array<Float> = [];
    static inline var WINDOW_SIZE:Int = 90; // ~1.5s reales a 60fps

    // Umbrales reales de framerate efectivo (frames por segundo,
    // derivado del promedio de elapsed) para subir/bajar de nivel.
    // Se usan umbrales distintos para subir/bajar (histéresis real) —
    // evita que el sistema oscile constantemente si el framerate real
    // ronda justo el límite.
    static inline var FPS_DROP_TO_REDUCED:Float = 45;
    static inline var FPS_DROP_TO_MINIMAL:Float = 28;
    static inline var FPS_RECOVER_TO_REDUCED:Float = 52;
    static inline var FPS_RECOVER_TO_FULL:Float = 58;

    // Tiempo real mínimo que debe sostenerse una condición antes de
    // cambiar de nivel — evita reaccionar a una caída momentánea real
    // (ej. carga de un asset puntual) como si fuera un problema
    // sostenido de rendimiento.
    static inline var SUSTAIN_TIME:Float = 1.2;
    // CRÍTICO: tiempo sostenido real MUCHO más largo para RECUPERAR
    // calidad (subir) — confirmado con evidencia real de log que 1.2s
    // reales no bastaban para evitar oscilación constante (el FPS del
    // usuario fluctúa en ráfagas sostenidas de varios segundos). Bajar
    // de calidad sigue usando SUSTAIN_TIME (protección rápida real);
    // solo subir requiere esta espera mayor.
    static inline var RECOVER_SUSTAIN_TIME:Float = 4.0;
    static var timeInCondition:Float = 0;
    static var pendingLevel:Int = -1;

    public static var enabled:Bool = true;

    /**
     * Llamar una vez por frame real, desde el update() de PlayState (o
     * cualquier estado real donde el rendimiento importe) con el
     * "elapsed" real de ese frame.
     */
    /** Ronda 151: nivel fijo elegido en Opciones (-1 = automático). */
    public static function fixedLevel():Int
    {
        return switch (ClientPrefs.qualityMode)
        {
            case "full": QUALITY_FULL;
            case "reduced": QUALITY_REDUCED;
            case "minimal": QUALITY_MINIMAL;
            default: -1;
        };
    }

    public static function update(elapsed:Float):Void
    {
        var fixed = fixedLevel();
        if (fixed >= 0) { qualityLevel = fixed; return; }
        if (!enabled || elapsed <= 0) return;

        frameTimes.push(elapsed);
        if (frameTimes.length > WINDOW_SIZE) frameTimes.shift();
        if (frameTimes.length < 10) return; // esperar datos reales suficientes antes de decidir nada

        var avgElapsed = 0.0;
        for (t in frameTimes) avgElapsed += t;
        avgElapsed /= frameTimes.length;
        var avgFps = avgElapsed > 0 ? (1.0 / avgElapsed) : 999;

        var targetLevel = qualityLevel;
        var isRecovering = false;

        if (qualityLevel == QUALITY_FULL && avgFps < FPS_DROP_TO_REDUCED)
            targetLevel = QUALITY_REDUCED;
        else if (qualityLevel == QUALITY_REDUCED && avgFps < FPS_DROP_TO_MINIMAL)
            targetLevel = QUALITY_MINIMAL;
        else if (qualityLevel == QUALITY_MINIMAL && avgFps >= FPS_RECOVER_TO_REDUCED)
            { targetLevel = QUALITY_REDUCED; isRecovering = true; }
        else if (qualityLevel == QUALITY_REDUCED && avgFps >= FPS_RECOVER_TO_FULL)
            { targetLevel = QUALITY_FULL; isRecovering = true; }

        if (targetLevel != qualityLevel)
        {
            if (targetLevel != pendingLevel)
            {
                pendingLevel = targetLevel;
                timeInCondition = 0;
            }
            timeInCondition += elapsed;
            // CRÍTICO: histéresis real asimétrica — confirmado con
            // evidencia real de log (oscilación constante entre
            // niveles) que el FPS del usuario fluctúa en ráfagas
            // sostenidas por más de 1.2s (picos de carga real del
            // gameplay). Bajar de calidad sigue siendo rápido real
            // (protege la experiencia inmediata ante un frame lag
            // real), pero SUBIR requiere mucho más tiempo sostenido
            // real (RECOVER_SUSTAIN_TIME) — evita el patrón real de
            // "sube apenas se estabiliza un poco, y vuelve a bajar
            // enseguida cuando el pico de carga real vuelve".
            var requiredSustain = isRecovering ? RECOVER_SUSTAIN_TIME : SUSTAIN_TIME;
            if (timeInCondition >= requiredSustain)
            {
                var oldLevel = qualityLevel;
                qualityLevel = targetLevel;
                pendingLevel = -1;
                timeInCondition = 0;
                trace('[PerformanceManager] Calidad adaptativa real: nivel $oldLevel -> $qualityLevel (FPS promedio real: ${Math.round(avgFps)}, ${isRecovering ? "recuperación" : "protección"})');
                if (!isRecovering) EffectReport.note('quality|' + qualityLevel, 'Rendimiento: calidad bajada a nivel $qualityLevel (FPS promedio ${Math.round(avgFps)}); efectos pesados reducidos mientras dure.');
            }
        }
        else
        {
            pendingLevel = -1;
            timeInCondition = 0;
        }
    }

    /**
     * Confirma si el nivel de calidad real actual permite un efecto
     * "opcional" o costoso — los sistemas reales que quieran reducir su
     * propio trabajo consultan esto en vez de implementar su propia
     * lógica de detección de rendimiento por separado.
     */
    public static inline function isFullQuality():Bool return qualityLevel == QUALITY_FULL;
    public static inline function isReducedOrWorse():Bool return qualityLevel >= QUALITY_REDUCED;
    public static inline function isMinimal():Bool return qualityLevel == QUALITY_MINIMAL;

    /**
     * Factor real multiplicador (0-1) sugerido para cantidad de
     * partículas/sprites reciclados — un stage real con 300 sprites
     * (ej. NY-Nigth.lua) puede multiplicar su cantidad real de gotas
     * activas por este factor para aliviar la carga real cuando el
     * rendimiento cae, sin necesitar lógica propia de detección.
     */
    public static function getParticleScale():Float
    {
        return switch (qualityLevel)
        {
            case 0: 1.0;
            case 1: 0.6;
            default: 0.3;
        };
    }

    public static function reset():Void
    {
        frameTimes = [];
        var fixed = fixedLevel();
        qualityLevel = fixed >= 0 ? fixed : QUALITY_FULL;
        pendingLevel = -1;
        timeInCondition = 0;
    }
}
