package chimera.backend;

#if sys
import sys.FileSystem;
import sys.io.File;
#end

/**
 * Ronda 166: registro de efectos de la canción que Chimera quitó, desactivó o recortó (por mal funcionamiento
 * o por rendimiento). Se escribe en ./crash/efectos_<canción>_<fecha>.txt, una línea por motivo (sin repetir).
 */
class EffectReport
{
    static var _file:String = null;
    static var _seen:Map<String, Bool> = new Map();

    /** Llamar al crear PlayState: la próxima nota abre un archivo nuevo para esta canción. */
    public static function beginSong(song:String):Void
    {
        _file = null;
        _seen = new Map();
        _song = song != null ? song : "cancion";
    }
    static var _song:String = "cancion";

    public static function note(key:String, reason:String):Void
    {
        if (key == null || _seen.exists(key)) return;
        _seen.set(key, true);
        trace('[EffectReport] $reason');
        #if sys
        try
        {
            if (_file == null)
            {
                if (!FileSystem.exists('./crash/')) FileSystem.createDirectory('./crash/');
                var safeSong = ~/[^A-Za-z0-9_-]+/g.replace(_song, "_");
                var dateNow:String = Date.now().toString().split(" ").join("_").split(":").join("'");
                _file = './crash/efectos_${safeSong}_${dateNow}.txt';
                File.saveContent(_file, 'Efectos quitados/recortados por Chimera en "$_song"\n'
                    + 'Mod activo: ${ModContext.activeModDir}\n\n');
            }
            var t = (chimera.backend.Conductor.songPosition / 1000);
            var o = File.append(_file, false);
            o.writeString('[${Math.round(t * 10) / 10}s] $reason\n');
            o.close();
        }
        catch (e:Dynamic) { trace('[EffectReport] no se pudo escribir: $e'); }
        #end
    }
}
