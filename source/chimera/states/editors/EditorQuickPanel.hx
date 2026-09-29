package chimera.states.editors;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxSubState;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import chimera.backend.Paths;

/**
 * ════════════════════════════════════════════════════════════════════
 *  PANEL RÁPIDO DE EDITOR — substate reutilizable, estilo OptionsState
 * ════════════════════════════════════════════════════════════════════
 *
 * Se abre con TAB desde cualquier editor "pesado" (muchos atajos de
 * teclado difíciles de recordar) y muestra un menú 100% clickeable con
 * mouse: categorías arriba, botones/opciones abajo — igual de accesible
 * que OptionsState, pero con el contenido específico de cada editor.
 *
 * Mientras este panel está abierto, el editor de fondo queda pausado
 * (FlxSubState ya lo hace automáticamente) y ligeramente oscurecido.
 *
 * USO TÍPICO desde un editor:
 *
 *   var panel = new EditorQuickPanel("Editor de Personajes");
 *   panel.addButton("Guardar personaje", COL_OK, function() { saveCharacter(); panel.close(); });
 *   panel.addButton("Cargar otro", COL_ACCENT, function() { loadExistingPrompt(); });
 *   panel.addSeparator("ANIMACIONES");
 *   panel.addButton("Nueva animación", COL_ACCENT, function() { ... });
 *   openSubState(panel);
 */
class EditorQuickPanel extends FlxSubState
{
    static inline var PANEL_W:Int = 520;
    static inline var BTN_H:Int = 44;
    static inline var BTN_GAP:Int = 8;

    var title:String;
    var entries:Array<{type:String, label:String, color:FlxColor, action:Void->Void}> = [];
    var buttonSprites:Array<FlxSprite> = [];
    var buttonTexts:Array<FlxText> = [];
    var hoveredIndex:Int = -1;

    var scrollOffset:Float = 0;
    var contentH:Float = 0;

    public function new(title:String)
    {
        super();
        this.title = title;
    }

    /** Agrega un botón clickeable real. El callback se ejecuta al hacer click (mouse) o presionar ENTER sobre él (teclado). */
    public function addButton(label:String, color:FlxColor, action:Void->Void):Void
    {
        entries.push({type: "button", label: label, color: color, action: action});
    }

    /**
     * Agrega un botón que, al activarse, cierra ESTE panel y abre otro
     * FlxSubState en su lugar (navegación entre paneles) — útil para
     * botones tipo "Ver Animaciones" / "Ver Propiedades" que deberían
     * llevar a una sección distinta con su propio contenido, en vez de
     * solo cambiar una variable y quedarse en el mismo panel.
     */
    public function addNavButton(label:String, color:FlxColor, buildTarget:Void->flixel.FlxSubState):Void
    {
        entries.push({type: "button", label: label, color: color, action: function() {
            var target = buildTarget();
            close();
            if (_openerState != null) _openerState.openSubState(target);
        }});
    }

    /** Estado que abrió este panel — necesario para poder encadenar a otro substate tras cerrar este. Se fija automáticamente al abrir. */
    var _openerState:flixel.FlxState;
    public function setOpener(state:flixel.FlxState):Void { _openerState = state; }

    /** Agrega un separador de sección (solo texto, no clickeable) para agrupar botones relacionados. */
    public function addSeparator(label:String):Void
    {
        entries.push({type: "separator", label: label, color: EditorTheme.COL_TEXT_DIM, action: null});
    }

    /** Agrega una línea informativa (solo texto, no clickeable) — para mostrar valores actuales sin necesidad de un botón. */
    public function addInfo(label:String):Void
    {
        entries.push({type: "info", label: label, color: EditorTheme.COL_TEXT, action: null});
    }

    var curSelection:Int = 0;

    override public function create():Void
    {
        super.create();
        FlxG.mouse.visible = true;

        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        // Fondo oscurecido de todo lo que hay detrás
        var dim = new FlxSprite(0, 0).makeGraphic(FlxG.width, FlxG.height, FlxColor.fromRGB(0, 0, 0, 150));
        add(dim);

        var panelH = Std.int(Math.min(FlxG.height - 80, 60 + entries.length * (BTN_H + BTN_GAP) + 20));
        var panelX = (FlxG.width - PANEL_W) / 2;
        var panelY = (FlxG.height - panelH) / 2;

        var panelBg = new FlxSprite(panelX, panelY).makeGraphic(PANEL_W, panelH, EditorTheme.COL_PANEL);
        add(panelBg);
        var panelEdge = new FlxSprite(panelX, panelY).makeGraphic(PANEL_W, 4, EditorTheme.COL_PANEL_EDGE);
        add(panelEdge);

        var titleTxt = new FlxText(panelX + 16, panelY + 12, PANEL_W - 32, title, 22);
        titleTxt.setFormat(font, 22, EditorTheme.COL_ACCENT, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        add(titleTxt);

        var closeBtn = new FlxSprite(panelX + PANEL_W - 40, panelY + 8).makeGraphic(32, 32, FlxColor.fromRGB(180, 50, 50));
        add(closeBtn);
        var closeTxt = new FlxText(panelX + PANEL_W - 40, panelY + 8, 32, "X", 20);
        closeTxt.setFormat(font, 20, FlxColor.WHITE, FlxTextAlign.CENTER);
        add(closeTxt);

        var y = panelY + 56;
        for (i in 0...entries.length)
        {
            var e = entries[i];
            if (e.type == "separator")
            {
                var sepTxt = new FlxText(panelX + 16, y + 6, PANEL_W - 32, e.label, 15);
                sepTxt.setFormat(font, 15, EditorTheme.COL_TEXT_DIM, FlxTextAlign.LEFT);
                add(sepTxt);
                buttonSprites.push(null);
                buttonTexts.push(sepTxt);
                y += 30;
                continue;
            }

            if (e.type == "info")
            {
                var infoTxt = new FlxText(panelX + 16, y + 10, PANEL_W - 32, e.label, 15);
                infoTxt.setFormat(font, 15, e.color, FlxTextAlign.LEFT);
                add(infoTxt);
                buttonSprites.push(null);
                buttonTexts.push(infoTxt);
                y += BTN_H;
                continue;
            }

            var btnBg = new FlxSprite(panelX + 16, y).makeGraphic(PANEL_W - 32, BTN_H, FlxColor.fromRGB(50, 42, 68));
            add(btnBg);
            var btnEdge = new FlxSprite(panelX + 16, y).makeGraphic(4, BTN_H, e.color);
            add(btnEdge);
            var btnTxt = new FlxText(panelX + 32, y + 12, PANEL_W - 64, e.label, 17);
            btnTxt.setFormat(font, 17, EditorTheme.COL_TEXT, FlxTextAlign.LEFT);
            add(btnTxt);

            buttonSprites.push(btnBg);
            buttonTexts.push(btnTxt);
            y += BTN_H + BTN_GAP;
        }

        var hint = new FlxText(panelX, panelY + panelH + 8, PANEL_W, "Click en una opción, o ↑↓ + ENTER — TAB / ESC para cerrar", 13);
        hint.setFormat(font, 13, EditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
        add(hint);

        // Guardar referencias para el hit-test del botón de cerrar
        this.closeBtnSprite = closeBtn;
        this.panelXCache = panelX;
        this.panelYCache = panelY;

        updateSelectionHighlight();
    }

    var closeBtnSprite:FlxSprite;
    var panelXCache:Float;
    var panelYCache:Float;

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.TAB)
        {
            close();
            return;
        }

        // ── Cerrar con click en la X ──
        if (FlxG.mouse.justPressed && closeBtnSprite != null && mouseOverSprite(closeBtnSprite))
        {
            close();
            return;
        }

        // ── Navegación por teclado (accesibilidad, no obliga a usar mouse) ──
        var selectableIndices = [for (i in 0...entries.length) if (entries[i].type == "button") i];
        if (selectableIndices.length > 0)
        {
            if (FlxG.keys.justPressed.UP)
            {
                var pos = selectableIndices.indexOf(curSelection);
                pos = (pos <= 0) ? selectableIndices.length - 1 : pos - 1;
                curSelection = selectableIndices[pos];
                updateSelectionHighlight();
            }
            if (FlxG.keys.justPressed.DOWN)
            {
                var pos = selectableIndices.indexOf(curSelection);
                pos = (pos < 0 || pos >= selectableIndices.length - 1) ? 0 : pos + 1;
                curSelection = selectableIndices[pos];
                updateSelectionHighlight();
            }
            if (FlxG.keys.justPressed.ENTER && curSelection >= 0 && curSelection < entries.length)
            {
                triggerEntry(curSelection);
            }
        }

        // ── Click con mouse sobre cualquier botón ──
        hoveredIndex = -1;
        for (i in 0...buttonSprites.length)
        {
            var spr = buttonSprites[i];
            if (spr == null) continue;
            if (mouseOverSprite(spr))
            {
                hoveredIndex = i;
                if (FlxG.mouse.justPressed) triggerEntry(i);
                break;
            }
        }
        updateSelectionHighlight();
    }

    function mouseOverSprite(spr:FlxSprite):Bool
    {
        // FlxG.mouse.overlaps() es el método real de Flixel para esto —
        // convierte correctamente las coordenadas de mouse al sistema de
        // la cámara indicada. La comparación manual anterior
        // (FlxG.mouse.screenX/Y contra spr.x/y) asumía que el mouse
        // siempre está en coordenadas de MUNDO de la cámara default, lo
        // cual es incorrecto en cuanto la cámara real usada (acá,
        // FlxG.camera por defecto de este substate) tiene cualquier
        // zoom/scroll distinto de 1:1 — causa real confirmada de que los
        // botones "no respondían" al click.
        return FlxG.mouse.overlaps(spr, FlxG.camera);
    }

    function triggerEntry(index:Int):Void
    {
        if (index < 0 || index >= entries.length) return;
        var e = entries[index];
        if (e.type != "button" || e.action == null) return;
        curSelection = index;

        // Pequeño feedback visual de "click" antes de ejecutar la acción
        var spr = buttonSprites[index];
        if (spr != null)
        {
            var originalColor = spr.color;
            spr.color = FlxColor.WHITE;
            FlxTween.tween(spr, {}, 0.08, {onComplete: function(_) spr.color = originalColor});
        }

        e.action();
    }

    function updateSelectionHighlight():Void
    {
        for (i in 0...buttonSprites.length)
        {
            var spr = buttonSprites[i];
            if (spr == null) continue;
            var isActive = (i == curSelection) || (i == hoveredIndex);
            // Cambio de color real (no solo alpha/escala sutil) — mucho
            // más notorio y confirma visualmente que el mouse SÍ está
            // detectando el botón correctamente.
            spr.color = isActive ? FlxColor.fromRGB(90, 70, 130) : FlxColor.fromRGB(50, 42, 68);
            spr.alpha = 1;
            spr.scale.set(isActive ? 1.02 : 1, 1);

            var txt = buttonTexts[i];
            if (txt != null) txt.color = isActive ? FlxColor.WHITE : EditorTheme.COL_TEXT;
        }
    }
}
