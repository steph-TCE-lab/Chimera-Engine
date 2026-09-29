package chimera.backend;

import flixel.input.keyboard.FlxKey;
import flixel.math.FlxMath;
import openfl.system.System;
import sys.FileSystem;
import StringTools;

class CoolUtil
{
	public static function boundTo(value:Float, min:Float, max:Float):Float
	{
		return Math.max(min, Math.min(max, value));
	}

	public static function coolTextFile(path:String):Array<String>
	{
		var daList:Array<String> = [];
		var text = Paths.getTextFromFile(path);
		if (text == null || text.length == 0)
			return daList;

		daList = StringTools.trim(text).split('\n');
		for (i in 0...daList.length)
			daList[i] = StringTools.trim(daList[i]);

		return daList;
	}

	public static function listFromString(string:String):Array<String>
	{
		var daList:Array<String> = [];
		var split = StringTools.trim(string).split('\n');
		for (i in 0...split.length)
		{
			var trimmed = StringTools.trim(split[i]);
			if (trimmed.length > 0)
				daList.push(trimmed);
		}
		return daList;
	}

	public static function numberShorten(num:Int):String
	{
		if (num >= 1000000)
			return FlxMath.roundDecimal(num / 1000000, 1) + "M";
		if (num >= 1000)
			return FlxMath.roundDecimal(num / 1000, 1) + "K";
		return Std.string(num);
	}

	public static function getSavePath():String
	{
		return 'ChimeraEngine';
	}

	public static function flxKeyArrayToIntArray(keys:Array<FlxKey>):Array<Int>
	{
		var arr:Array<Int> = [];
		for (key in keys)
			arr.push(key);
		return arr;
	}

	public static function intArrayToFlxKeyArray(arr:Array<Int>):Array<FlxKey>
	{
		var keys:Array<FlxKey> = [];
		for (i in arr)
			keys.push(cast i);
		return keys;
	}

	public static function getMemoryUsage():Float
	{
		#if cpp
		return cpp.vm.Gc.memInfo(1) / 1024 / 1024;
		#else
		return System.totalMemory / 1024 / 1024;
		#end
	}

	public static function dominantColor(sprite:flixel.FlxSprite):Int
	{
		var countByColor:Map<Int, Int> = [];
		for (col in 0...sprite.frameWidth)
		{
			for (row in 0...sprite.frameHeight)
			{
				var colorOfThisPixel:Int = sprite.pixels.getPixel32(col, row);
				if (colorOfThisPixel != 0)
				{
					if (countByColor.exists(colorOfThisPixel))
						countByColor[colorOfThisPixel]++;
					else
						countByColor[colorOfThisPixel] = 1;
				}
			}
		}
		var maxCount:Int = 0;
		var maxKey:Int = 0;
		countByColor[flixel.util.FlxColor.BLACK] = 0;
		for (key in countByColor.keys())
		{
			if (countByColor[key] >= maxCount)
			{
				maxCount = countByColor[key];
				maxKey = key;
			}
		}
		return maxKey;
	}

	public static function truncateFloat(decimal:Float, precision:Int):Float
	{
		var num = Math.pow(10, precision);
		return Math.round(decimal * num) / num;
	}

	// Ronda 56: dificultades custom (erect, nightmare, soft...). 0/1/2 = easy/normal/hard; 3+ = registro de la
	// sesión. Highscore y el sufijo del chart usan el NOMBRE, así que el índice nunca se guarda en disco.
	static var customDifficulties:Array<String> = [];
	static var difficultyDisplay:Map<String, String> = new Map();
	// Ronda 112: orden de dificultades de la week actual (minúsculas), para el índice estilo Psych.
	static var weekDifficultyOrder:Array<String> = [];

	/**
	 * Ronda 112: Psych `difficulty` (Lua) = posición en la lista de la WEEK, no un índice fijo. Una week con solo
	 * "Hard" da 0 (Chimera daba 2) y "Normal, Hard" da Hard = 1. Scripts como Pibby "GF Sing Alt.lua" preguntan
	 * `difficulty == 2` y tomaban la rama equivocada (textura y animaciones de GF distintas).
	 * Sin lista de week se usa la de Psych por defecto (Easy, Normal, Hard) = índices fijos de Chimera.
	 */
	public static function psychDifficultyIndex(difficulty:Int):Int
	{
		if (weekDifficultyOrder.length == 0) return difficulty;
		var i:Int = weekDifficultyOrder.indexOf(difficultyFromInt(difficulty));
		return (i >= 0) ? i : difficulty;
	}

	public static function difficultyFromInt(difficulty:Int):String
	{
		switch (difficulty)
		{
			case 0: return "easy";
			case 2: return "hard";
			default:
				if (difficulty >= 3 && difficulty - 3 < customDifficulties.length) return customDifficulties[difficulty - 3];
				return "normal";
		}
	}

	public static function difficultyToInt(difficulty:String):Int
	{
		if (difficulty == null) return 1;
		var d:String = StringTools.trim(difficulty).toLowerCase();
		switch (d)
		{
			case "easy": return 0;
			case "hard": return 2;
			case "normal", "": return 1;
			default:
				var i:Int = customDifficulties.indexOf(d);
				if (i == -1) { customDifficulties.push(d); i = customDifficulties.length - 1; }
				return 3 + i;
		}
	}

	/** Psych Difficulty.getString: nombre como lo escribió la week ("Hard", "erect"); sin week: Easy/Normal/Hard o el sufijo. */
	public static function difficultyDisplayName(difficulty:Int):String
	{
		var key:String = difficultyFromInt(difficulty);
		var shown:String = difficultyDisplay.get(key);
		if (shown != null) return shown;
		return switch (key) { case "easy": "Easy"; case "normal": "Normal"; case "hard": "Hard"; default: key; };
	}

	/** Psych Difficulty.loadFromWeek: toma las mayúsculas de "difficulties" de la week ("Easy, Normal, Hard, Erect"). */
	public static function setDifficultyDisplayFromWeek(list:String):Void
	{
		difficultyDisplay = new Map();
		weekDifficultyOrder = [];
		if (list == null) return;
		for (raw in list.split(","))
		{
			var n:String = StringTools.trim(raw);
			if (n.length > 0) { difficultyDisplay.set(n.toLowerCase(), n); weekDifficultyOrder.push(n.toLowerCase()); }
		}
	}

	public static function clamp(val:Float, min:Float, max:Float):Float
		return Math.min(Math.max(val, min), max);

	public static function capitalize(str:String):String
	{
		if (str == null || str.length == 0) return str;
		return str.charAt(0).toUpperCase() + str.substring(1).toLowerCase();
	}

	public static function colorFromString(color:String):flixel.util.FlxColor
	{
		try {
			return flixel.util.FlxColor.fromString(color);
		} catch (e) {
			return flixel.util.FlxColor.WHITE;
		}
	}

	public static function timeFromSeconds(time:Float):String
	{
		var seconds:Int = Math.floor(time % 60);
		var minutes:Int = Math.floor(time / 60);
		return (minutes < 10 ? '0$minutes' : '$minutes') + ':' + (seconds < 10 ? '0$seconds' : '$seconds');
	}

	public static function getDifficultyFilePath(diff:Int):String
	{
		return switch(diff)
		{
			case 0: "-easy";
			case 2: "-hard";
			default:
				var n:String = difficultyFromInt(diff);
				(n == "normal") ? "" : "-" + n;
		};
	}

	public static inline function arrayContains<T>(arr:Array<T>, value:T):Bool
		return arr.indexOf(value) != -1;

	/**
	 * Ronda 67: JSON tolerante, como el tjson que usa Psych para stages. Primero haxe.Json estricto;
	 * si falla, repara lo típico de mods hechos a mano (comas faltantes entre entradas, comas finales,
	 * comentarios // y /* *\/) y reintenta. Si tampoco parsea, relanza el error original.
	 */
	public static function parseJsonLenient(content:String, ?label:String):Dynamic
	{
		try { return haxe.Json.parse(content); }
		catch (e:Dynamic)
		{
			var fixed:String = repairJson(content);
			try
			{
				var r:Dynamic = haxe.Json.parse(fixed);
				trace('[CoolUtil] JSON reparado (comas/comentarios): ${label != null ? label : "?"}');
				return r;
			}
			catch (e2:Dynamic) { throw e; }
		}
	}

	static function repairJson(src:String):String
	{
		var out = new StringBuf();
		var n = src.length;
		var i = 0;
		// true si lo último emitido (sin contar espacios) terminó un valor: string, número, literal, } o ]
		var afterValue = false;
				inline function isWs(c:Int):Bool return c == 32 || c == 9 || c == 10 || c == 13;
		while (i < n)
		{
			var c = StringTools.fastCodeAt(src, i);
			if (isWs(c)) { out.addChar(c); i++; continue; }
			// comentarios
			if (c == "/".code && i + 1 < n)
			{
				var d = StringTools.fastCodeAt(src, i + 1);
				if (d == "/".code) { while (i < n && StringTools.fastCodeAt(src, i) != 10) i++; continue; }
				if (d == "*".code) { var j = src.indexOf("*/", i + 2); i = (j == -1) ? n : j + 2; continue; }
			}
			// coma final: ", }" / ", ]" -> se omite
			if (c == ",".code)
			{
				var j = i + 1;
				while (j < n && isWs(StringTools.fastCodeAt(src, j))) j++;
				if (j < n && (StringTools.fastCodeAt(src, j) == "}".code || StringTools.fastCodeAt(src, j) == "]".code)) { i++; continue; }
				out.addChar(c); i++; afterValue = false; continue;
			}
			var startsValue = (c == '"'.code || c == "{".code || c == "[".code || c == "-".code || (c >= "0".code && c <= "9".code)
				|| c == "t".code || c == "f".code || c == "n".code);
			if (startsValue && afterValue) out.add(",");
			if (c == '"'.code)
			{
				var j = i + 1;
				while (j < n)
				{
					var d = StringTools.fastCodeAt(src, j);
					if (d == "\\".code) { j += 2; continue; }
					j++;
					if (d == '"'.code) break;
				}
				out.add(src.substring(i, j)); i = j; afterValue = true; continue;
			}
			if (c == "-".code || (c >= "0".code && c <= "9".code) || c == "t".code || c == "f".code || c == "n".code)
			{
				var j = i + 1;
				while (j < n)
				{
					var d = StringTools.fastCodeAt(src, j);
					if (isWs(d) || d == ",".code || d == "}".code || d == "]".code || d == ":".code || d == "/".code) break;
					j++;
				}
				out.add(src.substring(i, j)); i = j; afterValue = true; continue;
			}
			// { [ : y cualquier otro símbolo
			out.addChar(c);
			afterValue = (c == "}".code || c == "]".code);
			i++;
		}
		return out.toString();
	}
}
