package chimera.states;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import flixel.math.FlxMath;
import flixel.input.keyboard.FlxKey;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import chimera.backend.*;
import chimera.ui.CustomFadeTransition;
using StringTools;

enum abstract OptType(String) to String
{
    var TOGGLE  = "toggle";
    var CHOICE  = "choice";
    var NUMBER  = "number";
    var KEYBIND = "keybind";
    var ACTION  = "action";
}

typedef OptDef = {
    var label:String;
    var desc:String;
    var cat:String;
    var type:OptType;
    var ?choices:Array<String>;
    var ?min:Float;
    var ?max:Float;
    var ?step:Float;
    var ?decimals:Int;
}

class OptionsState extends FlxState
{
    /** Abierto desde la pausa (Psych OptionsState.onPlayState): al salir se vuelve a cargar la canción. */
    public static var onPlayState:Bool = false;
    public static var playStateModDir:String = null;

    static inline var LIST_X:Int   = 0;
    static inline var DETAIL_W:Int = 430;
    static inline var TOP_H:Int    = 73;
    static inline var TAB_H:Int    = 42;
    static inline var LIST_TOP:Int = TOP_H + TAB_H;
    static inline var ROW_H:Int    = 66;
    static inline var QUALITY_CARD_H:Int = 88;
    static inline var QUALITY_CARD_GAP:Int = 10;

    static var fpsList:Array<Int>        = [30, 60, 120, 144, 240, 360, 1000];
    static var pauseMusicList:Array<String> = ["Tea Time", "Breakfast", "None"];

    var bg:FlxSprite;
    var topBar:FlxSprite;
    var topLine:FlxSprite;
    var titleTxt:FlxText;
    var tabBgs:Array<FlxSprite>  = [];
    var tabTxts:Array<FlxText>   = [];
    var tabAccents:Array<FlxSprite> = [];
    var itemBgs:Array<FlxSprite>    = [];
    var itemMarkers:Array<FlxSprite> = [];
    var itemLabels:Array<FlxText>   = [];
    var itemValues:Array<FlxText>   = [];
    var itemIcons:Array<FlxText>    = [];

    var detailBg:FlxSprite;
    var detailBorder:FlxSprite;
    var detailName:FlxText;
    var detailDiv1:FlxSprite;
    var detailDesc:FlxText;
    var detailDiv2:FlxSprite;
    var detailValLabel:FlxText;
    var detailValue:FlxText;
    var detailDiv3:FlxSprite;
    var detailDisabled:FlxText;
    var detailHint:FlxText;

    var curCat:Int      = 0;
    var curSel:Int      = 0;
    var listScroll:Int  = 0;
    // Animación por frame, independiente de los FPS: los tweens se pisan al navegar rápido.
    var scrollVis:Float = 0;
    var rowHl:Array<Float> = [];
    var handleTargetY:Float = -1;
    var selBar:FlxSprite;
    var selGlow:FlxSprite;
    var selBarY:Float = -1;
    var selBarVel:Float = 0;
    var introT:Float = 0;
    static inline var ROW_COLOR:FlxColor = 0xFF160A2A;
    static inline var ROW_COLOR_SEL:FlxColor = 0xFF4B1680;
    var filtered:Array<Int> = [];
    var changingKey:Bool  = false;
    var keyTarget:String  = "";
    var keyStep:Int       = 0;
    var keyFirst:FlxKey   = NONE;

    var holdDir:Int     = 0;
    var holdTimer:Float = 0;
    static inline var HOLD_DELAY:Float  = 0.4;
    static inline var HOLD_REPEAT:Float = 0.08;
    var categories:Array<String> = ["Gameplay", "Gráficos", "Audio", "Sistema", "Controles"];

    var scrollBarBg:FlxSprite;
    var scrollBarHandle:FlxSprite;

    static inline var COL_ON:FlxColor  = 0xFF8CFFC0;
    static inline var COL_OFF:FlxColor = 0xFF8A7AA0;
    static inline var COL_VAL:FlxColor = 0xFFFFD750;
    var screenT:Float = 0;
    var tabDir:Int = -1;
    var topObjs:Array<FlxSprite> = [];
    var topBaseY:Array<Float> = [];
    var rightObjs:Array<FlxSprite> = [];
    var rightBaseX:Array<Float> = [];
    var tabBaseY:Array<Float> = [];
    var tabHl:Array<Float> = [];
    var tabSlider:FlxSprite;
    var tabW:Int = 0;
    var detailAnim:Float = 0;
    var valuePop:Float = 0;
    var detailBarBg:FlxSprite;
    var detailBarFill:FlxSprite;
    var barFrac:Float = 0;
    var barTarget:Float = -1;
    var leaving:Bool = false;
    var captureT:Float = 0;
    var parallax:chimera.ui.MenuDepth.MenuParallax;
    var opts:Array<OptDef> = [
        {label:"Downscroll",           desc:"Las notas caen de arriba hacia abajo en lugar de subir.",                    cat:"Gameplay", type:TOGGLE},
        {label:"Hidden Notes",         desc:"Las notas se desvanecen antes de llegar al strumline — memorizá el patrón.",  cat:"Gameplay", type:TOGGLE},
        {label:"Sudden Death",         desc:"Las notas aparecen recién en el último momento, justo antes de tocarlas.",    cat:"Gameplay", type:TOGGLE},
        {label:"Mirror",               desc:"Invierte visualmente el orden de tus columnas (izquierda-derecha).",         cat:"Gameplay", type:TOGGLE},
        {label:"Instakill",            desc:"Fallar UNA sola nota causa game over instantáneo.",                          cat:"Gameplay", type:TOGGLE},
        {label:"Forzar 4K",            desc:"Convierte cualquier chart multikey (5K-16K) a 4K real, remapeando todas las notas — ninguna se pierde.", cat:"Gameplay", type:TOGGLE},
        {label:"Middlescroll",         desc:"Centra las flechas del jugador en la pantalla.",                             cat:"Gameplay", type:TOGGLE},
        {label:"Teclado de baja latencia", desc:"Juzga las notas con el tiempo de audio al pulsar la tecla.", cat:"Gameplay", type:TOGGLE},
        {label:"Ghost Tapping",        desc:"Presionar teclas sin notas no cuenta como fallo.",                            cat:"Gameplay", type:TOGGLE},
        {label:"Ocultar Rival",        desc:"Oculta las flechas y notas del oponente.",                                   cat:"Gameplay", type:TOGGLE},
        {label:"Botplay",              desc:"El engine juega automáticamente. El puntaje no se guarda.",                   cat:"Gameplay", type:TOGGLE},
        {label:"Modo Práctica",        desc:"Sin Game Over al morir. El puntaje no se guarda.",                           cat:"Gameplay", type:TOGGLE},
        {label:"Sin Reset",            desc:"Desactiva la tecla de reinicio durante el gameplay.",                         cat:"Gameplay", type:TOGGLE},
        {label:"Scroll Speed",         desc:"Velocidad de desplazamiento de las notas.\n1.0 = velocidad de la canción.",  cat:"Gameplay", type:NUMBER,  min:0.1, max:6.0, step:0.1, decimals:1},
#if FLX_PITCH
        {label:"Playback Rate",        desc:"Velocidad del audio y del ritmo completo del gameplay.", cat:"Gameplay", type:NUMBER, min:0.5, max:3.0, step:0.05, decimals:2},
#end
        {label:"Safe Frames",          desc:"Margen de frames adicional para la ventana de impacto.\nMás = más generoso.",cat:"Gameplay", type:NUMBER,  min:1,   max:10,  step:1,   decimals:0},
        {label:"Health Gain",          desc:"Multiplicador de vida ganada al acertar notas.",                               cat:"Gameplay", type:NUMBER,  min:0.1, max:5.0, step:0.1, decimals:1},
        {label:"Health Loss",          desc:"Multiplicador de vida perdida al fallar notas.",                               cat:"Gameplay", type:NUMBER,  min:0.1, max:5.0, step:0.1, decimals:1},
        {label:"Offset de Canción",    desc:"Retrasa o adelanta las notas respecto al audio (ms).\nÚtil si hay lag de audio.", cat:"Audio", type:NUMBER, min:-500, max:500, step:5, decimals:0},
        {label:"Auto-Pausa",           desc:"Pausa automáticamente si la ventana pierde el foco.",                          cat:"Sistema", type:TOGGLE},

        {label:"Calidad de Rendimiento", desc:"Baja: calidad mínima. Media: calidad reducida. Alta: empieza en completa y reduce efectos si caen los FPS. Ultra: calidad completa fija, con mayor coste.\nLas demás opciones gráficas siguen siendo independientes.", cat:"Gráficos", type:CHOICE, choices:["Baja","Media","Alta","Ultra"]},
        #if windows
        {label:"Resolución interna", desc:"Normal usa la resolución habitual. 720p reduce la resolución interna para aligerar la carga gráfica.", cat:"Gráficos", type:CHOICE, choices:["Normal","720p"]},
        #end
        {label:"Antialiasing",         desc:"Suaviza los bordes de todos los sprites.\nImpacta ligeramente el rendimiento.",cat:"Gráficos",   type:TOGGLE},
        {label:"Note Splashes",        desc:"Efectos de partículas al acertar notas con calificación 'Sick'.",              cat:"Gráficos",   type:TOGGLE},
        {label:"Shaders",              desc:"Efectos de shader en gameplay.\nDesactivado en Modo Memoria Baja.",           cat:"Gráficos",   type:TOGGLE},
        {label:"Espejo de Bordes",     desc:"Extiende los bordes del escenario con reflejos de toda la escena.\nRespeta personajes y objetos; calidad adaptativa. Desactivado en Modo Memoria Baja.", cat:"Gráficos", type:TOGGLE},
        {label:"GPU Cache",            desc:"Cachea texturas en VRAM.\nMejora FPS, requiere más VRAM. Desact. en Mem. Baja.", cat:"Gráficos", type:TOGGLE},
        {label:"Modo Memoria Baja",    desc:"Reduce calidad visual para ahorrar RAM.\nDesactiva Shaders y GPU Cache.",     cat:"Gráficos",   type:TOGGLE},
        {label:"Zoom de Cámara",       desc:"La cámara hace zoom en cada beat de la canción.",                              cat:"Gráficos",   type:TOGGLE},
        {label:"Zoom por Graves",      desc:"Zoom extra reactivo a los graves detectados en el audio.\nRequiere Zoom de Cámara activado para notarse mejor.", cat:"Gráficos", type:TOGGLE},
        {label:"Trail de Personajes",  desc:"Activa el efecto de estela (trail) en los personajes durante el gameplay.",    cat:"Gráficos",   type:TOGGLE},
        {label:"Ocultar HUD",          desc:"Esconde completamente el HUD durante el juego.",                               cat:"Gráficos",   type:TOGGLE},
        {label:"Luces Parpadeantes",   desc:"Permite efectos de luces rápidas.\nDesactivar si tienes fotosensibilidad.",    cat:"Gráficos",   type:TOGGLE},
        {label:"Pantalla Completa",    desc:"Activa pantalla completa (F11).\nEl juego se reescala al tamaño de la pantalla, sin cambiar su resolución.", cat:"Sistema",   type:TOGGLE},
        {label:"Posición de Ratings",  desc:"Dónde aparecen los textos de puntuación al golpear notas.",                   cat:"Gráficos",   type:CHOICE, choices:["Izquierda","Centro","Derecha"]},

        {label:"Vol. Master",          desc:"Volumen general del juego. Afecta música, efectos y voces.",                  cat:"Audio",    type:NUMBER, min:0, max:1, step:0.05, decimals:0},
        {label:"Vol. Hitsound",        desc:"Volumen del sonido al acertar notas.\n0% = silencioso.",                      cat:"Audio",    type:NUMBER, min:0, max:1, step:0.05, decimals:0},
        {label:"Vol. Música Menú",     desc:"Volumen de la música de los menús.",                                           cat:"Audio",    type:NUMBER, min:0, max:1, step:0.05, decimals:0},
        {label:"Música de Pausa",      desc:"Música que suena en el menú de pausa durante una canción.",                    cat:"Audio",    type:CHOICE, choices:["Tea Time","Breakfast","None"]},
        {label:"Calibrar Latencia de Audio", desc:"Ajustá el offset de sincronización si sentís las notas adelantadas o atrasadas respecto al audio de tu dispositivo.", cat:"Audio", type:ACTION},

        {label:"Realce de Bajos",      desc:"Refuerza los graves de música, voces y efectos (hasta +12 dB).\nSe aplica al cargar el siguiente audio. 0% = sonido original.", cat:"Audio", type:NUMBER, min:0, max:1, step:0.05, decimals:0},
        {label:"Claridad de Sonido",   desc:"Realza los agudos para que voces y detalles se escuchen más nítidos (hasta +9 dB).\nSe aplica al cargar el siguiente audio. 0% = sonido original.", cat:"Audio", type:NUMBER, min:0, max:1, step:0.05, decimals:0},
        {label:"Saturación",           desc:"Intensidad de los colores de todo el juego.\n100% = original, 0% = blanco y negro.\nSe aplica a menús, escenario y HUD.", cat:"Gráficos", type:NUMBER, min:0, max:2, step:0.05, decimals:0},
        {label:"Contraste",            desc:"Diferencia entre zonas claras y oscuras.\n100% = original.", cat:"Gráficos", type:NUMBER, min:0.5, max:1.5, step:0.05, decimals:0},
        {label:"Brillo",               desc:"Iluminación general de la pantalla.\n100% = original.", cat:"Gráficos", type:NUMBER, min:0.5, max:1.5, step:0.05, decimals:0},
        {label:"Modo Focus",           desc:"Oscurece el escenario y los personajes durante las canciones para ver mejor las flechas.\nNo afecta al HUD ni a las notas.", cat:"Gráficos", type:NUMBER, min:0, max:0.9, step:0.05, decimals:0},
        {label:"Bloom", desc:"Resplandor de luces en toda la imagen.\n0% = apagado. Se reduce según la calidad; requiere Shaders.", cat:"Gráficos", type:NUMBER, min:0, max:1, step:0.05, decimals:0},
        {label:"Blur", desc:"Desenfoque global suave.\n0% = imagen original. También afecta las notas; requiere Shaders.", cat:"Gráficos", type:NUMBER, min:0, max:1, step:0.05, decimals:0},
        {label:"Grano", desc:"Textura de grano generada sin imágenes ni partículas.\n0% = apagado; requiere Shaders.", cat:"Gráficos", type:NUMBER, min:0, max:1, step:0.05, decimals:0},
        {label:"Nitidez", desc:"Realza los bordes y detalles.\n0% = original. Se reduce según la calidad; requiere Shaders.", cat:"Gráficos", type:NUMBER, min:0, max:1, step:0.05, decimals:0},
        {label:"Viñeta", desc:"Oscurecimiento suave de los bordes de pantalla.\n0% = apagado; requiere Shaders.", cat:"Gráficos", type:NUMBER, min:0, max:1, step:0.05, decimals:0},
        {label:"Restablecer Mejoras",  desc:"Vuelve todas las mejoras a sus valores originales.", cat:"Gráficos", type:ACTION},

        {label:"FPS Máximo",           desc:"Límite de FPS.",                            cat:"Sistema",  type:CHOICE, choices:["30","60","120","144","240","360","Sin límite"]},
        {label:"Tope de Scripts",      desc:"Máximo de veces por segundo que corren onUpdate/onUpdatePost de los scripts.\nLos mods de Psych suman efectos por frame: sin tope, a 500+ FPS los zooms y temblores salen exagerados.\nNo limita los FPS de pantalla.", cat:"Sistema",  type:CHOICE, choices:["60","120","240","360","Sin límite"]},
        {label:"Scripts Controlan Ventana", desc:"ON: los scripts de mods pueden forzar pantalla completa y el volumen general (como en Psych).\nOFF: se ignoran; usa F11 y tu propio volumen.", cat:"Sistema", type:TOGGLE},
        {label:"Mostrar FPS",          desc:"Muestra un contador de FPS en la esquina de la pantalla.",                     cat:"Sistema",  type:TOGGLE},
        {label:"Errores de Script en Pantalla", desc:"Muestra errores de mods (Lua/HScript) directamente en el juego, no solo en consola.\nÚtil para probar mods sin tener la consola abierta.", cat:"Sistema", type:TOGGLE},

        {label:"Nota Izquierda",       desc:"Tecla para acertar notas hacia la IZQUIERDA.\nSoporta hasta 2 teclas.",       cat:"Controles", type:KEYBIND},
        {label:"Nota Abajo",           desc:"Tecla para acertar notas hacia ABAJO.\nSoporta hasta 2 teclas.",              cat:"Controles", type:KEYBIND},
        {label:"Nota Arriba",          desc:"Tecla para acertar notas hacia ARRIBA.\nSoporta hasta 2 teclas.",             cat:"Controles", type:KEYBIND},
        {label:"Nota Derecha",         desc:"Tecla para acertar notas hacia la DERECHA.\nSoporta hasta 2 teclas.",         cat:"Controles", type:KEYBIND},
        {label:"UI Izquierda",         desc:"Tecla para navegar a la izquierda en menús.",                                  cat:"Controles", type:KEYBIND},
        {label:"UI Derecha",           desc:"Tecla para navegar a la derecha en menús.",                                    cat:"Controles", type:KEYBIND},
        {label:"UI Arriba",            desc:"Tecla para navegar hacia arriba en menús.",                                    cat:"Controles", type:KEYBIND},
        {label:"UI Abajo",             desc:"Tecla para navegar hacia abajo en menús.",                                     cat:"Controles", type:KEYBIND},
        {label:"Pausa",                desc:"Tecla para pausar la canción durante el juego.",                               cat:"Controles", type:KEYBIND},
        {label:"Reiniciar",            desc:"Tecla para reiniciar la canción desde el principio.",                          cat:"Controles", type:KEYBIND},
        {label:"Resetear Controles",   desc:"Restaura todos los controles a sus valores por defecto de fábrica.",           cat:"Controles", type:ACTION},
        {label:"Teclas Multikey (5K-9K)", desc:"Abre el editor de teclas para charts de más de 4 columnas.\nCada keycount (5K,6K,7K,8K,9K) tiene su propio set de teclas independiente.", cat:"Controles", type:ACTION},
    ];

    var keyBindMap:Map<String, String> = [
        "Nota Izquierda" => "note_left",
        "Nota Abajo"     => "note_down",
        "Nota Arriba"    => "note_up",
        "Nota Derecha"   => "note_right",
        "UI Izquierda"   => "ui_left",
        "UI Derecha"     => "ui_right",
        "UI Arriba"      => "ui_up",
        "UI Abajo"       => "ui_down",
        "Pausa"          => "pause",
        "Reiniciar"      => "reset"
    ];

    function getFont():String
    {
        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";
        return font;
    }

    function makeSafeText(txt:FlxText, minWidth:Int = 200, minHeight:Int = 50):FlxText
    {
        var w:Int = Std.int(txt.fieldWidth);
        var h:Int = Std.int(txt.fieldHeight);
        if (w <= 0) txt.fieldWidth = minWidth;
        if (h <= 0) txt.fieldHeight = minHeight;
        txt.updateHitbox();
        if (txt.width <= 1 || txt.height <= 1)
        {
            txt.makeGraphic(minWidth, minHeight, FlxColor.TRANSPARENT);
            txt.text = " ";
        }
        return txt;
    }

    override public function create():Void
    {
        super.create();
        chimera.backend.AudioManager.ensureMenuMusic(onPlayState ? "music/breakfast" : "music/menu");
        FlxG.autoPause = false;

        buildScene();
        rebuildList();
        updateTabs();
        updateScrollBar();
        if (!onPlayState) add(new chimera.ui.PenSnake());
    }

    function buildScene():Void
    {
        bg = new FlxSprite();
        var bgGfx = Paths.image("MenuOp");
        if (bgGfx != null) { bg.loadGraphic(bgGfx); bg.setGraphicSize(FlxG.width, FlxG.height); bg.updateHitbox(); }
        else bg.makeGraphic(Std.int(FlxG.width), Std.int(FlxG.height), FlxColor.fromRGB(14, 8, 30));
        bg.antialiasing = true;
        add(bg);
        parallax = new chimera.ui.MenuDepth.MenuParallax(bg, 20, 12);
        add(new chimera.ui.LiveBackground(false, 24));
        add(chimera.ui.MenuDepth.vignette(0.6));

        var listW:Int = Std.int(Math.max(200, FlxG.width - DETAIL_W));
        detailBg = new FlxSprite(listW, 0).makeGraphic(DETAIL_W, Std.int(FlxG.height), FlxColor.fromRGB(7, 4, 18, 248));
        add(detailBg);
        detailBorder = new FlxSprite(listW, 0).makeGraphic(2, Std.int(FlxG.height), FlxColor.fromRGB(145, 50, 230));
        add(detailBorder);

        var scrollBarX = listW - 6;
        scrollBarBg = new FlxSprite(scrollBarX, LIST_TOP).makeGraphic(4, Std.int(FlxG.height - LIST_TOP - 10), FlxColor.fromRGB(40, 40, 60, 150));
        add(scrollBarBg);
        scrollBarHandle = new FlxSprite(scrollBarX, LIST_TOP).makeGraphic(4, 30, FlxColor.fromRGB(160, 80, 240));
        add(scrollBarHandle);

        var dp:Int = listW + 20;
        var dw:Int = Std.int(Math.max(200, DETAIL_W - 36));
        var fontName = getFont();

        detailName = new FlxText(dp, TOP_H + 14, dw, " ", 30);
        detailName.setFormat(fontName, 30, FlxColor.WHITE, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.fromRGB(80, 0, 160));
        makeSafeText(detailName);
        add(detailName);

        detailDiv1 = new FlxSprite(dp, TOP_H + 52).makeGraphic(dw, 1, FlxColor.fromRGB(65, 35, 105));
        add(detailDiv1);

        detailDesc = new FlxText(dp, TOP_H + 62, dw, " ", 19);
        detailDesc.setFormat(fontName, 19, FlxColor.fromRGB(195, 175, 220), FlxTextAlign.LEFT);
        detailDesc.wordWrap = true;
        makeSafeText(detailDesc);
        add(detailDesc);

        detailDiv2 = new FlxSprite(dp, TOP_H + 160).makeGraphic(dw, 1, FlxColor.fromRGB(65, 35, 105));
        add(detailDiv2);

        detailValLabel = new FlxText(dp, TOP_H + 170, dw, "VALOR ACTUAL", 14);
        detailValLabel.setFormat(fontName, 14, FlxColor.fromRGB(160, 80, 240), FlxTextAlign.LEFT);
        makeSafeText(detailValLabel);
        add(detailValLabel);

        detailValue = new FlxText(dp, TOP_H + 192, dw, " ", 42);
        detailValue.setFormat(fontName, 42, FlxColor.WHITE, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.fromRGB(60, 0, 130));
        makeSafeText(detailValue);
        add(detailValue);

        detailBarBg = new FlxSprite(dp, 0).makeGraphic(dw, 6, FlxColor.fromRGB(40, 25, 65));
        add(detailBarBg);
        detailBarFill = new FlxSprite(dp, 0).makeGraphic(dw, 6, FlxColor.fromRGB(175, 95, 255));
        detailBarFill.origin.set(0, 3);
        add(detailBarFill);

        detailDiv3 = new FlxSprite(dp, TOP_H + 250).makeGraphic(dw, 1, FlxColor.fromRGB(65, 35, 105));
        add(detailDiv3);

        detailDisabled = new FlxText(dp, TOP_H + 260, dw, " ", 18);
        detailDisabled.setFormat(fontName, 18, FlxColor.fromRGB(200, 80, 80), FlxTextAlign.LEFT);
        detailDisabled.wordWrap = true;
        makeSafeText(detailDisabled);
        add(detailDisabled);

        detailHint = new FlxText(dp, FlxG.height - 120, dw, " ", 18);
        detailHint.setFormat(fontName, 18, FlxColor.fromRGB(120, 90, 160), FlxTextAlign.LEFT);
        detailHint.wordWrap = true;
        makeSafeText(detailHint);
        add(detailHint);

        topBar = new FlxSprite().makeGraphic(Std.int(FlxG.width), TOP_H, FlxColor.fromRGB(10, 5, 22, 238));
        add(topBar);

        topLine = new FlxSprite(0, TOP_H - 2).makeGraphic(Std.int(FlxG.width), 2, FlxColor.fromRGB(160, 55, 255));
        add(topLine);

        titleTxt = new FlxText(26, 10, 500, "OPCIONES", 44);
        titleTxt.setFormat(fontName, 44, FlxColor.WHITE, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.fromRGB(90, 0, 180));
        makeSafeText(titleTxt);
        add(titleTxt);

        var hintTxt = new FlxText(26, 56, 600, "TAB siguiente cat   ESC guardar y salir   ENTER confirmar", 13);
        hintTxt.setFormat(fontName, 13, FlxColor.fromRGB(110, 80, 150), FlxTextAlign.LEFT);
        makeSafeText(hintTxt);
        add(hintTxt);

        var listW2:Int = Std.int(Math.max(200, FlxG.width - DETAIL_W));
        tabW = Std.int(listW2 / categories.length);
        for (i in 0...categories.length)
        {
            var tw:Int    = tabW;
            var tx:Int    = i * tw;
            var tabBg     = new FlxSprite(tx, TOP_H).makeGraphic(tw - 2, TAB_H, FlxColor.fromRGB(20, 10, 40));
            tabBg.alpha   = 0.85;
            tabBgs.push(tabBg);
            add(tabBg);

            var tabAcc    = new FlxSprite(tx, TOP_H + TAB_H - 3).makeGraphic(tw - 2, 3, FlxColor.fromRGB(160, 55, 255));
            tabAcc.visible = false;
            tabAccents.push(tabAcc);
            add(tabAcc);

            var tabTxt = new FlxText(tx + 6, TOP_H + 8, tw - 12, categories[i], 18);
            tabTxt.setFormat(fontName, 18, FlxColor.fromRGB(150, 120, 190), FlxTextAlign.CENTER);
            makeSafeText(tabTxt);
            tabTxts.push(tabTxt);
            add(tabTxt);
            tabHl.push(i == curCat ? 1 : 0);
        }

        tabSlider = new FlxSprite(curCat * tabW, TOP_H + TAB_H - 3).makeGraphic(tabW - 2, 3, FlxColor.fromRGB(200, 130, 255));
        add(tabSlider);

        for (o in [topBar, topLine, titleTxt, hintTxt]) { topObjs.push(o); topBaseY.push(o.y); }
        for (i in 0...categories.length) tabBaseY.push(tabBgs[i].y);
        for (o in [detailBg, detailBorder, detailName, detailDiv1, detailDesc, detailDiv2, detailValLabel, detailValue,
                   detailBarBg, detailBarFill, detailDiv3, detailDisabled, detailHint])
        {
            rightObjs.push(o); rightBaseX.push(o.x);
        }
        animateScene(0);
    }

    static inline function prog(t:Float, start:Float, dur:Float):Float
    {
        var p = (t - start) / dur;
        return p < 0 ? 0 : (p > 1 ? 1 : p);
    }

    function animateScene(elapsed:Float):Void
    {
        screenT += elapsed;
        detailAnim = Math.max(0, detailAnim - elapsed * 5);
        valuePop = Math.max(0, valuePop - elapsed * 6);
        var f:Float = 1 - Math.exp(-elapsed * 16);

        if (screenT < 1.3)
        {
            var pt = FlxEase.expoOut(prog(screenT, 0, 0.55));
            for (i in 0...topObjs.length) topObjs[i].y = topBaseY[i] - 90 * (1 - pt);
            for (i in 0...tabBgs.length)
            {
                var off = -(TOP_H + TAB_H) * (1 - FlxEase.backOut(prog(screenT, 0.08 + i * 0.045, 0.45)));
                tabBgs[i].y = tabBaseY[i] + off;
                tabTxts[i].y = tabBaseY[i] + 8 + off;
                tabAccents[i].y = tabBaseY[i] + TAB_H - 3 + off;
            }
        }
        tabSlider.y = tabBgs[curCat].y + TAB_H - 3;

        for (i in 0...tabBgs.length)
        {
            var t:Float = (i == curCat) ? 1 : 0;
            tabHl[i] += (t - tabHl[i]) * f;
            tabBgs[i].color = FlxColor.interpolate(FlxColor.fromRGB(20, 10, 40), FlxColor.fromRGB(60, 22, 105), tabHl[i]);
            tabTxts[i].color = FlxColor.interpolate(FlxColor.fromRGB(130, 100, 170), FlxColor.fromRGB(240, 200, 255), tabHl[i]);
            var sc = 1 + 0.08 * tabHl[i];
            tabTxts[i].scale.set(sc, sc);
        }
        var sx:Float = curCat * tabW;
        tabSlider.x += (sx - tabSlider.x) * (1 - Math.exp(-elapsed * 14));
        if (Math.abs(sx - tabSlider.x) < 0.5) tabSlider.x = sx;

        var rOff = (DETAIL_W + 20) * (1 - FlxEase.expoOut(prog(screenT, 0.05, 0.6)));
        var dE = FlxEase.cubeOut(1 - detailAnim);
        for (i in 0...rightObjs.length)
        {
            var o = rightObjs[i];
            var x = rightBaseX[i] + rOff;
            if (o == detailName) { x += 30 * (1 - dE); o.alpha = dE; }
            else if (o == detailDesc) { x += 50 * (1 - dE); o.alpha = dE; }
            o.x = x;
        }
        var pop = 1 + 0.18 * valuePop * valuePop;
        detailValue.origin.set(0, detailValue.frameHeight * 0.5);
        detailValue.scale.set(pop, pop);
        if (changingKey)
        {
            captureT += elapsed;
            detailValue.alpha = 0.45 + 0.55 * (Math.sin(captureT * 9) + 1) * 0.5;
        }
        else detailValue.alpha = 1;

        if (barTarget >= 0)
        {
            barFrac += (barTarget - barFrac) * f;
            detailBarFill.scale.x = Math.max(0.001, barFrac);
        }

        if (titleTxt != null)
            titleTxt.color = FlxColor.interpolate(FlxColor.WHITE, FlxColor.fromRGB(225, 190, 255), (Math.sin(screenT * 1.6) + 1) * 0.5);
    }

    function updateTabs():Void
    {
        for (i in 0...categories.length)
        {
            var sel = (i == curCat);
            tabAccents[i].visible = false; // el indicador de pestaña activa lo dibuja tabSlider
        }
    }

    function rebuildList():Void
    {
        for (b in itemBgs)    { remove(b,    true); b.destroy(); }
        for (l in itemLabels) { remove(l,    true); l.destroy(); }
        for (v in itemValues) { remove(v,    true); v.destroy(); }
        for (ic in itemIcons) { remove(ic,   true); ic.destroy(); }
        for (m in itemMarkers) { remove(m,   true); m.destroy(); }
        itemBgs = []; itemLabels = []; itemValues = []; itemIcons = []; itemMarkers = [];
        filtered = [];

        for (i in 0...opts.length)
            if (opts[i].cat == categories[curCat])
                filtered.push(i);

        var listW:Int = Std.int(Math.max(200, FlxG.width - DETAIL_W - 8));
        var fontName = getFont();

        for (row in 0...filtered.length)
        {
            var cardRow = isQualityCardRow(row);
            var rowH = rowPixelHeight(row);
            var y = rowY(row, 0);
            var labelSize = cardRow ? 31 : 27;
            var valueSize = cardRow ? 30 : 23;
            var bg2 = new FlxSprite(LIST_X, y).makeGraphic(listW, rowH - 5, FlxColor.fromRGB(25, 12, 45, 190));
            itemBgs.push(bg2); add(bg2);

            var lbl = new FlxText(LIST_X + 48, y + (cardRow ? 25 : 14), Std.int(Math.max(100, listW - 180)), opts[filtered[row]].label, labelSize);
            lbl.setFormat(fontName, labelSize, FlxColor.WHITE, FlxTextAlign.LEFT);
            makeSafeText(lbl);
            itemLabels.push(lbl); add(lbl);

            var val = new FlxText(LIST_X, y + (cardRow ? 26 : 16), Std.int(Math.max(100, listW - 12)), " ", valueSize);
            val.setFormat(fontName, valueSize, FlxColor.fromRGB(255, 215, 80), FlxTextAlign.RIGHT);
            makeSafeText(val);
            itemValues.push(val); add(val);

            var iconSize = cardRow ? 25 : 22;
            var ico = new FlxText(LIST_X + 12, y + (cardRow ? 30 : 17), 30, " ", iconSize);
            ico.setFormat(fontName, iconSize, FlxColor.fromRGB(160, 80, 240), FlxTextAlign.LEFT);
            makeSafeText(ico);
            itemIcons.push(ico); add(ico);
        }

        curSel     = 0;
        listScroll = 0;
        scrollVis  = 0;
        rowHl = [for (i in 0...filtered.length) (i == 0 ? 1.0 : 0.0)];
        // Barra y brillo de selección se re-agregan al final para quedar encima de las filas.
        if (selGlow == null) selGlow = new FlxSprite().makeGraphic(listW, QUALITY_CARD_H - 5, FlxColor.fromRGB(200, 120, 255));
        if (selBar == null) selBar = new FlxSprite().makeGraphic(6, QUALITY_CARD_H - 11, FlxColor.fromRGB(255, 200, 255));
        remove(selGlow, true); remove(selBar, true);
        add(selGlow); add(selBar);
        selGlow.alpha = 0;
        selBar.alpha = 0;
        selBarY = -1;
        selBarVel = 0;
        introT = 0;
        refreshAll();
        animateList(0); // posiciona; la cascada de entrada corre en update
        updateScrollBar();
    }

    function qualityCardVisible():Bool
    {
        return curCat >= 0 && curCat < categories.length && categories[curCat] == "Gráficos"
            && filtered.length > 0 && opts[filtered[0]].label == "Calidad de Rendimiento";
    }

    function isQualityCardRow(row:Int):Bool
        return qualityCardVisible() && row == 0;

    function rowY(row:Int, scroll:Float):Float
    {
        var gapOffset:Float = qualityCardVisible()
            ? (Math.min(row, 1) - Math.min(Math.max(scroll, 0), 1)) * QUALITY_CARD_GAP
            : 0;
        return LIST_TOP + (row - scroll) * ROW_H + gapOffset;
    }

    function rowPixelHeight(row:Int):Int
        return isQualityCardRow(row) ? QUALITY_CARD_H : ROW_H;

    function maxVisible():Int
    {
        var available:Float = FlxG.height - LIST_TOP - 10;
        if (qualityCardVisible() && listScroll == 0)
            available -= (QUALITY_CARD_H - ROW_H) + QUALITY_CARD_GAP;
        return Std.int(Math.max(1, available / ROW_H));
    }

    function isDisabled(label:String):Bool
    {
        return switch (label)
        {

            case "GPU Cache":   ClientPrefs.lowQuality;
            case "Shaders":     ClientPrefs.lowQuality;
            case "Espejo de Bordes": ClientPrefs.lowQuality;
            case "Zoom por Graves": !ClientPrefs.cameraZoomOnBeat;
            case "Bloom", "Blur", "Nitidez": !ClientPrefs.shadersEnabled || ClientPrefs.lowQuality || ClientPrefs.qualityMode == "minimal";
            case "Grano", "Viñeta": !ClientPrefs.shadersEnabled || ClientPrefs.lowQuality;
            default: false;
        };
    }

    function disabledReason(label:String):String
    {
        return switch (label)
        {

            case "GPU Cache":   "Desactivado en Modo Memoria Baja.";
            case "Shaders":     "Desactivado en Modo Memoria Baja.";
            case "Espejo de Bordes": "Desactivado en Modo Memoria Baja.";
            case "Zoom por Graves": "Requiere activar Zoom de Cámara primero.";
            case "Bloom", "Blur", "Nitidez": "Requiere Shaders, sin Modo Memoria Baja y calidad Alta, Media o Ultra.";
            case "Grano", "Viñeta": "Requiere activar Shaders y desactivar Modo Memoria Baja.";
            default: "";
        };
    }

    function getTypeIcon(t:OptType):String
    {
        return switch (t)
        {
            case TOGGLE:  "\u25CB";
            case CHOICE:  "\u25C4\u25BA";
            case NUMBER:  "\u2194";
            case KEYBIND: "\u2328";
            case ACTION:  "\u23CE";
        };
    }

    function getHint(o:OptDef):String
    {
        if (isDisabled(o.label)) return disabledReason(o.label);
        return switch (o.type)
        {
            case TOGGLE:  "ENTER o \u2190\u2192 : activar / desactivar";
            case CHOICE:  "\u2190\u2192 : cambiar opción   ENTER : siguiente";
            case NUMBER:  "\u2190\u2192 : ajustar valor\nMantén pulsado para cambio rápido";
            case KEYBIND: "ENTER : reasignar teclas\nSoporta hasta 2 teclas por acción";
            case ACTION:  "ENTER : ejecutar acción";
        };
    }

    function getOptValue(label:String):String
    {
        if (isDisabled(label))
        {
            return switch (label)
            {

                default: "---";
            };
        }
        return switch (label)
        {
            case "Downscroll":          ClientPrefs.downScroll            ? "ON" : "OFF";
            case "Hidden Notes":        ClientPrefs.hiddenNotes            ? "ON" : "OFF";
            case "Sudden Death":        ClientPrefs.suddenDeath            ? "ON" : "OFF";
            case "Mirror":              ClientPrefs.mirrorMode             ? "ON" : "OFF";
            case "Instakill":           ClientPrefs.getGameplaySetting("instakill", false) == true ? "ON" : "OFF";
            case "Forzar 4K":           ClientPrefs.forceMania4K          ? "ON" : "OFF";
            case "Middlescroll":        ClientPrefs.middlescroll          ? "ON" : "OFF";
            case "Teclado de baja latencia": ClientPrefs.preciseKeyboard ? "ON" : "OFF";
            case "Ghost Tapping":       ClientPrefs.ghostTapping          ? "ON" : "OFF";
            case "Ocultar Rival":       ClientPrefs.opponentStrums        ? "OFF" : "ON";
            case "Botplay":             ClientPrefs.getGameplaySetting("botplay",  false) ? "ON" : "OFF";
            case "Modo Práctica":       ClientPrefs.getGameplaySetting("practice", false) ? "ON" : "OFF";
            case "Scroll Speed":        '${FlxMath.roundDecimal(ClientPrefs.getGameplaySetting("scrollspeed", 1.0), 1)}x';
#if FLX_PITCH
            case "Playback Rate":       '${FlxMath.roundDecimal(ClientPrefs.getGameplaySetting("songspeed", 1.0), 2)}x';
#end
            case "Safe Frames":         '${Std.int(ClientPrefs.safeFrames)}';
            case "Health Gain":         '${FlxMath.roundDecimal(ClientPrefs.getGameplaySetting("healthgain", 1.0), 1)}x';
            case "Health Loss":         '${FlxMath.roundDecimal(ClientPrefs.getGameplaySetting("healthloss", 1.0), 1)}x';
            case "Offset de Canción":   '${Std.int(ClientPrefs.noteOffset)} ms';
            case "Auto-Pausa":          ClientPrefs.autoPause             ? "ON" : "OFF";
            case "Antialiasing":        ClientPrefs.globalAntialiasing    ? "ON" : "OFF";
            case "Note Splashes":       ClientPrefs.noteSplashes          ? "ON" : "OFF";
            case "Shaders":             ClientPrefs.shadersEnabled        ? "ON" : "OFF";
            case "Espejo de Bordes":    ClientPrefs.borderMirrorEnabled   ? "ON" : "OFF";
            case "GPU Cache":           ClientPrefs.gpuCaching            ? "ON" : "OFF";
            case "Modo Memoria Baja":   ClientPrefs.lowQuality            ? "ON" : "OFF";
            case "Zoom de Cámara":      ClientPrefs.cameraZoomOnBeat      ? "ON" : "OFF";
            case "Zoom por Graves":     ClientPrefs.bassZoomEnabled       ? "ON" : "OFF";
            case "Ocultar HUD":         ClientPrefs.hideHud               ? "ON" : "OFF";
            case "Luces Parpadeantes":  ClientPrefs.getGameplaySetting("flashingLights", true) ? "ON" : "OFF";
            case "Pantalla Completa":   FlxG.fullscreen                   ? "ON" : "OFF";
            case "Posición de Ratings": getRatingPositionLabel(ClientPrefs.ratingPosition);
            case "Calidad de Rendimiento": switch (ClientPrefs.qualityMode) { case "full": "Ultra"; case "reduced": "Media"; case "minimal": "Baja"; default: "Alta"; };
            #if windows
            case "Resolución interna": ClientPrefs.render720p ? "720p" : "Normal";
            #end
            case "Sin Reset":           ClientPrefs.noReset               ? "ON" : "OFF";
            case "Trail de Personajes": ClientPrefs.getGameplaySetting("characterTrail", true) ? "ON" : "OFF";
            case "Vol. Master":        '${Std.int(AudioManager.masterVolume * 100)}%';
            case "Vol. Hitsound":      '${Std.int(ClientPrefs.hitsoundVolume * 100)}%';
            case "Vol. Música Menú":    '${Std.int(ClientPrefs.getGameplaySetting("menuMusicVolume", 1.0) * 100)}%';
            case "Música de Pausa":     ClientPrefs.pauseMusic;
            case "FPS Máximo":          ClientPrefs.framerate >= 1000 ? "Sin límite" : '${ClientPrefs.framerate} FPS';
            case "Scripts Controlan Ventana": ClientPrefs.scriptsForceWindow ? "ON" : "OFF";
            case "Tope de Scripts":     ClientPrefs.frameCap <= 0 ? "Sin límite" : Std.string(ClientPrefs.frameCap);

            case "Mostrar FPS":         ClientPrefs.showFPS               ? "ON" : "OFF";
            case "Errores de Script en Pantalla": ClientPrefs.scriptErrorsOnScreen ? "ON" : "OFF";
            case "Resetear Controles":  "ENTER";
            case "Calibrar Latencia de Audio": "ENTER";
            case "Teclas Multikey (5K-9K)": "ENTER";
            case "Restablecer Mejoras": "ENTER";
            case "Viñeta": '${Math.round(chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_VIGNETTE, 0) * 100)}%';
            case "Nitidez": '${Math.round(chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_SHARP, 0) * 100)}%';
            case "Grano": '${Math.round(chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_GRAIN, 0) * 100)}%';
            case "Blur": '${Math.round(chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_BLUR, 0) * 100)}%';
            case "Bloom": '${Math.round(chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_BLOOM, 0) * 100)}%';
            case "Realce de Bajos":    '${Math.round(chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_BASS, 0) * 100)}%';
            case "Claridad de Sonido": '${Math.round(chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_CLARITY, 0) * 100)}%';
            case "Saturación":         '${Math.round(chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_SAT, 1) * 100)}%';
            case "Contraste":          '${Math.round(chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_CONTRAST, 1) * 100)}%';
            case "Brillo":             '${Math.round(chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_BRIGHT, 1) * 100)}%';
            case "Modo Focus":         '${Math.round(chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_FOCUS, 0) * 100)}%';
            default:
                if (keyBindMap.exists(label)) getKeyName(keyBindMap.get(label));
                else "";
        };
    }

    function getRatingPositionLabel(pos:String):String
    {
        return switch (pos) {
            case "left": "Izquierda";
            case "right": "Derecha";
            default: "Centro";
        };
    }

    function getKeyName(bindKey:String):String
    {
        var binds = ClientPrefs.keyBinds.get(bindKey);
        if (binds == null || binds.length == 0) return "---";
        var names:Array<String> = [];
        for (k in binds) if (k != FlxKey.NONE) names.push(k.toString());
        return names.length > 0 ? names.join(" / ") : "---";
    }

    function refreshAll():Void
    {
        if (filtered.length == 0) return;
        var mv = maxVisible();
        if (curSel < listScroll)             listScroll = curSel;
        else if (curSel >= listScroll + mv)  listScroll = curSel - mv + 1;

        for (i in 0...filtered.length)
        {
            var sel  = i == curSel;
            var dis  = isDisabled(opts[filtered[i]].label);
            itemLabels[i].color = dis ? FlxColor.fromRGB(90, 75, 110) : sel ? FlxColor.fromRGB(250, 200, 255) : FlxColor.WHITE;
            var vtxt = getOptValue(opts[filtered[i]].label);
            itemValues[i].color = dis ? FlxColor.fromRGB(90, 75, 110) : (vtxt == "ON" ? COL_ON : (vtxt == "OFF" ? COL_OFF : COL_VAL));
            itemValues[i].text  = vtxt;
            itemValues[i].scale.set(1, 1);
            itemIcons[i].text   = getTypeIcon(opts[filtered[i]].type);
            itemIcons[i].color  = dis ? FlxColor.fromRGB(70, 55, 90) : sel ? FlxColor.fromRGB(220, 100, 255) : FlxColor.fromRGB(140, 70, 200);
            makeSafeText(itemValues[i]);
            makeSafeText(itemIcons[i]);
        }

        var cur = opts[filtered[curSel]];
        var dis = isDisabled(cur.label);
        detailName.text      = cur.label.toUpperCase();
        detailName.color     = dis ? FlxColor.fromRGB(150, 110, 180) : FlxColor.WHITE;
        detailDesc.text      = cur.desc;
        detailValue.text     = getOptValue(cur.label);
        detailValue.color    = dis ? FlxColor.fromRGB(110, 90, 140) : (detailValue.text == "ON" ? COL_ON : (detailValue.text == "OFF" ? COL_OFF : FlxColor.WHITE));
        detailValue.scale.set(1, 1);
        detailHint.text      = getHint(cur);
        detailDisabled.text  = dis ? "\u26A0 " + disabledReason(cur.label) : "";

        makeSafeText(detailName);
        makeSafeText(detailDesc);
        makeSafeText(detailValue);
        makeSafeText(detailHint);
        makeSafeText(detailDisabled);
        var showBar = cur.type == NUMBER && !dis && cur.max != null && cur.min != null && cur.max > cur.min;
        detailBarBg.visible = detailBarFill.visible = showBar;
        if (showBar)
        {
            var frac = FlxMath.bound((getNumericValue(cur.label) - cur.min) / (cur.max - cur.min), 0, 1);
            if (barTarget < 0) barFrac = frac;
            barTarget = frac;
        }
        else barTarget = -1;
        layoutDetail();

        updateScrollBar();
    }

    function layoutDetail():Void
    {
        if (detailName == null || detailDesc == null) return;
        var y:Float = detailName.y + detailName.height + 6;
        detailDiv1.y = y;
        detailDesc.y = y + 10;
        y = detailDesc.y + detailDesc.height + 8;
        detailDiv2.y = y;
        detailValLabel.y = y + 10;
        detailValue.y = detailValLabel.y + 22;
        y = detailValue.y + detailValue.height + 8;
        if (detailBarBg != null && detailBarBg.visible)
        {
            detailBarBg.y = detailBarFill.y = y;
            y += 16;
        }
        detailDiv3.y = y;
        detailDisabled.y = y + 10;
    }

    function updateScrollBar():Void
    {
        if (filtered.length == 0) return;
        var total = filtered.length;
        var visible = maxVisible();
        if (visible >= total) {
            scrollBarHandle.visible = false;
            scrollBarBg.visible = false;
            return;
        }
        scrollBarHandle.visible = true;
        scrollBarBg.visible = true;

        var barHeight = FlxG.height - LIST_TOP - 10;
        var handleHeight = Math.max(20, (visible / total) * barHeight);
        var handleY = LIST_TOP + (curSel / total) * (barHeight - handleHeight);
        if (handleTargetY < 0) scrollBarHandle.y = handleY;
        handleTargetY = handleY;
        scrollBarHandle.setGraphicSize(4, Std.int(handleHeight));
        scrollBarHandle.updateHitbox();
    }

    function animateList(elapsed:Float):Void
    {
        if (filtered.length == 0) return;
        var f:Float = 1 - Math.exp(-elapsed * 14);
        var fHl:Float = 1 - Math.exp(-elapsed * 18);
        scrollVis += (listScroll - scrollVis) * f;
        if (Math.abs(listScroll - scrollVis) < 0.002) scrollVis = listScroll;
        var mv = maxVisible();
        var bottom:Float = FlxG.height - 10;
        var selX:Float = 0;
        var selA:Float = 0;
        for (i in 0...filtered.length)
        {
            if (i >= itemBgs.length) break;
            var y:Float = rowY(i, scrollVis);
            var rowH:Float = rowPixelHeight(i);
            var a:Float = 1;
            if (y < LIST_TOP) a = 1 - (LIST_TOP - y) / rowH;
            else if (y + rowH > bottom) a = 1 - (y + rowH - bottom) / rowH;
            if (a < 0) a = 0;
            var rowIn:Float = FlxEase.expoOut(prog(introT, Math.max(0, i - listScroll) * 0.035, 0.42));
            var xOff:Float = tabDir * 70 * (1 - rowIn);
            a *= rowIn;
            if (i == curSel) { selX = xOff; selA = a; }
            var vis:Bool = a > 0.01;
            var t:Float = (i == curSel) ? 1 : 0;
            var hl:Float = (i < rowHl.length) ? rowHl[i] + (t - rowHl[i]) * fHl : t;
            if (Math.abs(t - hl) < 0.003) hl = t;
            if (i < rowHl.length) rowHl[i] = hl;

            itemBgs[i].visible = vis;     itemBgs[i].y = y;          itemBgs[i].alpha = a;
            itemBgs[i].x = LIST_X + xOff;
            itemBgs[i].color = FlxColor.interpolate(ROW_COLOR, ROW_COLOR_SEL, isQualityCardRow(i) ? Math.max(hl, 0.18) : hl);
            itemLabels[i].visible = vis;  itemLabels[i].y = y + (isQualityCardRow(i) ? 25 : 14);  itemLabels[i].alpha = a;
            itemLabels[i].x = LIST_X + 48 + 12 * hl + xOff;
            itemValues[i].visible = vis;  itemValues[i].y = y + (isQualityCardRow(i) ? 26 : 16);  itemValues[i].alpha = a;
            itemValues[i].x = LIST_X + xOff - 6 * hl;
            itemIcons[i].visible = vis;   itemIcons[i].y = y + (isQualityCardRow(i) ? 30 : 17);   itemIcons[i].alpha = a;
            itemIcons[i].x = LIST_X + 12 + 5 * hl + xOff;
            // "Pop" del valor recién cambiado; escala desde su borde derecho porque el texto está alineado a la derecha.
            var vs:Float = (i == curSel) ? 1 + 0.25 * valuePop * valuePop : 1;
            itemValues[i].origin.set(itemValues[i].frameWidth - 4, itemValues[i].frameHeight * 0.5);
            itemValues[i].scale.set(vs, vs);
            if (i == curSel && changingKey) itemValues[i].alpha = a * detailValue.alpha;
        }

        var targetBarY:Float = rowY(curSel, scrollVis) + 3;
        if (selBarY < 0) selBarY = targetBarY;
        var dt:Float = Math.min(elapsed, 1 / 30);
        selBarVel += (targetBarY - selBarY) * 420 * dt;
        selBarVel *= Math.exp(-dt * 26);
        selBarY += selBarVel * dt;
        if (selBar != null)
        {
            selBar.x = LIST_X + selX;
            selBar.y = selBarY;
            selBar.alpha = selA;
            selBar.scale.y = (rowPixelHeight(curSel) - 11) / (QUALITY_CARD_H - 11) * (1 + Math.min(0.35, Math.abs(selBarVel) / 2500));
        }
        if (selGlow != null)
        {
            selGlow.x = LIST_X + selX;
            selGlow.y = selBarY - 3;
            selGlow.alpha = selA * (0.06 + 0.03 * Math.sin(screenT * 3));
            selGlow.scale.y = (rowPixelHeight(curSel) - 5) / (QUALITY_CARD_H - 5);
        }
        if (handleTargetY >= 0 && scrollBarHandle != null)
            scrollBarHandle.y += (handleTargetY - scrollBarHandle.y) * f;
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        introT += elapsed;
        animateScene(elapsed);
        parallax.selX = chimera.ui.MenuDepth.MenuParallax.frac(curCat, categories.length);
        parallax.selY = chimera.ui.MenuDepth.MenuParallax.frac(curSel, filtered.length);
        parallax.update(elapsed);
        animateList(elapsed);
        if (leaving) return;
        if (changingKey) { handleKeyCapture(); return; }

        if (FlxG.keys.justPressed.TAB)
        {
            tabDir = FlxG.keys.pressed.SHIFT ? -1 : 1;
            curCat = (curCat + tabDir + categories.length) % categories.length;
            rebuildList(); updateTabs();
            var tabSnd = Paths.sound("chimeraScroll");
            if (tabSnd != null) FlxG.sound.play(tabSnd, 0.3);
            return;
        }

        if (FlxG.keys.anyJustPressed(ClientPrefs.keyBinds["ui_up"]))   changeSelection(-1);
        if (FlxG.keys.anyJustPressed(ClientPrefs.keyBinds["ui_down"])) changeSelection(1);

        var leftPressed  = FlxG.keys.anyJustPressed(ClientPrefs.keyBinds["ui_left"]);
        var rightPressed = FlxG.keys.anyJustPressed(ClientPrefs.keyBinds["ui_right"]);
        var leftHeld     = FlxG.keys.anyPressed(ClientPrefs.keyBinds["ui_left"]);
        var rightHeld    = FlxG.keys.anyPressed(ClientPrefs.keyBinds["ui_right"]);

        if (leftPressed)  { holdDir = -1; holdTimer = 0; adjustOption(-1); }
        if (rightPressed) { holdDir =  1; holdTimer = 0; adjustOption(1); }

        if (!leftPressed && !rightPressed)
        {
            if (leftHeld || rightHeld)
            {
                holdTimer += elapsed;
                var threshold = holdTimer < HOLD_DELAY ? HOLD_DELAY : HOLD_REPEAT;
                if (holdTimer >= threshold)
                {
                    holdTimer = holdTimer < HOLD_DELAY ? 0 : holdTimer - HOLD_REPEAT;
                    adjustOption(leftHeld ? -1 : 1);
                }
            }
            else { holdDir = 0; holdTimer = 0; }
        }

        if (FlxG.keys.anyJustPressed(ClientPrefs.keyBinds["accept"])) confirmOption();
        if (FlxG.keys.anyJustPressed(ClientPrefs.keyBinds["back"]))
        {
            leaving = true; // evita doble transición con ESC repetido
            ClientPrefs.saveSettings();
            var cancelSnd = Paths.sound("chimeraCancel");
            if (cancelSnd != null) FlxG.sound.play(cancelSnd, 0.5);
            if (onPlayState && PlayState.SONG != null)
            {
                onPlayState = false;
                var modDir = playStateModDir;
                playStateModDir = null;
                CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                    LoadingState.isRestart = true; // misma canción: conservar caché de assets
                    LoadingState.releaseSwitchLock();
                    LoadingState.loadAndSwitch(PlayState.SONG, modDir);
                });
            }
            else
            {
                onPlayState = false;
                CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                    FlxG.switchState(() -> new TitleState());
                });
            }
        }
    }

    function changeSelection(dir:Int):Void
    {
        if (filtered.length == 0) return;
        curSel = (curSel + dir + filtered.length) % filtered.length;
        detailAnim = 1;
        valuePop = 0;
        var scrollSnd = Paths.sound("chimeraScroll");
        if (scrollSnd != null) FlxG.sound.play(scrollSnd, 0.3);
        refreshAll();
    }

    function adjustOption(dir:Int):Void
    {
        if (filtered.length == 0) return;
        var o = opts[filtered[curSel]];
        if (isDisabled(o.label)) return;

        switch (o.type)
        {
            case TOGGLE:
                applyToggle(o.label);
            case CHOICE:
                var choices = o.choices;
                var cur     = getOptValue(o.label);
                var idx     = choices.indexOf(cur);
                // El valor mostrado puede traer sufijo ("144 FPS") y indexOf da -1.
                if (idx < 0)
                    for (i in 0...choices.length)
                        if (StringTools.startsWith(cur, choices[i] + " ")) { idx = i; break; }
                if (idx < 0) idx = 0;
                idx = (idx + dir + choices.length) % choices.length;
                applyChoice(o.label, idx, choices[idx]);
            case NUMBER:
                var step     = (o.step != null) ? o.step : 1;
                var decs     = (o.decimals != null) ? o.decimals : 1;
                var cur:Float = getNumericValue(o.label);
                var nv:Float  = FlxMath.bound(
                    // Redondea al múltiplo del paso (con decimals 0, 0.95 pasaría a 1 y los % quedarían trabados).
                    FlxMath.roundDecimal(Math.round((cur + step * dir) / step) * step, Std.int(Math.max(decs, 4))),
                    (o.min != null) ? o.min : 0,
                    (o.max != null) ? o.max : 99999
                );
                applyNumber(o.label, nv);

            default:
        }

        valuePop = 1;
        ClientPrefs.saveSettings();
        refreshAll();
    }

    function confirmOption():Void
    {
        if (filtered.length == 0) return;
        var o = opts[filtered[curSel]];
        if (isDisabled(o.label)) return;

        switch (o.type)
        {
            case TOGGLE: applyToggle(o.label); valuePop = 1;
            case CHOICE: adjustOption(1);
            case NUMBER: adjustOption(1);
            case ACTION: doAction(o.label);
            case KEYBIND:
                changingKey = true;
                keyTarget   = keyBindMap.get(o.label);
                keyStep     = 0;
                keyFirst    = NONE;
                captureT    = 0;
                detailHint.text = 'Presiona la 1ª tecla para "${o.label}"\nESC = cancelar';
                makeSafeText(detailHint);
                return;
        }

        ClientPrefs.saveSettings();
        refreshAll();
    }

    function applyToggle(label:String):Void
    {
        switch (label)
        {
            case "Downscroll":         ClientPrefs.downScroll          = !ClientPrefs.downScroll;
            case "Hidden Notes":
                ClientPrefs.hiddenNotes = !ClientPrefs.hiddenNotes;
                if (ClientPrefs.hiddenNotes) ClientPrefs.suddenDeath = false;
            case "Sudden Death":
                ClientPrefs.suddenDeath = !ClientPrefs.suddenDeath;
                if (ClientPrefs.suddenDeath) ClientPrefs.hiddenNotes = false;
            case "Mirror":             ClientPrefs.mirrorMode          = !ClientPrefs.mirrorMode;
            case "Instakill":          ClientPrefs.gameplaySettings.set("instakill", !(ClientPrefs.getGameplaySetting("instakill", false) == true));
            case "Forzar 4K":          ClientPrefs.forceMania4K        = !ClientPrefs.forceMania4K;
            case "Middlescroll":       ClientPrefs.middlescroll        = !ClientPrefs.middlescroll;
            case "Teclado de baja latencia": ClientPrefs.preciseKeyboard = !ClientPrefs.preciseKeyboard;
            case "Ghost Tapping":      ClientPrefs.ghostTapping        = !ClientPrefs.ghostTapping;
            case "Ocultar Rival":      ClientPrefs.opponentStrums      = !ClientPrefs.opponentStrums;
            case "Botplay":            ClientPrefs.gameplaySettings.set("botplay",   !ClientPrefs.getGameplaySetting("botplay",   false)); PlayState.botplayMode  = ClientPrefs.getGameplaySetting("botplay",  false);
            case "Modo Práctica":      ClientPrefs.gameplaySettings.set("practice",  !ClientPrefs.getGameplaySetting("practice",  false)); PlayState.practiceMode = ClientPrefs.getGameplaySetting("practice", false);
            case "Sin Reset":
                ClientPrefs.noReset = !ClientPrefs.noReset;
            case "Trail de Personajes":
                var cur:Bool = ClientPrefs.getGameplaySetting("characterTrail", true);
                ClientPrefs.gameplaySettings.set("characterTrail", !cur);
            case "Auto-Pausa":
                ClientPrefs.autoPause = !ClientPrefs.autoPause;
                FlxG.autoPause = ClientPrefs.autoPause;
            case "Scripts Controlan Ventana": ClientPrefs.scriptsForceWindow = !ClientPrefs.scriptsForceWindow;
            case "Antialiasing":       ClientPrefs.globalAntialiasing  = !ClientPrefs.globalAntialiasing;
            case "Note Splashes":      ClientPrefs.noteSplashes        = !ClientPrefs.noteSplashes;
            case "Shaders":            ClientPrefs.shadersEnabled      = !ClientPrefs.shadersEnabled;
            case "Espejo de Bordes":   ClientPrefs.borderMirrorEnabled = !ClientPrefs.borderMirrorEnabled;
            case "GPU Cache":          ClientPrefs.gpuCaching          = !ClientPrefs.gpuCaching;
            case "Zoom de Cámara":     ClientPrefs.cameraZoomOnBeat    = !ClientPrefs.cameraZoomOnBeat;
            case "Zoom por Graves":    ClientPrefs.bassZoomEnabled     = !ClientPrefs.bassZoomEnabled;
            case "Ocultar HUD":        ClientPrefs.hideHud             = !ClientPrefs.hideHud;
            case "Luces Parpadeantes":
                var curF:Bool = ClientPrefs.getGameplaySetting("flashingLights", true);
                ClientPrefs.gameplaySettings.set("flashingLights", !curF);
            case "Mostrar FPS":        ClientPrefs.showFPS             = !ClientPrefs.showFPS;
            case "Errores de Script en Pantalla": ClientPrefs.scriptErrorsOnScreen = !ClientPrefs.scriptErrorsOnScreen;

            case "Modo Memoria Baja":
                ClientPrefs.lowQuality = !ClientPrefs.lowQuality;
                if (ClientPrefs.lowQuality)
                {
                    ClientPrefs.gpuCaching    = false;
                    ClientPrefs.shadersEnabled = false;
                }
            case "Pantalla Completa":
                ClientPrefs.toggleFullscreen();
        }
        ShaderManager.instance.syncEnabledState();
    }

    function applyChoice(label:String, idx:Int, val:String):Void
    {
        switch (label)
        {
            case "Música de Pausa":
                ClientPrefs.pauseMusic = val;
            case "Tope de Scripts":
                ClientPrefs.frameCap = [60, 120, 240, 360, 0][idx];
            case "FPS Máximo":
                ClientPrefs.framerate = fpsList[idx];
                ClientPrefs.applyFramerate();
            case "Calidad de Rendimiento":
                ClientPrefs.qualityMode = switch (val) { case "Ultra": "full"; case "Alta": "auto"; case "Media": "reduced"; case "Baja": "minimal"; default: "auto"; };
                chimera.backend.PerformanceManager.reset();
            #if windows
            case "Resolución interna":
                ClientPrefs.render720p = val == "720p";
                chimera.backend.PerformanceManager.resetSampling();
            #end
            case "Posición de Ratings":
                ClientPrefs.ratingPosition = switch (val) {
                    case "Izquierda": "left";
                    case "Derecha": "right";
                    default: "center";
                };
        }
    }

    function applyNumber(label:String, val:Float):Void
    {
        switch (label)
        {
            case "Scroll Speed":      ClientPrefs.gameplaySettings.set("scrollspeed", val);
#if FLX_PITCH
            case "Playback Rate":     ClientPrefs.gameplaySettings.set("songspeed", FlxMath.bound(val, 0.5, 3.0));
#end
            case "Safe Frames":       ClientPrefs.safeFrames = Std.int(val);
            case "Health Gain":       ClientPrefs.gameplaySettings.set("healthgain", val);
            case "Health Loss":       ClientPrefs.gameplaySettings.set("healthloss", val);
            case "Offset de Canción": ClientPrefs.noteOffset = Std.int(val);
            case "Vol. Master":
                AudioManager.masterVolume = val;
                AudioManager.applyVolumes();
            case "Vol. Hitsound":     ClientPrefs.hitsoundVolume = val;
            case "Vol. Música Menú":
                ClientPrefs.gameplaySettings.set("menuMusicVolume", val);
                AudioManager.setMusicVolume(val);
            case "Realce de Bajos":    chimera.backend.Enhancements.set(chimera.backend.Enhancements.KEY_BASS, val);
            case "Claridad de Sonido": chimera.backend.Enhancements.set(chimera.backend.Enhancements.KEY_CLARITY, val);
            case "Saturación":         chimera.backend.Enhancements.set(chimera.backend.Enhancements.KEY_SAT, val);
            case "Contraste":          chimera.backend.Enhancements.set(chimera.backend.Enhancements.KEY_CONTRAST, val);
            case "Brillo":             chimera.backend.Enhancements.set(chimera.backend.Enhancements.KEY_BRIGHT, val);
            case "Modo Focus":         chimera.backend.Enhancements.set(chimera.backend.Enhancements.KEY_FOCUS, val);
            case "Viñeta": chimera.backend.Enhancements.set(chimera.backend.Enhancements.KEY_VIGNETTE, val);
            case "Nitidez": chimera.backend.Enhancements.set(chimera.backend.Enhancements.KEY_SHARP, val);
            case "Grano": chimera.backend.Enhancements.set(chimera.backend.Enhancements.KEY_GRAIN, val);
            case "Blur": chimera.backend.Enhancements.set(chimera.backend.Enhancements.KEY_BLUR, val);
            case "Bloom": chimera.backend.Enhancements.set(chimera.backend.Enhancements.KEY_BLOOM, val);
        }
    }

    function getNumericValue(label:String):Float
    {
        return switch (label)
        {
            case "Scroll Speed":      ClientPrefs.getGameplaySetting("scrollspeed", 1.0);
#if FLX_PITCH
            case "Playback Rate":     ClientPrefs.getGameplaySetting("songspeed", 1.0);
#end
            case "Safe Frames":       ClientPrefs.safeFrames;
            case "Health Gain":       ClientPrefs.getGameplaySetting("healthgain", 1.0);
            case "Health Loss":       ClientPrefs.getGameplaySetting("healthloss", 1.0);
            case "Offset de Canción": ClientPrefs.noteOffset;
            case "Vol. Master":       AudioManager.masterVolume;
            case "Vol. Hitsound":     ClientPrefs.hitsoundVolume;
            case "Vol. Música Menú":  ClientPrefs.getGameplaySetting("menuMusicVolume", 1.0);
            case "Realce de Bajos":    chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_BASS, 0);
            case "Claridad de Sonido": chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_CLARITY, 0);
            case "Saturación":         chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_SAT, 1);
            case "Contraste":          chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_CONTRAST, 1);
            case "Brillo":             chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_BRIGHT, 1);
            case "Modo Focus":         chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_FOCUS, 0);
            case "Viñeta": chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_VIGNETTE, 0);
            case "Nitidez": chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_SHARP, 0);
            case "Grano": chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_GRAIN, 0);
            case "Blur": chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_BLUR, 0);
            case "Bloom": chimera.backend.Enhancements.get(chimera.backend.Enhancements.KEY_BLOOM, 0);
            default: 0;
        };
    }

    function doAction(label:String):Void
    {
        switch (label)
        {
            case "Resetear Controles": ClientPrefs.resetKeys(true);
            case "Restablecer Mejoras":
                chimera.backend.Enhancements.resetAll();
                ClientPrefs.saveSettings();
                refreshAll();
            case "Calibrar Latencia de Audio":
                FlxG.switchState(() -> new chimera.states.LatencyState());
            case "Teclas Multikey (5K-9K)":
                persistentUpdate = false;
                var mkSub = new chimera.substates.MultikeyBindsSubState();
                mkSub.closeCallback = function() {
                    persistentUpdate = true;
                    refreshAll();
                };
                openSubState(mkSub);
        }
    }

    function handleKeyCapture():Void
    {
        if (FlxG.keys.justPressed.ESCAPE)
        {
            changingKey = false;
            keyTarget = ""; keyFirst = NONE;
            refreshAll();
            return;
        }

        var code = FlxG.keys.firstJustPressed();
        if (code == -1) return;

        var key:FlxKey = cast code;
        if (keyStep == 0)
        {
            keyFirst = key;
            keyStep  = 1;
            detailHint.text = 'Primera: ${key.toString()}\nPresiona 2ª tecla o ENTER para confirmar\nESC = cancelar';
            makeSafeText(detailHint);
        }
        else
        {
            var second:FlxKey = (key == FlxKey.ENTER) ? NONE : key;
            var binds:Array<FlxKey> = second == NONE ? [keyFirst] : [keyFirst, second];
            ClientPrefs.keyBinds.set(keyTarget, binds);
            ClientPrefs.saveSettings();
            changingKey = false;
            keyTarget = ""; keyFirst = NONE;
            valuePop = 1;
            refreshAll();
        }
    }
}
