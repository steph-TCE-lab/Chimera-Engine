package chimera.backend;

import chimera.states.LoadingState;

/**
 * Sistema real de pre-carga anticipada para la carga lazy de eventos/
 * note types (pedido explícito del usuario, complementando el cambio a
 * carga on-demand estilo Psych): la carga bajo demanda real, si ocurre
 * EXACTAMENTE en el instante en que la nota/evento aparece, puede
 * introducir un frame de trabajo pesado (leer disco, parsear Lua/
 * HScript) justo cuando la música ya está sonando — perceptible como un
 * salto/lag real puntual.
 *
 * NOTA IMPORTANTE sobre por qué esto NO necesita "corregir" sync: se
 * confirmó que Conductor.songPosition ya se recalcula cada frame real
 * directamente desde AudioManager.getMusicTime() (el audio real sigue
 * sonando en su propio reloj interno, ajeno a cualquier frame lento de
 * Haxe), y que el procesamiento de eventos ya usa un "while" real (no
 * un "if") que procesa TODOS los eventos pendientes en un solo frame si
 * hace falta — ningún evento se "pierde" por un frame lento puntual. El
 * motor ya es auto-corrector en ambos frentes.
 *
 * Lo que SÍ aporta valor real: evitar que la carga ocurra tarde en
 * absoluto. Se escanea el chart real un tramo hacia adelante
 * (lookaheadMs) y se dispara la carga de cualquier note type/evento que
 * vaya a necesitarse pronto, dándole al motor tiempo real de sobra
 * antes de que la música llegue a ese punto — la carga real termina
 * "en el fondo" mientras el jugador sigue viendo/escuchando lo que ya
 * estaba cargado, en vez de competir por el mismo frame que la nota que
 * recién está apareciendo en pantalla.
 */
class SyncGuard
{
    // Ventana real de pre-carga anticipada — cuántos ms reales hacia
    // adelante se escanea el chart para disparar cargas lazy antes de
    // que realmente se necesiten. 2000ms da margen real de sobra para
    // que incluso un archivo grande termine de cargar sin que la música
    // llegue a necesitarlo todavía.
    public static var lookaheadMs:Float = 2000;

    // Ronda 54: cursores por TIEMPO, no por índice. PlayState consume timedEvents/unspawnNotes
    // con shift(), así que un índice fijo se desfasaba (saltaba elementos) y los scripts de
    // eventos terminaban cargándose recién al dispararse (hitch en gameplay).
    static var eventScanTime:Float = Math.NEGATIVE_INFINITY;
    static var scannedEventNames:Map<String, Bool> = new Map();

    public static function reset():Void
    {
        eventScanTime = Math.NEGATIVE_INFINITY;
        scannedEventNames = new Map();
    }

    /**
     * Llamar una vez por frame real desde PlayState.update() — revisa si
     * hay eventos/note types reales que vayan a aparecer dentro de la
     * ventana real de anticipación (lookaheadMs) y dispara su carga
     * lazy ahora, antes de que la música los necesite de verdad.
     */
    public static function preloadUpcoming(currentSongPosition:Float, timedEvents:Array<{time:Float, name:String}>, unspawnNotes:Array<chimera.objects.Note>):Void
    {
        var horizon = currentSongPosition + lookaheadMs;

        // Eventos reales próximos — mismo array real que PlayState ya
        // mantiene ordenado por tiempo, solo se avanza el índice real
        // una vez procesado (nunca se re-escanea el mismo evento).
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

        // Ronda 54: sin escaneo de note types: generateSong ya carga el script de cada note type
        // presente en el chart (loadNoteTypeScriptOnDemand al construir cada nota).
    }
}
