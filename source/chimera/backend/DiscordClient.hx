// Modificado por m28KING para Chimera Engine. Deriva de source/backend/Discord.hx de Psych Engine (Apache License 2.0); ver THIRD_PARTY_NOTICES.md.
package chimera.backend;

#if DISCORD_ALLOWED
import Sys.sleep;
import sys.thread.Thread;
import lime.app.Application;
import hxdiscord_rpc.Discord;
import hxdiscord_rpc.Types;
#end

/**
 * Discord Rich Presence, siguiendo el patrón de Discord.hx de Psych Engine (binding hxdiscord_rpc): handlers
 * asignados con cpp.Function.fromStaticFunction y RunCallbacks() en un Thread propio.
 */
class DiscordClient
{
    public static var isInitialized:Bool = false;
    static inline var DEFAULT_CLIENT_ID:String = "1554404880322531378";
    public static var clientID(default, set):String = DEFAULT_CLIENT_ID;

    /**
     * Como changeDiscordClientID de Psych: si el ID cambia con el cliente ya inicializado, shutdown() + initialize().
     * No llama Discord.UpdatePresence() directo como Psych: la presencia se reencola (ver pendingPresence).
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
            // Psych pasa 1 (Int) en autoRegister; la versión instalada de hxdiscord_rpc espera Bool.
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
                        Sys.sleep(0.5);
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

    // Discord.UpdatePresence() es una llamada nativa por IPC que puede bloquear el hilo sin lanzar excepción:
    // la presencia se encola y la aplica el hilo de background, nunca el hilo principal.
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
     * changeDiscordPresence de Psych. endTimestamp es una duración en ms que se suma al timestamp de inicio, no un
     * timestamp absoluto; largeImageKey por defecto es "icon". Se encola igual que changePresence().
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

    /** Presencia con semántica de DiscordUtil de Codename y marcas de tiempo absolutas en milisegundos. */
    public static function setCodenamePresence(?details:String, ?state:String, ?smallImageKey:String,
        ?startTimeMs:Float, ?endTimeMs:Float):Void
    {
        #if DISCORD_ALLOWED
        if (!isInitialized) return;
        try
        {
            var start:Float = startTimeMs != null && startTimeMs > 0 ? startTimeMs : 0;
            var end:Float = endTimeMs != null && endTimeMs > 0 ? endTimeMs : 0;
            presence.details = details != null ? details : "En los menús";
            presence.state = state;
            presence.smallImageKey = smallImageKey;
            presence.largeImageKey = "icon";
            presence.largeImageText = "Chimera Engine";
            presence.startTimestamp = Std.int(start / 1000);
            presence.endTimestamp = Std.int(end / 1000);
            hasStartTimestamp = start > 0;
            startTimestampMs = start;

            presenceLock.acquire();
            presenceUpdatePending = true;
            presenceLock.release();
        }
        catch (e:Dynamic) { trace('[DiscordClient] Error preparando presencia Codename: $e'); }
        #end
    }
}

#if DISCORD_ALLOWED
/** Replica DiscordPresence de Discord.hx de Psych: los setters escriben directo al struct nativo. */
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
