package chimera.states.editors.modchart;

import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import openfl.display.Sprite;
import openfl.geom.Matrix;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import chimera.backend.AudioManager;
import chimera.backend.Conductor;
import chimera.backend.ModContext;
import chimera.backend.Mods;
import chimera.backend.Paths;
import chimera.codename.VCModchart;
import chimera.states.PlayState;
import chimera.states.editors.ChartEditorTheme;
import chimera.states.editors.modchart.ModchartDocument;
import chimera.scripts.HScriptManager;
import chimera.ui.PsychUIButton;

/**
 * Sesión "Preview Modchart": ciclo de vida propio, separado de PlayState.editorRecorder/ChartingTake.
 * El documento vive en memoria (static persisted) y sobrevive al volver al ChartingState; solo Guardar como escribe disco.
 */
class ModchartPreviewSession
{
    public static inline var MODE_OPEN:Int = 0;
    public static inline var MODE_CHART:Int = 1;
    public static inline var MODE_CONTINUE:Int = 2;
    public static inline var MODE_LUA:Int = 3;
    public static inline var MODE_LUA_CONTINUE:Int = 4;

    /** Documento en memoria entre ida y vuelta al ChartingState. Descartar lo deja en null. */
    public static var persisted:ModchartDocument = null;
    static var persistedKey:String = null;
    static var persistedVisual:VisualModchartDocument;
    static var persistedVisualKey:String;

    static function visualKey(mod:String, song:String):String
        return (mod == null ? "" : mod) + "|" + Paths.formatToSongPath(song == null ? "" : song);

    public static function hasPersistedVisualFor(mod:String, song:String):Bool
        return persistedVisual != null && persistedVisualKey == visualKey(mod, song);

    public static function hasPersistedFor(song:String, difficulty:String):Bool
        return persisted != null && persistedKey == song + "|" + difficulty;

    public var owner(default, null):PlayState;
    public var finished(default, null):Bool = false;
    var mode:Int;
    var panel:ModchartPanel;
    var visualPanel:VisualModchartPanel;
    final gameplayTransforms:Array<{sprite:Sprite, matrix:Matrix, visible:Bool}> = [];
    var visualDoc:VisualModchartDocument;
    var visualScript:String;
    var visualDestination:String;
    var sourceIsManual:Bool = false;
    var camera:FlxCamera;
    var banner:FlxSprite;
    var hud:FlxText;
    var pauseButton:PsychUIButton;
    var controls:Array<PsychUIButton> = [];
    var oldPractice:Bool;
    var discarded:Bool = false;
    var discardVersion:Int = -1;
    var notice:String = null;

    public function new(mode:Int) this.mode = mode;

    public function editsLua():Bool return mode == MODE_LUA || mode == MODE_LUA_CONTINUE;

    public function attach(state:PlayState):Void
    {
        owner = state;
        oldPractice = PlayState.practiceMode;
        PlayState.practiceMode = true;
        state.cpuControlled = true;
        FlxG.mouse.visible = true;
        camera = new FlxCamera();
        camera.bgColor.alpha = 0;
        FlxG.cameras.add(camera, false);
        banner = new FlxSprite().makeGraphic(FlxG.width, 44, ChartEditorTheme.COL_BG);
        banner.cameras = [camera];
        banner.scrollFactor.set();
        banner.active = false;
        state.add(banner);
        hud = new FlxText(250, 14, FlxG.width - 500, "", 14);
        hud.setFormat("_sans", 15, ChartEditorTheme.COL_TEXT);
        hud.cameras = [camera];
        hud.scrollFactor.set();
        state.add(hud);
        pauseButton = addButton(16, 8, "Pausa", function() setPaused(!owner.paused), 100);
        addButton(124, 8, "Vista completa [F7]", togglePanel, 124);
        addButton(FlxG.width - 230, 8, "Volver al editor de notas", function() PlayState.finishEditorTest(), 214);

        if (editsLua())
        {
            openVisual();
            FlxG.signals.focusLost.add(onFocusLost);
            updateHUD();
            return;
        }

        var doc = buildDocument();
        persisted = doc;
        persistedKey = PlayState.SONG.song + "|" + PlayState.difficultyName;
        if (state.vcModchart == null) state.vcModchart = VCModchart.createPreview(state, doc);
        doc.setCatalogFrom(state.vcModchart);
        panel = new ModchartPanel(state, camera, doc, seekToStep, applyRuntime, discardDocument);
        panel.setDefaultPath(defaultPath());
        panel.markApplied();
        panel.open();
        if (state.vcModchart == null)
        {
            var errors = doc.validate();
            panel.setStatusPublic(errors.length > 0 ? errors[0] : "Runtime de modchart no disponible (shaders desactivados): puedes editar y guardar", false);
        }
        else if (notice != null) panel.setStatusPublic(notice, true);
        FlxG.signals.focusLost.add(onFocusLost);
        updateHUD();
    }

    function openVisual():Void
    {
        var song = Paths.formatToSongPath(PlayState.SONG.song);
        var mod = ModContext.activeModDir;
        var modRoot = mod != null && mod.length > 0 && mod != "." && mod != ".." && Path.withoutDirectory(mod) == mod
            ? Mods.getModsFolder() + mod + "/" : null;
        var sourceDoc:VisualModchartDocument = null;
        var suffix = "modchart.lua";

        if (modRoot != null && song.length > 0 && Path.withoutDirectory(song) == song)
            visualDestination = modRoot + 'data/$song/$suffix';

        owner.beginModchartPreview();
        for (dir in chimera.states.LoadingState.songScriptFolders)
        {
            var path = Path.join([dir, suffix]);
            if (!FileSystem.exists(path) || FileSystem.isDirectory(path)) continue;
            if (visualDestination != null && StringTools.startsWith(Path.normalize(path), Path.addTrailingSlash(Path.normalize(modRoot))))
                visualDestination = path;
            try { sourceDoc = VisualModchartLua.decode(File.getContent(path)); }
            catch (e:Dynamic) { trace('[ModchartPreviewSession] Lua: $e'); }
            sourceIsManual = sourceDoc == null;
            break;
        }

        var draft = draftPath();
        if (sourceIsManual && draft != null)
        {
            for (path in [draft, visualDestination + ".txt"])
            {
                if (!FileSystem.exists(path) || FileSystem.isDirectory(path)) continue;
                try { sourceDoc = VisualModchartLua.decode(File.getContent(path)); }
                catch (e:Dynamic) { trace('[ModchartPreviewSession] borrador Lua: $e'); }
                if (sourceDoc != null) break;
            }
        }
        var key = visualKey(mod, PlayState.SONG.song);
        visualDoc = mode == MODE_LUA_CONTINUE && persistedVisualKey == key && persistedVisual != null
            ? persistedVisual : (sourceDoc != null ? sourceDoc : new VisualModchartDocument());
        persistedVisual = visualDoc;
        persistedVisualKey = key;
        visualPanel = new VisualModchartPanel(owner, camera, visualDoc, seekVisual,
            function() setPaused(true), function() setPaused(!owner.paused), applyVisual, saveVisual);
        visualPanel.setSongLength(owner.songLength);
        visualPanel.open();
        FlxG.signals.preUpdate.add(restoreGameplayTransforms);
        FlxG.signals.preDraw.add(restoreGameplayTransforms);
        FlxG.signals.postDraw.add(fitGameplayToViewer);
        var err = applyVisual();
        if (err != null) visualPanel.setStatusPublic(err, false);
        else if (sourceIsManual)
            visualPanel.setStatusPublic(sourceDoc != null ? "Borrador recuperado. La partida normal usa el Lua manual."
                : "Los bloques se guardarán como borrador junto al Lua manual.", true);
    }

    function fitGameplayToViewer():Void
    {
        if (finished || visualPanel == null || !visualPanel.isOpen) return;
        var viewport = visualPanel.gameplayViewport();
        var scale = viewport.width / FlxG.width;
        var offsetX = viewport.x * FlxG.scaleMode.scale.x;
        var offsetY = viewport.y * FlxG.scaleMode.scale.y;
        for (gameplayCamera in [owner.camGame, owner.camHUD, owner.camOther])
        {
            if (gameplayCamera == null || gameplayCamera.flashSprite == null) continue;
            var sprite = gameplayCamera.flashSprite;
            var original = sprite.transform.matrix;
            gameplayTransforms.push({sprite: sprite, matrix: original, visible: sprite.visible});
            if (visualPanel.hideGameplayHud && gameplayCamera != owner.camGame) sprite.visible = false;
            var fitted = original.clone();
            fitted.scale(scale, scale);
            fitted.translate(offsetX, offsetY);
            sprite.transform.matrix = fitted;
        }
    }

    function restoreGameplayTransforms():Void
    {
        for (item in gameplayTransforms)
        {
            item.sprite.transform.matrix = item.matrix;
            item.sprite.visible = item.visible;
        }
        gameplayTransforms.resize(0);
    }

    function seekVisual(ms:Float):Void
    {
        if (finished || owner == null || !owner.hasSongStarted()) return;
        ms = Math.min(Math.max(0, ms), Math.max(0, AudioManager.getMusicLength() - 1));
        owner.seekModchartPreview(ms);
        AudioManager.resyncVocals(ms);
        if (owner.paused)
        {
            AudioManager.pauseMusic();
            AudioManager.pauseVocals();
        }
        seekVisualRuntime(ms);
        visualPanel.setPlayhead(ms, false);
    }

    function seekVisualRuntime(ms:Float):Void
    {
        if (visualScript != null && HScriptManager.instance != null)
            HScriptManager.instance.callLua(visualScript, "visualModchartSeek", [Math.max(-1, ms)]);
        if (owner.camFollow != null && owner.camFollowPos != null && owner.camGame != null)
        {
            owner.camFollowPos.setPosition(owner.camFollow.x, owner.camFollow.y);
            owner.camGame.snapToTarget();
        }
    }

    function applyVisual():String
    {
        var manager = HScriptManager.instance;
        if (manager == null) return "Lua no está disponible en esta partida.";
        var nextId = visualScript == "preview_visual_modchart_a" ? "preview_visual_modchart_b" : "preview_visual_modchart_a";
        try
        {
            if (!manager.loadLuaFromString(nextId, VisualModchartLua.encode(visualDoc)))
                return "Lua rechazó los bloques. Se conservó la vista anterior.";
            if (visualScript != null) manager.unloadScript(visualScript);
            visualScript = nextId;
            manager.callLua(visualScript, "onCreatePost", []);
            seekVisualRuntime(owner.hasSongStarted() ? Conductor.songPosition : -1);
            visualPanel.markApplied();
            return null;
        }
        catch (e:Dynamic)
        {
            trace('[ModchartPreviewSession] vista Lua: $e');
            return "No se pudo aplicar la vista Lua.";
        }
    }

    function draftPath():String
        return visualDestination == null ? null : Path.withoutExtension(visualDestination) + ".visual.lua.txt";

    function saveVisual():{message:String, ok:Bool}
    {
        if (visualDestination == null) return {message: "Abre un chart de un mod para guardar el Lua.", ok: false};
        if (visualPanel != null)
        {
            var missing = visualPanel.missingShaderResource();
            if (missing != null) return {message: "Falta el archivo del filtro: " + missing, ok: false};
        }
        var path = sourceIsManual ? draftPath() : visualDestination;
        var result = VisualModchartLua.save(visualDoc, path);
        if (result != null) return {message: result, ok: false};
        return {message: sourceIsManual ? "Borrador guardado. Puedes reabrirlo desde ChartingState." : "Modchart guardado.", ok: true};
    }

    function buildDocument():ModchartDocument
    {
        if (mode == MODE_CONTINUE && persisted != null) return persisted;
        var skeleton = ModchartDocument.fromChart(PlayState.SONG);
        if (mode == MODE_OPEN)
        {
            try
            {
                var path = VCModchart.resolvePath(PlayState.difficultyName);
                if (path != null)
                {
                    var doc = ModchartDocument.fromXml(File.getContent(path));
                    doc.markers = skeleton.markers;
                    doc.chartEvents = skeleton.chartEvents;
                    doc.totalSteps = skeleton.totalSteps;
                    notice = "Abierto en memoria: " + path;
                    return doc;
                }
                notice = "No hay modchart para esta dificultad: documento nuevo desde el chart";
            }
            catch (e:Dynamic)
            {
                trace('[ModchartPreviewSession] no se pudo abrir el modchart: $e');
                notice = "No se pudo leer el modchart: documento nuevo desde el chart";
            }
        }
        return skeleton;
    }

    function defaultPath():String
    {
        var name = PlayState.SONG != null && PlayState.SONG.song != null ? PlayState.SONG.song : "modchart";
        var safe = ~/[^A-Za-z0-9_\-]/g.replace(name, "_");
        var diff = PlayState.difficultyName != null ? PlayState.difficultyName : "";
        return "modchart_export/" + safe + (diff.length > 0 ? "-" + diff : "") + ".xml";
    }

    function addButton(x:Float, y:Float, label:String, action:Void->Void, width:Int):PsychUIButton
    {
        var button = new PsychUIButton(x, y, label, action, width, 28);
        button.cameras = [camera];
        button.scrollFactor.set();
        ChartEditorTheme.styleWidget(button);
        owner.add(button);
        controls.push(button);
        return button;
    }

    function updateHUD():Void
    {
        if (pauseButton != null) pauseButton.label = owner.paused ? "Reproducir" : "Pausar";
        if (hud != null) hud.text = 'Vista previa del modchart  ·  ${owner.paused ? "En pausa" : "Reproduciendo"}';
    }

    function readStep():Float return Conductor.getStepFromTime(Conductor.songPosition);

    function togglePanel():Void
    {
        if (visualPanel != null)
        {
            if (visualPanel.isOpen) visualPanel.close(); else visualPanel.open();
            return;
        }
        if (panel == null) return;
        if (panel.isOpen) panel.close(); else panel.open();
    }

    function onFocusLost():Void { if (owner != null && !finished) setPaused(true); }

    function setPaused(value:Bool):Void
    {
        if (finished || !owner.hasSongStarted()) return;
        owner.paused = value;
        if (value)
        {
            AudioManager.pauseMusic();
            AudioManager.pauseVocals();
            if (panel != null) panel.setPlayhead(readStep(), true);
            if (visualPanel != null) visualPanel.setPlayhead(Conductor.songPosition, true);
        }
        else
        {
            if (panel != null && panel.needsApply()) { var err = applyRuntime(); if (err != null) panel.setStatusPublic(err, false); else panel.markApplied(); }
            if (visualPanel != null && visualPanel.needsApply())
            {
                var err = applyVisual();
                if (err != null) visualPanel.setStatusPublic(err, false);
            }
            AudioManager.resumeMusic();
            AudioManager.resumeVocals();
            AudioManager.setSongPlaybackRate(owner.playbackRate);
            AudioManager.applyVolumes();
        }
        updateHUD();
    }

    /** Tiempo (ms) del step según el mismo reloj que usa VCModchart (getStepFromTime), por bisección. */
    function msForStep(step:Float):Float
    {
        var lo = 0.0;
        var hi = Math.max(AudioManager.getMusicLength(), 1000);
        if (Conductor.getStepFromTime(hi) < step) return hi;
        for (i in 0...40)
        {
            var mid = (lo + hi) / 2;
            if (Conductor.getStepFromTime(mid) < step) lo = mid; else hi = mid;
        }
        return hi;
    }

    function seekToStep(step:Float):Void
    {
        if (finished || owner == null) return;
        var ms = msForStep(step);
        owner.setSongTime(ms);
        AudioManager.resyncVocals(ms);
        owner.clearNotesBefore(ms);
        var vc = owner.vcModchart;
        if (vc != null) try vc.seekTo(step) catch (e:Dynamic) { trace('[ModchartPreviewSession] seekTo: $e'); }
    }

    /** Recompila el documento a un VCModchart nuevo (sin disco). Devuelve null si salió bien. */
    function applyRuntime():String
    {
        var doc = panel.doc;
        var errors = doc.validate();
        if (errors.length > 0) return errors[0];
        var old = owner.vcModchart;
        if (old != null) { try old.destroy() catch (e:Dynamic) { trace('[ModchartPreviewSession] destroy: $e'); } owner.vcModchart = null; }
        var vc = VCModchart.createPreview(owner, doc);
        if (vc == null) return "No se pudo crear el runtime (¿shaders desactivados?)";
        owner.vcModchart = vc;
        doc.setCatalogFrom(vc);
        try vc.seekTo(readStep()) catch (e:Dynamic) { trace('[ModchartPreviewSession] seekTo: $e'); }
        return null;
    }

    function discardDocument():Void
    {
        var doc = panel.doc;
        doc.clear();
        var err = applyRuntime();
        if (err != null && owner.vcModchart != null) owner.vcModchart.reset();
        discarded = true;
        discardVersion = doc.version;
        panel.markApplied();
    }

    function service(elapsed:Float):Void
    {
        if (owner.subState != null) return;
        if (visualPanel != null)
        {
            if (FlxG.keys.justPressed.F7 && !visualPanel.capturesKeys()) togglePanel();
            if (!owner.paused) visualPanel.setPlayhead(Conductor.songPosition, true);
            visualPanel.tick(elapsed);
            return;
        }
        if (panel == null) return;
        if (FlxG.keys.justPressed.F7 && !panel.capturesKeys()) togglePanel();
        panel.tick(elapsed);
    }

    public function update(elapsed:Float):Void
    {
        if (finished || owner == null) return;
        owner.cpuControlled = true;
        PlayState.practiceMode = true;
        service(elapsed);
    }

    public function updatePaused(elapsed:Float):Void
    {
        if (finished || owner == null) return;
        for (button in controls) if (button.exists && button.active) button.update(elapsed);
        service(elapsed);
        if (panel != null) panel.updateWidgets(elapsed);
        if (visualPanel != null) visualPanel.updateWidgets(elapsed);
    }

    public function fail(error:Dynamic):Void
    {
        trace('[ModchartPreviewSession] error: $error');
        if (owner != null) owner.paused = true;
        AudioManager.pauseMusic();
        AudioManager.pauseVocals();
        if (panel != null) panel.setStatusPublic("Error: " + Std.string(error), false);
        if (visualPanel != null) visualPanel.setStatusPublic("Error: " + Std.string(error), false);
    }

    public function finish():Void
    {
        if (finished) return;
        finished = true;
        FlxG.signals.focusLost.remove(onFocusLost);
        FlxG.signals.preUpdate.remove(restoreGameplayTransforms);
        FlxG.signals.preDraw.remove(restoreGameplayTransforms);
        FlxG.signals.postDraw.remove(fitGameplayToViewer);
        restoreGameplayTransforms();
        try
        {
            if (visualPanel != null)
            {
                visualPanel.destroy();
                visualPanel = null;
            }
            if (visualScript != null && HScriptManager.instance != null) HScriptManager.instance.unloadScript(visualScript);
            if (panel != null)
            {
                persisted = (discarded && panel.doc.version == discardVersion) ? null : panel.doc;
                panel.destroy();
                panel = null;
            }
        }
        catch (e:Dynamic) { trace('[ModchartPreviewSession] panel: $e'); }
        try
        {
            var vc = owner != null ? owner.vcModchart : null;
            if (vc != null) { vc.reset(); vc.removeCameraShaders(); }
        }
        catch (e:Dynamic) { trace('[ModchartPreviewSession] limpieza del modchart: $e'); }
        if (owner != null) PlayState.practiceMode = oldPractice;
        owner = null;
        controls = [];
        camera = null;
        hud = null;
        banner = null;
        pauseButton = null;
    }
}
