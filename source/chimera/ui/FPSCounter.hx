// Modificado por m28KING para Chimera Engine. Deriva de source/debug/FPSCounter.hx de Psych Engine (Apache License 2.0); ver THIRD_PARTY_NOTICES.md.
package chimera.ui;

import openfl.events.Event;
import openfl.system.System;
import openfl.text.TextField;
import openfl.text.TextFormat;
import chimera.backend.ClientPrefs;

/**
 * TextField de openfl agregado a Main (como debug.FPSCounter de Psych): persiste entre states y se dibuja
 * encima del juego. Visible según ClientPrefs.showFPS, que se revisa cada frame.
 */
class FPSCounter extends TextField
{
    var frames:Int = 0;
    var timer:Float = 0;
    var lastTime:Float = -1;
    public var currentFPS(default, null):Int = 0;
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
