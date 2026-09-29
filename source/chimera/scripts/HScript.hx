package chimera.scripts;

#if HSCRIPT_ALLOWED
import hscript.Parser;
import hscript.Interp;
#end

import chimera.states.PlayState;
import chimera.backend.*;
import flixel.FlxG;

class HScript
{
    #if HSCRIPT_ALLOWED
    public var interp:Interp;
    public var parser:Parser;
    #end

    public var scriptName:String = "";
    public var closed:Bool = false;

    public function new(path:String)
    {
        scriptName = path;
        #if HSCRIPT_ALLOWED
        try
        {
            initScript(path);
        }
        catch(e:Dynamic)
        {
            trace('[HScript] Error inicializando: $e');
            closed = true;
        }
        #else
        closed = true;
        #end
    }

    #if HSCRIPT_ALLOWED
    function initScript(path:String):Void
    {
        parser = new Parser();
        parser.allowJSON = true;
        parser.allowMetadata = true;
        interp = new Interp();

        setDefaultVars();
        try
        {
            var content = sys.io.File.getContent(path);
            var program = parser.parseString(content);
            interp.execute(program);
            call("onCreate", []);
        }
        catch (e)
        {
            trace('HScript Error in $path: $e');
            closed = true;
            interp = null;
            parser = null;
        }
    }

    function setDefaultVars():Void
    {
        interp.variables.set("FlxG",            FlxG);
        interp.variables.set("FlxSprite",       flixel.FlxSprite);
        interp.variables.set("FlxTimer",        flixel.util.FlxTimer);
        interp.variables.set("FlxTween",        flixel.tweens.FlxTween);
        interp.variables.set("FlxEase",         flixel.tweens.FlxEase);
        interp.variables.set("FlxSound",        flixel.sound.FlxSound);
        interp.variables.set("FlxColor", {
            fromRGB: function(r:Int, g:Int, b:Int, a:Int=255) return flixel.util.FlxColor.fromRGB(r, g, b, a),
            fromString: function(str:String) return flixel.util.FlxColor.fromString(str),
            WHITE: 0xFFFFFFFF,
            BLACK: 0xFF000000,
            RED: 0xFFFF0000,
            GREEN: 0xFF00FF00,
            BLUE: 0xFF0000FF,
            YELLOW: 0xFFFFFF00,
            CYAN: 0xFF00FFFF,
            MAGENTA: 0xFFFF00FF,
            TRANSPARENT: 0x00000000
        });
        interp.variables.set("FlxMath",         flixel.math.FlxMath);
        interp.variables.set("FlxSpriteGroup",  flixel.group.FlxSpriteGroup);
        interp.variables.set("Math",            Math);
        interp.variables.set("Std",             Std);
        interp.variables.set("StringTools",     StringTools);
        interp.variables.set("PlayState",       PlayState);
        interp.variables.set("Conductor",       Conductor);
        interp.variables.set("ClientPrefs",     ClientPrefs);
        interp.variables.set("Paths",           Paths);
        interp.variables.set("CoolUtil",        CoolUtil);
        interp.variables.set("game",            PlayState.instance);
        interp.variables.set("addBehindGF",     function(obj:flixel.FlxBasic) { if (PlayState.instance != null) PlayState.instance.addBehindGF(obj); });
        interp.variables.set("addBehindBF",     function(obj:flixel.FlxBasic) { if (PlayState.instance != null) PlayState.instance.addBehindBF(obj); });
        interp.variables.set("addBehindDad",    function(obj:flixel.FlxBasic) { if (PlayState.instance != null) PlayState.instance.addBehindDad(obj); });
        interp.variables.set("engineName",      Main.engineName);
        interp.variables.set("engineVersion",   Main.engineVersion);

        interp.variables.set("import", function(className:String)
        {
            var cls = Type.resolveClass(className);
            if (cls != null)
                interp.variables.set(className.split(".").pop(), cls);
        });
    }

    public function call(func:String, ?args:Array<Dynamic>):Dynamic
    {
        if (closed || interp == null) return null;
        try
        {
            if (!interp.variables.exists(func)) return null;
            var fn:Dynamic = interp.variables.get(func);
            if (fn == null) return null;
            return args == null
                ? Reflect.callMethod(null, fn, [])
                : Reflect.callMethod(null, fn, args);
        }
        catch (e)
        {
            trace('HScript error in $func ($scriptName): $e');
            return null;
        }
    }

    public function set(variable:String, value:Dynamic):Void
    {
        if (closed || interp == null) return;
        interp.variables.set(variable, value);
    }

    public function get(variable:String):Dynamic
    {
        if (closed || interp == null) return null;
        return interp.variables.get(variable);
    }

    public function stop():Void
    {
        closed = true;
        interp = null;
        parser = null;
    }
    #else
    public function new(path:String) { closed = true; }
    public function call(func:String, ?args:Array<Dynamic>):Dynamic return null;
    public function set(variable:String, value:Dynamic):Void {}
    public function get(variable:String):Dynamic return null;
    public function stop():Void { closed = true; }
    #end
}