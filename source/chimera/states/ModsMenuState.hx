package chimera.states;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSprite;
import flixel.FlxCamera;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import flixel.util.FlxSpriteUtil;
import flixel.group.FlxSpriteGroup;
import flixel.effects.particles.FlxEmitter;
import flixel.effects.particles.FlxParticle;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import chimera.backend.Paths;
import chimera.backend.Mods;
import chimera.backend.Mods.ModData;
import chimera.backend.WeekData;
import chimera.states.editors.EditorTheme;
import chimera.states.editors.EditorQuickPanel;
import chimera.ui.CustomFadeTransition;

/**
 * ════════════════════════════════════════════════════════════════════
 *  GESTOR DE MODS
 * ════════════════════════════════════════════════════════════════════
 *
 * Antes de esto, el único backend real (Mods.hx) sabía LEER mods
 * instalados, pero no había ningún lugar donde el jugador pudiera
 * habilitar/deshabilitar un mod sin borrar su carpeta a mano. Este menú
 * lista todos los mods instalados (habilitados o no), con su metadata
 * real (pack.json: título, descripción, autor, versión), y permite
 * activarlos/desactivarlos con efecto real inmediato en todo el motor
 * (Mods.getModsList() ya filtra automáticamente los deshabilitados).
 */
class ModsMenuState extends FlxState
{
    var camHUD:FlxCamera;
    // Cámara real dedicada a la lista de mods — pedido explícito del
    // usuario ("verifica que el scroll muestre correctamente los
    // mods"): bug real confirmado con el ocultamiento manual sprite por
    // sprite (cálculo propenso a error, algunas filas quedaban
    // permanentemente invisibles tras el scroll). Se reemplaza por el
    // mecanismo NATIVO de Flixel: una cámara con viewport limitado al
    // área real visible del panel — Flixel recorta automáticamente
    // cualquier contenido fuera de ese viewport, sin cálculo manual.
    var camList:FlxCamera;
    var mods:Array<String> = [];
    var curMod:Int = 0;

    var panelBg:FlxSprite;
    var storeIconBg:FlxSprite;
    var txtTitle:FlxText;
    var rowsGroup:FlxSpriteGroup;
    var txtDetail:FlxText;
    var txtHint:FlxText;
    var txtStatus:FlxText;
    var statusTimer:Float = 0;
    var listAreaW:Float = 0;
    // Sistema real de scroll — pedido explícito del usuario: con muchos
    // mods instalados reales, la lista se desborda fuera del panel
    // visible sin ningún scroll. listAreaTop/listAreaH marcan el
    // rectángulo real visible de la lista; rowYPositions guarda la
    // posición Y real (sin scroll aplicado) de cada fila, calculada en
    // refreshAll(), para poder saber cuál mostrar/ocultar y cuánto
    // desplazar según el mod real seleccionado.
    var listAreaTop:Float = 0;
    var listAreaH:Float = 0;
    var rowYPositions:Array<Float> = [];
    var rowHeights:Array<Float> = [];
    // Referencias reales a los sprites de cada fila — pedido explícito
    // del usuario: mismo sistema real de animación de selección que
    // TitleState (bump de escala, marcador deslizante, fade de color),
    // que necesita animar sprites existentes en vez de reconstruir la
    // lista completa cada vez que cambia la selección.
    var rowHighlights:Array<FlxSprite> = [];
    var rowNames:Array<FlxText> = [];
    var rowChecks:Array<FlxText> = [];
    var rowMarkers:Array<FlxSprite> = [];

    // Ronda 93: canciones por mod (DERECHA) y búsqueda global de canciones (F). Fuente: WeekData.weeksList (lo mismo
    // que lista Freeplay, solo mods habilitados). ENTER abre Freeplay con esa canción seleccionada.
    var songsByMod:Map<String, Array<String>> = new Map();
    var songMode:Int = 0; // 0 = lista de mods, 1 = canciones del mod, 2 = búsqueda
    var songSel:Int = 0;
    var searchQuery:String = "";
    var searchResults:Array<{song:String, mod:String}> = [];
    static inline var SONG_WINDOW:Int = 18;
    static inline var HINT_MODS:String = "ARRIBA/ABAJO: navegar   ESPACIO / ENTER: activar-desactivar   DERECHA / D: canciones del mod   F: buscar canción\n" +
        "R: recargar lista   TAB: panel rápido (mouse)   T: tienda   ESC: volver al menú";

    override public function create():Void
    {
        super.create();
        FlxG.autoPause = false;
        FlxG.mouse.visible = true;

        camHUD = new FlxCamera();
        camHUD.bgColor.alpha = 0;
        FlxG.cameras.add(camHUD, false);

        // Fondo específico de este menú (no es un editor, es parte del
        // flujo real del juego) — assets/images/MenuMS.png, con el mismo
        // fallback seguro a color sólido si no existe.
        add(buildMenuBackground());
        add(buildEmberParticles());

        mods = Mods.getAllInstalledMods();
        buildSongIndex();

        buildUI();
        refreshAll();
    }

    function buildUI():Void
    {
        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        var topBar = new FlxSprite(0, 0).makeGraphic(FlxG.width, 56, FlxColor.fromRGB(20, 16, 30, 235));
        topBar.cameras = [camHUD];
        add(topBar);
        var topLine = new FlxSprite(0, 56).makeGraphic(FlxG.width, 3, EditorTheme.COL_PANEL_EDGE);
        topLine.cameras = [camHUD];
        add(topLine);

        var title = new FlxText(20, 12, 700, "GESTOR DE MODS", 28);
        title.setFormat(font, 28, EditorTheme.COL_TEXT, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.fromRGB(70, 20, 110));
        title.cameras = [camHUD];
        add(title);

        var subtitle = new FlxText(0, 16, FlxG.width - 30, "", 15);
        subtitle.setFormat(font, 15, EditorTheme.COL_TEXT_DIM, FlxTextAlign.RIGHT);
        subtitle.text = mods.length > 0 ? '${mods.length} mod(s) instalado(s)' : "No hay mods instalados";
        subtitle.cameras = [camHUD];
        add(subtitle);

        var panelTop = 76;
        var panelW = FlxG.width - 40;
        var panelH = FlxG.height - panelTop - 100;

        panelBg = new FlxSprite(20, panelTop).makeGraphic(Std.int(panelW), Std.int(panelH), EditorTheme.COL_PANEL);
        panelBg.cameras = [camHUD];
        add(panelBg);
        var edge = new FlxSprite(20, panelTop).makeGraphic(Std.int(panelW), 4, EditorTheme.COL_PANEL_EDGE);
        edge.cameras = [camHUD];
        add(edge);

        var listW = panelW * 0.4;

        txtTitle = new FlxText(34, panelTop + 10, listW - 20, "MODS INSTALADOS", 20);
        txtTitle.setFormat(font, 20, EditorTheme.COL_ACCENT, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        txtTitle.cameras = [camHUD];
        add(txtTitle);

        listAreaW = listW - 20;
        listAreaTop = panelTop + 44;
        listAreaH = panelH - 44 - 10; // margen real inferior de 10px dentro del panel

        // Cámara real dedicada — su viewport (x, y, width, height) real
        // coincide exactamente con el rectángulo visible de la lista.
        // Flixel recorta automáticamente (vía _scrollRect interno real)
        // cualquier contenido que caiga fuera de ese viewport, sin
        // necesitar cálculo manual de visibilidad por sprite.
        camList = new FlxCamera(34, Std.int(listAreaTop), Std.int(listAreaW), Std.int(listAreaH));
        camList.bgColor.alpha = 0;
        FlxG.cameras.add(camList, false);

        rowsGroup = new FlxSpriteGroup(0, 0); // posición real relativa a camList, que ya está ubicada en (34, listAreaTop)
        rowsGroup.cameras = [camList];
        add(rowsGroup);

        var detailX = 34 + listW + 20;
        txtDetail = new FlxText(detailX, panelTop + 10, panelW - listW - 60, "", 15);
        txtDetail.setFormat(font, 15, EditorTheme.COL_TEXT, FlxTextAlign.LEFT);
        txtDetail.cameras = [camHUD];
        add(txtDetail);

        txtStatus = new FlxText(20, FlxG.height - 96, FlxG.width - 40, "", 17);
        txtStatus.setFormat(font, 17, EditorTheme.COL_OK, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        txtStatus.cameras = [camHUD];
        add(txtStatus);

        var hintBg = new FlxSprite(0, FlxG.height - 70).makeGraphic(FlxG.width, 70, FlxColor.fromRGB(15, 12, 22, 235));
        hintBg.cameras = [camHUD];
        add(hintBg);

        txtHint = new FlxText(20, FlxG.height - 64, FlxG.width - 40, "", 15);
        txtHint.setFormat(font, 15, EditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
        txtHint.cameras = [camHUD];
        add(txtHint);
        txtHint.text = HINT_MODS;

        // CRÍTICO: botón redondo real de acceso a la tienda de mods —
        // pedido explícito. Mismo patrón visual ya confirmado y
        // aprobado del ícono de "Acerca de" en TitleState (círculo
        // real dibujado con FlxSpriteUtil, texto de ayuda debajo) —
        // esquina inferior derecha, fuera del panel principal para no
        // competir visualmente con la lista de mods.
        var storeIconSize = 56;
        storeIconBg = new FlxSprite(FlxG.width - 74, FlxG.height - 158);
        storeIconBg.makeGraphic(storeIconSize, storeIconSize, FlxColor.TRANSPARENT, true);
        FlxSpriteUtil.drawCircle(storeIconBg, storeIconSize / 2, storeIconSize / 2, storeIconSize / 2, FlxColor.fromRGB(60, 30, 90, 230));
        storeIconBg.cameras = [camHUD];
        add(storeIconBg);

        var storeIcon = new FlxText(FlxG.width - 74, FlxG.height - 154, storeIconSize, "🛒", 28);
        storeIcon.setFormat(font, 28, EditorTheme.COL_TEXT, FlxTextAlign.CENTER);
        storeIcon.cameras = [camHUD];
        add(storeIcon);

        var storeHint = new FlxText(FlxG.width - 220, FlxG.height - 98, 200, "T: Tienda de Mods", 14);
        storeHint.setFormat(font, 14, EditorTheme.COL_ACCENT, FlxTextAlign.RIGHT);
        storeHint.cameras = [camHUD];
        add(storeHint);
    }

    function refreshAll():Void
    {
        rowsGroup.clear();

        if (mods.length == 0)
        {
            var empty = new FlxText(0, 0, listAreaW, "Ninguno.\n\nPoné una carpeta de mod válida\nen la carpeta mods/ del juego\n(con pack.json, o subcarpetas\ncomo songs/, characters/, etc.)", 18);
            empty.setFormat(Paths.font("vcr.ttf"), 18, EditorTheme.COL_TEXT_DIM, FlxTextAlign.LEFT);
            rowsGroup.add(empty);
            txtDetail.text = "";
            return;
        }

        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";
        // CRÍTICO: bug real confirmado por captura del usuario — nombres
        // largos reales (ej. "Smoke 'Em Out Struggle (Relit)") hacen
        // wrap a 2 líneas dentro del ancho fijo del nombre, pero la
        // altura de fila seguía siendo un valor FIJO (rowH), sin
        // importar cuántas líneas reales ocupara el texto — causando
        // superposición con la fila siguiente. Ahora la posición Y real
        // de cada fila se ACUMULA dinámicamente según la altura real
        // que cada FlxText terminó ocupando tras su propio wrap interno,
        // en vez de un espaciado uniforme que asume una sola línea
        // siempre.
        var iconSize = 44;
        var minRowH = 58.0; // altura mínima real para filas de una sola línea
        var rowGap = 10.0;  // separación real extra entre filas, para que nunca queden pegadas
        var curY = 0.0;
        rowYPositions = [];
        rowHeights = [];
        rowHighlights = [];
        rowNames = [];
        rowChecks = [];
        rowMarkers = [];

        for (i in 0...mods.length)
        {
            var name = mods[i];
            var enabled = Mods.isModEnabled(name);
            var data:ModData = Mods.getModData(name);
            var isSel = i == curMod;

            var stateColor = enabled ? EditorTheme.COL_OK : 0xFFFF5555; // verde real activado / rojo real desactivado, pedido explícito del usuario

            var rawTitle = data.title;
            var isPlaceholderName = rawTitle != null && rawTitle.toLowerCase() == "name";
            var displayName = (rawTitle != null && rawTitle.length > 0 && !isPlaceholderName) ? rawTitle : name;

            var nameX = iconSize + 74;
            var nameW = listAreaW - nameX - 40;
            var nameText = new FlxText(nameX, 0, nameW, displayName, 26);
            nameText.setFormat(font, 26, isSel ? EditorTheme.COL_ACCENT : FlxColor.WHITE, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, stateColor);
            nameText.alpha = isSel ? 1 : 0.55;

            var rowH = Math.max(minRowH, nameText.height + 14);
            var y = curY;

            nameText.y = y + (rowH - nameText.height) / 2; // centrado vertical real dentro de la fila, sin importar cuántas líneas ocupe

            // Highlight real de selección — se agrega ANTES del texto
            // para quedar visualmente DETRÁS. Mismo estilo de color real
            // que TitleState (violeta cálido) en vez del acento genérico
            // anterior.
            var hl = new FlxSprite(0, y).makeGraphic(Std.int(listAreaW), Std.int(rowH - 6), FlxColor.fromRGB(80, 20, 130));
            hl.alpha = isSel ? 0.35 : 0;
            rowsGroup.add(hl);
            rowHighlights.push(hl);

            rowsGroup.add(nameText);
            rowNames.push(nameText);

            var iconPath = Mods.getModIconPath(name);
            var iconSpr = new FlxSprite(4, y + (rowH - iconSize) / 2);
            if (iconPath != null)
            {
                try
                {
                    #if sys
                    var bitmap = openfl.display.BitmapData.fromFile(iconPath);
                    if (bitmap != null && bitmap.width > 1)
                    {
                        var g = flixel.graphics.FlxGraphic.fromBitmapData(bitmap, false, iconPath);
                        iconSpr.loadGraphic(g);
                        iconSpr.setGraphicSize(iconSize, iconSize);
                        iconSpr.updateHitbox();
                    }
                    else iconSpr.makeGraphic(iconSize, iconSize, EditorTheme.COL_PANEL_EDGE);
                    #else
                    iconSpr.makeGraphic(iconSize, iconSize, EditorTheme.COL_PANEL_EDGE);
                    #end
                }
                catch (e:Dynamic) { iconSpr.makeGraphic(iconSize, iconSize, EditorTheme.COL_PANEL_EDGE); }
            }
            else
            {
                iconSpr.makeGraphic(iconSize, iconSize, EditorTheme.COL_PANEL_EDGE);
            }
            rowsGroup.add(iconSpr);

            var checkText = new FlxText(iconSize + 20, y + (rowH - 30) / 2, 44, enabled ? "[X]" : "[ ]", 26);
            checkText.setFormat(font, 26, stateColor, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
            checkText.alpha = isSel ? 1 : 0.55;
            rowsGroup.add(checkText);
            rowChecks.push(checkText);

            // Marcador real deslizante — pedido explícito del usuario
            // ("aplica el scroll de title", confirmado como el sistema
            // de animación de selección). Mismo patrón real que
            // TitleState: una barra vertical fina que entra deslizando
            // desde la izquierda con expoOut al seleccionar esta fila.
            var marker = new FlxSprite(isSel ? 0 : -6, y + 4).makeGraphic(5, Std.int(rowH - 14), FlxColor.fromRGB(255, 200, 255));
            marker.alpha = isSel ? 1 : 0;
            rowsGroup.add(marker);
            rowMarkers.push(marker);

            if (data.compatWarning != null)
            {
                var warnIcon = new FlxText(listAreaW - 34, y + (rowH - 34) / 2, 34, "⚠", 24);
                warnIcon.setFormat(font, 24, EditorTheme.COL_WARN, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
                rowsGroup.add(warnIcon);
            }

            rowYPositions.push(y);
            rowHeights.push(rowH);
            curY += rowH + rowGap;
        }

        applyListScroll();
        updateDetailPanel();
    }

    /**
     * Actualiza el panel real de detalle (derecha) para el mod
     * actualmente seleccionado — extraído de refreshAll() para poder
     * llamarlo independientemente al navegar con teclado, sin
     * reconstruir toda la lista de la izquierda cada vez.
     */
    function updateDetailPanel():Void
    {
        if (mods.length == 0) return;
        var curName = mods[curMod];
        var data:ModData = Mods.getModData(curName);
        var enabled = Mods.isModEnabled(curName);

        var detailRawTitle = data.title;
        var detailIsPlaceholder = detailRawTitle != null && detailRawTitle.toLowerCase() == "name";
        var detailDisplayName = (detailRawTitle != null && detailRawTitle.length > 0 && !detailIsPlaceholder) ? detailRawTitle : curName;

        var lines2 = [
            '── $detailDisplayName ──',
            "",
            'Carpeta: $curName',
            'Estado: ${enabled ? "✓ HABILITADO" : "✗ DESHABILITADO"}   [ESPACIO/ENTER]',
            ""
        ];
        if (data.author != null) lines2.push('Autor: ${data.author}');
        if (data.version != null) lines2.push('Versión: ${data.version}');
        if (data.description != null)
        {
            lines2.push("");
            lines2.push("Descripción:");
            lines2.push(data.description);
        }
        if (data.chimeraEngineVersion != null)
        {
            lines2.push("");
            lines2.push('Hecho para Chimera Engine: ${data.chimeraEngineVersion}');
        }
        if (data.restart == true)
        {
            lines2.push("");
            lines2.push("⚠ Este mod requiere reiniciar el juego");
            lines2.push("  después de activarlo/desactivarlo.");
        }
        if (data.compatWarning != null)
        {
            lines2.push("");
            lines2.push("⚠ Aviso de compatibilidad real:");
            lines2.push(data.compatWarning);
        }

        if (data.heavyWarning != null)
        {
            lines2.push("");
            lines2.push("MOD PESADO (puede dar tirones o carga lenta):");
            lines2.push(data.heavyWarning);
        }

        // Ronda 93: resumen de canciones del mod
        var list = songsByMod.get(curName);
        lines2.push("");
        if (!enabled) lines2.push("Canciones: (habilitá el mod para verlas)");
        else if (list == null || list.length == 0) lines2.push("Canciones: ninguna en Freeplay");
        else
        {
            var preview = [for (i in 0...Std.int(Math.min(6, list.length))) list[i]].join(", ");
            lines2.push('Canciones (${list.length}): $preview${list.length > 6 ? ", ..." : ""}');
            lines2.push("DERECHA / D: ver todas   F: buscar en todos los mods");
        }

        txtDetail.text = lines2.join("\n");
        // CRÍTICO: color real distinto (rojo de alerta) cuando hay
        // archivos peligrosos confirmados — más urgente visualmente
        // que una advertencia de compatibilidad normal (amarillo),
        // reflejando que la seguridad es un requisito no negociable.
        txtDetail.color = (data.hasDangerousFiles == true) ? FlxColor.fromRGB(255, 90, 90)
            : (data.compatWarning != null || data.heavyWarning != null) ? EditorTheme.COL_WARN : EditorTheme.COL_TEXT;
    }

    /**
     * Anima la transición real de selección entre 2 filas ya existentes
     * — mismo patrón real que TitleState.changeSelection(): bump de
     * escala con backOut, fade de alpha/color entre seleccionado y no
     * seleccionado, y marcador deslizante con expoOut. No reconstruye
     * la lista (a diferencia de refreshAll), así que cualquier tween en
     * curso de otra fila no se corta de golpe.
     */
    function animateSelectionChange():Void
    {
        for (i in 0...rowNames.length)
        {
            var isSel = i == curMod;
            var nameText = rowNames[i];
            var checkText = rowChecks[i];
            var hl = rowHighlights[i];
            var marker = rowMarkers[i];

            FlxTween.cancelTweensOf(nameText);
            FlxTween.cancelTweensOf(nameText.scale);
            FlxTween.cancelTweensOf(checkText);
            FlxTween.cancelTweensOf(hl);
            FlxTween.cancelTweensOf(marker);

            if (isSel)
            {
                nameText.color = EditorTheme.COL_ACCENT;
                FlxTween.tween(nameText, {alpha: 1}, 0.12);
                nameText.scale.set(1.0, 1.0);
                FlxTween.tween(nameText.scale, {x: 1.05, y: 1.05}, 0.12, {ease: FlxEase.backOut,
                    onComplete: function(_) { FlxTween.tween(nameText.scale, {x: 1.0, y: 1.0}, 0.1); }});
                FlxTween.tween(checkText, {alpha: 1}, 0.12);
                FlxTween.tween(hl, {alpha: 0.35}, 0.12, {ease: FlxEase.quadOut});
                marker.x = rowsGroup.x - 6; // arranca fuera real, a la izquierda
                FlxTween.tween(marker, {x: 0, alpha: 1}, 0.15, {ease: FlxEase.expoOut});
            }
            else
            {
                nameText.color = FlxColor.WHITE;
                FlxTween.tween(nameText, {alpha: 0.55}, 0.12);
                nameText.scale.set(1.0, 1.0);
                FlxTween.tween(checkText, {alpha: 0.55}, 0.12);
                FlxTween.tween(hl, {alpha: 0}, 0.12, {ease: FlxEase.quadOut});
                FlxTween.tween(marker, {alpha: 0}, 0.1);
            }
        }
        applyListScroll();
    }

    /**
     * Sistema real de scroll — pedido explícito del usuario: con muchos
     * mods instalados, la lista completa puede exceder la altura real
     * visible del panel. Se calcula un offset real de desplazamiento
     * (aplicado a rowsGroup.y) que mantiene siempre visible la fila del
     * mod actualmente seleccionado (curMod real), y se oculta
     * (visible=false) cualquier sprite real que, tras aplicar ese
     * offset, quede fuera del rectángulo visible del panel — evita que
     * las filas ocultas "se filtren" por debajo/encima del panel real,
     * ya que Flixel no recorta el contenido de un FlxSpriteGroup por
     * defecto (no hay clipping real nativo simple para grupos).
     */
    function applyListScroll():Void
    {
        if (rowYPositions.length == 0 || curMod >= rowYPositions.length || camList == null) return;

        var selY = rowYPositions[curMod];
        var selH = rowHeights[curMod];
        var totalContentH = rowYPositions[rowYPositions.length - 1] + rowHeights[rowHeights.length - 1];

        var scrollOffset = 0.0;
        if (totalContentH > listAreaH)
        {
            // Mantener la fila real seleccionada dentro del área visible
            // real — si quedó por debajo, subir el contenido; si quedó
            // por encima (al navegar hacia arriba), bajarlo.
            if (selY + selH - scrollOffset > listAreaH)
                scrollOffset = selY + selH - listAreaH;
            if (selY - scrollOffset < 0)
                scrollOffset = selY;

            // No permitir scroll real más allá del contenido — evita un
            // hueco vacío real al final de la lista si el usuario llega
            // al último mod.
            var maxScroll = Math.max(0, totalContentH - listAreaH);
            if (scrollOffset > maxScroll) scrollOffset = maxScroll;
        }

        // CRÍTICO: bug real confirmado y corregido — antes se ocultaban
        // sprites individuales manualmente comparando posiciones (cálculo
        // propenso a error real: algunas filas quedaban permanentemente
        // invisibles tras hacer scroll y nunca volvían a aparecer). Ahora
        // se usa el scroll NATIVO real de camList (camList.scroll.y) —
        // Flixel recorta automáticamente el contenido fuera del viewport
        // real de la cámara mediante su _scrollRect interno, sin ningún
        // cálculo manual de visibilidad que pueda fallar.
        camList.scroll.y = scrollOffset;
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        if (statusTimer > 0)
        {
            statusTimer -= elapsed;
            if (statusTimer <= 0) txtStatus.text = "";
        }

        // Ronda 93: modos de canciones / búsqueda (antes que el resto de las teclas: en búsqueda se escribe)
        if (songMode != 0)
        {
            updateSongMode();
            return;
        }

        if (FlxG.keys.justPressed.ESCAPE)
        {
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                FlxG.switchState(() -> new chimera.states.TitleState());
            });
            return;
        }

        if (FlxG.keys.justPressed.F)
        {
            enterSongMode(2);
            return;
        }

        // CRÍTICO: acceso real a la tienda de mods — pedido explícito,
        // tecla dedicada (T) y click de mouse sobre el botón redondo.
        var storeClicked = FlxG.mouse.justPressed && storeIconBg != null && FlxG.mouse.overlaps(storeIconBg, camHUD);
        if (FlxG.keys.justPressed.T || storeClicked)
        {
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                FlxG.switchState(() -> new chimera.states.ModStoreState());
            });
            return;
        }

        if (FlxG.keys.justPressed.TAB)
        {
            var panel = buildQuickPanel();
            panel.setOpener(this);
            openSubState(panel);
            return;
        }

        if (mods.length == 0) return;

        if (FlxG.keys.justPressed.UP || FlxG.keys.justPressed.W)
            curMod = (curMod - 1 + mods.length) % mods.length;
        if (FlxG.keys.justPressed.DOWN || FlxG.keys.justPressed.S)
            curMod = (curMod + 1) % mods.length;
        if (FlxG.keys.justPressed.UP || FlxG.keys.justPressed.DOWN || FlxG.keys.justPressed.W || FlxG.keys.justPressed.S)
        {
            animateSelectionChange();
            updateDetailPanel();
        }

        if ((FlxG.keys.justPressed.RIGHT || FlxG.keys.justPressed.D) && mods.length > 0)
        {
            var l = songsByMod.get(mods[curMod]);
            if (l != null && l.length > 0) enterSongMode(1);
            else showStatus("Este mod no tiene canciones en Freeplay (o está deshabilitado).", true);
            return;
        }

        if (FlxG.keys.justPressed.SPACE || FlxG.keys.justPressed.ENTER)
            toggleCurrentMod();

        if (FlxG.keys.justPressed.R)
        {
            buildSongIndex();
            mods = Mods.getAllInstalledMods();
            if (curMod >= mods.length) curMod = 0;
            refreshAll();
            showStatus("Lista de mods recargada.", false);
        }
    }

    // ─────────────── Ronda 93: canciones por mod y búsqueda ───────────────

    function buildSongIndex():Void
    {
        songsByMod = new Map();
        try
        {
            Mods.getModsList(true);
            WeekData.reloadWeeks();
            for (week in WeekData.weeksList)
            {
                if (week == null || week.hideFreeplay == true || week.songs == null) continue;
                var mod = (week.modDirectory != null) ? week.modDirectory : "";
                if (mod.length == 0) continue;
                var list = songsByMod.get(mod);
                if (list == null) { list = []; songsByMod.set(mod, list); }
                for (sa in week.songs)
                {
                    if (sa == null || sa.length == 0) continue;
                    var n = Std.string(sa[0]);
                    var dup = false;
                    for (x in list) if (x.toLowerCase() == n.toLowerCase()) { dup = true; break; }
                    if (!dup) list.push(n);
                }
            }
        }
        catch (e:Dynamic) { trace('[ModsMenuState] Error armando la lista de canciones: $e'); }
    }

    function enterSongMode(mode:Int):Void
    {
        songMode = mode;
        songSel = 0;
        if (mode == 2) { searchQuery = ""; runSearch(); }
        txtHint.text = (mode == 1)
            ? "ARRIBA/ABAJO: elegir canción   ENTER: abrir en Freeplay   F: buscar en todos los mods   IZQUIERDA / ESC: volver"
            : "Escribí para buscar (letras, números, espacio, guion)   BORRAR: borrar   ARRIBA/ABAJO: elegir   ENTER: abrir en Freeplay   ESC: volver";
        renderSongPanel();
    }

    function exitSongMode():Void
    {
        songMode = 0;
        txtHint.text = HINT_MODS;
        updateDetailPanel();
    }

    function runSearch():Void
    {
        searchResults = [];
        var q = normalizeSong(searchQuery);
        var modNames = [for (m in songsByMod.keys()) m];
        modNames.sort(function(a, b) return Reflect.compare(a.toLowerCase(), b.toLowerCase()));
        for (m in modNames)
            for (s in songsByMod.get(m))
                if (q.length == 0 || normalizeSong(s).indexOf(q) != -1 || normalizeSong(m).indexOf(q) != -1)
                    searchResults.push({song: s, mod: m});
        if (songSel >= searchResults.length) songSel = 0;
    }

    static function normalizeSong(s:String):String
    {
        var r = s.toLowerCase();
        for (c in ["-", "_", "."]) r = StringTools.replace(r, c, " ");
        return StringTools.trim(r);
    }

    function currentSongEntries():Array<{song:String, mod:String}>
    {
        if (songMode == 2) return searchResults;
        var mod = mods[curMod];
        var l = songsByMod.get(mod);
        return (l == null) ? [] : [for (s in l) {song: s, mod: mod}];
    }

    function renderSongPanel():Void
    {
        var entries = currentSongEntries();
        var lines:Array<String> = [];
        if (songMode == 2)
        {
            lines.push('── BUSCAR CANCIÓN ──');
            lines.push('> ' + searchQuery + "_");
            lines.push('${entries.length} resultado(s)');
        }
        else
        {
            lines.push('── Canciones de ${mods[curMod]} (${entries.length}) ──');
            lines.push("");
        }
        lines.push("");
        var start = Std.int(Math.max(0, Math.min(songSel - Std.int(SONG_WINDOW / 2), entries.length - SONG_WINDOW)));
        var end = Std.int(Math.min(entries.length, start + SONG_WINDOW));
        if (start > 0) lines.push("   ...");
        for (i in start...end)
        {
            var e = entries[i];
            var label = (songMode == 2) ? '${e.song}   [${e.mod}]' : e.song;
            lines.push((i == songSel ? "> " : "   ") + label);
        }
        if (end < entries.length) lines.push("   ...");
        txtDetail.text = lines.join("\n");
        txtDetail.color = EditorTheme.COL_TEXT;
    }

    function updateSongMode():Void
    {
        var entries = currentSongEntries();
        var changed = false;

        if (FlxG.keys.justPressed.ESCAPE || (songMode == 1 && (FlxG.keys.justPressed.LEFT || FlxG.keys.justPressed.A)))
        {
            exitSongMode();
            return;
        }
        if (songMode == 1 && FlxG.keys.justPressed.F)
        {
            enterSongMode(2);
            return;
        }

        var up = FlxG.keys.justPressed.UP || (songMode == 1 && FlxG.keys.justPressed.W);
        var down = FlxG.keys.justPressed.DOWN || (songMode == 1 && FlxG.keys.justPressed.S);
        if (entries.length > 0 && (up || down))
        {
            songSel = (songSel + (up ? -1 : 1) + entries.length) % entries.length;
            changed = true;
        }

        if (songMode == 2)
        {
            var k:Int = FlxG.keys.firstJustPressed();
            var ch:String = null;
            if (k >= 65 && k <= 90) ch = String.fromCharCode(k + 32);
            else if (k >= 48 && k <= 57) ch = String.fromCharCode(k);
            else if (k >= 96 && k <= 105) ch = String.fromCharCode(k - 48);
            else if (k == 32) ch = " ";
            else if (k == 189 || k == 109) ch = "-";
            if (ch != null && searchQuery.length < 40) { searchQuery += ch; songSel = 0; runSearch(); changed = true; }
            else if (FlxG.keys.justPressed.BACKSPACE && searchQuery.length > 0)
            {
                searchQuery = searchQuery.substr(0, searchQuery.length - 1);
                songSel = 0;
                runSearch();
                changed = true;
            }
            entries = currentSongEntries();
        }

        if (FlxG.keys.justPressed.ENTER && entries.length > 0 && songSel < entries.length)
        {
            var e = entries[songSel];
            FreeplayState.focusSong = e.song;
            FreeplayState.focusMod = e.mod;
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                FlxG.switchState(() -> new FreeplayState());
            });
            return;
        }

        if (changed) renderSongPanel();
    }

    function toggleCurrentMod():Void
    {
        var name = mods[curMod];
        var newState = !Mods.isModEnabled(name);
        var success = Mods.setModEnabled(name, newState);
        buildSongIndex();
        refreshAll();
        if (!success)
        {
            // CRÍTICO: bloqueo real de seguridad confirmado — la
            // activación fue rechazada por contener archivos
            // peligrosos confirmados. Feedback real claro al usuario,
            // sin ambigüedad sobre por qué el mod sigue deshabilitado.
            showStatus('⚠ "$name" NO se pudo activar — contiene archivo(s) potencialmente peligroso(s). Revisá el detalle.', true);
            return;
        }
        showStatus(newState ? '✓ "$name" habilitado.' : '✗ "$name" deshabilitado.', false);
    }

    function buildQuickPanel():EditorQuickPanel
    {
        var panel = new EditorQuickPanel("Gestor de Mods");

        if (mods.length > 0)
        {
            panel.addSeparator("MOD SELECCIONADO: " + mods[curMod]);
            var enabled = Mods.isModEnabled(mods[curMod]);
            panel.addButton(enabled ? "Deshabilitar este mod" : "Habilitar este mod", enabled ? EditorTheme.COL_WARN : EditorTheme.COL_OK, function() {
                toggleCurrentMod();
            });
        }

        panel.addSeparator("TODOS LOS MODS");
        for (i in 0...mods.length)
        {
            var name = mods[i];
            var enabled = Mods.isModEnabled(name);
            panel.addButton((enabled ? "✓ " : "✗ ") + name, enabled ? EditorTheme.COL_OK : EditorTheme.COL_TEXT_DIM, function() {
                curMod = i;
                toggleCurrentMod();
            });
        }

        panel.addSeparator("ARCHIVO");
        panel.addButton("Recargar lista de mods", EditorTheme.COL_ACCENT, function() {
            mods = Mods.getAllInstalledMods();
            if (curMod >= mods.length) curMod = 0;
            refreshAll();
        });
        panel.addButton("🚪 Volver al menú", EditorTheme.COL_WARN, function() {
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                FlxG.switchState(() -> new chimera.states.TitleState());
            });
        });

        return panel;
    }

    /**
     * Fondo real de este menú (assets/images/MenuMS.png) — distinto del
     * fondo genérico de editores (EFmg), ya que este es un menú real de
     * juego, no una herramienta de edición. Mismo mecanismo de fallback
     * seguro: si el archivo no existe, cae a un color sólido en vez de
     * quedar sin fondo.
     */
    function buildMenuBackground():FlxSprite
    {
        var bg = new FlxSprite(0, 0);
        var graphic = Paths.image("MenuMS");
        var isRealImage = graphic != null && graphic.bitmap != null &&
            !(graphic.bitmap.width == 100 && graphic.bitmap.height == 100);

        if (graphic != null && isRealImage)
        {
            bg.loadGraphic(graphic);
            bg.scale.set(FlxG.width / bg.width, FlxG.height / bg.height);
            bg.updateHitbox();
            bg.antialiasing = true;
        }
        else
        {
            bg.makeGraphic(FlxG.width, FlxG.height, EditorTheme.COL_BG);
        }
        return bg;
    }

    /**
     * Partículas ambientales tipo "embers"/chispas — pedido explícito
     * del usuario ("efectos de particulas que suben y se mueven de
     * forma aleatoria, asi como las particulas de fuego"). Emisor real
     * ancho (a lo largo de toda la pantalla, no un punto único), para
     * que las chispas nazcan distribuidas por abajo y suban de a poco.
     * Movimiento real: Y siempre negativo (suben), X con rango amplio
     * real (izquierda/derecha errático, no una dirección fija), alpha
     * decreciente real (se desvanecen antes de morir en vez de
     * desaparecer de golpe), y un color cálido real (tono violeta/rosa
     * cálido, coherente con la paleta real del menú, en vez de naranja
     * de fuego literal que desentonaría).
     */
    function buildEmberParticles():FlxTypedEmitter<FlxParticle>
    {
        var emitter = new FlxTypedEmitter<FlxParticle>(0, FlxG.height + 20);
        emitter.width = FlxG.width;

        for (i in 0...40)
        {
            var p = new FlxParticle();
            var size = 2 + Std.int(FlxG.random.float(0, 3));
            p.makeGraphic(size, size, FlxColor.WHITE);
            emitter.add(p);
        }

        // Movimiento real: siempre hacia arriba (Y negativo), con
        // movimiento lateral real amplio y aleatorio en X — el rango
        // real da el "zigzag" que se pide, sin que ninguna partícula
        // individual siga una línea recta perfecta. FlxPointRangeBounds
        // real necesita 8 parámetros: (startMinX, startMinY, startMaxX,
        // startMaxY, endMinX, endMinY, endMaxX, endMaxY).
        emitter.velocity.set(-25, -70, 25, -25, -25, -90, 25, -40);
        // Aceleración real leve en X — refuerza el movimiento lateral
        // errático real a lo largo de la vida de la partícula.
        emitter.acceleration.set(-15, 0, 15, 0, -15, 0, 15, 0);
        emitter.alpha.set(0.8, 0.9, 0, 0); // aparecen ya visibles, se desvanecen real y gradualmente hasta 0
        emitter.scale.set(0.6, 0.6, 1.4, 1.4, 0.6, 0.6, 1.4, 1.4); // tamaño real variable, sutil crecimiento durante la vida
        emitter.lifespan.set(3.5, 6.5);
        emitter.color.set(FlxColor.fromRGB(200, 140, 255), FlxColor.fromRGB(255, 180, 220));

        emitter.start(false, 0.18, 0); // real: emisión continua (Explode=false), una partícula real cada ~0.18s
        return emitter;
    }

    function showStatus(msg:String, isError:Bool):Void
    {
        txtStatus.text = msg;
        txtStatus.color = isError ? EditorTheme.COL_WARN : EditorTheme.COL_OK;
        statusTimer = 4.0;
    }
}
