package chimera.backend;

import chimera.states.LoadingState;

/**
 * Pre-carga de scripts de eventos/note types: escanea el chart lookaheadMs hacia adelante y dispara la carga lazy
 * antes de que la música llegue, para que no coincida con el frame en que aparece la nota o el evento.
 */
class SyncGuard
{
    public static var lookaheadMs:Float = 2000;

    // Cursor por tiempo, no por índice: PlayState consume timedEvents/unspawnNotes con shift()
    // y un índice fijo se desfasa.
    static var eventScanTime:Float = Math.NEGATIVE_INFINITY;
    static var scannedEventNames:Map<String, Bool> = new Map();

    public static function reset():Void
    {
        eventScanTime = Math.NEGATIVE_INFINITY;
        scannedEventNames = new Map();
    }

    public static function preloadUpcoming(currentSongPosition:Float, timedEvents:Array<{time:Float, name:String}>, unspawnNotes:Array<chimera.objects.Note>):Void
    {
        var horizon = currentSongPosition + lookaheadMs;

        if (horizon <= eventScanTime) return;

        var i = 0;
        while (i < timedEvents.length && timedEvents[i].time <= horizon)
        {
            var ev = timedEvents[i++];
            if (ev.time <= eventScanTime) continue;
            if (ev.name != null && !scannedEventNames.exists(ev.name))
            {
                scannedEventNames.set(ev.name, true);
                try { LoadingState.loadEventScriptOnDemand(ev.name); }
                catch (e:Dynamic) { trace('[SyncGuard] Error real precargando evento "${ev.name}": $e'); }
            }
        }
        if (horizon > eventScanTime) eventScanTime = horizon;

        // Los note types no se escanean: generateSong ya carga el script de cada uno al construir las notas.
    }
}
