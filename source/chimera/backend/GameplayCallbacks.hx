package chimera.backend;

#if HSCRIPT_ALLOWED
import chimera.scripts.HScriptManager;
#end

/**
 * GameplayCallbacks — callbacks de ciclo de vida de Psych Engine (PlayState/
 * GameOverSubstate reales) que Chimera no entregaba a los scripts Lua/HScript.
 * Todos se despachan a TODOS los scripts activos con HScriptManager.callOnAllScripts
 * (equivalente de callOnScripts de Psych) y con los mismos argumentos que Psych.
 *
 * Sesión 21: LuaRuntime.callFunction YA NO descarta el valor de retorno real de un
 * script Lua (ver LuaRuntime.lastReturnValue / HScriptManager.call), así que
 * "return Function_Stop" ahora SÍ se puede leer para cancelar el comportamiento por
 * defecto — ver callCancelable() más abajo y HScriptManager.callOnAllScriptsCancelable.
 * Cableado real (PlayState.hx) en onStartCountdown() y onPause() (sesión 21/23) y en
 * goodNoteHitPre()/opponentNoteHitPre() (sesión 24) — los 4 casos verificados 1:1
 * contra el código fuente real de PlayState.hx (ShadowMario/FNF-PsychEngine, rama
 * main). Confirmado LEYENDO el fuente real (no supuesto): en Psych real,
 * goodNoteHitPre/opponentNoteHitPre son la ÚNICA "Pre" que cancela con
 * "return Function_Stop" antes de CUALQUIER housekeeping (score/combo/salud/
 * animación/sonido/invalidate) — mismo criterio aplicado acá. noteMiss/
 * noteMissPress NO son cancelables en Psych real (se llaman DESPUÉS del
 * housekeeping; el valor de retorno solo decide si también se llama a HScript,
 * nunca cancela nada) — por eso quedan como call() simple, sin callCancelable.
 * onGameOverStart/onGameOverConfirm: CERRADO en sesión 24 -- confirmado leyendo
 * el fuente real (GameOverSubstate.hx, ShadowMario/FNF-PsychEngine) que NO son
 * cancelables tampoco (mismo patrón que noteMiss/noteMissPress: callOnScripts
 * plano, sin ningún chequeo de Function_Stop en ningún lado). Chimera ya los
 * llama con call() simple -- correcto tal cual está, no falta cablear nada acá.
 *
 * Sesión 25 (ronda 25): 3 callbacks cancelables más, verificados 1:1 contra el
 * fuente real -- onGameOver (doDeathCheck, antes se llamaba DESPUÉS de todo el
 * housekeeping y por eso nunca podía cancelar nada real), onKeyPressPre y
 * onKeyReleasePre (no existían en absoluto -- gap real, no bug). Ver checkDeath()
 * y handleInput() en PlayState.hx.
 *
 * Referencia (Psych main, states/PlayState.hx):
 *   onStartCountdown, onCountdownStarted, onCountdownTick(counter 0..4),
 *   onSpawnNote(index, noteData, noteType, isSustainNote, strumTime),
 *   goodNoteHitPre/opponentNoteHitPre(index, noteData, noteType, isSustainNote),
 *   noteMissPress(direction), onGhostTap(key), onKeyPressPre(key), onKeyPress(key),
 *   onKeyReleasePre(key), onKeyRelease(key), onPause, onResume,
 *   onMoveCamera('dad'|'boyfriend'|'gf'), onGameOver, onGameOverStart,
 *   onGameOverConfirm(retry:Bool).
 * Sesión 11: onRecalculateRating() / onUpdateScore(miss) se disparan desde PlayState.updateScore.
 * Sesión 26 (ronda 26): CERRADOS los últimos 3 callbacks cancelables pendientes
 * de ronda 25 -- preUpdateScore (no existía, agregado), onEndSong y
 * onRecalculateRating (existían como call() simple, ahora callCancelable() y
 * reordenados para gatear de verdad su bloque por defecto), los 3 verificados
 * 1:1 contra el fuente real (ShadowMario/FNF-PsychEngine, rama main: dynamic
 * function updateScore(), endSong(), RecalculateRating()). onUpdateScore NO es
 * cancelable en Psych real (última línea de updateScore(), sin chequeo de
 * Function_Stop) -- queda como call() simple, correcto tal cual.
 */
class GameplayCallbacks
{
    public static inline function call(name:String, args:Array<Dynamic>):Void
    {
        #if HSCRIPT_ALLOWED
        try { HScriptManager.instance.callOnAllScripts(name, args); }
        catch (e:Dynamic) { trace('[GameplayCallbacks] Error en $name: $e'); }
        #end
    }

    /**
     * Sesión 21: como call(), pero devuelve true si algún script activo pidió
     * cancelar el comportamiento por defecto (return Function_Stop / Function_StopAll
     * / Function_StopLua / Function_StopHScript según corresponda) — ver
     * HScriptManager.callOnAllScriptsCancelable.
     */
    public static inline function callCancelable(name:String, args:Array<Dynamic>, ?hxArgs:Array<Dynamic>):Bool
    {
        var result:Bool = false;
        #if HSCRIPT_ALLOWED
        try { result = HScriptManager.instance.callOnAllScriptsCancelable(name, args, hxArgs); }
        catch (e:Dynamic) { trace('[GameplayCallbacks] Error en $name: $e'); }
        #end
        return result;
    }

    /** Sesión 11: setOnScripts de Psych (variable global en TODOS los scripts activos). */
    public static inline function setGlobal(name:String, value:Dynamic):Void
    {
        #if HSCRIPT_ALLOWED
        try { HScriptManager.instance.setOnAllScripts(name, value); }
        catch (e:Dynamic) { trace('[GameplayCallbacks] Error en setGlobal $name: $e'); }
        #end
    }

    /** Sesión 21: true si algún script devolvió Function_Stop -- cancela el countdown por
     *  defecto, igual a Psych real (PlayState.startCountdown: "if(ret != Function_Stop)"). */
    public static inline function onStartCountdown():Bool return callCancelable("onStartCountdown", []);
    public static inline function onCountdownStarted():Void
    {
        call("onCountdownStarted", []);
        #if HSCRIPT_ALLOWED chimera.vslice.VSliceRuntime.countdownStart(); #end // Ronda 179
    }

    // Bug real confirmado (mod "Wii Funkim b-side"): Psych real llama
    // onCountdownTick con argumentos DISTINTOS para Lua ([counter]) y
    // para HScript ([tick:Countdown, counter:Int]) -- ver comentario
    // completo en HScriptManager.callOnAllScriptsSplit. "tick" no es un
    // enum Haxe real accesible desde hscript (los scripts reales que se
    // vieron no lo usan, solo "counter"), así que se pasa como String
    // descriptivo (mismo nombre real del case de Psych: THREE/TWO/ONE/
    // GO/START) -- suficiente para que cualquier arg-count/posición
    // coincida con lo que el script espera, y utilizable igual si algún
    // script real llega a comparar tick por nombre.
    static var COUNTDOWN_TICK_NAMES:Array<String> = ["THREE", "TWO", "ONE", "GO", "START"];
    public static inline function onCountdownTick(counter:Int):Void
    {
        #if HSCRIPT_ALLOWED
        try
        {
            var tickName = (counter >= 0 && counter < COUNTDOWN_TICK_NAMES.length) ? COUNTDOWN_TICK_NAMES[counter] : Std.string(counter);
            HScriptManager.instance.callOnAllScriptsSplit("onCountdownTick", [counter], [tickName, counter]);
            chimera.vslice.VSliceRuntime.countdownStep(counter); // Ronda 179
        }
        catch (e:Dynamic) { trace('[GameplayCallbacks] Error en onCountdownTick: $e'); }
        #end
    }

    /** Ronda 56b: Lua recibe args posicionales y HScript el objeto Note (Psych callOnHScript(name, [note])). */
    public static inline function callNote(name:String, luaArgs:Array<Dynamic>, note:Dynamic):Void
    {
        #if HSCRIPT_ALLOWED
        try { HScriptManager.instance.callOnAllScriptsNote(name, luaArgs, note); }
        catch (e:Dynamic) { trace('[GameplayCallbacks] Error en $name: $e'); }
        #end
    }

    public static inline function onSpawnNote(index:Int, noteData:Int, noteType:String, isSustain:Bool, strumTime:Float, ?note:Dynamic):Void
    {
        if (note != null) callNote("onSpawnNote", [index, noteData, noteType, isSustain, strumTime], note);
        else call("onSpawnNote", [index, noteData, noteType, isSustain, strumTime]);
    }

    /** Sesión 24: true si algún script devolvió Function_Stop -- cancela TODO el
     *  goodNoteHit por defecto (score/combo/salud/animación/sonido/invalidate),
     *  igual a Psych real (PlayState.goodNoteHit(): el "return Function_Stop" se
     *  lee ANTES de "note.wasGoodHit = true", así que la nota queda sin marcar
     *  como golpeada -- responsabilidad del script que canceló decidir qué hacer
     *  con ella). Ver PlayState.hx (Chimera) noteHit(): mismo contrato replicado. */
    public static inline function goodNoteHitPre(index:Int, noteData:Int, noteType:String, isSustain:Bool, ?note:Dynamic):Bool
        return callCancelable("goodNoteHitPre", [index, noteData, noteType, isSustain], note != null ? [note] : null);

    /** Sesión 24: ídem para opponentNoteHit -- mismo patrón real 1:1. */
    public static inline function opponentNoteHitPre(index:Int, noteData:Int, noteType:String, isSustain:Bool, ?note:Dynamic):Bool
        return callCancelable("opponentNoteHitPre", [index, noteData, noteType, isSustain], note != null ? [note] : null);

    public static inline function noteMissPress(direction:Int):Void call("noteMissPress", [direction]);
    public static inline function onGhostTap(key:Int):Void call("onGhostTap", [key]);

    /** Sesion 25: onKeyPressPre(key) -- Psych real (keyPressed()): se llama como
     *  PRIMERA linea de la funcion, ANTES de calcular las notas que la tecla puede
     *  acertar. "return Function_Stop" cancela TODA la deteccion de hit/miss/
     *  ghost tap para esa tecla en este frame Y el evento "onKeyPress" posterior
     *  (en Psych real ambos estan en la misma funcion, asi que un return temprano
     *  salta los dos) -- el mod asume control total del input de esa tecla. */
    public static inline function onKeyPressPre(key:Int):Bool return callCancelable("onKeyPressPre", [key]);

    /** Sesion 25: onKeyReleasePre(key) -- idem para keyReleased(): cancela la
     *  animacion 'static' del strum y el evento "onKeyRelease" posterior. */
    public static inline function onKeyReleasePre(key:Int):Bool return callCancelable("onKeyReleasePre", [key]);

    /** Sesión 21: true si algún script devolvió Function_Stop -- cancela el pausado por
     *  defecto, igual a Psych real. */
    public static inline function onPause():Bool
    {
        #if HSCRIPT_ALLOWED chimera.vslice.VSliceRuntime.simple("onPause", "PAUSE"); #end // Ronda 179
        return callCancelable("onPause", []);
    }
    public static inline function onResume():Void
    {
        call("onResume", []);
        #if HSCRIPT_ALLOWED chimera.vslice.VSliceRuntime.simple("onResume", "RESUME"); #end
    }

    /** who: "dad" | "boyfriend" | "gf" */
    public static inline function onMoveCamera(who:String):Void call("onMoveCamera", [who]);

    /** Sesion 25: onGameOver() -- Psych real (doDeathCheck()): se llama ANTES de
     *  ejecutar el game over por defecto (pausa, audio, camara, GameOverSubstate).
     *  "return Function_Stop" cancela TODO ese bloque -- el mod queda a cargo
     *  (vidas extra, modo sin muerte, cutscene de muerte 100% custom). Distinto
     *  de onGameOverStart/onGameOverConfirm de abajo, que son del ciclo de vida
     *  de GameOverSubstate YA ABIERTO y NO son cancelables en Psych real (ver
     *  hallazgo de ronda 24). Antes Chimera llamaba a este nombre ("onGameOver")
     *  DESPUES de todo el housekeeping vía ModScriptManager.callSongEvent, sin
     *  forma real de cancelar nada -- reemplazado por este callCancelable en
     *  checkDeath() (PlayState.hx). */
    public static inline function onGameOver():Bool
    {
        #if HSCRIPT_ALLOWED chimera.vslice.VSliceRuntime.simple("onGameOver", "GAME_OVER"); #end // Ronda 179
        return callCancelable("onGameOver", []);
    }

    public static inline function onGameOverStart():Void call("onGameOverStart", []);
    /** retry=true: el jugador eligió reintentar; false: salió al menú (igual que Psych). */
    public static inline function onGameOverConfirm(retry:Bool):Void call("onGameOverConfirm", [retry]);

    /**
     * Sesión 2026-09-20 ronda 4: onNextDialogue(lineIndex) — callback real de
     * Psych esperado por dialogue.lua (Sarvente/Repented, ambas versiones
     * casanova/parish) para sincronizar sonidos con líneas específicas del
     * diálogo (ej. línea 15 -> sonido "exclaim"). No se disparaba desde
     * ningún punto de DialogueBox.hx (grep global confirmado, 0 resultados
     * antes de este fix). lineIndex es 1-based (confirmado por el uso real
     * de los scripts: l==1 es la primera línea).
     */
    public static inline function onNextDialogue(lineIndex:Int):Void call("onNextDialogue", [lineIndex]);

    /** Ronda 51: onSkipDialogue(dialogueCount) -- Psych PlayState.skipDialogue(). */
    public static inline function onSkipDialogue(count:Int):Void call("onSkipDialogue", [count]);

    /** Sesión 26: preUpdateScore(miss) -- verificado 1:1 contra updateScore()
     *  real (Psych, dynamic function): PRIMERA línea de la función --
     *  "var ret=callOnScripts('preUpdateScore',[miss],true); if(ret==
     *  Function_Stop) return;" -- cancela updateScoreText()+doScoreBop()+
     *  onUpdateScore COMPLETO (Chimera no tiene doScoreBop). No existía en
     *  absoluto en Chimera antes de este fix -- gap real, no bug. */
    public static inline function preUpdateScore(miss:Bool):Bool return callCancelable("preUpdateScore", [miss]);

    /** Sesión 26: onEndSong ahora cancelable -- verificado 1:1 contra endSong()
     *  real (Psych): "var ret=callOnScripts('onEndSong',null,true); if(ret!=
     *  Function_Stop && !transitioning){ ...guardar highscore/stats/logros,
     *  avanzar story mode, pasar a ResultsState... }" -- con Function_Stop,
     *  todo eso queda a cargo del mod (resultados/transición 100% custom, ej.
     *  modo endless). Antes Chimera llamaba este nombre DESPUÉS de ya haber
     *  guardado highscore/stats/logros vía ModScriptManager.callSongEvent+
     *  callEvent, sin forma real de cancelar nada -- reemplazado en
     *  PlayState.endSong() (mismo patrón que onGameOver, ronda 25). */
    public static inline function onEndSong():Bool
    {
        #if HSCRIPT_ALLOWED chimera.vslice.VSliceRuntime.simple("onSongEnd", "SONG_END"); #end // Ronda 179
        return callCancelable("onEndSong", []);
    }

    /** Sesión 26: onRecalculateRating ahora cancelable y GATEA el cálculo de
     *  ratingPercent/ratingName/ratingFC -- verificado 1:1 contra
     *  RecalculateRating() real (Psych): "var ret=callOnScripts(
     *  'onRecalculateRating',null,true); if(ret!=Function_Stop){ ...calcula
     *  ratingPercent/ratingName/ratingFC/fullCombo... }" -- con Function_Stop,
     *  esos valores quedan tal cual (100% a cargo del mod, ej. setRating*).
     *  Antes Chimera lo llamaba con call() simple DESPUÉS de ya haber calculado
     *  esos 3 valores (nunca podía evitar el cálculo por defecto). Cableado en
     *  PlayState.updateScore() (Chimera mezcla RecalculateRating+updateScore en
     *  una sola función, ver comentario ahí). */
    public static inline function onRecalculateRating():Bool return callCancelable("onRecalculateRating", []);
}
