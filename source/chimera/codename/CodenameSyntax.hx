package chimera.codename;

using StringTools;

typedef CodenameClassDef = {
    var name:String;
    var extend:String;
    var source:String;
}

typedef CodenamePreprocessed = {
    var code:String;
    var publics:Array<String>;
    var statics:Array<String>;
    var classes:Array<CodenameClassDef>;
}

/**
 * Ronda 88: adapta la sintaxis de hscript-improved (Codename Engine) a hscript 2.7 (el que usa Chimera).
 *  - "public/private/static/override/inline/dynamic" delante de var/final/function se quitan; los nombres
 *    "public" y "static" se devuelven para compartirlos entre scripts (Codename: publicVariables/staticVariables).
 *  - "final x" -> "var x".
 *  - "class X extends Y {...}" se extrae (ScriptedClass lo construye en runtime).
 * Strings y comentarios se respetan (se enmascaran antes de buscar patrones).
 */
class CodenameSyntax
{
    static final MODIFIERS = ["public", "private", "static", "override", "inline", "dynamic", "macro", "extern"];

    public static function looksLikeCodename(code:String):Bool
    {
        if (code == null) return false;
        var m = mask(code);
        return ~/(^|[\s;{}])(public|static|override|private)\s+(var|final|function|static|public|override)\b/.match(m)
            || ~/(^|[\s;{}])class\s+[A-Za-z_]\w*/.match(m)
            || ~/(^|[\s;{}])final\s+[A-Za-z_]/.match(m);
    }

    public static function preprocess(code:String):CodenamePreprocessed
    {
        var res:CodenamePreprocessed = {code: code, publics: [], statics: [], classes: []};
        if (code == null) return res;
        code = extractClasses(code, res.classes);
        code = stripModifiers(code, res.publics, res.statics);
        code = rewriteTopLevelVars(code);
        res.code = code;
        return res;
    }

    /** Copia del código con strings y comentarios reemplazados por espacios (mismas posiciones). */
    public static function mask(code:String):String
    {
        var b = new StringBuf();
        var i = 0, n = code.length;
        while (i < n)
        {
            var c = code.charAt(i);
            if (c == "/" && i + 1 < n && code.charAt(i + 1) == "/")
            {
                while (i < n && code.charAt(i) != "\n") { b.add(" "); i++; }
                continue;
            }
            if (c == "/" && i + 1 < n && code.charAt(i + 1) == "*")
            {
                while (i < n && !(code.charAt(i) == "*" && i + 1 < n && code.charAt(i + 1) == "/"))
                {
                    b.add(code.charAt(i) == "\n" ? "\n" : " ");
                    i++;
                }
                if (i < n) { b.add("  "); i += 2; }
                continue;
            }
            if (c == '"' || c == "'")
            {
                b.add(c); i++;
                while (i < n && code.charAt(i) != c)
                {
                    if (code.charAt(i) == "\\" && i + 1 < n) { b.add("  "); i += 2; continue; }
                    b.add(code.charAt(i) == "\n" ? "\n" : " ");
                    i++;
                }
                if (i < n) { b.add(c); i++; }
                continue;
            }
            b.add(c);
            i++;
        }
        return b.toString();
    }

    static function stripModifiers(code:String, publics:Array<String>, statics:Array<String>):String
    {
        var m = mask(code);
        var re = ~/(^|[\s;{}(])((?:(?:public|private|static|override|inline|dynamic|macro|extern)\s+)+)(var|final|function)(\s+)([A-Za-z_]\w*)?/;
        var out = new StringBuf();
        var pos = 0;
        var searchFrom = 0;
        while (re.matchSub(m, searchFrom))
        {
            var mp = re.matchedPos();
            var lead = re.matched(1);
            var mods = re.matched(2);
            var kw = re.matched(3);
            var name = re.matched(5);
            var modsStart = mp.pos + lead.length;
            var kwStart = modsStart + mods.length;
            out.add(code.substring(pos, modsStart));
            out.add(kw == "final" ? "var" : kw);
            pos = kwStart + kw.length;
            if (name != null)
            {
                if (mods.indexOf("public") != -1 && !publics.contains(name)) publics.push(name);
                if (mods.indexOf("static") != -1 && !statics.contains(name)) statics.push(name);
            }
            searchFrom = pos;
        }
        out.add(code.substr(pos));
        code = out.toString();
        // "final x = ..." suelto
        m = mask(code);
        var reF = ~/(^|[\s;{}(])final(\s+[A-Za-z_])/;
        out = new StringBuf(); pos = 0; searchFrom = 0;
        while (reF.matchSub(m, searchFrom))
        {
            var mp = reF.matchedPos();
            var st = mp.pos + reF.matched(1).length;
            out.add(code.substring(pos, st));
            out.add("var");
            pos = st + 5;
            searchFrom = pos;
        }
        out.add(code.substr(pos));
        return out.toString();
    }

    /**
     * hscript 2.7 guarda los "var" de nivel superior como locales capturados por copia en las funciones
     * declaradas DESPUÉS; en hscript-improved son globales del script. Se reescriben a asignaciones
     * ("x = expr;" / "x = null;") para que vivan en interp.variables y los vean todas las funciones.
     */
    static function rewriteTopLevelVars(code:String):String
    {
        var m = mask(code);
        var out = new StringBuf();
        var pos = 0;
        var depth = 0;
        var i = 0;
        var n = m.length;
        while (i < n)
        {
            var c = m.charAt(i);
            if (c == "{" || c == "(" || c == "[") { depth++; i++; continue; }
            if (c == "}" || c == ")" || c == "]") { depth--; i++; continue; }
            if (depth == 0 && c == "v" && m.substr(i, 3) == "var" && (i + 3 < n && isSpace(m.charAt(i + 3))) && (i == 0 || isBoundary(m.charAt(i - 1))))
            {
                var j = i + 3;
                while (j < n && isSpace(m.charAt(j))) j++;
                var ns = j;
                while (j < n && isIdent(m.charAt(j))) j++;
                if (j == ns) { i++; continue; }
                var name = m.substring(ns, j);
                var k = j;
                while (k < n && isSpace(m.charAt(k))) k++;
                if (k < n && m.charAt(k) == ":")
                {
                    // saltar anotación de tipo hasta "=" o ";" en profundidad 0
                    var d = 0;
                    k++;
                    while (k < n)
                    {
                        var ch = m.charAt(k);
                        if (ch == "<" || ch == "(" || ch == "{" || ch == "[") d++;
                        else if (ch == ">" && k > 0 && m.charAt(k - 1) == "-") {}
                        else if (ch == ">" || ch == ")" || ch == "}" || ch == "]") d--;
                        else if (d <= 0 && (ch == "=" || ch == ";")) break;
                        k++;
                    }
                }
                if (k < n && m.charAt(k) == "=")
                {
                    out.add(code.substring(pos, i));
                    out.add(name + " ");
                    pos = k;
                    i = k + 1;
                    continue;
                }
                if (k < n && m.charAt(k) == ";")
                {
                    out.add(code.substring(pos, i));
                    out.add(name + " = null");
                    pos = k;
                    i = k + 1;
                    continue;
                }
                i = j;
                continue;
            }
            i++;
        }
        out.add(code.substr(pos));
        return out.toString();
    }

    static inline function isSpace(c:String):Bool return c == " " || c == "\t" || c == "\n" || c == "\r";
    static inline function isIdent(c:String):Bool
    {
        var k = c.charCodeAt(0);
        return (k >= 97 && k <= 122) || (k >= 65 && k <= 90) || (k >= 48 && k <= 57) || k == 95;
    }
    static inline function isBoundary(c:String):Bool return !isIdent(c) && c != ".";

    static function extractClasses(code:String, classes:Array<CodenameClassDef>):String
    {
        var m = mask(code);
        var re = ~/(^|[\s;}])class\s+([A-Za-z_]\w*)(\s+extends\s+([A-Za-z_][\w.]*)(<[^>{]*>)?)?(\s+implements\s+[\w.<>, ]+)?\s*\{/;
        var out = new StringBuf();
        var pos = 0;
        var from = 0;
        while (re.matchSub(m, from))
        {
            var mp = re.matchedPos();
            var start = mp.pos + re.matched(1).length;
            var open = mp.pos + mp.len - 1;
            var depth = 0;
            var j = open;
            while (j < m.length)
            {
                var c = m.charAt(j);
                if (c == "{") depth++;
                else if (c == "}") { depth--; if (depth == 0) break; }
                j++;
            }
            if (j >= m.length) break;
            classes.push({name: re.matched(2), extend: re.matched(4), source: code.substring(start, j + 1)});
            out.add(code.substring(pos, start));
            // se conservan los saltos de línea para que los errores de parseo apunten a la línea correcta
            for (k in start...j + 1) if (code.charAt(k) == "\n") out.add("\n");
            pos = j + 1;
            from = pos;
        }
        out.add(code.substr(pos));
        return out.toString();
    }
}
