package chimera.backend;

import openfl.events.UncaughtErrorEvent;
import openfl.Lib;
import sys.io.File;
import sys.FileSystem;
import haxe.io.Path;
import haxe.CallStack;

class CrashHandler
{
	static var initialized:Bool = false;

	public static function init():Void
	{
		if (initialized) return;
		initialized = true;

		#if cpp
		untyped __global__.__hxcpp_set_critical_error_handler(onCriticalError);
		#end

		Lib.current.loaderInfo.uncaughtErrorEvents.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, onUncaughtError);
	}

	// Rate-limit real: sin esto, un error que se repite cada FRAME (no
	// solo una vez) generaba cientos de archivos de crash report por
	// segundo, saturando el disco y congelando el juego por I/O —
	// confirmado real por el usuario: "miles de archivos de crash por
	// segundo" mientras el audio seguía sonando en otro hilo. Ahora solo
	// se guarda un report nuevo cada 2 segundos como máximo,
	// independientemente de cuántas veces se repita el mismo error.
	static var lastSaveTime:Float = 0;
	static inline var MIN_SAVE_INTERVAL:Float = 2.0;

	// Además: si el MISMO mensaje de error se repite muchas veces
	// seguidas (loop real en update()/draw() de algún objeto), se
	// silencia después de las primeras apariciones — el error ya quedó
	// documentado, seguir repitiéndolo miles de veces no aporta nada más
	// y sí sigue generando trabajo (Sys.println, CallStack.toString) que
	// puede contribuir al freeze incluso sin escribir a disco.
	static var lastErrorMsg:String = null;
	static var repeatCount:Int = 0;
	static inline var MAX_REPEATS_LOGGED:Int = 3;

	static function onUncaughtError(e:UncaughtErrorEvent):Void
	{
		e.preventDefault();

		var errMsg = e.error != null ? Std.string(e.error) : "Unknown Error";

		if (errMsg == lastErrorMsg)
		{
			repeatCount++;
			if (repeatCount > MAX_REPEATS_LOGGED) return; // silencio total tras las primeras N repeticiones
		}
		else
		{
			lastErrorMsg = errMsg;
			repeatCount = 1;
		}

		// Ronda 71: pila de la EXCEPCIÓN (donde falló). callStack() solo mostraba el despacho del evento
		// (Stage.__onLimeRender -> EventDispatcher), sin el archivo/línea real del error.
		var stack = CallStack.exceptionStack(true);
		if (stack == null || stack.length == 0) stack = CallStack.callStack();
		var stackStr = CallStack.toString(stack);

		var fullMsg = '[Chimera Engine - Crash Report]\n\nEngine: ${Main.engineName} v${Main.engineVersion}\n\nError: $errMsg\n\nCall Stack:\n$stackStr';

		var now = Date.now().getTime() / 1000;
		if (now - lastSaveTime >= MIN_SAVE_INTERVAL)
		{
			lastSaveTime = now;
			saveCrashReport(fullMsg);
		}

		#if sys
		Sys.println(fullMsg);

		if (errMsg.indexOf("does not have the property") != -1)
		{
			trace('[CrashHandler] Error conocido de propiedad inexistente — continuando sin cerrar el juego (diálogo nativo suprimido con preventDefault).');
			return;
		}

		try
		{
			lime.app.Application.current.window.close();
		}
		catch (ex) {}
		#end
	}

	#if cpp
	static function onCriticalError(msg:String):Void
	{
		var stack = CallStack.exceptionStack();
		var stackStr = CallStack.toString(stack);
		var fullMsg = '[Chimera Engine - Critical Crash]\n\nEngine: ${Main.engineName} v${Main.engineVersion}\n\nError: $msg\n\nCall Stack:\n$stackStr';
		saveCrashReport(fullMsg);
		Sys.println(fullMsg);

		// CRÍTICO: antes esta función solo logueaba y retornaba, dejando
		// que hxcpp siguiera su comportamiento nativo por defecto para el
		// error — que en Windows, para ciertos tipos de error crítico
		// (confirmado con una captura de pantalla real del usuario),
		// dispara un MessageBox nativo del sistema operativo, completamente
		// fuera de nuestro control (no es un diálogo de Flixel/OpenFL, es
		// de Windows mismo). Ese popup nunca pasaba por onUncaughtError
		// (línea de abajo), así que el blindaje de "continuar sin cerrar"
		// para errores conocidos de tipo "does not have the property X"
		// nunca se aplicaba a los que llegaban por ESTE camino.
		//
		// La solución real y documentada (confirmada contra la fuente
		// oficial de Haxe/hxcpp): lanzar el error como excepción real acá
		// lo convierte en una excepción Haxe normal, que SÍ es capturada
		// por onUncaughtError de abajo — unificando ambos caminos de error
		// en un solo punto de control, donde el blindaje ya existente
		// aplica correctamente sin importar de cuál de los 2 handlers
		// vino originalmente.
		throw msg;
	}
	#end

	static function saveCrashReport(content:String):Void
	{
		#if sys
		try
		{
			if (!FileSystem.exists("crash_reports"))
				FileSystem.createDirectory("crash_reports");

			var date = Date.now();
			var fileName = 'crash_reports/crash_${date.getFullYear()}-${date.getMonth()+1}-${date.getDate()}_${date.getHours()}-${date.getMinutes()}-${date.getSeconds()}.txt';

			File.saveContent(fileName, content);
			trace('Crash report saved to: $fileName');
		}
		catch (e)
		{
			trace('Failed to save crash report: $e');
		}
		#end
	}
}
