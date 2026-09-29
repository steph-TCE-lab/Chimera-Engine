package chimera.backend;

import flixel.FlxG;
import flixel.FlxCamera;
import flixel.effects.particles.FlxEmitter;
import flixel.effects.particles.FlxParticle;
import flixel.util.FlxColor;
import flixel.util.FlxSpriteUtil;
import flixel.math.FlxPoint;
import chimera.states.PlayState;

/**
 * Sistema real genérico de partículas — pedido explícito, documentado
 * como pendiente en sesiones anteriores ("Sistema de partículas
 * genérico (emisor)"). Confirmado con evidencia real (NY-Nigth.lua)
 * que mods reales ya implementan su propio sistema de partículas a
 * mano (arrays de sprites Lua gestionados manualmente) por falta de
 * una API nativa — esto da una alternativa real más simple y
 * performante (usa FlxTypedEmitter/FlxParticle nativo de Flixel, mismo
 * patrón real ya confirmado funcional en ModsMenuState).
 *
 * Cada emisor real se identifica por un ID de string (elegido por el
 * script que lo crea), permitiendo múltiples efectos independientes
 * activos a la vez (ej. "confetti" + "smoke" + "sparks" simultáneos),
 * cada uno con sus propios parámetros reales de color/velocidad/vida.
 */
class ParticleManager
{
    static var emitters:Map<String, FlxTypedEmitter<FlxParticle>> = new Map();

    /**
     * Crea (o recrea, si ya existía con ese ID real) un emisor de
     * partículas real en la posición dada. No empieza a emitir
     * automáticamente — llamar start()/burst() para eso.
     *
     * @param shape Forma real de cada partícula — pedido explícito
     *              ("variaciones de partículas, usables desde
     *              scripts"). Valores reales soportados: "square"
     *              (default, comportamiento anterior), "circle" (mismo
     *              patrón real confirmado en el ícono de "Acerca de"),
     *              "star" (estrella de 5 puntas real, dibujada con
     *              drawPolygon), "line" (rectángulo alargado real, útil
     *              para chispas/rayos). Cualquier valor no reconocido
     *              cae a "square" real por seguridad.
     */
    public static function createEmitter(id:String, x:Float, y:Float, width:Float = 0, height:Float = 0, poolSize:Int = 30, shape:String = "square"):Void
    {
        if (emitters.exists(id)) destroyEmitter(id);

        var emitter = new FlxTypedEmitter<FlxParticle>(x, y);
        if (width > 0) emitter.width = width;
        if (height > 0) emitter.height = height;

        for (i in 0...poolSize)
        {
            var p = new FlxParticle();
            drawParticleShape(p, shape);
            emitter.add(p);
        }

        emitters.set(id, emitter);
        if (PlayState.instance != null) PlayState.instance.add(emitter);
        else if (FlxG.state != null) FlxG.state.add(emitter);
    }

    /**
     * Configura el rango real de color/tamaño/velocidad/vida de un
     * emisor ya creado — llamar después de createEmitter(), antes de
     * start()/burst(). Valores por default reales sensatos si no se
     * llama (partículas blancas chicas subiendo suavemente).
     */
    public static function configureEmitter(id:String, colorStartHex:String, colorEndHex:String,
        velXMin:Float, velYMin:Float, velXMax:Float, velYMax:Float,
        lifespanMin:Float, lifespanMax:Float, alphaStart:Float = 1, alphaEnd:Float = 0,
        scaleStart:Float = 1, scaleEnd:Float = 1):Void
    {
        var emitter = emitters.get(id);
        if (emitter == null) return;

        try
        {
            var colorStart = FlxColor.fromString(colorStartHex);
            var colorEnd = FlxColor.fromString(colorEndHex);
            emitter.color.set(colorStart, colorEnd);
            emitter.velocity.set(velXMin, velYMin, velXMax, velYMax);
            emitter.lifespan.set(lifespanMin, lifespanMax);
            emitter.alpha.set(alphaStart, alphaStart, alphaEnd, alphaEnd);
            emitter.scale.set(scaleStart, scaleStart, scaleEnd, scaleEnd, scaleStart, scaleStart, scaleEnd, scaleEnd);
        }
        catch (e:Dynamic) { trace('[ParticleManager] Error configurando emisor real "$id": $e'); }
    }

    /** Emisión continua real — Explode=false, una partícula cada Frequency segundos reales. */
    public static function startEmitter(id:String, frequency:Float = 0.1):Void
    {
        var emitter = emitters.get(id);
        if (emitter != null) emitter.start(false, frequency, 0);
    }

    /** Ráfaga real única — Quantity partículas de una sola vez (Explode=true). */
    public static function burstEmitter(id:String, quantity:Int = 10):Void
    {
        var emitter = emitters.get(id);
        if (emitter != null) emitter.start(true, 0, quantity);
    }

    /** Detiene la emisión real de nuevas partículas — las ya activas siguen su ciclo de vida normal. */
    public static function stopEmitter(id:String):Void
    {
        var emitter = emitters.get(id);
        if (emitter != null) emitter.emitting = false;
    }

    public static function moveEmitter(id:String, x:Float, y:Float):Void
    {
        var emitter = emitters.get(id);
        if (emitter != null) { emitter.x = x; emitter.y = y; }
    }

    /** Destruye por completo un emisor real y libera sus partículas — llamar al terminar de usar un efecto para no acumular memoria real. */
    public static function destroyEmitter(id:String):Void
    {
        var emitter = emitters.get(id);
        if (emitter == null) return;
        try { emitter.destroy(); } catch (e:Dynamic) {}
        emitters.remove(id);
    }

    public static function hasEmitter(id:String):Bool return emitters.exists(id);

    /**
     * Dibuja la forma real correspondiente sobre una partícula recién
     * creada — ver documentación real completa en createEmitter().
     */
    static function drawParticleShape(p:FlxParticle, shape:String):Void
    {
        switch (shape)
        {
            case "circle":
                // Mismo patrón real confirmado y funcional que el ícono
                // de "Acerca de" (TitleState): fondo transparente con
                // Unique=true, drawCircle encima.
                p.makeGraphic(6, 6, FlxColor.TRANSPARENT, true);
                FlxSpriteUtil.drawCircle(p, 3, 3, 3, FlxColor.WHITE);

            case "star":
                // Estrella real de 5 puntas — vértices calculados
                // matemáticamente (radio externo/interno alternados
                // cada 36°), dibujada con drawPolygon real.
                p.makeGraphic(10, 10, FlxColor.TRANSPARENT, true);
                var cx = 5.0, cy = 5.0;
                var outerR = 5.0, innerR = 2.2;
                var vertices:Array<FlxPoint> = [];
                for (i in 0...10)
                {
                    var angle = (Math.PI / 5) * i - Math.PI / 2;
                    var r = (i % 2 == 0) ? outerR : innerR;
                    vertices.push(FlxPoint.get(cx + Math.cos(angle) * r, cy + Math.sin(angle) * r));
                }
                FlxSpriteUtil.drawPolygon(p, vertices, FlxColor.WHITE);

            case "line":
                // Partícula real alargada — útil para efectos de
                // chispa/rayo real (más larga en un eje que en el
                // otro), en vez de un punto uniforme.
                p.makeGraphic(2, 8, FlxColor.WHITE);

            case "square" | _:
                // Default real — mismo comportamiento que antes de
                // agregar variaciones (cuadrado simple de 4x4).
                p.makeGraphic(4, 4, FlxColor.WHITE);
        }
    }

    /** Destruye TODOS los emisores reales activos — llamado al terminar una canción/salir de PlayState, evita que emisores de un mod queden "fugados" entre canciones. */
    public static function clearAll():Void
    {
        for (id in emitters.keys()) destroyEmitter(id);
    }
}
