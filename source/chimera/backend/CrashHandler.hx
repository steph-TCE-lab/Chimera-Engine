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
	static var sessionMarker:String = "crash_reports/session_active.txt";
	static var lastCheckpointTime:Float = 0;
	static var sessionStart:String = "";

	public static function init():Void
	{
		if (initialized) return;
		initialized = true;

		#if cpp
		untyped __global__.__hxcpp_set_critical_error_handler(onCriticalError);
		#end

		Lib.current.loaderInfo.uncaughtErrorEvents.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, onUncaughtError);
		beginSession();
		try
		{
			lime.app.Application.current.window.onClose.add(function() finishSession());
		}
		catch (e:Dynamic) {}
	}

	static function beginSession():Void
	{
		#if sys
		try
		{
			if (!FileSystem.exists("crash_reports")) FileSystem.createDirectory("crash_reports");
			sessionStart = Date.now().toString();
			if (FileSystem.exists(sessionMarker))
			{
				var previous = File.getContent(sessionMarker);
				saveCrashReport('[Chimera Engine - Sesión interrumpida]\n\nEngine: ${Main.engineName} v${Main.engineVersion}\n\n'
					+ 'El proceso anterior no registró un cierre normal ni un error Haxe capturable. Puede haber sido un bloqueo, cierre forzado o corte de energía.\n\nÚltimo punto guardado:\n$previous');
			}
			File.saveContent(sessionMarker, 'Inicio: $sessionStart\nÚltimo punto: aplicación iniciada; aún no hay checkpoint de gameplay.');
			lastCheckpointTime = haxe.Timer.stamp();
		}
		catch (e:Dynamic) { trace('[CrashHandler] No se pudo iniciar el marcador de sesión: $e'); }
		#end
	}

	/** Guarda como máximo cada 2 s para que un bloqueo posterior deje un punto de diagnóstico reciente. */
	public static function checkpoint(context:String):Void
	{
		#if sys
		var now = haxe.Timer.stamp();
		if (now - lastCheckpointTime < 2.0) return;
		lastCheckpointTime = now;
		try
		{
			if (!FileSystem.exists("crash_reports")) FileSystem.createDirectory("crash_reports");
			File.saveContent(sessionMarker, 'Inicio: $sessionStart\nÚltimo punto: $context');
		}
		catch (e:Dynamic) { trace('[CrashHandler] No se pudo guardar checkpoint: $e'); }
		#end
	}

	static function finishSession():Void
	{
		#if sys
		try
		{
			if (FileSystem.exists(sessionMarker)) FileSystem.deleteFile(sessionMarker);
		}
		catch (e:Dynamic) {}
		#end
	}

	// Máximo un crash report cada 2 s: un error repetido cada frame saturaría el disco y congelaría el juego por I/O.
	static var lastSaveTime:Float = 0;
	static inline var MIN_SAVE_INTERVAL:Float = 2.0;

	static var lastErrorMsg:String = null;
	static var repeatCount:Int = 0;
	static inline var MAX_REPEATS_LOGGED:Int = 3;
	static var handledFaultKeys:Map<String, Bool> = new Map();
	static var handledFaultReports:Int = 0;
	static inline var MAX_HANDLED_FAULT_REPORTS:Int = 16;

	/** Registra excepciones que el juego atrapó y de las que siguió ejecutándose, sin etiquetarlas como cierres. */
	public static function reportHandledFault(source:String, error:Dynamic, ?context:String):Void
	{
		#if sys
		var message = error != null ? Std.string(error) : "Unknown Error";
		var reportKey = source + "\n" + message;
		if (handledFaultKeys.exists(reportKey) || handledFaultReports >= MAX_HANDLED_FAULT_REPORTS) return;
		handledFaultKeys.set(reportKey, true);
		handledFaultReports++;

		var stack = CallStack.exceptionStack(true);
		if (stack == null || stack.length == 0) stack = CallStack.callStack();
		var fullMsg = '[Chimera Engine - Error recuperado]\n\nEngine: ${Main.engineName} v${Main.engineVersion}\n\n'
			+ 'Origen: $source\nError: $message\n'
			+ (context != null && context.length > 0 ? 'Contexto: $context\n' : '')
			+ '\nCall Stack:\n' + CallStack.toString(stack);

		try
		{
			if (!FileSystem.exists("crash_reports")) FileSystem.createDirectory("crash_reports");
			var date = Date.now();
			var fileName = 'crash_reports/recovered_${date.getFullYear()}-${date.getMonth()+1}-${date.getDate()}_${date.getHours()}-${date.getMinutes()}-${date.getSeconds()}_${handledFaultReports}.txt';
			File.saveContent(fileName, fullMsg);
			trace('[CrashHandler] Error recuperado registrado: $fileName');
		}
		catch (e:Dynamic) { trace('[CrashHandler] No se pudo guardar el error recuperado: $e'); }
		#end
	}

	static function onUncaughtError(e:UncaughtErrorEvent):Void
	{
		e.preventDefault();

		var errMsg = e.error != null ? Std.string(e.error) : "Unknown Error";

		if (errMsg == lastErrorMsg)
		{
			repeatCount++;
			if (repeatCount > MAX_REPEATS_LOGGED) return;
		}
		else
		{
			lastErrorMsg = errMsg;
			repeatCount = 1;
		}

		// exceptionStack da el archivo/línea donde falló; callStack() solo muestra el despacho del evento
		// (Stage.__onLimeRender -> EventDispatcher).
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
		finishSession();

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
		finishSession();
		Sys.println(fullMsg);

		// Lanzarlo como excepción Haxe lleva el error a onUncaughtError. Si solo se retorna, hxcpp usa su manejo nativo,
		// que en Windows puede abrir un MessageBox del sistema.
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
