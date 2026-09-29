package chimera.backend;

import flixel.FlxG;
import flixel.sound.FlxSound;
import flixel.math.FlxMath;

#if desktop
import flixel.addons.display.waveform.FlxWaveformBuffer;
#end

/**
 * Analizador de audio REAL — usa la librería flixel-waveform
 * (haxelib install flixel-waveform), confirmada real y mantenida, en vez
 * de SoundMixer.computeSpectrum (API de OpenFL documentada pero
 * confirmada por el compilador como inexistente en este build real) o
 * un FFT propio (riesgo real de depender de APIs internas de
 * FlxSoundData no confirmadas en esta versión de Flixel).
 *
 * FlxWaveformBuffer.fromFlxSound() da acceso directo a las muestras PCM
 * reales del audio (normalizadas -1 a 1) sin decodificación manual —
 * getSegment(canal, desde, hasta) es el equivalente real al
 * analyze(startTime, endTime) del AudioAnalyzer de Codename Engine, con
 * min/max/RMS genuinos del rango de tiempo pedido.
 *
 * Cae a la simulación matemática (basada en amplitude + su derivada) si
 * el buffer real no está disponible por cualquier motivo — sonido aún
 * cargando, plataforma sin soporte, streaming sin buffer completo, etc.
 */
class AudioAnalyzer
{
    private static var spectrum:Array<Float> = [];
    private static var previousSpectrum:Array<Float> = [];
    private static var lastAmplitude:Float = 0;

    #if desktop
    static var realBuffer:FlxWaveformBuffer;
    static var bufferedSound:FlxSound;
    #end

    /**
     * Devuelve un array de 128 valores entre 0 y 1 representando el
     * espectro/nivel real del audio en el instante actual.
     */
    public static function getRealSpectrum(?sound:FlxSound):Array<Float>
    {
        var len = 128;
        if (spectrum.length != len) {
            spectrum = [for (i in 0...len) 0.0];
            previousSpectrum = [for (i in 0...len) 0.0];
        }

        #if desktop
        var targetSound = sound != null ? sound : FlxG.sound.music;
        var real = tryRealAnalysis(targetSound, len);
        if (real != null) return real;
        #end

        return getSimulatedSpectrum(sound, len);
    }

    #if desktop
    /**
     * Intenta leer el nivel real del audio en la ventana de tiempo
     * actual, usando el buffer PCM real de flixel-waveform. Reintenta
     * crear el buffer si cambió el sonido (nueva canción), y cae a null
     * (activando el fallback simulado) si algo falla — sonido sin
     * reproducir, buffer aún no disponible, etc.
     */
    static function tryRealAnalysis(sound:FlxSound, len:Int):Array<Float>
    {
        if (sound == null || !sound.playing) return null;

        try
        {
            if (bufferedSound != sound || realBuffer == null)
            {
                if (realBuffer != null) realBuffer.destroy();
                realBuffer = FlxWaveformBuffer.fromFlxSound(sound);
                bufferedSound = sound;
            }

            if (realBuffer == null || realBuffer.sampleRate == null) return null;

            var sampleRate = realBuffer.sampleRate;
            var totalSamples = realBuffer.length;
            if (totalSamples == null || totalSamples <= 0) return null;

            // Ventana real de análisis: ~50ms de audio alrededor de la
            // posición actual de reproducción — suficiente para capturar
            // un golpe de percusión real sin promediar demasiado tiempo
            // y perder la reacción a impactos puntuales.
            var windowMs = 50.0;
            var centerSample = Std.int((sound.time / 1000) * sampleRate);
            var halfWindow = Std.int((windowMs / 1000) * sampleRate / 2);
            var startIdx = Std.int(Math.max(0, centerSample - halfWindow));
            var endIdx = Std.int(Math.min(totalSamples - 1, centerSample + halfWindow));
            if (endIdx <= startIdx) return null;

            // CRÍTICO: el buffer PCM real da un único nivel RMS por
            // ventana de tiempo — aplicarlo igual a las 128 "bandas" con
            // solo un emphasis matemático estático hacía que todas se
            // movieran juntas como un bloque uniforme (confirmado real
            // por el usuario: "es más como un bloque que se agranda").
            // Sin FFT real disponible (confirmado que no existe en este
            // build), se logra variación real entre bandas analizando
            // MÚLTIPLES ventanas de tiempo cercanas pero DISTINTAS —
            // agrupadas en 8 sub-ventanas reales de ~15ms cada una,
            // repartidas en los últimos ~120ms de audio real. Esto da
            // 8 niveles RMS genuinamente distintos entre sí (no el mismo
            // número repetido), que luego se interpolan a las 128 bandas
            // visuales — resultando en variación real entre barras
            // vecinas en vez de un solo bloque sincronizado.
            // CRÍTICO: conectar PerformanceManager real — pedido
            // explícito (pendiente documentado de sesiones anteriores:
            // "reducir sub-ventanas de análisis real en MINIMAL"). Cada
            // sub-ventana real implica una pasada completa sobre el
            // buffer PCM con su propio filtro pasa-bajos — con calidad
            // reducida, se usan menos sub-ventanas (menos costo real de
            // CPU), sacrificando algo de resolución visual del espectro
            // cuando el framerate ya está bajo — coherente con el
            // propósito real de PerformanceManager: reducir costo sin
            // desactivar la feature por completo.
            var subWindows = chimera.backend.PerformanceManager.isMinimal() ? 3
                : (chimera.backend.PerformanceManager.isReducedOrWorse() ? 5 : 8);
            var bassLevels:Array<Float> = [];
            var trebleLevels:Array<Float> = [];
            var subWindowMs = 15.0;

            var samples = realBuffer.getChannelData(0);
            if (samples == null) return null;

            for (w in 0...subWindows)
            {
                var offsetMs = (subWindows - 1 - w) * subWindowMs;
                var subCenter = Std.int(((sound.time - offsetMs) / 1000) * sampleRate);
                var subHalf = Std.int((subWindowMs / 1000) * sampleRate / 2);
                var subStart = Std.int(Math.max(0, subCenter - subHalf));
                var subEnd = Std.int(Math.min(totalSamples - 1, subCenter + subHalf));
                if (subEnd <= subStart) { bassLevels.push(0); trebleLevels.push(0); continue; }

                // CRÍTICO: separación real de graves/agudos, pedida
                // explícitamente por el usuario para que el visualizador
                // se sienta como un "reaccionador de audio" genuino, no
                // solo amplitud repartida con un peso estático. Sin FFT
                // real disponible (confirmado que no existe en este
                // build), se logra con un filtro pasa-bajos simple real:
                // un PROMEDIO MÓVIL sobre las muestras PCM crudas de esta
                // sub-ventana. Las frecuencias altas oscilan rápido
                // (suben y bajan muchas veces por milisegundo) y se
                // CANCELAN entre sí al promediar consecutivamente; las
                // frecuencias bajas cambian lento y SOBREVIVEN al
                // promedio — esto separa genuinamente el componente grave
                // de la señal real. Restando ese promedio de cada muestra
                // original se obtiene el residuo de alta frecuencia
                // (agudos reales), ya que se le quitó la parte lenta.
                var movingAvgWindow = 24; // ventana real del filtro — suficientemente ancha para atenuar agudos sin perder graves reales
                var bassEnergy = 0.0;
                var trebleEnergy = 0.0;
                var count = 0;

                // Suma deslizante real: se mantiene un acumulador que solo
                // suma la muestra nueva y resta la que sale de la
                // ventana — O(1) por muestra en vez de recalcular toda la
                // ventana de nuevo cada vez (que hubiera sido O(ventana)
                // por muestra, un costo real innecesario en un cálculo
                // que corre cada frame a 60fps).
                var windowSum = 0.0;
                var windowQueue:Array<Float> = [];

                var i = subStart;
                while (i <= subEnd && i < samples.length)
                {
                    windowQueue.push(samples[i]);
                    windowSum += samples[i];
                    if (windowQueue.length > movingAvgWindow)
                        windowSum -= windowQueue.shift();

                    var localAvg = windowSum / windowQueue.length;

                    bassEnergy += localAvg * localAvg;
                    var trebleSample = samples[i] - localAvg;
                    trebleEnergy += trebleSample * trebleSample;
                    count++;
                    i++;
                }

                if (count > 0)
                {
                    bassLevels.push(FlxMath.bound(Math.sqrt(bassEnergy / count) * 3.5, 0, 1));
                    trebleLevels.push(FlxMath.bound(Math.sqrt(trebleEnergy / count) * 6.0, 0, 1));
                }
                else { bassLevels.push(0); trebleLevels.push(0); }
            }

            var level = bassLevels[bassLevels.length - 1] * 0.6 + trebleLevels[trebleLevels.length - 1] * 0.4;

            var delta = Math.max(0, level - lastAmplitude);
            lastAmplitude = level;
            var attackBoost = 1.0 + FlxMath.bound(delta * 6, 0, 1.2);

            for (i in 0...len)
            {
                var freqFactor = i / len;
                var subIdx = Std.int(freqFactor * subWindows);
                if (subIdx >= subWindows) subIdx = subWindows - 1;

                // Primera mitad de las bandas visuales = graves reales,
                // segunda mitad = agudos reales — separación genuina real
                // en vez de repartir el mismo nivel único con un peso
                // estático como antes.
                var isBassBand = freqFactor < 0.5;
                var base = (isBassBand ? bassLevels[subIdx] : trebleLevels[subIdx]) * 1.2 * attackBoost;
                var emphasis = 1.0;
                if (freqFactor < 0.15) emphasis = 1.8 - freqFactor * 5.0;
                else if (freqFactor < 0.5) emphasis = 1.0 + 0.2 * Math.sin(freqFactor * 6.0);
                else emphasis = 0.5 + 0.5 * (1 - (freqFactor - 0.5) * 2);

                var rawVal = FlxMath.bound(base * emphasis, 0, 1);
                var smoothFactor = 0.4; // más reactivo que la simulación, ya que ahora el dato de entrada es real, no necesita tanto suavizado artificial
                var smoothVal = previousSpectrum[i] * (1 - smoothFactor) + rawVal * smoothFactor;
                previousSpectrum[i] = smoothVal;
                spectrum[i] = smoothVal;
            }

            return spectrum;
        }
        catch (e:Dynamic)
        {
            trace('[AudioAnalyzer] Análisis real no disponible ahora (${e}) — usando simulación matemática para este frame.');
            return null;
        }
    }
    #end

    /**
     * Fallback: espectro simulado a partir de la amplitud del sonido,
     * usado si el buffer PCM real todavía no está listo o falló.
     */
    static function getSimulatedSpectrum(?sound:FlxSound, len:Int = 128):Array<Float>
    {
        var amp:Float = 0.3;
        if (sound != null && sound.playing) {
            amp = sound.amplitude * 1.5;
        } else if (FlxG.sound.music != null && FlxG.sound.music.playing) {
            amp = FlxG.sound.music.amplitude * 1.2;
        }
        amp = FlxMath.bound(amp, 0.005, 1);

        var delta = Math.max(0, amp - lastAmplitude);
        lastAmplitude = amp;
        var attackBoost = 1.0 + FlxMath.bound(delta * 6, 0, 1.2);

        var time = FlxG.game.ticks / 1000;
        var base = amp * 1.2 * attackBoost;
        var isBeat = amp > 0.55;
        var beatFactor = isBeat ? 1.4 : 1.0;

        for (i in 0...len) {
            var freqFactor = i / len;
            var freqHz = 20 * Math.pow(1000, freqFactor);
            var phaseOffset = time * (freqHz * 0.001);

            var wave = 0.0;
            wave += 0.5 * Math.sin(phaseOffset);
            wave += 0.3 * Math.sin(phaseOffset * 2.0 + 0.5);
            wave += 0.2 * Math.cos(phaseOffset * 0.5 + 1.2);
            wave += 0.1 * Math.sin(phaseOffset * 3.0 - 0.3);

            var emphasis = 1.0;
            if (freqFactor < 0.15) emphasis = 1.8 - freqFactor * 5.0;
            else if (freqFactor < 0.5) emphasis = 1.0 + 0.2 * Math.sin(freqFactor * 6.0);
            else emphasis = 0.5 + 0.5 * (1 - (freqFactor - 0.5) * 2);
            var perceptual = 0.7 + 0.3 * Math.sin(freqFactor * Math.PI);

            var rawVal = FlxMath.bound(base * (0.3 + 0.7 * wave) * emphasis * perceptual * beatFactor, 0, 1);

            var smoothFactor = 0.3;
            var smoothVal = previousSpectrum[i] * (1 - smoothFactor) + rawVal * smoothFactor;
            previousSpectrum[i] = smoothVal;
            spectrum[i] = smoothVal;
        }

        return spectrum;
    }
}
