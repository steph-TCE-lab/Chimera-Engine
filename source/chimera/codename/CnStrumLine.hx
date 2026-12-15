package chimera.codename;

import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.math.FlxPoint;
import flixel.sound.FlxSound;
import flixel.util.FlxSignal.FlxTypedSignal;
import chimera.objects.Character;
import chimera.objects.Note;
import chimera.objects.StrumNote;
import chimera.states.PlayState;

/**
 * StrumLine de Codename sobre opponentStrums/playerStrums. Es un contenedor: no se agrega al state y sus
 * members son los StrumNote del motor.
 */
class CnStrumLine extends FlxTypedGroup<StrumNote>
{
    public var altAnim:Bool = false;
    public var characters:Array<Character> = [];
    public var cpu:Bool = true;
    public var opponentSide:Bool = true;
    public var strumScale:Float = 1;
    public var strumAnimPrefix:Array<String> = ["left", "down", "up", "right"];
    public var startingPos:FlxPoint = FlxPoint.get();
    public var notes:CnNoteGroup;
    public var vocals:FlxSound;
    public var data:Dynamic = null;
    public var onNoteDelete:FlxTypedSignal<Dynamic->Void> = new FlxTypedSignal<Dynamic->Void>();
    public var onHit:FlxTypedSignal<Dynamic->Void> = new FlxTypedSignal<Dynamic->Void>();
    public var onMiss:FlxTypedSignal<Dynamic->Void> = new FlxTypedSignal<Dynamic->Void>();
    public var extra:Map<String, Dynamic> = new Map();
    /** 0 jugador, 1 oponente, 2 gf (lado en el que Chimera dibuja sus notas). */
    public var side:Int = 1;

    public function new(id:Int, side:Int)
    {
        super();
        ID = id;
        this.side = side;
        opponentSide = side != 0;
        cpu = side != 0;
        notes = new CnNoteGroup(this);
        vocals = new FlxSound();
    }

    public function syncStrums(src:FlxTypedGroup<StrumNote>):Void
    {
        if (src == null) return;
        if (members.length != src.members.length || (members.length > 0 && members[0] != src.members[0]))
        {
            clear();
            for (s in src.members) if (s != null) add(s);
        }
        for (i in 0...members.length) if (members[i] != null) members[i].ID = members[i].noteData;
        if (members.length > 0 && members[0] != null) startingPos.set(members[0].x, members[0].y);
    }

    public function generateStrums(?amount:Int):Void
    {
        var ps = PlayState.instance;
        if (ps == null) return;
        ps.regenerateCodenameStrums(side, amount != null ? amount : members.length);
        syncStrums(side == 0 ? ps.playerStrums : ps.opponentStrums);
        if (CnScriptPack.current != null && CnScriptPack.current.postCreated)
            CnScriptPack.current.strumCreationLine(this);
    }

    /** Codename StrumLine.deleteNote: la nota deja de contar (sin miss). */
    public function deleteNote(n:Note):Void
    {
        if (n == null) return;
        n.ignoreNote = true;
        n.visible = false;
        n.active = false;
        onNoteDelete.dispatch(new CnEvent({note: n}));
    }

    public function getStrum(id:Int):StrumNote
        return (id >= 0 && id < members.length) ? members[id] : null;

    /** No destruye los StrumNote: pertenecen al motor. */
    override public function destroy():Void
    {
        clear();
        super.destroy();
    }
}

class CnNoteGroup
{
    public var limit:Float = 1500;
    var line:CnStrumLine;

    public function new(line:CnStrumLine) this.line = line;

    function belongs(n:Note):Bool
    {
        if (n == null || !n.exists) return false;
        if (line.side == 0) return n.mustPress;
        if (line.side == 2) return !n.mustPress && n.gfNote;
        return !n.mustPress && !n.gfNote;
    }

    public var members(get, never):Array<Note>;
    function get_members():Array<Note>
    {
        var ps = PlayState.instance;
        if (ps == null || ps.notes == null) return [];
        return [for (n in ps.notes.members) if (belongs(n)) n];
    }

    public var length(get, never):Int;
    function get_length():Int return members.length;

    public function forEach(fn:Note->Void, recursive:Bool = false):Void
        for (n in members) fn(n);

    public function forEachAlive(fn:Note->Void, recursive:Bool = false):Void
        for (n in members) if (n.alive) fn(n);

    public function forEachExists(fn:Note->Void, recursive:Bool = false):Void
        for (n in members) fn(n);

    public function iterator():Iterator<Note> return members.iterator();
}
