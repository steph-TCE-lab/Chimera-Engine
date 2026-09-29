package chimera.substates;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxCamera;
import flixel.FlxSubState;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.sound.FlxSound;
import chimera.backend.Paths;
import chimera.backend.ClientPrefs;
import chimera.states.PlayState;
import chimera.states.TitleState;
import chimera.ui.CustomFadeTransition;

class GameOverSubState extends FlxSubState
{
    static inline var COL_BASE:Int   = 0xFF33205D;
    static inline var COL_MID:Int    = 0xFF5C3A8A;
    static inline var COL_ACCENT:Int = 0xFFD4AAFF;
    static inline var MAX_P:Int      = 38;

    // Sesión 11: variables estáticas de GameOverSubstate de Psych (los mods las asignan con
    // setPropertyFromClass('substates.GameOverSubstate', 'characterName', ...) o vía runHaxeCode).
    // Chimera usa una pantalla propia sin animación del personaje: characterName/deathDelay se guardan
    // (no fallan al leerse/escribirse) pero aún no se usan; los sonidos sí.
    public static var characterName:String = "bf-dead";
    public static var deathSoundName:String = "fnf_loss_sfx";
    public static var loopSoundName:String = "gameOver";
    public static var endSoundName:String = "gameOverEnd";
    public static var deathDelay:Float = 0;

    public static function resetVariables():Void
    {
        characterName = "bf-dead";
        deathSoundName = "fnf_loss_sfx";
        loopSoundName = "gameOver";
        endSoundName = "gameOverEnd";
        deathDelay = 0;
    }

    var _cam:FlxCamera;

    var _px:Array<Float>   = [];
    var _py:Array<Float>   = [];
    var _pvx:Array<Float>  = [];
    var _pvy:Array<Float>  = [];
    var _prot:Array<Float> = [];
    var _prvx:Array<Float> = [];
    var _pSprites:Array<FlxSprite> = [];

    var _items:Array<FlxText>     = [];
    var _itemBaseX:Array<Float>   = []; // Ronda 100: x fija (el nudge ya no se acumula al navegar rápido)
    var _itemBgs:Array<FlxSprite> = [];
    var _curSel:Int = 0;
    // Ronda 107: selección animada por frame (independiente de FPS) + rebote al llegar.
    var _itemHl:Array<Float> = [];
    var _selBump:Float = 0;

    var _titleTxt:FlxText;
    var _pulse:Float = 0;
    var _music:FlxSound;

    // Ronda 174: animaciones de entrada/salida por frame (sin FlxTween: no dependen del estado del globalManager).
    static inline var INTRO_INPUT:Float = 0.45;
    static inline var LEAVE_RESTART:Float = 0.7;
    static inline var LEAVE_QUIT:Float = 0.4;
    var _introT:Float = 0;
    var _leaveT:Float = -1;
    var _leaveRestart:Bool = false;
    var _titleBaseY:Float = 0;
    var _stripe:FlxSprite;
    var _hint:FlxText;
    var _flash:FlxSprite;
    var _fadeOut:FlxSprite;
    var _itemLines:Array<FlxSprite> = [];
    var _itemBgX:Array<Float> = [];
    var _parallax:chimera.ui.MenuDepth.MenuParallax; // Ronda 176

    public function new(x:Float, y:Float, cam:FlxCamera)
    {
        super();
        _cam = new FlxCamera(0, 0, FlxG.width, FlxG.height, 1);
        _cam.bgColor.alpha = 0;
        _cam.filters = [];
        FlxG.cameras.add(_cam, false);
        cameras = [_cam];
    }

    function _add(obj:flixel.FlxBasic):Void
    {
        // Asegura que todo vaya a _cam antes de añadirse
        if (Std.isOfType(obj, flixel.FlxSprite))
            cast(obj, flixel.FlxSprite).cameras = [_cam];
        else if (Std.isOfType(obj, FlxText))
            cast(obj, FlxText).cameras = [_cam];
        add(obj);
    }

    override public function create():Void
    {
        super.create();

        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        // ── Fondo centrado ─────────────────────────────────────────
        var bg = new FlxSprite();
        var bgImg = Paths.image("G-Omenu");
        if (bgImg != null)
        {
            bg.loadGraphic(bgImg);
            bg.setGraphicSize(FlxG.width, FlxG.height);
            bg.updateHitbox();
            bg.x = 0;
            bg.y = 0;
            bg.antialiasing = ClientPrefs.globalAntialiasing;
        }
        else
        {
            bg.makeGraphic(FlxG.width, FlxG.height, FlxColor.fromRGB(8, 4, 18));
        }
        bg.scrollFactor.set();
        _add(bg);
        _parallax = new chimera.ui.MenuDepth.MenuParallax(bg, 16, 10);

        // Overlay oscuro
        var ov = new FlxSprite(0, 0);
        ov.makeGraphic(FlxG.width, FlxG.height, 0xBB050210);
        ov.scrollFactor.set();
        _add(ov);

        // ── Partículas ─────────────────────────────────────────────
        for (i in 0...MAX_P)
        {
            var sz = Std.int(3 + Math.random() * 6);
            var p = new FlxSprite();
            p.makeGraphic(sz, sz, COL_MID);
            p.scrollFactor.set();
            p.alpha = 0.25 + Math.random() * 0.45;
            _add(p);
            _pSprites.push(p);
            _px.push(Math.random() * FlxG.width);
            _py.push(Math.random() * FlxG.height);
            _pvx.push((Math.random() - 0.5) * 18);
            _pvy.push(22 + Math.random() * 55);
            _prot.push(Math.random() * 360);
            _prvx.push((Math.random() - 0.5) * 90);
        }

        _add(chimera.ui.MenuDepth.vignette(0.75)); // Ronda 176

        // ── Franja bajo el título ──────────────────────────────────
        var stripeY = Std.int(FlxG.height * 0.20);
        var stripe = new FlxSprite(0, stripeY);
        stripe.makeGraphic(FlxG.width, 3, COL_ACCENT);
        stripe.scrollFactor.set();
        stripe.alpha = 0.8;
        stripe.scale.x = 0;
        _add(stripe);
        _stripe = stripe;

        // ── Título ─────────────────────────────────────────────────
        _titleTxt = new FlxText(0, 0, FlxG.width, "GAME OVER", 84);
        _titleTxt.setFormat(font, 84, FlxColor.WHITE,
            FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        _titleTxt.borderSize = 4;
        _titleTxt.scrollFactor.set();
        _titleTxt.updateHitbox();
        _titleTxt.y = stripeY - _titleTxt.height - 8;
        _titleBaseY = _titleTxt.y;
        _titleTxt.alpha = 0;
        _add(_titleTxt);

        // ── Opciones — siempre visibles desde el inicio ────────────
        var opts   = ["REINICIAR", "MENÚ PRINCIPAL"];
        var panelW = 460;
        var rowH   = 80;
        var gap    = 10;
        var totalH = opts.length * rowH + (opts.length - 1) * gap;
        var panelX = (FlxG.width  - panelW) / 2;
        var startY = stripeY + 60 + (FlxG.height - stripeY - 60 - totalH) / 2;

        for (i in 0...opts.length)
        {
            var yPos = startY + i * (rowH + gap);

            var ibg = new FlxSprite(panelX, yPos);
            ibg.makeGraphic(panelW, rowH, COL_BASE);
            ibg.scrollFactor.set();
            ibg.alpha = 0.9;  // visible desde el inicio
            _add(ibg);
            _itemBgs.push(ibg);
            _itemBgX.push(ibg.x);

            // línea acento arriba del panel
            var ln = new FlxSprite(panelX, yPos);
            ln.makeGraphic(panelW, 2, COL_ACCENT);
            ln.scrollFactor.set();
            ln.alpha = 0.6;
            _add(ln);
            _itemLines.push(ln);

            var txt = new FlxText(panelX, yPos + (rowH - 34) / 2, panelW, opts[i], 34);
            txt.setFormat(font, 34, FlxColor.WHITE,
                FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
            txt.borderSize = 3;
            txt.scrollFactor.set();
            txt.alpha = 1.0;  // siempre visible
            _add(txt);
            _items.push(txt);
            _itemBaseX.push(txt.x);
            _itemHl.push(0);
        }

        // Hint
        var hint = new FlxText(0, FlxG.height - 36, FlxG.width,
            "↑↓  NAVEGAR     ENTER  CONFIRMAR     ESC  SALIR", 15);
        hint.setFormat(font, 15, COL_ACCENT, FlxTextAlign.CENTER);
        hint.scrollFactor.set();
        hint.alpha = 0;
        _add(hint);
        _hint = hint;

        _flash = new FlxSprite(0, 0);
        _flash.makeGraphic(FlxG.width, FlxG.height, FlxColor.WHITE);
        _flash.color = 0xFFFF5070;
        _flash.scrollFactor.set();
        _flash.alpha = 0.55;
        _add(_flash);

        _fadeOut = new FlxSprite(0, 0);
        _fadeOut.makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
        _fadeOut.scrollFactor.set();
        _fadeOut.alpha = 0;
        _add(_fadeOut);

        // Aplicar selección inicial SIN tweens de alpha que interfieran
        _applySelection();
        _animateIntro();

        // ── Música ─────────────────────────────────────────────────
        // Sesión 11: sonido de muerte (deathSoundName) y música en loop (loopSoundName) de Psych; si el
        // mod no los define o no existen, se conserva el "gameover" propio de Chimera.
        var deathSnd = Paths.sound(deathSoundName);
        if (deathSnd != null) FlxG.sound.play(deathSnd, 1);
        var mp = Paths.music(loopSoundName);
        if (mp == null) mp = Paths.music("gameover");
        if (mp != null)
            _music = FlxG.sound.play(mp, 0.7, true);
        else
        {
            var sp = Paths.sound("gameover");
            if (sp != null) _music = FlxG.sound.play(sp, 0.7, false);
        }

        // Sesión 9: onGameOverStart de Psych (GameOverSubstate.create).
        chimera.backend.GameplayCallbacks.onGameOverStart();
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        _introT += elapsed;
        _animateIntro();
        _parallax.selY = chimera.ui.MenuDepth.MenuParallax.frac(_curSel, _items.length);
        _parallax.update(elapsed);

        // Pulso título
        _pulse += elapsed * 2.2;
        if (_titleTxt != null)
            _titleTxt.color = FlxColor.interpolate(
                FlxColor.WHITE,
                FlxColor.fromRGB(210, 170, 255),
                (Math.sin(_pulse) + 1) * 0.5
            );

        // Partículas — sin alloc
        for (i in 0...MAX_P)
        {
            _py[i]   += _pvy[i] * elapsed;
            _px[i]   += _pvx[i] * elapsed;
            _prot[i] += _prvx[i] * elapsed;
            if (_py[i] > FlxG.height + 10) { _py[i] = -10; _px[i] = Math.random() * FlxG.width; }
            if (_px[i] < -10)               _px[i] = FlxG.width + 10;
            if (_px[i] > FlxG.width + 10)   _px[i] = -10;
            _pSprites[i].x     = _px[i];
            _pSprites[i].y     = _py[i];
            _pSprites[i].angle = _prot[i];
        }

        _animateSelection(elapsed);

        if (_leaveT >= 0)
        {
            _animateLeave(elapsed);
            return;
        }
        if (_leaveT < -1 || _introT < INTRO_INPUT) return;

        if (FlxG.keys.justPressed.UP   || FlxG.keys.justPressed.W) _changeSelection(-1);
        if (FlxG.keys.justPressed.DOWN || FlxG.keys.justPressed.S) _changeSelection(1);
        if (FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.SPACE) _selectOption();
        if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.BACKSPACE) _quit();
    }

    static inline function _prog(t:Float, start:Float, dur:Float):Float
    {
        var p = (t - start) / dur;
        return p < 0 ? 0 : (p > 1 ? 1 : p);
    }

    /** Ronda 174: flash, título que cae con rebote, franja que se abre desde el centro, paneles alternados desde los lados. */
    function _animateIntro():Void
    {
        var t = _introT;
        if (_flash != null && _flash.alpha > 0) _flash.alpha = Math.max(0, 0.55 * (1 - _prog(t, 0, 0.5)));

        if (_titleTxt != null)
        {
            var pt = _prog(t, 0.05, 0.6);
            var drop = -140 * (1 - FlxEase.backOut(pt));
            var bob = pt >= 1 ? Math.sin(_pulse * 0.8) * 5 : 0;
            _titleTxt.y = _titleBaseY + drop + bob;
            _titleTxt.alpha = FlxEase.quadOut(pt);
            var sc = 1 + 0.35 * (1 - FlxEase.elasticOut(_prog(t, 0.05, 0.9)));
            _titleTxt.scale.set(sc, sc);
        }

        if (t > 1.3) return;
        if (_stripe != null) _stripe.scale.x = FlxEase.expoOut(_prog(t, 0.2, 0.55));

        for (i in 0..._itemBgs.length)
        {
            var p = FlxEase.backOut(_prog(t, 0.3 + i * 0.1, 0.5));
            var dir = (i % 2 == 0) ? -1 : 1;
            var off = dir * FlxG.width * 0.6 * (1 - p);
            _itemBgs[i].x = _itemBgX[i] + off;
            _itemLines[i].x = _itemBgX[i] + off;
            _items[i].x = _itemBaseX[i] + off;
            var a = _prog(t, 0.3 + i * 0.1, 0.25);
            if (_leaveT != -1) continue;
            _itemLines[i].alpha = 0.6 * a;
            _items[i].alpha = a;
        }
        if (_hint != null) _hint.alpha = 0.75 * _prog(t, 0.7, 0.4);
    }

    /** Ronda 174: el elegido parpadea y crece; el resto se desvanece. Reiniciar funde a negro. */
    function _animateLeave(elapsed:Float):Void
    {
        _leaveT += elapsed;
        var dur = _leaveRestart ? LEAVE_RESTART : LEAVE_QUIT;
        var p = _prog(_leaveT, 0, dur);
        for (i in 0..._items.length)
        {
            if (i == _curSel)
            {
                _items[i].visible = Std.int(_leaveT / 0.06) % 2 == 0;
                var sc = 1.04 + 0.12 * FlxEase.quadOut(p);
                _items[i].scale.set(sc, sc);
                _itemBgs[i].color = FlxColor.interpolate(COL_ACCENT, COL_MID, p);
            }
            else
            {
                _items[i].alpha = 1 - p;
                _itemBgs[i].alpha = 0.7 * (1 - p);
                _itemLines[i].alpha = 0.6 * (1 - p);
            }
        }
        if (_leaveRestart) _fadeOut.alpha = FlxEase.quadIn(p);
        if (p >= 1)
        {
            _leaveT = -2; // ya disparado: no repetir ni aceptar input
            if (_leaveRestart) _doRestart(); else _doQuit();
        }
    }

    function _changeSelection(change:Int):Void
    {
        _curSel = (_curSel + change + _items.length) % _items.length;
        var snd = chimera.backend.Paths.sound("scrollMenu");
        if (snd != null && change != 0) FlxG.sound.play(snd, 0.3);
        _applySelection();
    }

    function _applySelection():Void
    {
        _selBump = 1;
        for (i in 0..._items.length)
        {
            FlxTween.cancelTweensOf(_itemBgs[i]);
            FlxTween.cancelTweensOf(_items[i]);
            FlxTween.cancelTweensOf(_items[i].scale);
        }
    }

    function _animateSelection(elapsed:Float):Void
    {
        if (_leaveT != -1) return;
        var f:Float = 1 - Math.exp(-elapsed * 16);
        _selBump = Math.max(0, _selBump - elapsed * 5);
        for (i in 0..._items.length)
        {
            var t:Float = (i == _curSel) ? 1 : 0;
            var hl:Float = _itemHl[i] + (t - _itemHl[i]) * f;
            if (Math.abs(t - hl) < 0.003) hl = t;
            _itemHl[i] = hl;
            _itemBgs[i].color = FlxColor.interpolate(COL_BASE, COL_MID, hl);
            _itemBgs[i].alpha = (0.7 + 0.3 * hl) * _prog(_introT, 0.3 + i * 0.1, 0.25);
            _items[i].color = FlxColor.interpolate(FlxColor.WHITE, COL_ACCENT, hl);
            // Letra espaciada: el elegido se "abre" levemente y rebota al llegar.
            var bump:Float = (i == _curSel) ? Math.sin(_selBump * Math.PI) * 0.07 : 0;
            var sc:Float = 1 + 0.04 * hl + bump;
            _items[i].scale.set(sc, sc);
            if (_introT > 1.3) _items[i].x = _itemBaseX[i];
        }
    }

    function _selectOption():Void
    {
        switch (_curSel) { case 0: _restart(); case 1: _quit(); }
    }

    function _restart():Void
    {
        if (_leaveT != -1) return;
        _stopMusic();
        // Sesión 11: endSoundName de Psych al confirmar el reintento.
        var endSnd = Paths.music(endSoundName);
        if (endSnd != null) FlxG.sound.play(endSnd, 1);
        else
        {
            var conf = Paths.sound("confirmMenu");
            if (conf != null) FlxG.sound.play(conf, 0.7);
        }
        // Sesión 9: onGameOverConfirm(true) = reintentar (igual que Psych: al confirmar, antes del fundido).
        chimera.backend.GameplayCallbacks.onGameOverConfirm(true);
        _curSel = 0;
        _leaveRestart = true;
        _leaveT = 0;
    }

    function _doRestart():Void
    {
        if (PlayState.instance != null) PlayState.instance.resetSong();
        close();
    }

    function _quit():Void
    {
        if (_leaveT != -1) return;
        _stopMusic();
        var snd = Paths.sound("cancelMenu");
        if (snd != null) FlxG.sound.play(snd, 0.6);
        // Sesión 9: onGameOverConfirm(false) = salir al menú (igual que Psych).
        chimera.backend.GameplayCallbacks.onGameOverConfirm(false);
        _curSel = _items.length - 1;
        _leaveRestart = false;
        _leaveT = 0;
    }

    function _doQuit():Void
    {
        // Ronda 118: como Psych, vuelve a Freeplay / menú de historia sin guardar.
        if (PlayState.instance != null) PlayState.instance.exitToMenu();
        else CustomFadeTransition.fadeOutIn(0.35, 0.35, 0xFF1A0A30, function() {
            FlxG.switchState(() -> new TitleState());
        });
        close();
    }

    function _stopMusic():Void
    {
        if (_music != null) { _music.stop(); _music.destroy(); _music = null; }
    }

    override public function destroy():Void
    {
        _stopMusic();
        if (_cam != null) { FlxG.cameras.remove(_cam, true); _cam = null; }
        super.destroy();
    }
}
