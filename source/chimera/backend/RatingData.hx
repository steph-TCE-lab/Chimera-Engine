package chimera.backend;

class RatingData
{
    public var name:String;
    public var score:Int;
    public var healthGain:Float;
    public var hitWindow:Float;
    public var accuracyWeight:Float;
    // Ronda 50: campos de Psych (backend.Rating) leídos por scripts: getProperty('ratingsData[0].hits').
    public var hits:Int = 0;
    public var image:String;
    public var counter:String;
    public var ratingMod:Float;
    public var noteSplash:Bool;

    public function new(name:String, score:Int, healthGain:Float, hitWindow:Float, accuracyWeight:Float = 1.0)
    {
        this.name          = name;
        this.score         = score;
        this.healthGain    = healthGain;
        this.hitWindow     = hitWindow;
        this.accuracyWeight = accuracyWeight;
        this.image         = name;
        this.counter       = name + 's';
        this.ratingMod     = accuracyWeight;
        this.noteSplash    = (name == 'sick');
    }
}