package chimera.substates;

import flixel.FlxCamera;
import flixel.FlxSubState;
import chimera.cutscenes.DialogueBox;

/**
 * Substate del diálogo de Psych (startDialogue): mientras está abierto el PlayState no se actualiza (persistentUpdate = false).
 * Se abre ya con la cutscene de video previa y sigue abierto hasta cerrar el diálogo: video -> diálogo -> gameplay.
 */
class DialogueSubState extends FlxSubState
{
    public var box(default, null):DialogueBox;
    public var onTick:Float->Void;

    var _running:Bool = false;
    var _pendingClose:Bool = false;
    var _closing:Bool = false;
    /** true si lo cerró el vigilante (substate sin diálogo ni video: nadie lo iba a cerrar). */
    public var closedByWatchdog(default, null):Bool = false;
    var _emptyTime:Float = 0;

    public function new(?box:DialogueBox, ?cam:FlxCamera)
    {
        super();
        if (box != null) setBox(box, cam);
    }

    public function setBox(box:DialogueBox, cam:FlxCamera):Void
    {
        this.box = box;
        if (cam != null) box.cameras = [cam];
        add(box);
    }

    /** Cierra aunque todavía no se haya abierto (openSubState se resuelve en el frame siguiente). */
    public function requestClose():Void
    {
        if (_closing) return;
        if (_running) { _closing = true; close(); }
        else _pendingClose = true;
    }

    override public function update(elapsed:Float):Void
    {
        _running = true;
        if (_pendingClose) { _pendingClose = false; requestClose(); return; }
        super.update(elapsed);
        if (onTick != null) onTick(elapsed);
        // Vigilante: si no queda nada vivo adentro durante 1.5 s se cierra solo; un substate vacío deja el PlayState detenido.
        if (!_closing && countLiving() <= 0)
        {
            _emptyTime += elapsed;
            if (_emptyTime >= 1.5)
            {
                trace('[DialogueSubState] vacío 1.5 s sin cerrarse: cierre forzado');
                closedByWatchdog = true;
                requestClose();
            }
        }
        else _emptyTime = 0;
    }

    override public function destroy():Void
    {
        box = null;
        onTick = null;
        super.destroy();
    }
}
