package chimera.ui;

import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.math.FlxMath;
import flixel.util.FlxColor;

/**
 * Visualizador de audio de Freeplay e Historia: resorte por barra, envolvente del espectro suavizada entre barras vecinas
 * y 7 estilos (espejo / cascada / ola y sus mezclas). El estilo cambia solo cuando se llama nextStyle() (empieza o termina
 * una preview), nunca por tiempo. Sin audio respira con una onda suave.
 */
class AudioVisualizer extends FlxTypedGroup<FlxSprite>
{
    public var baseY:Float;

    static inline var STYLE_COOLDOWN:Float = 0.9;
    static inline var SPARKS:Int = 32;

    var x0:Float;
    var n:Int;
    var maxH:Float;
    var barW:Float;
    var step:Float;
    var fromTop:Bool;

    var bars:Array<FlxSprite> = [];
    var glows:Array<FlxSprite> = [];
    var capTop:Array<FlxSprite> = [];
    var capBot:Array<FlxSprite> = [];
    var h:Array<Float> = [];
    var vel:Array<Float> = [];
    var env:Array<Float> = [];
    var tgt:Array<Float> = [];
    var peak:Array<Float> = [];
    var peakHold:Array<Float> = [];
    var stiffVar:Array<Float> = [];
    var distances:Array<Float> = [];
    var spectrumPositions:Array<Float> = [];
    var riseDamping:Array<Float> = [];
    var fallDamping:Array<Float> = [];

    var sp:Array<FlxSprite> = [];
    var spVx:Array<Float> = [];
    var spVy:Array<Float> = [];
    var spLife:Array<Float> = [];
    var spMax:Array<Float> = [];

    var rippleAge:Array<Float> = [];
    var rippleStr:Array<Float> = [];
    var lastKick:Float = 0;

    // estilos: up = fracción de la barra sobre la línea central, lift = subida de la línea (en maxH), wave = ola vertical
    var styles:Array<Array<Float>>;
    var styleIdx:Int = 0;
    var styleCool:Float = 0;
    var curUp:Float;
    var curLift:Float;
    var curWave:Float;
    var t:Float = 0;

    public function new(x:Float, width:Float, baseY:Float, count:Int, maxH:Float, barW:Float, fromTop:Bool)
    {
        super();
        this.x0 = x;
        this.baseY = baseY;
        this.n = count < 1 ? 1 : count;
        this.maxH = maxH;
        this.barW = barW;
        this.fromTop = fromTop;
        step = (n > 1) ? (width - barW) / (n - 1) : 0;
        styles = fromTop
            ? [[0.5, 0, 0], [0.0, 0.5, 0], [0.5, 0, 1], [0.0, 0.25, 1], [0.25, 0.1, 0.6], [0.5, 0.35, 0], [0.0, 0.4, 0.5]]
            : [[1.0, 0, 0], [0.5, 0.5, 0], [1.0, 0, 1], [1.0, 0, 0.5], [0.75, 0.2, 0], [0.5, 0.25, 1], [1.0, 0.3, 1]];
        curUp = styles[0][0];
        curLift = styles[0][1];
        curWave = styles[0][2];

        for (i in 0...n)
        {
            var g = mk(UITheme.ACCENT_GLOW);
            g.blend = ADD;
            glows.push(g);
        }
        for (i in 0...n)
        {
            bars.push(mk(UITheme.ACCENT_DEEP));
            capTop.push(mk(FlxColor.WHITE));
            capBot.push(mk(FlxColor.WHITE));
            h.push(0); vel.push(0); env.push(0); tgt.push(0); peak.push(0); peakHold.push(0);
            var s = Math.sin(i * 12.9898) * 43758.5453;
            var stiffness = 0.85 + (s - Math.floor(s)) * 0.3;
            stiffVar.push(stiffness);
            var half = (n - 1) / 2;
            var distance = Math.abs(i - half) / Math.max(1, half);
            distances.push(distance);
            spectrumPositions.push(Math.pow(distance, 0.85));
            riseDamping.push(2 * Math.sqrt(520 * stiffness) * 0.62);
            fallDamping.push(2 * Math.sqrt(180 * stiffness) * 0.62);
            capTop[i].scale.set(barW, 2);
            capBot[i].scale.set(barW, 2);
        }
        for (i in 0...SPARKS)
        {
            var s = mk(FlxColor.WHITE);
            s.blend = ADD;
            s.alpha = 0;
            sp.push(s); spVx.push(0); spVy.push(0); spLife.push(0); spMax.push(1);
        }
    }

    function mk(c:FlxColor):FlxSprite
    {
        var s = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
        // tick() owns all movement; skip unused FlxSprite animation and physics updates.
        s.active = false;
        s.origin.set(0, 0);
        s.scrollFactor.set();
        s.color = c;
        s.alpha = 0;
        add(s);
        return s;
    }

    /** Pasa a otro estilo (al azar, distinto del actual). Ignora llamadas seguidas: stop + play de una preview cuentan una vez. */
    public function nextStyle():Void
    {
        if (styleCool > 0 || styles.length < 2) return;
        var next = styleIdx;
        while (next == styleIdx) next = Std.random(styles.length);
        styleIdx = next;
        styleCool = STYLE_COOLDOWN;
    }

    public function soften():Void
    {
        for (i in 0...n) { h[i] *= 0.5; env[i] *= 0.3; vel[i] = 0; }
    }

    /** spectrum = null -> sin audio (respira). kick = intensidad del golpe de graves 0..1. */
    public function tick(elapsed:Float, spectrum:Array<Float>, kick:Float):Void
    {
        var dt = Math.min(elapsed, 1 / 30);
        t += dt;
        kick = FlxMath.bound(kick, 0, 1);
        var hasAudio = spectrum != null && spectrum.length > 0;

        if (styleCool > 0) styleCool -= dt;
        var st = styles[styleIdx];
        var sk = 1 - Math.exp(-dt * 2.5);
        curUp += (st[0] - curUp) * sk;
        curLift += (st[1] - curLift) * sk;
        curWave += (st[2] - curWave) * sk;

        if (hasAudio && kick > 0.5 && kick > lastKick + 0.25) { rippleAge.push(0); rippleStr.push(kick); }
        lastKick = kick;
        var r = rippleAge.length - 1;
        while (r >= 0)
        {
            rippleAge[r] += dt;
            if (rippleAge[r] > 1.3) { rippleAge.splice(r, 1); rippleStr.splice(r, 1); }
            r--;
        }

        var energy = 0.0;
        if (hasAudio)
        {
            for (k in 0...spectrum.length) energy += FlxMath.bound(spectrum[k], 0, 1);
            energy /= spectrum.length;
        }

        var half = (n - 1) / 2;
        var up = 1 - Math.exp(-dt * 30), down = 1 - Math.exp(-dt * 6);
        for (i in 0...n)
        {
            var raw:Float;
            if (hasAudio)
            {
                var idx = Std.int(FlxMath.bound(spectrumPositions[i] * (spectrum.length - 1), 0, spectrum.length - 1));
                raw = FlxMath.bound(spectrum[idx], 0, 1) * maxH;
            }
            else
                raw = ((Math.sin(t * 1.6 + i * 0.16) + 1) * 0.03 + (Math.sin(t * 0.7 + i * 0.05) + 1) * 0.02) * maxH;
            env[i] += (raw - env[i]) * (raw > env[i] ? up : down);
        }

        for (i in 0...n)
        {
            var a = env[i > 1 ? i - 2 : 0], b = env[i > 0 ? i - 1 : 0], c = env[i];
            var d = env[i < n - 1 ? i + 1 : n - 1], e = env[i < n - 2 ? i + 2 : n - 1];
            var target = a * 0.1 + b * 0.2 + c * 0.4 + d * 0.2 + e * 0.1;
            var dist = distances[i];
            if (hasAudio)
            {
                target += energy * maxH * 0.1 * (0.5 + 0.5 * Math.sin(i * 0.22 - t * 3.2));
                target *= 1 + kick * 0.25 * (1 - dist);
                for (k in 0...rippleAge.length)
                {
                    var front = rippleAge[k] * 1.6;
                    var dd = dist - front;
                    target += maxH * 0.35 * rippleStr[k] * Math.exp(-dd * dd / 0.012) * Math.exp(-rippleAge[k] * 2.2);
                }
            }
            tgt[i] = target;

            var kS = (target > h[i] ? 520 : 180) * stiffVar[i];
            var damp = target > h[i] ? riseDamping[i] : fallDamping[i];
            var prev = h[i];
            vel[i] += ((target - h[i]) * kS - vel[i] * damp) * dt;
            h[i] = FlxMath.bound(h[i] + vel[i] * dt, 0, maxH * 1.15);

            if (hasAudio && prev < maxH * 0.8 && h[i] >= maxH * 0.8) spawnSpark(i, 2);

            if (h[i] >= peak[i]) { peak[i] = h[i]; peakHold[i] = 0.12; }
            else
            {
                peakHold[i] -= dt;
                if (peakHold[i] < 0) peak[i] = Math.max(h[i], peak[i] - (18 - peakHold[i] * 140) * dt);
            }
        }
        if (hasAudio && kick > 0.5 && rippleAge.length > 0 && rippleAge[rippleAge.length - 1] == dt)
            for (k in 0...5) spawnSpark(Std.int(half + (Math.random() - 0.5) * n * 0.3), 1);

        layout(kick);
        updateSparks(dt);
    }

    function layout(kick:Float):Void
    {
        var half = (n - 1) / 2;
        var center = baseY - curLift * maxH * (fromTop ? -1 : 1);
        for (i in 0...n)
        {
            var hh = Math.max(2, h[i]);
            var dist = distances[i];
            var intensity = Math.min(1, h[i] / maxH);
            var wave = curWave * Math.sin(i * 0.12 + t * 1.8) * maxH * 0.18 * (0.3 + intensity);
            if (!fromTop) wave = -Math.abs(wave);
            var cy = center + wave;
            var top = cy - hh * curUp;
            var x = x0 + i * step;

            var b = bars[i];
            b.x = x; b.y = top;
            b.scale.set(barW, hh);
            var flow = 0.5 + 0.5 * Math.sin(i * 0.09 - t * 1.3);
            var col = intensity < 0.55
                ? FlxColor.interpolate(UITheme.ACCENT_DEEP, UITheme.ACCENT, intensity / 0.55)
                : FlxColor.interpolate(UITheme.ACCENT, FlxColor.WHITE, (intensity - 0.55) / 0.45);
            b.color = FlxColor.interpolate(col, UITheme.ACCENT_GLOW, flow * 0.35 * (1 - intensity * 0.5));
            b.alpha = 0.5 + 0.5 * intensity;

            var g = glows[i];
            var gh = hh * 1.35 + 4;
            g.x = x - 1; g.y = cy - gh * curUp;
            g.scale.set(barW + 2, gh);
            g.alpha = Math.min(0.6, 0.05 + intensity * 0.3 + kick * 0.15 * (1 - dist) + flow * 0.05);

            var ph = Math.max(2, peak[i]);
            var ca = peak[i] < 3 ? 0 : Math.min(0.9, 0.25 + intensity * 0.5 + peak[i] / (maxH * 2));
            var ct = capTop[i], cb = capBot[i];
            ct.x = cb.x = x;
            ct.y = cy - ph * curUp - 4;
            cb.y = cy + ph * (1 - curUp) + 2;
            ct.alpha = ca * Math.min(1, curUp * 4);
            cb.alpha = ca * 0.55 * Math.min(1, (1 - curUp) * 4);
        }
    }

    function spawnSpark(i:Int, count:Int):Void
    {
        if (i < 0 || i >= n) return;
        for (_ in 0...count)
        {
            for (k in 0...SPARKS)
            {
                if (spLife[k] > 0) continue;
                var dir = (curUp >= 0.5) ? -1 : 1;
                var s = sp[k];
                var sz = 2 + Math.random() * 1.5;
                s.scale.set(sz, sz);
                s.x = x0 + i * step + barW / 2 - sz / 2;
                var center = baseY - curLift * maxH * (fromTop ? -1 : 1);
                s.y = center + (dir < 0 ? -h[i] * curUp : h[i] * (1 - curUp));
                s.color = Math.random() < 0.5 ? FlxColor.WHITE : UITheme.ACCENT_GLOW;
                spVx[k] = (Math.random() - 0.5) * 60;
                spVy[k] = dir * (60 + Math.random() * 80);
                spMax[k] = spLife[k] = 0.5 + Math.random() * 0.4;
                break;
            }
        }
    }

    function updateSparks(dt:Float):Void
    {
        var decay = Math.exp(-dt * 2);
        for (k in 0...SPARKS)
        {
            if (spLife[k] <= 0) continue;
            spLife[k] -= dt;
            var s = sp[k];
            s.x += spVx[k] * dt;
            s.y += spVy[k] * dt;
            spVy[k] *= decay;
            s.alpha = spLife[k] > 0 ? (spLife[k] / spMax[k]) * 0.9 : 0;
        }
    }
}
