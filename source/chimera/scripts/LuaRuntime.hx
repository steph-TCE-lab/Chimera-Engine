package chimera.scripts;

#if desktop
import llua.Lua;
import llua.LuaL;
import llua.State;
import llua.Convert;
import chimera.ui.DebugLuaTextManager;
using StringTools;
// Lua_helper vive en el mismo archivo llua/Lua.hx (clase separada, mismo
// paquete) — se referencia con el paquete completo (llua.Lua_helper.xxx)
// más abajo, sin necesidad de import explícito.
#end

/**
 * Wrapper sobre linc_luajit (Lua 5.1 real, package `llua`) para ejecutar
 * mods .lua sin traducirlos. API confirmada desde Lua.hx / LuaL.hx reales.
 */
class LuaRuntime
{
    #if desktop
    public var state:State;
    #end
    public var scriptId:String;
    public var loaded:Bool = false;

    // Sesión 21: valor real devuelto por la última llamada a callFunction
    // ("return X" del lado Lua) — antes se descartaba siempre (pcall pedía 0
    // resultados reales), así que "return Function_Stop" (y cualquier otro
    // valor de retorno real de un callback Lua) nunca llegaba a Haxe. Se
    // resetea a null al principio de cada llamada real en callFunctionReal.
    public var lastReturnValue:Dynamic = null;
    /** Ronda 83: -1 sin detectar, 0 Psych, 1 Leather/Voiid (create/createPost/update/updatePost sin on*). */
    public var leatherStyle:Int = -1;
    public var leatherStrumsSet:Bool = false;

    // Rastrea qué instancia de LuaRuntime está ejecutando código Lua real
    // en este momento exacto — más confiable que HScriptManager.
    // currentLuaScriptId (una variable de instancia en otra clase,
    // actualizada en un punto distinto del flujo real, con riesgo de
    // desincronización si otro script corre entre medio). Las funciones
    // compartidas reales (runTimer, cancelTimer, etc.) consultan esto
    // directamente para saber a cuál script pertenecen de verdad.
    public static var activeRuntime:LuaRuntime = null;

    public function new(scriptId:String)
    {
        this.scriptId = scriptId;
        #if desktop
        try
        {
            state = LuaL.newstate();
            LuaL.openlibs(state);
            Lua.init_callbacks(state);
        }
        catch (e:Dynamic)
        {
            trace('[LuaRuntime:$scriptId] No se pudo iniciar LuaJIT: $e');
            state = null;
        }
        #end
    }

    public function doString(code:String):Bool
    {
        #if desktop
        if (state == null) return false;
        try
        {
            var status = LuaL.dostring(state, code);
            if (status != Lua.LUA_OK)
            {
                var err = Lua.tostring(state, -1);
                trace('[LuaRuntime:$scriptId] Error ejecutando script: $err');
                Lua.pop(state, 1);
                return false;
            }
            loaded = true;
            return true;
        }
        catch (e:Dynamic)
        {
            trace('[LuaRuntime:$scriptId] Excepción en doString: $e');
            return false;
        }
        #else
        return false;
        #end
    }

    /**
     * Registra una función Haxe callable desde Lua.
     *
     * IMPORTANTE: Lua_helper.callbacks es un Map<String,Dynamic> ESTÁTICO y
     * GLOBAL compartido por todos los scripts/states del proceso (ver
     * llua/Lua.hx). Lua.register() tiene un guard "si el nombre ya existe en
     * ese map global, no lo registro de nuevo" — como todos nuestros scripts
     * registran los MISMOS nombres (getProperty, getSongPosition, etc.) contra
     * SUS PROPIOS states, solo el primer script en cargar consigue el
     * callback real; todos los demás quedan con la función como "nil" en Lua
     * aunque el registro "no falló" (por eso no había excepción ni trace).
     *
     * Fix: sobrescribir siempre la entrada del callback global justo antes de
     * registrar la función de bajo nivel para ESTE state específico, evitando
     * el guard de deduplicación de Lua.register().
     */
    public function registerFunction(name:String, fn:Dynamic):Void
    {
        #if desktop
        if (state == null) return;
        try
        {
            llua.Lua_helper.callbacks.set(name, fn);
            llua.Lua.add_callback_function(state, name);
        }
        catch (e:Dynamic) { trace('[LuaRuntime:$scriptId] Error registrando $name: $e'); }
        #end
    }

    // Ronda 54: último valor primitivo que el ENGINE empujó por global. syncLuaStateGlobals/
    // syncLuaScoreGlobals se llaman por frame/nota en cada script; setGlobalCached evita re-empujar
    // valores que no cambiaron (Psych tampoco los re-setea cada frame).
    var syncCache:Map<String, Dynamic> = new Map();

    public function setGlobalCached(name:String, value:Dynamic):Void
    {
        if (value != null && syncCache.exists(name) && syncCache.get(name) == value) return;
        setGlobal(name, value);
    }

    /** true si el script define una función global con ese nombre. */
    public function hasFunction(name:String):Bool
    {
        #if desktop
        if (state == null || !loaded) return false;
        try
        {
            Lua.getglobal(state, name);
            var ok = Lua.isfunction(state, -1) != 0;
            Lua.pop(state, 1);
            return ok;
        }
        catch (e:Dynamic) { return false; }
        #else
        return false;
        #end
    }

    public function setGlobal(name:String, value:Dynamic):Void
    {
        #if desktop
        if (state == null) return;
        if (value != null && (Std.isOfType(value, String) || Std.isOfType(value, Float) || Std.isOfType(value, Bool)))
            syncCache.set(name, value);
        else
            syncCache.remove(name);
        try
        {
            // Mismo tipo real de protección que callFunctionReal — si el
            // valor no es soportado por Convert.toLua (retorna false,
            // sin empujar nada), se empuja nil explícito en su lugar,
            // para que Lua.setglobal real siempre consuma exactamente 1
            // valor del stack (el que corresponde), sin tomar por error
            // un valor que ya estaba debajo.
            if (!Convert.toLua(state, value)) Lua.pushnil(state);
            Lua.setglobal(state, name);
        }
        catch (e:Dynamic) { trace('[LuaRuntime:$scriptId] Error seteando global $name: $e'); }
        #end
    }

    public function getGlobal(name:String):Dynamic
    {
        #if desktop
        if (state == null) return null;
        try
        {
            Lua.getglobal(state, name);
            var v = Convert.fromLua(state, -1);
            Lua.pop(state, 1);
            return v;
        }
        catch (e:Dynamic) { return null; }
        #else
        return null;
        #end
    }

    /** Llama una función global Lua (ej: onCreate, onUpdate) con args simples */
    public function callFunction(name:String, args:Array<Dynamic>):Bool
    {
        var previousActive = activeRuntime;
        activeRuntime = this;
        var result = callFunctionReal(name, args);
        // Restaurar SIEMPRE, sin importar el camino real de salida de
        // callFunctionReal (éxito, error de Lua contenido, o excepción)
        // — garantiza que activeRuntime nunca quede "trabado" apuntando
        // a un runtime que ya terminó de ejecutar su función real.
        activeRuntime = previousActive;
        return result;
    }

    function callFunctionReal(name:String, args:Array<Dynamic>):Bool
    {
        #if desktop
        if (state == null || !loaded) return false;
        lastReturnValue = null;
        try
        {
            Lua.getglobal(state, name);
            if (Lua.isfunction(state, -1) == 0)
            {
                Lua.pop(state, 1);
                return false;
            }
            // CRÍTICO: bug real definitivo confirmado con certeza vía
            // WinDbg (crash real en LuaJIT!lj_BC_RET, corrupción de
            // stack) — Convert.toLua() puede devolver false (sin
            // empujar NADA al stack real) si el argumento tiene un tipo
            // no soportado por el conversor real (ej. un Enum de Haxe,
            // instancia de clase custom, o cualquier tipo fuera de
            // null/Bool/Int/Float/String/Array/objeto anónimo/
            // StringMap). El código anterior ignoraba completamente ese
            // valor de retorno, y seguía usando args.length (la
            // cantidad DECLARADA de argumentos) para Lua.pcall() —
            // desalineado real respecto a la cantidad REAL de valores
            // efectivamente empujados al stack. Con Lua.pcall() real
            // pidiendo más valores de los que había, LuaJIT tomaba
            // datos de más abajo del stack como si fueran argumentos
            // reales, corrompiendo el stack de forma que crasheaba más
            // tarde en el propio VM interno de LuaJIT, en una llamada
            // completamente no relacionada — exactamente el patrón real
            // confirmado ("crashea al terminar el cooldown", sin
            // relación aparente con el argumento problemático real que
            // lo causó varios frames antes).
            var realArgCount = 0;
            for (a in args)
            {
                if (Convert.toLua(state, a)) realArgCount++;
                else trace('[LuaRuntime:$scriptId] Argumento real no soportado por Convert.toLua al llamar "$name" — se omite para evitar corrupción real del stack de Lua.');
            }
            var stackBeforeCall = Lua.gettop(state) - realArgCount - 1; // altura ANTES de esta llamada (función + args REALES)
            // Sesión 21: se pide 1 resultado real (antes 0) para poder leer el
            // "return X" del script Lua — con nresults=1, Lua.pcall real
            // SIEMPRE deja exactamente 1 valor en el stack al terminar bien
            // (rellena con nil si el script no devolvió nada), así que esto no
            // desalinea stackBeforeCall (que se usa solo en el camino de error,
            // donde pcall no llegó a dejar ningún resultado en el stack).
            var status = Lua.pcall(state, realArgCount, 1, 0);
            if (status != Lua.LUA_OK)
            {
                // Límite real de repeticiones — sin esto, un script con
                // un error en onUpdate (que corre CADA frame, ~60
                // veces/segundo) generaba trace/Sys.println sin límite
                // alguno, indefinidamente durante toda la canción.
                // Confirmado real: esto por sí solo causaba lag notable
                // (reportado por el usuario) incluso sin llegar a
                // generar archivos de crash — el simple volumen de
                // texto formateado y escrito a consola en cada frame ya
                // era costoso. Ahora cada combinación única de
                // script+función deja de loguearse después de
                // MAX_ERROR_REPEATS apariciones, con un aviso final de
                // que se silenció.
                var repeatKey = scriptId + "::" + name;
                var count = (errorRepeatCounts.exists(repeatKey) ? errorRepeatCounts.get(repeatKey) : 0) + 1;
                errorRepeatCounts.set(repeatKey, count);

                if (count <= MAX_ERROR_REPEATS)
                {
                    var err = cleanLuaErrorMessage(Lua.tostring(state, -1));
                    trace('[LuaRuntime:$scriptId] Error llamando $name: $err');
                    reportErrorOnScreen('[$scriptId] $name: $err');
                    if (count == MAX_ERROR_REPEATS)
                        trace('[LuaRuntime:$scriptId] $name se repite — silenciando futuras apariciones de este error.');
                }
                else
                {
                    Lua.pop(state, 1); // limpiar el mensaje de error del stack aunque no lo mostremos
                }

                // CRÍTICO: limpieza robusta del stack real, no solo
                // Lua.pop(state, 1). Hipótesis real de por qué el mismo
                // patrón exacto de ~15-19 errores consecutivos siempre
                // terminaba en un crash de "alpha" no relacionado —
                // acumulación de basura real en el stack nativo de Lua
                // si algún camino de error (interno de la librería llua,
                // o de algún script con comportamiento atípico) deja MÁS
                // de 1 valor en el stack tras un pcall fallido. Con
                // Lua.pop(state, 1) fijo, esa basura nunca se limpiaba,
                // creciendo con cada error consecutivo hasta corromper el
                // estado del intérprete de forma que afectaba sistemas
                // completamente no relacionados en llamadas posteriores.
                // Ahora se recalcula la altura REAL del stack y se
                // limpia hasta dejarlo exactamente como estaba antes.
                var currentTop = Lua.gettop(state);
                if (currentTop > stackBeforeCall)
                    Lua.pop(state, currentTop - stackBeforeCall);

                return false;
            }
            // Sesión 21: leer el valor real que dejó pcall (nresults=1) —
            // nil (script sin "return" o "return nil") se convierte en null,
            // igual que cualquier otro valor Lua->Haxe normal.
            try { lastReturnValue = Convert.fromLua(state, -1); }
            catch (eRet:Dynamic) { lastReturnValue = null; }
            Lua.pop(state, 1);
            return true;
        }
        catch (e:Dynamic)
        {
            trace('[LuaRuntime:$scriptId] Excepción llamando $name: $e');
            reportErrorOnScreen('[$scriptId] $name: $e');
            return false;
        }
        #else
        return false;
        #end
    }

    // Anti-spam propio: el mismo error repetido cada frame (muy común con
    // scripts rotos) no debe generar un texto nuevo en pantalla cada vez
    // — solo la primera aparición de un mensaje dado por script.
    static var seenErrors:Map<String, Bool> = new Map();

    // Límite real de repeticiones por script+función — ver el comentario
    // completo en callFunction() donde se usa. Es de instancia (no
    // static) porque cada LuaRuntime representa un script Lua distinto,
    // y queremos contar las repeticiones POR script, no globalmente.
    var errorRepeatCounts:Map<String, Int> = new Map();
    static inline var MAX_ERROR_REPEATS:Int = 3;

    /**
     * Limpia el mensaje de error real de Lua, quitando el ruido
     * redundante del "chunkname" — LuaL.dostring() no permite nombrar el
     * chunk explícitamente, así que Lua usa automáticamente los primeros
     * caracteres del propio código fuente como identificador (ej.
     * '[string "--Created by RamenDominoes..."]'). Como scriptId ya
     * identifica con claridad qué script falló (mostrado justo antes en
     * el mensaje completo), este prefijo es puro ruido que dificulta
     * leer el log real — se recorta a solo "línea: mensaje real".
     */
    static var chunknamePattern = ~/^\[string "[^"]*"\]:/;
    function cleanLuaErrorMessage(raw:String):String
    {
        if (raw == null) return raw;
        if (chunknamePattern.match(raw))
            return chunknamePattern.matchedRight().length > 0 ? StringTools.ltrim(chunknamePattern.matchedRight()) : raw;
        return raw;
    }

    function reportErrorOnScreen(msg:String):Void
    {
        #if desktop
        if (!chimera.backend.ClientPrefs.scriptErrorsOnScreen) return;
        var key = scriptId + "::" + msg;
        if (seenErrors.exists(key)) return;
        seenErrors.set(key, true);
        try { DebugLuaTextManager.show(msg); } catch (e:Dynamic) {}
        #end
    }

    public function destroy():Void
    {
        #if desktop
        if (state != null) { try { Lua.close(state); } catch (e:Dynamic) {} state = null; }
        #end
        loaded = false;
    }
}
