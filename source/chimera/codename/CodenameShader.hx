package chimera.codename;

import flixel.addons.display.FlxRuntimeShader;
import openfl.display.BitmapData;
import openfl.display.ShaderInput;
import openfl.display.ShaderParameter;
import chimera.backend.Paths;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/**
 * Ronda 88: FunkinShader / CustomShader de Codename sobre FlxRuntimeShader.
 *  - new FunkinShader(frag, vert): código directo.  new CustomShader(nombre): shaders/<nombre>.frag/.vert del mod.
 *  - hset/hget y acceso directo (shader.iTime = x): el intérprete (CustomInterp.get/set) redirige a los uniforms.
 * El header de FlxGraphicsShader ya declara alpha/colorMultiplier/colorOffset/hasColorTransform (vértice) y
 * hasTransform/hasColorTransform (fragmento); Codename no, así que se quitan esas declaraciones duplicadas.
 */
class CodenameShader extends chimera.backend.ErrorHandledShader.ErrorHandledRuntimeShader
{
    static final VERT_DUPES = ["alpha", "colorMultiplier", "colorOffset", "hasColorTransform"];
    static final FRAG_DUPES = ["hasTransform", "hasColorTransform"];

    public var path:String = "";

    public function new(?frag:String, ?vert:String, ?name:String)
    {
        if (frag != null) frag = dedupe(fixFrag(frag), FRAG_DUPES);
        if (vert != null) vert = dedupe(vert, VERT_DUPES);
        super(name != null ? name : "FunkinShader", frag, vert);
        path = name != null ? name : "";
    }

    /** CustomShader(nombre): lee shaders/<nombre>.frag y .vert del mod activo (y sus content/). */
    public static function custom(name:String, ?glslVersion:Dynamic):CodenameShader
    {
        var frag = read(name, ".frag");
        var vert = read(name, ".vert");
        if (frag == null && vert == null) trace('[CodenameShader] No existe shaders/$name.frag/.vert');
        return new CodenameShader(frag, vert, name);
    }

    public static function read(name:String, ext:String):String
    {
        var p = Paths.modFolderPath("shaders/" + name + ext);
        if (p == null || !FileSystem.exists(p)) return null;
        try { return File.getContent(p); } catch (e:Dynamic) { return null; }
    }

    static function fixFrag(code:String):String
    {
        // Codename acepta fragment shaders sin "#pragma header" (lo agrega su FunkinShader); FlxRuntimeShader lo necesita.
        if (code.indexOf("#pragma header") == -1) code = "#pragma header\n" + code;
        return code;
    }

    static function dedupe(code:String, names:Array<String>):String
    {
        var out = [];
        for (line in code.split("\n"))
        {
            var t = line.trim();
            var skip = false;
            for (n in names)
                if (new EReg("^(attribute|uniform|varying)\\s+\\w+\\s+" + n + "\\s*;", "").match(t)) { skip = true; break; }
            if (!skip) out.push(line);
        }
        return out.join("\n");
    }

    public function hasParam(name:String):Bool
    {
        try { return data != null && Reflect.hasField(data, name); } catch (e:Dynamic) { return false; }
    }

    public function hset(name:String, value:Dynamic):Dynamic
    {
        setParam(this, name, value);
        return value;
    }

    public function hget(name:String):Dynamic
        return getParam(this, name);

    /**
     * Ronda 136: tipo de un campo de ShaderData por NOMBRE DE CLASE, no con Std.isOfType. En el log de VC (TESTED r135)
     * "strength" estaba en data pero setParam devolvía false: Std.isOfType(p, ShaderParameter) falla en este build
     * (probable @:generic de ShaderParameter<T>/ShaderInput<T> en hxcpp -> clases concretas ShaderParameter_Float...).
     * Acceso a .value/.type/.input siempre dinámico (nunca cast a la clase base).
     * Devuelve "input", "param" o "" (desconocido).
     */
    public static function paramKind(p:Dynamic):String
    {
        if (p == null) return "";
        var cn:String = null;
        try { var c = Type.getClass(p); if (c != null) cn = Type.getClassName(c); } catch (e:Dynamic) {}
        if (cn != null)
        {
            if (cn.indexOf("ShaderInput") != -1) return "input";
            if (cn.indexOf("ShaderParameter") != -1) return "param";
        }
        return "";
    }

    /** Asigna un uniform (float/int/bool/vec/mat/sampler) según su tipo. true si existía. */
    public static function setParam(s:FlxRuntimeShader, name:String, value:Dynamic):Bool
    {
        if (s == null) return false;
        var p:Dynamic = null;
        try { p = Reflect.field(s.data, name); } catch (e:Dynamic) { return false; }
        if (p == null) return false;
        var kind = paramKind(p);
        if (kind == "input")
        {
            var bmp:Dynamic = null;
            if (Std.isOfType(value, BitmapData)) bmp = value;
            else if (value != null && Reflect.hasField(value, "bitmap")) bmp = Reflect.field(value, "bitmap");
            try { Reflect.setProperty(p, "input", bmp); } catch (e:Dynamic) { return false; }
            return true;
        }
        if (kind != "param") return false;
        var arr:Array<Dynamic>;
        if (Std.isOfType(value, Array)) arr = cast value;
        else
        {
            var t = "";
            try { t = Std.string(Reflect.getProperty(p, "type")).toLowerCase(); } catch (e:Dynamic) {}
            if (t == "bool") arr = [value == true || (Std.isOfType(value, Float) && value != 0)];
            else if (t == "int") arr = [Std.int(value)];
            else arr = [value == true ? 1.0 : (value == false ? 0.0 : value)];
        }
        try { Reflect.setProperty(p, "value", arr); } catch (e:Dynamic) { return false; }
        return true;
    }

    // Ronda 135: valores asignados a uniforms que el shader no declara (o no se parsearon).
    static var _missing:haxe.ds.ObjectMap<Dynamic, Map<String, Dynamic>> = new haxe.ds.ObjectMap();
    static var _missingWarned:Map<String, Bool> = new Map();

    public static function setMissing(s:FlxRuntimeShader, name:String, value:Dynamic):Void
    {
        var m = _missing.get(s);
        if (m == null) { m = new Map(); _missing.set(s, m); }
        m.set(name, value);
        var sn = Std.isOfType(s, chimera.backend.ErrorHandledShader.ErrorHandledRuntimeShader) ? (cast s : chimera.backend.ErrorHandledShader.ErrorHandledRuntimeShader).shaderName : "?";
        var k = sn + "." + name;
        if (_missingWarned.exists(k)) return;
        _missingWarned.set(k, true);
        var fields:Array<String> = [];
        try { if (s.data != null) fields = Reflect.fields(s.data); } catch (e:Dynamic) {}
        var fragLen = -1;
        try { fragLen = s.glFragmentSource != null ? s.glFragmentSource.length : -1; } catch (e:Dynamic) {}
        trace('[CodenameShader] "$sn": uniform "$name" no existe (se guarda sin error). frag=$fragLen chars, data=[${fields.join(",")}]');
    }

    public static function hasMissing(s:FlxRuntimeShader, name:String):Bool
    {
        var m = _missing.get(s);
        return m != null && m.exists(name);
    }

    public static function getMissing(s:FlxRuntimeShader, name:String):Dynamic
    {
        var m = _missing.get(s);
        return m != null ? m.get(name) : null;
    }

    public static function getParam(s:FlxRuntimeShader, name:String):Dynamic
    {
        if (s == null) return null;
        var p:Dynamic = null;
        try { p = Reflect.field(s.data, name); } catch (e:Dynamic) { return null; }
        if (p == null) return null;
        var kind = paramKind(p);
        if (kind == "input") return Reflect.getProperty(p, "input");
        if (kind != "param") return null;
        var v:Array<Dynamic> = Reflect.getProperty(p, "value");
        if (v == null) return null;
        return (v.length == 1) ? v[0] : v;
    }
}

/** Ronda 88: funkin.backend.shaders.CustomShader(nombre[, versión GLSL]). */
class CnCustomShader extends CodenameShader
{
    public function new(name:String, ?glslVersion:Dynamic)
    {
        super(CodenameShader.read(name, ".frag"), CodenameShader.read(name, ".vert"), name);
    }
}

/** Ronda 88: funkin.backend.shaders.FunkinShader(frag, vert). */
class CnFunkinShader extends CodenameShader
{
    public function new(?frag:String, ?vert:String, ?glslVersion:Dynamic)
    {
        super(frag, vert, "FunkinShader");
    }
}
