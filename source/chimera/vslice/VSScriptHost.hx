package chimera.vslice;

import chimera.codename.ScriptedClass.ScriptedClassDef;
import chimera.codename.CnEvent.CnDynamicFields;
import chimera.objects.Character;
import chimera.vslice.VSliceApi;

/**
 * Ronda 179: instancia de una clase de script V-Slice (Module, Song, Stage, SongEvent, NoteKind, *Character).
 * Los métodos del script se compilan con ScriptedClassDef (__self = este host). Para personajes el host se
 * "enlaza" al Character de Chimera con el mismo id: holdTimer/playAnimation/... van a ese objeto.
 */
class VSScriptHost implements CnDynamicFields
{
    /** Nombres que el reescritor de ScriptedClass trata como campos (identificadores sueltos -> __self.x). */
    public static final EXTRA_FIELDS:Array<String> = ["holdTimer", "characterId", "characterType", "isPlayer", "animation",
        "x", "y", "alpha", "visible", "shader", "color", "cameraFocusPoint", "noteKind", "noteStyleId", "description", "suffix"];

    public var __def:ScriptedClassDef;
    public var __fields:Map<String, Dynamic> = new Map();
    public var id:String;
    public var priority:Int = 1000;
    public var active:Bool = true;
    /** module | song | stage | event | notekind | character | other */
    public var kind:String;
    public var bound:Character;
    /** El script de personaje reemplaza playAnimation (bfsword: animaciones de muerte). */
    var _inPlayAnim:Bool = false;

    public function new(def:ScriptedClassDef)
    {
        __def = def;
        kind = kindFor(def != null ? def.superName : "");
        id = def != null ? def.name : "?";
    }

    public static function kindFor(superName:String):String
    {
        var s = superName != null ? superName.split(".").pop() : "";
        return switch (s)
        {
            case "Module": "module";
            case "Song": "song";
            case "Stage": "stage";
            case "SongEvent" | "ScriptedSongEvent": "event";
            case "NoteKind" | "ScriptedNoteKind": "notekind";
            case "SparrowCharacter" | "MultiSparrowCharacter" | "AnimateAtlasCharacter" | "PackerCharacter" | "BaseCharacter": "character";
            default: "other";
        };
    }

    public static function isVSliceBase(superName:String):Bool return kindFor(superName) != "other";

    /** super(...) del constructor: Module(id, priority, params), Song(id), NoteKind(noteKind, description, noteStyleId)... */
    public function __superNew(?a:Dynamic, ?b:Dynamic, ?c:Dynamic, ?d:Dynamic, ?e:Dynamic):Void
    {
        if (a != null) id = Std.string(a);
        switch (kind)
        {
            case "module":
                if (b != null && Std.isOfType(b, Int)) priority = b;
            case "notekind":
                __fields.set("noteKind", id);
                if (b != null) __fields.set("description", Std.string(b));
                if (c != null) __fields.set("noteStyleId", Std.string(c));
            case "character":
                __fields.set("characterId", id);
            default:
        }
    }

    // ------------------------------------------------------------ API de script (ModuleHandler.getModule(x).scriptCall...)

    public function scriptCall(name:String, ?args:Array<Dynamic>):Dynamic
    {
        if (__def == null || !__def.hasMethod(name)) return null;
        return __def.callMethod(this, name, args != null ? args : []);
    }
    public function scriptGet(name:String):Dynamic return __fields.get(name);
    public function scriptSet(name:String, v:Dynamic):Dynamic { __fields.set(name, v); return v; }
    public function hasMethod(name:String):Bool return __def != null && __def.hasMethod(name);

    // ------------------------------------------------------------ Stage (add/getDad... dentro de la clase del script)

    public function add(o:Dynamic):Dynamic return VSliceRuntime.stageAdd(o);
    public function remove(o:Dynamic):Dynamic return VSStageProxy.get().remove(o);
    public function getBoyfriend(?pop:Bool):Character return VSStageProxy.get().getBoyfriend();
    public function getDad(?pop:Bool):Character return VSStageProxy.get().getDad();
    public function getGirlfriend(?pop:Bool):Character return VSStageProxy.get().getGirlfriend();
    public function getCharacter(id:String):Character return VSStageProxy.get().getCharacter(id);
    public function getNamedProp(name:String):flixel.FlxSprite return VSStageProxy.get().getNamedProp(name);
    public function addCharacter(token:Dynamic, type:Dynamic):Void VSStageProxy.get().addCharacter(token, type);
    public function refresh():Void VSliceRuntime.refreshZ();

    // ------------------------------------------------------------ Character (enlazado)

    public function playAnimation(name:String, ?restart:Bool = false, ?ignoreOther:Bool = false, ?reversed:Bool = false):Void
    {
        if (bound == null) return;
        // Reemplazo del script (override playAnimation) salvo que venga de su propio super.playAnimation.
        if (!_inPlayAnim && hasMethod("playAnimation"))
        {
            _inPlayAnim = true;
            try { __def.callMethod(this, "playAnimation", [name, restart, ignoreOther, reversed]); }
            catch (e:Dynamic) { VSliceRuntime.reportError(this, "playAnimation", e); }
            _inPlayAnim = false;
            return;
        }
        if (bound != null) bound.playAnim(name, restart == true, reversed == true);
    }
    public function __super_playAnimation(name:String, ?restart:Bool = false, ?ignoreOther:Bool = false, ?reversed:Bool = false):Void
        if (bound != null && name != null) bound.playAnim(name, restart == true, reversed == true);
    public function playSingAnimation(dir:Dynamic, ?miss:Bool = false, ?suffix:String):Void VSliceApi.playSing(bound, dir, miss == true, suffix);
    public function isSinging():Bool
        return bound != null && bound.animation != null && bound.animation.curAnim != null && StringTools.startsWith(bound.animation.curAnim.name, "sing");
    public function dance(?force:Bool):Void if (bound != null) bound.dance();

    // ------------------------------------------------------------ CnDynamicFields

    public function __cnHas(f:String):Bool
        return __fields.exists(f) || StringTools.startsWith(f, "__super_") || bound != null || (__def != null && __def.hasMethod(f));

    public function __cnGet(f:String):Dynamic
    {
        if (__fields.exists(f)) return __fields.get(f);
        if (__def != null && __def.hasMethod(f)) { var self = this; return Reflect.makeVarArgs(function(a:Array<Dynamic>) return __def.callMethod(self, f, a)); }
        // super.onX(...) de las clases base de V-Slice: no hacen nada visible (los eventos los despacha el runtime).
        if (StringTools.startsWith(f, "__super_")) return Reflect.makeVarArgs(function(_) return null);
        if (bound != null)
        {
            var r = VSliceApi.extraGet(bound, f);
            if (r != VSliceApi.NONE) return r;
            return Reflect.getProperty(bound, f);
        }
        return null;
    }

    public function __cnSet(f:String, v:Dynamic):Dynamic
    {
        if (bound != null && !__fields.exists(f) && isCharField(f))
        {
            if (!VSliceApi.extraSet(bound, f, v)) Reflect.setProperty(bound, f, v);
            return v;
        }
        __fields.set(f, v);
        return v;
    }

    static var _charFields:Array<String> = null;
    static function isCharField(f:String):Bool
    {
        if (f == "zIndex") return true;
        if (_charFields == null) _charFields = Type.getInstanceFields(Character);
        return _charFields.contains(f);
    }
}
