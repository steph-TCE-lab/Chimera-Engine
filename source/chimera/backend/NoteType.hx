package chimera.backend;

import chimera.objects.Note;
import chimera.states.PlayState;
import chimera.scripts.HScriptManager;
using StringTools;

/**
 * Note types como en Psych: el script vive en mods/<mod>/custom_notetypes/<Tipo>.lua|hx y se carga con ID
 * "notetype_<nombre_sanitizado>".
 */
class NoteType
{
    // Mismo algoritmo que loadAllScriptsFromFolder, para que el lookup siempre encuentre el script.

    public static function getScriptId(noteType:String):String
    {
        if (noteType == null || noteType.length == 0) return "";
        return "notetype_" + HScriptManager.sanitizeScriptId(noteType);
    }

    public static function hasScript(noteType:String):Bool
    {
        var id = getScriptId(noteType);
        return id.length > 0 && HScriptManager.instance.isActive(id);
    }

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
            // No llamar onCreate acá: ya se llamó al cargar el script.
            HScriptManager.instance.call(id, "applyNoteType", [note]);
            HScriptManager.instance.call(id, "onNoteCreated", [note.noteData, note.strumTime, note.noteType]);
        }
        #end
    }

    static function applyBuiltIn(note:Note):Void
    {
        switch (note.noteType.toLowerCase().trim())
        {
            case "hurt note" | "hurt":
                note.hitCausesMiss   = true;
                note.noMissAnimation = true;
                note.color           = flixel.util.FlxColor.fromRGB(255, 0, 0);
                // Psych (Hurt Note): missHealth = 0.1 e ignoreNote = mustPress (dejarla pasar no cuenta miss; solo castiga
                // al presionarla). El rgbShader de Psych no se replica: se usa note.color plano.
                note.missHealth      = 0.1;
                note.ignoreNote      = note.mustPress;
                // Psych (Hurt Note): si coincide con una nota normal en la misma columna, la tecla toca primero la normal.
                note.lowPriority     = true;

            case "no animation" | "noanimation" | "no anim note":
                note.noAnimation     = true;
                note.noMissAnimation = true;

            // Psych ("Hey!"): al golpearla suena "hey" (fallback "cheer" de GF) en vez del canto; el miss no cambia.
            // noAnimation evita el canto; PlayState dispara "hey" (ver isHeyNoteType()).
            case "hey!" | "hey":
                note.noAnimation     = true;

            // "GF Sing" es el nombre exacto de Psych. "alt" no va acá: Psych lo trata como nota normal.
            case "gf note" | "gf" | "gf sing":
                note.gfNote          = true;

            case "mine" | "danger":
                note.hitCausesMiss   = true;
                note.noMissAnimation = false;

            default:
        }
    }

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

        switch (note.noteType.toLowerCase().trim())
        {
            // Hurt note no resta vida acá: la penalización es missHealth en PlayState.noteHit (rama hitCausesMiss).
            default:
        }

        #if HSCRIPT_ALLOWED
        var id = getScriptId(note.noteType);
        if (HScriptManager.instance.isActive(id))
        {
            HScriptManager.instance.set(id, "note",      note);
            HScriptManager.instance.set(id, "noteData",  note.noteData);
            HScriptManager.instance.set(id, "strumTime", note.strumTime);
            HScriptManager.instance.call(id, "onNoteHit",
                [note.noteData, note.strumTime, note.sustainLength, note.noteType]);
            // goodNoteHit no se llama acá: PlayState.fireGoodNoteHit lo manda a todos los scripts, incluido este.
        }

        if (note.scriptId != null && note.scriptId != id
            && HScriptManager.instance.isActive(note.scriptId))
        {
            HScriptManager.instance.call(note.scriptId, "onNoteHit",
                [note.noteData, note.strumTime, note.sustainLength]);
        }
        #end
    }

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
            // noteMiss no se llama acá: PlayState.noteMiss lo despacha a todos los scripts, incluido este.
        }

        if (note.scriptId != null && note.scriptId != id
            && HScriptManager.instance.isActive(note.scriptId))
        {
            HScriptManager.instance.call(note.scriptId, "onNoteMiss",
                [note.noteData, note.strumTime, note.sustainLength]);
        }
        #end
    }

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

        return switch (note.noteType.toLowerCase().trim()) {
            case "hurt note" | "hurt": false;
            default: true;
        };
    }
}
