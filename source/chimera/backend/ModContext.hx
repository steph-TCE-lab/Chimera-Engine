package chimera.backend;

/**
 * Limita la búsqueda de scripts/charts/assets al mod de la canción actual + assets/ base: un evento o noteType
 * con el mismo nombre en otro mod instalado no se carga por error.
 */
class ModContext
{
    public static var activeModDir(default, null):String = null;

    public static function setActive(modDir:String):Void
    {
        activeModDir = (modDir != null && modDir.length > 0 && modDir != "base") ? modDir : null;
        trace('[ModContext] Mod activo fijado a: ${activeModDir != null ? activeModDir : "(ninguno, solo base)"}');
    }

    public static function clear():Void
    {
        activeModDir = null;
    }

    public static function getRelevantMods():Array<String>
    {
        var result = (activeModDir != null) ? [activeModDir] : [];
        #if debug trace('[ModContext DEBUG] getRelevantMods() llamado — activeModDir="$activeModDir" -> devuelve $result'); #end
        return result;
    }

    public static function buildFolderList(relativePath:String):Array<String>
    {
        var result:Array<String> = [];
        for (mod in getRelevantMods())
        {
            var p = Mods.getModsFolder() + mod + '/' + relativePath;
            result.push(p);
            // Librerías content/<pack> de Codename.
            for (l in Mods.getContentLayers(mod)) result.push(Mods.getModsFolder() + l + '/' + relativePath);
        }
        var base = Paths.getPreloadPath(relativePath);
        if (!result.contains(base)) result.push(base);
        return result;
    }

    public static function buildFolderListFor(relativePath:String, ?explicitModDir:String):Array<String>
    {
        var result:Array<String> = [];
        var mod = (explicitModDir != null && explicitModDir.length > 0 && explicitModDir != "base")
            ? explicitModDir : activeModDir;
        if (mod != null)
        {
            result.push(Mods.getModsFolder() + mod + '/' + relativePath);
            for (l in Mods.getContentLayers(mod)) result.push(Mods.getModsFolder() + l + '/' + relativePath);
        }
        var base = Paths.getPreloadPath(relativePath);
        if (!result.contains(base)) result.push(base);
        return result;
    }
}
