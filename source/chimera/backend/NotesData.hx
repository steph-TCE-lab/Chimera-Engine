package chimera.backend;

typedef NotesData =
{
    var strumTime:Float;
    var mustPress:Bool;
    var noteData:Int;
    var ?noteType:String;
    var ?isSustainNote:Bool;
    var ?sustainLength:Float;
}