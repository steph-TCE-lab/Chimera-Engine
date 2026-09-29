package chimera.backend;

import flixel.util.FlxSave;

/**
 * Sistema real de logros — pedido explícito, con la advertencia del
 * usuario de mantenerlo simple ("logros muy complicados de realizar").
 * Diseño real deliberadamente minimalista: cada logro es una condición
 * PURA evaluada directamente contra Highscore.globalStats (ya
 * implementado y persistido) — sin trackear eventos nuevos, sin
 * hooks adicionales en gameplay, sin estado intermedio propio. Un
 * logro se "gana" la primera vez que su condición es verdadera, y esa
 * ganancia se persiste (para no re-notificar cada vez que se cumple).
 */
typedef Achievement = {
    var id:String;
    var name:String;
    var description:String;
    var condition:Void->Bool;
}

class Achievements
{
    static var unlocked:Map<String, Bool> = new Map();
    static var save:FlxSave;
    static var initialized:Bool = false;

    static function init():Void
    {
        if (initialized) return;
        initialized = true;
        save = new FlxSave();
        chimera.backend.SafeSave.bind(save, "chimera_achievements", CoolUtil.getSavePath());
        if (save.data.unlocked != null) unlocked = save.data.unlocked;
    }

    // Lista real de logros — cada uno es una condición simple sobre
    // datos YA existentes en Highscore.globalStats. Agregar un logro
    // nuevo real es agregar una entrada más acá, sin tocar el resto
    // del motor.
    static var list:Array<Achievement> = [
        {
            id: "first_clear", name: "Primer Paso",
            description: "Completá tu primera canción.",
            condition: function() return Highscore.getStats().songsCleared >= 1
        },
        {
            id: "ten_songs", name: "Constante",
            description: "Jugá 10 canciones.",
            condition: function() return Highscore.getStats().songsPlayed >= 10
        },
        {
            id: "hundred_songs", name: "Veterano",
            description: "Jugá 100 canciones.",
            condition: function() return Highscore.getStats().songsPlayed >= 100
        },
        {
            id: "combo_50", name: "En Racha",
            description: "Alcanzá un combo de 50.",
            condition: function() return Highscore.getStats().bestCombo >= 50
        },
        {
            id: "combo_200", name: "Imparable",
            description: "Alcanzá un combo de 200.",
            condition: function() return Highscore.getStats().bestCombo >= 200
        },
        {
            id: "accuracy_90", name: "Precisión Quirúrgica",
            description: "Alcanzá 90% de precisión global (mínimo 100 notas).",
            condition: function() {
                var s = Highscore.getStats();
                return (s.totalNotesHit + s.totalMisses) >= 100 && Highscore.getGlobalAccuracy() >= 90;
            }
        },
        {
            id: "score_10000", name: "Puntaje Alto",
            description: "Acumulá 10,000 puntos totales.",
            condition: function() return Highscore.getStats().totalScore >= 10000
        },
        {
            id: "comeback", name: "No Te Rendís",
            description: "Tuviste un game over y seguiste jugando.",
            condition: function() {
                var s = Highscore.getStats();
                return s.gameOvers >= 1 && s.songsCleared >= 1;
            }
        },
    ];

    /**
     * Revisa TODOS los logros reales contra el estado actual de
     * Highscore.globalStats, y devuelve los que se acaban de
     * desbloquear en esta llamada (para poder mostrar una notificación
     * real solo la primera vez). Pensado para llamarse en momentos
     * puntuales reales (fin de canción, game over), no cada frame —
     * es una revisión completa de la lista, sin necesidad real de
     * optimizarla más para esa frecuencia de uso.
     */
    public static function checkNewlyUnlocked():Array<Achievement>
    {
        init();
        var newlyUnlocked:Array<Achievement> = [];
        for (ach in list)
        {
            if (unlocked.exists(ach.id)) continue;
            try
            {
                if (ach.condition())
                {
                    unlocked.set(ach.id, true);
                    newlyUnlocked.push(ach);
                }
            }
            catch (e:Dynamic) { trace('[Achievements] Error real evaluando "${ach.id}": $e'); }
        }
        if (newlyUnlocked.length > 0) flushSave();
        return newlyUnlocked;
    }

    public static function isUnlocked(id:String):Bool
    {
        init();
        return unlocked.exists(id);
    }

    public static function getAll():Array<Achievement>
    {
        init();
        return list;
    }

    public static function getUnlockedCount():Int
    {
        init();
        var count = 0;
        for (id in unlocked.keys()) count++;
        return count;
    }

    static function flushSave():Void
    {
        save.data.unlocked = unlocked;
        save.flush();
    }
}
