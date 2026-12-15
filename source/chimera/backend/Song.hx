package chimera.backend;

import haxe.Json;
import StringTools;
import sys.FileSystem;
import sys.io.File;

typedef SwagSong = {
    var song:String;
    var notes:Array<SwagSection>;
    var bpm:Float;
    var needsVoices:Bool;
    var ?speed:Null<Float>;
    var player1:String;
    var player2:String;
    var ?gfVersion:String;
    var ?stage:String;
    var ?arrowSkin:String;
    var ?splashSkin:String;
    var ?disableNoteRGB:Bool;
    var ?video:String;
    var ?validScore:Bool;
    var ?mania:Null<Int>;
    var ?sharedColumnFormat:Null<Bool>;
    // Song Variations (V-Slice): ids de variación (ej. ["erect", "pico"]) leídos de metadata.json.
    // Cada una usa el sufijo "-<id>" en el audio (Inst-erect.ogg) y en su chart/metadata.
    var ?songVariations:Array<String>;
    // Eventos a nivel raíz: [[strumTime, [[eventName, v1, v2], ...]], ...]
    var ?events:Array<Dynamic>;
}

typedef SwagSection = {
    var sectionNotes:Array<Dynamic>;
    var lengthInSteps:Int;
    var ?typeOfSection:Int;
    var mustHitSection:Bool;
    var ?bpm:Float;
    var ?changeBPM:Bool;
    var ?altAnim:Bool;
    var ?gfSection:Bool;
    var ?sectionBeats:Int;
    var ?sectionEvents:Array<Dynamic>;
}

class Song
{
    static var availabilityCacheContext:String = null;
    static var availableDifficultiesCache:Map<String, Array<String>> = new Map();
    static var availableVariationsCache:Map<String, Array<String>> = new Map();

    static function prepareAvailabilityCache():Void
    {
        var context = Std.string(Mods.assetRevision) + "|" + Std.string(ModContext.activeModDir)
            + "|" + Std.string(Mods.currentModDirectory) + "|" + Std.string(Mods.strictIsolation)
            + "|" + Std.string(Paths.currentLevel);
        if (context == availabilityCacheContext) return;
        availabilityCacheContext = context;
        availableDifficultiesCache = new Map();
        availableVariationsCache = new Map();
    }

    static function availabilityCacheKey(songName:String, modDir:String):String
        return (modDir == null ? "base" : modDir) + "|" + formatToSongPath(songName);

    public static function invalidateAvailableInfoCache():Void
    {
        availabilityCacheContext = null;
        availableDifficultiesCache = new Map();
        availableVariationsCache = new Map();
    }
    public static function debugPossiblePaths(jsonInput:String, folder:String, ?modDir:String):Array<String>
    {
        var formattedFolder:String = StringTools.replace((folder == null ? "" : folder).toLowerCase(), ' ', '-');
        var formattedSong:String   = StringTools.replace((jsonInput == null ? "" : jsonInput).toLowerCase(), ' ', '-');
        var paths:Array<String> = [];
        // Debe reflejar el mismo orden y las mismas llamadas que loadFromJson.
        if (modDir != null && modDir.length > 0)
        {
            paths.push(Paths.modFolderPath('data/$formattedFolder/$formattedSong.json', modDir));
            paths.push(Paths.modFolderPath('data/$formattedFolder/$formattedSong/$formattedSong.json', modDir));
            paths.push(Paths.modFolderPath('songs/$formattedFolder/$formattedSong.json', modDir));
            paths.push(Paths.modFolderPath('songs/$formattedFolder/$formattedSong/$formattedSong.json', modDir));
        }
        paths.push(Paths.modFolderPath('data/$formattedFolder/$formattedSong.json'));
        paths.push(Paths.modFolderPath('data/$formattedFolder/$formattedSong/$formattedSong.json'));
        paths.push(Paths.modFolderPath('songs/$formattedFolder/$formattedSong.json'));
        paths.push(Paths.modFolderPath('songs/$formattedFolder/$formattedSong/$formattedSong.json'));
        paths.push('assets/data/$formattedFolder/$formattedSong.json');
        paths.push('assets/data/$formattedFolder/$formattedSong/$formattedSong.json');
        paths.push('assets/data/songs/$formattedFolder/$formattedSong.json');
        paths.push('assets/data/songs/$formattedFolder/$formattedSong/$formattedSong.json');
        paths.push(Paths.mods('data/$formattedFolder/$formattedSong.json'));
        paths.push(Paths.mods('data/$formattedFolder/$formattedSong/$formattedSong.json'));
        paths.push(Paths.mods('songs/$formattedFolder/$formattedSong.json'));
        paths.push(Paths.mods('songs/$formattedFolder/$formattedSong/$formattedSong.json'));
        return paths;
    }

    public static function getAvailableVariations(songName:String, modDir:String = "base"):Array<String>
    {
        prepareAvailabilityCache();
        var cacheKey = availabilityCacheKey(songName, modDir);
        var cached = availableVariationsCache.get(cacheKey);
        if (cached != null) return cached.copy();
        var formatted = StringTools.replace(songName.toLowerCase(), ' ', '-');
        var found = readSongVariations(songName, formatted, modDir);
        var result = [""];
        for (v in found) if (v != null && v.length > 0 && !result.contains(v)) result.push(v);
        availableVariationsCache.set(cacheKey, result.copy());
        return result;
    }

    static function readSongVariations(folder:String, formattedFolder:String, ?modDir:String):Array<String>
    {
        var candidatePaths = [
            'data/$formattedFolder/metadata.json',
            'data/$folder/metadata.json',
        ];

        for (relPath in candidatePaths)
        {
            try
            {
                var fullPath:String = null;
                if (modDir != null && modDir.length > 0)
                {
                    var modPath = Paths.mods('$modDir/$relPath');
                    if (FileSystem.exists(modPath)) fullPath = modPath;
                }
                if (fullPath == null)
                {
                    var assetPath = 'assets/$relPath';
                    if (FileSystem.exists(assetPath)) fullPath = assetPath;
                }
                if (fullPath == null) continue;

                var raw = File.getContent(fullPath);
                var data:Dynamic = Json.parse(raw);

                if (Reflect.hasField(data, "songVariations"))
                {
                    var arr:Array<Dynamic> = Reflect.field(data, "songVariations");
                    return [for (v in arr) Std.string(v)];
                }
                if (Reflect.hasField(data, "playData"))
                {
                    var playData = Reflect.field(data, "playData");
                    if (playData != null && Reflect.hasField(playData, "songVariations"))
                    {
                        var arr2:Array<Dynamic> = Reflect.field(playData, "songVariations");
                        return [for (v in arr2) Std.string(v)];
                    }
                }
            }
            catch (e:Dynamic) {}
        }

        return [];
    }

    static function remapNotesToMania4K(swag:SwagSong):Void
    {
        var originalMania = (swag.mania != null && swag.mania > 0) ? swag.mania : 4;
        if (originalMania <= 4)
        {
            swag.mania = 4;
            return;
        }

        for (sec in swag.notes)
        {
            if (sec == null || sec.sectionNotes == null) continue;
            for (n in sec.sectionNotes)
            {
                if (n == null || n.length < 2) continue;
                var noteData:Int = Std.int(n[1]);
                // Módulo en 2 pasos: contra el mania original (preserva el lado jugador/oponente en duetos) y luego contra 4.
                n[1] = (noteData % originalMania) % 4;
            }
        }

        swag.mania = 4;
        trace('[Song] forceMania4K real aplicado — chart remapeado de ${originalMania}K a 4K, todas las notas reales preservadas.');
    }

    public static function loadFromJson(jsonInput:String, folder:String, ?modDir:String):SwagSong
    {
        if (jsonInput == null) jsonInput = "";
        if (folder   == null) folder    = "";

        var rawJson:String        = null;
        var formattedFolder:String = StringTools.replace(folder.toLowerCase(),    ' ', '-');
        var formattedSong:String   = StringTools.replace(jsonInput.toLowerCase(), ' ', '-');

        if (codenameSongRel(formattedFolder, modDir) != null)
            rawJson = convertCodenameChart(formattedFolder, formattedSong, modDir);

        var possiblePaths:Array<String> = [];
        // Formato Psych: el chart vive en data/<songFolder>/ y el audio en songs/<audioFolder>/, con nombres independientes.
        // songs/ queda como fallback para mods que ponen chart y audio en la misma carpeta.
        if (modDir != null && modDir.length > 0)
        {
            possiblePaths.push(Paths.modFolderPath('data/$formattedFolder/$formattedSong.json', modDir));
            possiblePaths.push(Paths.modFolderPath('data/$formattedFolder/$formattedSong/$formattedSong.json', modDir));
            possiblePaths.push(Paths.modFolderPath('songs/$formattedFolder/$formattedSong.json', modDir));
            possiblePaths.push(Paths.modFolderPath('songs/$formattedFolder/$formattedSong/$formattedSong.json', modDir));
        }
        possiblePaths.push(Paths.modFolderPath('data/$formattedFolder/$formattedSong.json'));
        possiblePaths.push(Paths.modFolderPath('data/$formattedFolder/$formattedSong/$formattedSong.json'));
        possiblePaths.push(Paths.modFolderPath('songs/$formattedFolder/$formattedSong.json'));
        possiblePaths.push(Paths.modFolderPath('songs/$formattedFolder/$formattedSong/$formattedSong.json'));
        possiblePaths.push('assets/data/$formattedFolder/$formattedSong.json');
        possiblePaths.push('assets/data/$formattedFolder/$formattedSong/$formattedSong.json');
        possiblePaths.push('assets/data/songs/$formattedFolder/$formattedSong.json');
        possiblePaths.push('assets/data/songs/$formattedFolder/$formattedSong/$formattedSong.json');
        possiblePaths.push(Paths.mods('data/$formattedFolder/$formattedSong.json'));
        possiblePaths.push(Paths.mods('data/$formattedFolder/$formattedSong/$formattedSong.json'));
        possiblePaths.push(Paths.mods('songs/$formattedFolder/$formattedSong.json'));
        possiblePaths.push(Paths.mods('songs/$formattedFolder/$formattedSong/$formattedSong.json'));

        if (rawJson == null) for (path in possiblePaths)
        {
            if (Paths.exists(path))
            {
                var content = Paths.getTextFromFile(path);
                if (content != null && StringTools.trim(content).length > 0)
                {
                    rawJson = content;
                    break;
                }
            }
        }

        // Fallback al chart base sin sufijo de dificultad. El sufijo solo se quita si coincide exacto con una dificultad
        // conocida al final: cortar por el primer "-" rompe nombres como "corrupted-hero-v2".
        if (rawJson == null || StringTools.trim(rawJson).length == 0)
        {
            var knownDiffs = ["easy", "normal", "hard", "erect", "nightmare"];
            var baseName:String = null;
            for (d in knownDiffs)
            {
                var suffix = "-" + d;
                if (formattedSong.length > suffix.length && StringTools.endsWith(formattedSong, suffix))
                {
                    baseName = formattedSong.substr(0, formattedSong.length - suffix.length);
                    break;
                }
            }

            if (baseName != null && baseName != formattedSong)
            {
                var fallbackPaths:Array<String> = [];
                if (modDir != null && modDir.length > 0)
                {
                    fallbackPaths.push(Paths.modFolderPath('data/$formattedFolder/$baseName.json', modDir));
                    fallbackPaths.push(Paths.modFolderPath('songs/$formattedFolder/$baseName.json', modDir));
                }
                fallbackPaths.push(Paths.modFolderPath('data/$formattedFolder/$baseName.json'));
                fallbackPaths.push(Paths.modFolderPath('songs/$formattedFolder/$baseName.json'));
                fallbackPaths.push('assets/data/$formattedFolder/$baseName.json');
                fallbackPaths.push('assets/data/songs/$formattedFolder/$baseName.json');
                fallbackPaths.push(Paths.mods('data/$formattedFolder/$baseName.json'));
                fallbackPaths.push(Paths.mods('songs/$formattedFolder/$baseName.json'));
                for (path in fallbackPaths)
                {
                    if (Paths.exists(path))
                    {
                        var content = Paths.getTextFromFile(path);
                        if (content != null && StringTools.trim(content).length > 0)
                        {
                            rawJson = content;
                            break;
                        }
                    }
                }
            }
        }

        if (rawJson == null || StringTools.trim(rawJson).length == 0)
        {
            rawJson = findChartCaseInsensitive(formattedFolder, formattedSong, modDir);
        }

        // Chart V-Slice (data/songs/<song>/<song>-chart.json + -metadata.json): se convierte en memoria a formato
        // psych_v1 (lados absolutos) y sigue por el resto del pipeline.
        if (rawJson == null || StringTools.trim(rawJson).length == 0)
        {
            rawJson = convertVSliceChart(formattedFolder, formattedSong, modDir);
        }

        if (rawJson == null || StringTools.trim(rawJson).length == 0)
            return getDefaultSong(folder);

        try
        {
            var songData:Dynamic = Json.parse(rawJson);
            var swag:SwagSong;

            // Charts "psych_v1_convert" (conversor V-Slice -> Psych) usan JSON plano donde "song" es el título (String).
            // Solo se trata como formato anidado ({"song": {...}}) si "song" es un objeto.
            var songField:Dynamic = Reflect.hasField(songData, "song") ? Reflect.field(songData, "song") : null;
            if (songField != null && !Std.isOfType(songField, String))
                swag = cast songField;
            else
                swag = cast songData;

            if (swag.speed   == null || Math.isNaN(swag.speed)) swag.speed     = 1.0;
            if (swag.player1 == null)                            swag.player1   = "bf";
            if (swag.player2 == null)                            swag.player2   = "dad";
            // Psych Song.onLoadJson: charts viejos guardan GF en "player3". Codename usa "gf".
            if (swag.gfVersion == null)
            {
                var p3:Dynamic = Reflect.field(swag, "player3");
                var cnGf:Dynamic = Reflect.field(swag, "gf");
                if (p3 != null && Std.string(p3).length > 0) swag.gfVersion = Std.string(p3);
                else if (cnGf != null && Std.isOfType(cnGf, String) && Std.string(cnGf).length > 0) swag.gfVersion = Std.string(cnGf);
            }
            if (swag.gfVersion == null)                          swag.gfVersion = "gf";
            // Psych Song.onLoadJson (0.6/0.7): sin "events" raíz, los eventos viejos son notas con noteData < 0
            // ([t, -1, nombre, v1, v2]) y se pasan a events. Con "events" presente Psych las ignora: se quitan igual.
            if (swag.notes != null)
            {
                var hadEvents:Bool = (swag.events != null);
                var legacyEvents:Array<Dynamic> = [];
                for (sec in swag.notes)
                {
                    if (sec == null || sec.sectionNotes == null) continue;
                    var kept:Array<Dynamic> = [];
                    for (n in sec.sectionNotes)
                    {
                        var arr:Array<Dynamic> = cast n;
                        if (arr != null && arr.length >= 3)
                        {
                            var d:Null<Float> = Std.parseFloat(Std.string(arr[1]));
                            if (d != null && !Math.isNaN(d) && d < 0)
                            {
                                if (!hadEvents)
                                    legacyEvents.push([arr[0], [[arr[2], arr.length > 3 ? arr[3] : "", arr.length > 4 ? arr[4] : ""]]]);
                                continue;
                            }
                        }
                        kept.push(n);
                    }
                    sec.sectionNotes = kept;
                }
                if (!hadEvents && legacyEvents.length > 0)
                {
                    swag.events = legacyEvents;
                    trace('[Song] "$folder": ${legacyEvents.length} evento(s) legacy (noteData -1) convertidos a events (Psych onLoadJson)');
                }
            }
            if (swag.stage   == null)                            swag.stage     = "stage";

            // mania: cantidad de teclas. Si el JSON no lo declara (o declara 0) se infiere del rawData máximo del chart.
            // En cualquier variante de 4K ningún rawData supera 7; un valor >= 8 implica más de 4 columnas.
            var explicitMania:Bool = (swag.mania != null && swag.mania > 0);
            if (!explicitMania) swag.mania = 4;
            if (swag.mania > 16) swag.mania = 16;
            var explicitShared:Bool = (swag.sharedColumnFormat == true);
            swag.sharedColumnFormat = false;

            // Charts Psych 1.0 ("format" empieza con "psych_v1") guardan el lado absoluto: 0..K-1 jugador, K..2K-1 oponente,
            // sin mirar mustHitSection. Se convierten una vez al formato relativo (inversa de Song.convert de Psych 1.0).
            var chartFormat:Dynamic = Reflect.field(swag, "format");
            if (chartFormat == null) chartFormat = Reflect.field(songData, "format");
            var isPsychV1:Bool = (chartFormat != null && StringTools.startsWith(Std.string(chartFormat), "psych_v1"));
            if (isPsychV1 && swag.notes != null)
            {
                convertAbsoluteSidesToRelative(cast swag.notes, swag.mania);
                Reflect.setField(swag, "format", "chimera_legacy");
                trace('[Song] "$folder": chart format "$chartFormat" (Psych 1.0, lados absolutos) convertido a formato relativo a mustHitSection.');
            }

            var overallMax:Int = -1;
            var trackOverallMax = true;

            if (swag.notes != null)
            {
                var validNotes:Array<SwagSection> = [];
                for (sec in swag.notes)
                {
                    if (sec == null) continue;
                    if (sec.sectionNotes == null) sec.sectionNotes = [];
                    if (sec.sectionEvents == null) sec.sectionEvents = [];

                    var validSecNotes:Array<Dynamic> = [];
                    for (note in sec.sectionNotes)
                    {
                        if (note == null) continue;
                        var noteArr:Array<Dynamic> = cast note;
                        if (noteArr == null || noteArr.length < 2) continue;
                        var t:Float = Std.parseFloat(Std.string(noteArr[0]));
                        if (Math.isNaN(t)) continue;
                        var rawData:Int = Std.parseInt(Std.string(noteArr[1]));
                        if (rawData < 0) rawData = 0;

                        if (trackOverallMax && rawData > overallMax) overallMax = rawData;

                        validSecNotes.push(note);
                    }
                    sec.sectionNotes = validSecNotes;
                    validNotes.push(sec);
                }
                swag.notes = validNotes;
            }
            else
            {
                swag.notes = [];
            }

            // Con mania explícito N, rawData debe estar en 0..2N-1; si las notas lo exceden se corrige al mínimo necesario.
            if (explicitMania && overallMax >= 0)
            {
                var maxValidIndex = (swag.mania * 2) - 1;
                if (overallMax > maxValidIndex)
                {
                    var neededMania = Std.int(Math.min(Math.ceil((overallMax + 1) / 2), 16));
                    trace('[Song] "$folder": el chart declara mania=${swag.mania} pero usa notas hasta el índice $overallMax (excede el rango válido 0-$maxValidIndex).');
                    trace('[Song] Esto suele ser un error del creador del chart al declarar "mania" en el JSON — ajustando automáticamente a mania=$neededMania para no dejar notas fuera de rango.');
                    swag.mania = neededMania;
                }
            }

            // Psych 1.0 nunca usa formato de columnas compartidas: no aplicar la heurística a esos charts.
            if (explicitShared && overallMax >= 0)
            {
                swag.sharedColumnFormat = true;
                if (!explicitMania) swag.mania = Std.int(Math.min(overallMax + 1, 16));
            }
            else if (!explicitMania && overallMax > 3 && !isPsychV1)
            {
                // Con overallMax <= 7 el chart es siempre 4K relativo (Psych: rawData > 3 invierte lado): la heurística solo decide
                // si overallMax > 7. Una sección cuenta como mixta si ambos rangos tienen al menos 30 % de sus notas.
                var legacyK:Int = Std.int(Math.ceil((overallMax + 1) / 2));
                var mixedCount = 0;
                var totalSections = swag.notes.length;
                for (sec in swag.notes)
                {
                    var lowCount = 0, highCount = 0;
                    for (note in sec.sectionNotes)
                    {
                        var noteArr:Array<Dynamic> = cast note;
                        if (noteArr == null || noteArr.length < 2) continue;
                        var rawData:Int = Std.parseInt(Std.string(noteArr[1]));
                        if (rawData < legacyK) lowCount++; else highCount++;
                    }
                    var secTotal = lowCount + highCount;
                    if (secTotal > 0 && lowCount >= secTotal * 0.3 && highCount >= secTotal * 0.3)
                        mixedCount++;
                }
                var mixedRatio = totalSections > 0 ? mixedCount / totalSections : 0;

                if (mixedRatio > 0.35 && overallMax <= 7)
                    trace('[Song] "$folder": mixedRatio=${Math.round(mixedRatio * 100)}% pero overallMax<=7 -> 4K relativo (como Psych). Si el chart es realmente de columnas compartidas, declarar "sharedColumnFormat": true en el JSON.');

                if (mixedRatio > 0.35 && overallMax > 7)
                {
                    swag.sharedColumnFormat = true;
                    swag.mania = Std.int(Math.min(overallMax + 1, 16));
                }
                else if (overallMax > 7)
                {
                    var inferred = Std.int((overallMax + 1) / 2);
                    if (inferred > 4) swag.mania = Std.int(Math.min(inferred, 16));
                }
            }

            if (chimera.backend.ClientPrefs.forceMania4K) remapNotesToMania4K(swag);

            swag.songVariations = readSongVariations(folder, formattedFolder, modDir);

            return swag;
        }
        catch (e:Dynamic)
        {
            return getDefaultSong(folder);
        }
    }

    /**
     * Busca en parentDir una subcarpeta cuyo nombre coincida sin distinguir mayúsculas: formatToSongPath() normaliza
     * a minúsculas y FileSystem.exists() puede ser case-sensitive según la plataforma.
     */
    static function resolveFolderCaseInsensitive(parentDir:String, targetLower:String):String
    {
        if (parentDir == null || !FileSystem.exists(parentDir)) return null;
        try
        {
            for (entry in FileSystem.readDirectory(parentDir))
            {
                var full = parentDir + entry;
                if (!FileSystem.isDirectory(full)) continue;
                if (entry.toLowerCase() == targetLower)
                    return full.endsWith("/") ? full : full + "/";
            }
        }
        catch (e:Dynamic) {}
        return null;
    }

    static function vsliceSongDir(folder:String, ?modDir:String):String
    {
        var cands:Array<String> = [];
        if (modDir != null && modDir.length > 0) cands.push(Paths.mods('$modDir/data/songs/$folder/'));
        cands.push(Paths.modFolderPath('data/songs/$folder/'));
        cands.push('assets/data/songs/$folder/');
        cands.push('assets/preload/data/songs/$folder/');
        for (c in cands)
            if (c != null && FileSystem.exists(c + '$folder-chart.json')) return c;
        return null;
    }

    /** Dificultades declaradas por un chart V-Slice (playData.difficulties + variaciones). null si no es V-Slice. */
    public static function getVSliceDifficulties(folder:String, ?modDir:String):Array<String>
    {
        var dir = vsliceSongDir(folder, modDir);
        if (dir == null) return null;
        var out:Array<String> = [];
        try
        {
            var meta:Dynamic = Json.parse(File.getContent(dir + '$folder-metadata.json'));
            var pd:Dynamic = meta != null ? meta.playData : null;
            var list:Array<Dynamic> = pd != null ? pd.difficulties : null;
            if (list != null) for (d in list) out.push(Std.string(d).toLowerCase());
            var vars:Array<Dynamic> = pd != null ? pd.songVariations : null;
            if (vars != null)
                for (v in vars)
                {
                    var vn = Std.string(v).toLowerCase();
                    try
                    {
                        var vm:Dynamic = Json.parse(File.getContent(dir + '$folder-metadata-$vn.json'));
                        var vl:Array<Dynamic> = (vm != null && vm.playData != null) ? vm.playData.difficulties : null;
                        if (vl != null) for (d in vl) { var dn = Std.string(d).toLowerCase(); if (!out.contains(dn)) out.push(dn); }
                    }
                    catch (e:Dynamic) {}
                }
        }
        catch (e:Dynamic) {}
        if (out.length == 0) out.push("normal");
        return out;
    }

    /**
     * Nombres de stage V-Slice -> Psych, como el importador de Psych 1.0 (VSlice.hx): mainStage->stage, etc.
     * Si el mod trae data/stages/<nombre>.json (V-Slice) o stages/<nombre>.json se respeta el nombre original.
     */
    static function vsliceStageName(name:String, ?modDir:String):String
    {
        var mapped:String = switch (name)
        {
            case "mainStage": "stage";
            case "spookyMansion": "spooky";
            case "phillyTrain": "philly";
            case "limoRide": "limo";
            case "mallXmas": "mall";
            case "tankmanBattlefield": "tank";
            default: null;
        }
        if (mapped == null) return name;
        for (rel in ['data/stages/$name.json', 'stages/$name.json'])
        {
            var p = Paths.modFolderPath(rel, modDir);
            if (p != null && FileSystem.exists(p)) return name;
        }
        return mapped;
    }

    /** Notestyle de V-Slice (data/notestyles/<id>.json) -> textura Psych (assets.note.assetPath sin "lib:"). */
    public static function vsliceNoteStyleTexture(modRoot:String, styleId:String):String
    {
        if (styleId == null || styleId.length == 0) return null;
        var p = modRoot + "data/notestyles/" + styleId + ".json";
        if (!FileSystem.exists(p)) return null;
        try
        {
            var j:Dynamic = Json.parse(File.getContent(p));
            var a:Dynamic = j != null ? j.assets : null;
            if (a == null || a.note == null || a.note.assetPath == null) return null;
            var ap:String = Std.string(a.note.assetPath);
            var ci = ap.indexOf(":");
            if (ci != -1) ap = ap.substr(ci + 1);
            for (base in ["images/", "shared/images/"])
                if (FileSystem.exists(modRoot + base + ap + ".xml") && (FileSystem.exists(modRoot + base + ap + ".png") || FileSystem.exists(modRoot + base + ap + ".astc")))
                    return ap;
        }
        catch (e:Dynamic) { trace('[Song] notestyle V-Slice "$styleId": $e'); }
        return null;
    }

    /**
     * holdNote.assetPath del notestyle V-Slice (tira de 8 columnas sin XML: pieza/final por dirección).
     * Registra la tira en Paths (atlas sintético) y devuelve la clave, o null si no hay imagen.
     */
    public static function vsliceNoteStyleHold(modRoot:String, styleId:String):String
    {
        if (styleId == null || styleId.length == 0) return null;
        var p = modRoot + "data/notestyles/" + styleId + ".json";
        if (!FileSystem.exists(p)) return null;
        try
        {
            var j:Dynamic = Json.parse(File.getContent(p));
            var h:Dynamic = (j != null && j.assets != null) ? j.assets.holdNote : null;
            if (h == null || h.assetPath == null) return null;
            var ap:String = Std.string(h.assetPath);
            var ci = ap.indexOf(":");
            if (ci != -1) ap = ap.substr(ci + 1);
            for (base in ["images/", "shared/images/"])
                if (FileSystem.exists(modRoot + base + ap + ".png") || FileSystem.exists(modRoot + base + ap + ".astc"))
                {
                    if (!FileSystem.exists(modRoot + base + ap + ".xml")) Paths.registerHoldStrip(ap, h.isPixel == true);
                    return ap;
                }
        }
        catch (e:Dynamic) { trace('[Song] holdNote V-Slice "$styleId": $e'); }
        return null;
    }

    /**
     * holdNoteCover del notestyle V-Slice: {left|down|up|right: {asset, start, hold, end, ox, oy}} o null.
     * Solo direcciones cuyo atlas existe (.xml) y con prefijos de inicio/hold; enabled=false o sin datos -> null.
     */
    public static function vsliceNoteStyleCovers(modRoot:String, styleId:String):Dynamic
    {
        if (styleId == null || styleId.length == 0) return null;
        var p = modRoot + "data/notestyles/" + styleId + ".json";
        if (!FileSystem.exists(p)) return null;
        try
        {
            var j:Dynamic = Json.parse(File.getContent(p));
            var c:Dynamic = (j != null && j.assets != null) ? j.assets.holdNoteCover : null;
            if (c == null || c.data == null || c.data.enabled == false) return null;
            var out:Dynamic = {};
            var n = 0;
            var off:Array<Dynamic> = (c.offsets != null && Std.isOfType(c.offsets, Array)) ? c.offsets : [0, 0];
            for (dir in ["left", "down", "up", "right"])
            {
                var d:Dynamic = Reflect.field(c.data, dir);
                if (d == null || d.assetPath == null || d.start == null || d.hold == null) continue;
                var ap:String = Std.string(d.assetPath);
                var ci = ap.indexOf(":");
                if (ci != -1) ap = ap.substr(ci + 1);
                var ok = false;
                for (base in ["images/", "shared/images/"])
                    if (FileSystem.exists(modRoot + base + ap + ".xml")) { ok = true; break; }
                if (!ok) continue;
                Reflect.setField(out, dir, {asset: ap, start: Std.string(d.start.prefix), hold: Std.string(d.hold.prefix),
                    end: d.end != null ? Std.string(d.end.prefix) : null,
                    ox: off.length > 0 ? Std.parseFloat(Std.string(off[0])) : 0, oy: off.length > 1 ? Std.parseFloat(Std.string(off[1])) : 0});
                n++;
            }
            return n > 0 ? out : null;
        }
        catch (e:Dynamic) { trace('[Song] holdNoteCover V-Slice "$styleId": $e'); }
        return null;
    }

    public static function vsliceNoteStyleSplash(modRoot:String, styleId:String):String
    {
        if (styleId == null || styleId.length == 0) return null;
        var p = modRoot + "data/notestyles/" + styleId + ".json";
        if (!FileSystem.exists(p)) return null;
        try
        {
            var j:Dynamic = Json.parse(File.getContent(p));
            var sp:Dynamic = (j != null && j.assets != null) ? j.assets.noteSplash : null;
            if (sp == null || sp.assetPath == null || (sp.data != null && sp.data.enabled == false)) return null;
            var ap:String = Std.string(sp.assetPath);
            var ci = ap.indexOf(":");
            if (ci != -1) ap = ap.substr(ci + 1);
            for (base in ["images/", "shared/images/"])
                if (FileSystem.exists(modRoot + base + ap + ".xml")) return ap;
        }
        catch (e:Dynamic) { trace('[Song] noteSplash V-Slice "$styleId": $e'); }
        return null;
    }

    /** Note kinds de V-Slice (scripts/notes/*.hxc: noteKind = '...', noteStyleId = '...') -> estilo. Lectura de texto. */
    static function vsliceKindStyles(modRoot:String):Map<String, String>
    {
        var out = new Map<String, String>();
        var d = modRoot + "scripts/notes/";
        if (!FileSystem.exists(d)) return out;
        var reKind = ~/noteKind\s*=\s*['"]([^'"]+)['"]/;
        var reStyle = ~/noteStyleId\s*=\s*['"]([^'"]+)['"]/;
        for (f in FileSystem.readDirectory(d))
        {
            if (!StringTools.endsWith(f.toLowerCase(), ".hxc")) continue;
            try
            {
                var txt = File.getContent(d + f);
                if (reKind.match(txt))
                {
                    var kind = reKind.matched(1);
                    if (reStyle.match(txt)) out.set(kind, reStyle.matched(1));
                }
            }
            catch (e:Dynamic) {}
        }
        return out;
    }

    static function convertVSliceChart(folder:String, song:String, ?modDir:String):String
    {
        var dir = vsliceSongDir(folder, modDir);
        if (dir == null) return null;
        var diff = (song == folder) ? "normal" : (StringTools.startsWith(song, folder + "-") ? song.substr(folder.length + 1) : "normal");
        try
        {
            var chartPath = dir + '$folder-chart.json';
            var metaPath = dir + '$folder-metadata.json';
            var chart:Dynamic = Json.parse(File.getContent(chartPath));
            var notesByDiff:Dynamic = chart != null ? chart.notes : null;
            // Dificultad de una variación (ej. erect/nightmare en <song>-chart-erect.json)
            if (notesByDiff == null || !Reflect.hasField(notesByDiff, diff))
            {
                for (f in FileSystem.readDirectory(dir))
                {
                    var lf = f.toLowerCase();
                    if (!StringTools.startsWith(lf, '$folder-chart-') || !StringTools.endsWith(lf, ".json")) continue;
                    var vc:Dynamic = Json.parse(File.getContent(dir + f));
                    if (vc != null && vc.notes != null && Reflect.hasField(vc.notes, diff))
                    {
                        chart = vc; notesByDiff = vc.notes;
                        var variation = lf.substring(('$folder-chart-').length, lf.length - 5);
                        if (FileSystem.exists(dir + '$folder-metadata-$variation.json')) metaPath = dir + '$folder-metadata-$variation.json';
                        break;
                    }
                }
            }
            if (notesByDiff == null || !Reflect.hasField(notesByDiff, diff)) return null;
            var meta:Dynamic = FileSystem.exists(metaPath) ? Json.parse(File.getContent(metaPath)) : {};
            var pd:Dynamic = (meta != null && meta.playData != null) ? meta.playData : {};
            var chars:Dynamic = (pd.characters != null) ? pd.characters : {};

            var tcs:Array<Dynamic> = (meta != null && meta.timeChanges != null) ? meta.timeChanges : [];
            var changes:Array<{t:Float, bpm:Float}> = [];
            for (tc in tcs) if (tc != null && tc.bpm != null) changes.push({t: (tc.t != null ? tc.t : 0.0), bpm: tc.bpm});
            changes.sort(function(a, b) return a.t < b.t ? -1 : (a.t > b.t ? 1 : 0));
            if (changes.length == 0) changes.push({t: 0, bpm: 100});

            var rawNotes:Array<Dynamic> = Reflect.field(notesByDiff, diff);
            var events:Array<Dynamic> = (chart.events != null) ? chart.events : [];
            events.sort(function(a, b) { var ta:Float = a.t, tb:Float = b.t; return ta < tb ? -1 : (ta > tb ? 1 : 0); });

            var endTime:Float = 0;
            for (n in rawNotes) { var nt:Float = (n.t != null ? n.t : 0) + (n.l != null ? n.l : 0); if (nt > endTime) endTime = nt; }
            for (e in events) { var et:Float = e.t != null ? e.t : 0; if (et > endTime) endTime = et; }

            // Cámara (FocusCamera) -> mustHitSection / gfSection. char: 0 jugador, 1 oponente, 2 gf.
            function camAt(time:Float):Int
            {
                var c = 0;
                for (e in events)
                {
                    var et:Float = e.t != null ? e.t : 0;
                    if (et > time + 1) break;
                    if (e.e != "FocusCamera") continue;
                    var v:Dynamic = e.v;
                    var ch:Dynamic = (v != null && Reflect.isObject(v) && !Std.isOfType(v, String) && Reflect.hasField(v, "char")) ? v.char : v;
                    var ci = Std.parseInt(Std.string(ch));
                    if (ci != null && ci >= 0) c = ci;
                }
                return c;
            }

            var sections:Array<Dynamic> = [];
            var t:Float = 0;
            var ci = 0;
            var curBpm:Float = changes[0].bpm;
            var guard = 0;
            while (t <= endTime + 1 && guard < 20000)
            {
                guard++;
                var changed = false;
                while (ci + 1 < changes.length && changes[ci + 1].t <= t + 1) { ci++; curBpm = changes[ci].bpm; changed = true; }
                var secLen = 4 * 60000 / (curBpm > 0 ? curBpm : 100);
                var secEnd = t + secLen;
                var cam = camAt(t);
                var sn:Array<Dynamic> = [];
                for (n in rawNotes)
                {
                    var nt:Float = n.t != null ? n.t : 0;
                    if (nt < t || nt >= secEnd) continue;
                    var k:String = (n.k != null) ? Std.string(n.k) : "";
                    if (k == "alt") k = "Alt Animation";
                    var arr:Array<Dynamic> = [nt, Std.int(n.d != null ? n.d : 0), (n.l != null ? n.l : 0)];
                    if (k.length > 0) arr.push(k);
                    sn.push(arr);
                }
                var sec:Dynamic = {sectionNotes: sn, sectionBeats: 4, lengthInSteps: 16, mustHitSection: cam == 0, gfSection: cam == 2, altAnim: false, changeBPM: changed, bpm: curBpm};
                sections.push(sec);
                t = secEnd;
            }

            var speed0:Float = 1.0;
            {
                var sc:Dynamic = chart.scrollSpeed;
                if (sc != null)
                {
                    if (Reflect.hasField(sc, diff)) speed0 = Reflect.field(sc, diff);
                    else if (Reflect.hasField(sc, "default")) speed0 = Reflect.field(sc, "default");
                    else if (Std.isOfType(sc, Float) || Std.isOfType(sc, Int)) speed0 = sc;
                }
            }
            var psychEvents:Array<Dynamic> = [];
            // V-Slice expresa duration en steps; los manejadores de eventos esperan segundos.
            function stepsToSec(time:Float, stepsStr:String, def:Float):String
            {
                var st = Std.parseFloat(stepsStr);
                if (Math.isNaN(st)) st = def;
                var b:Float = changes[0].bpm;
                for (c in changes) if (c.t <= time + 1) b = c.bpm;
                if (b <= 0) b = 100;
                return Std.string(st * (60000 / b / 4) / 1000);
            }
            function fld(o:Dynamic, f:String):String return (o != null && Reflect.hasField(o, f) && Reflect.field(o, f) != null) ? Std.string(Reflect.field(o, f)) : "";
            for (e in events)
            {
                var name:String = Std.string(e.e);
                if (name == "FocusCamera") continue; // ya aplicado como mustHitSection
                var v:Dynamic = e.v;
                var v1 = ""; var v2 = "";
                var isObj = (v != null && Reflect.isObject(v) && !Std.isOfType(v, String));
                switch (name)
                {
                    case "PlayAnimation":
                        name = "Play Animation";
                        v1 = isObj ? fld(v, "anim") : Std.string(v);
                        var tg = isObj ? fld(v, "target").toLowerCase() : "";
                        v2 = (tg == "boyfriend" || tg == "bf" || tg == "player") ? "bf" : ((tg == "girlfriend" || tg == "gf") ? "gf" : (tg == "" ? "dad" : (tg == "opponent" ? "dad" : tg)));
                    case "ScrollSpeed":
                        name = "Change Scroll Speed";
                        v1 = isObj ? fld(v, "scroll") : Std.string(v);
                        var et:Float = e.t != null ? e.t : 0;
                        // absolute=true -> velocidad absoluta; Psych usa multiplicador de SONG.speed
                        if (isObj && fld(v, "absolute") == "true")
                        {
                            var abs = Std.parseFloat(v1);
                            var base:Float = speed0;
                            if (!Math.isNaN(abs) && base > 0) v1 = Std.string(abs / base);
                        }
                        v2 = isObj ? stepsToSec(et, fld(v, "duration"), 4) : "";
                    case "ZoomCamera":
                        v1 = isObj ? fld(v, "zoom") : Std.string(v);
                        var et:Float = e.t != null ? e.t : 0;
                        var eas = isObj ? fld(v, "ease").toLowerCase() : "";
                        v2 = (eas == "instant") ? "0" : (isObj ? stepsToSec(et, fld(v, "duration"), 4) : "");
                    case "SetCameraBop":
                        v1 = isObj ? fld(v, "rate") : Std.string(v);
                        v2 = isObj ? fld(v, "intensity") : "";
                    default:
                        v1 = (v == null) ? "" : (isObj ? Json.stringify(v) : Std.string(v));
                }
                psychEvents.push([e.t != null ? e.t : 0.0, [[name, v1, v2]]]);
            }

            var scroll:Dynamic = chart.scrollSpeed;
            var speed:Float = 1.0;
            if (scroll != null)
            {
                if (Reflect.hasField(scroll, diff)) speed = Reflect.field(scroll, diff);
                else if (Reflect.hasField(scroll, "default")) speed = Reflect.field(scroll, "default");
                else if (Std.isOfType(scroll, Float) || Std.isOfType(scroll, Int)) speed = scroll;
            }

            var converted:Dynamic = {
                song: (meta != null && meta.songName != null) ? meta.songName : folder,
                bpm: changes[0].bpm,
                speed: speed,
                needsVoices: true,
                player1: (chars.player != null && chars.player != "") ? chars.player : "bf",
                player2: (chars.opponent != null && chars.opponent != "") ? chars.opponent : "dad",
                gfVersion: (chars.girlfriend != null && chars.girlfriend != "") ? chars.girlfriend : "gf",
                stage: vsliceStageName((pd.stage != null && pd.stage != "") ? Std.string(pd.stage) : "stage", modDir),
                notes: sections,
                events: psychEvents,
                // V-Slice: Voices-<id>.ogg con id = playData.characters.playerVocals / opponentVocals
                // (por defecto, el id del personaje).
                vslicePlayerVocals: (chars.playerVocals != null) ? chars.playerVocals : [chars.player != null ? chars.player : "bf"],
                vsliceOpponentVocals: (chars.opponentVocals != null) ? chars.opponentVocals : [chars.opponent != null ? chars.opponent : "dad"],
                vsliceEvents: [for (e in events) {t: e.t != null ? e.t : 0.0, e: e.e, v: e.v}],
                format: "psych_v1_convert",
                validScore: true
            };
            // Se ignoran playData.noteStyle y los notestyle por note kind de V-Slice (sostenidas, splashes, covers):
            // siempre se usan las flechas y skins de Chimera.
            trace('[Song] Chart V-Slice convertido: $chartPath (dificultad "$diff", ${rawNotes.length} notas, ${sections.length} secciones, ${psychEvents.length} eventos)');
            return Json.stringify({song: converted});
        }
        catch (e:Dynamic)
        {
            trace('[Song] Error convirtiendo chart V-Slice de "$folder": $e');
            return null;
        }
    }

    static var _cnDirCache:Map<String, String> = new Map();

    static inline function _cnNorm(n:String):String return StringTools.replace(StringTools.trim(n).toLowerCase(), " ", "-");

    /** "songs/<Carpeta real>/" relativo al mod o a una de sus librerías content/, si es una canción Codename. */
    public static function codenameSongRel(folder:String, ?modDir:String):String
    {
        #if sys
        var mod = (modDir != null && modDir.length > 0 && modDir != "base") ? modDir : ModContext.activeModDir;
        if (mod == null || folder == null || folder.length == 0) return null;
        var key = mod + "|" + folder;
        if (_cnDirCache.exists(key)) return _cnDirCache.get(key);
        var found:String = null;
        var roots = [mod].concat(Mods.getContentLayers(mod));
        for (r in roots)
        {
            var dir = Mods.getModsFolder() + r + "/songs/";
            if (!FileSystem.exists(dir)) continue;
            try
            {
                for (e in FileSystem.readDirectory(dir))
                    if ((_cnNorm(e) == folder || Paths.formatToSongPath(e) == folder) && FileSystem.isDirectory(dir + e)
                        && FileSystem.exists(dir + e + "/charts") && FileSystem.exists(dir + e + "/meta.json"))
                    { found = 'songs/$e/'; break; }
            }
            catch (err:Dynamic) {}
            if (found != null) break;
        }
        _cnDirCache.set(key, found);
        return found;
        #else
        return null;
        #end
    }

    static function _cnFile(folder:String, rel:String, ?modDir:String):String
    {
        var sr = codenameSongRel(folder, modDir);
        if (sr == null) return null;
        var mod = (modDir != null && modDir.length > 0 && modDir != "base") ? modDir : ModContext.activeModDir;
        var p = Paths.modFolderPath(sr + rel, mod);
        return (p != null && FileSystem.exists(p)) ? p : null;
    }

    /**
     * Fusiona songs/<Canción>/events.json de Codename (eventos comunes a todas las dificultades) con los del chart.
     * Descarta duplicados exactos (nombre + tiempo + params).
     */
    public static function mergeCodenameEventsFile(folder:String, chartEvents:Array<Dynamic>, ?modDir:String):Array<Dynamic>
    {
        var out:Array<Dynamic> = (chartEvents != null) ? chartEvents.copy() : [];
        var ep = _cnFile(folder, "events.json", modDir);
        if (ep == null) return out;
        try
        {
            var ej:Dynamic = CoolUtil.parseJsonLenient(File.getContent(ep));
            var extra:Array<Dynamic> = (ej != null && ej.events != null) ? ej.events : [];
            var seen = new Map<String, Bool>();
            function key(e:Dynamic):String return Std.string(e.name) + "|" + Std.string(e.time) + "|" + haxe.Json.stringify(e.params);
            for (e in out) if (e != null) seen.set(key(e), true);
            var added = 0;
            for (e in extra)
            {
                if (e == null || e.name == null || e.time == null) continue;
                var k = key(e);
                if (seen.exists(k)) continue;
                seen.set(k, true);
                out.push(e);
                added++;
            }
            trace('[Song] Codename: events.json de "$folder" -> $added evento(s) agregados');
        }
        catch (err:Dynamic) { trace('[Song] Error leyendo events.json de "$folder": $err'); }
        return out;
    }

    static function _cnMeta(folder:String, ?modDir:String):Dynamic
    {
        var mp = _cnFile(folder, "meta.json", modDir);
        if (mp == null) return {};
        try { return CoolUtil.parseJsonLenient(File.getContent(mp)); } catch (e:Dynamic) { return {}; }
    }

    /** Dificultades de una canción Codename (meta.difficulties o charts/*.json). null si no es Codename. */
    public static function getCodenameDifficulties(folder:String, ?modDir:String):Array<String>
    {
        if (codenameSongRel(folder, modDir) == null) return null;
        var out:Array<String> = [];
        var meta:Dynamic = _cnMeta(folder, modDir);
        var list:Array<Dynamic> = (meta != null) ? Reflect.field(meta, "difficulties") : null;
        var chartsDir = _cnFile(folder, "charts", modDir);
        var files:Array<String> = [];
        if (chartsDir != null) try { for (f in FileSystem.readDirectory(chartsDir)) if (StringTools.endsWith(f.toLowerCase(), ".json")) files.push(f.substr(0, f.length - 5).toLowerCase()); } catch (e:Dynamic) {}
        if (list != null) for (d in list) { var dn = Std.string(d).toLowerCase(); if (!out.contains(dn) && files.contains(dn)) out.push(dn); }
        for (f in files) if (!out.contains(f)) out.push(f);
        if (out.length == 0) out.push("normal");
        return out;
    }

    static function convertCodenameChart(folder:String, song:String, ?modDir:String):String
    {
        var diffs = getCodenameDifficulties(folder, modDir);
        if (diffs == null) return null;
        var diff = (song == folder) ? (diffs.contains("normal") ? "normal" : diffs[0])
            : (StringTools.startsWith(song, folder + "-") ? song.substr(folder.length + 1) : diffs[0]);
        try
        {
            var chartsDir = _cnFile(folder, "charts", modDir);
            if (chartsDir == null) return null;
            var chartPath:String = null;
            for (f in FileSystem.readDirectory(chartsDir)) if (f.toLowerCase() == diff + ".json") { chartPath = chartsDir + "/" + f; break; }
            if (chartPath == null) { trace('[Song] Codename: no existe charts/$diff.json en "$folder"'); return null; }
            var chart:Dynamic = CoolUtil.parseJsonLenient(File.getContent(chartPath));
            var meta:Dynamic = _cnMeta(folder, modDir);
            if (chart == null) return null;
            // Chart en formato Psych legacy dentro de un mod Codename ({"song":{notes:[...]}} sin strumLines): se devuelve tal cual.
            if (chart.strumLines == null && Reflect.hasField(chart, "song") && Reflect.field(chart, "song") != null && Reflect.field(Reflect.field(chart, "song"), "notes") != null)
            {
                trace('[Song] Codename: "$folder" (charts/$diff.json) es un chart Psych legacy, se carga sin conversion.');
                return File.getContent(chartPath);
            }

            var strumLines:Array<Dynamic> = (chart.strumLines != null) ? chart.strumLines : [];
            var noteTypes:Array<Dynamic> = (chart.noteTypes != null) ? chart.noteTypes : [];
            var events:Array<Dynamic> = mergeCodenameEventsFile(folder, (chart.events != null) ? chart.events : [], modDir);
            events.sort(function(a, b) { var ta:Float = a.time, tb:Float = b.time; return ta < tb ? -1 : (ta > tb ? 1 : 0); });

            // Lado de cada strumLine: 0 jugador, 1 oponente, 2 gf (type 1 = PLAYER, 0 = OPPONENT, 2 = ADDITIONAL)
            function side(sl:Dynamic):Int
            {
                if (sl == null) return 1;
                var pos = (sl.position != null) ? Std.string(sl.position).toLowerCase() : "";
                var ty:Int = (sl.type != null) ? Std.int(sl.type) : 0;
                if (ty == 1) return 0;
                if (ty == 2 && (pos == "girlfriend" || pos == "gf")) return 2;
                if (ty == 2 && pos == "boyfriend") return 0;
                return 1;
            }
            var k:Int = 4;
            var p1 = "bf"; var p2 = "dad"; var gfc = "gf";
            var gotP1 = false, gotP2 = false, gotGf = false;
            // Personajes 2..N de cada lado (Codename admite varios por strumLine). Índice por lado: 0 bf, 1 dad, 2 gf.
            var extraChars:Array<Array<String>> = [[], [], []];
            for (sl in strumLines)
            {
                var sd = side(sl);
                var chars:Array<Dynamic> = (sl.characters != null) ? sl.characters : [];
                var c0 = chars.length > 0 ? Std.string(chars[0]) : null;
                var first = (sd == 0 && !gotP1) || (sd == 1 && !gotP2) || (sd == 2 && !gotGf);
                if (sd == 0 && !gotP1) { gotP1 = true; if (c0 != null) p1 = c0; if (sl.keyCount != null) k = Std.int(sl.keyCount); }
                else if (sd == 1 && !gotP2) { gotP2 = true; if (c0 != null) p2 = c0; }
                else if (sd == 2 && !gotGf) { gotGf = true; if (c0 != null) gfc = c0; }
                if (first && sd >= 0 && sd <= 2) for (i in 1...chars.length) extraChars[sd].push(Std.string(chars[i]));
            }
            if (k < 1) k = 4;

            var bpm0:Float = (meta != null && meta.bpm != null) ? meta.bpm : 100;
            var changes:Array<{t:Float, bpm:Float}> = [{t: 0, bpm: bpm0}];
            // "Continuous BPM Change" [bpm, steps] (Codename 1.0) se toma como cambio instantáneo para las secciones:
            // las notas ya vienen en ms, solo afecta beats/bop.
            for (e in events) if ((e.name == "BPM Change" || e.name == "Continuous BPM Change") && e.params != null && e.params.length > 0)
            {
                var b = Std.parseFloat(Std.string(e.params[0]));
                if (!Math.isNaN(b) && b > 0) changes.push({t: e.time, bpm: b});
            }

            var rawNotes:Array<Array<Dynamic>> = [];
            var endTime:Float = 0;
            var charTypeRe = ~/^char\[\d+\]$/;
            for (sl in strumLines)
            {
                var sd = side(sl);
                var notes:Array<Dynamic> = (sl.notes != null) ? sl.notes : [];
                for (n in notes)
                {
                    var t:Float = (n.time != null) ? n.time : 0;
                    var id:Int = (n.id != null) ? Std.int(n.id) : 0;
                    if (id < 0) continue;
                    var len:Float = (n.sLen != null) ? n.sLen : 0;
                    var ti:Int = (n.type != null) ? Std.int(n.type) : 0;
                    var nt:String = (ti > 0 && ti - 1 < noteTypes.length) ? Std.string(noteTypes[ti - 1]) : "";
                    // "char[0]" = personaje principal (igual que sin tipo); "char[1]", "char[0,1]"... se conservan
                    // para que PlayState elija quién canta.
                    if (nt == "char[0]") nt = "";
                    if (sd == 2 && (nt == "" || charTypeRe.match(nt))) nt = "GF Sing";
                    var d = (sd == 0) ? (id % k) : (id % k) + k;
                    var arr:Array<Dynamic> = [t, d, len];
                    if (nt.length > 0) arr.push(nt);
                    rawNotes.push(arr);
                    if (t + len > endTime) endTime = t + len;
                }
            }
            for (e in events) { var et:Float = e.time; if (et > endTime) endTime = et; }

            function camAt(time:Float):Int
            {
                var c = 1;
                for (e in events)
                {
                    var et:Float = e.time;
                    if (et > time + 1) break;
                    if (e.name != "Camera Movement" || e.params == null || e.params.length == 0) continue;
                    var idx = Std.parseInt(Std.string(e.params[0]));
                    if (idx != null && idx >= 0 && idx < strumLines.length) c = side(strumLines[idx]);
                }
                return c;
            }

            rawNotes.sort(function(a, b) { var ta:Float = a[0], tb:Float = b[0]; return ta < tb ? -1 : (ta > tb ? 1 : 0); });
            var sections:Array<Dynamic> = [];
            var t:Float = 0;
            var ci = 0;
            var ni = 0;
            var curBpm:Float = changes[0].bpm;
            var guard = 0;
            while (t <= endTime + 1 && guard < 20000)
            {
                guard++;
                var changed = false;
                while (ci + 1 < changes.length && changes[ci + 1].t <= t + 1) { ci++; curBpm = changes[ci].bpm; changed = true; }
                var secLen = 4 * 60000 / (curBpm > 0 ? curBpm : 100);
                var secEnd = t + secLen;
                var cam = camAt(t);
                var sn:Array<Dynamic> = [];
                while (ni < rawNotes.length && (rawNotes[ni][0] : Float) < secEnd) { sn.push(rawNotes[ni]); ni++; }
                sections.push({sectionNotes: sn, sectionBeats: 4, lengthInSteps: 16, mustHitSection: cam == 0, gfSection: cam == 2,
                    altAnim: false, changeBPM: changed, bpm: curBpm});
                t = secEnd;
            }

            var speed:Float = (chart.scrollSpeed != null) ? chart.scrollSpeed : 1.0;
            function ps(v:Dynamic):String return (v == null) ? "" : Std.string(v);
            function stepsToSec(time:Float, steps:Dynamic):String
            {
                var st = Std.parseFloat(ps(steps));
                if (Math.isNaN(st)) st = 4;
                var b:Float = changes[0].bpm;
                for (c in changes) if (c.t <= time + 1) b = c.bpm;
                if (b <= 0) b = 100;
                return Std.string(st * (60000 / b / 4) / 1000);
            }
            var psychEvents:Array<Dynamic> = [];
            for (e in events)
            {
                var name:String = Std.string(e.name);
                var pr:Array<Dynamic> = (e.params != null) ? e.params : [];
                var et:Float = e.time;
                var v1 = pr.length > 0 ? ps(pr[0]) : "";
                var v2 = pr.length > 1 ? ps(pr[1]) : "";
                switch (name)
                {
                    case "Camera Movement" | "BPM Change" | "Continuous BPM Change" | "Time Signature Change": continue;
                    case "Camera Zoom":
                        // Codename 1.0: [tween, zoom, cámara, duración en steps, ease, tipo, modo, ?]. Solo camGame en modo "direct"
                        // se mapea a "Camera Zoom" (v1 zoom, v2 segundos); modo "stage" (relativo) y camHUD no tienen mapeo.
                        if (pr.length >= 2 && Std.isOfType(pr[0], Bool))
                        {
                            var camName = pr.length > 2 ? ps(pr[2]).toLowerCase() : "camgame";
                            var mode = pr.length > 6 ? ps(pr[6]).toLowerCase() : "direct";
                            if (camName.indexOf("hud") != -1 || mode != "direct") continue;
                            v1 = ps(pr[1]);
                            v2 = (pr[0] == true) ? stepsToSec(et, pr.length > 3 ? pr[3] : 4) : "0";
                        }
                    case "Camera Modulo Change":
                        // Codename 1.0: [intervalo, intensidad, "BEAT"/"MEASURE", offset] -> Set Camera Bop
                        // (v1 cada cuántos beats, v2 intensidad). Compás = meta.beatsPerMeasure (4 por defecto).
                        var every = Std.parseFloat(v1);
                        if (Math.isNaN(every) || every <= 0) every = 1;
                        var unit = pr.length > 2 ? ps(pr[2]).toUpperCase() : "BEAT";
                        var perMeasure:Float = (meta != null && meta.beatsPerMeasure != null) ? meta.beatsPerMeasure : 4;
                        name = "Set Camera Bop";
                        v1 = Std.string(unit == "MEASURE" ? every * perMeasure : every);
                        v2 = pr.length > 1 ? ps(pr[1]) : "1";
                    case "Scroll Speed Change":
                        // Codename: [tween, velocidad absoluta, duración en steps, ease, tipo]
                        if (pr.length >= 2 && Std.isOfType(pr[0], Bool))
                        {
                            var sp = Std.parseFloat(ps(pr[1]));
                            name = "Change Scroll Speed";
                            v1 = (!Math.isNaN(sp) && speed > 0) ? Std.string(sp / speed) : "1";
                            v2 = (pr[0] == true) ? stepsToSec(et, pr.length > 2 ? pr[2] : 4) : "0";
                        }
                    case "Add Camera Zoom":
                        var amt = v1;
                        var cam = v2.toLowerCase();
                        if (cam.indexOf("hud") != -1) { v1 = "0"; v2 = amt; } else { v1 = amt; v2 = "0"; }
                    case "Change Characters":
                        // [grupo ("dad"/"bf"/"gf"/índice), "nombre1,nombre2"] -> Change Character (primer nombre)
                        name = "Change Character";
                        var grp = v1.toLowerCase();
                        var gi = Std.parseInt(grp);
                        if (gi != null && gi >= 0 && gi < strumLines.length) { var sd = side(strumLines[gi]); grp = (sd == 0) ? "bf" : ((sd == 2) ? "gf" : "dad"); }
                        v1 = grp;
                        var allNames = v2.split(",");
                        v2 = StringTools.trim(allNames[0]);
                        psychEvents.push([et, [["__cnExtraChars", grp, allNames.slice(1).join(",")]]]);
                    case "Camera Shake":
                        // [intensidad, duración en steps, también HUD] -> Screen Shake de Chimera (v1 intensidad, v2 segundos)
                        var inten = pr.length > 0 ? ps(pr[0]) : "0.01";
                        var dur = pr.length > 1 ? stepsToSec(et, pr[1]) : "0.2";
                        name = "Screen Shake";
                        v1 = inten;
                        v2 = dur;
                        if (pr.length > 2 && pr[2] == true) psychEvents.push([et, [["Screen Shake", "hud, " + inten, dur]]]);
                    case "Camera Flash":
                        // CnScriptPack conserva la cámara, la reversa y la cancelación del evento original.
                        continue;
                    case "Play Animation":
                        var idx = Std.parseInt(v1);
                        if (idx != null && pr.length > 1 && idx >= 0 && idx < strumLines.length)
                        {
                            var sd = side(strumLines[idx]);
                            v1 = ps(pr[1]);
                            v2 = (sd == 0) ? "bf" : ((sd == 2) ? "gf" : "dad");
                        }
                    default:
                }
                psychEvents.push([et, [[name, v1, v2]]]);
            }
            // LE_events.json (eventos Leather: [nombre, tiempo, v1, v2]) junto al chart
            var lePath = _cnFile(folder, "LE_events.json", modDir);
            if (lePath != null)
            {
                try
                {
                    var le:Dynamic = CoolUtil.parseJsonLenient(File.getContent(lePath));
                    var leEv:Array<Dynamic> = (le != null && le.song != null && le.song.events != null) ? le.song.events : ((le != null && le.events != null) ? le.events : []);
                    for (ev in leEv)
                    {
                        var a:Array<Dynamic> = cast ev;
                        if (a == null || a.length < 2 || !Std.isOfType(a[0], String)) continue;
                        var tt = Std.parseFloat(ps(a[1]));
                        if (Math.isNaN(tt)) continue;
                        psychEvents.push([tt, [[ps(a[0]), a.length > 2 ? ps(a[2]) : "", a.length > 3 ? ps(a[3]) : ""]]]);
                    }
                }
                catch (err:Dynamic) { trace('[Song] Error leyendo LE_events.json de "$folder": $err'); }
            }
            psychEvents.sort(function(a, b) { var ta:Float = a[0], tb:Float = b[0]; return ta < tb ? -1 : (ta > tb ? 1 : 0); });

            var title:String = (meta != null && meta.name != null) ? Std.string(meta.name) : folder;
            var converted:Dynamic = {
                song: title,
                bpm: bpm0,
                speed: speed,
                needsVoices: !(meta != null && meta.needsVoices == false),
                player1: p1,
                player2: p2,
                gfVersion: gfc,
                stage: (chart.stage != null && Std.string(chart.stage).length > 0) ? Std.string(chart.stage) : "stage",
                notes: sections,
                events: psychEvents,
                format: "psych_v1_convert",
                validScore: true
            };
            if (k != 4) Reflect.setField(converted, "mania", k);
            Reflect.setField(converted, "codenameStrumSides", [for (sl in strumLines) side(sl)]);
            Reflect.setField(converted, "cnExtraChars", extraChars);
            if (!gotGf) Reflect.setField(converted, "cnNoGf", true);
            trace('[Song] Chart Codename convertido: $chartPath (dif "$diff", ${rawNotes.length} notas, ${sections.length} secciones, ${psychEvents.length} eventos, ${k}K)');
            return Json.stringify({song: converted});
        }
        catch (e:Dynamic)
        {
            trace('[Song] Error convirtiendo chart Codename de "$folder": $e');
            return null;
        }
    }

    static function findChartCaseInsensitive(formattedFolder:String, formattedSong:String, ?modDir:String):String
    {
        var folders:Array<String> = [];
        if (modDir != null && modDir.length > 0)
        {
            var modDataParent = Paths.mods('$modDir/data/');
            var modSongsParent = Paths.mods('$modDir/songs/');
            var realDataFolder = resolveFolderCaseInsensitive(modDataParent, formattedFolder);
            var realSongsFolder = resolveFolderCaseInsensitive(modSongsParent, formattedFolder);
            if (realDataFolder != null) folders.push(realDataFolder);
            if (realSongsFolder != null) folders.push(realSongsFolder);
            folders.push(Paths.mods('$modDir/data/$formattedFolder/'));
            folders.push(Paths.mods('$modDir/songs/$formattedFolder/'));
        }
        // Solo los mods relevantes para esta canción (ModContext): evita tomar charts homónimos de otros mods.
        for (mod in chimera.backend.ModContext.getRelevantMods())
        {
            if (modDir != null && mod == modDir) continue;
            var realFolderData = resolveFolderCaseInsensitive(Mods.getModsFolder() + mod + '/data/', formattedFolder);
            var realFolderSongs = resolveFolderCaseInsensitive(Mods.getModsFolder() + mod + '/songs/', formattedFolder);
            if (realFolderData != null) folders.push(realFolderData);
            if (realFolderSongs != null) folders.push(realFolderSongs);
            folders.push(Mods.getModsFolder() + mod + '/data/$formattedFolder/');
            folders.push(Mods.getModsFolder() + mod + '/songs/$formattedFolder/');
        }
        folders.push(Paths.getPreloadPath('data/$formattedFolder/'));
        folders.push(Paths.getPreloadPath('songs/$formattedFolder/'));
        folders.push('assets/data/$formattedFolder/');
        folders.push('assets/data/songs/$formattedFolder/');

        for (folder in folders)
        {
            if (folder == null || !FileSystem.exists(folder)) continue;
            try
            {
                for (file in FileSystem.readDirectory(folder))
                {
                    if (!StringTools.endsWith(file, ".json")) continue;
                    var name = file.substr(0, file.length - 5).toLowerCase();
                    // Coincidencia exacta, o "song-normal" en disco (mods que sufijan también la dificultad normal).
                    if (name == formattedSong || name == formattedSong + "-normal")
                    {
                        var content = File.getContent(folder + file);
                        if (content != null && StringTools.trim(content).length > 0)
                            return content;
                    }
                }
            }
            catch (e:Dynamic) {}
        }
        return null;
    }

    /**
     * Inversa exacta de Song.convert() de Psych 1.0: pasa notas con lado absoluto
     * (0..k-1 jugador, k..2k-1 oponente) al formato relativo a mustHitSection que usa
     * Chimera (PlayState.generateSong, ChartingState). Modifica los arrays en el lugar.
     */
    public static function convertAbsoluteSidesToRelative(sections:Array<Dynamic>, k:Int):Void
    {
        if (sections == null || k <= 0) return;
        for (secRaw in sections)
        {
            if (secRaw == null) continue;
            var sectionNotes:Array<Dynamic> = Reflect.field(secRaw, "sectionNotes");
            if (sectionNotes == null) continue;
            var secMustHit:Bool = (Reflect.field(secRaw, "mustHitSection") == true);
            for (note in sectionNotes)
            {
                var noteArr:Array<Dynamic> = cast note;
                if (noteArr == null || noteArr.length < 2) continue;
                var raw:Null<Int> = Std.parseInt(Std.string(noteArr[1]));
                if (raw == null || raw < 0) continue;
                var absPlayer:Bool = raw < k;
                noteArr[1] = (raw % k) + ((absPlayer == secMustHit) ? 0 : k);
            }
        }
    }

    public static function getDefaultSong(name:String):SwagSong
    {
        return {
            song:        name != null ? name : "test",
            notes:       [],
            bpm:         100,
            needsVoices: false,
            speed:       1.0,
            player1:     "bf",
            player2:     "dad",
            gfVersion:   "gf",
            stage:       "stage",
            mania:       4,
            sharedColumnFormat: false
        };
    }

    public static function difficultyFromInt(diff:Int):String
    {
        return CoolUtil.difficultyFromInt(diff);
    }

    public static function formatToSongPath(path:String):String
    {
        if (path == null) return "";
        return StringTools.replace(path.toLowerCase(), " ", "-");
    }

    public static function getAvailableDifficulties(songName:String, modDir:String = "base"):Array<String>
    {
        prepareAvailabilityCache();
        var cacheKey = availabilityCacheKey(songName, modDir);
        var cached = availableDifficultiesCache.get(cacheKey);
        if (cached != null) return cached.copy();
        var formatted = formatToSongPath(songName);
        var diffs:Array<String> = [];
        var vs = getVSliceDifficulties(formatted, (modDir != null && modDir != "base") ? modDir : null);
        if (vs != null)
        {
            availableDifficultiesCache.set(cacheKey, vs.copy());
            return vs;
        }
        var cn = getCodenameDifficulties(formatted, (modDir != null && modDir != "base") ? modDir : null);
        if (cn != null)
        {
            availableDifficultiesCache.set(cacheKey, cn.copy());
            return cn;
        }

        // Solo el mod indicado, sin búsqueda cross-mod (canciones homónimas de otros mods mezclarían sus dificultades).
        // data/ va antes que songs/: en Psych el chart vive en data/ y el audio en songs/.
        var basePath:String = null;
        if (modDir != null && modDir.length > 0 && modDir != "base")
        {
            var directData = Paths.mods('$modDir/data/$formatted/');
            var directSongs = Paths.mods('$modDir/songs/$formatted/');
            if (FileSystem.exists(directData)) basePath = directData;
            else if (FileSystem.exists(directSongs)) basePath = directSongs;
        }
        if (basePath == null)
        {
            var preloadData = Paths.getPreloadPath('data/$formatted/');
            var preloadSongs = Paths.getPreloadPath('songs/$formatted/');
            if (preloadData != null && FileSystem.exists(preloadData)) basePath = preloadData;
            else if (preloadSongs != null && FileSystem.exists(preloadSongs)) basePath = preloadSongs;
        }
        if (basePath == null || !FileSystem.exists(basePath))
        {
            var defaultDiffs:Array<String> = ["normal"];
            availableDifficultiesCache.set(cacheKey, defaultDiffs.copy());
            return defaultDiffs;
        }

        var files = FileSystem.readDirectory(basePath);
        var baseName = formatted.toLowerCase();
        var hasBaseJson = false;

        for (file in files)
        {
            if (!StringTools.endsWith(file, ".json")) continue;
            var name = file.substr(0, file.length - 5).toLowerCase();
            if (name == baseName)
            {
                hasBaseJson = true;
                if (!diffs.contains("normal")) diffs.push("normal");
            }
            else if (StringTools.startsWith(name, baseName + "-"))
            {
                var diff = name.substr(baseName.length + 1);
                if (diff.length > 0 && !diffs.contains(diff))
                    diffs.push(diff);
            }
        }

        if (diffs.length == 0) diffs = ["normal"];
        availableDifficultiesCache.set(cacheKey, diffs.copy());
        return diffs;
    }
}
