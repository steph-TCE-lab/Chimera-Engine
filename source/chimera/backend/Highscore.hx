package chimera.backend;

import flixel.util.FlxSave;

typedef SongScore = {
    var score:Int;
    var accuracy:Float;
    var fullClearType:String;
    var cleared:Bool;
}

/**
 * Estadísticas globales acumuladas reales — pedido documentado en
 * pendientes ("Estadísticas globales / logros"). Se integran en
 * Highscore (mismo save real, mismo propósito de persistencia de
 * progreso del jugador) en vez de crear infraestructura duplicada.
 */
typedef GlobalStats = {
    var songsPlayed:Int;
    var songsCleared:Int;
    var totalNotesHit:Int;
    var totalMisses:Int;
    var totalScore:Int;
    var bestCombo:Int;
    var totalPlayTimeMs:Float;
    var gameOvers:Int;
}

class Highscore
{
    static var songScores:Map<String, SongScore> = new Map();
    static var weekScores:Map<String, SongScore> = new Map();

    public static var globalStats:GlobalStats = {
        songsPlayed: 0, songsCleared: 0, totalNotesHit: 0, totalMisses: 0,
        totalScore: 0, bestCombo: 0, totalPlayTimeMs: 0, gameOvers: 0
    };

    static var save:FlxSave;
    static var initialized:Bool = false;

    static function init():Void
    {
        if (initialized) return;
        initialized = true;

        save = new FlxSave();
        chimera.backend.SafeSave.bind(save, "chimera_scores", CoolUtil.getSavePath());

        if (save.data.songScores != null)
            songScores = save.data.songScores;
        if (save.data.weekScores != null)
            weekScores = save.data.weekScores;
        if (save.data.completedWeeks != null)
            completedWeeks = save.data.completedWeeks;
        if (save.data.globalStats != null)
            globalStats = save.data.globalStats;
        if (save.data.seenCutscenes != null)
            seenCutscenes = save.data.seenCutscenes;
    }

    public static function saveSongScore(song:String, score:Int, difficulty:Int = 1, ?accuracy:Float = 0, ?fc:String = ""):Void
    {
        init();

        var key = getSongKey(song, difficulty);
        var existing = songScores.get(key);

        var shouldUpdate = (existing == null) || (score > existing.score);

        if (shouldUpdate)
        {
            songScores.set(key, {
                score: score,
                accuracy: accuracy,
                fullClearType: fc,
                cleared: true
            });
            flushSave();
        }
    }

    public static function saveWeekScore(week:String, score:Int, difficulty:Int = 1):Void
    {
        init();

        var key = getWeekKey(week, difficulty);
        var existing = weekScores.get(key);

        if (existing == null || score > existing.score)
        {
            weekScores.set(key, {
                score: score,
                accuracy: 0,
                fullClearType: "",
                cleared: true
            });
            flushSave();
        }
    }

    static var completedWeeks:Map<String, Bool> = new Map();

    public static function markWeekCompleted(weekName:String):Void
    {
        init();
        if (weekName == null) return;
        completedWeeks.set(weekName.toLowerCase(), true);
        save.data.completedWeeks = completedWeeks;
        save.flush();
    }

    public static function isWeekCompleted(weekName:String):Bool
    {
        init();
        if (weekName == null) return false;
        return completedWeeks.exists(weekName.toLowerCase());
    }

    // seenCutscenes -- gap real "seenCutscene" (Bob&Bosip script.lua x3,
    // seccion 6.11 de faltantes_pgm28engine.txt): flag persistente por
    // cancion/cutscene para no repetir la cutscene de inicio/fin de semana
    // si el jugador ya la vio antes. Mismo patron exacto que
    // completedWeeks/markWeekCompleted/isWeekCompleted de arriba (Map
    // persistido en el mismo FlxSave "chimera_scores", sin infraestructura
    // nueva). Id real usado: SONG.song (nombre de la cancion que dispara
    // la cutscene via startVideo(name, forMidSong=false, ...) -- ver
    // PlayState.finishVideoCutscene, que llama markCutsceneSeen
    // automaticamente al terminar/saltear una cutscene real de semana).
    static var seenCutscenes:Map<String, Bool> = new Map();

    public static function markCutsceneSeen(id:String):Void
    {
        init();
        if (id == null || id.length == 0) return;
        seenCutscenes.set(id.toLowerCase(), true);
        save.data.seenCutscenes = seenCutscenes;
        save.flush();
    }

    public static function isCutsceneSeen(id:String):Bool
    {
        init();
        if (id == null || id.length == 0) return false;
        return seenCutscenes.exists(id.toLowerCase());
    }

    public static function getSongScore(song:String, difficulty:Int = 1):SongScore
    {
        init();
        var key = getSongKey(song, difficulty);
        var data = songScores.get(key);
        return data != null ? data : {score: 0, accuracy: 0, fullClearType: "", cleared: false};
    }

    public static function getWeekScore(week:String, difficulty:Int = 1):SongScore
    {
        init();
        var key = getWeekKey(week, difficulty);
        var data = weekScores.get(key);
        return data != null ? data : {score: 0, accuracy: 0, fullClearType: "", cleared: false};
    }

    // ---- API compatible con Psych (Highscore.getScore/getRating/formatSong/resetSong) ----
    // Mods la llaman vía runHaxeCode ("import backend.Highscore; Highscore.getScore(...)").
    // Psych recibe el nombre formateado (Paths.formatToSongPath) o el nombre crudo según versión:
    // se prueban ambas formas contra la clave de Chimera (nombre en minúsculas).
    static function _findSong(song:String, difficulty:Int):SongScore
    {
        init();
        if (song == null) return null;
        for (candidate in [song, StringTools.replace(song, "-", " "), StringTools.replace(song, " ", "-")])
        {
            var data = songScores.get(getSongKey(candidate, difficulty));
            if (data != null) return data;
        }
        return null;
    }

    public static function getScore(song:String, difficulty:Int = 1):Int
    {
        var d = _findSong(song, difficulty);
        return d != null ? d.score : 0;
    }

    /** Psych: rating = ratingPercent (0..1). */
    public static function getRating(song:String, difficulty:Int = 1):Float
    {
        var d = _findSong(song, difficulty);
        return d != null ? d.accuracy : 0;
    }

    public static function formatSong(song:String, difficulty:Int = 1):String
    {
        return getSongKey(song, difficulty);
    }

    public static function resetSong(song:String, difficulty:Int = 1):Void
    {
        init();
        if (song == null) return;
        for (candidate in [song, StringTools.replace(song, "-", " "), StringTools.replace(song, " ", "-")])
            songScores.remove(getSongKey(candidate, difficulty));
        flushSave();
    }

    public static function isSongCleared(song:String, difficulty:Int = 1):Bool
    {
        var score = getSongScore(song, difficulty);
        return score.cleared;
    }

    static function getSongKey(song:String, difficulty:Int):String
    {
        return '${song.toLowerCase()}-${Song.difficultyFromInt(difficulty)}';
    }

    static function getWeekKey(week:String, difficulty:Int):String
    {
        return '${week.toLowerCase()}-${Song.difficultyFromInt(difficulty)}';
    }

    static function flushSave():Void
    {
        save.data.songScores = songScores;
        save.data.weekScores = weekScores;
        save.data.globalStats = globalStats;
        save.flush();
    }

    /**
     * Registra el resultado real de una canción terminada — llamado
     * desde PlayState al completar (o abandonar) una canción. Acumula
     * las estadísticas globales reales del jugador de forma persistente.
     */
    public static function recordSongPlayed(score:Int, notesHit:Int, misses:Int, maxCombo:Int, playTimeMs:Float, cleared:Bool):Void
    {
        init();
        globalStats.songsPlayed++;
        if (cleared) globalStats.songsCleared++;
        globalStats.totalNotesHit += notesHit;
        globalStats.totalMisses += misses;
        globalStats.totalScore += score;
        globalStats.totalPlayTimeMs += playTimeMs;
        if (maxCombo > globalStats.bestCombo) globalStats.bestCombo = maxCombo;
        flushSave();
    }

    /** Registra un game over real — llamado desde PlayState al morir. */
    public static function recordGameOver():Void
    {
        init();
        globalStats.gameOvers++;
        flushSave();
    }

    /** Precisión global real acumulada (0-100), calculada sobre el total histórico real de notas. */
    public static function getGlobalAccuracy():Float
    {
        init();
        var total = globalStats.totalNotesHit + globalStats.totalMisses;
        if (total <= 0) return 0;
        return (globalStats.totalNotesHit / total) * 100;
    }

    public static function getStats():GlobalStats
    {
        init();
        return globalStats;
    }

    public static function clearAll():Void
    {
        init();
        songScores.clear();
        weekScores.clear();
        flushSave();
    }
}