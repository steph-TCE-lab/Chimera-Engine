package chimera.states.editors;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import chimera.backend.Paths;
import chimera.backend.ClientPrefs;
import chimera.states.TitleState;
import chimera.ui.CustomFadeTransition;

/**
 * Punto de entrada a las herramientas de edición del engine (accesible con
 * SUPR desde el título). No requiere ningún framework de UI externo — usa
 * solo FlxText/FlxSprite nativos, consistente con el resto del engine.
 */
class EditorsMenuState extends FlxState
{
    var options:Array<{label:String, desc:String, action:Void->Void}> = [];
    var items:Array<FlxText> = [];
    var itemBgs:Array<FlxSprite> = [];
    var markers:Array<FlxSprite> = [];
    var descText:FlxText;
    var curSelected:Int = 0;

    override public function create():Void
    {
        super.create();
        FlxG.autoPause = false;
        FlxG.mouse.visible = false;

        #if DISCORD_ALLOWED
        chimera.backend.DiscordClient.setMenuPresence("En el menú de editores");
        #end

        var bg = EditorTheme.buildBackground();
        add(bg);

        var topBar = new FlxSprite().makeGraphic(FlxG.width, 70, FlxColor.fromRGB(15, 15, 25, 220));
        add(topBar);
        var topLine = new FlxSprite(0, 70).makeGraphic(FlxG.width, 3, FlxColor.fromRGB(180, 80, 255));
        add(topLine);

        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        var title = new FlxText(30, 12, 600, "EDITORES", 40);
        title.setFormat(font, 40, FlxColor.WHITE, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.fromRGB(100, 0, 180));
        add(title);

        options = [
            {
                label: "Editor de Note Splash",
                desc: "Personaliza el efecto de brillo al acertar notas.\nColores por columna, escala, offset, fps y alpha.",
                action: function() switchTo(() -> new NoteSplashEditorState())
            },
            {
                label: "Editor de Charts",
                desc: "Crea o edita charts (notas por sección).\nSoporta multikey real (4K-9K), snap, BPM/speed y reproducción de audio.",
                action: function() switchTo(() -> new ChartingState())
            },
            {
                label: "Editor de Personajes",
                desc: "Crea o edita personajes de gameplay (characters/*.json).\nAnimaciones, offsets, escala, healthicon y más.",
                action: function() switchTo(() -> new CharacterEditorState())
            },
            {
                label: "Editor de Semanas",
                desc: "Crear o editar archivos de semana (week).\nDefine canciones, personajes de menú, desbloqueo y fondo.",
                action: function() switchTo(() -> new WeekEditorState())
            },
            {
                label: "Editor de Personajes de Menú",
                desc: "Ajusta la imagen, animación y offset de los\npersonajes que aparecen en el menú de Historia.",
                action: function() switchTo(() -> new MenuCharacterEditorState())
            }
        ];

        var startY = 140;
        var rowH = 90;
        for (i in 0...options.length)
        {
            var y = startY + i * rowH;
            var itemBg = new FlxSprite(40, y).makeGraphic(FlxG.width - 80, rowH - 12, FlxColor.fromRGB(30, 20, 50, 200));
            add(itemBg);
            itemBgs.push(itemBg);

            var txt = new FlxText(70, y + 18, FlxG.width - 140, options[i].label, 30);
            txt.setFormat(font, 30, FlxColor.WHITE, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
            add(txt);
            items.push(txt);

            // Marcador real deslizante — mismo patrón real ya aplicado
            // en TitleState/ModsMenuState (pedido explícito del usuario:
            // "aplica ese mismo desplazamiento suave al resto de menus").
            var marker = new FlxSprite(34, y + 6).makeGraphic(6, rowH - 24, FlxColor.fromRGB(255, 200, 255));
            marker.alpha = 0;
            add(marker);
            markers.push(marker);
        }

        descText = new FlxText(40, startY + options.length * rowH + 20, FlxG.width - 80, "", 20);
        descText.setFormat(font, 20, FlxColor.fromRGB(180, 150, 220), FlxTextAlign.LEFT);
        add(descText);

        var hint = new FlxText(0, FlxG.height - 40, FlxG.width, "↑↓ Navegar   ENTER Abrir   ESC Volver", 18);
        hint.setFormat(font, 18, FlxColor.fromRGB(130, 100, 180), FlxTextAlign.CENTER);
        add(hint);

        changeSelection(0);
    }

    function switchTo(makeState:Void->FlxState):Void
    {
        CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
            FlxG.switchState(makeState);
        });
    }

    function changeSelection(change:Int):Void
    {
        curSelected = (curSelected + change + options.length) % options.length;
        for (i in 0...items.length)
        {
            var selected = i == curSelected;
            var txt = items[i];
            var bg2 = itemBgs[i];
            var marker = markers[i];

            FlxTween.cancelTweensOf(txt);
            FlxTween.cancelTweensOf(txt.scale);
            FlxTween.cancelTweensOf(bg2);
            FlxTween.cancelTweensOf(marker);

            if (selected)
            {
                txt.color = FlxColor.fromRGB(255, 200, 255);
                txt.scale.set(1.0, 1.0);
                FlxTween.tween(txt.scale, {x: 1.04, y: 1.04}, 0.12, {ease: FlxEase.backOut,
                    onComplete: function(_) { FlxTween.tween(txt.scale, {x: 1.0, y: 1.0}, 0.1); }});
                bg2.color = FlxColor.fromRGB(80, 20, 130);
                FlxTween.tween(bg2, {alpha: 0.95}, 0.12, {ease: FlxEase.quadOut});
                marker.x = 34 - 8;
                FlxTween.tween(marker, {x: 34, alpha: 1}, 0.15, {ease: FlxEase.expoOut});
            }
            else
            {
                txt.color = FlxColor.WHITE;
                txt.scale.set(1.0, 1.0);
                bg2.color = FlxColor.fromRGB(30, 20, 50);
                FlxTween.tween(bg2, {alpha: 0.6}, 0.12, {ease: FlxEase.quadOut});
                FlxTween.tween(marker, {alpha: 0}, 0.1);
            }
        }
        descText.text = options[curSelected].desc;
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        if (FlxG.keys.justPressed.UP || FlxG.keys.justPressed.W) changeSelection(-1);
        if (FlxG.keys.justPressed.DOWN || FlxG.keys.justPressed.S) changeSelection(1);
        if (FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.SPACE) options[curSelected].action();
        if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.BACKSPACE)
            switchTo(() -> new TitleState());
    }
}
