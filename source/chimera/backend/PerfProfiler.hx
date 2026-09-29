package chimera.backend;

import flixel.FlxG;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;

/**
 * Ronda 54: profiler por sección de PlayState.update (OPTIMIZACIÓN DE RENDIMIENTO.txt, sección 4).
 * F10 lo activa/desactiva. Desactivado no cuesta nada más que un if por sección.
 * Muestra promedio y máximo (ms) de las últimas WINDOW frames, y el heap actual.
 * Al salir de PlayState con datos, escribe performance_log.txt junto al ejecutable.
 */
class PerfProfiler
{
    public static inline var SUPER:Int   = 0;
    public static inline var SCRIPTS:Int = 1;
    public static inline var STAGE:Int   = 2;
    public static inline var SPAWN:Int   = 3;
    public static inline var NOTES:Int   = 4;
    public static inline var EVENTS:Int  = 5;
    public static inline var INPUT:Int   = 6;
    public static inline var HUD:Int     = 7;
    public static inline var FRAME:Int   = 8;
    public static inline var SCRIPTS_POST:Int = 9;
    // Sub-secciones (suma por frame de todas las llamadas; max = llamada más cara)
    public static inline var NOTEHIT:Int = 10;
    public static inline var OPPHIT:Int  = 11;
    public static inline var POPUP:Int   = 12;
    // Ronda 55t: draw del estado (CPU: sprites, cámaras y pasadas de shaders de cámara). La GPU no se mide.
    public static inline var DRAW:Int    = 13;
    static inline var COUNT:Int  = 14;
    static var realFrameSum:Float = 0;
    static var realFrameMax:Float = 0;
    static inline var WINDOW:Int = 60;

    static var NAMES:Array<String> = ["super.update", "scripts onUpdate", "stage script", "spawnNotes", "updateNotes", "eventos", "input/holds", "updateHUD", "FRAME total", "scripts onUpdatePost", " > noteHit (bot)", " > opponentNoteHit", " > popUpScore", "draw (render CPU)"];

    public static var enabled(default, null):Bool = false;

    static var starts:Array<Float> = [for (i in 0...COUNT) 0.0];
    static var sums:Array<Float>   = [for (i in 0...COUNT) 0.0];
    static var maxs:Array<Float>   = [for (i in 0...COUNT) 0.0];
    static var frames:Int = 0;
    static var text:FlxText = null;
    static var logLines:Array<String> = [];
    static var scriptSums:Map<String, Float> = new Map();
    static var scriptMaxs:Map<String, Float> = new Map();

    // Ronda 99: detector de tirones. El promedio/máximo de 60 frames esconde un congelamiento aislado
    // (y se pierde si ocurre entre dos ventanas). Cada frame cuyo tiempo real supera max(25 ms, 2x el
    // promedio) se registra con el desglose del frame que lo causó: update, draw y "fuera" (GPU/vsync,
    // GC, disco, SO). Si el heap bajó entre frames, corrió una recolección del GC.
    static var cur:Array<Float>     = [for (i in 0...COUNT) 0.0];
    static var prevUpd:Array<Float> = [for (i in 0...COUNT) 0.0];
    static var hitches:Array<String> = [];
    static var avgReal:Float = 16.7;
    static var lastHeap:Float = -1;
    static var hitchCount:Int = 0;
    static var lastStamp:Float = -1;
    // Ronda 107: objeto más caro del draw (lo informa PlayState._drawProfiled); se rota junto con cur[DRAW].
    static var drawTopName:String = null;
    static var drawTopMs:Float = 0;
    public static function noteDrawTop(name:String, ms:Float):Void
    {
        if (ms > drawTopMs) { drawTopMs = ms; drawTopName = name; }
    }

    /** Tiempo por script de cada llamada (lo llama HScriptManager.call). */
    public static function addScriptTime(id:String, ms:Float):Void
    {
        var sum = scriptSums.get(id);
        scriptSums.set(id, (sum == null ? 0 : sum) + ms);
        var mx = scriptMaxs.get(id);
        if (mx == null || ms > mx) scriptMaxs.set(id, ms);
    }

    public static function toggle(?cam:flixel.FlxCamera):Void
    {
        enabled = !enabled;
        resetWindow();
        if (enabled)
        {
            if (text == null || !text.exists)
            {
                text = new FlxText(10, 60, 0, "", 14);
                text.setBorderStyle(FlxTextBorderStyle.OUTLINE, FlxColor.BLACK, 1);
                text.scrollFactor.set();
            }
            if (cam != null) text.cameras = [cam];
            if (FlxG.state != null && FlxG.state.members.indexOf(text) == -1) FlxG.state.add(text);
            text.visible = true;
            text.text = "[PerfProfiler] midiendo...";
        }
        else if (text != null) text.visible = false;
        trace('[PerfProfiler] ' + (enabled ? "activado" : "desactivado"));
    }

    public static inline function begin(section:Int):Void
    {
        if (enabled) starts[section] = haxe.Timer.stamp();
    }

    public static inline function end(section:Int):Void
    {
        if (enabled) record(section);
    }

    static function record(section:Int):Void
    {
        var ms = (haxe.Timer.stamp() - starts[section]) * 1000;
        sums[section] += ms;
        if (ms > maxs[section]) maxs[section] = ms;
        cur[section] += ms;
        if (section == FRAME)
        {
            // Ronda 102: tiempo real con reloj propio; FlxG.elapsed está topado en FlxG.maxElapsed (100 ms)
            // y todos los tirones grandes se veían como "100ms".
            var nowStamp:Float = haxe.Timer.stamp();
            var real:Float = (lastStamp > 0) ? (nowStamp - lastStamp) * 1000 : FlxG.elapsed * 1000;
            lastStamp = nowStamp;
            if (real > 2000) real = FlxG.elapsed * 1000; // pausa/cambio de estado, no un tirón
            checkHitch(real);
            realFrameSum += real;
            if (real > realFrameMax) realFrameMax = real;
            frames++;
            if (frames >= WINDOW) flush();
        }
    }

    static var lastGraphicCount:Int = -1;
    static var _seenKeys:Map<String, Bool> = new Map();

    static function graphicCount():Int
    {
        var n = 0;
        try { @:privateAccess for (k in flixel.FlxG.bitmap._cache.keys()) n++; } catch (e:Dynamic) {}
        return n;
    }

    /** Claves (y tamaño) de gráficos que no estaban vistos antes. */
    static function newestGraphics(max:Int):String
    {
        var out:Array<String> = [];
        try
        {
            @:privateAccess for (k => g in flixel.FlxG.bitmap._cache)
            {
                if (_seenKeys.exists(k)) continue;
                _seenKeys.set(k, true);
                if (out.length < 3 && g != null && g.bitmap != null) out.push(haxe.io.Path.withoutDirectory(k) + ' ' + g.bitmap.width + 'x' + g.bitmap.height);
            }
        }
        catch (e:Dynamic) {}
        return out.join(', ');
    }

    static function checkHitch(real:Float):Void
    {
        // El elapsed de este frame cubre el update y el draw del frame ANTERIOR (+ GPU/present).
        var upd:Float = prevUpd[FRAME];
        var drw:Float = cur[DRAW];
        var heapNow:Float = -1;
        // MEM_INFO_CURRENT (2): incluye la basura aún no recolectada -> cae de golpe cuando corre el GC.
        #if cpp heapNow = cpp.vm.Gc.memInfo64(2) / 1024 / 1024; #end
        var threshold:Float = Math.max(25, avgReal * 2);
        if (real > threshold && frames > 0)
        {
            hitchCount++;
            var line = new StringBuf();
            line.add('HITCH t=' + round2(Conductor.songPosition / 1000) + 's ' + Math.round(real) + 'ms | update ' + round2(upd)
                + ' draw ' + round2(drw) + ' fuera ' + round2(Math.max(0, real - upd - drw)));
            if (lastHeap > 0 && heapNow > 0 && lastHeap - heapNow > 4) line.add(' | GC -' + Math.round(lastHeap - heapNow) + 'MB');
            if (heapNow > 0) line.add(' | heap ' + Math.round(heapNow) + 'MB');
            // Ronda 158: gráficos nuevos en caché desde el frame anterior (carga + subida a GPU en ese frame)
            var gc = graphicCount();
            if (lastGraphicCount >= 0 && gc > lastGraphicCount) line.add(' | +' + (gc - lastGraphicCount) + ' textura(s) nueva(s): ' + newestGraphics(gc - lastGraphicCount));
            if (drw >= 10 && drawTopName != null) line.add(' | objeto: ' + drawTopName + ' ' + round2(drawTopMs));
            // Sección más cara de ese update
            var best:Int = -1;
            for (i in 0...COUNT) if (i != FRAME && i != DRAW && (best == -1 || prevUpd[i] > prevUpd[best])) best = i;
            if (best >= 0 && prevUpd[best] >= 1) line.add(' | top: ' + StringTools.trim(NAMES[best]) + ' ' + round2(prevUpd[best]));
            var str = line.toString();
            hitches.push(str);
            if (hitches.length > 6) hitches.shift();
            if (logLines.length < 2000) logLines.push(str);
        }
        else avgReal = avgReal * 0.95 + real * 0.05; // los tirones no suben el promedio de referencia
        lastHeap = heapNow;
        var gcNow = graphicCount();
        if (gcNow != lastGraphicCount) { if (lastGraphicCount < 0 || !(real > Math.max(25, avgReal * 2))) newestGraphics(0); }
        lastGraphicCount = gcNow;
        drawTopName = null; drawTopMs = 0;
        for (i in 0...COUNT) { prevUpd[i] = cur[i]; cur[i] = 0; }
    }

    static function flush():Void
    {
        var buf = new StringBuf();
        buf.add('[F10] ms prom/max (${WINDOW} frames)\n');
        for (i in 0...COUNT)
            buf.add(NAMES[i] + ": " + round2(sums[i] / frames) + " / " + round2(maxs[i]) + "\n");
        // Tiempo real entre frames (update + draw + GPU/vsync + resto del motor): si es mucho mayor que
        // FRAME total + draw, el costo está fuera de lo medido (GPU, vsync o límite de FPS).
        buf.add("frame real (elapsed): " + round2(realFrameSum / frames) + " / " + round2(realFrameMax) + "  (" + Math.round(1000 / Math.max(0.001, realFrameSum / frames)) + " fps)\n");
        var ids = [for (k in scriptSums.keys()) k];
        if (ids.length > 0)
        {
            ids.sort(function(a, b) { var d = scriptSums.get(b) - scriptSums.get(a); return d > 0 ? 1 : (d < 0 ? -1 : 0); });
            buf.add("-- top scripts (todos los callbacks) --\n");
            for (i in 0...Std.int(Math.min(6, ids.length)))
                buf.add(ids[i] + ": " + round2(scriptSums.get(ids[i]) / frames) + " / " + round2(scriptMaxs.get(ids[i])) + "\n");
        }
        #if cpp
        // memInfo(0) = en uso, memInfo(1) = reservado por el GC (incluye espacio libre).
        buf.add("heap MB usado/reservado: " + round2(cpp.vm.Gc.memInfo(0) / 1024 / 1024) + " / " + round2(cpp.vm.Gc.memInfo(1) / 1024 / 1024) + "\n");
        #end
        if (hitches.length > 0)
        {
            buf.add('-- tirones (' + hitchCount + ' total, >max(25ms, 2x prom)) --\n');
            for (h in hitches) buf.add(h + "\n");
        }
        var out = buf.toString();
        if (text != null && text.exists) text.text = out;
        if (logLines.length < 2000) logLines.push('t=' + round2(Conductor.songPosition / 1000) + 's\n' + out);
        resetWindow();
    }

    static function resetWindow():Void
    {
        for (i in 0...COUNT) { sums[i] = 0; maxs[i] = 0; }
        frames = 0;
        realFrameSum = 0; realFrameMax = 0;
        if (!enabled) { hitches = []; hitchCount = 0; lastHeap = -1; avgReal = 16.7; lastStamp = -1; }
        scriptSums.clear();
        scriptMaxs.clear();
    }

    static inline function round2(v:Float):Float return Math.round(v * 100) / 100;

    /** Llamar al destruir PlayState. Escribe el log si hubo mediciones y libera el texto. */
    public static function onStateDestroy(songName:String):Void
    {
        #if sys
        if (logLines.length > 0)
        {
            try { sys.io.File.saveContent('performance_log.txt', '[PerfProfiler] $songName\n\n' + logLines.join("\n")); }
            catch (e:Dynamic) { trace('[PerfProfiler] No se pudo escribir performance_log.txt: $e'); }
        }
        #end
        logLines = [];
        hitches = []; hitchCount = 0; lastHeap = -1; avgReal = 16.7; lastStamp = -1;
        text = null;
        resetWindow();
    }
}
