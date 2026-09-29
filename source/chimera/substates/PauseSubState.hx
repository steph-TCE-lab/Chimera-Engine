package chimera.substates;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxSubState;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.sound.FlxSound;
import flixel.group.FlxSpriteGroup;
import flixel.util.FlxTimer;
import chimera.backend.Paths;
import chimera.backend.ClientPrefs;
import chimera.states.PlayState;
import chimera.states.OptionsState;
import openfl.filters.BlurFilter;

class PauseSubState extends FlxSubState
{
	// ---- baddie palette ----
	static inline var BG_VOID:Int     = 0xFF0A0610; // near-black, violet undertone
	static inline var PANEL_INK:Int   = 0xFF150B1C; // panel fill
	static inline var HOT_PINK:Int    = 0xFFFF2D78; // primary accent / glow
	static inline var BUBBLE_PINK:Int = 0xFFFF6EC7; // lighter accent
	static inline var DEEP_ROSE:Int   = 0xFF5C1238; // dim/unselected
	static inline var CREAM:Int       = 0xFFFFE9F2; // text on dark

	static inline var STRIPE_W:Int = 14;
	static inline var PANEL_W:Int  = 460;
	static inline var ROW_H:Int    = 64;

	var items:Array<FlxText>      = [];
	var itemBgs:Array<FlxSprite>  = [];
	var itemMarks:Array<FlxText>  = [];
	var curSelected:Int = 0;
	// Ronda 100: selección animada por frame (exp, independiente de los FPS). Antes cada cambio lanzaba tweens
	// que se cancelaban a medias: con navegación rápida el ">" se iba corriendo a la izquierda.
	var itemHl:Array<Float> = [];
	var baseMarkX:Array<Float> = [];
	var baseTxtX:Array<Float> = [];
	var selBump:Float = 0;
	var introDone:Bool = false;
	// Ronda 107: barra de selección que se desliza entre filas con resorte (leve rebote).
	var selector:FlxSprite;
	var selY:Float = 0;
	var selVel:Float = 0;
	var inputCooldown:Float = 1.0;
	var pauseMusic:FlxSound;

	var menuOptions:Array<{label:String, action:Void->Void}> = [];

	var titleGlow:FlxSprite;
	var titleText:FlxText;
	var glowPulse:Float = 0;

	var scanlines:FlxSpriteGroup;
	var stripe:FlxSprite;
	var panelX:Float;
	var panelY:Float;
	var panelH:Float;

	var particles:FlxSpriteGroup;
	var particleBounds:{x:Float, y:Float, w:Float, h:Float};

	var blurredCams:Array<flixel.FlxCamera> = [];

	override public function create():Void
	{
		super.create();
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];

		#if DISCORD_ALLOWED
		if (PlayState.SONG != null)
			chimera.backend.DiscordClient.setPausedPresence(PlayState.SONG.song);
		#end

		applyBackgroundBlur();

		var font = Paths.font("vcr.ttf");
		if (font == null) font = "_sans";

		// dim everything behind the panel
		var overlay = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, BG_VOID);
		overlay.alpha = 0;
		add(overlay);
		FlxTween.tween(overlay, {alpha: 0.72}, 0.35, {ease: FlxEase.quadOut});

		// floating particles in the palette colors — drift slowly across the dimmed screen
		particles = new FlxSpriteGroup();
		particles.scrollFactor.set();
		add(particles);

		particleBounds = {x: 0, y: 0, w: FlxG.width, h: FlxG.height};
		var particleColors = [HOT_PINK, BUBBLE_PINK, DEEP_ROSE];

		for (i in 0...36)
		{
			var size = FlxG.random.int(2, 4);
			var p = new FlxSprite();
			p.makeGraphic(size, size, particleColors[FlxG.random.int(0, particleColors.length - 1)]);
			p.x = FlxG.random.float(0, FlxG.width);
			p.y = FlxG.random.float(0, FlxG.height);
			p.velocity.set(FlxG.random.float(-8, 8), FlxG.random.float(-14, -4));
			p.alpha = 0;
			particles.add(p);
			FlxTween.tween(p, {alpha: FlxG.random.float(0.25, 0.6)}, 0.6, {startDelay: FlxG.random.float(0, 0.4)});
		}

		panelH = ROW_H * 4 + 230;
		panelX = -PANEL_W;
		panelY = (FlxG.height - panelH) / 2;

		// the panel itself: ink-dark slab
		var panel = new FlxSprite(panelX, panelY).makeGraphic(PANEL_W, Std.int(panelH), PANEL_INK);
		add(panel);

		// signature element: a thick "lipstick stripe" running down the left edge of the panel,
		// glossy gradient feel via two overlaid bars at different alpha
		stripe = new FlxSprite(panelX, panelY).makeGraphic(STRIPE_W, Std.int(panelH), HOT_PINK);
		add(stripe);
		var stripeGlow = new FlxSprite(panelX, panelY).makeGraphic(STRIPE_W + 10, Std.int(panelH), HOT_PINK);
		stripeGlow.alpha = 0.25;
		stripeGlow.blend = ADD;
		add(stripeGlow);

		// hairline border, no big drop shadow — keep it sharp and graphic
		var edge = new FlxSprite(panelX + PANEL_W, panelY).makeGraphic(2, Std.int(panelH), BUBBLE_PINK);
		edge.alpha = 0.5;
		add(edge);

		// slide the whole panel + stripe in from the left, snappy
		FlxTween.tween(panel, {x: 0}, 0.4, {ease: FlxEase.expoOut});
		FlxTween.tween(stripe, {x: 0}, 0.4, {ease: FlxEase.expoOut});
		FlxTween.tween(stripeGlow, {x: 0 - 5}, 0.4, {ease: FlxEase.expoOut});
		FlxTween.tween(edge, {x: PANEL_W}, 0.4, {ease: FlxEase.expoOut});
		panelX = 0;

		// title — tilted, oversized, sits half-off the stripe like a lipstick smear
		titleGlow = new FlxSprite(STRIPE_W + 18, panelY + 22);
		titleGlow.makeGraphic(1, 1, FlxColor.TRANSPARENT);
		add(titleGlow);

		titleText = new FlxText(STRIPE_W + 18, panelY + 26, PANEL_W - STRIPE_W - 30, "PAUSA", 46);
		titleText.setFormat(font, 46, HOT_PINK, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		titleText.updateHitbox();
		titleText.angle = -3;
		titleText.alpha = 0;
		add(titleText);
		FlxTween.tween(titleText, {alpha: 1}, 0.35, {startDelay: 0.2});

		var divider = new FlxSprite(STRIPE_W + 20, panelY + 90).makeGraphic(PANEL_W - STRIPE_W - 40, 1, DEEP_ROSE);
		divider.alpha = 0;
		add(divider);
		FlxTween.tween(divider, {alpha: 1}, 0.3, {startDelay: 0.35});

		menuOptions = [
			{label: "REANUDAR", action: resume},
			{label: "REINICIAR", action: restart},
			{label: "OPCIONES",  action: openOptions},
			{label: "SALIR",     action: quit}
		];

		var listTop = panelY + 112;
		for (idx in 0...menuOptions.length)
		{
			var yPos = listTop + idx * ROW_H;

			var bg = new FlxSprite(STRIPE_W + 14, yPos).makeGraphic(PANEL_W - STRIPE_W - 28, ROW_H - 10, DEEP_ROSE);
			bg.alpha = 0;
			add(bg);
			itemBgs.push(bg);

			var mark = new FlxText(STRIPE_W + 26, yPos + 12, 30, ">", 28);
			mark.setFormat(font, 28, HOT_PINK, FlxTextAlign.LEFT);
		mark.updateHitbox();
			mark.alpha = 0;
			add(mark);
			itemMarks.push(mark);

			var txt = new FlxText(STRIPE_W + 58, yPos + 14, bg.width - 60, menuOptions[idx].label, 26);
			txt.setFormat(font, 26, CREAM, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		txt.updateHitbox();
			txt.alpha = 0;
			add(txt);
			items.push(txt);
			itemHl.push(0);
			baseMarkX.push(mark.x);
			baseTxtX.push(txt.x);

			var delay = 0.4 + idx * 0.05;
			FlxTween.tween(bg, {alpha: 0.55}, 0.25, {startDelay: delay});
			FlxTween.tween(mark, {alpha: 1}, 0.25, {startDelay: delay});
			FlxTween.tween(txt, {alpha: 1}, 0.25, {startDelay: delay});
		}

		// Barra de selección: debajo de las filas (los fondos de fila semitransparentes la dejan ver).
		selector = new FlxSprite(STRIPE_W + 14, listTop).makeGraphic(PANEL_W - STRIPE_W - 28, ROW_H - 10, HOT_PINK);
		selector.alpha = 0;
		insert(members.indexOf(itemBgs[0]), selector);
		selY = listTop;

		curSelected = 0;
		new FlxTimer().start(0.4 + menuOptions.length * 0.05 + 0.3, function(_) { introDone = true; changeSelection(0); });

		var path = Paths.music("breakfast");
		if (path != null)
		{
			pauseMusic = new FlxSound().loadEmbedded(path, true, true);
			pauseMusic.volume = 0;
			pauseMusic.play();
			pauseMusic.fadeIn(0.5, 0, 0.7);
			FlxG.sound.list.add(pauseMusic);
		}
	}

	var savedCamFilters:Map<flixel.FlxCamera, Array<openfl.filters.BitmapFilter>> = new Map();

	function applyBackgroundBlur():Void
	{
		blurredCams = [];
		savedCamFilters = new Map();
		var blur = new BlurFilter(6, 6, 1);
		for (cam in FlxG.cameras.list)
		{
			if (cam == cameras[0]) continue;
			try
			{
				var existing:Array<openfl.filters.BitmapFilter> = (cam.filters != null) ? cam.filters.copy() : [];
				savedCamFilters.set(cam, existing);
				cam.filters = existing.concat([blur]);
				blurredCams.push(cam);
			}
			catch (e:Dynamic) {}
		}
	}

	function removeBackgroundBlur():Void
	{
		for (cam in blurredCams)
		{
			if (cam == null) continue;
			var restored = savedCamFilters.exists(cam) ? savedCamFilters.get(cam) : [];
			cam.filters = restored;
		}
		blurredCams = [];
		savedCamFilters = new Map();

		// the in-game shader lives on a separate system (ShaderManager / cam.shader),
		// re-applying here guards against it being dropped by any filter churn above
		if (PlayState.instance != null)
			PlayState.instance.reapplyGameShader();
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);

		// gentle pulse on the title glow — the "heartbeat" signature
		glowPulse += elapsed * 3.2;
		var pulse = 0.7 + 0.3 * Math.sin(glowPulse);
		titleText.color = FlxColor.interpolate(HOT_PINK, BUBBLE_PINK, pulse);

		if (introDone) animateItems(elapsed);

		if (inputCooldown > 0) { inputCooldown -= elapsed; return; }

		if (FlxG.keys.justPressed.UP || FlxG.keys.justPressed.W)
			changeSelection(-1);
		if (FlxG.keys.justPressed.DOWN || FlxG.keys.justPressed.S)
			changeSelection(1);

		if (FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.SPACE)
			selectOption();

		if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.BACKSPACE)
			resume();
	}

	function changeSelection(change:Int):Void
	{
		curSelected = (curSelected + change + items.length) % items.length;

		var snd = chimera.backend.Paths.sound("scrollMenu");
		if (snd != null && change != 0) FlxG.sound.play(snd, 0.3);

		selBump = 1;
		for (i in 0...items.length)
		{
			FlxTween.cancelTweensOf(itemBgs[i]);
			FlxTween.cancelTweensOf(items[i]);
			FlxTween.cancelTweensOf(items[i].scale);
			FlxTween.cancelTweensOf(itemMarks[i]);
		}
	}

	function animateItems(elapsed:Float):Void
	{
		var f:Float = 1 - Math.exp(-elapsed * 18);
		if (selector != null && itemBgs.length > 0)
		{
			// Resorte críticamente amortiguado de más (k=320, d=26): llega rápido con un rebote mínimo.
			var target:Float = itemBgs[curSelected].y;
			var dt:Float = Math.min(elapsed, 1 / 30);
			selVel += (target - selY) * 320 * dt;
			selVel *= Math.exp(-26 * dt);
			selY += selVel * dt;
			selector.y = selY;
			selector.alpha += (0.55 - selector.alpha) * f;
		}
		selBump = Math.max(0, selBump - elapsed * 6);
		for (i in 0...items.length)
		{
			var t:Float = (i == curSelected) ? 1 : 0;
			var hl:Float = itemHl[i] + (t - itemHl[i]) * f;
			if (Math.abs(t - hl) < 0.003) hl = t;
			itemHl[i] = hl;

			var bg = itemBgs[i];
			bg.color = FlxColor.interpolate(DEEP_ROSE, HOT_PINK, hl);
			bg.alpha = 0.35 + 0.3 * hl;
			var txt = items[i];
			txt.color = FlxColor.interpolate(CREAM, FlxColor.WHITE, hl);
			txt.x = baseTxtX[i] + 10 * hl;
			// Pequeño rebote al llegar (seno de 0..1: sube y vuelve sin pasarse)
			var bump:Float = (i == curSelected) ? Math.sin(selBump * Math.PI) * 0.06 : 0;
			txt.scale.set(1 + bump, 1 + bump);
			var mark = itemMarks[i];
			mark.x = baseMarkX[i] - 8 + 8 * hl;
			mark.alpha = 0.25 + 0.75 * hl;
		}
	}

	function selectOption():Void
	{
		menuOptions[curSelected].action();
	}

	function stopPauseMusic():Void
	{
		if (pauseMusic == null) return;
		var snd = pauseMusic;
		pauseMusic = null;
		FlxTween.cancelTweensOf(snd);
		try { snd.stop(); } catch(e:Dynamic) {}
		try { snd.destroy(); } catch(e:Dynamic) {}
	}

	function resume():Void
	{
		stopPauseMusic();
		var inst = PlayState.instance;
		close();
		if (inst != null) inst.resumeAfterPause();

		#if DISCORD_ALLOWED
		if (PlayState.SONG != null)
		{
			var diffName = chimera.backend.CoolUtil.difficultyFromInt(PlayState.storyDifficulty).toUpperCase();
			var weekDisplayName:String = null;
			if (PlayState.isStoryMode)
			{
				var week = chimera.backend.WeekData.getStoryWeek(PlayState.storyWeek);
				if (week != null) weekDisplayName = week.storyName;
			}
			chimera.backend.DiscordClient.setGameplayPresence(PlayState.SONG.song, diffName, PlayState.isStoryMode, weekDisplayName);
		}
		#end
	}

	function restart():Void
	{
		stopPauseMusic();
		var inst = PlayState.instance;
		close();
		if (inst != null) inst.resetSong();
	}

	function openOptions():Void
	{
		stopPauseMusic();
		// Ronda 140: al salir de Opciones se recarga la canción (antes volvía a TitleState)
		OptionsState.onPlayState = true;
		OptionsState.playStateModDir = chimera.backend.ModContext.activeModDir;
		close();
		FlxG.switchState(() -> new OptionsState());
	}

	function quit():Void
	{
		stopPauseMusic();
		var inst = PlayState.instance;
		close();
		// Ronda 118: salir no cuenta como terminar la canción (sin guardar ni ResultsState).
		if (inst != null) inst.exitToMenu();
	}

	override public function destroy():Void
	{
		removeBackgroundBlur();
		stopPauseMusic();
		if (particles != null) particles.destroy();
		super.destroy();
	}
}
