package chimera.backend;

import chimera.objects.Note;
import chimera.states.PlayState;
import chimera.scripts.HScriptManager;
using StringTools;

/**
 * NoteType — sistema idéntico a Psych Engine:
 *   - El script vive en  mods/<mod>/custom_notetypes/<NombreDelTipo>.lua|hx
 *   - Se carga con ID  "notetype_<nombre_sanitizado>"
 *   - Se llama:  onNoteCreated, onNoteHit, onNoteMiss, applyNoteType, noteSplash
 */
class NoteType
{
    // ─────────────────────────────────────────────────────────────────────────
    //  Resolución de ID — mismo algoritmo que loadAllScriptsFromFolder usa
    //  para garantizar que el lookup siempre encuentra el script.
    // ─────────────────────────────────────────────────────────────────────────

    public static function getScriptId(noteType:String):String
    {
        if (noteType == null || noteType.length == 0) return "";
        // Psych usa el nombre tal cual del archivo (sanitizado)
        return "notetype_" + HScriptManager.sanitizeScriptId(noteType);
    }

    public static function hasScript(noteType:String):Bool
    {
        var id = getScriptId(noteType);
        return id.length > 0 && HScriptManager.instance.isActive(id);
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  applyNoteType — se llama al crear la nota, modifica sus propiedades
    // ─────────────────────────────────────────────────────────────────────────

    public static function applyCustomNoteType(note:Note):Void
    {
        if (note == null || note.noteType == null || note.noteType.length == 0) return;

        applyBuiltIn(note);

        #if HSCRIPT_ALLOWED
        var id = getScriptId(note.noteType);
        if (HScriptManager.instance.isActive(id))
        {
            HScriptManager.instance.set(id, "note",      note);
            HScriptManager.instance.set(id, "noteData",  note.noteData);
            HScriptManager.instance.set(id, "noteType",  note.noteType);
            HScriptManager.instance.set(id, "strumTime", note.strumTime);
            // NO llamar onCreate aquí — ya fue llamado al cargar el script
            HScriptManager.instance.call(id, "applyNoteType", [note]);
            HScriptManager.instance.call(id, "onNoteCreated", [note.noteData, note.strumTime, note.noteType]);
        }
        #end
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  Built-in types (los que siempre existen aunque no haya script)
    // ─────────────────────────────────────────────────────────────────────────

    static function applyBuiltIn(note:Note):Void
    {
        switch (note.noteType.toLowerCase().trim())
        {
            case "hurt note" | "hurt":
                note.hitCausesMiss   = true;
                note.noMissAnimation = true;
                note.color           = flixel.util.FlxColor.fromRGB(255, 0, 0);
                // Ronda 31: 2 propiedades reales de set_noteType('Hurt Note')
                // que faltaban por completo (confirmado contra la guía real
                // de Custom Events & Note Types, sección 1.2, extracto real
                // de set_noteType): missHealth=0.1 real (antes Chimera usaba
                // el -0.3 real fijo de CUALQUIER hitCausesMiss, 3x más
                // punitivo real que Psych real) e ignoreNote=mustPress real
                // (sin esto, DEJAR PASAR una Hurt Note del jugador sin
                // presionarla contaba como miss real normal -- en Psych
                // real una Hurt Note del jugador solo castiga si la
                // PRESIONÁS, no si la ignorás). rgbShader real (colores
                // exactos 0xFF101010/0xFFFF0000/0xFF990022) NO se replica --
                // Chimera no tiene el sistema real de recoloreo de notas
                // (RGBPalette.hx existe pero nunca se instancia, ver
                // comentario real de Song.hx/disableNoteRGB) -- se usa
                // note.color plano como aproximación real ya existente.
                note.missHealth      = 0.1;
                note.ignoreNote      = note.mustPress;

            case "no animation" | "noanimation":
                note.noAnimation     = true;
                note.noMissAnimation = true;

            // Ronda 32: note type real "Hey!" de Psych (documentado en la
            // guía de Custom Events & Note Types, sección 1.3: "Fuerza
            // animación 'Hey' (GF)") -- confirmado contra el comportamiento
            // real de Psych (goodNoteHit real): al GOLPEAR una nota "Hey!"
            // se reproduce la animación "hey" del personaje que canta esa
            // nota en vez de su animación normal de canto (singLEFT/etc),
            // con fallback real a "cheer" de GF si ese personaje no tiene
            // "hey" registrada. Solo afecta el HIT -- un miss de una nota
            // "Hey!" sigue usando la animación de miss normal (no se toca
            // noMissAnimation). noAnimation=true acá reusa el mismo
            // mecanismo real ya existente que evita la animación de canto
            // por defecto (ver noteHit()/PlayState.hx, misma rama que ya
            // respeta "No Animation") -- el disparo real de "hey"/"cheer"
            // se hace aparte, en PlayState.hx (ver isHeyNoteType()), porque
            // ahí es donde ya se resuelve qué Character cantó la nota.
            case "hey!" | "hey":
                note.noAnimation     = true;

            // Ronda 31: agregado el string real EXACTO de Psych ("GF Sing",
            // confirmado contra la guía real, sección 1.3) -- un chart real
            // con noteType=="GF Sing" (mayúscula/formato real oficial) NUNCA
            // coincidía con ninguno de los 3 casos reales viejos ("gf note"/
            // "gf"/"alt", ninguno igual a "gf sing" en minúsculas), cayendo
            // siempre al default real (sin efecto) -- gap real confirmado,
            // no solo teórico.
            // Ronda 75: quitado "alt" (Psych lo trata como nota normal; ronda 58).
            case "gf note" | "gf" | "gf sing":
                note.gfNote          = true;

            case "mine" | "danger":
                note.hitCausesMiss   = true;
                note.noMissAnimation = false;

            default:
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  onNoteHit
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Ronda 32: helper real de detección para el note type "Hey!" --
     * centraliza la normalización (toLowerCase().trim(), igual que
     * applyBuiltIn()) para que PlayState.hx no reimplemente el chequeo con
     * mayúsculas/espacios exactos (a diferencia del chequeo frágil real ya
     * existente en "ghost"/"ghost_gf", que sí depende del case exacto).
     */
    public static function isHeyNoteType(note:Note):Bool
    {
        if (note == null || note.noteType == null) return false;
        return switch (note.noteType.toLowerCase().trim())
        {
            case "hey!" | "hey": true;
            default: false;
        }
    }

    public static function onNoteHit(note:Note):Void
    {
        if (note == null || note.noteType == null) return;

        // Built-in
        switch (note.noteType.toLowerCase().trim())
        {
            case "hurt note" | "hurt":
                if (PlayState.instance != null)
                    PlayState.instance.targetHealth -= 0.3;
            default:
        }

        #if HSCRIPT_ALLOWED
        // Llamar al script del tipo de nota
        var id = getScriptId(note.noteType);
        if (HScriptManager.instance.isActive(id))
        {
            HScriptManager.instance.set(id, "note",      note);
            HScriptManager.instance.set(id, "noteData",  note.noteData);
            HScriptManager.instance.set(id, "strumTime", note.strumTime);
            HScriptManager.instance.call(id, "onNoteHit",
                [note.noteData, note.strumTime, note.sustainLength, note.noteType]);
            // Ronda 56b: goodNoteHit ya no se llama acá. PlayState.fireGoodNoteHit lo manda a TODOS los scripts
            // (incluido este) -> el script del note type lo recibía 2 veces por nota (Psych: 1).
        }

        // También llamar al script anclado a la nota si es diferente
        if (note.scriptId != null && note.scriptId != id
            && HScriptManager.instance.isActive(note.scriptId))
        {
            HScriptManager.instance.call(note.scriptId, "onNoteHit",
                [note.noteData, note.strumTime, note.sustainLength]);
        }
        #end
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  onNoteMiss
    // ─────────────────────────────────────────────────────────────────────────

    public static function onNoteMiss(note:Note):Void
    {
        if (note == null || note.noteType == null) return;

        #if HSCRIPT_ALLOWED
        var id = getScriptId(note.noteType);
        if (HScriptManager.instance.isActive(id))
        {
            HScriptManager.instance.set(id, "note",      note);
            HScriptManager.instance.set(id, "noteData",  note.noteData);
            HScriptManager.instance.set(id, "strumTime", note.strumTime);
            HScriptManager.instance.call(id, "onNoteMiss",
                [note.noteData, note.strumTime, note.sustainLength, note.noteType]);
            // Ronda 56b: noteMiss lo despacha PlayState.noteMiss a todos los scripts (antes 2 veces a este).
        }

        if (note.scriptId != null && note.scriptId != id
            && HScriptManager.instance.isActive(note.scriptId))
        {
            HScriptManager.instance.call(note.scriptId, "onNoteMiss",
                [note.noteData, note.strumTime, note.sustainLength]);
        }
        #end
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  noteSplash — ¿debe este tipo mostrar splash?
    // ─────────────────────────────────────────────────────────────────────────

    public static function showSplash(note:Note):Bool
    {
        if (note == null || note.noteType == null) return true;

        #if HSCRIPT_ALLOWED
        var id = getScriptId(note.noteType);
        if (HScriptManager.instance.isActive(id))
        {
            var ret = HScriptManager.instance.call(id, "noteSplash", [note.noteData, note.strumTime]);
            if (ret != null && Std.isOfType(ret, Bool)) return cast ret;
        }
        #end

        // built-in: hurt notes no muestran splash
        return switch (note.noteType.toLowerCase().trim()) {
            case "hurt note" | "hurt": false;
            default: true;
        };
    }
}
