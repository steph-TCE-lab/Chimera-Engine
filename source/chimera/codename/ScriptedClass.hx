package chimera.codename;

import flixel.FlxBasic;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import hscript.Expr;
import hscript.Interp;
import hscript.Parser;
import hscript.Tools;

using StringTools;

/**
 * Ronda 88: clases declaradas dentro de scripts de Codename ("class SongItem extends FlxSprite {...}").
 * hscript 2.7 no interpreta clases: se parsean con parseModule y cada método se compila a una función del
 * intérprete con "__self" como primer parámetro. Los identificadores sueltos que son campos (propios o de la
 * clase base) pasan a "__self.campo"; "this" -> __self; "super.m(...)" -> __self.__super_m(...);
 * "super(...)" en el constructor -> __self.__superNew(...). Las instancias son hosts nativos (ScriptedSprite,
 * ScriptedText, ScriptedGroup, ScriptedBasic) que redirigen update/draw/destroy a los métodos del script.
 */
class ScriptedClass
{
    public static function registerAll(interp:Interp, classes:Array<CodenameSyntax.CodenameClassDef>, scriptId:String):Void
    {
        if (classes == null) return;
        for (c in classes)
        {
            try
            {
                var native = NATIVE.get(c.name);
                if (native != null) { interp.variables.set(c.name, native); trace('[ScriptedClass] $scriptId: ${c.name} -> versión nativa'); continue; }
                var def = ScriptedClassDef.build(interp, c);
                if (def != null) interp.variables.set(c.name, def);
            }
            catch (e:Dynamic) { trace('[ScriptedClass] $scriptId: error construyendo clase ${c.name}: $e'); }
        }
    }

    /** Clases de mods que tocan internals privados de flixel: reemplazo nativo equivalente. */
    static final NATIVE:Map<String, Dynamic> = ["VCSongText" => VCSongText];
}

class ScriptedClassDef
{
    public var name:String;
    public var superName:String;
    public var interp:Interp;
    public var fieldInits:Array<{name:String, expr:Expr}> = [];
    public var methods:Map<String, Dynamic> = new Map();
    public var ctor:Dynamic = null;
    /** Ronda 179: clase de script V-Slice (.hxc) -> instancia VSScriptHost en vez de un sprite. */
    public var isVSlice:Bool = false;

    function new() {}

    public static function build(interp:Interp, c:CodenameSyntax.CodenameClassDef, ?vslice:Bool = false):ScriptedClassDef
    {
        var parser = new Parser();
        parser.allowTypes = true;
        parser.allowJSON = true;
        parser.allowMetadata = true;
        var decls = parser.parseModule(c.source);
        var cls:ClassDecl = null;
        for (d in decls) switch (d) { case DClass(cd): cls = cd; default: }
        if (cls == null) return null;
        var def = new ScriptedClassDef();
        def.name = c.name;
        def.superName = c.extend != null ? c.extend : "";
        def.interp = interp;
        def.isVSlice = vslice == true;

        var fieldNames:Map<String, Bool> = new Map();
        for (f in cls.fields) fieldNames.set(f.name, true);
        var hostCls:Class<Dynamic> = def.isVSlice ? chimera.vslice.VSScriptHost : hostClassFor(def.superName);
        for (f in Type.getInstanceFields(hostCls)) fieldNames.set(f, true);
        if (def.isVSlice && chimera.vslice.VSScriptHost.kindFor(def.superName) == "character")
            for (f in chimera.vslice.VSScriptHost.EXTRA_FIELDS) fieldNames.set(f, true);
        fieldNames.remove("new");

        for (f in cls.fields)
        {
            switch (f.kind)
            {
                case KVar(v):
                    def.fieldInits.push({name: f.name, expr: v.expr != null ? rewrite(v.expr, fieldNames, new Map()) : null});
                case KFunction(fn):
                    var locals:Map<String, Bool> = new Map();
                    var args:Array<Argument> = [{name: "__self"}];
                    for (a in fn.args) { args.push(a); locals.set(a.name, true); }
                    var body = rewrite(fn.expr, fieldNames, locals);
                    var efn = Tools.mk(EFunction(args, body, null, null), fn.expr);
                    var compiled:Dynamic = interp.expr(efn);
                    if (f.name == "new") def.ctor = compiled; else def.methods.set(f.name, compiled);
            }
        }
        trace('[ScriptedClass] ${def.name} extends ${def.superName}: ${def.fieldInits.length} campos, ${Lambda.count(def.methods)} métodos');
        return def;
    }

    public static function hostClassFor(superName:String):Class<Dynamic>
    {
        var s = superName != null ? superName.split(".").pop() : "";
        return switch (s)
        {
            case "FlxText" | "FunkinText" | "Alphabet": ScriptedText;
            case "FlxSpriteGroup": ScriptedSpriteGroup;
            case "FlxGroup" | "FlxTypedGroup" | "MusicBeatGroup" | "FlxTypedSpriteGroup": ScriptedGroup;
            case "FlxBasic" | "FlxObject": ScriptedBasic;
            default: ScriptedSprite;
        }
    }

    /** new Clase(args): host nativo + inicializadores de campos + constructor del script. */
    public function create(args:Array<Dynamic>):Dynamic
    {
        var host:Dynamic = isVSlice ? new chimera.vslice.VSScriptHost(this) : switch (hostClassFor(superName))
        {
            case c if (c == ScriptedText): new ScriptedText(this);
            case c if (c == ScriptedSpriteGroup): new ScriptedSpriteGroup(this);
            case c if (c == ScriptedGroup): new ScriptedGroup(this);
            case c if (c == ScriptedBasic): new ScriptedBasic(this);
            default: new ScriptedSprite(this);
        }
        for (fi in fieldInits)
        {
            var v:Dynamic = null;
            if (fi.expr != null)
            {
                try
                {
                    var init = Tools.mk(EFunction([{name: "__self"}], Tools.mk(EReturn(fi.expr), fi.expr), null, null), fi.expr);
                    var f:Dynamic = interp.expr(init);
                    v = Reflect.callMethod(null, f, [host]);
                }
                catch (e:Dynamic) { trace('[ScriptedClass] $name.${fi.name}: $e'); }
            }
            setField(host, fi.name, v);
        }
        if (ctor != null)
        {
            try { Reflect.callMethod(null, ctor, [host].concat(args != null ? args : [])); }
            catch (e:Dynamic) { trace('[ScriptedClass] $name.new: $e'); }
        }
        else if (args != null && args.length > 0)
        {
            try { host.__superNew(args[0], args.length > 1 ? args[1] : null, args.length > 2 ? args[2] : null, args.length > 3 ? args[3] : null, args.length > 4 ? args[4] : null); } catch (e:Dynamic) {}
        }
        return host;
    }

    /** Campo real del host (x, alpha...) o campo propio del script (guardado en __fields). */
    public static function setField(host:Dynamic, name:String, v:Dynamic):Void
    {
        var real = Type.getInstanceFields(Type.getClass(host)).contains(name);
        if (real) { try { Reflect.setProperty(host, name, v); } catch (e:Dynamic) {} }
        else if (Std.isOfType(host, CnEvent.CnDynamicFields)) (cast host : CnEvent.CnDynamicFields).__cnSet(name, v);
    }

    public function callMethod(host:Dynamic, name:String, args:Array<Dynamic>):Dynamic
    {
        var m = methods.get(name);
        if (m == null) return null;
        return Reflect.callMethod(null, m, [host].concat(args));
    }

    public inline function hasMethod(name:String):Bool return methods.exists(name);

    // ---------------------------------------------------------------- reescritura del AST

    static function ident(n:String, like:Expr):Expr return Tools.mk(EIdent(n), like);

    static function rewrite(e:Expr, fields:Map<String, Bool>, locals:Map<String, Bool>):Expr
    {
        if (e == null) return null;
        switch (Tools.expr(e))
        {
            case EIdent(n):
                if (n == "this") return ident("__self", e);
                if (!locals.exists(n) && fields.exists(n)) return Tools.mk(EField(ident("__self", e), n), e);
                return e;
            case ECall(callee, params):
                var ps = [for (p in params) rewrite(p, fields, locals)];
                switch (Tools.expr(callee))
                {
                    case EField(target, m):
                        switch (Tools.expr(target))
                        {
                            case EIdent("super"): return Tools.mk(ECall(Tools.mk(EField(ident("__self", e), "__super_" + m), e), ps), e);
                            default:
                        }
                    case EIdent("super"): return Tools.mk(ECall(Tools.mk(EField(ident("__self", e), "__superNew"), e), ps), e);
                    default:
                }
                return Tools.mk(ECall(rewrite(callee, fields, locals), ps), e);
            case EBlock(list):
                var scope = copy(locals);
                return Tools.mk(EBlock([for (x in list) rewriteInScope(x, fields, scope)]), e);
            case EVar(n, t, init):
                var r = Tools.mk(EVar(n, t, init != null ? rewrite(init, fields, locals) : null), e);
                locals.set(n, true);
                return r;
            case EFunction(args, body, name, ret):
                var scope = copy(locals);
                for (a in args) scope.set(a.name, true);
                if (name != null) locals.set(name, true);
                return Tools.mk(EFunction(args, rewrite(body, fields, scope), name, ret), e);
            case EFor(v, it, body):
                var scope = copy(locals);
                scope.set(v, true);
                return Tools.mk(EFor(v, rewrite(it, fields, locals), rewrite(body, fields, scope)), e);
            case ETry(body, v, t, ecatch):
                var scope = copy(locals);
                scope.set(v, true);
                return Tools.mk(ETry(rewrite(body, fields, locals), v, t, rewrite(ecatch, fields, scope)), e);
            default:
                return Tools.map(e, function(x) return rewrite(x, fields, locals));
        }
    }

    static function rewriteInScope(e:Expr, fields:Map<String, Bool>, scope:Map<String, Bool>):Expr
        return rewrite(e, fields, scope);

    static function copy(m:Map<String, Bool>):Map<String, Bool>
    {
        var c = new Map<String, Bool>();
        for (k in m.keys()) c.set(k, true);
        return c;
    }
}

class ScriptedSprite extends FlxSprite implements CnEvent.CnDynamicFields
{
    public var __def:ScriptedClassDef;
    public var __fields:Map<String, Dynamic> = new Map();
    public function __cnHas(f:String):Bool return __fields.exists(f);
    public function __cnGet(f:String):Dynamic return __fields.get(f);
    public function __cnSet(f:String, v:Dynamic):Dynamic { __fields.set(f, v); return v; }
    public function new(def:ScriptedClassDef) { __def = def; super(); }
    public function __superNew(?x:Float, ?y:Float, ?graphic:Dynamic, ?a:Dynamic, ?b:Dynamic):Void
    {
        this.x = x != null ? x : 0;
        this.y = y != null ? y : 0;
        if (graphic != null) try { loadGraphic(graphic); } catch (e:Dynamic) {}
    }
    override public function update(elapsed:Float):Void
    {
        if (__def != null && __def.hasMethod("update")) __def.callMethod(this, "update", [elapsed]); else super.update(elapsed);
    }
    public function __super_update(elapsed:Float):Void super.update(elapsed);
    override public function draw():Void
    {
        if (__def != null && __def.hasMethod("draw")) __def.callMethod(this, "draw", []); else super.draw();
    }
    public function __super_draw():Void super.draw();
    override public function destroy():Void
    {
        if (__def != null && __def.hasMethod("destroy")) { var d = __def; __def = null; d.callMethod(this, "destroy", []); } else super.destroy();
    }
    public function __super_destroy():Void super.destroy();
}

class ScriptedText extends FlxText implements CnEvent.CnDynamicFields
{
    public var __def:ScriptedClassDef;
    public var __fields:Map<String, Dynamic> = new Map();
    public function __cnHas(f:String):Bool return __fields.exists(f);
    public function __cnGet(f:String):Dynamic return __fields.get(f);
    public function __cnSet(f:String, v:Dynamic):Dynamic { __fields.set(f, v); return v; }
    public function new(def:ScriptedClassDef) { __def = def; super(0, 0, 0, "", 8); }
    public function __superNew(?x:Float, ?y:Float, ?fieldWidth:Float, ?text:String, ?size:Int):Void
    {
        this.x = x != null ? x : 0;
        this.y = y != null ? y : 0;
        if (fieldWidth != null) this.fieldWidth = fieldWidth;
        if (text != null) this.text = text;
        if (size != null) this.size = size;
    }
    override public function update(elapsed:Float):Void
    {
        if (__def != null && __def.hasMethod("update")) __def.callMethod(this, "update", [elapsed]); else super.update(elapsed);
    }
    public function __super_update(elapsed:Float):Void super.update(elapsed);
    override public function draw():Void
    {
        if (__def != null && __def.hasMethod("draw")) __def.callMethod(this, "draw", []); else super.draw();
    }
    public function __super_draw():Void super.draw();
    override public function destroy():Void
    {
        if (__def != null && __def.hasMethod("destroy")) { var d = __def; __def = null; d.callMethod(this, "destroy", []); } else super.destroy();
    }
    public function __super_destroy():Void super.destroy();
}

class ScriptedSpriteGroup extends FlxSpriteGroup implements CnEvent.CnDynamicFields
{
    public var __def:ScriptedClassDef;
    public var __fields:Map<String, Dynamic> = new Map();
    public function __cnHas(f:String):Bool return __fields.exists(f);
    public function __cnGet(f:String):Dynamic return __fields.get(f);
    public function __cnSet(f:String, v:Dynamic):Dynamic { __fields.set(f, v); return v; }
    public function new(def:ScriptedClassDef) { __def = def; super(); }
    public function __superNew(?x:Float, ?y:Float, ?a:Dynamic, ?b:Dynamic, ?c:Dynamic):Void
    {
        this.x = x != null ? x : 0;
        this.y = y != null ? y : 0;
    }
    override public function update(elapsed:Float):Void
    {
        if (__def != null && __def.hasMethod("update")) __def.callMethod(this, "update", [elapsed]); else super.update(elapsed);
    }
    public function __super_update(elapsed:Float):Void super.update(elapsed);
    override public function draw():Void
    {
        if (__def != null && __def.hasMethod("draw")) __def.callMethod(this, "draw", []); else super.draw();
    }
    public function __super_draw():Void super.draw();
    override public function destroy():Void
    {
        if (__def != null && __def.hasMethod("destroy")) { var d = __def; __def = null; d.callMethod(this, "destroy", []); } else super.destroy();
    }
    public function __super_destroy():Void super.destroy();
}

class ScriptedGroup extends FlxTypedGroup<FlxBasic> implements CnEvent.CnDynamicFields
{
    public var __def:ScriptedClassDef;
    public var __fields:Map<String, Dynamic> = new Map();
    public function __cnHas(f:String):Bool return __fields.exists(f);
    public function __cnGet(f:String):Dynamic return __fields.get(f);
    public function __cnSet(f:String, v:Dynamic):Dynamic { __fields.set(f, v); return v; }
    public function new(def:ScriptedClassDef) { __def = def; super(); }
    public function __superNew(?a:Dynamic, ?b:Dynamic, ?c:Dynamic, ?d:Dynamic, ?e:Dynamic):Void {}
    override public function update(elapsed:Float):Void
    {
        if (__def != null && __def.hasMethod("update")) __def.callMethod(this, "update", [elapsed]); else super.update(elapsed);
    }
    public function __super_update(elapsed:Float):Void super.update(elapsed);
    override public function draw():Void
    {
        if (__def != null && __def.hasMethod("draw")) __def.callMethod(this, "draw", []); else super.draw();
    }
    public function __super_draw():Void super.draw();
    override public function destroy():Void
    {
        if (__def != null && __def.hasMethod("destroy")) { var d = __def; __def = null; d.callMethod(this, "destroy", []); } else super.destroy();
    }
    public function __super_destroy():Void super.destroy();
}

class ScriptedBasic extends FlxBasic implements CnEvent.CnDynamicFields
{
    public var __def:ScriptedClassDef;
    public var __fields:Map<String, Dynamic> = new Map();
    public function __cnHas(f:String):Bool return __fields.exists(f);
    public function __cnGet(f:String):Dynamic return __fields.get(f);
    public function __cnSet(f:String, v:Dynamic):Dynamic { __fields.set(f, v); return v; }
    public function new(def:ScriptedClassDef) { __def = def; super(); }
    public function __superNew(?a:Dynamic, ?b:Dynamic, ?c:Dynamic, ?d:Dynamic, ?e:Dynamic):Void {}
    override public function update(elapsed:Float):Void
    {
        if (__def != null && __def.hasMethod("update")) __def.callMethod(this, "update", [elapsed]); else super.update(elapsed);
    }
    public function __super_update(elapsed:Float):Void super.update(elapsed);
    override public function draw():Void
    {
        if (__def != null && __def.hasMethod("draw")) __def.callMethod(this, "draw", []); else super.draw();
    }
    public function __super_draw():Void super.draw();
    override public function destroy():Void
    {
        if (__def != null && __def.hasMethod("destroy")) { var d = __def; __def = null; d.callMethod(this, "destroy", []); } else super.destroy();
    }
    public function __super_destroy():Void super.destroy();
}
