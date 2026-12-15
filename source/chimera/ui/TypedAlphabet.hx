package chimera.ui;

import flixel.FlxG;
import flixel.text.FlxText;
import flixel.util.FlxTimer;
import chimera.backend.Paths;

/**
 * Typewriter para diálogos con la API pública del TypedAlphabet de Psych: revela el texto letra por letra
 * con un sonido por carácter (salvo espacios).
 */
class TypedAlphabet extends FlxText
{
    /** Segundos entre cada letra revelada. */
    public var delay:Float = 0.05;
    public var sound:String = null;
    public var finishedText(default, null):Bool = true;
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

    /** Punto de entrada del efecto de tipeo; asignar .text directamente muestra el texto completo sin efecto. */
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

    public function finishText():Void
    {
        if (timer != null) { timer.cancel(); timer = null; }
        revealedChars = fullText.length;
        text = fullText;
        finishedText = true;
    }

    function get_rows():Int
    {
        var manualBreaks = fullText.split("\n").length;
        var wrappedLines = Std.int(Math.max(1, textField.numLines));
        return Std.int(Math.max(manualBreaks, wrappedLines));
    }
}
