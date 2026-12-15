package chimera.backend.modchart;

import flixel.tweens.FlxEase;
import chimera.states.PlayState;

/**
 * Modcharts indexados por step de chart (no por ms). Los offsets (x/y/z/scale/angle) de los modificadores
 * activos se acumulan de forma aditiva.
 */
class ModManager
{
    var game:PlayState;
    var mods:Map<String, Modifier> = new Map();
    var queue:Array<QueuedEase> = [];

    public function new(game:PlayState)
    {
        this.game = game;
    }

    /**
     * param (opcional) diferencia instancias de una misma clase, p. ej. una por columna:
     * addMod("confusion0", ConfusionModifier, 0).
     */
    public function addMod(id:String, modClass:Class<Modifier>, ?param:Dynamic):Void
    {
        try
        {
            var instance:Modifier = Type.createInstance(modClass, [param]);
            mods.set(id, instance);
        }
        catch (e:Dynamic) { trace('[ModManager] Error real creando modificador "$id": $e'); }
    }

    /**
     * Al llegar el chart a `step`, anima el modificador desde su valor actual hasta targetValue
     * durante `duration` steps.
     */
    public function queueEase(step:Int, duration:Int, targetValue:Float, modId:String, ease:Float->Float, ?amplitude:Float):Void
    {
        queue.push({
            step: step, duration: duration, targetValue: targetValue,
            modId: modId, ease: ease, amplitude: (amplitude != null ? amplitude : 1)
        });
    }

    public function update(elapsed:Float, curStep:Int):Void
    {
        var i = queue.length - 1;
        while (i >= 0)
        {
            var q = queue[i];
            if (curStep >= q.step)
            {
                var mod = mods.get(q.modId);
                if (mod != null) mod.startEase(q.duration, q.targetValue, q.ease, q.amplitude);
                queue.splice(i, 1);
            }
            i--;
        }

        for (mod in mods) mod.update(elapsed, curStep);
    }

    public function apply():Void
    {
        var offX = 0.0, offY = 0.0, offZ = 0.0, offAngle = 0.0, scaleMultAccum = 1.0;

        for (mod in mods)
        {
            offX += mod.offsetX;
            offY += mod.offsetY;
            offZ += mod.offsetZ;
            offAngle += mod.offsetAngle;
            scaleMultAccum *= mod.scaleMult;
        }

        if (game == null || game.playerStrums == null) return;

        // Sin modificadores activos no se toca el strum, para no pisar lo que los scripts hacen con playerStrums
        // (noteTweenX/Y/Angle, setPropertyFromGroup). Al desactivarse se restaura la base una sola vez.
        var active:Bool = offX != 0 || offY != 0 || offZ != 0 || offAngle != 0 || scaleMultAccum != 1;
        if (!active)
        {
            if (!_wasActive) return;
            _wasActive = false;
        }
        else _wasActive = true;

        for (strum in game.playerStrums.members)
        {
            if (strum == null) continue;
            strum.x = strum.baseX + offX + offZ; // offZ actúa como desplazamiento X adicional (profundidad simulada).
            strum.y = strum.baseY + offY;
            strum.angle = offAngle;
            strum.scale.set(strum.baseScaleX * scaleMultAccum, strum.baseScaleY * scaleMultAccum);
        }
    }

    var _wasActive:Bool = false;

    public function hasMod(id:String):Bool return mods.exists(id);
    public function getMod(id:String):Modifier return mods.get(id);

    public function destroy():Void
    {
        mods.clear();
        queue = [];
    }
}

typedef QueuedEase = {
    var step:Int;
    var duration:Int;
    var targetValue:Float;
    var modId:String;
    var ease:Float->Float;
    var amplitude:Float;
}

/**
 * Clase base: cada modificador elige cuál de los 5 offsets controla (X/Y/Z/angle/scale);
 * el resto queda neutro (0 para offsets, 1 para scale).
 */
class Modifier
{
    public var offsetX:Float = 0;
    public var offsetY:Float = 0;
    public var offsetZ:Float = 0;
    public var offsetAngle:Float = 0;
    public var scaleMult:Float = 1;

    var param:Dynamic;
    var easeStartValue:Float = 0;
    var easeTargetValue:Float = 0;
    var easeDuration:Int = 0;
    var easeElapsedSteps:Float = 0;
    var easeFn:Float->Float = null;
    var easeAmplitude:Float = 1;
    var easing:Bool = false;

    public function new(?param:Dynamic)
    {
        this.param = param;
    }

    public function startEase(duration:Int, targetValue:Float, ease:Float->Float, amplitude:Float):Void
    {
        easeStartValue = getCurrentValue();
        easeTargetValue = targetValue;
        easeDuration = duration;
        easeElapsedSteps = 0;
        easeFn = ease;
        easeAmplitude = amplitude;
        easing = true;
    }

    public function getCurrentValue():Float return offsetX;
    public function setCurrentValue(v:Float):Void offsetX = v;

    public function update(elapsed:Float, curStep:Int):Void
    {
        if (!easing) return;
        // Avance en steps, no en ms (4 steps por beat): la cola de ModManager está indexada por step de chart.
        easeElapsedSteps += elapsed * (Conductor.bpm / 60) * 4;
        var t = easeDuration > 0 ? Math.min(1, easeElapsedSteps / easeDuration) : 1;
        var eased = (easeFn != null) ? easeFn(t) : t;
        setCurrentValue(easeStartValue + (easeTargetValue - easeStartValue) * eased * easeAmplitude);
        if (t >= 1) easing = false;
    }
}
