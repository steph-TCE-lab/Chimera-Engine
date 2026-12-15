package chimera.backend;

import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.addons.display.FlxRuntimeShader;
import openfl.filters.BitmapFilter;
import openfl.filters.ShaderFilter;
import chimera.states.PlayState;

/**
 * Efectos de cámara/sprite para la API Lua de forks de Psych (add*Effect, clearEffects).
 * Los nombres de las funciones y sus parámetros siguen esa API para que los mods funcionen sin cambios;
 * el GLSL de cada efecto es propio de Chimera. update() avanza los uniforms de tiempo.
 */
class LegacyShaderEffects
{
	static var _active:Array<LegacyShaderEffect> = [];

	public static function update(elapsed:Float):Void
	{
		for (e in _active)
			try { e.update(elapsed); } catch (err:Dynamic) {}
	}

	public static function reset():Void
	{
		clearActiveEffects();
	}

	public static function clearActiveEffects():Void
	{
		var current = _active;
		_active = [];
		for (effect in current)
		{
			if (effect == null) continue;
			if (effect.attachedCamera != null && effect.attachedFilter != null && effect.attachedCamera.filters != null)
			{
				var camera = effect.attachedCamera;
				var kept:Array<BitmapFilter> = [];
				for (filter in camera.filters) if (filter != effect.attachedFilter) kept.push(filter);
				camera.filters = kept;
			}
			if (effect.attachedSprite != null && effect.attachedSprite.shader == effect.shader)
				effect.attachedSprite.shader = null;
			effect.attachedCamera = null;
			effect.attachedFilter = null;
			effect.attachedSprite = null;
		}
	}

	public static function add(target:String, effect:LegacyShaderEffect):Bool
	{
		if (effect == null || effect.shader == null) return false;
		if (!ShaderManager.instance.isEnabled()) return false; // Con shaders desactivados no se registra ningún efecto
		var ps = PlayState.instance;
		if (ps == null) return false;
		var cam = cameraFor(target);
		if (cam != null)
		{
			var list:Array<BitmapFilter> = (cam.filters != null) ? cam.filters.copy() : [];
			var filter = new ShaderFilter(effect.shader);
			list.push(filter);
			cam.filters = list;
			effect.attachedCamera = cam;
			effect.attachedFilter = filter;
		}
		else
		{
			var obj:Dynamic = ps.getLuaSprite(target);
			if (obj == null && ps.variables.exists(target)) obj = ps.variables.get(target);
			if (obj == null) try { obj = Reflect.getProperty(ps, target); } catch (e:Dynamic) {}
			if (obj == null || !Std.isOfType(obj, FlxSprite))
			{
				trace('[LegacyShaderEffects] objetivo "$target" no encontrado');
				return false;
			}
			(cast obj : FlxSprite).shader = effect.shader;
			effect.attachedSprite = cast obj;
		}
		effect.target = target;
		_active.push(effect);
		return true;
	}

	/** clearShaderFromCamera: vacía los filtros de la cámara; nombre desconocido -> camGame. */
	public static function clear(target:String):Void
	{
		var ps = PlayState.instance;
		if (ps == null) return;
		var cam = cameraFor(target);
		if (cam == null) cam = ps.camGame;
		if (cam != null) cam.filters = [];
		_active = _active.filter(function(e) return cameraFor(e.target) != cam);
	}

	static function cameraFor(name:String):FlxCamera
	{
		var ps = PlayState.instance;
		if (ps == null || name == null) return null;
		var key = StringTools.trim(name).toLowerCase();
		if (key == "camhud" || key == "hud") return ps.camHUD;
		if (key == "camother" || key == "other") return ps.camOther;
		if (key == "camgame" || key == "game") return ps.camGame;
		var v:Dynamic = ps.variables.get(name);
		return (v != null && Std.isOfType(v, FlxCamera)) ? cast v : null;
	}

	public static function chromatic(offset:Float):LegacyShaderEffect
	{
		var e = new LegacyShaderEffect(CHROMATIC);
		e.f("uShiftR", offset); e.f("uShiftG", 0); e.f("uShiftB", -offset);
		return e;
	}

	public static function scanline(lockAlpha:Bool):LegacyShaderEffect
	{
		var e = new LegacyShaderEffect(SCANLINE);
		e.b("uKeepAlpha", lockAlpha);
		return e;
	}

	public static function grain(grainSize:Float, lumAmount:Float, lockAlpha:Bool):LegacyShaderEffect
	{
		var e = new LegacyShaderEffect(GRAIN, "uTime", FlxG.random.float(0, 8));
		e.f("uGrainSize", grainSize); e.f("uLumaAmount", lumAmount); e.b("uKeepAlpha", lockAlpha);
		return e;
	}

	public static function tiltshift(blurAmount:Float, center:Float):LegacyShaderEffect
	{
		var e = new LegacyShaderEffect(TILTSHIFT);
		e.f("uBlur", blurAmount); e.f("uFocus", center);
		return e;
	}

	public static function vcr(glitchFactor:Float, distortion:Bool, perspectiveOn:Bool, vignetteMoving:Bool):LegacyShaderEffect
	{
		var e = new LegacyShaderEffect(VCR, "uTime");
		e.b("uVignette", true); e.b("uCurve", perspectiveOn); e.b("uDistort", distortion);
		e.b("uScanlines", true); e.b("uVignetteMove", vignetteMoving); e.f("uGlitch", glitchFactor);
		e.update(0);
		return e;
	}

	public static function wiggle(type:String, waveSpeed:Float, waveFrq:Float, waveAmp:Float, verticalStrength:Float, horizontalStrength:Float):LegacyShaderEffect
	{
		var e = new LegacyShaderEffect(WIGGLE, "uTime");
		var t = (type == null ? "" : type).toLowerCase();
		t = StringTools.replace(StringTools.replace(StringTools.trim(t), "_", ""), "-", "");
		var mode = switch (t)
		{
			case "wavy": 1;
			case "horizontal" | "heatwavehorizontal": 2;
			case "vertical" | "heatwavevertical": 3;
			case "flag": 4;
			case "both" | "heatwaveboth": 5;
			default: 0;
		};
		e.i("uMode", mode); e.f("uSpeed", waveSpeed); e.f("uFreq", waveFrq); e.f("uAmp", waveAmp);
		e.f("uStrV", verticalStrength); e.f("uStrH", horizontalStrength);
		return e;
	}

	public static function glitch(waveSpeed:Float, waveFrq:Float, waveAmp:Float):LegacyShaderEffect
	{
		var e = new LegacyShaderEffect(GLITCH, "uTime");
		e.f("uSpeed", waveSpeed); e.f("uFreq", waveFrq); e.f("uAmp", waveAmp);
		return e;
	}

	public static function distortBG(waveSpeed:Float, waveFrq:Float, waveAmp:Float):LegacyShaderEffect
	{
		var e = new LegacyShaderEffect(DISTORT_BG, "uTime");
		e.f("uSpeed", waveSpeed); e.f("uFreq", waveFrq); e.f("uAmp", waveAmp);
		return e;
	}

	public static function pulse(waveSpeed:Float, waveFrq:Float, waveAmp:Float):LegacyShaderEffect
	{
		var e = new LegacyShaderEffect(PULSE, "uTime");
		e.f("uSpeed", waveSpeed); e.f("uFreq", waveFrq); e.f("uAmp", waveAmp);
		return e;
	}

	public static function invert():LegacyShaderEffect return new LegacyShaderEffect(INVERT);

	public static function greyscale():LegacyShaderEffect return new LegacyShaderEffect(GREYSCALE);

	public static function threeD(xrot:Float, yrot:Float, zrot:Float, depth:Float):LegacyShaderEffect
	{
		var e = new LegacyShaderEffect(THREE_D);
		e.f("uRotX", xrot); e.f("uRotY", yrot); e.f("uRotZ", zrot); e.f("uDepth", depth);
		return e;
	}

	public static function bloom(intensity:Float, blurSize:Float):LegacyShaderEffect
	{
		var e = new LegacyShaderEffect(BLOOM);
		e.f("uRadius", blurSize / 512.0); e.f("uStrength", intensity);
		return e;
	}

	public static function blockedGlitch(res:Float, time:Float, colorMult:Float):LegacyShaderEffect
	{
		var e = new LegacyShaderEffect(BLOCKED_GLITCH, "uTime", time);
		e.f("uBands", 64);
		e.f("uSplit", (colorMult > 0) ? colorMult : 1.0);
		return e;
	}

	// ---------------------------------------------------------------------------------------------
	// GLSL propio. Todos usan flixel_texture2D para respetar alpha y colorTransform del sprite.
	// ---------------------------------------------------------------------------------------------

	static final CHROMATIC:String = "
		#pragma header
		uniform float uShiftR;
		uniform float uShiftG;
		uniform float uShiftB;

		void main()
		{
			vec2 uv = openfl_TextureCoordv;
			vec4 base = flixel_texture2D(bitmap, uv);
			base.r = flixel_texture2D(bitmap, vec2(uv.x - uShiftR, uv.y)).r;
			base.g = flixel_texture2D(bitmap, vec2(uv.x - uShiftG, uv.y)).g;
			base.b = flixel_texture2D(bitmap, vec2(uv.x - uShiftB, uv.y)).b;
			gl_FragColor = base;
		}
	";

	static final SCANLINE:String = "
		#pragma header
		uniform bool uKeepAlpha;

		void main()
		{
			vec4 src = flixel_texture2D(bitmap, openfl_TextureCoordv);
			float row = floor(openfl_TextureCoordv.y * openfl_TextureSize.y);
			bool dark = fract(row * 0.5) < 0.25;
			gl_FragColor = dark ? vec4(0.0, 0.0, 0.0, uKeepAlpha ? src.a : 1.0) : src;
		}
	";

	static final TILTSHIFT:String = "
		#pragma header
		uniform float uBlur;
		uniform float uFocus;

		void main()
		{
			vec2 uv = openfl_TextureCoordv;
			float band = uv.y * uFocus * 2.0 - 1.0;
			vec2 stepUV = vec2(0.004 * band * band * uBlur);
			vec4 acc = vec4(0.0);
			float total = 0.0;
			for (int ix = -1; ix <= 1; ix++)
			{
				for (int iy = -1; iy <= 1; iy++)
				{
					float w = (ix == 0 && iy == 0) ? 2.0 : ((ix == 0 || iy == 0) ? 1.5 : 1.0);
					acc += flixel_texture2D(bitmap, uv + vec2(float(ix), float(iy)) * stepUV) * w;
					total += w;
				}
			}
			gl_FragColor = acc / total;
		}
	";

	static final GREYSCALE:String = "
		#pragma header

		void main()
		{
			vec4 src = flixel_texture2D(bitmap, openfl_TextureCoordv);
			float luma = dot(src.rgb, vec3(0.2126, 0.7152, 0.0722));
			gl_FragColor = vec4(luma, luma, luma, src.a);
		}
	";

	static final GRAIN:String = "
		#pragma header
		uniform float uTime;
		uniform float uGrainSize;
		uniform float uLumaAmount;
		uniform bool uKeepAlpha;

		float cell(vec2 p, float seed)
		{
			return fract(sin(dot(vec3(p, seed), vec3(41.37, 289.11, 17.93))) * 24634.6345);
		}

		float smoothNoise(vec2 p, float seed)
		{
			vec2 i = floor(p);
			vec2 f = fract(p);
			f = f * f * (3.0 - 2.0 * f);
			float bottom = mix(cell(i, seed), cell(i + vec2(1.0, 0.0), seed), f.x);
			float top = mix(cell(i + vec2(0.0, 1.0), seed), cell(i + vec2(1.0, 1.0), seed), f.x);
			return mix(bottom, top, f.y) * 2.0 - 1.0;
		}

		void main()
		{
			vec2 uv = openfl_TextureCoordv;
			vec4 src = flixel_texture2D(bitmap, uv);
			vec2 cellPos = uv * openfl_TextureSize / max(uGrainSize, 0.05);
			float seed = floor(uTime * 24.0);
			float n = smoothNoise(cellPos, seed) * 0.7 + smoothNoise(cellPos * 2.03 + 7.1, seed + 3.0) * 0.3;
			float luma = dot(src.rgb, vec3(0.2126, 0.7152, 0.0722));
			float shadowWeight = mix(1.0, 1.0 - smoothstep(0.15, 0.95, luma), clamp(uLumaAmount, 0.0, 1.0));
			float alpha = uKeepAlpha ? src.a : 1.0;
			vec3 col = clamp(src.rgb + n * 0.05 * shadowWeight, 0.0, alpha);
			gl_FragColor = vec4(col, alpha);
		}
	";

	static final VCR:String = "
		#pragma header
		uniform float uTime;
		uniform bool uVignette;
		uniform bool uCurve;
		uniform bool uDistort;
		uniform bool uScanlines;
		uniform bool uVignetteMove;
		uniform float uGlitch;

		float rnd(float x)
		{
			return fract(sin(x * 91.345) * 47453.5453);
		}

		vec2 bend(vec2 uv)
		{
			vec2 c = uv * 2.0 - 1.0;
			c *= 1.0 + vec2(c.y * c.y * 0.045, c.x * c.x * 0.065);
			c *= 0.96;
			return c * 0.5 + 0.5;
		}

		vec2 tracking(vec2 uv)
		{
			float bar = fract(uTime * 0.23);
			float near = exp(-pow((uv.y - bar) * 14.0, 2.0));
			float burst = step(0.7, rnd(floor(uTime * 4.0)));
			uv.x += sin(uv.y * 38.0 + uTime * 9.0) * 0.006 * near * (0.4 + burst) * uGlitch;
			float jump = step(0.93, rnd(floor(uTime * 2.0) + 11.0)) * rnd(floor(uTime * 30.0)) * 0.08;
			uv.y = fract(uv.y + jump * uGlitch);
			return uv;
		}

		vec3 grab(vec2 uv)
		{
			return vec3(
				flixel_texture2D(bitmap, uv + vec2(0.0015, 0.0)).r,
				flixel_texture2D(bitmap, uv).g,
				flixel_texture2D(bitmap, uv - vec2(0.0015, 0.0)).b);
		}

		void main()
		{
			vec2 uv = openfl_TextureCoordv;
			if (uCurve) uv = bend(uv);
			if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0)
			{
				gl_FragColor = vec4(0.0);
				return;
			}
			vec2 look = uDistort ? tracking(uv) : uv;
			vec3 col = grab(look);
			col += grab(look + vec2(0.012, -0.01)) * 0.06;
			col = col * 0.92 + 0.04;
			col = mix(col, col * col, 0.35);
			if (uScanlines)
				col *= 0.9 + 0.1 * sin(uv.y * openfl_TextureSize.y * 1.5708);
			if (uVignette)
			{
				float edge = 16.0 * uv.x * uv.y * (1.0 - uv.x) * (1.0 - uv.y);
				float strength = uVignetteMove ? 0.3 + 0.07 * sin(uTime * 2.1 + sin(uTime * 4.7)) : 0.3;
				col *= pow(edge, strength);
			}
			col += (rnd(dot(floor(uv * openfl_TextureSize * 0.5), vec2(1.0, 157.0)) + floor(uTime * 20.0)) - 0.5) * 0.04;
			gl_FragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
		}
	";

	static final THREE_D:String = "
		#pragma header
		uniform float uRotX;
		uniform float uRotY;
		uniform float uRotZ;
		uniform float uDepth;

		mat3 rotation(vec3 a)
		{
			float cx = cos(a.x); float sx = sin(a.x);
			float cy = cos(a.y); float sy = sin(a.y);
			float cz = cos(a.z); float sz = sin(a.z);
			mat3 rx = mat3(1.0, 0.0, 0.0,  0.0, cx, sx,  0.0, -sx, cx);
			mat3 ry = mat3(cy, 0.0, -sy,  0.0, 1.0, 0.0,  sy, 0.0, cy);
			mat3 rz = mat3(cz, sz, 0.0,  -sz, cz, 0.0,  0.0, 0.0, 1.0);
			return rz * ry * rx;
		}

		void main()
		{
			float aspect = openfl_TextureSize.x / max(openfl_TextureSize.y, 1.0);
			vec2 screen = openfl_TextureCoordv * 2.0 - 1.0;
			vec3 ray = normalize(vec3(screen.x * aspect, screen.y, 1.0));

			mat3 r = rotation(vec3(uRotX, uRotY, uRotZ));
			vec3 axisX = r * vec3(aspect, 0.0, 0.0);
			vec3 axisY = r * vec3(0.0, 1.0, 0.0);
			vec3 normal = normalize(cross(axisX, axisY));
			vec3 center = vec3(0.0, 0.0, 0.5 + uDepth);

			float facing = dot(normal, ray);
			if (abs(facing) < 0.0005) { gl_FragColor = vec4(0.0); return; }
			vec3 local = ray * (dot(normal, center) / facing) - center;
			vec2 uv = vec2(dot(local, axisX) / dot(axisX, axisX), dot(local, axisY) / dot(axisY, axisY)) + 0.5;

			if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) gl_FragColor = vec4(0.0);
			else gl_FragColor = flixel_texture2D(bitmap, uv);
		}
	";

	static final BLOOM:String = "
		#pragma header
		uniform float uStrength;
		uniform float uRadius;

		void main()
		{
			vec2 uv = openfl_TextureCoordv;
			vec4 glow = vec4(0.0);
			float total = 0.0;
			for (int i = -4; i <= 4; i++)
			{
				float d = float(i);
				float w = exp(-d * d / 7.0);
				glow += flixel_texture2D(bitmap, uv + vec2(d * uRadius, 0.0)) * w;
				glow += flixel_texture2D(bitmap, uv + vec2(0.0, d * uRadius)) * w;
				total += w;
			}
			gl_FragColor = flixel_texture2D(bitmap, uv) + (glow / total) * uStrength;
		}
	";

	static final GLITCH:String = "
		#pragma header
		uniform float uTime;
		uniform float uSpeed;
		uniform float uFreq;
		uniform float uAmp;

		void main()
		{
			vec2 uv = openfl_TextureCoordv;
			float phase = uTime * uSpeed;
			float tear = 0.5 + 0.5 * sin(phase * 0.37 + uv.y * 3.0);
			uv.x += sin(uv.y * uFreq + phase) * uAmp * tear;
			uv.y += sin(uv.x * uFreq - phase) * uAmp * 0.5;
			gl_FragColor = flixel_texture2D(bitmap, uv);
		}
	";

	static final INVERT:String = "
		#pragma header

		void main()
		{
			vec4 src = flixel_texture2D(bitmap, openfl_TextureCoordv);
			gl_FragColor = vec4(src.a - src.rgb, src.a);
		}
	";

	static final DISTORT_BG:String = "
		#pragma header
		uniform float uTime;
		uniform float uSpeed;
		uniform float uFreq;
		uniform float uAmp;

		void main()
		{
			vec2 uv = openfl_TextureCoordv;
			float phase = uTime * uSpeed;
			vec2 warped = uv + vec2(sin(uv.x * uFreq + phase), sin(uv.y * uFreq - phase)) * uAmp;
			vec4 front = flixel_texture2D(bitmap, uv);
			float shadow = flixel_texture2D(bitmap, warped).a;
			gl_FragColor = front + vec4(0.0, 0.0, 0.0, shadow * (1.0 - front.a));
		}
	";

	static final BLOCKED_GLITCH:String = "
		#pragma header
		uniform float uTime;
		uniform float uBands;
		uniform float uSplit;

		float rowNoise(float row, float tick)
		{
			return fract(sin(row * 12.731 + tick * 78.117) * 31871.214) * 2.0 - 1.0;
		}

		void main()
		{
			vec2 uv = openfl_TextureCoordv;
			float shift = rowNoise(floor(uv.y * uBands), floor(uTime * 18.0)) * 0.03;
			vec4 src = flixel_texture2D(bitmap, uv);
			src.r = flixel_texture2D(bitmap, uv + vec2(shift, 0.0)).r;
			src.g = flixel_texture2D(bitmap, uv + vec2(shift * 0.2 * uSplit, 0.0)).g;
			src.b = flixel_texture2D(bitmap, uv - vec2(shift * 0.5 * uSplit, 0.0)).b;
			gl_FragColor = src;
		}
	";

	static final WIGGLE:String = "
		#pragma header
		uniform float uTime;
		uniform int uMode;
		uniform float uSpeed;
		uniform float uFreq;
		uniform float uAmp;
		uniform float uStrV;
		uniform float uStrH;

		void main()
		{
			vec2 uv = openfl_TextureCoordv;
			vec2 shift = vec2(0.0);
			float phase = uTime * uSpeed;
			if (uMode == 0)
				shift.x = sin(uv.y * uFreq + phase) * uAmp;
			else if (uMode == 1)
				shift.y = sin(uv.x * uFreq + phase) * uAmp;
			else if (uMode == 2)
				shift.x = sin(uv.x * uFreq + phase) * uAmp;
			else if (uMode == 3)
				shift.y = sin(uv.y * uFreq + phase) * uAmp;
			else if (uMode == 4)
			{
				float pole = clamp(uv.x, 0.0, 1.0);
				shift.y = sin(uv.x * uFreq - phase) * uAmp * pole;
				shift.x = cos(uv.y * uFreq * 0.5 - phase) * uAmp * 0.5 * pole;
			}
			else if (uMode == 5)
			{
				shift.x = sin(uv.x * uFreq * uStrH + phase * uStrH) * uAmp * uStrH;
				shift.y = sin(uv.y * uFreq * uStrV + phase * uStrV) * uAmp * uStrV;
			}
			gl_FragColor = flixel_texture2D(bitmap, uv + shift);
		}
	";

	static final PULSE:String = "
		#pragma header
		uniform float uTime;
		uniform float uSpeed;
		uniform float uFreq;
		uniform float uAmp;

		void main()
		{
			vec4 src = flixel_texture2D(bitmap, openfl_TextureCoordv);
			if (uAmp > 0.0 && src.a > 0.0)
			{
				vec3 straight = src.rgb / src.a;
				vec3 wave = 0.5 + 0.5 * sin(straight * vec3(uFreq, uFreq * 2.0, uFreq * 0.5) * 6.2832
					+ uTime * uSpeed * vec3(1.0, 0.5, 0.33));
				straight = mix(straight, wave, clamp(uAmp * uAmp, 0.0, 1.0));
				src.rgb = straight * src.a;
			}
			gl_FragColor = src;
		}
	";
}

class LegacyShaderEffect
{
	public var shader(default, null):FlxRuntimeShader;
	public var target:String = null;
	public var timeScale:Float = 1;
	public var resolutionUniform:String = null;
	public var attachedCamera:FlxCamera;
	public var attachedSprite:FlxSprite;
	public var attachedFilter:ShaderFilter;
	var _timeUniform:String;
	var _time:Float;

	public function new(source:String, ?timeUniform:String, startTime:Float = 0)
	{
		try
		{
			var handled = new ErrorHandledShader.ErrorHandledRuntimeShader("LegacyShaderEffect", source);
			handled.onError = function(error:Dynamic) trace('[LegacyShaderEffects] Fallo GLSL: $error');
			shader = handled;
		}
		catch (e:Dynamic)
		{
			trace('[LegacyShaderEffects] Error creando shader: $e');
			shader = null;
		}
		_timeUniform = timeUniform;
		_time = startTime;
		if (shader != null && _timeUniform != null) f(_timeUniform, _time);
	}

	public function update(elapsed:Float):Void
	{
		if (shader != null && _timeUniform != null)
		{
			_time += elapsed * timeScale;
			f(_timeUniform, _time);
		}
		if (shader != null && resolutionUniform != null)
			try { shader.setFloatArray(resolutionUniform, [1.0 * FlxG.stage.stageWidth, 1.0 * FlxG.stage.stageHeight, 0.0]); } catch (e:Dynamic) {}
	}

	public function f(name:String, v:Float):Void { try { shader.setFloat(name, v); } catch (e:Dynamic) {} }
	public function b(name:String, v:Bool):Void { try { shader.setBool(name, v); } catch (e:Dynamic) {} }
	public function i(name:String, v:Int):Void { try { shader.setInt(name, v); } catch (e:Dynamic) {} }
}
