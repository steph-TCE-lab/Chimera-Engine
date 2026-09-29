package chimera.backend;

/**
 * ModContext — resuelve rutas de búsqueda limitadas a UN mod específico
 * (el de la canción/gameplay actual), en vez de recorrer TODOS los mods
 * instalados en la carpeta mods/.
 *
 * Antes, LoadingState y Song.findChartCaseInsensitive iteraban
 * Mods.getModsList() completo (todos los mods presentes en disco) al
 * buscar scripts/charts/assets — con varios mods grandes instalados en
 * paralelo (cada uno con decenas de custom_events/custom_notetypes), esto
 * generaba búsquedas innecesarias y, peor, el riesgo real de que un
 * archivo de OTRO mod con el mismo nombre de evento/noteType se cargara
 * por error en el gameplay de un mod distinto (ej. dos mods que ambos
 * definen un evento "Flash Camera" con comportamiento diferente).
 *
 * Con ModContext, una vez que se sabe qué mod pertenece a la canción
 * actual (song.modDir), TODA la carga de esa canción se limita a:
 *   1) ese mod específico
 *   2) la carpeta base del juego (assets/) como fallback universal
 * — nunca a otros mods instalados que no tienen nada que ver con esa
 * canción.
 */
class ModContext
{
    /** Mod actualmente activo para la carga/gameplay en curso (null = ninguno, usar solo base). */
    public static var activeModDir(default, null):String = null;

    /** Fija el mod activo — llamar al empezar a cargar una canción/gameplay específico. */
    public static function setActive(modDir:String):Void
    {
        activeModDir = (modDir != null && modDir.length > 0 && modDir != "base") ? modDir : null;
        trace('[ModContext] Mod activo fijado a: ${activeModDir != null ? activeModDir : "(ninguno, solo base)"}');
    }

    /** Limpia el mod activo — llamar al salir de PlayState/volver a menús donde no aplica un mod específico. */
    public static function clear():Void
    {
        activeModDir = null;
    }

    /**
     * Lista de "mods a considerar" para la carga actual: SOLO el mod
     * activo (si hay uno fijado), nunca la lista completa de mods
     * instalados. Devuelve [] si no hay mod activo (caso base/vanilla).
     */
    public static function getRelevantMods():Array<String>
    {
        var result = (activeModDir != null) ? [activeModDir] : [];
        // DIAGNÓSTICO TEMPORAL — confirmar con certeza real qué mod está
        // activo en cada llamada, ante la sospecha real de mezcla de
        // mods pese al filtro ya implementado. Remover una vez
        // confirmado el comportamiento real.
        #if debug trace('[ModContext DEBUG] getRelevantMods() llamado — activeModDir="$activeModDir" -> devuelve $result'); #end
        return result;
    }

    /**
     * Construye la lista de carpetas candidatas para una ruta relativa
     * (ej. 'custom_events/', 'songs/baki/'), limitada al mod activo +
     * carpeta base — reemplazo directo de los `for (mod in
     * Mods.getModsList())` que recorrían todos los mods instalados.
     */
    public static function buildFolderList(relativePath:String):Array<String>
    {
        var result:Array<String> = [];
        for (mod in getRelevantMods())
        {
            var p = Mods.getModsFolder() + mod + '/' + relativePath;
            result.push(p);
            // Ronda 87: librerías content/<pack> (Codename)
            for (l in Mods.getContentLayers(mod)) result.push(Mods.getModsFolder() + l + '/' + relativePath);
        }
        var base = Paths.getPreloadPath(relativePath);
        if (!result.contains(base)) result.push(base);
        return result;
    }

    /**
     * Igual que buildFolderList, pero para cuando se conoce explícitamente
     * el mod de la canción (no depende de activeModDir global) — útil en
     * puntos donde el modDir ya se tiene a mano como parámetro (ej.
     * Song.findChartCaseInsensitive), evitando depender de un estado
     * global que podría no estar sincronizado en ese instante.
     */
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
