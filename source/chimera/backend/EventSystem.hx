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

/**
 * EventSystem — igual a Psych Engine:
 *   1. Primero busca un script custom_events/<EventName>.lua|hx
 *   2. Si no hay script (o el script no lo maneja), ejecuta los eventos built-in
 */
class EventSystem
{
    // Retornos que un script de evento puede devolver para parar la cadena
    public static inline var STOP:String     = "Function_Stop";
    public static inline var CONTINUE:String = "Function_Continue";

    public static function triggerEvent(eventName:String, value1:String, value2:String):Void
    {
        var state:PlayState = PlayState.instance;
        if (state == null) return;

        // ── 1. Intentar script custom_events/<nombre> ──────────────────────
        var handled = callEventScript(eventName, value1, value2);
        if (handled) return;

        // ── 2. También llamar a todos los song/mod scripts via onEvent ──────
        //    (ya lo hace ModScriptManager.callEvent, pero lo replicamos aquí
        //     para que el EventSystem sea el punto único de verdad)

        // ── 3. Built-in events ─────────────────────────────────────────────
        var ev = eventName.toLowerCase().trim();
        switch (ev)
        {
            // ──── Cámara ────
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

            // ──── Personajes ────
            case "play animation" | "playanimation":
                handlePlayAnimation(state, value1, value2);

            case "change stage" | "changestage":
                // Ronda 88: Codename/Leather (Voiid Chronicles): cambio de stage en vivo
                state.changeStage(value1 != null ? StringTools.trim(value1) : "");

            case "change character" | "changecharacter":
                handleChangeCharacter(state, value1, value2);

            case "set character x" | "setcharacterx":
                handleSetCharacterPos(state, value1, value2, true);

            case "set character y" | "setcharactery":
                handleSetCharacterPos(state, value1, value2, false);

            // ──── Scroll / velocidad ────
            case "change scroll speed" | "setscrollspeed":
                handleScrollSpeed(state, value1, value2);

            // ──── BPM ────
            // Ronda 30: evento real "BPM Change" -- API real documentada
            // de Psych (catalogo real de eventos, guia de Chart JSON/
            // Conductor/BPM subida por el usuario), usado por charts
            // reales que declaran el cambio de tempo como EVENTO real
            // independiente en vez de (o ademas de) los campos reales
            // "changeBPM"/"bpm" de la seccion (ver PlayState.sectionHit(),
            // mismo fix real de esta ronda). No existia NINGUN caso real
            // para este evento -- caia al fallback real silencioso de
            // evento no reconocido, sin aplicar jamas el cambio de BPM
            // real pedido por el chart.
            case "bpm change" | "changebpm":
                handleBPMChange(value1);

            // ──── Salud ────
            case "set health" | "sethealth":
                handleSetHealth(state, value1);

            case "add health" | "addhealth":
                handleAddHealth(state, value1);

            // ──── Puntuación ────
            case "add score" | "addscore":
                handleAddScore(state, value1);

            case "set combo" | "setcombo":
                handleSetCombo(state, value1);

            // ──── HUD ────
            case "hide hud" | "hidehud":
                if (state.botplayTxt != null) state.botplayTxt.visible = false;

            case "show hud" | "showhud":
                // show HUD — handled by PlayState

            // ──── Misc ────
            case "end song" | "endsong":
                state.endSong();

            // Sesión 2026-09-20 ronda 3: 3 eventos nativos reales de Psych que
            // 6.9 daba por "confirmado correcto" pero NUNCA estaban conectados acá
            // (grep global confirmado, 0 resultados antes de este fix) -- la
            // infraestructura de consumo (hudZoomBump/addHudZoomBump, gfSpeed,
            // Character.heyTimer/specialAnim) sí existía y sí funciona, solo
            // faltaba el case real que la disparase desde el chart. Semántica
            // verificada contra el código fuente real de PlayState.hx
            // (ShadowMario/FNF-PsychEngine, triggerEvent).
            // Ronda 75: V-Slice SetCameraBop {rate (beats, def 4), intensity (def 1)} (llega así del conversor V-Slice).
            case "setcamerabop" | "set camera bop":
                state.camZoomingFrequency = parseFloat(value1, 4);
                state.camZoomingMult = parseFloat(value2, 1);

            case "add camera zoom" | "addcamerazoom":
                handleAddCameraZoom(state, value1, value2);

            case "set gf speed" | "setgfspeed":
                handleSetGfSpeed(state, value1);

            case "hey!" | "hey":
                handleHey(state, value1, value2);

            // Sesión 2026-09-20 ronda 4: evento nativo "Play Video" (Psych real,
            // reproduce un VideoSprite en mitad de canción vía chart JSON) --
            // faltaba conectarlo pese a que PlayState.startVideo() ya existe
            // completo desde ronda 3 (grep global confirmado, 0 resultados
            // antes de este fix). forMidSong=true porque este evento es, por
            // definición, un video disparado a MITAD de canción (distinto del
            // startVideo(name) manual que llaman los scripts de cutscene de
            // inicio/fin de semana, ver 6.11/6.12).
            case "play video" | "playvideo":
                state.startVideo(value1, true);

            // Sesión 2026-09-20 (ronda 9): 4 eventos nativos reales de Psych
            // que 6.9 dejaba listados como "sin verificar" (grep global
            // confirmado, 0 resultados en TODO el proyecto antes de este fix,
            // ni como case de chart -- las funciones Lua homónimas cuando
            // existen, como playSound/setProperty, son un camino distinto).
            // Semántica verificada contra el código fuente real de
            // PlayState.hx (ShadowMario/FNF-PsychEngine, triggerEvent) antes
            // de escribir, no inventada.
            case "camera follow pos" | "camerafollowpos":
                handleCameraFollowPos(state, value1, value2);

            case "alt idle animation" | "altidleanimation":
                handleAltIdleAnimation(state, value1, value2);

            case "set property" | "setproperty":
                handleSetProperty(value1, value2);

            case "play sound" | "playsound":
                handlePlaySoundEvent(value1, value2);

            default:
                // Evento desconocido — no pasa nada, el script ya tuvo su oportunidad
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  Script de evento custom  (custom_events/<EventName>.lua|hx)
    //  Devuelve true si el script existe Y devolvió Function_Stop
    // ─────────────────────────────────────────────────────────────────────────

    static function callEventScript(eventName:String, value1:String, value2:String):Bool
    {
        #if HSCRIPT_ALLOWED
        var cleanName = sanitizeEventName(eventName);
        var id = "event_" + cleanName;

        if (!HScriptManager.instance.isActive(id)) return false;

        // Llamar onEvent(name, v1, v2) en el script específico
        var ret = HScriptManager.instance.call(id, "onEvent", [eventName, value1, value2]);
        if (ret == STOP || ret == "Function_StopAll" || ret == "Function_StopLua") return true;

        // También llamar onEventPushed (compatibilidad Psych)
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

    // ─────────────────────────────────────────────────────────────────────────
    //  Handlers built-in
    // ─────────────────────────────────────────────────────────────────────────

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
            // Ronda 75: se tweenea defaultCamZoom (zoom base). Antes se tweeneaba camGame.zoom y el update, con
            // "zoom en beat", lo devolvía cada frame al defaultCamZoom viejo -> casi no se veía y saltaba al final.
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
        // value1 = intensidad, value2 = duración  ó  value1 = "game/hud/other"
        var parts1 = value1.split(",");
        var parts2 = value2.split(",");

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
        // value1: "bf" | "dad" | "gf"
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

    /**
     * Gap real confirmado (6.12, Sarvente/Repented: churchRainyErect.json/
     * churchStormy.json/churchStormyErect.json/theNothingWorld.json, los
     * 4 con camera_boyfriend/camera_opponent/camera_girlfriend != [0,0]
     * reales) — offset de cámara declarado en el JSON DEL STAGE (no del
     * personaje, ni el global boyfriendCameraOffset/etc. que los scripts
     * ya leen por su cuenta vía getProperty). El evento nativo "change
     * camera target" solo sumaba char.cameraPosition — nunca este campo
     * del stage. Stage.hx ya expone los getters reales (getBoyfriend/
     * Opponent/GirlfriendCameraOffset, default [0,0]); solo faltaba
     * consultarlos acá y en moveCameraSection (PlayState).
     */
    static function getStageCameraOffset(state:PlayState, value1:String):Array<Float>
    {
        // Ronda 37: lee los campos públicos de PlayState (inicializados desde el stage y
        // modificables por scripts, como en Psych), no el JSON del stage directo.
        if (value1 == null) return [0.0, 0.0];
        return switch (value1.toLowerCase().trim()) {
            case "bf" | "boyfriend" | "player":    state.boyfriendCameraOffset;
            case "dad" | "opponent" | "enemy":      state.opponentCameraOffset;
            case "gf" | "girlfriend" | "spectator": state.girlfriendCameraOffset;
            default: [0.0, 0.0];
        };
    }

    static function handlePlayAnimation(state:PlayState, value1:String, value2:String):Void
    {
        // Ronda 71: Psych PlayState.triggerEvent('Play Animation'): value1 = ANIMACIÓN, value2 = personaje
        // ('bf'/'boyfriend', 'gf'/'girlfriend', número 1=bf 2=gf, cualquier otro = dad) y specialAnim = true
        // (el baile no la pisa hasta que termina). Antes estaban invertidos: Garcello "cough"/"dad" no se veía.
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
        // Ronda 161: sin la animación no se toca (Codename: FunkinSprite.playAnim sale si no existe; con varios
        // personajes por lado — Rejected VIP "pico Shootin" — el principal quedaba en specialAnim sin animar).
        if (char != null && char.hasAnimation(value1))
        {
            char.playAnim(value1, true);
            char.specialAnim = true;
        }
    }

    static function handleChangeCharacter(state:PlayState, value1:String, value2:String):Void
    {
        // value1 = "bf"|"dad"|"gf", value2 = nuevo nombre del personaje
        if (value2 == null || value2.length == 0) return;
        // Ronda 98: Psych: "gf"/"girlfriend" -> gf, "dad"/"opponent" -> dad, si no parseInt (0 bf, 1 dad, 2 gf; inválido = bf).
        var char:Character = getCharacter(state, value1);
        if (char == null)
        {
            var idx:Null<Int> = Std.parseInt(value1 == null ? "" : StringTools.trim(value1));
            char = switch (idx) { case 1: state.dad; case 2: state.gf; default: state.boyfriend; };
        }
        // Antes loadCharacter() directo: no reiniciaba flipX/escala/offsets/capas -> el nuevo salía
        // volteado (isPlayer invertía sobre el flip anterior). changeCharacterInPlace limpia y actualiza icono/barra.
        if (char != null) state.changeCharacterInPlace(char, StringTools.trim(value2));
    }

    static function handleSetCharacterPos(state:PlayState, value1:String, value2:String, isX:Bool):Void
    {
        var char:Character = getCharacter(state, value1);
        if (char == null) return;
        var val = parseFloat(value2, 0);
        if (isX) char.x = val; else char.y = val;
    }

    // BUG REAL CONFIRMADO Y CORREGIDO (sesión 2026-09-20 ronda 3): esta
    // función escribía directo en ClientPrefs.gameplaySettings["scrollspeed"]
    // -- la preferencia REAL del jugador, persistida en disco (saveSettings)
    // -- así que un solo evento "Change Scroll Speed" de CUALQUIER chart
    // pisaba para siempre el scroll speed configurado por el jugador en
    // Opciones, incluso después de cerrar esa canción. PlayState.eventScrollMult
    // ya existe para esto exacto (multiplicador temporal, solo de esta
    // canción, YA consumido en el cálculo real de scrollSpeed en
    // spawnNotes/rebuildNotes -- confirmado, ver PlayState ~línea 2260/2298)
    // pero nada lo seteaba -- el bug seguía activo pese a que la
    // infraestructura del fix ya estaba escrita. Ahora sí se usa.
    static function handleScrollSpeed(state:PlayState, value1:String, value2:String):Void
    {
        // Ronda 75: como Psych: se ignora con scroll "constant"; tween lineal; un tween nuevo reemplaza al anterior.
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
            _scrollTween = FlxTween.num(current, speed, duration, {ease: FlxEase.linear, onComplete: function(_) { _scrollTween = null; }},
                function(v:Float) { state.eventScrollMult = v; });
        }
    }

    /**
     * Ronda 30: aplica un cambio de BPM real en vivo (evento "BPM Change"
     * real) -- delega directo en Conductor.changeBPM(), la MISMA funcion
     * real que ahora tambien llama PlayState.sectionHit() para el cambio
     * de BPM real declarado a nivel de seccion (changeBPM/bpm). Ambos
     * caminos reales conviven sin pisarse: si un chart real usa los dos
     * a la vez (seccion + evento con el mismo BPM real), el segundo en
     * llegar simplemente no hace nada real (Conductor.changeBPM ya deja
     * bpm/crochet/stepCrochet en el mismo valor real). Se ignora un valor
     * real invalido (<=0, no numerico) para no dejar el Conductor real en
     * un estado roto (stepCrochet=0/NaN reventaria divisiones reales en
     * TODO el gameplay -- ver Conductor.stepCrochet, usado en vivo por
     * sustains/scroll/hit window).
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

    /** "Add Camera Zoom" -- value1: incremento de camGame.zoom (default 0.015), value2: incremento de camHUD.zoom (default 0.03). Respeta ClientPrefs.cameraZoomOnBeat y el tope real 1.35, igual que el bump automático por beat. */
    static function handleAddCameraZoom(state:PlayState, value1:String, value2:String):Void
    {
        if (!ClientPrefs.cameraZoomOnBeat || state.camGame == null) return;
        if (state.camGame.zoom >= 1.35) return;

        var gameZoomAdd:Float = (value1 == null || value1.trim().length == 0) ? 0.015 : parseFloat(value1, 0.015);
        var hudZoomAdd:Float  = (value2 == null || value2.trim().length == 0) ? 0.03  : parseFloat(value2, 0.03);

        state.camGame.zoom += gameZoomAdd;
        state.addHudZoomBump(hudZoomAdd);
    }

    /** "Set GF Speed" -- value1: cada cuántos beats gf.dance() reacciona (redondeado, mínimo 1). */
    static function handleSetGfSpeed(state:PlayState, value1:String):Void
    {
        var speed = Math.round(parseFloat(value1, 1));
        state.gfSpeed = (speed < 1) ? 1 : speed;
    }

    /**
     * "Hey!" -- value1: "bf"/"boyfriend"/"0" (solo bf saluda), "gf"/"girlfriend"/"1"
     * (solo gf saluda), cualquier otra cosa/vacío (ambos saludan, comportamiento real
     * por default de Psych). value2: duración del heyTimer en segundos (default 0.6).
     * Caso especial real: si el personaje en el slot "dad" es en realidad una gf
     * (curCharacter empieza con "gf", patrón real de charts con 2 gf en escena), el
     * saludo de "gf" recae sobre ESE personaje en vez del gf normal.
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
     * "Camera Follow Pos" -- value1/value2: nueva posición x/y forzada del
     * seguimiento de cámara (camFollow, el MISMO objeto que ya mueve
     * handleFocusCamera/moveCameraSection -- no camFollowPos, que es el
     * objeto real que camGame sigue y que ya se lerpea hacia camFollow cada
     * frame en PlayState.update, así que el movimiento sigue suave sin
     * tocar nada ahí). Ambos vacíos ("", como llaman los mods reales para
     * "soltar" el control) restauran el seguimiento automático. Mientras
     * está activo, cameraFollowOverride=true evita que moveCameraSection
     * (llamado por beat/sección) pise la posición manual -- ver el campo
     * cameraFollowOverride en PlayState.hx, que ya documentaba este uso
     * exacto desde antes aunque nada lo activaba todavía.
     */
    // BUG REAL CONFIRMADO (ronda 12): comparado contra el código fuente
    // real de PlayState.hx de Psych (ShadowMario/FNF-PsychEngine, case
    // 'Camera Follow Pos', WebFetch directo) -- cuando el chart solo trae
    // UNO de los 2 valores (ej. value1 con X, value2 vacío), Psych real NO
    // mantiene la coordenada faltante en su valor actual: fuerza esa
    // coordenada a 0 igual (flValue1==null -> 0; flValue2==null -> 0; las
    // 2 siempre se escriben juntas si al menos una vino con dato). La
    // versión anterior de Chimera mantenía la coordenada sin dato en su
    // valor previo de camFollow -- diferencia real de comportamiento para
    // cualquier chart/mod que dependa de setear un solo eje a la vez
    // (ej. paneo horizontal puro, dejando Y en 0 a propósito). Corregido
    // para replicar el comportamiento real exacto.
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

    /**
     * "Alt Idle Animation" -- value1: personaje ("bf"/"boyfriend", "gf"/
     * "girlfriend", "dad"/"opponent", o "1"/"2" numérico -- default real de
     * Psych si no matchea nada: dad). value2: sufijo que se agrega a
     * "idle"/"danceLeft"/"danceRight" (ej. "-alt" -> "idle-alt"). Reusa
     * Character.idleSuffix + recalculateDanceIdle(), ya existentes y ya
     * consumidos por playAnim/danceIdle (confirmado, mismo mecanismo que
     * usa el motor para el idle normal) -- solo faltaba el case de chart
     * que los seteara.
     */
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
     * "Set Property" -- value1: ruta de campo con puntos/corchetes (ej.
     * "boyfriend.scale.x", "healthBar.bounds[1]"), value2: nuevo valor,
     * coercionado a Bool si es literalmente "true"/"false", si no a Float
     * si parsea limpio, si no queda como String -- mismo criterio real de
     * Psych (LuaUtils.setVarInArray con trueValue precalculado). Reusa
     * HScriptManager.setNestedProperty (bracket-aware, ya probado por
     * setProperty/setPropertyFromClass de la API de scripts) sobre
     * PlayState.instance como raíz, en vez de reimplementar el mismo
     * parser de rutas -- menor riesgo de un segundo bug de traversal.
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

    /**
     * "Play Sound" -- value1: nombre/ruta del sonido (Paths.sound, mismo
     * resolver real que usa la función Lua playSound), value2: volumen
     * (default 1, mismo default real de Psych cuando no se especifica).
     */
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

    // ─────────────────────────────────────────────────────────────────────────
    //  Utilidades
    // ─────────────────────────────────────────────────────────────────────────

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
