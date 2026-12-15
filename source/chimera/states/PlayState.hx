// Modificado por m28KING para Chimera Engine. Contiene código derivado de Codename Engine (source/funkin/backend/system/GraphicCacheSprite.hx) (Apache License 2.0); ver THIRD_PARTY_NOTICES.md.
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
import chimera.backend.BackgroundMirror;
import chimera.backend.MirrorStageLayout;
import chimera.backend.ModScriptManager;
import chimera.backend.AudioAnalyzer;
import chimera.backend.AudioManager;
import chimera.backend.MultikeyLayoutData;
import chimera.backend.GameplayCallbacks;
import chimera.objects.Character;
import chimera.objects.Note;
import chimera.objects.NoteLayerGroup;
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
import openfl.filters.ShaderFilter;
import sys.FileSystem;
using StringTools;

class PlayState extends MusicBeatState
{
    public static var instance:PlayState = null;
    public static var SONG:Null<SwagSong> = null;
    /** Nombre de la dificultad elegida ("voiid", "hard"...), para archivos por dificultad (modchart-<dif>.xml). */
    public static var difficultyName:String = "";

    public static var isStoryMode:Bool = false;
    // seenCutscene como Psych 0.7.3: estático de sesión, sin guardar. true en startCountdown(),
    // false en endSong() y al salir al menú.
    public static var seenCutscene:Bool = false;
    // Valor que ven los scripts: el del momento de carga (FunkinLua lo fija una sola vez). Permite el patrón
    // video -> diálogo ("if isStoryMode and not seenCutscene") al volver a llamarse onStartCountdown.
    public var seenCutsceneAtLoad:Bool = PlayState.seenCutscene;
    public static var storyWeek:Int = 0;
    public static var storyPlaylist:Array<String> = [];
    public static var campaignScore:Int = 0;
    public static var campaignMisses:Int = 0;
    // Campos de Psych que los scripts escriben al salir (exitSong de results screens). Sin uso interno.
    public static var editorReturn:Void->Void;
    public static var editorRecorder:chimera.states.editors.ChartingTake;
    /** Sesión Preview Modchart del editor; ciclo de vida propio, independiente de editorRecorder. */
    public static var modchartSession:chimera.states.editors.modchart.ModchartPreviewSession;
    public static function finishEditorTest():Bool
    {
        if (editorReturn == null) return false;
        var back = editorReturn;
        if(editorRecorder!=null) {editorRecorder.finish();editorRecorder=null;}
        if(modchartSession!=null) {modchartSession.finish();modchartSession=null;}
        editorReturn = null;
        AudioManager.stopMusic();
        AudioManager.stopVocals();
        back();
        return true;
    }

    public static var chartingMode:Bool = false;
    public static var changedDifficulty:Bool = false;
    // Modo historia: resultados de cada canción de la week (páginas del ResultsState final) y pantalla de
    // espera antes de cada canción siguiente, sin resultados intermedios.
    public static var campaignResults:Array<ResultsData> = [];
    public static var storyWaitForStart:Bool = false;
    var _waitingStartKey:Bool = false;
    var _startPrompt:FlxText = null;
    public static var storyDifficulty:Int = 1;
    // Nombre del stage actual; se fija en setupStage(). Estático porque los mods lo leen con
    // getPropertyFromClass('PlayState', 'curStage'), que necesita un campo de clase.
    public static var curStage:String = "";
    // isPixelStage de Psych; estático por getPropertyFromClass('states.PlayState', 'isPixelStage').
    // Se fija en setupStage() desde Stage.isPixelStage().
    public static var isPixelStage:Bool = false;
    // Psych 0.7+/1.0: stageUI y prefijo/sufijo de assets de UI, leídos por scripts con getPropertyFromClass.
    // El HUD de Chimera no carga assets de UI: solo se exponen con la lógica de Psych.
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
    // Variación de canción de V-Slice elegida en Freeplay ("" = base, "erect", "pico"...).
    // Es el sufijo de las rutas de Inst/Voices.
    public static var currentSongVariation:String = "";
    public static var botplayMode:Bool = false;
    public static var practiceMode:Bool = false;

    public var camGame:SwagCamera;
    // Proxy invisible "mirror": los eventos mirror* de mods leen y animan x/y/angle/scale con
    // getProperty/setProperty/doTween. Solo guarda datos; el shader de espejo no está implementado.
    public var mirror:FlxObject;
    // "mirrorZoom" es un objeto distinto de "mirror": los mods usan su .x como valor de zoom del efecto.
    public var mirrorZoom:FlxObject;
    public var camHUD:SwagCamera;
    public var camOther:SwagCamera;
    // Cámaras de forks de Psych (no existen en el oficial) que scripts usan sueltas, p. ej. "Split Screen.hx".
    // Inertes y transparentes: solo evitan la excepción al hacer add/remove en FlxG.cameras.
    public var camPopup:SwagCamera;
    public var camPause:SwagCamera;
    // Precarga de gráficos a GPU, portado de Codename Engine (GraphicCacheSprite): la textura se sube
    // una vez al cargar en vez de durante el gameplay.
    public var graphicCache:chimera.backend.GraphicCacheSprite;

    public var dad:Character;
    public var gf:Character;
    public var boyfriend:Character;
    /** Personajes extra por lado (0 bf, 1 dad, 2 gf): strumLines de Codename con varios personajes. */
    public var extraCharacters:Array<Array<Character>> = [[], [], []];
    var _guardCams:Array<FlxCamera> = null;
    var _f9Mode:Int = 0;
    // Psych PlayState.variables: mapa global compartido entre todos los scripts (game.variables[X] en
    // runHaxeCode). Distinto de scriptGlobals, que es por script.
    public var variables:Map<String, Dynamic> = new Map();

    public var gfGroup:FlxSpriteGroup;
    public var dadGroup:FlxSpriteGroup;
    public var boyfriendGroup:FlxSpriteGroup;

    // Psych PlayState.singAnimations (scripts .hx: game.singAnimations[note.noteData]).
    public var singAnimations:Array<String> = ["singLEFT", "singDOWN", "singUP", "singRIGHT"];

    public var notes:FlxTypedGroup<Note>;
    public var unspawnNotes:Array<Note> = [];
    public var grpNoteSplashes:FlxTypedGroup<NoteSplash>;
    var grpFallbackSplashes:FlxTypedGroup<FlxSprite>;
    /** splash -> strum donde se generó (VCModchart le aplica la perspectiva de ese strum). */
    public var splashOwner:haxe.ds.ObjectMap<FlxSprite, StrumNote> = new haxe.ds.ObjectMap();
    public var strumLineNotes:FlxTypedGroup<StrumNote>;
    public var playerStrums:FlxTypedGroup<StrumNote>;
    public var opponentStrums:FlxTypedGroup<StrumNote>;

    public var health:Float = 1;
    public var maxHealth:Float = 2;
    public var keyCount:Int = 4;
    // Columna extra (chart Leather/Voiid con rawData >= 2*keyCount). extraColumns = 1 solo si el strum es del
    // engine: si un script ya agregó uno con noteData == keyCount, el script maneja su input.
    var _extraColumnNeeded:Bool = false;
    public var extraColumns:Int = 0;
    /** Psych PlayState.strumLine: FlxSprite no agregado; los scripts leen game.strumLine.y. */
    public var strumLine:FlxSprite = null;
    /** modchart.xml de Voiid Chronicles (Codename), runtime nativo. */
    public var vcModchart:chimera.codename.VCModchart = null;
    // Psych eventNotes: los scripts lo leen con getPropertyFromGroup('eventNotes', i, 'event'/'value1'/'value2').
    // Se puebla en loadSong()/parseEvents() desde timedEvents, con los nombres de campo de Psych.
    public var eventNotes:Array<{event:String, value1:String, value2:String, strumTime:Float}> = [];
    public var combo:Int = 0;
    public var maxCombo:Int = 0;
    public var songScore:Int = 0;
    public var songMisses:Int = 0;
    public var totalHits:Int = 0;
    // songHits de Psych (variable "hits" de los scripts; addHits/setHits).
    // Separado de totalHits, que entra en el cálculo de precisión de Chimera.
    public var songHits:Int = 0;
    public var totalAccuracyWeight:Float = 0;

    public var stage:Stage;
    public var defaultCamZoom:Float = 1.05;
    public var camFollow:FlxObject;
    // Fondo negro de respaldo (insert(0) en setupStage); se descuenta en psychOrderOffset().
    var _stageBackdrop:FlxSprite = null;
    var _spriteLimitWarned:Map<String, Bool> = new Map();

    /**
     * Offset para que getObjectOrder/setObjectOrder usen índices como Psych: descuenta los objetos internos
     * al principio de members (fondo, graphicCache, camFollow, camFollowPos, grupo stage).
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
    // Con true, moveCameraSection() no reposiciona camFollow. Lo usa el evento "Camera Follow Pos"
    // (con valores vacíos devuelve el control al seguimiento normal).
    public var cameraFollowOverride:Bool = false;

    /** Alias Psych 0.6.x: setProperty('isCameraOnForcedPos', true) congela la camara de seccion (cReal.lua de Stephanie-Foodieti). */
    public var isCameraOnForcedPos(get, set):Bool;
    inline function get_isCameraOnForcedPos():Bool return cameraFollowOverride;
    inline function set_isCameraOnForcedPos(v:Bool):Bool return cameraFollowOverride = v;

    var strumY:Float = 50;
    public var cpuControlled:Bool = false;
    var startedCountdown:Bool = false;
    /** Usados por LoadingState._loadEventScriptLate para reenviar callbacks de ciclo de vida perdidos. */
    public function hasStartedCountdown():Bool return startedCountdown;
    public function hasSongStarted():Bool return countdownStep >= 5;
    public var paused:Bool = false;
    var endingSong:Bool = false;
    public var playbackRate(default, set):Float = 1;
    // Psych PlayState.updateTime: permite a scripts controlar la actualización del tiempo mostrado.
    public var updateTime:Bool = true;
    public var songLength:Float = 0; // público para el global Lua songLength
    var songPercent:Float = 0;

    // videoCutscene != null mientras un video se reproduce a pantalla completa.
    // inCutscene bloquea la pausa mientras dura (como canPause = false de Psych).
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
    // Público, con los colores guardados, para setTimeBarColors(left, right) de Psych
    // (left = parte recorrida, right = parte restante).
    public var timeBar:FlxBar;
    public var timeBarLeftColor:Int = 0xFFFFFFFF;
    public var timeBarRightColor:Int = 0xFF808080;
    public var botplayTxt:FlxText;

    inline function notesOnlyHud():Bool return variables.get("notesOnlyHud") == true;
    inline function scriptedCamera():Bool return variables.get("scriptedCamera") == true;

    function borderMirrorEnabledForPlay():Bool
    {
        if (variables.get("visualModchartMirrorHidden") == true) return false;
        var overrideValue = variables.get("borderMirrorOverride");
        return Std.isOfType(overrideValue, Bool) ? overrideValue == true : ClientPrefs.borderMirrorEnabled;
    }

    function hideNotesOnlyHudWidgets():Void
    {
        if (healthBar != null) healthBar.visible = false;
        if (healthBarBG != null) healthBarBG.visible = false;
        if (healthPercentText != null) healthPercentText.visible = false;
        if (iconP1 != null) iconP1.visible = false;
        if (iconP2 != null) iconP2.visible = false;
        if (scoreTxt != null) scoreTxt.visible = false;
        if (timeBar != null) timeBar.visible = false;
        if (timeTxt != null) timeTxt.visible = false;
        if (botplayTxt != null) botplayTxt.visible = false;
        if (grpNoteSplashes != null) grpNoteSplashes.visible = false;
        if (grpFallbackSplashes != null) grpFallbackSplashes.visible = false;
        if (statTexts != null) for (text in statTexts) if (text != null) text.visible = false;
        if (comboStatText != null) comboStatText.visible = false;
        if (maxComboStatText != null) maxComboStatText.visible = false;
    }

    public var ratingsData:Array<RatingData> = [];
    var countdownStep:Int = 0;
    // introLength de Codename (default 5, Flags.DEFAULT_INTRO_LENGTH). Solo se usa con scripts Codename activos.
    public var introLength:Int = 5;
    var luaSprites:Map<String, FlxSprite> = new Map<String, FlxSprite>();
    // Alias de solo lectura de luaSprites con el nombre de Psych: los mods usan
    // game.modchartSprites.get("tag") desde runHaxeCode.
    public var modchartSprites(get, never):Map<String, FlxSprite>;
    function get_modchartSprites():Map<String, FlxSprite> return luaSprites;
    // Psych: game.modchartTexts.get("tag"). Los textos de Lua viven en luaSprites; mismo mapa.
    public var modchartTexts(get, never):Map<String, FlxSprite>;
    function get_modchartTexts():Map<String, FlxSprite> return luaSprites;
    // Prefijo de tag -> tags creados, del más viejo al más nuevo. Lo usa el límite de addLuaSprite contra
    // mods que crean sprites numerados (echoSlash1, echoSlash2...) sin destruirlos.
    var luaSpritesByPrefix:Map<String, Array<String>> = new Map();
    var _luaSpriteLimitArmed:Bool = false;
    // Offsets por animación de sprites Lua (Psych ModchartSprite.animOffsets).
    public var luaSpriteAnimOffsets:Map<String, Map<String, Array<Float>>> = new Map();

    var notesToRemove:Array<Note> = [];
    var countdownSprites:Array<FlxSprite> = [];
    var countdownTimers:Array<FlxTimer> = [];

    public var targetHealth:Float = 1;
    // Piso de vida para lo que quita el oponente (drenado nativo + scripts en opponentNoteHit).
    // Queda por encima del umbral de checkDeath (0.01): solo un fallo del jugador termina de bajar la vida.
    public static inline var OPP_DRAIN_FLOOR:Float = 0.1;
    // Tolerancia (ms) de las piezas de sustain, compartida por handleHolds y el miss de updateNotes.
    static inline var HOLD_TOLERANCE:Float = 80;
    static inline var SUSTAIN_MISS_CULL_DISTANCE:Float = 350;
    var healthLerp:Float = 4.0;

    var targetZoom:Float = 1.05;
    var _bassZoomApplied:Float = 0;
    var zoomLerp:Float = 0.1;

    var pausedDuringCountdown:Bool = false;
    var countdownStepPaused:Int = 0;

    public var shaderManager:ShaderManager;
    // Shaders scripteados: adaptación de ScriptableShader de Codename Engine.
    public var scriptedShaderManager:chimera.backend.ScriptedShaderManager;
    var _shaderDiagTimer:Float = 0;
    public var modManager:chimera.backend.modchart.ModManager;
    public var currentShaderId:String = "";

    var sectionEvents:Map<Int, Array<{eventName:String, value1:String, value2:String, params:Array<String>}>> = new Map();
    // Eventos en formato "raíz por tiempo" ([[strumTime, [[name,v1,v2],...]], ...], charts V-Slice/Codename).
    // Se disparan por tiempo absoluto en update(), como unspawnNotes; sectionEvents va anclado a la sección.
    var unspawnEvents:Array<{time:Float, events:Array<{eventName:String, value1:String, value2:String, params:Array<String>}>}> = [];
    var nextEventIdx:Int = 0;
    var timedEvents:Array<{time:Float, name:String, value1:String, value2:String, params:Array<String>}> = [];
    var previewTimedEvents:Array<{time:Float, name:String, value1:String, value2:String, params:Array<String>}>;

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
    var backgroundMirror:BackgroundMirror = null;
    var mirrorLayoutMod:String = null;
    var mirrorLayoutStage:String = null;
    var mirrorLayoutSong:String = null;
    var mirrorLayout:Array<Array<String>> = null;
    var mirrorFrameSprites:Array<FlxSprite> = [];
    var mirrorBackdropHidden:Bool = false;
    var mirrorBackdropWasVisible:Bool = false;

    public var camZooming:Bool = true;
    // Psych: camZoomingFrequency (cada cuántos beats) y camZoomingMult (intensidad; 0 = sin bop).
    // Los usan scripts y el evento V-Slice SetCameraBop.
    public var camZoomingFrequency:Float = 4;
    public var camZoomingMult:Float = 1;
    public var camZoomingDecay:Float = 1; // Psych: velocidad del retorno de zoom
    public var gfSpeed:Int = 1;
    // Multiplicador de scroll por evento. "Change Scroll Speed" no escribe ClientPrefs.gameplaySettings:
    // ese valor se guarda en disco y pisaría la preferencia del jugador.
    public var eventScrollMult:Float = 1;
    /**
     * Psych PlayState.songSpeed (velocidad de scroll efectiva); los scripts la leen y escriben por frame.
     * Se mapea sobre eventScrollMult para no tocar la preferencia guardada del jugador.
     */
    public var songSpeed(get, set):Float;
    function set_playbackRate(value:Float):Float
    {
        #if FLX_PITCH
        if (Math.isNaN(value) || !Math.isFinite(value)) value = 1;
        value = FlxMath.bound(value, editorRecorder!=null ? 0.25 : 0.5, 3.0);
        playbackRate = value;
        FlxG.animationTimeScale = value;
        Conductor.safeZoneOffset = (ClientPrefs.safeFrames / 60) * 1000 * value;
        AudioManager.setSongPlaybackRate(value);
        if (videoCutscene != null) videoCutscene.setPlaybackRate(value);
        #else
        playbackRate = 1;
        #end
        return playbackRate;
    }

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
    // Offsets globales que Psych suma a cameraPosition de cada personaje. De instancia, no static: los scripts
    // los leen con getProperty('opponentCameraOffset[0]') sobre PlayState.instance.
    public var boyfriendCameraOffset:Array<Float> = [0.0, 0.0];
    public var opponentCameraOffset:Array<Float> = [0.0, 0.0];
    public var girlfriendCameraOffset:Array<Float> = [0.0, 0.0];
    public var cameraSpeed:Float = 1;
    public var _pendingSongScriptPosts:Array<String> = [];
    // Motor de origen del mod activo: "chimera" (contenido base), "psych", "vslice", "codename".
    // Con cualquier mod, la cámara y los ratings se comportan como Psych.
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
    var psychSplashSkin:String = null;
    var _splashSkinValid:Map<String, Bool> = new Map();

    function _isPsychSplashSkin(skin:String):Bool
    {
        if (skin == null || skin.length == 0) return false;
        if (_splashSkinValid.exists(skin)) return _splashSkinValid.get(skin);
        var ok = false;
        try
        {
            var inImages = (Paths.exists('images/$skin.png') || Paths.exists('images/$skin.astc')) && Paths.exists('images/$skin.xml');
            var inShared = (Paths.exists('shared/images/$skin.png') || Paths.exists('shared/images/$skin.astc')) && Paths.exists('shared/images/$skin.xml');
            if (inImages || inShared)
            {
                var atlas = Paths.getSparrowAtlas(skin);
                if (atlas != null && atlas.frames != null)
                    for (f in atlas.frames)
                        if (f.name != null && (StringTools.startsWith(f.name.toLowerCase(), "note splash") || StringTools.startsWith(f.name.toLowerCase(), "note impact"))) { ok = true; break; }
            }
        }
        catch (e:Dynamic) { trace('[PlayState] splash skin "$skin" inválido: $e'); }
        _splashSkinValid.set(skin, ok);
        return ok;
    }

    /** Popup de créditos nativo (credits.json de la canción); null si la canción no tiene. */
    var songCredits:chimera.ui.SongCredits = null;
    var _creditsTried:Bool = false;

    function initSongCredits():Void
    {
        if (_creditsTried) return;
        _creditsTried = true;
        try { songCredits = chimera.ui.SongCredits.create(this); }
        catch (e:Dynamic) { trace('[PlayState] SongCredits error: $e'); songCredits = null; }
    }

    /** true = no se generan splashes (de nota ni de hold). Solo un script lo fija; un modchart activo no lo cambia. */
    public var splashesSuppressed:Bool = false;
    var _splashOffTraced:Bool = false;

    function splashesOff():Bool
    {
        // Un modchart activo no apaga los splashes: VCModchart los lleva a la posición visual de su strum.
        if (splashesSuppressed && !_splashOffTraced) { _splashOffTraced = true; trace('[PlayState] Splashes desactivadas en esta canción por splashesSuppressed.'); }
        return splashesSuppressed;
    }

    function _spawnPsychSplash(strum:FlxSprite, noteData:Int, skin:String):Bool
    {
        if (grpNoteSplashes == null) return false;
        ensureSplashLayerOrder();
        var splash:NoteSplash = grpNoteSplashes.recycle(NoteSplash, function() return new NoteSplash(0, 0, noteData, skin));
        splash.setup(strum.x, strum.y, noteData, skin);
        if (!splash.animPlayed) { splash.kill(); return false; }
        splash.centerOnStrum(strum);
        if (Std.isOfType(strum, StrumNote))
        {
            splashOwner.set(splash, cast strum);
            followStrum(splash, cast strum);
        }
        return true;
    }

    // Cada splash sigue a su strum durante toda su animación: posición, ángulo, escala, alpha y visibilidad.
    // En el de Psych solo se suman los cambios del strum, así que no se pisa lo que un script haga con el splash
    // ni el offset que usa VCModchart. El genérico de Chimera se anima aquí, relativo al centro del strum.
    var _splashFollow:haxe.ds.ObjectMap<FlxSprite, SplashFollow> = new haxe.ds.ObjectMap();
    var _splashFollowDead:Array<FlxSprite> = [];

    function followStrum(sp:FlxSprite, strum:StrumNote):SplashFollow
    {
        var f = new SplashFollow(strum);
        f.x = strum.x;
        f.y = strum.y;
        f.angle = strum.angle;
        f.sx = strum.scale.x;
        f.sy = strum.scale.y;
        f.alpha = f.alpha0 = strum.alpha;
        f.visible = strum.visible;
        f.splashAlpha = sp.alpha;
        _splashFollow.set(sp, f);
        return f;
    }

    function updateSplashAnchors(elapsed:Float):Void
    {
        _splashFollowDead.resize(0);
        for (sp in _splashFollow.keys())
        {
            var f = _splashFollow.get(sp);
            var strum = f != null ? f.strum : null;
            if (sp == null || strum == null || !sp.exists || !sp.alive || !strum.exists)
            {
                _splashFollowDead.push(sp);
                continue;
            }
            if (f.fallback)
            {
                animateFallbackSplash(sp, f, elapsed);
                continue;
            }
            if (strum.x != f.x || strum.y != f.y)
            {
                sp.x += strum.x - f.x;
                sp.y += strum.y - f.y;
                f.x = strum.x;
                f.y = strum.y;
            }
            if (strum.angle != f.angle)
            {
                sp.angle += strum.angle - f.angle;
                f.angle = strum.angle;
            }
            if (strum.scale.x != 0 && strum.scale.y != 0 && (strum.scale.x != f.sx || strum.scale.y != f.sy))
            {
                if (f.sx != 0 && f.sy != 0) sp.scale.set(sp.scale.x * strum.scale.x / f.sx, sp.scale.y * strum.scale.y / f.sy);
                f.sx = strum.scale.x;
                f.sy = strum.scale.y;
            }
            if (strum.alpha != f.alpha)
            {
                sp.alpha = f.splashAlpha * strum.alpha / (f.alpha0 > 0.001 ? f.alpha0 : 1);
                f.alpha = strum.alpha;
            }
            if (strum.visible != f.visible)
            {
                sp.visible = strum.visible;
                f.visible = strum.visible;
            }
        }
        for (sp in _splashFollowDead) _splashFollow.remove(sp);
    }

    // Splash genérico: crece en 0.15 s, salta en 0.12 s y cae el doble mientras se desvanece en 0.28 s,
    // relativo al centro, ángulo, escala y alpha actuales del strum.
    function animateFallbackSplash(sp:FlxSprite, f:SplashFollow, elapsed:Float):Void
    {
        var strum = f.strum;
        f.t += elapsed;
        if (f.t >= 0.40)
        {
            _splashFollowDead.push(sp);
            returnSplashSprite(sp);
            return;
        }
        var k:Float = (f.sx != 0 && strum.scale.x != 0) ? strum.scale.x / f.sx : 1;
        var grow:Float = f.t < 0.15 ? 0.5 + 0.5 * FlxEase.quadOut(f.t / 0.15) : 1;
        var fall:Float = f.t < 0.12 ? 0 : FlxEase.quadIn((f.t - 0.12) / 0.28);
        var lift:Float = f.t < 0.12 ? -f.jump * FlxEase.quadOut(f.t / 0.12) : -f.jump + 2 * f.jump * fall;
        sp.scale.set(f.baseSX * grow * k, f.baseSY * grow * k);
        sp.angle = f.startAngle + (strum.angle - f.angle) + 15 * fall;
        sp.x = strumCenterX(strum) - sp.width / 2;
        sp.y = strumCenterY(strum) - sp.height / 2 + lift * k;
        sp.alpha = (1 - fall) * strum.alpha / (f.alpha0 > 0.001 ? f.alpha0 : 1);
        sp.visible = strum.visible;
    }


    public var trailBF:CharacterTrail;
    public var trailDAD:CharacterTrail;
    public var trailGF:CharacterTrail;
    // Trails alternativos creados bajo demanda por trailInit/trailTick/trailRebuild; independientes de CharacterTrail.
    public var fixRHC:Map<String, chimera.scripts.FixRHC> = new Map();

    var bassSampleCounter:Int = 0;
    var bassZoomOffset:Float = 0;
    var bassZoomActive:Bool = false;
    var bassZoomTween:FlxTween = null;
    var lastBassZoomTime:Float = 0;

    public static function applyShaderToCamera(cam:FlxCamera):Void
    {
        if (instance != null && instance.currentShaderId != null && instance.currentShaderId.length > 0)
        {
            // clearOthers=false: agrega el shader nativo sin quitar los filtros que el mod puso en la cámara.
            ShaderManager.instance.applyShaderToCamera(instance.currentShaderId, cam, false);
        }
    }

    function getSplashSprite():FlxSprite
    {
        ensureSplashLayerOrder();
        for (i in 0...splashPool.length)
        {
            if (!splashPool[i].exists)
            {
                var s = splashPool.splice(i, 1)[0];
                s.revive();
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
        if (grpFallbackSplashes != null) grpFallbackSplashes.add(s); else add(s);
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

    static function getNote(strumTime:Float, noteData:Int, isSustain:Bool, ?prevNote:Note, ?segmentIndex:Int = 0, ?totalSegments:Int = 1, ?segmentLength:Float = 0):Note
    {
        var pool = isSustain ? sustainPool : notePool;
        for (i in 0...pool.length)
        {
            if (!pool[i].exists)
            {
                var note = pool.splice(i, 1)[0];
                note.resetNote(strumTime, noteData, isSustain, prevNote, segmentIndex, totalSegments, segmentLength);
                return note;
            }
        }
        return new Note(strumTime, noteData, isSustain, prevNote, segmentIndex, totalSegments, segmentLength);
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
        // Psych: Conductor es estático; sin reiniciarlo, update procesa notas y eventos hasta el tiempo final
        // de la canción anterior de la week.
        Conductor.songPosition = -Conductor.crochet * 5;
        cpuControlled = botplayMode;
        targetHealth = health;
        keyCount = (SONG.mania != null && SONG.mania > 0) ? SONG.mania : 4;
        if (ClientPrefs.forceMania4K) keyCount = 4;
        Note.extraColumnFrom = 99; // 99 = desactivado; se activa al parsear un chart Leather/Voiid.
        Note.mkSkin = MultikeyLayoutData.visualSkins(keyCount);
        Note.mkAngle = MultikeyLayoutData.visualAnglesFor(keyCount);
        Note.mkTintCol = MultikeyLayoutData.tintColumn(keyCount);
        _mkScale = -1;
    }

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
        FlxG.stage.addEventListener(openfl.events.KeyboardEvent.KEY_DOWN, rememberKey);
        FlxG.stage.addEventListener(openfl.events.KeyboardEvent.KEY_UP, forgetKey);
        FlxG.stage.addEventListener(openfl.events.Event.DEACTIVATE, clearKeyboard);
        try { chimera.backend.EffectReport.beginSong(SONG != null ? SONG.song : null); chimera.backend.EffectGuard.reset(); } catch (e:Dynamic) {}
        chimera.backend.CoreLayer.remove();
        chimera.backend.LegacyShaderEffects.reset();
        chimera.scripts.LuaVideoApi.reset();
        Note.mkSkin = MultikeyLayoutData.visualSkins(keyCount); // Se repite: el destroy del PlayState anterior puede haberlo limpiado.
        Note.mkAngle = MultikeyLayoutData.visualAnglesFor(keyCount);
        Note.mkTintCol = MultikeyLayoutData.tintColumn(keyCount);
        // Psych: el gameplay sigue actualizándose y dibujándose bajo un substate (FlxState arranca con
        // persistentUpdate = false). Pausa y Game Over lo ponen en false antes de abrirse.
        persistentUpdate = true;
        persistentDraw = true;
        FlxG.fixedTimestep = false;
        FlxG.autoPause = false;

        practiceMode = ClientPrefs.practiceModeSaved;
        cpuControlled = ClientPrefs.botplaySaved;

        if (ClientPrefs.framerate > 0)
        {
            ClientPrefs.applyFramerate();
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

            AudioManager.stopMusic();
            AudioManager.stopVocals();
            AudioManager.stopPreview();
            FlxTween.globalManager.clear();

            instance = this;
            playbackRate = ClientPrefs.getGameplaySetting("songspeed", 1.0);

            Paths.setCurrentLevel(SONG.song.toLowerCase());

            initRatings();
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

            // Psych: los grupos de personajes se agregan antes del onCreate del stage, así addLuaSprite(tag, front)
            // y setObjectOrder usan los mismos índices.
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

            if (chimera.codename.CnScriptPack.current != null && chimera.codename.CnGame.current != null)
            {
                chimera.codename.CnGame.current.ps = this;
                chimera.codename.CnGame.current.sync();
                HScriptManager.instance.attachCodenamePack(chimera.codename.CnScriptPack.current, this);
                try { chimera.codename.CnScriptPack.current.loadCharacterScripts([dad, boyfriend, gf]); }
                catch (e:Dynamic) { trace('[PlayState] scripts de personajes Codename: $e'); }
            }

            // onCreate diferido de los scripts de canción: va después de spawnCharacters() para que boyfriend/dad/gf existan.
            #if HSCRIPT_ALLOWED
            #if debug trace('[PlayState DIAG] Flush de onCreate/onCreatePost de canción/stage — ${chimera.states.LoadingState.pendingSongScriptOnCreates.length} script(s) pendiente(s): ${chimera.states.LoadingState.pendingSongScriptOnCreates.join(", ")} — boyfriend real existe: ${boyfriend != null}, boyfriend.x real: ${boyfriend != null ? Std.string(boyfriend.x) : "N/A"}'); #end
            for (id in chimera.states.LoadingState.pendingSongScriptOnCreates)
            {
                // El script del stage ya recibió onCreate en stage.startScript(); repetirlo recrea sus sprites encima
                // de los que agregaron los scripts de canción.
                if (stage != null && stage.scriptId != null && id == stage.scriptId) continue;
                try { HScriptManager.instance.call(id, "onCreate", HScriptManager.EMPTY_ARGS); #if debug trace('[PlayState DIAG] onCreate real OK para "$id"'); #end }
                catch (e:Dynamic) { trace('[PlayState] Error real en onCreate diferido de script de canción "$id": $e'); }
            }
            // onCreatePost se llama al final de create(), como Psych: aquí todavía no existen notas, strums ni HUD.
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
            // GC completo tras armar el chart (basura del parseo JSON) para que no ocurra al inicio de la canción.
            #if cpp
            cpp.vm.Gc.run(true);
            if (!ClientPrefs.lowQuality) try cpp.vm.Gc.setMinimumFreeSpace(320 * 1024 * 1024) catch (e:Dynamic) {}
            #end
            spawnStrums();
            #if HSCRIPT_ALLOWED
            if (chimera.codename.CnScriptPack.current != null)
                try { chimera.codename.CnScriptPack.current.generateStrums(); }
                catch (e:Dynamic) { trace('[PlayState] Codename generación de strums: $e'); }
            #end
            setupHUD();

            shaderManager = ShaderManager.instance;
            scriptedShaderManager = new chimera.backend.ScriptedShaderManager();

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

            var loaded = shaderManager.loadBuiltin(chimera.backend.CoreFilter.ID, chimera.backend.CoreFilter.source());
            if (loaded != null)
            {
                // Core-CAM: un solo filtro sobre FlxG.game; currentShaderId queda vacío para que nada lo reaplique por cámara.
                currentShaderId = "";
                chimera.backend.CoreLayer.install(loaded);
            }
            else
            {
                trace('[PlayState] Filtro base no cargado, continuando sin él.');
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

            splashGraphic = null;
            psychSplashSkin = null;
            _splashSkinValid = new Map();
            if (SONG.splashSkin != null && _isPsychSplashSkin(SONG.splashSkin)) psychSplashSkin = SONG.splashSkin;
            // Sin splashSkin en el chart, Psych usa "noteSplashes" (0.6) o "noteSplashes/noteSplashes" (0.7+).
            // Solo se toma si está en la carpeta del mod activo, no en los assets del engine.
            #if sys
            if (psychSplashSkin == null)
            {
                var am:String = chimera.backend.ModContext.activeModDir;
                if (am != null && am.length > 0)
                    for (cand in ["noteSplashes", "noteSplashes/noteSplashes"])
                        if (sys.FileSystem.exists(Paths.mods('$am/images/$cand.png')) && _isPsychSplashSkin(cand)) { psychSplashSkin = cand; break; }
            }
            #end
            // Paths.image() nunca devuelve null (cae a un placeholder magenta): se comprueba antes con Paths.exists().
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
                grpFallbackSplashes.add(s);
                splashPool.push(s);
            }
            organizeHudLayers();

            trailBF = new CharacterTrail(boyfriend);
            trailDAD = new CharacterTrail(dad);
            trailGF = new CharacterTrail(gf);
            var characterTrailEnabled:Bool = ClientPrefs.getGameplaySetting("characterTrail", true);
            trailBF.setEnabled(characterTrailEnabled);
            trailDAD.setEnabled(characterTrailEnabled);
            trailGF.setEnabled(characterTrailEnabled);

            #if HSCRIPT_ALLOWED
            // Scripts V-Slice (.hxc): buildStage, onSongLoaded y onCreate van antes del countdown
            // (V-Slice: CREATE -> COUNTDOWN_START; crean sus sprites en onCountdownStart).
            chimera.vslice.VSliceRuntime.start(this);
            #end
            var dialoguePath = isStoryMode ? chimera.cutscenes.DialogueBox.resolveSongDialogue("dialogue", SONG.song) : null;
            // Psych no abre dialogue.json solo: lo abren los scripts con startDialogue(). El automático solo se abre
            // si ningún script lo llama, para no mostrarlo dos veces.
            var autoDialogue = dialoguePath != null
                #if HSCRIPT_ALLOWED && !HScriptManager.instance.anyScriptSourceContains("startDialogue") #end;
            var hasCutscene = autoDialogue
                #if HSCRIPT_ALLOWED || HScriptManager.instance.anyScriptSourceContains("startVideo")
                || HScriptManager.instance.anyScriptSourceContains("startDialogue") #end;
            #if HSCRIPT_ALLOWED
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
            applyBorderMirrorToBackground();
            // Psych: onCreatePost de todos los scripts va antes de startCountdown(). Con skipCountdown el onSongStart se
            // dispara dentro de startCountdown y los sprites creados en onCreatePost todavía no existían (rejected VIP: 'black').
            waitForStartThen(function() {
                if (autoDialogue) startDialogue(chimera.cutscenes.DialogueBox.loadDialogueFile(dialoguePath));
                else startCountdown();
            }, hasCutscene);
            _luaSpriteLimitArmed = true;
            try { prerollScriptVideos(); } catch (e:Dynamic) { trace('[PlayState] prerollScriptVideos: $e'); }
            try { prewarmChangeCharacters(); } catch (e:Dynamic) { trace('[PlayState] prewarmChangeCharacters: $e'); }
            if (chimera.codename.CnScriptPack.current != null) { chimera.codename.CnScriptPack.current.postCreated = true; chimera.codename.CnGame.current.sync(); }
            try { spawnExtraColumn(); }
            catch (e:Dynamic) { trace('[PlayState] spawnExtraColumn error: $e'); }
            // Con sesión Preview Modchart, la sesión crea el runtime en memoria (evita cargar shaders dos veces).
            if (modchartSession == null)
            {
                try { vcModchart = chimera.codename.VCModchart.tryCreate(this, difficultyName); }
                catch (e:Dynamic) { trace('[PlayState] VCModchart error: $e'); }
            }
            try { chimera.backend.Paths.clearUnusedMemory(); }
            catch (e:Dynamic) { trace('[PlayState] clearUnusedMemory error: $e'); }
            try { precacheSongAudio(); } catch (e:Dynamic) { trace('[PlayState] precacheSongAudio: $e'); }
            try { precachePopupImages(); } catch (e:Dynamic) { trace('[PlayState] precachePopupImages: $e'); }
            try { warmupTextures(); } catch (e:Dynamic) {}
            super.create();
            if(editorRecorder!=null) editorRecorder.attach(this);
            if(modchartSession!=null) { try { modchartSession.attach(this); } catch(e:Dynamic) { trace('[PlayState] modchartSession.attach error: $e'); } }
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

        mirror = new FlxObject(0, 0, 1, 1);
        mirror.angle = 0;
        mirrorZoom = new FlxObject(1, 0, 1, 1); // x se usa como zoom; 1 = sin efecto.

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

    var _stageCache:Map<String, Stage> = new Map();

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

    public function changeStage(name:String):Void
    {
        if (name == null || name.length == 0 || name == curStage) return;
        clearBorderMirrorFromBackground();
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
        if (ns.isVSliceOrigin()) for (c in [gf, dad, boyfriend]) applyVSliceOrigin(c);
        if (gf != null && !(dad != null && dad.isGirlfriendSlot)) { gf.visible = !ns.hideGf; for (l in gf.getLayers()) l.visible = gf.visible; }
        if (vcModchart != null) try vcModchart.onStageChanged() catch (e:Dynamic) {}
        if (chimera.codename.CnGame.current != null && chimera.codename.CnScriptPack.current != null)
        {
            try { chimera.codename.CnScriptPack.current.call("onStageChanged", [name]); }
            catch (e:Dynamic) { trace('[PlayState] Error en onStageChanged: $e'); }
        }
        applyBorderMirrorToBackground();
        trace('[PlayState] Change Stage -> "$name"');
    }

    function isMirrorFrameSprite(sprite:FlxSprite):Bool
    {
        if (sprite == null || !sprite.exists || !sprite.visible || sprite.alpha <= 0 || sprite == _stageBackdrop
            || sprite.frame == null || sprite.graphic == null || sprite.graphic.isDestroyed || sprite.graphic == Paths.getDefaultGraphic()
            || sprite.frameWidth <= 16 || sprite.frameHeight <= 16 || !sprite.cameras.contains(camGame)) return false;
        return members.indexOf(sprite) >= 0 || (stage != null && stage.visible && stage.alpha > 0 && stage.members.indexOf(sprite) >= 0);
    }

    function applyBorderMirrorToBackground():Void
    {
        if (!borderMirrorEnabledForPlay() || ClientPrefs.lowQuality || stage == null)
        {
            clearBorderMirrorFromBackground();
            return;
        }
        var mod = chimera.backend.Mods.currentModDirectory;
        var mirrorSong = SONG != null ? SONG.song : null;
        if (mirrorLayoutMod != mod || mirrorLayoutStage != curStage || mirrorLayoutSong != mirrorSong)
        {
            mirrorLayoutMod = mod;
            mirrorLayoutStage = curStage;
            mirrorLayoutSong = mirrorSong;
            mirrorLayout = MirrorStageLayout.get(mod, curStage, mirrorSong);
        }
        if (mirrorLayout != null)
        {
            mirrorFrameSprites.resize(0);
            // No reutilizar fondos de una fase anterior cuando ya no existe su ancla.
            var phaseIndex = mirrorLayout.length;
            while (phaseIndex > 0)
            {
                var tags = mirrorLayout[--phaseIndex];
                if (tags.length == 0) continue;
                var anchor = getLuaSprite(tags[0]);
                if (anchor == null) anchor = stage.stageSprites.get(tags[0]);
                if (!isMirrorFrameSprite(anchor)) continue;
                for (tag in tags)
                {
                    var sprite = getLuaSprite(tag);
                    if (sprite == null) sprite = stage.stageSprites.get(tag);
                    if (isMirrorFrameSprite(sprite)) mirrorFrameSprites.push(sprite);
                }
                break;
            }
            if (mirrorFrameSprites.length == 0) { clearBorderMirrorFromBackground(); return; }
            var target = mirrorFrameSprites[0];
            if (backgroundMirror == null)
            {
                backgroundMirror = new BackgroundMirror(target, camGame);
                trace('[PlayState] Espejo de escena con perfil: $curStage.');
            }
            // Una fase nueva conserva la textura si su resolución sigue siendo suficiente.
            backgroundMirror.source = target;
            backgroundMirror.joinOverlapPixels = curStage != null && curStage.toLowerCase() == "clubssr" ? 1.5 : 0;
            hideMirrorBackdrop();
            backgroundMirror.prepare(null, _stageBackdrop, mirrorFrameSprites);
            return;
        }
        var target = stage.getLargestBackgroundImage();
        if (!isMirrorFrameSprite(target) || (target.scrollFactor.x == 0 && target.scrollFactor.y == 0)
            || (target.blend != null && target.blend != openfl.display.BlendMode.NORMAL)) target = null;
        var containerIndex = members.indexOf(stage);
        var bestArea:Float = target != null ? Math.abs(target.frameWidth * target.scale.x * target.frameHeight * target.scale.y) : 0;
        var firstCharacter = members.length;
        for (group in [gfGroup, dadGroup, boyfriendGroup])
        {
            var index = members.indexOf(group);
            if (index >= 0 && index < firstCharacter) firstCharacter = index;
        }
        // Psych agrega los fondos de scripts directamente al estado, antes de los personajes.
        for (i in 0...firstCharacter)
        {
            var basic = members[i];
            if (!Std.isOfType(basic, FlxSprite) || Std.isOfType(basic, FlxSpriteGroup)
                || Std.isOfType(basic, Character) || Std.isOfType(basic, FlxText) || Std.isOfType(basic, VideoSprite)) continue;
            var sprite:FlxSprite = cast basic;
            if (!isMirrorFrameSprite(sprite) || (sprite.scrollFactor.x == 0 && sprite.scrollFactor.y == 0)
                || (sprite.blend != null && sprite.blend != openfl.display.BlendMode.NORMAL)) continue;
            var area = Math.abs(sprite.frameWidth * sprite.scale.x * sprite.frameHeight * sprite.scale.y);
            if (area > bestArea) { target = sprite; bestArea = area; containerIndex = i; }
        }
        if (target == null || containerIndex < 0) { clearBorderMirrorFromBackground(); return; }
        if (backgroundMirror == null || backgroundMirror.source != target)
        {
            clearBorderMirrorFromBackground();
            backgroundMirror = new BackgroundMirror(target, camGame);
            trace('[PlayState] Espejo de escena: marco ${target.frameWidth}x${target.frameHeight}, scale ${target.scale.x}, ${target.scale.y}, posición ${target.x}, ${target.y}.');
        }
        hideMirrorBackdrop();
        backgroundMirror.prepare(members, _stageBackdrop);
    }

    function hideMirrorBackdrop():Void
    {
        if (_stageBackdrop == null || mirrorBackdropHidden) return;
        mirrorBackdropWasVisible = _stageBackdrop.visible;
        mirrorBackdropHidden = true;
        _stageBackdrop.visible = false;
    }

    function clearBorderMirrorFromBackground():Void
    {
        mirrorFrameSprites.resize(0);
        if (mirrorBackdropHidden)
        {
            if (_stageBackdrop != null && _stageBackdrop.exists) _stageBackdrop.visible = mirrorBackdropWasVisible;
            mirrorBackdropHidden = false;
        }
        if (backgroundMirror == null) return;
        backgroundMirror.destroy();
        backgroundMirror = null;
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

        // Psych startCharacterPos(dad, true): un oponente cuyo nombre empieza con "gf" va a la posición de GF
        // con scroll 0.95 y la GF del slot se oculta.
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

        // Stage V-Slice: la posición del stage es el pie-centro del personaje.
        if (stage != null && stage.isVSliceOrigin())
            for (c in [gf, dad, boyfriend]) applyVSliceOrigin(c);

        moveCameraSection(0);
        camFollowPos.setPosition(camFollow.x, camFollow.y);
        camGame.snapToTarget();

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

        if (stage != null && stage.foregroundSprites != null)
            for (fs in stage.foregroundSprites) { fs.cameras = [camGame]; add(fs); }

        trace('[PlayState] spawnCharacters() fin v2 — camGame.zoom=${camGame.zoom} scroll=(${camGame.scroll.x},${camGame.scroll.y}) gfGroup.cameras=${gfGroup.cameras} FlxG.cameras.list.length=${FlxG.cameras.list.length}');
    }

    function generateSong(rebuildNotesOnly:Bool = false):Void
    {
        // SONG.arrowSkin (Psych) se aplica antes de crear las notas. Sin él se vuelve al skin por defecto
        // para no arrastrar el de la canción anterior.
        if (SONG.arrowSkin != null && SONG.arrowSkin.length > 0)
            Note.noteSkin = SONG.arrowSkin;
        else
            Note.noteSkin = "NOTE_assets";
        Note.holdSkin = null;
        var vsKindSkins:Dynamic = Reflect.field(SONG, "vsliceKindSkins");

        if (!rebuildNotesOnly)
        {
            notes = new NoteLayerGroup();
            notes.cameras = [camHUD];
            add(notes);

            grpNoteSplashes = new FlxTypedGroup<NoteSplash>();
            grpNoteSplashes.cameras = [camHUD];
            add(grpNoteSplashes);

            grpFallbackSplashes = new FlxTypedGroup<FlxSprite>();
            grpFallbackSplashes.cameras = [camHUD];
            add(grpFallbackSplashes);

            sectionEvents = new Map();
            unspawnEvents = [];
            nextEventIdx = 0;
            chimera.backend.SyncGuard.reset();
            #if HSCRIPT_ALLOWED HScriptManager.resetWarnOnce(); #end
        }
        unspawnNotes = [];

        // Eventos raíz por tiempo (V-Slice/Codename): se disparan por tiempo absoluto en update(), no por sección.
        if (!rebuildNotesOnly && SONG.events != null)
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
            if (!rebuildNotesOnly && rawEvents != null && rawEvents.length > 0)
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
            // Chart Leather/Voiid (keyCount + playerKeyCount): rawData >= 2*keyCount es una columna extra del jugador.
            var leatherExtra:Bool = !sharedFmt && keyCount == 4 && Reflect.hasField(SONG, "playerKeyCount");
            if (leatherExtra) Note.extraColumnFrom = keyCount;

            for (songNote in section.sectionNotes)
            {
                var mustHit:Bool  = section.mustHitSection;
                var rawData:Int   = Std.int(songNote[1]);
                var noteData:Int;

                if (sharedFmt)
                {
                    // Formato de columnas compartidas (p. ej. BoxingNote): rawData es la columna; mustHit lo decide la sección.
                    noteData = rawData % keyCount;
                }
                else
                {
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
                // Psych gfSection: las notas 0..keyCount-1 de la sección las canta GF.
                // Se asigna siempre (true/false) porque las notas vienen de un pool.
                note.gfNote        = (section.gfSection == true && !sharedFmt && rawData < keyCount);
                // Psych: isAlt = section.altAnim && !gottaHitNote; se resuelve por nota, no al momento del hit.
                note.animSuffix    = (section.altAnim == true && !mustHit) ? "-alt" : "";
                if (this.keyCount != 4)
                {
                    var mkScale = chimera.objects.StrumNote.realScale * getMkScale();
                    note.scale.set(mkScale, mkScale);
                    note.updateHitbox();
                    note.centerOffsets();
                    note.centerOrigin();
                }
                if (noteType != null && noteType.length > 0 && noteType != "Normal")
                {
                    chimera.states.LoadingState.loadNoteTypeScriptOnDemand(noteType);
                    note.applyNoteType();
                    note.loadNoteScript();
                }
                if (vsKindSkins != null && noteType != null && Reflect.hasField(vsKindSkins, noteType))
                    note.texture = Std.string(Reflect.field(vsKindSkins, noteType));
                unspawnNotes.push(note);

                if (sustain > 0)
                {
                    var startStep = Conductor.getStepFromTime(strumTime);
                    var endTime = strumTime + sustain;
                    var endStep = Conductor.getStepFromTime(endTime);
                    var steps = Std.int(Math.max(1, Math.ceil(endStep - startStep - 0.000001)));
                    var segmentStart = strumTime;
                    for (i in 0...steps)
                    {
                        var segmentEnd = i == steps - 1 ? endTime : Math.min(endTime, Conductor.getTimeFromStep(startStep + i + 1));
                        var segmentLength = Math.max(0.001, segmentEnd - segmentStart);
                        var sus = getNote(segmentStart, noteData, true, note, i, steps, segmentLength);
                        segmentStart = segmentEnd;
                        sus.mustPress = mustHit;
                        sus.player    = mustHit ? 0 : 1;
                        sus.gfNote     = note.gfNote;
                        sus.animSuffix = note.animSuffix;
                        // Psych: el sustain hereda noteType y flags (Alt Animation, No Animation, Hurt...);
                        // new Note() no los copia, solo resetNote.
                        if (note.noteType != null && note.noteType != "Normal" && note.noteType.length > 0)
                        {
                            sus.noteType        = note.noteType;
                            sus.noAnimation     = note.noAnimation;
                            sus.noMissAnimation = note.noMissAnimation;
                            sus.hitCausesMiss   = note.hitCausesMiss;
                            sus.ignoreNote      = note.ignoreNote;
                            sus.missHealth      = note.missHealth;
                            sus.hitHealth       = note.hitHealth;
                            sus.lowPriority     = note.lowPriority;
                            sus.avoid           = note.avoid;
                            sus.noteSplashDisabled = note.noteSplashDisabled;
                            sus.noteSplashTexture = note.noteSplashTexture;
                            sus.noteSplashHue   = note.noteSplashHue;
                            sus.noteSplashSat   = note.noteSplashSat;
                            sus.noteSplashBrt   = note.noteSplashBrt;
                            if (note.scriptId != null) sus.loadNoteScript();
                        }
                        if (note.texture != null && note.texture.length > 0) sus.texture = note.texture;
                        sus.color = note.color;
                        sus.gapFix = note.gapFix;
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

        unspawnNotes.sort(function(a:Note, b:Note):Int {
            if (a.strumTime < b.strumTime) return -1;
            if (a.strumTime > b.strumTime) return 1;
            if (a.isSustainNote != b.isSustainNote) return a.isSustainNote ? -1 : 1;
            return 0;
        });
        if (rebuildNotesOnly) return;

        // onCreate diferido de los note types: se llama con unspawnNotes completo y ordenado,
        // para los scripts que recorren todo el chart en onCreate.
        #if HSCRIPT_ALLOWED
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

        timedEvents = [];
        eventNotes = [];
        #if HSCRIPT_ALLOWED
        var pd = chimera.states.LoadingState.preloadedData;
        if (pd != null && pd.events != null)
        {
            // Los eventos con tiempo (section == -1) se disparan también en t <= 0, como Psych; los de sectionEvents, por sección.
            // eventEarlyTrigger/onEventPushed solo se llaman si algún script los define (evita N x M llamadas vacías).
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
                    // Mismos nombres de campo que Psych, para los scripts que iteran eventNotes.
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
    /** Psych eventEarlyTrigger: ms que el evento se adelanta (0 = sin cambio). */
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

        var keyCount:Int = this.keyCount;

        // Layout por keyCount portado de funkin.json (mod multikey): desde 5K se reducen la escala del sprite
        // y el spacing; en 4K queda scale=1 y spacingMult=1.
        var layout = MultikeyLayoutData.get(keyCount);
        var noteScale:Float = layout.scale;

        // El spacing escala junto con StrumNote.realScale; 0.70 es la escala de referencia del spacing base.
        var baseSpacing:Float = 100.0 * (chimera.objects.StrumNote.realScale / 0.70);
        var spacing:Float = baseSpacing * layout.spacingMult;

        if (keyCount == 4 && !ClientPrefs.middlescroll)
        {
            // Psych StrumNote.playerPosition(): x = swagWidth * noteData + 50 + (FlxG.width / 2) * player.
            // swagWidth sale de realScale (no los 112 de Psych) para no solapar columnas; middlescroll usa layout propio.
            var psychSwagWidth:Float = 165 * chimera.objects.StrumNote.realScale;

            for (i in 0...keyCount)
            {
                var oppX:Float = (psychSwagWidth * i) + 50;
                // Mirror: invierte solo el orden visual de las columnas del jugador; no toca noteData ni el input.
                var mirrorIdx = ClientPrefs.mirrorMode ? (keyCount - 1 - i) : i;
                var plrX:Float = (psychSwagWidth * mirrorIdx) + 50 + (FlxG.width / 2) + 75;

                var opp = new StrumNote(oppX, strumY, i, 1);
                opp.cameras = [camHUD];
                opponentStrums.add(opp);

                var plr = new StrumNote(plrX, strumY, i, 0);
                plr.cameras = [camHUD];
                playerStrums.add(plr);
            }
            // Orden Psych/Leather en strumLineNotes: 0..k-1 oponente, k..2k-1 jugador.
            for (s in opponentStrums) strumLineNotes.add(s);
            for (s in playerStrums) strumLineNotes.add(s);

            if (!ClientPrefs.opponentStrums)
                for (strum in opponentStrums) strum.visible = false;
            return;
        }

        if (keyCount != 4)
        {
            spawnMultikeyStrums(strumY);
            return;
        }
        var marginBetween:Float = (keyCount > 6) ? 120 : 250;
        var totalWidth:Float = spacing * (keyCount - 1);
        var startX:Float = (FlxG.width - (totalWidth * 2 + marginBetween)) / 2;
        // 55 px está calibrado para realScale 0.70; se escala en la misma proporción.
        var leftOffset:Float = 55 * (chimera.objects.StrumNote.realScale / 0.70);
        // (FlxG.width - totalWidth) / 2 centra el origen de cada sprite; se resta medio ancho de strum para centrar el centro visual.
        var strumVisualWidth:Float = StrumNote.swagWidth * chimera.objects.StrumNote.realScale;
        // -107 px: corrección medida del bloque completo; no cambia el espaciado entre columnas.
        var middleOffset:Float = -strumVisualWidth / 2 - 107;

        // 4K en middlescroll usa el paso de Psych (165 * realScale): el spacing del layout es menor que el ancho visual
        // del strum y las flechas se superponen.
        var middlescrollSpacing:Float = (keyCount == 4) ? (165 * chimera.objects.StrumNote.realScale) : spacing;
        var middlescrollTotalWidth:Float = middlescrollSpacing * (keyCount - 1);

        for (i in 0...keyCount)
        {
            // Psych middlescroll conserva las notas rivales en las columnas exteriores y atenúa sus receptores.
            var oppX:Float = ClientPrefs.middlescroll
                ? -278 + 50 + (middlescrollSpacing * i) + 310 + (i > 1 ? FlxG.width / 2 + 25 : 0)
                : startX + (spacing * i) - leftOffset;
            var plrX:Float = ClientPrefs.middlescroll
                ? (FlxG.width - middlescrollTotalWidth) / 2 + (middlescrollSpacing * i) + middleOffset + 65
                : startX + totalWidth + marginBetween + (spacing * i) - leftOffset;

            var opp = new StrumNote(oppX, strumY, i, 1);
            opp.cameras = [camHUD];
            if (ClientPrefs.middlescroll && ClientPrefs.opponentStrums) opp.alpha = 0.35;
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
     * Strums multikey: paso de columna 165 * realScale * mk, strum y nota a realScale * mk, y posición por centro visual
     * (x + baseFrameWidth / 2), que es el que usa updateNotes.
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
            st.playAnim("static", true); // fija el offset al ancla para que no salte en el primer press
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

    public function regenerateCodenameStrums(side:Int, requested:Int):Void
    {
        if (playerStrums == null || opponentStrums == null || strumLineNotes == null) return;
        var player = side == 0;
        var group = player ? playerStrums : opponentStrums;
        var count = Std.int(FlxMath.bound(requested, 1, 18));
        var startX = (group.members.length > 0 && group.members[0] != null) ? group.members[0].x : (player ? FlxG.width * 0.5 + 75 : 50);
        var y = (group.members.length > 0 && group.members[0] != null) ? group.members[0].y : strumY;
        var scale = (group.members.length > 0 && group.members[0] != null) ? group.members[0].scale.x : chimera.objects.StrumNote.realScale;
        var old = group.members.copy();
        for (strum in old)
        {
            if (strum == null) continue;
            strumLineNotes.remove(strum, true);
            FlxTween.cancelTweensOf(strum);
            strum.kill();
            strum.destroy();
        }
        group.clear();
        var spacing = 165 * scale;
        for (i in 0...count)
        {
            var strum = new StrumNote(startX + spacing * i, y, i, player ? 0 : 1);
            strum.cameras = [camHUD];
            if (strum.scale.x != scale) { strum.scale.set(scale, scale); strum.updateHitbox(); }
            group.add(strum);
            strumLineNotes.add(strum);
        }
        if (!player && !ClientPrefs.opponentStrums)
            for (strum in group.members) if (strum != null) strum.visible = false;
    }

    /** Strum de la columna extra (skin UP) a la derecha del jugador, si ningún script creó uno. */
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
        // Con mods, geometría de Psych (x = STRUM_X + FlxG.width / 2 - 248 = 434, ancho 400): los scripts que se posicionan
        // respecto de timeTxt.x la asumen.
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

        // RIGHT_TO_LEFT ancla el relleno del jugador al borde derecho de la barra, el lado de iconP1.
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

        var indicatorLabel = practiceMode ? "PRÁCTICA" : "BOTPLAY";
        botplayTxt = new FlxText(FlxG.width - 200, 20, 180, indicatorLabel, 20);
        botplayTxt.setFormat(font, 20, FlxColor.WHITE, FlxTextAlign.RIGHT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        botplayTxt.alpha   = 0.6;
        botplayTxt.visible = cpuControlled || practiceMode;
        botplayTxt.cameras = [camHUD];
        add(botplayTxt);
        if (botplayTxt.visible)
        {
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

    public function startCountdown():Void
    {
        if (_waitingStartKey) return;
        // Psych: con la cuenta ya iniciada solo se llama onStartCountdown y se sale, sin reiniciar la cuenta ni el chart.
        // Function_Stop cancela la cuenta; startVideo desde ese callback la difiere hasta finishVideoCutscene.
        if (startedCountdown)
        {
            GameplayCallbacks.onStartCountdown();
            return;
        }
        // Con un diálogo abierto la cuenta espera a que termine (finishThing la relanza).
        if (psychDialogue != null) return;
        if (!startedCountdown) seenCutscene = true; // Psych lo fija antes de onStartCountdown
        if (GameplayCallbacks.onStartCountdown()) return;
        var cnCountdownStart = new chimera.codename.CnEvent();
        if (chimera.codename.CnScriptPack.current != null)
        {
            try { chimera.codename.CnScriptPack.current.event("onStartCountdown", cnCountdownStart); }
            catch (e:Dynamic) { trace('[PlayState] onStartCountdown (Codename): $e'); }
            if (cnCountdownStart.cancelled) return;
        }
        initSongCredits();
        #if HSCRIPT_ALLOWED
        // V-Slice onCountdownStart: event.cancel() = cutscene de canción; el script relanza startCountdown después.
        if (chimera.vslice.VSliceRuntime.countdownStart()) return;
        #end
        if (inCutscene) return;
        if (_cutsceneSub != null)
        {
            _cutsceneThen = beginCountdownSequence;
            _cutsceneSub.requestClose();
            return;
        }
        beginCountdownSequence();
    }

    /**
     * Sube a la GPU todas las texturas ya cargadas antes del countdown: OpenFL sube cada textura la primera vez que se dibuja
     * y un atlas grande que aparece a mitad de canción da un tirón de 30-90 ms.
     */
    var _warmedBitmaps:haxe.ds.ObjectMap<openfl.display.BitmapData, Bool> = new haxe.ds.ObjectMap();
    // Carga rating/num del popup de Psych antes del warmup: sin esto el primer popUpScore decodifica las imágenes en plena canción.
    function precachePopupImages():Void
    {
        if (!psychCompatHud) return;
        var uiFolder:String = (stageUI != "normal") ? uiPrefix + "UI/" : "";
        var modDir = chimera.backend.ModContext.activeModDir;
        var keys:Array<String> = [for (r in ratingsData) r.name];
        if (_uiImageExists(uiFolder + "num0" + uiPostfix)) for (d in 0...10) keys.push("num" + d);
        var n = 0;
        for (k in keys)
        {
            var key = uiFolder + k + uiPostfix;
            if (!_uiImageExists(key)) continue;
            try { Paths.image(key, null, modDir); n++; } catch (e:Dynamic) {}
        }
        trace('[PlayState] popup precargado: $n imagen(es)');
    }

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
                if (_warmedBitmaps.exists(g.bitmap)) continue;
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
        // introLength (Codename): songPosition = -crochet * N; con N < 5 se omiten los primeros ticks, con N > 5 se retrasan.
        // Sin scripts de Codename N = 5.
        var introN:Int = (chimera.codename.CnGame.current != null) ? introLength : 5;
        Conductor.songPosition = -Conductor.crochet * introN;
        countdownStep = 0;

        #if HSCRIPT_ALLOWED
        // Psych: posición inicial de cada strum, expuesta a los scripts una sola vez antes de la canción (no se recalcula por frame).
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
        #if debug trace('[PlayState DEBUG] defaultPlayerStrumX0 real seteado a ${playerStrums != null && playerStrums.length > 0 ? Std.string(playerStrums.members[0].x) : "N/A"} — scripts activos: ${HScriptManager.instance.debugListActiveScripts()}'); #end
        #end

        GameplayCallbacks.onCountdownStarted();

        if (skipCountdown || introN <= 0)
        {
            countdownStep = 5;
            playSong();
            return;
        }

        var steps   = ["READY?", "SET?!", "LET'S", "GO"];
        var sounds  = ["intro3", "intro2", "intro1", "introGo"];
        var crochet = Conductor.crochet / 1000 / playbackRate;

        for (i in 0...steps.length)
        {
            var step = i;
            var tickIdx = i + (introN - 5); // <0 = tick omitido
            if (tickIdx < 0) continue;
            var t = new FlxTimer();
            countdownTimers.push(t);
            t.start(crochet * tickIdx, function(_)
            {
                if (paused) return;
                doCountdownTick(step, steps[step], sounds[step]);
            });
        }

        var playT = new FlxTimer();
        countdownTimers.push(playT);
        playT.start(crochet * (introN - 0.5), function(_) {
            if (paused) return;
            // playSong corre dentro del callback de un FlxTimer, fuera del try/catch que envuelve updateGameplay en update().
            GameplayCallbacks.onCountdownTick(4);
            try { playSong(); }
            catch (e:Dynamic) { trace('[PlayState] Excepción atrapada en playSong() (vía callback de FlxTimer): $e'); }
        });

        // onPostStartCountdown (Codename): si el script adelanta Conductor.songPosition, el inicio de la canción se reprograma
        // a cuando songPosition llegaría a 0, como el update de Codename.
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
        var crochet = Conductor.crochet / 1000 / playbackRate;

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
     * Countdown de Psych según stageUI: "normal" -> ready/set/go; "pixel" -> pixelUI/*-pixel; otro -> <uiPrefix>UI/...<uiPostfix>.
     * Tick 0 = solo sonido, 1..3 = imagen. Devuelve false si faltan imágenes (se usa el countdown de texto).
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
                spr.visible = !notesOnlyHud();
                spr.updateHitbox();
                if (isPixelStage) { spr.setGraphicSize(Std.int(spr.width * 6)); spr.updateHitbox(); }
                spr.screenCenter();
                spr.antialiasing = isPixelStage ? false : ClientPrefs.globalAntialiasing;
                var at:Int = (strumLineNotes != null) ? members.indexOf(strumLineNotes) : -1;
                if (at >= 0) insert(at, spr); else add(spr);
                countdownSprites.push(spr);
                FlxTween.tween(spr, {alpha: 0}, Conductor.crochet / 1000 / playbackRate, {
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
     * Countdown de Codename: introSprites[step] (null = solo sonido) e introSounds[step] de CnGame, reasignables desde scripts.
     * Devuelve false sin CnGame o si falta alguna imagen (sigue el countdown de Psych o el de texto).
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
                    spr.visible = !notesOnlyHud();
                    spr.scrollFactor.set();
                    spr.scale.set(sc, sc);
                    spr.updateHitbox();
                    spr.screenCenter();
                    spr.antialiasing = ev.get("antialiasing") != false && ClientPrefs.globalAntialiasing;
                    add(spr);
                    countdownSprites.push(spr);
                    ev.set("sprite", spr);
                    ev.set("spriteTween", FlxTween.tween(spr, {alpha: 0}, Conductor.crochet / 1000 / playbackRate, {
                        ease: FlxEase.cubeInOut,
                        onComplete: function(_) { remove(spr, true); spr.destroy(); }
                    }));
                }
                // Codename: soundPath null o "" = sin sonido.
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
        txt.visible = !notesOnlyHud();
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

        // Psych onCountdownTick(counter): 0 = "3", 1 = "2", 2 = "1", 3 = "GO".
        GameplayCallbacks.onCountdownTick(step);
    }

    function songAudioKeys():{inst:String, voice:String, voiceOpp:String}
    {
        var variationPostfix = (currentSongVariation != null && currentSongVariation.length > 0) ? currentSongVariation : null;
        var instKey:String = Paths.inst(SONG.song, variationPostfix);
        var voiceKey:String = null;
        var voiceOpponentKey:String = null;
        if (SONG.needsVoices)
        {
            voiceKey = _splitVoiceKey(_vsVocals("vslicePlayerVocals").concat([boyfriend != null ? boyfriend.vocalsFile : null, "Player",
                boyfriend != null ? boyfriend.curCharacter : null]), variationPostfix);
            var usedSplitPlayer = (voiceKey != null);
            if (voiceKey == null) voiceKey = Paths.voices(SONG.song, null, null, variationPostfix);
            voiceOpponentKey = _splitVoiceKey(_vsVocals("vsliceOpponentVocals").concat([dad != null ? dad.vocalsFile : null, "Opponent",
                dad != null ? dad.curCharacter : null]), variationPostfix);
            if (voiceOpponentKey == null && (usedSplitPlayer || voiceKey == null || voiceKey.indexOf("Voices-") != -1))
                voiceOpponentKey = Paths.voicesOpponent(SONG.song, null, variationPostfix);
        }
        return {inst: instKey, voice: voiceKey, voiceOpp: voiceOpponentKey};
    }

    /**
     * Decodifica Inst/Voices durante create(), bajo la pantalla de carga: decodificar el OGG completo en playSong
     * congela la pantalla al empezar la canción.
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

    var _songMusicStarted:Bool = false;

    function playSong():Void
    {
        _songMusicStarted = true; // también sin Inst: el reloj ya es el de la canción
        AudioManager.resetVocalsForSong();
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
            // Psych 1.0: jugador = Voices-<vocalsFile | "Player"> o, si no existe, Voices.ogg; oponente = Voices-<vocalsFile | "Opponent">
            // solo si existe. Sin archivo de voces la canción sigue solo con el instrumental.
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
        // Diferido un frame (FlxTimer 0): un fallo nativo de hxdiscord_rpc no debe interferir con playSong ni onSongStart.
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
        chimera.vslice.VSliceRuntime.simple("onSongStart", "SONG_START");
        #end
    }

    var hudVideos:Array<FlxSprite> = [];
    var drawnHudVideos:Array<FlxSprite> = [];
    var drawingHudVideos:Bool = false;

    function organizeHudLayers():Void
    {
        // Los grupos mantienen su identidad para getProperty y setObjectOrder.
        var groups:Array<flixel.FlxBasic> = [strumLineNotes, notes, grpNoteSplashes, grpFallbackSplashes];
        for (group in groups)
        {
            if (group == null || members.indexOf(group) < 0) continue;
            remove(group, true);
            add(group);
        }
    }

    function ensureSplashLayerOrder():Void
    {
        // Splashes por encima de strums, notas y sustains, en orden: Psych y después el fallback.
        if (strumLineNotes == null || members.indexOf(strumLineNotes) < 0) return;
        var all:Array<flixel.FlxBasic> = [grpNoteSplashes, grpFallbackSplashes];
        var groups:Array<flixel.FlxBasic> = [for (g in all) if (g != null) g];
        if (groups.length == 0) return;
        var anchor:Int = splashAnchorIndex();
        var ordered:Bool = true;
        for (i in 0...groups.length) if (members.indexOf(groups[i]) != anchor + 1 + i) { ordered = false; break; }
        if (ordered) return;
        for (g in groups) if (members.indexOf(g) >= 0) remove(g, true);
        anchor = splashAnchorIndex();
        for (i in 0...groups.length) insert(Std.int(Math.min(anchor + 1 + i, members.length)), groups[i]);
    }

    function splashAnchorIndex():Int
    {
        var strumIndex:Int = members.indexOf(strumLineNotes);
        var noteIndex:Int = notes != null ? members.indexOf(notes) : -1;
        return strumIndex > noteIndex ? strumIndex : noteIndex;
    }

    public function registerHudVideo(video:FlxSprite):Void
    {
        if (video != null && !hudVideos.contains(video)) hudVideos.push(video);
    }

    public function unregisterHudVideo(video:FlxSprite):Void
    {
        hudVideos.remove(video);
        drawnHudVideos.remove(video);
    }

    public function shouldDrawVideo(video:FlxSprite):Bool
    {
        return drawingHudVideos || !drawnHudVideos.contains(video);
    }

    function drawHudVideosInMembers(entries:Array<flixel.FlxBasic>):Void
    {
        for (basic in entries)
        {
            if (basic == null || !basic.exists || !basic.visible) continue;
            if (Std.isOfType(basic, FlxSprite) && hudVideos.contains(cast basic))
            {
                var video:FlxSprite = cast basic;
                if (video.cameras != null && video.cameras.contains(camHUD) && !drawnHudVideos.contains(video))
                {
                    drawnHudVideos.push(video);
                    video.draw();
                }
                continue;
            }
            // Estos grupos nativos nunca contienen vídeos; no recorremos todas las notas.
            if (basic == notes || basic == strumLineNotes || basic == grpNoteSplashes || basic == grpFallbackSplashes) continue;
            var children:Array<flixel.FlxBasic> = null;
            if (Std.isOfType(basic, FlxSpriteGroup)) children = cast (cast basic:FlxSpriteGroup).members;
            else if (Std.isOfType(basic, FlxTypedGroup)) children = cast (cast basic:FlxTypedGroup<flixel.FlxBasic>).members;
            if (children == null) continue;
            @:privateAccess var oldDefault = flixel.FlxCamera._defaultCameras;
            @:privateAccess flixel.FlxCamera._defaultCameras = basic.cameras;
            try { drawHudVideosInMembers(children); }
            catch (e:Dynamic)
            {
                @:privateAccess flixel.FlxCamera._defaultCameras = oldDefault;
                throw e;
            }
            @:privateAccess flixel.FlxCamera._defaultCameras = oldDefault;
        }
    }

    function drawHudVideoLayers():Void
    {
        drawnHudVideos.resize(0);
        if (hudVideos.length == 0) return;
        drawingHudVideos = true;
        @:privateAccess var oldDefault = flixel.FlxCamera._defaultCameras;
        @:privateAccess if (_cameras != null) flixel.FlxCamera._defaultCameras = _cameras;
        try { drawHudVideosInMembers(members); }
        catch (e:Dynamic)
        {
            @:privateAccess flixel.FlxCamera._defaultCameras = oldDefault;
            drawingHudVideos = false;
            throw e;
        }
        @:privateAccess flixel.FlxCamera._defaultCameras = oldDefault;
        drawingHudVideos = false;
    }

    public function raisePauseCamera():FlxCamera
    {
        if (camPause == null) return camOther != null ? camOther : camHUD;
        var index = FlxG.cameras.list.indexOf(camPause);
        if (index != FlxG.cameras.list.length - 1 || index < 0)
        {
            if (index >= 0) FlxG.cameras.remove(camPause, false);
            FlxG.cameras.add(camPause, false);
        }
        return camPause;
    }

    override public function draw():Void
    {
        PerfProfiler.begin(PerfProfiler.DRAW);
        var cnPack = chimera.codename.CnScriptPack.current;
        var drawEvent = new chimera.codename.CnEvent();
        if (cnPack != null) try { cnPack.event("draw", drawEvent); }
        catch (e:Dynamic) { trace('[PlayState] draw (Codename): $e'); }
        if (borderMirrorEnabledForPlay() || backgroundMirror != null) applyBorderMirrorToBackground();
        if (notesOnlyHud()) hideNotesOnlyHudWidgets();
        if (!drawEvent.cancelled)
        {
            drawHudVideoLayers();
            if (PerfProfiler.enabled && subState == null) _drawProfiled();
            else if (_drawPlainMode && subState == null) _drawPlain();
            else super.draw();
        }
        if (cnPack != null) try { cnPack.event("postDraw", drawEvent); }
        catch (e:Dynamic) { trace('[PlayState] postDraw (Codename): $e'); }
        if (backgroundMirror != null) backgroundMirror.finishDraw();
        PerfProfiler.end(PerfProfiler.DRAW);
    }

    override public function openSubState(next:flixel.FlxSubState):Void
    {
        var event = new chimera.codename.CnEvent({substate: next});
        var pack = chimera.codename.CnScriptPack.current;
        if (pack != null)
        {
            try { pack.event("onSubstateOpen", event); }
            catch (e:Dynamic) { trace('[PlayState] onSubstateOpen (Codename): $e'); }
            if (event.cancelled) return;
        }
        var replacement:Dynamic = event.get("substate");
        super.openSubState(replacement != null && Std.isOfType(replacement, flixel.FlxSubState) ? cast replacement : next);
    }

    override public function closeSubState():Void
    {
        var event = new chimera.codename.CnEvent({substate: subState});
        var pack = chimera.codename.CnScriptPack.current;
        if (pack != null)
        {
            try { pack.event("onSubstateClose", event); }
            catch (e:Dynamic) { trace('[PlayState] onSubstateClose (Codename): $e'); }
            if (event.cancelled) return;
        }
        super.closeSubState();
    }

    /** Mismo recorrido que FlxGroup.draw midiendo cada miembro (solo con F10): el más caro del frame sale en las líneas HITCH. */
    var _drawProfiledErrLogged:Bool = false;
    // F7: mismo bucle de dibujo que F10 pero sin profiler, para separar el costo de FlxState.draw del costo del profiler.
    var _drawPlainMode:Bool = false;
    function _drawPlain():Void
    {
        @:privateAccess var oldDefault = flixel.FlxCamera._defaultCameras;
        @:privateAccess if (_cameras != null) flixel.FlxCamera._defaultCameras = _cameras;
        for (basic in members)
        {
            if (basic == null || !basic.exists || !basic.visible) continue;
            try { basic.draw(); }
            catch (e:Dynamic) { if (!_drawProfiledErrLogged) { _drawProfiledErrLogged = true; trace('[PlayState] Error en draw (F7) de ${Type.getClassName(Type.getClass(basic))}: $e'); } }
        }
        @:privateAccess flixel.FlxCamera._defaultCameras = oldDefault;
    }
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
            if (topMs >= 10 && Std.isOfType(top, flixel.text.FlxText))
            {
                var textObject:flixel.text.FlxText = cast top;
                var sample:String = textObject.text != null ? StringTools.trim(textObject.text) : "";
                sample = StringTools.replace(StringTools.replace(sample, "\r", ""), "\n", "\\n");
                if (sample.length > 48) sample = sample.substr(0, 48) + "...";
                name = 'FlxText ${Math.round(textObject.width)}x${Math.round(textObject.height)} "$sample"';
            }
            PerfProfiler.noteDrawTop(name, topMs);
        }
    }

    override public function update(elapsed:Float):Void
    {
        if (editorReturn != null && subState == null && !chimera.ui.PsychUIInputText.capturesKeyboard()
            && FlxG.keys.justPressed.ESCAPE && finishEditorTest()) return;
        if(editorRecorder!=null && editorRecorder.owner==this && paused) {editorRecorder.updatePaused(elapsed);return;}
        if(modchartSession!=null && modchartSession.owner==this && paused) {try {modchartSession.updatePaused(elapsed);} catch(e:Dynamic) {modchartSession.fail(e);} return;}
        if (_songMusicStarted && !paused && !endingSong && chimera.backend.AudioOutputRecovery.waitingForDevice())
        {
            var pad = FlxG.gamepads.firstActive;
            var pauseRequested = FlxG.keys.anyJustPressed(ClientPrefs.keyBinds["pause"]) || (pad != null && pad.justPressed.START);
            if (!pauseRequested) return;
        }
        _crashCheckpointElapsed += elapsed;
        if (_crashCheckpointElapsed >= 2.0)
        {
            _crashCheckpointElapsed = 0;
            var songName = SONG != null && SONG.song != null ? SONG.song : "desconocida";
            var gameFilters = camGame != null && camGame.filters != null ? camGame.filters.length : 0;
            var hudFilters = camHUD != null && camHUD.filters != null ? camHUD.filters.length : 0;
            chimera.backend.CrashHandler.checkpoint('estado=PlayState canción="$songName" tiempo=${Math.round(Conductor.songPosition)}ms calidad=${chimera.backend.PerformanceManager.qualityLevel} filtros=game:$gameFilters,hud:$hudFilters');
        }
        chimera.backend.PerformanceManager.update(elapsed);
        chimera.backend.CoreLayer.update();

        // Psych: botplay o práctica activados en cualquier momento de la canción invalidan el guardado de score.
        if (!_usedAssist && (cpuControlled || practiceMode)) _usedAssist = true;

        tickStartPrompt();
        _pruneTimer += elapsed;
        if (_pruneTimer >= 2) { _pruneTimer = 0; pruneDestroyedMembers(); }

        if (_cutsceneThenDeferred != null)
        {
            var then = _cutsceneThenDeferred;
            _cutsceneThenDeferred = null;
            try { then(); } catch (e:Dynamic) { trace('[PlayState] continuación de cutscene: $e'); }
        }

        // Try/catch de todo el cuerpo de update: una excepción imprevista saltea el frame en vez de congelar el gameplay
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
        if(editorRecorder!=null && editorRecorder.owner==this) {
            try {editorRecorder.update(elapsed);} catch(e:Dynamic) {editorRecorder.fail(e);}
        }
        if(modchartSession!=null && modchartSession.owner==this) {
            try {modchartSession.update(elapsed);} catch(e:Dynamic) {modchartSession.fail(e);}
        }
    }

    function updateGameplay(elapsed:Float):Void
    {
        PerfProfiler.begin(PerfProfiler.SUPER);
        super.update(elapsed);
        PerfProfiler.end(PerfProfiler.SUPER);

        tickVideoSkip(elapsed);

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

        if (modManager != null)
        {
            modManager.update(elapsed, curStep);
            modManager.apply();
        }

        // Solo se sincroniza con el audio cuando playSong ya arrancó el Inst: la música del diálogo (FlxG.sound.music), que se
        // desvanece durante la cuenta, no debe mover songPosition.
        if (_songMusicStarted && AudioManager.isMusicPlaying() && !chimera.backend.AudioOutputRecovery.waitingForDevice())
        {
            // songPosition avanza con elapsed y solo se resincroniza con el audio si el drift supera la tolerancia (patrón de Kade/Psych):
            // OpenAL actualiza su posición por bloques y leerla cada frame da saltos.
            var realMusicTime = AudioManager.getMusicTime() - Conductor.offset;
            var drift = realMusicTime - Conductor.songPosition;
            if (drift > 25 || drift < -20)
            {
                Conductor.songPosition = realMusicTime;
                AudioManager.resyncVocals(Conductor.songPosition + Conductor.offset, 45);
            }
            else
                Conductor.songPosition += elapsed * 1000 * playbackRate;

            _vocalsCheckT += elapsed;
            if (_vocalsCheckT >= 0.5 && !paused)
            {
                _vocalsCheckT = 0;
                AudioManager.ensureVocalsPlaying(Conductor.songPosition + Conductor.offset);
            }
        }
        else if (startedCountdown && !paused && (countdownStep < 5 || !_songMusicStarted))
            Conductor.songPosition += elapsed * 1000 * playbackRate;

        // Reintenta la reproducción si el dispositivo de audio se desconectó. Debe ir antes del chequeo de fin de canción
        // para no terminarla por un corte momentáneo.
        if (!paused && countdownStep >= 5)
            AudioManager.checkAudioWatchdog();

        // Precarga eventos y note types ~2 s por delante para que la carga lazy no caiga en el instante en que aparecen.
        if (!paused && countdownStep >= 5)
            chimera.backend.SyncGuard.preloadUpcoming(Conductor.songPosition, timedEvents, unspawnNotes);

        if (!endingSong && !paused && countdownStep >= 5 && songLength > 100)
        {
            if (!chimera.backend.AudioOutputRecovery.waitingForDevice() && (!AudioManager.isMusicPlaying() || Conductor.songPosition >= songLength))
                endSong();
        }

        // onUpdate de scripts solo corre con countdownStep >= 5: muchos scripts inicializan su estado en onSongStart.
        // El try/catch evita que una excepción de script congele el frame mientras el audio sigue sonando.
        if (chimera.vslice.VSliceRuntime.active != null) // los módulos V-Slice se actualizan también durante el countdown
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
            updateSplashAnchors(elapsed);
            if (songCredits != null) songCredits.update();
            updateVsCovers();
            HScriptManager.flushPendingTexts();
            PerfProfiler.end(PerfProfiler.NOTES);
            PerfProfiler.begin(PerfProfiler.EVENTS);
            while (timedEvents.length > 0 && Conductor.songPosition >= timedEvents[0].time)
            {
                var ev = timedEvents.shift();
                triggerEvent(ev.name, ev.value1, ev.value2, ev.params);
            }
            PerfProfiler.end(PerfProfiler.EVENTS);
            health = FlxMath.lerp(health, targetHealth, FlxMath.bound(elapsed * healthLerp * playbackRate, 0, 1));
            PerfProfiler.begin(PerfProfiler.INPUT);
            handleInput();
            keyboardPresses.resize(0);
            handleHolds(!_codenameInputCancelled);
            var cnInputPack = chimera.codename.CnScriptPack.current;
            if (!_codenameInputCancelled && _codenameInputEvent != null && cnInputPack != null)
                cnInputPack.postInputUpdate(_codenameInputEvent);
            _codenameInputPressed = null;
            _codenameInputEvent = null;
            _codenameInputCancelled = false;
            handleOpponentHolds();
            PerfProfiler.end(PerfProfiler.INPUT);
            checkDeath();

            // Mods: fórmula de Psych 0.6/0.7 (elapsed * 2.4 * cameraSpeed); contenido base: la de Chimera (0.15 * 60 * elapsed).
            var lerpVal:Float = FlxMath.bound((psychCompatHud ? 2.4 : 0.15 * 60) * elapsed * cameraSpeed * playbackRate, 0, 1);
            camFollowPos.setPosition(
                FlxMath.lerp(camFollowPos.x, camFollow.x, lerpVal),
                FlxMath.lerp(camFollowPos.y, camFollow.y, lerpVal)
            );

            if (!scriptedCamera() && psychCompatHud)
            {
                // Psych: con camZooming el zoom siempre vuelve a defaultCamZoom, aunque el zoom por beat esté apagado.
                // Los tweens de scripts ganan igual: FlxTweenManager se actualiza después del state.
                if (camZooming) camGame.zoom = FlxMath.lerp(defaultCamZoom, camGame.zoom, Math.exp(-elapsed * 3.125 * camZoomingDecay * playbackRate));
            }
            else if (!scriptedCamera() && cachedCameraZoomOnBeat)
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
                camGame.zoom = FlxMath.lerp(camGame.zoom, targetZoom, zoomLerp * 60 * elapsed * playbackRate);
            }

            // Psych: con camZooming el HUD vuelve siempre a zoom 1 (lerp(1, zoom, exp(-dt * 3.125 * decay)));
            // los scripts que suman a camHUD.zoom en beatHit dependen de ese retorno.
            if (!scriptedCamera() && psychCompatHud && camZooming && camHUD != null)
            {
                camHUD.zoom = FlxMath.lerp(1, camHUD.zoom, Math.exp(-elapsed * 3.125 * camZoomingDecay * playbackRate));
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

            if (!scriptedCamera() && cachedBassZoomEnabled && AudioManager.isMusicPlaying())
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

                        // Cooldown mínimo entre activaciones: el RMS del buffer PCM cruza el umbral muy seguido y sin él el zoom vibra.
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
                                bassZoomTween = FlxTween.tween(tweenObj, { value: 0.008 }, 0.22, {
                                    ease: FlxEase.sineOut,
                                    onUpdate: function(_) {
                                        bassZoomOffset = tweenObj.value;
                                    },
                                    onComplete: function(_) {
                                        bassZoomTween = FlxTween.tween(tweenObj, { value: 0 }, 0.5, {
                                            ease: FlxEase.sineInOut,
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
                if (bassZoomTween != null) { bassZoomTween.cancel(); bassZoomTween = null; }
                bassZoomOffset = 0;
                bassZoomActive = false;
            }
            // Se aplica solo la diferencia con el frame anterior: sumar el offset completo cada frame hace crecer el zoom
            // sin límite cuando no hay lerp de retorno.
            if (bassZoomOffset != _bassZoomApplied)
            {
                camGame.zoom += bassZoomOffset - _bassZoomApplied;
                _bassZoomApplied = bassZoomOffset;
            }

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

        if (updateTime && songLength > 0)
        {
            var pos:Float = Conductor.songPosition < 0 ? 0 : Conductor.songPosition;
            var newPercent:Float = FlxMath.bound(pos / songLength, 0, 1);
            if (newPercent != songPercent)
            {
                songPercent = newPercent;
                // No asignar timeBar.percent aquí: FlxBar lee songPercent por reflexión en su update (binding del constructor)
                // y una segunda asignación en el mismo frame causa parpadeo.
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

        if (boyfriend != null && !boyfriend.isSustaining
            && boyfriend.animation.curAnim != null
            && boyfriend.animation.curAnim.name.startsWith("sing"))
        {
            if (boyfriend.holdTimer >= Conductor.stepCrochet * boyfriend.singDuration / 1000)
                boyfriend.dance();
        }

        if (maxComboStatText != null)
        {
            var factor:Float = (Math.sin(FlxG.game.ticks / 1000 * 2.0) + 1) * 0.5;
            maxComboStatText.color = FlxColor.interpolate(0xFF33205D, FlxColor.WHITE, factor);
        }

        if (countdownStep >= 5)
        {
            PerfProfiler.begin(PerfProfiler.SCRIPTS_POST);
            try { ModScriptManager.updateScriptsPost(elapsed); }
            catch (e:Dynamic) { trace('[PlayState] Excepción atrapada en updateScriptsPost (frame salteado, no congelado): $e'); }
            PerfProfiler.end(PerfProfiler.SCRIPTS_POST);
        }
        chimera.backend.LegacyShaderEffects.update(elapsed);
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
        if (!paused)
        {
            if (trailBF != null) { trailBF.bindMotionTarget(boyfriend); trailBF.update(elapsed); }
            if (trailDAD != null) { trailDAD.bindMotionTarget(dad); trailDAD.update(elapsed); }
            if (trailGF != null) { trailGF.bindMotionTarget(gf); trailGF.update(elapsed); }
        }
    }

    /**
     * Bind de teclado de la columna i: 4K usa note_left/down/up/right (compatibilidad con configuraciones guardadas);
     * 5-9K usa ClientPrefs.multikeyBinds, un layout por keyCount. _noteBindNames: nombres "note_<dir>" precalculados.
     */
    static var _noteBindNames:Array<String> = null;
    var _holdPressed:Array<Bool> = [];
    var _frameBinds:Array<Array<flixel.input.keyboard.FlxKey>> = [];
    var _codenameInputPressed:Array<Bool> = null;
    var _codenameInputEvent:chimera.codename.CnEvent = null;
    var _codenameInputCancelled:Bool = false;

    function getNoteBind(i:Int):Array<flixel.input.keyboard.FlxKey>
    {
        if (i >= keyCount) return [flixel.input.keyboard.FlxKey.SPACE];
        if (keyCount <= 4 && i < Note.directionArray.length)
        {
            if (_noteBindNames == null) _noteBindNames = [for (d in Note.directionArray) "note_" + d];
            return ClientPrefs.keyBinds[_noteBindNames[i]];
        }
        return ClientPrefs.getMultikeyBind(keyCount, i);
    }

    function handleHolds(allowInput:Bool):Void
    {
        if (boyfriend == null) return;

        if (cpuControlled)
        {
            var anySustainActive = false;
            var tolerance:Float = HOLD_TOLERANCE;
            notes.forEachAlive(function(note:Note)
            {
                if (!note.mustPress || !note.isSustainNote || note.tooLate) return;
                var timeDiff:Float = Conductor.songPosition - note.strumTime;
                var early:Float = note.isLastSustainPiece ? tolerance * 2 : tolerance;
                if (timeDiff >= -early && timeDiff <= (note.segmentLengthMs > 0 ? note.segmentLengthMs : Conductor.stepCrochet) + tolerance)
                    anySustainActive = true;
            });

            if (anySustainActive)
            {
                boyfriend.holdTimer = 0;
                if (!boyfriend.isSustaining) boyfriend.isSustaining = true;
            }
            else if (boyfriend.isSustaining)
            {
                boyfriend.isSustaining = false;
                boyfriend.holdTimer = 0;
            }
            return;
        }

        if (!allowInput)
        {
            if (boyfriend.isSustaining)
            {
                boyfriend.isSustaining = false;
                boyfriend.holdTimer = 0;
            }
            return;
        }

        // holdTimer/isSustaining asignados acá no deciden cuándo BF vuelve a idle: eso lo controla lastHit/tryDance()
        // (Codename) en Character, actualizado por playAnim() en cada animación de canto.
        var anySustainHit = false;
        var anyPressed = false;
        var inputCount = Std.int(Math.max(keyCount + extraColumns, playerStrums != null ? playerStrums.length : 0));
        _holdPressed.resize(inputCount);
        for (i in 0...inputCount)
        {
            var binds = getNoteBind(i);
            var strum = playerStrums != null && i < playerStrums.length ? playerStrums.members[i] : null;
            var p = strumInput(strum, "getPressed", _codenameInputPressed != null && i < _codenameInputPressed.length
                ? _codenameInputPressed[i] : ((binds != null && FlxG.keys.anyPressed(binds)) || _padCol(i, 1)));
            _holdPressed[i] = p;
            if (p) anyPressed = true;
        }

        if (anyPressed)
        {
            var tolerance:Float = HOLD_TOLERANCE;
            var pressed = _holdPressed;
            notes.forEachAlive(function(note:Note)
            {
                if (!note.mustPress || !note.isSustainNote || note.tooLate || note.noteData < 0 || note.noteData >= pressed.length || !pressed[note.noteData]) return;
                var timeDiff:Float = Conductor.songPosition - note.strumTime;
                // Ventana por pieza (su step), no la del hold entero. La última pieza admite el doble de anticipación
                // para no castigar el final del hold.
                var early:Float = note.isLastSustainPiece ? tolerance * 2 : tolerance;
                if (timeDiff >= -early && timeDiff <= (note.segmentLengthMs > 0 ? note.segmentLengthMs : Conductor.stepCrochet) + tolerance)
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

    function strumInput(strum:StrumNote, field:String, fallback:Bool):Bool
    {
        if (strum == null) return fallback;
        var callback:Dynamic = Reflect.field(strum, field);
        if (callback == null || !Reflect.isFunction(callback)) return fallback;
        try { return Reflect.callMethod(null, callback, [chimera.codename.CnGame.strumLineForStrum(strum)]) == true; }
        catch (e:Dynamic) { trace('[PlayState] Error en $field de strum: $e'); return fallback; }
    }

    /**
     * Dad/gf (CPU): mientras songPosition cae dentro de [strumTime, strumTime + sustainLength] de un sustain del
     * oponente, su animación de canto queda congelada; fuera de todo rango se libera y puede volver a idle.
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
        var threshold:Float = (1500 + (900 / scrollSpeed)) * playbackRate;

        while (unspawnNotes.length > 0 && (unspawnNotes[0].strumTime + ClientPrefs.noteOffset) - Conductor.songPosition < threshold)
        {
            var note = unspawnNotes.shift();
            if (note == null) continue;
            note.cameras = [camHUD];
            notes.add(note);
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

    static inline function noteSpiralProgress(distance:Float):Float
    {
        var t = Math.max(0, Math.min(1, (distance - 105) / 390));
        return t * t * (3 - 2 * t);
    }

    function updateNotes(elapsed:Float, layoutOnly:Bool = false):Void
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

            // Ocultar solo la imagen; el rival conserva su lógica de aciertos, audio y callbacks.
            if (!note.mustPress && !ClientPrefs.opponentStrums)
                note.visible = false;

            // Psych elige el grupo de strums por mustPress (los scripts pueden cambiar mustPress/noteData en onCreate).
            var strumGroup = note.mustPress ? playerStrums.members : opponentStrums.members;
            if (strumGroup == null || note.noteData >= strumGroup.length) continue;

            var strum = strumGroup[note.noteData];
            if (strum == null) continue;

            var diff:Float = (note.strumTime + ClientPrefs.noteOffset) - currentPos;
            var yOff:Float = diff * smoothScrollFactor * scrollSpeed * note.multSpeed / playbackRate;

            // Psych Note.followStrumNote: la nota viaja desde su strum sobre strum.direction (90 = vertical) y copia
            // x/y/angle/alpha según copyX/copyY/copyAngle/copyAlpha. Propios de Chimera: ancla X (centrado + 32) y factor 0.5.
            var dist:Float = strum.downScroll ? -yOff : yOff;
            note.distance = dist;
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
                if (note.copyX || note.copyY) strum.updateNoteDirectionCache();
                if (note.copyX) note.x = noteBaseX + note.offsetX + strum.noteDirectionCos * dist;
                if (note.copyY) note.y = strum.y + note.offsetY + note.correctionOffset + strum.noteDirectionSin * dist;
            }
            if (note.copyAngle) note.angle = strum.direction - 90 + (note.isSustainNote ? 0 : strum.angle) + note.offsetAngle;
            if (note.copyAlpha) note.alpha = strum.alpha * note.multAlpha;

            var spiral = strum.noteSpiralRadius != 0 && diff >= 0 && note.copyX && note.copyY && note.copyAngle;
            var spiralX = 0.0;
            var spiralY = 0.0;
            if (spiral)
            {
                strum.updateNoteDirectionCache();
                var progress = noteSpiralProgress(Math.abs(dist));
                var turn = progress * 2 * Math.PI;
                var phase = strum.noteSpiralPhase + turn;
                spiralX = Math.cos(phase) * strum.noteSpiralRadius * progress;
                spiralY = Math.sin(phase) * strum.noteSpiralRadius * progress * 0.28;
                note.x += spiralX;
                note.y += spiralY;
                if (!note.isSustainNote) note.angle += progress * 360;
            }

            if (note.mustPress && !note.wasHit)
            {
                if (ClientPrefs.hiddenNotes)
                {
                var distToHit = Math.abs(diff) / playbackRate;
                    var hiddenFadeStart = 400; // ms antes del hit donde empieza a desvanecerse
                    if (distToHit < hiddenFadeStart)
                        note.alpha = Math.max(0, distToHit / hiddenFadeStart);
                }
                else if (ClientPrefs.suddenDeath)
                {
                    var distToHitS = Math.abs(diff) / playbackRate;
                    var suddenRevealAt = 250; // ms antes del hit donde se hace visible
                    note.alpha = (distToHitS < suddenRevealAt) ? 1 : 0;
                }
            }
            if (note.mustPress && note.tooLate) note.alpha = Math.min(note.alpha, 0.3);

            if (note.isSustainNote && note.frameHeight > 0)
            {
                var segmentMs:Float = note.segmentLengthMs > 0 ? note.segmentLengthMs : Conductor.stepCrochet;
                var segPixels:Float = segmentMs * smoothScrollFactor * scrollSpeed * note.multSpeed / playbackRate;
                var overlap:Float = note.gapFix;
                if (overlap < 1) overlap = 1;
                else if (overlap > 4) overlap = 4;
                var tailCos = strum.direction == 90 ? 0.0 : strum.noteDirectionCos;
                var tailSin = strum.direction == 90 ? 1.0 : strum.noteDirectionSin;
                if (spiral && segPixels > 0)
                {
                    // La pieza une dos muestras de la misma trayectoria, incluida su longitud visual.
                    var progress = noteSpiralProgress(Math.abs(dist) + segPixels);
                    var phase = strum.noteSpiralPhase + progress * 2 * Math.PI;
                    var sign = strum.downScroll ? -1 : 1;
                    var dx = tailCos * segPixels + sign * (Math.cos(phase) * strum.noteSpiralRadius * progress - spiralX);
                    var dy = tailSin * segPixels + sign * (Math.sin(phase) * strum.noteSpiralRadius * progress * 0.28 - spiralY);
                    segPixels = Math.sqrt(dx * dx + dy * dy);
                    if (segPixels > 0.0001)
                    {
                        tailCos = dx / segPixels;
                        tailSin = dy / segPixels;
                        note.angle = Math.atan2(dy, dx) * 180 / Math.PI - 90 + note.offsetAngle;
                    }
                }
                var needed:Float    = Math.max(segPixels, 0.5) + overlap;
                var targetScaleY:Float = needed / note.frameHeight;
                if (Math.abs(note.scale.y - targetScaleY) > 0.0001)
                {
                    note.scale.y = targetScaleY;
                    note.updateHitbox();
                }
                // Downscroll (por columna): el hold se voltea y cada pieza cuelga hacia arriba desde su tiempo,
                // espejo de upscroll respecto a la línea de golpe.
                var wantFlip:Bool = strum.downScroll;
                if (note.flipY != wantFlip) note.flipY = wantFlip;
                note.origin.y = wantFlip ? note.frameHeight : 0;
                note.offset.y = note.origin.y * (1 - note.scale.y);
                if (wantFlip)
                {
                    if (note.copyX) note.x -= tailCos * note.height;
                    if (note.copyY) note.y += strum.height - tailSin * note.height;
                }
            }

            if (note.isSustainNote && note.wasHit && currentPos >= note.strumTime)
                note.clipToStrumNote(strum);
            if (layoutOnly) continue;

            // Pieza de sustain ya tocada (jugador u oponente): se quita apenas termina su tramo (un step).
            // El canto largo no depende de las piezas.
            if (note.isSustainNote && note.wasHit && currentPos >= note.strumTime
                + (note.segmentLengthMs > 0 ? note.segmentLengthMs : Conductor.stepCrochet))
            {
                toRemove.push(note);
                continue;
            }

            if (!note.mustPress && currentPos >= note.strumTime && !note.wasHit)
            {
                PerfProfiler.begin(PerfProfiler.OPPHIT);
                opponentNoteHit(note);
                PerfProfiler.end(PerfProfiler.OPPHIT);
                if (!note.isSustainNote)
                    toRemove.push(note);
                continue;
            }

            if (cpu && note.mustPress && currentPos >= note.strumTime && !note.wasHit && !note.tooLate && !(note.ignoreNote || note.avoid || note.hitCausesMiss))
            {
                PerfProfiler.begin(PerfProfiler.NOTEHIT);
                noteHit(note);
                PerfProfiler.end(PerfProfiler.NOTEHIT);
                continue;
            }

            if (note.mustPress && note.isSustainNote && note.tooLate)
            {
                var passedMissedSustain:Bool = strum.downScroll
                    ? note.distance > SUSTAIN_MISS_CULL_DISTANCE
                    : note.distance < -SUSTAIN_MISS_CULL_DISTANCE;
                if (Math.abs(scrollSpeed * note.multSpeed) < 0.001 && currentPos > note.strumTime + SUSTAIN_MISS_CULL_DISTANCE * playbackRate)
                    passedMissedSustain = true;
                if (passedMissedSustain) toRemove.push(note);
                continue;
            }

            if (note.mustPress)
            {
                var lateWindow = note.isSustainNote
                    ? (note.segmentLengthMs > 0 ? note.segmentLengthMs : Conductor.stepCrochet) + HOLD_TOLERANCE
                    : Note.hitWindow[0] * playbackRate;
                if (!note.isSustainNote && currentPos > note.strumTime + lateWindow
                    && !note.wasHit && !note.tooLate && hasPendingTap(note, lateWindow)) continue;
                if (currentPos > note.strumTime + lateWindow && !note.wasHit && !note.tooLate)
                {
                    note.tooLate = true;
                    if (!note.ignoreNote && !note.hitCausesMiss && !cpu) noteMiss(note);
                    if (!note.isSustainNote) toRemove.push(note);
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
        // opponentNoteHitPre (Psych): corre antes de marcar la nota; Function_Stop cancela todo y la nota queda viva.
        // Como en Psych, en un sustain puede volver a dispararse cada frame si el script no invalida la nota.
        if (GameplayCallbacks.opponentNoteHitPre(notes != null ? notes.members.indexOf(note) : -1, Math.round(Math.abs(note.noteData)), note.noteType, note.isSustainNote, note))
            return;

        var oppHealthBefore:Float = targetHealth;
        note.wasHit = true;
        AudioManager.restoreVocalsAfterHit();
        var cnHitEvent = applyCodenameHit(note, false);
        // Psych: opponentNoteHit pone camZooming = true (salvo tutorial). Los scripts que lo apagan y dejan camHUD.zoom
        // ampliado cuentan con que la próxima nota del rival lo reactive.
        if (psychCompatHud && SONG != null && SONG.song != null && SONG.song.toLowerCase() != "tutorial") camZooming = true;
        var character:Character = (note.gfNote && gf != null) ? gf : dad;
        // Notas que un script redirige a otro personaje (p. ej. "GF Glitch": canta gf y el script pone dad en idle): si dad
        // estaba en idle/dance y el script lo deja en la misma animación, se conserva el frame en vez de reiniciarla.
        var _preAnim:String = null;
        var _preFrame:Int = 0;
        if (character != null && note.noteType != null && note.noteType != "" && character.atlasSprite == null && character.animation.curAnim != null)
        {
            var _pn = character.animation.curAnim.name;
            if (_pn.indexOf("idle") == 0 || _pn.indexOf("dance") == 0) { _preAnim = _pn; _preFrame = character.animation.curAnim.curFrame; }
        }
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
                character.isSustaining = true;
                var sustainEnd = note.strumTime + (note.sustainLength > 0 ? note.sustainLength : Conductor.stepCrochet);
                if (note.gfNote) { if (sustainEnd > _gfSustainEnd)  _gfSustainEnd  = sustainEnd; }
                else             { if (sustainEnd > _dadSustainEnd) _dadSustainEnd = sustainEnd; }

                character.lastHit = Conductor.songPosition;

                var segAnimDir = Note.directionArray[MultikeyLayoutData.getSingDirectionIndex(this.keyCount, note.noteData)];
                var segAnimSuffix = segAnimDir.toUpperCase();
                var segAlt = getOppSingSuffix(note);
                if (note.noAnimation) { /* noAnimation (Psych): el script anima al personaje */ }
                else if (segAlt.length > 0 && character.animation.getByName("sing" + segAnimSuffix + segAlt) != null)
                    character.playAnim("sing" + segAnimSuffix + segAlt, true);
                else if (character.animation.getByName("sing" + segAnimSuffix) != null)
                    character.playAnim("sing" + segAnimSuffix, true);
                else if (character.animation.getByName(segAnimDir + "Sing") != null)
                    character.playAnim(segAnimDir + "Sing", true);

                var isLastSegment = (note.segmentIndex >= note.totalSegments - 1);
                if (!isLastSegment)
                {
                    // Quedan segmentos por llegar: lastHit ya actualizado evita que tryDance() vuelva a idle
                    // mientras el siguiente llegue dentro de singDuration steps.
                }
            }
            else
            {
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
                var altSuffix = getOppSingSuffix(note);
                if (altSuffix.length > 0 && character.animation.getByName("sing" + animSuffix + altSuffix) != null)
                    animToPlay = "sing" + animSuffix + altSuffix;
                else if (character.animation.getByName("sing" + animSuffix) != null)
                    animToPlay = "sing" + animSuffix;
                else if (character.animation.getByName(animDir + "Sing") != null)
                    animToPlay = animDir + "Sing";
                if (animToPlay != "" && !note.noAnimation) character.playAnim(animToPlay, true);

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

        if (!note.isSustainNote && !note.cnNoStrumGlow && opponentStrums != null && note.noteData < opponentStrums.length
            && opponentStrums.members[note.noteData] != null)
            opponentStrums.members[note.noteData].playAnim("confirm", true);

        if (!note.isSustainNote && !note.noteSplashDisabled && cachedNoteSplashes && opponentStrums != null
            && note.noteData < opponentStrums.length && !chimera.backend.PerformanceManager.isMinimal()
            && chimera.backend.NoteType.showSplash(note) && opponentStrums.members[note.noteData] != null
            && opponentStrums.members[note.noteData].visible && opponentStrums.members[note.noteData].alpha > 0.05)
            spawnNoteSplashOn(opponentStrums.members[note.noteData], note);

        #if HSCRIPT_ALLOWED
        HScriptManager.instance.callOnAllScriptsNote("opponentNoteHit", [
            notes != null ? notes.members.indexOf(note) : -1,
            Math.abs(note.noteData),
            note.noteType,
            note.isSustainNote
        ], note);
        ModScriptManager.callSongEvent("onOpponentNoteHit",
            [note.noteData, note.strumTime, note.noteType]);
        chimera.vslice.VSliceRuntime.noteEvent(note, true);
        #end
        if (_preAnim != null && character != null && character.animation.curAnim != null && character.animation.curAnim.name == _preAnim
            && character.animation.curAnim.curFrame < _preFrame && _preFrame < character.animation.curAnim.numFrames)
            character.animation.curAnim.curFrame = _preFrame;

        targetHealth -= 0.01;
        if (targetHealth < 0) targetHealth = 0;
        // El oponente no mata: si esta nota (drenado nativo o el opponentNoteHit de un script) baja la vida por debajo
        // del piso, queda en el piso (o donde estaba, si ya estaba más abajo por fallos).
        if (targetHealth < oppHealthBefore && targetHealth < OPP_DRAIN_FLOOR)
        {
            targetHealth = Math.min(oppHealthBefore, OPP_DRAIN_FLOOR);
            if (health < targetHealth) health = targetHealth;
        }
        var cnPack = chimera.codename.CnScriptPack.current;
        if (cnPack != null) cnPack.postNoteHit(cnHitEvent);
    }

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

    final keyboardPresses:Array<{code:flixel.input.keyboard.FlxKey, time:Float}> = [];
    final keyboardDown = new haxe.ds.IntMap<Bool>();

    function rememberKey(event:openfl.events.KeyboardEvent):Void
    {
        var code = @:privateAccess FlxG.keys.resolveKeyCode(event);
        if (keyboardDown.exists(code)) return;
        keyboardDown.set(code, true);
        if (!paused && subState == null && !inCutscene && !endingSong && !cpuControlled
            && _songMusicStarted && AudioManager.isMusicPlaying())
            keyboardPresses.push({code: code, time: ClientPrefs.preciseKeyboard ? AudioManager.getMusicTime() - Conductor.offset : Conductor.songPosition});
    }

    function forgetKey(event:openfl.events.KeyboardEvent):Void
    {
        keyboardDown.remove(@:privateAccess FlxG.keys.resolveKeyCode(event));
    }

    function clearKeyboard(event:openfl.events.Event):Void
    {
        keyboardPresses.resize(0);
        keyboardDown.clear();
    }

    function hasPendingTap(note:Note, window:Float):Bool
    {
        if (keyboardPresses.length == 0) return false;
        var binds = getNoteBind(note.noteData);
        if (binds == null) return false;
        for (press in keyboardPresses)
            if (binds.contains(press.code) && Math.abs(press.time - note.strumTime) <= window) return true;
        return false;
    }

    function dispatchTap(lane:Int, ?pressTime:Float):Void
    {
        if (GameplayCallbacks.onKeyPressPre(lane)) return;
        keyPressed(lane, pressTime);
        GameplayCallbacks.call("onKeyPress", [lane]);
    }

    function handleInput():Void
    {
        _codenameInputPressed = null;
        _codenameInputEvent = null;
        _codenameInputCancelled = false;
        var binds = _frameBinds;
        var inputKeys:Int = Std.int(Math.max(keyCount + extraColumns, playerStrums != null ? playerStrums.length : 0));
        binds.resize(inputKeys);
        for (i in 0...inputKeys) binds[i] = getNoteBind(i);

        var inputPressed:Array<Bool> = [], inputJustPressed:Array<Bool> = [], inputJustReleased:Array<Bool> = [];
        for (i in 0...inputKeys)
        {
            inputPressed.push((binds[i] != null && FlxG.keys.anyPressed(binds[i])) || _padCol(i, 1));
            var queued = false;
            if (binds[i] != null)
                for (press in keyboardPresses)
                    if (binds[i].contains(press.code)) { queued = true; break; }
            inputJustPressed.push(queued || (binds[i] != null && FlxG.keys.anyJustPressed(binds[i])) || _padCol(i, 0));
            inputJustReleased.push((binds[i] != null && FlxG.keys.anyJustReleased(binds[i])) || _padCol(i, 2));
        }
        var cnPack = chimera.codename.CnScriptPack.current;
        var cnInputEvent:chimera.codename.CnEvent = null;
        if (cnPack != null)
        {
            cnInputEvent = cnPack.inputUpdateEvent(inputPressed, inputJustPressed, inputJustReleased);
            _codenameInputEvent = cnInputEvent;
            if (cnInputEvent.cancelled)
            {
                _codenameInputCancelled = true;
                return;
            }
            var changedPressed:Dynamic = cnInputEvent.get("pressed");
            var changedJustPressed:Dynamic = cnInputEvent.get("justPressed");
            var changedJustReleased:Dynamic = cnInputEvent.get("justReleased");
            if (Std.isOfType(changedPressed, Array)) inputPressed = cast changedPressed;
            if (Std.isOfType(changedJustPressed, Array)) inputJustPressed = cast changedJustPressed;
            if (Std.isOfType(changedJustReleased, Array)) inputJustReleased = cast changedJustReleased;
            _codenameInputPressed = inputPressed;
        }

        for (i in 0...inputKeys)
        {
            var strum = playerStrums != null && i < playerStrums.length ? playerStrums.members[i] : null;
            if (strumInput(strum, "getJustPressed", i < inputJustPressed.length && inputJustPressed[i]))
            {
                var handledKeyboard = false;
                if (binds[i] != null)
                    for (press in keyboardPresses)
                    {
                        if (!binds[i].contains(press.code)) continue;
                        handledKeyboard = true;
                        dispatchTap(i, press.time);
                    }
                if (!handledKeyboard || _padCol(i, 0)) dispatchTap(i);
            }
        }
        for (i in 0...inputKeys)
        {
            var strum = playerStrums != null && i < playerStrums.length ? playerStrums.members[i] : null;
            if (strumInput(strum, "getJustReleased", i < inputJustReleased.length && inputJustReleased[i]))
            {
                if (GameplayCallbacks.onKeyReleasePre(i)) continue;

                if (!cpuControlled && playerStrums != null && i < playerStrums.length && playerStrums.members[i] != null)
                {
                    playerStrums.members[i].playAnim("static");
                    playerStrums.members[i].resetAnim = 0;
                }

                GameplayCallbacks.call("onKeyRelease", [i]);
            }
        }

        var _pad = FlxG.gamepads.firstActive;
        if (editorRecorder==null && modchartSession==null && (FlxG.keys.anyJustPressed(ClientPrefs.keyBinds["pause"]) || (_pad != null && _pad.justPressed.START)) && startedCountdown && !endingSong && !paused && !inCutscene && subState == null)
        {
            if (finishEditorTest()) return;
            // onPause se consulta antes de tocar countdown/audio/paused: Function_Stop cancela el pausado completo (Psych).
            var cnPause = new chimera.codename.CnEvent({substate: null});
            if (chimera.codename.CnScriptPack.current != null)
                try { chimera.codename.CnScriptPack.current.event("onGamePause", cnPause); }
                catch (e:Dynamic) { trace('[PlayState] onGamePause (Codename): $e'); }
            if (!cnPause.cancelled && !GameplayCallbacks.onPause())
            {
                if (countdownStep < 5)
                {
                    pausedDuringCountdown = true;
                    countdownStepPaused   = countdownStep;
                    cancelCountdownTimers();
                }
                AudioManager.pauseMusic();
                AudioManager.pauseVocals();
                freezeForPause();
                persistentUpdate = false;
                paused = true;
                openSubState(new chimera.substates.PauseSubState());
            }
        }

        // noReset (Psych) solo bloquea la tecla R, no Reiniciar de pausa/Game Over.
        if (editorRecorder==null && modchartSession==null && (FlxG.keys.anyJustPressed(ClientPrefs.keyBinds["reset"]) || (_pad != null && _pad.justPressed.BACK)) && !endingSong && !ClientPrefs.noReset)
            resetSong();

        if (FlxG.keys.justPressed.F11)
            ClientPrefs.toggleFullscreen();

        // Build de mod (MOD_BUILD en Project.xml): sin las teclas F de diagnóstico; F11 queda arriba.
        #if !MOD_BUILD
        if (FlxG.keys.justPressed.F10)
            PerfProfiler.toggle(camOther != null ? camOther : camHUD);
        if (FlxG.keys.justPressed.F7)
        {
            _drawPlainMode = !_drawPlainMode;
            trace('[PlayState] F7: dibujo simple ' + (_drawPlainMode ? "ACTIVADO" : "desactivado"));
        }

        // Diagnóstico de pantalla negra. F9 recorre: 0 todo, 1 sin filtros en camGame, 2 camHUD, 3 camOther, 4 ninguna.
        // F8 omite un filtro de camGame por vez (y vuelve a ninguno): si la imagen vuelve, el omitido es el culpable.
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

        #if HSCRIPT_ALLOWED
        if (FlxG.keys.justPressed.F5)
        {
            var reloaded = HScriptManager.instance.hotReloadChangedScripts();
            if (reloaded > 0)
                trace('[PlayState] Hot reload real: $reloaded script(s) recargado(s).');
        }
        #end
        #end
    }

    public var startOnTime:Float = 0;

    public function restartSong(?skipTransition:Bool = false):Void
    {
        resetSong();
    }

    // loadSong(name, difficultyNum) de Psych: cambia a otra canción del mismo mod sin pasar por Freeplay y sin el
    // guard de noReset/endingSong. Debe llamarse diferido: unloadAll() destruye el script que lo invocó.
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
            // El diálogo corre en DialogueSubState con el PlayState detenido (persistentUpdate = false).
            // Si la cutscene de video ya abrió el substate, el diálogo entra en el mismo.
            var sub = openCutsceneSub();
            sub.setBox(box, camHUD);
            box.finishThing = function() { sub.requestClose(); };
            _cutsceneThen = function() {
                psychDialogue = null;
                // Psych pone inCutscene=false dentro de startCountdown; acá startCountdown sale si sigue en true.
                inCutscene = false;
                if (atEnd) { if (_endSongProcessed) finishEndSongFlow(); else endSong(); }
                else startCountdown();
            };
            box.nextDialogueThing = function() { dialogueCount++; };
            box.skipDialogueThing = function() { GameplayCallbacks.onSkipDialogue(dialogueCount); };
        }
        else
        {
            trace('[PlayState] startDialogue: archivo de dialogo mal formado');
            startAndEnd();
        }
    }

    // Substate de cutscene (video previo + diálogo). Al abrirse congela timers/tweens/sonidos como la pausa; al
    // cerrarse los reanuda y corre _cutsceneThen (cuenta, endSong o nada si el script sigue la cutscene por su cuenta).
    var _cutsceneSub:chimera.substates.DialogueSubState = null;
    var _cutsceneThen:Void->Void = null;
    var _cutsceneThenDeferred:Void->Void = null;

    function openCutsceneSub():chimera.substates.DialogueSubState
    {
        if (_cutsceneSub != null) return _cutsceneSub;
        var sub = new chimera.substates.DialogueSubState();
        _cutsceneSub = sub;
        _dialoguePreloadIn = (videoCutscene != null || _videoBlockedCountdown) ? 0.4 : -1;
        sub.onTick = function(elapsed:Float) {
            tickVideoSkip(elapsed);
            if (_dialoguePreloadIn >= 0 && (_dialoguePreloadIn -= elapsed) < 0) preloadScriptDialogues();
        };
        sub.closeCallback = function() {
            if (_cutsceneSub == sub) _cutsceneSub = null;
            persistentUpdate = true;
            unfreezeAfterPause();
            // Se ejecuta en el próximo update del PlayState: en flixel 6 (FlxState.resetSubState) un openSubState dentro de
            // closeCallback deja _requestSubStateReset en true y el substate nuevo se cierra solo al frame siguiente.
            _cutsceneThenDeferred = _cutsceneThen;
            _cutsceneThen = null;
            if (_cutsceneThenDeferred == null && sub.closedByWatchdog)
            {
                psychDialogue = null;
                inCutscene = false;
                if (endingSong) { if (!_endSongProcessed) _cutsceneThenDeferred = endSong; else _cutsceneThenDeferred = finishEndSongFlow; }
                else if (!startedCountdown) _cutsceneThenDeferred = startCountdown;
            }
        };
        persistentUpdate = false;
        freezeForPause();
        openSubState(sub);
        return sub;
    }

    /**
     * Canción siguiente de la week: muestra "PRESIONA ESPACIO" antes de arrancar solo si no tiene video ni diálogo.
     * La espera va antes de todo el arranque; startCountdown durante la espera no hace nada.
     */
    function waitForStartThen(then:Void->Void, hasCutscene:Bool):Void
    {
        var wait = storyWaitForStart && isStoryMode && !hasCutscene && _cutsceneSub == null && videoCutscene == null && psychDialogue == null;
        storyWaitForStart = false;
        if (!wait) { then(); return; }
        _waitingStartKey = true;
        _startThen = then;
        var font = Paths.font("vcr.ttf");
        _startPrompt = new FlxText(0, FlxG.height * 0.45, FlxG.width, "PRESIONA ESPACIO PARA COMENZAR", 32);
        _startPrompt.setFormat(font != null ? font : "_sans", 32, FlxColor.WHITE, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        _startPrompt.borderSize = 2;
        _startPrompt.scrollFactor.set();
        _startPrompt.cameras = [camOther != null ? camOther : camHUD];
        add(_startPrompt);
        FlxTween.tween(_startPrompt, {alpha: 0.35}, 0.8, {type: flixel.tweens.FlxTweenType.PINGPONG});
    }

    var _startThen:Void->Void = null;

    /**
     * Scripts que hacen game.add(spr) y luego spr.destroy() sin remove dejan el objeto en members. Cada 2 s se quitan
     * los FlxSprite destruidos (exists=false y scale=null; kill() no pone scale en null: lo reciclable no se toca).
     */
    var _pruneTimer:Float = 0;
    var _crashCheckpointElapsed:Float = 0;
    function pruneDestroyedMembers():Void
    {
        var i = members.length;
        var n = 0;
        while (--i >= 0)
        {
            var b = members[i];
            if (b == null || b.exists) continue;
            if (Std.isOfType(b, FlxSprite) && (cast b:FlxSprite).scale == null) { members.splice(i, 1); n++; }
        }
        if (n > 0) length = members.length;
    }

    function tickStartPrompt():Void
    {
        if (!_waitingStartKey || !FlxG.keys.justPressed.SPACE) return;
        _waitingStartKey = false;
        if (_startPrompt != null)
        {
            FlxTween.cancelTweensOf(_startPrompt);
            remove(_startPrompt, true);
            _startPrompt.destroy();
            _startPrompt = null;
        }
        // Consume solo SPACE; reset() libera también teclas mantenidas y pierde inputs ajenos al aviso.
        var spaceKey = FlxG.keys.checkStatus(flixel.input.keyboard.FlxKey.SPACE, flixel.input.FlxInput.FlxInputState.JUST_PRESSED);
        if (spaceKey) FlxG.keys.checkStatus(flixel.input.keyboard.FlxKey.SPACE, flixel.input.FlxInput.FlxInputState.RELEASED);
        var then = _startThen;
        _startThen = null;
        if (then != null) then();
    }

    var _dialoguePreloadIn:Float = -1;
    static var _reStartDialogue:EReg = ~/startDialogue\s*\(\s*["']([^"']+)["']\s*(?:,\s*["']([^"']*)["'])?/g;

    function preloadScriptDialogues():Void
    {
        _dialoguePreloadIn = -1;
        #if HSCRIPT_ALLOWED
        try
        {
            var done = new Map<String, Bool>();
            HScriptManager.instance.forEachScriptSource(function(src:String) {
                var pos = 0;
                while (_reStartDialogue.matchSub(src, pos))
                {
                    var name = _reStartDialogue.matched(1);
                    var music:String = null;
                    try { music = _reStartDialogue.matched(2); } catch (e:Dynamic) {}
                    var mp = _reStartDialogue.matchedPos();
                    pos = mp.pos + mp.len;
                    if (done.exists(name)) continue;
                    done.set(name, true);
                    chimera.cutscenes.DialogueBox.preload(name, SONG != null ? SONG.song : "", music);
                }
            });
        }
        catch (e:Dynamic) { trace('[PlayState] precarga de diálogo: $e'); }
        #end
    }

    /** canSkip de startVideo(): mantener ENTER ~1 s salta la cutscene actual (Psych, VIDEOS_ALLOWED). */
    function tickVideoSkip(elapsed:Float):Void
    {
        if (videoCutscene == null) return;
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

    /** Primera pista Voices-<sufijo> que exista (sin caer a Voices.ogg). */
    function _vsVocals(field:String):Array<String>
    {
        var out:Array<String> = [];
        try
        {
            var v:Dynamic = Reflect.field(SONG, field);
            if (v != null) for (x in (v:Array<Dynamic>)) if (x != null) out.push(Std.string(x));
        }
        catch (e:Dynamic) {}
        return out;
    }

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

    public function beginModchartPreview():Void
    {
        previewTimedEvents = timedEvents.copy();
    }

    public function seekModchartPreview(ms:Float):Void
    {
        var rewind = ms < Conductor.songPosition;
        for (note in notes.members.copy())
        {
            if (note == null || (!rewind && note.strumTime >= ms)) continue;
            notes.remove(note, true);
            returnNote(note);
        }
        if (rewind)
        {
            for (note in unspawnNotes) returnNote(note);
            generateSong(true);
            if (chimera.codename.CnScriptPack.current != null)
                chimera.codename.CnScriptPack.current.noteCreation(unspawnNotes);
        }
        setSongTime(ms);
        clearNotesBefore(ms);
        if (previewTimedEvents != null) timedEvents = previewTimedEvents.filter(ev -> ev.time >= ms);
        spawnNotes();
        updateNotes(0, true);
    }

    var _resetting:Bool = false;
    public function resetSong():Void
    {
        if (_resetting) return;
        _resetting = true;
        trace('[PlayState] Reiniciando canción "${SONG != null ? SONG.song : "?"}"');
        AudioManager.stopMusic();
        AudioManager.stopVocals();
        cancelCountdownTimers();

        totalAccuracyWeight = 0; maxCombo = 0;
        sickCount = 0; goodCount = 0; badCount = 0; shitCount = 0;
        updateStatsDisplay();

        // Misma limpieza completa que endSong(). Cada paso va protegido: una excepción (onDestroy de un script,
        // shader roto) cortaría resetSong antes de loadAndSwitch.
        try { HScriptManager.instance.unloadAll(); } catch (e:Dynamic) { trace('[PlayState] resetSong unloadAll: $e'); }
        try { chimera.backend.ParticleManager.clearAll(); } catch (e:Dynamic) {}
        try { if (scriptedShaderManager != null) { scriptedShaderManager.clearAll(); scriptedShaderManager = null; } } catch (e:Dynamic) { scriptedShaderManager = null; }
        try { if (modManager != null) { modManager.destroy(); modManager = null; } } catch (e:Dynamic) { modManager = null; }

        // Como FunkinCache de Codename: la caché pasa a la segunda capa antes de cargar, para reutilizar
        // assets compartidos (fondo del stage, íconos) sin releerlos del disco.
        try { chimera.backend.CacheManager.moveToSecondLayer(); } catch (e:Dynamic) { trace('[PlayState] resetSong caché: $e'); }

        var songLower = SONG.song.toLowerCase();
        var currentModDir = chimera.backend.ModContext.activeModDir;
        var reloaded:SwagSong = null;
        try { reloaded = Song.loadFromJson(songLower + CoolUtil.getDifficultyFilePath(storyDifficulty), songLower, currentModDir); }
        catch (e:Dynamic) { trace('[PlayState] resetSong: error releyendo el chart: $e'); }
        if (reloaded != null) PlayState.SONG = reloaded;
        LoadingState.isRestart = true;
        LoadingState.releaseSwitchLock();
        LoadingState.loadAndSwitch(PlayState.SONG, currentModDir);
    }

    function keyPressed(key:Int, ?pressTime:Float):Void
    {
        if (cpuControlled) return;

        if (playerStrums != null && key < playerStrums.length && playerStrums.members[key] != null)
        {
            var pSpr = playerStrums.members[key];
            if (pSpr.animation.curAnim == null || pSpr.animation.curAnim.name != "confirm")
            {
                pSpr.playAnim("pressed");
                pSpr.resetAnim = 0;
            }
        }

        var judgedTime = pressTime == null ? Conductor.songPosition : pressTime;
        var maxWindow = Note.hitWindow[0] * playbackRate;
        var candidate:Note = null;
        if (notes != null)
            for (n in notes.members)
            {
                if (n == null || !n.alive || !n.exists || !n.mustPress || n.noteData != key || n.wasHit || n.isSustainNote
                    || (pressTime == null && n.tooLate) || Math.abs(n.strumTime - judgedTime) > maxWindow) continue;
                if (candidate == null || (candidate.lowPriority && !n.lowPriority)
                    || (candidate.lowPriority == n.lowPriority && n.strumTime < candidate.strumTime))
                    candidate = n;
            }
        if (candidate != null)
        {
            noteHit(candidate, pressTime);
        }
        else if (!ClientPrefs.ghostTapping)
        {
            noteMiss(null);
            GameplayCallbacks.noteMissPress(key);
        }
        else GameplayCallbacks.onGhostTap(key);
    }

    /**
     * Sufijo de canto ("" | "-alt" | custom): note.animSuffix (section.altAnim en notas del oponente, heredado por
     * sustains, o scripts) y noteType "Alt Animation". Psych: la sección actual altAnim (no gfSection) fuerza "-alt".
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

    function noteHit(note:Note, ?pressTime:Float):Void
    {
        if (note.wasHit) return;

        // goodNoteHitPre (Psych): corre antes de marcar la nota y de todo el housekeeping; Function_Stop lo cancela y
        // la nota queda viva sin marcar. En un sustain puede repetirse cada frame. noteMiss/noteMissPress no son cancelables.
        if (GameplayCallbacks.goodNoteHitPre(notes != null ? notes.members.indexOf(note) : -1, Math.round(Math.abs(note.noteData)), note.noteType, note.isSustainNote, note))
            return;

        note.wasHit = true;
        var cnHitEvent = applyCodenameHit(note, true);
        function fireCodenamePostNoteHit():Void
        {
            var pack = chimera.codename.CnScriptPack.current;
            if (pack != null) pack.postNoteHit(cnHitEvent);
        }
        if (note.isSustainNote && !note.hitCausesMiss) holdSplashOn(note);

        // goodNoteHit/onHit se despacha al final del hit, como Psych, para que el playAnim/setProperty de un script no sea
        // pisado por la animación de canto. Los caminos que salen antes (ignoreNote / hitCausesMiss) lo disparan al salir.
        function fireGoodNoteHit():Void
        {
            #if HSCRIPT_ALLOWED
            var isSusReal:Bool = note.isSustainNote;
            var leDataReal:Int = Math.round(Math.abs(note.noteData));
            var leTypeReal:String = note.noteType;
            var membersIdxReal:Int = notes != null ? notes.members.indexOf(note) : -1;
            HScriptManager.instance.callOnAllScriptsNote("goodNoteHit", [membersIdxReal, leDataReal, leTypeReal, isSusReal], note);
            chimera.vslice.VSliceRuntime.noteEvent(note, true);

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

        // Psych: nota de daño tocada = noteMiss; una sola penalización (missHealth) y los scripts reciben noteMiss.
        // Va antes de ignoreNote: en Psych ignoreNote solo evita el miss al dejar pasar la nota.
        if (note.hitCausesMiss)
        {
            AudioManager.muteVocalsAfterMiss();
            var hitCausesMissHealth:Float = (note.missHealth != null) ? note.missHealth : 0.0475;
            targetHealth -= hitCausesMissHealth * ClientPrefs.getGameplaySetting("healthloss", 1.0);
            if (targetHealth < 0) targetHealth = 0;
            if (combo > maxCombo) maxCombo = combo;
            songMisses++; combo = 0;
            if (boyfriend != null)
            {
                var hitCausesMissDir = Note.directionArray[MultikeyLayoutData.getSingDirectionIndex(this.keyCount, note.noteData)];
                var hitCausesMissAnim = boyfriend.resolveMissAnim(hitCausesMissDir);
                if (hitCausesMissAnim != null) boyfriend.playAnim(hitCausesMissAnim, true);
            }
            #if HSCRIPT_ALLOWED
            HScriptManager.instance.callOnAllScriptsNote("noteMiss", [
                notes != null ? notes.members.indexOf(note) : -1,
                Math.round(Math.abs(note.noteData)),
                note.noteType,
                note.isSustainNote
            ], note);
            chimera.vslice.VSliceRuntime.noteEvent(note, false);
            if (note.noteType != null && note.noteType != "")
            {
                var hcmScriptId = "notetype_" + HScriptManager.sanitizeScriptId(note.noteType);
                if (HScriptManager.instance.isActive(hcmScriptId))
                {
                    try { HScriptManager.instance.call(hcmScriptId, "onHit", [note, boyfriend]); }
                    catch (e:Dynamic) { trace('[PlayState] Error en onHit de tipo ${note.noteType}: $e'); }
                }
            }
            #end
            updateScore(true); updateStatsDisplay();
            fireCodenamePostNoteHit();
            if (!note.isSustainNote)
            {
                notes.remove(note, true);
                returnNote(note);
            }
            return;
        }

        AudioManager.restoreVocalsAfterHit();

        // ignoreNote: el note type maneja su scoring/animación (ya recibió onHit); no suma score/combo ni canta.
        if (note.ignoreNote)
        {
            fireGoodNoteHit();
            fireCodenamePostNoteHit();
            if (!note.isSustainNote) returnNote(note);
            return;
        }

        var diff:Float = Math.abs(note.strumTime - (pressTime == null ? Conductor.songPosition : pressTime)) / playbackRate;
        var rating:RatingData = ratingsData[ratingsData.length - 1];
        var ratingName:String = "shit";
        for (r in ratingsData)
            if (diff <= r.hitWindow) { rating = r; ratingName = r.name; break; }

        var hitGain = note.hitHealth != null ? note.hitHealth : rating.healthGain;
        if (note.isSustainNote && note.hitHealth == null && note.segmentLengthMs > 0)
            hitGain *= note.segmentLengthMs / 125.0;
        targetHealth += hitGain * ClientPrefs.getGameplaySetting("healthgain", 1.0);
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
            if (!notesOnlyHud()) popUpScore(note, rating, ratingName);
            PerfProfiler.end(PerfProfiler.POPUP);

            if (cachedCameraZoomOnBeat)
            {
                targetZoom = defaultCamZoom + 0.03;
                zoomLerp = 0.15;
            }
        }

        // Psych goodNoteHit: una nota del jugador con gfNote ("GF Sing" / gfSection) la canta GF, no BF.
        var singer:Character = (note.gfNote && gf != null) ? gf : boyfriend;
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

        // Fuera del bloque !note.noAnimation: applyBuiltIn() deja noAnimation=true en las notas "Hey!".
        // Fuerza "hey" en boyfriend, con fallback a "cheer" de GF.
        if (boyfriend != null && !note.isSustainNote && chimera.backend.NoteType.isHeyNoteType(note))
        {
            if (boyfriend.hasAnimation("hey"))
                boyfriend.playAnim("hey", true);
            else if (gf != null && gf.hasAnimation("cheer"))
                gf.playAnim("cheer", true);
        }

        if (!note.cnNoStrumGlow && playerStrums != null && note.noteData < playerStrums.length && playerStrums.members[note.noteData] != null)
        {
            // Psych: jugador -> 'confirm' hasta soltar la tecla; botplay -> vuelve a 'static' tras stepCrochet*1.25.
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
        fireCodenamePostNoteHit();
    }

    function applyCodenameHit(note:Note, player:Bool):chimera.codename.CnEvent
    {
        var pack = chimera.codename.CnScriptPack.current;
        if (pack == null || note == null) return null;
        var ev = pack.noteHitEvent(note, player);
        if (ev == null) return null;
        var hg:Dynamic = ev.get("healthGain");
        if (hg != null && hg != chimera.codename.CnScriptPack.HIT_SENTINEL && player) note.hitHealth = hg;
        var suf:Dynamic = ev.get("animSuffix");
        if (suf != null) note.animSuffix = Std.string(suf);
        if (ev.animCancelled || ev.cancelled) note.noAnimation = true;
        note.cnNoStrumGlow = ev.strumGlowCancelled;
        return ev;
    }

    /** onPlayerMiss de Codename. true = el script canceló el miss (nota "avoid"). */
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

        // note.missHealth si el note type lo define; si no, 0.0475 (default de Psych).
        var missHealthAmount:Float = (note != null && note.missHealth != null) ? note.missHealth : 0.0475;
        if (note != null && note.isSustainNote && note.missHealth == null && note.segmentLengthMs > 0)
            missHealthAmount *= note.segmentLengthMs / 125.0;
        targetHealth -= missHealthAmount * ClientPrefs.getGameplaySetting("healthloss", 1.0);
        if (targetHealth < 0) targetHealth = 0;
        if (ClientPrefs.getGameplaySetting("instakill", false) == true && !practiceMode) targetHealth = 0;
        // Psych 0.6.3: cada pieza de sustain perdida cuenta como fallo (songMisses++ por pieza).
        if (note != null) songMisses++;

        var dir:Int = (note != null) ? MultikeyLayoutData.getSingDirectionIndex(this.keyCount, note.noteData) : 0;
        if (boyfriend != null && (note == null || !note.noMissAnimation))
        {
            var dirName = Note.directionArray[dir];
            // Psych noteMiss: con gfNote la animación de miss la hace GF.
            var missChar:Character = (note != null && note.gfNote && gf != null) ? gf : boyfriend;
            var resolvedMissAnim = missChar.resolveMissAnim(dirName);
            if (resolvedMissAnim != null)
                missChar.playAnim(resolvedMissAnim, true);
        }

        AudioManager.muteVocalsAfterMiss();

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

        // Psych: noteMiss se despacha tras restar salud y animar/sonar el miss, así el script puede pisarlos.
        #if HSCRIPT_ALLOWED
        if (note != null)
        {
            HScriptManager.instance.callOnAllScriptsNote("noteMiss", [
                notes != null ? notes.members.indexOf(note) : -1,
                note.noteData,
                note.noteType,
                note.isSustainNote
            ], note);
            chimera.vslice.VSliceRuntime.noteEvent(note, false);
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
    }

    var _psychNumsChecked:Bool = false;
    var _vocalsCheckT:Float = 0;
    var _psychNumsAvailable:Bool = false;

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
     * Popup de rating de Psych 0.7 (popUpScore): imagen + números de combo en camHUD, debajo de strumLineNotes.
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
            ratingSpr.acceleration.y = 550 * playbackRate * playbackRate;
            ratingSpr.velocity.y -= FlxG.random.int(140, 175) * playbackRate;
            ratingSpr.velocity.x -= FlxG.random.int(0, 10) * playbackRate;
            ratingSpr.visible = !ClientPrefs.hideHud;
            ratingSpr.x += offAt(0);
            ratingSpr.y -= offAt(1);
            ratingSpr.antialiasing = antialias;
            ratingSpr.setGraphicSize(Std.int(ratingSpr.width * (isPixelStage ? 6 * 0.85 : 0.7)));
            ratingSpr.updateHitbox();
            if (insertAt >= 0) insert(insertAt, ratingSpr); else add(ratingSpr);
            FlxTween.tween(ratingSpr, {alpha: 0}, 0.2 / playbackRate, {
                startDelay: Conductor.crochet * 0.001 / playbackRate,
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
                    numScore.acceleration.y = FlxG.random.int(200, 300) * playbackRate * playbackRate;
                    numScore.velocity.y -= FlxG.random.int(140, 160) * playbackRate;
                    numScore.velocity.x = FlxG.random.float(-5, 5) * playbackRate;
                    numScore.visible = !ClientPrefs.hideHud;
                    numScore.antialiasing = antialias;
                    var at:Int = (strumLineNotes != null) ? members.indexOf(strumLineNotes) : -1;
                    if (at >= 0) insert(at, numScore); else add(numScore);
                    FlxTween.tween(numScore, {alpha: 0}, 0.2 / playbackRate, {
                        startDelay: Conductor.crochet * 0.002 / playbackRate,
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

            switch (ClientPrefs.ratingPosition)
            {
                case "left":  popupText.x -= FlxG.width * 0.28;
                case "right": popupText.x += FlxG.width * 0.28;
                default:
            }

            popupText.x -= 40 + ClientPrefs.comboOffset[0];
            popupText.y -= 60 + ClientPrefs.comboOffset[1];

            FlxTween.tween(popupText.scale, {x: 1.2, y: 1.2}, 0.09, {ease: FlxEase.backOut});
            FlxTween.tween(popupText, {alpha: 0, y: popupText.y - 60}, 0.12, {
                startDelay: 0.09, ease: FlxEase.cubeIn,
                onComplete: function(_) { popupText.visible = false; popupText.scale.set(1, 1); popupText.alpha = 1; }
            });
        }

        if (!note.isSustainNote && !note.noteSplashDisabled && cachedNoteSplashes && ratingName == "sick" && !chimera.backend.PerformanceManager.isMinimal() && chimera.backend.NoteType.showSplash(note))
            spawnNoteSplashOn(playerStrums.members[note.noteData], note);
    }

    // Splash genérico (note.png) mientras se sostiene una nota larga: uno por columna, se desvanece sin piezas nuevas.
    var _holdSplashes:Map<Int, FlxSprite> = new Map();
    var _holdSplashLast:Map<Int, Float> = new Map();
    var _holdSplashBase:Map<Int, Float> = new Map();

    inline function strumCenterX(strum:StrumNote):Float
        return (keyCount != 4) ? strum.x + strum.baseFrameWidth * 0.5 : strum.x + strum.width / 2 + 30;
    inline function strumCenterY(strum:StrumNote):Float
        return (keyCount != 4) ? strum.y + strum.baseFrameHeight * 0.5 : strum.y + strum.height / 2 + 30;

    // Hold covers del notestyle V-Slice (SONG.vsliceHoldCovers): start -> hold en bucle -> end al soltar.
    var _vsCovers:Map<Int, {spr:FlxSprite, last:Float, ending:Bool}> = new Map();
    static final VS_DIRS:Array<String> = ["left", "down", "up", "right"];

    function vsCoverOn(note:Note):Bool
    {
        var cfg:Dynamic = Reflect.field(SONG, "vsliceHoldCovers");
        if (notesOnlyHud() || cfg == null || !note.mustPress || note.noteSplashDisabled || chimera.backend.PerformanceManager.isMinimal()) return false;
        if (playerStrums == null || note.noteData < 0 || note.noteData >= playerStrums.length) return false;
        var col:Int = note.noteData;
        var d:Dynamic = Reflect.field(cfg, VS_DIRS[Note.skinData(col) % 4]);
        if (d == null) return false;
        var strum = playerStrums.members[col];
        if (strum == null || !strum.visible) return true; // tiene skin de cover: no usar el genérico
        var cur = _vsCovers.get(col);
        if (cur != null && cur.spr.exists && !cur.ending) { cur.last = Conductor.songPosition; return true; }
        var atlas = Paths.getSparrowAtlas(d.asset);
        if (atlas == null) return false;
        var sp = new FlxSprite();
        sp.frames = atlas;
        sp.antialiasing = ClientPrefs.globalAntialiasing;
        sp.animation.addByPrefix("start", d.start, 24, false);
        sp.animation.addByPrefix("hold", d.hold, 24, true);
        if (d.end != null) sp.animation.addByPrefix("end", d.end, 24, false);
        if (sp.animation.getByName("start") == null && sp.animation.getByName("hold") == null) { sp.destroy(); return false; }
        var st = {spr: sp, last: Conductor.songPosition, ending: false};
        sp.animation.onFinish.add(function(n:String) {
            if (n == "start" && sp.animation.getByName("hold") != null) sp.animation.play("hold", true);
            else if (n == "end") { _vsCovers.remove(col); remove(sp, true); sp.destroy(); }
        });
        sp.animation.play(sp.animation.getByName("start") != null ? "start" : "hold", true);
        sp.cameras = [camHUD];
        add(sp);
        _vsCovers.set(col, st);
        return true;
    }

    function updateVsCovers():Void
    {
        for (col in [for (k in _vsCovers.keys()) k])
        {
            var st = _vsCovers.get(col);
            if (st == null || !st.spr.exists) { _vsCovers.remove(col); continue; }
            var strum = (playerStrums != null && col < playerStrums.length) ? playerStrums.members[col] : null;
            if (strum == null) { _vsCovers.remove(col); remove(st.spr, true); st.spr.destroy(); continue; }
            var sp = st.spr;
            if (!st.ending && Conductor.songPosition - st.last > Conductor.stepCrochet * 1.6)
            {
                st.ending = true;
                if (sp.animation.getByName("end") != null) sp.animation.play("end", true);
                else { _vsCovers.remove(col); remove(sp, true); sp.destroy(); continue; }
            }
            var cfg:Dynamic = Reflect.field(Reflect.field(SONG, "vsliceHoldCovers"), VS_DIRS[Note.skinData(col) % 4]);
            sp.x = strumCenterX(strum) - sp.frameWidth / 2 + (cfg != null ? cfg.ox : 0);
            sp.y = strumCenterY(strum) - sp.frameHeight / 2 + (cfg != null ? cfg.oy : 0);
            sp.alpha = strum.alpha;
        }
    }

    function holdSplashOn(note:Note):Void
    {
        if (splashesOff()) return;
        if (vsCoverOn(note)) return;
        if (notesOnlyHud() || !note.mustPress || note.noteSplashDisabled || !cachedNoteSplashes || splashGraphic == null) return;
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
            splashOwner.set(sp, strum); // El hold splash sigue la perspectiva del modchart de su strum.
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
            var base:Float = _holdSplashBase.exists(col) ? _holdSplashBase.get(col) : sp.scale.x;
            var k:Float = 1 + 0.06 * Math.sin(Conductor.songPosition / 40);
            sp.scale.set(base * k, base * k);
            sp.x = strumCenterX(strum) - sp.width / 2;
            sp.y = strumCenterY(strum) - sp.height / 2;
        }
    }

    /**
     * Splash de una nota sobre su strum (jugador u oponente): el de Psych animado si hay skin válido; si no, el
     * genérico de Chimera (note.png), que crece, salta unos píxeles y cae el doble mientras se desvanece.
     */
    function spawnNoteSplashOn(strum:StrumNote, note:Note):Void
    {
        if (strum == null || note == null || splashesOff()) return;
        var pSkin:String = (note.noteSplashTexture != null && _isPsychSplashSkin(note.noteSplashTexture)) ? note.noteSplashTexture : psychSplashSkin;
        if (pSkin != null && _spawnPsychSplash(strum, note.noteData, pSkin)) return;
        if (splashGraphic == null) return;

        var splash = getSplashSprite();
        splash.loadGraphic(splashGraphic);
        // 112% del strum (0.8 * 1.4). La animación escala en proporción a esta base.
        splash.setGraphicSize(Std.int(strum.width * 0.8 * 1.4), Std.int(strum.height * 0.8 * 1.4));
        var baseScaleX = splash.scale.x;
        var baseScaleY = splash.scale.y;
        splash.updateHitbox();
        splash.x = strumCenterX(strum) - splash.width / 2;
        splash.y = strumCenterY(strum) - splash.height / 2;
        splashOwner.set(splash, strum);

        var angleMap:Array<Float> = [-90, 180, 0, 90];
        var startAngle:Float = angleMap[Note.skinData(note.noteData)] + strum.visualAngle;
        splash.angle = startAngle;
        splash.scale.set(baseScaleX * 0.5, baseScaleY * 0.5);
        splash.alpha = 1;
        splash.visible = true;
        splash.exists = true;

        var follow = followStrum(splash, strum);
        follow.fallback = true;
        follow.baseSX = baseScaleX;
        follow.baseSY = baseScaleY;
        follow.startAngle = startAngle;
        follow.jump = strum.height * 0.12;
    }

    public var ratingName:String = "?";
    public var ratingFC:String = "";
    public var ratingPercent:Float = 0;
    static var ratingStuff:Array<Array<Dynamic>> = [
        ["You Suck!", 0.2], ["Shit", 0.4], ["Bad", 0.5], ["Bruh", 0.6], ["Meh", 0.69],
        ["Nice", 0.7], ["Good", 0.8], ["Great", 0.9], ["Sick!", 1], ["Perfect!!", 1]
    ];

    // Psych: updateScore(miss) = RecalculateRating + updateScoreText + callbacks (onRecalculateRating antes del
    // texto, onUpdateScore después). _inScoreUpdate evita la recursión si un script llama addScore/setScore ahí.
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

        // Psych RecalculateRating: si onRecalculateRating devuelve Function_Stop no se calculan
        // ratingPercent/ratingName/ratingFC; quedan a cargo del mod.
        if (!nested)
        {
            _inScoreUpdate = true;
            if (!GameplayCallbacks.onRecalculateRating())
                recalculateRatingValues();
            _inScoreUpdate = false;
        }
        else
        {
            // Llamada reentrante: no se vuelve a disparar onRecalculateRating (evita recursión), pero el rating se recalcula.
            recalculateRatingValues();
        }

        GameplayCallbacks.setGlobal("hits", songHits);
        GameplayCallbacks.setGlobal("rating", ratingPercent);
        GameplayCallbacks.setGlobal("ratingName", ratingName);
        GameplayCallbacks.setGlobal("ratingFC", ratingFC);

        if (!nested)
        {
            _inScoreUpdate = true;
            // Psych updateScore: preUpdateScore con Function_Stop cancela el texto y onUpdateScore.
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

    /** Psych doDeathCheck: scripts hacen game.health = 0 y llaman game.doDeathCheck(). Devuelve true si abrió el game over. */
    public function doDeathCheck(skipHealthCheck:Bool = false):Bool
    {
        if (health <= 0.01) targetHealth = 0;
        var wasPaused = paused;
        checkDeath();
        return paused && !wasPaused;
    }

    function checkDeath():Void
    {
        // Se compara targetHealth (daño inmediato), no health: el lerp visual nunca llega exactamente a 0.
        if (targetHealth <= 0.01 && !practiceMode && !cpuControlled)
        {
            if (finishEditorTest()) return;
            // Psych doDeathCheck: onGameOver con Function_Stop cancela el game over por defecto (pausa, audio, substate).
            if (GameplayCallbacks.onGameOver()) return;

            var cnMid = boyfriend != null ? boyfriend.getMidpoint() : null;
            var cnGameOver = new chimera.codename.CnEvent({
                x: cnMid != null ? cnMid.x : FlxG.width * 0.5,
                y: cnMid != null ? cnMid.y : FlxG.height * 0.5,
                character: boyfriend,
                deathCharID: boyfriend != null ? boyfriend.curCharacter : "bf",
                isPlayer: true,
                gameOverSong: chimera.substates.GameOverSubState.loopSoundName,
                lossSFX: chimera.substates.GameOverSubState.deathSoundName,
                retrySFX: chimera.substates.GameOverSubState.endSoundName
            });
            if (cnMid != null) cnMid.put();
            var cnPack = chimera.codename.CnScriptPack.current;
            if (cnPack != null)
            {
                try { cnPack.event("onGameOver", cnGameOver); }
                catch (e:Dynamic) { trace('[PlayState] onGameOver (Codename): $e'); }
                if (cnGameOver.cancelled) return;
            }

            health           = 0;
            targetHealth     = 0;
            persistentUpdate = false;
            paused           = true;

            Highscore.recordGameOver();

            AudioManager.pauseMusic();
            AudioManager.pauseVocals();
            cancelCountdownTimers();
            FlxG.sound.list.forEach(function(s) { if (s != null) s.stop(); });

            var rawBfX:Dynamic = cnGameOver.get("x");
            var rawBfY:Dynamic = cnGameOver.get("y");
            var bfX:Float = rawBfX != null ? Std.parseFloat(Std.string(rawBfX)) : Math.NaN;
            var bfY:Float = rawBfY != null ? Std.parseFloat(Std.string(rawBfY)) : Math.NaN;
            if (Math.isNaN(bfX) || !Math.isFinite(bfX)) bfX = FlxG.width * 0.5;
            if (Math.isNaN(bfY) || !Math.isFinite(bfY)) bfY = FlxG.height * 0.5;

            var cnDeathId:Dynamic = cnGameOver.get("deathCharID");
            var cnGameOverSong:Dynamic = cnGameOver.get("gameOverSong");
            var cnLossSfx:Dynamic = cnGameOver.get("lossSFX");
            var cnRetrySfx:Dynamic = cnGameOver.get("retrySFX");
            if (cnDeathId != null) chimera.substates.GameOverSubState.characterName = Std.string(cnDeathId);
            if (cnGameOverSong != null && Std.string(cnGameOverSong).length > 0) chimera.substates.GameOverSubState.loopSoundName = Std.string(cnGameOverSong);
            if (cnLossSfx != null && Std.string(cnLossSfx).length > 0) chimera.substates.GameOverSubState.deathSoundName = Std.string(cnLossSfx);
            if (cnRetrySfx != null && Std.string(cnRetrySfx).length > 0) chimera.substates.GameOverSubState.endSoundName = Std.string(cnRetrySfx);

            if (camGame  != null) camGame.filters  = [];
            if (camHUD   != null) camHUD.filters   = [];
            if (camOther != null) camOther.filters  = [];
            currentShaderId = "";
            chimera.backend.CoreLayer.remove();

            openSubState(new chimera.substates.GameOverSubState(bfX, bfY, camGame));
            if (cnPack != null)
                try { cnPack.event("onPostGameOver", cnGameOver); }
                catch (e:Dynamic) { trace('[PlayState] onPostGameOver (Codename): $e'); }
        }
    }

    public function reapplyGameShader():Void
    {
        chimera.backend.CoreLayer.ensure();
        if (currentShaderId != null && currentShaderId.length > 0)
        {
            applyShaderToCamera(camGame);
            applyShaderToCamera(camHUD);
            applyShaderToCamera(camOther);
        }
    }

    /**
     * Psych (openSubState con paused): se detienen los timers, tweens y sonidos de scripts activos.
     * Solo se reanudan los detenidos acá (los que cree el menú de pausa no se tocan).
     */
    var _frozenTimers:Array<FlxTimer> = [];
    var _frozenTweens:Array<FlxTween> = [];
    var _frozenSounds:Array<flixel.sound.FlxSound> = [];
    function freezeForPause():Void
    {
        _frozenTimers = [];
        _frozenTweens = [];
        _frozenSounds = [];
        try { FlxTimer.globalManager.forEach(function(t:FlxTimer) { if (t != null && t.active && !t.finished) { t.active = false; _frozenTimers.push(t); } }); } catch (e:Dynamic) {}
        try { FlxTween.globalManager.forEach(function(t:FlxTween) { if (t != null && t.active && !t.finished) { t.active = false; _frozenTweens.push(t); } }); } catch (e:Dynamic) {}
        try
        {
            FlxG.sound.list.forEachAlive(function(snd:flixel.sound.FlxSound) {
                if (snd != null && snd.playing && snd != FlxG.sound.music) { snd.pause(); _frozenSounds.push(snd); }
            });
        }
        catch (e:Dynamic) {}
    }
    function unfreezeAfterPause():Void
    {
        for (t in _frozenTimers) if (t != null && !t.finished) t.active = true;
        for (t in _frozenTweens) if (t != null && !t.finished) t.active = true;
        for (snd in _frozenSounds) if (snd != null && snd.exists) try { snd.resume(); } catch (e:Dynamic) {}
        _frozenTimers = [];
        _frozenTweens = [];
        _frozenSounds = [];
    }

    public function resumeAfterPause():Void
    {
        unfreezeAfterPause();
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
     * Psych startCharacterPos(char, gfCheck) para personajes extra creados por scripts. Character.loadCharacter
     * ya suma positionArray (Psych lo suma acá), así que solo se aplica el caso gfCheck.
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
        // Baile por beat; tryDance() (por frame) solo vuelve a idle tras cantar.
        // Intervalo de Psych: beat % danceEveryNumBeats (gf: gfSpeed * danceEveryNumBeats).
        if (gf != null && _bopCharacter(gf, beat, Std.int(Math.max(1, Math.round(Math.max(gfSpeed, 1) * gf.danceEveryNumBeats)))))
            gf.dance();

        if (dad != null && _bopCharacter(dad, beat, _characterBeatInterval(dad))) dad.dance();

        if (boyfriend != null && _bopCharacter(boyfriend, beat, _characterBeatInterval(boyfriend))) boyfriend.dance();

        for (list in extraCharacters) for (c in list)
            if (c != null && _bopCharacter(c, beat, _characterBeatInterval(c)))
                c.dance();
    }

    /** Codename beatInterval si lo trae; si no, danceEveryNumBeats de Psych. */
    inline function _characterBeatInterval(c:Character):Int
    {
        return c.cnBeatInterval > 0 ? c.cnBeatInterval : c.danceEveryNumBeats;
    }

    function _bopCharacter(c:Character, beat:Int, interval:Int):Bool
    {
        if (c == null || c.skipDance || c.debugMode || c.isSustaining) return false;
        var curAnim = c.animation.curAnim;
        if (c.specialAnim)
        {
            // Un idle/baile no es una acción que deba bloquear el siguiente beat.
            var activeName = curAnim != null ? curAnim.name.toLowerCase() : "";
            var passivePose = activeName.startsWith("idle") || activeName.startsWith("dance");
            // Recupera flags obsoletos y loops de un solo frame que quedaron como pose actual.
            if (curAnim == null || passivePose || (curAnim.finished && !curAnim.looped)) c.specialAnim = false;
            else if (curAnim.looped && curAnim.numFrames <= 1) c.specialAnim = false;
            else return false;
        }
        // Una pose de canto acabada o pausada puede quedar fija si el callback de fin no llevó al idle;
        // solo se protege el canto que aún se reproduce. Los sustains ya salen por la guarda superior.
        if (curAnim != null && Character.isSingAnimNamePublic(curAnim.name) && !curAnim.finished && !curAnim.paused) return false;
        interval = Std.int(Math.max(1, interval));
        return beat % interval == 0;
    }

    override public function beatHit():Void
    {
        super.beatHit();
        characterBopper(curBeat);

        var zoomFreq:Int = Math.round(camZoomingFrequency);
        if (psychCompatHud)
        {
            // Psych beatHit: bop directo sobre camGame/camHUD (tope 1.35); el lerp de update lo devuelve.
            if (!scriptedCamera() && cachedCameraZoomOnBeat && camZooming && camGame != null && camGame.zoom < 1.35 && zoomFreq > 0 && curBeat % zoomFreq == 0)
            {
                camGame.zoom += 0.015 * camZoomingMult;
                if (camHUD != null) camHUD.zoom += 0.03 * camZoomingMult;
            }
        }
        else if (!scriptedCamera() && cachedCameraZoomOnBeat && camZooming && camZoomingMult > 0 && zoomFreq > 0 && curBeat % zoomFreq == 0)
        {
            targetZoom = defaultCamZoom + 0.03 * camZoomingMult;
            zoomLerp = 0.15;
        }

        if (iconP1 != null) iconP1.bop();
        if (iconP2 != null) iconP2.bop();

        #if HSCRIPT_ALLOWED
        // Psych: setOnScripts('curBeat') va antes del callback.
        HScriptManager.instance.setOnScriptsFiltered("curBeat", curBeat, 1);
        ModScriptManager.callSongEvent("onBeatHit", [curBeat]);
        chimera.vslice.VSliceRuntime.beatHit(curStep, curBeat);
        #end
        if (stage != null) stage.beatHit(curBeat);
    }

    override public function stepHit():Void
    {
        super.stepHit();

        #if HSCRIPT_ALLOWED
        // Psych: setOnScripts('curStep') va antes del callback ("if curStep == N" debe ver el paso actual).
        HScriptManager.instance.setOnScriptsFiltered("curStep", curStep, 1);
        ModScriptManager.callSongEvent("onStepHit", [curStep]);
        chimera.vslice.VSliceRuntime.stepHit(curStep, curBeat);
        #end
        if (stage != null) stage.stepHit(curStep);
    }

    override public function sectionHit():Void
    {
        super.sectionHit();

        // Aplica el cambio de BPM de la sección que empieza (changeBPM/bpm), como Psych: antes de mover la cámara
        // y disparar los eventos de esa sección.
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
        HScriptManager.instance.setOnScriptsFiltered("curSection", curSection, 1);
        ModScriptManager.callSongEvent("onSectionHit", [curSection]);
        #end
    }

    public function refreshVisualChartCamera():Void moveCameraSection(curSection);

    function moveCameraSection(section:Int):Void
    {
        if (cameraFollowOverride || scriptedCamera()) return;
        if (SONG == null || SONG.notes == null || section < 0 || section >= SONG.notes.length) return;
        var currentSection = SONG.notes[section];
        if (currentSection == null) return;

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

    // Psych 0.7/1.0 (expuestas a HScript): insertan un objeto justo detrás del grupo del personaje.
    // Si el grupo no está en el estado, se agrega al final.
    public function addBehindGF(obj:flixel.FlxBasic):Void  { _insertBehind(gfGroup, obj); }
    public function addBehindBF(obj:flixel.FlxBasic):Void  { _insertBehind(boyfriendGroup, obj); }
    public function addBehindDad(obj:flixel.FlxBasic):Void { _insertBehind(dadGroup, obj); }
    function _insertBehind(group:flixel.FlxBasic, obj:flixel.FlxBasic):Void
    {
        if (obj == null) return;
        var idx:Int = (group != null) ? members.indexOf(group) : -1;
        if (idx < 0) add(obj); else insert(idx, obj);
    }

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

    /** Psych moveCameraToGirlfriend: midpoint + cameraPosition + girlfriendCameraOffset (sin -100 en Y). */
    public function moveCameraToGirlfriend():Void
    {
        if (gf == null || camFollow == null) return;
        // El foco usa el mismo centro efectivo que el dibujo del personaje.
        var gmidX = gf.drawX() + gf.width * 0.5;
        var gmidY = gf.drawY() + gf.height * 0.5;
        var targetX:Float;
        var targetY:Float;
        // GF de Codename: getCameraPosition (+150/-100 como cualquier no-jugador).
        if (gf.isCodenameChar)
        {
            targetX = gmidX + (gf.isPlayer ? -100 : 150) + gf.cameraPosition[0] + girlfriendCameraOffset[0];
            targetY = gmidY - 100 + gf.cameraPosition[1] + girlfriendCameraOffset[1];
            var cnPack = chimera.codename.CnScriptPack.current;
            if (cnPack != null)
            {
                var event = new chimera.codename.CnEvent({x: targetX, y: targetY});
                cnPack.characterEvent(gf.curCharacter, "onGetCamPos", event);
                var valueX:Dynamic = event.get("x"), valueY:Dynamic = event.get("y");
                if (valueX != null)
                {
                    var parsedX = Std.parseFloat(Std.string(valueX));
                    if (!Math.isNaN(parsedX) && Math.isFinite(parsedX)) targetX = parsedX;
                }
                if (valueY != null)
                {
                    var parsedY = Std.parseFloat(Std.string(valueY));
                    if (!Math.isNaN(parsedY) && Math.isFinite(parsedY)) targetY = parsedY;
                }
            }
        }
        else
        {
            targetX = gmidX + gf.cameraPosition[0] + girlfriendCameraOffset[0];
            targetY = gmidY + gf.cameraPosition[1] + girlfriendCameraOffset[1];
        }
        if (!Math.isNaN(targetX) && Math.isFinite(targetX) && !Math.isNaN(targetY) && Math.isFinite(targetY))
            camFollow.setPosition(targetX, targetY);
    }

    /**
     * Psych moveCamera: dad -> midpoint + (150, -100) + cameraPosition + opponentCameraOffset;
     * bf -> midpoint + (-100, -100) con cameraPosition X restado (espejado) + boyfriendCameraOffset.
     */
    public function moveCamera(isDad:Bool):Void
    {
        var target = isDad ? dad : boyfriend;
        if (target == null || camFollow == null) return;
        var midX = target.drawX() + target.width * 0.5;
        var midY = target.drawY() + target.height * 0.5;
        var camOff:Array<Float> = isDad ? opponentCameraOffset : boyfriendCameraOffset;
        var offX = isDad ? (150 + target.cameraPosition[0]) : (-100 - target.cameraPosition[0]);
        // Codename getCameraPosition: midpoint + (isPlayer ? -100 : 150) + camx sin espejar + globalOffset.
        // V-Slice (resetCameraFocusPoint): centro + cameraOffsets, tampoco se espeja.
        if (target.isCodenameChar || target.isVSliceChar) offX = (isDad ? 150 : -100) + target.cameraPosition[0];
        // Focus de Codename: compensa 100 px a la izquierda cuando el personaje ocupa el slot opuesto.
        if (target.isCodenameChar && target.needsDirectionSwap) offX -= 100;
        var offY = target.cameraPosition[1] - 100;
        var cx = midX + offX + camOff[0];
        var cy = midY + offY + camOff[1];
        if (Math.isNaN(cx) || Math.isNaN(cy) || !Math.isFinite(cx) || !Math.isFinite(cy))
        {
            trace('[PlayState] moveCamera: posicion invalida para ${target.curCharacter}, se mantiene la camara');
            return;
        }
        var finalX = cx, finalY = cy;
        var cnPack = chimera.codename.CnScriptPack.current;
        if (cnPack != null)
        {
            if (target.isCodenameChar)
            {
                var charPosition = new chimera.codename.CnEvent({x: finalX, y: finalY});
                cnPack.characterEvent(target.curCharacter, "onGetCamPos", charPosition);
                var charX:Dynamic = charPosition.get("x"), charY:Dynamic = charPosition.get("y");
                if (charX != null) try { finalX = charX; } catch (e:Dynamic) {}
                if (charY != null) try { finalY = charY; } catch (e:Dynamic) {}
            }
            var line:chimera.codename.CnStrumLine = null;
            if (cnPack.game != null && cnPack.game.strumLines != null)
                for (candidate in cnPack.game.strumLines.members)
                    if (candidate != null && candidate.side == (isDad ? 1 : 0)) { line = candidate; break; }
            var position = flixel.math.FlxPoint.get(finalX, finalY);
            var cameraEvent = new chimera.codename.CnEvent({position: position, strumLine: line, focusedCharacters: 1});
            try { cnPack.event("onCameraMove", cameraEvent); }
            catch (e:Dynamic) { trace('[PlayState] onCameraMove (Codename): $e'); }
            if (cameraEvent.cancelled) { position.put(); return; }
            var changed:Dynamic = cameraEvent.get("position");
            if (changed != null)
            {
                try { finalX = Reflect.getProperty(changed, "x"); finalY = Reflect.getProperty(changed, "y"); }
                catch (e:Dynamic) {}
            }
            position.put();
        }
        if (Math.isNaN(finalX) || !Math.isFinite(finalX) || Math.isNaN(finalY) || !Math.isFinite(finalY)) return;
        camFollow.setPosition(finalX, finalY);
    }

    /** V-Slice ubica al personaje con origen pie-centro (x - width/2, y - height). */
    function applyVSliceOrigin(c:Character):Void
    {
        if (c == null) return;
        // Escala del stage V-Slice (Stage.addCharacter: getBaseScale * stageCharData.scale). Los offsets de anim escalan
        // con el sprite; se re-escala solo la diferencia con lo ya aplicado (changeStage repetido).
        if (stage != null)
        {
            var slot = (c == boyfriend) ? 0 : ((c == dad && !c.isGirlfriendSlot) ? 1 : 2);
            var target = stage.getVSliceCharScale(slot);
            var ratio = target / c.vsStageScale;
            if (ratio != 1)
            {
                c.scale.set(c.scale.x * ratio, c.scale.y * ratio);
                if (c.isVSliceChar) for (k in c.animOffsets.keys()) { var o = c.animOffsets.get(k); c.animOffsets.set(k, [o[0] * ratio, o[1] * ratio]); }
                c.vsStageScale = target;
                c.updateHitbox();
            }
        }
        // V-Slice mide el origen con el idle puesto (resetCharacter: dance + updateHitbox) y conserva el centrado
        // del offset de updateHitbox (Character.vsCenter).
        if (c.isVSliceChar) c.vsRefreshCenter();
        c.x -= c.width / 2;
        c.y -= c.height;
    }

    public function changeCharacterInPlace(char:Character, newName:String):Void
    {
        if (char == null || newName == null || newName.length == 0 || char.curCharacter == newName) return;
        var _chgT0 = haxe.Timer.stamp();
        var _chgWarm = false;
        for (pc in _prewarmChars) if (pc.curCharacter == newName) { _chgWarm = true; break; }
        try
        {
            // Stage V-Slice: volver al punto pie-centro antes de recargar (el tamaño cambia).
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
            char.vsStageScale = 1;
            char.cameraPosition = [0, 0];
            char.singDuration = 4;

            char.curCharacter = newName;
            char.globalOffset.set(0, 0); // loadCharacter pone el x/y del XML si es de Codename
            char.loadCharacter(newName);
            if (vsOrigin) applyVSliceOrigin(char);
            // Voiid Chronicles: characterAndStageChanges.hx (salteado) ajusta cada personaje nuevo al origen pie-centro:
            // globalOffset -= (ancho/2, alto), igual que vc.hx en postCreate.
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
        var _chgMs = (haxe.Timer.stamp() - _chgT0) * 1000;
        if (_chgMs > 8 || char.curCharacter != newName) trace('[PlayState] Cambio de personaje a "$newName": ${Math.round(_chgMs)} ms (${_chgWarm ? "precargado" : "SIN precarga"})');
    }

    public function triggerEvent(eventName:String, value1:String = "", value2:String = "", ?params:Array<String>):Void
    {
        // Evento interno de Song.hx (Codename "Change Characters" con varios nombres).
        if (eventName == "__cnExtraChars")
        {
            var g = (value1 == null) ? "" : StringTools.trim(value1).toLowerCase();
            var slot = (g == "bf" || g == "boyfriend") ? 0 : ((g == "gf" || g == "girlfriend") ? 2 : 1);
            setExtraCharacters(slot, (value2 == null || value2 == "") ? [] : value2.split(","));
            return;
        }
        chimera.states.LoadingState.loadEventScriptOnDemand(eventName);

        var realParams = params != null ? params : [value1, value2];

        try { EventSystem.triggerEvent(eventName, value1, value2); }
        catch(e:Dynamic) { trace('[PlayState] Error en EventSystem: $e'); }

        try { ModScriptManager.onEvent(eventName, value1, value2, realParams); }
        catch(e:Dynamic) { trace('[PlayState] Error en ModScriptManager.onEvent: $e'); }

        // Codename "Play Animation": anima a todos los personajes del strumLine que tengan esa animación.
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

            // Codename onCharactersChanged(strumLineID, nombres): dad 0, bf 1, gf 2.
            // Slot resuelto igual que handleChangeCharacter (Psych).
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

        // Límite por prefijo (tag sin el número final, p. ej. "echoSlash" de "echoSlash15"): al superar
        // MAX_SPRITES_PER_PREFIX sprites activos se destruye el más viejo.
        var prefix = tag;
        var i = tag.length;
        while (i > 0 && tag.charAt(i - 1).charCodeAt(0) >= "0".code && tag.charAt(i - 1).charCodeAt(0) <= "9".code) i--;
        prefix = tag.substr(0, i);
        // Solo cuentan los sprites creados durante la canción: los de onCreate/onCreatePost son pools fijos
        // (p. ej. 230 "rainDrop_N") que no deben destruirse.
        if (prefix.length > 0 && _luaSpriteLimitArmed)
        {
            if (!luaSpritesByPrefix.exists(prefix)) luaSpritesByPrefix.set(prefix, []);
            var list = luaSpritesByPrefix.get(prefix);
            list.remove(tag);
            list.push(tag);
            var maxSpritesPerPrefix = chimera.backend.PerformanceManager.maxSpritesPerPrefix();
            while (list.length > maxSpritesPerPrefix)
            {
                var oldestTag = list.shift();
                if (oldestTag != tag)
                {
                    // Aviso una vez por prefijo: un trace por sprite destruido es escritura sincrónica a consola (tirones).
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
        // No se fuerza cámara: en Psych makeLuaSprite/addLuaSprite no tocan cameras; sin setObjectCamera
        // el sprite usa las cámaras default (camGame).
    }

    public function showLuaSprite(tag:String, ?front:Bool = false):Void
    {
        var sprite = luaSprites.get(tag);
        if (sprite == null) return;
        chimera.backend.ParticleManager.forgetIntercepted(tag);
        if (members.indexOf(sprite) == -1) add(sprite);
    }

    public function createRuntimeShader(shaderName:String):FlxRuntimeShader
    {
        if (!ShaderManager.instance.hasShader(shaderName) && !ShaderManager.instance.initLuaShader(shaderName))
        {
            trace('[PlayState] createRuntimeShader: shader real "$shaderName" no encontrado.');
            // Psych devuelve un FlxRuntimeShader vacío si falta el archivo; null acabaría en ShaderFilter(null)
            // y la cámara quedaría en negro.
            chimera.backend.EffectReport.note('missing|' + shaderName, 'Shader "$shaderName" no existe en el mod: se usa uno vacío (sin efecto), como Psych.');
            return new FlxRuntimeShader();
        }
        // Psych crea una instancia nueva por llamada: con una compartida, los uniforms de una cámara pisan los de otra
        // (mismo shader en camGame y camHUD).
        var own = ShaderManager.instance.createInstance(shaderName);
        if (own == null) own = ShaderManager.instance.getShader(shaderName);
        return own != null ? own : new FlxRuntimeShader();
    }

    // Pool de FlxText de Lua: removeLuaText los devuelve aquí y makeLuaText los reutiliza (mismo BitmapData si el
    // tamaño coincide). Evita crear y destruir texturas en mods que generan un texto por nota.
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
        chimera.backend.ParticleManager.forgetIntercepted(tag);
        // Psych (LuaUtils.resetSpriteTag): kill() -> remove() -> destroy(), en ese orden.
        sprite.kill();
        // splice=true (sin huecos null en members, como Psych remove(obj, true)) y también fuera del grupo stage:
        // un sprite destruido dentro de un grupo vivo se seguiría dibujando/actualizando.
        if (members.indexOf(sprite) != -1) remove(sprite, true);
        if (stage != null && stage.members.indexOf(sprite) != -1) stage.remove(sprite, true);
        if (!(Std.isOfType(sprite, FlxText) && poolLuaText(cast sprite))) sprite.destroy();
        luaSprites.remove(tag);
        luaSpriteAnimOffsets.remove(tag);
        // Sacar el tag de su lista de prefijo: un tag muerto cuenta para el límite y haría destruir un sprite vivo.
        var list = luaSpritesByPrefix.get(_luaSpritePrefix(tag));
        if (list != null) list.remove(tag);
    }

    /** El tag deja de contar para el límite por prefijo (micro-sprites de ParticleManager, que tiene su propio tope). */
    public function exemptLuaSpriteFromLimit(tag:String):Void
    {
        if (tag == null) return;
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
    public function getLuaSpriteTags():Array<String> return [for (tag in luaSprites.keys()) tag];

    public function setOnLuas(varName:String, value:Dynamic):Void
    {
        chimera.scripts.HScriptManager.sharedLuaGlobals.set(varName, value);
    }

    public function getOnLuas(varName:String):Dynamic
    {
        return chimera.scripts.HScriptManager.sharedLuaGlobals.get(varName);
    }
    public function getLuaObject(tag:String, text:Bool = true):FlxSprite { return luaSprites.get(tag); }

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
        // Eventos de nivel superior (Psych 0.7+/1.0): SONG.events = [[tiempo, [[nombre, v1, v2], ...]], ...].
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
        if (_memoryCleanupDone) return;
        FlxTween.globalManager.clear();
        FlxG.sound.list.forEach(function(s) { if (s != null && s.active) { s.stop(); s.destroy(); } });
        FlxG.sound.list.clear();

        clearPopupPool();
        for (s in splashPool) { s.destroy(); }
        splashPool = [];
        splashGraphic = null;
        clearPools();

        HScriptManager.instance.unloadAll();
        // unloadAll ya envió onDestroy en orden de carga; limpiar solo el id evita despacharlo dos veces.
        ModScriptManager.unloadSongScript();
        chimera.backend.ParticleManager.clearAll();
        if (scriptedShaderManager != null) { scriptedShaderManager.clearAll(); scriptedShaderManager = null; }
        if (modManager != null) { modManager.destroy(); modManager = null; }


        // Evita que un estado sin chart (menú) herede los límites de sección de la canción recién jugada.
        chimera.backend.Conductor.sectionStepBoundaries = [];
        _memoryCleanupDone = true;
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

    // Psych permite volver a llamar endSong() tras cancelarlo con Function_Stop en onEndSong (diálogo final):
    // solo se bloquea una vez procesado el fin.
    var _endSongProcessed:Bool = false;
    var _usedAssist:Bool = false;

    inline function _scoreSaveAllowed():Bool
        return !_usedAssist && !cpuControlled && !botplayMode && !practiceMode;

    var _exitingToMenu:Bool = false;
    var _memoryCleanupDone:Bool = false;

    /**
     * Salir desde pausa / game over, como Psych "Exit to menu": no guarda puntaje, estadísticas ni logros,
     * no llama onEndSong ni muestra ResultsState.
     */
    public function exitToMenu():Void
    {
        if (_exitingToMenu) return;
        _exitingToMenu = true;
        seenCutscene = false;
        storyWaitForStart = false;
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
        if (finishEditorTest()) return;
        if (_endSongProcessed) return;
        endingSong = true;
        updateTime = false;

        AudioManager.stopMusic();
        AudioManager.stopVocals();
        cancelCountdownTimers();

        // onEndSong es cancelable como en Psych: con Function_Stop todo lo que sigue (highscore, estadísticas, logros,
        // avance de historia, resultados) queda a cargo del mod. Psych pone seenCutscene = false antes de llamarlo.
        seenCutscene = false;
        if (GameplayCallbacks.onEndSong()) return;
        var cnPack = chimera.codename.CnScriptPack.current;
        if (cnPack != null)
        {
            var cnSongEnd = new chimera.codename.CnEvent({song: SONG, score: songScore, misses: songMisses, accuracy: ratingPercent});
            try { cnPack.event("onSongEnd", cnSongEnd); }
            catch (e:Dynamic) { trace('[PlayState] onSongEnd (Codename): $e'); }
            if (cnSongEnd.cancelled) return;
        }
        _endSongProcessed = true;

        if (_scoreSaveAllowed())
        {
            Highscore.saveSongScore(SONG.song, songScore, storyDifficulty, ratingPercent, ratingFC);
            Highscore.recordSongPlayed(songScore, totalHits, songMisses, maxCombo, songLength, true);
            var newAchievements = chimera.backend.Achievements.checkNewlyUnlocked();
            for (ach in newAchievements) showAchievementPopup(ach);
        }

        songPercent = 0;

        // Un script puede llamar startVideo() en onEndSong: inCutscene queda true y el resto se difiere
        // hasta finishVideoCutscene.
        if (inCutscene) return;
        finishEndSongFlow();
    }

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
                    // Clave = nombre de archivo de la week (Psych), la misma que usa StoryMenuState.
                    var weekKey:String = WeekData.getWeekKey(week, storyWeek);
                    Highscore.markWeekCompleted(weekKey);
                    Highscore.saveWeekScore(weekKey, campaignScore, storyDifficulty);
                }
            }
        }

        showResults();
    }

    /**
     * Videos que los scripts de la canción llaman con startVideo('x'): se abren en create() pausados en el primer
     * frame y startVideo los arranca al instante.
     */
    var _prerolledVideos:Map<String, VideoSprite> = new Map();
    // Videos ya lanzados (p. ej. cutscene en onCreate): no se precargan de nuevo.
    var _videosStarted:Map<String, Bool> = new Map();

    // Personajes a los que la canción va a cambiar (eventos del chart y scripts): se crean ocultos en create()
    // con la textura ya en GPU para que el cambio no congele. Se destruyen con la canción.
    var _prewarmChars:Array<Character> = [];
    static inline var PREWARM_CHARS_MAX:Int = 10;

    var _prewarmDone:Bool = false;
    var _prewarmRequested:Array<String> = [];

    /** addCharacterToList(nombre) desde un script: se crea oculto con la textura en GPU (antes solo precacheaba un atlas con el nombre del personaje). */
    public function requestPrewarmCharacter(name:String):Void
    {
        if (name == null) return;
        name = StringTools.trim(name);
        if (name.length == 0) return;
        if (!_prewarmDone) { if (_prewarmRequested.indexOf(name) < 0) _prewarmRequested.push(name); return; }
        for (c in _prewarmChars) if (c.curCharacter == name) return;
        if (_prewarmChars.length >= PREWARM_CHARS_MAX) return;
        _prewarmOne(name, FlxG.stage != null ? FlxG.stage.context3D : null);
    }

    function _prewarmOne(n:String, ctx:Dynamic):Void
    {
        if (Character.getCharacterDataPublic(n) == null) return;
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
        // Método 1: eventos "Change Character" del chart.
        for (n in chimera.states.LoadingState.changeCharTargets) addName(n);
        // Método 2: addCharacterToList() ya llamados por scripts durante la carga.
        for (n in _prewarmRequested) addName(n);
        #if sys
        // Método 3: literales en los scripts. Método 4: variables resueltas (local x = 'nombre'; changeCharacter('dad', x)).
        // Método 5: respaldo, cualquier cadena del script que sea un personaje existente (tablas de nombres, concatenaciones).
        var patterns:Array<EReg> = [
            ~/changeCharacter\s*\(\s*['"][^'"]*['"]\s*,\s*['"]([^'"]+)['"]/g,
            ~/triggerEvent\s*\(\s*['"]Change Character['"]\s*,\s*['"][^'"]*['"]\s*,\s*['"]([^'"]+)['"]/g,
            ~/addCharacterToList\s*\(\s*['"]([^'"]+)['"]/g
        ];
        var varPatterns:Array<EReg> = [
            ~/changeCharacter\s*\(\s*['"][^'"]*['"]\s*,\s*([A-Za-z_][A-Za-z0-9_]*)\s*[,)]/g,
            ~/triggerEvent\s*\(\s*['"]Change Character['"]\s*,\s*['"][^'"]*['"]\s*,\s*([A-Za-z_][A-Za-z0-9_]*)\s*[,)]/g,
            ~/addCharacterToList\s*\(\s*([A-Za-z_][A-Za-z0-9_]*)\s*[,)]/g
        ];
        var strLit = ~/['"]([A-Za-z0-9_\-\. ]{2,48})['"]/g;
        for (path in HScriptManager.instance.getLoadedScriptFiles())
        {
            if (names.length >= PREWARM_CHARS_MAX) break;
            if (!(StringTools.endsWith(path, ".lua") || StringTools.endsWith(path, ".hx")) || !sys.FileSystem.exists(path)) continue;
            var src:String = sys.io.File.getContent(path);
            if (src.indexOf("haracter") == -1 && src.indexOf("CharacterToList") == -1) continue;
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
            for (re in varPatterns)
            {
                var pos:Int = 0;
                while (names.length < PREWARM_CHARS_MAX && re.matchSub(src, pos))
                {
                    var ident:String = re.matched(1);
                    var mp = re.matchedPos();
                    pos = mp.pos + mp.len;
                    var reAssign = new EReg('\\b' + ident + '\\s*=\\s*[\'"]([^\'"]+)[\'"]', 'g');
                    var ap:Int = 0;
                    while (reAssign.matchSub(src, ap)) { addName(reAssign.matched(1)); var amp = reAssign.matchedPos(); ap = amp.pos + amp.len; }
                }
            }
            if (src.indexOf("Change Character") != -1 || src.indexOf("changeCharacter") != -1 || src.indexOf("CharacterToList") != -1)
            {
                var sp:Int = 0;
                while (names.length < PREWARM_CHARS_MAX && strLit.matchSub(src, sp))
                {
                    var lit:String = strLit.matched(1);
                    var smp = strLit.matchedPos();
                    sp = smp.pos + smp.len;
                    if (names.indexOf(lit) < 0 && lit != "dad" && lit != "boyfriend" && lit != "gf" && Character.getCharacterDataPublic(lit) != null) addName(lit);
                }
            }
        }
        #end
        var ctx = FlxG.stage != null ? FlxG.stage.context3D : null;
        for (n in names) _prewarmOne(n, ctx);
        _prewarmDone = true;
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
                if (names.indexOf(n) < 0 && VideoSprite.resolve(n) != null) names.push(n);
            }
            // startVideo(variable): se busca "variable = 'nombre'" en el mismo script. Sin pre-roll el video se abre en frío
            // y hxCodec falla al crear la textura.
            var reVar = ~/startVideo\s*\(\s*([A-Za-z_][A-Za-z0-9_]*)\s*[,)]/g;
            pos = 0;
            while (names.length < 2 && reVar.matchSub(src, pos))
            {
                var ident:String = reVar.matched(1);
                var mp = reVar.matchedPos();
                pos = mp.pos + mp.len;
                var reAssign = new EReg('\\b' + ident + '\\s*=\\s*[\'"]([^\'"]+)[\'"]', '');
                if (!reAssign.match(src)) continue;
                var n:String = reAssign.matched(1);
                if (names.indexOf(n) < 0 && VideoSprite.resolve(n) != null) names.push(n);
            }
        }
        for (n in names)
        {
            if (_videosStarted.exists(n)) continue;
            var vid = new VideoSprite();
            vid.setPlaybackRate(playbackRate);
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
                remove(videoCutscene, true);
                if (_cutsceneSub != null) _cutsceneSub.remove(videoCutscene, true);
                videoCutscene.destroy();
                videoCutscene = null;
            }
            var pre:VideoSprite = _prerolledVideos.get(name);
            if (pre != null) _prerolledVideos.remove(name);
            // Psych: archivo inexistente -> startAndEnd() (la cutscene se salta y el script sigue). Con una ruta inválida
            // VLC nunca emite onEndReached y la canción queda bloqueada.
            if (pre == null && VideoSprite.resolve(name) == null)
            {
                trace('[PlayState] startVideo: no existe el video "$name", se salta');
                if (!forMidSong && (!startedCountdown || endingSong)) startAndEnd();
                return;
            }
            _videosStarted.set(name, true);

            // Llamado con la canción ya corriendo: video superpuesto sin pausar música ni notas (Psych tampoco pausa).
            if (!forMidSong && startedCountdown && !endingSong) forMidSong = true;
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
            vid.setPlaybackRate(playbackRate);
            vid.onComplete = function() { onVideoNaturalEnd(); };
            // Video en plena canción: en camHUD, debajo de notas/strums/barra.
            if (members.indexOf(vid) != -1) remove(vid, true);
            vid.attachToVideoOrder(this);
            var hudIdx:Int = (forMidSong && notes != null) ? members.indexOf(notes) : -1;
            if (forMidSong && camHUD != null) vid.cameras = [camHUD];
            // Cutscene (no mid-song): en la cámara de arriba, fija. En camGame heredaría el zoom y el scroll del stage.
            if (!forMidSong)
            {
                var top = (camOther != null) ? camOther : camHUD;
                if (top != null) vid.cameras = [top];
                vid.scrollFactor.set(0, 0);
            }
            if (_videoBlockedCountdown) openCutsceneSub().add(vid);
            else if (hudIdx >= 0) insert(hudIdx, vid) else add(vid);
            if (pre == null) vid.load(name);
            vid.letterbox = !forMidSong;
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
            if (_cutsceneSub != null && psychDialogue == null) _cutsceneSub.requestClose();
        }
    }

    function onVideoNaturalEnd():Void
    {
        if (_videoLoop && videoCutscene != null)
        {
            try { videoCutscene.play(); }
            catch (e:Dynamic) { trace('[PlayState] Error al reiniciar video en loop: $e'); }
            return;
        }
        finishVideoCutscene();
    }

    function finishVideoCutscene():Void
    {
        // Idempotente: el fin puede llegar dos veces (fin natural + salto con ENTER).
        if (videoCutscene == null && !_videoBlockedCountdown && !_videoBlockedEndSong) return;
        try
        {
            if (videoCutscene != null)
            {
                remove(videoCutscene, true);
                if (_cutsceneSub != null) _cutsceneSub.remove(videoCutscene, true);
                videoCutscene.destroy();
                videoCutscene = null;
            }
            if (psychDialogue == null) inCutscene = false;

            var blockedCountdown = _videoBlockedCountdown;
            var blockedEndSong   = _videoBlockedEndSong;
            _videoBlockedCountdown = false;
            _videoBlockedEndSong   = false;

            // seenCutscene no se marca aquí (Psych no lo hace): lo pone startCountdown().

            // Psych startAndEnd() -> startCountdown(): vuelve a llamar onStartCountdown para que el script encadene
            // el diálogo después del video.
            if (blockedCountdown)
            {
                startCountdown();
                if (_cutsceneSub != null && psychDialogue == null && videoCutscene == null) _cutsceneSub.requestClose();
            }
            else if (blockedEndSong)
            {
                // Psych startAndEnd() -> endSong() de nuevo (el script encadena diálogo o deja terminar).
                // Si onEndSong no canceló, el fin ya se procesó: se sigue directo.
                if (_endSongProcessed) finishEndSongFlow(); else endSong();
            }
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
        FlxG.stage.removeEventListener(openfl.events.KeyboardEvent.KEY_DOWN, rememberKey);
        FlxG.stage.removeEventListener(openfl.events.KeyboardEvent.KEY_UP, forgetKey);
        FlxG.stage.removeEventListener(openfl.events.Event.DEACTIVATE, clearKeyboard);
        if(editorRecorder!=null && editorRecorder.owner==this) {editorRecorder.finish();editorRecorder=null;}
        if(modchartSession!=null && modchartSession.owner==this) {modchartSession.finish();modchartSession=null;}
        clearBorderMirrorFromBackground();
        #if cpp
        if (!ClientPrefs.lowQuality) try cpp.vm.Gc.setMinimumFreeSpace(192 * 1024 * 1024) catch (e:Dynamic) {}
        #end
        chimera.cutscenes.DialogueBox.clearPreloaded();
        #if HSCRIPT_ALLOWED
        chimera.vslice.VSliceRuntime.stop();
        #end
        if (songCredits != null) { songCredits.destroy(); songCredits = null; }
        PerfProfiler.onStateDestroy(SONG != null ? SONG.song : "?");
        chimera.backend.LegacyShaderEffects.reset();
        chimera.scripts.LuaVideoApi.reset();
        if (vcModchart != null) { try { vcModchart.destroy(); } catch (e:Dynamic) {} vcModchart = null; }
        chimera.codename.CnScriptPack.current = null;
        chimera.codename.CnGame.current = null;
        instance = null;
        Note.mkSkin = null; // No filtrar el layout multikey a editores/menús.
        Note.mkAngle = null;
        Note.mkTintCol = -1;
        cancelCountdownTimers();
        cleanupMemory();
        if (videoCutscene != null) { try { videoCutscene.destroy(); } catch (e:Dynamic) {} videoCutscene = null; }
        FlxG.animationTimeScale = 1;
        AudioManager.setSongPlaybackRate(1);
        Conductor.safeZoneOffset = (ClientPrefs.safeFrames / 60) * 1000;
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
        HScriptManager.resetTextThrottle();
        for (t in _luaTextPool) { try { t.destroy(); } catch (e:Dynamic) {} }
        _luaTextPool = [];
        luaSpritesByPrefix = new Map<String, Array<String>>();
        luaSpriteAnimOffsets = new Map<String, Map<String, Array<Float>>>();

        #if HSCRIPT_ALLOWED
        ModScriptManager.unloadSongScript();
        #end
        ClientPrefs.restoreScriptOverrides(); // Debe ir después de onDestroy de los scripts.

        chimera.backend.CoreLayer.remove();
        super.destroy();
        Paths.scheduleMenuGraphicRelease();
        // El estado ya liberó sus sprites: ahora clearUnused puede recuperar sus gráficos en una sola pasada.
        if (FlxG.bitmap != null) FlxG.bitmap.clearUnused();
    }
}

/** Estado de un splash que sigue a su strum (PlayState.updateSplashAnchors). */
private class SplashFollow
{
    public var strum:StrumNote;
    public var x:Float = 0;
    public var y:Float = 0;
    public var angle:Float = 0;
    public var sx:Float = 1;
    public var sy:Float = 1;
    public var alpha:Float = 1;
    public var alpha0:Float = 1;
    public var splashAlpha:Float = 1;
    public var visible:Bool = true;
    public var fallback:Bool = false;
    public var t:Float = 0;
    public var baseSX:Float = 1;
    public var baseSY:Float = 1;
    public var startAngle:Float = 0;
    public var jump:Float = 0;

    public function new(strum:StrumNote)
    {
        this.strum = strum;
    }
}
