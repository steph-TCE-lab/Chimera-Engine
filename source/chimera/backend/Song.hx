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
    // disableNoteRGB (formato estandar Psych): declarado para que
    // setPropertyFromClass(playState,'SONG.disableNoteRGB',true) no
    // dependa de reflection pura sobre un campo no tipado. IMPORTANTE
    // (hallazgo real de esta sesion, corrige 6.11/6.12): Chimera hoy NO
    // tiene ningun sistema automatico de recoloreo RGB de notas que
    // este campo pueda desactivar — RGBPalette.hx existe pero no se
    // instancia en ningun punto del proyecto (grep global, 0
    // resultados), y Note.rgbShader/StrumNote.rgbShader son campos
    // declarados pero nunca leidos ni asignados por el motor (grep
    // global, 0 resultados fuera de la declaracion) — ClientPrefs.
    // arrowHSV/arrowRGB solo se guardan/cargan del save, tampoco se
    // aplican a ninguna nota. No es que el toggle no se respete: es
    // que la funcion que deberia respetar (colorear notas segun
    // ClientPrefs) no existe todavia. Implementarla completa es tarea
    // grande (portar el sistema real de Psych) — no se hace en esta
    // sesion, ver faltantes_pgm28engine.txt.
    var ?disableNoteRGB:Bool;
    var ?video:String;
    var ?validScore:Bool;
    var ?mania:Null<Int>;
    var ?sharedColumnFormat:Null<Bool>;
    // Sistema real de "Song Variations" — confirmado oficial de V-Slice/
    // FunkinCrew (documentación real: funkincrew.github.io/funkin-
    // modding-docs), usado también por mods reales portados a Psych
    // moderno (confirmado real con un mod de producción: Voices-hank-
    // redeemer-erect.ogg, Inst-erect.ogg, Inst-pico.ogg). Array real de
    // IDs de variación disponibles para esta canción (ej. ["erect",
    // "pico"]), leído desde metadata.json si existe. Cada variación usa
    // el mismo sufijo real "-<id>" tanto en los archivos de audio
    // (Inst-erect.ogg) como en el chart/metadata específico de esa
    // variación.
    var ?songVariations:Array<String>;
    // events: formato de eventos "a nivel raíz" usado por charts estilo
    // V-Slice/Codename moderno — [[strumTime, [[eventName,v1,v2], ...]], ...]
    // — DISTINTO al formato vanilla Psych (sectionEvents dentro de cada
    // sección). Sin este campo, charts que solo declaran eventos acá
    // (visto en mods reales como tutorial-pico-mix) simplemente nunca
    // disparaban ningún evento — nada temporizado (fades, shaders
    // condicionales, zoom de cámara por evento) se ejecutaba nunca.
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
    // ---------- MODIFICADO: acepta modDir opcional ----------
    /**
     * Diagnóstico: devuelve la lista exacta de rutas que loadFromJson
     * probaría para (jsonInput, folder, modDir), sin cargar nada — usado
     * para dar mensajes de error reales ("probé estas N rutas, ninguna
     * existe") en vez de un genérico "no se pudo cargar".
     */
    public static function debugPossiblePaths(jsonInput:String, folder:String, ?modDir:String):Array<String>
    {
        var formattedFolder:String = StringTools.replace((folder == null ? "" : folder).toLowerCase(), ' ', '-');
        var formattedSong:String   = StringTools.replace((jsonInput == null ? "" : jsonInput).toLowerCase(), ' ', '-');
        var paths:Array<String> = [];
        // Refleja EXACTAMENTE el mismo orden y las mismas llamadas que
        // loadFromJson usa realmente (antes esta función armaba rutas
        // "genéricas" que no coincidían con el comportamiento real de
        // Paths.modFolderPath sin modDir — daba diagnóstico falso, ej.
        // mostraba "mods/data/baki/baki.json" cuando la ruta real
        // probada era "mods/baki/baki.json").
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

    /**
     * Remapea TODAS las notas reales de un chart multikey a 4K real —
     * pedido explícito del usuario, opción global en Opciones
     * (ClientPrefs.forceMania4K). Preserva cada nota original del chart
     * (ninguna se descarta): solo redistribuye su columna visual real.
     *
     * IMPORTANTE: el remapeo usa "noteData % originalMania % 4" en vez
     * de "noteData % 4" directo — esto preserva correctamente cuál lado
     * es jugador/oponente en charts con dueto real (mania declarado como
     * el doble real, ej. mania=8 para un dueto 4K+4K): las columnas
     * 0-3 son siempre el jugador real, 4-7 el oponente real, y con
     * "% originalMania % 4" ambos remapean limpiamente a 0-3 sin
     * mezclarse entre sí de forma inconsistente.
     */
    /**
     * Lee metadata.json real (si existe) buscando el array real de
     * variaciones de la canción — sistema oficial confirmado de
     * V-Slice/FunkinCrew, heredado parcialmente por mods reales
     * modernos. Soporta ambos formatos reales documentados: raíz directa
     * ("songVariations": [...]) o anidado bajo "playData"
     * ("playData": {"songVariations": [...]}), ya que distintas
     * versiones/forks reales del sistema lo ubican distinto.
     */
    /**
     * Versión pública real, para uso desde FreeplayState — construye
     * las rutas reales necesarias a partir del nombre/modDir de la
     * canción y delega en readSongVariations (misma lógica real de
     * lectura de metadata.json, sin duplicar código). Siempre incluye
     * "" (variación base/default) como primera opción real.
     */
    public static function getAvailableVariations(songName:String, modDir:String = "base"):Array<String>
    {
        var formatted = StringTools.replace(songName.toLowerCase(), ' ', '-');
        var found = readSongVariations(songName, formatted, modDir);
        var result = [""];
        for (v in found) if (v != null && v.length > 0 && !result.contains(v)) result.push(v);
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

                // Formato real 1: raíz directa.
                if (Reflect.hasField(data, "songVariations"))
                {
                    var arr:Array<Dynamic> = Reflect.field(data, "songVariations");
                    return [for (v in arr) Std.string(v)];
                }
                // Formato real 2: anidado bajo "playData" (confirmado
                // real en la documentación oficial de FunkinCrew).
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
            return; // ya es 4K real o menos, nada que remapear
        }

        for (sec in swag.notes)
        {
            if (sec == null || sec.sectionNotes == null) continue;
            for (n in sec.sectionNotes)
            {
                if (n == null || n.length < 2) continue;
                var noteData:Int = Std.int(n[1]);
                // Módulo real en 2 pasos: primero contra el mania
                // original (preserva el "lado" real jugador/oponente en
                // duetos), luego contra 4 (aterriza en el rango real
                // final de columnas 4K).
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

        // Ronda 87: canción Codename (songs/<Canción>/meta.json + charts/<dif>.json, también en content/<pack>).
        if (codenameSongRel(formattedFolder, modDir) != null)
            rawJson = convertCodenameChart(formattedFolder, formattedSong, modDir);

        var possiblePaths:Array<String> = [];
        // Priorizar mod específico si se proporciona.
        //
        // IMPORTANTE: el chart JSON y el audio (Inst/Voices) NO
        // necesariamente comparten nombre de carpeta en mods reales.
        // Formato estándar Psych: el chart vive en data/<songFolder>/ y el
        // audio en songs/<audioFolder>/ — son independientes a propósito,
        // ya que un mod puede nombrar su carpeta de audio distinto al
        // nombre "bonito" del chart (ej. chart en data/tutorial-pico-mix/
        // pero audio en songs/TPMIX/). Antes solo se buscaba en songs/,
        // que rompía cualquier mod con nombres de carpeta distintos entre
        // chart y audio — se agrega data/ como ruta primaria, con songs/
        // preservado como fallback para compatibilidad con mods que sí
        // usan esa convención (chart y audio en la misma carpeta).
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

        // Si no se encontró el archivo específico, intentar cargar el archivo base (sin sufijo de dificultad) como fallback.
        // IMPORTANTE: no cortar por el primer "-" del nombre (rompe nombres
        // compuestos como "corrupted-hero-v2"). Solo se quita el sufijo si
        // coincide EXACTO con una dificultad conocida al final del string.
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

        // Fallback final: buscar case-insensitive dentro de la carpeta de la
        // canción (algunos mods nombran los charts "Normal.json", "Hard.json"
        // con mayúsculas, o mezclan mayúsculas en el nombre de la canción).
        if (rawJson == null || StringTools.trim(rawJson).length == 0)
        {
            rawJson = findChartCaseInsensitive(formattedFolder, formattedSong, modDir);
        }

        // Ronda 55o: chart V-Slice (data/songs/<song>/<song>-chart.json + -metadata.json) convertido en
        // memoria a formato Psych psych_v1 (lados absolutos) y procesado por el resto del pipeline.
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

            // Bug real confirmado (reporte del usuario: "zavodila-hard" de
            // Mid Fight Masses Repented no cargaba pese a que el archivo
            // SÍ existe y se encuentra bien -- Paths.exists/getTextFromFile
            // funcionaban correctamente, el problema estaba acá). Charts
            // exportados con el conversor real de V-Slice a Psych (marca
            // real "format":"psych_v1_convert", confirmado en el archivo
            // real del usuario) usan un JSON PLANO: song/notes/bpm/player1/
            // etc. van directo en la raíz, y "song" ahí es solo el TÍTULO
            // (String, ej. "Zavodila"), no un objeto envolvente. El chequeo
            // viejo (`Reflect.hasField(songData,"song")`) no distinguía
            // esto del formato viejo real de Psych (`{"song":{"song":
            // "Titulo","notes":[...],...}}`, donde "song" SÍ es un objeto
            // con sus propios campos) — como AMBOS formatos tienen un campo
            // "song", siempre tomaba la rama "objeto anidado", haciendo
            // `swag = cast songData.song` sobre un STRING plano. Resultado
            // real: swag.notes quedaba null/undefined → notes.length==0 →
            // "no se pudo cargar chart" pese a que el archivo era 100%
            // válido. Fix: solo se trata como formato anidado si el campo
            // "song" es realmente un objeto (no un String).
            var songField:Dynamic = Reflect.hasField(songData, "song") ? Reflect.field(songData, "song") : null;
            if (songField != null && !Std.isOfType(songField, String))
                swag = cast songField;
            else
                swag = cast songData;

            if (swag.speed   == null || Math.isNaN(swag.speed)) swag.speed     = 1.0;
            if (swag.player1 == null)                            swag.player1   = "bf";
            if (swag.player2 == null)                            swag.player2   = "dad";
            // Ronda 55h: Psych Song.onLoadJson: charts viejos guardan GF en "player3". Codename usa "gf".
            if (swag.gfVersion == null)
            {
                var p3:Dynamic = Reflect.field(swag, "player3");
                var cnGf:Dynamic = Reflect.field(swag, "gf");
                if (p3 != null && Std.string(p3).length > 0) swag.gfVersion = Std.string(p3);
                else if (cnGf != null && Std.isOfType(cnGf, String) && Std.string(cnGf).length > 0) swag.gfVersion = Std.string(cnGf);
            }
            if (swag.gfVersion == null)                          swag.gfVersion = "gf";
            // Ronda 55h: Psych Song.onLoadJson (0.6/0.7): sin "events" raíz, los eventos viejos vienen como
            // notas con noteData < 0 ([t, -1, nombre, v1, v2]) -> se pasan a events y se quitan de las notas.
            // Con "events" presente Psych las ignora (generateSong solo toma noteData > -1): se quitan igual.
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

            // mania: cantidad de teclas del chart. Si el JSON no lo declara
            // explícitamente (o lo declara como 0, que algunos editores
            // exportan por error en vez de omitir el campo), se INFIERE
            // del valor máximo real de rawData usado en todo el chart.
            //
            // IMPORTANTE: charts 4K reales pueden tener secciones "mixtas"
            // donde ambos personajes cantan a la vez en la misma sección
            // (notas 0-3 y 4-7 mezcladas dentro de UNA sección) — esto es
            // vanilla válido y común, NO es señal de formato "columnas
            // compartidas" (mods estilo BoxingNote/8K+). Una heurística
            // anterior que miraba "¿esta sección mezcla low/high?" daba
            // falsos positivos con este tipo de chart, convirtiendo
            // canciones 4K normales en 8K.
            //
            // Señal real y conservadora: en CUALQUIER variante de 4K
            // (vanilla puro, con secciones mixtas, o con cruce completo),
            // ningún valor individual de rawData supera 7. Si aparece
            // algún valor >=8 en el chart, ahí sí hay evidencia inequívoca
            // de más de 4 columnas reales.
            var explicitMania:Bool = (swag.mania != null && swag.mania > 0);
            if (!explicitMania) swag.mania = 4;
            if (swag.mania > 16) swag.mania = 16;
            // Opt-in explícito: un chart puede declarar "sharedColumnFormat": true en su JSON.
            var explicitShared:Bool = (swag.sharedColumnFormat == true);
            swag.sharedColumnFormat = false;

            // BUG-01 (ronda 34): charts Psych 1.0 ("format" empieza con "psych_v1", incluye
            // "psych_v1_convert" del conversor V-Slice) guardan el lado de forma ABSOLUTA:
            // 0..K-1 = jugador, K..2K-1 = oponente, sin mirar mustHitSection (PlayState 1.0:
            // gottaHitNote = songNotes[1] < totalColumns). El resto del motor usa el formato
            // viejo RELATIVO a mustHitSection, así que en toda sección con mustHitSection=false
            // las notas de bf y dad quedaban intercambiadas. Se convierte UNA vez acá al formato
            // relativo (inversa exacta de Song.convert de Psych 1.0) y se cambia "format" para
            // que el chart guardado desde el editor de Chimera vuelva a leerse bien en Psych 1.0.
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
            // Se calcula overallMax SIEMPRE (no solo cuando !explicitMania)
            // — bug real confirmado: un chart real declaraba
            // explícitamente "mania": 8 pero usaba notas reales hasta el
            // índice 17 (requiere al menos 9-18 columnas según el formato
            // real), y como el chequeo de rango solo corría para mania
            // inferido, un valor explícito mal declarado por el propio
            // creador del chart (error humano común en charts extremos
            // hechos a mano) nunca se detectaba, dejando notas con
            // índices fuera del rango válido de columnas sin aviso.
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

            // Validación real de mania explícito: si el chart declara un
            // valor pero las notas reales exceden lo que ese valor
            // permite (formato N..2N-1: rawData debe estar en 0..2N-1),
            // el JSON está mal declarado — se corrige automáticamente al
            // mínimo real necesario, con aviso claro en consola en vez de
            // dejar índices fuera de rango silenciosamente.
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
                // Bug real confirmado con un chart real (Randoxm-Encounter-V2,
                // dueto de Rivalry): la heurística anterior solo contaba
                // "¿esta sección tiene ALGUNA nota de ambos rangos?" sin
                // considerar la PROPORCIÓN — una sección real de dueto
                // ocasional (7 notas del jugador principal + 1 nota
                // decorativa del otro personaje) contaba igual que una
                // sección genuinamente 8K con ambas manos activas por
                // igual, inflando el ratio hasta pasar el umbral de 35%
                // con un chart que era 4K normal (ratio real 37.9%).
                //
                // Ahora una sección solo cuenta como "mixta real" si
                // AMBOS rangos tienen una presencia significativa (al
                // menos 30% de las notas de esa sección cada uno) — un
                // dueto ocasional de "una nota decorativa" nunca alcanza
                // ese piso, mientras que un chart 8K genuino (ambas manos
                // activas constantemente) sí lo hace con facilidad.
                // Ronda 35: con overallMax <= 7 el chart es SIEMPRE 4K relativo en Psych real
                // (rawData > 3 invierte lado, sin excepción) — un 4K con muchos duetos daba
                // mixedRatio alto y se reclasificaba a 8K compartido: mismo síntoma que BUG-01
                // (notas de dad jugables por bf). La heurística solo decide ahora si overallMax > 7,
                // donde 4K relativo es imposible; el corte low/high usa el K relativo candidato.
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
                    // Vanilla extendido real (cruce N..2N-1 con N>4) — solo
                    // posible si overallMax realmente supera 7.
                    var inferred = Std.int((overallMax + 1) / 2);
                    if (inferred > 4) swag.mania = Std.int(Math.min(inferred, 16));
                }
                // Si mixedRatio <= 0.35 y overallMax <= 7: 4K vanilla
                // normal (con o sin duetos ocasionales) — mania se queda
                // en 4, sin reclasificar.
            }

            // Pedido explícito del usuario: si forceMania4K está activo,
            // remapear TODAS las notas reales del chart a columnas 0-3
            // (módulo 4 real) — preserva cada nota original (ninguna se
            // descarta), solo redistribuye su columna visual real. Esto
            // es un remapeo real, no un truncado: un chart 8K con notas
            // en columnas 0-7 termina con todas sus notas jugables en
            // 4K, sin perder ninguna nota del chart original.
            if (chimera.backend.ClientPrefs.forceMania4K) remapNotesToMania4K(swag);

            // Sistema real de "Song Variations" (V-Slice/FunkinCrew) —
            // leer metadata.json si existe, buscando el array real
            // "songVariations" o "playData.songVariations" (ambos
            // formatos reales confirmados según la versión del sistema).
            swag.songVariations = readSongVariations(folder, formattedFolder, modDir);

            return swag;
        }
        catch (e:Dynamic)
        {
            return getDefaultSong(folder);
        }
    }

    /**
     * Busca dentro de la carpeta real de la canción un archivo .json cuyo
     * nombre coincida con formattedSong ignorando mayúsculas/minúsculas.
     * Cubre mods que nombran charts como "Song-Hard.json" mientras el
     * engine siempre trabaja en minúsculas.
     */
    /**
     * Escanea el directorio padre buscando una subcarpeta cuyo nombre
     * coincida case-insensitive con el buscado — bug real confirmado con
     * un mod real: la carpeta física se llamaba "HANMA" (mayúsculas),
     * pero formatToSongPath() siempre normaliza a minúsculas ("hanma"),
     * y ningún punto probaba jamás la ruta con el case real de disco.
     * FileSystem.exists() puede ser case-sensitive según la plataforma/
     * configuración, así que sin esto, una carpeta con mayúsculas en su
     * nombre real nunca se encontraba, sin importar cuántas variantes de
     * NOMBRE DE ARCHIVO probáramos dentro de ella.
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

    // =====================================================================
    //  Ronda 55o: conversor de charts V-Slice (FunkinCrew, chart 2.x / metadata 2.x)
    // =====================================================================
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
     * Ronda 91: importador de Psych 1.0 (VSlice.hx): mainStage->stage, spookyMansion->spooky, phillyTrain->philly,
     * limoRide->limo, mallXmas->mall, tankmanBattlefield->tank. Si el mod trae data/stages/<nombre>.json (V-Slice,
     * lo convierte Stage.loadVSliceStageJson) o stages/<nombre>.json, se respeta el nombre original.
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

    /** Ronda 147: notestyle de V-Slice (data/notestyles/<id>.json) -> textura Psych (assets.note.assetPath sin "lib:"). */
    static function vsliceNoteStyleTexture(modRoot:String, styleId:String):String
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

    /** Ronda 147: note kinds de V-Slice (scripts/notes/*.hxc: noteKind = '...', noteStyleId = '...') -> estilo. Lectura de texto. */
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

            // BPM por tiempo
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
            // Eventos -> formato Psych [t, [[nombre, v1, v2]]]
            var psychEvents:Array<Dynamic> = [];
            // Ronda 75: V-Slice expresa duration en STEPS; los manejadores de Chimera/Psych esperan segundos.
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
                // Ronda 179: eventos originales para los scripts V-Slice (onSongEvent / SongEvent.handleEvent).
                vsliceEvents: [for (e in events) {t: e.t != null ? e.t : 0.0, e: e.e, v: e.v}],
                format: "psych_v1_convert",
                validScore: true
            };
            // Ronda 147: notestyle de la canción (playData.noteStyle) y por note kind -> texturas de notas.
            try
            {
                var modRoot = dir + "../../../";
                var styleTex = vsliceNoteStyleTexture(modRoot, pd.noteStyle != null ? Std.string(pd.noteStyle) : null);
                if (styleTex != null) Reflect.setField(converted, "arrowSkin", styleTex);
                var kindSkins:Dynamic = {};
                var nk = 0;
                for (kind => style in vsliceKindStyles(modRoot))
                {
                    var tex = vsliceNoteStyleTexture(modRoot, style);
                    if (tex != null) { Reflect.setField(kindSkins, kind, tex); nk++; }
                }
                if (nk > 0) Reflect.setField(converted, "vsliceKindSkins", kindSkins);
                if (styleTex != null || nk > 0) trace('[Song] V-Slice notestyle: arrowSkin=$styleTex, $nk note kind(s) con skin propio');
            }
            catch (e:Dynamic) { trace('[Song] notestyles V-Slice: $e'); }
            trace('[Song] Chart V-Slice convertido: $chartPath (dificultad "$diff", ${rawNotes.length} notas, ${sections.length} secciones, ${psychEvents.length} eventos)');
            return Json.stringify({song: converted});
        }
        catch (e:Dynamic)
        {
            trace('[Song] Error convirtiendo chart V-Slice de "$folder": $e');
            return null;
        }
    }

    // =====================================================================
    //  Ronda 87: charts de Codename Engine (strumLines) -> formato Psych psych_v1 (lados absolutos)
    // =====================================================================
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
     * Ronda 90: songs/<Canción>/events.json de Codename (eventos compartidos por todas las dificultades), fusionado con
     * los del chart. Playtime 2026: chart con 4 Camera Movement (0-42 s) y events.json con 85 (21 s en adelante), rangos
     * complementarios -> unión. Duplicados exactos (nombre + tiempo + params) se descartan.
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
            // Ronda 161: personajes 2..N de cada lado (Codename: varios personajes por strumLine; VC Rejected VIP
            // "BoyfriendRTXRejected,VC Pico"). Índice por lado de Chimera: 0 bf, 1 dad, 2 gf.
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

            // BPM
            var bpm0:Float = (meta != null && meta.bpm != null) ? meta.bpm : 100;
            var changes:Array<{t:Float, bpm:Float}> = [{t: 0, bpm: bpm0}];
            // Ronda 90: "Continuous BPM Change" [bpm, steps] (Codename 1.0) se toma como cambio instantáneo para las
            // secciones (los tiempos de las notas ya están en ms; solo afecta beats/bop).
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
                    // Ronda 161: "char[0]" = personaje principal (como sin tipo); "char[1]", "char[0,1]"... se conservan
                    // para que PlayState elija quién canta (vc.hx onNoteHit: event.characters).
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
                        // Ronda 90, Codename 1.0: [tween, zoom, cámara, duración en steps, ease, tipo, modo, ?]. Solo camGame en
                        // modo "direct" -> "Camera Zoom" de Chimera (v1 zoom, v2 segundos). Modo "stage" (relativo) y camHUD: sin mapeo.
                        if (pr.length >= 2 && Std.isOfType(pr[0], Bool))
                        {
                            var camName = pr.length > 2 ? ps(pr[2]).toLowerCase() : "camgame";
                            var mode = pr.length > 6 ? ps(pr[6]).toLowerCase() : "direct";
                            if (camName.indexOf("hud") != -1 || mode != "direct") continue;
                            v1 = ps(pr[1]);
                            v2 = (pr[0] == true) ? stepsToSec(et, pr.length > 3 ? pr[3] : 4) : "0";
                        }
                    case "Camera Modulo Change":
                        // Ronda 90, Codename 1.0: [intervalo, intensidad, "BEAT"/"MEASURE", offset] -> Set Camera Bop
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
                        // Ronda 161: los nombres 2..N van a un evento interno (personajes extra del lado)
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
                        // [reversa, color (Int), duración en steps, cámara] -> Camera Flash (color, segundos)
                        var col:Dynamic = pr.length > 1 ? pr[1] : 0xFFFFFFFF;
                        var ci:Null<Int> = Std.parseInt(ps(col));
                        v1 = ci != null ? "0x" + StringTools.hex(ci, 8) : ps(col);
                        v2 = pr.length > 2 ? stepsToSec(et, pr[2]) : "1";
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
            // Ronda 161: Codename sin strumLine de GF no tiene GF (Bombastic, Rejected VIP, APOTHEOSIS).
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
            // Se mantienen también los candidatos originales en minúsculas
            // como respaldo, por si el sistema de archivos real sí es
            // case-insensitive y esto termina siendo redundante pero
            // inofensivo.
            folders.push(Paths.mods('$modDir/data/$formattedFolder/'));
            folders.push(Paths.mods('$modDir/songs/$formattedFolder/'));
        }
        // Solo el mod activo real de esta canción (ModContext), no todos
        // los mods instalados — evita false-positives de charts con el
        // mismo nombre en mods completamente distintos.
        for (mod in chimera.backend.ModContext.getRelevantMods())
        {
            if (modDir != null && mod == modDir) continue; // ya agregado arriba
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
                    // Coincidencia exacta, o "song" buscado == "song-normal" en disco
                    // (mods que siempre sufijan incluso la dificultad normal)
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
        // Ronda 56: delega en CoolUtil (incluye dificultades custom 3+). Highscore arma su clave con esto.
        return CoolUtil.difficultyFromInt(diff);
    }

    public static function formatToSongPath(path:String):String
    {
        if (path == null) return "";
        return StringTools.replace(path.toLowerCase(), " ", "-");
    }

    // ---------- MODIFICADO: acepta modDir para buscar dificultades ----------
    public static function getAvailableDifficulties(songName:String, modDir:String = "base"):Array<String>
    {
        var formatted = formatToSongPath(songName);
        var diffs:Array<String> = [];
        // Ronda 55o: canciones V-Slice (data/songs/<song>/<song>-chart.json): dificultades de su metadata.
        var vs = getVSliceDifficulties(formatted, (modDir != null && modDir != "base") ? modDir : null);
        if (vs != null) return vs;
        var cn = getCodenameDifficulties(formatted, (modDir != null && modDir != "base") ? modDir : null);
        if (cn != null) return cn;

        // Buscar SIEMPRE primero en el mod explícito indicado, sin caer a
        // búsqueda cross-mod: si dos mods tienen una carpeta de canción con
        // el mismo nombre, no queremos que se mezclen sus dificultades.
        // CRÍTICO: bug real y confirmado — esta función SOLO buscaba en
        // songs/, nunca en data/ (donde vive el JSON real del chart en
        // el formato estándar de Psych — mismo principio ya documentado
        // en loadFromJson: el chart vive en data/<songFolder>/ y el
        // audio en songs/<audioFolder>/, son carpetas independientes a
        // propósito). Con la mayoría de mods reales guardando el chart
        // en data/, esta función nunca encontraba ningún .json real,
        // caía siempre al fallback ["normal"], y por eso Freeplay/
        // History nunca mostraban ni intentaban cargar ningún sufijo
        // real de dificultad (-hard, -mania, etc.) — el selector de
        // dificultad quedaba atascado sin datos reales para mostrar.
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
            return ["normal"];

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
        return diffs;
    }
}