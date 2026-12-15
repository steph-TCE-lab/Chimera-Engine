package chimera.backend;

#if HSCRIPT_ALLOWED
import chimera.scripts.HScriptManager;
#end

/**
 * Callbacks de ciclo de vida de Psych (PlayState/GameOverSubstate), despachados a todos los scripts activos.
 * No cancelables en Psych (call simple): noteMiss, noteMissPress, onUpdateScore, onGameOverStart, onGameOverConfirm.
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

    /** Como call(), pero devuelve true si algún script pidió cancelar el comportamiento por defecto (Function_Stop*). */
    public static inline function callCancelable(name:String, args:Array<Dynamic>, ?hxArgs:Array<Dynamic>):Bool
    {
        var result:Bool = false;
        #if HSCRIPT_ALLOWED
        try { result = HScriptManager.instance.callOnAllScriptsCancelable(name, args, hxArgs); }
        catch (e:Dynamic) { trace('[GameplayCallbacks] Error en $name: $e'); }
        #end
        return result;
    }

    public static inline function setGlobal(name:String, value:Dynamic):Void
    {
        #if HSCRIPT_ALLOWED
        try { HScriptManager.instance.setOnAllScripts(name, value); }
        catch (e:Dynamic) { trace('[GameplayCallbacks] Error en setGlobal $name: $e'); }
        #end
    }

    public static inline function onStartCountdown():Bool return callCancelable("onStartCountdown", []);
    public static inline function onCountdownStarted():Void
    {
        call("onCountdownStarted", []);
    }

    // Psych llama onCountdownTick con [counter] en Lua y [tick:Countdown, counter] en HScript. El enum no es accesible
    // desde hscript: tick se pasa como String con el nombre del case de Psych (THREE/TWO/ONE/GO/START).
    static var COUNTDOWN_TICK_NAMES:Array<String> = ["THREE", "TWO", "ONE", "GO", "START"];
    public static inline function onCountdownTick(counter:Int):Void
    {
        #if HSCRIPT_ALLOWED
        try
        {
            var tickName = (counter >= 0 && counter < COUNTDOWN_TICK_NAMES.length) ? COUNTDOWN_TICK_NAMES[counter] : Std.string(counter);
            HScriptManager.instance.callOnAllScriptsSplit("onCountdownTick", [counter], [tickName, counter]);
            chimera.vslice.VSliceRuntime.countdownStep(counter);
        }
        catch (e:Dynamic) { trace('[GameplayCallbacks] Error en onCountdownTick: $e'); }
        #end
    }

    /** Lua recibe args posicionales y HScript el objeto Note (Psych callOnHScript(name, [note])). */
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

    /**
     * Function_Stop cancela todo el goodNoteHit por defecto (score/combo/salud/animación/sonido). Como en Psych,
     * la nota queda sin marcar wasGoodHit: el script que canceló decide qué hacer con ella.
     */
    public static inline function goodNoteHitPre(index:Int, noteData:Int, noteType:String, isSustain:Bool, ?note:Dynamic):Bool
        return callCancelable("goodNoteHitPre", [index, noteData, noteType, isSustain], note != null ? [note] : null);

    public static inline function opponentNoteHitPre(index:Int, noteData:Int, noteType:String, isSustain:Bool, ?note:Dynamic):Bool
        return callCancelable("opponentNoteHitPre", [index, noteData, noteType, isSustain], note != null ? [note] : null);

    public static inline function noteMissPress(direction:Int):Void call("noteMissPress", [direction]);
    public static inline function onGhostTap(key:Int):Void call("onGhostTap", [key]);

    /**
     * Psych: primera línea de keyPressed(). Function_Stop cancela la detección de hit/miss/ghost tap de esa tecla
     * en este frame y el onKeyPress posterior.
     */
    public static inline function onKeyPressPre(key:Int):Bool return callCancelable("onKeyPressPre", [key]);

    /** Psych keyReleased(): Function_Stop cancela la animación 'static' del strum y el onKeyRelease posterior. */
    public static inline function onKeyReleasePre(key:Int):Bool return callCancelable("onKeyReleasePre", [key]);

    public static inline function onPause():Bool
    {
        #if HSCRIPT_ALLOWED chimera.vslice.VSliceRuntime.simple("onPause", "PAUSE"); #end
        return callCancelable("onPause", []);
    }
    public static inline function onResume():Void
    {
        call("onResume", []);
        #if HSCRIPT_ALLOWED chimera.vslice.VSliceRuntime.simple("onResume", "RESUME"); #end
    }

    /** who: "dad" | "boyfriend" | "gf" */
    public static inline function onMoveCamera(who:String):Void call("onMoveCamera", [who]);

    /**
     * Psych doDeathCheck(): Function_Stop cancela todo el game over por defecto (pausa, audio, cámara, substate).
     * onGameOverStart/onGameOverConfirm son del substate ya abierto y no son cancelables.
     */
    public static inline function onGameOver():Bool
    {
        #if HSCRIPT_ALLOWED chimera.vslice.VSliceRuntime.simple("onGameOver", "GAME_OVER"); #end
        return callCancelable("onGameOver", []);
    }

    public static inline function onGameOverStart():Void call("onGameOverStart", []);
    /** retry=true: el jugador eligió reintentar; false: salió al menú (igual que Psych). */
    public static inline function onGameOverConfirm(retry:Bool):Void call("onGameOverConfirm", [retry]);

    /** onNextDialogue de Psych; lineIndex es 1-based. */
    public static inline function onNextDialogue(lineIndex:Int):Void call("onNextDialogue", [lineIndex]);

    public static inline function onSkipDialogue(count:Int):Void call("onSkipDialogue", [count]);

    /** Psych: primera línea de updateScore(); Function_Stop cancela updateScoreText() y onUpdateScore. */
    public static inline function preUpdateScore(miss:Bool):Bool return callCancelable("preUpdateScore", [miss]);

    /**
     * Psych endSong(): Function_Stop cancela guardar highscore/stats/logros, avanzar story mode y pasar a resultados;
     * todo eso queda a cargo del mod.
     */
    public static inline function onEndSong():Bool
    {
        var vsCancel = false;
        #if HSCRIPT_ALLOWED vsCancel = chimera.vslice.VSliceRuntime.cancelable("onSongEnd", "SONG_END"); #end
        return callCancelable("onEndSong", []) || vsCancel;
    }

    /**
     * Psych RecalculateRating(): Function_Stop evita calcular ratingPercent/ratingName/ratingFC (a cargo del mod).
     * Se llama desde PlayState.updateScore().
     */
    public static inline function onRecalculateRating():Bool return callCancelable("onRecalculateRating", []);
}
