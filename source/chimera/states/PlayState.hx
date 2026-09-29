package chimera.states;

import chimera.backend.PerfProfiler;
import chimera.backend.Song;
import chimera.backend.Song.SwagSong;
import chimera.backend.RatingData;
import chimera.backend.ClientPrefs;
import chimera.backend.Conductor;
import chimera.backend.DiscordClient;
import chimera.backend.CoolUtil;
import chimera.backend.EventSystem;
import chimera.backend.Highscore;
import chimera.backend.Paths;
import chimera.backend.ShaderManager;
import chimera.backend.ModScriptManager;
import chimera.backend.AudioAnalyzer;
import chimera.backend.AudioManager;
import chimera.backend.MultikeyLayoutData;
import chimera.backend.GameplayCallbacks;
import chimera.objects.Character;
import chimera.objects.Note;
import chimera.objects.NoteSplash;
import chimera.objects.Stage;
import chimera.objects.StrumNote;
import chimera.objects.SwagCamera;
import chimera.objects.CharacterTrail;
import chimera.objects.VideoSprite;
import chimera.ui.HealthIcon;
import chimera.ui.CustomFadeTransition;
import chimera.states.ResultsState;
#if HSCRIPT_ALLOWED
import chimera.scripts.HScriptManager;
import sys.io.File;
#end
import flixel.FlxCamera;
import flixel.FlxCamera.FlxCameraFollowStyle;
import flixel.FlxG;
import flixel.addons.display.FlxRuntimeShader;
import flixel.FlxObject;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxMath;
import flixel.sound.FlxSound;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.ui.FlxBar;
import flixel.ui.FlxBar.FlxBarFillDirection;
import flixel.util.FlxAxes;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.graphics.FlxGraphic;
import sys.FileSystem;
using StringTools;

class PlayState extends MusicBeatState
{
    public static var instance:PlayState = null;
    public static var SONG:Null<SwagSong> = null;
    /** Ronda 88: nombre de la dificultad elegida ("voiid", "hard"...) para archivos por dificultad (modchart-<dif>.xml). */
    public static var difficultyName:String = "";

    public static var isStoryMode:Bool = false;
    // Ronda 178: seenCutscene como Psych 0.7.3 (estático de sesión, sin guardar): true en startCountdown(),
    // false en endSong() y al salir al menú. Antes se persistía por canción en Highscore -> tras verla una vez la
    // cutscene no volvía a salir nunca (ni en otra partida), y los diálogos sin video se repetían en cada reintento.
    public static var seenCutscene:Bool = false;
    // Valor que ven los scripts: el del momento de carga (FunkinLua lo fija una sola vez al cargar). Permite el
    // patrón video -> diálogo ("if isStoryMode and not seenCutscene") al volver a llamarse onStartCountdown.
    public var seenCutsceneAtLoad:Bool = PlayState.seenCutscene;
    public static var storyWeek:Int = 0;
    public static var storyPlaylist:Array<String> = [];
    // Ronda 57: Psych PlayState.campaignScore/campaignMisses (suma de la week; se guarda con saveWeekScore).
    public static var campaignScore:Int = 0;
    public static var campaignMisses:Int = 0;
    // Ronda 160: campos de Psych que scripts escriben al salir (exitSong de results screens). Sin uso interno.
    public static var chartingMode:Bool = false;
    public static var changedDifficulty:Bool = false;
    // Ronda 74: modo historia -> resultados de cada canción de la week (páginas del ResultsState final) y
    // pantalla "PRESIONA ESPACIO PARA COMENZAR" antes de cada canción siguiente (sin resultados intermedios).
    public static var campaignResults:Array<ResultsData> = [];
    public static var storyWaitForStart:Bool = false;
    var _waitingStartKey:Bool = false;
    var _startPrompt:FlxText = null;
    public static var storyDifficulty:Int = 1;
    // Gap real confirmado (6.12, ZoomCamera.lua "Stage Zoom" +
    // backend.StageData.getStageFile): nombre del stage actual, leído
    // por mods reales vía getPropertyFromClass('PlayState','curStage')
    // (confirmado también en cameraMovement.lua de Vs. Tricky, usado
    // cada frame). STATIC porque getPropertyFromClass necesita un
    // campo de CLASE, no de instancia. Se fija en setupStage().
    public static var curStage:String = "";
    // Gap real confirmado (6.12, V-Slice Hold Splash.lua real de
    // Psych): isPixelStage estandar, leido por mods via
    // getPropertyFromClass('states.PlayState', 'isPixelStage'). STATIC
    // por el mismo motivo que curStage (getPropertyFromClass arranca
    // la resolucion desde la Class<Dynamic>, no desde una instancia).
    // Se fija en setupStage() leyendo Stage.isPixelStage() real.
    public static var isPixelStage:Bool = false;
    // Psych 0.7+/1.0: stageUI + prefijo/sufijo de assets de UI, leídos por scripts
    // (getPropertyFromClass('states.PlayState', 'uiPrefix')). El HUD propio de Chimera (ratings de
    // texto) no carga assets de UI, así que por ahora solo se exponen con la lógica de Psych.
    public static var stageUI(default, set):String = "normal";
    public static var uiPrefix:String = "";
    public static var uiPostfix:String = "";
    static function set_stageUI(value:String):String
    {
        if (value == null) value = "normal";
        uiPrefix = uiPostfix = "";
        if (value != "normal")
        {
            uiPrefix = StringTools.trim(value.split("-pixel")[0]);
            if (value == "pixel" || StringTools.endsWith(value, "-pixel")) uiPostfix = "-pixel";
        }
        return stageUI = value;
    }
    // Sistema real de "Song Variations" (V-Slice/FunkinCrew) — ID real
    // de variación seleccionada en Freeplay ("" = base, o algo como
    // "erect"/"pico" para variantes reales con su propio audio). Se usa
    // como sufijo real al armar las rutas de Inst/Voices.
    public static var currentSongVariation:String = "";
    public static var botplayMode:Bool = false;
    public static var practiceMode:Bool = false;

    public var camGame:SwagCamera;
    // CRÍTICO: objeto virtual real "mirror" — pedido implícito
    // confirmado con evidencia real de log (múltiples mods reales,
    // decenas de eventos "mirror*": mirrorZoom, mirrorAngle,
    // mirrorScreenMoveY, etc.) que asumen la existencia de un objeto
    // real llamado "mirror" con propiedades x/y/angle/scale
    // controlables vía getProperty/setProperty/doTween — parte real del
    // sistema de "shader de espejo" de Psych/mods modernos. Sin este
    // objeto, TODOS esos eventos fallaban en su primera línea
    // (getProperty("mirror.y") devolvía nil real), dando la sensación
    // real de "la cámara deja de funcionar" en cuanto el chart dispara
    // el primer evento mirror*. Es un FlxObject real invisible (no
    // FlxSprite, ya que solo necesita servir como proxy de datos
    // reales, no renderizar nada) — el efecto visual completo del
    // shader de espejo queda pendiente para una implementación futura,
    // pero al menos los eventos reales ya no fallan en cascada.
    public var mirror:FlxObject;
    // Objeto virtual real SEPARADO — confirmado real con evidencia
    // directa (mirrorZoom.lua, mirrorZoomExpo.lua, mirrorRepeat.lua,
    // etc.) que "mirrorZoom" es un objeto DISTINTO de "mirror", con su
    // propio campo .x real usado como valor de zoom del efecto de
    // espejo (convención real del propio mod, reutilizando .x como
    // campo numérico genérico en vez de un .zoom dedicado).
    public var mirrorZoom:FlxObject;
    public var camHUD:SwagCamera;
    public var camOther:SwagCamera;
    // Bug real confirmado (auditoría Wii Funkim b-side, custom_events/
    // "Split Screen.hx" de kornelbut): ese script real usa camPopup/
    // camPause SUELTOS (sin "game." adelante) en la primera línea real
    // de onCreatePost() -- confirmado que ni mainline Psych real
    // (ShadowMario/FNF-PsychEngine, fetch directo) tiene estos 2
    // campos, así que el script fue escrito para un fork con más
    // cámaras que el estándar. Sin ellos, el fallback nuevo de
    // CustomInterp (ver chimera/scripts/CustomInterp.hx) no tiene nada
    // que resolver -- Reflect.getProperty fallaría igual ("campo no
    // existe"), y la excepción real dejaba camHUD/camOther SACADAS de
    // FlxG.cameras (las 2 líneas de remove() antes de camPopup ya
    // habían corrido) sin nunca volver a agregarlas -- rompiendo el
    // HUD completo de cualquier canción que dispare este evento. Se
    // agregan como cámaras reales, inertes (transparentes, sin ningún
    // grupo asignado por defecto, igual que camOther) para que
    // add/remove funcione sin excepción y el resto de onCreatePost()
    // corra completo -- no se les asigna ningún propósito especial
    // todavía (ningún otro script/sistema real las necesita hoy).
    public var camPopup:SwagCamera;
    public var camPause:SwagCamera;
    // Precarga real de gráficos a GPU — portado de Codename Engine
    // (GraphicCacheSprite), evita el lag real de "primera carga" cuando
    // un stage con muchos sprites reciclados del mismo gráfico (ej.
    // NY-Nigth.lua: 'splash'/'raindrop'/'lensDrop' compartidos entre
    // 200+ instancias) necesita decodificar/subir la textura a GPU
    // durante el gameplay real, en vez de pagarlo una sola vez al cargar.
    public var graphicCache:chimera.backend.GraphicCacheSprite;

    public var dad:Character;
    public var gf:Character;
    public var boyfriend:Character;
    /** Ronda 161: personajes extra por lado (0 bf, 1 dad, 2 gf) — strumLines de Codename con varios personajes. */
    public var extraCharacters:Array<Array<Character>> = [[], [], []];
    var _guardCams:Array<FlxCamera> = null; // Ronda 166
    var _f9Mode:Int = 0; // Ronda 172
    // CRÍTICO: campo real "variables" — confirmado con certeza
    // matemática absoluta contra el código fuente oficial real de
    // Psych Engine (PlayState.hx real: "variables.set(key, spr)",
    // usado extensivamente por mods reales vía "game.variables[X]" en
    // runHaxeCode, ej. Rivalry.lua para registrar shaders). Es un Map
    // GLOBAL real compartido entre TODOS los scripts — distinto de
    // scriptGlobals (que es por-script individual) — usado por Psych
    // para almacenar sprites de stage, shaders, y cualquier objeto real
    // por nombre. Faltaba por completo, causando "Null Object
    // Reference" real cuando un mod accedía a "game.variables[X]" sin
    // que existiera este campo.
    public var variables:Map<String, Dynamic> = new Map();

    public var gfGroup:FlxSpriteGroup;
    public var dadGroup:FlxSpriteGroup;
    public var boyfriendGroup:FlxSpriteGroup;

    // Ronda 56b: Psych PlayState.singAnimations (scripts .hx: game.singAnimations[note.noteData]).
    public var singAnimations:Array<String> = ["singLEFT", "singDOWN", "singUP", "singRIGHT"];

    public var notes:FlxTypedGroup<Note>;
    public var unspawnNotes:Array<Note> = [];
    public var grpNoteSplashes:FlxTypedGroup<NoteSplash>;
    /** Ronda 137: splash -> strum donde se generó (VCModchart le aplica la perspectiva de ese strum). */
    public var splashOwner:haxe.ds.ObjectMap<FlxSprite, StrumNote> = new haxe.ds.ObjectMap();
    public var strumLineNotes:FlxTypedGroup<StrumNote>;
    public var playerStrums:FlxTypedGroup<StrumNote>;
    public var opponentStrums:FlxTypedGroup<StrumNote>;

    public var health:Float = 1;
    public var maxHealth:Float = 2;
    public var keyCount:Int = 4;
    // Ronda 85: columna extra (chart Leather/Voiid con rawData >= 2*keyCount). extraColumns = 1 solo si el strum lo creó el
    // engine (si un script ya agregó uno con noteData == keyCount, el script maneja su input, ej. 5thKey.lua de King Hit).
    var _extraColumnNeeded:Bool = false;
    public var extraColumns:Int = 0;
    /** Ronda 85: Psych PlayState.strumLine (FlxSprite no agregado; scripts leen game.strumLine.y, ej. 5thKey.lua). */
    public var strumLine:FlxSprite = null;
    /** Ronda 88: modchart.xml de Voiid Chronicles (Codename), runtime nativo. */
    public var vcModchart:chimera.codename.VCModchart = null;
    // Compatibilidad real con Psych Engine — "eventNotes" es una
    // propiedad estándar real de Psych (grupo de eventos del chart),
    // usada por mods avanzados reales (confirmado con "Change The
    // Stage.lua": "getProperty('eventNotes.length')",
    // "getPropertyFromGroup('eventNotes', i, 'event'/'value1'/'value2')")
    // que nuestro motor nunca implementó — causaba errores reales de
    // aritmética/index en cascada dentro de esos scripts al asumir que
    // esta propiedad existía. Se puebla en loadSong()/parseEvents() a
    // partir de nuestra estructura real interna (timedEvents), con los
    // nombres de campo exactos que Psych real expone.
    public var eventNotes:Array<{event:String, value1:String, value2:String, strumTime:Float}> = [];
    public var combo:Int = 0;
    public var maxCombo:Int = 0;
    public var songScore:Int = 0;
    public var songMisses:Int = 0;
    public var totalHits:Int = 0;
    // Sesión 11: songHits de Psych (variable "hits" de los scripts; addHits/setHits). Separado de
    // totalHits, que participa en el cálculo de precisión propio de Chimera.
    public var songHits:Int = 0;
    public var totalAccuracyWeight:Float = 0;

    public var stage:Stage;
    public var defaultCamZoom:Float = 1.05;
    public var camFollow:FlxObject;
    // Ronda 79: fondo negro de respaldo (insert(0) en setupStage); se descuenta en psychOrderOffset().
    var _stageBackdrop:FlxSprite = null;
    var _spriteLimitWarned:Map<String, Bool> = new Map(); // Ronda 80

    /**
     * Ronda 79: getObjectOrder/setObjectOrder con índices como Psych. Chimera tiene objetos internos al principio de
     * members (fondo, graphicCache, camFollow, camFollowPos, grupo stage) que Psych no tiene; sin descontarlos,
     * setObjectOrder(x, getObjectOrder('boyfriend') + 9) de rivalry dejaba el sprite con shader ENTRE los personajes.
     */
    public function psychOrderOffset():Int
    {
        var gi = (gfGroup != null) ? members.indexOf(gfGroup) : -1;
        var n = 0;
        for (m in ([_stageBackdrop, graphicCache, camFollow, camFollowPos, stage] : Array<flixel.FlxBasic>))
        {
            if (m == null) continue;
            var i = members.indexOf(m);
            if (i != -1 && (gi == -1 || i < gi)) n++;
        }
        return n;
    }
    public var camFollowPos:FlxObject;
    // cameraFollowOverride: cuando está activo, moveCameraSection() no
    // reposiciona camFollow automáticamente — usado por el evento
    // "Camera Follow Pos" (mods reales lo llaman cada frame desde
    // onUpdate() con la posición del personaje que está cantando, o con
    // valores vacíos '' para devolver el control al seguimiento normal).
    public var cameraFollowOverride:Bool = false;

    var strumY:Float = 50;
    public var cpuControlled:Bool = false;
    var startedCountdown:Bool = false;
    /** Ronda 47: usados por LoadingState._loadEventScriptLate (callbacks de ciclo de vida perdidos). */
    public function hasStartedCountdown():Bool return startedCountdown;
    public function hasSongStarted():Bool return countdownStep >= 5;
    public var paused:Bool = false;
    var endingSong:Bool = false;
    public var songLength:Float = 0; // ronda 66: público para el global Lua songLength
    var songPercent:Float = 0;

    // Cutscene de video (startVideo, gap #4 de 6.11/6.12 -- Bob&Bosip +
    // Sarvente/Repented). videoCutscene != null mientras un VideoSprite.hx
    // real esta reproduciendose a pantalla completa; inCutscene bloquea el
    // pause (igual que canPause=false de Psych real) mientras dura.
    public var videoCutscene:VideoSprite = null;
    public var inCutscene:Bool = false;
    var _videoBlockedCountdown:Bool = false;
    var _videoBlockedEndSong:Bool = false;
    var _videoLoop:Bool = false;
    var _videoCanSkip:Bool = true;
    var _videoSkipHeld:Float = 0;

    public var healthBar:FlxBar;
    public var healthBarBG:FlxSprite;
    public var healthPercentText:FlxText;
    public var iconP1:HealthIcon;
    public var iconP2:HealthIcon;
    public var scoreTxt:FlxText;
    public var timeTxt:FlxText;
    // Sesión 11: público + colores guardados, para setTimeBarColors(left, right) de Psych
    // (left = parte recorrida, right = parte restante).
    public var timeBar:FlxBar;
    public var timeBarLeftColor:Int = 0xFFFFFFFF;
    public var timeBarRightColor:Int = 0xFF808080;
    public var botplayTxt:FlxText;

    public var ratingsData:Array<RatingData> = [];
    var countdownStep:Int = 0;
    var luaSprites:Map<String, FlxSprite> = new Map<String, FlxSprite>();
    // CRITICO: alias publico real "modchartSprites" -- confirmado con
    // evidencia directa de mods reales (Wii-Funkim-bside, submods
    // Light-It-Up y Ruckus-Old, data/*/shaders.lua) que usan EXACTAMENTE
    // "game.modchartSprites.get(\"tag\").shader" via runHaxeCode para
    // recuperar el shader ya asignado a un sprite creado con
    // makeLuaSprite+setSpriteShader (patron real oficial de Psych: el
    // campo se llama "modchartSprites" alla, publico). Chimera nombra el
    // mapa interno "luaSprites" (privado) -- sin este alias, cualquier
    // mod real que use ese patron rompia con "no field modchartSprites"
    // en pleno onCreatePost()/onEvent() de execHaxeCode, abortando el
    // resto del script silenciosamente (try/catch de scripts) y dejando
    // shaders reales de camGame/camHUD sin aplicar (bloom, greyScale,
    // mirrorRepeat, ChromAbEffect, etc., ninguno de la lista alcanzaba a
    // aplicarse porque la excepcion cortaba onCreatePost() antes de
    // llegar a la linea real de "camGame.filters = [...]"). Solo lectura
    // real (get(tag)) -- mismo mapa real que ya maneja addLuaSprite/
    // removeLuaSprite/getLuaSprite, sin duplicar estado.
    public var modchartSprites(get, never):Map<String, FlxSprite>;
    function get_modchartSprites():Map<String, FlxSprite> return luaSprites;
    // CRÍTICO: registro real de orden de creación por PREFIJO de tag —
    // necesario para el límite de seguridad contra sprites acumulados
    // sin límite real (ver addLuaSprite). Confirmado con evidencia real
    // exacta (SwordRiv.lua: "--removeLuaSprite(...)" comentado por el
    // propio creador del mod) que ciertos mods reales generan sprites
    // dinámicos (echoSlash1, echoSlash2, ...) sin nunca destruirlos,
    // acumulándose sin control durante la canción hasta congelar el
    // juego. Mapa real: prefijo -> array ordenado de tags reales creados
    // (el más viejo primero).
    var luaSpritesByPrefix:Map<String, Array<String>> = new Map();
    var _luaSpriteLimitArmed:Bool = false;
    // Ronda 53: offsets por animación de sprites Lua (Psych ModchartSprite.animOffsets).
    public var luaSpriteAnimOffsets:Map<String, Map<String, Array<Float>>> = new Map();

    var notesToRemove:Array<Note> = [];
    var countdownSprites:Array<FlxSprite> = [];
    var countdownTimers:Array<FlxTimer> = [];

    public var targetHealth:Float = 1;
    var healthLerp:Float = 4.0;

    var targetZoom:Float = 1.05;
    var _bassZoomApplied:Float = 0;
    var zoomLerp:Float = 0.1;

    var pausedDuringCountdown:Bool = false;
    var countdownStepPaused:Int = 0;

    public var shaderManager:ShaderManager;
    // Sistema real de shaders scripteados — pedido explícito del
    // usuario (mejorar nuestro sistema de shaders viendo Codename
    // Engine, adaptación de ScriptableShader real).
    public var scriptedShaderManager:chimera.backend.ScriptedShaderManager;
    // TRACE DIAGNÓSTICO REAL — acumulador de tiempo para confirmar
    // periódicamente el estado real de camGame.filters durante
    // gameplay activo (investigación real: shader que no cubre a los
    // personajes pese a aplicarse correctamente sin error).
    var _shaderDiagTimer:Float = 0;
    // Sistema real de "Modcharts avanzados" — pedido explícito.
    public var modManager:chimera.backend.modchart.ModManager;
    public var currentShaderId:String = "";

    var sectionEvents:Map<Int, Array<{eventName:String, value1:String, value2:String, params:Array<String>}>> = new Map();
    // unspawnEvents: cola de eventos del formato "raíz por tiempo"
    // ([[strumTime, [[name,v1,v2],...]], ...], visto en charts estilo
    // V-Slice/Codename) — distinto del vanilla sectionEvents (anclado a
    // número de sección). Se dispara por tiempo absoluto en update(),
    // igual que unspawnNotes.
    var unspawnEvents:Array<{time:Float, events:Array<{eventName:String, value1:String, value2:String, params:Array<String>}>}> = [];
    var nextEventIdx:Int = 0;
    var timedEvents:Array<{time:Float, name:String, value1:String, value2:String, params:Array<String>}> = [];

    // Tiempo (ms) hasta el que el oponente/gf mantienen isSustaining
    var _dadSustainEnd:Float = 0;
    var _gfSustainEnd:Float  = 0;

    public var sickCount:Int = 0;
    public var goodCount:Int = 0;
    public var badCount:Int = 0;
    public var shitCount:Int = 0;

    var statTexts:Array<FlxText> = [];
    var comboStatText:FlxText;
    var maxComboStatText:FlxText;

    var popupPool:Array<FlxText> = [];
    var popupPoolSize:Int = 10;

    var timeStrCache:String = "";
    var scoreStrCache:String = "";
    var lastSongPercent:Float = -1;
    var timeUpdateCounter:Float = 0;

    var cachedDownScroll:Bool = false;
    var cachedGlobalAntialiasing:Bool = true;
    var cachedCameraZoomOnBeat:Bool = true;
    var cachedBassZoomEnabled:Bool = true;
    public var camZooming:Bool = true; // alias de compatibilidad Psych Engine
    // Ronda 75: Psych camZoomingFrequency (cada cuántos beats) y camZoomingMult (intensidad; 0 = sin bop).
    // Los usan scripts (Garcello gameEvents.lua: setProperty('camZoomingMult', 0)) y el evento V-Slice SetCameraBop.
    public var camZoomingFrequency:Float = 4;
    public var camZoomingMult:Float = 1;
    public var camZoomingDecay:Float = 1; // Ronda 98: Psych (velocidad del retorno de zoom)
    // Sesión 9: estado de eventos nativos de Psych (EventSystem): "Set GF Speed",
    // "Change Scroll Speed" y "Add Camera Zoom".
    public var gfSpeed:Int = 1;
    // Multiplicador de scroll por evento. Antes "Change Scroll Speed" escribía
    // ClientPrefs.gameplaySettings["scrollspeed"], que se guarda en disco (saveSettings):
    // un evento del chart pisaba de forma permanente la preferencia del jugador.
    public var eventScrollMult:Float = 1;
    /**
     * Ronda 104: Psych PlayState.songSpeed (velocidad de scroll efectiva). Scripts la leen y escriben por frame
     * (Pibby ARMJK.lua acelera a 6 y vuelve); antes no existía -> getProperty('songSpeed') = nil y la mecánica
     * fallaba entera. Se mapea sobre eventScrollMult para no tocar la preferencia guardada del jugador.
     */
    public var songSpeed(get, set):Float;
    function _baseScroll():Float
    {
        var raw:Null<Float> = (SONG != null) ? SONG.speed : null;
        var sp:Float = (raw != null && raw > 0) ? raw : 1.0;
        return ClientPrefs.getGameplaySetting("scrollspeed", 1.0) * sp;
    }
    function get_songSpeed():Float return _baseScroll() * eventScrollMult;
    function set_songSpeed(v:Float):Float
    {
        var base:Float = _baseScroll();
        if (base > 0 && v > 0 && !Math.isNaN(v)) eventScrollMult = v / base;
        return v;
    }
    // Parte del zoom de camHUD agregada por eventos "Add Camera Zoom" que aún no decayó.
    // Se decae solo esa parte, para no pelear con scripts que fijan camHUD.zoom por su cuenta.
    public var hudZoomBump:Float = 0;
    public function addHudZoomBump(v:Float):Void
    {
        if (camHUD == null) return;
        camHUD.zoom += v;
        hudZoomBump += v;
    }
    var cachedNoteSplashes:Bool = true;
    // Gaps reales confirmados (sesión 2026-09-20, auditoría Sarvente/
    // Repented 6.12 + confirmado independiente en Vs. Tricky con
    // cameraMovement.lua real): FocusCamera.lua estándar de Psych suma
    // SIEMPRE un offset global extra a la cameraPosition por-personaje
    // (dad.cameraPosition[0] + opponentCameraOffset[0], etc.) — sin
    // estos 3 campos, getProperty('opponentCameraOffset[0]') devolvía
    // null y la suma con nil rompía la función completa en Lua. De
    // INSTANCIA (no static) para que las resuelva el fallback real de
    // getContextual/getNestedProperty (getProperty('X') sin
    // getPropertyFromClass, que es como los mods reales confirmados
    // los usan — Reflect sobre PlayState.instance, no sobre la clase).
    public var boyfriendCameraOffset:Array<Float> = [0.0, 0.0];
    public var opponentCameraOffset:Array<Float> = [0.0, 0.0];
    public var girlfriendCameraOffset:Array<Float> = [0.0, 0.0];
    // Psych: multiplicador de velocidad de cámara (stage camera_speed, default 1). Scripts lo
    // cambian con setProperty('cameraSpeed', x).
    public var cameraSpeed:Float = 1;
    public var _pendingSongScriptPosts:Array<String> = [];
    // Ronda 41: motor de origen del mod activo (Mods.getDetectedEngine): "chimera" (contenido base),
    // "psych", "vslice", "codename". Con cualquier mod se usa el comportamiento de Psych para
    // la cámara y los ratings; el contenido base mantiene el diseño propio de Chimera.
    public var modEngine:String = "chimera";
    public var psychCompatHud:Bool = false;
    // Lerp del follow de camGame sobre camFollowPos: Chimera 0.08 (doble suavizado propio);
    // Psych 0.6/0.7: 1 (instantáneo; el suavizado lo hace solo camFollowPos).
    public var camGameFollowLerp:Float = 0.08;

    var lastHealthPercent:Int = -1;

    static var notePool:Array<Note> = [];
    static var sustainPool:Array<Note> = [];

    var splashPool:Array<FlxSprite> = [];
    var splashPoolSize:Int = 20;
    var splashGraphic:FlxGraphic;
    // Ronda 55b: splash animado estilo Psych (atlas "note splash <color> 1") para SONG.splashSkin
    // o note.noteSplashTexture. Sin skin válido se usa el splash propio de Chimera.
    var psychSplashSkin:String = null;
    var _splashSkinValid:Map<String, Bool> = new Map();

    function _isPsychSplashSkin(skin:String):Bool
    {
        if (skin == null || skin.length == 0) return false;
        if (_splashSkinValid.exists(skin)) return _splashSkinValid.get(skin);
        var ok = false;
        try
        {
            if ((Paths.exists('images/$skin.png') || Paths.exists('images/$skin.astc')) && Paths.exists('images/$skin.xml'))
            {
                var atlas = Paths.getSparrowAtlas(skin);
                if (atlas != null && atlas.frames != null)
                    for (f in atlas.frames)
                        if (f.name != null && StringTools.startsWith(f.name.toLowerCase(), "note splash")) { ok = true; break; }
            }
        }
        catch (e:Dynamic) { trace('[PlayState] splash skin "$skin" inválido: $e'); }
        _splashSkinValid.set(skin, ok);
        return ok;
    }

    function _spawnPsychSplash(strum:FlxSprite, noteData:Int, skin:String):Bool
    {
        if (grpNoteSplashes == null) return false;
        // Psych dibuja los splashes encima de los strums (add(grpNoteSplashes) después de strumLineNotes).
        if (strumLineNotes != null)
        {
            var si = members.indexOf(strumLineNotes);
            if (si != -1 && members.indexOf(grpNoteSplashes) < si)
            {
                remove(grpNoteSplashes, true);
                insert(members.indexOf(strumLineNotes) + 1, grpNoteSplashes);
            }
        }
        var splash:NoteSplash = grpNoteSplashes.recycle(NoteSplash, function() return new NoteSplash(0, 0, noteData, skin));
        splash.setup(strum.x, strum.y, noteData, skin);
        if (!splash.animPlayed) { splash.kill(); return false; }
        splash.centerOnStrum(strum);
        if (Std.isOfType(strum, StrumNote)) splashOwner.set(splash, cast strum);
        return true;
    }

    public var trailBF:CharacterTrail;
    public var trailDAD:CharacterTrail;
    public var trailGF:CharacterTrail;
    // FixRHC: sistema de trail alternativo, creado bajo demanda cuando un
    // script llama trailInit/trailTick/trailRebuild (transcripción Haxe de
    // un bloque runHaxeCode real — ver chimera.scripts.FixRHC). Independiente
    // de CharacterTrail; solo se instancia si algún mod realmente lo pide.
    public var fixRHC:Map<String, chimera.scripts.FixRHC> = new Map();

    // ---------- DETECCIÓN DE BAJOS (Bass Zoom) ----------
    var bassSampleCounter:Int = 0;
    var bassZoomOffset:Float = 0;
    var bassZoomActive:Bool = false;
    var bassZoomTween:FlxTween = null;
    var lastBassZoomTime:Float = 0;

    public static function applyShaderToCamera(cam:FlxCamera):Void
    {
        if (instance != null && instance.currentShaderId != null && instance.currentShaderId.length > 0)
        {
            // Ronda 40: NO destructivo (clearOthers=false). Con true, cada resumeAfterPause()/
            // reapplyGameShader() reemplazaba cam.filters por SOLO el shader nativo "S" ->
            // todos los filtros que un mod puso (runHaxeCode camGame.setFilters/filters, shaders
            // de post-proceso) DESAPARECÍAN al despausar. Ahora se agrega "S" si no está y se
            // conservan los del mod. Al crear el estado las cámaras no tienen filtros: mismo
            // resultado que antes.
            ShaderManager.instance.applyShaderToCamera(instance.currentShaderId, cam, false);
        }
    }

    function getSplashSprite():FlxSprite
    {
        for (i in 0...splashPool.length)
        {
            if (!splashPool[i].exists)
            {
                var s = splashPool.splice(i, 1)[0];
                s.revive(); // Ronda 148: returnSplashSprite hace kill() -> alive quedaba false al reutilizarlo
                s.exists = true;
                s.visible = true;
                s.alpha = 1;
                s.scale.set(1, 1);
                s.angle = 0;
                return s;
            }
        }
        var s = new FlxSprite();
        s.cameras = [camHUD];
        add(s);
        return s;
    }

    function returnSplashSprite(s:FlxSprite):Void
    {
        s.kill();
        splashPool.push(s);
    }

    function clearSplashPool():Void
    {
        for (s in splashPool) s.destroy();
        splashPool = [];
    }

    static function getNote(strumTime:Float, noteData:Int, isSustain:Bool, ?prevNote:Note):Note
    {
        var pool = isSustain ? sustainPool : notePool;
        for (i in 0...pool.length)
        {
            if (!pool[i].exists)
            {
                var note = pool.splice(i, 1)[0];
                note.resetNote(strumTime, noteData, isSustain, prevNote);
                return note;
            }
        }
        return new Note(strumTime, noteData, isSustain, prevNote);
    }

    static function returnNote(note:Note):Void
    {
        note.kill();
        if (note.isSustainNote)
            sustainPool.push(note);
        else
            notePool.push(note);
    }

    static public function clearPools():Void
    {
        for (n in notePool) n.destroy();
        for (n in sustainPool) n.destroy();
        notePool = [];
        sustainPool = [];
    }

    public function new(?song:SwagSong)
    {
        super();
        if (song != null) SONG = song;
        if (SONG == null) SONG = Song.getDefaultSong("test");

        Conductor.mapBPMChanges(SONG);
        Conductor.changeBPM(SONG.bpm);
        cpuControlled = botplayMode;
        targetHealth = health;
        keyCount = (SONG.mania != null && SONG.mania > 0) ? SONG.mania : 4;
        // Pedido explícito del usuario: opción real en Opciones que
        // fuerza TODO chart a 4K, ignorando el mania/multikey real
        // declarado. Las notas individuales se remapean aparte
        // (ver Song.remapNotesToMania4K) — acá solo se fuerza el
        // conteo real de columnas visuales del HUD.
        if (ClientPrefs.forceMania4K) keyCount = 4;
        Note.extraColumnFrom = 99; // Ronda 85: se activa solo al parsear un chart Leather/Voiid
        // Ronda 98: multikey con dirección visual propia por columna (skin + giro), nulo en 4K.
        Note.mkSkin = MultikeyLayoutData.visualSkins(keyCount);
        Note.mkAngle = MultikeyLayoutData.visualAnglesFor(keyCount);
        Note.mkTintCol = MultikeyLayoutData.tintColumn(keyCount);
        _mkScale = -1;
    }

    // Ronda 98: escala multikey (sobre StrumNote.realScale) compartida por strums y notas.
    // Tabla de MultikeyLayoutData recortada para que ambos strumlines entren en pantalla.
    var _mkScale:Float = -1;
    function getMkScale():Float
    {
        if (_mkScale > 0) return _mkScale;
        if (keyCount == 4) return _mkScale = 1;
        var mk:Float = MultikeyLayoutData.get(keyCount).scale;
        var colW:Float = 165 * chimera.objects.StrumNote.realScale;
        if (!ClientPrefs.middlescroll)
        {
            var fit:Float = (FlxG.width - 80 - 40) / (2 * keyCount * colW);
            if (mk > fit) mk = fit;
        }
        return _mkScale = mk;
    }

    override public function create():Void
    {
        // Ronda 166: reporte de efectos quitados y guardia de filtros por canción.
        try { chimera.backend.EffectReport.beginSong(SONG != null ? SONG.song : null); chimera.backend.EffectGuard.reset(); } catch (e:Dynamic) {}
        Note.mkSkin = MultikeyLayoutData.visualSkins(keyCount); // Ronda 98: repetido por si el destroy previo lo limpió
        Note.mkAngle = MultikeyLayoutData.visualAnglesFor(keyCount);
        Note.mkTintCol = MultikeyLayoutData.tintColumn(keyCount);
        // Ronda 54: como Psych (PlayState.create): el gameplay sigue actualizándose y dibujándose
        // debajo de un substate. FlxState arranca con persistentUpdate = false: cualquier substate
        // abierto por un mod antes de la primera pausa congelaba notas/scripts con la música sonando
        // (visto en rejVIP). Pausa y Game Over ya lo ponen en false antes de abrirse.
        persistentUpdate = true;
        persistentDraw = true;
        FlxG.fixedTimestep = false;
        FlxG.autoPause = false;

        // CRÍTICO: pedido explícito del usuario ("agrega que botplay y
        // practica se guarden si estan activos o no") — se inicializan
        // desde el valor guardado real en ClientPrefs, activándose
        // automáticamente si el jugador los dejó activos la vez
        // anterior.
        practiceMode = ClientPrefs.practiceModeSaved;
        cpuControlled = ClientPrefs.botplaySaved;

        if (ClientPrefs.framerate > 0)
        {
            ClientPrefs.applyFramerate(); // Ronda 107: orden correcto update/draw
        }
        else
        {
            FlxG.drawFramerate = 0;
            FlxG.updateFramerate = 0;
        }

        try
        {
            if (SONG == null || SONG.notes == null || SONG.notes.length == 0)
            {
                FlxG.switchState(() -> new FreeplayState());
                return;
            }

            // Detener sonidos previos
            AudioManager.stopMusic();
            AudioManager.stopVocals();
            AudioManager.stopPreview();
            FlxTween.globalManager.clear();

            instance = this;

            Paths.setCurrentLevel(SONG.song.toLowerCase());

            initRatings();
            // Sesión 11: characterName/deathSoundName/loopSoundName/endSoundName vuelven a sus valores por
            // defecto de Psych (los scripts los asignan en onCreate, después de este punto).
            chimera.substates.GameOverSubState.resetVariables();
            strumY = ClientPrefs.downScroll ? FlxG.height - 210 : 50;

            cachedDownScroll          = ClientPrefs.downScroll;
            cachedGlobalAntialiasing  = ClientPrefs.globalAntialiasing;
            cachedCameraZoomOnBeat    = ClientPrefs.cameraZoomOnBeat;
            cachedBassZoomEnabled     = ClientPrefs.bassZoomEnabled;
            cachedNoteSplashes        = ClientPrefs.noteSplashes;

            modEngine = chimera.backend.Mods.getDetectedEngine(chimera.backend.ModContext.activeModDir);
            psychCompatHud = (modEngine != "chimera");
            camGameFollowLerp = psychCompatHud ? 1.0 : 0.08;
            trace('[PlayState] Motor de mod detectado: $modEngine -> cámara/ratings ${psychCompatHud ? "Psych" : "Chimera"}');
            setupCameras();
            setupStage();

            // Ronda 70: como Psych (add(gfGroup/dadGroup/boyfriendGroup) ANTES de startLuasNamed('stages/...')):
            // los grupos de personajes ya están en members durante el onCreate del stage, así
            // addLuaSprite(tag, false) queda detrás, addLuaSprite(tag, true) delante y setObjectOrder usa
            // los mismos índices que en Psych (Rivalry: 'blood' con shader quedaba detrás de los personajes).
            gfGroup        = new FlxSpriteGroup();
            dadGroup       = new FlxSpriteGroup();
            boyfriendGroup = new FlxSpriteGroup();
            add(gfGroup);
            add(dadGroup);
            add(boyfriendGroup);

            #if HSCRIPT_ALLOWED
            if (stage != null)
            {
                stage.startScript();
                stage.processPendingSprites();
            }
            #end

            spawnCharacters();

            // Ronda 88: scripts de Codename: "this" = CnGame con este PlayState
            if (chimera.codename.CnScriptPack.current != null && chimera.codename.CnGame.current != null)
            {
                chimera.codename.CnGame.current.ps = this;
                chimera.codename.CnGame.current.sync();
                HScriptManager.instance.attachCodenamePack(chimera.codename.CnScriptPack.current, this);
                try { chimera.codename.CnScriptPack.current.loadCharacterScripts([dad, boyfriend, gf]); }
                catch (e:Dynamic) { trace('[PlayState] scripts de personajes Codename: $e'); }
            }

            // CRÍTICO: flush real de onCreate/onCreatePost diferido de
            // scripts de canción — ver comentario completo real en
            // LoadingState.taskLoadSongScripts. Se dispara ACÁ, justo
            // después de spawnCharacters(), el punto correcto real
            // donde boyfriend/dad/gf ya existen — confirmado como la
            // causa exacta de "getProperty('boyfriend.x') devuelve nil"
            // en scripts de canción reales (Rival fix Shaders.lua).
            #if HSCRIPT_ALLOWED
            // TRACE DIAGNÓSTICO REAL — pedido explícito del usuario.
            #if debug trace('[PlayState DIAG] Flush de onCreate/onCreatePost de canción/stage — ${chimera.states.LoadingState.pendingSongScriptOnCreates.length} script(s) pendiente(s): ${chimera.states.LoadingState.pendingSongScriptOnCreates.join(", ")} — boyfriend real existe: ${boyfriend != null}, boyfriend.x real: ${boyfriend != null ? Std.string(boyfriend.x) : "N/A"}'); #end
            for (id in chimera.states.LoadingState.pendingSongScriptOnCreates)
            {
                // Ronda 98: el script del stage ya recibió onCreate en stage.startScript(); repetirlo
                // recreaba sus sprites por encima de los que agregaron los scripts de canción
                // (voidmatt Boxing-Match: Sky/Ring tapaban Ring2/Ring3 tras el cambio de alpha).
                if (stage != null && stage.scriptId != null && id == stage.scriptId) continue;
                try { HScriptManager.instance.call(id, "onCreate", HScriptManager.EMPTY_ARGS); #if debug trace('[PlayState DIAG] onCreate real OK para "$id"'); #end }
                catch (e:Dynamic) { trace('[PlayState] Error real en onCreate diferido de script de canción "$id": $e'); }
            }
            // Ronda 46: onCreatePost se mueve al FINAL de create() (ver más abajo), como Psych real:
            // acá todavía no existían notas (generateSong), strums (spawnStrums), HUD (setupHUD:
            // healthBar/scoreTxt/timeTxt/iconos) ni el shader nativo -> scripts de canción que
            // tocaban esos objetos en onCreatePost fallaban o sus cambios se pisaban después.
            _pendingSongScriptPosts = chimera.states.LoadingState.pendingSongScriptOnCreates.copy();
            chimera.states.LoadingState.pendingSongScriptOnCreates = [];
            #end
            if (chimera.codename.CnScriptPack.current != null) chimera.codename.CnScriptPack.current.created = true;

            generateSong();
            try { precacheChangeStages(); } catch (e:Dynamic) { trace('[PlayState] precacheChangeStages: $e'); }
            if (chimera.codename.CnScriptPack.current != null)
            {
                try { chimera.codename.CnScriptPack.current.noteCreation(unspawnNotes); }
                catch (e:Dynamic) { trace('[PlayState] Codename onNoteCreation: $e'); }
            }
            markDuplicateNotes();
            // Ronda 54: colección completa tras armar el chart (basura del parseo JSON y de las
            // notas), así el GC no la cobra durante el primer tramo de la canción.
            #if cpp cpp.vm.Gc.run(true); #end
            spawnStrums();
            setupHUD();

            shaderManager = ShaderManager.instance;
            scriptedShaderManager = new chimera.backend.ScriptedShaderManager();

            // Sistema real de "Modcharts avanzados" — pedido explícito.
            // Solo se inicializa si la preferencia real está activa
            // (ClientPrefs.modchartsEnabled), mismo criterio real que
            // Psych con "ClientPrefs.data.modcharts". Se registran los 7
            // modificadores confirmados con evidencia real
            // (modchart.disabledhx) por default — un mod real puede
            // registrar modificadores adicionales reales vía Lua si
            // hiciera falta, sin necesitar tocar este código.
            if (ClientPrefs.modchartsEnabled)
            {
                modManager = new chimera.backend.modchart.ModManager(this);
                modManager.addMod("drunkX", chimera.backend.modchart.modifiers.DrunkXModifier);
                modManager.addMod("drunkZ", chimera.backend.modchart.modifiers.DrunkZModifier);
                modManager.addMod("tipsyY", chimera.backend.modchart.modifiers.TipsyYModifier);
                modManager.addMod("scale", chimera.backend.modchart.modifiers.ScaleModifier);
                modManager.addMod("fieldZ", chimera.backend.modchart.modifiers.FieldZModifier);
                for (i in 0...4)
                    modManager.addMod("confusion" + i, chimera.backend.modchart.modifiers.ConfusionModifier, i);
            }

            var loaded = shaderManager.loadShader("S", "S.frag");
            if (loaded != null)
            {
                currentShaderId = "S";
                applyShaderToCamera(camGame);
                applyShaderToCamera(camHUD);
                applyShaderToCamera(camOther);
            }
            else
            {
                trace('[PlayState] Shader "S" no cargado, continuando sin él.');
                currentShaderId = "";
            }

            #if HSCRIPT_ALLOWED
            ModScriptManager.loadModScripts();
            ModScriptManager.loadSongScripts(SONG.song);
            ModScriptManager.loadEventScripts(_collectUsedEvents());
            ModScriptManager.loadNoteTypeScripts(_collectUsedNoteTypes());
            #end

            setupStatsDisplay();
            initPopupPool();

            // SONG.splashSkin (formato estandar Psych) — gap confirmado
            // 6.11/6.12, campo inerte del typedef. NOTA de diseño: el
            // splash real de gameplay en Chimera NO usa el sistema de
            // atlas multi-color de Psych (objects.NoteSplash, con frames
            // "note splash <color> 1" por columna) — ese sistema esta
            // implementado y probado solo en el editor
            // (NoteSplashEditorState), nunca conectado al gameplay real
            // (grep confirmado). El splash real de gameplay reusa
            // directamente la textura de la nota (splashGraphic) escalada
            // (ver getSplashSprite/returnSplashSprite). Portar splashSkin
            // al sistema de atlas real requeriria reemplazar ese pipeline
            // completo — riesgo alto para esta sesion, no se hace aqui
            // (ver faltantes_pgm28engine.txt). Fix aplicado, de alcance
            // seguro: si el chart especifica splashSkin, se usa esa
            // imagen como splashGraphic en vez de "note"/"NOTE_assets",
            // sin tocar el resto del pipeline de splash (escala, angulo,
            // tween, pooling) — un modder que trae un "splash" propio
            // como imagen simple ya ve su arte aplicado.
            splashGraphic = null;
            psychSplashSkin = null;
            _splashSkinValid = new Map();
            if (SONG.splashSkin != null && _isPsychSplashSkin(SONG.splashSkin)) psychSplashSkin = SONG.splashSkin;
            // Ronda 107: sin splashSkin en el chart, Psych usa su splash por defecto ("noteSplashes" en 0.6,
            // "noteSplashes/noteSplashes" en 0.7+). Si el MOD activo trae el suyo con ese nombre (voidmatt), se usa
            // ese en vez del genérico del engine. Solo dentro de la carpeta del mod, no en assets del engine.
            #if sys
            if (psychSplashSkin == null)
            {
                var am:String = chimera.backend.ModContext.activeModDir;
                if (am != null && am.length > 0)
                    for (cand in ["noteSplashes", "noteSplashes/noteSplashes"])
                        if (sys.FileSystem.exists(Paths.mods('$am/images/$cand.png')) && _isPsychSplashSkin(cand)) { psychSplashSkin = cand; break; }
            }
            #end
            // Paths.image() nunca devuelve null en un fallo real — cae a
            // un placeholder magenta (getDefaultGraphic) para no crashear
            // con assets rotos. Por eso se pre-chequea con Paths.exists()
            // (mismo candidato "images/$key" real que resuelve "note")
            // ANTES de llamar a Paths.image(), para no mostrar un splash
            // magenta si el chart trae un splashSkin mal escrito/ausente
            // — en ese caso se cae directo al comportamiento default de
            // siempre, sin trace de error ni placeholder visible.
            if (SONG.splashSkin != null && SONG.splashSkin.length > 0 && Paths.exists('images/' + SONG.splashSkin))
            {
                splashGraphic = Paths.image(SONG.splashSkin);
            }
            if (splashGraphic == null || splashGraphic.bitmap == null)
            {
                splashGraphic = Paths.image("note");
            }
            if (splashGraphic == null || splashGraphic.bitmap == null)
            {
                splashGraphic = Paths.image("NOTE_assets");
            }

            for (i in 0...splashPoolSize)
            {
                var s = new FlxSprite();
                s.cameras = [camHUD];
                if (splashGraphic != null) s.loadGraphic(splashGraphic);
                s.visible = false;
                s.exists = false;
                add(s);
                splashPool.push(s);
            }

            if (boyfriend != null) {
                trailBF = new CharacterTrail(boyfriend, boyfriendGroup, 6);
                trailBF.delay = 0.05;
                trailBF.alpha = 0.27;
                trailBF.life = 0.2;
            }
            if (dad != null) {
                trailDAD = new CharacterTrail(dad, dadGroup, 6);
                trailDAD.delay = 0.05;
                trailDAD.alpha = 0.27;
                trailDAD.life = 0.2;
            }
            if (gf != null) {
                trailGF = new CharacterTrail(gf, gfGroup, 6);
                trailGF.delay = 0.05;
                trailGF.alpha = 0.27;
                trailGF.life = 0.2;
            }

            // Ronda 142/158: sin "ghost notes" por notas dobles (GhostNoteManager eliminado).

            // CRÍTICO: cutscenes/diálogos reales en modo historia —
            // pedido explícito, conectando el sistema DialogueBox ya
            // completo (de sesión anterior) pero nunca usado en el
            // flujo real de juego. Convención real de ruta:
            // data/<canción>/dialogue.json — mismo patrón real que
            // otros metadatos de canción (events.json, etc.). Solo se
            // muestra en modo historia (nunca en Freeplay, donde no
            // tendría sentido narrativo real), y solo si el archivo
            // realmente existe (Paths.exists real, sin generar ningún
            // error/placeholder si la canción no tiene diálogo).
            #if HSCRIPT_ALLOWED
            // Ronda 179: scripts V-Slice (.hxc) del mod: buildStage, onSongLoaded, onCreate — antes del countdown
            // (V-Slice: CREATE -> COUNTDOWN_START; PAcountdown/CinematicBars crean sus sprites en onCountdownStart).
            chimera.vslice.VSliceRuntime.start(this);
            #end
            var dialoguePath = 'data/${Song.formatToSongPath(SONG.song)}/dialogue.json';
            // Ronda 55i: Psych no abre dialogue.json solo; lo abren los scripts con startDialogue() (típicamente
            // en onStartCountdown). Si un script del mod ya lo hace, el diálogo automático salía 2 veces.
            // Ahora solo se abre si ningún script llama startDialogue, y por el mismo camino que Psych
            // (startDialogue: camHUD, inCutscene, onSkipDialogue, guard de diálogo abierto).
            if (isStoryMode && Paths.exists(dialoguePath)
                #if HSCRIPT_ALLOWED && !HScriptManager.instance.anyScriptSourceContains("startDialogue") #end)
            {
                startDialogue(chimera.cutscenes.DialogueBox.parseDialogue(dialoguePath));
            }
            else
            {
                startCountdown();
            }

            #if HSCRIPT_ALLOWED
            // Psych real: callOnScripts('onCreatePost') al final de create(), con stage, personajes,
            // notas, strums, HUD y cámaras ya creados.
            if (chimera.codename.CnScriptPack.current != null)
            {
                try { chimera.codename.CnScriptPack.current.strumCreation(); }
                catch (e:Dynamic) { trace('[PlayState] Codename onStrumCreation: $e'); }
            }
            for (id in _pendingSongScriptPosts)
            {
                try { HScriptManager.instance.call(id, "onCreatePost", HScriptManager.EMPTY_ARGS); #if debug trace('[PlayState DIAG] onCreatePost real OK para "$id"'); #end }
                catch (e:Dynamic) { trace('[PlayState] Error real en onCreatePost de script de canción "$id": $e'); }
            }
            _pendingSongScriptPosts = [];
            #end
            _luaSpriteLimitArmed = true;
            // Ronda 117: Modo Focus (Opciones -> Mejoras): oscurece camGame, no toca HUD ni notas.
            try { if (chimera.backend.Enhancements.focusActive()) camGame.color = chimera.backend.Enhancements.focusColor(); } catch (e:Dynamic) {}
            try { prerollScriptVideos(); } catch (e:Dynamic) { trace('[PlayState] prerollScriptVideos: $e'); }
            try { prewarmChangeCharacters(); } catch (e:Dynamic) { trace('[PlayState] prewarmChangeCharacters: $e'); }
            if (chimera.codename.CnScriptPack.current != null) { chimera.codename.CnScriptPack.current.postCreated = true; chimera.codename.CnGame.current.sync(); }
            try { spawnExtraColumn(); }
            catch (e:Dynamic) { trace('[PlayState] spawnExtraColumn error: $e'); }
            try { vcModchart = chimera.codename.VCModchart.tryCreate(this, difficultyName); }
            catch (e:Dynamic) { trace('[PlayState] VCModchart error: $e'); }
            // Ronda 55d: Psych PlayState.create -> Paths.clearUnusedMemory(): libera los gráficos de la
            // canción/menú anterior que esta canción no volvió a pedir (antes vivían una carga más).
            try { chimera.backend.Paths.clearUnusedMemory(); }
            catch (e:Dynamic) { trace('[PlayState] clearUnusedMemory error: $e'); }
            try { precacheSongAudio(); } catch (e:Dynamic) { trace('[PlayState] precacheSongAudio: $e'); }
            try { warmupTextures(); } catch (e:Dynamic) {} // Ronda 164: bajo la pantalla de carga; el countdown solo sube lo nuevo
            super.create();
        }
        catch(e:Dynamic)
        {
            trace('[PlayState] ERROR FATAL en create(): $e');
            #if debug
            trace(haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
            #end
            FlxG.switchState(() -> new FreeplayState());
        }
    }

    function initRatings():Void
    {
        ratingsData = [
            new RatingData("sick",  350,  0.06, ClientPrefs.sickWindow,        1.0),
            new RatingData("good",  200,  0.04, ClientPrefs.goodWindow,        0.70),
            new RatingData("bad",   100,  0.02, ClientPrefs.badWindow,         0.5),
            new RatingData("shit",  50,  -0.01, ClientPrefs.badWindow + 30,    0.20)
        ];
    }

    function setupCameras():Void
    {
        camGame  = new SwagCamera(0, 0, FlxG.width, FlxG.height, defaultCamZoom);
        camHUD   = new SwagCamera(0, 0, FlxG.width, FlxG.height, 1);
        camOther = new SwagCamera(0, 0, FlxG.width, FlxG.height, 1);
        camPopup = new SwagCamera(0, 0, FlxG.width, FlxG.height, 1);
        camPause = new SwagCamera(0, 0, FlxG.width, FlxG.height, 1);

        // Objeto virtual real "mirror" — ver comentario real completo
        // en la declaración del campo. Se usa FlxObject.zoom real como
        // proxy de "mirrorZoom" (aunque FlxObject no tiene zoom nativo,
        // se agrega vía un campo Dynamic real en su lugar — ver Note al
        // final de este bloque).
        mirror = new FlxObject(0, 0, 1, 1);
        mirror.angle = 0;
        mirrorZoom = new FlxObject(1, 0, 1, 1); // .x=1 real: convención del mod, "zoom sin efecto" = 1

        camHUD.bgColor.alpha   = 0;
        camOther.bgColor.alpha = 0;
        camPopup.bgColor.alpha = 0;
        camPause.bgColor.alpha = 0;

        camGame.antialiasing        = cachedGlobalAntialiasing;
        camHUD.antialiasing         = cachedGlobalAntialiasing;
        camGame.pixelPerfectRender  = false;
        camHUD.pixelPerfectRender   = false;

        FlxG.cameras.reset(camGame);
        FlxG.cameras.add(camHUD,   false);
        FlxG.cameras.add(camOther, false);
        FlxG.cameras.add(camPopup, false);
        FlxG.cameras.add(camPause, false);
        FlxG.cameras.setDefaultDrawTarget(camGame, true);

        graphicCache = new chimera.backend.GraphicCacheSprite();
        graphicCache.cameras = [camHUD];
        add(graphicCache);

        camFollow    = new FlxObject(0, 0, 1, 1);
        camFollowPos = new FlxObject(0, 0, 1, 1);
        add(camFollow);
        add(camFollowPos);
        camGame.follow(camFollowPos, FlxCameraFollowStyle.LOCKON, camGameFollowLerp);
        camGame.zoom = defaultCamZoom;
        targetZoom   = defaultCamZoom;
    }

    /** Ronda 88: stages precargados para "Change Stage" (Codename/Leather), por nombre. */
    var _stageCache:Map<String, Stage> = new Map();

    /** Ronda 88: precarga los stages que usan los eventos "Change Stage" del chart (evita tirones a mitad de canción). */
    function precacheChangeStages():Void
    {
        if (SONG == null || SONG.events == null) return;
        for (ev in SONG.events)
        {
            var list:Array<Dynamic> = (ev != null && ev.length > 1) ? ev[1] : null;
            if (list == null) continue;
            for (e in list)
            {
                if (e == null || e.length < 2) continue;
                if (Std.string(e[0]).toLowerCase() != "change stage") continue;
                var name = StringTools.trim(Std.string(e[1]));
                if (name.length == 0 || name == curStage || _stageCache.exists(name)) continue;
                try
                {
                    var st = new Stage(name);
                    st.cameras = [camGame];
                    _stageCache.set(name, st);
                    trace('[PlayState] Change Stage: "$name" precargado');
                }
                catch (e:Dynamic) { trace('[PlayState] Change Stage: no se pudo precargar "$name": $e'); }
            }
        }
    }

    /** Ronda 88: cambia el stage en vivo (evento "Change Stage"): sprites, posiciones, zoom y offsets de cámara. */
    public function changeStage(name:String):Void
    {
        if (name == null || name.length == 0 || name == curStage) return;
        var ns = _stageCache.get(name);
        if (ns == null)
        {
            try { ns = new Stage(name); ns.cameras = [camGame]; }
            catch (e:Dynamic) { trace('[PlayState] Change Stage "$name": $e'); return; }
        }
        var old = stage;
        var idx = (old != null) ? members.indexOf(old) : -1;
        if (old != null)
        {
            if (old.foregroundSprites != null) for (fs in old.foregroundSprites) remove(fs, true);
            remove(old, true);
            _stageCache.set(curStage, old);
        }
        if (idx >= 0) insert(idx, ns); else insert(members.indexOf(gfGroup) >= 0 ? members.indexOf(gfGroup) : 0, ns);
        stage = ns;
        curStage = name;
        if (ns.foregroundSprites != null) for (fs in ns.foregroundSprites) { fs.cameras = [camGame]; add(fs); }

        defaultCamZoom = ns.camZoom;
        boyfriendCameraOffset  = ns.getBoyfriendCameraOffset().copy();
        opponentCameraOffset   = ns.getOpponentCameraOffset().copy();
        girlfriendCameraOffset = ns.getGirlfriendCameraOffset().copy();
        cameraSpeed            = ns.getCameraSpeed();

        var pos = ns.getGirlfriendPosition();
        if (gf != null) gf.setPosition(pos[0] + gf.positionArray[0], pos[1] + gf.positionArray[1]);
        pos = (dad != null && dad.isGirlfriendSlot) ? ns.getGirlfriendPosition() : ns.getOpponentPosition();
        if (dad != null) dad.setPosition(pos[0] + dad.positionArray[0], pos[1] + dad.positionArray[1]);
        pos = ns.getBoyfriendPosition();
        if (boyfriend != null) boyfriend.setPosition(pos[0] + boyfriend.positionArray[0], pos[1] + boyfriend.positionArray[1]);
        if (ns.isVSliceOrigin()) for (c in [gf, dad, boyfriend]) applyVSliceOrigin(c); // Ronda 91
        if (gf != null && !(dad != null && dad.isGirlfriendSlot)) { gf.visible = !ns.hideGf; for (l in gf.getLayers()) l.visible = gf.visible; }
        if (vcModchart != null) try vcModchart.onStageChanged() catch (e:Dynamic) {}
        // Ronda 129: Codename (VC characterAndStageChanges.hx, salteado) avisa onStageChanged(name) a los scripts.
        if (chimera.codename.CnGame.current != null && chimera.codename.CnScriptPack.current != null)
        {
            try { chimera.codename.CnScriptPack.current.call("onStageChanged", [name]); }
            catch (e:Dynamic) { trace('[PlayState] Error en onStageChanged: $e'); }
        }
        trace('[PlayState] Change Stage -> "$name"');
    }

    function setupStage():Void
    {
        var stageName:String = (SONG.stage != null && SONG.stage != "") ? SONG.stage : "stage";
        curStage = stageName;
        stage = new Stage(stageName);
        isPixelStage = stage.isPixelStage();
        stageUI = stage.getStageUI();
        stage.cameras = [camGame];
        add(stage);

        var bg = new FlxSprite(0, 0).makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
        bg.cameras = [camGame];
        insert(0, bg);
        _stageBackdrop = bg;

        defaultCamZoom = stage.camZoom;
        camGame.zoom   = defaultCamZoom;
        targetZoom     = defaultCamZoom;

        // Ronda 37: Psych inicializa estos campos públicos desde el JSON del stage y
        // moveCamera los lee EN VIVO (scripts los modifican). Antes quedaban en [0,0].
        boyfriendCameraOffset  = stage.getBoyfriendCameraOffset().copy();
        opponentCameraOffset   = stage.getOpponentCameraOffset().copy();
        girlfriendCameraOffset = stage.getGirlfriendCameraOffset().copy();
        cameraSpeed            = stage.getCameraSpeed();
    }

    function spawnCharacters():Void
    {
        trace('[PlayState] spawnCharacters() inicio');
        if (gfGroup == null) gfGroup = new FlxSpriteGroup();
        if (dadGroup == null) dadGroup = new FlxSpriteGroup();
        if (boyfriendGroup == null) boyfriendGroup = new FlxSpriteGroup();
        if (members.indexOf(gfGroup) == -1) add(gfGroup);
        if (members.indexOf(dadGroup) == -1) add(dadGroup);
        if (members.indexOf(boyfriendGroup) == -1) add(boyfriendGroup);

        var gfVer:String  = (SONG.gfVersion != null && SONG.gfVersion != "") ? SONG.gfVersion  : "gf";
        var dadVer:String = (SONG.player2   != null && SONG.player2   != "") ? SONG.player2    : "dad";
        var bfVer:String  = (SONG.player1   != null && SONG.player1   != "") ? SONG.player1    : "bf";
        trace('[PlayState] versiones -> gf:$gfVer dad:$dadVer bf:$bfVer');

        var stagePos = stage.getGirlfriendPosition();
        gf = new Character(stagePos[0], stagePos[1], gfVer);
        gf.isGirlfriendSlot = true;
        gf.scrollFactor.set(0.95, 0.95);
        gfGroup.add(gf);
        for (layer in gf.getLayers()) gfGroup.add(layer);
        trace('[PlayState] gf creada en (${gf.x},${gf.y}) visible=${gf.visible} alpha=${gf.alpha}');

        stagePos = stage.getOpponentPosition();
        dad = new Character(stagePos[0], stagePos[1], dadVer);
        dadGroup.add(dad);
        for (layer in dad.getLayers()) dadGroup.add(layer);
        trace('[PlayState] dad creado en (${dad.x},${dad.y}) visible=${dad.visible} alpha=${dad.alpha}');

        // Ronda 55g: Psych startCharacterPos(dad, true): si el oponente es una GF (curCharacter empieza con
        // "gf", ej. Tutorial) va a la posición de GF con scroll 0.95 y la GF del slot se oculta.
        if (dad.curCharacter != null && dad.curCharacter.startsWith("gf"))
        {
            var gfStage = stage.getGirlfriendPosition();
            dad.setPosition(gfStage[0] + dad.positionArray[0], gfStage[1] + dad.positionArray[1]);
            dad.scrollFactor.set(0.95, 0.95);
            dad.isGirlfriendSlot = true;
            gf.visible = false;
            for (layer in gf.getLayers()) layer.visible = false;
            trace('[PlayState] oponente "${dad.curCharacter}" es GF -> posición de GF, GF oculta (Psych)');
        }
        // Psych: stage con "hide_girlfriend": true no muestra GF (acá se oculta en vez de no crearla:
        // varias rutas asumen gf != null).
        if (stage.hideGf)
        {
            gf.visible = false;
            for (layer in gf.getLayers()) layer.visible = false;
        }

        stagePos = stage.getBoyfriendPosition();
        boyfriend = new Character(stagePos[0], stagePos[1], bfVer, true);
        boyfriendGroup.add(boyfriend);
        for (layer in boyfriend.getLayers()) boyfriendGroup.add(layer);
        trace('[PlayState] boyfriend creado en (${boyfriend.x},${boyfriend.y}) visible=${boyfriend.visible} alpha=${boyfriend.alpha}');

        gfGroup.cameras = [camGame];
        dadGroup.cameras = [camGame];
        boyfriendGroup.cameras = [camGame];
        gf.cameras = [camGame];
        dad.cameras = [camGame];
        boyfriend.cameras = [camGame];
        for (layer in gf.getLayers()) layer.cameras = [camGame];
        for (layer in dad.getLayers()) layer.cameras = [camGame];
        for (layer in boyfriend.getLayers()) layer.cameras = [camGame];

        // Ronda 91: stage V-Slice: la posición del stage es el pie-centro del personaje.
        if (stage != null && stage.isVSliceOrigin())
            for (c in [gf, dad, boyfriend]) applyVSliceOrigin(c);

        moveCameraSection(0);
        camFollowPos.setPosition(camFollow.x, camFollow.y);
        camGame.snapToTarget();

        // Ronda 70: ya no se mueven los grupos al final (antes tapaban sprites del stage con front=true y
        // anulaban setObjectOrder). Los grupos existen desde antes del onCreate del stage, como en Psych.

        // Ronda 161: personajes extra de Codename y GF ausente (chart sin strumLine de GF).
        var cnExtra:Dynamic = Reflect.field(SONG, "cnExtraChars");
        if (cnExtra != null)
            for (slot in 0...3)
            {
                var names:Array<Dynamic> = (cnExtra[slot] != null) ? cnExtra[slot] : [];
                if (names.length > 0) setExtraCharacters(slot, [for (n in names) Std.string(n)], false);
            }
        if (Reflect.field(SONG, "cnNoGf") == true && gf != null)
        {
            gf.visible = false;
            for (layer in gf.getLayers()) layer.visible = false;
        }

        // Ronda 55p: sprites de stage XML (Codename) declarados después de los personajes -> al frente.
        if (stage != null && stage.foregroundSprites != null)
            for (fs in stage.foregroundSprites) { fs.cameras = [camGame]; add(fs); }

        trace('[PlayState] spawnCharacters() fin v2 — camGame.zoom=${camGame.zoom} scroll=(${camGame.scroll.x},${camGame.scroll.y}) gfGroup.cameras=${gfGroup.cameras} FlxG.cameras.list.length=${FlxG.cameras.list.length}');
    }

    function generateSong():Void
    {
        // SONG.arrowSkin (formato estandar Psych, changeNote.lua y
        // similares lo asumen automatico al cargar la cancion) — antes
        // este campo era dato inerte del typedef, nunca consumido (gap
        // confirmado 6.11/6.12). Se aplica ANTES de crear cualquier nota
        // de esta cancion (Note.getNote usa Note.noteSkin en su carga).
        // Si el chart no trae arrowSkin, se resetea al skin default del
        // motor para no arrastrar un setNoteSkin() manual dejado por una
        // cancion/mod anterior en la misma sesion.
        if (SONG.arrowSkin != null && SONG.arrowSkin.length > 0)
            Note.noteSkin = SONG.arrowSkin;
        else
            Note.noteSkin = "NOTE_assets";
        // Ronda 147: V-Slice note kind -> textura (Song.convertVSliceChart)
        var vsKindSkins:Dynamic = Reflect.field(SONG, "vsliceKindSkins");

        notes = new FlxTypedGroup<Note>();
        notes.cameras = [camHUD];
        add(notes);

        grpNoteSplashes = new FlxTypedGroup<NoteSplash>();
        grpNoteSplashes.cameras = [camHUD];
        add(grpNoteSplashes);

        unspawnNotes = [];
        sectionEvents = new Map();
        unspawnEvents = [];
        nextEventIdx = 0;
        chimera.backend.SyncGuard.reset();
        #if HSCRIPT_ALLOWED HScriptManager.resetWarnOnce(); #end

        // Formato "eventos raíz por tiempo" (V-Slice/Codename): distinto
        // del vanilla sectionEvents, así que se procesa aparte y se
        // dispara por tiempo absoluto en update(), no por sección.
        if (SONG.events != null)
        {
            for (entry in SONG.events)
            {
                var arr:Array<Dynamic> = cast entry;
                if (arr == null || arr.length < 2) continue;
                var time:Float = Std.parseFloat(Std.string(arr[0]));
                if (Math.isNaN(time)) continue;
                var rawList:Array<Dynamic> = cast arr[1];
                if (rawList == null) continue;

                var evList:Array<{eventName:String, value1:String, value2:String, params:Array<String>}> = [];
                for (ev in rawList)
                {
                    var evArr:Array<Dynamic> = cast ev;
                    if (evArr == null || evArr.length < 1) continue;
                    var allParams:Array<String> = [];
                    for (i in 1...evArr.length) allParams.push(Std.string(evArr[i]));
                    evList.push({
                        eventName: Std.string(evArr[0]),
                        value1: allParams.length > 0 ? allParams[0] : "",
                        value2: allParams.length > 1 ? allParams[1] : "",
                        params: allParams
                    });
                }
                if (evList.length > 0) unspawnEvents.push({ time: time, events: evList });
            }
            unspawnEvents.sort(function(a, b) return (a.time < b.time) ? -1 : (a.time > b.time ? 1 : 0));
        }

        for (sectionIdx in 0...SONG.notes.length)
        {
            var section = SONG.notes[sectionIdx];
            if (section == null) continue;

            var rawEvents:Array<Dynamic> = Reflect.getProperty(section, "sectionEvents");
            if (rawEvents != null && rawEvents.length > 0)
            {
                var events:Array<{eventName:String, value1:String, value2:String, params:Array<String>}> = [];
                for (ev in rawEvents)
                {
                    if (ev == null || ev.length < 1) continue;
                    var allParams:Array<String> = [];
                    for (i in 1...ev.length) allParams.push(Std.string(ev[i]));
                    events.push({
                        eventName: Std.string(ev[0]),
                        value1: allParams.length > 0 ? allParams[0] : "",
                        value2: allParams.length > 1 ? allParams[1] : "",
                        params: allParams
                    });
                }
                if (events.length > 0) sectionEvents.set(sectionIdx, events);
            }

            if (section.sectionNotes == null) continue;

            var keyCount:Int = this.keyCount;
            var sharedFmt:Bool = (SONG.sharedColumnFormat == true);
            // Ronda 85: chart Leather/Voiid (keyCount+playerKeyCount): rawData >= 2*keyCount = columna extra del jugador.
            var leatherExtra:Bool = !sharedFmt && keyCount == 4 && Reflect.hasField(SONG, "playerKeyCount");
            if (leatherExtra) Note.extraColumnFrom = keyCount;

            for (songNote in section.sectionNotes)
            {
                var mustHit:Bool  = section.mustHitSection;
                var rawData:Int   = Std.int(songNote[1]);
                var noteData:Int;

                if (sharedFmt)
                {
                    // Formato "columnas compartidas" (ej. mods BoxingNote):
                    // rawData ES la columna real, sin cruce de rango — la
                    // sección ya decide mustHit, no se invierte por rango.
                    noteData = rawData % keyCount;
                }
                else
                {
                    // Formato vanilla FNF: rawData 0..(keyCount-1) = jugador,
                    // keyCount..(keyCount*2-1) = oponente. Con mania >4 el
                    // corte ya no es "> 3" fijo, sino ">= keyCount".
                    noteData = rawData % keyCount;
                    if (rawData >= keyCount) mustHit = !mustHit;
                    if (leatherExtra && rawData >= keyCount * 2)
                    {
                        noteData = keyCount;
                        mustHit = true;
                        _extraColumnNeeded = true;
                    }
                }

                var strumTime:Float = songNote[0];
                var sustain:Float   = (songNote[2] != null) ? songNote[2] : 0;
                var noteType:String = (songNote[3] != null) ? Std.string(songNote[3]) : "";

                var note = getNote(strumTime, noteData, false);
                note.mustPress     = mustHit;
                note.player        = mustHit ? 0 : 1;
                note.sustainLength = sustain;
                note.noteType      = noteType;
                // Sesión 9: sección gfSection (Psych) — las notas del lado "0..keyCount-1"
                // de una sección gfSection las canta GF (opponentNoteHit ya usa note.gfNote).
                // Se asigna SIEMPRE (true/false) porque las notas vienen de un pool.
                // Ronda 81: las notas del jugador con gfNote las canta GF (noteHit/noteMiss).
                note.gfNote        = (section.gfSection == true && !sharedFmt && rawData < keyCount);
                // Sesión 9: section.altAnim (Psych: isAlt = section.altAnim && !gottaHitNote) se resuelve
                // acá por nota, no al momento del hit; los sustains la heredan más abajo.
                note.animSuffix    = (section.altAnim == true && !mustHit) ? "-alt" : "";
                // La nota debe coincidir en escala con el strum de su
                // columna (MultikeyLayoutData reduce el tamaño a partir de
                // 5K) — sin esto, el strum encoge pero la nota que cae
                // sigue a tamaño 4K y se ven desalineadas.
                if (this.keyCount != 4)
                {
                    // Ronda 98: antes scale.set(mk) absoluto ignoraba realScale -> nota más grande que el strum.
                    var mkScale = chimera.objects.StrumNote.realScale * getMkScale();
                    note.scale.set(mkScale, mkScale);
                    note.updateHitbox();
                    note.centerOffsets();
                    note.centerOrigin();
                }
                // Aplicar tipo custom AHORA que noteType está asignado y scripts cargados
                if (noteType != null && noteType.length > 0 && noteType != "Normal")
                {
                    // CRÍTICO: carga lazy real — pedido explícito del
                    // usuario, mismo patrón real confirmado de Psych
                    // Engine. Se carga el script del note type recién
                    // ACÁ, la primera vez que se construye una nota real
                    // de este tipo — si ya estaba cargado (notas
                    // repetidas del mismo tipo en el chart), isActive()
                    // real evita recargar. Esto reemplaza la precarga
                    // anticipada de LoadingState.taskLoadNoteTypeScripts
                    // (ahora vacía), reduciendo el tiempo real de la
                    // pantalla de carga.
                    chimera.states.LoadingState.loadNoteTypeScriptOnDemand(noteType);
                    note.applyNoteType();
                    note.loadNoteScript();
                }
                if (vsKindSkins != null && noteType != null && Reflect.hasField(vsKindSkins, noteType))
                    note.texture = Std.string(Reflect.field(vsKindSkins, noteType));
                unspawnNotes.push(note);

                if (sustain > Conductor.stepCrochet)
                {
                    var steps:Int = Std.int(Math.floor(sustain / Conductor.stepCrochet));
                    for (i in 0...steps)
                    {
                        var sus = getNote(strumTime + Conductor.stepCrochet * (i + 1), noteData, true, note);
                        sus.mustPress = mustHit;
                        sus.player    = mustHit ? 0 : 1;
                        // Sesión 9: como Psych, los segmentos de sustain heredan gfNote y animSuffix del padre.
                        sus.gfNote     = note.gfNote;
                        sus.animSuffix = note.animSuffix;
                        // Ronda 98: Psych: la pieza de sustain hereda noteType y flags (Alt Animation, No Animation,
                        // Hurt...). new Note() no lo copiaba (solo resetNote): el hold de una nota "Alt Animation"
                        // cantaba la animación normal y los scripts de note type no veían los sustains.
                        if (note.noteType != null && note.noteType != "Normal" && note.noteType.length > 0)
                        {
                            sus.noteType        = note.noteType;
                            sus.noAnimation     = note.noAnimation;
                            sus.noMissAnimation = note.noMissAnimation;
                            sus.hitCausesMiss   = note.hitCausesMiss;
                            sus.ignoreNote      = note.ignoreNote;
                            sus.missHealth      = note.missHealth;
                            if (note.scriptId != null) sus.loadNoteScript();
                        }
                        if (note.texture != null && note.texture.length > 0) sus.texture = note.texture; // Ronda 147
                        // Mismo motivo que la nota inicial: los segmentos
                        // de sustain también deben escalar con el strum en
                        // mania >4, o quedan desalineados respecto a la
                        // nota que los origina y al strum de su columna.
                        if (this.keyCount != 4)
                        {
                            sus.scale.x = chimera.objects.StrumNote.realScale * getMkScale();
                            sus.updateHitbox();
                        }
                        unspawnNotes.push(sus);
                    }
                }
            }
        }

        unspawnNotes.sort(function(a:Note, b:Note):Int { return (a.strumTime < b.strumTime) ? -1 : ((a.strumTime > b.strumTime) ? 1 : 0); });

        // CRÍTICO: flush real de onCreate diferido de note types — ver
        // comentario completo en LoadingState.loadNoteTypeScriptOnDemand.
        // Se dispara ACÁ, justo después de que unspawnNotes real ya está
        // 100% completo y ordenado — el punto correcto real donde
        // cualquier note type que escanee el chart completo desde su
        // onCreate (patrón real confirmado: SwordRiv.lua/sr2.lua) va a
        // ver TODAS las notas reales del chart, no solo las construidas
        // hasta ese punto del loop.
        #if HSCRIPT_ALLOWED
        // TRACE DIAGNÓSTICO REAL — pedido explícito del usuario
        // ("análisis completo de qué ocurre en el gameplay"). Confirma
        // con certeza real cuántas notas de CADA tipo custom existen en
        // el chart completo en este momento exacto — clave para el
        // bug #3 (sprites de eco generados por notas que no salen).
        #if debug
        var noteTypeCounts = new Map<String, Int>();
        for (n in unspawnNotes)
        {
            if (n.noteType == null || n.noteType.length == 0 || n.noteType == "Normal") continue;
            noteTypeCounts.set(n.noteType, (noteTypeCounts.exists(n.noteType) ? noteTypeCounts.get(n.noteType) : 0) + 1);
        }
        var countsStr = [for (k in noteTypeCounts.keys()) '$k=${noteTypeCounts.get(k)}'].join(", ");
        #if debug trace('[PlayState DIAG] Flush de onCreate de note types — ${chimera.states.LoadingState.pendingNoteTypeOnCreates.length} script(s) pendiente(s): ${chimera.states.LoadingState.pendingNoteTypeOnCreates.join(", ")} — unspawnNotes.length real: ${unspawnNotes.length}, conteo real por tipo: $countsStr'); #end
        #end
        for (id in chimera.states.LoadingState.pendingNoteTypeOnCreates)
        {
            try { HScriptManager.instance.call(id, "onCreate", HScriptManager.EMPTY_ARGS); #if debug trace('[PlayState DIAG] onCreate real OK para note type "$id"'); #end }
            catch (e:Dynamic) { trace('[PlayState] Error real en onCreate diferido de "$id": $e'); }
        }
        chimera.states.LoadingState.pendingNoteTypeOnCreates = [];
        #end

        if (unspawnNotes.length > 0 && songLength == 0)
            songLength = unspawnNotes[unspawnNotes.length - 1].strumTime + 2000;

        // Eventos con timestamp ms exacto (formato Psych / events.json)
        timedEvents = [];
        eventNotes = [];
        #if HSCRIPT_ALLOWED
        var pd = chimera.states.LoadingState.preloadedData;
        if (pd != null && pd.events != null)
        {
            // Ronda 55h: los eventos con tiempo real (events raíz / events.json, section == -1) también en
            // t <= 0, como Psych. Los de sectionEvents sin tiempo (placeholder 0) se siguen disparando por sección.
            // Ronda 55v: Psych makeEvent -> strumTime -= eventEarlyTrigger(...) y callOnScripts('onEventPushed').
            // Solo si algún script los define (evita N eventos x M scripts de llamadas vacías al cargar).
            var hmEv = HScriptManager.instance;
            var wantEarly:Bool = hmEv.anyScriptSourceContains("eventEarlyTrigger");
            var wantPushed:Bool = hmEv.anyScriptSourceContains("onEventPushed");
            for (ev in pd.events)
                if (ev.time > 0 || (ev.section == -1 && !Math.isNaN(ev.time)))
                {
                    var evV1:String = (ev.value1 != null) ? ev.value1 : "";
                    var evV2:String = (ev.value2 != null) ? ev.value2 : "";
                    var evTime:Float = ev.time - eventEarlyTrigger(ev.name, evV1, evV2, ev.time, wantEarly);
                    timedEvents.push({time: evTime, name: ev.name, value1: ev.value1, value2: ev.value2, params: ev.params});
                    // Compatibilidad real con Psych: mismo evento real,
                    // expuesto también con los nombres de campo exactos
                    // que scripts avanzados reales (ej. Change The
                    // Stage.lua) esperan al iterar "eventNotes".
                    eventNotes.push({event: ev.name, value1: ev.value1, value2: ev.value2, strumTime: evTime});
                    if (wantPushed)
                    {
                        try { hmEv.callOnSongScripts("onEventPushed", [ev.name, evV1, evV2, evTime]); }
                        catch (e:Dynamic) { trace('[PlayState] onEventPushed error: $e'); }
                    }
                }
            timedEvents.sort(function(a, b) return (a.time < b.time) ? -1 : ((a.time > b.time) ? 1 : 0));
            eventNotes.sort(function(a, b) return (a.strumTime < b.strumTime) ? -1 : ((a.strumTime > b.strumTime) ? 1 : 0));
        }
        #end
    }

    #if HSCRIPT_ALLOWED
    /** Ronda 55v: Psych eventEarlyTrigger -> ms que el evento se adelanta (0 = sin cambio). */
    function eventEarlyTrigger(name:String, v1:String, v2:String, time:Float, askScripts:Bool):Float
    {
        if (askScripts)
        {
            try
            {
                var ret:Dynamic = HScriptManager.instance.callOnSongScripts("eventEarlyTrigger", [name, v1, v2, time]);
                if (ret != null)
                {
                    var n:Float = (Std.isOfType(ret, Float) || Std.isOfType(ret, Int)) ? (ret : Float) : Std.parseFloat(Std.string(ret));
                    if (!Math.isNaN(n) && n != 0) return n;
                }
            }
            catch (e:Dynamic) { trace('[PlayState] eventEarlyTrigger error: $e'); }
        }
        // Psych: 'Kill Henchmen' suena 280 ms antes para caer en el beat.
        return (name == "Kill Henchmen") ? 280 : 0;
    }
    #end

    function markDuplicateNotes():Void
    {
        // Ronda 54: O(n) con mapa (antes O(n^2): ~50M comparaciones con 10k notas -> freeze al cargar).
        // Misma semántica: la primera aparición queda, las siguientes idénticas pasan a "ghost".
        var seen = new Map<String, Bool>();
        for (b in unspawnNotes)
        {
            var key = b.strumTime + "|" + b.noteData + "|" + (b.mustPress ? 1 : 0) + "|" + b.player;
            if (seen.exists(key))
            {
                b.noteType = "ghost";
                b.multAlpha = 0.7; // copyAlpha: alpha = strum.alpha * multAlpha (Psych)
            }
            else seen.set(key, true);
        }
    }

    function spawnStrums():Void
    {
        _spawnStrumsInner();
        var first:StrumNote = (playerStrums != null && playerStrums.length > 0) ? playerStrums.members[0] : null;
        if (strumLine == null) strumLine = new FlxSprite(0, 0);
        strumLine.y = (first != null) ? first.y : 50;
    }

    function _spawnStrumsInner():Void
    {
        strumLineNotes = new FlxTypedGroup<StrumNote>();
        strumLineNotes.cameras = [camHUD];
        add(strumLineNotes);

        playerStrums   = new FlxTypedGroup<StrumNote>();
        opponentStrums = new FlxTypedGroup<StrumNote>();

        // Cantidad de columnas del chart (mania), calculada una vez en el constructor.
        var keyCount:Int = this.keyCount;

        // Layout por keyCount portado de funkin.json (spec real de un mod
        // multikey maduro): a partir de 5K se reduce tanto la escala del
        // sprite como el spacing entre columnas, en vez de solo comprimir
        // el spacing dejando el sprite a tamaño 4K (que se veía apretado
        // y desbordaba en 8K-9K). El layout de 4K queda EXACTAMENTE igual
        // que antes (scale=1, spacingMult=1) — compatibilidad visual total.
        var layout = MultikeyLayoutData.get(keyCount);
        var noteScale:Float = layout.scale;

        // CRÍTICO: baseSpacing estaba fijo en 120.25, un valor calculado
        // originalmente para cuando StrumNote.realScale era 0.70 — al
        // reducir la escala real de los strums a 0.62 (pedido explícito
        // del usuario para "encoger las flechas"), este spacing NUNCA se
        // actualizó, dejando las columnas más separadas de lo
        // proporcional respecto al nuevo tamaño real del strum (bug real
        // reportado: "las flechas están bastante separadas respecto a
        // antes" + notas desalineadas ~50% hacia la izquierda). Ahora el
        // spacing se calcula en proporción real a StrumNote.realScale,
        // usando 120.25 como referencia para la escala original 0.70 —
        // así ambos escalan siempre juntos sin importar qué valor futuro
        // se use.
        var baseSpacing:Float = 100.0 * (chimera.objects.StrumNote.realScale / 0.70);
        var spacing:Float = baseSpacing * layout.spacingMult;

        if (keyCount == 4 && !ClientPrefs.middlescroll)
        {
            // Sistema REAL de Psych Engine para 4K modo normal (jugador +
            // oponente separados) — confirmado con el código fuente real
            // de StrumNote.hx/playerPosition():
            //   x += Note.swagWidth * noteData;
            //   x += 50;
            //   x += (FlxG.width / 2) * player;
            // Para middlescroll se mantiene el sistema propio (ya
            // confirmado y ajustado correctamente en sesiones
            // anteriores) — la fórmula real de Psych para middlescroll
            // (STRUM_X_MIDDLESCROLL=-278) da posiciones fuera de pantalla
            // con nuestra resolución real sin el resto del código fuente
            // completo de ese modo específico, así que no se puede portar
            // con certeza real sin arriesgar romper algo que ya funciona.
            // CRÍTICO: el spacing real (112 * realScale ≈ 69px) resultaba
            // MENOR que el ancho visual real del strum (~97px con la
            // escala actual del atlas real), causando que las 4 columnas
            // se vieran pegadas/superpuestas entre sí — confirmado
            // visualmente real por el usuario. Se usa un spacing real
            // proporcional al ancho REAL del propio strum (no una
            // constante fija de Psych vanilla, que asumía un noteskin de
            // proporciones distintas al que usa este motor), garantizando
            // separación visual clara sin importar el atlas real que
            // cargue cada mod.
            var psychSwagWidth:Float = 165 * chimera.objects.StrumNote.realScale;

            for (i in 0...keyCount)
            {
                var oppX:Float = (psychSwagWidth * i) + 50;
                // CRÍTICO: modificador real "Mirror" — pedido explícito
                // del usuario. Invierte visualmente el ORDEN de las
                // columnas del JUGADOR únicamente (izquierda pasa a
                // ocupar el lugar de derecha y viceversa), sin tocar
                // noteData ni la lógica de detección de tecla — mismo
                // patrón real que la mayoría de motores de ritmo (Mirror
                // es un modificador puramente visual). El oponente
                // (oppX arriba) nunca se ve afectado.
                var mirrorIdx = ClientPrefs.mirrorMode ? (keyCount - 1 - i) : i;
                var plrX:Float = (psychSwagWidth * mirrorIdx) + 50 + (FlxG.width / 2) + 75;

                var opp = new StrumNote(oppX, strumY, i, 1);
                opp.cameras = [camHUD];
                opponentStrums.add(opp);

                var plr = new StrumNote(plrX, strumY, i, 0);
                plr.cameras = [camHUD];
                playerStrums.add(plr);
            }
            // Ronda 83: orden Psych/Leather en strumLineNotes (0..k-1 oponente, k..2k-1 jugador), antes intercalado.
            for (s in opponentStrums) strumLineNotes.add(s);
            for (s in playerStrums) strumLineNotes.add(s);

            if (!ClientPrefs.opponentStrums)
                for (strum in opponentStrums) strum.visible = false;
            return;
        }

        // Ronda 98: multikey (!=4K) con layout propio por centro visual (sin solapar columnas).
        if (keyCount != 4)
        {
            spawnMultikeyStrums(strumY);
            return;
        }
        var marginBetween:Float = (keyCount > 6) ? 120 : 250;
        var totalWidth:Float = spacing * (keyCount - 1);
        var startX:Float = (FlxG.width - (totalWidth * 2 + marginBetween)) / 2;
        // CRÍTICO: mismo patrón de bug real que baseSpacing — leftOffset
        // era un valor fijo (55) calibrado para compensar el ancho real
        // del strum cuando realScale era 0.70. Al reducir la escala real
        // a 0.62, este offset de compensación quedó desproporcionadamente
        // grande respecto al nuevo ancho real del strum, desplazando todo
        // el strumline hacia la izquierda — bug real confirmado por el
        // usuario: "las flechas no están centradas, las notas sí" (las
        // notas se centran dinámicamente respecto al strum.width real en
        // cada frame, pero el strum en sí ya nacía desplazado desde su
        // posición inicial). Ahora escala en la misma proporción real.
        var leftOffset:Float = 55 * (chimera.objects.StrumNote.realScale / 0.70);
        // CRÍTICO — segunda vuelta real de este mismo bug: la fórmula
        // (FlxG.width - totalWidth) / 2 centra correctamente el bloque de
        // COORDENADAS X de origen (la esquina izquierda de cada sprite),
        // pero el CENTRO VISUAL real de cada strum está desplazado hacia
        // la derecha por la MITAD DE SU ANCHO FÍSICO real (confirmado
        // real por el usuario: con middleOffset=0, el bloque se veía MÁS
        // a la derecha, no centrado — justo lo esperable si el cálculo
        // solo centraba coordenadas de origen, no el centro visual real).
        // Se resta la mitad del ancho real del strum para que el CENTRO
        // VISUAL (no solo el origen matemático) quede en el centro real
        // de la pantalla.
        var strumVisualWidth:Float = StrumNote.swagWidth * chimera.objects.StrumNote.realScale;
        // Ajuste final real confirmado directamente por el usuario tras
        // pruebas visuales: el espaciado relativo entre las 4 columnas ya
        // es correcto (Down cae exactamente en el centro real de la
        // pantalla), pero el bloque completo queda 107px demasiado a la
        // derecha — se resta ese valor exacto, medido y confirmado real,
        // sin tocar el spacing entre columnas (que ya está bien).
        var middleOffset:Float = -strumVisualWidth / 2 - 107;

        // CRÍTICO: bug real confirmado visualmente por el usuario — el
        // modo middlescroll con 4K seguía usando el "spacing" del
        // sistema viejo (baseSpacing*layout.spacingMult ≈ 88.6px con la
        // escala real actual), MENOR al ancho visual real del strum
        // (~97px), causando que las 4 flechas se vieran superpuestas/muy
        // juntas entre sí. Se usa el mismo valor real ya confirmado
        // correcto para el sistema de Psych 4K normal (165*realScale),
        // dando separación visual consistente sin importar el modo de
        // scroll.
        var middlescrollSpacing:Float = (keyCount == 4) ? (165 * chimera.objects.StrumNote.realScale) : spacing;
        var middlescrollTotalWidth:Float = middlescrollSpacing * (keyCount - 1);

        for (i in 0...keyCount)
        {
            var oppX:Float = ClientPrefs.middlescroll ? -3000 : startX + (spacing * i) - leftOffset;
            var plrX:Float = ClientPrefs.middlescroll
                // Offset adicional de +50px real, pedido explícito del
                // usuario, sumado al centrado ya confirmado correcto en
                // sesiones anteriores.
                ? (FlxG.width - middlescrollTotalWidth) / 2 + (middlescrollSpacing * i) + middleOffset + 65
                : startX + totalWidth + marginBetween + (spacing * i) - leftOffset;

            var opp = new StrumNote(oppX, strumY, i, 1);
            opp.cameras = [camHUD];
            if (noteScale != 1.0) { opp.scale.scale(noteScale); opp.updateHitbox(); }
            opponentStrums.add(opp);

            var plr = new StrumNote(plrX, strumY, i, 0);
            plr.cameras = [camHUD];
            if (noteScale != 1.0) { plr.scale.scale(noteScale); plr.updateHitbox(); }
            playerStrums.add(plr);
        }
        for (s in opponentStrums) strumLineNotes.add(s);
        for (s in playerStrums) strumLineNotes.add(s);

        if (!ClientPrefs.opponentStrums)
            for (strum in opponentStrums) strum.visible = false;
    }

    /**
     * Ronda 98: strums multikey. Columna = 165*realScale*mk (mismo paso que 4K, escalado), strum y nota a
     * realScale*mk, y posición por centro visual (x + baseFrameWidth/2), que es el que usa updateNotes.
     */
    function spawnMultikeyStrums(strumY:Float):Void
    {
        var mk:Float = getMkScale();
        var s:Float = chimera.objects.StrumNote.realScale * mk;
        var colW:Float = 165 * chimera.objects.StrumNote.realScale * mk;
        var totalWidth:Float = colW * (keyCount - 1);
        var gap:Float = FlxG.width - 80 - 2 * keyCount * colW;
        if (gap > 250) gap = 250;
        if (gap < 40) gap = 40;
        var span:Float = totalWidth * 2 + colW + gap;
        var firstCenter:Float = (FlxG.width - span) / 2;
        var midFirst:Float = (FlxG.width - totalWidth) / 2;

        function make(i:Int, player:Int, center:Float):StrumNote
        {
            var st = new StrumNote(0, strumY, i, player);
            st.cameras = [camHUD];
            st.scale.set(s, s);
            st.updateHitbox();
            st.playAnim("static", true); // offset al ancla fija (sin salto al primer press)
            st.x = center - st.baseFrameWidth * 0.5;
            st.baseX = st.x;
            st.baseScaleX = st.scale.x;
            st.baseScaleY = st.scale.y;
            return st;
        }

        for (i in 0...keyCount)
        {
            var mirrorIdx = ClientPrefs.mirrorMode ? (keyCount - 1 - i) : i;
            var opp = make(i, 1, ClientPrefs.middlescroll ? -3000 : firstCenter + colW * i);
            opponentStrums.add(opp);
            var plrCenter:Float = ClientPrefs.middlescroll
                ? midFirst + colW * mirrorIdx
                : firstCenter + totalWidth + colW + gap + colW * mirrorIdx;
            var plr = make(i, 0, plrCenter);
            playerStrums.add(plr);
        }
        for (st in opponentStrums) strumLineNotes.add(st);
        for (st in playerStrums) strumLineNotes.add(st);

        if (!ClientPrefs.opponentStrums)
            for (strum in opponentStrums) strum.visible = false;
        trace('[PlayState] Multikey ' + keyCount + 'K: escala ' + s + ', columna ' + colW + 'px');
    }

    /** Ronda 85: strum de la columna extra (skin UP) a la derecha del jugador, si ningún script creó uno. */
    function spawnExtraColumn():Void
    {
        if (!_extraColumnNeeded || playerStrums == null) return;
        for (s in playerStrums.members) if (s != null && s.noteData == keyCount) return;
        var last:StrumNote = playerStrums.members[keyCount - 1];
        if (last == null) return;
        var ex = new StrumNote(last.x + last.width + 4, last.y, keyCount, 0);
        ex.cameras = [camHUD];
        if (ex.scale.x != last.scale.x) { ex.scale.set(last.scale.x, last.scale.y); ex.updateHitbox(); }
        ex.downScroll = last.downScroll;
        playerStrums.add(ex);
        strumLineNotes.add(ex);
        extraColumns = 1;
        trace('[PlayState] Columna extra creada (noteData ' + keyCount + ', tecla ESPACIO)');
    }

    function setupHUD():Void
    {
        var barY:Float = cachedDownScroll ? FlxG.height * 0.11 : FlxG.height * 0.89;

        var timeY:Float = cachedDownScroll ? FlxG.height - 44 : 10;
        timeBar = new FlxBar(0, timeY, FlxBarFillDirection.LEFT_TO_RIGHT, 400, 16, this, "songPercent", 0, 1);
        timeBar.createFilledBar(timeBarRightColor, timeBarLeftColor);
        timeBar.screenCenter(FlxAxes.X);
        timeBar.cameras = [camHUD];
        add(timeBar);

        timeTxt = new FlxText(0, timeY - 20, FlxG.width, "0:00 / 0:00", 16);
        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";
        timeTxt.setFormat(font, 16, FlxColor.WHITE, FlxTextAlign.CENTER);
        // Ronda 44: con mods, geometría de Psych (x = STRUM_X + FlxG.width/2 - 248 = 434, ancho 400).
        // Scripts como timeBar.lua ("text11.x = timeTxt.x - 200", ancho 800) asumen esa geometría;
        // con el ancho FlxG.width/x=0 de Chimera su texto terminaba ~430px corrido a la izquierda.
        // El centro queda en 634 (antes 640): visualmente igual.
        if (psychCompatHud)
        {
            timeTxt.fieldWidth = 400;
            timeTxt.x = 42 + (FlxG.width / 2) - 248;
        }
        timeTxt.cameras = [camHUD];
        add(timeTxt);

        healthBarBG = new FlxSprite(0, barY);
        var barGraphic = Paths.image("healthBar");
        if (barGraphic != null) healthBarBG.loadGraphic(barGraphic);
        else healthBarBG.makeGraphic(600, 20, FlxColor.BLACK);
        healthBarBG.screenCenter(FlxAxes.X);
        healthBarBG.antialiasing = cachedGlobalAntialiasing;
        healthBarBG.cameras = [camHUD];
        add(healthBarBG);

        // Bug real reportado por el usuario: con LEFT_TO_RIGHT, el relleno
        // verde de boyfriend crecia anclado al lado IZQUIERDO del bar (el
        // lado de dad/oponente) en vez de crecer desde el lado DERECHO,
        // que es donde esta parado el propio icono de boyfriend (iconP1,
        // ver mas abajo). Con RIGHT_TO_LEFT, el relleno de boyfriend queda
        // anclado al borde derecho (crece/se mantiene completo desde ahi)
        // y se retrae hacia la derecha (osea "se reduce de izquierda a
        // derecha") a medida que baja su salud -- comportamiento real
        // esperado (verificado contra flixel.ui.FlxBar.updateFilledBar:
        // RIGHT_TO_LEFT ancla _filledBarRect al borde derecho del bar).
        healthBar = new FlxBar(
            healthBarBG.x + 4, healthBarBG.y + 4, FlxBarFillDirection.RIGHT_TO_LEFT,
            Std.int(healthBarBG.width - 8), Std.int(healthBarBG.height - 8),
            this, "health", 0, maxHealth
        );
        healthBar.numDivisions = 10000;
        healthBar.createFilledBar(
            (dad       != null) ? dad.charHealthColor       : FlxColor.RED,
            (boyfriend != null) ? boyfriend.charHealthColor : FlxColor.LIME
        );
        healthBar.cameras = [camHUD];
        add(healthBar);

        healthPercentText = new FlxText(0, healthBarBG.y - 4, 0, "100%", 16);
        healthPercentText.setFormat(font, 16, FlxColor.WHITE, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        healthPercentText.x = healthBarBG.x + healthBarBG.width / 2 - healthPercentText.width / 2;
        healthPercentText.cameras = [camHUD];
        add(healthPercentText);

        var iconP2Name = (dad       != null && dad.healthIcon       != null) ? dad.healthIcon       : SONG.player2;
        var iconP1Name = (boyfriend != null && boyfriend.healthIcon != null) ? boyfriend.healthIcon : SONG.player1;

        iconP2 = new HealthIcon(iconP2Name, false);
        iconP2.cameras = [camHUD];
        add(iconP2);

        iconP1 = new HealthIcon(iconP1Name, true);
        iconP1.flipX = true;
        iconP1.cameras = [camHUD];
        add(iconP1);

        iconP2.flipX = false;

        scoreTxt = new FlxText(0, healthBarBG.y + 36, FlxG.width, " ", 20);
        scoreTxt.setFormat(font, 20, FlxColor.WHITE, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        scoreTxt.cameras = [camHUD];
        add(scoreTxt);

        // CRÍTICO: extendido real — pedido explícito del usuario
        // ("texto con animación, que diga que hay botplay o modo
        // práctica activo, en alguna esquina que no moleste"). Ya
        // existía botplayTxt, pero solo cubría botplay (ignoraba
        // practiceMode por completo) y era completamente estático
        // (alpha fijo, sin animación). Se agrega el texto real
        // correspondiente según cuál esté activo, y un pulso sutil de
        // alpha (oscilante, no llamativo — "que no moleste").
        var indicatorLabel = practiceMode ? "PRÁCTICA" : "BOTPLAY";
        botplayTxt = new FlxText(FlxG.width - 200, 20, 180, indicatorLabel, 20);
        botplayTxt.setFormat(font, 20, FlxColor.WHITE, FlxTextAlign.RIGHT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        botplayTxt.alpha   = 0.6;
        botplayTxt.visible = cpuControlled || practiceMode;
        botplayTxt.cameras = [camHUD];
        add(botplayTxt);
        if (botplayTxt.visible)
        {
            // Pulso real sutil — oscila entre 0.4 y 0.75 de alpha, lo
            // bastante suave real para no distraer del gameplay pero
            // notorio real como recordatorio pasivo de que el modo
            // especial sigue activo.
            FlxTween.tween(botplayTxt, {alpha: 0.4}, 1.1, {type: flixel.tweens.FlxTweenType.PINGPONG, ease: FlxEase.quadInOut, startDelay: 0.75});
        }

        updateScore();
        updateHUD();
    }

    function setupStatsDisplay():Void
    {
        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        var statsX:Float  = 20;
        var statsY:Float  = 100;
        var spacing:Float = 24;
        var size:Int      = 18;

        var baseColor = FlxColor.fromString("#33205D");
        var gray      = FlxColor.GRAY;
        var ratingColors = [
            FlxColor.interpolate(baseColor, gray, 0.0),
            FlxColor.interpolate(baseColor, gray, 0.3),
            FlxColor.interpolate(baseColor, gray, 0.6),
            FlxColor.interpolate(baseColor, gray, 0.8)
        ];

        var labels = [
            {name: "SICK",  color: ratingColors[0]},
            {name: "GOOD",  color: ratingColors[1]},
            {name: "BAD",   color: ratingColors[2]},
            {name: "SHIT",  color: ratingColors[3]}
        ];

        for (i in 0...labels.length)
        {
            var txt = new FlxText(statsX, statsY + i * spacing, 200, labels[i].name + ": 0", size);
            txt.setFormat(font, size, labels[i].color, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
            txt.cameras = [camHUD];
            txt.scrollFactor.set();
            add(txt);
            statTexts.push(txt);
        }

        comboStatText = new FlxText(statsX, statsY + labels.length * spacing, 200, "COMBO: 0", size);
        comboStatText.setFormat(font, size, FlxColor.WHITE, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        comboStatText.cameras = [camHUD];
        comboStatText.scrollFactor.set();
        add(comboStatText);

        maxComboStatText = new FlxText(statsX, statsY + (labels.length + 1) * spacing, 200, "MAX: 0", size);
        maxComboStatText.setFormat(font, size, FlxColor.WHITE, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        maxComboStatText.cameras = [camHUD];
        maxComboStatText.scrollFactor.set();
        add(maxComboStatText);

        updateStatsDisplay();
    }

    function initPopupPool():Void
    {
        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        for (i in 0...popupPoolSize)
        {
            var txt = new FlxText(0, 0, 0, "", 48);
            txt.setFormat(font, 48, FlxColor.WHITE, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
            txt.visible = false;
            txt.cameras = [camHUD];
            add(txt);
            popupPool.push(txt);
        }
    }

    /**
     * Notificación simple real de logro desbloqueado — pedido explícito
     * ("logros muy complicados de realizar" → diseño deliberadamente
     * simple). Aparece en una esquina real, con fade in/out automático,
     * sin gestión de estado adicional ni cola de notificaciones
     * compleja (si se desbloquean varios logros a la vez, aparecen uno
     * tras otro con un pequeño delay real entre cada uno).
     */
    static var achievementPopupDelay:Float = 0;
    function showAchievementPopup(ach:chimera.backend.Achievements.Achievement):Void
    {
        var text = new flixel.text.FlxText(0, 0, 380, '🏆 Logro desbloqueado:\n${ach.name}', 20);
        text.setFormat(Paths.font("vcr.ttf"), 20, flixel.util.FlxColor.fromRGB(255, 215, 100), flixel.text.FlxText.FlxTextAlign.CENTER, flixel.text.FlxText.FlxTextBorderStyle.OUTLINE, flixel.util.FlxColor.BLACK);
        text.x = FlxG.width - 400;
        text.y = 20 + achievementPopupDelay * 70;
        text.alpha = 0;
        text.cameras = [camHUD];
        add(text);

        var startDelay = achievementPopupDelay * 0.3;
        achievementPopupDelay++;

        flixel.tweens.FlxTween.tween(text, {alpha: 1}, 0.3, {startDelay: startDelay, ease: flixel.tweens.FlxEase.quadOut,
            onComplete: function(_) {
                flixel.tweens.FlxTween.tween(text, {alpha: 0}, 0.4, {startDelay: 2.5,
                    onComplete: function(_) { text.destroy(); }});
            }});
    }

    function getPopupText():FlxText
    {
        for (txt in popupPool)
            if (!txt.visible) { txt.visible = true; txt.alpha = 1; txt.scale.set(0.7, 0.7); return txt; }

        var txt = popupPool[0];
        FlxTween.cancelTweensOf(txt);
        txt.visible = true; txt.alpha = 1; txt.scale.set(0.7, 0.7);
        popupPool.push(popupPool.shift());
        return txt;
    }

    function updateStatsDisplay():Void
    {
        if (statTexts.length >= 4)
        {
            statTexts[0].text = "SICK: "  + sickCount;
            statTexts[1].text = "GOOD: "  + goodCount;
            statTexts[2].text = "BAD: "   + badCount;
            statTexts[3].text = "SHIT: "  + shitCount;
        }
        if (comboStatText    != null) comboStatText.text    = "COMBO: " + combo;
        if (maxComboStatText != null) maxComboStatText.text = "MAX: "   + maxCombo;
    }

    public var skipCountdown:Bool = false;

    // Ronda 50: publico para que HScriptManager pueda exponerlo como callback real de
    // Psych ("startCountdown()" via Lua/HScript) -- antes solo se llamaba desde dentro de
    // la propia clase (create(), restartCountdownFromStep, dialogueBox.finishThing).
    public function startCountdown():Void
    {
        // Ronda 74: canción siguiente de la week -> esperar ESPACIO antes de onStartCountdown/diálogo/countdown.
        if (storyWaitForStart && isStoryMode)
        {
            if (!_waitingStartKey)
            {
                _waitingStartKey = true;
                var font = Paths.font("vcr.ttf");
                _startPrompt = new FlxText(0, FlxG.height * 0.45, FlxG.width, "PRESIONA ESPACIO PARA COMENZAR", 32);
                _startPrompt.setFormat(font != null ? font : "_sans", 32, FlxColor.WHITE, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
                _startPrompt.borderSize = 2;
                _startPrompt.cameras = [camOther != null ? camOther : camHUD];
                add(_startPrompt);
                FlxTween.tween(_startPrompt, {alpha: 0.35}, 0.8, {type: flixel.tweens.FlxTweenType.PINGPONG});
            }
            return;
        }
        // Sesión 2026-09-20: startVideo(name, forMidSong=false, ...) puede
        // llamarse SINCRONICAMENTE desde este callback (patron real de
        // Bob&Bosip/Sarvente onStartCountdown) para reproducir una cutscene
        // ANTES del countdown -- inCutscene queda true mientras el video dura.
        // beginCountdownSequence() (el cuerpo real de antes) se difiere hasta
        // que el video termine (ver finishVideoCutscene) en vez de seguir de
        // largo. Sin script que llame startVideo, inCutscene sigue false y el
        // countdown arranca exactamente igual que siempre.
        // Sesión 21: "return Function_Stop" desde onStartCountdown cancela el
        // countdown por defecto por completo, igual que Psych real
        // (PlayState.startCountdown: "if(ret != Function_Stop) { ... }").
        if (!startedCountdown) seenCutscene = true; // Ronda 178: Psych, antes de onStartCountdown
        if (GameplayCallbacks.onStartCountdown()) return;
        if (inCutscene) return;
        beginCountdownSequence();
    }

    /**
     * Ronda 158: sube a la GPU todas las texturas ya cargadas antes del countdown. OpenFL sube cada textura la primera
     * vez que se dibuja -> un sprite grande que aparece a mitad de canción (atlas de 8192 px, VC MattVoiidNEWER 12024x12432)
     * daba un tirón de 30-90 ms "fuera" de update/draw (perfil F10 de Krakatoa, t=92-96 s).
     */
    var _warmedBitmaps:haxe.ds.ObjectMap<openfl.display.BitmapData, Bool> = new haxe.ds.ObjectMap();
    public function warmupTextures():Void
    {
        #if !flash
        var ctx = FlxG.stage != null ? FlxG.stage.context3D : null;
        if (ctx == null) return;
        var t0 = haxe.Timer.stamp();
        var n = 0, mb = 0.0;
        try
        {
            @:privateAccess for (g in FlxG.bitmap._cache)
            {
                if (g == null || g.bitmap == null || g.bitmap.width <= 1) continue;
                if (_warmedBitmaps.exists(g.bitmap)) continue; // Ronda 164: ya subida (create -> countdown)
                _warmedBitmaps.set(g.bitmap, true);
                try { g.bitmap.getTexture(ctx); n++; mb += g.bitmap.width * g.bitmap.height * 4 / 1048576; } catch (e:Dynamic) {}
            }
        }
        catch (e:Dynamic) { trace('[PlayState] warmupTextures: $e'); }
        trace('[PlayState] texturas en GPU antes del countdown: $n (~${Math.round(mb)} MB) en ${Math.round((haxe.Timer.stamp() - t0) * 1000)} ms');
        #end
    }

    function beginCountdownSequence():Void
    {
        warmupTextures();
        startedCountdown = true;
        Conductor.songPosition = -Conductor.crochet * 5;
        countdownStep = 0;

        #if HSCRIPT_ALLOWED
        // Variables compatibles con Psych Engine real: posición inicial de
        // cada strum, expuesta a los scripts UNA sola vez antes de que
        // empiece la canción (no recalculada cada frame). Muchos mods
        // (ej. "note dance") dependen de que estas existan como globals.
        if (playerStrums != null)
            for (i in 0...playerStrums.length)
            {
                HScriptManager.instance.setOnAllScripts('defaultPlayerStrumX$i', playerStrums.members[i].x);
                HScriptManager.instance.setOnAllScripts('defaultPlayerStrumY$i', playerStrums.members[i].y);
            }
        if (opponentStrums != null)
            for (i in 0...opponentStrums.length)
            {
                HScriptManager.instance.setOnAllScripts('defaultOpponentStrumX$i', opponentStrums.members[i].x);
                HScriptManager.instance.setOnAllScripts('defaultOpponentStrumY$i', opponentStrums.members[i].y);
            }
        // DIAGNÓSTICO TEMPORAL REAL — confirmar con certeza si estas
        // variables reales llegan correctamente a los scripts activos
        // en este momento exacto (investigación real del bug reportado:
        // "flechas de oponente y jugador se juntan en un solo lugar").
        #if debug trace('[PlayState DEBUG] defaultPlayerStrumX0 real seteado a ${playerStrums != null && playerStrums.length > 0 ? Std.string(playerStrums.members[0].x) : "N/A"} — scripts activos: ${HScriptManager.instance.debugListActiveScripts()}'); #end
        #end

        GameplayCallbacks.onCountdownStarted();

        if (skipCountdown)
        {
            countdownStep = 5;
            playSong();
            return;
        }

        var steps   = ["READY?", "SET?!", "LET'S", "GO"];
        var sounds  = ["intro3", "intro2", "intro1", "introGo"];
        var crochet = Conductor.crochet / 1000;

        for (i in 0...steps.length)
        {
            var step = i;
            var t = new FlxTimer();
            countdownTimers.push(t);
            t.start(crochet * i, function(_)
            {
                if (paused) return;
                doCountdownTick(step, steps[step], sounds[step]);
            });
        }

        var playT = new FlxTimer();
        countdownTimers.push(playT);
        playT.start(crochet * 4.5, function(_) {
            if (paused) return;
            // CRÍTICO: playSong() (y todo lo que dispara — onSongStart,
            // primer onUpdate de scripts) corre dentro del callback de un
            // FlxTimer, actualizado por FlxTimerManager como parte del
            // ciclo interno de Flixel — completamente FUERA del
            // try/catch que envuelve updateGameplay() en update(). Nunca
            // había estado protegido. Si el patrón real y determinístico
            // del crash de "alpha" (siempre en esta transición exacta
            // countdown->gameplay) viene de acá, este es el punto real
            // que faltaba blindar en todas las sesiones anteriores.
            GameplayCallbacks.onCountdownTick(4);
            try { playSong(); }
            catch (e:Dynamic) { trace('[PlayState] Excepción atrapada en playSong() (vía callback de FlxTimer): $e'); }
        });

        // Ronda 128: onPostStartCountdown de Codename (tras armar el countdown). Si el script adelanta
        // Conductor.songPosition (ej. VC "Light It Up": -1000), el inicio de la canción se reprograma a
        // cuando songPosition llegaría a 0, como el update de Codename (startSong al pasar 0).
        if (chimera.codename.CnGame.current != null && chimera.codename.CnScriptPack.current != null)
        {
            var posBefore = Conductor.songPosition;
            try { chimera.codename.CnScriptPack.current.call("onPostStartCountdown"); }
            catch (e:Dynamic) { trace('[PlayState] Error en onPostStartCountdown: $e'); }
            if (Conductor.songPosition != posBefore && !playT.finished)
            {
                var waitSec = Math.max(0, -Conductor.songPosition / 1000);
                playT.reset(waitSec);
                trace('[PlayState] onPostStartCountdown movió songPosition a ${Conductor.songPosition}; canción en ${waitSec}s');
            }
        }
    }

    function restartCountdownFromStep(step:Int):Void
    {
        if (step >= 5) return;
        startedCountdown = true;
        Conductor.songPosition = -Conductor.crochet * (5 - step);

        var steps   = ["READY?", "SET?!", "LET'S", "GO"];
        var sounds  = ["intro3", "intro2", "intro1", "introGo"];
        var crochet = Conductor.crochet / 1000;

        for (i in step...steps.length)
        {
            var idx = i;
            var t = new FlxTimer();
            countdownTimers.push(t);
            t.start(crochet * (i - step), function(_)
            {
                if (paused) return;
                doCountdownTick(idx, steps[idx], sounds[idx]);
            });
        }

        var playT = new FlxTimer();
        countdownTimers.push(playT);
        playT.start(crochet * (steps.length - step + 0.5), function(_) {
            if (paused) return;
            GameplayCallbacks.onCountdownTick(4);
            try { playSong(); }
            catch (e:Dynamic) { trace('[PlayState] Excepción atrapada en playSong() (vía restartCountdownFromStep): $e'); }
        });
    }

    function cancelCountdownTimers():Void
    {
        for (t in countdownTimers) { if (t != null) { t.cancel(); t.destroy(); } }
        countdownTimers = [];
    }

    /**
     * Ronda 42: countdown de Psych 0.7/1.0 para mods (psychCompatHud). Imágenes según stageUI:
     * "normal" -> ready/set/go; "pixel" -> pixelUI/ready-pixel, pixelUI/set-pixel, pixelUI/date-pixel;
     * otro -> <uiPrefix>UI/ready<uiPostfix>... Tick 0 = solo sonido ("3"), 1..3 = imagen, como Psych.
     * Sonidos con sufijo "-pixel" en stages pixel si existen. Devuelve false si faltan imágenes
     * (se usa el countdown de texto de Chimera).
     */
    function psychCountdownTick(step:Int, soundName:String):Bool
    {
        var imgs:Array<String> = switch (stageUI) {
            case "pixel":  ["pixelUI/ready-pixel", "pixelUI/set-pixel", "pixelUI/date-pixel"];
            case "normal": ["ready", "set", "go"];
            default:       ['${uiPrefix}UI/ready${uiPostfix}', '${uiPrefix}UI/set${uiPostfix}', '${uiPrefix}UI/go${uiPostfix}'];
        };
        for (k in imgs) if (!_uiImageExists(k)) return false;
        try
        {
            var modDir = chimera.backend.ModContext.activeModDir;
            if (step >= 1 && step <= 3)
            {
                var spr = new FlxSprite().loadGraphic(Paths.image(imgs[step - 1], null, modDir));
                spr.cameras = [camHUD];
                spr.scrollFactor.set();
                spr.updateHitbox();
                if (isPixelStage) { spr.setGraphicSize(Std.int(spr.width * 6)); spr.updateHitbox(); }
                spr.screenCenter();
                spr.antialiasing = isPixelStage ? false : ClientPrefs.globalAntialiasing;
                var at:Int = (strumLineNotes != null) ? members.indexOf(strumLineNotes) : -1;
                if (at >= 0) insert(at, spr); else add(spr);
                countdownSprites.push(spr);
                FlxTween.tween(spr, {alpha: 0}, Conductor.crochet / 1000, {
                    ease: FlxEase.cubeInOut,
                    onComplete: function(_) { remove(spr, true); spr.destroy(); }
                });
            }
            var snd:openfl.media.Sound = null;
            if (isPixelStage) snd = Paths.sound(soundName + "-pixel", null, modDir);
            if (snd == null) snd = Paths.sound(soundName, null, modDir);
            if (snd != null) FlxG.sound.play(snd, 0.6);
            GameplayCallbacks.onCountdownTick(step);
            return true;
        }
        catch (e:Dynamic)
        {
            trace('[PlayState] psychCountdownTick error: $e');
            return false;
        }
    }

    /**
     * Ronda 127: countdown de Codename (PlayState.countdown real): introSprites[step] (null = solo sonido) e
     * introSounds[step] de CnGame, reasignables desde scripts (Voiid Chronicles: vcUI.updateUI). Imagen en camHUD
     * centrada, fade alpha en 1 crochet (cubeInOut). Devuelve false sin CnGame o si falta alguna imagen
     * (sigue el countdown de Psych / texto como antes).
     */
    function cnCountdownTick(step:Int, soundName:String):Bool
    {
        var game = chimera.codename.CnGame.current;
        if (game == null || game.introSprites == null) return false;
        var sprites:Array<String> = game.introSprites;
        for (k in sprites) if (k != null && k.length > 0 && !_uiImageExists(k)) return false;
        try
        {
            var modDir = chimera.backend.ModContext.activeModDir;
            var key:String = (step >= 0 && step < sprites.length) ? sprites[step] : null;
            var sndKey:String = (game.introSounds != null && step >= 0 && step < game.introSounds.length) ? game.introSounds[step] : null;
            // CountdownEvent de Codename: los scripts pueden cancelar o cambiar spritePath/soundPath/volume/scale.
            var ev = new chimera.codename.CnEvent({swagCounter: step, scale: 1.0, soundPath: sndKey, spritePath: key, volume: 0.6,
                antialiasing: true, sprite: null, sound: null, spriteTween: null});
            var pack = chimera.codename.CnScriptPack.current;
            if (pack != null)
                try { pack.event("onCountdown", ev); } catch (e:Dynamic) { trace('[PlayState] onCountdown (Codename): $e'); }
            if (!ev.cancelled)
            {
                var spPath:String = ev.get("spritePath");
                if (spPath != null && spPath.length > 0 && _uiImageExists(spPath))
                {
                    var spr = new FlxSprite().loadGraphic(Paths.image(spPath, null, modDir));
                    var sc:Float = ev.get("scale") != null ? ev.get("scale") : 1.0;
                    spr.cameras = [camHUD];
                    spr.scrollFactor.set();
                    spr.scale.set(sc, sc);
                    spr.updateHitbox();
                    spr.screenCenter();
                    spr.antialiasing = ev.get("antialiasing") != false && ClientPrefs.globalAntialiasing;
                    add(spr);
                    countdownSprites.push(spr);
                    ev.set("sprite", spr);
                    ev.set("spriteTween", FlxTween.tween(spr, {alpha: 0}, Conductor.crochet / 1000, {
                        ease: FlxEase.cubeInOut,
                        onComplete: function(_) { remove(spr, true); spr.destroy(); }
                    }));
                }
                // Codename: soundPath null/"" = sin sonido (Light It Up lo usa para silenciar el countdown).
                var sPath:String = ev.get("soundPath");
                if (sPath != null && sPath.length > 0)
                {
                    var snd:openfl.media.Sound = null;
                    if (Paths.exists('sounds/' + sPath + '.ogg', modDir)) snd = Paths.sound(sPath, null, modDir);
                    if (snd == null) snd = Paths.sound(soundName, null, modDir);
                    var vol:Float = ev.get("volume") != null ? ev.get("volume") : 0.6;
                    if (snd != null) ev.set("sound", FlxG.sound.play(snd, vol));
                }
            }
            if (pack != null)
                try { pack.event("onPostCountdown", ev); } catch (e:Dynamic) { trace('[PlayState] onPostCountdown (Codename): $e'); }
            GameplayCallbacks.onCountdownTick(step);
            return true;
        }
        catch (e:Dynamic)
        {
            trace('[PlayState] cnCountdownTick error: $e');
            return false;
        }
    }

    function doCountdownTick(step:Int, textStr:String, soundName:String):Void
    {
        if (chimera.codename.CnGame.current != null && cnCountdownTick(step, soundName)) return;
        if (psychCompatHud && psychCountdownTick(step, soundName)) return;
        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        var txt = new FlxText(0, 0, FlxG.width, textStr, 96);
        txt.setFormat(font, 96, FlxColor.fromString("#33205D"), FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        txt.updateHitbox();
        txt.screenCenter();
        txt.x -= FlxG.width * 0.25;
        txt.cameras = [camHUD];
        txt.alpha = 0;
        txt.scale.set(0.5, 0.5);
        add(txt);
        countdownSprites.push(txt);

        FlxTween.tween(txt.scale, {x: 1.2, y: 1.2}, 0.3, {ease: FlxEase.backOut});
        FlxTween.tween(txt, {alpha: 1}, 0.3, {ease: FlxEase.backOut});
        FlxTween.tween(txt.scale, {x: 1.5, y: 1.5}, 0.3, {startDelay: 0.4});
        FlxTween.tween(txt, {alpha: 0}, 0.3, {startDelay: 0.4, onComplete: function(_) { txt.destroy(); }});

        var snd = Paths.sound(soundName);
        if (snd != null) FlxG.sound.play(snd, 0.6);

        // Sesión 9: onCountdownTick(counter) de Psych (0 = "3", 1 = "2", 2 = "1", 3 = "GO").
        GameplayCallbacks.onCountdownTick(step);
    }

    // ============================================================
    //  playSong - AHORA usa AudioManager con claves (String)
    // ============================================================
    /** Claves de audio de la canción (misma elección que antes estaba dentro de playSong). */
    function songAudioKeys():{inst:String, voice:String, voiceOpp:String}
    {
        var variationPostfix = (currentSongVariation != null && currentSongVariation.length > 0) ? currentSongVariation : null;
        var instKey:String = Paths.inst(SONG.song, variationPostfix);
        var voiceKey:String = null;
        var voiceOpponentKey:String = null;
        if (SONG.needsVoices)
        {
            voiceKey = _splitVoiceKey([boyfriend != null ? boyfriend.vocalsFile : null, "Player",
                boyfriend != null ? boyfriend.curCharacter : null], variationPostfix);
            var usedSplitPlayer = (voiceKey != null);
            if (voiceKey == null) voiceKey = Paths.voices(SONG.song, null, null, variationPostfix);
            voiceOpponentKey = _splitVoiceKey([dad != null ? dad.vocalsFile : null, "Opponent",
                dad != null ? dad.curCharacter : null], variationPostfix);
            if (voiceOpponentKey == null && (usedSplitPlayer || voiceKey == null || voiceKey.indexOf("Voices-") != -1))
                voiceOpponentKey = Paths.voicesOpponent(SONG.song, null, variationPostfix);
        }
        return {inst: instKey, voice: voiceKey, voiceOpp: voiceOpponentKey};
    }

    /**
     * Ronda 164: decodifica Inst/Voices durante create() (bajo la pantalla de carga). Antes Paths.sound los cargaba
     * recién en playSong (al "GO"): decodificar el OGG completo (+ EQ propio si está activo) congelaba la pantalla
     * al empezar cada canción. LoadingState.taskPrecacheAudio solo resolvía las rutas (Paths.inst devuelve la clave).
     */
    function precacheSongAudio():Void
    {
        var t0 = haxe.Timer.stamp();
        var keys = songAudioKeys();
        var n = 0;
        for (k in [keys.inst, keys.voice, keys.voiceOpp])
            if (k != null) { try { if (Paths.sound(k) != null) n++; } catch (e:Dynamic) {} }
        trace('[PlayState] audio precargado: $n archivo(s) en ${Math.round((haxe.Timer.stamp() - t0) * 1000)} ms');
    }

    function playSong():Void
    {
        // Sistema real de "Song Variations" — postfix real vacío = sin
        // sufijo (variación base), cualquier otro valor real activa el
        // fallback con verificación de existencia ya implementado en
        // Paths.inst/voices.
        var variationPostfix = (currentSongVariation != null && currentSongVariation.length > 0) ? currentSongVariation : null;

        var keys = songAudioKeys();
        var instKey:String = keys.inst;
        if (instKey != null) {
            AudioManager.playMusic(instKey, 1, false);
            AudioManager.armWatchdog(instKey, 1, false);
            songLength = AudioManager.getMusicLength();
            if (songLength <= 0) songLength = 1;
        } else {
            songLength = 1;
            trace('[PlayState] No se encontró Instrumental para: ' + SONG.song);
        }

        if (SONG.needsVoices) {
            // Paths.voices() ahora verifica existencia real del archivo
            // antes de devolver la key (antes siempre "existía" de forma
            // optimista) — muchos mods fan-made declaran needsVoices:true
            // en el chart pero nunca incluyen Voices.ogg real (cantan todo
            // integrado en el Inst). Sin voces reales, el gameplay sigue
            // 100% normal con solo el instrumental — esto NO es un error
            // que deba bloquear ni degradar nada más.
            // Ronda 55l: Psych 1.0 generateSong: jugador = Voices-<boyfriend.vocalsFile | "Player">, si no existe
            // Voices.ogg; oponente = Voices-<dad.vocalsFile | "Opponent"> solo si existe. Antes Voices.ogg tenía
            // prioridad: un mod con Voices.ogg completo + Voices-Player/Opponent sonaba con el oponente DOBLE.
            // Se prueba además Voices-<personaje> (ports de V-Slice sin vocals_file en el JSON).
            var voiceKey:String = keys.voice;
            if (voiceKey != null) {
                AudioManager.playVocals(voiceKey, 1, false);
            } else {
                trace('[PlayState] Sin archivo de voces para "${SONG.song}" (needsVoices=true pero no existe Voices.ogg) — continuando solo con Instrumental.');
            }
            var voiceOpponentKey:String = keys.voiceOpp;
            if (voiceOpponentKey != null && voiceOpponentKey != voiceKey) {
                AudioManager.playVocals(voiceOpponentKey, 1, false);
            }
        }
        countdownStep = 5;

        #if DISCORD_ALLOWED
        // Diferido un frame (FlxTimer 0): la actualización de Discord no
        // debe competir nunca con el arranque real del gameplay — si algo
        // falla en la frontera nativa de hxdiscord_rpc en este instante
        // exacto (justo cuando termina el countdown), no debe poder
        // interferir con el resto de playSong()/onSongStart.
        var diffNameSnapshot = CoolUtil.difficultyFromInt(storyDifficulty).toUpperCase();
        var isStoryModeSnapshot = isStoryMode;
        var weekDisplayNameSnapshot:String = null;
        if (isStoryModeSnapshot)
        {
            var week = WeekData.getStoryWeek(storyWeek);
            if (week != null) weekDisplayNameSnapshot = week.storyName;
        }
        var songNameSnapshot = SONG.song;
        new flixel.util.FlxTimer().start(0, function(_) {
            try
            {
                DiscordClient.resetTimestamp();
                DiscordClient.setGameplayPresence(songNameSnapshot, diffNameSnapshot, isStoryModeSnapshot, weekDisplayNameSnapshot);
            }
            catch (e:Dynamic) { trace('[PlayState] Error actualizando Discord (no crítico): $e'); }
        });
        #end

        #if HSCRIPT_ALLOWED
        ModScriptManager.callSongEvent("onSongStart", HScriptManager.EMPTY_ARGS);
        chimera.vslice.VSliceRuntime.simple("onSongStart", "SONG_START"); // Ronda 179
        #end
    }

    // Ronda 55t: F10 mide también el draw (CPU) para ubicar caídas de FPS que no están en update.
    override public function draw():Void
    {
        PerfProfiler.begin(PerfProfiler.DRAW);
        if (PerfProfiler.enabled && subState == null) _drawProfiled();
        else super.draw();
        PerfProfiler.end(PerfProfiler.DRAW);
    }

    /**
     * Ronda 107: mismo recorrido que FlxGroup.draw pero midiendo cada miembro (solo con F10 activo): el objeto
     * más caro del frame se informa en las líneas HITCH ("objeto: tag/clase ms").
     */
    var _drawProfiledErrLogged:Bool = false;
    function _drawProfiled():Void
    {
        @:privateAccess var oldDefault = flixel.FlxCamera._defaultCameras;
        @:privateAccess if (_cameras != null) flixel.FlxCamera._defaultCameras = _cameras;
        var topMs:Float = 0;
        var top:flixel.FlxBasic = null;
        for (basic in members)
        {
            if (basic == null || !basic.exists || !basic.visible) continue;
            var t0:Float = haxe.Timer.stamp();
            // Ronda 173: un draw que tira excepción (cámara null de script) no debe tumbar el juego con F10.
            try { basic.draw(); }
            catch (e:Dynamic) { if (!_drawProfiledErrLogged) { _drawProfiledErrLogged = true; trace('[PlayState] Error en draw (F10) de ${Type.getClassName(Type.getClass(basic))}: $e'); } }
            var ms:Float = (haxe.Timer.stamp() - t0) * 1000;
            if (ms > topMs) { topMs = ms; top = basic; }
        }
        @:privateAccess flixel.FlxCamera._defaultCameras = oldDefault;
        if (top != null && topMs >= 2)
        {
            var name:String = null;
            for (k in luaSprites.keys()) if (luaSprites.get(k) == top) { name = 'lua:' + k; break; }
            if (name == null) name = top == stage ? "stage" : (top == notes ? "notes" : (top == strumLineNotes ? "strums" : Type.getClassName(Type.getClass(top))));
            PerfProfiler.noteDrawTop(name, topMs);
        }
    }

    override public function update(elapsed:Float):Void
    {
        // Sistema real de calidad adaptativa — monitorea el rendimiento
        // real cada frame y ajusta automáticamente el nivel de calidad
        // real (consultado por stages/shaders/AudioAnalyzer) para
        // mantener estabilidad y fluidez sin necesitar ajuste manual del
        // usuario en Opciones.
        chimera.backend.PerformanceManager.update(elapsed);

        // Ronda 54: botplay/práctica activados en cualquier momento de la canción
        // (ClientPrefs.botplaySaved, pausa, setProperty('cpuControlled') desde Lua)
        // invalidan el guardado de score, como Psych.
        if (!_usedAssist && (cpuControlled || practiceMode)) _usedAssist = true;

        // Ronda 74: ESPACIO arranca la canción siguiente de la week (ver startCountdown).
        if (_waitingStartKey && FlxG.keys.justPressed.SPACE)
        {
            _waitingStartKey = false;
            storyWaitForStart = false;
            if (_startPrompt != null)
            {
                FlxTween.cancelTweensOf(_startPrompt);
                remove(_startPrompt, true);
                _startPrompt.destroy();
                _startPrompt = null;
            }
            startCountdown();
        }

        // Blindaje de última instancia real: hasta ahora solo se protegía
        // la ejecución de scripts de mods (updateScripts/stage.updateScript)
        // con try/catch — pero el freeze real persistía pese a eso,
        // confirmando que la excepción escapaba de OTRO punto dentro de
        // update() que no estaba protegido (o incluso del propio ciclo
        // interno de FlxTween al actualizar un tween ya corrupto de un
        // frame anterior, que Flixel ejecuta automáticamente). En vez de
        // seguir cazando la línea exacta indefinidamente, se envuelve el
        // CUERPO COMPLETO real de update() (ahora en updateGameplay) en
        // un try/catch de máximo nivel — sin importar en qué línea
        // interna ocurra cualquier excepción no prevista, el frame
        // simplemente se saltea en vez de congelar todo el gameplay
        // mientras el audio sigue sonando.
        PerfProfiler.begin(PerfProfiler.FRAME);
        try
        {
            updateGameplay(elapsed);
        }
        catch (e:Dynamic)
        {
            trace('[PlayState] Excepción atrapada en update() completo (frame salteado, gameplay NO congelado): $e');
        }
        PerfProfiler.end(PerfProfiler.FRAME);
    }

    function updateGameplay(elapsed:Float):Void
    {
        PerfProfiler.begin(PerfProfiler.SUPER);
        super.update(elapsed);
        PerfProfiler.end(PerfProfiler.SUPER);

        // canSkip real de startVideo(): mantener ENTER ~1s salta la
        // cutscene actual (patrón real de Psych, VIDEOS_ALLOWED).
        if (videoCutscene != null)
        {
            if (_videoCanSkip && FlxG.keys.pressed.ENTER)
            {
                _videoSkipHeld += elapsed;
                if (_videoSkipHeld >= 1.0)
                {
                    _videoSkipHeld = 0;
                    try { videoCutscene.stop(); } catch (e:Dynamic) {}
                    finishVideoCutscene();
                }
            }
            else _videoSkipHeld = 0;
        }

        // TRACE DIAGNÓSTICO REAL PERIÓDICO — pedido explícito de
        // investigación (shader que no cubre a los personajes pese a
        // aplicarse correctamente sin error). Confirma cada 3 segundos
        // reales el estado EXACTO de camGame.filters (cantidad y tipo
        // real de cada uno) y las cámaras reales asignadas a dad/
        // boyfriend en ESE momento — para confirmar con certeza si algo
        // los cambia dinámicamente durante gameplay activo, algo que el
        // análisis de código estático no pudo confirmar.
        #if debug
        _shaderDiagTimer += elapsed;
        if (_shaderDiagTimer >= 3.0)
        {
            _shaderDiagTimer = 0;
            var filterCount = (camGame != null && camGame.filters != null) ? camGame.filters.length : -1;
            var filterTypes = (camGame != null && camGame.filters != null) ? [for (f in camGame.filters) f != null ? Type.getClassName(Type.getClass(f)) : "NULL_REAL"].join(", ") : "N/A";
            var dadCamName = (dad != null && dad.cameras != null && dad.cameras.length > 0) ? (dad.cameras[0] == camGame ? "camGame" : (dad.cameras[0] == camHUD ? "camHUD" : "OTRA/desconocida")) : "sin cámara";
            var bfCamName = (boyfriend != null && boyfriend.cameras != null && boyfriend.cameras.length > 0) ? (boyfriend.cameras[0] == camGame ? "camGame" : (boyfriend.cameras[0] == camHUD ? "camHUD" : "OTRA/desconocida")) : "sin cámara";
            trace('[PlayState DIAG SHADER] camGame.filters real: $filterCount filtro(s) [$filterTypes] — dad.cameras[0] real=$dadCamName, boyfriend.cameras[0] real=$bfCamName, camGame.filtersEnabled real=${camGame != null ? Std.string(camGame.filtersEnabled) : "N/A"}');
        }
        #end

        // Sistema real de "Modcharts avanzados" — pedido explícito.
        // update() dispara transiciones encoladas y avanza las que ya
        // están en curso; apply() aplica el offset acumulado real a las
        // notas/strumline del jugador. Se hace cada frame real (no solo
        // por step), para que las transiciones se vean suaves.
        if (modManager != null)
        {
            modManager.update(elapsed, curStep);
            modManager.apply();
        }

        if (AudioManager.isMusicPlaying())
        {
            // CRÍTICO: sistema real de sincronización suave con resync
            // por drift — mismo patrón real confirmado que usan Kade
            // Engine y Psych Engine ("Vocals Sync overhaul"). Leer
            // getMusicTime() directo cada frame (comportamiento anterior)
            // produce saltos discretos reales, ya que el buffer de audio
            // de OpenAL se actualiza en bloques (chunks), no de forma
            // continua — esto se siente como jitter/latencia aunque
          // matemáticamente esté "sincronizado". La solución real: avanzar
            // songPosition suavemente con elapsed real (delta time de
            // Flixel, granularidad de frame, mucho más fina), y solo
            // "corregir" (resync) tomando el valor real de OpenAL cuando
            // la diferencia acumulada supera un umbral de tolerancia real
            // (25ms, mismo valor real usado por Kade Engine) — evita
            // tanto el jitter de leer OpenAL directo como el desync real
            // a largo plazo de solo sumar elapsed sin nunca corregir.
            var realMusicTime = AudioManager.getMusicTime() - Conductor.offset;
            var drift = realMusicTime - Conductor.songPosition;
            if (drift > 25 || drift < -20)
            {
                Conductor.songPosition = realMusicTime; // resync real — drift real detectado, corregir de golpe
                AudioManager.resyncVocals(Conductor.songPosition + Conductor.offset); // mismo patrón real que Kade: las voces son canales OpenAL independientes, pueden derivar por separado del instrumental
            }
            else
                Conductor.songPosition += elapsed * 1000; // avance suave real — dentro de tolerancia, no hace falta corregir
        }
        else if (startedCountdown && !paused && countdownStep < 5)
            Conductor.songPosition += elapsed * 1000;

        // Watchdog de reconexión: si el dispositivo de audio se
        // desconectó (auriculares, etc.), esto reintenta la reproducción
        // en el dispositivo activo actual del sistema — debe correr ANTES
        // del chequeo de "fin de canción" de abajo, para no terminar la
        // canción por error solo porque el audio se cortó momentáneamente.
        if (!paused && countdownStep >= 5)
            AudioManager.checkAudioWatchdog();

        // ── Pre-carga real anticipada de eventos/note types (SyncGuard) ──
        // Pedido explícito del usuario: la carga lazy real (eventos/note
        // types cargados solo cuando se necesitan, no de antemano en
        // LoadingState) puede causar lag/desync real si ocurre justo en
        // el instante exacto en que la nota/evento aparece. Escanea el
        // chart real ~2 segundos hacia adelante y dispara la carga con
        // margen de sobra, para que termine "en el fondo" antes de que
        // realmente haga falta.
        if (!paused && countdownStep >= 5)
            chimera.backend.SyncGuard.preloadUpcoming(Conductor.songPosition, timedEvents, unspawnNotes);

        // ── Disparar eventos del formato "raíz por tiempo" (V-Slice) ──
        // CRÍTICO: bug real definitivo confirmado con certeza matemática
        // absoluta — este camino real (unspawnEvents) y el otro sistema
        // real de eventos (timedEvents, más abajo en update(), cargado
        // vía LoadingState.preloadedData.events) leen la MISMA fuente
        // real (SONG.events), causando que CADA evento del chart se
        // dispare EXACTAMENTE 2 VECES. Confirmado con evidencia real
        // exacta (count_slideAkiro.lua, evento real de Rivalry): el
        // script del mod estaba correctamente escrito sin ningún bug
        // propio, pero su onEvent se llamaba 2 veces por cada disparo
        // real del chart, generando sprites duplicados
        // ("unoaparece"/"dosaparece"/etc reales sin límite aparente).
        // Se desactiva este camino real (más viejo/redundante),
        // dejando timedEvents como la ÚNICA fuente real de disparo — es
        // el sistema más reciente, con soporte de custom_events/ y
        // lazy loading ya confirmado funcionando correctamente.
        /*
        if (!paused && countdownStep >= 5)
        {
            while (nextEventIdx < unspawnEvents.length && Conductor.songPosition >= unspawnEvents[nextEventIdx].time)
            {
                for (ev in unspawnEvents[nextEventIdx].events)
                    triggerEvent(ev.eventName, ev.value1, ev.value2, ev.params);
                nextEventIdx++;
            }
        }
        */

        // ── Detectar fin de canción — forzar por tiempo ──
        if (!endingSong && !paused && countdownStep >= 5 && songLength > 100)
        {
            if (!AudioManager.isMusicPlaying() || Conductor.songPosition >= songLength)
                endSong();
        }

        // onUpdate se dispara UNA sola vez vía updateScripts() (más abajo),
        // que ya cubre TODOS los scripts activos (canción, eventos, note
        // types). Antes también se llamaba acá vía callSongEvent, dando
        // DOBLE ejecución de onUpdate por frame — esto hacía que contadores
        // incrementados en onUpdate (ej. timers de eco en note types tipo
        // Sword) avanzaran al doble de velocidad real, y en general
        // duplicaba el costo de ejecutar scripts sin ningún motivo.
        //
        // IMPORTANTE: solo corre cuando countdownStep >= 5 (la canción ya
        // arrancó de verdad) — antes se ejecutaba también durante el
        // countdown, mucho antes de que onSongStart (disparado en
        // playSong(), al terminar el countdown) tuviera oportunidad de
        // inicializar el estado que muchos scripts asumen listo en su
        // primer onUpdate (ej. shakey_arrows.lua llenando su array de
        // posiciones en onSongStart — sin este guard, su onUpdate corría
        // durante el countdown contra un array todavía vacío, crasheando
        // con "attempt to index a nil value").
        // Blindaje de última instancia: cualquier script de mod corriendo
        // cada frame puede, en teoría, disparar una excepción que escape
        // de todos los try/catch internos (ej. dentro del propio motor de
        // FlxTween al actualizar un tween creado con un objeto inválido,
        // fuera de nuestro control directo). Sin este try/catch acá,
        // cuando eso pasaba, la excepción escapaba de update() completo,
        // dejando el frame visualmente congelado (nada más del ciclo de
        // update/draw corría) mientras el audio — en su propio hilo —
        // seguía sonando con total normalidad. Confirmado real por el
        // usuario: "el juego se queda congelado y la música reproduciendo
        // como si nada". Con este try/catch, en el peor caso se saltea
        // UN frame de scripts, sin congelar el resto del gameplay.
        if (chimera.vslice.VSliceRuntime.active != null) // Ronda 179: módulos V-Slice, también durante el countdown
        {
            try { chimera.vslice.VSliceRuntime.update(elapsed); }
            catch (e:Dynamic) { trace('[PlayState] V-Slice update: $e'); }
        }
        if (countdownStep >= 5)
        {
            PerfProfiler.begin(PerfProfiler.SCRIPTS);
            try { ModScriptManager.updateScripts(elapsed); }
            catch (e:Dynamic) { trace('[PlayState] Excepción atrapada en updateScripts (frame salteado, no congelado): $e'); }
            PerfProfiler.end(PerfProfiler.SCRIPTS);
        }

        if (stage != null && countdownStep >= 5)
        {
            PerfProfiler.begin(PerfProfiler.STAGE);
            try { stage.updateScript(elapsed); }
            catch (e:Dynamic) { trace('[PlayState] Excepción atrapada en stage.updateScript: $e'); }
            PerfProfiler.end(PerfProfiler.STAGE);
        }

        if (!paused)
        {
            PerfProfiler.begin(PerfProfiler.SPAWN);
            spawnNotes();
            PerfProfiler.end(PerfProfiler.SPAWN);
            PerfProfiler.begin(PerfProfiler.NOTES);
            updateNotes(elapsed);
            updateHoldSplashes();
            HScriptManager.flushPendingTexts(); // Ronda 111
            PerfProfiler.end(PerfProfiler.NOTES);
            // Disparar eventos con timestamp exacto (ms)
            PerfProfiler.begin(PerfProfiler.EVENTS);
            while (timedEvents.length > 0 && Conductor.songPosition >= timedEvents[0].time)
            {
                var ev = timedEvents.shift();
                triggerEvent(ev.name, ev.value1, ev.value2, ev.params);
            }
            PerfProfiler.end(PerfProfiler.EVENTS);
            health = FlxMath.lerp(health, targetHealth, FlxMath.bound(elapsed * healthLerp, 0, 1));
            PerfProfiler.begin(PerfProfiler.INPUT);
            handleInput();
            handleHolds();
            handleOpponentHolds();
            PerfProfiler.end(PerfProfiler.INPUT);
            checkDeath();

            // cameraSpeed (Psych): multiplica la velocidad. Mods -> fórmula de Psych 0.6/0.7
            // (elapsed * 2.4 * cameraSpeed); contenido base -> la de Chimera (0.15 * 60 * elapsed).
            var lerpVal:Float = FlxMath.bound((psychCompatHud ? 2.4 : 0.15 * 60) * elapsed * cameraSpeed, 0, 1);
            camFollowPos.setPosition(
                FlxMath.lerp(camFollowPos.x, camFollow.x, lerpVal),
                FlxMath.lerp(camFollowPos.y, camFollow.y, lerpVal)
            );

            if (psychCompatHud)
            {
                // Ronda 143: Psych exacto (PlayState.update): con camZooming el zoom SIEMPRE vuelve a defaultCamZoom,
                // aunque la opción de zoom por beat esté apagada. Antes el retorno dependía de esa opción y, si el zoom
                // quedaba por debajo del default, se forzaba de golpe cada frame (peleaba con doTweenZoom de modcharts
                // como voidmatt/Banger: 0.05 -> sin retorno o parpadeo). Los tweens de scripts ganan igual: el
                // FlxTweenManager se actualiza después del state.
                if (camZooming) camGame.zoom = FlxMath.lerp(defaultCamZoom, camGame.zoom, Math.exp(-elapsed * 3.125 * camZoomingDecay));
            }
            else if (cachedCameraZoomOnBeat)
            {
                if (camGame.zoom > defaultCamZoom * 1.01)
                {
                    targetZoom = FlxMath.lerp(targetZoom, defaultCamZoom, 0.05 * 60 * elapsed);
                }
                else
                {
                    targetZoom = defaultCamZoom;
                    camGame.zoom = defaultCamZoom;
                }
                camGame.zoom = FlxMath.lerp(camGame.zoom, targetZoom, zoomLerp * 60 * elapsed);
            }

            // Sesión 9: decaimiento del zoom de HUD por "Add Camera Zoom" (Psych: exp(-dt*3.125)).
            // Ronda 98: mods (Psych) — con camZooming el HUD vuelve SIEMPRE a zoom 1 como en Psych
            // (lerp(1, zoom, exp(-dt*3.125*decay))). Scripts que suman a camHUD.zoom en beatHit dependían
            // de esto; antes solo decaía la parte de "Add Camera Zoom" y el zoom se acumulaba sin retorno.
            if (psychCompatHud && camZooming && camHUD != null)
            {
                camHUD.zoom = FlxMath.lerp(1, camHUD.zoom, Math.exp(-elapsed * 3.125 * camZoomingDecay));
                hudZoomBump = 0;
            }
            else if (hudZoomBump != 0 && camHUD != null)
            {
                if (Math.abs(hudZoomBump) > 0.0001)
                {
                    var decayed:Float = hudZoomBump * (1 - Math.exp(-elapsed * 3.125));
                    hudZoomBump -= decayed;
                    camHUD.zoom -= decayed;
                }
                else
                {
                    camHUD.zoom -= hudZoomBump;
                    hudZoomBump = 0;
                }
            }

            // ---------- DETECCIÓN DE BAJOS (Bass Zoom) ----------
            if (cachedBassZoomEnabled && AudioManager.isMusicPlaying())
            {
                bassSampleCounter++;
                if (bassSampleCounter >= 3)
                {
                    bassSampleCounter = 0;
                    var spectrum = AudioAnalyzer.getRealSpectrum();
                    if (spectrum != null && spectrum.length > 0)
                    {
                        var numBands:Int = Std.int(Math.min(12, spectrum.length));
                        var bassAvg:Float = 0;
                        for (i in 0...numBands) bassAvg += spectrum[i];
                        bassAvg /= numBands;

                        // CRÍTICO: con el AudioAnalyzer REAL (RMS genuino
                        // del buffer PCM, no la simulación matemática de
                        // antes), el nivel de audio es más dinámico y
                        // cruza el umbral con más frecuencia — el mismo
                        // salto fijo de zoom (0.03) que se sentía bien con
                        // datos simulados suaves ahora se siente "muy
                        // fuerte" con datos reales más nerviosos
                        // (confirmado real por el usuario). Se reduce la
                        // intensidad real del salto y se agrega un
                        // cooldown mínimo entre activaciones, para que el
                        // efecto reaccione a golpes reales de graves sin
                        // sentirse como vibración constante excesiva.
                        var now = FlxG.game.ticks / 1000;
                        if (bassAvg > 0.55 && (now - lastBassZoomTime) >= 0.12)
                        {
                            lastBassZoomTime = now;
                            if (!bassZoomActive)
                            {
                                bassZoomActive = true;
                                var tweenObj = { value: 0.0 };
                                if (bassZoomTween != null)
                                {
                                    bassZoomTween.cancel();
                                    bassZoomTween = null;
                                }
                                bassZoomTween = FlxTween.tween(tweenObj, { value: 0.016 }, 0.15, {
                                    ease: FlxEase.quadOut,
                                    onUpdate: function(_) {
                                        bassZoomOffset = tweenObj.value;
                                    },
                                    onComplete: function(_) {
                                        bassZoomTween = FlxTween.tween(tweenObj, { value: 0 }, 0.35, {
                                            ease: FlxEase.quadIn,
                                            onUpdate: function(_) {
                                                bassZoomOffset = tweenObj.value;
                                            },
                                            onComplete: function(_) {
                                                bassZoomOffset = 0;
                                                bassZoomActive = false;
                                                bassZoomTween = null;
                                            }
                                        });
                                    }
                                });
                            }
                            else
                            {
                                if (bassZoomTween != null)
                                {
                                    bassZoomTween.cancel();
                                    bassZoomTween = null;
                                    bassZoomActive = false;
                                }
                            }
                        }
                    }
                }
            }
            else if (bassZoomActive || bassZoomOffset != 0)
            {
                // Se desactivó la opción (o se detuvo la música) mientras un
                // zoom de graves estaba en curso: limpiar el offset en vez de
                // dejarlo "pegado" al zoom de la cámara indefinidamente.
                if (bassZoomTween != null) { bassZoomTween.cancel(); bassZoomTween = null; }
                bassZoomOffset = 0;
                bassZoomActive = false;
            }
            // Ronda 143: se aplica solo la DIFERENCIA con el frame anterior. Antes se sumaba el offset completo cada
            // frame: sin el lerp de retorno (opción de zoom apagada o camZooming = false) el zoom crecía sin límite.
            if (bassZoomOffset != _bassZoomApplied)
            {
                camGame.zoom += bassZoomOffset - _bassZoomApplied;
                _bassZoomApplied = bassZoomOffset;
            }
            // ------------------------------------------------

            if (trailBF != null) trailBF.update(elapsed);
            if (trailDAD != null) trailDAD.update(elapsed);
            if (trailGF != null) trailGF.update(elapsed);
        }

        PerfProfiler.begin(PerfProfiler.HUD);
        updateHUD();
        PerfProfiler.end(PerfProfiler.HUD);

        var healthPercent = Math.round((health / maxHealth) * 100);
        if (healthPercent != lastHealthPercent)
        {
            lastHealthPercent = healthPercent;
            if (healthPercentText != null)
            {
                healthPercentText.text = healthPercent + "%";
                healthPercentText.x = healthBarBG.x + healthBarBG.width / 2 - healthPercentText.width / 2;
            }
        }

        if (songLength > 0)
        {
            var pos:Float = Conductor.songPosition < 0 ? 0 : Conductor.songPosition;
            var newPercent:Float = FlxMath.bound(pos / songLength, 0, 1);
            if (newPercent != songPercent)
            {
                songPercent = newPercent;
                // CRÍTICO: NO se asigna timeBar.percent manualmente acá —
                // FlxBar ya tiene un binding automático real (construido
                // con el 5to/6to parámetro "this, 'songPercent'") que lee
                // este mismo campo por reflexión en su propio update()
                // cada frame. Asignar timeBar.percent manualmente ACÁ
                // TAMBIÉN generaba una doble actualización redundante en
                // el mismo frame — bug real confirmado como causa del
                // parpadeo real reportado por el usuario.
            }

            timeUpdateCounter += elapsed;
            if (timeUpdateCounter >= 1.0 && timeTxt != null)
            {
                timeUpdateCounter = 0;
                var curSec:Int = Std.int(Math.floor(pos / 1000));
                var totSec:Int = Std.int(Math.floor(songLength / 1000));
                var newStr = '${Std.int(curSec / 60)}:${curSec % 60 < 10 ? "0" : ""}${curSec % 60} / ${Std.int(totSec / 60)}:${totSec % 60 < 10 ? "0" : ""}${totSec % 60}';
                if (newStr != timeStrCache)
                {
                    timeStrCache = newStr;
                    timeTxt.text = newStr;
                }
            }
        }
        else
        {
            if (songPercent != 0)
            {
                songPercent = 0;
                if (timeTxt != null && timeTxt.text != "0:00 / 0:00")
                {
                    timeTxt.text = "0:00 / 0:00";
                }
            }
        }

        if (shaderManager != null) shaderManager.update(elapsed);
        if (scriptedShaderManager != null) scriptedShaderManager.updateAll(elapsed);

        // NOTA: el bloque viejo real que cortaba dad.isSustaining acá
        // basándose en _dadSustainEnd (un timestamp matemático de la
        // nota) se eliminó — bug real confirmado: cortaba la animación
        // de canto del oponente A MITAD DE CAMINO si _dadSustainEnd se
        // alcanzaba antes de que la animación real terminara de
        // reproducirse, en vez de esperar el mecanismo real (portado de
        // Psych) que congela en el último frame real y solo llama
        // dance() cuando corresponde de verdad (holdTimer/singDuration
        // en Character.update()). Este bloque quedó activo por error
        // tras el fix anterior, conflictuando con el mecanismo correcto.
        // Mismo motivo real por el que se eliminó el bloque equivalente
        // de gf (_gfSustainEnd) que vivía justo acá.

        if (boyfriend != null && !boyfriend.isSustaining
            && boyfriend.animation.curAnim != null
            && boyfriend.animation.curAnim.name.startsWith("sing"))
        {
            if (boyfriend.holdTimer >= Conductor.stepCrochet * boyfriend.singDuration / 1000)
                boyfriend.dance();
        }

        // NOTA: el mecanismo de sustain real para dad/gf ahora vive
        // completo dentro de Character.update() (portado del código
        // fuente real de Psych Engine) — ya no hace falta este chequeo
        // paralelo acá, que además podía generar doble llamada real a
        // dance() en el mismo frame si ambos mecanismos coincidían.

        if (maxComboStatText != null)
        {
            var factor:Float = (Math.sin(FlxG.game.ticks / 1000 * 2.0) + 1) * 0.5;
            maxComboStatText.color = FlxColor.interpolate(0xFF33205D, FlxColor.WHITE, factor);
        }

        // Ronda 54: onUpdatePost al final del frame (Psych), mismo guard que onUpdate.
        if (countdownStep >= 5)
        {
            PerfProfiler.begin(PerfProfiler.SCRIPTS_POST);
            try { ModScriptManager.updateScriptsPost(elapsed); }
            catch (e:Dynamic) { trace('[PlayState] Excepción atrapada en updateScriptsPost (frame salteado, no congelado): $e'); }
            PerfProfiler.end(PerfProfiler.SCRIPTS_POST);
        }
        // Ronda 166: filtros de cámara que dejan la pantalla negra por valores iniciales del mod (ver EffectGuard).
        try
        {
            if (_guardCams == null) _guardCams = [camGame, camHUD, camOther];
            chimera.backend.EffectGuard.update(elapsed, _guardCams);
        }
        catch (e:Dynamic) {}
        if (chimera.codename.CnScriptPack.current != null && !paused && countdownStep >= 5)
        {
            try { chimera.codename.CnScriptPack.current.updateEvents(Conductor.songPosition); }
            catch (e:Dynamic) { trace('[PlayState] Codename eventos: $e'); }
        }
        if (vcModchart != null && !paused)
        {
            try { vcModchart.update(elapsed); }
            catch (e:Dynamic) { trace('[PlayState] VCModchart.update error: $e'); vcModchart.destroy(); vcModchart = null; }
        }
    }

    // ============================================================
    //  HANDLERS DE NOTAS (sin cambios)
    // ============================================================

    /**
     * Resuelve el bind de teclado para la columna `i` según la cantidad de
     * teclas del chart. Con 4 teclas usa los binds legacy con nombre
     * direccional (note_left/down/up/right) para no romper compatibilidad
     * con configuraciones/mods ya guardados. Con 5-9 teclas usa
     * ClientPrefs.multikeyBinds, un layout dedicado por keyCount (la
     * posición física óptima de cada columna cambia según cuántas haya:
     * ej. la columna 0 es "D" en 5K pero "A" en 8K).
     */
    // Ronda 54: nombres "note_<dir>" precalculados (antes se concatenaban 2-3 veces por columna por frame).
    static var _noteBindNames:Array<String> = null;
    var _holdPressed:Array<Bool> = [];
    var _frameBinds:Array<Array<flixel.input.keyboard.FlxKey>> = [];

    function getNoteBind(i:Int):Array<flixel.input.keyboard.FlxKey>
    {
        if (i >= keyCount) return [flixel.input.keyboard.FlxKey.SPACE]; // Ronda 85: columna extra
        if (keyCount <= 4 && i < Note.directionArray.length)
        {
            if (_noteBindNames == null) _noteBindNames = [for (d in Note.directionArray) "note_" + d];
            return ClientPrefs.keyBinds[_noteBindNames[i]];
        }
        return ClientPrefs.getMultikeyBind(keyCount, i);
    }

    function handleHolds():Void
    {
        if (cpuControlled || boyfriend == null) return;

        // NOTA REAL: holdTimer/isSustaining asignados en este bloque YA
        // NO CONTROLAN el comportamiento real de BF en Character.hx —
        // ese mecanismo se reemplazó por completo por lastHit/tryDance()
        // (portado de Codename Engine), que se actualiza directamente en
        // playAnim() cada vez que se reproduce una animación de canto
        // real. Este bloque queda como código inofensivo (no rompe nada
        // real), pero las asignaciones de abajo no tienen efecto real
        // sobre cuándo BF vuelve a idle — se mantiene documentado para no
        // generar confusión futura sobre qué sistema real es el activo.
        var anySustainHit = false;
        // Ronda 54: una sola pasada sobre notes (antes: una pasada + un closure por tecla presionada).
        var anyPressed = false;
        _holdPressed.resize(keyCount + extraColumns);
        for (i in 0...keyCount + extraColumns)
        {
            var binds = getNoteBind(i);
            var p = (binds != null && FlxG.keys.anyPressed(binds)) || _padCol(i, 1);
            _holdPressed[i] = p;
            if (p) anyPressed = true;
        }

        if (anyPressed)
        {
            var tolerance:Float = 80;
            var pressed = _holdPressed;
            notes.forEachAlive(function(note:Note)
            {
                if (!note.mustPress || !note.isSustainNote || note.noteData < 0 || note.noteData >= pressed.length || !pressed[note.noteData]) return;
                var timeDiff:Float = Conductor.songPosition - note.strumTime;
                if (timeDiff >= -tolerance && timeDiff <= note.sustainLength + tolerance)
                {
                    anySustainHit       = true;
                    boyfriend.holdTimer = 0;
                    boyfriend.isSustaining = true;
                    if (!note.wasHit) noteHit(note);
                }
            });
        }

        if (!anySustainHit && boyfriend.isSustaining)
        {
            boyfriend.isSustaining = false;
            boyfriend.holdTimer    = 0;
        }
    }

    /**
     * Mismo espíritu real que handleHolds() (el sistema de BF que SÍ
     * funciona correctamente), pero adaptado a dad/gf: como son
     * controlados por CPU (sin tecla física real que revisar), se
     * verifica cada frame si el Conductor.songPosition actual cae DENTRO
     * del rango temporal real de alguna nota de sustain activa del lado
     * del oponente (strumTime hasta strumTime+sustainLength) — si sigue
     * dentro de ese rango, se fuerza el congelamiento real de la
     * animación de canto (sin volver a idle); si ya no hay ninguna nota
     * real cuyo rango contenga el tiempo actual, se libera y puede
     * volver a idle. Pedido explícito del usuario: copiar el sistema
     * real de BF en vez de seguir con el mecanismo de lastHit/callbacks
     * que no terminaba de resolver el comportamiento correcto para dad.
     */
    function handleOpponentHolds():Void
    {
        var tolerance:Float = 80;

        var dadSustainActive = false;
        var gfSustainActive = false;

        notes.forEachAlive(function(note:Note)
        {
            if (note.mustPress || !note.isSustainNote) return;
            var timeDiff:Float = Conductor.songPosition - note.strumTime;
            if (timeDiff >= -tolerance && timeDiff <= note.sustainLength + tolerance)
            {
                if (note.gfNote) gfSustainActive = true;
                else dadSustainActive = true;
            }
        });

        if (dad != null)
        {
            if (dadSustainActive)
            {
                dad.isSustaining = true;
                dad.holdTimer = 0;
                // Congelar directo en el último frame real de la
                // animación de canto — mismo patrón real que BF logra
                // indirectamente vía su propio mecanismo, acá se aplica
                // explícito porque dad no tiene el "held key" real que
                // BF sí usa para mantenerse en el mismo estado.
                if (dad.animation.curAnim != null && Character.isSingAnimNamePublic(dad.animation.curAnim.name) && dad.isAnimationFinished())
                    dad.animation.curAnim.paused = true;
            }
            else if (dad.isSustaining)
            {
                dad.isSustaining = false;
                dad.holdTimer = 0;
            }
        }

        if (gf != null)
        {
            if (gfSustainActive)
            {
                gf.isSustaining = true;
                gf.holdTimer = 0;
                if (gf.animation.curAnim != null && Character.isSingAnimNamePublic(gf.animation.curAnim.name) && gf.isAnimationFinished())
                    gf.animation.curAnim.paused = true;
            }
            else if (gf.isSustaining)
            {
                gf.isSustaining = false;
                gf.holdTimer = 0;
            }
        }
    }

    function spawnNotes():Void
    {
        if (notes == null || unspawnNotes == null || unspawnNotes.length == 0) return;

        var rawSpeed:Null<Float> = SONG.speed;
        var songSpeed:Float = (rawSpeed != null && rawSpeed > 0) ? rawSpeed : 1.0;
        var scrollSpeed:Float = ClientPrefs.getGameplaySetting("scrollspeed", 1.0) * songSpeed * eventScrollMult;
        var threshold:Float = 1500 + (900 / scrollSpeed);

        while (unspawnNotes.length > 0 && (unspawnNotes[0].strumTime + ClientPrefs.noteOffset) - Conductor.songPosition < threshold)
        {
            var note = unspawnNotes.shift();
            if (note == null) continue;
            note.cameras = [camHUD];
            notes.add(note);
            // Sesión 9: onSpawnNote de Psych (args: index en notes, noteData, noteType, isSustainNote, strumTime).
            GameplayCallbacks.onSpawnNote(notes.members.indexOf(note), note.noteData, note.noteType, note.isSustainNote, note.strumTime, note);

            #if HSCRIPT_ALLOWED
            if (note.noteType != null && note.noteType != "" && note.noteType != "Normal")
            {
                var scriptId = "notetype_" + HScriptManager.sanitizeScriptId(note.noteType);
                if (HScriptManager.instance.isActive(scriptId))
                {
                    try {
                        HScriptManager.instance.set(scriptId, "note",      note);
                        HScriptManager.instance.set(scriptId, "noteData",  note.noteData);
                        HScriptManager.instance.set(scriptId, "strumTime", note.strumTime);
                        HScriptManager.instance.call(scriptId, "onNoteCreated", [note.noteData, note.strumTime, note.noteType]);
                    } catch(e:Dynamic) {
                        trace('[PlayState] Error en onNoteCreated de tipo ${note.noteType}: $e');
                    }
                }
            }
            #end
        }
    }

    function updateNotes(elapsed:Float):Void
    {
        if (notes == null) return;

        var rawSpeed:Null<Float> = SONG.speed;
        var songSpeed:Float = (rawSpeed != null && rawSpeed > 0) ? rawSpeed : 1.0;
        var scrollSpeed:Float = ClientPrefs.getGameplaySetting("scrollspeed", 1.0) * songSpeed * eventScrollMult;
        var cpu          = cpuControlled;
        var currentPos   = Conductor.songPosition;
        var notesArr     = notes.members;
        var toRemove     = notesToRemove;
        toRemove.resize(0);

        var smoothScrollFactor:Float = 0.5;

        for (i in 0...notesArr.length)
        {
            var note = notesArr[i];
            if (note == null || !note.exists) continue;

            // Ronda 86: Psych elige strums por mustPress (scripts como ParryNote.lua cambian mustPress/noteData en onCreate; player no se actualizaba).
            var strumGroup = note.mustPress ? playerStrums.members : opponentStrums.members;
            if (strumGroup == null || note.noteData >= strumGroup.length) continue;

            var strum = strumGroup[note.noteData];
            if (strum == null) continue;

            var diff:Float = (note.strumTime + ClientPrefs.noteOffset) - currentPos;
            var yOff:Float = diff * smoothScrollFactor * scrollSpeed * note.multSpeed;

            // Sesión 11: note.offsetX/offsetY (campos de Psych que usan los note types, ej. ParryNote).
            // Ronda 54: Psych Note.followStrumNote. La nota viaja desde su strum sobre el ángulo
            // strum.direction (90 = vertical) y copia x/y/angle/alpha según copyX/copyY/copyAngle/
            // copyAlpha. Así modcharts que mueven, giran, desvanecen o cambian la dirección de
            // los strums (setPropertyFromGroup, noteTween*, strumLineNotes) arrastran sus notas.
            // Ancla X propia de Chimera (centrado + 32) y factor de velocidad 0.5 se conservan.
            var dist:Float = strum.downScroll ? -yOff : yOff;
            note.distance = dist;
            // Ronda 98: multikey centra por el centro visual real del strum (x + baseFrameWidth/2); 4K intacto.
            var noteBaseX:Float = (keyCount != 4)
                ? strum.x + strum.baseFrameWidth * 0.5 - note.width / 2
                : strum.x + (strum.width / 2) - (note.width / 2) + 32;
            if (strum.direction == 90)
            {
                if (note.copyX) note.x = noteBaseX + note.offsetX;
                if (note.copyY) note.y = strum.y + dist + note.offsetY + note.correctionOffset;
            }
            else
            {
                var angleDir:Float = strum.direction * Math.PI / 180;
                if (note.copyX) note.x = noteBaseX + note.offsetX + Math.cos(angleDir) * dist;
                if (note.copyY) note.y = strum.y + note.offsetY + note.correctionOffset + Math.sin(angleDir) * dist;
            }
            if (note.copyAngle) note.angle = strum.direction - 90 + strum.angle + note.offsetAngle;
            if (note.copyAlpha) note.alpha = strum.alpha * note.multAlpha;

            // CRÍTICO: modificadores reales de juego "Hidden"/"Sudden" —
            // pedido explícito del usuario, patrones estándar reales de
            // otros motores de ritmo (osu!/StepMania). Solo aplican a
            // notas del JUGADOR real (note.mustPress) — al oponente no
            // le afecta, ya que el CPU siempre "ve" todas las notas
            // igual, sin importar el modificador visual real del
            // jugador.
            if (note.mustPress && !note.wasHit)
            {
                if (ClientPrefs.hiddenNotes)
                {
                    // Hidden real: la nota se desvanece progresivamente
                    // a medida que se acerca al strumline — invisible
                    // ANTES de llegar (obliga a memorizar el patrón real
                    // en vez de leerlo justo al llegar).
                    var distToHit = Math.abs(diff);
                    var hiddenFadeStart = 400; // ms reales antes del hit donde empieza a desvanecerse
                    if (distToHit < hiddenFadeStart)
                        note.alpha = Math.max(0, distToHit / hiddenFadeStart);
                }
                else if (ClientPrefs.suddenDeath)
                {
                    // Sudden real: la nota permanece invisible hasta
                    // último momento, apareciendo recién muy cerca del
                    // strumline (lo opuesto real de Hidden).
                    var distToHitS = Math.abs(diff);
                    var suddenRevealAt = 250; // ms reales antes del hit donde recién se hace visible
                    note.alpha = (distToHitS < suddenRevealAt) ? 1 : 0;
                }
            }

            // Escalar sustain para que cubra visualmente el espacio entre segmentos
            if (note.isSustainNote && note.frameHeight > 0)
            {
                var segPixels:Float = Conductor.stepCrochet * smoothScrollFactor * scrollSpeed * note.multSpeed;
                var needed:Float    = Math.max(segPixels, 8);
                // Ronda 54: solo recalcular hitbox si la escala cambió (velocidad/BPM/script), como Psych.
                var targetScaleY:Float = needed / note.frameHeight;
                if (Math.abs(note.scale.y - targetScaleY) > 0.0001)
                {
                    note.scale.y = targetScaleY;
                    note.updateHitbox();
                }
                // Ronda 102: downscroll (por columna): el hold se voltea (la punta mira hacia arriba) y cada pieza
                // cuelga HACIA ARRIBA desde su tiempo (espejo exacto de upscroll respecto a la línea de golpe).
                // Antes la pieza colgaba hacia abajo: el hold se estiraba un tramo de más pasando el strum.
                var wantFlip:Bool = strum.downScroll;
                if (note.flipY != wantFlip) note.flipY = wantFlip;
                if (wantFlip && note.copyY && strum.direction == 90) note.y += strum.height - note.height;
            }

            if (note.isSustainNote && currentPos >= note.strumTime)
                note.clipToStrumNote(strum);

            // Ronda 101: pieza de sustain ya tocada (jugador u oponente) se quita apenas termina su tramo.
            // Antes el oponente las dejaba vivas hasta strumTime + sustainLength + 300 ms y las del jugador
            // no tenían salida: la textura del hold quedaba asomando detrás del strum. El canto largo no
            // depende de las piezas (usa _dadSustainEnd/_gfSustainEnd e isSustaining).
            if (note.isSustainNote && note.wasHit && currentPos >= note.strumTime + Conductor.stepCrochet)
            {
                toRemove.push(note);
                continue;
            }

            if (!note.mustPress && currentPos >= note.strumTime && !note.wasHit)
            {
                PerfProfiler.begin(PerfProfiler.OPPHIT);
                opponentNoteHit(note);
                PerfProfiler.end(PerfProfiler.OPPHIT);
                // Notas normales: remover inmediatamente
                // Notas sustain: dejar vivas para que el tracking de isSustaining funcione
                if (!note.isSustainNote)
                    toRemove.push(note);
                continue;
            }

            // Ronda 162: botplay deja pasar notas que no se deben tocar: Psych (goodNoteHit: cpuControlled && ignoreNote
            // -> return), Codename (note.avoid) y hitCausesMiss (notas de daño de Lua que no marcan ignoreNote).
            if (cpu && note.mustPress && currentPos >= note.strumTime && !note.wasHit && !(note.ignoreNote || note.avoid || note.hitCausesMiss))
            {
                PerfProfiler.begin(PerfProfiler.NOTEHIT);
                noteHit(note);
                PerfProfiler.end(PerfProfiler.NOTEHIT);
                continue;
            }

            if (note.mustPress)
            {
                var lateWindow = note.isSustainNote
                    ? note.sustainLength + 300
                    : Note.hitWindow[0];
                if (currentPos > note.strumTime + lateWindow && !note.wasHit)
                {
                    note.tooLate = true;
                    // ignoreNote: no genera miss ni penaliza — simplemente
                    // desaparece, ya que el note type maneja su propia
                    // lógica de éxito/fallo por fuera del scoring normal.
                    // Ronda 162: con botplay nunca hay miss al pasar (Psych: !cpuControlled en la condición de miss).
                    if (!note.ignoreNote && !cpu) noteMiss(note);
                    toRemove.push(note);
                }
            }
            else if (currentPos > note.strumTime + note.sustainLength + 300)
            {
                toRemove.push(note);
            }
        }

        for (note in toRemove)
        {
            notes.remove(note, true);
            returnNote(note);
        }
    }

    function opponentNoteHit(note:Note):Void
    {
        // Sesión 24: opponentNoteHitPre real de Psych -- confirmado 1:1 leyendo
        // PlayState.hx real (ShadowMario/FNF-PsychEngine): se llama como PRIMERA
        // línea de la función, antes de marcar la nota como golpeada y antes de
        // CUALQUIER housekeeping (animación de dad/gf, cámara, volumen de vocals,
        // invalidateNote). "return Function_Stop" cancela TODO eso -- la nota
        // queda viva y sin marcar (note.wasHit sigue false, igual que
        // note.hitByOpponent en Psych real), 100% a cargo del script que
        // canceló. LIMITACIÓN REAL heredada de Psych, no un bug de Chimera: si la
        // nota es un sustain y el script no la invalida/mata él mismo, este
        // callback puede volver a dispararse en el frame siguiente mientras la
        // nota siga viva (mismo comportamiento real del engine original).
        if (GameplayCallbacks.opponentNoteHitPre(notes != null ? notes.members.indexOf(note) : -1, Math.round(Math.abs(note.noteData)), note.noteType, note.isSustainNote, note))
            return;

        note.wasHit = true;
        applyCodenameHit(note, false);
        // Ronda 107: Psych opponentNoteHit -> camZooming = true (salvo tutorial). Scripts que apagan camZooming y
        // dejan camHUD.zoom en 2 (voidmatt Boxing-Match paso 1536) cuentan con que la próxima nota del rival
        // lo reactive y el HUD vuelva a 1; sin esto quedaba ampliado sin retorno.
        if (psychCompatHud && SONG != null && SONG.song != null && SONG.song.toLowerCase() != "tutorial") camZooming = true;
        var character:Character = (note.gfNote && gf != null) ? gf : dad;
        // Ronda 161: "char[i]" (Codename) -> cantan esos personajes del lado.
        var cnSingers = cnNoteSingers(note, character == gf ? 2 : 1);
        if (cnSingers != null)
        {
            for (c in cnSingers) if (c != character) playNoteSingOn(c, note, getOppSingSuffix(note));
            if (!cnSingers.contains(character)) character = null;
        }

        #if HSCRIPT_ALLOWED
        if (note.noteType != null && note.noteType != "")
        {
            var scriptId = "notetype_" + HScriptManager.sanitizeScriptId(note.noteType);
            if (HScriptManager.instance.isActive(scriptId))
            {
                try {
                    HScriptManager.instance.call(scriptId, "onOpponentHit", [note, character]);
                } catch(e:Dynamic) {
                    trace('[PlayState] Error en onOpponentHit de tipo ${note.noteType}: $e');
                }
            }
        }
        #end

        if (character != null)
        {
            character.holdTimer = 0;

            if (note.isSustainNote)
            {
                // Pieza de sustain: mantener isSustaining, actualizar el fin si es más tarde
                character.isSustaining = true;
                var sustainEnd = note.strumTime + (note.sustainLength > 0 ? note.sustainLength : Conductor.stepCrochet);
                if (note.gfNote) { if (sustainEnd > _gfSustainEnd)  _gfSustainEnd  = sustainEnd; }
                else             { if (sustainEnd > _dadSustainEnd) _dadSustainEnd = sustainEnd; }

                character.lastHit = Conductor.songPosition;

                // CRÍTICO: re-play real de la animación por segmento —
                // pedido explícito del usuario tras probar el loop de
                // últimos frames y no funcionar bien visualmente. Mismo
                // patrón real que ya usa BF (via noteHit(), llamado por
                // cada segmento real también): cada pieza real de la
                // nota larga que llega reproduce la animación de canto
                // completa desde el frame 0 (force=true), dando
                // consistencia visual real entre BF y dad/gf, y
                // sincronizando el "pulso" visual con el ritmo real del
                // chart en vez de depender de loops/timers manuales.
                var segAnimDir = Note.directionArray[MultikeyLayoutData.getSingDirectionIndex(this.keyCount, note.noteData)];
                var segAnimSuffix = segAnimDir.toUpperCase();
                var segAlt = getOppSingSuffix(note);
                if (note.noAnimation) { /* Sesión 10: noAnimation (Psych) — el script anima al personaje */ }
                else if (segAlt.length > 0 && character.animation.getByName("sing" + segAnimSuffix + segAlt) != null)
                    character.playAnim("sing" + segAnimSuffix + segAlt, true);
                else if (character.animation.getByName("sing" + segAnimSuffix) != null)
                    character.playAnim("sing" + segAnimSuffix, true);
                else if (character.animation.getByName(segAnimDir + "Sing") != null)
                    character.playAnim(segAnimDir + "Sing", true);

                // Confirmar explícitamente si este es el ÚLTIMO segmento
                // real del sustain — si lo es, no forzamos nada extra
                // (tryDance() ya decidirá naturalmente cuándo volver a
                // idle según singDuration real desde este último hit);
                // si NO lo es, este chequeo documenta que se espera al
                // menos un segmento real más antes de que corresponda
                // volver a idle.
                var isLastSegment = (note.segmentIndex >= note.totalSegments - 1);
                if (!isLastSegment)
                {
                    // Aún quedan segmentos reales por llegar — lastHit ya
                    // actualizado arriba es suficiente para que
                    // tryDance() (en Character.update(), corriendo cada
                    // frame) no decida volver a idle prematuramente,
                    // mientras el siguiente segmento real llegue dentro
                    // de la ventana de singDuration steps.
                }
            }
            else
            {
                // Nota inicial
                if (note.sustainLength > 0)
                {
                    character.isSustaining = true;
                    var sustainEnd = note.strumTime + note.sustainLength;
                    if (note.gfNote) _gfSustainEnd  = sustainEnd;
                    else             _dadSustainEnd  = sustainEnd;
                }
                else
                {
                    character.isSustaining = false;
                }

                var animDir = Note.directionArray[MultikeyLayoutData.getSingDirectionIndex(this.keyCount, note.noteData)];
                var animSuffix = animDir.toUpperCase();
                var animToPlay = "";
                // CRÍTICO: mismo fix real de "Alt Animation" (ver
                // comentario completo real en noteHit) — aplicado acá
                // al lado del oponente/otros personajes, ya que el
                // noteType real también puede aparecer en secciones
                // del oponente en un chart real.
                // Sesión 9: además de noteType "Alt Animation", ahora respeta note.animSuffix
                // (section.altAnim del chart para notas del oponente, como Psych).
                var altSuffix = getOppSingSuffix(note);
                if (altSuffix.length > 0 && character.animation.getByName("sing" + animSuffix + altSuffix) != null)
                    animToPlay = "sing" + animSuffix + altSuffix;
                else if (character.animation.getByName("sing" + animSuffix) != null)
                    animToPlay = "sing" + animSuffix;
                else if (character.animation.getByName(animDir + "Sing") != null)
                    animToPlay = animDir + "Sing";
                if (animToPlay != "" && !note.noAnimation) character.playAnim(animToPlay, true);

                // Ronda 32: note type real "Hey!" -- el personaje que
                // cantó esta nota (dad u otro personaje custom) reproduce
                // "hey" si la tiene, si no, GF hace "cheer" como fallback
                // real (mismo criterio documentado en la guía real de
                // Custom Events & Note Types). Ver NoteType.isHeyNoteType.
                if (chimera.backend.NoteType.isHeyNoteType(note))
                {
                    if (character.hasAnimation("hey"))
                        character.playAnim("hey", true);
                    else if (gf != null && gf != character && gf.hasAnimation("cheer"))
                        gf.playAnim("cheer", true);
                    else if (character.hasAnimation("cheer"))
                        character.playAnim("cheer", true);
                }
            }
        }

        if (!note.isSustainNote && opponentStrums != null && note.noteData < opponentStrums.length
            && opponentStrums.members[note.noteData] != null)
            opponentStrums.members[note.noteData].playAnim("confirm", true);

        // Ronda 55c: splash también en las notas del oponente (pedido del usuario; Psych no lo trae por defecto).
        if (!note.isSustainNote && !note.noteSplashDisabled && cachedNoteSplashes && opponentStrums != null
            && note.noteData < opponentStrums.length && !chimera.backend.PerformanceManager.isMinimal()
            && chimera.backend.NoteType.showSplash(note) && opponentStrums.members[note.noteData] != null
            && opponentStrums.members[note.noteData].visible && opponentStrums.members[note.noteData].alpha > 0.05)
            spawnNoteSplashOn(opponentStrums.members[note.noteData], note); // sin splash si el strum está oculto (middlescroll)


        #if HSCRIPT_ALLOWED
        // CRÍTICO: opponentNoteHit real — mismo bug real confirmado que
        // goodNoteHit/noteMiss (ver comentario completo en noteHit()).
        // Firma real exacta confirmada contra Psych: [membersIndex,
        // noteData absoluto, noteType, isSustainNote] — distinta de
        // nuestra firma anterior real, que ningún mod real reconocería
        // aunque el nombre coincidiera.
        HScriptManager.instance.callOnAllScriptsNote("opponentNoteHit", [
            notes != null ? notes.members.indexOf(note) : -1,
            Math.abs(note.noteData),
            note.noteType,
            note.isSustainNote
        ], note);
        ModScriptManager.callSongEvent("onOpponentNoteHit",
            [note.noteData, note.strumTime, note.noteType]);
        chimera.vslice.VSliceRuntime.noteEvent(note, true); // Ronda 179
        #end


        targetHealth -= 0.01;
        if (targetHealth < 0) targetHealth = 0;

    }

    // Ronda 55m: gamepad en gameplay (4K), como los gamepadBinds por defecto de Psych 0.7
    // (note_left DPAD_LEFT/X, note_down DPAD_DOWN/A, note_up DPAD_UP/Y, note_right DPAD_RIGHT/B,
    // pause START, reset BACK) + stick izquierdo. Antes el gameplay solo leía teclado.
    static var PAD_NOTE_BINDS:Array<Array<flixel.input.gamepad.FlxGamepadInputID>> = [
        [flixel.input.gamepad.FlxGamepadInputID.DPAD_LEFT,  flixel.input.gamepad.FlxGamepadInputID.X, flixel.input.gamepad.FlxGamepadInputID.LEFT_STICK_DIGITAL_LEFT],
        [flixel.input.gamepad.FlxGamepadInputID.DPAD_DOWN,  flixel.input.gamepad.FlxGamepadInputID.A, flixel.input.gamepad.FlxGamepadInputID.LEFT_STICK_DIGITAL_DOWN],
        [flixel.input.gamepad.FlxGamepadInputID.DPAD_UP,    flixel.input.gamepad.FlxGamepadInputID.Y, flixel.input.gamepad.FlxGamepadInputID.LEFT_STICK_DIGITAL_UP],
        [flixel.input.gamepad.FlxGamepadInputID.DPAD_RIGHT, flixel.input.gamepad.FlxGamepadInputID.B, flixel.input.gamepad.FlxGamepadInputID.LEFT_STICK_DIGITAL_RIGHT]
    ];

    inline function _padCol(i:Int, mode:Int):Bool
    {
        var pad = (keyCount == 4 && i < 4) ? FlxG.gamepads.firstActive : null;
        if (pad == null) return false;
        return switch (mode) { case 0: pad.anyJustPressed(PAD_NOTE_BINDS[i]); case 1: pad.anyPressed(PAD_NOTE_BINDS[i]); default: pad.anyJustReleased(PAD_NOTE_BINDS[i]); };
    }

    function handleInput():Void
    {
        var binds = _frameBinds;
        var inputKeys:Int = keyCount + extraColumns;
        binds.resize(inputKeys);
        for (i in 0...inputKeys) binds[i] = getNoteBind(i);

        for (i in 0...inputKeys)
            if ((binds[i] != null && FlxG.keys.anyJustPressed(binds[i])) || _padCol(i, 0))
            {
                // Sesion 25: onKeyPressPre real de Psych -- se consulta ANTES de
                // keyPressed() (deteccion de hit/miss/ghost tap) y del evento
                // "onKeyPress" posterior -- "return Function_Stop" cancela ambos
                // para esta tecla en este frame (igual que Psych real, donde las
                // dos llamadas viven en la misma funcion keyPressed()).
                if (GameplayCallbacks.onKeyPressPre(i)) continue;

                keyPressed(i);
                // Ronda 54: callback real de Psych (callOnScripts('onKeyPress', [key])). Antes solo llegaba como onEvent("onKeyPress").
                GameplayCallbacks.call("onKeyPress", [i]);
            }
        for (i in 0...inputKeys)
            if ((binds[i] != null && FlxG.keys.anyJustReleased(binds[i])) || _padCol(i, 2))
            {
                // Sesion 25: onKeyReleasePre real de Psych -- cancela el evento
                // "onKeyRelease" posterior para esta tecla (mismo criterio que
                // onKeyPressPre arriba).
                if (GameplayCallbacks.onKeyReleasePre(i)) continue;

                if (!cpuControlled && playerStrums != null && i < playerStrums.length && playerStrums.members[i] != null)
                {
                    playerStrums.members[i].playAnim("static");
                    playerStrums.members[i].resetAnim = 0;
                }

                // Ronda 54: callback real de Psych (callOnScripts('onKeyRelease', [key])). Antes solo llegaba como onEvent("onKeyRelease").
                GameplayCallbacks.call("onKeyRelease", [i]);
            }

        var _pad = FlxG.gamepads.firstActive;
        if ((FlxG.keys.anyJustPressed(ClientPrefs.keyBinds["pause"]) || (_pad != null && _pad.justPressed.START)) && startedCountdown && !endingSong && !paused && !inCutscene && subState == null)
        {
            // Sesión 21: "return Function_Stop" desde onPause cancela el pausado
            // por defecto COMPLETO (igual que Psych real) -- se consulta primero,
            // antes de tocar countdown/audio/paused, para que un script que
            // cancele deje todo exactamente como estaba (tecla sin efecto).
            if (!GameplayCallbacks.onPause())
            {
                if (countdownStep < 5)
                {
                    pausedDuringCountdown = true;
                    countdownStepPaused   = countdownStep;
                    cancelCountdownTimers();
                }
                AudioManager.pauseMusic();
                AudioManager.pauseVocals();
                persistentUpdate = false;
                paused = true;
                openSubState(new chimera.substates.PauseSubState());
            }
        }

        // Ronda 115: "Sin Reset" (Psych noReset) solo bloquea la tecla R, no Reiniciar de pausa/Game Over.
        if ((FlxG.keys.anyJustPressed(ClientPrefs.keyBinds["reset"]) || (_pad != null && _pad.justPressed.BACK)) && !endingSong && !ClientPrefs.noReset)
            resetSong();

        if (FlxG.keys.justPressed.F11)
            ClientPrefs.toggleFullscreen();

        if (FlxG.keys.justPressed.F10)
            PerfProfiler.toggle(camOther != null ? camOther : camHUD);

        // Ronda 169: diagnóstico de pantalla negra. F9 = camGame sin filtros (on/off). F8 = omite un filtro de camGame por vez
        // (0, 1, 2... y vuelve a ninguno); cuando la imagen vuelve, el filtro omitido es el culpable (queda en crash/efectos).
        // Ronda 172: F9 recorre modos: 0 todo encendido, 1 sin filtros en camGame, 2 en camHUD, 3 en camOther, 4 en ninguna.
        if (camGame != null && FlxG.keys.justPressed.F9)
        {
            _f9Mode = (_f9Mode + 1) % 5;
            camGame.debugNoFilters = (_f9Mode == 1 || _f9Mode == 4);
            if (camHUD != null) camHUD.debugNoFilters = (_f9Mode == 2 || _f9Mode == 4);
            if (camOther != null) camOther.debugNoFilters = (_f9Mode == 3 || _f9Mode == 4);
            var txt = ["todo encendido", "SIN filtros en camGame", "SIN filtros en camHUD", "SIN filtros en camOther", "SIN filtros en NINGUNA cámara"][_f9Mode];
            trace('[PlayState] F9: $txt');
            chimera.backend.EffectReport.note('f9|' + _f9Mode + '|' + Std.int(Conductor.songPosition), 'F9: $txt');
        }
        if (camGame != null && FlxG.keys.justPressed.F8)
        {
            var n = camGame.filters != null ? camGame.filters.length : 0;
            camGame.debugSkip = (camGame.debugSkip + 1 >= n) ? -1 : camGame.debugSkip + 1;
            var nm = "ninguno";
            if (camGame.debugSkip >= 0)
            {
                var f = camGame.filters[camGame.debugSkip];
                nm = Type.getClassName(Type.getClass(f));
                if (Std.isOfType(f, openfl.filters.ShaderFilter))
                {
                    var sh:Dynamic = (cast f : openfl.filters.ShaderFilter).shader;
                    var sn:Dynamic = null;
                    try { sn = Reflect.field(sh, "shaderName"); } catch (e:Dynamic) {}
                    nm = (sn != null && Std.string(sn) != "") ? Std.string(sn) : (sh != null ? Type.getClassName(Type.getClass(sh)) : "null");
                }
            }
            trace('[PlayState] F8: filtro omitido en camGame = ${camGame.debugSkip} ($nm) de $n');
            chimera.backend.EffectReport.note('f8|' + camGame.debugSkip + '|' + nm, 'F8: omitido filtro ${camGame.debugSkip} de camGame ($nm), total $n.');
        }

        // Hot reload real de scripts — pedido explícito, F5 (patrón
        // real común de "recargar" en editores/herramientas de
        // desarrollo). Pensado para testing de mods en vivo: editás un
        // .lua/.hx real en disco, presionás F5, y se recarga sin
        // reiniciar la canción completa.
        #if HSCRIPT_ALLOWED
        if (FlxG.keys.justPressed.F5)
        {
            var reloaded = HScriptManager.instance.hotReloadChangedScripts();
            if (reloaded > 0)
                trace('[PlayState] Hot reload real: $reloaded script(s) recargado(s).');
        }
        #end
    }

    public var startOnTime:Float = 0;

    public function restartSong(?skipTransition:Bool = false):Void
    {
        resetSong();
    }

    // Ronda 51: loadSong(name, difficultyNum) de Psych (FunkinLua). Cambia a otra cancion
    // del mismo mod sin pasar por Freeplay. Misma limpieza que resetSong(), pero sin el
    // guard de noReset/endingSong (Psych tampoco lo tiene). Debe llamarse diferido
    // (ver callback en HScriptManager): unloadAll() destruye el script que lo invoco.
    public function loadSongFromScript(?name:String, ?difficultyNum:Int = -1):Bool
    {
        if (name == null || name.length < 1) name = (SONG != null) ? SONG.song : null;
        if (name == null) return false;
        if (difficultyNum == -1) difficultyNum = storyDifficulty;

        var songLower = Song.formatToSongPath(name);
        var currentModDir = chimera.backend.ModContext.activeModDir;
        var chart = Song.loadFromJson(songLower + CoolUtil.getDifficultyFilePath(difficultyNum), songLower, currentModDir);
        if (chart == null || chart.notes == null || chart.notes.length == 0)
        {
            trace('[PlayState] loadSong: chart no encontrado "$songLower" (dif $difficultyNum, mod $currentModDir)');
            return false;
        }

        if (SONG == null || Song.formatToSongPath(SONG.song) != songLower) currentSongVariation = "";
        storyDifficulty = difficultyNum;
        AudioManager.stopMusic();
        AudioManager.stopVocals();
        cancelCountdownTimers();
        HScriptManager.instance.unloadAll();
        chimera.backend.ParticleManager.clearAll();
        if (scriptedShaderManager != null) { scriptedShaderManager.clearAll(); scriptedShaderManager = null; }
        if (modManager != null) { modManager.destroy(); modManager = null; }
        chimera.backend.CacheManager.moveToSecondLayer();

        PlayState.SONG = chart;
        LoadingState.loadAndSwitch(chart, currentModDir);
        return true;
    }

    // Ronda 51: startDialogue de Psych (PlayState.startDialogue) para el callback Lua.
    var psychDialogue:chimera.cutscenes.DialogueBox = null;
    var dialogueCount:Int = 0;

    public function startDialogue(dialogueFile:chimera.cutscenes.DialogueBox.DialogueFile, ?song:String = null):Void
    {
        if (psychDialogue != null) return;

        if (dialogueFile != null && dialogueFile.dialogue != null && dialogueFile.dialogue.length > 0)
        {
            inCutscene = true;
            var atEnd = endingSong;
            var box = new chimera.cutscenes.DialogueBox(dialogueFile, song);
            psychDialogue = box;
            box.scrollFactor.set();
            box.finishThing = function() {
                psychDialogue = null;
                remove(box);
                // Psych pone inCutscene=false dentro de startCountdown; aca startCountdown sale si sigue en true.
                inCutscene = false;
                if (atEnd) endSong(); else startCountdown();
            };
            box.nextDialogueThing = function() { dialogueCount++; }; // onNextDialogue lo llama DialogueBox.startNextDialog
            box.skipDialogueThing = function() { GameplayCallbacks.onSkipDialogue(dialogueCount); };
            box.cameras = [camHUD];
            add(box);
        }
        else
        {
            trace('[PlayState] startDialogue: archivo de dialogo mal formado');
            startAndEnd();
        }
    }

    /** Ronda 55l: primera pista Voices-<sufijo> que EXISTA (sin caer a Voices.ogg). */
    function _splitVoiceKey(suffixes:Array<String>, variation:String):String
    {
        for (sfx in suffixes)
        {
            if (sfx == null || sfx.length == 0) continue;
            var k = Paths.voices(SONG.song, sfx, null, variation);
            if (k != null && k.toLowerCase().indexOf("voices-" + sfx.toLowerCase()) != -1) return k;
        }
        return null;
    }

    public function startAndEnd():Void
    {
        if (endingSong) endSong();
        else startCountdown();
    }

    public function setSongTime(ms:Float):Void
    {
        Conductor.songPosition = ms;
        if (AudioManager.musicChannel != null) AudioManager.musicChannel.time = ms;
    }

    public function clearNotesBefore(ms:Float):Void
    {
        unspawnNotes = unspawnNotes.filter(function(n) return n.strumTime >= ms);
    }

    var _resetting:Bool = false;
    public function resetSong():Void
    {
        // Ronda 115: antes `if (ClientPrefs.noReset || endingSong) return;` -> con "Sin Reset" activado, Reiniciar desde
        // pausa y Game Over no hacía NADA (sin congelar). noReset ahora solo aplica a la tecla R (ver update).
        if (_resetting) return;
        _resetting = true;
        trace('[PlayState] Reiniciando canción "${SONG != null ? SONG.song : "?"}"');
        AudioManager.stopMusic();
        AudioManager.stopVocals();
        cancelCountdownTimers();

        totalAccuracyWeight = 0; maxCombo = 0;
        sickCount = 0; goodCount = 0; badCount = 0; shitCount = 0;
        updateStatsDisplay();

        // CRÍTICO: bug real definitivo confirmado por el usuario
        // ("cuando mueres y reinicias, no limpia todo... se queda
        // congelado, aun están los mismos bugs") — resetSong() nunca
        // llamaba esta limpieza real completa (mismo criterio ya usado
        // en endSong()), dejando TODOS los scripts/sprites/
        // modificadores de la canción anterior activos mientras se
        // cargaba todo de nuevo. Esto explica tanto el congelamiento
        // real (scripts viejos + pendientes diferidos sin limpiar,
        // intentando ejecutarse sobre referencias inválidas tras el
        // reinicio) como "los mismos bugs persisten" (scripts
        // duplicados corriendo en paralelo, uno viejo sin destruir y
        // uno nuevo recién cargado).
        // Ronda 115: cada limpieza protegida: una excepción acá (onDestroy de un script, shader roto) cortaba resetSong
        // antes de loadAndSwitch y el reinicio no pasaba nunca.
        try { HScriptManager.instance.unloadAll(); } catch (e:Dynamic) { trace('[PlayState] resetSong unloadAll: $e'); }
        try { chimera.backend.ParticleManager.clearAll(); } catch (e:Dynamic) {}
        try { if (scriptedShaderManager != null) { scriptedShaderManager.clearAll(); scriptedShaderManager = null; } } catch (e:Dynamic) { scriptedShaderManager = null; }
        try { if (modManager != null) { modManager.destroy(); modManager = null; } } catch (e:Dynamic) { modManager = null; }

        // CRÍTICO: optimización real confirmada contra Codename Engine
        // (FunkinCache.hx real) — mover la caché real a la segunda capa
        // ANTES de disparar la carga del nuevo contenido, dando
        // oportunidad real de reutilizar assets compartidos (mismo
        // fondo de stage, ícono de vida, etc.) sin recargar del disco.
        try { chimera.backend.CacheManager.moveToSecondLayer(); } catch (e:Dynamic) { trace('[PlayState] resetSong caché: $e'); }

        var songLower = SONG.song.toLowerCase();
        var currentModDir = chimera.backend.ModContext.activeModDir;
        var reloaded:SwagSong = null;
        try { reloaded = Song.loadFromJson(songLower + CoolUtil.getDifficultyFilePath(storyDifficulty), songLower, currentModDir); }
        catch (e:Dynamic) { trace('[PlayState] resetSong: error releyendo el chart: $e'); }
        // Si el chart no se puede releer, se reinicia con el que ya estaba cargado (antes: null -> vuelta a Freeplay).
        if (reloaded != null) PlayState.SONG = reloaded;
        LoadingState.isRestart = true; // Ronda 75: misma canción -> conservar caché de assets
        LoadingState.releaseSwitchLock(); // Ronda 115: reinicio explícito del jugador, nunca debe quedar bloqueado
        LoadingState.loadAndSwitch(PlayState.SONG, currentModDir);
    }

    function keyPressed(key:Int):Void
    {
        if (cpuControlled) return;

        if (playerStrums != null && key < playerStrums.length && playerStrums.members[key] != null)
        {
            // Ronda 54: como Psych (keyPressed): 'pressed' mientras se mantiene la tecla, salvo que
            // ya esté en 'confirm'; vuelve a 'static' al soltar (handleInput). Antes: FlxTimer por tecla.
            var pSpr = playerStrums.members[key];
            if (pSpr.animation.curAnim == null || pSpr.animation.curAnim.name != "confirm")
            {
                pSpr.playAnim("pressed");
                pSpr.resetAnim = 0;
            }
        }

        var possibleNotes:Array<Note> = [];
        if (notes != null)
            notes.forEachAlive(function(n:Note)
            {
                if (n.mustPress && n.noteData == key && !n.wasHit && !n.tooLate && !n.isSustainNote)
                    possibleNotes.push(n);
            });

        // Ronda 75: Psych sortHitNotes: notas lowPriority al final; luego por strumTime (antes Std.int truncaba <1 ms).
        possibleNotes.sort(function(a:Note, b:Note):Int {
            if (a.lowPriority && !b.lowPriority) return 1;
            if (!a.lowPriority && b.lowPriority) return -1;
            return (a.strumTime < b.strumTime) ? -1 : ((a.strumTime > b.strumTime) ? 1 : 0);
        });

        var maxWindow = Note.hitWindow[0];
        if (possibleNotes.length > 0 && Math.abs(possibleNotes[0].strumTime - Conductor.songPosition) <= maxWindow)
        {
            noteHit(possibleNotes[0]);
        }
        else if (!ClientPrefs.ghostTapping)
        {
            noteMiss(null);
            // Sesión 9: noteMissPress(direction) de Psych (tecla sin nota con ghostTapping off).
            GameplayCallbacks.noteMissPress(key);
        }
        else GameplayCallbacks.onGhostTap(key);
    }

    /**
     * Sesión 9: sufijo de animación de canto — "" | "-alt" | custom. Igual que Psych: sale de
     * note.animSuffix (asignado al armar el chart: section.altAnim && nota del oponente, y
     * heredado por los sustains; o por scripts vía setPropertyFromGroup(..., 'animSuffix', ...))
     * y del noteType "Alt Animation".
     */
    /**
     * Ronda 98: Psych opponentNoteHit: si la sección ACTUAL es altAnim (y no gfSection) fuerza "-alt" al
     * momento del hit, así un hold que entra en una sección alt pasa a la animación alt (antes solo se
     * miraba la sección donde nacía la nota).
     */
    function getOppSingSuffix(note:Note):String
    {
        var suffix:String = getSingSuffix(note);
        if (SONG != null && SONG.notes != null && curSection >= 0 && curSection < SONG.notes.length)
        {
            var sec = SONG.notes[curSection];
            if (sec != null && sec.altAnim == true && sec.gfSection != true) suffix = "-alt";
        }
        return suffix;
    }

    function getSingSuffix(note:Note):String
    {
        var suffix:String = (note.animSuffix != null) ? note.animSuffix : "";
        if (suffix.length == 0 && note.noteType == "Alt Animation") suffix = "-alt";
        return suffix;
    }

    function noteHit(note:Note):Void
    {
        if (note.wasHit) return;

        // Sesión 24: goodNoteHitPre real de Psych -- confirmado 1:1 leyendo
        // PlayState.hx real (ShadowMario/FNF-PsychEngine, función goodNoteHit()):
        // se llama ANTES de "note.wasGoodHit = true" y antes de CUALQUIER
        // housekeeping (score, combo, salud, animación, sonido, invalidateNote).
        // "return Function_Stop" cancela TODO eso -- la nota queda viva y SIN
        // marcar como hit (note.wasHit sigue false, igual a wasGoodHit en Psych
        // real), a cargo del script que canceló. LIMITACIÓN REAL heredada de
        // Psych: si el script no invalida/mata la nota, en un sustain sostenido
        // este callback puede repetirse cada frame mientras la tecla siga
        // apretada (mismo comportamiento real del engine original, no bug de
        // Chimera). NOTA: noteMiss()/noteMissPress() más abajo NO se tocan --
        // confirmado leyendo el fuente real que esas dos NO son cancelables en
        // Psych (se llaman DESPUÉS del housekeeping; el resultado solo decide si
        // también se llama a HScript, nunca cancela nada).
        if (GameplayCallbacks.goodNoteHitPre(notes != null ? notes.members.indexOf(note) : -1, Math.round(Math.abs(note.noteData)), note.noteType, note.isSustainNote, note))
            return;

        note.wasHit = true;
        applyCodenameHit(note, true);
        if (note.isSustainNote && !note.hitCausesMiss) holdSplashOn(note);

        // Sesión 9: el despacho de goodNoteHit/onHit (y sus scripts de note type) pasó a una
        // función local que se dispara al FINAL del hit — igual que Psych, donde goodNoteHit
        // se llama DESPUÉS de reproducir la animación de canto, marcar el strum y sumar
        // score. Antes se llamaba primero, así que cualquier playAnim/setProperty de un
        // script (ej. dodge del boyfriend) era pisado por la animación de canto estándar.
        // Los caminos que salen antes (ignoreNote / hitCausesMiss) lo disparan al salir.
        function fireGoodNoteHit():Void
        {
            #if HSCRIPT_ALLOWED
            // CRÍTICO: goodNoteHit real — confirmado con certeza matemática
            // absoluta contra el código fuente oficial de Psych Engine
            // (PlayState.hx real: callOnLuas('goodNoteHit', [...])). Este
            // es el nombre REAL que TODOS los mods usan (SwordRiv.lua,
            // Rival fix Shaders.lua, Attack BF.lua, y decenas más
            // confirmados esta sesión) — nunca lo llamábamos, usando en su
            // lugar "onHit" (nombre propio que ningún mod real conoce).
            // Se llama a TODOS los scripts activos real (callOnAllScripts),
            // no solo al del note type específico — necesario porque
            // scripts de canción reales también reaccionan a esto.
            var isSusReal:Bool = note.isSustainNote;
            var leDataReal:Int = Math.round(Math.abs(note.noteData));
            var leTypeReal:String = note.noteType;
            var membersIdxReal:Int = notes != null ? notes.members.indexOf(note) : -1;
            HScriptManager.instance.callOnAllScriptsNote("goodNoteHit", [membersIdxReal, leDataReal, leTypeReal, isSusReal], note);
            chimera.vslice.VSliceRuntime.noteEvent(note, true); // Ronda 179

            if (note.noteType != null && note.noteType != "")
            {
                var scriptId = "notetype_" + HScriptManager.sanitizeScriptId(note.noteType);
                if (HScriptManager.instance.isActive(scriptId))
                {
                    try {
                        HScriptManager.instance.call(scriptId, "onHit", [note, boyfriend]);
                    } catch(e:Dynamic) {
                        trace('[PlayState] Error en onHit de tipo ${note.noteType}: $e');
                    }
                }
            }
            #end
        }

        // ignoreNote: el note type se encarga de su propia lógica de
        // scoring/animación por fuera del flujo normal (ya recibió el
        // hook onHit arriba) — no debe sumar score/combo ni disparar la
        // animación de canto estándar del boyfriend.
        if (note.ignoreNote)
        {
            fireGoodNoteHit();
            if (!note.isSustainNote) returnNote(note);
            return;
        }

        if (note.hitCausesMiss)
        {
            fireGoodNoteHit();
            // Ronda 31: BUG REAL CONFIRMADO contra la guía real de Custom
            // Events & Note Types (sección 1.2, set_noteType real de
            // Psych): "Hurt Note" real usa missHealth=0.1 real, no un -0.3
            // real fijo -- Chimera aplicaba el MISMO costo real de vida
            // (-0.3) a CUALQUIER nota con hitCausesMiss, sin distinguir el
            // note type real que lo pidió, castigando una Hurt Note real
            // casi 3 veces más fuerte que Psych real. Se usa
            // note.missHealth real (nuevo campo, ver Note.hx/NoteType.hx)
            // cuando el note type real lo definió; -0.3 real se conserva
            // como default real SOLO para notas custom (scripts de mod)
            // que ya seteaban hitCausesMiss real sin definir missHealth --
            // cambio de comportamiento CERO para esos scripts reales.
            var hitCausesMissHealth:Float = (note.missHealth != null) ? note.missHealth : 0.3;
            targetHealth -= hitCausesMissHealth * ClientPrefs.getGameplaySetting("healthloss", 1.0);
            if (targetHealth < 0) targetHealth = 0;
            songMisses++; combo = 0;
            if (boyfriend != null)
            {
                // Bug real corregido: este camino (Hurt Note/mina) armaba
                // el nombre de animación a mano ("leftMiss") sin la
                // tolerancia multi-formato ya usada en noteMiss() normal
                // — un personaje con formato "singLEFTmiss" (el más común
                // real) nunca reproducía la animación de miss al pisar
                // una Hurt Note. Se reusa el mismo resolutor real
                // (Character.resolveMissAnim) para no duplicar la lógica.
                var hitCausesMissDir = Note.directionArray[MultikeyLayoutData.getSingDirectionIndex(this.keyCount, note.noteData)];
                var hitCausesMissAnim = boyfriend.resolveMissAnim(hitCausesMissDir);
                if (hitCausesMissAnim != null) boyfriend.playAnim(hitCausesMissAnim, true);
            }
            updateScore(true); updateStatsDisplay();
            if (!note.isSustainNote)
            {
                notes.remove(note, true);
                returnNote(note);
            }
            return;
        }

        var diff:Float = Math.abs(note.strumTime - Conductor.songPosition);
        var rating:RatingData = ratingsData[ratingsData.length - 1];
        var ratingName:String = "shit";
        for (r in ratingsData)
            if (diff <= r.hitWindow) { rating = r; ratingName = r.name; break; }

        targetHealth += (note.hitHealth != null ? note.hitHealth : rating.healthGain) * ClientPrefs.getGameplaySetting("healthgain", 1.0);
        if (targetHealth > maxHealth) targetHealth = maxHealth;

        if (!note.isSustainNote)
        {
            songScore += rating.score;
            combo++;
            totalAccuracyWeight += rating.accuracyWeight;
            if (combo > maxCombo) maxCombo = combo;
            switch (ratingName) { case "sick": sickCount++; case "good": goodCount++; case "bad": badCount++; default: shitCount++; }
            rating.hits++;
            note.rating = ratingName;
            note.ratingMod = rating.ratingMod;
            totalHits++;
            songHits++;
            PerfProfiler.begin(PerfProfiler.POPUP);
            popUpScore(note, rating, ratingName);
            PerfProfiler.end(PerfProfiler.POPUP);

            if (cachedCameraZoomOnBeat)
            {
                targetZoom = defaultCamZoom + 0.03;
                zoomLerp = 0.15;
            }
        }

        // Ronda 81: Psych goodNoteHit: nota del jugador con gfNote ("GF Sing" / gfSection) la canta GF, no BF.
        // rejected-vip: 60 notas "GF Sing" del lado del jugador cantadas por boyfriend.
        var singer:Character = (note.gfNote && gf != null) ? gf : boyfriend;
        // Ronda 161: "char[i]" -> cantan esos personajes del lado; si el principal no está, no canta.
        var cnSingers = cnNoteSingers(note, singer == gf ? 2 : 0);
        if (cnSingers != null)
        {
            for (c in cnSingers) if (c != singer) playNoteSingOn(c, note, getSingSuffix(note));
            if (!cnSingers.contains(singer)) singer = null;
        }
        if (singer != null) { singer.holdTimer = 0; singer.isSustaining = note.isSustainNote; }

        if (singer != null && !note.noAnimation)
        {
            var animDir = Note.directionArray[MultikeyLayoutData.getSingDirectionIndex(this.keyCount, note.noteData)];
            var animSuffix = animDir.toUpperCase();
            // CRÍTICO: "Alt Animation" real — noteType NATIVO de Psych
            // Engine (uno de los 5 tipos de ejemplo incluidos por
            // default), confirmado con certeza matemática absoluta
            // contra código fuente oficial de múltiples forks reales y
            // documentación oficial de variables Lua. Fuerza el sufijo
            // real "-alt" en la animación de canto — confirmado con
            // evidencia real directa del chart del usuario, que usa
            // este noteType en notas individuales. Nunca se procesaba,
            // causando "las notas alt no aparecen" reportado. Fallback
            // real a la animación normal si el personaje no tiene la
            // variante -alt registrada (mismo criterio real de
            // tolerancia ya usado en el resto del motor).
            // Sesión 9: sufijo por note.animSuffix / noteType "Alt Animation" (Psych).
            var altSuffix = getSingSuffix(note);
            var animToPlay = "";
            if (altSuffix.length > 0 && singer.animation.getByName("sing" + animSuffix + altSuffix) != null)
                animToPlay = "sing" + animSuffix + altSuffix;
            else if (singer.animation.getByName("sing" + animSuffix) != null)
                animToPlay = "sing" + animSuffix;
            else if (singer.animation.getByName(animDir + "Sing") != null)
                animToPlay = animDir + "Sing";
            if (animToPlay != "") singer.playAnim(animToPlay, true);
        }

        // Ronda 32: note type real "Hey!" del lado del jugador -- mismo
        // criterio real que el lado del oponente (ver arriba, bloque
        // "Nota inicial" de character != null): fuerza "hey" en boyfriend,
        // con fallback real a "cheer" de GF. Se chequea fuera del bloque
        // "!note.noAnimation" de arriba porque applyBuiltIn() ya deja
        // note.noAnimation=true para "Hey!" (para suprimir el sing normal),
        // así que ese bloque nunca llega a ejecutarse para estas notas.
        if (boyfriend != null && !note.isSustainNote && chimera.backend.NoteType.isHeyNoteType(note))
        {
            if (boyfriend.hasAnimation("hey"))
                boyfriend.playAnim("hey", true);
            else if (gf != null && gf.hasAnimation("cheer"))
                gf.playAnim("cheer", true);
        }

        if (playerStrums != null && note.noteData < playerStrums.length && playerStrums.members[note.noteData] != null)
        {
            // Ronda 54: como Psych (goodNoteHit): jugador -> 'confirm' hasta soltar la tecla;
            // botplay -> vuelve a 'static' tras stepCrochet*1.25. Antes: FlxTimer por nota (y por pieza de sustain).
            var cSpr = playerStrums.members[note.noteData];
            cSpr.playAnim("confirm", true);
            cSpr.resetAnim = cpuControlled ? (Conductor.stepCrochet * 1.25 / 1000) : 0;
        }

        try {
            note.executeNoteHit();
        } catch(e:Dynamic) {
            trace('[PlayState] Error en executeNoteHit: $e');
        }

        fireGoodNoteHit();

        #if HSCRIPT_ALLOWED
        ModScriptManager.callSongEvent("onNoteHit",
            [note.noteData, note.strumTime, note.noteType, rating.name]);
        #end

        ModScriptManager.onNoteHit(note.noteType, note.noteData, note.strumTime, ratingName);


        updateScore(); updateStatsDisplay();

        if (!note.isSustainNote)
        {
            notes.remove(note, true);
            FlxTween.cancelTweensOf(note);
            note.alpha = 1;
            FlxTween.tween(note, {alpha: 0}, 0.1, {
                ease: FlxEase.quadOut,
                onComplete: function(_) { returnNote(note); }
            });
        }

    }

    /** Ronda 88: eventos de hit de Codename (onPlayerHit/onDadHit/onNoteHit) con efecto real en el hit. */
    function applyCodenameHit(note:Note, player:Bool):Void
    {
        var pack = chimera.codename.CnScriptPack.current;
        if (pack == null || note == null) return;
        var ev = pack.noteHitEvent(note, player);
        if (ev == null) return;
        var hg:Dynamic = ev.get("healthGain");
        if (hg != null && hg != chimera.codename.CnScriptPack.HIT_SENTINEL && player) note.hitHealth = hg;
        var suf:Dynamic = ev.get("animSuffix");
        if (suf != null) note.animSuffix = Std.string(suf);
        if (ev.animCancelled || ev.cancelled) note.noAnimation = true;
    }

    /** Ronda 88: onPlayerMiss de Codename. true = el script canceló el miss (nota "avoid"). */
    function applyCodenameMiss(note:Note):Bool
    {
        var pack = chimera.codename.CnScriptPack.current;
        if (pack == null) return false;
        var ev = pack.noteMissEvent(note);
        if (ev == null) return false;
        if (ev.cancelled) return true;
        var hg:Dynamic = ev.get("healthGain");
        if (note != null && hg != null && hg != chimera.codename.CnScriptPack.HIT_SENTINEL) note.missHealth = -(hg:Float);
        if (note != null && ev.animCancelled) note.noMissAnimation = true;
        return false;
    }

    function noteMiss(?note:Note):Void
    {
        if (applyCodenameMiss(note)) return;

        if (combo > maxCombo) maxCombo = combo;
        combo = 0;

        // Ronda 31: honra note.missHealth real (nuevo campo, ver Note.hx)
        // cuando el note type real de la nota perdida lo define -- default
        // real 0.0475 sin cambios para notas normales/custom que no lo
        // seteen (cambio de comportamiento CERO en el caso común).
        var missHealthAmount:Float = (note != null && note.missHealth != null) ? note.missHealth : 0.0475;
        targetHealth -= missHealthAmount * ClientPrefs.getGameplaySetting("healthloss", 1.0);
        if (targetHealth < 0) targetHealth = 0;
        // Modificador real "Instakill" — con Instakill activo, fallar
        // CUALQUIER nota causa game over instantáneo (patrón real
        // estándar de otros motores FNF: "Perfect Play"). Modo
        // Práctica real tiene prioridad si ambos estuvieran activos a
        // la vez (evita el caso absurdo de "nunca podés perder pero
        // perdés siempre").
        if (ClientPrefs.getGameplaySetting("instakill", false) == true && !practiceMode) targetHealth = 0;
        if (note != null && !note.isSustainNote) songMisses++;

        var dir:Int = (note != null) ? MultikeyLayoutData.getSingDirectionIndex(this.keyCount, note.noteData) : 0;
        if (boyfriend != null && (note == null || !note.noMissAnimation))
        {
            // CRÍTICO: bug real confirmado con certeza matemática —
            // hasAnimation() usa comparación EXACTA (animation.getByName
            // directo, sin tolerancia real de formato). Este código
            // construía "leftMiss" (dirección + "Miss"), pero el formato
            // real MÁS COMÚN en JSON de personajes (confirmado real con
            // bf.json de sesión anterior) es "singLEFTmiss" ("sing" +
            // DIRECCIÓN + "miss") — nunca coincidían, así que la
            // animación de miss NUNCA se disparaba para el jugador. Se
            // prueban AMBOS formatos reales conocidos, y además se usa
            // el mismo mecanismo real de tolerancia normalizada ya
            // confirmado y funcional (findRegisteredAnimNormalized,
            // agregado en sesión anterior para animaciones especiales)
            // como último recurso real, cubriendo cualquier variante de
            // mayúsculas/espacios/guiones que un mod real pudiera usar.
            var dirName = Note.directionArray[dir];
            // Resolutor real compartido con hitCausesMiss (Character.resolveMissAnim) —
            // ver ese método para el detalle de los formatos probados.
            // Ronda 81: Psych noteMiss: nota gfNote -> la animación de miss la hace GF.
            var missChar:Character = (note != null && note.gfNote && gf != null) ? gf : boyfriend;
            var resolvedMissAnim = missChar.resolveMissAnim(dirName);
            if (resolvedMissAnim != null)
                missChar.playAnim(resolvedMissAnim, true);
        }

        AudioManager.setVocalsVolume(0);

        var snd = Paths.soundRandom("missnote", 1, 3);
        if (snd != null) FlxG.sound.play(snd, FlxG.random.float(0.1, 0.2));

        if (note != null)
        {
            try {
                note.executeNoteMiss();
            } catch(e:Dynamic) {
                trace('[PlayState] Error en executeNoteMiss: $e');
            }
        }

        #if HSCRIPT_ALLOWED
        ModScriptManager.callSongEvent("onNoteMiss", [note != null ? note.noteData : -1]);
        #end

        var noteType = note != null ? note.noteType : "";
        var noteData = note != null ? note.noteData : -1;
        var strumTime = note != null ? note.strumTime : 0;
        ModScriptManager.onNoteMiss(noteType, noteData, strumTime);


        // Sesión 9: el despacho de noteMiss/onMiss se movió acá (antes estaba al inicio de
        // noteMiss): en Psych el callback noteMiss se llama DESPUÉS de restar salud,
        // reproducir la animación de miss y el sonido, así que un script que reemplaza la
        // animación (playAnim) o fija la salud ya no es pisado por el comportamiento base.
        #if HSCRIPT_ALLOWED
        // CRÍTICO: noteMiss real — mismo bug real confirmado que
        // goodNoteHit (ver comentario completo en noteHit()). Se llama
        // a TODOS los scripts activos con el nombre y firma reales
        // exactos confirmados contra Psych Engine.
        if (note != null)
        {
            HScriptManager.instance.callOnAllScriptsNote("noteMiss", [
                notes != null ? notes.members.indexOf(note) : -1,
                note.noteData,
                note.noteType,
                note.isSustainNote
            ], note);
            chimera.vslice.VSliceRuntime.noteEvent(note, false); // Ronda 179
        }
        if (note != null && note.noteType != null && note.noteType != "")
        {
            var scriptId = "notetype_" + HScriptManager.sanitizeScriptId(note.noteType);
            if (HScriptManager.instance.isActive(scriptId))
            {
                try {
                    HScriptManager.instance.call(scriptId, "onMiss", [note]);
                } catch(e:Dynamic) {
                    trace('[PlayState] Error en onMiss de tipo ${note.noteType}: $e');
                }
            }
        }
        #end

        updateScore(true); updateStatsDisplay();
        if (AudioManager.vocalsChannel != null) AudioManager.setVocalsVolume(1);
    }

    var _psychNumsChecked:Bool = false;
    var _psychNumsAvailable:Bool = false;

    /** Existe la imagen de UI en el mod activo o en assets (sin placeholder magenta). */
    // Ronda 54: cacheado por PlayState. Se consultaba en CADA acierto (popup de rating de Psych)
    // con varios FileSystem.exists por llamada.
    var _uiExistsCache:Map<String, Bool> = new Map();

    function _uiImageExists(key:String):Bool
    {
        var hit = _uiExistsCache.get(key);
        if (hit != null) return hit;
        var ok = Paths.exists('images/' + key + '.png', chimera.backend.ModContext.activeModDir) || Paths.exists('images/' + key + '.astc', chimera.backend.ModContext.activeModDir);
        _uiExistsCache.set(key, ok);
        return ok;
    }

    /**
     * Popup de rating de Psych 0.7 (PlayState.popUpScore real): imagen del rating + números de
     * combo, en camHUD, insertados debajo de strumLineNotes, con aceleración/velocidad y fade.
     * Devuelve false si el mod no trae la imagen del rating (el llamador usa el popup de texto).
     */
    function psychRatingPopup(ratingName:String):Bool
    {
        var uiFolder:String = (stageUI != "normal") ? uiPrefix + "UI/" : "";
        var key:String = uiFolder + ratingName + uiPostfix;
        if (!_uiImageExists(key)) return false;
        try
        {
            var modDir = chimera.backend.ModContext.activeModDir;
            var placement:Float = FlxG.width * 0.35;
            var off:Array<Int> = ClientPrefs.comboOffset;
            inline function offAt(i:Int):Int return (off != null && off.length > i) ? off[i] : 0;
            var antialias:Bool = isPixelStage ? false : ClientPrefs.globalAntialiasing;
            var insertAt:Int = (strumLineNotes != null) ? members.indexOf(strumLineNotes) : -1;

            var ratingSpr = new FlxSprite();
            ratingSpr.loadGraphic(Paths.image(key, null, modDir));
            ratingSpr.cameras = [camHUD];
            ratingSpr.screenCenter();
            ratingSpr.x = placement - 40;
            ratingSpr.y -= 60;
            ratingSpr.acceleration.y = 550;
            ratingSpr.velocity.y -= FlxG.random.int(140, 175);
            ratingSpr.velocity.x -= FlxG.random.int(0, 10);
            ratingSpr.visible = !ClientPrefs.hideHud;
            ratingSpr.x += offAt(0);
            ratingSpr.y -= offAt(1);
            ratingSpr.antialiasing = antialias;
            ratingSpr.setGraphicSize(Std.int(ratingSpr.width * (isPixelStage ? 6 * 0.85 : 0.7)));
            ratingSpr.updateHitbox();
            if (insertAt >= 0) insert(insertAt, ratingSpr); else add(ratingSpr);
            FlxTween.tween(ratingSpr, {alpha: 0}, 0.2, {
                startDelay: Conductor.crochet * 0.001,
                onComplete: function(_) { remove(ratingSpr, true); ratingSpr.destroy(); }
            });

            if (!_psychNumsChecked)
            {
                _psychNumsChecked = true;
                _psychNumsAvailable = _uiImageExists(uiFolder + "num0" + uiPostfix);
            }
            if (_psychNumsAvailable)
            {
                var digits:Array<Int> = [];
                if (combo >= 1000) digits.push(Math.floor(combo / 1000) % 10);
                digits.push(Math.floor(combo / 100) % 10);
                digits.push(Math.floor(combo / 10) % 10);
                digits.push(combo % 10);
                var daLoop:Int = 0;
                for (d in digits)
                {
                    var numScore = new FlxSprite();
                    numScore.loadGraphic(Paths.image(uiFolder + "num" + d + uiPostfix, null, modDir));
                    numScore.cameras = [camHUD];
                    numScore.screenCenter();
                    numScore.x = placement + (43 * daLoop) - 90 + offAt(2);
                    numScore.y += 80 - offAt(3);
                    numScore.setGraphicSize(Std.int(numScore.width * (isPixelStage ? 6 : 0.5)));
                    numScore.updateHitbox();
                    numScore.acceleration.y = FlxG.random.int(200, 300);
                    numScore.velocity.y -= FlxG.random.int(140, 160);
                    numScore.velocity.x = FlxG.random.float(-5, 5);
                    numScore.visible = !ClientPrefs.hideHud;
                    numScore.antialiasing = antialias;
                    var at:Int = (strumLineNotes != null) ? members.indexOf(strumLineNotes) : -1;
                    if (at >= 0) insert(at, numScore); else add(numScore);
                    FlxTween.tween(numScore, {alpha: 0}, 0.2, {
                        startDelay: Conductor.crochet * 0.002,
                        onComplete: function(_) { remove(numScore, true); numScore.destroy(); }
                    });
                    daLoop++;
                }
            }
            return true;
        }
        catch (e:Dynamic)
        {
            trace('[PlayState] psychRatingPopup error: $e');
            return false;
        }
    }

    static var _popupRatingColors:Array<FlxColor> = null;

    function popUpScore(note:Note, rating:RatingData, ratingName:String):Void
    {
        // Ronda 41: con un mod activo (Psych/V-Slice/Codename) se usa el popup de imágenes de Psych
        // (sick/good/bad/shit + num0-9, con stageUI/uiPrefix) SI el mod trae esas imágenes; si no,
        // se cae al popup de texto propio de Chimera de siempre.
        var usedPsychPopup:Bool = psychCompatHud && psychRatingPopup(ratingName);
        if (!usedPsychPopup)
        {
            var popupText = getPopupText();

            if (_popupRatingColors == null)
            {
                var baseColor:FlxColor = 0xFF33205D;
                _popupRatingColors = [
                    FlxColor.interpolate(baseColor, FlxColor.GRAY, 0.0),
                    FlxColor.interpolate(baseColor, FlxColor.GRAY, 0.3),
                    FlxColor.interpolate(baseColor, FlxColor.GRAY, 0.6),
                    FlxColor.interpolate(baseColor, FlxColor.GRAY, 0.8)
                ];
            }
            var ratingColors = _popupRatingColors;
            var colorIndex = switch (ratingName) { case "sick": 0; case "good": 1; case "bad": 2; default: 3; };

            popupText.text  = ratingName.toUpperCase();
            popupText.color = ratingColors[colorIndex];
            popupText.updateHitbox();

            popupText.screenCenter();

            // CRÍTICO: ClientPrefs.ratingPosition ("left"/"center"/"right")
            // se guardaba y leía correctamente desde Opciones, pero nunca se
            // consultaba acá — bug real confirmado por el usuario: "en
            // opciones hay para cambiar la posición y no veo que se
            // aplique". Se aplica como offset real de posición base,
            // independiente del ajuste fino de comboOffset que ya existía.
            switch (ClientPrefs.ratingPosition)
            {
                case "left":  popupText.x -= FlxG.width * 0.28;
                case "right": popupText.x += FlxG.width * 0.28;
                default: // "center": sin offset adicional real
            }

            popupText.x -= 40 + ClientPrefs.comboOffset[0];
            popupText.y -= 60 + ClientPrefs.comboOffset[1];

            FlxTween.tween(popupText.scale, {x: 1.2, y: 1.2}, 0.09, {ease: FlxEase.backOut});
            FlxTween.tween(popupText, {alpha: 0, y: popupText.y - 60}, 0.12, {
                startDelay: 0.09, ease: FlxEase.cubeIn,
                onComplete: function(_) { popupText.visible = false; popupText.scale.set(1, 1); popupText.alpha = 1; }
            });

        }

        // CRÍTICO: conectar PerformanceManager real — pedido explícito
        // (pendiente documentado: "reducir partículas de splash/notas
        // en momentos de estrés real"). Se combina con la preferencia
        // manual ya existente (cachedNoteSplashes), no la reemplaza —
        // en calidad FULL/REDUCED sigue respetando lo que el usuario
        // eligió; solo en MINIMAL (framerate ya crítico y sostenido) se
        // fuerza la desactivación real, priorizando mantener el juego
        // jugable sobre el efecto visual.
        if (!note.isSustainNote && !note.noteSplashDisabled && cachedNoteSplashes && ratingName == "sick" && !chimera.backend.PerformanceManager.isMinimal() && chimera.backend.NoteType.showSplash(note))
            spawnNoteSplashOn(playerStrums.members[note.noteData], note);
    }

    // Ronda 98: splash genérico (note.png) que se mantiene mientras se sostiene una nota larga, como el
    // hold cover de otros engines. Uno por columna del jugador; se desvanece si dejan de llegar piezas.
    var _holdSplashes:Map<Int, FlxSprite> = new Map();
    var _holdSplashLast:Map<Int, Float> = new Map();
    var _holdSplashBase:Map<Int, Float> = new Map();

    /** Centro visual del strum (x + baseFrameWidth/2); en 4K equivale al ancla histórica width/2 + 30. */
    inline function strumCenterX(strum:StrumNote):Float
        return (keyCount != 4) ? strum.x + strum.baseFrameWidth * 0.5 : strum.x + strum.width / 2 + 30;
    inline function strumCenterY(strum:StrumNote):Float
        return (keyCount != 4) ? strum.y + strum.baseFrameHeight * 0.5 : strum.y + strum.height / 2 + 30;

    function holdSplashOn(note:Note):Void
    {
        if (!note.mustPress || note.noteSplashDisabled || !cachedNoteSplashes || splashGraphic == null) return;
        if (psychSplashSkin != null || chimera.backend.PerformanceManager.isMinimal()) return;
        if (playerStrums == null || note.noteData < 0 || note.noteData >= playerStrums.length) return;
        var strum = playerStrums.members[note.noteData];
        if (strum == null || !strum.visible) return;
        var col:Int = note.noteData;
        var sp:FlxSprite = _holdSplashes.get(col);
        if (sp == null || !sp.exists)
        {
            sp = getSplashSprite();
            sp.loadGraphic(splashGraphic);
            sp.setGraphicSize(Std.int(strum.width * 0.8 * 1.2), Std.int(strum.height * 0.8 * 1.2));
            sp.updateHitbox();
            var angleMap:Array<Float> = [-90, 180, 0, 90];
            sp.angle = angleMap[Note.skinData(col)] + strum.visualAngle;
            sp.alpha = 0.85;
            _holdSplashes.set(col, sp);
            _holdSplashBase.set(col, sp.scale.x);
            splashOwner.set(sp, strum); // Ronda 145: hold splash también sigue la perspectiva del modchart
        }
        _holdSplashLast.set(col, Conductor.songPosition);
    }

    function updateHoldSplashes():Void
    {
        for (col in [for (k in _holdSplashes.keys()) k]) // copia: se borran entradas dentro del loop
        {
            var sp = _holdSplashes.get(col);
            if (sp == null || !sp.exists) { _holdSplashes.remove(col); continue; }
            var strum = (playerStrums != null && col < playerStrums.length) ? playerStrums.members[col] : null;
            var last:Float = _holdSplashLast.exists(col) ? _holdSplashLast.get(col) : -1e9;
            if (strum == null || Conductor.songPosition - last > Conductor.stepCrochet * 1.6)
            {
                _holdSplashes.remove(col);
                FlxTween.tween(sp, {alpha: 0}, 0.12, {onComplete: function(_) { returnSplashSprite(sp); }});
                continue;
            }
            // Pulso leve siguiendo al strum (modcharts lo pueden mover).
            var base:Float = _holdSplashBase.exists(col) ? _holdSplashBase.get(col) : sp.scale.x;
            var k:Float = 1 + 0.06 * Math.sin(Conductor.songPosition / 40);
            sp.scale.set(base * k, base * k);
            sp.x = strumCenterX(strum) - sp.width / 2;
            sp.y = strumCenterY(strum) - sp.height / 2;
        }
    }

    /**
     * Ronda 55c: splash de una nota sobre su strum (jugador u oponente). Psych animado si hay skin
     * válido; si no, splash genérico de Chimera (note.png): aparece creciendo, salta unos píxeles y
     * cae el doble de esa distancia mientras se desvanece.
     */
    function spawnNoteSplashOn(strum:StrumNote, note:Note):Void
    {
        if (strum == null || note == null) return;
        var pSkin:String = (note.noteSplashTexture != null && _isPsychSplashSkin(note.noteSplashTexture)) ? note.noteSplashTexture : psychSplashSkin;
        if (pSkin != null && _spawnPsychSplash(strum, note.noteData, pSkin)) return;
        if (splashGraphic == null) return;

        var splash = getSplashSprite();
        splash.loadGraphic(splashGraphic);
        // 112% del strum (0.8 * 1.4, pedido del usuario). La animación escala en proporción a esta base.
        splash.setGraphicSize(Std.int(strum.width * 0.8 * 1.4), Std.int(strum.height * 0.8 * 1.4));
        var baseScaleX = splash.scale.x;
        var baseScaleY = splash.scale.y;
        splash.updateHitbox();
        splash.x = strumCenterX(strum) - splash.width / 2;
        splash.y = strumCenterY(strum) - splash.height / 2;
        splashOwner.set(splash, strum);

        var angleMap:Array<Float> = [-90, 180, 0, 90];
        var startAngle:Float = angleMap[Note.skinData(note.noteData)] + strum.visualAngle; // Ronda 98: multikey
        splash.angle = startAngle;
        splash.scale.set(baseScaleX * 0.5, baseScaleY * 0.5);
        splash.alpha = 1;
        splash.visible = true;
        splash.exists = true;

        var jump:Float = strum.height * 0.12;
        var baseY:Float = splash.y;
        FlxTween.tween(splash.scale, {x: baseScaleX, y: baseScaleY}, 0.15, {ease: FlxEase.quadOut});
        FlxTween.tween(splash, {y: baseY - jump}, 0.12, {ease: FlxEase.quadOut});
        FlxTween.tween(splash, {y: baseY + jump, alpha: 0, angle: startAngle + 15}, 0.28, {
            startDelay: 0.12,
            ease: FlxEase.quadIn,
            onComplete: function(_) { returnSplashSprite(splash); }
        });
    }

    // Sesión 10: variables de rating de Psych (ratingName/ratingFC/ratingPercent), leídas por
    // scripts de HUD (getProperty('ratingFC')...) dentro de onUpdateScore.
    public var ratingName:String = "?";
    public var ratingFC:String = "";
    public var ratingPercent:Float = 0;
    static var ratingStuff:Array<Array<Dynamic>> = [
        ["You Suck!", 0.2], ["Shit", 0.4], ["Bad", 0.5], ["Bruh", 0.6], ["Meh", 0.69],
        ["Nice", 0.7], ["Good", 0.8], ["Great", 0.9], ["Sick!", 1], ["Perfect!!", 1]
    ];

    // Sesión 11: como Psych, updateScore(miss) = RecalculateRating + updateScoreText + callbacks
    // (onRecalculateRating antes de fijar el texto, onUpdateScore después). Con reentrancia protegida:
    // un script que llame addScore/setScore dentro de esos callbacks ya no puede generar recursión infinita.
    var _inScoreUpdate:Bool = false;

    public function updateScoreText():Void
    {
        var totalNotes:Int = totalHits + songMisses;
        var acc:Float = (totalNotes > 0)
            ? FlxMath.roundDecimal((totalAccuracyWeight / totalNotes) * 100, 2) : 0.0;
        var newStr = 'Score: $songScore | Misses: $songMisses | Accuracy: $acc%';
        // Siempre se reasigna (FlxText solo regenera si el texto cambia): así el texto base vuelve
        // a fijarse aunque un script lo haya reemplazado en el onUpdateScore anterior.
        scoreStrCache = newStr;
        if (scoreTxt != null) scoreTxt.text = newStr;
    }

    // Sesión 26: separado de updateScore() para poder gatearlo con
    // onRecalculateRating() (real: "if(ret!=Function_Stop){ ...calcula
    // ratingPercent/ratingName/ratingFC... }") sin duplicar la lógica entre la
    // rama normal y la rama reentrante (nested).
    function recalculateRatingValues():Void
    {
        var totalNotes:Int = totalHits + songMisses;

        ratingPercent = (totalNotes > 0) ? Math.min(1, Math.max(0, totalAccuracyWeight / totalNotes)) : 0;
        if (totalNotes <= 0) ratingName = "?";
        else
        {
            ratingName = ratingStuff[ratingStuff.length - 1][0];
            if (ratingPercent < 1)
                for (i in 0...ratingStuff.length - 1)
                    if (ratingPercent < ratingStuff[i][1]) { ratingName = ratingStuff[i][0]; break; }
        }
        ratingFC = "";
        if (songMisses == 0)
        {
            if (badCount > 0 || shitCount > 0) ratingFC = "FC";
            else if (goodCount > 0) ratingFC = "GFC";
            else if (sickCount > 0) ratingFC = "SFC";
        }
        else ratingFC = (songMisses < 10) ? "SDCB" : "Clear";
    }

    public function updateScore(?miss:Bool = false):Void
    {
        var nested:Bool = _inScoreUpdate;

        // Sesión 26: onRecalculateRating ahora GATEA el cálculo por defecto de
        // ratingPercent/ratingName/ratingFC -- verificado 1:1 contra
        // RecalculateRating() real (ShadowMario/FNF-PsychEngine): "var
        // ret=callOnScripts('onRecalculateRating',null,true); if(ret!=
        // Function_Stop){ ...calcula rating... }". Con Function_Stop, esos 3
        // valores quedan tal cual estaban -- 100% a cargo del mod (ej.
        // setRatingPercent/setRatingName/setRatingFC). Antes Chimera llamaba este
        // callback DESPUÉS de ya haber calculado los 3 valores (call() simple,
        // no podía evitar nunca el cálculo por defecto).
        if (!nested)
        {
            _inScoreUpdate = true;
            if (!GameplayCallbacks.onRecalculateRating())
                recalculateRatingValues();
            _inScoreUpdate = false;
        }
        else
        {
            // Llamada reentrante (un callback disparó otro updateScore): no se
            // vuelve a disparar onRecalculateRating (evita recursión infinita,
            // mismo criterio ya usado antes de este fix), pero el valor de
            // rating se mantiene fresco igual que antes.
            recalculateRatingValues();
        }

        // Globals de Psych (RecalculateRating): hits/rating/ratingName/ratingFC.
        GameplayCallbacks.setGlobal("hits", songHits);
        GameplayCallbacks.setGlobal("rating", ratingPercent);
        GameplayCallbacks.setGlobal("ratingName", ratingName);
        GameplayCallbacks.setGlobal("ratingFC", ratingFC);

        if (!nested)
        {
            _inScoreUpdate = true;
            // Sesión 26: preUpdateScore ahora existe y es cancelable --
            // verificado 1:1 contra updateScore() real (Psych): PRIMERA línea
            // de la función, "return Function_Stop" cancela
            // updateScoreText()+doScoreBop()+onUpdateScore COMPLETO (Chimera no
            // tiene doScoreBop). No existía en absoluto antes de este fix.
            if (!GameplayCallbacks.preUpdateScore(miss == true))
            {
                updateScoreText();
                // Psych: onUpdateScore(miss) después de fijar el texto (el script puede reemplazarlo).
                GameplayCallbacks.call("onUpdateScore", [miss == true]);
            }
            _inScoreUpdate = false;
        }
        else
        {
            updateScoreText();
        }
    }

    function updateHUD():Void
    {
        if (healthBar == null || iconP1 == null || iconP2 == null || healthBarBG == null) return;

        iconP2.x = healthBarBG.x - 40;
        iconP1.x = healthBarBG.x + healthBarBG.width - iconP1.width + 50;
        var iconY:Float = Math.max(0, healthBarBG.y - 75);
        iconP1.y = iconY;
        iconP2.y = iconY;

        iconP1.setHealthAnim(health,             maxHealth);
        iconP2.setHealthAnim(maxHealth - health, maxHealth);

        iconP1.flipX = true;
        iconP2.flipX = false;
    }

    function checkDeath():Void
    {
        // CRÍTICO: bug real de comportamiento confirmado con certeza
        // matemática absoluta, pedido explícito del usuario ("la vida
        // nunca llega a 0... puedes ser inmortal"). Antes se comparaba
        // "health" (el valor SUAVIZADO por lerp visual real,
        // healthLerp=4.0) en vez de "targetHealth" (el valor REAL
        // inmediato de daño acumulado). Por la naturaleza asintótica de
        // un lerp exponencial real, "health" nunca converge exactamente
        // a 0 en tiempo finito — si el jugador fallaba de forma
        // intermitente (una racha de aciertos elevaba targetHealth de
        // vuelta antes de que "health" terminara de alcanzar el mínimo
        // real), el jugador sobrevivía indefinidamente pese a que
        // targetHealth real sí llegó a 0 momentáneamente. Se compara
        // targetHealth (lógica de juego real, inmediata y correcta) —
        // "health" (con lerp) queda exclusivamente para la
        // presentación visual fluida de la barra, su propósito
        // correcto real.
        if (targetHealth <= 0.01 && !practiceMode && !cpuControlled)
        {
            // Sesion 25: onGameOver se consulta AHORA antes de ejecutar el game
            // over por defecto -- mismo contrato real que Psych (doDeathCheck():
            // "var ret=callOnScripts('onGameOver',...); if(ret != Function_Stop){...}").
            // "return Function_Stop" desde un script cancela TODO lo de abajo
            // (pausa, audio, GameOverSubstate) -- antes este callback se
            // disparaba DESPUES de todo eso ya ejecutado, sin forma real de
            // evitarlo (ver GameplayCallbacks.onGameOver / faltantes ronda 25).
            if (GameplayCallbacks.onGameOver()) return;

            health           = 0;
            targetHealth     = 0;
            persistentUpdate = false;
            paused           = true;

            // Estadística global real — pedido documentado en pendientes.
            Highscore.recordGameOver();

            AudioManager.pauseMusic();
            AudioManager.pauseVocals();
            cancelCountdownTimers();
            FlxG.sound.list.forEach(function(s) { if (s != null) s.stop(); });

            var mid  = (boyfriend != null) ? boyfriend.getMidpoint() : null;
            var bfX  = mid != null ? mid.x : FlxG.width  * 0.5;
            var bfY  = mid != null ? mid.y : FlxG.height * 0.5;

            // Limpiar shaders para que el GameOver se vea sin interferencias
            if (camGame  != null) camGame.filters  = [];
            if (camHUD   != null) camHUD.filters   = [];
            if (camOther != null) camOther.filters  = [];
            currentShaderId = "";

            openSubState(new chimera.substates.GameOverSubState(bfX, bfY, camGame));
        }
    }

    public function reapplyGameShader():Void
    {
        if (currentShaderId != null && currentShaderId.length > 0)
        {
            applyShaderToCamera(camGame);
            applyShaderToCamera(camHUD);
            applyShaderToCamera(camOther);
        }
    }

    public function resumeAfterPause():Void
    {
        if (pausedDuringCountdown)
        {
            pausedDuringCountdown = false;
            restartCountdownFromStep(countdownStepPaused);
        }
        else
        {
            AudioManager.resumeMusic();
            AudioManager.resumeVocals();
        }
        paused = false;
        persistentUpdate = true;
        GameplayCallbacks.onResume();

        if (currentShaderId != null && currentShaderId.length > 0)
        {
            applyShaderToCamera(camGame);
            applyShaderToCamera(camHUD);
            applyShaderToCamera(camOther);
        }
    }

    /**
     * Ronda 56b: Psych startCharacterPos(char, gfCheck) para personajes extra creados por scripts
     * (new Character(x, y, name) + game.startCharacterPos(char)). En Chimera Character.loadCharacter YA suma
     * positionArray (Psych lo suma acá), así que no se vuelve a sumar; solo se aplica el caso gfCheck.
     */
    public function startCharacterPos(char:Character, ?gfCheck:Bool = false):Void
    {
        if (char == null) return;
        if (gfCheck && char.curCharacter != null && char.curCharacter.startsWith("gf") && stage != null)
        {
            var gfStage = stage.getGirlfriendPosition();
            char.setPosition(gfStage[0] + char.positionArray[0], gfStage[1] + char.positionArray[1]);
            char.scrollFactor.set(0.95, 0.95);
            char.danceEveryNumBeats = 2;
        }
    }

    function characterBopper(beat:Int):Void
    {
        // CRÍTICO: bug real grave confirmado con casos reales de
        // producción (GF "no mueve la cabeza"/animación congelada en
        // vs-triki y vs-garcello) — esta función se había vaciado en una
        // sesión anterior, confiando en que Character.tryDance()
        // (llamado cada FRAME) cubriría el baile normal. Error real: 
        // tryDance() nunca tuvo el concepto de "beat", solo revisaba si
        // el personaje seguía cantando — el baile normal por beat
        // SIEMPRE fue responsabilidad real de esta función. Restaurado
        // el disparo cuantizado real: cada 2 beats (patrón estándar de
        // FNF), llama dance() en cada personaje que no esté cantando ni
        // en medio de un sustain real.
        if (gf != null && (gfSpeed <= 1 || beat % gfSpeed == 0) && !gf.isSustaining && gf.animation.curAnim != null
            && !gf.animation.curAnim.name.startsWith("sing"))
            gf.dance();

        // Ronda 150: interval de personajes Codename (beatInterval)
        if (dad != null && !dad.isSustaining && dad.animation.curAnim != null
            && !dad.animation.curAnim.name.startsWith("sing") && (dad.cnBeatInterval <= 0 || beat % dad.cnBeatInterval == 0))
            dad.dance();

        if (boyfriend != null && !boyfriend.isSustaining && boyfriend.animation.curAnim != null
            && !boyfriend.animation.curAnim.name.startsWith("sing") && (boyfriend.cnBeatInterval <= 0 || beat % boyfriend.cnBeatInterval == 0))
            boyfriend.dance();

        for (list in extraCharacters) for (c in list)
            if (c != null && !c.isSustaining && c.animation.curAnim != null && !c.animation.curAnim.name.startsWith("sing")
                && (c.cnBeatInterval <= 0 || beat % c.cnBeatInterval == 0))
                c.dance();
    }

    override public function beatHit():Void
    {
        super.beatHit();
        characterBopper(curBeat);

        var zoomFreq:Int = Math.round(camZoomingFrequency);
        if (psychCompatHud)
        {
            // Ronda 143: Psych beatHit: bop directo sobre camGame/camHUD (con tope 1.35), el lerp de update lo devuelve.
            if (cachedCameraZoomOnBeat && camZooming && camGame != null && camGame.zoom < 1.35 && zoomFreq > 0 && curBeat % zoomFreq == 0)
            {
                camGame.zoom += 0.015 * camZoomingMult;
                if (camHUD != null) camHUD.zoom += 0.03 * camZoomingMult;
            }
        }
        else if (cachedCameraZoomOnBeat && camZooming && camZoomingMult > 0 && zoomFreq > 0 && curBeat % zoomFreq == 0)
        {
            targetZoom = defaultCamZoom + 0.03 * camZoomingMult;
            zoomLerp = 0.15;
        }

        if (iconP1 != null) iconP1.bop();
        if (iconP2 != null) iconP2.bop();


        #if HSCRIPT_ALLOWED
        // Ronda 69: Psych setOnScripts('curBeat') ANTES del callback (antes el global Lua venía del onUpdate anterior).
        HScriptManager.instance.setOnScriptsFiltered("curBeat", curBeat, 1);
        ModScriptManager.callSongEvent("onBeatHit", [curBeat]);
        chimera.vslice.VSliceRuntime.beatHit(curStep, curBeat); // Ronda 179
        #end
        if (stage != null) stage.beatHit(curBeat);
    }

    override public function stepHit():Void
    {
        super.stepHit();


        #if HSCRIPT_ALLOWED
        // Ronda 69: Psych setOnScripts('curStep') ANTES del callback. Antes "if curStep == 2" (Shaders.lua de
        // Wii-Funkim-bside) veía el paso anterior.
        HScriptManager.instance.setOnScriptsFiltered("curStep", curStep, 1);
        ModScriptManager.callSongEvent("onStepHit", [curStep]);
        chimera.vslice.VSliceRuntime.stepHit(curStep, curBeat); // Ronda 179
        #end
        if (stage != null) stage.stepHit(curStep);
    }

    override public function sectionHit():Void
    {
        super.sectionHit();

        // Ronda 30: BUG REAL CONFIRMADO -- ningun punto real del motor
        // aplicaba jamas un cambio de BPM real durante el gameplay real:
        // Conductor.changeBPM() solo se llamaba UNA VEZ real, al crear
        // PlayState (linea real ~473, "Conductor.changeBPM(SONG.bpm)").
        // El campo real "changeBPM"/"bpm" de cada seccion (SwagSection,
        // parseado real del chart real, usado real por
        // Conductor.mapBPMChanges() para el bpmChangeMap real) NUNCA se
        // volvia a leer despues de esa unica llamada real -- cualquier
        // chart real con un cambio de BPM real a mitad de cancion
        // segundos reales despues del inicio jugaba TODA la cancion real
        // con el BPM real inicial, desincronizando en silencio real
        // curStep/curBeat (bop de camara/GF, callbacks reales onStepHit/
        // onBeatHit de mods/stage), largo real de sustains y la ventana
        // real de acierto de notas para el resto de la cancion real. Fix
        // real: aplicar el cambio de BPM real de la seccion real que
        // recien empieza, en el mismo punto real donde Psych real lo
        // aplica (al entrar a la seccion real marcada, antes de mover
        // camara/disparar eventos de esa seccion).
        if (SONG != null && SONG.notes != null && curSection >= 0 && curSection < SONG.notes.length)
        {
            var curRealSection = SONG.notes[curSection];
            if (curRealSection != null && curRealSection.changeBPM == true
                && curRealSection.bpm != null && curRealSection.bpm > 0
                && curRealSection.bpm != Conductor.bpm)
            {
                Conductor.changeBPM(curRealSection.bpm);
            }
        }

        if (sectionEvents.exists(curSection))
            for (ev in sectionEvents.get(curSection))
                triggerEvent(ev.eventName, ev.value1, ev.value2, ev.params);

        moveCameraSection(curSection);


        #if HSCRIPT_ALLOWED
        HScriptManager.instance.setOnScriptsFiltered("curSection", curSection, 1); // Ronda 69 (Psych)
        ModScriptManager.callSongEvent("onSectionHit", [curSection]);
        #end
    }

    function moveCameraSection(section:Int):Void
    {
        if (cameraFollowOverride) return;
        if (SONG == null || SONG.notes == null || section < 0 || section >= SONG.notes.length) return;
        var currentSection = SONG.notes[section];
        if (currentSection == null) return;

        // Sesión 9: gfSection (Psych moveCameraToGirlfriend) — la cámara va a GF en
        // secciones marcadas gfSection. Antes se ignoraba y seguía a dad/bf.
        // Gap real confirmado (6.12, ver EventSystem.getStageCameraOffset):
        // se suma también el offset camera_boyfriend/opponent/girlfriend
        // real del JSON del stage (default [0,0] si el stage no lo define).
        if (gf != null && currentSection.gfSection == true)
        {
            moveCameraToGirlfriend();
            GameplayCallbacks.onMoveCamera("gf");
            return;
        }

        var isDad   = !currentSection.mustHitSection;
        if ((isDad ? dad : boyfriend) == null) return;
        moveCamera(isDad);
        GameplayCallbacks.onMoveCamera(isDad ? "dad" : "boyfriend");
    }

    // Psych real (0.7/1.0, expuestas a HScript): insertan un objeto justo detrás del grupo
    // del personaje. Si el grupo no está en el estado, se agrega al final.
    public function addBehindGF(obj:flixel.FlxBasic):Void  { _insertBehind(gfGroup, obj); }
    public function addBehindBF(obj:flixel.FlxBasic):Void  { _insertBehind(boyfriendGroup, obj); }
    public function addBehindDad(obj:flixel.FlxBasic):Void { _insertBehind(dadGroup, obj); }
    function _insertBehind(group:flixel.FlxBasic, obj:flixel.FlxBasic):Void
    {
        if (obj == null) return;
        var idx:Int = (group != null) ? members.indexOf(group) : -1;
        if (idx < 0) add(obj); else insert(idx, obj);
    }

    // ===================== Ronda 161: varios personajes por lado (Codename) =====================
    public function slotMain(slot:Int):Character return slot == 0 ? boyfriend : (slot == 1 ? dad : gf);
    function slotGroup(slot:Int):FlxSpriteGroup return slot == 0 ? boyfriendGroup : (slot == 1 ? dadGroup : gfGroup);
    function slotStagePos(slot:Int):Array<Float>
        return stage == null ? [0.0, 0.0] : (slot == 0 ? stage.getBoyfriendPosition() : (slot == 1 ? stage.getOpponentPosition() : stage.getGirlfriendPosition()));

    /** Principal + extras del lado (orden de Codename: strumLine.characters). */
    public function slotCharacters(slot:Int):Array<Character>
    {
        var out:Array<Character> = [];
        var m = slotMain(slot);
        if (m != null) out.push(m);
        if (slot >= 0 && slot < extraCharacters.length) for (c in extraCharacters[slot]) if (c != null) out.push(c);
        return out;
    }

    /**
     * Reemplaza los personajes extra de un lado. Posición como Codename StageCharPos.prepareCharacter:
     * posición del lado + id * 20 en X. vcFix: ajuste pie-centro de VC (characterAndStageChanges.hx salteado).
     */
    public function setExtraCharacters(slot:Int, names:Array<String>, vcFix:Bool = true):Void
    {
        if (slot < 0 || slot > 2) return;
        var g = slotGroup(slot);
        for (c in extraCharacters[slot])
        {
            if (c == null) continue;
            if (g != null) g.remove(c, true);
            remove(c, true);
            c.destroy();
        }
        extraCharacters[slot] = [];
        var pos = slotStagePos(slot);
        var cnPack = chimera.codename.CnScriptPack.current;
        var id = 1;
        for (raw in names)
        {
            var n = StringTools.trim(raw);
            if (n.length == 0) continue;
            try
            {
                var c = new Character(pos[0] + id * 20, pos[1], n, slot == 0);
                if (slot == 2) { c.isGirlfriendSlot = true; c.scrollFactor.set(0.95, 0.95); }
                c.cameras = [camGame];
                if (vcFix && c.isCodenameChar && cnPack != null && cnPack.wasSkipped("characterAndStageChanges.hx"))
                {
                    c.globalOffset.x -= (c.frameWidth * c.scale.x) / 2;
                    c.globalOffset.y -= (c.frameHeight * c.scale.y);
                }
                c.dance();
                if (g != null) g.add(c); else add(c);
                extraCharacters[slot].push(c);
            }
            catch (e:Dynamic) { trace('[PlayState] personaje extra "$n" falló: $e'); }
            id++;
        }
    }

    /** Lado (0 bf, 1 dad, 2 gf) de un personaje principal o extra; -1 si no es de ninguno. */
    public function slotOf(c:Character):Int
    {
        if (c == null) return -1;
        if (c == boyfriend) return 0;
        if (c == dad) return 1;
        if (c == gf) return 2;
        for (i in 0...extraCharacters.length) if (extraCharacters[i].contains(c)) return i;
        return -1;
    }

    /**
     * noteType con "char[i,j]" (VC vc.hx onNoteHit -> event.characters): quiénes cantan del lado. null = normal
     * (solo el principal, como hace vc.hx sin char[]).
     */
    public function cnNoteSingers(note:Note, slot:Int):Array<Character>
    {
        var nt = note != null ? note.noteType : null;
        if (nt == null || slot < 0) return null;
        var i0 = nt.indexOf("char[");
        if (i0 == -1) return null;
        i0 += 5;
        var i1 = nt.indexOf("]", i0);
        var list = slotCharacters(slot);
        var out:Array<Character> = [];
        if (list.length == 0) return out;
        for (p in nt.substring(i0, i1 == -1 ? nt.length : i1).split(","))
        {
            var idx = Std.parseInt(StringTools.trim(p));
            if (idx == null || idx < 0) continue;
            var c = list[idx % list.length];
            if (c != null && !out.contains(c)) out.push(c);
        }
        return out;
    }

    /** Animación de canto de una nota en un personaje (misma elección que goodNoteHit/opponentNoteHit). */
    function playNoteSingOn(c:Character, note:Note, suffix:String):Void
    {
        if (c == null || note == null || note.noAnimation) return;
        var animDir = Note.directionArray[MultikeyLayoutData.getSingDirectionIndex(this.keyCount, note.noteData)];
        var up = animDir.toUpperCase();
        var anim = "";
        if (suffix.length > 0 && c.animation.getByName("sing" + up + suffix) != null) anim = "sing" + up + suffix;
        else if (c.animation.getByName("sing" + up) != null) anim = "sing" + up;
        else if (c.animation.getByName(animDir + "Sing") != null) anim = animDir + "Sing";
        if (anim != "") { c.holdTimer = 0; c.isSustaining = note.isSustainNote; c.playAnim(anim, true); }
    }

    /** Psych real (moveCameraToGirlfriend): midpoint + cameraPosition + girlfriendCameraOffset (sin -100 en Y). */
    public function moveCameraToGirlfriend():Void
    {
        if (gf == null || camFollow == null) return;
        var gmid = gf.getMidpoint();
        // Ronda 161: GF de Codename -> getCameraPosition (+150/-100 como cualquier no-jugador)
        if (gf.isCodenameChar)
        {
            camFollow.setPosition(gmid.x + (gf.isPlayer ? -100 : 150) + gf.cameraPosition[0] + girlfriendCameraOffset[0] + gf.globalOffset.x,
                gmid.y - 100 + gf.cameraPosition[1] + girlfriendCameraOffset[1] + gf.globalOffset.y);
            return;
        }
        // Ronda 139: + globalOffset (Codename getCameraPosition; 0 en personajes Psych)
        camFollow.setPosition(gmid.x + gf.cameraPosition[0] + girlfriendCameraOffset[0] + gf.globalOffset.x,
            gmid.y + gf.cameraPosition[1] + girlfriendCameraOffset[1] + gf.globalOffset.y);
    }

    /**
     * Psych real (moveCamera): dad -> midpoint + (150, -100) + cameraPosition + opponentCameraOffset;
     * bf -> midpoint + (-100, -100) con camera_position X RESTADO (espejado) + boyfriendCameraOffset.
     * Antes el X de BF se sumaba. Público: lo usa cameraSetTarget (Lua) como Psych.
     */
    public function moveCamera(isDad:Bool):Void
    {
        var target = isDad ? dad : boyfriend;
        if (target == null || camFollow == null) return;
        var mid = target.getMidpoint();
        var camOff:Array<Float> = isDad ? opponentCameraOffset : boyfriendCameraOffset;
        var offX = isDad ? (150 + target.cameraPosition[0]) : (-100 - target.cameraPosition[0]);
        // Ronda 161: personaje XML de Codename -> Character.getCameraPosition de Codename:
        // midpoint + (isPlayer ? -100 : 150) + camx (camx NO se espeja) + globalOffset. Con Psych el camx del
        // lado BF se restaba y el foco quedaba invertido respecto a Codename (VC con rivales como BF).
        if (target.isCodenameChar) offX = (target.isPlayer ? -100 : 150) + target.cameraPosition[0];
        var offY = target.cameraPosition[1] - 100;
        // Ronda 139: + globalOffset (Codename getCameraPosition; VC lo usa para el origen pie-centro)
        camFollow.setPosition(mid.x + offX + camOff[0] + target.globalOffset.x, mid.y + offY + camOff[1] + target.globalOffset.y);
    }

    /**
     * Sesión 12: cambia el personaje EN SU LUGAR (evento "Change Character" y changeCharacter de scripts).
     * EventSystem.handleChangeCharacter ya llamaba a este método pero no existía en PlayState (error de
     * compilación y evento sin efecto). Limpia lo que loadCharacter() no reinicia (animaciones, offsets,
     * capas, flip, escala), recarga, y actualiza icono, barra de vida y globals de scripts.
     */
    /** Ronda 91: V-Slice ubica al personaje con origen pie-centro (x - width/2, y - height). */
    function applyVSliceOrigin(c:Character):Void
    {
        if (c == null) return;
        c.x -= c.width / 2;
        c.y -= c.height;
    }

    public function changeCharacterInPlace(char:Character, newName:String):Void
    {
        if (char == null || newName == null || newName.length == 0 || char.curCharacter == newName) return;
        try
        {
            // Ronda 91: stage V-Slice: volver al punto pie-centro antes de recargar (el tamaño cambia).
            var vsOrigin:Bool = (stage != null && stage.isVSliceOrigin());
            if (vsOrigin) { char.x += char.width / 2; char.y += char.height; }
            var group:FlxSpriteGroup = (char == boyfriend) ? boyfriendGroup : ((char == dad) ? dadGroup : ((char == gf) ? gfGroup : null));
            for (layer in char.getLayers())
            {
                if (group != null) group.remove(layer, true);
                layer.destroy();
            }
            char.layers.clear();
            char.layerAnimOffsets = new Map();
            char.animOffsets = new Map();
            char.animation.destroyAnimations();
            char.animationsArray = [];
            char.specialAnim = false;
            char.isSustaining = false;
            char.idleSuffix = "";
            char.flipX = false;
            char.scale.set(1, 1);
            char.cameraPosition = [0, 0];
            char.singDuration = 4;

            char.curCharacter = newName;
            char.globalOffset.set(0, 0); // Ronda 161: loadCharacter pone el x/y del XML si es de Codename
            char.loadCharacter(newName);
            if (vsOrigin) applyVSliceOrigin(char);
            // Ronda 161: VC characterAndStageChanges.hx (salteado) ajusta cada personaje nuevo al origen pie-centro,
            // igual que vc.hx en postCreate: globalOffset -= (ancho/2, alto). Sin esto quedaba corrido tras el cambio.
            var cnPack = chimera.codename.CnScriptPack.current;
            if (char.isCodenameChar && cnPack != null && cnPack.wasSkipped("characterAndStageChanges.hx"))
            {
                char.globalOffset.x -= (char.frameWidth * char.scale.x) / 2;
                char.globalOffset.y -= (char.frameHeight * char.scale.y);
                char.dance();
            }

            for (layer in char.getLayers())
            {
                layer.cameras = char.cameras;
                if (group != null) group.add(layer);
            }

            var isBf:Bool = (char == boyfriend);
            var isDad:Bool = (char == dad);
            if (isBf && iconP1 != null) iconP1.changeIcon(char.healthIcon);
            if (isDad && iconP2 != null) iconP2.changeIcon(char.healthIcon);
            if ((isBf || isDad) && healthBar != null && dad != null && boyfriend != null)
                healthBar.createFilledBar(dad.charHealthColor, boyfriend.charHealthColor);

            var globalName:String = isBf ? "boyfriendName" : (isDad ? "dadName" : "gfName");
            GameplayCallbacks.setGlobal(globalName, newName);
        }
        catch (e:Dynamic) { trace('[PlayState] changeCharacterInPlace "$newName" falló: $e'); }
    }

    public function triggerEvent(eventName:String, value1:String = "", value2:String = "", ?params:Array<String>):Void
    {
        // CRÍTICO: carga lazy real — pedido explícito del usuario, mismo
        // patrón real confirmado de Psych Engine ("apenas un script lo
        // diga"). Se intenta cargar el script del evento AHORA, la
        // primera vez que este evento específico se dispara — si ya
        // estaba cargado (llamadas repetidas del mismo evento durante la
        // canción), isActive() real lo detecta y no hace nada. Si no
        // existe ningún archivo real para este nombre, se asume built-in
        // (comportamiento nativo del motor) sin generar ningún error.
        // Ronda 161: evento interno de Song.hx (Codename "Change Characters" con varios nombres).
        if (eventName == "__cnExtraChars")
        {
            var g = (value1 == null) ? "" : StringTools.trim(value1).toLowerCase();
            var slot = (g == "bf" || g == "boyfriend") ? 0 : ((g == "gf" || g == "girlfriend") ? 2 : 1);
            setExtraCharacters(slot, (value2 == null || value2 == "") ? [] : value2.split(","));
            return;
        }
        chimera.states.LoadingState.loadEventScriptOnDemand(eventName);

        // Si no se pasó un array explícito de parámetros (llamador viejo,
        // compatibilidad retro), se arma uno real a partir de
        // value1/value2 — así ModScriptManager.onEvent SIEMPRE tiene un
        // array real disponible, sin importar de qué formato de chart
        // vino el evento originalmente.
        var realParams = params != null ? params : [value1, value2];

        try { EventSystem.triggerEvent(eventName, value1, value2); }
        catch(e:Dynamic) { trace('[PlayState] Error en EventSystem: $e'); }

        try { ModScriptManager.onEvent(eventName, value1, value2, realParams); }
        catch(e:Dynamic) { trace('[PlayState] Error en ModScriptManager.onEvent: $e'); }

        // Ronda 161: Codename "Play Animation" anima a todos los personajes del strumLine que tengan esa animación.
        if (eventName == "Play Animation" && value1 != null && value1 != "")
        {
            var g = (value2 == null) ? "" : StringTools.trim(value2).toLowerCase();
            var slot = (g == "bf" || g == "boyfriend" || g == "1") ? 0 : ((g == "gf" || g == "girlfriend" || g == "2") ? 2 : 1);
            for (c in extraCharacters[slot]) if (c != null && c.hasAnimation(value1)) c.playSpecialAnim(value1, true);
        }

        if (eventName == "Change Character")
        {
            if (trailBF != null) trailBF.clear();
            if (trailDAD != null) trailDAD.clear();
            if (trailGF != null) trailGF.clear();

            // Ronda 129: Codename onCharactersChanged(strumLineID, nombres) (dad 0, bf 1, gf 2), lo que llamaba el
            // characterAndStageChanges.hx salteado de VC. Slot resuelto igual que handleChangeCharacter (Psych).
            if (chimera.codename.CnGame.current != null && chimera.codename.CnScriptPack.current != null)
            {
                var slot = (value1 == null) ? "" : StringTools.trim(value1).toLowerCase();
                var slID = switch (slot) { case "dad" | "opponent" | "1": 0; case "gf" | "girlfriend" | "2": 2; default: 1; };
                try { chimera.codename.CnScriptPack.current.call("onCharactersChanged", [slID, value2]); }
                catch (e:Dynamic) { trace('[PlayState] Error en onCharactersChanged: $e'); }
            }
        }
    }

    public function addLuaSprite(tag:String, sprite:FlxSprite):Void
    {
        if (luaSprites.exists(tag)) removeLuaSprite(tag);
        luaSprites.set(tag, sprite);

        // CRÍTICO: límite real de seguridad de motor — ver comentario
        // completo real en la declaración de luaSpritesByPrefix.
        // Extrae el prefijo real (parte no-numérica al final del tag,
        // ej. "echoSlash" de "echoSlash15"), y si ese prefijo real
        // acumula más de MAX_SPRITES_PER_PREFIX sprites activos
        // simultáneos, destruye el más viejo automáticamente — mismo
        // criterio real que un mod bien escrito debería aplicar él
        // mismo, pero como red de seguridad real del motor para mods
        // que (por error o diseño) nunca limpian sus sprites dinámicos.
        var prefix = tag;
        var i = tag.length;
        while (i > 0 && tag.charAt(i - 1).charCodeAt(0) >= "0".code && tag.charAt(i - 1).charCodeAt(0) <= "9".code) i--;
        prefix = tag.substr(0, i);
        // Ronda 98: solo cuentan los sprites creados durante la canción. Los de onCreate/onCreatePost son
        // pools fijos (Pibby power-slash: 230 "rainDrop_N"); con el límite de 30 se destruían y la lluvia
        // quedaba quieta (getProperty -> nil, onUpdate silenciado).
        if (prefix.length > 0 && _luaSpriteLimitArmed)
        {
            if (!luaSpritesByPrefix.exists(prefix)) luaSpritesByPrefix.set(prefix, []);
            var list = luaSpritesByPrefix.get(prefix);
            // Si el tag real ya estaba en la lista (fue recreado con el
            // mismo nombre, patrón real confirmado con count_slideAkiro:
            // "unoaparece" puede recrearse), se remueve su entrada vieja
            // antes de re-agregar al final — evita contar el mismo
            // sprite real múltiples veces como si fueran instancias
            // distintas.
            list.remove(tag);
            list.push(tag);
            var maxSpritesPerPrefix = 30;
            while (list.length > maxSpritesPerPrefix)
            {
                var oldestTag = list.shift();
                if (oldestTag != tag) // nunca destruir el que acabamos de crear
                {
                    // Ronda 80: aviso UNA vez por prefijo. Antes un trace por sprite destruido (rejected-vip: 2977 líneas de
                    // "shadowdad") -> escritura sincrónica a consola en pleno gameplay = tirones.
                    if (!_spriteLimitWarned.exists(prefix))
                    {
                        _spriteLimitWarned.set(prefix, true);
                        trace('[PlayState] Límite de $maxSpritesPerPrefix sprites para el prefijo "$prefix": se destruyen los más viejos (el mod no los limpia). Aviso único.');
                        chimera.backend.EffectReport.note('prefix|' + prefix, 'Rendimiento: el mod crea sprites "$prefix..." sin borrarlos; se mantienen solo los $maxSpritesPerPrefix más nuevos (los viejos se destruyen).');
                    }
                    removeLuaSprite(oldestTag);
                }
            }
        }
        // BUG-02 (ronda 34): ya NO se fuerza cámara acá. Psych real (makeLuaSprite/addLuaSprite)
        // nunca toca cameras: un sprite sin setObjectCamera usa las cámaras default (camGame,
        // setDefaultDrawTarget en create()). Forzar camOther ponía todo sprite Lua sin
        // setObjectCamera ENCIMA del HUD (fondos tapando notas).
    }

    public function showLuaSprite(tag:String, ?front:Bool = false):Void
    {
        var sprite = luaSprites.get(tag);
        if (sprite == null) return;
        if (members.indexOf(sprite) == -1) add(sprite);
    }

    /**
     * Crea (inicializa si hace falta) un shader real por nombre y
     * devuelve la instancia — pedido implícito, confirmado con certeza
     * matemática contra el código fuente oficial de Psych Engine
     * (PlayState.hx real: "public function createRuntimeShader").
     * Necesario para que "game.createRuntimeShader(nombre)" real
     * funcione correctamente dentro de runHaxeCode (patrón real
     * confirmado y usado por mods reales, ej. Shaders.lua:
     * "game.variables[X] = game.createRuntimeShader(Y)"). Delega a
     * nuestro ShaderManager ya implementado.
     */
    public function createRuntimeShader(shaderName:String):FlxRuntimeShader
    {
        if (!ShaderManager.instance.hasShader(shaderName) && !ShaderManager.instance.initLuaShader(shaderName))
        {
            trace('[PlayState] createRuntimeShader: shader real "$shaderName" no encontrado.');
            // Ronda 168: Psych devuelve new FlxRuntimeShader() (no hace nada) si falta el archivo. null terminaba en
            // new ShaderFilter(null) dentro de la cadena de la cámara -> camGame en negro (Cage Fight: "goodchrom").
            chimera.backend.EffectReport.note('missing|' + shaderName, 'Shader "$shaderName" no existe en el mod: se usa uno vacío (sin efecto), como Psych.');
            return new FlxRuntimeShader();
        }
        // Ronda 168: Psych crea una instancia NUEVA por llamada (new FlxRuntimeShader(frag, vert)). Antes se devolvía la
        // compartida del ShaderManager: Cage Fight crea "mirrorRepeat" y "mirrorRepeathud" (y barrel/barrelhud) con el mismo
        // shader y los uniforms de la cámara del HUD pisaban los de camGame.
        var own = ShaderManager.instance.createInstance(shaderName);
        if (own == null) own = ShaderManager.instance.getShader(shaderName);
        return own != null ? own : new FlxRuntimeShader(); // shaders desactivados: vacío, como Psych
    }

    // Ronda 103: pool de textos Lua. Mods que crean un texto por nota (Pibby settings-mod: "8.35 ms" con tag
    // único por golpe, tweens y borrado a los 0.5 s) generaban por cada nota un FlxText nuevo (TextField,
    // BitmapData, textura en GPU) y lo destruían al rato: basura constante + subidas de textura. Los FlxText
    // quitados con removeLuaText vuelven a este pool y makeLuaText los reutiliza (mismo BitmapData si el
    // tamaño coincide). Para el script es invisible: sigue creando/borrando por tag como en Psych.
    var _luaTextPool:Array<FlxText> = [];
    static inline var LUA_TEXT_POOL_MAX:Int = 48;

    public function takePooledLuaText():FlxText
    {
        return _luaTextPool.length > 0 ? _luaTextPool.pop() : null;
    }

    function poolLuaText(t:FlxText):Bool
    {
        if (_luaTextPool.length >= LUA_TEXT_POOL_MAX || Type.getClass(t) != FlxText) return false;
        FlxTween.cancelTweensOf(t);
        FlxTween.cancelTweensOf(t.scale);
        t.kill();
        _luaTextPool.push(t);
        return true;
    }

    public function removeLuaSprite(tag:String):Void
    {
        var sprite = luaSprites.get(tag);
        if (sprite == null) return;
        // CRÍTICO: kill() real ANTES de remove()+destroy() — confirmado
        // con certeza matemática contra el código fuente oficial de
        // Psych Engine (LuaUtils.resetSpriteTag real hace exactamente
        // esta secuencia real: kill() -> remove() -> destroy()).
        // Nuestro código anterior omitía este paso — puede importar si
        // algún código interno de Flixel depende del estado real
        // alive=false antes de la destrucción completa.
        sprite.kill();
        // Ronda 38: splice (sin huecos null en members, como Psych remove(obj, true)) y también
        // sacarlo del grupo stage si quedó ahí: un sprite destruido dentro de un grupo vivo se
        // seguiría dibujando/actualizando.
        if (members.indexOf(sprite) != -1) remove(sprite, true);
        if (stage != null && stage.members.indexOf(sprite) != -1) stage.remove(sprite, true);
        if (!(Std.isOfType(sprite, FlxText) && poolLuaText(cast sprite))) sprite.destroy();
        luaSprites.remove(tag);
        luaSpriteAnimOffsets.remove(tag);
        // Ronda 52: sacar el tag de su lista de prefijo. Antes quedaban tags muertos contando
        // para el límite de 30 y el limitador terminaba destruyendo un sprite VIVO y viejo
        // (ej. "bg1" persistente tras crear/borrar "bg2".."bg31").
        var list = luaSpritesByPrefix.get(_luaSpritePrefix(tag));
        if (list != null) list.remove(tag);
    }

    /** Psych removeLuaSprite(tag, false): saca el sprite del estado sin destruirlo ni borrar el tag. */
    public function detachLuaSprite(tag:String):Void
    {
        var sprite = luaSprites.get(tag);
        if (sprite == null) return;
        if (members.indexOf(sprite) != -1) remove(sprite, true);
        if (stage != null && stage.members.indexOf(sprite) != -1)
        {
            var keepCams = sprite.cameras;
            stage.remove(sprite, true);
            sprite.cameras = keepCams;
        }
    }

    static function _luaSpritePrefix(tag:String):String
    {
        var i = tag.length;
        while (i > 0 && tag.charCodeAt(i - 1) >= "0".code && tag.charCodeAt(i - 1) <= "9".code) i--;
        return tag.substr(0, i);
    }

    public function getLuaSprite(tag:String):FlxSprite { return luaSprites.get(tag); }

    /**
     * Setea una variable real COMPARTIDA entre todos los scripts Lua —
     * patrón real confirmado en mods avanzados de producción (ej. Stage
     * Change Manager.lua: "game.setOnLuas('stageOffsets', {x=0,y=0})"),
     * usado para coordinar estado entre varios archivos .lua distintos
     * del mismo mod. Antes esto era un no-op silencioso real (ya que
     * runHaxeCode nunca ejecuta código real embebido), dejando variables
     * reales como "stageOffsets" siempre en nil — causando errores reales
     * de "attempt to index a nil value" en cascada dentro del script.
     */
    public function setOnLuas(varName:String, value:Dynamic):Void
    {
        chimera.scripts.HScriptManager.sharedLuaGlobals.set(varName, value);
    }

    /** Lee una variable real compartida seteada con setOnLuas(). */
    public function getOnLuas(varName:String):Dynamic
    {
        return chimera.scripts.HScriptManager.sharedLuaGlobals.get(varName);
    }
    // Alias real — confirmado por un test de compatibilidad real que
    // scripts HScript embebidos dentro de código Lua (vía runHaxeCode)
    // usan el patrón "game.getLuaObject(tag)" para acceder a sprites Lua
    // creados con makeLuaSprite, distinto al nombre real que ya
    // teníamos (getLuaSprite) — se agrega como alias exacto, sin romper
    // el nombre original.
    public function getLuaObject(tag:String):FlxSprite { return luaSprites.get(tag); }

    // ============================================================
    //  HELPERS PARA SCRIPTS
    // ============================================================
    function _collectUsedEvents():Array<String>
    {
        var found:Array<String> = [];
        if (SONG == null || SONG.notes == null) return found;
        for (sec in SONG.notes)
        {
            if (sec == null) continue;
            var rawEv:Array<Dynamic> = Reflect.getProperty(sec, "sectionEvents");
            if (rawEv != null) for (ev in rawEv)
                if (ev != null && ev.length > 0) _addUnique(found, Std.string(ev[0]));
            var rawEv2:Array<Dynamic> = Reflect.getProperty(sec, "events");
            if (rawEv2 != null) for (ev in rawEv2)
                if (ev != null && ev.length > 1) _addUnique(found, Std.string(ev[1]));
        }
        // Ronda 118: eventos de nivel superior (Psych 0.7+/1.0: SONG.events = [[tiempo, [[nombre, v1, v2], ...]], ...]).
        try
        {
            var top:Array<Dynamic> = Reflect.getProperty(SONG, "events");
            if (top != null) for (ev in top)
            {
                if (ev == null || ev.length < 2) continue;
                if (Std.isOfType(ev[1], Array)) { var subs:Array<Dynamic> = ev[1]; for (sub in subs) if (sub != null && sub.length > 0) _addUnique(found, Std.string(sub[0])); }
                else _addUnique(found, Std.string(ev[1]));
            }
        }
        catch (e:Dynamic) {}
        #if HSCRIPT_ALLOWED
        if (chimera.states.LoadingState.preloadedData != null)
            for (ev in chimera.states.LoadingState.preloadedData.events)
                _addUnique(found, ev.name);
        #end
        return found;
    }

    function _collectUsedNoteTypes():Array<String>
    {
        var found:Array<String> = [];
        if (SONG == null || SONG.notes == null) return found;
        for (sec in SONG.notes)
        {
            if (sec == null || sec.sectionNotes == null) continue;
            for (note in sec.sectionNotes)
            {
                if (note == null || note.length < 4) continue;
                var nt:String = note[3] != null ? Std.string(note[3]) : "";
                if (nt.length > 0 && nt != "Normal") _addUnique(found, nt);
            }
        }
        return found;
    }

    static inline function _addUnique(arr:Array<String>, val:String):Void
    {
        if (val != null && val.length > 0 && !arr.contains(val)) arr.push(val);
    }

    public function setTrailEnabled(characterName:String, enabled:Bool):Void
    {
        var character:Character = switch (characterName.toLowerCase())
        {
            case "bf" | "boyfriend":  boyfriend;
            case "dad" | "opponent":  dad;
            case "gf" | "girlfriend": gf;
            default: null;
        };
        if (character == null) return;
        var trail:CharacterTrail = switch (characterName.toLowerCase())
        {
            case "bf" | "boyfriend": trailBF;
            case "dad" | "opponent": trailDAD;
            case "gf" | "girlfriend": trailGF;
            default: null;
        };
        if (trail != null) trail.setEnabled(enabled);
    }

    function clearPopupPool():Void
    {
        for (txt in popupPool) { FlxTween.cancelTweensOf(txt); txt.destroy(); }
        popupPool = [];
    }

    function cleanupMemory():Void
    {
        FlxTween.globalManager.clear();
        FlxG.sound.list.forEach(function(s) { if (s != null && s.active) { s.stop(); s.destroy(); } });
        FlxG.sound.list.clear();

        clearPopupPool();
        for (s in splashPool) { s.destroy(); }
        splashPool = [];
        splashGraphic = null;
        clearPools();

        ModScriptManager.onDestroy();
        ModScriptManager.unloadSongScript();
        HScriptManager.instance.unloadAll();
        chimera.backend.ParticleManager.clearAll();
        if (scriptedShaderManager != null) { scriptedShaderManager.clearAll(); scriptedShaderManager = null; }
        if (modManager != null) { modManager.destroy(); modManager = null; }

        if (FlxG.bitmap != null) FlxG.bitmap.clearUnused();

        // Ronda 30: ver comentario real en sectionHit() -- evita que un
        // estado real sin chart (menu) herede los limites reales de
        // seccion de la cancion recien jugada.
        chimera.backend.Conductor.sectionStepBoundaries = [];
    }

    function showResults():Void
    {
        var totalNotes = totalHits + songMisses;
        var accuracy:Float = (totalNotes > 0) ? FlxMath.roundDecimal((totalAccuracyWeight / totalNotes) * 100, 2) : 0.0;

        var isBot = botplayMode || cpuControlled;
        var finalScore = isBot ? 0 : songScore;
        var finalAccuracy = isBot ? 0.0 : accuracy;
        var finalSick = isBot ? 0 : sickCount;
        var finalGood = isBot ? 0 : goodCount;
        var finalBad = isBot ? 0 : badCount;
        var finalShit = isBot ? 0 : shitCount;
        var finalMisses = isBot ? 0 : songMisses;
        var finalMaxCombo = isBot ? 0 : maxCombo;
        var finalTotalNotes = isBot ? 0 : totalNotes;

        var diffName = CoolUtil.difficultyDisplayName(storyDifficulty);

        var data:ResultsData = {
            songName: SONG.song,
            difficulty: diffName,
            score: finalScore,
            accuracy: finalAccuracy,
            sick: finalSick,
            good: finalGood,
            bad: finalBad,
            shit: finalShit,
            misses: finalMisses,
            maxCombo: finalMaxCombo,
            totalNotes: finalTotalNotes,
            isBotplay: isBot,
            isPractice: practiceMode,
            isStoryMode: isStoryMode
        };

        cleanupMemory();

        // Ronda 74: historia -> se guarda la página de esta canción; si quedan canciones se pasa directo a la
        // siguiente (con "PRESIONA ESPACIO") y el ResultsState se muestra una sola vez al final de la week.
        if (isStoryMode)
        {
            campaignResults.push(data);
            if (storyPlaylist != null && storyPlaylist.length > 0 && loadNextStorySong())
                return;
        }

        CustomFadeTransition.fadeOutIn(0.5, 0.5, 0xFF292337, function() {
            FlxG.switchState(() -> new ResultsState(data));
        });
    }

    // Ronda 43: Psych real permite volver a llamar endSong() después de que un script lo canceló
    // con Function_Stop en onEndSong (patrón típico: diálogo final -> al terminar, el script llama
    // endSong() otra vez). Antes el guard "if (endingSong) return" lo bloqueaba y la canción
    // quedaba colgada sin terminar. Ahora solo se bloquea una vez que el fin ya se procesó.
    var _endSongProcessed:Bool = false;
    var _usedAssist:Bool = false;

    inline function _scoreSaveAllowed():Bool
        return !_usedAssist && !cpuControlled && !botplayMode && !practiceMode;

    var _exitingToMenu:Bool = false;

    /**
     * Ronda 118: salir desde pausa / game over. Como Psych (PauseSubState "Exit to menu"): no guarda puntaje,
     * estadísticas ni logros, no llama onEndSong y no muestra ResultsState; vuelve a Freeplay o al menú de historia.
     */
    public function exitToMenu():Void
    {
        if (_exitingToMenu) return;
        _exitingToMenu = true;
        seenCutscene = false; // Ronda 178: Psych (pausa "Exit to menu" / game over BACK)
        _endSongProcessed = true;
        endingSong = true;
        try { AudioManager.stopMusic(); AudioManager.stopVocals(); } catch (e:Dynamic) {}
        try { cancelCountdownTimers(); } catch (e:Dynamic) {}
        var story = isStoryMode;
        campaignResults = [];
        if (story) storyPlaylist = [];
        try { cleanupMemory(); } catch (e:Dynamic) { trace('[PlayState] exitToMenu cleanup: $e'); }
        try { LoadingState.releaseSwitchLock(); } catch (e:Dynamic) {}
        CustomFadeTransition.fadeOutIn(0.35, 0.35, 0xFF292337, function() {
            if (story) FlxG.switchState(() -> new StoryMenuState());
            else FlxG.switchState(() -> new FreeplayState());
        });
    }

    public function endSong():Void
    {
        if (_endSongProcessed) return;
        endingSong = true;

        AudioManager.stopMusic();
        AudioManager.stopVocals();
        cancelCountdownTimers();

        // Sesión 26: onEndSong ahora cancelable -- verificado 1:1 contra
        // endSong() real (ShadowMario/FNF-PsychEngine): "var
        // ret=callOnScripts('onEndSong',null,true); if(ret!=Function_Stop &&
        // !transitioning){ ...guardar highscore, stats, logros, avanzar story
        // mode, pasar a ResultsState... }" -- con Function_Stop, TODO ese
        // bloque queda 100% a cargo del mod (ej. resultados/transición
        // custom, modo endless). Antes Chimera llamaba este mismo nombre
        // DESPUÉS de ya haber guardado highscore/stats/logros (vía
        // ModScriptManager.callSongEvent+callEvent), sin forma real de
        // cancelar nada -- reemplazado por este callCancelable, mismo patrón
        // que onGameOver (ronda 25). callOnAllScriptsCancelable recorre el
        // mismo conjunto de scripts activos que callSongEvent/callEvent
        // (scripts+luaRuntimes+fallbackNoteTypes), así que el reemplazo es
        // 1:1 sin perder ningún script real.
        seenCutscene = false; // Ronda 178: Psych endSong(), antes de onEndSong
        if (GameplayCallbacks.onEndSong()) return;
        _endSongProcessed = true;

        if (_scoreSaveAllowed())
        {
            // Ronda 39: guardar también accuracy (ratingPercent) y FC, como Psych saveScore(song, score, diff, rating).
            Highscore.saveSongScore(SONG.song, songScore, storyDifficulty, ratingPercent, ratingFC);
            // Estadísticas globales reales acumuladas — pedido
            // documentado en pendientes. Solo se registran en partidas
            // "legítimas" reales (sin botplay ni práctica), igual que el
            // highscore, para que las estadísticas del jugador reflejen
            // su progreso real y no partidas automatizadas.
            Highscore.recordSongPlayed(songScore, totalHits, songMisses, maxCombo, songLength, true);
            // Logros reales — pedido explícito, evaluados directo contra
            // las estadísticas que se acaban de actualizar arriba.
            var newAchievements = chimera.backend.Achievements.checkNewlyUnlocked();
            for (ach in newAchievements) showAchievementPopup(ach);
        }

        songPercent = 0;

        // Sesión 2026-09-20: mismo patrón que startCountdown -- un script
        // colgado del evento onEndSong puede llamar startVideo(name) para
        // reproducir una cutscene de fin de semana/canción ANTES de mostrar
        // resultados (patrón real confirmado en Bob&Bosip script.lua,
        // cutscene 'End for real'). Si eso pasó, inCutscene queda true acá y
        // se difiere el resto (avance de story mode + showResults) hasta que
        // el video termine, ver finishVideoCutscene.
        if (inCutscene) return;
        finishEndSongFlow();
    }

    /** Ronda 74: carga la canción storyPlaylist[0] (ya se quitó la terminada) y marca la espera de ESPACIO. */
    public static function loadNextStorySong():Bool
    {
        if (storyPlaylist == null || storyPlaylist.length == 0) return false;
        var nextSong:String = storyPlaylist[0];
        var formatted = Song.formatToSongPath(nextSong);
        var diffSuffix = (storyDifficulty != 1) ? CoolUtil.getDifficultyFilePath(storyDifficulty) : "";
        var currentModDir = chimera.backend.ModContext.activeModDir;
        var next = Song.loadFromJson(formatted + diffSuffix, formatted, currentModDir);
        if (next == null || next.notes == null || next.notes.length == 0)
        {
            trace('[PlayState] Historia: no se pudo cargar la siguiente canción "$nextSong"');
            return false;
        }
        SONG = next;
        storyWaitForStart = true;
        LoadingState.loadAndSwitch(SONG, currentModDir);
        return true;
    }

    function finishEndSongFlow():Void
    {
        if (isStoryMode)
        {
            campaignScore += songScore;
            campaignMisses += songMisses;
            storyPlaylist.shift();

            if (storyPlaylist.length == 0 && _scoreSaveAllowed())
            {
                var week = WeekData.getStoryWeek(storyWeek);
                if (week != null)
                {
                    // Ronda 64: clave = nombre de archivo de la week (Psych), misma que StoryMenuState.
                    var weekKey:String = WeekData.getWeekKey(week, storyWeek);
                    Highscore.markWeekCompleted(weekKey);
                    // Ronda 57: antes nunca se llamaba saveWeekScore -> puntaje de week siempre 0 en StoryMenuState.
                    Highscore.saveWeekScore(weekKey, campaignScore, storyDifficulty);
                }
            }
        }

        showResults();
    }

    /**
     * startVideo(name, forMidSong, canSkip, loop, playOnLoad) — función real
     * de Psych Engine expuesta a Lua/HScript (gap #4 de 6.11/6.12, confirmado
     * con evidencia directa en Bob&Bosip script.lua x3 y Sarvente/Repented
     * dialogue.lua). Firma real verificada contra la documentación oficial
     * (shadowmario.github.io/psychengine.lua/pages/playstate.html) y el
     * código fuente real de PlayState.hx (ShadowMario/FNF-PsychEngine):
     * reproduce VideoSprite.hx (ya completo, ver 6.6) a pantalla completa.
     * Si forMidSong es false (uso real: cutscenes de countdown/fin de
     * canción), pausa música/vocals y bloquea el avance real del countdown
     * o de resultados hasta que el video termine — ver el gate
     * "if (inCutscene) return;" en startCountdown/endSong y
     * finishVideoCutscene más abajo. Si forMidSong es true (cutscene a
     * mitad de canción), la música sigue sonando y el script es responsable
     * de su propia lógica de reanudación (mismo comportamiento real
     * documentado por Psych).
     */
    // Ronda 99: videos que los scripts de la canción llaman con startVideo('x') (Pibby power-slash: 'pwsh' a
    // los 293s). Se abren en create() pausados en el primer frame; startVideo los arranca al instante.
    var _prerolledVideos:Map<String, VideoSprite> = new Map();

    // Ronda 106: personajes a los que la canción va a cambiar (eventos del chart + changeCharacter / triggerEvent
    // ('Change Character') / addCharacterToList en scripts .lua/.hx). Se crean ocultos en create() -> atlas,
    // frames, JSON y textura en GPU listos: el cambio en caliente ya no congela. Se destruyen con la canción.
    var _prewarmChars:Array<Character> = [];
    static inline var PREWARM_CHARS_MAX:Int = 10;

    function prewarmChangeCharacters():Void
    {
        var names:Array<String> = [];
        function addName(n:String):Void
        {
            if (n == null) return;
            n = StringTools.trim(n);
            if (n.length == 0 || names.indexOf(n) >= 0 || names.length >= PREWARM_CHARS_MAX) return;
            if ((boyfriend != null && boyfriend.curCharacter == n) || (dad != null && dad.curCharacter == n) || (gf != null && gf.curCharacter == n)) return;
            names.push(n);
        }
        for (n in chimera.states.LoadingState.changeCharTargets) addName(n);
        #if sys
        var patterns:Array<EReg> = [
            ~/changeCharacter\s*\(\s*['"][^'"]*['"]\s*,\s*['"]([^'"]+)['"]/g,
            ~/triggerEvent\s*\(\s*['"]Change Character['"]\s*,\s*['"][^'"]*['"]\s*,\s*['"]([^'"]+)['"]/g,
            ~/addCharacterToList\s*\(\s*['"]([^'"]+)['"]/g
        ];
        for (path in HScriptManager.instance.getLoadedScriptFiles())
        {
            if (names.length >= PREWARM_CHARS_MAX) break;
            if (!(StringTools.endsWith(path, ".lua") || StringTools.endsWith(path, ".hx")) || !sys.FileSystem.exists(path)) continue;
            var src:String = sys.io.File.getContent(path);
            if (src.indexOf("haracter") == -1) continue;
            for (re in patterns)
            {
                var pos:Int = 0;
                while (names.length < PREWARM_CHARS_MAX && re.matchSub(src, pos))
                {
                    addName(re.matched(1));
                    var mp = re.matchedPos();
                    pos = mp.pos + mp.len;
                }
            }
        }
        #end
        var ctx = FlxG.stage != null ? FlxG.stage.context3D : null;
        for (n in names)
        {
            if (Character.getCharacterDataPublic(n) == null) continue;
            var c = new Character(0, 0, n, false);
            c.visible = false;
            c.active = false;
            // Subir ya las texturas a la GPU (si no, la primera vez que se dibuja el personaje nuevo hay tirón).
            if (ctx != null)
            {
                try { if (c.graphic != null && c.graphic.bitmap != null) c.graphic.bitmap.getTexture(ctx); } catch (e:Dynamic) {}
                for (layer in c.getLayers())
                    try { if (layer.graphic != null && layer.graphic.bitmap != null) layer.graphic.bitmap.getTexture(ctx); } catch (e:Dynamic) {}
            }
            _prewarmChars.push(c);
        }
        if (_prewarmChars.length > 0) trace('[PlayState] Personajes precargados para cambios: ' + [for (c in _prewarmChars) c.curCharacter].join(", "));
    }

    function prerollScriptVideos():Void
    {
        #if sys
        var re = ~/startVideo\s*\(\s*['"]([^'"]+)['"]/g;
        var names:Array<String> = [];
        for (path in HScriptManager.instance.getLoadedScriptFiles())
        {
            if (names.length >= 2) break;
            if (!(StringTools.endsWith(path, ".lua") || StringTools.endsWith(path, ".hx"))) continue;
            if (!sys.FileSystem.exists(path)) continue;
            var src:String = sys.io.File.getContent(path);
            if (src.indexOf("startVideo") == -1) continue;
            var pos:Int = 0;
            while (names.length < 2 && re.matchSub(src, pos))
            {
                var n:String = re.matched(1);
                var mp = re.matchedPos();
                pos = mp.pos + mp.len;
                if (names.indexOf(n) < 0 && Paths.video(n) != null) names.push(n);
            }
        }
        for (n in names)
        {
            var vid = new VideoSprite();
            vid.preload(n);
            add(vid); // invisible hasta startVideo; así corre su update (guardia de foco)
            _prerolledVideos.set(n, vid);
            trace('[PlayState] Video precargado (pre-roll): "$n"');
        }
        #end
    }

    public function startVideo(name:String, forMidSong:Bool = false, canSkip:Bool = true, loop:Bool = false, playOnLoad:Bool = true):Void
    {
        try
        {
            if (videoCutscene != null)
            {
                remove(videoCutscene);
                videoCutscene.destroy();
                videoCutscene = null;
            }
            var pre:VideoSprite = _prerolledVideos.get(name);
            if (pre != null) _prerolledVideos.remove(name);

            // Ronda 98: llamado con la canción ya corriendo (Pibby power-slash: startVideo('pwsh') a los
            // 293s) -> video superpuesto sin pausar música ni notas. Psych tampoco pausa la música en
            // startVideo; antes Chimera la pausaba y el gameplay se detenía en medio de la canción.
            if (!forMidSong && startedCountdown && !endingSong) forMidSong = true;
            // Detectar en qué punto real se llamó (antes de que
            // beginCountdownSequence/finishEndSongFlow corrieran) para saber
            // qué reanudar automáticamente cuando el video termine.
            _videoBlockedCountdown = !forMidSong && !startedCountdown;
            _videoBlockedEndSong   = !forMidSong && endingSong;
            _videoLoop    = loop;
            _videoCanSkip = canSkip && !forMidSong; // mid-song: ENTER es pausa
            _videoSkipHeld = 0;

            inCutscene = !forMidSong; // Psych: un video forMidSong no bloquea pausa ni endSong
            if (!forMidSong)
            {
                AudioManager.pauseMusic();
                AudioManager.pauseVocals();
            }

            var vid = (pre != null) ? pre : new VideoSprite();
            videoCutscene = vid;
            vid.onComplete = function() { onVideoNaturalEnd(); };
            // Ronda 101: video en plena canción -> camHUD, debajo de notas/strums/barra (como estaba antes).
            if (members.indexOf(vid) != -1) remove(vid, true);
            var hudIdx:Int = (forMidSong && notes != null) ? members.indexOf(notes) : -1;
            if (forMidSong && camHUD != null) vid.cameras = [camHUD];
            // Ronda 163: cutscene (no mid-song) en la cámara de arriba, fija. Antes quedaba en la cámara por defecto
            // (camGame, con zoom y scroll del stage) -> el video salía fuera de pantalla o detrás de todo
            // (Voyage Musclé: cutscene_victoria, cinematique_debut...).
            if (!forMidSong)
            {
                var top = (camOther != null) ? camOther : camHUD;
                if (top != null) vid.cameras = [top];
                vid.scrollFactor.set(0, 0);
            }
            if (hudIdx >= 0) insert(hudIdx, vid) else add(vid);
            if (pre == null) vid.load(name);
            vid.fitToScreen();
            if (forMidSong && !loop)
            {
                // Mid-song: el video sigue a la canción; si arranca tarde se adelanta (ver VideoSprite.syncClock).
                var t0:Float = Conductor.songPosition;
                vid.syncClock = function():Float return Conductor.songPosition - t0;
            }
            if (playOnLoad) { if (pre != null) vid.playPrerolled(); else vid.play(); }
        }
        catch (e:Dynamic)
        {
            trace('[PlayState] Error en startVideo("$name"): $e');
            videoCutscene = null;
            inCutscene = false;
        }
    }

    function onVideoNaturalEnd():Void
    {
        // shouldLoop real: reiniciar en vez de cerrar la cutscene.
        if (_videoLoop && videoCutscene != null)
        {
            try { videoCutscene.play(); }
            catch (e:Dynamic) { trace('[PlayState] Error al reiniciar video en loop: $e'); }
            return;
        }
        finishVideoCutscene();
    }

    /** Cierra la cutscene actual (fin natural o skip) y reanuda lo que haya quedado pausado. */
    function finishVideoCutscene():Void
    {
        try
        {
            if (videoCutscene != null)
            {
                remove(videoCutscene);
                videoCutscene.destroy();
                videoCutscene = null;
            }
            inCutscene = false;

            var blockedCountdown = _videoBlockedCountdown;
            var blockedEndSong   = _videoBlockedEndSong;
            _videoBlockedCountdown = false;
            _videoBlockedEndSong   = false;

            // seenCutscene (gap real 6.11, Bob&Bosip script.lua x3): una
            // cutscene real de semana (forMidSong=false, la unica que llega
            // a bloquear countdown/resultados -- ver startVideo) se marca
            // automaticamente como vista al terminar (fin natural o skip),
            // sin requerir que el script llame markCutsceneSeen() a mano.
            // NO se marca para "Play Video" de chart (forMidSong=true, ese
            // camino nunca deja blockedCountdown/blockedEndSong en true).
            // Ronda 178: ya no se marca nada acá (Psych no lo hace); seenCutscene lo pone startCountdown().

            // Ronda 163: Psych startAndEnd() -> startCountdown(): vuelve a llamar onStartCountdown para que el script
            // encadene el diálogo después del video (patrón "playVideo/playDialogue" de la plantilla de Psych).
            if (blockedCountdown)
                startCountdown();
            else if (blockedEndSong)
                finishEndSongFlow();
            else
            {
                AudioManager.resumeMusic();
                AudioManager.resumeVocals();
            }
        }
        catch (e:Dynamic)
        {
            trace('[PlayState] Error al finalizar cutscene de video: $e');
        }
    }

    override public function destroy():Void
    {
        #if HSCRIPT_ALLOWED
        chimera.vslice.VSliceRuntime.stop(); // Ronda 179
        #end
        PerfProfiler.onStateDestroy(SONG != null ? SONG.song : "?");
        if (vcModchart != null) { try { vcModchart.destroy(); } catch (e:Dynamic) {} vcModchart = null; }
        chimera.codename.CnScriptPack.current = null;
        chimera.codename.CnGame.current = null;
        instance = null;
        Note.mkSkin = null; // Ronda 98: no filtrar el layout multikey a editores/menús
        Note.mkAngle = null;
        Note.mkTintCol = -1;
        cancelCountdownTimers();
        cleanupMemory();
        if (videoCutscene != null) { try { videoCutscene.destroy(); } catch (e:Dynamic) {} videoCutscene = null; }
        inCutscene = false;

        if (trailBF != null) trailBF.destroy();
        if (trailDAD != null) trailDAD.destroy();
        if (trailGF != null) trailGF.destroy();
        for (inst in fixRHC) inst.destroy();
        for (v in _prerolledVideos) { try { v.destroy(); } catch (e:Dynamic) {} }
        for (c in _prewarmChars) { try { for (l in c.getLayers()) l.destroy(); c.destroy(); } catch (e:Dynamic) {} }
        _prewarmChars = [];
        _prerolledVideos = new Map();
        fixRHC = new Map();

        AudioManager.stopMusic();
        AudioManager.stopVocals();

        songPercent = 0;
        for (tag in luaSprites.keys()) removeLuaSprite(tag);
        luaSprites = new Map<String, FlxSprite>();
        HScriptManager.resetTextThrottle(); // Ronda 111
        for (t in _luaTextPool) { try { t.destroy(); } catch (e:Dynamic) {} }
        _luaTextPool = [];
        luaSpritesByPrefix = new Map<String, Array<String>>();
        luaSpriteAnimOffsets = new Map<String, Map<String, Array<Float>>>();

        #if HSCRIPT_ALLOWED
        ModScriptManager.unloadSongScript();
        #end
        ClientPrefs.restoreScriptOverrides(); // Ronda 98: después de onDestroy de los scripts

        super.destroy();
    }
}