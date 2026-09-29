package chimera.backend.modchart;

import flixel.tweens.FlxEase;
import chimera.states.PlayState;

/**
 * Sistema real de "Modcharts avanzados" — pedido explícito, alcance
 * confirmado con evidencia real (modchart.disabledhx, un script de mod
 * real que usa esta API tal cual). A diferencia de nuestro sistema de
 * eventos por TIEMPO (ms) ya existente, los Modcharts reales de Psych
 * indexan sus transformaciones por STEP DE CHART — permitiendo un
 * control mucho más fino y musicalmente alineado (ej. "en el step 288,
 * empezá una transición de 16 steps de duración").
 *
 * Cada modificador real (ver chimera.backend.modchart.modifiers.*)
 * contribuye un offset real (x/y/z/scale/angle según corresponda) que
 * se ACUMULA con el resto — varios modificadores activos a la vez se
 * combinan de forma aditiva, igual que en Psych real.
 */
class ModManager
{
    var game:PlayState;
    var mods:Map<String, Modifier> = new Map();
    // Cola real de transiciones pendientes — cada entrada real se
    // dispara cuando curStep alcanza el step indicado.
    var queue:Array<QueuedEase> = [];

    public function new(game:PlayState)
    {
        this.game = game;
    }

    /**
     * Registra un modificador real bajo un ID — confirmado con
     * evidencia real: addMod("drunkX", DrunkXModifier),
     * addMod("confusion0", ConfusionModifier, 0) (el 3er parámetro real
     * opcional se usa para diferenciar instancias, ej. una por columna).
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
     * Encola una transición real — confirmado con evidencia real:
     * queueEase(step, duration, targetValue, modId, ease, ?amplitude).
     * Se dispara automáticamente cuando el chart real llega a `step`,
     * animando el valor del modificador real desde su valor actual
     * hasta `targetValue` a lo largo de `duration` steps reales, con la
     * curva de easing indicada.
     */
    public function queueEase(step:Int, duration:Int, targetValue:Float, modId:String, ease:Float->Float, ?amplitude:Float):Void
    {
        queue.push({
            step: step, duration: duration, targetValue: targetValue,
            modId: modId, ease: ease, amplitude: (amplitude != null ? amplitude : 1)
        });
    }

    /**
     * Llamado cada frame real desde PlayState.update() — dispara
     * cualquier entrada real de la cola cuyo step ya se alcanzó, y
     * actualiza la animación en curso de cada modificador activo real.
     */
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

    /**
     * Aplica el offset real acumulado de TODOS los modificadores
     * activos a las notas/strumline del jugador — llamado cada frame
     * real, después de update(). Los offsets reales se combinan de
     * forma ADITIVA (varios modificadores activos a la vez se suman).
     */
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

        // Ronda 54: sin modificadores activos NO se toca el strum. Antes se forzaba x/y/angle/scale
        // a base+0 cada frame y pisaba todo lo que los scripts Lua hacían con playerStrums
        // (noteTweenX/Y/Angle, setPropertyFromGroup, modcharts de Psych). Al desactivarse se
        // restaura la base una sola vez.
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
            strum.x = strum.baseX + offX + offZ; // offZ real actúa como desplazamiento X adicional (profundidad simulada, mismo criterio real que FieldZModifier)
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
 * Clase base real de todos los modificadores — cada modificador
 * concreto (ver modifiers/*.hx) sobreescribe cuál de los 5 offsets
 * reales controla (X/Y/Z/angle/scale), dejando el resto en su valor
 * neutro real (0 para offsets, 1 para scale).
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

    // Cada modificador concreto real define cuál offset representa su
    // "valor actual" (el que se anima) — por default, offsetX.
    public function getCurrentValue():Float return offsetX;
    public function setCurrentValue(v:Float):Void offsetX = v;

    public function update(elapsed:Float, curStep:Int):Void
    {
        if (!easing) return;
        // Avance real en steps (no ms) — coherente con que toda la cola
        // real de ModManager está indexada por step de chart, no tiempo.
        easeElapsedSteps += elapsed * (Conductor.bpm / 60) * 4; // steps reales transcurridos este frame (4 steps por beat)
        var t = easeDuration > 0 ? Math.min(1, easeElapsedSteps / easeDuration) : 1;
        var eased = (easeFn != null) ? easeFn(t) : t;
        setCurrentValue(easeStartValue + (easeTargetValue - easeStartValue) * eased * easeAmplitude);
        if (t >= 1) easing = false;
    }
}
