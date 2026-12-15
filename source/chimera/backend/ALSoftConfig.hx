package chimera.backend;

import haxe.io.Path;

/**
 * Apunta OpenAL Soft a un alsoft.ini/.conf propio (variable ALSOFT_CONF) y lo genera si no existe.
 * @:keep + __init__: corre antes de main(), porque OpenAL Soft lee esa variable al inicializarse.
 */
@:keep class ALSoftConfig
{
    #if desktop
    static function __init__():Void
    {
        var origin:String = Sys.programPath();
        var binDir:String = Path.directory(Path.withoutExtension(origin));

        var configPath:String;
        #if windows
        configPath = binDir + "/plugins/alsoft.ini";
        #elseif mac
        configPath = Path.directory(binDir) + "/Resources/plugins/alsoft.conf";
        #else
        configPath = binDir + "/plugins/alsoft.conf";
        #end

        ensureConfigExists(configPath);
        Sys.putEnv("ALSOFT_CONF", configPath);
    }

    static function ensureConfigExists(configPath:String):Void
    {
        try
        {
            if (sys.FileSystem.exists(configPath)) return;

            var dir = Path.directory(configPath);
            if (!sys.FileSystem.exists(dir)) sys.FileSystem.createDirectory(dir);

            var content = "; Configuración de OpenAL Soft para Chimera Engine\n" +
                "; Generada automáticamente por ALSoftConfig.hx en el primer arranque.\n" +
                "; Podés editar este archivo libremente, no se sobreescribe si ya existe.\n\n" +
                "[general]\n" +
                "; Resampler de mejor calidad que el default (linear) — reduce\n" +
                "; artefactos audibles al reproducir sonidos a distinto pitch/rate.\n" +
                "resampler = cubic\n\n" +
                "; Más voces de audio simultáneas — útil con mods que reproducen\n" +
                "; muchos sonidos superpuestos (hitsounds, splash sounds, eventos).\n" +
                "sources = 256\n\n" +
                "; Frecuencia de muestreo de salida — 48000 es el estándar real de\n" +
                "; hardware de audio moderno, evita resampleo extra innecesario.\n" +
                "frequency = 48000\n\n" +
                "[stereo]\n" +
                "; Encoder de paneo estéreo con más precisión.\n" +
                "encoding = panpot\n";

            sys.io.File.saveContent(configPath, content);
        }
        catch (e:Dynamic)
        {
        }
    }
    #end
}
