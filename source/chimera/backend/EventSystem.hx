package chimera.backend;

import flixel.FlxG;
import flixel.FlxCamera;
import flixel.math.FlxMath;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import chimera.objects.Character;
import chimera.states.PlayState;
import chimera.scripts.HScriptManager;
using StringTools;

class EventSystem
{
    public static inline var STOP:String     = "Function_Stop";
    public static inline var CONTINUE:String = "Function_Continue";

    public static function triggerEvent(eventName:String, value1:String, value2:String):Void
    {
        var state:PlayState = PlayState.instance;
        if (state == null) return;

        var handled = callEventScript(eventName, value1, value2);
        if (handled) return;

        var ev = eventName.toLowerCase().trim();
        switch (ev)
        {
            case "camera zoom" | "zoomcamera":
                handleCameraZoom(state, value1, value2);

            case "screen shake" | "shakecamera":
                handleScreenShake(state, value1, value2);

            case "camera flash" | "flashcamera":
                handleCameraFlash(state, value1, value2);

            case "camera fade" | "fadecamera":
                handleCameraFade(state, value1, value2);

            case "change camera target" | "focuscamera":
                handleFocusCamera(state, value1);

            case "play animation" | "playanimation":
                handlePlayAnimation(state, value1, value2);

            case "change stage" | "changestage":
                state.changeStage(value1 != null ? StringTools.trim(value1) : "");

            case "change character" | "changecharacter":
                handleChangeCharacter(state, value1, value2);

            case "set character x" | "setcharacterx":
                handleSetCharacterPos(state, value1, value2, true);

            case "set character y" | "setcharactery":
                handleSetCharacterPos(state, value1, value2, false);

            case "change scroll speed" | "setscrollspeed":
                handleScrollSpeed(state, value1, value2);

            case "bpm change" | "changebpm":
                handleBPMChange(value1);

            case "set health" | "sethealth":
                handleSetHealth(state, value1);

            case "add health" | "addhealth":
                handleAddHealth(state, value1);

            case "add score" | "addscore":
                handleAddScore(state, value1);

            case "set combo" | "setcombo":
                handleSetCombo(state, value1);

            case "hide hud" | "hidehud":
                if (state.botplayTxt != null) state.botplayTxt.visible = false;

            case "show hud" | "showhud":

            case "end song" | "endsong":
                state.endSong();

            // V-Slice SetCameraBop: rate en beats (def. 4), intensity (def. 1).
            case "setcamerabop" | "set camera bop":
                state.camZoomingFrequency = parseFloat(value1, 4);
                state.camZoomingMult = parseFloat(value2, 1);

            case "add camera zoom" | "addcamerazoom":
                handleAddCameraZoom(state, value1, value2);

            case "set gf speed" | "setgfspeed":
                handleSetGfSpeed(state, value1);

            case "hey!" | "hey":
                handleHey(state, value1, value2);

            case "play video" | "playvideo":
                state.startVideo(value1, true);

            case "camera follow pos" | "camerafollowpos":
                handleCameraFollowPos(state, value1, value2);

            case "alt idle animation" | "altidleanimation":
                handleAltIdleAnimation(state, value1, value2);

            case "set property" | "setproperty":
                handleSetProperty(value1, value2);

            case "play sound" | "playsound":
                handlePlaySoundEvent(value1, value2);

            default:
        }
    }

    // Script de evento custom (custom_events/<EventName>.lua|hx). Devuelve true si existe y devolvió Function_Stop.

    static function callEventScript(eventName:String, value1:String, value2:String):Bool
    {
        #if HSCRIPT_ALLOWED
        var cleanName = sanitizeEventName(eventName);
        var id = "event_" + cleanName;

        if (!HScriptManager.instance.isActive(id)) return false;

        var ret = HScriptManager.instance.call(id, "onEvent", [eventName, value1, value2]);
        if (ret == STOP || ret == "Function_StopAll" || ret == "Function_StopLua") return true;

        HScriptManager.instance.call(id, "onEventPushed", [eventName, value1, value2]);
        #end
        return false;
    }

    /** Normaliza el nombre del evento al mismo ID que usa HScriptManager al cargar el script */
    public static function sanitizeEventName(name:String):String
    {
        if (name == null) return "";
        return chimera.scripts.HScriptManager.sanitizeScriptId(name.trim());
    }

    static function handleCameraZoom(state:PlayState, value1:String, value2:String):Void
    {
        var zoom     = parseFloat(value1, state.defaultCamZoom);
        var duration = parseFloat(value2, 0);
        if (duration <= 0)
        {
            state.defaultCamZoom = zoom;
            if (state.camGame != null) state.camGame.zoom = zoom;
        }
        else
        {
            // Se tweenea defaultCamZoom: con "zoom en beat" el update devuelve camGame.zoom a defaultCamZoom cada frame.
            _checkTweenOwner(state);
            if (_camZoomTween != null) _camZoomTween.cancel();
            _camZoomTween = FlxTween.num(state.defaultCamZoom, zoom, duration, {ease: FlxEase.quadOut,
                onComplete: function(_) { _camZoomTween = null; }},
                function(v:Float) {
                    state.defaultCamZoom = v;
                    // Sin "zoom en beat" el update no sigue a defaultCamZoom: aplicar directo.
                    if (!ClientPrefs.cameraZoomOnBeat && state.camGame != null) state.camGame.zoom = v;
                });
        }
    }
    static var _camZoomTween:FlxTween = null;
    static var _scrollTween:FlxTween = null;
    static var _tweenOwner:PlayState = null;
    /** Los tweens guardados pertenecen a un PlayState; en uno nuevo (el anterior ya los destruyó) se descartan. */
    static inline function _checkTweenOwner(state:PlayState):Void
    {
        if (_tweenOwner != state) { _camZoomTween = null; _scrollTween = null; _tweenOwner = state; }
    }

    static function handleScreenShake(state:PlayState, value1:String, value2:String):Void
    {
        var parts1 = value1.split(",");
        var parts2 = value2.split(",");

        // Formato Psych: value1 = "duración,intensidad" (camGame), value2 = lo mismo para camHUD; sin intensidad no hay sacudida.
        // El formato propio ("hud, intensidad" + duración en value2) empieza con un nombre de cámara, no con un número.
        if (parts1.length > 1 && !Math.isNaN(Std.parseFloat(parts1[0].trim())))
        {
            var pairs:Array<Array<String>> = [parts1, parts2];
            var cams:Array<FlxCamera> = [state.camGame, state.camHUD];
            for (i in 0...2)
            {
                var dur = Std.parseFloat(pairs[i][0].trim());
                var inten = pairs[i].length > 1 ? Std.parseFloat(pairs[i][1].trim()) : 0;
                if (Math.isNaN(dur)) dur = 0;
                if (Math.isNaN(inten)) inten = 0;
                if (dur > 0 && inten != 0 && cams[i] != null) cams[i].shake(inten, dur);
            }
            return;
        }

        var camTarget = parts1.length > 1 ? parts1[0].trim().toLowerCase() : "game";
        var intensity = parseFloat(parts1.length > 1 ? parts1[1] : parts1[0], 0.025);
        var duration  = parseFloat(parts2.length > 0 ? parts2[0] : value2, 0.5);

        var cam:FlxCamera = switch(camTarget) {
            case "hud":   state.camHUD;
            case "other": state.camOther;
            default:      state.camGame;
        };
        if (cam != null) cam.shake(intensity, duration);
    }

    static function handleCameraFlash(state:PlayState, value1:String, value2:String):Void
    {
        var color    = parseColor(value1, 0xFFFFFFFF);
        var duration = parseFloat(value2, 1.0);
        if (state.camGame != null) state.camGame.flash(color, duration);
    }

    static function handleCameraFade(state:PlayState, value1:String, value2:String):Void
    {
        var color    = parseColor(value1, 0xFF000000);
        var duration = parseFloat(value2, 1.0);
        if (state.camGame != null) state.camGame.fade(color, duration);
    }

    static function handleFocusCamera(state:PlayState, value1:String):Void
    {
        var char:Character = getCharacter(state, value1);
        if (char != null && state.camFollow != null)
        {
            var mid = char.getMidpoint();
            var stageOff:Array<Float> = getStageCameraOffset(state, value1);
            state.camFollow.setPosition(
                mid.x + char.cameraPosition[0] + stageOff[0],
                mid.y + char.cameraPosition[1] + stageOff[1]
            );
        }
    }

    static function getStageCameraOffset(state:PlayState, value1:String):Array<Float>
    {
        // Lee los campos públicos de PlayState (inicializados desde el stage y modificables por scripts, como en Psych),
        // no el JSON del stage.
        if (value1 == null) return [0.0, 0.0];
        return switch (value1.toLowerCase().trim()) {
            case "bf" | "boyfriend" | "player":    state.boyfriendCameraOffset;
            case "dad" | "opponent" | "enemy":      state.opponentCameraOffset;
            case "gf" | "girlfriend" | "spectator": state.girlfriendCameraOffset;
            default: [0.0, 0.0];
        };
    }

    static var _playAnimWarned:Map<String, Bool> = new Map();

    static function handlePlayAnimation(state:PlayState, value1:String, value2:String):Void
    {
        // Psych 'Play Animation': value1 = animación, value2 = personaje ('bf'/'boyfriend', 'gf'/'girlfriend', 1 = bf,
        // 2 = gf, otro = dad). specialAnim = true: el baile no la pisa hasta que termina.
        if (value1 == null || value1.length == 0) return;
        var target:String = (value2 == null) ? "" : value2.toLowerCase().trim();
        var char:Character = switch (target)
        {
            case "bf" | "boyfriend": state.boyfriend;
            case "gf" | "girlfriend": state.gf;
            default:
                var n = Std.parseFloat(target);
                (!Math.isNaN(n) && Math.round(n) == 1) ? state.boyfriend : ((!Math.isNaN(n) && Math.round(n) == 2) ? state.gf : state.dad);
        };
        // Si la animación no existe no se toca al personaje (Codename: FunkinSprite.playAnim sale sin hacer nada).
        // El nombre tolera mayúsculas/espacios; si no existe, avisa una vez con la lista.
        var anim = value1;
        if (char != null && !char.hasAnimation(anim)) { var m = char.findRegisteredAnimNormalized(anim); if (m != null) anim = m; }
        if (char != null && char.hasAnimation(anim))
        {
            char.playSpecialAnim(anim, true);
        }
        else if (char != null && !_playAnimWarned.exists(char.curCharacter + "|" + value1))
        {
            _playAnimWarned.set(char.curCharacter + "|" + value1, true);
            trace('[EventSystem] Play Animation: "${value1}" no existe en "${char.curCharacter}" (anims: ${char.animation.getNameList().join(", ")})');
        }
    }

    static function handleChangeCharacter(state:PlayState, value1:String, value2:String):Void
    {
        if (value2 == null || value2.length == 0) return;
        // Psych: "gf"/"girlfriend" -> gf, "dad"/"opponent" -> dad, si no parseInt (0 bf, 1 dad, 2 gf; inválido = bf).
        var char:Character = getCharacter(state, value1);
        if (char == null)
        {
            var idx:Null<Int> = Std.parseInt(value1 == null ? "" : StringTools.trim(value1));
            char = switch (idx) { case 1: state.dad; case 2: state.gf; default: state.boyfriend; };
        }
        // changeCharacterInPlace reinicia flipX/escala/offsets/capas y actualiza icono/barra; loadCharacter() directo no.
        trace('[EventSystem] Change Character grupo="' + value1 + '" -> "' + value2 + '" (actual: ' + (char != null ? char.curCharacter : 'null') + ')');
        if (char != null) state.changeCharacterInPlace(char, StringTools.trim(value2));
    }

    static function handleSetCharacterPos(state:PlayState, value1:String, value2:String, isX:Bool):Void
    {
        var char:Character = getCharacter(state, value1);
        if (char == null) return;
        var val = parseFloat(value2, 0);
        if (isX) char.x = val; else char.y = val;
    }

    // Usa PlayState.eventScrollMult (multiplicador temporal de la canción); ClientPrefs no se toca: persiste en disco.
    static function handleScrollSpeed(state:PlayState, value1:String, value2:String):Void
    {
        // Como Psych: se ignora con scroll "constant"; un tween nuevo reemplaza al anterior.
        if (Std.string(ClientPrefs.getGameplaySetting("scrolltype", "multiplicative")).toLowerCase() == "constant") return;
        var speed    = parseFloat(value1, 1.0);
        var duration = parseFloat(value2, 0);
        speed = FlxMath.bound(speed, 0.1, 6.0);
        _checkTweenOwner(state);
        if (_scrollTween != null) { _scrollTween.cancel(); _scrollTween = null; }
        if (duration <= 0)
        {
            state.eventScrollMult = speed;
        }
        else
        {
            var current:Float = state.eventScrollMult;
            _scrollTween = FlxTween.num(current, speed, duration / state.playbackRate, {ease: FlxEase.linear, onComplete: function(_) { _scrollTween = null; }},
                function(v:Float) { state.eventScrollMult = v; });
        }
    }

    /**
     * Delega en Conductor.changeBPM(), igual que el cambio de BPM por sección. Ignora valores <= 0 o no numéricos:
     * stepCrochet = 0/NaN rompe las divisiones de sustains/scroll/hit window.
     */
    static function handleBPMChange(value1:String):Void
    {
        var newBpm = parseFloat(value1, -1);
        if (newBpm <= 0)
        {
            trace('[EventSystem] BPM Change: valor real invalido "$value1", ignorado.');
            return;
        }
        chimera.backend.Conductor.changeBPM(newBpm);
    }

    static function handleSetHealth(state:PlayState, value1:String):Void
    {
        state.health = FlxMath.bound(parseFloat(value1, state.health), 0, state.maxHealth);
        state.targetHealth = state.health;
    }

    static function handleAddHealth(state:PlayState, value1:String):Void
    {
        state.targetHealth = FlxMath.bound(state.targetHealth + parseFloat(value1, 0), 0, state.maxHealth);
    }

    static function handleAddScore(state:PlayState, value1:String):Void
    {
        state.songScore += parseInt(value1, 0);
    }

    static function handleSetCombo(state:PlayState, value1:String):Void
    {
        state.combo = parseInt(value1, 0);
    }

    static function handleAddCameraZoom(state:PlayState, value1:String, value2:String):Void
    {
        if (!ClientPrefs.cameraZoomOnBeat || state.camGame == null) return;
        if (state.camGame.zoom >= 1.35) return;

        var gameZoomAdd:Float = (value1 == null || value1.trim().length == 0) ? 0.015 : parseFloat(value1, 0.015);
        var hudZoomAdd:Float  = (value2 == null || value2.trim().length == 0) ? 0.03  : parseFloat(value2, 0.03);

        state.camGame.zoom += gameZoomAdd;
        state.addHudZoomBump(hudZoomAdd);
    }

    static function handleSetGfSpeed(state:PlayState, value1:String):Void
    {
        var speed = Math.round(parseFloat(value1, 1));
        state.gfSpeed = (speed < 1) ? 1 : speed;
    }

    /**
     * "Hey!": value1 "bf"/"boyfriend"/"0" = solo bf, "gf"/"girlfriend"/"1" = solo gf, otro = ambos; value2 = s (0.6).
     * Si el personaje del slot dad es una gf (curCharacter empieza con "gf"), el saludo de gf recae en él.
     */
    static function handleHey(state:PlayState, value1:String, value2:String):Void
    {
        var who = (value1 != null) ? value1.toLowerCase().trim() : "";
        var target:Int = 2; // 2 = ambos
        switch (who)
        {
            case "bf" | "boyfriend" | "0": target = 0;
            case "gf" | "girlfriend" | "1": target = 1;
        }

        var heyDuration = parseFloat(value2, 0.6);
        if (heyDuration <= 0) heyDuration = 0.6;

        if (target != 0)
        {
            if (state.dad != null && state.dad.curCharacter != null && state.dad.curCharacter.startsWith("gf"))
            {
                state.dad.playAnim("cheer", true);
                state.dad.specialAnim = true;
                state.dad.heyTimer = heyDuration;
            }
            else if (state.gf != null)
            {
                state.gf.playAnim("cheer", true);
                state.gf.specialAnim = true;
                state.gf.heyTimer = heyDuration;
            }
        }
        if (target != 1 && state.boyfriend != null)
        {
            state.boyfriend.playAnim("hey", true);
            state.boyfriend.specialAnim = true;
            state.boyfriend.heyTimer = heyDuration;
        }
    }

    /**
     * "Camera Follow Pos": fija camFollow en (value1, value2); ambos vacíos restauran el seguimiento automático.
     * Como Psych, si solo viene un valor el otro eje va a 0. cameraFollowOverride impide que moveCameraSection la pise.
     */
    static function handleCameraFollowPos(state:PlayState, value1:String, value2:String):Void
    {
        if (state.camFollow == null) return;
        var hasX = value1 != null && value1.trim().length > 0;
        var hasY = value2 != null && value2.trim().length > 0;
        if (!hasX && !hasY)
        {
            state.cameraFollowOverride = false;
            return;
        }
        state.camFollow.x = hasX ? parseFloat(value1, 0) : 0;
        state.camFollow.y = hasY ? parseFloat(value2, 0) : 0;
        state.cameraFollowOverride = true;
    }

    static function handleAltIdleAnimation(state:PlayState, value1:String, value2:String):Void
    {
        var char:Character = state.dad;
        switch (value1 != null ? value1.toLowerCase().trim() : "")
        {
            case "gf" | "girlfriend": char = state.gf;
            case "boyfriend" | "bf": char = state.boyfriend;
            default:
                switch (parseInt(value1, 0))
                {
                    case 1: char = state.boyfriend;
                    case 2: char = state.gf;
                }
        }
        if (char != null)
        {
            char.idleSuffix = (value2 != null) ? value2 : "";
            char.recalculateDanceIdle();
        }
    }

    /**
     * "Set Property": value1 = ruta con puntos/corchetes desde PlayState.instance (p. ej. "healthBar.bounds[1]").
     * value2 pasa a Bool si es "true"/"false", a Float si parsea, si no queda String (criterio de Psych).
     */
    static function handleSetProperty(value1:String, value2:String):Void
    {
        if (value1 == null || value1.length == 0) return;
        var raw = (value2 != null) ? value2.trim() : "";
        var trueValue:Dynamic = raw;
        if (raw == "true" || raw == "false")
            trueValue = (raw == "true");
        else
        {
            var asFloat = Std.parseFloat(raw);
            if (!Math.isNaN(asFloat) && raw.length > 0) trueValue = asFloat;
        }
        if (HScriptManager.instance != null)
            HScriptManager.instance.setNestedProperty(value1, trueValue, PlayState.instance);
    }

    static function handlePlaySoundEvent(value1:String, value2:String):Void
    {
        if (value1 == null || value1.length == 0) return;
        var volume = parseFloat(value2, 1.0);
        try
        {
            var snd = chimera.backend.Paths.sound(value1);
            if (snd != null) FlxG.sound.play(snd, volume);
            else trace('[EventSystem] Play Sound: no encontrado "$value1"');
        }
        catch (e:Dynamic) { trace('[EventSystem] Play Sound error: $e'); }
    }

    static function getCharacter(state:PlayState, name:String):Character
    {
        if (name == null) return null;
        return switch (name.toLowerCase().trim()) {
            case "bf" | "boyfriend" | "player":    state.boyfriend;
            case "dad" | "opponent" | "enemy":      state.dad;
            case "gf" | "girlfriend" | "spectator": state.gf;
            default: null;
        };
    }

    static function parseFloat(value:String, defaultValue:Float):Float
    {
        if (value == null || value.length == 0) return defaultValue;
        var parsed:Float = Std.parseFloat(StringTools.trim(value));
        return Math.isNaN(parsed) ? defaultValue : parsed;
    }

    static function parseInt(value:String, defaultValue:Int):Int
    {
        if (value == null || value.length == 0) return defaultValue;
        var parsed = Std.parseInt(StringTools.trim(value));
        return parsed != null ? parsed : defaultValue;
    }

    static function parseColor(value:String, defaultValue:Int):Int
    {
        if (value == null || value.length == 0) return defaultValue;
        value = StringTools.trim(value);
        try { return flixel.util.FlxColor.fromString(value); } catch(e:Dynamic) {}
        var parsed = Std.parseInt(value);
        return parsed != null ? parsed : defaultValue;
    }
}
