package chimera.core;

import chimera.backend.*;

import flixel.*;
import flixel.util.FlxColor;
import flixel.text.FlxText;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;

class Init extends FlxState
{
	var loadingText:FlxText;
	var loadTimer:Float = 0;
	var currentTask:Int = 0;
	var loadComplete:Bool = false;
	var timeoutTimer:Float = 0;
	var fallbackState:FlxState;

	var loadTasks:Array<{name:String, fn:Void->Void}> = [];

	override public function create():Void
	{
		super.create();
		bgColor = FlxColor.BLACK;

		// Alt+Enter lo intercepta SDL antes de llegar a Haxe: no se puede bloquear, solo revertir. Corre tras cada frame
		// en cualquier state y quita el fullscreen si ClientPrefs.fullscreen es false.
		FlxG.signals.postUpdate.add(function() {
			if (FlxG.fullscreen && !chimera.backend.ClientPrefs.fullscreen)
			{
				FlxG.fullscreen = false;
			}
		});

		var titleText = new FlxText(0, FlxG.height / 2 - 40, FlxG.width, Main.engineName, 48);
		titleText.setFormat(null, 48, FlxColor.WHITE, CENTER);
		add(titleText);

		loadingText = new FlxText(0, FlxG.height / 2 + 30, FlxG.width, "Loading...", 20);
		loadingText.setFormat(null, 20, FlxColor.fromRGB(180, 180, 180), CENTER);
		add(loadingText);

		var versionText = new FlxText(0, FlxG.height - 30, FlxG.width, 'v${Main.engineVersion}', 14);
		versionText.setFormat(null, 14, FlxColor.fromRGB(120, 120, 120), CENTER);
		add(versionText);

		setupLoadTasks();
		timeoutTimer = 0;

		#if DISCORD_ALLOWED
		chimera.backend.DiscordClient.prepare();
		#end
	}

	function setupLoadTasks():Void
	{
		loadTasks = [
			{name: "Loading preferences...", fn: loadPreferences},
			{name: "Creating folders...", fn: ensureFolders},
			{name: "Initializing mods...", fn: initMods},
			{name: "Setting up audio...", fn: setupAudio},
			{name: "Caching core assets...", fn: cacheCore},
			{name: "Preparing engine...", fn: prepareEngine}
		];
	}

	function ensureFolders():Void
	{
		#if sys
		var folders = [
			"assets/custom_notetypes",
			"assets/custom_events",
			"assets/notetypes",
			"assets/events",
			"assets/scripts",
			"assets/shaders",
			"mods"
		];
		for (f in folders)
		{
			try
			{
				if (!sys.FileSystem.exists(f))
				{
					sys.FileSystem.createDirectory(f);
					trace('[Init] Carpeta creada: $f');
				}
			}
			catch(e:Dynamic) { trace('[Init] No se pudo crear $f: $e'); }
		}
		#end
	}

	function loadPreferences():Void
	{
		ClientPrefs.loadPrefs();
        chimera.codename.CnStatics.CnOptions.load();
		FlxG.autoPause = false;
		FlxG.fixedTimestep = false;
		trace("[Init] Preferences loaded");
	}

	function initMods():Void
	{
		#if LUA_ALLOWED
		Mods.loadAllMods();
		#end
		trace("[Init] Mods initialized");
	}

	function setupAudio():Void
	{
		FlxG.sound.muteKeys = [];
		FlxG.sound.volumeDownKeys = [];
		FlxG.sound.volumeUpKeys = [];
		trace("[Init] Audio volume keys disabled");
	}

	function cacheCore():Void
	{
		Paths.image("alphabet");
		Paths.image("healthBar");
		trace("[Init] Core assets cached");
	}

	function prepareEngine():Void
	{
		loadComplete = true;
		trace("[Init] Engine ready, will switch to TitleState");
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);

		timeoutTimer += elapsed;
		if (timeoutTimer > 10 && !loadComplete)
		{
			trace("[Init] Loading timeout! Switching to emergency fallback state.");
			FlxG.switchState(() -> new FlxState());
			return;
		}

		if (currentTask < loadTasks.length)
		{
			loadTimer += elapsed;
			if (loadTimer >= 0.05)
			{
				loadTimer = 0;
				var task = loadTasks[currentTask];
				loadingText.text = task.name;
				try
				{
					task.fn();
				}
				catch (e:Dynamic)
				{
					trace('[Init] ERROR in task ${task.name}: $e');
				}
				currentTask++;
			}
		}
		else if (loadComplete)
		{
			loadComplete = false;
			FlxTween.tween(loadingText, {alpha: 0}, 0.5, {
				onComplete: function(_) {
					trace("[Init] Switching to TitleState");
					try {
						FlxG.switchState(() -> new chimera.states.TitleState());
					} catch(e:Dynamic) {
						trace("[Init] Failed to create TitleState: " + e);
						FlxG.switchState(() -> new FlxState());
					}
				}
			});
		}
	}
}
