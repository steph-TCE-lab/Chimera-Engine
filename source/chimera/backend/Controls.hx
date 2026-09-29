package chimera.backend;

import flixel.FlxG;
import flixel.input.keyboard.FlxKey;
import flixel.input.gamepad.FlxGamepad;
import flixel.input.gamepad.FlxGamepadInputID;

enum abstract Action(String) to String
{
	var NOTE_LEFT   = "note_left";
	var NOTE_DOWN   = "note_down";
	var NOTE_UP     = "note_up";
	var NOTE_RIGHT  = "note_right";
	var UI_LEFT     = "ui_left";
	var UI_DOWN     = "ui_down";
	var UI_UP       = "ui_up";
	var UI_RIGHT    = "ui_right";
	var ACCEPT      = "accept";
	var BACK        = "back";
	var PAUSE       = "pause";
	var RESET       = "reset";
	var SCREENSHOT  = "screenshot";
}

class Controls
{
	static var instance:Controls;

	var keyMap:Map<String, Array<FlxKey>>;
	var gamepadMap:Map<String, Array<FlxGamepadInputID>>;

	public static function getInstance():Controls
	{
		if (instance == null) instance = new Controls();
		return instance;
	}

	function new()
	{
		loadDefaults();
	}

	function loadDefaults():Void
	{
		keyMap = [
			NOTE_LEFT  => [A, LEFT],
			NOTE_DOWN  => [S, DOWN],
			NOTE_UP    => [W, UP],
			NOTE_RIGHT => [D, RIGHT],
			UI_LEFT    => [A, LEFT],
			UI_DOWN    => [S, DOWN],
			UI_UP      => [W, UP],
			UI_RIGHT   => [D, RIGHT],
			ACCEPT     => [ENTER, SPACE],
			BACK       => [ESCAPE, BACKSPACE],
			PAUSE      => [ENTER, ESCAPE],
			RESET      => [R],
			SCREENSHOT => [F3]
		];

		gamepadMap = [
			NOTE_LEFT  => [DPAD_LEFT,  LEFT_STICK_DIGITAL_LEFT],
			NOTE_DOWN  => [DPAD_DOWN,  LEFT_STICK_DIGITAL_DOWN],
			NOTE_UP    => [DPAD_UP,    LEFT_STICK_DIGITAL_UP],
			NOTE_RIGHT => [DPAD_RIGHT, LEFT_STICK_DIGITAL_RIGHT],
			UI_LEFT    => [DPAD_LEFT,  LEFT_STICK_DIGITAL_LEFT],
			UI_DOWN    => [DPAD_DOWN,  LEFT_STICK_DIGITAL_DOWN],
			UI_UP      => [DPAD_UP,    LEFT_STICK_DIGITAL_UP],
			UI_RIGHT   => [DPAD_RIGHT, LEFT_STICK_DIGITAL_RIGHT],
			ACCEPT     => [A, START],
			BACK       => [B],
			PAUSE      => [START],
			RESET      => [BACK]
		];

		syncWithClientPrefs();
	}

	public function syncWithClientPrefs():Void
	{
		if (ClientPrefs.keyBinds == null) return;
		for (action in ClientPrefs.keyBinds.keys())
		{
			var keys = ClientPrefs.keyBinds.get(action);
			if (keys != null && keys.length > 0)
				keyMap.set(action, keys);
		}
	}

	public function justPressed(action:String):Bool
	{
		if (keyboardJustPressed(action)) return true;
		if (gamepadJustPressed(action))  return true;
		return false;
	}

	public function pressed(action:String):Bool
	{
		if (keyboardPressed(action)) return true;
		if (gamepadPressed(action))  return true;
		return false;
	}

	public function justReleased(action:String):Bool
	{
		if (keyboardJustReleased(action)) return true;
		if (gamepadJustReleased(action))  return true;
		return false;
	}

	function keyboardJustPressed(action:String):Bool
	{
		var keys = keyMap.get(action);
		if (keys == null || keys.length == 0) return false;
		return FlxG.keys.anyJustPressed(keys);
	}

	function keyboardPressed(action:String):Bool
	{
		var keys = keyMap.get(action);
		if (keys == null || keys.length == 0) return false;
		return FlxG.keys.anyPressed(keys);
	}

	function keyboardJustReleased(action:String):Bool
	{
		var keys = keyMap.get(action);
		if (keys == null || keys.length == 0) return false;
		return FlxG.keys.anyJustReleased(keys);
	}

	function gamepadJustPressed(action:String):Bool
	{
		var pad:FlxGamepad = FlxG.gamepads.firstActive;
		if (pad == null) return false;
		var btns = gamepadMap.get(action);
		if (btns == null) return false;
		return pad.anyJustPressed(btns);
	}

	function gamepadPressed(action:String):Bool
	{
		var pad:FlxGamepad = FlxG.gamepads.firstActive;
		if (pad == null) return false;
		var btns = gamepadMap.get(action);
		if (btns == null) return false;
		return pad.anyPressed(btns);
	}

	function gamepadJustReleased(action:String):Bool
	{
		var pad:FlxGamepad = FlxG.gamepads.firstActive;
		if (pad == null) return false;
		var btns = gamepadMap.get(action);
		if (btns == null) return false;
		return pad.anyJustReleased(btns);
	}

	public function getKeysForAction(action:String):Array<FlxKey>
	{
		return keyMap.exists(action) ? keyMap.get(action).copy() : [];
	}

	public function setKeysForAction(action:String, keys:Array<FlxKey>):Void
	{
		keyMap.set(action, keys);
	}

	public function getGamepadForAction(action:String):Array<FlxGamepadInputID>
	{
		return gamepadMap.exists(action) ? gamepadMap.get(action).copy() : [];
	}

	public function setGamepadForAction(action:String, buttons:Array<FlxGamepadInputID>):Void
	{
		gamepadMap.set(action, buttons);
	}

	public static function noteLeft():Bool   return getInstance().justPressed(NOTE_LEFT);
	public static function noteDown():Bool   return getInstance().justPressed(NOTE_DOWN);
	public static function noteUp():Bool     return getInstance().justPressed(NOTE_UP);
	public static function noteRight():Bool  return getInstance().justPressed(NOTE_RIGHT);

	public static function noteLeftHeld():Bool  return getInstance().pressed(NOTE_LEFT);
	public static function noteDownHeld():Bool  return getInstance().pressed(NOTE_DOWN);
	public static function noteUpHeld():Bool    return getInstance().pressed(NOTE_UP);
	public static function noteRightHeld():Bool return getInstance().pressed(NOTE_RIGHT);

	public static function uiLeft():Bool     return getInstance().justPressed(UI_LEFT);
	public static function uiDown():Bool     return getInstance().justPressed(UI_DOWN);
	public static function uiUp():Bool       return getInstance().justPressed(UI_UP);
	public static function uiRight():Bool    return getInstance().justPressed(UI_RIGHT);

	public static function accept():Bool     return getInstance().justPressed(ACCEPT);
	public static function back():Bool       return getInstance().justPressed(BACK);
	public static function pause():Bool      return getInstance().justPressed(PAUSE);
	public static function reset():Bool      return getInstance().justPressed(RESET);
}