package chimera.backend;

/**
 * Adaptación real de "ScriptableShader" de Codename Engine — pedido
 * explícito del usuario ("mejorar nuestro sistema de shaders viendo
 * Codename Engine", priorizando lo más pesado primero). Permite
 * asociar un script real (.hx o .lua, reutilizando el mismo
 * HScriptManager/loadScript/call ya existentes en nuestro motor) al
 * ciclo de vida de un shader real — con funciones "update"/"draw"
 * llamadas cada frame, y "create"/"destroy" en los momentos
 * correspondientes.
 *
 * A diferencia del ScriptableShader real de Codename (que integra HScript
 * directo con el objeto shader vía IHScriptCustomBehaviour, algo que
 * requeriría reestructurar nuestra arquitectura de shaders desde cero),
 * esta versión real es más simple y de menor riesgo: el script real
 * recibe el ID del shader como parámetro, y usa las funciones ya
 * existentes (setShaderFloat/Bool/Int) para modificarlo — mismo patrón
 * real ya usado por scripts de eventos/note types, sin necesitar una
 * integración más profunda con el objeto shader en sí.
 *
 * Convención real de carpeta: scripts/shaders/$name.hx o .lua (mismo
 * criterio real de convención por carpeta ya usado para custom_events/
 * y custom_notetypes/).
 */
class ScriptedShaderManager
{
    public static var instance:ScriptedShaderManager;

    // Mapa real: shaderId -> scriptId asociado (para poder llamar
    // update/draw/destroy específicamente sobre ese script).
    var attachedScripts:Map<String, String> = new Map();

    public function new()
    {
        instance = this;
    }

    /**
     * Asocia un script real al ciclo de vida de un shader — busca en
     * scripts/shaders/$name.hx o .lua (mismo criterio real de
     * convención por carpeta ya usado en el resto del motor). Llama
     * "create(shaderId)" real una vez si el script tiene esa función.
     */
    public function attachScript(shaderId:String, scriptName:String, activeModDir:String):Bool
    {
        var scriptId = "shader_" + HScriptManager.sanitizeScriptId(shaderId) + "_" + HScriptManager.sanitizeScriptId(scriptName);
        if (HScriptManager.instance.isActive(scriptId))
        {
            attachedScripts.set(shaderId, scriptId);
            return true;
        }

        var candidates = [
            Paths.modFolderPath('scripts/shaders/$scriptName.hx', activeModDir),
            Paths.modFolderPath('scripts/shaders/$scriptName.lua', activeModDir),
            Paths.getPreloadPath('scripts/shaders/$scriptName.hx'),
            Paths.getPreloadPath('scripts/shaders/$scriptName.lua'),
        ];

        for (path in candidates)
        {
            if (path == null || !sys.FileSystem.exists(path)) continue;
            if (HScriptManager.instance.loadScript(scriptId, path, false))
            {
                attachedScripts.set(shaderId, scriptId);
                try { HScriptManager.instance.call(scriptId, "create", [shaderId]); }
                catch (e:Dynamic) { trace('[ScriptedShaderManager] Error real en create() de "$scriptId": $e'); }
                return true;
            }
        }

        trace('[ScriptedShaderManager] No se encontró el script real "$scriptName" para el shader "$shaderId" (buscado en scripts/shaders/).');
        return false;
    }

    /**
     * Llama "update(shaderId, elapsed)" real en TODOS los scripts de
     * shader activos — llamado cada frame real desde PlayState, mismo
     * punto donde ya se actualiza ShaderManager.
     */
    public function updateAll(elapsed:Float):Void
    {
        for (shaderId in attachedScripts.keys())
        {
            var scriptId = attachedScripts.get(shaderId);
            try { HScriptManager.instance.call(scriptId, "update", [shaderId, elapsed]); }
            catch (e:Dynamic) {}
        }
    }

    /**
     * Llama "draw(shaderId)" real en TODOS los scripts de shader
     * activos — llamado cada frame real de dibujado, para scripts reales
     * que necesiten actualizar algo justo antes del render (patrón real
     * confirmado de ScriptableShader.draw() de Codename).
     */
    public function drawAll():Void
    {
        for (shaderId in attachedScripts.keys())
        {
            var scriptId = attachedScripts.get(shaderId);
            try { HScriptManager.instance.call(scriptId, "draw", [shaderId]); }
            catch (e:Dynamic) {}
        }
    }

    public function detachScript(shaderId:String):Void
    {
        var scriptId = attachedScripts.get(shaderId);
        if (scriptId == null) return;
        try { HScriptManager.instance.call(scriptId, "destroy", [shaderId]); }
        catch (e:Dynamic) {}
        HScriptManager.instance.unloadScript(scriptId);
        attachedScripts.remove(shaderId);
    }

    public function clearAll():Void
    {
        for (shaderId in attachedScripts.keys()) detachScript(shaderId);
    }
}
