package chimera.scripts;

import flixel.FlxCamera;
import flixel.FlxG;
import chimera.backend.LegacyShaderEffects;
import chimera.backend.Paths;
import chimera.states.PlayState;

/**
 * Funciones de scripts de forks de Psych: PlusEngine (changePresence), JS Engine (efectos de shader, cámaras custom,
 * salud máxima, playback speed, changeCursor) y NovaFlare (readJson). Registradas para Lua y HScript.
 */
class CompatApiExtra
{
	public static function register(set:(String, Dynamic)->Void):Void
	{
		set("changePresence", function(?details:Dynamic, ?state:Dynamic, ?smallImageKey:Dynamic, ?hasStartTimestamp:Dynamic, ?endTimestamp:Dynamic):Bool {
			try
			{
				chimera.backend.DiscordClient.setLuaPresence(details != null ? Std.string(details) : null, state != null ? Std.string(state) : null,
					smallImageKey != null ? Std.string(smallImageKey) : null, hasStartTimestamp == true, endTimestamp != null ? num(endTimestamp) : 0, null);
				return true;
			}
			catch (e:Dynamic) { trace('[CompatApiExtra] changePresence: $e'); }
			return false;
		});

		set("getMaxHealth", function():Float { return PlayState.instance != null ? PlayState.instance.maxHealth : 2; });
		set("changeMaxHealth", function(?value:Dynamic) {
			try
			{
				var ps = PlayState.instance;
				if (ps == null) return;
				var v = num(value, 2);
				if (v <= 0) return;
				ps.maxHealth = v;
				if (ps.healthBar != null) ps.healthBar.setRange(0, v);
			}
			catch (e:Dynamic) { trace('[CompatApiExtra] changeMaxHealth: $e'); }
		});

		set("getPlaybackSpeed", function():Float { return PlayState.instance != null ? PlayState.instance.playbackRate : 1.0; });
		set("setPlaybackSpeed", function(?value:Dynamic) {
			if (PlayState.instance != null) PlayState.instance.playbackRate = num(value, 1.0);
		});
		set("addPlaybackSpeed", function(?value:Dynamic) {
			if (PlayState.instance != null) PlayState.instance.playbackRate += num(value);
		});

		// JS Engine: las cámaras custom se guardan en PlayState.variables; getCamera/setObjectCamera las resuelven por nombre.
		set("createCamera", function(cameraName:String, ?config:Dynamic):Bool {
			try
			{
				var ps = PlayState.instance;
				if (ps == null || cameraName == null || StringTools.trim(cameraName) == '') return false;
				if (ps.variables.exists(cameraName)) return false; // JS Engine no pisa una variable existente
				var cam = new FlxCamera();
				if (config != null)
				{
					cam.x = num(Reflect.field(config, "x"));
					cam.y = num(Reflect.field(config, "y"));
					var w = Std.int(num(Reflect.field(config, "width")));
					var h = Std.int(num(Reflect.field(config, "height")));
					if (w > 0) cam.width = w;
					if (h > 0) cam.height = h;
					var z = num(Reflect.field(config, "zoom"));
					if (z > 0) cam.zoom = z;
				}
				cam.bgColor = 0x00000000;
				cam.active = true;
				ps.variables.set(cameraName, cam);
				return true;
			}
			catch (e:Dynamic) { trace('[CompatApiExtra] createCamera("$cameraName"): $e'); }
			return false;
		});
		set("addCamera", function(cameraName:String, ?position:Dynamic, ?defaultDrawTarget:Dynamic) {
			try
			{
				var cam = customCamera(cameraName);
				if (cam == null || FlxG.cameras.list.indexOf(cam) != -1) return;
				if (position != null) FlxG.cameras.insert(cam, Std.int(num(position)), defaultDrawTarget == true);
				else FlxG.cameras.add(cam, defaultDrawTarget == true);
			}
			catch (e:Dynamic) { trace('[CompatApiExtra] addCamera("$cameraName"): $e'); }
		});
		set("removeCamera", function(cameraName:String) {
			try
			{
				var cam = customCamera(cameraName);
				if (cam != null && FlxG.cameras.list.indexOf(cam) != -1) FlxG.cameras.remove(cam, false);
			}
			catch (e:Dynamic) { trace('[CompatApiExtra] removeCamera("$cameraName"): $e'); }
		});

		set("changeCursor", function(?path:String, ?visible:Dynamic, ?loadDefault:Dynamic, ?scale:Dynamic, ?xOffset:Dynamic, ?yOffset:Dynamic) {
			try
			{
				var vis = (visible != false);
				var g = (path != null && path.length > 0) ? Paths.image(path) : null;
				FlxG.mouse.unload();
				if (g != null && g != Paths.getDefaultGraphic() && g.bitmap != null)
					FlxG.mouse.load(g.bitmap, num(scale, 1), Std.int(num(xOffset)), Std.int(num(yOffset)));
				else if (path != null && path.length > 0 && loadDefault != true)
					trace('[CompatApiExtra] changeCursor: no existe la imagen "$path"');
				FlxG.mouse.visible = vis;
			}
			catch (e:Dynamic) { trace('[CompatApiExtra] changeCursor: $e'); }
		});

		// NovaFlare: ruta relativa al mod activo, luego assets/raíz. Devuelve la tabla o nil.
		set("readJson", function(path:String):Dynamic {
			try
			{
				if (path == null || path.length == 0) return null;
				var txt = Paths.getTextFromFile(path);
				if (txt == null && !StringTools.endsWith(path, ".json")) txt = Paths.getTextFromFile(path + ".json");
				if (txt == null) { trace('[CompatApiExtra] readJson: no existe "$path"'); return null; }
				return haxe.Json.parse(txt.split(String.fromCharCode(0xFEFF)).join(""));
			}
			catch (e:Dynamic) { trace('[CompatApiExtra] readJson("$path"): $e'); }
			return null;
		});

		set("addChromaticAbberationEffect", function(camera:String, ?chromeOffset:Dynamic) {
			fx(camera, function() return LegacyShaderEffects.chromatic(num(chromeOffset, 0.005)));
		});
		set("addScanlineEffect", function(camera:String, ?lockAlpha:Dynamic) {
			fx(camera, function() return LegacyShaderEffects.scanline(lockAlpha == true));
		});
		set("addGrainEffect", function(camera:String, ?grainSize:Dynamic, ?lumAmount:Dynamic, ?lockAlpha:Dynamic) {
			fx(camera, function() return LegacyShaderEffects.grain(num(grainSize, 1.6), num(lumAmount, 1), lockAlpha == true));
		});
		set("addTiltshiftEffect", function(camera:String, ?blurAmount:Dynamic, ?center:Dynamic) {
			fx(camera, function() return LegacyShaderEffects.tiltshift(num(blurAmount, 1), num(center, 1)));
		});
		set("addVCREffect", function(camera:String, ?glitchFactor:Dynamic, ?distortion:Dynamic, ?perspectiveOn:Dynamic, ?vignetteMoving:Dynamic) {
			fx(camera, function() return LegacyShaderEffects.vcr(num(glitchFactor, 0), distortion != false, perspectiveOn != false, vignetteMoving != false));
		});
		set("addWiggleEffect", function(camera:String, ?effectType:String, ?waveSpeed:Dynamic, ?waveFrq:Dynamic, ?waveAmp:Dynamic, ?verticalStrength:Dynamic, ?horizontalStrength:Dynamic) {
			fx(camera, function() return LegacyShaderEffects.wiggle(effectType, num(waveSpeed, 0.1), num(waveFrq, 0.1), num(waveAmp, 0.1),
				num(verticalStrength, 1), num(horizontalStrength, 1)));
		});
		set("addGlitchEffect", function(camera:String, ?waveSpeed:Dynamic, ?waveFrq:Dynamic, ?waveAmp:Dynamic) {
			fx(camera, function() return LegacyShaderEffects.glitch(num(waveSpeed, 0.1), num(waveFrq, 0.1), num(waveAmp, 0.1)));
		});
		// JS Engine: mismo efecto con los argumentos en orden inverso (amp, frq, speed)
		set("addGlitchShader", function(camera:String, ?waveAmp:Dynamic, ?waveFrq:Dynamic, ?waveSpeed:Dynamic) {
			fx(camera, function() return LegacyShaderEffects.glitch(num(waveSpeed, 0.1), num(waveFrq, 0.1), num(waveAmp, 0.1)));
		});
		set("addPulseEffect", function(camera:String, ?waveSpeed:Dynamic, ?waveFrq:Dynamic, ?waveAmp:Dynamic) {
			fx(camera, function() return LegacyShaderEffects.pulse(num(waveSpeed, 0.1), num(waveFrq, 0.1), num(waveAmp, 0.1)));
		});
		set("addDistortionEffect", function(camera:String, ?waveSpeed:Dynamic, ?waveFrq:Dynamic, ?waveAmp:Dynamic) {
			fx(camera, function() return LegacyShaderEffects.distortBG(num(waveSpeed, 0.1), num(waveFrq, 0.1), num(waveAmp, 0.1)));
		});
		set("addInvertEffect", function(camera:String, ?lockAlpha:Dynamic) {
			fx(camera, function() return LegacyShaderEffects.invert());
		});
		set("addGreyscaleEffect", function(camera:String) { fx(camera, function() return LegacyShaderEffects.greyscale()); });
		set("addGrayscaleEffect", function(camera:String) { fx(camera, function() return LegacyShaderEffects.greyscale()); });
		set("add3DEffect", function(camera:String, ?xrotation:Dynamic, ?yrotation:Dynamic, ?zrotation:Dynamic, ?depth:Dynamic) {
			fx(camera, function() return LegacyShaderEffects.threeD(num(xrotation), num(yrotation), num(zrotation), num(depth)));
		});
		set("addBloomEffect", function(camera:String, ?intensity:Dynamic, ?blurSize:Dynamic) {
			fx(camera, function() return LegacyShaderEffects.bloom(num(intensity, 0.35), num(blurSize, 1)));
		});
		set("addBlockedGlitchEffect", function(camera:String, ?res:Dynamic, ?time:Dynamic, ?colorMult:Dynamic, ?colorTransform:Dynamic) {
			if (colorTransform == false) return; // JS Engine solo lo agrega con colorTransform=true
			fx(camera, function() return LegacyShaderEffects.blockedGlitch(num(res, 1280), num(time, 1), num(colorMult, 1)));
		});
		set("clearEffects", function(?camera:String) {
			try { LegacyShaderEffects.clear(camera); } catch (e:Dynamic) { trace('[CompatApiExtra] clearEffects: $e'); }
		});
	}

	static function fx(target:String, make:Void->LegacyShaderEffect):Void
	{
		try
		{
			if (!chimera.backend.ClientPrefs.shadersEnabled) return;
			LegacyShaderEffects.add(target != null ? target : "camGame", make());
		}
		catch (e:Dynamic) { trace('[CompatApiExtra] efecto de shader en "$target": $e'); }
	}

	static function customCamera(name:String):FlxCamera
	{
		var ps = PlayState.instance;
		if (ps == null || name == null) return null;
		var v:Dynamic = ps.variables.get(name);
		return (v != null && Std.isOfType(v, FlxCamera)) ? cast v : null;
	}

	static function num(v:Dynamic, def:Float = 0):Float
	{
		if (v == null) return def;
		if (Std.isOfType(v, Float) || Std.isOfType(v, Int)) return cast v;
		var f = Std.parseFloat(Std.string(v));
		return Math.isNaN(f) ? def : f;
	}
}
