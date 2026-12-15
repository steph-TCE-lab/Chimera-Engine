package chimera.backend;

import flixel.FlxG;

/**
 * Calidad adaptativa: promedia elapsed en una ventana móvil y solo cambia de nivel tras una condición sostenida.
 * Stages, shaders y partículas consultan qualityLevel para reducir su costo.
 */
class PerformanceManager
{
    public static var qualityLevel(default, null):Int = 0;
    public static inline var QUALITY_FULL:Int = 0;
    public static inline var QUALITY_REDUCED:Int = 1;
    public static inline var QUALITY_MINIMAL:Int = 2;
    /** Texturas de fondos mayores a 4K se limitan a 3072 px por lado (75% de 4K). */
    public static inline var BACKGROUND_TEXTURE_MAX:Int = 3072;
    /** La captura del espejo empieza al 70% lineal, conservando la escena central nativa. */
    public static inline var BORDER_MIRROR_SCALE:Float = 0.7;

    public static inline function getMirrorScale():Float
    {
        return switch (qualityLevel) { case 0: BORDER_MIRROR_SCALE; case 1: 0.65; default: 0.5; };
    }

    public static inline function getMirrorMaxSize():Int
    {
        return switch (qualityLevel) { case 0: 2048; case 1: 1536; default: 1024; };
    }

    static var frameTimes:Array<Float> = [];
    static inline var WINDOW_SIZE:Int = 90;
    static var frameTimeIndex:Int = 0;
    static var frameTimeSum:Float = 0;

    static inline var FPS_DROP_TO_REDUCED:Float = 45;
    static inline var FPS_DROP_TO_MINIMAL:Float = 28;
    static inline var FPS_RECOVER_TO_REDUCED:Float = 52;
    static inline var FPS_RECOVER_TO_FULL:Float = 58;

    static inline var SUSTAIN_TIME:Float = 1.2;
    // Recuperar calidad exige más tiempo sostenido que bajarla: el FPS fluctúa en ráfagas de varios segundos
    // y con SUSTAIN_TIME el nivel oscila.
    static inline var RECOVER_SUSTAIN_TIME:Float = 4.0;
    static var timeInCondition:Float = 0;
    static var pendingLevel:Int = -1;

    public static var enabled:Bool = true;

    /** Nivel fijo elegido en Opciones (-1 = automático). */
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

        if (frameTimes.length < WINDOW_SIZE)
        {
            frameTimes.push(elapsed);
            frameTimeSum += elapsed;
        }
        else
        {
            frameTimeSum -= frameTimes[frameTimeIndex];
            frameTimes[frameTimeIndex] = elapsed;
            frameTimeSum += elapsed;
            frameTimeIndex = (frameTimeIndex + 1) % WINDOW_SIZE;
        }
        if (frameTimes.length < 10) return;

        var avgElapsed = frameTimeSum / frameTimes.length;
        var avgFps = avgElapsed > 0 ? (1.0 / avgElapsed) : 999;

        // Un límite intencional bajo no debe provocar degradación si el rendimiento cumple ese objetivo.
        var expectedFps = !ClientPrefs.vsync && ClientPrefs.framerate > 0 && ClientPrefs.framerate < 1000
            ? ClientPrefs.framerate : 0;
        var reduceThreshold = expectedFps > 0 ? Math.min(FPS_DROP_TO_REDUCED, expectedFps * 0.85) : FPS_DROP_TO_REDUCED;
        var minimalThreshold = expectedFps > 0 ? Math.min(FPS_DROP_TO_MINIMAL, expectedFps * 0.55) : FPS_DROP_TO_MINIMAL;
        var recoverReducedThreshold = expectedFps > 0 ? Math.min(FPS_RECOVER_TO_REDUCED, expectedFps * 0.95) : FPS_RECOVER_TO_REDUCED;
        var recoverFullThreshold = expectedFps > 0 ? Math.min(FPS_RECOVER_TO_FULL, expectedFps * 0.98) : FPS_RECOVER_TO_FULL;

        var targetLevel = qualityLevel;
        var isRecovering = false;

        if (qualityLevel == QUALITY_FULL && avgFps < reduceThreshold)
            targetLevel = QUALITY_REDUCED;
        else if (qualityLevel == QUALITY_REDUCED && avgFps < minimalThreshold)
            targetLevel = QUALITY_MINIMAL;
        else if (qualityLevel == QUALITY_MINIMAL && avgFps >= recoverReducedThreshold)
            { targetLevel = QUALITY_REDUCED; isRecovering = true; }
        else if (qualityLevel == QUALITY_REDUCED && avgFps >= recoverFullThreshold)
            { targetLevel = QUALITY_FULL; isRecovering = true; }

        if (targetLevel != qualityLevel)
        {
            if (targetLevel != pendingLevel)
            {
                pendingLevel = targetLevel;
                timeInCondition = 0;
            }
            timeInCondition += elapsed;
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

    public static inline function isFullQuality():Bool return qualityLevel == QUALITY_FULL;
    public static inline function isReducedOrWorse():Bool return qualityLevel >= QUALITY_REDUCED;
    public static inline function isMinimal():Bool return qualityLevel == QUALITY_MINIMAL;

    /** La resolución de cámara permanece nativa: cacheAsBitmapMatrix también transforma límites y puede recortar gameplay. */
    public static inline function getRenderScale():Float
        return 1.0;

    /** Tope de sprites Lua vivos por prefijo (los de la canción que el mod no borra); baja con el nivel de calidad por FPS promedio. */
    public static inline function maxSpritesPerPrefix():Int
        return switch (qualityLevel) { case 0: 30; case 1: 20; default: 10; };

    /** Tope de tweens de scripts activos a la vez; pasado el tope, los tweens sin onTweenCompleted se aplican directo al valor final. */
    public static inline function maxLuaTweens():Int
        return switch (qualityLevel) { case 0: 220; case 1: 140; default: 80; };

    public static function getParticleScale():Float
    {
        return switch (qualityLevel)
        {
            case 0: 1.0;
            case 1: 0.6;
            default: 0.3;
        };
    }

    /** Empieza a medir con el nivel vigente cuando cambia el coste de renderizado. */
    public static function resetSampling():Void
    {
        frameTimes.resize(0);
        frameTimeIndex = 0;
        frameTimeSum = 0;
        pendingLevel = -1;
        timeInCondition = 0;
    }

    public static function reset():Void
    {
        resetSampling();
        var fixed = fixedLevel();
        qualityLevel = fixed >= 0 ? fixed : QUALITY_FULL;
    }
}
