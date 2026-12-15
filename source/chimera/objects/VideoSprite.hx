package chimera.objects;

import chimera.backend.Paths;
import chimera.states.PlayState;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.util.FlxColor;

#if (desktop && hxCodec)
import hxcodec.flixel.FlxVideoSprite;
#elseif (desktop && hxvlc)
import hxvlc.flixel.FlxVideoSprite;
#end

class VideoSprite extends FlxSprite
{
    var videoOrderOwner:PlayState = null;

    public var onComplete:Void->Void = null;
    public var isPlaying(get, never):Bool;

    // Pre-roll: preload() abre el video en VLC (mudo, oculto) y lo pausa en el primer frame; playPrerolled() solo reanuda.
    public var prerolled(default, null):Bool = false;
    var _prerolling:Bool = false;
    var _started:Bool = false;
    var _playbackRate:Float = 1;
    /** Reloj de referencia (ms desde que debió empezar). Si el video se atrasa > SYNC_MS se adelanta. */
    public var syncClock:Void->Float = null;
    var _syncChecks:Int = 0;
    var _syncTimer:Float = 0;
    static inline var SYNC_MS:Int = 120;

    #if ((desktop && hxCodec) || (desktop && hxvlc))
    var videoSprite:FlxVideoSprite;
    #end

    #if (desktop && hxCodec)
    var hxCodecPath:String = "";
    #end

    /**
     * Ajuste a pantalla: el video no tiene textura (1x1) hasta el primer frame, así que se recalcula cada vez que
     * cambia el tamaño de la textura, manteniendo la proporción y centrado.
     */
    var _fitWanted:Bool = false;
    var _fitFw:Int = -1;
    var _fitFh:Int = -1;
    public var letterbox:Bool = false;
    var _letterboxBg:FlxSprite = null;
    /** Si VLC no entrega ningún frame en NO_FRAME_SECS desde play, el video se da por terminado. */
    var _noFrameTime:Float = 0;

    public function setPlaybackRate(value:Float):Void
    {
        _playbackRate = value;
        #if (desktop && hxCodec)
        if (videoSprite != null && videoSprite.bitmap != null)
            videoSprite.bitmap.rate = value;
        #end
    }
    var _gaveUp:Bool = false;
    static inline var NO_FRAME_SECS:Float = 8;

    public function new(x:Float = 0, y:Float = 0)
    {
        super(x, y);
        makeGraphic(1, 1, FlxColor.TRANSPARENT);
        if (PlayState.instance != null && FlxG.state == PlayState.instance)
        {
            attachToVideoOrder(PlayState.instance);
        }
    }

    public function attachToVideoOrder(owner:PlayState):Void
    {
        if (videoOrderOwner == owner) return;
        if (videoOrderOwner != null) videoOrderOwner.unregisterHudVideo(this);
        videoOrderOwner = owner;
        if (owner != null) owner.registerHudVideo(this);
    }

    public function load(filePath:String):Void
    {
        #if ((desktop && hxCodec) || (desktop && hxvlc))
        if (videoSprite != null)
        {
            videoSprite.destroy();
            videoSprite = null;
        }

        #if (desktop && hxvlc)
        videoSprite = new FlxVideoSprite(x, y);
        #elseif (desktop && hxCodec)
        videoSprite = new FlxVideoSprite(x, y);
        #end

        var resolvedPath = resolve(filePath);
        if (resolvedPath == null) resolvedPath = filePath;

        #if (desktop && hxvlc)
        videoSprite.onEndReached.add(function()
        {
            if (onComplete != null) onComplete();
        });
        videoSprite.load(resolvedPath, []);
        setPlaybackRate(_playbackRate);
        #elseif (desktop && hxCodec)
        videoSprite.bitmap.onEndReached.add(function()
        {
            if (onComplete != null) onComplete();
        });
        hxCodecPath = resolvedPath;
        #end
        visible = false;
        #else
        trace('[VideoSprite] Video playback not available (hxCodec/hxvlc missing).');
        if (onComplete != null) onComplete();
        #end
    }

    /** Ruta del video o null si no existe. Acepta "nombre", "nombre.mp4", "videos/nombre.mp4" o una ruta directa. */
    public static function resolve(name:String):String
    {
        if (name == null || name.length == 0) return null;
        var p = Paths.video(name);
        if (p != null && p.length > 0) return p;
        var dot = name.lastIndexOf(".");
        var bare = (dot > name.lastIndexOf("/")) ? name.substr(0, dot) : name;
        if (StringTools.startsWith(bare, "videos/")) bare = bare.substr(7);
        if (bare != name) { p = Paths.video(bare); if (p != null && p.length > 0) return p; }
        #if sys
        if (sys.FileSystem.exists(name)) return name;
        #end
        return null;
    }

    public function preload(filePath:String):Void
    {
        #if (desktop && hxCodec)
        load(filePath);
        if (videoSprite == null || hxCodecPath == null || hxCodecPath.length == 0) return;
        _prerolling = true;
        videoSprite.play(hxCodecPath, false);
        if (videoSprite.bitmap != null)
        {
            videoSprite.bitmap.mute = true;
            videoSprite.bitmap.onPlaying.add(_onPrerollPlaying);
        }
        visible = false;
        #end
    }

    #if (desktop && hxCodec)
    function _onPrerollPlaying():Void
    {
        if (!_prerolling || videoSprite == null || videoSprite.bitmap == null) return;
        _prerolling = false;
        videoSprite.bitmap.pause();
        videoSprite.bitmap.time = 0;
        prerolled = true;
    }
    #end

    public function playPrerolled():Void
    {
        #if (desktop && hxCodec)
        if (videoSprite == null || videoSprite.bitmap == null) { play(); return; }
        _started = true;
        _prerolling = false;
        _syncChecks = 0;
        _syncTimer = 0;
        var bmp = videoSprite.bitmap;
        #if (desktop && hxCodec)
        bmp.rate = _playbackRate;
        #end
        if (prerolled)
        {
            bmp.time = 0;
            bmp.mute = false;
            bmp.resume();
        }
        else
        {
            bmp.mute = false;
            bmp.resume();
        }
        visible = true;
        #else
        play();
        #end
    }

    public function play():Void
    {
        if (PlayState.instance != null && FlxG.state == PlayState.instance) attachToVideoOrder(PlayState.instance);
        _started = true;
        #if ((desktop && hxCodec) || (desktop && hxvlc))
        if (videoSprite == null) return;
        #if (desktop && hxvlc)
        videoSprite.play();
        #elseif (desktop && hxCodec)
        videoSprite.play(hxCodecPath, false);
        setPlaybackRate(_playbackRate);
        #end
        visible = true;
        #end
    }

    public function pause():Void
    {
        #if ((desktop && hxCodec) || (desktop && hxvlc))
        if (videoSprite != null) videoSprite.pause();
        #end
    }

    public function resume():Void
    {
        #if ((desktop && hxCodec) || (desktop && hxvlc))
        if (videoSprite != null) videoSprite.resume();
        #end
    }

    public function stop():Void
    {
        #if ((desktop && hxCodec) || (desktop && hxvlc))
        if (videoSprite != null)
        {
            videoSprite.stop();
            visible = false;
        }
        #end
    }

    public function fitToScreen():Void
    {
        _fitWanted = true;
        _fitFw = _fitFh = -1;
        applyFit();
    }

    function applyFit():Void
    {
        #if ((desktop && hxCodec) || (desktop && hxvlc))
        if (videoSprite == null) return;
        var fw = videoSprite.frameWidth, fh = videoSprite.frameHeight;
        if (fw <= 1 || fh <= 1) return;
        _fitFw = fw;
        _fitFh = fh;
        var sc = Math.min(FlxG.width / fw, FlxG.height / fh);
        try
        {
            videoSprite.scale.set(sc, sc);
            videoSprite.updateHitbox();
            videoSprite.scrollFactor.set(0, 0);
            videoSprite.setPosition((FlxG.width - videoSprite.width) / 2, (FlxG.height - videoSprite.height) / 2);
        }
        catch (e:Dynamic) { trace('[VideoSprite] Error en ajuste: $e'); }
        #end
    }

    public function playAndFit(filePath:String):Void
    {
        load(filePath);
        fitToScreen();
        play();
    }

    function get_isPlaying():Bool
    {
        #if (desktop && hxvlc)
        return videoSprite != null && videoSprite.isPlaying;
        #elseif (desktop && hxCodec)
        return videoSprite != null && videoSprite.bitmap != null && videoSprite.bitmap.isPlaying;
        #else
        return false;
        #end
    }

    override public function update(elapsed:Float):Void
    {
        #if ((desktop && hxCodec) || (desktop && hxvlc))
        if (videoSprite != null)
        {
            videoSprite.update(elapsed);
        }
        if (_started && !_gaveUp && videoSprite != null && videoSprite.frameWidth <= 1)
        {
            _noFrameTime += elapsed;
            if (_noFrameTime >= NO_FRAME_SECS)
            {
                _gaveUp = true;
                trace('[VideoSprite] sin imagen tras ${NO_FRAME_SECS}s: se salta el video');
                if (onComplete != null) onComplete();
                return;
            }
        }
        if (_fitWanted && videoSprite != null && (videoSprite.frameWidth != _fitFw || videoSprite.frameHeight != _fitFh)) applyFit();
        #end
        #if (desktop && hxCodec)
        if (videoSprite != null && videoSprite.bitmap != null)
        {
            var bmp = videoSprite.bitmap;
            if (_prerolling) bmp.mute = true; // VLC puede ignorar el mute pedido antes de abrir el audio
            // Un pre-roll no debe quedar reproduciéndose oculto: hxCodec sube cada frame a la textura (~8 MB a 1080p) y dispara el GC.
            // No se depende de onPlaying (puede no llegar): si está reproduciendo, se pausa aquí.
            if (!_started && (_prerolling || prerolled) && bmp.isPlaying)
            {
                bmp.pause();
                bmp.time = 0;
                if (_prerolling) { _prerolling = false; prerolled = true; }
            }
            if (_started && syncClock != null && _syncChecks < 6 && bmp.isPlaying)
            {
                _syncTimer += elapsed;
                if (_syncTimer >= 0.25)
                {
                    _syncTimer = 0;
                    _syncChecks++;
                    var expected:Float = syncClock();
                    var diff:Float = expected - bmp.time;
                    if (diff > SYNC_MS && bmp.isSeekable && (bmp.length <= 0 || expected < bmp.length - 200))
                    {
                        bmp.time = Std.int(expected);
                        trace('[VideoSprite] Video atrasado ' + Std.int(diff) + 'ms: resincronizado');
                    }
                }
            }
        }
        #end
        super.update(elapsed);
    }

    override public function draw():Void
    {
        if (videoOrderOwner != null && !videoOrderOwner.shouldDrawVideo(this)) return;
        #if ((desktop && hxCodec) || (desktop && hxvlc))
        if (videoSprite != null)
        {
            if (letterbox && visible && _fitFw > 1)
            {
                if (_letterboxBg == null)
                {
                    _letterboxBg = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
                    _letterboxBg.origin.set(0, 0);
                    _letterboxBg.scale.set(FlxG.width, FlxG.height);
                    _letterboxBg.scrollFactor.set(0, 0);
                }
                _letterboxBg.cameras = cameras;
                _letterboxBg.draw();
            }
            videoSprite.cameras = cameras;
            if (!_fitWanted) videoSprite.scrollFactor.copyFrom(scrollFactor);
            videoSprite.draw();
        }
        #else
        super.draw();
        #end
    }

    override public function destroy():Void
    {
        if (videoOrderOwner != null) videoOrderOwner.unregisterHudVideo(this);
        videoOrderOwner = null;
        if (_letterboxBg != null) { _letterboxBg.destroy(); _letterboxBg = null; }
        #if ((desktop && hxCodec) || (desktop && hxvlc))
        if (videoSprite != null)
        {
            videoSprite.destroy();
            videoSprite = null;
        }
        #end
        onComplete = null;
        super.destroy();
    }
}
