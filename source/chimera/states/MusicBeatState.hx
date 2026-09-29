package chimera.states;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxCamera;
import flixel.text.FlxText;
import flixel.FlxBasic;
import flixel.group.FlxGroup;
import flixel.util.FlxTimer;
import chimera.backend.Conductor;
import chimera.utils.TextFixer;

class MusicBeatState extends FlxState
{
    public var curSection:Int = 0;
    private var prevSection:Int = 0;
    private var lastBeat:Float = 0;
    private var lastStep:Float = 0;
    public var curBeat:Int = 0;
    public var curStep:Int = 0;
    public var curDecBeat:Float = 0;
    public var curDecStep:Float = 0;
    public static var camBeat:FlxCamera;

    // Ronda 55n: API estática de Psych 0.7 (MusicBeatState.switchState / resetState / getState), usada por
    // scripts .hx y runHaxeCode para cambiar de state (ej. MusicBeatState.switchState(new FreeplayState())).
    public static function switchState(?nextState:FlxState):Void
    {
        if (nextState == null || nextState == FlxG.state) { resetState(); return; }
        // Ronda 55r: API usada por scripts -> nunca abre editores (pedido usuario).
        if (chimera.scripts.HScriptManager._isEditorClassName(Type.getClassName(Type.getClass(nextState))))
        {
            trace('[MusicBeatState] switchState a un editor bloqueado (solo desde el menú de editores).');
            return;
        }
        FlxG.switchState(() -> nextState);
    }

    public static function resetState():Void
    {
        FlxG.resetState();
    }

    public static function getState():MusicBeatState
    {
        return Std.isOfType(FlxG.state, MusicBeatState) ? cast FlxG.state : null;
    }

    override public function create():Void
    {
        super.create();
        new FlxTimer().start(0.05, function(_) {
            TextFixer.fixAllInState(this);
        });
    }

    override public function update(elapsed:Float):Void
    {
        var oldStep:Int = curStep;
        updateStep();
        if (oldStep != curStep && curStep > 0)
        {
            // Ronda 69: un frame largo (compilación de shaders/carga al arrancar la canción) salteaba pasos y
            // los scripts con "if curStep == N" nunca se disparaban (Wii-Funkim-bside: FadeScreenOut en el
            // paso 2 -> pantalla negra toda la canción). Se recuperan hasta 8 pasos seguidos, hacia adelante.
            var target:Int = curStep;
            if (target > oldStep + 1 && target - oldStep <= 8)
            {
                for (s in (oldStep + 1)...target)
                {
                    if (s <= 0) continue;
                    curStep = s;
                    stepHit();
                }
                curStep = target;
            }
            stepHit();
        }
        super.update(elapsed);
    }

    function updateStep():Void
    {
        var rawStep:Float = Conductor.songPosition / Conductor.stepCrochet;
        curDecStep = rawStep;
        curStep = Math.floor(rawStep);
        var rawBeat:Float = curStep / 4;
        curDecBeat = rawBeat;
        var newBeat:Int = Math.floor(rawBeat);
        if (newBeat > curBeat)
        {
            curBeat = newBeat;
            beatHit();
        }
        // Ronda 30: usar los limites REALES por seccion (lengthInSteps/
        // sectionBeats reales de cada seccion del chart real) cuando hay
        // un chart real cargado (Conductor.sectionStepBoundaries lo llena
        // mapBPMChanges(), llamado solo por PlayState) -- antes esta
        // funcion usaba SIEMPRE un tamaño fijo real (Conductor.
        // stepsPerSection = 16) para TODOS los estados reales
        // (MusicBeatState es la base real de PlayState Y de estados sin
        // chart real como menus), ignorando "lengthInSteps" real de cada
        // seccion. Fallback real EXACTO al comportamiento viejo cuando
        // sectionStepBoundaries esta vacio real (getSectionFromStep
        // devuelve -1) -- ningun estado sin chart real (menus) cambia de
        // comportamiento.
        var realSection:Int = Conductor.getSectionFromStep(curStep);
        if (realSection != -1)
        {
            if (realSection > curSection)
            {
                curSection = realSection;
                sectionHit();
            }
        }
        else if (curStep >= curSection * Conductor.stepsPerSection + Conductor.stepsPerSection)
        {
            curSection++;
            sectionHit();
        }
    }

    public function stepHit():Void { }
    public function beatHit():Void { }
    public function sectionHit():Void { }

    override public function add(Object:FlxBasic):FlxBasic
    {
        TextFixer.fixBasic(Object);
        return super.add(Object);
    }

    override public function insert(Position:Int, Object:FlxBasic):FlxBasic
    {
        TextFixer.fixBasic(Object);
        return super.insert(Position, Object);
    }

    override public function draw():Void
    {
        // Ronda 181: fixAllInState cada draw recorría todo el state y hacía setFormat+updateHitbox a CADA FlxText (regenera
        // el texto cada frame). Con F10 activo PlayState._drawProfiled se lo saltaba (por eso subía el FPS). fixBasic ya corre en add/insert.
        try { super.draw(); } catch(e:Dynamic) { }
    }
}