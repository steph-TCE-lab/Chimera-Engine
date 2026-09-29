package chimera.ui;

import flixel.FlxG;
import flixel.text.FlxText;
import flixel.util.FlxTimer;
import chimera.backend.Paths;

/**
 * Texto con efecto de "tipeo" letra por letra — usado por el sistema de
 * diálogos. No existía nada equivalente en el motor; se implementó desde
 * cero (el DialogueBoxPsych.hx real de referencia usaba una clase del
 * mismo nombre, pero su código fuente no estaba disponible — este es un
 * patrón estándar de "typewriter text" reconstruido para tener la misma
 * API pública que el resto del sistema de diálogos espera).
 *
 * Uso: creás uno, le asignás .text, y el texto se revela solo, letra por
 * letra, reproduciendo un sonido corto por cada carácter (excepto
 * espacios). .finishedText indica si ya terminó de revelarse.
 * .finishText() fuerza a mostrar todo de golpe (usado al saltear).
 */
class TypedAlphabet extends FlxText
{
    /** Segundos entre cada letra revelada. */
    public var delay:Float = 0.05;
    /** Nombre del sonido a reproducir por letra (en sounds/). Null = sin sonido. */
    public var sound:String = null;
    public var finishedText(default, null):Bool = true;
    /** Cuántas líneas visuales ocupa el texto actual — usado por DialogueBox para reposicionar si el texto es largo. */
    public var rows(get, never):Int;

    var fullText:String = "";
    var revealedChars:Int = 0;
    var timer:FlxTimer;

    public function new(x:Float, y:Float, text:String = "")
    {
        super(x, y, 800, "", 32);
        setFormat(Paths.font("vcr.ttf"), 32, flixel.util.FlxColor.BLACK, LEFT);
        setText(text);
    }

    /**
     * Asigna el texto completo a revelar — NO usar directamente la
     * propiedad .text heredada de FlxText para esto (se mantiene
     * disponible para casos donde de verdad querés el texto completo de
     * golpe sin efecto de tipeo). setText() es el punto de entrada real
     * del efecto de máquina de escribir.
     */
    public function setText(value:String):Void
    {
        if (value == fullText) return;

        fullText = (value != null) ? value : "";
        revealedChars = 0;
        finishedText = fullText.length == 0;
        text = "";

        if (timer != null) { timer.cancel(); timer = null; }
        if (fullText.length > 0) startTyping();
    }

    function startTyping():Void
    {
        timer = new FlxTimer().start(delay, function(_) {
            revealNextChar();
        }, 0);
    }

    function revealNextChar():Void
    {
        if (revealedChars >= fullText.length)
        {
            finishText();
            return;
        }

        revealedChars++;
        text = fullText.substr(0, revealedChars);

        var ch = fullText.charAt(revealedChars - 1);
        if (sound != null && ch != " " && ch != "\n")
        {
            try
            {
                var snd = Paths.sound(sound);
                if (snd != null) FlxG.sound.play(snd, 0.6);
            }
            catch (e:Dynamic) {}
        }
    }

    /** Revela todo el texto de golpe (usado al saltear con ACCEPT/BACK). */
    public function finishText():Void
    {
        if (timer != null) { timer.cancel(); timer = null; }
        revealedChars = fullText.length;
        text = fullText;
        finishedText = true;
    }

    function get_rows():Int
    {
        // Aproximación real: cuenta saltos de línea reales del texto
        // actual más los que Flixel generó por word-wrap automático.
        var manualBreaks = fullText.split("\n").length;
        var wrappedLines = Std.int(Math.max(1, textField.numLines));
        return Std.int(Math.max(manualBreaks, wrappedLines));
    }
}
