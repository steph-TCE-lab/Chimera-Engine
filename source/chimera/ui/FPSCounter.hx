package chimera.ui;

import openfl.events.Event;
import openfl.system.System;
import openfl.text.TextField;
import openfl.text.TextFormat;
import chimera.backend.ClientPrefs;

/**
 * Ronda 75: contador de FPS como openfl TextField agregado a Main (como Psych debug.FPSCounter): persiste entre
 * states y se dibuja encima del juego. Antes era un FlxText que nunca se instanciaba (y un FlxText en FlxG.state
 * se destruiría en cada cambio de state). Visible según ClientPrefs.showFPS (se revisa cada frame, costo mínimo).
 */
class FPSCounter extends TextField
{
    var frames:Int = 0;
    var timer:Float = 0;
    var lastTime:Float = -1;
    public var currentFPS(default, null):Int = 0;
    // Morado FNF (flecha izquierda, 0xC24B99); FPS bajos: mismo tono con -50% de saturación (HSV).
    static inline var COLOR_OK:Int = 0xC24B99;
    static inline var COLOR_LOW:Int = 0xC286AE;

    public function new(x:Float = 10, y:Float = 3, color:Int = COLOR_OK)
    {
        super();
        this.x = x;
        this.y = y;
        selectable = false;
        mouseEnabled = false;
        defaultTextFormat = new TextFormat("_sans", 14, color);
        autoSize = LEFT;
        multiline = true;
        text = "FPS: 0";
        addEventListener(Event.ENTER_FRAME, onFrame);
    }

    function onFrame(_):Void
    {
        visible = ClientPrefs.showFPS;
        var now = haxe.Timer.stamp();
        if (lastTime < 0) { lastTime = now; return; }
        timer += now - lastTime;
        lastTime = now;
        frames++;
        if (timer >= 1.0)
        {
            currentFPS = Math.round(frames / timer);
            frames = 0;
            timer = 0;
            if (visible)
            {
                var mem = Math.round(System.totalMemory / (1024 * 1024));
                text = 'FPS: $currentFPS\nRAM: ${mem} MB';
                textColor = (currentFPS < ClientPrefs.framerate / 2) ? COLOR_LOW : COLOR_OK;
            }
        }
    }
}
