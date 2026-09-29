package chimera.backend;

import flixel.util.FlxSave;
#if sys
import sys.FileSystem;
import sys.io.File;
#end

/**
 * Ronda 92: bind de FlxSave a prueba de .sol ilegibles.
 * Si un .sol no se puede deserializar (ej. un script de mod guardó una instancia de clase en FlxG.save.data),
 * FlxSave.bind lo atrapa con `catch (e)`; ese camino arma un haxe.Exception con __hxcpp_get_exception_stack
 * y en este build crashea dentro de hxcpp (hx::FormatStack, acceso inválido) sin dejar crash report
 * (reproducido con Wine: .sol con clase inexistente -> page fault en el arranque).
 * Acá se valida el archivo con catch(e:Dynamic) (no crea haxe.Exception) y, si falla, se renombra a .corrupt.
 */
class SafeSave
{
    /** Valida el .sol (ruta nueva y legacy de flixel) antes de hacer bind. */
    public static function sanitize(name:String, ?localPath:String):Void
    {
        #if sys
        try
        {
            if (name == null || name.length == 0) return;
            var n:String = @:privateAccess FlxSave.validate(name);
            var lp:String = (localPath != null) ? @:privateAccess FlxSave.validate(localPath) : "";
            check(newPath(n, lp));
            check(@:privateAccess openfl.net.SharedObject.__getPath(lp, n));
        }
        catch (e:Dynamic) { trace('[SafeSave] Error validando "$name": $e'); }
        #end
    }

    /** sanitize + bind. */
    public static function bind(save:FlxSave, name:String, ?localPath:String):Bool
    {
        sanitize(name, localPath);
        return save.bind(name, localPath);
    }

    #if sys
    // Misma ruta que FlxSharedObject.getPath (flixel 6): <appStorage>/../../../<localPath o company>/<name>.sol
    static function newPath(name:String, localPath:String):String
    {
        if (localPath == "")
        {
            var company:String = null;
            try { company = openfl.Lib.current.stage.application.meta["company"]; } catch (e:Dynamic) {}
            localPath = (company == null || company == "") ? "HaxeFlixel" : @:privateAccess FlxSave.validate(company);
        }
        var dir = lime.system.System.applicationStorageDirectory;
        var path = haxe.io.Path.normalize('$dir/../../../$localPath') + "/";
        name = StringTools.replace(name, "//", "/");
        if (StringTools.startsWith(name, "/")) name = name.substr(1);
        if (StringTools.endsWith(name, "/")) name = name.substring(0, name.length - 1);
        if (name.indexOf("/") > -1)
        {
            var split = name.split("/");
            name = "";
            for (i in 0...(split.length - 1)) name += "#" + split[i] + "/";
            name += split[split.length - 1];
        }
        return path + name + ".sol";
    }

    static function check(path:String):Void
    {
        if (path == null || !FileSystem.exists(path) || FileSystem.isDirectory(path)) return;
        var content:String = null;
        try { content = File.getContent(path); } catch (e:Dynamic) { return; }
        if (content == null || content.length == 0) return;
        var ok = false;
        try
        {
            var u = new haxe.Unserializer(content);
            u.setResolver(cast {resolveEnum: Type.resolveEnum, resolveClass: FlxSave.resolveFlixelClasses});
            u.unserialize();
            ok = true;
        }
        catch (e:Dynamic) { trace('[SafeSave] "$path" no se puede leer ($e)'); }
        if (ok) return;
        try
        {
            var bak = path + ".corrupt";
            if (FileSystem.exists(bak)) FileSystem.deleteFile(bak);
            FileSystem.rename(path, bak);
            trace('[SafeSave] Renombrado a "$bak" (se crea un save nuevo)');
        }
        catch (e:Dynamic) { trace('[SafeSave] No se pudo renombrar "$path": $e'); }
    }
    #end
}
