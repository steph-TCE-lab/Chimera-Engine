package chimera.backend;

import haxe.Json;
import flixel.util.FlxColor;
import flixel.math.FlxMath;
import sys.FileSystem;
import sys.io.File;
using StringTools;

typedef WeekDataFile =
{
    var weekName:String;
    var storyName:String;
    var songs:Array<Array<Dynamic>>;
    var weekBackground:String;
    var weekCharacters:Array<String>;
    var difficulties:String;
    var ?hideStoryMode:Bool;
    var ?hideFreeplay:Bool;
    var ?hiddenUntilUnlocked:Bool;
    var ?startUnlocked:Bool;
    var weekBefore:String;
    var ?modDirectory:String;
    var ?freeplayColor:Array<Int>;
    // Ronda 55k: nombre del archivo (sin .json). Psych identifica las weeks por archivo: weekBefore
    // ("week1") apunta al archivo, no al "weekName" visible ("Week 1").
    var ?fileName:String;
}

class WeekData
{
    public static var weeksList:Array<WeekDataFile> = [];
    public static var storyWeeksList:Array<WeekDataFile> = [];

    public static function reloadWeeks():Void
    {
        weeksList = [];
        storyWeeksList = [];

        #if sys
        var searchPaths:Array<String> = [];

        searchPaths.push("assets/data/weeks/");
        searchPaths.push("assets/weeks/");
        searchPaths.push("weeks/");

        for (mod in Mods.getModsList())
        {
            searchPaths.push(Mods.getModsFolder() + mod + "/weeks/");
            searchPaths.push(Mods.getModsFolder() + mod + "/data/weeks/");
        }

        for (path in searchPaths)
        {
            if (!FileSystem.exists(path)) continue;

            // Ronda 12: weekList.txt real de Psych (WeekData.hx real,
            // bloque #if MODS_ALLOWED de reloadWeekFiles -- confirmado con
            // WebFetch directo del source real de ShadowMario/FNF-PsychEngine
            // antes de escribir esto, no inventado) -- cada carpeta de
            // weeks/ puede traer su propio weekList.txt (CoolUtil.coolTextFile:
            // un nombre de semana por línea, SIN extensión .json). Esas
            // semanas se cargan PRIMERO y en ESE orden exacto. Cualquier
            // .json de la carpeta que NO esté listado (o si la carpeta no
            // trae weekList.txt) se sigue cargando después vía el mismo
            // escaneo de directorio de siempre -- cero cambio de
            // comportamiento para una carpeta sin weekList.txt (el caso de
            // TODOS los mods auditados hasta ahora en este proyecto).
            var orderedNames = CoolUtil.coolTextFile(path + "weekList.txt");
            var loadedByList = new Map<String, Bool>();
            for (weekName in orderedNames)
            {
                if (weekName == null || weekName.length == 0) continue;
                if (loadedByList.exists(weekName)) continue; // línea repetida en el propio weekList.txt
                var fullPath = path + weekName + ".json";
                if (!FileSystem.exists(fullPath)) continue;
                loadWeekJson(fullPath, path, weekName);
                loadedByList.set(weekName, true);
            }

            var files = FileSystem.readDirectory(path);
            for (file in files)
            {
                if (!file.endsWith(".json")) continue;
                var weekNameFromFile = file.substr(0, file.length - 5);
                if (loadedByList.exists(weekNameFromFile)) continue; // ya cargada arriba en el orden de weekList.txt

                loadWeekJson(path + file, path, weekNameFromFile);
            }
        }

        // Ronda 55o: niveles de V-Slice (data/levels/<id>.json) como weeks, para que sus canciones
        // aparezcan en freeplay/historia (los charts se convierten en Song.convertVSliceChart).
        for (mod in Mods.getModsList())
        {
            var lv = Mods.getModsFolder() + mod + "/data/levels/";
            if (!FileSystem.exists(lv)) continue;
            for (file in FileSystem.readDirectory(lv))
                if (file.endsWith(".json")) loadVSliceLevel(lv + file, mod, file.substr(0, file.length - 5));
        }

        // Ronda 87: canciones Codename (songs/<Canción>/meta.json + charts/) del mod y de sus content/<pack>,
        // como weeks solo-freeplay (una por librería) si ninguna week Psych/V-Slice ya las lista.
        for (mod in Mods.getModsList())
            for (root in [mod].concat(Mods.getContentLayers(mod)))
                loadCodenameSongs(mod, root);

        for (week in weeksList)
        {
            if (week.hideStoryMode != true && week.songs != null && week.songs.length > 0
                && !isWeekHidden(week))
                storyWeeksList.push(week);
        }
        #end
    }

    #if sys
    /**
     * Parsea y registra un archivo de semana real (JSON), reutilizado tanto
     * por el camino real de weekList.txt (orden explícito) como por el
     * escaneo de directorio de siempre (fallback, semanas no listadas) --
     * mismo cuerpo real que reloadWeeks() ya tenía antes de ronda 12, solo
     * extraído a función propia para no duplicarlo entre los 2 caminos.
     */
    static function loadWeekJson(fullPath:String, path:String, weekNameGuess:String):Void
    {
        try
        {
            var content = File.getContent(fullPath);
            if (content == null || content.trim().length == 0) return;

            var week:WeekDataFile = Json.parse(content);
            if (week == null) return;

            week.fileName = weekNameGuess;
            if (week.weekName == null || week.weekName.length == 0)
                week.weekName = weekNameGuess;
            if (week.storyName == null || week.storyName.length == 0)
                week.storyName = week.weekName;
            if (week.songs == null) week.songs = [];
            if (week.weekBackground == null) week.weekBackground = "";
            if (week.weekCharacters == null) week.weekCharacters = [];
            if (week.difficulties == null || week.difficulties.length == 0)
                week.difficulties = "Normal";
            if (week.hideStoryMode == null) week.hideStoryMode = false;
            if (week.hideFreeplay == null) week.hideFreeplay = false;
            if (week.hiddenUntilUnlocked == null) week.hiddenUntilUnlocked = false;
            if (week.startUnlocked == null) week.startUnlocked = true;
            if (week.weekBefore == null) week.weekBefore = "";

            if (path.indexOf("mods/") != -1)
            {
                var parts = path.split("/");
                var idx = parts.indexOf("mods");
                if (idx != -1 && idx + 1 < parts.length)
                {
                    var modDir = parts[idx + 1];
                    if (modDir != null && modDir.length > 0 && modDir != "data" && modDir != "weeks")
                        week.modDirectory = modDir;
                }
            }

            // Ronda 64: identidad por nombre de ARCHIVO (como Psych), no por "weekName": mods como
            // 2 SHAGGY X MATT usan weekName "custom" en todas sus weeks y solo sobrevivía la primera.
            var exists = false;
            for (w in weeksList)
            {
                if (w.fileName == week.fileName && w.modDirectory == week.modDirectory)
                {
                    exists = true;
                    break;
                }
            }
            if (!exists) weeksList.push(week);
        }
        catch (e:Dynamic) {}
    }
    #end

    #if sys
    static function loadCodenameSongs(modDir:String, root:String):Void
    {
        var dir = Mods.getModsFolder() + root + "/songs/";
        if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) return;
        try
        {
            var found:Array<String> = [];
            for (e in FileSystem.readDirectory(dir))
                if (FileSystem.isDirectory(dir + e) && FileSystem.exists(dir + e + "/meta.json") && FileSystem.exists(dir + e + "/charts"))
                    found.push(e);
            if (found.length == 0) return;

            var listed = new Map<String, Bool>();
            for (w in weeksList)
                if (w.modDirectory == modDir && w.songs != null)
                    for (sa in w.songs) if (sa != null && sa.length > 0) listed.set(Song.formatToSongPath(Std.string(sa[0])), true);

            // Orden: data/freeplaySongs.json (Voiid Chronicles) > data/freeplaySonglist.txt (Codename) > alfabético
            var order:Array<String> = [];
            var dataDir = Mods.getModsFolder() + root + "/data/";
            if (FileSystem.exists(dataDir + "freeplaySongs.json"))
            {
                try
                {
                    var fj:Dynamic = CoolUtil.parseJsonLenient(File.getContent(dataDir + "freeplaySongs.json"));
                    var cats:Array<Dynamic> = (fj != null && fj.categories != null) ? fj.categories : [];
                    for (c in cats) { var ss:Array<Dynamic> = (c.songs != null) ? c.songs : []; for (sg in ss) if (sg != null && sg.name != null) order.push(Song.formatToSongPath(Std.string(sg.name))); }
                }
                catch (err:Dynamic) {}
            }
            if (order.length == 0 && FileSystem.exists(dataDir + "freeplaySonglist.txt"))
                for (l in File.getContent(dataDir + "freeplaySonglist.txt").split("\n")) { var t = StringTools.trim(l); if (t.length > 0) order.push(Song.formatToSongPath(t)); }
            found.sort(function(a, b) {
                var ia = order.indexOf(Song.formatToSongPath(a)), ib = order.indexOf(Song.formatToSongPath(b));
                if (ia == -1) ia = 99999;
                if (ib == -1) ib = 99999;
                return (ia != ib) ? ia - ib : Reflect.compare(a.toLowerCase(), b.toLowerCase());
            });

            var songs:Array<Array<Dynamic>> = [];
            for (e in found)
            {
                if (listed.exists(Song.formatToSongPath(e))) continue;
                var icon = "face";
                var color:Array<Int> = [146, 113, 253];
                try
                {
                    var meta:Dynamic = CoolUtil.parseJsonLenient(File.getContent(dir + e + "/meta.json"));
                    if (meta != null && meta.icon != null) icon = Std.string(meta.icon);
                    if (meta != null && meta.color != null)
                    {
                        var hex = StringTools.replace(Std.string(meta.color), "#", "");
                        var v = Std.parseInt("0x" + hex);
                        if (hex.length == 6 && v != null) color = [(v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF];
                    }
                }
                catch (err:Dynamic) {}
                songs.push([e, icon, color]);
            }
            if (songs.length == 0) return;
            var label = (root == modDir) ? modDir : root.substr(root.lastIndexOf("/") + 1);
            var id = "codename:" + root;
            for (w in weeksList) if (w.fileName == id && w.modDirectory == modDir) return;
            weeksList.push({
                weekName: label,
                storyName: label,
                songs: songs,
                weekBackground: "",
                weekCharacters: ["", "bf", "gf"],
                difficulties: "",
                hideStoryMode: true,
                hideFreeplay: false,
                hiddenUntilUnlocked: false,
                startUnlocked: true,
                weekBefore: "",
                modDirectory: modDir,
                fileName: id
            });
            trace('[WeekData] Codename: ${songs.length} canciones de "$root" (mod $modDir)');
        }
        catch (e:Dynamic) { trace('[WeekData] Error leyendo canciones Codename de $root: $e'); }
    }

    static function loadVSliceLevel(fullPath:String, modDir:String, id:String):Void
    {
        try
        {
            var lvl:Dynamic = Json.parse(File.getContent(fullPath));
            if (lvl == null || lvl.songs == null) return;
            var ids:Array<Dynamic> = lvl.songs;
            var songs:Array<Array<Dynamic>> = [];
            for (sid in ids)
            {
                var sname = Std.string(sid);
                var icon = "face";
                var metaPath = Mods.getModsFolder() + modDir + '/data/songs/$sname/$sname-metadata.json';
                try
                {
                    if (FileSystem.exists(metaPath))
                    {
                        var meta:Dynamic = Json.parse(File.getContent(metaPath));
                        if (meta != null && meta.playData != null && meta.playData.characters != null && meta.playData.characters.opponent != null)
                            icon = Std.string(meta.playData.characters.opponent);
                    }
                }
                catch (e:Dynamic) {}
                songs.push([sname, icon, [146, 113, 253]]);
            }
            for (w in weeksList) if (w.fileName == id && w.modDirectory == modDir) return; // ya hay una week Psych con ese id
            var week:WeekDataFile = {
                weekName: (lvl.name != null) ? Std.string(lvl.name) : id,
                storyName: (lvl.name != null) ? Std.string(lvl.name) : id,
                songs: songs,
                weekBackground: "",
                weekCharacters: ["", "bf", "gf"],
                difficulties: "Easy, Normal, Hard",
                hideStoryMode: (lvl.visible == false),
                hideFreeplay: false,
                hiddenUntilUnlocked: false,
                startUnlocked: true,
                weekBefore: "",
                modDirectory: modDir,
                fileName: id
            };
            weeksList.push(week);
            trace('[WeekData] Nivel V-Slice cargado como week: $id (${songs.length} canciones, mod $modDir)');
        }
        catch (e:Dynamic) { trace('[WeekData] Error leyendo nivel V-Slice $fullPath: $e'); }
    }
    #end

    public static function getFreeplaySongs():Array<String>
    {
        var songs:Array<String> = [];
        var mergedLists = Mods.mergeAllTextsNamed("data/freeplaySonglist.txt", "assets/");

        for (song in mergedLists)
        {
            if (!songs.contains(song)) songs.push(song);
        }

        for (week in weeksList)
        {
            if (week == null || week.hideFreeplay == true) continue;
            if (week.songs == null) continue;

            for (song in week.songs)
            {
                if (song == null || song.length == 0) continue;
                var songName:String = Std.string(song[0]);
                if (songName.length > 0 && !songs.contains(songName))
                    songs.push(songName);
            }
        }
        return songs;
    }

    public static function getWeek(index:Int):WeekDataFile
    {
        if (weeksList == null || weeksList.length == 0) return null;
        index = Std.int(FlxMath.bound(index, 0, weeksList.length - 1));
        return weeksList[index];
    }

    public static function getStoryWeek(index:Int):WeekDataFile
    {
        if (storyWeeksList == null || storyWeeksList.length == 0) return null;
        index = Std.int(FlxMath.bound(index, 0, storyWeeksList.length - 1));
        return storyWeeksList[index];
    }

    /**
     * Ronda 64: clave de guardado de la week (completada / puntaje). Psych usa el nombre de ARCHIVO
     * (WeekData.getWeekFileName); "weekName" se repite entre weeks (ej. "Custom Week" en 5-10 weeks del mismo mod).
     */
    public static function getWeekKey(week:WeekDataFile, index:Int):String
    {
        if (week == null) return 'week$index';
        if (week.fileName != null && week.fileName != "") return week.fileName.toLowerCase();
        if (week.weekName != null && week.weekName != "") return week.weekName.toLowerCase();
        return 'week$index';
    }

    public static function getWeekByName(name:String):WeekDataFile
    {
        if (weeksList == null || name == null) return null;
        for (week in weeksList)
        {
            if (week != null && week.weekName != null && week.weekName.toLowerCase() == name.toLowerCase())
                return week;
        }
        return null;
    }

    /** Ronda 55k: busca por nombre de archivo (como Psych), primero dentro del mismo mod. */
    public static function getWeekByFileName(name:String, ?modDir:String):WeekDataFile
    {
        if (weeksList == null || name == null) return null;
        var target = name.toLowerCase();
        var fallback:WeekDataFile = null;
        for (week in weeksList)
        {
            if (week == null || week.fileName == null || week.fileName.toLowerCase() != target) continue;
            if (week.modDirectory == modDir) return week;
            if (fallback == null) fallback = week;
        }
        return fallback;
    }

    public static function getWeekBySong(songName:String):WeekDataFile
    {
        if (weeksList == null || songName == null) return null;
        var target = songName.toLowerCase();

        for (week in weeksList)
        {
            if (week == null || week.songs == null) continue;
            for (song in week.songs)
            {
                if (song != null && song.length > 0 && Std.string(song[0]).toLowerCase() == target)
                    return week;
            }
        }
        return null;
    }

    public static function getSongCharacter(songName:String):String
    {
        if (weeksList == null || songName == null) return "face";
        var target = songName.toLowerCase();

        for (week in weeksList)
        {
            if (week == null || week.songs == null) continue;
            for (song in week.songs)
            {
                if (song != null && song.length > 0 && Std.string(song[0]).toLowerCase() == target)
                {
                    return (song.length > 1) ? Std.string(song[1]) : "face";
                }
            }
        }
        return "face";
    }

    /**
     * Determina si una week está desbloqueada:
     * - startUnlocked = true -> siempre desbloqueada.
     * - weekBefore = "<weekName>" -> requiere que esa week esté completada
     *   (Highscore.isWeekCompleted). Si weekBefore no existe en la lista,
     *   se ignora la restricción (evita bloqueos permanentes por typos).
     */
    public static function isWeekUnlocked(week:WeekDataFile):Bool
    {
        if (week == null) return false;
        if (week.startUnlocked == true) return true;
        if (week.weekBefore == null || week.weekBefore.length == 0) return true;

        var required = getWeekByFileName(week.weekBefore, week.modDirectory);
        if (required == null) required = getWeekByName(week.weekBefore);
        if (required == null) return true;

        return Highscore.isWeekCompleted(getWeekKey(required, -1));
    }

    /** true si la week debe ocultarse por completo del listado hasta desbloquearse */
    public static function isWeekHidden(week:WeekDataFile):Bool
    {
        if (week == null) return true;
        if (week.hiddenUntilUnlocked != true) return false;
        return !isWeekUnlocked(week);
    }

    public static function getSongColor(songName:String):FlxColor
    {
        var week = getWeekBySong(songName);

        // Ronda 55k: Psych usa el color de cada canción (songs[i][2]); "freeplayColor" a nivel week es
        // del formato viejo y queda solo como respaldo (antes pisaba el color por canción).
        if (week != null && week.songs != null)
        {
            for (song in week.songs)
            {
                if (song != null && song.length > 2 && Std.string(song[0]).toLowerCase() == songName.toLowerCase())
                {
                    var color:Array<Dynamic> = cast song[2];
                    if (color != null && color.length >= 3)
                    {
                        return FlxColor.fromRGB(Std.int(color[0]), Std.int(color[1]), Std.int(color[2]));
                    }
                }
            }
        }
        if (week != null && week.freeplayColor != null && week.freeplayColor.length >= 3)
            return FlxColor.fromRGB(week.freeplayColor[0], week.freeplayColor[1], week.freeplayColor[2]);
        return FlxColor.fromRGB(30, 10, 50);
    }
}