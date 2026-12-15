package chimera.codename;

/** Objetos con campos libres para scripts (Haxe 4 no permite "implements Dynamic" fuera de externs). */
interface CnDynamicFields
{
    function __cnHas(f:String):Bool;
    function __cnGet(f:String):Dynamic;
    function __cnSet(f:String, v:Dynamic):Dynamic;
}

/**
 * Evento de script de Codename (CancellableEvent y derivados: NoteHitEvent, StrumCreationEvent, EventGameEvent...).
 * Campos libres + cancel()/preventDefault(); CustomInterp.get/set usa __cnGet/__cnSet.
 */
class CnEvent implements CnDynamicFields
{
    public var cancelled:Bool = false;
    public var animCancelled:Bool = false;
    public var __continueCalls:Bool = true;
    public var data:Dynamic = {};
    public var fields:Map<String, Dynamic> = new Map();

    public function new(?init:Dynamic)
    {
        if (init != null)
            for (f in Reflect.fields(init)) fields.set(f, Reflect.field(init, f));
    }

    public function __cnHas(f:String):Bool return fields.exists(f);
    public function __cnGet(f:String):Dynamic return fields.get(f);
    public function __cnSet(f:String, v:Dynamic):Dynamic { fields.set(f, v); return v; }

    public function get(f:String):Dynamic return fields.get(f);
    public function set(f:String, v:Dynamic):Dynamic { fields.set(f, v); return v; }

    public function cancel(continueCalls:Bool = true):Void
    {
        cancelled = true;
        __continueCalls = continueCalls;
    }
    public function preventDefault(continueCalls:Bool = false):Void cancel(continueCalls);
    public var strumGlowCancelled:Bool = false;
    public function preventStrumGlow():Void strumGlowCancelled = true;
    public function cancelAnim():Void animCancelled = true;
    public function preventAnim():Void animCancelled = true;
    public function stopPropagation():Void __continueCalls = false;

    public function recycle(?init:Dynamic):CnEvent
    {
        cancelled = false; animCancelled = false; strumGlowCancelled = false; __continueCalls = true; data = {};
        fields.clear();
        if (init != null)
            for (f in Reflect.fields(init)) fields.set(f, Reflect.field(init, f));
        return this;
    }
}
