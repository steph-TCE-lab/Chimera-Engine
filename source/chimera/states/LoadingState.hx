package chimera.states;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.util.FlxTimer;
import flixel.math.FlxMath;
import chimera.backend.Paths;
import chimera.backend.Mods;
import chimera.backend.Song;
import chimera.backend.Song.SwagSong;
import chimera.backend.Conductor;
import chimera.backend.ClientPrefs;
import chimera.scripts.HScriptManager;
import sys.FileSystem;
import sys.io.File;
import haxe.Json;
using StringTools;

// ─────────────────────────────────────────────────────────────────────────────
//  Datos que el LoadingState extrae del JSON y de los scripts, y que
//  PlayState puede consultar directamente sin repetir trabajo.
// ─────────────────────────────────────────────────────────────────────────────
typedef PreloadedSongData =
{
    // assets identificados en el JSON
    var characters:Array<String>;       // player1, player2, gfVersion
    var stage:String;
    var instPath:String;
    var voicesPath:String;

    // eventos extraídos de todas las secciones
    var events:Array<SongEvent>;

    // tipos de nota usados en el chart (para pre-cargar sus scripts)
    var usedNoteTypes:Array<String>;

    // scripts encontrados y cargados
    var loadedScriptIds:Array<String>;

    // BPM changes
    var bpmChanges:Array<{step:Int, bpm:Float}>;

    // imágenes/sonidos detectados en los scripts (para pre-cachear)
    var precacheImages:Array<String>;
    var precacheSounds:Array<String>;
}

typedef SongEvent =
{
    var time:Float;
    var section:Int;
    var name:String;
    var value1:String;
    var value2:String;
    @:optional var params:Array<String>;
}

// ─────────────────────────────────────────────────────────────────────────────

class LoadingState extends MusicBeatState
{
    // Lo que el PlayState necesita saber
    public static var nextSong:SwagSong         = null;
    public static var preloadedData:PreloadedSongData = null;
    // CRÍTICO: IDs reales de scripts de canción pendientes de onCreate/
    // onCreatePost — ver comentario completo real en
    // taskLoadSongScripts. PlayState los dispara explícitamente después
    // de spawnCharacters(), cuando boyfriend/dad/gf ya existen.
    public static var pendingSongScriptOnCreates:Array<String> = [];
    // Ronda 75 (pedido r63): reinicio de la MISMA canción (pausa/Game Over). Conserva gráficos, atlas, sonidos y el
    // código ya leído/preprocesado de los shaders; solo se recrean las instancias. Se consume al empezar la carga.
    public static var isRestart:Bool = false;

    // ── UI ──
    var loadingText:FlxText;
    var statusText:FlxText;
    var progressBar:FlxSprite;
    var progressBarFill:FlxSprite;

    var dotTimer:Float  = 0;
    var dots:Int        = 0;

    // Ronda 144: estética (fondo, halo, partículas, barra suave, logo)
    var targetProgress:Float = 0;
    var shownProgress:Float = 0;
    var barFillW:Int = 1;
    var barGlow:FlxSprite;
    var percentText:FlxText;
    var halo:FlxSprite;
    var cornerLogo:FlxSprite;
    var cornerLogoY:Float = 0;
    var fxTime:Float = 0;
    var particles:Array<FlxSprite> = [];
    var pSpeed:Array<Float> = [];
    var pPhase:Array<Float> = [];
    var pBaseX:Array<Float> = [];

    // ── Pipeline de carga ──
    var tasks:Array<{label:String, fn:Void->Void}> = [];
    var taskIndex:Int   = 0;
    var taskTimer:Float = 0;
    static inline var TASK_INTERVAL:Float = 0.02; // tiempo entre tareas (segundos)

    var readyToSwitch:Bool  = false;
    var errorOccurred:Bool  = false;

    // ─────────────────────────────────────────────────────────────────────────
    override public function create():Void
    {
        super.create();

        try
        {
            buildUI();
            buildTaskPipeline();
        }
        catch(e:Dynamic)
        {
            trace('[LoadingState] Error en create(): $e');
            errorOccurred = true;
            readyToSwitch = true;
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  UI
    // ─────────────────────────────────────────────────────────────────────────

    function buildUI():Void
    {
        // Fondo
        add(new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.fromRGB(8, 8, 18)));
        buildBackdrop();

        // Líneas decorativas
        add(new FlxSprite(0, 0).makeGraphic(FlxG.width, 3, FlxColor.fromRGB(180, 80, 255)));
        add(new FlxSprite(0, FlxG.height - 3).makeGraphic(FlxG.width, 3, FlxColor.fromRGB(180, 80, 255)));

        var font     = Paths.font("RetronoidItalic");
        var safeW    = Math.max(FlxG.width, 1);
        var songName = (nextSong != null && nextSong.song != null) ? nextSong.song.toUpperCase() : "...";

        // Nombre de la canción
        var songLabel = new FlxText(0, FlxG.height * 0.35, safeW, songName, 58);
        if (font != null) songLabel.setFormat(font, 58, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.fromRGB(100, 0, 180));
        else              songLabel.setFormat(null,  58, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.fromRGB(100, 0, 180));
        songLabel.updateHitbox();
        songLabel.alpha = 0;
        add(songLabel);
        FlxTween.tween(songLabel, {y: FlxG.height * 0.33, alpha: 1}, 0.5, {ease: FlxEase.backOut});

        // Ronda 144: mod + dificultad
        try
        {
            var parts:Array<String> = [];
            var am = chimera.backend.ModContext.activeModDir;
            if (am != null && am.length > 0)
            {
                var md = Mods.getModData(am);
                parts.push((md != null && md.title != null && md.title.length > 0) ? md.title : am);
            }
            var diff = chimera.backend.CoolUtil.difficultyFromInt(PlayState.storyDifficulty);
            if (diff != null && diff.length > 0) parts.push(diff.toUpperCase());
            if (parts.length > 0)
            {
                var sub = new FlxText(0, FlxG.height * 0.33 + 70, safeW, parts.join("  ·  "), 20);
                if (font != null) sub.setFormat(font, 20, FlxColor.fromRGB(190, 160, 240), CENTER);
                else              sub.setFormat(null,  20, FlxColor.fromRGB(190, 160, 240), CENTER);
                sub.alpha = 0;
                add(sub);
                FlxTween.tween(sub, {alpha: 1}, 0.5, {startDelay: 0.15});
            }
        }
        catch (e:Dynamic) {}

        // Texto "CARGANDO..."
        loadingText = new FlxText(0, FlxG.height * 0.56, safeW, "CARGANDO", 28);
        if (font != null) loadingText.setFormat(font, 28, FlxColor.fromRGB(180, 80, 255), CENTER);
        else              loadingText.setFormat(null,  28, FlxColor.fromRGB(180, 80, 255), CENTER);
        loadingText.updateHitbox();
        add(loadingText);

        // Barra de progreso
        var barW = Std.int(safeW * 0.6);
        var barX = Std.int((safeW - barW) / 2);
        var barY = Std.int(FlxG.height * 0.64);
        progressBar     = new FlxSprite(barX - 2, barY - 2).makeGraphic(barW + 4, 12, FlxColor.fromRGB(40, 20, 70));
        progressBarFill = new FlxSprite(barX, barY).makeGraphic(barW, 8, FlxColor.fromRGB(180, 80, 255));
        progressBarFill.origin.set(0, 4);
        progressBarFill.scale.x = 0;
        barFillW = barW;
        add(progressBar);
        add(progressBarFill);
        // brillo en la punta de la barra
        try
        {
            barGlow = new FlxSprite().loadGraphic(SplashState.glowGraphic(64));
            barGlow.color = FlxColor.fromRGB(200, 140, 255);
            barGlow.blend = openfl.display.BlendMode.ADD;
            barGlow.scale.set(0.9, 0.5);
            barGlow.updateHitbox();
            barGlow.y = barY + 4 - barGlow.height / 2;
            barGlow.x = barX - barGlow.width / 2;
            add(barGlow);
        }
        catch (e:Dynamic) { barGlow = null; }
        percentText = new FlxText(barX, barY + 14, barW, "0%", 14);
        if (font != null) percentText.setFormat(font, 14, FlxColor.fromRGB(200, 170, 255), RIGHT);
        else              percentText.setFormat(null,  14, FlxColor.fromRGB(200, 170, 255), RIGHT);
        add(percentText);

        // Texto de estado (tarea actual)
        statusText = new FlxText(0, FlxG.height * 0.70, safeW, "", 16);
        if (font != null) statusText.setFormat(font, 16, FlxColor.fromRGB(100, 80, 140), CENTER);
        else              statusText.setFormat(null,  16, FlxColor.fromRGB(100, 80, 140), CENTER);
        statusText.updateHitbox();
        add(statusText);

        // Versión
        var version = new FlxText(0, FlxG.height - 28, safeW, Main.engineName + " v" + Main.engineVersion, 14);
        if (font != null) version.setFormat(font, 14, FlxColor.fromRGB(60, 60, 90), CENTER);
        else              version.setFormat(null,  14, FlxColor.fromRGB(60, 60, 90), CENTER);
        version.updateHitbox();
        add(version);

        // Ronda 97: aviso de mod pesado (Mods.analyzeCompatibility, ronda 96)
        try
        {
            var am = chimera.backend.ModContext.activeModDir;
            if (am != null && am.length > 0)
            {
                var md = Mods.getModData(am);
                if (md != null && md.heavyWarning != null)
                {
                    var hw = new FlxText(0, FlxG.height * 0.76, safeW, "Mod pesado: la carga puede tardar y puede haber tirones (detalle en el Gestor de Mods)", 16);
                    hw.setFormat(font, 16, FlxColor.fromRGB(255, 190, 90), CENTER);
                    add(hw);
                }
            }
        }
        catch (e:Dynamic) {}
    }

    function setProgress(ratio:Float):Void
    {
        // Ronda 144: la barra se anima en updateFx (antes: makeGraphic nuevo por cada tarea).
        targetProgress = FlxMath.bound(ratio, 0, 1);
    }

    /** Ronda 144: fondo del menú oscurecido con zoom lento, halo violeta, partículas que suben y logo en la esquina. */
    function buildBackdrop():Void
    {
        try
        {
            var g = Paths.image("menuI");
            if (g != null && g != Paths.getDefaultGraphic())
            {
                var bg = new FlxSprite().loadGraphic(g);
                bg.setGraphicSize(Std.int(FlxG.width * 1.08), Std.int(FlxG.height * 1.08));
                bg.updateHitbox();
                bg.screenCenter();
                bg.alpha = 0.22;
                bg.color = FlxColor.fromRGB(150, 110, 220);
                bg.antialiasing = true;
                add(bg);
                FlxTween.tween(bg.scale, {x: bg.scale.x * 1.05, y: bg.scale.y * 1.05}, 6, {type: flixel.tweens.FlxTweenType.PINGPONG, ease: FlxEase.sineInOut});
            }
        }
        catch (e:Dynamic) {}

        var glowTex = SplashState.glowGraphic(256);
        halo = new FlxSprite().loadGraphic(glowTex);
        halo.scale.set(3.2, 1.6);
        halo.updateHitbox();
        halo.screenCenter();
        halo.y = FlxG.height * 0.40 - halo.height / 2;
        halo.color = FlxColor.fromRGB(123, 44, 240);
        halo.blend = openfl.display.BlendMode.ADD;
        halo.alpha = 0.3;
        add(halo);

        var small = SplashState.glowGraphic(32);
        var count = ClientPrefs.lowQuality ? 10 : 26;
        for (i in 0...count)
        {
            var p = new FlxSprite().loadGraphic(small);
            p.blend = openfl.display.BlendMode.ADD;
            var sz = FlxG.random.float(0.15, 0.45);
            p.scale.set(sz, sz);
            p.color = FlxG.random.bool(30) ? FlxColor.WHITE : FlxColor.fromRGB(176, 124, 255);
            pBaseX.push(FlxG.random.float(0, FlxG.width));
            pSpeed.push(FlxG.random.float(25, 70));
            pPhase.push(FlxG.random.float(0, Math.PI * 2));
            p.y = FlxG.random.float(0, FlxG.height);
            p.alpha = 0;
            add(p);
            particles.push(p);
        }

        try
        {
            var lg = Paths.image("chimeraLogo");
            if (lg != null && lg != Paths.getDefaultGraphic())
            {
                cornerLogo = new FlxSprite().loadGraphic(lg);
                var ls = 78 / cornerLogo.frameHeight;
                cornerLogo.scale.set(ls, ls);
                cornerLogo.updateHitbox();
                cornerLogo.antialiasing = true;
                cornerLogo.x = FlxG.width - cornerLogo.width - 18;
                cornerLogoY = FlxG.height - cornerLogo.height - 18;
                cornerLogo.y = cornerLogoY;
                cornerLogo.alpha = 0.85;
                add(cornerLogo);
            }
        }
        catch (e:Dynamic) { cornerLogo = null; }
    }

    function updateFx(elapsed:Float):Void
    {
        fxTime += elapsed;
        shownProgress += (targetProgress - shownProgress) * Math.min(1, elapsed * 10);
        if (progressBarFill != null)
        {
            progressBarFill.scale.x = shownProgress;
            if (barGlow != null) barGlow.x = progressBarFill.x + barFillW * shownProgress - barGlow.width / 2;
        }
        if (percentText != null) percentText.text = Std.int(shownProgress * 100 + 0.5) + "%";
        if (halo != null) halo.alpha = 0.26 + 0.08 * Math.sin(fxTime * 2.2);
        if (cornerLogo != null) cornerLogo.y = cornerLogoY + Math.sin(fxTime * 1.6) * 4;
        for (i in 0...particles.length)
        {
            var p = particles[i];
            p.y -= pSpeed[i] * elapsed;
            if (p.y < -30) { p.y = FlxG.height + 10; pBaseX[i] = FlxG.random.float(0, FlxG.width); }
            p.x = pBaseX[i] + Math.sin(fxTime * 1.3 + pPhase[i]) * 14;
            var edge = FlxMath.bound(Math.min(p.y / 120, (FlxG.height - p.y) / 120), 0, 1);
            p.alpha = edge * (0.55 + 0.35 * Math.sin(fxTime * 6 + pPhase[i]));
        }
    }

    function setStatus(msg:String):Void
    {
        if (statusText != null) statusText.text = msg;
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  Pipeline de tareas (se ejecutan en cadena, una por frame)
    // ─────────────────────────────────────────────────────────────────────────

    function buildTaskPipeline():Void
    {
        tasks = [];

        // 1. Inicializar el objeto de datos precargados
        tasks.push({ label: "Preparando...", fn: taskInit });

        // 2. Leer el JSON de la canción e interpretar todo su contenido
        tasks.push({ label: "Leyendo JSON de la canción...", fn: taskReadSongJSON });

        // 3. Detectar y pre-cachear assets del JSON (inst, voces, personajes)
        tasks.push({ label: "Pre-cacheando assets de audio...", fn: taskPrecacheAudio });
        tasks.push({ label: "Pre-cacheando personajes...",      fn: taskPrecacheCharacters });

        // 4. Buscar y cargar TODOS los scripts de la carpeta de la canción
        tasks.push({ label: "Cargando scripts de canción...",  fn: taskLoadSongScripts });

        // 5. Cargar scripts de eventos y tipos de nota
        tasks.push({ label: "Cargando scripts de eventos...",  fn: taskLoadEventScripts });
        tasks.push({ label: "Cargando tipos de nota...",       fn: taskLoadNoteTypeScripts });

        // 6. Cargar script del stage
        tasks.push({ label: "Cargando script de stage...",     fn: taskLoadStageScript });

        // 7. Cargar scripts globales del mod (scripts/)
        tasks.push({ label: "Cargando scripts del mod...",     fn: taskLoadModScripts });

        // 8. Pre-cachear imágenes/sonidos que los scripts declararon
        tasks.push({ label: "Pre-cacheando recursos de scripts...", fn: taskPrecacheScriptAssets });

        // 9. Listo
        tasks.push({ label: "Preparando el escenario...", fn: taskFinish });
    }

    // ── Tarea 1 ──────────────────────────────────────────────────────────────
    function taskInit():Void
    {
        resetOnDemandCache();
        chimera.objects.Character.clearDataCache(); // Ronda 106
        // CRÍTICO: limpieza real defensiva — pedido explícito del
        // usuario (opción 1: un único mod activo a la vez durante
        // gameplay, sin mezcla real de scripts entre mods). Aunque
        // PlayState.destroy() ya llama unloadAll() en el camino normal,
        // esto protege contra cualquier camino real alternativo que lo
        // hubiera evitado (ej. un crash/salida anormal de una sesión
        // previa) — cualquier canción nueva real SIEMPRE arranca con el
        // estado de scripts completamente limpio, garantizando que
        // nunca queden activos scripts de un mod anterior.
        chimera.scripts.HScriptManager.instance.unloadAll();
        // Sesión 21: gap real confirmado -- Paths.clearStoredMemory() existía (limpia
        // atlasFramesCache/sonidos/gráficos que ya no use la canción real recién
        // terminada), pero NUNCA se llamaba desde ningún lado del motor (confirmado con
        // grep: cero llamadas fuera de su propia declaración). Sin esto, cachés reales
        // (atlas, sonidos, gráficos) de un mod anterior podían seguir vivos indefinidamente
        // durante toda la sesión del juego real, en vez de liberarse al cambiar de
        // canción/mod -- mismo espíritu real que unloadAll() de arriba, pero para el lado
        // de assets/caché en vez de scripts. Se llama ANTES de que la canción nueva
        // empiece a trackear sus propios assets reales (localTrackedAssets todavía
        // refleja la canción anterior en este punto), así que limpia lo viejo sin tocar
        // nada de lo que la canción nueva vaya a necesitar.
        var restartFast:Bool = isRestart;
        isRestart = false;
        if (!restartFast) chimera.backend.Paths.clearStoredMemory(true);
        else trace('[LoadingState] Reinicio rápido: se conserva la caché de assets');
        // Ronda 28: mismo gap real exacto que el de Paths.clearStoredMemory
        // (ronda 21), ahora confirmado en ShaderManager -- pedido implicito de
        // la guia real de estabilidad de shaders subida por el usuario
        // (PsychEngine_Lua_HScript_Shader_Stability_Guide.md, item 13:
        // "Cambio de cancion debe invalidar todos los recursos del PlayState
        // anterior"; y "septimo smoke test": cambiar de cancion NO debe dejar
        // el shader de la cancion anterior activo). ShaderManager.instance es
        // un singleton real (static var instance = new ShaderManager()) cuyo
        // Map real de shaders COMPILADOS (por id de string, ej. "S",
        // "mirrorRepeat", "bloom") persiste durante TODA la sesion del juego
        // real -- confirmado con grep: clearAll() existe pero NUNCA se
        // llamaba desde ningun lado real del motor (0 resultados fuera de su
        // propia declaracion). Bug real concreto que esto destapa: dos mods
        // reales distintos con un shader del MISMO id mostraron nombres
        // genericos identicos (confirmado en ronda 27: "mirrorRepeat",
        // "BarrelBlurEffect", "MirrorEffect" se repiten IGUALES en
        // fanchartlar2, rejVIP, rivalry y Wii-Funkim-bside, cada uno con su
        // propio .frag real en su carpeta mods/<mod>/shaders/) -- shaders.
        // exists(id) real devuelve true si ESE id ya se compilo alguna vez en
        // la sesion (de CUALQUIER mod anterior), asi que initLuaShader(id)
        // del mod nuevo real NUNCA vuelve a leer/compilar su propio .frag:
        // reutiliza en silencio el shader real YA COMPILADO del mod anterior
        // (distinto GLSL real, mismo id) sin ningun error visible -- efecto
        // real: shader "equivocado" o desactualizado en pantalla, mismo
        // sintoma general reportado antes ("shader que no se ve bien/no
        // cubre lo que deberia") sin necesitar que nada tire excepcion.
        // Se limpia ANTES de que la cancion/mod nuevo cargue su propio S.frag
        // nativo (spawnCharacters(), PlayState.hx linea ~604) o cualquier
        // shader real de mod via initLuaShader/loadShader -- mismo momento
        // real que Paths.clearStoredMemory() de arriba, mismo criterio.
        if (restartFast) chimera.backend.ShaderManager.instance.clearInstancesOnly();
        else chimera.backend.ShaderManager.instance.clearAll();

        preloadedData = {
            characters:      [],
            stage:           "stage",
            instPath:        "",
            voicesPath:      "",
            events:          [],
            usedNoteTypes:   [],
            loadedScriptIds: [],
            bpmChanges:      [],
            precacheImages:  [],
            precacheSounds:  []
        };
    }

    // ── Tarea 2: leer JSON ────────────────────────────────────────────────────
    /** Ronda 106: personajes destino de eventos "Change Character" de la canción en carga. */
    public static var changeCharTargets:Array<String> = [];

    function taskReadSongJSON():Void
    {
        if (nextSong == null) return;

        var song = nextSong;

        // ── Personajes ──
        if (song.player1   != null) preloadedData.characters.push(song.player1);
        if (song.player2   != null) preloadedData.characters.push(song.player2);
        if (song.gfVersion != null) preloadedData.characters.push(song.gfVersion);
        // Ronda 98: como Psych (eventPushed -> addCharacterToList), precachear los personajes de
        // "Change Character" para que el cambio no congele el juego al cargar el atlas en caliente.
        try
        {
            var evs:Array<Dynamic> = song.events;
            if (evs != null)
                for (ev in evs)
                {
                    var list:Array<Dynamic> = (ev != null && ev.length > 1) ? ev[1] : null;
                    if (list == null) continue;
                    for (e in list)
                    {
                        if (e == null || e.length < 3 || Std.string(e[0]) != "Change Character") continue;
                        var n:String = StringTools.trim(Std.string(e[2]));
                        if (n.length > 0 && preloadedData.characters.indexOf(n) < 0 && preloadedData.characters.length < 12)
                            preloadedData.characters.push(n);
                    }
                }
        }
        catch (e:Dynamic) { trace('[LoadingState] Error leyendo Change Character: $e'); }

        // ── Stage ──
        preloadedData.stage = (song.stage != null && song.stage != "") ? song.stage : "stage";

        // ── Rutas de audio ──
        var songFmt = Paths.formatToSongPath(song.song);
        preloadedData.instPath   = 'songs/$songFmt/Inst';
        preloadedData.voicesPath = song.needsVoices ? 'songs/$songFmt/Voices' : "";

        // ── BPM changes y eventos de todas las secciones ──
        if (song.notes != null)
        {
            var curBPM     = song.bpm;
            var totalSteps = 0;

            for (secIdx in 0...song.notes.length)
            {
                var sec = song.notes[secIdx];
                if (sec == null) continue;

                // BPM change
                if (sec.changeBPM == true && sec.bpm != null && sec.bpm != curBPM)
                {
                    curBPM = sec.bpm;
                    preloadedData.bpmChanges.push({ step: totalSteps, bpm: curBPM });
                }

                var sectionBeats = (sec.sectionBeats != null) ? sec.sectionBeats : 4;
                totalSteps += sectionBeats * 4;

                // Eventos embebidos en la sección
                var rawEvents:Array<Dynamic> = Reflect.getProperty(sec, "sectionEvents");
                if (rawEvents != null)
                {
                    for (ev in rawEvents)
                    {
                        if (ev == null || ev.length < 1) continue;
                        // Calcular tiempo del evento a partir del tiempo de la primera nota o del inicio de sección
                        var evTime:Float = (ev.length >= 4 && ev[3] != null) ? ev[3] : 0;
                        // Parámetros reales: todo entre el nombre (índice 0)
                        // y el timestamp final (índice 3), sin truncar a 2 —
                        // formato real de Codename puede usar más valores.
                        var allParams:Array<String> = [];
                        var paramEnd = Std.int(Math.min(ev.length, 3));
                        for (i in 1...paramEnd) allParams.push(Std.string(ev[i]));
                        preloadedData.events.push({
                            time:    evTime,
                            section: secIdx,
                            name:    Std.string(ev[0]),
                            value1:  allParams.length > 0 ? allParams[0] : "",
                            value2:  allParams.length > 1 ? allParams[1] : "",
                            params:  allParams
                        });
                    }
                }

                // Eventos en formato alternativo (campo "events" del JSON de Psych)
                var rawEvents2:Array<Dynamic> = Reflect.getProperty(sec, "events");
                if (rawEvents2 != null)
                {
                    for (ev in rawEvents2)
                    {
                        if (ev == null || ev.length < 2) continue;
                        var allParams2:Array<String> = [];
                        for (i in 2...ev.length) allParams2.push(Std.string(ev[i]));
                        preloadedData.events.push({
                            time:    ev[0] != null ? ev[0] : 0,
                            section: secIdx,
                            name:    Std.string(ev[1]),
                            value1:  allParams2.length > 0 ? allParams2[0] : "",
                            value2:  allParams2.length > 1 ? allParams2[1] : "",
                            params:  allParams2
                        });
                    }
                }

                // Recolectar noteTypes usados en este chart
                var rawNotes:Array<Dynamic> = sec.sectionNotes;
                if (rawNotes != null)
                {
                    for (n in rawNotes)
                    {
                        if (n == null || n.length < 4) continue;
                        var nt:String = n[3] != null ? Std.string(n[3]) : "";
                        if (nt.length > 0 && nt != "Normal" && !preloadedData.usedNoteTypes.contains(nt))
                            preloadedData.usedNoteTypes.push(nt);
                    }
                }
            }
        }

        // ── Formato de eventos "raíz por tiempo" (V-Slice/Codename) ──
        // [[strumTime, [[nombre,v1,v2], ...]], ...] a nivel SONG.events,
        // fuera de las secciones — faltaba por completo acá, así que
        // charts reales que solo usan este formato (confirmado con
        // Rivalry) siempre daban "0 eventos leídos", y el filtro de
        // "cargar solo los eventos que el chart realmente usa" no tenía
        // nada que filtrar, cayendo a cargar TODOS los archivos de
        // custom_events/ como si ninguno estuviera identificado.
        if (song.events != null)
        {
            for (entry in song.events)
            {
                var arr:Array<Dynamic> = cast entry;
                if (arr == null || arr.length < 2) continue;
                var time:Float = Std.parseFloat(Std.string(arr[0]));
                if (Math.isNaN(time)) time = 0;
                var rawList:Array<Dynamic> = cast arr[1];
                if (rawList == null) continue;
                for (ev in rawList)
                {
                    var evArr:Array<Dynamic> = cast ev;
                    if (evArr == null || evArr.length < 1) continue;
                    var allParams3:Array<String> = [];
                    for (i in 1...evArr.length) allParams3.push(Std.string(evArr[i]));
                    preloadedData.events.push({
                        time: time,
                        section: -1,
                        name: Std.string(evArr[0]),
                        value1: allParams3.length > 0 ? allParams3[0] : "",
                        value2: allParams3.length > 1 ? allParams3[1] : "",
                        params: allParams3
                    });
                }
            }
        }

        // ── Leer también el events.json separado si existe ──
        tryLoadSeparateEventsJSON(song.song);

        // Ronda 106: destinos de "Change Character" de TODOS los eventos (secciones viejas, song.events y events.json).
        // PlayState los pre-crea (ver PlayState.prewarmChangeCharacters) y acá se precachea su atlas.
        changeCharTargets = [];
        for (ev in preloadedData.events)
        {
            if (ev == null || ev.name != "Change Character") continue;
            var n:String = (ev.value2 != null) ? StringTools.trim(ev.value2) : "";
            if (n.length > 0 && changeCharTargets.indexOf(n) < 0) changeCharTargets.push(n);
        }
        for (n in changeCharTargets)
            if (preloadedData.characters.indexOf(n) < 0 && preloadedData.characters.length < 16) preloadedData.characters.push(n);

        trace('[LoadingState] JSON leído: ${preloadedData.events.length} evento(s), ${preloadedData.bpmChanges.length} cambio(s) de BPM');
    }

    /** Algunos mods guardan los eventos en un archivo aparte (events.json) */
    function tryLoadSeparateEventsJSON(songName:String):Void
    {
        var songFmt  = Paths.formatToSongPath(songName);
        var activeModDir = chimera.backend.ModContext.activeModDir;
        var candidates = [
            Paths.modFolderPath('songs/$songFmt/events.json', activeModDir),
            Paths.getPreloadPath('songs/$songFmt/events.json'),
            Paths.modFolderPath('songs/$songFmt/Events.json', activeModDir),
            Paths.getPreloadPath('songs/$songFmt/Events.json'),
            Paths.modFolderPath('data/$songFmt/events.json', activeModDir),
            Paths.getPreloadPath('data/$songFmt/events.json'),
            Paths.modFolderPath('data/$songFmt/Events.json', activeModDir),
            Paths.getPreloadPath('data/$songFmt/Events.json')
        ];
        for (path in candidates)
        {
            if (path == null || !FileSystem.exists(path)) continue;
            try
            {
                var content = File.getContent(path);
                var data:Dynamic = Json.parse(content);
                var evList:Array<Dynamic> = null;

                // Formato Psych: { events: [[time, [[name,v1,v2], ...]]] }
                if (Reflect.hasField(data, "events"))
                    evList = cast data.events;
                // Sesión 16: bug real confirmado con events.json real de
                // Wii-Funkim-bside/data/boxing-match (decenas de eventos reales:
                // Camera Zoom, ChromBeat, mirrorZoom, Better Cinematics, etc.) -- viene
                // envuelto en "song" (mismo wrapper que el .json principal de la
                // canción), NO plano. Sin este caso, Reflect.hasField(data,"events")
                // daba false y se leían 0 eventos SIEMPRE para este formato, aunque el
                // archivo tuviera contenido real -- rompiendo en silencio todos los
                // efectos de cámara/shader de la canción (incluye casos como el shader
                // "FadeScreenOut" disparado desde Lua en curStep==2 sin evento real de
                // chart que lo revierta después -> pantalla tapada el resto de la canción).
                else if (Reflect.hasField(data, "song") && data.song != null && Reflect.hasField(data.song, "events"))
                    evList = cast data.song.events;
                // Formato simple: array directo
                else if (Std.isOfType(data, Array))
                    evList = cast data;

                if (evList != null)
                {
                    for (entry in evList)
                    {
                        if (entry == null) continue;
                        var time:Float = 0;
                        var evName  = "";
                        var v1 = "";
                        var v2 = "";

                        if (Std.isOfType(entry, Array))
                        {
                            var arr:Array<Dynamic> = cast entry;
                            time = arr.length > 0 && arr[0] != null ? arr[0] : 0;
                            if (arr.length > 1 && Std.isOfType(arr[1], Array))
                            {
                                var inner:Array<Dynamic> = cast arr[1];
                                for (ie in inner)
                                {
                                    if (ie == null || ie.length < 1) continue;
                                    var allParams4:Array<String> = [];
                                    for (i in 1...ie.length) allParams4.push(Std.string(ie[i]));
                                    preloadedData.events.push({
                                        time:    time,
                                        section: -1,
                                        name:    Std.string(ie[0]),
                                        value1:  allParams4.length > 0 ? allParams4[0] : "",
                                        value2:  allParams4.length > 1 ? allParams4[1] : "",
                                        params:  allParams4
                                    });
                                }
                                continue;
                            }
                            evName = arr.length > 1 ? Std.string(arr[1]) : "";
                            v1     = arr.length > 2 ? Std.string(arr[2]) : "";
                            v2     = arr.length > 3 ? Std.string(arr[3]) : "";
                        }
                        else
                        {
                            time   = Reflect.hasField(entry, "time")   ? entry.time   : 0;
                            evName = Reflect.hasField(entry, "name")   ? entry.name   : "";
                            v1     = Reflect.hasField(entry, "value1") ? entry.value1 : "";
                            v2     = Reflect.hasField(entry, "value2") ? entry.value2 : "";
                        }

                        if (evName.length > 0)
                            preloadedData.events.push({ time: time, section: -1, name: evName, value1: v1, value2: v2, params: [v1, v2] });
                    }
                }
                trace('[LoadingState] events.json cargado desde $path');
                return;
            }
            catch(e:Dynamic) { trace('[LoadingState] Error leyendo events.json: $e'); }
        }
    }

    // ── Tarea 3: pre-cachear audio ────────────────────────────────────────────
    function taskPrecacheAudio():Void
    {
        if (nextSong == null) return;
        try { Paths.inst(nextSong.song);    } catch(e:Dynamic) {}
        try { if (nextSong.needsVoices) Paths.voices(nextSong.song); } catch(e:Dynamic) {}
    }

    // ── Tarea 4: pre-cachear personajes ──────────────────────────────────────
    function taskPrecacheCharacters():Void
    {
        for (char in preloadedData.characters)
        {
            if (char == null || char.length == 0) continue;
            // Ronda 55u: usar el image/tex del JSON (mismo criterio que Character.loadCharacter). Antes se
            // precacheaba 'characters/<nombre>': si el JSON apunta a otra textura (Girl's Night:
            // gf_sprinklezV2 -> characters/ChibiGF-V2) no se precacheaba nada y salía "Imagen no encontrada".
            var tex:String = char;
            try
            {
                var data = chimera.objects.Character.getCharacterDataPublic(char);
                if (data != null)
                {
                    if (data.tex != null && data.tex.length > 0) tex = data.tex;
                    else if (data.image != null && data.image.length > 0) tex = data.image;
                }
            }
            catch(e:Dynamic) {}
            var texPath:String = tex.startsWith("characters/") ? tex : 'characters/$tex';
            var modDir:String = chimera.backend.ModContext.activeModDir;
            try
            {
                var atlas = Paths.getSparrowAtlas(texPath, null, modDir);
                // Mismos argumentos que Character.loadCharacter -> hit en sparrowArgsCache al spawnear.
                if (atlas == null) atlas = Paths.getSparrowAtlas(tex, null, modDir);
            }
            catch(e:Dynamic) {}
        }
    }

    // ── Tarea 5: scripts de la canción ───────────────────────────────────────
    /**
     * Busca TODOS los archivos .lua y .hx dentro de la carpeta de la canción,
     * en TODOS los mods activos, y los carga.
     * Carpetas buscadas (en orden de prioridad):
     *   mods/<moddir>/songs/<songname>/
     *   assets/data/songs/<songname>/
     */
    function taskLoadSongScripts():Void
    {
        if (nextSong == null) return;

        var songFmt = Paths.formatToSongPath(nextSong.song);

        // Ronda 88: canción de Codename -> ScriptPack de Codename (songs/*.hx, songs/<Canción>/scripts, stage, eventos)
        chimera.codename.CnScriptPack.current = null;
        chimera.codename.CnGame.current = null;
        chimera.codename.CnStatics.CnPlayState.SONG = null;
        try { loadCodenameSongScripts(songFmt); }
        catch (e:Dynamic) { trace('[LoadingState] Error cargando scripts de Codename: $e'); }

        // Construir lista de carpetas a escanear
        var folders:Array<String> = [];

        // Solo el mod activo (ModContext) — antes se recorrían TODOS los
        // mods instalados en mods/, lo cual además de ser más lento con
        // varios mods grandes presentes, corría el riesgo real de mezclar
        // scripts de un mod ajeno con el gameplay de otro (dos mods
        // distintos definiendo el mismo nombre de archivo con
        // comportamiento diferente).
        for (mod in chimera.backend.ModContext.getRelevantMods())
        {
            var pData = Mods.getModsFolder() + mod + '/data/$songFmt/';
            if (FileSystem.exists(pData)) folders.push(pData);
            var pSongs = Mods.getModsFolder() + mod + '/songs/$songFmt/';
            if (FileSystem.exists(pSongs)) folders.push(pSongs);
        }
        // Luego la carpeta base del juego
        var baseDataPath = Paths.getPreloadPath('data/$songFmt/');
        if (FileSystem.exists(baseDataPath)) folders.push(baseDataPath);
        var basePath = Paths.getPreloadPath('songs/$songFmt/');
        if (FileSystem.exists(basePath)) folders.push(basePath);

        var loaded:Array<String> = [];

        for (folder in folders)
        {
            try
            {
                var files = FileSystem.readDirectory(folder);
                for (file in files)
                {
                    var lowerFile = file.toLowerCase();
                    var isLua = lowerFile.endsWith(".lua");
                    var isHx  = lowerFile.endsWith(".hx");
                    if (!isLua && !isHx) continue;

                    var fullPath = folder + file;
                    var name     = file.substr(0, file.length - (isLua ? 4 : 3));
                    var id       = "song_" + HScriptManager.sanitizeScriptId(songFmt)
                                 + "_" + HScriptManager.sanitizeScriptId(name);

                    if (HScriptManager.instance.isActive(id)) continue;

                    // CRÍTICO: bug real de motor definitivo confirmado
                    // con certeza matemática — mismo patrón real ya
                    // corregido para note types (sesión anterior), ahora
                    // aplicado a scripts de canción. onCreate/onCreatePost
                    // se disparaban DENTRO de LoadingState (que corre
                    // completo ANTES de que PlayState.spawnCharacters()
                    // exista), así que cualquier script real que
                    // dependiera de boyfriend/dad/gf ya creados fallaba
                    // siempre con "nil value" (confirmado con evidencia
                    // real exacta: Rival fix Shaders.lua real,
                    // getProperty("boyfriend.x") devolvía nil). Se
                    // difiere con callOnCreate=false — PlayState dispara
                    // onCreate/onCreatePost explícitamente DESPUÉS de
                    // spawnCharacters() (ver PlayState.hx,
                    // pendingSongScriptOnCreates).
                    var ok = HScriptManager.instance.loadScript(id, fullPath, false);
                    if (ok)
                    {
                        loaded.push(id);
                        preloadedData.loadedScriptIds.push(id);
                        pendingSongScriptOnCreates.push(id);
                        trace('[LoadingState] Script cargado: $id  ($fullPath)');
                    }
                    else
                    {
                        trace('[LoadingState] Fallo al cargar: $fullPath');
                    }
                }
            }
            catch(e:Dynamic) { trace('[LoadingState] Error escaneando $folder: $e'); }
        }

        trace('[LoadingState] ${loaded.length} script(s) de canción cargados.');
    }

    /** Ronda 88: scripts de Codename de la canción (en el orden de Codename) dentro de un CnScriptPack. */
    function loadCodenameSongScripts(songFmt:String):Void
    {
        var mod = chimera.backend.ModContext.activeModDir;
        var rel = chimera.backend.Song.codenameSongRel(songFmt, mod);
        if (rel == null || mod == null) return;

        var pack = new chimera.codename.CnScriptPack();
        var diff = PlayState.difficultyName != null && PlayState.difficultyName.length > 0 ? PlayState.difficultyName : "normal";
        var song:Dynamic = chimera.codename.CnStatics.CnPlayState.buildSong(songFmt, diff);
        chimera.codename.CnStatics.CnPlayState.SONG = song;
        var sides:Array<Int> = [];
        var rawSides:Array<Dynamic> = Reflect.field(nextSong, "codenameStrumSides");
        if (rawSides != null) for (x in rawSides) sides.push(Std.int(x));
        var game = new chimera.codename.CnGame(null, pack, sides);
        pack.game = game;

        var names:Array<String> = [];
        var evs:Array<Dynamic> = (song != null && song.events != null) ? song.events : [];
        for (e in evs)
        {
            if (e == null) continue;
            var n = Std.string(e.name);
            if (!names.contains(n)) names.push(n);
            game.events.push({name: e.name, time: e.time, params: e.params != null ? e.params : []});
        }
        game.events.sort(function(a, b) { var ta:Float = a.time, tb:Float = b.time; return ta < tb ? 1 : (ta > tb ? -1 : 0); });

        // Reemplazos nativos de Chimera: modchart.xml (VCModchart) y multikey (motor).
        pack.skipFiles = ["vcModcharts.hx", "modchartManager.hx", "multikey.hx", "controlsCheck.hx", "characterAndStageChanges.hx", "Set Key Count.hx"];
        pack.installSkippedShims();

        var mgr = HScriptManager.instance;
        var nts:Array<String> = [];
        var rawNts:Array<Dynamic> = (song != null && song.noteTypes != null) ? song.noteTypes : [];
        for (x in rawNts) if (x != null) nts.push(Std.string(x));
        var files = chimera.codename.CnScriptPack.collectSongScripts(mod, rel, nextSong.stage, names, nts);
        var loaded = 0;
        for (f in files)
        {
            if (pack.isSkipped(f)) { trace('[LoadingState] Codename: $f reemplazado por Chimera (nativo)'); continue; }
            var relPath = StringTools.replace(f, Mods.getModsFolder(), "");
            var id = "cn_" + HScriptManager.sanitizeScriptId(relPath);
            if (mgr.loadCodenameScript(id, f, pack))
            {
                loaded++;
                preloadedData.loadedScriptIds.push(id);
                pendingSongScriptOnCreates.push(id);
            }
            else trace('[LoadingState] Codename: fallo al cargar $f');
        }
        mgr.importingCodenameDone(pack);
        trace('[LoadingState] Codename: $loaded script(s) de canción (${files.length} encontrados, ${game.events.length} eventos)');
    }

    // ── Tarea 6: scripts de eventos ──────────────────────────────────────────
    /**
     * Busca y carga el script real de UN evento específico, por nombre —
     * pedido explícito del usuario: cambiar de precarga completa en
     * LoadingState (aunque ya filtrada a "solo lo que el chart usa") a
     * carga 100% lazy real durante gameplay, mismo patrón real confirmado
     * de Psych Engine ("apenas un script lo diga" — la primera vez que
     * el evento real aparece, no antes). Devuelve true si se encontró y
     * cargó (o ya estaba activo), false si no existe ningún archivo real
     * para ese nombre (en cuyo caso probablemente sea un evento built-in).
     * Misma lógica de matching real de 3 pasadas (exacto, normalizado,
     * por prefijo) que ya teníamos, ahora reutilizable.
     */
    /**
     * Ronda 47: los scripts de eventos se cargan LAZY (pedido del usuario), pero Psych real los
     * carga en PlayState.create() y por lo tanto reciben onCreate, onCreatePost, onCountdownStarted
     * y onSongStart. Cargados a mitad de canción se perdían esos callbacks: p.ej. Cinematics.lua
     * guarda initialStrumY en onCountdownStarted (quedaba 0 -> las flechas volvían a y=0) y crea
     * sus barras en onCreatePost (diferido 1 frame -> el primer evento no las encontraba).
     * Acá se re-entregan en orden y SINCRÓNICAMENTE los callbacks que ya pasaron.
     */
    static function _loadEventScriptLate(id:String, path:String):Void
    {
        var ps = chimera.states.PlayState.instance;
        if (ps == null) { HScriptManager.instance.loadScript(id, path); return; }
        var mgr = HScriptManager.instance;
        if (!mgr.loadScript(id, path, false) || !mgr.isActive(id)) return;
        try { mgr.call(id, "onCreate", HScriptManager.EMPTY_ARGS); } catch (e:Dynamic) { trace('[LoadingState] onCreate tardío de $id: $e'); }
        try { mgr.call(id, "onCreatePost", HScriptManager.EMPTY_ARGS); } catch (e:Dynamic) { trace('[LoadingState] onCreatePost tardío de $id: $e'); }
        if (ps.hasStartedCountdown())
            try { mgr.call(id, "onCountdownStarted", HScriptManager.EMPTY_ARGS); } catch (e:Dynamic) {}
        if (ps.hasSongStarted())
            try { mgr.call(id, "onSongStart", HScriptManager.EMPTY_ARGS); } catch (e:Dynamic) {}
    }

    // Ronda 96: caché negativa de la carga ON-DEMAND. Antes, cada disparo de un evento sin script propio
    // (nativo o manejado por onEvent de otro script: Cage Fight "mirrorbump" x756) y cada nota de un tipo sin
    // script ("No Animation", voidmatt "default" x19274) volvía a sondear el disco (exists x variantes + readDirectory)
    // en pleno gameplay / armado del chart. Se limpia al empezar cada carga (taskInit).
    static var _onDemandMissing:Map<String, Bool> = new Map();

    public static function resetOnDemandCache():Void
        _onDemandMissing = new Map();

    public static function loadEventScriptOnDemand(eventName:String):Bool
    {
        if (eventName == null || eventName.length == 0) return false;
        var id = "event_" + HScriptManager.sanitizeScriptId(eventName);
        if (HScriptManager.instance.isActive(id)) return true;
        if (_onDemandMissing.exists(id)) return false;

        var folders = buildFolderList(['events/', 'scripts/events/', 'custom_events/']);
        var variants = buildNameVariants(eventName);

        for (folder in folders)
        {
            var folderFull = folder.endsWith("/") ? folder : folder + "/";
            if (!FileSystem.exists(folderFull)) continue;

            for (variant in variants)
            {
                for (ext in [".hx", ".lua"])
                {
                    var path = folderFull + variant + ext;
                    if (FileSystem.exists(path))
                    {
                        _loadEventScriptLate(id, path);
                        trace('[LoadingState] Event script cargado ON-DEMAND real: $id <- $path');
                        break;
                    }
                }
                if (HScriptManager.instance.isActive(id)) break;
            }
            if (HScriptManager.instance.isActive(id)) break;

            if (!HScriptManager.instance.isActive(id))
            {
                try
                {
                    var targetId = HScriptManager.sanitizeScriptId(eventName);
                    for (file in FileSystem.readDirectory(folderFull))
                    {
                        var lowerFile = file.toLowerCase();
                        var isLua = lowerFile.endsWith(".lua");
                        var isHx  = lowerFile.endsWith(".hx");
                        if (!isLua && !isHx) continue;
                        var fname = file.substr(0, file.length - (isLua ? 4 : 3));
                        if (HScriptManager.sanitizeScriptId(fname) == targetId)
                        {
                            _loadEventScriptLate(id, folderFull + file);
                            trace('[LoadingState] Event cargado ON-DEMAND (match normalizado) real: $id <- ${folderFull}${file}');
                            break;
                        }
                    }
                }
                catch(e:Dynamic) {}
            }
            if (HScriptManager.instance.isActive(id)) break;

            if (!HScriptManager.instance.isActive(id))
            {
                try
                {
                    var rawPrefix = eventName;
                    var sepIdx = -1;
                    for (sep in ["-", "_", " "])
                    {
                        var idx = rawPrefix.indexOf(sep);
                        if (idx > 0 && (sepIdx == -1 || idx < sepIdx)) sepIdx = idx;
                    }
                    if (sepIdx > 0)
                    {
                        var prefixTargetId = HScriptManager.sanitizeScriptId(rawPrefix.substr(0, sepIdx));
                        for (file in FileSystem.readDirectory(folderFull))
                        {
                            var lowerFile = file.toLowerCase();
                            var isLua = lowerFile.endsWith(".lua");
                            var isHx  = lowerFile.endsWith(".hx");
                            if (!isLua && !isHx) continue;
                            var fname = file.substr(0, file.length - (isLua ? 4 : 3));
                            if (HScriptManager.sanitizeScriptId(fname) == prefixTargetId)
                            {
                                _loadEventScriptLate(id, folderFull + file);
                                trace('[LoadingState] Event cargado ON-DEMAND (match por prefijo real "${rawPrefix.substr(0, sepIdx)}"): $id <- ${folderFull}${file}');
                                break;
                            }
                        }
                    }
                }
                catch(e:Dynamic) {}
            }
            if (HScriptManager.instance.isActive(id)) break;
        }

        if (!HScriptManager.instance.isActive(id)) _onDemandMissing.set(id, true);
        return HScriptManager.instance.isActive(id);
    }

    /**
     * Misma idea real que loadEventScriptOnDemand, pero para note types —
     * llamada la primera vez que una nota real de ese tipo aparece en
     * gameplay (goodNoteHit/noteMiss/spawn), no de antemano.
     */
    // CRÍTICO: bug real de motor confirmado (no del script del mod) —
    // introducido indirectamente por la carga lazy de note types.
    // onCreate() de un note type se disparaba a MITAD de la
    // construcción del chart (unspawnNotes real todavía incompleto en
    // ese momento), rompiendo cualquier note type real que escanee
    // unspawnNotes completo desde su onCreate (confirmado con
    // evidencia real: sr2.lua/SwordRiv.lua — "echos[slashmatts]"
    // quedaba nil porque el for de onCreate solo veía las notas ya
    // construidas hasta ese punto exacto del loop). Se registran los
    // IDs reales pendientes de onCreate acá, y se disparan recién
    // cuando el chart completo ya está armado (ver
    // PlayState.flushPendingNoteTypeOnCreates, llamado al final de la
    // construcción del chart).
    public static var pendingNoteTypeOnCreates:Array<String> = [];

    public static function loadNoteTypeScriptOnDemand(noteType:String):Bool
    {
        if (noteType == null || noteType.length == 0 || noteType == "Normal") return false;
        var id = "notetype_" + HScriptManager.sanitizeScriptId(noteType);
        if (_onDemandMissing.exists(id)) return false;
        if (HScriptManager.instance.isActive(id))
        {
            // Ya activo real — puede ser porque ya se cargó (con
            // onCreate diferido pendiente todavía) o porque ya se
            // disparó todo. En cualquier caso no hay nada más que
            // hacer acá, el flush real se encarga de no duplicar.
            return true;
        }

        var folders = buildFolderList(['notetypes/', 'scripts/notetypes/', 'custom_notetypes/']);
        var variants = buildNameVariants(noteType);

        for (folder in folders)
        {
            var folderFull = folder.endsWith("/") ? folder : folder + "/";
            if (!FileSystem.exists(folderFull)) continue;

            for (variant in variants)
            {
                for (ext in [".hx", ".lua"])
                {
                    var path = folderFull + variant + ext;
                    if (FileSystem.exists(path))
                    {
                        // callOnCreate=false real — ver comentario
                        // completo arriba. onCreate se dispara después,
                        // vía flushPendingNoteTypeOnCreates.
                        HScriptManager.instance.loadScript(id, path, false);
                        if (HScriptManager.instance.isActive(id) && !pendingNoteTypeOnCreates.contains(id))
                            pendingNoteTypeOnCreates.push(id);
                        trace('[LoadingState] NoteType cargado ON-DEMAND real: $id <- $path');
                        break;
                    }
                }
                if (HScriptManager.instance.isActive(id)) break;
            }
            if (HScriptManager.instance.isActive(id)) break;

            if (!HScriptManager.instance.isActive(id))
            {
                try
                {
                    var targetId = HScriptManager.sanitizeScriptId(noteType);
                    for (file in FileSystem.readDirectory(folderFull))
                    {
                        var lowerFile = file.toLowerCase();
                        var isLua = lowerFile.endsWith(".lua");
                        var isHx  = lowerFile.endsWith(".hx");
                        if (!isLua && !isHx) continue;
                        var fname = file.substr(0, file.length - (isLua ? 4 : 3));
                        if (HScriptManager.sanitizeScriptId(fname) == targetId)
                        {
                            HScriptManager.instance.loadScript(id, folderFull + file, false);
                            if (HScriptManager.instance.isActive(id) && !pendingNoteTypeOnCreates.contains(id))
                                pendingNoteTypeOnCreates.push(id);
                            trace('[LoadingState] NoteType cargado ON-DEMAND (match normalizado) real: $id <- ${folderFull}${file}');
                            break;
                        }
                    }
                }
                catch(e:Dynamic) {}
            }
            if (HScriptManager.instance.isActive(id)) break;
        }

        if (!HScriptManager.instance.isActive(id))
        {
            _onDemandMissing.set(id, true);
            trace('[LoadingState] NoteType sin script: "$noteType" (se usa el comportamiento nativo si existe)');
        }

        return HScriptManager.instance.isActive(id);
    }

    function taskLoadEventScripts():Void
    {
        // CRÍTICO: pedido explícito del usuario — se eliminó la precarga
        // completa de eventos en LoadingState (aunque ya estaba filtrada
        // a "solo lo que el chart usa", seguía siendo carga anticipada
        // antes de que la canción arrancara). Ahora la carga real es
        // 100% lazy, vía loadEventScriptOnDemand() — llamada desde
        // PlayState.triggerEvent() la primera vez que ese evento
        // específico aparece durante el gameplay real, mismo patrón real
        // confirmado que usa Psych Engine ("apenas un script lo diga").
        // Esto reduce el tiempo real de carga inicial, especialmente en
        // mods pesados con muchos eventos únicos en el chart (aunque la
        // canción real solo llegue a usar unos pocos antes de terminar).
    }

    // ── Tarea 7: tipos de nota ────────────────────────────────────────────────
    function taskLoadNoteTypeScripts():Void
    {
        // CRÍTICO: mismo cambio real que taskLoadEventScripts — pedido
        // explícito del usuario, carga 100% lazy vía
        // loadNoteTypeScriptOnDemand(), llamada desde el punto real donde
        // una nota de ese tipo específico aparece por primera vez
        // (goodNoteHit/noteMiss en PlayState), en vez de precargar TODOS
        // los note types usados por el chart de antemano en LoadingState.
    }

    // ── Tarea 8: script de stage ──────────────────────────────────────────────
    function taskLoadStageScript():Void
    {
        var stageName = preloadedData.stage;
        var exts      = [".hx", ".lua"];
        var bases     = [
            'stages/$stageName/$stageName',
            'stages/$stageName',
            // CRÍTICO: gap real definitivo confirmado con certeza
            // matemática — "otherScripts/" es una carpeta real que SÍ
            // existe en la estructura estándar de mods (confirmado con
            // captura real de carpetas del mod: characters/,
            // custom_events/, custom_notetypes/, data/, images/,
            // otherScripts/, scripts/, shaders/, songs/, stages/,
            // weeks/), pero nunca se buscaba acá. El script REAL
            // completo del stage (con todos los eventos de shader real
            // y goodNoteHit) puede vivir EXCLUSIVAMENTE en
            // otherScripts/$stageName, distinto del script real en
            // stages/ (que puede ser solo un stub/versión parcial) —
            // confirmado con evidencia real directa: otherScripts/
            // Rivalry.lua nunca se ejecutaba, dejando sin efecto sus
            // eventos de shader y su goodNoteHit real completo.
            'otherScripts/$stageName',
            'data/stages/$stageName' // Ronda 55p: script de stage de Codename (junto a su .xml)
        ];

        // Bug real confirmado: esta función nunca pasaba el modDir activo
        // a Paths.modFolderPath, así que la búsqueda recorría TODOS los
        // mods instalados en disco (comportamiento por defecto de
        // modFolderPath sin modDir explícito) — con 2+ mods habilitados a
        // la vez, esto podía encontrar y cargar el script de stage de un
        // mod completamente distinto al de la canción actual, siempre
        // que compartiera el mismo nombre de stage o tuviera una carpeta
        // candidata que matcheara antes que la real. Ahora se restringe
        // explícitamente al mod activo real de esta canción.
        var activeModDir = chimera.backend.ModContext.activeModDir;

        for (base in bases)
        {
            var foundForThisBase = false;
            for (ext in exts)
            {
                if (foundForThisBase) break;
                var candidates = [
                    Paths.modFolderPath(base + ext, activeModDir),
                    Paths.getPreloadPath(base + ext)
                ];
                for (path in candidates)
                {
                    if (path == null || !FileSystem.exists(path)) continue;
                    // CRÍTICO: corregido — antes usaba un id fijo real
                    // ("stage_$stageName") y cortaba el loop entero con
                    // return al primer match, asumiendo que solo existe
                    // UN script de stage por canción. Confirmado con
                    // evidencia real (Rivalry) que pueden existir DOS
                    // scripts complementarios y NECESARIOS a la vez
                    // (stages/Rivalry.hx + otherScripts/Rivalry.lua) —
                    // el id ahora incluye la carpeta base real, para que
                    // ambos se carguen como scripts independientes reales
                    // sin colisionar entre sí ni con el sistema de
                    // "un solo mod activo".
                    var idSuffix = base.indexOf("otherScripts") != -1 ? "_other" : "";
                    var id = "stage_" + HScriptManager.sanitizeScriptId(stageName) + idSuffix;
                    if (!HScriptManager.instance.isActive(id))
                    {
                        // CRÍTICO: mismo bug real de motor confirmado
                        // por tercera vez (ya corregido para note types
                        // y scripts de canción) — onCreate() del stage
                        // se disparaba DENTRO de LoadingState, ANTES de
                        // que boyfriend/dad/gf existan. Confirmado con
                        // certeza matemática exacta la causa del shader
                        // real "por detrás del personaje" reportado:
                        // Rivalry.lua (stage) llama setObjectOrder
                        // ("blood", getObjectOrder("boyfriend")+9) en su
                        // onCreate — con boyfriend inexistente en ese
                        // momento, getObjectOrder real devuelve -1 (el
                        // valor real de "no encontrado"), dando un
                        // orden FIJO e incorrecto (8) en vez de
                        // relativo al personaje real ya creado. Se
                        // difiere con callOnCreate=false — PlayState
                        // dispara onCreate/onCreatePost del stage
                        // explícitamente después de spawnCharacters().
                        if (HScriptManager.instance.loadScript(id, path, false))
                        {
                            preloadedData.loadedScriptIds.push(id);
                            pendingSongScriptOnCreates.push(id);
                        }
                    }
                    foundForThisBase = true;
                    break;
                }
            }
        }
    }

    // ── Tarea 9: scripts globales del mod ─────────────────────────────────────
    function taskLoadModScripts():Void
    {
        var folders = buildFolderList(['scripts/']);
        // DIAGNÓSTICO TEMPORAL DEFINITIVO — mostrar el array COMPLETO real
        // que buildFolderList devolvió, antes de procesar nada. Si acá
        // aparece una ruta de un mod que no es el activo, el bug está en
        // buildFolderList/ModContext (ya revisados exhaustivamente sin
        // encontrar el problema). Si NO aparece pero igual se cargan
        // scripts de otro mod más abajo, el problema está en
        // FileSystem.exists/loadAllScriptsFromFolder o algo aún más
        // extraño (symlink, cache de hxcpp, etc.).
        #if debug trace('[taskLoadModScripts DEBUG] folders reales a procesar: $folders'); #end
        // Ronda 66: antes se cargaban con onCreate inmediato (y onCreatePost por FlxTimer) DENTRO de
        // LoadingState, sin PlayState: makeLuaText/makeLuaSprite no creaban nada (HUD/judgements de
        // Wii-Funkim-bside, contadores...). Ahora se difieren como los scripts de canción; van ANTES
        // que ellos en la cola (Psych: scripts/ globales -> stage -> canción; onCreatePost al final).
        var globalIds:Array<String> = [];
        for (folder in folders)
        {
            var existsReal = FileSystem.exists(folder);
            #if debug trace('[taskLoadModScripts DEBUG] ¿existe "$folder"? -> $existsReal'); #end
            if (existsReal)
                for (id in HScriptManager.instance.loadAllScriptsFromFolder(folder, "mod_", false))
                    if (!globalIds.contains(id)) globalIds.push(id);
        }
        if (globalIds.length > 0)
        {
            for (id in globalIds) pendingSongScriptOnCreates.remove(id);
            pendingSongScriptOnCreates = globalIds.concat(pendingSongScriptOnCreates);
            if (preloadedData != null) for (id in globalIds) if (!preloadedData.loadedScriptIds.contains(id)) preloadedData.loadedScriptIds.push(id);
        }
    }

    // ── Tarea 10: pre-cachear assets declarados por los scripts ───────────────
    /**
     * Los scripts pueden haber llamado a precacheImage/precacheSound vía
     * HScriptManager durante su onCreate. Aquí forzamos la carga de cualquier
     * imagen o sonido que encontremos en la carpeta de la canción.
     */
    /**
     * Ronda 97: los scripts de custom_events se cargan tarde (al acercarse el evento) y muchos crean su sprite recién
     * en onEvent (Pibby: Static, Trail, Red, rocket, count_slide*, DodgeEvent...) -> la imagen se decodifica en pleno
     * gameplay (tirón). Se precargan acá las imágenes literales de makeLuaSprite/makeAnimatedLuaSprite de los eventos
     * que usa el chart (máx. 20, sin duplicados). No cambia el comportamiento de los scripts.
     */
    function precacheEventScriptImages():Void
    {
        try
        {
            var names = new Map<String, Bool>();
            for (ev in preloadedData.events) if (ev != null && ev.name != null) names.set(Std.string(ev.name), true);
            var re = ~/make(?:Animated)?LuaSprite\s*\(\s*['"][^'"]*['"]\s*,\s*['"]([^'"]+)['"]/g;
            var imgs:Array<String> = [];
            var folders = buildFolderList(['custom_events/']);
            for (name in names.keys())
            {
                for (folder in folders)
                {
                    var base = folder.endsWith("/") ? folder : folder + "/";
                    var found:String = null;
                    for (ext in [".lua", ".hx"]) if (FileSystem.exists(base + name + ext)) { found = base + name + ext; break; }
                    if (found == null) continue;
                    var src = File.getContent(found);
                    var pos = 0;
                    while (re.matchSub(src, pos))
                    {
                        var img = re.matched(1);
                        if (img.length > 0 && !imgs.contains(img)) imgs.push(img);
                        var mp = re.matchedPos();
                        pos = mp.pos + mp.len;
                    }
                    break;
                }
                if (imgs.length >= 20) break;
            }
            var n = 0;
            for (img in imgs)
            {
                if (n >= 20) break;
                try { if (Paths.image(img) != null) n++; } catch (e:Dynamic) {}
            }
            if (n > 0) trace('[LoadingState] Imágenes de eventos precargadas: $n');
        }
        catch (e:Dynamic) { trace('[LoadingState] precacheEventScriptImages: $e'); }
    }

    function taskPrecacheScriptAssets():Void
    {
        if (nextSong == null) return;

        var songFmt = Paths.formatToSongPath(nextSong.song);

        // CRÍTICO: bug real y definitivo encontrado — este bucle real
        // NUNCA tuvo ninguna protección, a diferencia del de imgFolders
        // (protegido en una ronda anterior). precacheImages/
        // precacheSounds se pueblan DINÁMICAMENTE por scripts reales del
        // mod (ej. Change The Stage.lua, vía su función precacheAsset/
        // precacheLuaScript, que usa regex sobre el texto de OTROS
        // scripts .lua para encontrar sprites/sonidos a precachear) —
        // confirmado real que esto recién empezó a poblarse con
        // contenido real tras el fix de "eventNotes" de una ronda
        // anterior (antes, el script fallaba ANTES de llegar a esta
        // parte por el error real de aritmética/nil), coincidiendo
        // exactamente con que el crash siguiera ocurriendo pese a las
        // protecciones ya aplicadas en OTRO punto del pipeline. Se aplica
        // el mismo límite real de seguridad acá.
        var maxAutoPrecache = 30;
        var precachedCount = 0;
        for (img in preloadedData.precacheImages)
        {
            if (precachedCount >= maxAutoPrecache)
            {
                trace('[LoadingState] taskPrecacheScriptAssets: límite real de $maxAutoPrecache imágenes alcanzado en precacheImages (poblado dinámicamente por scripts del mod) — se detiene el precacheo automático (protección real contra picos de carga).');
                break;
            }
            trace('[LoadingState] taskPrecacheScriptAssets: precacheImages real intentando "$img"...');
            try { Paths.image(img); precachedCount++; } catch(e:Dynamic) {}
        }
        for (snd in preloadedData.precacheSounds)
            try { Paths.sound(snd); } catch(e:Dynamic) {}

        precacheEventScriptImages();

        // Además, escanear sub-carpeta images/ de la canción si existe
        var imgFolders = buildFolderList(['songs/$songFmt/images/', 'songs/$songFmt/']);
        // CRÍTICO: límite real de seguridad — confirmado real con un mod
        // muy pesado (Wii-Funkim-bside, fondos reales de 3000x1167) que
        // este precacheo automático cargaba TODAS las imágenes .png/.jpg
        // reales de la carpeta de la canción de una sola vez, sin ningún
        // límite ni escalonamiento — un pico real de decodificación de
        // imagen que coincidía exactamente con el punto del crash nativo
        // confirmado en producción. Se limita a un máximo real razonable
        // por carpeta, evitando el pico sin perder la funcionalidad real
        // para el caso normal (pocas imágenes reales por canción).
        var maxImagesPerFolder = 20;
        for (folder in imgFolders)
        {
            if (!FileSystem.exists(folder)) continue;
            try
            {
                var imgCount = 0;
                for (file in FileSystem.readDirectory(folder))
                {
                    if (imgCount >= maxImagesPerFolder)
                    {
                        trace('[LoadingState] taskPrecacheScriptAssets: límite real de $maxImagesPerFolder imágenes alcanzado en "$folder" — se detiene el precacheo automático para esta carpeta (protección real contra picos de carga con mods muy pesados).');
                        break;
                    }

                    // CRÍTICO: protección real contra archivos
                    // desactivados/ajenos — mismo patrón real confirmado
                    // con "modchart.disabledhx" (creadores de mods reales
                    // desactivan scripts/assets cambiando la extensión en
                    // vez de borrarlos). Un archivo real llamado, por
                    // ejemplo, "fondo.png.disabled" o "viejo.disabled.png"
                    // NO debe procesarse como imagen real — se descarta
                    // explícitamente cualquier nombre que contenga
                    // "disabled"/"old"/"backup" (case-insensitive), sin
                    // importar dónde aparezca en el nombre.
                    var lowerName = file.toLowerCase();
                    if (lowerName.indexOf("disabled") != -1 || lowerName.indexOf(".old") != -1 || lowerName.indexOf(".bak") != -1 || lowerName.indexOf("backup") != -1)
                    {
                        trace('[LoadingState] taskPrecacheScriptAssets: archivo real "$file" parece desactivado/de respaldo — omitido del precacheo automático.');
                        continue;
                    }

                    if (file.endsWith(".png") || file.endsWith(".jpg"))
                    {
                        var fullPath = folder + file;

                        // Validación real del tamaño del archivo antes de
                        // intentar decodificarlo — un archivo real
                        // corrupto/truncado (0 bytes, o cortado a mitad
                        // de la descarga/copia) puede hacer que el
                        // decodificador nativo de PNG/JPG crashee de
                        // forma real e incapturable por try/catch de
                        // Haxe (el crash ocurre dentro de la librería C
                        // nativa, no en código Haxe real). Se descarta
                        // proactivamente cualquier archivo real con
                        // tamaño sospechosamente pequeño (menor a 100
                        // bytes reales, ya que ninguna imagen real válida
                        // pesa tan poco) antes de siquiera intentar
                        // cargarlo.
                        try
                        {
                            var fileSize = FileSystem.stat(fullPath).size;
                            if (fileSize < 100)
                            {
                                trace('[LoadingState] taskPrecacheScriptAssets: archivo real "$file" con tamaño sospechoso (${fileSize} bytes) — probablemente corrupto/vacío, omitido del precacheo automático.');
                                continue;
                            }
                        }
                        catch (e:Dynamic)
                        {
                            trace('[LoadingState] taskPrecacheScriptAssets: no se pudo leer el tamaño real de "$file" — omitido del precacheo automático por seguridad.');
                            continue;
                        }

                        var key = folder + file.substr(0, file.lastIndexOf("."));
                        // DIAGNÓSTICO TEMPORAL REAL: mostrar el nombre
                        // exacto de CADA archivo real antes de intentar
                        // cargarlo — si el crash real persiste pese a las
                        // protecciones ya aplicadas, este trace va a
                        // quedar como la ÚLTIMA línea real del log,
                        // señalando con certeza absoluta cuál archivo
                        // específico causa el crash nativo real.
                        trace('[LoadingState] taskPrecacheScriptAssets: intentando precachear imagen real "$fullPath" (tamaño: ${FileSystem.stat(fullPath).size} bytes)...');
                        try { Paths.image(key); imgCount++; } catch(e:Dynamic) {}
                    }
                }
            }
            catch(e:Dynamic) {}
        }
    }

    // ── Tarea final ───────────────────────────────────────────────────────────
    function taskFinish():Void
    {
        trace('[LoadingState] Pipeline completo. Scripts activos: ${HScriptManager.instance.getActiveScripts().length}');
        // Pequeño delay visual para que la barra llegue al 100%
        new FlxTimer().start(0.3, function(_) { readyToSwitch = true; });
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  Update
    // ─────────────────────────────────────────────────────────────────────────

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        try { updateFx(elapsed); } catch (e:Dynamic) {}

        // Animación de puntos
        if (!errorOccurred && loadingText != null)
        {
            dotTimer += elapsed;
            if (dotTimer >= 0.35)
            {
                dotTimer = 0;
                dots = (dots + 1) % 4;
                var d = ""; for (i in 0...dots) d += ".";
                loadingText.text = "CARGANDO" + d;
            }
        }

        // Ejecutar tareas en cadena, una por frame con pequeño intervalo
        if (!readyToSwitch && !errorOccurred && taskIndex < tasks.length)
        {
            taskTimer += elapsed;
            if (taskTimer >= TASK_INTERVAL)
            {
                taskTimer = 0;
                var task = tasks[taskIndex];
                setStatus(task.label);
                try { task.fn(); }
                catch(e:Dynamic)
                {
                    trace('[LoadingState] Error en tarea "${task.label}": $e');
                    // No abortamos: seguimos con la siguiente tarea
                }
                taskIndex++;

                // Actualizar barra de progreso
                setProgress(taskIndex / tasks.length);
            }
        }

        // Cambiar de estado cuando todo esté listo
        if (readyToSwitch)
        {
            readyToSwitch = false;
            _switchInProgress = false; // liberar el lock real antes de cambiar de estado, para futuras cargas
            // CRÍTICO: optimización real confirmada contra Codename
            // Engine (FunkinCache.hx real) — libera de verdad lo que
            // quedó en la segunda capa de caché (no fue reutilizado por
            // la carga real que acaba de terminar), ahora que ya no
            // hay más oportunidad real de recuperarlo.
            chimera.backend.CacheManager.clearSecondLayer();
            try
            {
                if (errorOccurred || nextSong == null)
                    FlxG.switchState(() -> new FreeplayState());
                else
                    FlxG.switchState(() -> new PlayState());
            }
            catch(e:Dynamic)
            {
                trace('[LoadingState] Error cambiando a PlayState: $e');
                FlxG.switchState(() -> new FreeplayState());
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  Helpers
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Construye la lista de rutas absolutas para un array de rutas relativas,
     * buscando primero en cada mod activo y luego en assets/.
     */
    static function buildFolderList(relatives:Array<String>):Array<String>
    {
        var result:Array<String> = [];
        for (rel in relatives)
        {
            // Solo el mod activo (ModContext) — antes recorría TODOS los
            // mods instalados en mods/, lo que además de más lento con
            // varios mods grandes presentes, permitía que un evento/note
            // type de un mod completamente ajeno a la canción actual se
            // colara en el gameplay si por casualidad tenía el mismo
            // nombre de archivo que uno real del chart.
            for (mod in chimera.backend.ModContext.getRelevantMods())
            {
                var p = Mods.getModsFolder() + mod + '/' + rel;
                if (!result.contains(p)) result.push(p);
            }
            // En assets/ base
            var base = Paths.getPreloadPath(rel);
            if (!result.contains(base)) result.push(base);
        }
        return result;
    }

    /**
     * Genera variantes plausibles de nombre de archivo a partir de un noteType/evento
     * del chart, para tolerar diferencias de espacios/guiones entre el JSON y el archivo.
     * Ej: "Hurt Note" -> ["Hurt Note", "HurtNote", "Hurt_Note", "Hurt-Note", "hurtnote", ...]
     */
    static function buildNameVariants(raw:String):Array<String>
    {
        var variants:Array<String> = [];
        function addUnique(s:String) if (s.length > 0 && !variants.contains(s)) variants.push(s);

        addUnique(raw);                                   // exacto, como viene del chart
        addUnique(raw.replace(" ", ""));                   // sin espacios
        addUnique(raw.replace(" ", "_"));                   // espacios -> _
        addUnique(raw.replace(" ", "-"));                   // espacios -> -
        addUnique(raw.toLowerCase());
        addUnique(raw.toLowerCase().replace(" ", ""));
        addUnique(raw.toLowerCase().replace(" ", "_"));
        addUnique(raw.toLowerCase().replace(" ", "-"));
        addUnique(raw.toUpperCase());

        return variants;
    }

    // ─────────────────────────────────────────────────────────────────────────
    //  API pública
    // ─────────────────────────────────────────────────────────────────────────

    public static var nextSongModDir:String = null;

    static var _switchInProgress:Bool = false;
    /** Ronda 115: libera el candado de carga (un reinicio explícito no debe ser ignorado por una carga anterior colgada). */
    public static function releaseSwitchLock():Void
    {
        if (_switchInProgress) trace('[LoadingState] Candado de carga liberado para reiniciar.');
        _switchInProgress = false;
    }

    public static function loadAndSwitch(song:SwagSong, ?modDir:String):Void
    {
        // Segunda capa real de protección contra doble ejecución — bug
        // real confirmado con un log: el pipeline completo corría 2
        // veces para la misma canción. Esta es la protección más robusta
        // posible, ya que loadAndSwitch es el punto real único de
        // entrada sin importar desde qué estado se llame.
        if (_switchInProgress)
        {
            trace('[LoadingState] loadAndSwitch: ya hay una carga en curso real, ignorando llamada duplicada.');
            return;
        }
        _switchInProgress = true;

        if (song == null)
        {
            trace('[LoadingState] loadAndSwitch: song es null!');
            _switchInProgress = false;
            FlxG.switchState(() -> new FreeplayState());
            return;
        }

        // Limpiar datos de carga anterior
        preloadedData = null;

        nextSong      = song;
        nextSongModDir = modDir;
        PlayState.SONG = song;

        // ModContext: limita TODA la búsqueda posterior de scripts/assets
        // al mod real de esta canción, en vez de recorrer todos los mods
        // instalados — evita cargar objetos de mods no relacionados y el
        // riesgo de colisión de nombres entre mods distintos.
        chimera.backend.ModContext.setActive(modDir);

        FlxG.switchState(() -> new LoadingState());

        // CRÍTICO: watchdog real de timeout — bug real definitivo
        // confirmado: _switchInProgress quedaba en true hasta que el
        // NUEVO LoadingState completara su pipeline entero (reset real
        // en LoadingState.update(), función distinta) — si el pipeline
        // nuevo fallaba o quedaba esperando indefinidamente (mods
        // pesados/problemáticos, confirmado con errores reales de
        // scripts en el log del usuario), el flag quedaba true PARA
        // SIEMPRE, bloqueando cualquier intento posterior de reiniciar
        // (loadAndSwitch se auto-cancelaba en su primera línea sin
        // hacer nada — coincide exactamente con "reiniciar congela el
        // juego"). Si tras 8 segundos reales el flag real sigue en
        // true, se fuerza su reset — tiempo real de sobra para
        // cualquier carga legítima (confirmado por logs reales
        // anteriores: cargas típicas terminan en 1-3 segundos).
        haxe.Timer.delay(function() {
            if (_switchInProgress)
            {
                trace('[LoadingState] Watchdog real: _switchInProgress seguía true tras 8s — forzando reset para evitar bloqueo permanente.');
                _switchInProgress = false;
            }
        }, 8000);
    }

    /** Permite que los scripts declaren assets a pre-cachear durante onCreate */
    public static function requestPrecacheImage(path:String):Void
    {
        if (preloadedData != null && !preloadedData.precacheImages.contains(path))
            preloadedData.precacheImages.push(path);
    }

    public static function requestPrecacheSound(path:String):Void
    {
        if (preloadedData != null && !preloadedData.precacheSounds.contains(path))
            preloadedData.precacheSounds.push(path);
    }

    /** Devuelve todos los eventos de un nombre concreto (para que PlayState los consuma) */
    public static function getEventsByName(name:String):Array<SongEvent>
    {
        if (preloadedData == null) return [];
        return preloadedData.events.filter(function(e) return e.name == name);
    }

    /** Devuelve todos los eventos ordenados por tiempo */
    public static function getAllEvents():Array<SongEvent>
    {
        if (preloadedData == null) return [];
        var copy = preloadedData.events.copy();
        copy.sort(function(a, b) return Std.int(a.time - b.time));
        return copy;
    }
}
