package chimera.scripts;

import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.tweens.FlxTween;
import chimera.objects.Character;
import chimera.states.PlayState;

/**
 * Reimplementación nativa del runHaxeCode de un mod de trail (el motor no evalúa Haxe embebido). Expone trailInit/
 * trailTick/trailRebuild/trailClear a runHaxeFunction. Una instancia por personaje; PlayState llama tick().
 */
class FixRHC
{
    var role:String;
    var container:FlxSpriteGroup;
    var pieces:Array<FlxSprite> = [];
    var idx:Int = 0;
    var srcChar:String = "";
    var lastSeenFrameKey:String = "";
    var timeSinceChange:Float = 0.0;
    var maxPieces:Int = 6;
    var built:Bool = false;

    public function new(role:String, container:FlxSpriteGroup)
    {
        this.role = role;
        this.container = container;
    }

    function getChar():Character
    {
        var ps = PlayState.instance;
        if (ps == null) return null;
        return switch (role)
        {
            case "boyfriend": ps.boyfriend;
            case "dad": ps.dad;
            case "gf": ps.gf;
            default: null;
        };
    }

    // Clave del frame visual actual: detecta cuándo el personaje cambió de pose para no repetir piezas de trail.
    function frameKey(c:Character):String
    {
        if (c == null) return "";
        if (c.animation != null && c.animation.curAnim != null)
        {
            var anim = c.animation.curAnim;
            var frameName = (c.frame != null && c.frame.name != null) ? c.frame.name : "";
            return anim.name + "|" + anim.curFrame + "|" + frameName;
        }
        if (c.frame != null && c.frame.name != null) return c.frame.name;
        return "";
    }

    function hidePiece(front:FlxSprite):Void
    {
        if (front == null) return;
        FlxTween.cancelTweensOf(front);
        front.visible = false;
        front.alpha = 0;
    }

    function findFreeSlot():Int
    {
        var start = idx;
        for (n in 0...maxPieces)
        {
            var i = (start + n) % maxPieces;
            var front = (i < pieces.length) ? pieces[i] : null;
            if (front == null || !front.visible || front.alpha <= 0.01) return i;
        }
        return start;
    }

    public function clearTrail():Void
    {
        for (p in pieces) hidePiece(p);
        idx = 0;
        srcChar = "";
        lastSeenFrameKey = "";
        timeSinceChange = 0.0;
    }

    function placeBehind(front:FlxSprite):Void
    {
        var ps = PlayState.instance;
        if (ps == null || container == null) { if (ps != null) ps.add(front); return; }
        var idxInMembers = ps.members.indexOf(container);
        if (idxInMembers == -1) ps.add(front);
        else
        {
            ps.remove(front, true);
            ps.insert(idxInMembers + 1, front);
        }
    }

    function makePiece():FlxSprite
    {
        var front = new FlxSprite();
        front.visible = false;
        front.alpha = 0;
        return front;
    }

    function syncVisual(front:FlxSprite, c:Character):Void
    {
        if (front.graphic != c.graphic) front.loadGraphic(c.graphic);
        if (front.frames != c.frames) front.frames = c.frames;

        if (c.animation != null && c.animation.curAnim != null)
        {
            var anim = c.animation.curAnim;
            if (front.animation.getByName(anim.name) == null)
                front.animation.addByPrefix(anim.name, anim.name, 1, false);
            front.animation.play(anim.name, true, false, anim.curFrame);
            front.animation.pause();
        }
        if (c.frame != null) front.frame = c.frame;

        front.setPosition(c.drawX(), c.drawY()); // drawX/drawY incluyen globalOffset
        front.scale.set(c.scale.x, c.scale.y);
        front.angle = c.angle;
        front.flipX = c.flipX;
        front.flipY = c.flipY;
        front.antialiasing = c.antialiasing;
        front.color = c.color;
        front.cameras = c.cameras;
        front.scrollFactor.set(c.scrollFactor.x, c.scrollFactor.y);
        front.updateHitbox();
        front.offset.set(c.offset.x, c.offset.y);
        front.origin.set(c.origin.x, c.origin.y);
    }

    function spawn(alpha:Float, life:Float, c:Character):Void
    {
        var slot = findFreeSlot();
        var front = (slot < pieces.length) ? pieces[slot] : null;
        if (front == null) return;

        if (front.visible && front.alpha > 0.01) FlxTween.cancelTweensOf(front);
        syncVisual(front, c);
        front.visible = true;
        front.alpha = alpha;
        FlxTween.tween(front, {alpha: 0}, life, {
            onComplete: function(_) hidePiece(front)
        });
        idx = (slot + 1) % maxPieces;
    }

    public function tick(alpha:Float, life:Float, delay:Float, elapsed:Float):Void
    {
        if (!built) return;

        var c = getChar();
        if (c == null || !c.visible || c.alpha < 0.01) return;

        var key = frameKey(c);
        if (key == "") return;

        var src = c.curCharacter;
        if (srcChar != src)
        {
            clearTrail();
            srcChar = src;
        }

        var time = timeSinceChange + elapsed;
        if (key == lastSeenFrameKey && time < delay)
        {
            timeSinceChange = time;
            return;
        }

        timeSinceChange = 0.0;
        lastSeenFrameKey = key;
        spawn(alpha, life, c);
    }

    public function init(max:Int):Void
    {
        maxPieces = max;
        pieces = [];
        for (i in 0...max)
        {
            var front = makePiece();
            if (PlayState.instance != null) PlayState.instance.add(front);
            placeBehind(front);
            pieces.push(front);
        }
        idx = 0;
        srcChar = "";
        lastSeenFrameKey = "";
        timeSinceChange = 0.0;
        built = true;
    }

    public function rebuild():Void
    {
        clearTrail();
        var c = getChar();
        if (c != null) srcChar = c.curCharacter;
    }

    public function destroy():Void
    {
        for (p in pieces)
        {
            FlxTween.cancelTweensOf(p);
            if (PlayState.instance != null) PlayState.instance.remove(p, true);
            p.destroy();
        }
        pieces = [];
        built = false;
    }
}
