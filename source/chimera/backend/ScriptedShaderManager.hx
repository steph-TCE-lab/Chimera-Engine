package chimera.backend;

/**
 * Adaptación de ScriptableShader de Codename Engine: liga scripts/shaders/<name>.hx o .lua a un shader.
 * El script recibe el id del shader en create/update/draw/destroy y lo modifica con setShaderFloat/Bool/Int.
 */
class ScriptedShaderManager
{
    public static var instance:ScriptedShaderManager;

    var attachedScripts:Map<String, String> = new Map();

    public function new()
    {
        instance = this;
    }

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

    public function updateAll(elapsed:Float):Void
    {
        for (shaderId in attachedScripts.keys())
        {
            var scriptId = attachedScripts.get(shaderId);
            try { HScriptManager.instance.call(scriptId, "update", [shaderId, elapsed]); }
            catch (e:Dynamic) {}
        }
    }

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
