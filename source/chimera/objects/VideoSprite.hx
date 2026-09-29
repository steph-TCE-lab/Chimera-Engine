package chimera.objects;

import chimera.backend.Paths;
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
    public var onComplete:Void->Void = null;
    public var isPlaying(get, never):Bool;

    // Ronda 99: pre-roll. preload() abre el video en VLC (mudo, oculto) y lo pausa en el primer frame;
    // playPrerolled() solo reanuda -> arranca al instante en vez de tardar lo que VLC demora en abrir.
    public var prerolled(default, null):Bool = false;
    var _prerolling:Bool = false;
    var _started:Bool = false;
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

    public function new(x:Float = 0, y:Float = 0)
    {
        super(x, y);
        makeGraphic(1, 1, FlxColor.TRANSPARENT);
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

        var resolvedPath = Paths.video(filePath);
        if (resolvedPath == null || resolvedPath.length == 0)
            resolvedPath = filePath;

        #if (desktop && hxvlc)
        videoSprite.onEndReached.add(function()
        {
            if (onComplete != null) onComplete();
        });
        videoSprite.load(resolvedPath, []);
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

    /** Arranca un video precargado (o lo carga en caliente si el pre-roll no terminó). */
    public function playPrerolled():Void
    {
        #if (desktop && hxCodec)
        if (videoSprite == null || videoSprite.bitmap == null) { play(); return; }
        _started = true;
        _prerolling = false;
        _syncChecks = 0;
        _syncTimer = 0;
        var bmp = videoSprite.bitmap;
        if (prerolled)
        {
            bmp.time = 0;
            bmp.mute = false;
            bmp.resume();
        }
        else
        {
            // VLC todavía abriendo: sigue su curso, sin mute; el sync lo adelanta si llega tarde.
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
        _started = true;
        #if ((desktop && hxCodec) || (desktop && hxvlc))
        if (videoSprite == null) return;
        #if (desktop && hxvlc)
        videoSprite.play();
        #elseif (desktop && hxCodec)
        videoSprite.play(hxCodecPath, false);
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
        setGraphicSize(FlxG.width, FlxG.height);
        updateHitbox();
        screenCenter();
        #if ((desktop && hxCodec) || (desktop && hxvlc))
        if (videoSprite != null)
        {
            videoSprite.setGraphicSize(FlxG.width, FlxG.height);
            videoSprite.updateHitbox();
            videoSprite.screenCenter();
        }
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
        if (videoSprite != null) videoSprite.update(elapsed);
        #end
        #if (desktop && hxCodec)
        if (videoSprite != null && videoSprite.bitmap != null)
        {
            var bmp = videoSprite.bitmap;
            if (_prerolling) bmp.mute = true; // VLC puede ignorar el mute pedido antes de abrir el audio
            // Ronda 100b: un pre-roll NUNCA debe quedar reproduciéndose oculto. Mientras reproduce, hxCodec sube
            // cada frame del video a la textura (copia de ~8 MB por frame a 1080p en el heap) -> el GC corría
            // cada ~1 s con pausas de ~100 ms (Pibby power-slash). No se depende del evento onPlaying (puede no
            // llegar o VLC ignorar la pausa pedida en ese instante): si está reproduciendo, se pausa acá.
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
        #if ((desktop && hxCodec) || (desktop && hxvlc))
        if (videoSprite != null) { videoSprite.cameras = cameras; videoSprite.scrollFactor.copyFrom(scrollFactor); videoSprite.draw(); } // Ronda 101/163: misma cámara y scroll que el contenedor
        #else
        super.draw();
        #end
    }

    override public function destroy():Void
    {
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