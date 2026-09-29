package chimera.backend;

#if DISCORD_ALLOWED
import Sys.sleep;
import sys.thread.Thread;
import lime.app.Application;
import hxdiscord_rpc.Discord;
import hxdiscord_rpc.Types;
#end

/**
 * Discord Rich Presence — reescrito siguiendo EXACTAMENTE el patrón real
 * y probado de Psych Engine (mismo binding hxdiscord_rpc), que el usuario
 * proveyó como referencia. Diferencias clave respecto a mi primer intento
 * que probablemente explican por qué nunca conectaba:
 *
 *  1) Los handlers ready/disconnected/errored deben asignarse
 *     explícitamente con cpp.Function.fromStaticFunction — dejarlos en
 *     null (como hacía antes) puede impedir que Discord confirme la
 *     conexión correctamente.
 *  2) RunCallbacks() corre en un Thread propio con Sys.sleep(1.0), no
 *     enganchado al framerate del juego vía preUpdate — más robusto y es
 *     el patrón real que la documentación de discord-rpc recomienda.
 *  3) Los setters de presence.state/.details escriben directo al struct
 *     nativo vía properties (get/set), replicado acá con la clase interna
 *     DiscordPresenceWrapper.
 */
class DiscordClient
{
    public static var isInitialized:Bool = false;
    // Ronda 180: Application ID real (antes un marcador falso -> Discord rechazaba la conexión y nunca aparecía la presencia).
    static inline var DEFAULT_CLIENT_ID:String = "1554404880322531378";
    public static var clientID(default, set):String = DEFAULT_CLIENT_ID;

    /**
     * Ronda 12: la función Lua real "changeDiscordClientID" (Psych real,
     * confirmado con WebFetch directo de Discord.hx de ShadowMario/
     * FNF-PsychEngine) reinicia el cliente de Discord cuando el ID
     * cambia -- acá clientID era antes un campo plano (public static var
     * clientID:String), así que un mod que lo cambiara en runtime nunca
     * reconectaba con el ID nuevo. Convertido a property (default, set)
     * con la misma lógica real: si el ID cambió Y ya estaba inicializado,
     * shutdown() + initialize() (que ya reencola la presencia default de
     * forma segura via setDefaultPresence() -> changePresence() ->
     * presenceUpdatePending, NUNCA llamando Discord.UpdatePresence()
     * directo en el hilo principal -- a diferencia de Psych real, que sí
     * lo hace sincrónico ahí mismo; se omite ese updatePresence()
     * directo a propósito para no reintroducir el freeze real ya
     * corregido, ver el comentario grande de pendingPresence/presenceLock
     * más abajo).
     */
    static function set_clientID(newID:String):String
    {
        var change:Bool = (clientID != newID);
        clientID = newID;
        #if DISCORD_ALLOWED
        if (change && isInitialized)
        {
            shutdown();
            initialize();
        }
        #end
        return newID;
    }

    /** Wrapper público real para la función Lua "changeDiscordClientID(?newID)" -- null/vacío resetea al ID default, mismo criterio real de Psych (_defaultID). */
    public static function changeClientID(?newID:String):Void
    {
        clientID = (newID != null && newID.length > 0) ? newID : DEFAULT_CLIENT_ID;
    }

    #if DISCORD_ALLOWED
    static var presence:DiscordPresenceWrapper = new DiscordPresenceWrapper();
    @:unreflective static var __thread:sys.thread.Thread;
    #end

    static var hasStartTimestamp:Bool = false;
    static var startTimestampMs:Float = 0;

    public static function initialize():Void
    {
        #if DISCORD_ALLOWED
        try
        {
            var discordHandlers:DiscordEventHandlers = new DiscordEventHandlers();
            discordHandlers.ready = cpp.Function.fromStaticFunction(onReady);
            discordHandlers.disconnected = cpp.Function.fromStaticFunction(onDisconnected);
            discordHandlers.errored = cpp.Function.fromStaticFunction(onError);
            // NOTA: Psych real (código de referencia) usa "1" (Int) acá,
            // pero el compilador de este proyecto específico confirmó
            // "Int should be Bool" en una sesión anterior — la versión de
            // hxdiscord_rpc instalada acá cambió esa firma a Bool real.
            Discord.Initialize(cast clientID, cpp.RawPointer.addressOf(discordHandlers), true, null);

            if (!isInitialized) trace("[DiscordClient] Inicializado — esperando confirmación de Discord (evento 'ready')...");

            if (__thread == null)
            {
                __thread = sys.thread.Thread.create(() -> {
                    while (true)
                    {
                        if (isInitialized)
                        {
                            try { Discord.RunCallbacks(); } catch (e:Dynamic) {}

                            presenceLock.acquire();
                            var shouldUpdate = presenceUpdatePending;
                            presenceUpdatePending = false;
                            presenceLock.release();

                            if (shouldUpdate)
                                try { updatePresence(); } catch (e:Dynamic) {}
                        }
                        Sys.sleep(0.5); // Ronda 180: 1.0 -> 0.5
                    }
                });
            }

            isInitialized = true;
            setDefaultPresence();
        }
        catch (e:Dynamic)
        {
            trace('[DiscordClient] No se pudo inicializar (¿Discord no está corriendo?): $e');
            isInitialized = false;
        }
        #end
    }

    #if DISCORD_ALLOWED
    static function onReady(request:cpp.RawConstPointer<DiscordUser>):Void
    {
        try
        {
            var user = cast(request[0].username, String);
            trace('[DiscordClient] Conectado a Discord como: $user');
        }
        catch (e:Dynamic) { trace('[DiscordClient] onReady: $e'); }
    }

    static function onError(errorCode:Int, message:cpp.ConstCharStar):Void
    {
        trace('[DiscordClient] Error ($errorCode): ${cast(message, String)}');
    }

    static function onDisconnected(errorCode:Int, message:cpp.ConstCharStar):Void
    {
        trace('[DiscordClient] Desconectado ($errorCode): ${cast(message, String)}');
    }
    #end

    public static function shutdown():Void
    {
        #if DISCORD_ALLOWED
        if (!isInitialized) return;
        isInitialized = false;
        try { Discord.Shutdown(); } catch (e:Dynamic) {}
        #end
    }

    /** Debe llamarse una vez al arrancar el juego, y registra el shutdown automático al cerrar la ventana. */
    public static function prepare():Void
    {
        #if DISCORD_ALLOWED
        initialize();
        try
        {
            lime.app.Application.current.window.onClose.add(function() {
                if (isInitialized) shutdown();
            });
        }
        catch (e:Dynamic) {}
        #end
    }

    // ────────────────────────────────────────────────────────────
    //  Presencia por pantalla / contexto
    // ────────────────────────────────────────────────────────────

    public static function setDefaultPresence():Void
        changePresence("En el menú principal", null, true);

    public static function setMenuPresence(screenName:String):Void
        changePresence(screenName, null, true);

    public static function setFreeplayPresence():Void
        changePresence("Eligiendo canción", "En Freeplay", true);

    public static function setStoryMenuPresence():Void
        changePresence("Eligiendo semana", "En Modo Historia", true);

    public static function setEditorPresence(editorName:String):Void
        changePresence('Usando el $editorName', "En los editores", true);

    public static function setGameplayPresence(songName:String, difficulty:String, ?isStoryMode:Bool = false, ?weekName:String = null):Void
    {
        var mode = isStoryMode ? (weekName != null ? 'Historia: $weekName' : "Modo Historia") : "Freeplay";
        changePresence('Jugando: $songName [$difficulty]', mode, true);
    }

    public static function setResultsPresence(songName:String, grade:String):Void
        changePresence('Resultado: $songName', 'Rank: $grade', true);

    public static function setPausedPresence(songName:String):Void
        changePresence('Pausado: $songName', null, false);

    public static function resetTimestamp():Void
        hasStartTimestamp = false;

    // ────────────────────────────────────────────────────────────
    //  Núcleo real — sigue el patrón exacto de Discord.hx de Psych
    // ────────────────────────────────────────────────────────────

    // Cola de presencias pendientes de aplicar — el hilo de background
    // las consume y llama Discord.UpdatePresence() ahí, NUNCA en el hilo
    // principal. Causa real sospechada de un freeze grave reportado por
    // el usuario: Discord.UpdatePresence() es una llamada nativa que se
    // comunica con el proceso de Discord vía IPC (pipes con nombre) —
    // si esa comunicación se cuelga por cualquier motivo (Discord no
    // responde, timeout de pipe, etc.), la llamada BLOQUEA el hilo que la
    // ejecuta de forma real, no lanza una excepción — ningún try/catch de
    // Haxe puede interceptar eso. El timing reportado (freeze exacto al
    // terminar el countdown) coincide perfectamente con el momento real
    // en que se llamaba UpdatePresence desde el hilo principal.
    static var pendingPresence:{details:String, state:String, keepTimestamp:Bool} = null;
    static var presenceLock = new sys.thread.Mutex();

    public static function changePresence(details:String = "En los menús", ?state:String, keepTimestamp:Bool = true):Void
    {
        #if DISCORD_ALLOWED
        if (!isInitialized) return;

        try
        {
            presence.details = details;
            presence.state = state;
            presence.largeImageKey = "icon";
            presence.largeImageText = "Chimera Engine";

            if (keepTimestamp)
            {
                if (!hasStartTimestamp)
                {
                    startTimestampMs = Date.now().getTime();
                    hasStartTimestamp = true;
                }
                presence.startTimestamp = Std.int(startTimestampMs / 1000);
            }
            else
            {
                presence.startTimestamp = 0;
                hasStartTimestamp = false;
            }

            // Marcar que hay una actualización pendiente — el hilo de
            // background (el mismo que ya corre RunCallbacks) la aplica
            // en su próximo ciclo, nunca acá en el hilo principal.
            presenceLock.acquire();
            presenceUpdatePending = true;
            presenceLock.release();
        }
        catch (e:Dynamic)
        {
            trace('[DiscordClient] Error preparando presencia: $e');
        }
        #end
    }

    #if DISCORD_ALLOWED
    static var presenceUpdatePending:Bool = false;
    #end

    public static function updatePresence():Void
    {
        #if DISCORD_ALLOWED
        try { Discord.UpdatePresence(cpp.RawConstPointer.addressOf(presence.__presence)); }
        catch (e:Dynamic) { trace('[DiscordClient] Error en updatePresence: $e'); }
        #end
    }

    /**
     * Función Lua/HScript real "changeDiscordPresence" -- antes expuesta en
     * HScriptManager.registerAPI como no-op total (set("changeDiscordPresence",
     * function(...) {}), ver ronda 12) pese a que TODA la infraestructura real
     * de Discord ya existe y funciona (DiscordClient.changePresence, usado
     * por 8 puntos internos del motor). Firma y semántica real verificadas
     * contra Discord.hx de Psych (WebFetch directo, no inventadas):
     *   - details (default real "In the Menus", acá "En los menús" para
     *     mantener el idioma ya usado en el resto de este archivo).
     *   - hasStartTimestamp:Bool -- si true, arranca un timestamp real AHORA.
     *   - endTimestamp:Float -- DURACIÓN en ms a sumar sobre ese timestamp
     *     real (no un timestamp absoluto) -- mismo criterio real de Psych,
     *     usado para mostrar una cuenta regresiva real en Discord (ej. "time
     *     left: X:XX" durante un minijuego con límite real de tiempo).
     *   - largeImageKey -- default real "icon" si no se especifica.
     * Encola la actualización vía el mismo mecanismo real seguro ya
     * existente (presenceLock/presenceUpdatePending, consumido por el hilo
     * de background) -- NUNCA llama Discord.UpdatePresence() en el hilo
     * principal, a diferencia del código real de Psych (que sí lo hace
     * sincrónico) -- ver el comentario grande sobre el freeze real ya
     * corregido más abajo.
     */
    public static function setLuaPresence(?details:String, ?state:String, ?smallImageKey:String,
        ?hasStartTimestamp:Bool, ?endTimestamp:Float, ?largeImageKey:String):Void
    {
        #if DISCORD_ALLOWED
        if (!isInitialized) return;
        try
        {
            var realDetails:String = (details != null) ? details : "En los menús";
            var startTs:Float = 0;
            if (hasStartTimestamp == true) startTs = Date.now().getTime();
            var endTs:Float = 0;
            if (endTimestamp != null && endTimestamp > 0) endTs = startTs + endTimestamp;

            presence.details = realDetails;
            presence.state = state;
            presence.smallImageKey = smallImageKey;
            presence.largeImageKey = (largeImageKey != null && largeImageKey.length > 0) ? largeImageKey : "icon";
            presence.largeImageText = "Chimera Engine";
            presence.startTimestamp = Std.int(startTs / 1000);
            presence.endTimestamp = Std.int(endTs / 1000);

            presenceLock.acquire();
            presenceUpdatePending = true;
            presenceLock.release();
        }
        catch (e:Dynamic) { trace('[DiscordClient] Error en setLuaPresence: $e'); }
        #end
    }
}

#if DISCORD_ALLOWED
/**
 * Wrapper de propiedades sobre DiscordRichPresence — replica exactamente
 * el patrón de DiscordPresence (clase privada) del Discord.hx real de
 * Psych: los setters escriben directo al struct nativo, evitando
 * reconstruir el struct completo en cada cambio.
 */
private class DiscordPresenceWrapper
{
    @:noCompletion public var __presence:DiscordRichPresence;

    public function new()
    {
        __presence = new DiscordRichPresence();
    }

    public var state(get, set):String;
    public var details(get, set):String;
    public var largeImageKey(get, set):String;
    public var largeImageText(get, set):String;
    public var smallImageKey(get, set):String;
    public var startTimestamp(get, set):Int;
    public var endTimestamp(get, set):Int;

    inline function get_state():String return __presence.state;
    inline function set_state(value:String):String return __presence.state = value;

    inline function get_details():String return __presence.details;
    inline function set_details(value:String):String return __presence.details = value;

    inline function get_largeImageKey():String return __presence.largeImageKey;
    inline function set_largeImageKey(value:String):String return __presence.largeImageKey = value;

    inline function get_largeImageText():String return __presence.largeImageText;
    inline function set_largeImageText(value:String):String return __presence.largeImageText = value;

    inline function get_smallImageKey():String return __presence.smallImageKey;
    inline function set_smallImageKey(value:String):String return __presence.smallImageKey = value;

    inline function get_startTimestamp():Int return __presence.startTimestamp.toInt();
    inline function set_startTimestamp(value:Int):Int { __presence.startTimestamp = haxe.Int64.ofInt(value); return value; }

    inline function get_endTimestamp():Int return __presence.endTimestamp.toInt();
    inline function set_endTimestamp(value:Int):Int { __presence.endTimestamp = haxe.Int64.ofInt(value); return value; }
}
#end
