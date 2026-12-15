package chimera.backend;

import flixel.FlxBasic;
import flixel.FlxG;
import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.effects.particles.FlxEmitter;
import flixel.effects.particles.FlxEmitter.FlxEmitterMode;
import flixel.effects.particles.FlxParticle;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxImageFrame;
import flixel.util.FlxColor;
import flixel.util.FlxSpriteUtil;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import chimera.states.PlayState;

typedef ScriptStat = {
    var windowStart:Float;
    var count:Int;
    var total:Int;
    var interceptActive:Bool;
}

/** Micro-sprite de script interceptado: sigue en PlayState.luaSprites, pero lo dibuja y actualiza una MicroLayer. */
class MicroEntry
{
    public var tag:String;
    public var sprite:FlxSprite;
    public var layer:MicroLayer = null;
    public var index:Int = -1;
    /** Bits de los canales con tween activo: 0 = x, 1 = y, 2 = alpha, 3 = angle. */
    public var mask:Int = 0;
    /** Segundos seguidos invisible (alpha 0) y sin tweens; al pasar RETIRE_AFTER se destruye el sprite. */
    public var idle:Float = 0;
    public var from:Array<Float> = [0, 0, 0, 0];
    public var to:Array<Float> = [0, 0, 0, 0];
    public var time:Array<Float> = [0, 0, 0, 0];
    public var duration:Array<Float> = [0, 0, 0, 0];
    public var ease:Array<Float->Float> = [null, null, null, null];

    public function new() {}
}

/**
 * Capa que actualiza y dibuja micro-sprites de scripts sin agregarlos a members del estado. Cada sprite conserva su
 * cámara, scrollFactor, posición y alpha, así que se ve igual que agregado con addLuaSprite. No es dueña de los
 * sprites: destroy() no los destruye.
 */
class MicroLayer extends FlxBasic
{
    public var entries:Array<MicroEntry> = [];
    var holes:Int = 0;
    static inline var RETIRE_AFTER:Float = 1.0;
    static inline var RETIRE_MIN_LIVE:Int = 200;

    public function new() { super(); }

    public function addEntry(e:MicroEntry):Void
    {
        e.layer = this;
        e.index = entries.length;
        entries.push(e);
    }

    /** Deja un hueco null; update() compacta conservando el orden de dibujo. */
    public function removeEntry(e:MicroEntry):Void
    {
        if (entries != null && e.index >= 0 && e.index < entries.length && entries[e.index] == e)
        {
            entries[e.index] = null;
            holes++;
        }
        e.layer = null;
        e.index = -1;
    }

    function compact():Void
    {
        var n:Int = 0;
        for (i in 0...entries.length)
        {
            var e = entries[i];
            if (e == null) continue;
            if (n != i) { entries[n] = e; e.index = n; }
            n++;
        }
        entries.resize(n);
        holes = 0;
    }

    override public function update(elapsed:Float):Void
    {
        if (entries == null) return;
        if (holes > 0) compact();
        for (e in entries)
        {
            if (e == null) continue;
            var s = e.sprite;
            if (s == null || s.scale == null) continue; // scale == null: sprite destruido
            if (e.mask != 0) stepTweens(e, s, elapsed);
            if (s.exists && s.active) s.update(elapsed);
            // Scripts como particle.lua nunca eliminan sus sprites: los invisibles y quietos se retiran para no llegar al tope.
            if (e.mask == 0 && s.alpha <= 0.001)
            {
                e.idle += elapsed;
                if (e.idle > RETIRE_AFTER && ParticleManager.interceptedCount() > RETIRE_MIN_LIVE && PlayState.instance != null)
                {
                    var tag = e.tag;
                    try { PlayState.instance.removeLuaSprite(tag); }
                    catch (ex:Dynamic) { trace('[MicroLayer] retiro de $tag: $ex'); e.idle = 0; }
                }
            }
            else e.idle = 0;
        }
    }

    // Misma curva que FlxTween.tween (valor = from + (to - from) * ease(t / duración)), sin crear objetos por tween.
    static function stepTweens(e:MicroEntry, s:FlxSprite, elapsed:Float):Void
    {
        for (c in 0...4)
        {
            if ((e.mask & (1 << c)) == 0) continue;
            var t:Float = e.time[c] + elapsed;
            var d:Float = e.duration[c];
            var p:Float = (d > 0 && t < d) ? t / d : 1;
            e.time[c] = t;
            var fn = e.ease[c];
            var k:Float = (fn != null) ? fn(p) : p;
            var v:Float = e.from[c] + (e.to[c] - e.from[c]) * k;
            switch (c)
            {
                case 0: s.x = v;
                case 1: s.y = v;
                case 2: s.alpha = v;
                default: s.angle = v;
            }
            if (p >= 1)
            {
                e.mask &= ~(1 << c);
                e.ease[c] = null;
            }
        }
    }

    override public function draw():Void
    {
        if (entries == null) return;
        for (e in entries)
        {
            if (e == null) continue;
            var s = e.sprite;
            if (s != null && s.scale != null && s.exists && s.visible) s.draw();
        }
    }

    override public function destroy():Void
    {
        entries = null;
        super.destroy();
    }
}

/**
 * Emisor de pool fijo. Con el pool casi lleno acelera las partículas vivas (pasos extra de update: llegan antes a su destino,
 * con el mismo recorrido) y, si no queda ninguna libre, no emite en vez de reposicionar una a mitad de camino.
 */
class PoolEmitter extends FlxTypedEmitter<FlxParticle>
{
	static inline var SOFT_FILL:Float = 0.7;
	static inline var MAX_SPEEDUP:Float = 2.5;

	var aliveNow:Int = 0;
	public var skipped:Int = 0;

	override public function update(elapsed:Float):Void
	{
		var n = 0;
		for (p in members) if (p != null && p.exists && p.alive) n++;
		aliveNow = n;
		var cap = maxSize > 0 ? maxSize : length;
		if (cap > 0 && elapsed > 0)
		{
			var fill = n / cap;
			if (fill > SOFT_FILL)
			{
				var k = 1 + (MAX_SPEEDUP - 1) * Math.min(1, (fill - SOFT_FILL) / (1 - SOFT_FILL));
				var extra = elapsed * (k - 1);
				for (p in members) if (p != null && p.exists && p.alive) p.update(extra);
			}
		}
		super.update(elapsed);
	}

	override public function emitParticle():FlxParticle
	{
		var cap = maxSize > 0 ? maxSize : length;
		if (cap > 0 && aliveNow >= cap)
		{
			skipped++;
			return null;
		}
		aliveNow++;
		return super.emitParticle();
	}
}

/**
 * Partículas pooled para scripts (createParticleEmitter & co.) y auto-intercepción del patrón
 * "makeLuaSprite + makeGraphic chico + tweens + timer" por partícula: esos sprites comparten una textura,
 * no entran a members del estado y sus doTweenX/Y/Alpha/Angle no crean FlxTween.
 */
class ParticleManager
{
    static var emitters:Map<String, FlxTypedEmitter<FlxParticle>> = new Map();

    public static var autoInterceptEnabled:Bool = true;
    public static var microMaxSize:Int = 16;

    static inline var DETECT_WINDOW:Float = 0.5;
    static inline var DETECT_THRESHOLD:Int = 5;
    /** Lado de la textura blanca compartida: cada micro-sprite usa un recorte de w x h (tope de microMaxSize). */
    static inline var MICRO_TEXTURE:Int = 16;
    /** Micro-sprites interceptados vivos a la vez; pasado el tope, los nuevos siguen el camino normal. */
    public static inline var MAX_MICRO_SPRITES:Int = 4000;

    public static inline var MAX_EMITTERS:Int = 96;
    public static inline var MAX_POOL_SIZE:Int = 600;
    public static inline var MAX_TOTAL_PARTICLES:Int = 6000;
    /** Partículas nuevas por frame entre todos los emisores (a calidad completa). */
    public static var maxEmitPerFrame:Int = 400;

    static var scriptStats:Map<String, ScriptStat> = new Map();
    static var interceptedTags:Map<String, MicroEntry> = new Map();
    static var interceptedLive:Int = 0;
    public static inline function interceptedCount():Int return interceptedLive;
    static var freeEntries:Array<MicroEntry> = [];
    static var microFront:MicroLayer = null;
    static var microBack:MicroLayer = null;
    static var emitterPool:Map<String, Int> = new Map();
    static var shapeGraphics:Map<String, FlxGraphic> = new Map();
    static var totalParticles:Int = 0;
    static var emitterCount:Int = 0;

    public static var interceptedCountTotal:Int = 0;
    public static var texturesSavedTotal:Int = 0;
    public static var tweensSavedTotal:Int = 0;
    public static var timersSavedTotal:Int = 0;
    public static var droppedByBudgetTotal:Int = 0;
    static var warnedScripts:Map<String, Bool> = new Map();
    static var warnedOnce:Map<String, Bool> = new Map();

    static var _frameTick:Int = -1;
    static var _frameEmitted:Int = 0;

    /**
     * makeGraphic chico sobre un sprite Lua: en vez de un bitmap propio recibe un recorte w x h de la textura blanca
     * compartida, teñido con el color pedido. El sprite sigue siendo el de PlayState.luaSprites (getProperty,
     * setProperty, setObjectCamera, scaleObject, etc. actúan sobre él). Devuelve false si debe seguir el camino normal.
     */
    public static function tryInterceptMicroSprite(scriptId:String, tag:String, sprite:FlxSprite, w:Int, h:Int, color:Int):Bool
    {
        if (!autoInterceptEnabled || tag == null) return false;
        var entry = interceptedTags.get(tag);
        var maxSide:Int = (microMaxSize < MICRO_TEXTURE) ? microMaxSize : MICRO_TEXTURE;
        if (sprite == null || sprite.scale == null || Type.getClass(sprite) != FlxSprite
            || w <= 0 || h <= 0 || w > maxSide || h > maxSide || scriptId == null || scriptId.length == 0)
        {
            if (entry != null) forgetIntercepted(tag);
            return false;
        }

        if (entry == null)
        {
            var now:Float = haxe.Timer.stamp();
            var stat = scriptStats.get(scriptId);
            if (stat == null)
            {
                stat = { windowStart: -1.0, count: 0, total: 0, interceptActive: false };
                scriptStats.set(scriptId, stat);
            }

            if (stat.windowStart < 0 || now - stat.windowStart > DETECT_WINDOW)
            {
                stat.windowStart = now;
                stat.count = 0;
            }
            stat.count++;
            stat.total++;

            if (!stat.interceptActive && stat.count < DETECT_THRESHOLD) return false;

            if (!stat.interceptActive)
            {
                stat.interceptActive = true;
                if (!warnedScripts.exists(scriptId))
                {
                    warnedScripts.set(scriptId, true);
                    trace('[ParticleManager] Script "$scriptId" recrea particulas a mano ('
                        + '${stat.count} micro-sprites en ${Std.int(DETECT_WINDOW * 1000)}ms). '
                        + 'Interceptado al sistema pooled.');
                }
            }

            if (interceptedLive >= MAX_MICRO_SPRITES)
            {
                warnOnce('max_micro', '[ParticleManager] $MAX_MICRO_SPRITES micro-sprites vivos: los nuevos no se interceptan.');
                return false;
            }
        }

        var graphic = microGraphic();
        if (graphic == null)
        {
            if (entry != null) forgetIntercepted(tag);
            return false;
        }
        try
        {
            sprite.frames = FlxImageFrame.fromGraphic(graphic, FlxRect.weak(0, 0, w, h));
            sprite.color = color & 0xFFFFFF;
        }
        catch (e:Dynamic)
        {
            warnOnce('micro_frames', '[ParticleManager] No se pudo asignar el recorte ${w}x${h}: $e');
            if (entry != null) forgetIntercepted(tag);
            return false;
        }

        if (entry == null)
        {
            entry = (freeEntries.length > 0) ? freeEntries.pop() : new MicroEntry();
            entry.tag = tag;
            interceptedTags.set(tag, entry);
            interceptedLive++;
            interceptedCountTotal++;
            texturesSavedTotal++;
        }
        entry.sprite = sprite;
        return true;
    }

    public static function isIntercepted(tag:String):Bool
        return tag != null && interceptedLive > 0 && interceptedTags.exists(tag);

    /**
     * addLuaSprite de un micro-sprite interceptado: pasa a la capa delantera, o a la trasera (insertada en backIndex
     * de members, debajo de los personajes) con front = false. Devuelve false si no hay capa donde ponerlo.
     */
    public static function showIntercepted(tag:String, front:Bool, backIndex:Int):Bool
    {
        var entry = interceptedTags.get(tag);
        if (entry == null) return false;
        if (entry.layer != null && entry.layer.entries != null) return true;
        var layer = microLayer(front, backIndex);
        if (layer == null) return false;
        layer.addEntry(entry);
        return true;
    }

    static function microLayer(front:Bool, backIndex:Int):MicroLayer
    {
        var layer = front ? microFront : microBack;
        if (layer != null && layer.entries != null) return layer;
        var ps = PlayState.instance;
        if (ps == null || ps.members == null) return null;
        try
        {
            layer = new MicroLayer();
            if (!front && backIndex >= 0 && backIndex <= ps.members.length) ps.insert(backIndex, layer);
            else ps.add(layer);
        }
        catch (e:Dynamic)
        {
            trace('[ParticleManager] No se pudo crear la capa de micro-sprites: $e');
            return null;
        }
        if (front) microFront = layer; else microBack = layer;
        return layer;
    }

    /**
     * doTweenX/Y/Alpha/Angle sobre un micro-sprite ya mostrado: lo anima la capa. values = { campo: destino }.
     * Devuelve false (y no toca nada) si algún campo no es x, y, alpha o angle, o si el sprite aún no está en una capa.
     */
    public static function tweenIntercepted(tag:String, values:Dynamic, duration:Float, ease:Dynamic):Bool
    {
        var entry = interceptedTags.get(tag);
        if (entry == null || values == null || entry.layer == null || entry.layer.entries == null) return false;
        var s = entry.sprite;
        if (s == null || s.scale == null) return false;

        var fields = Reflect.fields(values);
        if (fields.length == 0) return false;
        for (f in fields)
        {
            if (microChannel(f) < 0) return false;
            var raw:Dynamic = Reflect.field(values, f);
            if (raw != null && Math.isNaN(Std.parseFloat(Std.string(raw)))) return false;
        }

        duration = finite(duration, 1);
        var easeFn:Float->Float = (ease != null && Reflect.isFunction(ease)) ? cast ease : null;
        for (f in fields)
        {
            var c:Int = microChannel(f);
            var raw:Dynamic = Reflect.field(values, f);
            // nil -> 0, como Psych.
            var dst:Float = (raw == null) ? 0 : Std.parseFloat(Std.string(raw));
            entry.from[c] = switch (c) { case 0: s.x; case 1: s.y; case 2: s.alpha; default: s.angle; };
            entry.to[c] = dst;
            entry.time[c] = 0;
            entry.duration[c] = duration;
            entry.ease[c] = easeFn;
            entry.mask |= (1 << c);
        }
        return true;
    }

    static function microChannel(field:String):Int
    {
        return switch (field)
        {
            case "x": 0;
            case "y": 1;
            case "alpha": 2;
            case "angle": 3;
            default: -1;
        };
    }

    /** El tag deja de estar interceptado (removeLuaSprite, setObjectOrder, etc.): sale de su capa; el sprite no se toca. */
    public static function forgetIntercepted(tag:String):Void
    {
        if (tag == null || interceptedLive <= 0) return;
        var entry = interceptedTags.get(tag);
        if (entry == null) return;
        interceptedTags.remove(tag);
        interceptedLive--;
        if (entry.layer != null) entry.layer.removeEntry(entry);
        entry.sprite = null;
        entry.tag = null;
        entry.mask = 0;
        entry.idle = 0;
        for (c in 0...4) entry.ease[c] = null;
        if (freeEntries.length < 1024) freeEntries.push(entry);
    }

    /** Textura blanca compartida por todos los micro-sprites (un solo lote de dibujo). */
    static function microGraphic():FlxGraphic
    {
        var g = shapeGraphics.get("micro");
        if (g != null && g.bitmap != null) return g;
        try
        {
            g = FlxG.bitmap.create(MICRO_TEXTURE, MICRO_TEXTURE, FlxColor.WHITE, false, "chimera_micro_white");
            if (g != null)
            {
                g.persist = true; // lo suelta clearAll()
                shapeGraphics.set("micro", g);
            }
            return g;
        }
        catch (e:Dynamic)
        {
            trace('[ParticleManager] No se pudo crear la textura de micro-sprites: $e');
            return null;
        }
    }

    public static function getStats():{intercepted:Int, texturesSaved:Int, tweensSaved:Int, timersSaved:Int, activeScripts:Int, autoEmitters:Int}
    {
        var activeScripts = 0;
        for (s in scriptStats) if (s.interceptActive) activeScripts++;
        return {
            intercepted: interceptedCountTotal,
            texturesSaved: texturesSavedTotal,
            tweensSaved: tweensSavedTotal,
            timersSaved: timersSavedTotal,
            activeScripts: activeScripts,
            autoEmitters: (microFront != null ? 1 : 0) + (microBack != null ? 1 : 0)
        };
    }

    public static function setAutoIntercept(v:Bool):Void autoInterceptEnabled = v;

    static function warnOnce(key:String, msg:String):Void
    {
        if (warnedOnce.exists(key)) return;
        warnedOnce.set(key, true);
        trace(msg);
    }

    static inline function finite(v:Float, def:Float):Float
        return (Math.isNaN(v) || !Math.isFinite(v)) ? def : v;

    /** Emisor vivo o null. Un emisor destruido por fuera (cambio de state, remove con destroy) se olvida acá. */
    static function liveEmitter(id:String):FlxTypedEmitter<FlxParticle>
    {
        if (id == null) return null;
        var emitter = emitters.get(id);
        if (emitter == null) return null;
        if (emitter.members == null)
        {
            forget(id);
            return null;
        }
        return emitter;
    }

    static function forget(id:String):Void
    {
        if (!emitters.exists(id)) return;
        emitters.remove(id);
        var n:Null<Int> = emitterPool.get(id);
        if (n != null) totalParticles -= n;
        if (totalParticles < 0) totalParticles = 0;
        emitterPool.remove(id);
        emitterCount--;
        if (emitterCount < 0) emitterCount = 0;
    }

    public static function createEmitter(id:String, x:Float, y:Float, width:Float = 0, height:Float = 0, poolSize:Int = 30, shape:String = "square", size:Int = 6):Bool
    {
        if (id == null || id.length == 0) return false;
        if (emitters.exists(id)) destroyEmitter(id);

        if (emitterCount >= MAX_EMITTERS)
        {
            warnOnce('max_emitters', '[ParticleManager] Límite de $MAX_EMITTERS emisores alcanzado: "$id" no se crea.');
            return false;
        }
        if (poolSize < 1) poolSize = 1;
        if (poolSize > MAX_POOL_SIZE) poolSize = MAX_POOL_SIZE;
        if (totalParticles + poolSize > MAX_TOTAL_PARTICLES)
        {
            poolSize = MAX_TOTAL_PARTICLES - totalParticles;
            if (poolSize < 1)
            {
                warnOnce('max_particles', '[ParticleManager] Límite de $MAX_TOTAL_PARTICLES partículas alcanzado: "$id" no se crea.');
                return false;
            }
        }
        if (size < 2) size = 2;
        if (size > 64) size = 64;
        if (shape == null) shape = "square";
        shape = shape.toLowerCase();

        try
        {
            var emitter = new PoolEmitter(finite(x, 0), finite(y, 0));
            if (width > 0) emitter.width = finite(width, 0);
            if (height > 0) emitter.height = finite(height, 0);

            var graphic = shapeGraphic(shape, size);
            for (i in 0...poolSize)
            {
                var p = new FlxParticle();
                if (graphic != null) p.loadGraphic(graphic);
                else p.makeGraphic(size, size, FlxColor.WHITE);
                // La API recibe coordenadas de pantalla: sin scroll también en camGame (setParticleEmitterScrollFactor lo cambia).
                p.scrollFactor.set(0, 0);
                p.exists = false;
                emitter.add(p);
            }
            // Pool agotado = se recicla la más vieja (sin maxSize, recycle() crea partículas nuevas sin gráfico).
            // SQUARE: en CIRCLE (por defecto) FlxEmitter ignora velocity y usa speed/launchAngle.
            emitter.maxSize = poolSize;
            emitter.launchMode = FlxEmitterMode.SQUARE;

            emitters.set(id, emitter);
            emitterPool.set(id, poolSize);
            totalParticles += poolSize;
            emitterCount++;
            if (PlayState.instance != null) PlayState.instance.add(emitter);
            else if (FlxG.state != null) FlxG.state.add(emitter);
            return true;
        }
        catch (e:Dynamic)
        {
            trace('[ParticleManager] Error creando emisor "$id": $e');
            return false;
        }
    }

    public static function configureEmitter(id:String, colorStartHex:String, colorEndHex:String,
        velXMin:Float, velYMin:Float, velXMax:Float, velYMax:Float,
        lifespanMin:Float, lifespanMax:Float, alphaStart:Float = 1, alphaEnd:Float = 0,
        scaleStart:Float = 1, scaleEnd:Float = 1):Void
    {
        var emitter = liveEmitter(id);
        if (emitter == null) return;

        try
        {
            var colorStart = parseColor(colorStartHex, FlxColor.WHITE);
            var colorEnd = parseColor(colorEndHex, colorStart);
            // set(startMin, startMax, endMin, endMax). set(colorStart, colorEnd) daría un color inicial al azar entre
            // los dos, sin transición al color final.
            emitter.color.set(colorStart, colorStart, colorEnd, colorEnd);
            emitter.launchMode = FlxEmitterMode.SQUARE;
            velXMin = finite(velXMin, 0); velYMin = finite(velYMin, 0); velXMax = finite(velXMax, 0); velYMax = finite(velYMax, 0);
            if (velXMin > velXMax) { var t = velXMin; velXMin = velXMax; velXMax = t; }
            if (velYMin > velYMax) { var t = velYMin; velYMin = velYMax; velYMax = t; }
            emitter.velocity.set(velXMin, velYMin, velXMax, velYMax);
            lifespanMin = finite(lifespanMin, 1); lifespanMax = finite(lifespanMax, lifespanMin);
            if (lifespanMin < 0.01) lifespanMin = 0.01;
            if (lifespanMax < lifespanMin) lifespanMax = lifespanMin;
            if (lifespanMax > 30) lifespanMax = 30;
            if (lifespanMin > lifespanMax) lifespanMin = lifespanMax;
            emitter.lifespan.set(lifespanMin, lifespanMax);
            alphaStart = finite(alphaStart, 1); alphaEnd = finite(alphaEnd, 0);
            emitter.alpha.set(alphaStart, alphaStart, alphaEnd, alphaEnd);
            scaleStart = finite(scaleStart, 1); scaleEnd = finite(scaleEnd, 1);
            emitter.scale.set(scaleStart, scaleStart, scaleStart, scaleStart, scaleEnd, scaleEnd, scaleEnd, scaleEnd);
        }
        catch (e:Dynamic) { trace('[ParticleManager] Error configurando emisor real "$id": $e'); }
    }

    public static function startEmitter(id:String, frequency:Float = 0.1):Void
    {
        var emitter = liveEmitter(id);
        if (emitter == null) return;
        frequency = finite(frequency, 0.1);
        // Tope: una partícula por frame a 240 fps como mucho; con calidad reducida la emisión continua se espacia.
        if (frequency < 0.004) frequency = 0.004;
        var q:Float = PerformanceManager.getParticleScale();
        if (q > 0 && q < 1) frequency /= q;
        try
        {
            wake(emitter);
            emitter.start(false, frequency, 0);
        }
        catch (e:Dynamic) { trace('[ParticleManager] startEmitter "$id": $e'); }
    }

    public static function burstEmitter(id:String, quantity:Int = 10):Void
    {
        var emitter = liveEmitter(id);
        if (emitter == null) return;
        emitNow(id, emitter.x, emitter.y, quantity);
    }

    public static function burstAt(id:String, x:Float, y:Float, quantity:Int = 10):Void
    {
        emitNow(id, x, y, quantity);
    }

    static function wake(emitter:FlxTypedEmitter<FlxParticle>):Void
    {
        if (!emitter.exists || !emitter.alive) emitter.revive();
        emitter.visible = true;
    }

    static function emitNow(id:String, x:Float, y:Float, quantity:Int):Void
    {
        var emitter = liveEmitter(id);
        if (emitter == null || quantity <= 0) return;

        var pool:Null<Int> = emitterPool.get(id);
        var q:Int = Math.round(quantity * PerformanceManager.getParticleScale());
        if (q < 1) q = 1;
        if (pool != null && q > pool) q = pool; // más que el pool = reciclar partículas recién emitidas

        var tick:Int = FlxG.game != null ? FlxG.game.ticks : 0;
        if (tick != _frameTick) { _frameTick = tick; _frameEmitted = 0; }
        var budget:Int = Math.round(maxEmitPerFrame * PerformanceManager.getParticleScale()) - _frameEmitted;
        if (budget <= 0) { droppedByBudgetTotal += q; return; }
        if (q > budget) { droppedByBudgetTotal += q - budget; q = budget; }

        try
        {
            wake(emitter);
            emitter.x = finite(x, emitter.x);
            emitter.y = finite(y, emitter.y);
            for (i in 0...q) emitter.emitParticle();
            _frameEmitted += q;
        }
        catch (e:Dynamic) { warnOnce('emit_' + id, '[ParticleManager] Error emitiendo en "$id": $e'); }
    }

    public static function stopEmitter(id:String):Void
    {
        var emitter = liveEmitter(id);
        if (emitter != null) emitter.emitting = false;
    }

    public static function moveEmitter(id:String, x:Float, y:Float):Void
    {
        var emitter = liveEmitter(id);
        if (emitter != null) { emitter.x = finite(x, emitter.x); emitter.y = finite(y, emitter.y); }
    }

    /** Área de emisión (0, 0 = punto). */
    public static function setEmitterSize(id:String, width:Float, height:Float):Void
    {
        var emitter = liveEmitter(id);
        if (emitter == null) return;
        emitter.width = Math.max(0, finite(width, 0));
        emitter.height = Math.max(0, finite(height, 0));
    }

    /** Gravedad / aceleración constante de cada partícula (px/s²). */
    public static function setEmitterGravity(id:String, accelX:Float, accelY:Float):Void
    {
        var emitter = liveEmitter(id);
        if (emitter == null) return;
        try { emitter.acceleration.set(finite(accelX, 0), finite(accelY, 0)); }
        catch (e:Dynamic) { trace('[ParticleManager] setEmitterGravity "$id": $e'); }
    }

    /** Frenado de cada partícula (px/s²). */
    public static function setEmitterDrag(id:String, dragX:Float, dragY:Float):Void
    {
        var emitter = liveEmitter(id);
        if (emitter == null) return;
        try { emitter.drag.set(Math.max(0, finite(dragX, 0)), Math.max(0, finite(dragY, 0))); }
        catch (e:Dynamic) { trace('[ParticleManager] setEmitterDrag "$id": $e'); }
    }

    /** Ángulo inicial al azar entre angleMin..angleMax y velocidad angular spinMin..spinMax (°/s). */
    public static function setEmitterRotation(id:String, spinMin:Float, spinMax:Float, angleMin:Float = 0, angleMax:Float = 0):Void
    {
        var emitter = liveEmitter(id);
        if (emitter == null) return;
        try
        {
            spinMin = finite(spinMin, 0); spinMax = finite(spinMax, spinMin);
            if (spinMin > spinMax) { var t = spinMin; spinMin = spinMax; spinMax = t; }
            angleMin = finite(angleMin, 0); angleMax = finite(angleMax, angleMin);
            if (angleMin > angleMax) { var t = angleMin; angleMin = angleMax; angleMax = t; }
            emitter.angularVelocity.set(spinMin, spinMax);
            emitter.angle.set(angleMin, angleMax);
        }
        catch (e:Dynamic) { trace('[ParticleManager] setEmitterRotation "$id": $e'); }
    }

    /**
     * Lanzamiento radial (modo CIRCLE de FlxEmitter): dirección al azar entre angleMin..angleMax (grados, 0 = derecha,
     * -90 = arriba) con rapidez speedMin..speedMax. Reemplaza las velocidades de configureParticleEmitter.
     */
    public static function setEmitterRadial(id:String, speedMin:Float, speedMax:Float, angleMin:Float = -180, angleMax:Float = 180):Void
    {
        var emitter = liveEmitter(id);
        if (emitter == null) return;
        try
        {
            speedMin = Math.max(0, finite(speedMin, 0)); speedMax = Math.max(speedMin, finite(speedMax, speedMin));
            angleMin = finite(angleMin, -180); angleMax = finite(angleMax, 180);
            if (angleMin > angleMax) { var t = angleMin; angleMin = angleMax; angleMax = t; }
            emitter.launchMode = FlxEmitterMode.CIRCLE;
            emitter.speed.set(speedMin, speedMax);
            emitter.launchAngle.set(angleMin, angleMax);
        }
        catch (e:Dynamic) { trace('[ParticleManager] setEmitterRadial "$id": $e'); }
    }

    public static function setEmitterBlend(id:String, blend:openfl.display.BlendMode):Void
    {
        var emitter = liveEmitter(id);
        if (emitter != null) emitter.blend = blend;
    }

    public static function setEmitterVisible(id:String, visible:Bool):Void
    {
        var emitter = liveEmitter(id);
        if (emitter != null) emitter.visible = visible;
    }

    public static function setEmitterScrollFactor(id:String, sx:Float, sy:Float):Void
    {
        var emitter = liveEmitter(id);
        if (emitter == null) return;
        sx = finite(sx, 1); sy = finite(sy, 1);
        for (p in emitter.members) if (p != null) p.scrollFactor.set(sx, sy);
    }

    public static function setEmitterGraphic(id:String, graphic:FlxGraphic):Bool
    {
        var emitter = liveEmitter(id);
        if (emitter == null || graphic == null || graphic.bitmap == null) return false;
        try
        {
            for (p in emitter.members) if (p != null) p.loadGraphic(graphic);
            return true;
        }
        catch (e:Dynamic) { trace('[ParticleManager] setEmitterGraphic "$id": $e'); return false; }
    }

    /** Partículas vivas del emisor (-1 si no existe). */
    public static function countAlive(id:String):Int
    {
        var emitter = liveEmitter(id);
        if (emitter == null) return -1;
        var n = 0;
        for (p in emitter.members) if (p != null && p.exists && p.alive) n++;
        return n;
    }

    public static function clearEmitter(id:String):Void
    {
        var emitter = liveEmitter(id);
        if (emitter == null) return;
        emitter.emitting = false;
        for (p in emitter.members) if (p != null && p.exists) p.kill();
    }

    public static function destroyEmitter(id:String):Void
    {
        if (id == null) return;
        var emitter = emitters.get(id);
        if (emitter == null) return;
        forget(id);
        try
        {
            if (PlayState.instance != null) PlayState.instance.remove(emitter, true);
            else if (FlxG.state != null) FlxG.state.remove(emitter, true);
        }
        catch (e:Dynamic) {}
        try { if (emitter.members != null) emitter.destroy(); } catch (e:Dynamic) {}
    }

    public static function setEmitterCamera(id:String, cameraName:String):Void
    {
        var emitter = liveEmitter(id);
        if (emitter == null || PlayState.instance == null || cameraName == null) return;
        var cam:FlxCamera = null;
        switch (cameraName.toLowerCase())
        {
            case "hud", "camhud":     cam = PlayState.instance.camHUD;
            case "game", "camgame":   cam = PlayState.instance.camGame;
            case "other", "camother": cam = PlayState.instance.camOther;
        }
        if (cam != null) emitter.cameras = [cam];
    }

    public static function hasEmitter(id:String):Bool return liveEmitter(id) != null;

    static function parseColor(hex:String, def:FlxColor):FlxColor
    {
        if (hex == null || hex.length == 0) return def;
        var c:Null<FlxColor> = FlxColor.fromString(hex);
        if (c == null && hex.charAt(0) != "#") c = FlxColor.fromString("#" + hex);
        return (c != null) ? c : def;
    }

    /** Gráfico blanco compartido por (forma, tamaño): el color lo pone el emisor como tinte. */
    static function shapeGraphic(shape:String, size:Int):FlxGraphic
    {
        var key = shape + "_" + size;
        var g = shapeGraphics.get(key);
        if (g != null && g.bitmap != null) return g;

        try
        {
            var tmp = new FlxSprite();
            switch (shape)
            {
                case "circle":
                    var r:Float = size / 2;
                    tmp.makeGraphic(size, size, FlxColor.TRANSPARENT, true, "chimera_particle_" + key);
                    FlxSpriteUtil.drawCircle(tmp, r, r, r, FlxColor.WHITE);

                case "star":
                    var c:Float = size / 2;
                    var outerR:Float = size / 2;
                    var innerR:Float = outerR * 0.44;
                    tmp.makeGraphic(size, size, FlxColor.TRANSPARENT, true, "chimera_particle_" + key);
                    var vertices:Array<FlxPoint> = [];
                    for (i in 0...10)
                    {
                        var angle = (Math.PI / 5) * i - Math.PI / 2;
                        var rr = (i % 2 == 0) ? outerR : innerR;
                        vertices.push(FlxPoint.get(c + Math.cos(angle) * rr, c + Math.sin(angle) * rr));
                    }
                    FlxSpriteUtil.drawPolygon(tmp, vertices, FlxColor.WHITE);
                    for (v in vertices) v.put();

                case "line":
                    var lw:Int = Std.int(size / 3);
                    if (lw < 1) lw = 1;
                    tmp.makeGraphic(lw, size, FlxColor.WHITE, true, "chimera_particle_" + key);

                default:
                    tmp.makeGraphic(size, size, FlxColor.WHITE, true, "chimera_particle_" + key);
            }
            g = tmp.graphic;
            if (g != null)
            {
                g.persist = true; // lo suelta clearAll()
                shapeGraphics.set(key, g);
            }
            tmp.destroy();
            return g;
        }
        catch (e:Dynamic)
        {
            trace('[ParticleManager] No se pudo crear el gráfico "$key": $e');
            return null;
        }
    }

    public static function clearAll():Void
    {
        // Copia de las claves: destroyEmitter quita del mapa mientras se recorre.
        var ids:Array<String> = [for (id in emitters.keys()) id];
        for (id in ids) destroyEmitter(id);
        emitters.clear();
        emitterPool.clear();
        totalParticles = 0;
        emitterCount = 0;
        for (g in shapeGraphics)
        {
            try
            {
                if (g != null && g.bitmap != null)
                {
                    // En uso todavía (sprite Lua que sobrevive a la limpieza): lo destruye flixel al quedar sin usuarios.
                    g.persist = false;
                    if (g.useCount <= 0) FlxG.bitmap.remove(g);
                }
            }
            catch (e:Dynamic) {}
        }
        shapeGraphics.clear();
        scriptStats.clear();
        interceptedTags.clear();
        interceptedLive = 0;
        for (layer in [microFront, microBack])
        {
            if (layer == null) continue;
            try
            {
                if (PlayState.instance != null && PlayState.instance.members != null) PlayState.instance.remove(layer, true);
                layer.destroy();
            }
            catch (e:Dynamic) {}
        }
        microFront = null;
        microBack = null;
        warnedScripts.clear();
        warnedOnce.clear();
        interceptedCountTotal = 0;
        texturesSavedTotal = 0;
        tweensSavedTotal = 0;
        timersSavedTotal = 0;
        droppedByBudgetTotal = 0;
        _frameTick = -1;
        _frameEmitted = 0;
    }
}
