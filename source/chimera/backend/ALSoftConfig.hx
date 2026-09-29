package chimera.backend;

import haxe.io.Path;

/**
 * Apunta OpenAL Soft (el backend de audio real en desktop) a un archivo
 * de configuración custom (alsoft.ini/alsoft.conf) al arrancar el juego,
 * mejorando calidad de audio con ajustes que OpenAL Soft no usa por
 * defecto (resampler de mejor calidad, más voces simultáneas).
 *
 * @:keep + __init__ estático: se ejecuta automáticamente al cargar la
 * clase, ANTES de main() — necesario porque OpenAL Soft lee la variable
 * de entorno ALSOFT_CONF al inicializarse internamente, así que hay que
 * setearla lo antes posible.
 *
 * El archivo de config se GENERA automáticamente acá si no existe, en
 * vez de depender de copiarlo manualmente a plugins/ durante el build
 * (riesgo real: alguien arma un release, se olvida ese paso, y el juego
 * pierde silenciosamente esta mejora de audio sin que nadie lo note,
 * porque OpenAL Soft no da ningún error si el archivo falta). Así, el
 * primer arranque en cualquier máquina siempre deja la carpeta plugins/
 * con el archivo correcto, sin pasos manuales de por medio.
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

    /** Crea plugins/alsoft.ini (o .conf) con settings de calidad real si todavía no existe. Nunca sobreescribe uno ya presente, por si el usuario lo personalizó a mano. */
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
            // Si por permisos/entorno no se puede escribir, no es
            // crítico — OpenAL Soft simplemente usa sus defaults, el
            // juego sigue funcionando normal sin esta mejora de audio.
        }
    }
    #end
}
