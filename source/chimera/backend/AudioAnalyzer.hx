package chimera.backend;

import flixel.FlxG;
import flixel.sound.FlxSound;
import flixel.math.FlxMath;

#if desktop
import flixel.addons.display.waveform.FlxWaveformBuffer;
import haxe.io.Bytes;
import lime.media.AudioBuffer;
import lime.utils.Float32Array;
#end

/**
 * Niveles de audio desde el PCM de flixel-waveform (FlxWaveformBuffer.getSegment equivale a analyze(start, end)
 * de Codename). Si el buffer no está disponible cae a un espectro simulado con la amplitud.
 */
class AudioAnalyzer
{
    private static var spectrum:Array<Float> = [];
    private static var previousSpectrum:Array<Float> = [];
    private static var lastAmplitude:Float = 0;
    private static var bassLevels:Array<Float> = [for (_ in 0...8) 0.0];
    private static var trebleLevels:Array<Float> = [for (_ in 0...8) 0.0];
    private static var windowQueue:Array<Float> = [for (_ in 0...24) 0.0];
    private static var lastAnalysisError:String = null;

    #if desktop
    static var realBuffer:FlxWaveformBuffer;
    static var bufferedSound:FlxSound;
    static var lastAnalyzedSoundTime:Float = -1000;
    static var bass = new InstrumentalBassDetector();
    static var bassSound:FlxSound;
    static var bassBuffer:AudioBuffer;
    static var bassRetryAt:Float = -1;
    static inline var MIN_ANALYSIS_INTERVAL_MS:Float = 30.0;
    #end

    /** 128 valores entre 0 y 1 con el nivel del audio en el instante actual. */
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

    public static function getInstrumentalBass():Float
    {
        #if desktop
        if (updateInstrumentalBass()) return bass.level;
        #end
        return 0;
    }

    /** Instante del último ataque en ms de la instrumental. -1 antes del primero, -2 sin PCM. */
    public static function getInstrumentalBassOnsetTime():Float
    {
        #if desktop
        if (updateInstrumentalBass()) return bass.onsetTime;
        #end
        return -2;
    }

    /** Edad del ataque medida con el reloj de la instrumental. Comparte el análisis con las otras consultas. */
    public static function getInstrumentalBassOnsetAge():Float
    {
        #if desktop
        if (updateInstrumentalBass() && bass.onsetTime >= 0)
            return Math.max(0, bassSound.time - bass.onsetTime);
        #end
        return -1;
    }

    public static function clearInstrumentalBass():Void
    {
        #if desktop
        bass.clear();
        if (bassSound != null && bufferedSound == bassSound)
        {
            if (realBuffer != null) realBuffer.destroy();
            realBuffer = null;
            bufferedSound = null;
        }
        bassSound = null;
        bassBuffer = null;
        bassRetryAt = -1;
        #end
    }

    #if desktop
    static function updateInstrumentalBass():Bool
    {
        var sound = AudioManager.musicChannel;
        if (sound == null || !sound.playing) return false;
        try
        {
            var time = sound.time;
            if (!Math.isFinite(time) || time < 0) return false;
            @:privateAccess var buffer:AudioBuffer = sound._channel?.__audioSource?.buffer;
            @:privateAccess if (buffer == null) buffer = sound._sound?.__buffer;
            if (bassSound != sound || bassBuffer != buffer)
            {
                clearInstrumentalBass();
                bassSound = sound;
                bassBuffer = buffer;
            }
            if (!bass.ready && (bassRetryAt < 0 || time >= bassRetryAt || time < bassRetryAt - 450))
            {
                bassRetryAt = time + 450;
                if (!bass.bindPCM(buffer))
                {
                    var fallback = waveformFor(sound);
                    if (fallback != null) bass.bindWaveform(fallback);
                }
            }
            if (!bass.ready) return false;
            bass.update(time);
            return true;
        }
        catch (_:Dynamic) {}
        return false;
    }

    static function waveformFor(sound:FlxSound):FlxWaveformBuffer
    {
        if (bufferedSound != sound || realBuffer == null)
        {
            if (realBuffer != null) realBuffer.destroy();
            realBuffer = FlxWaveformBuffer.fromFlxSound(sound);
            bufferedSound = sound;
            lastAnalyzedSoundTime = -1000;
        }
        return realBuffer;
    }

    /**
     * Devuelve null (y se usa el espectro simulado) si el sonido no suena o el buffer PCM no está listo.
     * Recrea el buffer cuando cambia el sonido.
     */
    static function tryRealAnalysis(sound:FlxSound, len:Int):Array<Float>
    {
        if (sound == null || !sound.playing) return null;

        try
        {
            if (waveformFor(sound) == null || realBuffer.sampleRate == null) return null;

            // Varias visualizaciones consultan la misma música. Un espectro a 30 Hz
            // evita volver a recorrer el PCM a 60/120 Hz y mantiene una respuesta rápida.
            var soundTime = sound.time;
            if (soundTime >= lastAnalyzedSoundTime && soundTime - lastAnalyzedSoundTime < MIN_ANALYSIS_INTERVAL_MS)
                return spectrum;

            var sampleRate = realBuffer.sampleRate;
            var totalSamples = realBuffer.length;
            if (totalSamples == null || totalSamples <= 0) return null;

            var windowMs = 50.0;
            var centerSample = Std.int((sound.time / 1000) * sampleRate);
            var halfWindow = Std.int((windowMs / 1000) * sampleRate / 2);
            var startIdx = Std.int(Math.max(0, centerSample - halfWindow));
            var endIdx = Std.int(Math.min(totalSamples - 1, centerSample + halfWindow));
            if (endIdx <= startIdx) return null;

            // Sin FFT: un RMS por sub-ventana (~15 ms cada una) interpolado a las 128 bandas, para que no se muevan en bloque.
            // Cada sub-ventana es una pasada completa sobre el PCM; con calidad reducida se usan menos.
            var subWindows = chimera.backend.PerformanceManager.isMinimal() ? 3
                : (chimera.backend.PerformanceManager.isReducedOrWorse() ? 5 : 8);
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
                if (subEnd <= subStart) { bassLevels[w] = 0; trebleLevels[w] = 0; continue; }

                // Separación graves/agudos sin FFT: el promedio móvil de las muestras actúa de pasa-bajos (graves);
                // la muestra menos ese promedio es el residuo de alta frecuencia (agudos).
                var movingAvgWindow = 24; // muestras del promedio móvil: atenúa agudos sin perder graves
                var bassEnergy = 0.0;
                var trebleEnergy = 0.0;
                var count = 0;

                var windowSum = 0.0;
                var queueCount = 0;
                var queueIndex = 0;

                var i = subStart;
                while (i <= subEnd && i < samples.length)
                {
                    var sample = samples[i];
                    if (queueCount == movingAvgWindow)
                        windowSum -= windowQueue[queueIndex];
                    else
                        queueCount++;
                    windowQueue[queueIndex] = sample;
                    windowSum += sample;
                    queueIndex++;
                    if (queueIndex == movingAvgWindow) queueIndex = 0;

                    var localAvg = windowSum / queueCount;

                    bassEnergy += localAvg * localAvg;
                    var trebleSample = sample - localAvg;
                    trebleEnergy += trebleSample * trebleSample;
                    count++;
                    i++;
                }

                if (count > 0)
                {
                    bassLevels[w] = FlxMath.bound(Math.sqrt(bassEnergy / count) * 3.5, 0, 1);
                    trebleLevels[w] = FlxMath.bound(Math.sqrt(trebleEnergy / count) * 6.0, 0, 1);
                }
                else { bassLevels[w] = 0; trebleLevels[w] = 0; }
            }

            var level = bassLevels[subWindows - 1] * 0.6 + trebleLevels[subWindows - 1] * 0.4;

            var delta = Math.max(0, level - lastAmplitude);
            lastAmplitude = level;
            var attackBoost = 1.0 + FlxMath.bound(delta * 6, 0, 1.2);

            for (i in 0...len)
            {
                var freqFactor = i / len;
                var subIdx = Std.int(freqFactor * subWindows);
                if (subIdx >= subWindows) subIdx = subWindows - 1;

                var isBassBand = freqFactor < 0.5;
                var base = (isBassBand ? bassLevels[subIdx] : trebleLevels[subIdx]) * 1.2 * attackBoost;
                var emphasis = 1.0;
                if (freqFactor < 0.15) emphasis = 1.8 - freqFactor * 5.0;
                else if (freqFactor < 0.5) emphasis = 1.0 + 0.2 * Math.sin(freqFactor * 6.0);
                else emphasis = 0.5 + 0.5 * (1 - (freqFactor - 0.5) * 2);

                var rawVal = FlxMath.bound(base * emphasis, 0, 1);
                var smoothFactor = 0.4;
                var smoothVal = previousSpectrum[i] * (1 - smoothFactor) + rawVal * smoothFactor;
                previousSpectrum[i] = smoothVal;
                spectrum[i] = smoothVal;
            }

            lastAnalyzedSoundTime = soundTime;
            return spectrum;
        }
        catch (e:Dynamic)
        {
            var error = Std.string(e);
            if (lastAnalysisError != error)
            {
                lastAnalysisError = error;
                trace('[AudioAnalyzer] Análisis real no disponible (${error}) — usando simulación matemática.');
            }
            return null;
        }
    }
    #end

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

#if desktop
private class InstrumentalBassDetector
{
    public var ready(default, null) = false;
    public var level(default, null):Float = 0;
    public var onsetTime(default, null):Float = -1;

    var pcm:Bytes;
    var left:Float32Array;
    var right:Float32Array;
    var sampleRate:Float;
    var frameCount:Int;
    var channels:Int;
    var bytesPerSample:Int;
    var stride:Int;
    var hopSamples:Int;
    var cursor:Int;
    var hopCount:Int;
    var hopPower:Float;
    final powerWindow:Array<Float> = [0, 0, 0, 0];
    var powerSum:Float;
    var hopSubPower:Float;
    final subWindow:Array<Float> = [0, 0, 0, 0];
    var subSum:Float;
    var powerIndex:Int;
    var dcL:Float;
    var dcR:Float;
    var lowL:Float;
    var lowR:Float;
    var bandL:Float;
    var bandR:Float;
    var subL:Float;
    var subR:Float;
    var subWeight:Float;
    var highPassWeight:Float;
    var lowPassWeight:Float;
    var fast:Float;
    var baseline:Float;
    var lastTime:Float = -1;
    var armed:Bool;
    var retriggerPeak:Float;
    var retriggerValley:Float;

    public function new() {}

    public function clear():Void
    {
        ready = false;
        pcm = null;
        left = null;
        right = null;
        level = 0;
        onsetTime = -1;
        lastTime = -1;
    }

    public function bindPCM(buffer:AudioBuffer):Bool
    {
        if (buffer == null || buffer.data == null || buffer.sampleRate <= 0
            || (buffer.bitsPerSample != 8 && buffer.bitsPerSample != 16)
            || (buffer.channels != 1 && buffer.channels != 2)) return false;
        var bytes = buffer.data.toBytes();
        channels = buffer.channels;
        bytesPerSample = buffer.bitsPerSample >> 3;
        var frames = Std.int(bytes.length / (channels * bytesPerSample));
        if (frames < 1) return false;
        pcm = bytes;
        configure(buffer.sampleRate, frames);
        return true;
    }

    public function bindWaveform(buffer:FlxWaveformBuffer):Void
    {
        var rate = buffer.sampleRate;
        if (rate == null || rate <= 0) return;
        var channel = buffer.getChannelData(0);
        if (channel == null || channel.length == 0) return;
        left = channel;
        right = buffer.numChannels == 2 ? buffer.getChannelData(1) : null;
        channels = right != null ? 2 : 1;
        configure(rate, right == null ? left.length : Std.int(Math.min(left.length, right.length)));
    }

    function configure(rate:Float, frames:Int):Void
    {
        sampleRate = rate;
        frameCount = frames;
        stride = Std.int(Math.max(1, Math.floor(rate / 3200)));
        hopSamples = Std.int(Math.max(1, Math.round(rate * 0.004 / stride)));
        highPassWeight = 1 - Math.exp(-2 * Math.PI * 28 * stride / rate);
        lowPassWeight = 1 - Math.exp(-2 * Math.PI * 145 * stride / rate);
        subWeight = 1 - Math.exp(-2 * Math.PI * 88 * stride / rate);
        lastTime = -1;
        ready = frames > 0;
    }

    inline function rawSample(byteIndex:Int):Float
    {
        if (bytesPerSample == 1) return (pcm.get(byteIndex) - 128) / 128.0;
        return ((pcm.getUInt16(byteIndex) << 16) >> 16) / 32768.0;
    }

    function resetAt(frame:Int):Void
    {
        cursor = Std.int(Math.max(0, frame - sampleRate * 0.095));
        hopCount = 0;
        hopPower = hopSubPower = 0;
        powerSum = 0;
        hopSubPower = subSum = subL = subR = 0;
        powerIndex = 0;
        for (i in 0...powerWindow.length) powerWindow[i] = subWindow[i] = 0;
        dcL = dcR = lowL = lowR = bandL = bandR = 0;
        fast = baseline = level = 0;
        onsetTime = -1;
        armed = true;
        retriggerPeak = 0;
        retriggerValley = -1;
    }

    public function update(time:Float):Void
    {
        if (time == lastTime) return;
        var end = Std.int(Math.min(frameCount, time * sampleRate / 1000));
        var discontinuity = lastTime < 0 || time < lastTime - 4 || time - lastTime > 130;
        if (discontinuity) resetAt(end);
        lastTime = time;
        var pcmStereo = channels == 2;
        while (cursor < end)
        {
            var index = cursor * channels * bytesPerSample;
            var a:Float = pcm != null ? rawSample(index) : left[cursor];
            dcL += (a - dcL) * highPassWeight;
            lowL += (a - dcL - lowL) * lowPassWeight;
            bandL += (lowL - bandL) * lowPassWeight;
            var power = bandL * bandL;
            subL += (bandL - subL) * subWeight;
            var subPower = subL * subL;
            // La potencia estéreo conserva graves que se cancelarían al mezclar los canales.
            if (pcmStereo)
            {
                var b:Float = pcm != null ? rawSample(index + bytesPerSample) : right[cursor];
                dcR += (b - dcR) * highPassWeight;
                lowR += (b - dcR - lowR) * lowPassWeight;
                bandR += (lowR - bandR) * lowPassWeight;
                power = (power + bandR * bandR) * 0.5;
                subR += (bandR - subR) * subWeight;
                subPower = (subPower + subR * subR) * 0.5;
            }
            hopPower += power;
            hopSubPower += subPower;
            hopCount++;
            cursor += stride;
            if (hopCount >= hopSamples)
            {
                var stamp = (cursor - stride * hopSamples * 0.5) * 1000 / sampleRate;
                finishHop(stamp, !discontinuity);
            }
        }
    }

    function finishHop(stamp:Float, emit:Bool):Void
    {
        var power = hopPower / hopCount;
        powerSum += power - powerWindow[powerIndex];
        powerWindow[powerIndex] = power;
        var subPower = hopSubPower / hopCount;
        subSum += subPower - subWindow[powerIndex];
        subWindow[powerIndex] = subPower;
        powerIndex = (powerIndex + 1) % powerWindow.length;
        var rms = Math.sqrt(Math.max(0, powerSum / powerWindow.length));
        var previous = fast;
        fast += (rms - fast) * (rms > fast ? 0.44 : 0.15);
        var rise = fast - previous;
        if (fast < baseline * 1.13 || rise < -Math.max(0.004, baseline * 0.085)) armed = true;
        var age = onsetTime < 0 ? Math.POSITIVE_INFINITY : stamp - onsetTime;
        if (age >= 18)
        {
            if (retriggerPeak - fast >= Math.max(0.004, retriggerPeak * 0.20))
                retriggerValley = retriggerValley < 0 ? fast : Math.min(retriggerValley, fast);
            retriggerPeak = Math.max(fast, retriggerPeak * 0.992);
        }
        else retriggerPeak = Math.max(fast, retriggerPeak);
        var primary = armed && fast >= Math.max(0.009, baseline * 1.28 + 0.003)
            && rise >= Math.max(0.0018, baseline * 0.065);
        var retrigger = retriggerValley >= 0
            && fast >= Math.max(0.010, retriggerValley * 1.25 + 0.0025)
            && rise >= Math.max(0.0022, retriggerValley * 0.075);
        // Exige energía de subgrave en la misma ventana del ataque.
        var subDominant = subSum >= powerSum * 0.46;
        if (emit && subDominant && age >= 46 && (primary || retrigger))
        {
            onsetTime = stamp;
            armed = false;
            retriggerPeak = fast;
            retriggerValley = -1;
        }
        baseline += (fast - baseline) * (fast > baseline ? 0.026 : 0.063);
        level = FlxMath.bound(fast * 3.5, 0, 1);
        hopPower = hopSubPower = 0;
        hopCount = 0;
    }
}
#end
