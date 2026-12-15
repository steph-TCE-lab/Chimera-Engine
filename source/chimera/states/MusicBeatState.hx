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

    // API estática de Psych 0.7 (switchState/resetState/getState), usada por scripts .hx y runHaxeCode.
    public static function switchState(?nextState:FlxState):Void
    {
        if (nextState == null || nextState == FlxG.state) { resetState(); return; }
        // API usada por scripts: nunca abre editores.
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
            // Un frame largo (compilación de shaders, carga) saltea pasos y los scripts con "if curStep == N" no disparan.
            // Se recuperan hasta 8 pasos seguidos, hacia adelante.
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
        // Psych: el paso sale del último cambio de BPM del mapa (stepTime + tiempo desde ese cambio / stepCrochet de ese BPM).
        // Dividir por el stepCrochet actual desfasa los pasos en charts con BPM variable. Sin chart cargado se usa el cálculo simple.
        var rawStep:Float = (Conductor.sectionStepBoundaries.length > 0)
            ? Conductor.getStepFromTime(Conductor.songPosition)
            : Conductor.songPosition / Conductor.stepCrochet;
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
        // Con chart cargado usa los límites por sección (Conductor.sectionStepBoundaries, que llena mapBPMChanges()).
        // Sin chart (menús) getSectionFromStep devuelve -1 y se usa el tamaño fijo stepsPerSection.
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

    var _drawErrCount:Int = 0;

    override public function draw():Void
    {
        // Sin fixAllInState por frame (regenera cada FlxText); fixBasic ya corre en add/insert.
        try { super.draw(); }
        catch(e:Dynamic)
        {
            _drawErrCount++;
            if (_drawErrCount == 1 || _drawErrCount == 300) trace('[MusicBeatState] Excepción en draw (#$_drawErrCount): $e');
        }
    }
}