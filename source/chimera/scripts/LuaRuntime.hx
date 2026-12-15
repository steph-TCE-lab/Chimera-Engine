package chimera.scripts;

#if desktop
import llua.Lua;
import llua.LuaL;
import llua.State;
import chimera.ui.DebugLuaTextManager;
using StringTools;
// Lua_helper vive en llua/Lua.hx (clase separada, mismo paquete): se referencia como llua.Lua_helper, sin import.
#end

class LuaRuntime
{
    #if desktop
    public var state:State;
    #end
    public var scriptId:String;
    public var loaded:Bool = false;

    // Valor devuelto por la última llamada a callFunction ("return X" en Lua, p. ej. Function_Stop).
    // Se resetea a null al principio de cada llamada en callFunctionReal.
    public var lastReturnValue:Dynamic = null;
    /** -1 sin detectar, 0 Psych, 1 Leather/Voiid (create/createPost/update/updatePost sin on*). */
    public var leatherStyle:Int = -1;
    public var leatherStrumsSet:Bool = false;

    // Runtime que está ejecutando código Lua en este momento; runTimer, cancelTimer, etc. lo consultan
    // para saber a qué script pertenecen.
    public static var activeRuntime:LuaRuntime = null;

    public function new(scriptId:String)
    {
        this.scriptId = scriptId;
        #if desktop
        try
        {
            state = LuaL.newstate();
            LuaL.openlibs(state);
            Lua.set_callbacks_function(cpp.Callable.fromStaticFunction(callbackHandler));
        }
        catch (e:Dynamic)
        {
            trace('[LuaRuntime:$scriptId] No se pudo iniciar LuaJIT: $e');
            state = null;
        }
        #end
    }

    #if desktop
    /** linc_luajit devuelve un resultado aun cuando Haxe devuelve null; siempre se empuja un valor explícito. */
    static function callbackHandler(l:State, name:String):Int
    {
        var top = Lua.gettop(l);
        try
        {
            var fn = llua.Lua_helper.callbacks.get(name);
            var args:Array<Dynamic> = [];
            for (i in 0...top) args.push(readValue(l, i + 1));
            var result:Dynamic = fn != null ? Reflect.callMethod(null, fn, args) : null;
            Lua.settop(l, top);
            pushValue(l, result);
        }
        catch (e:Dynamic)
        {
            Lua.settop(l, top);
            Lua.pushnil(l);
            trace('[LuaRuntime] Error en API "$name": $e');
        }
        return 1;
    }

    static function pushValue(l:State, value:Dynamic, depth:Int = 0, ?parents:Array<Dynamic>):Void
    {
        if (Lua.checkstack(l, 4) == 0) throw "Sin espacio en la pila Lua";
        if (depth >= 16) { Lua.pushnil(l); return; }
        switch (Type.typeof(value))
        {
            case TNull: Lua.pushnil(l);
            case TBool: Lua.pushboolean(l, value);
            case TInt: Lua.pushinteger(l, value);
            case TFloat: Lua.pushnumber(l, value);
            case TClass(String): Lua.pushstring(l, value);
            case TClass(Array) | TObject:
                if (parents == null) parents = [];
                if (parents.indexOf(value) != -1) { Lua.pushnil(l); return; }
                parents.push(value);
                if (Std.isOfType(value, Array))
                {
                    var a:Array<Dynamic> = cast value;
                    Lua.createtable(l, a.length, 0);
                    for (i in 0...a.length)
                    {
                        Lua.pushinteger(l, i + 1);
                        pushValue(l, a[i], depth + 1, parents);
                        Lua.settable(l, -3);
                    }
                }
                else
                {
                    var fields = Reflect.fields(value);
                    Lua.createtable(l, 0, fields.length);
                    for (field in fields)
                    {
                        Lua.pushstring(l, field);
                        pushValue(l, Reflect.field(value, field), depth + 1, parents);
                        Lua.settable(l, -3);
                    }
                }
                parents.pop();
            default: Lua.pushnil(l);
        }
    }

    static function readValue(l:State, index:Int, depth:Int = 0):Dynamic
    {
        if (depth >= 16) return null;
        if (Lua.checkstack(l, 4) == 0) throw "Sin espacio en la pila Lua";
        switch (Lua.type(l, index))
        {
            case Lua.LUA_TBOOLEAN: return Lua.toboolean(l, index);
            case Lua.LUA_TNUMBER: return Lua.tonumber(l, index);
            case Lua.LUA_TSTRING: return Lua.tostring(l, index);
            case Lua.LUA_TTABLE:
                var absolute = index < 0 ? Lua.gettop(l) + index + 1 : index;
                var object:Dynamic = {};
                var array:Array<Dynamic> = [];
                var onlyArray = true;
                var count = 0;
                Lua.pushnil(l);
                while (Lua.next(l, absolute) != 0)
                {
                    if (++count > 4096) { Lua.pop(l, 2); break; }
                    var v = readValue(l, -1, depth + 1);
                    var keyType = Lua.type(l, -2);
                    if (keyType == Lua.LUA_TNUMBER)
                    {
                        var n = Lua.tonumber(l, -2);
                        if (n >= 1 && n <= 65536 && n == Math.floor(n)) array[Std.int(n) - 1] = v;
                        else onlyArray = false;
                        Reflect.setField(object, Std.string(n), v);
                    }
                    else
                    {
                        onlyArray = false;
                        if (keyType == Lua.LUA_TSTRING) Reflect.setField(object, Lua.tostring(l, -2), v);
                    }
                    Lua.pop(l, 1);
                }
                return count > 0 && onlyArray ? array : object;
            default: return null;
        }
    }
    #end

    public function doString(code:String):Bool
    {
        #if desktop
        if (state == null) return false;
        var top = Lua.gettop(state);
        var previousActive = activeRuntime;
        activeRuntime = this;
        try
        {
            var status = LuaL.dostring(state, code);
            activeRuntime = previousActive;
            if (status != Lua.LUA_OK)
            {
                var err = Lua.tostring(state, -1);
                trace('[LuaRuntime:$scriptId] Error ejecutando script: $err');
                Lua.settop(state, top);
                return false;
            }
            Lua.settop(state, top);
            loaded = true;
            return true;
        }
        catch (e:Dynamic)
        {
            activeRuntime = previousActive;
            Lua.settop(state, top);
            trace('[LuaRuntime:$scriptId] Excepción en doString: $e');
            return false;
        }
        #else
        return false;
        #end
    }

    /**
     * Lua_helper.callbacks es un Map estático global y Lua.register() no re-registra un nombre que ya existe en él:
     * se sobrescribe la entrada antes de registrar para que cada state reciba su propio callback y no nil.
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

    // Último valor primitivo que el engine empujó por global: setGlobalCached evita re-empujar por frame/nota
    // los que no cambiaron.
    var syncCache:Map<String, Dynamic> = new Map();

    public function setGlobalCached(name:String, value:Dynamic):Void
    {
        if (value != null && syncCache.exists(name) && syncCache.get(name) == value) return;
        setGlobal(name, value);
    }

    public function hasFunction(name:String):Bool
    {
        #if desktop
        if (state == null || !loaded) return false;
        try
        {
            Lua.getglobal(state, name);
            var ok = Lua.isfunction(state, -1);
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
        var top = Lua.gettop(state);
        if (value != null && (Std.isOfType(value, String) || Std.isOfType(value, Float) || Std.isOfType(value, Bool)))
            syncCache.set(name, value);
        else
            syncCache.remove(name);
        try
        {
            // Cada global consume exactamente un valor, incluidas clases Haxe no serializables (nil).
            pushValue(state, value);
            Lua.setglobal(state, name);
        }
        catch (e:Dynamic) { Lua.settop(state, top); trace('[LuaRuntime:$scriptId] Error seteando global $name: $e'); }
        #end
    }

    public function getGlobal(name:String):Dynamic
    {
        #if desktop
        if (state == null) return null;
        var top = Lua.gettop(state);
        try
        {
            Lua.getglobal(state, name);
            var v = readValue(state, -1);
            Lua.settop(state, top);
            return v;
        }
        catch (e:Dynamic) { Lua.settop(state, top); return null; }
        #else
        return null;
        #end
    }

    public function callFunction(name:String, args:Array<Dynamic>):Bool
    {
        var previousActive = activeRuntime;
        activeRuntime = this;
        var result = false;
        try { result = callFunctionReal(name, args); }
        catch (e:Dynamic) { trace('[LuaRuntime:$scriptId] Excepción en callback $name: $e'); }
        activeRuntime = previousActive;
        return result;
    }

    function callFunctionReal(name:String, args:Array<Dynamic>):Bool
    {
        #if desktop
        lastReturnValue = null;
        if (state == null || !loaded) return false;
        var now = haxe.Timer.stamp();
        if (retryAfter.exists(name) && now < retryAfter.get(name)) return false;
        var stackBeforeCall = Lua.gettop(state);
        try
        {
            Lua.getglobal(state, name);
            if (!Lua.isfunction(state, -1))
            {
                Lua.pop(state, 1);
                return false;
            }
            // Conserva las posiciones de los argumentos; valores no serializables se sustituyen por nil.
            var realArgCount = args != null ? args.length : 0;
            if (args != null) for (a in args) pushValue(state, a);
            // nresults=1: pcall deja exactamente 1 valor al terminar bien (nil si el script no devuelve nada).
            var status = Lua.pcall(state, realArgCount, 1, 0);
            if (status != Lua.LUA_OK)
            {
                // El log tiene tope por función; la pausa depende de la racha de errores consecutivos.
                var repeatKey = scriptId + "::" + name;
                var count = (errorRepeatCounts.exists(repeatKey) ? errorRepeatCounts.get(repeatKey) : 0) + 1;
                errorRepeatCounts.set(repeatKey, count);
                var streak = (errorStreakCounts.exists(name) ? errorStreakCounts.get(name) : 0) + 1;
                errorStreakCounts.set(name, streak);
                var err = cleanLuaErrorMessage(Lua.tostring(state, -1));

                if (count <= MAX_ERROR_REPEATS)
                {
                    trace('[LuaRuntime:$scriptId] Error llamando $name: $err');
                    reportErrorOnScreen('[$scriptId] $name: $err');
                }

                if (streak >= MAX_ERROR_REPEATS && (name == "onUpdate" || name == "onUpdatePost" || name == "update" || name == "updatePost"))
                {
                    retryAfter.set(name, now + 0.5);
                }

                // Se restaura el stack a la altura previa en vez de pop(1): un pcall fallido puede dejar más de un valor.
                Lua.settop(state, stackBeforeCall);

                return false;
            }
            try { lastReturnValue = readValue(state, -1); }
            catch (eRet:Dynamic) { lastReturnValue = null; }
            Lua.settop(state, stackBeforeCall);
            retryAfter.remove(name);
            errorStreakCounts.remove(name);
            return true;
        }
        catch (e:Dynamic)
        {
            Lua.settop(state, stackBeforeCall);
            trace('[LuaRuntime:$scriptId] Excepción llamando $name: $e');
            reportErrorOnScreen('[$scriptId] $name: $e');
            return false;
        }
        #else
        return false;
        #end
    }

    // Solo la primera aparición de cada mensaje de error por script se muestra en pantalla.
    static var seenErrors:Map<String, Bool> = new Map();

    // De instancia: cada LuaRuntime es un script y las repeticiones se cuentan por script.
    var errorRepeatCounts:Map<String, Int> = new Map();
    var errorStreakCounts:Map<String, Int> = new Map();
    // Solo los callbacks por frame reciben una pausa breve; eventos y notas conservan todos sus intentos.
    var retryAfter:Map<String, Float> = new Map();
    static inline var MAX_ERROR_REPEATS:Int = 3;

    /**
     * LuaL.dostring() no nombra el chunk: Lua usa el inicio del código como chunkname ('[string "..."]:').
     * Se recorta ese prefijo y queda "línea: mensaje".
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
