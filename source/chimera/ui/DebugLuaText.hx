package chimera.ui;

import flixel.FlxG;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import chimera.backend.Paths;

/**
 * Texto de error en pantalla para scripts (Lua/HScript) — antes los
 * errores de script solo aparecían en la consola (trace), invisibles si
 * no tenés la consola abierta mientras jugás/probás un mod. Esta clase
 * los muestra directamente en el juego, se desvanecen solos después de
 * unos segundos, y se apilan verticalmente si hay varios errores
 * seguidos (en vez de superponerse ilegibles).
 *
 * NOTA: el manager (DebugLuaTextManager) vive en su propio archivo
 * separado (DebugLuaTextManager.hx) — antes ambas clases vivían en este
 * mismo archivo, lo cual generó un "Type not found" real cuando la
 * actualización de este archivo no llegó completa al proyecto (el
 * copy/paste se cortó antes de la segunda clase). Separarlos en 2
 * archivos hace ese error de sincronización imposible: si falta el
 * archivo, el error de compilación señala exactamente cuál falta.
 */
class DebugLuaText extends FlxText
{
    public var disableTime:Float = 6;

    public function new(x:Float, y:Float, msg:String)
    {
        super(x, y, FlxG.width - 20, msg, 16);
        setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.fromRGB(120, 20, 20));
        scrollFactor.set();
        borderSize = 1;
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        disableTime -= elapsed;
        if (disableTime < 0) disableTime = 0;
        if (disableTime < 1) alpha = disableTime;

        if (alpha <= 0 || y >= FlxG.height) kill();
    }
}
