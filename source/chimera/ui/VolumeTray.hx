package chimera.ui;

import flixel.FlxG;
import flixel.system.FlxAssets.FlxSoundAsset;
import flixel.system.ui.FlxSoundTray;
import openfl.Lib;
import openfl.display.Shape;
import openfl.text.TextField;
import openfl.text.TextFormat;
import openfl.text.TextFormatAlign;
import chimera.backend.Paths;

/**
 * Bandeja de volumen de Chimera (reemplaza la de Flixel: fondo negro, barras blancas y "beep").
 * Panel oscuro redondeado con la paleta de UITheme, porcentaje y 10 segmentos; entra deslizando
 * y sale con fundido. Sin pitido: tick suave de menú (scrollMenu) con límite de frecuencia.
 * Se registra en Main con @:privateAccess game._customSoundTray antes de addChild(game).
 */
class VolumeTray extends FlxSoundTray
{
    static inline var PANEL_W:Int = 232;
    static inline var PANEL_H:Int = 50;
    static inline var SEGMENTS:Int = 10;
    static inline var TOP_MARGIN:Float = 12;

    var _panel:Shape;
    var _bar:Shape;
    var _title:TextField;
    var _value:TextField;
    var _shown:Float = 0; // 0..1, progreso de la animación de entrada
    var _volume:Float = 1;
    var _muted:Bool = false;
    var _lastTick:Float = 0;
    var _uiScale:Float = 1;

    @:keep
    public function new()
    {
        super();
        // La base de Flixel ya creó su fondo/barras/label: se reemplazan por los propios.
        removeChildren();
        volumeUpSound = null;
        volumeDownSound = null;

        _panel = new Shape();
        addChild(_panel);
        _bar = new Shape();
        addChild(_bar);

        var fontName:String = resolveFont();
        _title = makeText(fontName, 11, UITheme.TEXT_DIM, TextFormatAlign.LEFT);
        _title.text = "VOLUMEN";
        _value = makeText(fontName, 13, UITheme.TEXT, TextFormatAlign.RIGHT);
        addChild(_title);
        addChild(_value);

        drawPanel();
        visible = false;
        alpha = 0;
        screenCenter();
        y = -PANEL_H * _uiScale;
    }

    function resolveFont():String
    {
        try
        {
            var f = openfl.utils.Assets.getFont("assets/fonts/vcr.ttf");
            if (f != null && f.fontName != null) return f.fontName;
        }
        catch (e:Dynamic) {}
        return "_sans";
    }

    function makeText(font:String, size:Int, color:Int, align:TextFormatAlign):TextField
    {
        var t = new TextField();
        t.selectable = false;
        t.mouseEnabled = false;
        t.multiline = false;
        var fmt = new TextFormat(font, size, rgb(color));
        fmt.align = align;
        t.defaultTextFormat = fmt;
        t.width = PANEL_W - 28;
        t.height = 20;
        t.x = 14;
        t.y = 7;
        return t;
    }

    function drawPanel():Void
    {
        var g = _panel.graphics;
        g.clear();
        // Sombra suave
        g.beginFill(0x000000, 0.35);
        g.drawRoundRect(2, 4, PANEL_W, PANEL_H, 18, 18);
        g.endFill();
        // Cuerpo
        g.lineStyle(1, rgb(UITheme.BORDER), 1);
        g.beginFill(rgb(UITheme.BG_DEEP), 0.94);
        g.drawRoundRect(0, 0, PANEL_W, PANEL_H, 18, 18);
        g.endFill();
        g.lineStyle();
        // Línea de acento superior
        g.beginFill(rgb(UITheme.ACCENT), 0.9);
        g.drawRoundRect(PANEL_W * 0.5 - 24, 0, 48, 3, 3, 3);
        g.endFill();
    }

    function drawBar():Void
    {
        var g = _bar.graphics;
        g.clear();
        var left:Float = 14;
        var top:Float = 31;
        var gap:Float = 4;
        var segW:Float = (PANEL_W - 28 - gap * (SEGMENTS - 1)) / SEGMENTS;
        var filled:Int = _muted ? 0 : Math.round(_volume * SEGMENTS);
        for (i in 0...SEGMENTS)
        {
            var on:Bool = i < filled;
            var col:Int = on ? ((i >= SEGMENTS - 2) ? UITheme.ACCENT_GLOW : UITheme.ACCENT) : UITheme.PANEL_RAISED;
            g.beginFill(rgb(col), on ? 1 : 0.9);
            g.drawRoundRect(left + i * (segW + gap), top, segW, 8, 6, 6);
            g.endFill();
        }
    }

    override public function showAnim(volume:Float, ?sound:FlxSoundAsset, duration = 1.0, label = "VOLUME")
    {
        _muted = FlxG.sound.muted;
        _volume = volume;
        _value.text = _muted ? "SILENCIO" : Std.string(Math.round(volume * 100)) + "%";
        _value.textColor = rgb(_muted ? UITheme.TEXT_DIM : UITheme.TEXT);
        drawBar();

        if (!silent) playTick();

        _timer = duration;
        visible = true;
        active = true;
        screenCenter();
    }

    function playTick():Void
    {
        var now:Float = Lib.getTimer();
        if (now - _lastTick < 60) return;
        _lastTick = now;
        try
        {
            var snd = Paths.sound("scrollMenu");
            if (snd != null) FlxG.sound.play(snd, 0.35);
        }
        catch (e:Dynamic) {}
    }

    override public function update(MS:Float):Void
    {
        var dt:Float = MS / 1000;
        if (_timer > 0)
        {
            _timer -= dt;
            _shown = Math.min(1, _shown + dt * 6);
        }
        else
        {
            _shown = Math.max(0, _shown - dt * 3.5);
            if (_shown <= 0)
            {
                visible = false;
                active = false;
                #if FLX_SAVE
                if (FlxG.save.isBound)
                {
                    FlxG.save.data.mute = FlxG.sound.muted;
                    FlxG.save.data.volume = FlxG.sound.volume;
                    FlxG.save.flush();
                }
                #end
            }
        }
        // cubeOut
        var p:Float = 1 - Math.pow(1 - _shown, 3);
        alpha = p;
        y = -PANEL_H * _uiScale + (PANEL_H * _uiScale + TOP_MARGIN) * p;
    }

    override public function screenCenter():Void
    {
        var stage = Lib.current.stage;
        _uiScale = Math.max(0.75, Math.min(2, stage.stageHeight / 720));
        scaleX = _uiScale;
        scaleY = _uiScale;
        x = 0.5 * (stage.stageWidth - PANEL_W * _uiScale) - (FlxG.game != null ? FlxG.game.x : 0);
    }

    override function updateSize():Void {}

    static inline function rgb(c:Int):Int return c & 0xFFFFFF;
}
