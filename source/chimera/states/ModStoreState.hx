package chimera.states;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSprite;
import flixel.FlxCamera;
import flixel.graphics.FlxGraphic;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import flixel.effects.particles.FlxEmitter;
import flixel.effects.particles.FlxParticle;
import chimera.backend.Paths;
import chimera.backend.AudioManager;
import flixel.util.FlxGradient;
import chimera.backend.GameBananaClient;
import chimera.backend.GameBananaClient.GameBananaModEntry;
import chimera.backend.GameBananaClient.GameBananaModDetails;
import chimera.backend.GameBananaClient.GameBananaFile;
import chimera.states.editors.EditorTheme;
import chimera.ui.CustomFadeTransition;
import chimera.ui.PsychUIInputText;
import lime.system.System;
using StringTools;

/**
 * Tienda de mods (GameBanana). Ronda 53: lista con miniaturas y scroll,
 * panel de detalles (imagen, autor, categoría, descripción, archivos),
 * descarga + instalación automática de .zip (validada en GameBananaClient),
 * búsqueda local, paginación y apertura por URL.
 */
class ModStoreState extends FlxState
{
    static inline var ROW_H:Int = 66;
    static inline var THUMB_W:Int = 100;
    static inline var THUMB_H:Int = 56;
    static inline var MAX_THUMB_LOADS:Int = 4;
    static inline var MAX_FILE_BUTTONS:Int = 4;

    var camHUD:FlxCamera;
    var font:String;

    // Datos
    var allEntries:Array<GameBananaModEntry> = [];
    var shownEntries:Array<GameBananaModEntry> = [];
    var page:Int = 1;
    var loadingPage:Bool = false;
    var noMorePages:Bool = false;
    var catalogError:String = null;
    var filter:String = "";

    var thumbs:Map<Int, FlxGraphic> = new Map();
    var thumbRequested:Map<Int, Bool> = new Map();
    var thumbQueue:Array<GameBananaModEntry> = [];
    var activeThumbLoads:Int = 0;
    var previewGraphics:Map<Int, FlxGraphic> = new Map();
    var details:Map<Int, GameBananaModDetails> = new Map();
    var detailsRequested:Map<Int, Bool> = new Map();
    var ownedGraphics:Array<FlxGraphic> = [];

    // Lista
    var listX:Int = 20;
    var listY:Int = 118;
    var listW:Int = 560;
    var listH:Int = 0;
    var visibleRows:Int = 0;
    var scroll:Int = 0;
    var selected:Int = 0;
    var rows:Array<StoreRow> = [];
    var listInfo:FlxText;
    var scrollTrack:FlxSprite;
    var scrollThumb:FlxSprite;

    // Detalles
    var detX:Int = 600;
    var detW:Int = 660;
    var detImage:FlxSprite;
    var detImageNote:FlxText;
    var detName:FlxText;
    var detMeta:FlxText;
    var detDesc:FlxText;
    var detStatus:FlxText;
    var fileButtons:Array<StoreButton> = [];
    var openPageButton:StoreButton;
    var shownDetailsId:Int = -1;
    var selectTimer:Float = 0;

    // Entrada
    var urlInput:PsychUIInputText;
    var searchInput:PsychUIInputText;
    var urlButton:StoreButton;
    var buttons:Array<StoreButton> = [];

    // Descarga
    var busy:Bool = false;
    var busyFile:GameBananaFile = null;
    var lastTyping:Bool = false;

    // Ronda 116: estética animada + música propia
    var introTime:Float = 0;
    var animTime:Float = 0;
    var bgSprite:FlxSprite;
    var headerSweep:FlxSprite;
    var thumbTargetY:Float = 0;
    var detFade:Float = 1;
    var shopMusic:Bool = false;
    var leaving:Bool = false;

    override public function create():Void
    {
        super.create();
        FlxG.autoPause = false;
        FlxG.mouse.visible = true;
        font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        camHUD = new FlxCamera();
        camHUD.bgColor.alpha = 0;
        FlxG.cameras.add(camHUD, false);

        bgSprite = buildBackground();
        add(bgSprite);
        var shade = FlxGradient.createGradientFlxSprite(FlxG.width, FlxG.height, [FlxColor.fromRGB(14, 10, 24, 40), FlxColor.fromRGB(10, 8, 18, 215)]);
        add(shade);
        add(buildEmberParticles());
        buildUI();
        requestPage(1);
        playShopMusic();
    }

    // ------------------------------------------------------------------
    //  Construcción
    // ------------------------------------------------------------------
    function buildBackground():FlxSprite
    {
        var bg = new FlxSprite(0, 0);
        var graphic = Paths.image("MenuMS");
        var isRealImage = graphic != null && graphic.bitmap != null &&
            !(graphic.bitmap.width == 100 && graphic.bitmap.height == 100);
        if (isRealImage)
        {
            bg.loadGraphic(graphic);
            bg.scale.set(FlxG.width / bg.width, FlxG.height / bg.height);
            bg.updateHitbox();
            bg.antialiasing = true;
        }
        else bg.makeGraphic(FlxG.width, FlxG.height, FlxColor.fromRGB(20, 15, 30));
        bg.alpha = 0.35;
        bg.scale.x *= 1.06;
        bg.scale.y *= 1.06;
        bg.screenCenter();
        return bg;
    }

    function buildEmberParticles():FlxTypedEmitter<FlxParticle>
    {
        var emitter = new FlxTypedEmitter<FlxParticle>(0, FlxG.height + 20);
        emitter.width = FlxG.width;
        for (i in 0...25)
        {
            var p = new FlxParticle();
            var size = 2 + Std.int(FlxG.random.float(0, 3));
            p.makeGraphic(size, size, FlxColor.WHITE);
            emitter.add(p);
        }
        emitter.velocity.set(-20, -60, 20, -20, -20, -80, 20, -35);
        emitter.alpha.set(0.6, 0.7, 0, 0);
        emitter.lifespan.set(3, 6);
        emitter.color.set(FlxColor.fromRGB(180, 130, 255), FlxColor.fromRGB(255, 170, 210));
        emitter.start(false, 0.25, 0);
        return emitter;
    }

    function hud<T:flixel.FlxBasic>(obj:T):T
    {
        obj.cameras = [camHUD];
        add(obj);
        return obj;
    }

    function txt(x:Float, y:Float, w:Float, s:String, size:Int, color:FlxColor, ?align:FlxTextAlign):FlxText
    {
        var t = new FlxText(x, y, w, s, size);
        t.setFormat(font, size, color, align != null ? align : FlxTextAlign.LEFT);
        return hud(t);
    }

    function buildUI():Void
    {
        hud(FlxGradient.createGradientFlxSprite(FlxG.width, 56, [FlxColor.fromRGB(52, 28, 84, 240), FlxColor.fromRGB(20, 16, 30, 240)]));
        hud(new FlxSprite(0, 56).makeGraphic(FlxG.width, 3, EditorTheme.COL_PANEL_EDGE));
        headerSweep = hud(new FlxSprite(-220, 56).makeGraphic(220, 3, FlxColor.WHITE));
        headerSweep.blend = openfl.display.BlendMode.ADD;
        headerSweep.alpha = 0.55;
        var title = txt(20, 12, 500, "TIENDA DE MODS", 28, EditorTheme.COL_TEXT);
        title.setBorderStyle(FlxTextBorderStyle.OUTLINE, FlxColor.fromRGB(70, 20, 110), 2);
        txt(0, 20, FlxG.width - 24, "GameBanana - Friday Night Funkin'", 14, EditorTheme.COL_TEXT_DIM, FlxTextAlign.RIGHT);

        // Barra de entrada
        txt(20, 70, 60, "URL:", 15, EditorTheme.COL_ACCENT);
        urlInput = new PsychUIInputText(70, 68, 430, "", 14);
        urlInput.onPressEnter = function(e) { PsychUIInputText.focusOn = null; openFromUrl(); };
        hud(urlInput);
        urlButton = makeButton(510, 66, 100, 24, "Abrir", EditorTheme.COL_ACCENT, openFromUrl);

        txt(640, 70, 80, "Buscar:", 15, EditorTheme.COL_ACCENT);
        searchInput = new PsychUIInputText(725, 68, 330, "", 14);
        searchInput.onChange = function(old:String, cur:String) { filter = cur != null ? cur.toLowerCase().trim() : ""; applyFilter(); };
        hud(searchInput);
        makeButton(1070, 66, 190, 24, "Recargar (F5)", FlxColor.fromRGB(120, 120, 140), reloadCatalog);

        // Lista
        listH = FlxG.height - listY - 56;
        visibleRows = Std.int(listH / ROW_H);
        listH = visibleRows * ROW_H;
        hud(new FlxSprite(listX + 5, listY - 14).makeGraphic(listW + 14, listH + 24, FlxColor.fromRGB(0, 0, 0, 90)));
        hud(new FlxSprite(listX, listY - 20).makeGraphic(listW + 14, listH + 24, EditorTheme.COL_PANEL));
        hud(new FlxSprite(listX, listY - 20).makeGraphic(listW + 14, 3, EditorTheme.COL_PANEL_EDGE));
        listInfo = txt(listX + 8, listY - 16, listW - 10, "", 12, EditorTheme.COL_TEXT_DIM);
        for (i in 0...visibleRows) rows.push(new StoreRow(this, listX + 2, listY + i * ROW_H + 2, listW - 4, ROW_H - 4, font, i * 0.035));
        scrollTrack = hud(new FlxSprite(listX + listW + 4, listY).makeGraphic(6, listH, FlxColor.fromRGB(40, 36, 55)));
        scrollThumb = hud(new FlxSprite(listX + listW + 4, listY).makeGraphic(6, 40, EditorTheme.COL_ACCENT));

        // Detalles
        detW = FlxG.width - detX - 20;
        var detH = listH + 24;
        hud(new FlxSprite(detX + 5, listY - 14).makeGraphic(detW, detH, FlxColor.fromRGB(0, 0, 0, 90)));
        hud(new FlxSprite(detX, listY - 20).makeGraphic(detW, detH, EditorTheme.COL_PANEL));
        hud(new FlxSprite(detX, listY - 20).makeGraphic(detW, 3, EditorTheme.COL_PANEL_EDGE));
        detImage = hud(new FlxSprite(detX + 14, listY - 6).makeGraphic(320, 180, FlxColor.fromRGB(30, 28, 42)));
        detImageNote = txt(detX + 14, listY + 76, 320, "", 12, EditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
        detName = txt(detX + 346, listY - 6, detW - 360, "Elegí un mod de la lista", 20, EditorTheme.COL_TEXT);
        detName.setBorderStyle(FlxTextBorderStyle.OUTLINE, FlxColor.BLACK, 1);
        detMeta = txt(detX + 346, listY + 50, detW - 360, "", 13, EditorTheme.COL_TEXT_DIM);
        detDesc = txt(detX + 14, listY + 186, detW - 28, "", 13, EditorTheme.COL_TEXT);
        var btnY = listY + listH - 6 - (MAX_FILE_BUTTONS + 1) * 30;
        for (i in 0...MAX_FILE_BUTTONS)
        {
            var idx = i;
            fileButtons.push(makeButton(detX + 14, btnY + i * 30, detW - 28, 26, "", EditorTheme.COL_OK, function() onFileButton(idx)));
        }
        openPageButton = makeButton(detX + 14, btnY + MAX_FILE_BUTTONS * 30, 300, 26, "Abrir página en el navegador", FlxColor.fromRGB(120, 120, 140), openSelectedPage);
        detStatus = txt(detX + 330, btnY + MAX_FILE_BUTTONS * 30 + 5, detW - 344, "", 12, EditorTheme.COL_WARN);
        setFileButtonsVisible(0);
        openPageButton.setVisible(false);

        // Pie
        hud(new FlxSprite(0, FlxG.height - 30).makeGraphic(FlxG.width, 30, FlxColor.fromRGB(15, 12, 22, 235)));
        txt(10, FlxG.height - 24, FlxG.width - 20,
            "Flechas/Rueda: navegar   Enter: detalles   Ctrl+F: buscar   F5: recargar   ESC: volver   |   Solo se instalan .zip sin ejecutables",
            12, EditorTheme.COL_TEXT_DIM, FlxTextAlign.CENTER);
    }

    function makeButton(x:Float, y:Float, w:Int, h:Int, label:String, color:FlxColor, action:Void->Void):StoreButton
    {
        var b = new StoreButton(this, x, y, w, h, label, color, action, font);
        buttons.push(b);
        return b;
    }

    public function addToHud(obj:flixel.FlxBasic):Void hud(obj);

    // ------------------------------------------------------------------
    //  Datos
    // ------------------------------------------------------------------
    function requestPage(p:Int):Void
    {
        if (loadingPage || noMorePages) return;
        loadingPage = true;
        catalogError = null;
        refreshListInfo();
        GameBananaClient.fetchRecentMods(p, function(res) {
            loadingPage = false;
            if (!res.success) { catalogError = res.errorMessage; refreshListInfo(); return; }
            page = p;
            if (res.mods.length == 0) noMorePages = true;
            var known = [for (e in allEntries) e.id => true];
            for (m in res.mods) if (!known.exists(m.id)) allEntries.push(m);
            applyFilter();
        });
    }

    function reloadCatalog():Void
    {
        if (loadingPage) return;
        allEntries = [];
        noMorePages = false;
        scroll = 0;
        selected = 0;
        requestPage(1);
        applyFilter();
    }

    function applyFilter():Void
    {
        shownEntries = filter.length == 0 ? allEntries.copy() : [for (e in allEntries)
            if (e.name.toLowerCase().indexOf(filter) != -1 || (e.author != null && e.author.toLowerCase().indexOf(filter) != -1)) e];
        if (selected >= shownEntries.length) selected = shownEntries.length - 1;
        if (selected < 0) selected = 0;
        clampScroll();
        refreshRows();
        refreshListInfo();
        selectTimer = 0.15;
    }

    function refreshListInfo():Void
    {
        if (catalogError != null) { listInfo.text = 'Error: $catalogError  (F5 para reintentar)'; listInfo.color = FlxColor.fromRGB(255, 130, 130); return; }
        listInfo.color = EditorTheme.COL_TEXT_DIM;
        var s = '${shownEntries.length} mods' + (filter.length > 0 ? ' (filtro de ${allEntries.length})' : '') + '  -  página $page';
        if (loadingPage) s += '  -  cargando...';
        listInfo.text = s;
    }

    function queueThumb(e:GameBananaModEntry):Void
    {
        if (e.thumbnailUrl == null || thumbRequested.exists(e.id)) return;
        thumbRequested.set(e.id, true);
        thumbQueue.push(e);
    }

    function pumpThumbQueue():Void
    {
        while (activeThumbLoads < MAX_THUMB_LOADS && thumbQueue.length > 0)
        {
            var e = thumbQueue.shift();
            activeThumbLoads++;
            GameBananaClient.fetchBytes(e.thumbnailUrl, function(bytes) {
                activeThumbLoads--;
                var g = graphicFromBytes(bytes, 'gbthumb_${e.id}');
                if (g != null) { thumbs.set(e.id, g); refreshRows(); }
            });
        }
    }

    function graphicFromBytes(bytes:haxe.io.Bytes, key:String):FlxGraphic
    {
        if (bytes == null || bytes.length == 0) return null;
        try
        {
            var bmp = openfl.display.BitmapData.fromBytes(openfl.utils.ByteArray.fromBytes(bytes));
            if (bmp == null) return null;
            var g = FlxGraphic.fromBitmapData(bmp, false, key, true);
            g.persist = true;
            ownedGraphics.push(g);
            return g;
        }
        catch (e:Dynamic) { return null; }
    }

    // ------------------------------------------------------------------
    //  Lista
    // ------------------------------------------------------------------
    function clampScroll():Void
    {
        var maxScroll = Std.int(Math.max(0, shownEntries.length - visibleRows));
        if (selected < scroll) scroll = selected;
        if (selected >= scroll + visibleRows) scroll = selected - visibleRows + 1;
        if (scroll > maxScroll) scroll = maxScroll;
        if (scroll < 0) scroll = 0;
    }

    function refreshRows():Void
    {
        for (i in 0...rows.length)
        {
            var idx = scroll + i;
            if (idx >= shownEntries.length) { rows[i].bind(null, false, null, false); continue; }
            var e = shownEntries[idx];
            queueThumb(e);
            rows[i].bind(e, idx == selected, thumbs.get(e.id), chimera.backend.Mods.isGameBananaModDownloaded(e.id));
        }
        var total = shownEntries.length;
        scrollThumb.visible = scrollTrack.visible = total > visibleRows;
        if (total > visibleRows)
        {
            var h = Std.int(Math.max(24, listH * visibleRows / total));
            scrollThumb.setGraphicSize(6, h);
            scrollThumb.updateHitbox();
            thumbTargetY = listY + (listH - h) * (scroll / (total - visibleRows));
        }
    }

    function moveSelection(delta:Int):Void
    {
        if (shownEntries.length == 0) return;
        selected = Std.int(Math.max(0, Math.min(shownEntries.length - 1, selected + delta)));
        clampScroll();
        refreshRows();
        selectTimer = 0.2;
        if (selected >= shownEntries.length - 3 && filter.length == 0) requestPage(page + 1);
    }

    // ------------------------------------------------------------------
    //  Detalles
    // ------------------------------------------------------------------
    function currentEntry():GameBananaModEntry
        return (selected >= 0 && selected < shownEntries.length) ? shownEntries[selected] : null;

    function requestDetails(id:Int):Void
    {
        if (detailsRequested.exists(id)) { showDetails(id); return; }
        detailsRequested.set(id, true);
        showDetails(id);
        GameBananaClient.fetchModDetails(id, function(d) {
            if (d == null) return;
            details.set(id, d);
            if (d.success && d.imageUrl != null)
                GameBananaClient.fetchBytes(d.imageUrl, function(bytes) {
                    var g = graphicFromBytes(bytes, 'gbprev_$id');
                    if (g != null) previewGraphics.set(id, g);
                    if (shownDetailsId == id) showDetails(id);
                });
            if (shownDetailsId == id) showDetails(id);
        });
    }

    function showDetails(id:Int):Void
    {
        if (id != shownDetailsId) detFade = 0;
        shownDetailsId = id;
        var entry:GameBananaModEntry = null;
        for (e in allEntries) if (e.id == id) { entry = e; break; }
        var d = details.get(id);

        detMeta.color = EditorTheme.COL_TEXT_DIM;
        detName.text = d != null && d.success ? d.name : (entry != null ? entry.name : 'Mod #$id');
        var installed = chimera.backend.Mods.isGameBananaModDownloaded(id);

        var g = previewGraphics.get(id);
        if (g == null && entry != null) g = thumbs.get(id);
        if (g != null)
        {
            detImage.loadGraphic(g);
            var sc = Math.min(320 / detImage.frameWidth, 180 / detImage.frameHeight);
            detImage.setGraphicSize(Std.int(detImage.frameWidth * sc), Std.int(detImage.frameHeight * sc));
            detImage.updateHitbox();
            detImage.x = detX + 14 + (320 - detImage.width) / 2;
            detImage.y = listY - 6 + (180 - detImage.height) / 2;
            detImageNote.text = "";
        }
        else
        {
            detImage.scale.set(1, 1);
            detImage.makeGraphic(320, 180, FlxColor.fromRGB(30, 28, 42));
            detImage.updateHitbox();
            detImage.setPosition(detX + 14, listY - 6);
            detImageNote.text = (d == null || (d.success && d.imageUrl != null)) ? "Cargando imagen..." : "Sin imagen";
        }

        if (d == null)
        {
            detMeta.text = (entry != null ? metaLine(entry.author, entry.category, entry.likes, entry.views, 0) : "") + "\n\nCargando detalles...";
            detDesc.text = "";
            setFileButtonsVisible(0);
            openPageButton.setVisible(true);
            return;
        }
        if (!d.success)
        {
            detMeta.text = 'No se pudieron cargar los detalles:\n${d.errorMessage}';
            detDesc.text = "";
            setFileButtonsVisible(0);
            openPageButton.setVisible(true);
            return;
        }

        detMeta.text = metaLine(d.author, d.category, d.likes, d.views, d.downloads) + (installed ? "\n\n[Ya instalado / descargado]" : "");
        detMeta.color = installed ? EditorTheme.COL_OK : EditorTheme.COL_TEXT_DIM;
        var descSpaceTop = listY + 186;
        var descSpaceBottom = fileButtons[0].y - 8;
        detDesc.text = truncateLines(d.description.length > 0 ? d.description : "(sin descripción)", detW - 28, 13,
            Std.int((descSpaceBottom - descSpaceTop) / 15));

        var n = Std.int(Math.min(MAX_FILE_BUTTONS, d.files.length));
        setFileButtonsVisible(n);
        for (i in 0...n)
        {
            var f = d.files[i];
            var isZip = f.name.toLowerCase().endsWith(".zip");
            var label = (isZip ? "Descargar e instalar: " : "Descargar en navegador: ") + f.name + "  (" + GameBananaClient.formatSize(f.size) + ")";
            fileButtons[i].setLabel(label, isZip ? EditorTheme.COL_OK : EditorTheme.COL_WARN);
            fileButtons[i].enabled = !busy;
        }
        if (d.files.length == 0) detStatus.text = "Este mod no tiene archivos descargables.";
        else if (!busy) detStatus.text = d.files.length > MAX_FILE_BUTTONS ? '+${d.files.length - MAX_FILE_BUTTONS} archivos más en la página' : "";
        openPageButton.setVisible(true);
    }

    function metaLine(author:String, category:String, likes:Null<Int>, views:Null<Int>, downloads:Int):String
    {
        var parts:Array<String> = [];
        if (author != null && author.length > 0) parts.push('Autor: $author');
        if (category != null && category.length > 0) parts.push('Categoría: $category');
        var stats = 'Likes: ${likes != null ? likes : 0}   Vistas: ${views != null ? views : 0}';
        if (downloads > 0) stats += '   Descargas: $downloads';
        parts.push(stats);
        return parts.join("\n");
    }

    /** Recorte aproximado por líneas (FlxText no recorta en alto). */
    static function truncateLines(text:String, width:Int, size:Int, maxLines:Int):String
    {
        var perLine = Std.int(Math.max(10, width / (size * 0.62)));
        var out = new StringBuf();
        var lines = 0;
        for (para in text.split("\n"))
        {
            var need = Std.int(Math.max(1, Math.ceil(para.length / perLine)));
            if (lines + need > maxLines)
            {
                var room = maxLines - lines;
                if (room > 0) out.add(para.substr(0, room * perLine - 3) + "...");
                else out.add("...");
                return out.toString();
            }
            out.add(para + "\n");
            lines += need;
        }
        return out.toString();
    }

    function setFileButtonsVisible(n:Int):Void
    {
        for (i in 0...fileButtons.length) fileButtons[i].setVisible(i < n);
    }

    function onFileButton(idx:Int):Void
    {
        if (busy) return;
        var d = details.get(shownDetailsId);
        if (d == null || !d.success || idx >= d.files.length) return;
        var f = d.files[idx];
        if (!f.name.toLowerCase().endsWith(".zip"))
        {
            System.openURL(f.url);
            chimera.backend.Mods.markGameBananaModDownloaded(d.id);
            detStatus.text = "Formato " + haxe.io.Path.extension(f.name) + ": se abrió la descarga en el navegador (instalación manual).";
            refreshRows();
            return;
        }
        busy = true;
        busyFile = f;
        detStatus.color = EditorTheme.COL_WARN;
        showDetails(d.id);
        var modId = d.id;
        GameBananaClient.downloadAndInstall(modId, d.name, f, function(res) {
            busy = false;
            busyFile = null;
            if (res.success)
            {
                chimera.backend.Mods.markGameBananaModDownloaded(modId);
                chimera.backend.Mods.modListCache = null;
                detStatus.color = EditorTheme.COL_OK;
                detStatus.text = res.message + ". Activalo en el Gestor de Mods.";
            }
            else
            {
                detStatus.color = FlxColor.fromRGB(255, 130, 130);
                detStatus.text = res.message;
            }
            refreshRows();
            if (shownDetailsId == modId) showDetails(modId);
        });
    }

    function openSelectedPage():Void
    {
        var d = details.get(shownDetailsId);
        var url:String = (d != null && d.profileUrl != null) ? d.profileUrl : null;
        if (url == null) for (e in allEntries) if (e.id == shownDetailsId) url = e.profileUrl;
        if (url == null && shownDetailsId > 0) url = 'https://gamebanana.com/mods/$shownDetailsId';
        if (url != null) System.openURL(url);
    }

    function openFromUrl():Void
    {
        var url = urlInput.text != null ? urlInput.text.trim() : "";
        var re = ~/gamebanana\.com\/mods\/(\d+)/i;
        if (!re.match(url))
        {
            detStatus.color = FlxColor.fromRGB(255, 130, 130);
            detStatus.text = "URL inválida. Formato: https://gamebanana.com/mods/<número>";
            return;
        }
        var id = Std.parseInt(re.matched(1));
        detStatus.text = "";
        requestDetails(id);
    }

    // ------------------------------------------------------------------
    //  Update
    // ------------------------------------------------------------------
    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        updateVisuals(elapsed);
        GameBananaClient.checkPending();
        pumpThumbQueue();

        if (busy && busyFile != null)
            detStatus.text = 'Descargando ${busyFile.name}: ${GameBananaClient.formatSize(GameBananaClient.downloadProgress)} / ${GameBananaClient.formatSize(busyFile.size)}';

        // ESC/Enter del input se procesan antes del update: usar también el estado del frame anterior.
        var typing = PsychUIInputText.focusOn != null || lastTyping;
        lastTyping = PsychUIInputText.focusOn != null;

        // Mouse
        var mx = FlxG.mouse.getViewPosition(camHUD);
        var overList = mx.x >= listX && mx.x < listX + listW && mx.y >= listY && mx.y < listY + listH;
        if (FlxG.mouse.wheel != 0 && overList) { scroll -= FlxG.mouse.wheel; if (scroll < 0) scroll = 0;
            var maxScroll = Std.int(Math.max(0, shownEntries.length - visibleRows)); if (scroll > maxScroll) scroll = maxScroll;
            refreshRows();
            if (scroll >= maxScroll && filter.length == 0) requestPage(page + 1); }
        for (r in rows) r.setHover(overList && r.entry != null && mx.y >= r.y && mx.y < r.y + ROW_H);
        if (FlxG.mouse.justPressed && overList)
        {
            var idx = scroll + Std.int((mx.y - listY) / ROW_H);
            if (idx < shownEntries.length) { selected = idx; refreshRows(); requestDetails(shownEntries[idx].id); }
        }
        for (b in buttons) b.updateInput(mx.x, mx.y);
        mx.put();

        // Teclado
        if (!typing)
        {
            if (FlxG.keys.justPressed.UP) moveSelection(-1);
            if (FlxG.keys.justPressed.DOWN) moveSelection(1);
            if (FlxG.keys.justPressed.PAGEUP) moveSelection(-visibleRows);
            if (FlxG.keys.justPressed.PAGEDOWN) moveSelection(visibleRows);
            if (FlxG.keys.justPressed.ENTER) { var e = currentEntry(); if (e != null) requestDetails(e.id); }
            if (FlxG.keys.justPressed.F5) reloadCatalog();
            if (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.F) PsychUIInputText.focusOn = searchInput;
        }

        // Autodetalle al quedarse en una fila
        if (selectTimer > 0)
        {
            selectTimer -= elapsed;
            if (selectTimer <= 0) { var e = currentEntry(); if (e != null && e.id != shownDetailsId) requestDetails(e.id); }
        }

        if (FlxG.keys.justPressed.ESCAPE && !typing && !busy && !leaving)
        {
            leaving = true;
            if (shopMusic && FlxG.sound.music != null) FlxG.sound.music.fadeOut(0.3, 0);
            CustomFadeTransition.fadeOutIn(0.3, 0.3, 0xFF292337, function() {
                if (shopMusic) restoreMenuMusic();
                FlxG.switchState(() -> new ModsMenuState());
            });
        }
    }

    function updateVisuals(elapsed:Float):Void
    {
        var dt = Math.min(elapsed, 0.1);
        introTime += dt;
        animTime += dt;
        for (r in rows) r.animate(dt, introTime);
        for (b in buttons) b.animate(dt);
        if (scrollThumb.visible) scrollThumb.y += (thumbTargetY - scrollThumb.y) * (1 - Math.exp(-dt * 18));
        if (bgSprite != null)
        {
            bgSprite.offset.x = Math.sin(animTime * 0.11) * 14;
            bgSprite.offset.y = Math.cos(animTime * 0.08) * 8;
        }
        if (headerSweep != null)
        {
            var cycle = (animTime % 4.5) / 4.5;
            headerSweep.x = -220 + (FlxG.width + 220) * cycle;
        }
        if (detFade < 1)
        {
            detFade = Math.min(1, detFade + dt * 5);
            var a = 1 - Math.pow(1 - detFade, 3);
            detImage.alpha = detImageNote.alpha = detName.alpha = detMeta.alpha = detDesc.alpha = a;
        }
    }

    function playShopMusic():Void
    {
        try
        {
            var snd = AudioManager.playMusic("music/shop", 1, true);
            if (snd == null) { trace('[ModStoreState] music/shop.ogg no encontrado: se mantiene la música actual'); return; }
            shopMusic = true;
            var target = snd.volume;
            snd.fadeIn(1.2, 0, target);
        }
        catch (e:Dynamic) trace('[ModStoreState] Error al reproducir shop: $e');
    }

    function restoreMenuMusic():Void
    {
        try
        {
            var snd = AudioManager.playMusic("music/menu", 0.7, true);
            if (snd != null) { var target = snd.volume; snd.fadeIn(0.8, 0, target); }
        }
        catch (e:Dynamic) trace('[ModStoreState] Error al restaurar música de menú: $e');
    }

    override public function destroy():Void
    {
        PsychUIInputText.focusOn = null;
        for (g in ownedGraphics) { g.persist = false; FlxG.bitmap.remove(g); }
        ownedGraphics = [];
        super.destroy();
    }
}

/** Fila reutilizable de la lista (virtualizada: solo existen las filas visibles). */
private class StoreRow
{
    public var entry:GameBananaModEntry;
    public var y:Float;
    var bg:FlxSprite;
    var bar:FlxSprite;
    var thumb:FlxSprite;
    var name:FlxText;
    var info:FlxText;
    var status:FlxText;
    var isSelected:Bool = false;
    var hover:Bool = false;
    var x:Float;
    var h:Int;
    var thumbRelX:Float = 6;
    var delay:Float;
    var selT:Float = 0;
    var hoverT:Float = 0;
    var intro:Float = 0;
    var shown:Bool = false;

    static final COL_BASE:FlxColor = FlxColor.fromRGB(34, 32, 46);
    static final COL_HOVER:FlxColor = FlxColor.fromRGB(52, 46, 72);

    public function new(owner:ModStoreState, x:Float, y:Float, w:Int, h:Int, font:String, delay:Float)
    {
        this.x = x;
        this.y = y;
        this.h = h;
        this.delay = delay;
        bg = new FlxSprite(x, y).makeGraphic(w, h, FlxColor.WHITE);
        owner.addToHud(bg);
        bar = new FlxSprite(x, y).makeGraphic(4, h, FlxColor.WHITE);
        bar.color = EditorTheme.COL_ACCENT;
        owner.addToHud(bar);
        thumb = new FlxSprite(x + 6, y + (h - 56) / 2);
        owner.addToHud(thumb);
        name = new FlxText(x + 116, y + 6, w - 230, "", 15);
        name.setFormat(font, 15, EditorTheme.COL_TEXT, FlxTextAlign.LEFT);
        owner.addToHud(name);
        info = new FlxText(x + 116, y + 30, w - 124, "", 12);
        info.setFormat(font, 12, EditorTheme.COL_TEXT_DIM, FlxTextAlign.LEFT);
        owner.addToHud(info);
        status = new FlxText(x + w - 112, y + 6, 106, "", 12);
        status.setFormat(font, 12, EditorTheme.COL_ACCENT, FlxTextAlign.RIGHT);
        owner.addToHud(status);
        setShown(false);
    }

    function setShown(v:Bool):Void
    {
        shown = v;
        bg.visible = bar.visible = thumb.visible = name.visible = info.visible = status.visible = v;
    }

    public function bind(e:GameBananaModEntry, sel:Bool, g:FlxGraphic, installed:Bool):Void
    {
        entry = e;
        isSelected = sel;
        setShown(e != null);
        if (e == null) return;
        var n = e.name;
        name.text = n.length > 38 ? n.substr(0, 36) + "..." : n;
        var parts:Array<String> = [];
        if (e.author != null && e.author.length > 0) parts.push(e.author);
        if (e.category != null && e.category.length > 0) parts.push(e.category);
        parts.push('Likes ${e.likes != null ? e.likes : 0}');
        info.text = parts.join("  -  ");
        status.text = installed ? "Instalado" : "Nuevo";
        status.color = installed ? EditorTheme.COL_OK : EditorTheme.COL_ACCENT;
        if (g != null)
        {
            thumb.loadGraphic(g);
            var sc = Math.min(100 / thumb.frameWidth, 56 / thumb.frameHeight);
            thumb.setGraphicSize(Std.int(thumb.frameWidth * sc), Std.int(thumb.frameHeight * sc));
            thumb.updateHitbox();
            thumbRelX = 6 + (100 - thumb.width) / 2;
        }
        else
        {
            thumb.scale.set(1, 1);
            thumb.makeGraphic(100, 56, FlxColor.fromRGB(40, 36, 55));
            thumb.updateHitbox();
            thumbRelX = 6;
        }
        layout();
    }

    public function setHover(h:Bool):Void hover = h;

    /** Ronda 116: selección/hover suaves por frame (independiente del framerate) + entrada en cascada. */
    public function animate(dt:Float, introTime:Float):Void
    {
        var k = 1 - Math.exp(-dt * 16);
        selT += ((isSelected ? 1 : 0) - selT) * k;
        hoverT += ((hover ? 1 : 0) - hoverT) * k;
        var p = Math.max(0, Math.min(1, (introTime - delay) / 0.35));
        intro = 1 - Math.pow(1 - p, 3);
        if (shown) layout();
    }

    function layout():Void
    {
        var slide = (1 - intro) * -40;
        var off = slide + selT * 8 + hoverT * 3;
        bg.x = x + slide;
        bar.x = x + slide;
        thumb.x = x + thumbRelX + off;
        name.x = x + 116 + off;
        info.x = x + 116 + off;
        bg.color = FlxColor.interpolate(FlxColor.interpolate(COL_BASE, COL_HOVER, hoverT), EditorTheme.COL_SELECTED_BG, selT);
        bar.scale.y = Math.max(0.01, selT);
        bar.alpha = selT * intro;
        bg.alpha = thumb.alpha = name.alpha = info.alpha = status.alpha = intro;
        name.color = FlxColor.interpolate(EditorTheme.COL_TEXT, FlxColor.WHITE, selT);
    }
}

/** Botón simple (fondo + texto) con hover y click. */
private class StoreButton
{
    public var enabled:Bool = true;
    public var y(get, never):Float;
    var bg:FlxSprite;
    var label:FlxText;
    var action:Void->Void;
    var color:FlxColor;
    var shown:Bool = true;
    var over:Bool = false;
    var hoverT:Float = 0;
    var pressT:Float = 0;
    var labelBaseX:Float;

    public function new(owner:ModStoreState, x:Float, y:Float, w:Int, h:Int, text:String, color:FlxColor, action:Void->Void, font:String)
    {
        this.action = action;
        this.color = color;
        bg = new FlxSprite(x, y).makeGraphic(w, h, FlxColor.WHITE);
        owner.addToHud(bg);
        label = new FlxText(x + 6, y + (h - 16) / 2, w - 12, text, 13);
        label.setFormat(font, 13, FlxColor.WHITE, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        owner.addToHud(label);
        labelBaseX = label.x;
        paint();
    }

    function get_y():Float return bg.y;

    public function setLabel(text:String, c:FlxColor):Void
    {
        label.text = text.length > 80 ? text.substr(0, 78) + "..." : text;
        color = c;
        paint();
    }

    public function setVisible(v:Bool):Void
    {
        shown = v;
        bg.visible = label.visible = v;
    }

    function paint():Void
    {
        var c:FlxColor = color;
        if (!enabled) bg.color = FlxColor.fromRGB(60, 60, 70);
        else
        {
            var col = FlxColor.interpolate(c.getDarkened(0.45), c.getLightened(0.15), hoverT);
            bg.color = pressT > 0 ? FlxColor.interpolate(col, FlxColor.WHITE, pressT * 0.5) : col;
        }
        label.alpha = enabled ? 1 : 0.5;
        label.x = labelBaseX + hoverT * 3;
    }

    /** Ronda 116: hover/click animados por frame. */
    public function animate(dt:Float):Void
    {
        if (!shown) return;
        hoverT += (((over && enabled) ? 1 : 0) - hoverT) * (1 - Math.exp(-dt * 18));
        if (pressT > 0) pressT = Math.max(0, pressT - dt * 5);
        paint();
    }

    public function updateInput(mx:Float, my:Float):Void
    {
        if (!shown) { over = false; return; }
        over = mx >= bg.x && mx < bg.x + bg.width && my >= bg.y && my < bg.y + bg.height;
        if (over && enabled && FlxG.mouse.justPressed && action != null) { pressT = 1; action(); }
    }
}
