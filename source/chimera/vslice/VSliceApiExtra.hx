package chimera.vslice;

import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.addons.display.FlxRuntimeShader;
import flixel.math.FlxPoint;
import flixel.sound.FlxSound;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import chimera.states.PlayState;

class VSFunkinSound
{
    public static function playOnce(snd:Dynamic, volume:Float = 1.0, ?onComplete:Void->Void, ?onLoad:Void->Void):FlxSound
    {
        if (snd == null) return null;
        try
        {
            var s = FlxG.sound.play(snd, volume, false, null, true, onComplete);
            if (onLoad != null) onLoad();
            return s;
        }
        catch (e:Dynamic) { trace('[VSlice] FunkinSound.playOnce: $e'); return null; }
    }

    public static function load(snd:Dynamic, volume:Float = 1.0, looped:Bool = false, autoDestroy:Bool = false, autoPlay:Bool = false,
            ?persist:Bool = false, ?onComplete:Void->Void, ?onLoad:Void->Void):FlxSound
    {
        if (snd == null) return null;
        try
        {
            var s = FlxG.sound.load(snd, volume, looped, null, autoDestroy, autoPlay, null, onComplete);
            if (s != null) s.persist = persist == true;
            if (onLoad != null) onLoad();
            return s;
        }
        catch (e:Dynamic) { trace('[VSlice] FunkinSound.load: $e'); return null; }
    }
}

class VSHapticUtil
{
    public static var hapticsAvailable:Bool = false;
    public static function vibrate(?a:Dynamic, ?b:Dynamic, ?c:Dynamic, ?d:Dynamic):Void {}
    public static function vibrateByPreset(?a:Dynamic):Void {}
    public static function increasingVibrate(?a:Dynamic, ?b:Dynamic, ?c:Dynamic, ?d:Dynamic):Void {}
}

class VSFunkinMemory
{
    public static function cacheSound(?key:Dynamic):Void {}
    public static function cacheTexture(?key:Dynamic):Void {}
    public static function purgeCache(?a:Dynamic):Void {}
    public static function cacheNoteStyle(?style:Dynamic):Void {}
}

/** NoteStyle mínimo: id + textura de notas (assets.note.assetPath de data/notestyles/<id>.json). */
class VSNoteStyle
{
    public var id:String;
    public var texture:String;
    public var holdTexture:String = null;
    public var splashTexture:String = null;
    public function new(id:String, texture:String) { this.id = id; this.texture = texture; }
    public function getNoteAssetPath(?raw:Bool):String return texture;
    public function applyStrumlineOffsets(?strum:Dynamic):Void {}
    public function getHoldNoteOffsets():Array<Float> return [0, 0];
    public function getStrumlineOffsets():Array<Float> return [0, 0];
}

class VSNoteStyleRegistry
{
    static var _instance:VSNoteStyleRegistry;
    public static var instance(get, never):VSNoteStyleRegistry;
    static function get_instance():VSNoteStyleRegistry { if (_instance == null) _instance = new VSNoteStyleRegistry(); return _instance; }
    public function new() {}

    public function fetchEntry(id:String):VSNoteStyle
    {
        if (id == null) return null;
        var root = chimera.backend.Mods.getModsFolder() + chimera.backend.ModContext.activeModDir + "/";
        var tex:String = null;
        try { tex = chimera.backend.Song.vsliceNoteStyleTexture(root, id); } catch (e:Dynamic) {}
        if (tex == null) return null;
        var st = new VSNoteStyle(id, tex);
        try { st.holdTexture = chimera.backend.Song.vsliceNoteStyleHold(root, id); } catch (e:Dynamic) {}
        try { st.splashTexture = chimera.backend.Song.vsliceNoteStyleSplash(root, id); } catch (e:Dynamic) {}
        return st;
    }
    public function hasEntry(id:String):Bool return fetchEntry(id) != null;
    public function fetchDefault():VSNoteStyle return new VSNoteStyle("funkin", "NOTE_assets");
}

class VSFlxTweenUtil
{
    public static function pauseTweensOf(obj:Dynamic, ?fields:Array<String>):Void
    {
        if (obj == null) return;
        @:privateAccess FlxTween.globalManager.forEachTweensOf(obj, fields, function(t:FlxTween) t.active = false);
    }
    public static function resumeTweensOf(obj:Dynamic, ?fields:Array<String>):Void
    {
        if (obj == null) return;
        @:privateAccess FlxTween.globalManager.forEachTweensOf(obj, fields, function(t:FlxTween) t.active = true);
    }
}

class VSSequence
{
    public var running(default, set):Bool = false;
    var timers:Array<FlxTimer> = [];

    public function new(events:Array<Dynamic>, timeScale:Float = 1, start:Bool = true)
    {
        if (events != null)
            for (ev in events)
            {
                if (ev == null) continue;
                var cb:Dynamic = Reflect.field(ev, "callback");
                var tm:Float = Reflect.field(ev, "time");
                var tmr = new FlxTimer();
                tmr.start(Math.max(0.0001, tm * (timeScale > 0 ? timeScale : 1)), function(_) {
                    try { if (cb != null) Reflect.callMethod(null, cb, []); } catch (e:Dynamic) { trace('[VSlice] Sequence: $e'); }
                });
                tmr.active = false;
                timers.push(tmr);
            }
        running = start;
    }

    function set_running(v:Bool):Bool
    {
        running = v;
        for (t in timers) if (t != null && !t.finished) t.active = v;
        return v;
    }

    public function destroy():Void
    {
        for (t in timers) if (t != null) t.cancel();
        timers = [];
    }
}

/** funkin.effects.RetroCameraFade (V-Slice lo hace por pasos; acá fundido suave de la cámara). */
class VSRetroCameraFade
{
    public static function fadeBlack(cam:FlxCamera, ?steps:Int, time:Float = 1):Void
        if (cam != null) cam.fade(FlxColor.BLACK, time, true, null, true);
    public static function fadeWhite(cam:FlxCamera, ?steps:Int, time:Float = 1):Void
        if (cam != null) cam.fade(FlxColor.WHITE, time, true, null, true);
    public static function fadeToBlack(cam:FlxCamera, ?steps:Int, time:Float = 1):Void
        if (cam != null) cam.fade(FlxColor.BLACK, time, false, null, true);
}

class VSTouchUtil
{
    public static var justPressed:Bool = false;
    public static var pressed:Bool = false;
    public static var justReleased:Bool = false;
    public static function overlaps(?a:Dynamic, ?b:Dynamic):Bool return false;
    public static function overlapsComplex(?a:Dynamic, ?b:Dynamic):Bool return false;
}

class VSPauseSubState
{
    public static var musicSuffix:String = "";
}

class VSFullScreenScaleMode
{
    public static var wideScale:FlxPoint = FlxPoint.get(1, 1);
    public static var gameCutoutSize:FlxPoint = FlxPoint.get(0, 0);
    public static var gameNotchSize:FlxPoint = FlxPoint.get(0, 0);
    public static var hasFakeCutouts:Bool = false;
    public static function addCutouts(?a:Dynamic):Void {}
    public static function removeCutouts(?a:Dynamic):Void {}
}

class VSCountdown
{
    public static function performCountdown(?a:Dynamic):Bool
    {
        var ps = PlayState.instance;
        if (ps == null) return false;
        try { ps.startCountdown(); return true; } catch (e:Dynamic) { trace('[VSlice] Countdown.performCountdown: $e'); return false; }
    }
}

class VSSortUtil
{
    public static function byZIndex(order:Int, a:Dynamic, b:Dynamic):Int
    {
        var za = VSliceApi.getZ(a), zb = VSliceApi.getZ(b);
        return za == zb ? 0 : ((za < zb) == (order >= 0) ? -1 : 1);
    }
}

/**
 * hue en grados, saturation/contrast -100..100, brightness -255..255 aprox.
 * GLSL propio (no el de V-Slice): mismo efecto visual aproximado.
 */
class VSAdjustColorShader extends FlxRuntimeShader
{
    static var FRAG:String = "
#pragma header
uniform float hue;
uniform float saturation;
uniform float brightness;
uniform float contrast;
vec3 hueShift(vec3 c, float deg)
{
    float a = radians(deg);
    vec3 k = vec3(0.57735);
    float ca = cos(a);
    return c * ca + cross(k, c) * sin(a) + k * dot(k, c) * (1.0 - ca);
}
void main()
{
    vec4 tex = flixel_texture2D(bitmap, openfl_TextureCoordv);
    if (tex.a <= 0.0) { gl_FragColor = tex; return; }
    vec3 c = tex.rgb / tex.a;
    c = hueShift(c, hue);
    float l = dot(c, vec3(0.299, 0.587, 0.114));
    c = mix(vec3(l), c, 1.0 + saturation / 100.0);
    c = (c - 0.5) * (1.0 + contrast / 100.0) + 0.5;
    c += brightness / 255.0;
    gl_FragColor = vec4(clamp(c, 0.0, 1.0) * tex.a, tex.a);
}";

    public var hue(default, set):Float = 0;
    public var saturation(default, set):Float = 0;
    public var brightness(default, set):Float = 0;
    public var contrast(default, set):Float = 0;

    public function new()
    {
        super(FRAG);
        for (n in ["hue", "saturation", "brightness", "contrast"]) setFloat(n, 0);
    }

    function set_hue(v:Float):Float { hue = v; setFloat("hue", v); return v; }
    function set_saturation(v:Float):Float { saturation = v; setFloat("saturation", v); return v; }
    function set_brightness(v:Float):Float { brightness = v; setFloat("brightness", v); return v; }
    function set_contrast(v:Float):Float { contrast = v; setFloat("contrast", v); return v; }

    public function setAdjustColor(b:Float, h:Float, c:Float, s:Float):Void
    {
        brightness = b; hue = h; contrast = c; saturation = s;
    }
}

/**
 * V-Slice agrega una luz de borde según el ángulo; acá solo el ajuste de color (setAdjustColor).
 * angle/distance/threshold/attachedSprite/color se aceptan sin efecto (CustomInterp los guarda).
 */
class VSDropShadowShader extends VSAdjustColorShader
{
    public function new()
    {
        super();
    }
    public function loadAltMask(?path:Dynamic):Void {}
    public function setAngle(?v:Dynamic):Void {}
}

class VSStrumlineConsts
{
    public static var KEY_COUNT:Int = 4;
    public static var DIRECTIONS:Array<Int> = [0, 1, 2, 3];
    public static var INITIAL_OFFSET:Float = 0;
    public static var STRUMLINE_SIZE:Float = 104;
    public static var NOTE_SPACING:Float = 112;
}

class VSStrumlineNote
{
    public var x:Float = 0;
    public var y:Float = 0;
    public var alpha:Float = 1;
    public var visible:Bool = true;
    public var direction:Int;
    public var isPlayer:Bool;
    public function new(?style:Dynamic, ?isPlayer:Bool, ?direction:Dynamic)
    {
        this.isPlayer = isPlayer == true;
        this.direction = direction != null ? Std.int(Std.parseFloat(Std.string(direction))) : 0;
    }
    public function playStatic():Void {}
    public function playPress():Void {}
    public function playConfirm():Void {}
    public function holdConfirm():Void {}
    public function kill():Void {}
    public function revive():Void {}
    public function destroy():Void {}
}

class VSNoteKindManager
{
    public static function getNoteStyle(?kind:Dynamic, ?suffix:Dynamic):Dynamic return null;
    public static function getNoteStyleId(?kind:Dynamic, ?suffix:Dynamic):String return null;
}

class VSControlsHandler
{
    public static var usingExternalInputDevice:Bool = true;
    public static var hasExternalInputDevice:Bool = true;
}

/**
 * strumline.strumlineNotes de V-Slice: acceso de solo lectura a las flechas de Chimera
 * (los scripts de V-Slice reubican o recrean flechas para móvil).
 */
class VSStrumGroupProxy implements chimera.codename.CnEvent.CnDynamicFields
{
    static var _cache:haxe.ds.ObjectMap<Dynamic, VSStrumGroupProxy> = new haxe.ds.ObjectMap();
    static var _empty:VSStrumGroupProxy;

    public static function of(group:Dynamic):VSStrumGroupProxy
    {
        var p = _cache.get(group);
        if (p == null) { p = new VSStrumGroupProxy(group); _cache.set(group, p); }
        return p;
    }
    public static function empty():VSStrumGroupProxy
    {
        if (_empty == null) _empty = new VSStrumGroupProxy(null);
        return _empty;
    }
    public static function clearCache():Void _cache = new haxe.ds.ObjectMap();

    var group:Dynamic;
    var proxies:Array<Dynamic> = [];
    var real:Array<Dynamic> = [];

    function new(group:Dynamic) this.group = group;

    function sync():Array<Dynamic>
    {
        var m:Array<Dynamic> = null;
        try { m = group != null ? group.members : null; } catch (e:Dynamic) {}
        if (m == null) return proxies;
        var changed = m.length != real.length;
        if (!changed) for (i in 0...m.length) if (m[i] != real[i]) { changed = true; break; }
        if (changed)
        {
            real = m.copy();
            proxies = [for (s in m) s != null ? (new VSStrumNoteProxy(s) : Dynamic) : null];
        }
        return proxies;
    }

    public function iterator():Iterator<Dynamic> return sync().iterator();

    public function __cnHas(f:String):Bool return true;
    public function __cnGet(f:String):Dynamic
    {
        return switch (f)
        {
            case "members": sync();
            case "length": sync().length;
            case "add" | "remove" | "insert" | "recycle" | "replace": Reflect.makeVarArgs(function(a:Array<Dynamic>) return a.length > 0 ? a[0] : null);
            case "kill" | "clear" | "destroy" | "revive" | "sort": Reflect.makeVarArgs(function(_) return null);
            case "forEach" | "forEachAlive" | "forEachExists":
                Reflect.makeVarArgs(function(a:Array<Dynamic>) { var fn:Dynamic = a.length > 0 ? a[0] : null; if (fn != null) for (p in sync()) if (p != null) fn(p); return null; });
            case "iterator": iterator;
            default: group != null ? Reflect.getProperty(group, f) : null;
        };
    }
    public function __cnSet(f:String, v:Dynamic):Dynamic return v;
}

class VSStrumNoteProxy implements chimera.codename.CnEvent.CnDynamicFields
{
    public var target:Dynamic;
    var _scale:FlxPoint;

    public function new(t:Dynamic) target = t;

    public function __cnHas(f:String):Bool return true;
    public function __cnGet(f:String):Dynamic
    {
        switch (f)
        {
            case "kill" | "destroy" | "revive" | "setPosition" | "updateHitbox" | "setGraphicSize" | "centerOffsets" | "screenCenter" | "loadGraphic" | "reload" | "playAnim" | "loadGraphicFromSprite" | "setColorTransform":
                return Reflect.makeVarArgs(function(_) return null);
            case "scale":
                // copia: escalar desde el script no cambia la flecha real
                if (_scale == null) _scale = FlxPoint.get();
                try { _scale.set(target.scale.x, target.scale.y); } catch (e:Dynamic) {}
                return _scale;
            default:
                return Reflect.getProperty(target, f);
        }
    }
    public function __cnSet(f:String, v:Dynamic):Dynamic return v;
}

class VSSignal
{
    var fns:Array<Dynamic> = [];
    var once:Array<Dynamic> = [];
    public function new() {}
    public function add(fn:Dynamic):Void if (fn != null && fns.indexOf(fn) == -1) fns.push(fn);
    public function addOnce(fn:Dynamic):Void { add(fn); once.push(fn); }
    public function remove(fn:Dynamic):Void { fns.remove(fn); once.remove(fn); }
    public function removeAll():Void { fns = []; once = []; }
    public function has(fn:Dynamic):Bool return fns.indexOf(fn) != -1;
    public function dispatch(?a:Dynamic):Void
    {
        for (fn in fns.copy())
        {
            if (once.indexOf(fn) != -1) remove(fn);
            try { if (a != null) fn(a); else fn(); } catch (e:Dynamic) { trace('[VSlice] FunkinVideoSprite signal: $e'); }
        }
    }
}

class VSFunkinVideoSprite extends chimera.objects.VideoSprite
{
    public var onEndReached:VSSignal = new VSSignal();
    public var onFormatSetup:VSSignal = new VSSignal();
    public var onOpening:VSSignal = new VSSignal();
    public var bitmap:Dynamic;
    public var autoPause:Bool = true;

    public function new(x:Float = 0, y:Float = 0)
    {
        super(x, y);
        bitmap = {onEndReached: onEndReached, onFormatSetup: onFormatSetup, onOpening: onOpening};
        onComplete = function() onEndReached.dispatch();
    }

    override public function play():Void
    {
        onOpening.dispatch();
        super.play();
        onFormatSetup.dispatch();
    }
}

/**
 * funkin.audio.visualize.ABotVis (parlante de Nene). Mismas 7 barras y posiciones que V-Slice;
 * niveles de AudioAnalyzer.getRealSpectrum (128 bandas -> 7).
 */
class VSABotVis extends flixel.group.FlxSpriteGroup
{
    static final BAR_COUNT:Int = 7;
    public var snd:FlxSound = null;
    var levels:Array<Float> = [for (i in 0...7) 0.0];
    var _analyzing:Bool = false;

    public function new(?snd:FlxSound, ?pixel:Bool)
    {
        super();
        this.snd = snd;
        var px = pixel == true;
        var frms = chimera.backend.Paths.getSparrowAtlas(px ? 'characters/abotPixel/aBotVizPixel' : 'characters/abot/aBotViz');
        var posX:Array<Float> = px ? [0, 42, 48, 54, 60, 36, 42] : [0, 59, 56, 66, 54, 52, 51];
        var posY:Array<Float> = px ? [0, -12, -6, 0, 0, 6, 12] : [0, -8, -3.5, -0.4, 0.5, 4.7, 7];
        var sx:Float = 0, sy:Float = 0;
        for (i in 0...BAR_COUNT)
        {
            sx += posX[i]; sy += posY[i];
            var viz = new FlxSprite(sx, sy);
            if (frms != null)
            {
                viz.frames = frms;
                viz.animation.addByPrefix('VIZ', 'viz${i + 1}0', 0);
                if (viz.animation.getByName('VIZ') != null) viz.animation.play('VIZ', false, false, 1);
            }
            viz.antialiasing = !px;
            if (px) viz.scale.set(6, 6);
            add(viz);
        }
    }

    public function initAnalyzer():Void _analyzing = snd != null;
    public function dumpSound():Void { snd = null; _analyzing = false; }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        var spec:Array<Float> = null;
        if (_analyzing && snd != null && snd.playing) try { spec = chimera.backend.AudioAnalyzer.getRealSpectrum(snd); } catch (e:Dynamic) {}
        for (i in 0...BAR_COUNT)
        {
            var target:Float = 0;
            if (spec != null && spec.length > 0)
            {
                // bandas logarítmicas: graves más angostas
                var a = Std.int(Math.pow(spec.length, i / BAR_COUNT)) - 1;
                var b = Std.int(Math.pow(spec.length, (i + 1) / BAR_COUNT));
                if (a < 0) a = 0;
                if (b <= a) b = a + 1;
                var sum = 0.0;
                for (k in a...b) sum += spec[k];
                target = sum / (b - a);
            }
            levels[i] = target > levels[i] ? target : levels[i] + (target - levels[i]) * Math.min(1, elapsed * 10);
        }
        var muted = FlxG.sound.volume == 0 || FlxG.sound.muted;
        for (i in 0...Std.int(Math.min(members.length, BAR_COUNT)))
        {
            var bar = members[i];
            if (bar == null || bar.animation == null || bar.animation.curAnim == null) continue;
            var f:Int = muted ? 0 : Math.round(levels[i] * 6);
            bar.visible = f > 0;
            f = Std.int(Math.max(0, Math.min(5, f - 1)));
            bar.animation.curAnim.curFrame = 5 - f;
        }
    }
}
