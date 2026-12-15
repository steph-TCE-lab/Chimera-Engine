package chimera.states.editors.modchart;

typedef VisualModchartBlock =
{
    var startMs:Float;
    var durationMs:Float;
    var kind:String;
    var target:String;
    var x:Float;
    var y:Float;
    var value:Float;
    var color:String;
    var easing:String;
    var difficulty:String;
    var alias:String;
    @:optional var shader:String;
    @:optional var uniform:String;
    @:optional var speed:Float;
    @:optional var angle:Float;
    @:optional var size:Float;
    @:optional var life:Float;
    @:optional var colorEnd:String;
}

class VisualModchartDocument
{
    static inline final HISTORY_LIMIT:Int = 40;
    public static inline final BLOCK_LIMIT:Int = 1024;

    public var blocks(default, null):Array<VisualModchartBlock> = [];
    public var version(default, null):Int = 0;
    var past:Array<Array<VisualModchartBlock>> = [];
    var future:Array<Array<VisualModchartBlock>> = [];

    public function new() {}

    public static function empty(kind:String, ms:Float):VisualModchartBlock
    {
        return {
            startMs: ms,
            durationMs: kind == "flash" ? 200 : (kind == "particle" || kind == "bass" || kind == "cameraRelease" || kind == "mirror" || kind == "character" || kind == "animation" ? 0 : 400),
            kind: kind,
            target: switch (kind) { case "shader" | "flash" | "particle" | "camera" | "zoom" | "shake" | "bass" | "roll" | "cameraRelease" | "mirror": "game"; default: "boyfriend"; },
            x: kind == "bass" ? 0.3 : 0, y: 0,
            value: switch (kind) { case "roll": 0; case "particle": 12; case "shake": 0.01; case "bass": 0.035; default: 1; },
            color: "FFFFFF", easing: "linear", difficulty: "", alias: ""
        };
    }

    public static function fromBlocks(source:Array<VisualModchartBlock>):VisualModchartDocument
    {
        var doc = new VisualModchartDocument();
        doc.blocks = source.map(copy);
        return doc;
    }

    public static function copy(block:VisualModchartBlock):VisualModchartBlock return Reflect.copy(block);

    public function add(block:VisualModchartBlock):Int
    {
        if (blocks.length >= BLOCK_LIMIT) return -1;
        remember();
        return insert(block);
    }

    public function replace(index:Int, block:VisualModchartBlock):Int
    {
        if (index < 0 || index >= blocks.length) return -1;
        remember();
        if (blocks[index].startMs == block.startMs)
        {
            blocks[index] = copy(block);
            return index;
        }
        blocks.splice(index, 1);
        return insert(block);
    }

    function insert(block:VisualModchartBlock):Int
    {
        var index = 0;
        while (index < blocks.length && blocks[index].startMs <= block.startMs) index++;
        blocks.insert(index, copy(block));
        return index;
    }

    public function split(index:Int, ms:Float):Int
    {
        if (index < 0 || index >= blocks.length || blocks.length >= BLOCK_LIMIT) return -1;
        var block = blocks[index];
        var end = block.startMs + block.durationMs;
        if (block.durationMs <= 0 || ms <= block.startMs || ms >= end) return -1;
        remember();
        var left = copy(block);
        left.durationMs = ms - block.startMs;
        blocks[index] = left;
        var right = copy(block);
        right.startMs = ms;
        right.durationMs = end - ms;
        return insert(right);
    }

    public function remove(index:Int):Bool
    {
        if (index < 0 || index >= blocks.length) return false;
        remember();
        blocks.splice(index, 1);
        return true;
    }

    function remember():Void
    {
        past.push(blocks.copy());
        if (past.length > HISTORY_LIMIT) past.shift();
        future = [];
        version++;
    }

    public function undo():Bool
    {
        if (past.length == 0) return false;
        future.push(blocks);
        blocks = past.pop();
        version++;
        return true;
    }

    public function redo():Bool
    {
        if (future.length == 0) return false;
        past.push(blocks);
        blocks = future.pop();
        version++;
        return true;
    }
}
