package chimera.scripts;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.util.FlxColor;
#if (desktop && hxCodec)
import hxcodec.openfl.Video;
#end

/**
 * Ronda 178: shims de video para mods escritos contra otras librerías, sobre hxCodec 3.0.2 (la que trae el motor).
 * - MP4HandlerShim: "vlc.MP4Handler" de hxCodec 2.x (3EXTRA, 1VOIID CHRONICLES: addHaxeLibrary('MP4Handler','vlc')).
 * - HxvlcVideoSprite: "hxvlc.flixel.FlxVideoSprite" (Voiid Chronicles: load(path, opciones) + play()).
 * hxCodec 3 solo decodifica si el Video está en la display list y visible (__renderable): se agrega a FlxG.game
 * con alpha 0, igual que hxcodec.flixel.FlxVideoSprite.
 */
class VideoShims
{
    public static function resolvePath(location:String):String
    {
        if (location == null) return null;
        #if sys
        if (location.indexOf('://') == -1 && !haxe.io.Path.isAbsolute(location) && sys.FileSystem.exists(Sys.getCwd() + location))
            return Sys.getCwd() + location;
        #end
        return location;
    }

    public static function gameVolume(mult:Float = 1):Int
        return Std.int((FlxG.sound.muted ? 0 : 1) * FlxG.sound.volume * 100 * mult);

    /** Libera un Video al frame siguiente (los scripts lo destruyen dentro de su propio onEndReached). */
    #if (desktop && hxCodec)
    public static function disposeLater(v:Video):Void
    {
        if (v == null) return;
        try { v.stop(); } catch (e:Dynamic) {}
        if (v.parent != null) v.parent.removeChild(v);
        FlxG.signals.postUpdate.addOnce(function() {
            try { v.dispose(); } catch (e:Dynamic) { trace('[VideoShims] dispose: $e'); }
        });
    }
    #end
}

#if (desktop && hxCodec)
/** Video de hxCodec 3 con el nombre de evento de hxvlc. */
class ShimVideo extends Video
{
    public var onFormatSetup(get, never):lime.app.Event<Void->Void>;
    function get_onFormatSetup() return onTextureSetup;
}
#end

/** API de hxCodec 2.x (vlc.MP4Handler): playVideo, finishCallback, bitmapData, volume Float, pause/resume. */
class MP4HandlerShim
{
    public var finishCallback:Void->Void;
    public var readyCallback:Void->Void;
    public var visible:Bool = true; // hxCodec 2 lo mostraba en el stage; acá nunca se dibuja solo
    public var volume(default, set):Float = 1;
    public var bitmapData(get, never):openfl.display.BitmapData;
    public var isPlaying(get, never):Bool;
    #if (desktop && hxCodec)
    var video:ShimVideo;
    #end
    var _disposed:Bool = false;

    public function new() {}

    public function playVideo(path:String, ?repeat:Bool = false, ?pauseMusic:Bool = false):Void
    {
        #if (desktop && hxCodec)
        try
        {
            if (_disposed) return;
            if (video == null)
            {
                video = new ShimVideo();
                video.alpha = 0;
                video.onOpening.add(function() {
                    applyVolume();
                    if (readyCallback != null) try { readyCallback(); } catch (e:Dynamic) { trace('[MP4HandlerShim] readyCallback: $e'); }
                });
                video.onEndReached.add(function() {
                    var cb = finishCallback;
                    dispose();
                    if (cb != null) try { cb(); } catch (e:Dynamic) { trace('[MP4HandlerShim] finishCallback: $e'); }
                });
                FlxG.game.addChild(video);
                FlxG.signals.preStateSwitch.add(dispose);
            }
            if (pauseMusic && FlxG.sound.music != null) FlxG.sound.music.pause();
            video.play(VideoShims.resolvePath(path), repeat == true);
        }
        catch (e:Dynamic) { trace('[MP4HandlerShim] playVideo("$path"): $e'); }
        #else
        trace('[MP4HandlerShim] video no disponible en esta plataforma');
        if (finishCallback != null) finishCallback();
        #end
    }

    /** hxCodec 2 lo registraba como listener de ENTER_FRAME; los scripts lo quitan con removeEventListener. */
    public function update(?e:Dynamic):Void {}

    function set_volume(v:Float):Float
    {
        volume = v;
        applyVolume();
        return v;
    }

    function applyVolume():Void
    {
        #if (desktop && hxCodec)
        // hxCodec 2 usaba 0..1 (a veces >1); VLC usa 0..100+.
        if (video != null) video.volume = Std.int(FlxG.sound.muted ? 0 : Math.max(0, Math.min(200, volume <= 2 ? volume * 100 : volume)));
        #end
    }

    function get_bitmapData():openfl.display.BitmapData
    {
        #if (desktop && hxCodec)
        return video != null ? video.bitmapData : null;
        #else
        return null;
        #end
    }

    function get_isPlaying():Bool
    {
        #if (desktop && hxCodec)
        return video != null && video.isPlaying;
        #else
        return false;
        #end
    }

    public function pause():Void { #if (desktop && hxCodec) if (video != null) video.pause(); #end }
    public function resume():Void { #if (desktop && hxCodec) if (video != null) video.resume(); #end }
    public function stop():Void { #if (desktop && hxCodec) if (video != null) video.stop(); #end }

    public function dispose():Void
    {
        if (_disposed) return;
        _disposed = true;
        FlxG.signals.preStateSwitch.remove(dispose);
        #if (desktop && hxCodec)
        VideoShims.disposeLater(video);
        video = null;
        #end
    }
    public function kill():Void dispose();
}

/** API de hxvlc.flixel.FlxVideoSprite: load(location, opciones) + play() sin argumentos; bitmap.onFormatSetup/onEndReached. */
class HxvlcVideoSprite extends FlxSprite
{
    #if (desktop && hxCodec)
    public var bitmap(default, null):ShimVideo;
    #else
    public var bitmap(default, null):Dynamic;
    #end
    public var autoPause:Bool = true;
    var _location:String;
    var _loop:Bool = false;
    var _mute:Bool = false;
    var _started:Bool = false;

    public function new(x:Float = 0, y:Float = 0)
    {
        super(x, y);
        makeGraphic(1, 1, FlxColor.TRANSPARENT);
        #if (desktop && hxCodec)
        bitmap = new ShimVideo();
        bitmap.alpha = 0;
        bitmap.onOpening.add(function() {
            bitmap.volume = VideoShims.gameVolume();
            if (_mute) bitmap.mute = true;
        });
        bitmap.onTextureSetup.add(function() loadGraphic(bitmap.bitmapData));
        bitmap.onEndReached.add(function() _started = false);
        FlxG.game.addChild(bitmap);
        #end
    }

    public function load(location:String, ?options:Array<String>):Bool
    {
        _location = VideoShims.resolvePath(location);
        _mute = false;
        _loop = false;
        if (options != null)
            for (o in options)
            {
                if (o == null) continue;
                if (o == ':no-audio') _mute = true;
                else if (o.indexOf('input-repeat') != -1) _loop = true;
            }
        _started = false;
        return _location != null;
    }

    public function play():Bool
    {
        #if (desktop && hxCodec)
        if (bitmap == null || _location == null) return false;
        if (_started) { bitmap.resume(); return true; } // hxvlc: play() sobre media pausada reanuda
        if (FlxG.autoPause && autoPause)
        {
            if (!FlxG.signals.focusGained.has(resume)) FlxG.signals.focusGained.add(resume);
            if (!FlxG.signals.focusLost.has(pause)) FlxG.signals.focusLost.add(pause);
        }
        _started = bitmap.play(_location, _loop) == 0;
        return _started;
        #else
        return false;
        #end
    }

    public function pause():Void { #if (desktop && hxCodec) if (bitmap != null) bitmap.pause(); #end }
    public function resume():Void { #if (desktop && hxCodec) if (bitmap != null) bitmap.resume(); #end }
    public function togglePaused():Void { #if (desktop && hxCodec) if (bitmap != null) bitmap.togglePaused(); #end }
    public function stop():Void
    {
        _started = false;
        #if (desktop && hxCodec) if (bitmap != null) bitmap.stop(); #end
    }

    override public function update(elapsed:Float):Void
    {
        #if (desktop && hxCodec)
        if (bitmap != null && !_mute) bitmap.volume = VideoShims.gameVolume();
        #end
        super.update(elapsed);
    }

    override public function destroy():Void
    {
        if (FlxG.signals.focusGained.has(resume)) FlxG.signals.focusGained.remove(resume);
        if (FlxG.signals.focusLost.has(pause)) FlxG.signals.focusLost.remove(pause);
        #if (desktop && hxCodec)
        VideoShims.disposeLater(bitmap);
        bitmap = null;
        #end
        super.destroy();
    }
}
