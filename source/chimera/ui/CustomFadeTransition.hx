package chimera.ui;

import flixel.FlxG;
import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.util.FlxColor;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.util.FlxTimer;

class CustomFadeTransition
{
    // Cooldown real de input tras cada transición — evita que el
    // jugador presione algo por accidente justo cuando el nuevo estado
    // recién aparece (pedido explícito: 2 segundos de cooldown en todos
    // los menús tras la transición, excepto en gameplay/GameOver/Pause,
    // que ya tienen su propio control real de timing).
    public static var inputCooldownUntil:Float = 0;
    static inline var INPUT_COOLDOWN_SECONDS:Float = 2.0;

    /**
     * Confirma si ya pasó el cooldown real tras la última transición —
     * los menús deben consultar esto antes de procesar cualquier acción
     * de input real (selección, confirmar, cancelar, etc.).
     */
    public static function canAcceptInput():Bool
    {
        return Date.now().getTime() / 1000 >= inputCooldownUntil;
    }

    static function armInputCooldown():Void
    {
        inputCooldownUntil = (Date.now().getTime() / 1000) + INPUT_COOLDOWN_SECONDS;
    }

    public static function fadeOut(callback:Void->Void, duration:Float = 0.8, color:FlxColor = 0xFF33205D, ease:EaseFunction = null):Void
    {
        var fade = createFadeSprite(color);
        fade.alpha = 1;
        addToState(fade);
        var options:Dynamic = { onComplete: function(_) { if (callback != null) callback(); } };
        if (ease != null) options.ease = ease;
        FlxTween.tween(fade, {alpha: 0}, duration, options);
    }

    public static function fadeIn(duration:Float = 0.8, color:FlxColor = 0xFF33205D, ease:EaseFunction = null, onComplete:Void->Void = null):Void
    {
        var fade = createFadeSprite(color);
        fade.alpha = 0;
        addToState(fade);
        var options:Dynamic = { onComplete: function(_) { if (onComplete != null) onComplete(); fade.destroy(); } };
        if (ease != null) options.ease = ease;
        FlxTween.tween(fade, {alpha: 1}, duration, options);
    }

    /**
     * Transición estándar real del motor: 1 segundo cerrando (línea
     * cubriendo la pantalla vieja) + 2 segundos abriendo (línea
     * revelando la pantalla nueva) = 3 segundos totales reales sin ver
     * el cambio de estado, según especificación exacta pedida. Arma
     * automáticamente el cooldown de input de 2s apenas la transición
     * empieza a abrirse (el nuevo estado ya es visible en ese punto).
     */
    public static function fadeOutIn(outDur:Float = 1.0, inDur:Float = 2.0, color:FlxColor = 0xFF33205D, midCallback:Void->Void = null, ease:EaseFunction = null):Void
    {
        closeCurtain(outDur, color, function() {
            if (midCallback != null) midCallback();
            armInputCooldown();
            openCurtain(inDur, color);
        });
    }

    /**
     * Cámara real exclusiva de la transición — se crea y se agrega
     * SIEMPRE al FINAL de la lista real de cámaras de Flixel (que se
     * dibujan en orden de inserción: la última queda visualmente
     * "arriba" de todas las demás). Bug real confirmado por el usuario:
     * sin esto, la transición usaba la cámara default compartida con el
     * resto del estado, y si el nuevo estado real (ej. ResultsState)
     * agregaba sus propios elementos DESPUÉS en su create(), esos
     * elementos quedaban dibujados por encima, tapando la transición en
     * vez de que se viera por encima de todo como corresponde.
     */
    static function getTopCamera():FlxCamera
    {
        var cam = new FlxCamera(0, 0, Std.int(FlxG.width), Std.int(FlxG.height));
        cam.bgColor.alpha = 0;
        FlxG.cameras.add(cam, false);
        return cam;
    }

    static function removeTopCamera(cam:FlxCamera):Void
    {
        FlxG.cameras.remove(cam);
    }

    public static function closeCurtain(duration:Float, color:FlxColor, callback:Void->Void):Void
    {
        var cam = getTopCamera();
        var transition = new TransitionEffect(color, "close");
        transition.cameras = [cam];
        if (FlxG.state != null) FlxG.state.add(transition);
        transition.animate("close", duration, function() {
            if (callback != null) callback();
            // La cámara se destruye recién cuando termina TODO el ciclo
            // real (close + open), no acá — ver openCurtain, que reusa la
            // misma transición/cámara para la apertura real en el nuevo
            // estado, evitando un parpadeo real de "un frame sin cámara
            // top" entre el cierre y la apertura.
        });
        // Se guarda la cámara real en un campo estático para que
        // openCurtain (llamada después, ya en el nuevo estado real —
        // FlxG.switchState real corre en el medio, dentro del
        // midCallback de fadeOutIn) la reutilice en vez de crear una
        // segunda cámara innecesaria, evitando un parpadeo real de "un
        // frame sin cámara top" entre el cierre y la apertura.
        _pendingTopCamera = cam;
    }

    static var _pendingTopCamera:FlxCamera = null;

    public static function openCurtain(duration:Float, color:FlxColor):Void
    {
        var cam = (_pendingTopCamera != null) ? _pendingTopCamera : getTopCamera();
        _pendingTopCamera = null;
        var transition = new TransitionEffect(color, "open");
        transition.cameras = [cam];
        if (FlxG.state != null) FlxG.state.add(transition);
        transition.animate("open", duration, function() {
            transition.destroy();
            removeTopCamera(cam);
        });
    }

    private static function createFadeSprite(color:FlxColor):FlxSprite
    {
        var spr = new FlxSprite();
        spr.makeGraphic(Std.int(FlxG.width), Std.int(FlxG.height), color);
        spr.scrollFactor.set();
        return spr;
    }

    private static function addToState(spr:FlxSprite):Void
    {
        if (FlxG.state != null) FlxG.state.add(spr);
    }
}

/**
 * Transición combinada real con 5 mecánicas pedidas explícitamente:
 *   - SLIDE: la barra entra deslizándose desde el borde izquierdo.
 *   - SCALE: crece de una línea fina a una barra REAL DE 2000px de ancho
 *     (pedido explícito: momentáneo, sin costo real de FPS perceptible,
 *     ya que sigue siendo solo 2 rectángulos sólidos con tween real).
 *   - FADE: la opacidad varía durante el recorrido.
 *   - CUT: el cambio real de estado ocurre en el instante exacto de
 *     cobertura total.
 *   - MORPH: el color interpola realmente entre 2 tonos durante el
 *     recorrido.
 * Diseño real de 2 capas para verse más elegante que un bloque plano:
 * la barra principal sólida + un borde de brillo real (glow, blend
 * ADD) en el filo de contacto, dando sensación de "energía" real en el
 * borde en vez de un simple rectángulo sin vida.
 */
class TransitionEffect extends FlxSpriteGroup
{
    private var line:FlxSprite;
    private var glowEdge:FlxSprite;
    private var transitionColor:FlxColor;
    private var morphColor:FlxColor;
    private var w:Int;
    private var h:Int;
    // Ancho real pedido explícitamente: 2000px — momentáneo (dura lo
    // mismo que la transición real, no queda en pantalla) y sin costo
    // real de rendimiento perceptible, ya que sigue siendo solo 2
    // rectángulos sólidos escalados con tween, no una textura pesada.
    private var lineWidth:Int = 2000;
    #if (!flash && sys)
    private var dissolveShader:DissolveTransitionShader;
    #end

    public function new(color:FlxColor, mode:String)
    {
        super();
        this.transitionColor = color;
        this.morphColor = FlxColor.interpolate(color, FlxColor.WHITE, 0.35);
        w = Std.int(FlxG.width);
        h = Std.int(FlxG.height);
        buildScene(mode);
    }

    private function buildScene(mode:String):Void
    {
        line = new FlxSprite(0, 0);
        line.makeGraphic(lineWidth, h, transitionColor);
        line.antialiasing = false;

        // CRÍTICO: shader real de "desvanecimiento en partes tipo
        // malla" — pedido explícito del usuario ("mejorar la
        // transición... un shader que desvanezca en partes, para dar
        // una estética más bonita, tipo mallas o similares"). Se aplica
        // sobre la barra principal: en vez de un fade lineal uniforme
        // (toda la pantalla igual de transparente a la vez), distintas
        // celdas reales de la malla se disuelven en momentos ligeramente
        // distintos, con un borde brillante real marcando el filo de
        // disolución.
        // DIAGNÓSTICO REAL TEMPORAL — pedido explícito del usuario
        // ("probemos sin el shader primero") para aislar con certeza si
        // este shader es la causa real de "solo se ven 2 líneas, no
        // toda la pantalla". Comentado temporalmente — line queda como
        // rectángulo sólido de color plano, sin ningún efecto de
        // disolución. Si esto resuelve el bug visual, confirma con
        // certeza que el shader era la causa exacta (candidato real
        // más fuerte: openfl_TextureCoordv relativo al sprite en
        // movimiento, mismo tipo de bug ya confirmado antes con
        // mirrorRepeat/BloodBGEffect de Rivalry).
        // #if (!flash && sys)
        // dissolveShader = new DissolveTransitionShader();
        // line.shader = dissolveShader;
        // #end

        add(line);

        // Borde de brillo real: una franja fina y luminosa (blend ADD)
        // que acompaña el filo de avance de la barra, dando sensación
        // real de "energía" en vez de un bloque plano estático.
        glowEdge = new FlxSprite(0, 0);
        glowEdge.makeGraphic(18, h, FlxColor.WHITE);
        glowEdge.blend = ADD;
        glowEdge.alpha = 0.5;
        add(glowEdge);

        if (mode == "close")
        {
            line.x = -lineWidth;
            // CRÍTICO: bug real confirmado — antes arrancaba con
            // alpha=0.4 (semi-transparente), dejando ver el estado
            // anterior "a través" de la cortina durante gran parte del
            // cierre. La cortina de transición SIEMPRE debe ser opaca
            // real desde el momento en que empieza a avanzar — el efecto
            // visual de "revelado" ya lo da el propio shader de dissolve
            // (aplicado en el momento correcto, ver más abajo), no hace
            // falta sumarle transparencia real de alpha encima.
            line.alpha = 1;
            glowEdge.x = line.x + lineWidth - 9;
        }
        else
        {
            line.x = 0;
            line.alpha = 1;
            line.color = morphColor;
            glowEdge.x = line.x + lineWidth - 9;
        }
    }

    public function animate(mode:String, duration:Float, callback:Void->Void):Void
    {
        if (mode == "close")
        {
            // SLIDE real: entra desde -lineWidth hasta x=0 — con un
            // ancho de 2000px real, un solo slide (sin necesitar scale
            // por separado) ya cubre de sobra toda la pantalla real,
            // simplificando el cálculo respecto a la versión anterior de
            // línea fina + scale.
            FlxTween.tween(line, {x: 0}, duration, {
                ease: FlxEase.expoOut,
                onUpdate: function(_) {
                    glowEdge.x = line.x + lineWidth - 9;
                    #if (!flash && sys)
                    // CRÍTICO: bug real corregido — antes el progreso
                    // arrancaba en 0.7 (parcialmente disuelto, con
                    // huecos reales visibles en la malla) justo cuando
                    // la cortina más necesitaba cubrir la pantalla.
                    // Ahora arranca SÓLIDO (0.0, sin ningún hueco real)
                    // y se mantiene así durante todo el avance — la
                    // cobertura real nunca se compromete.
                    if (dissolveShader != null) dissolveShader.setProgress(0.0);
                    #end
                },
                onComplete: function(_)
                {
                    // CUT real: en este instante la barra de 2000px ya
                    // cubrió 100% la pantalla real — momento correcto
                    // para el cambio de estado real, sin que se note.
                    if (callback != null) callback();
                }
            });

            FlxTween.tween(glowEdge, {alpha: 0.9}, duration * 0.5, {ease: FlxEase.quadOut});

            var morphProxy = {t: 0.0};
            FlxTween.tween(morphProxy, {t: 1.0}, duration, {
                onUpdate: function(_) { line.color = FlxColor.interpolate(transitionColor, morphColor, morphProxy.t); }
            });
        }
        else
        {
            FlxTween.tween(line, {x: -lineWidth}, duration, {
                ease: FlxEase.expoIn,
                onUpdate: function(_) {
                    glowEdge.x = line.x + lineWidth - 9;
                    #if (!flash && sys)
                    // Progreso real durante la apertura: arranca sólido
                    // (0.0) y se disuelve progresivamente en partes hasta
                    // 0.9 (casi invisible) mientras la línea sale de
                    // pantalla — la malla se "deshace" revelando el
                    // nuevo estado real de forma orgánica.
                    var t = 1 - ((line.x + lineWidth) / lineWidth);
                    if (dissolveShader != null) dissolveShader.setProgress(t * 0.9);
                    #end
                },
                onComplete: function(_) { if (callback != null) callback(); }
            });
            FlxTween.tween(line, {alpha: 0}, duration * 0.5, {startDelay: duration * 0.5});
            FlxTween.tween(glowEdge, {alpha: 0}, duration * 0.4);

            var morphProxy = {t: 0.0};
            FlxTween.tween(morphProxy, {t: 1.0}, duration, {
                onUpdate: function(_) { line.color = FlxColor.interpolate(morphColor, transitionColor, morphProxy.t); }
            });
        }
    }
}
