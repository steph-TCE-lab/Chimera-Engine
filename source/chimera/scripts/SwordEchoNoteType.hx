package chimera.scripts;

import flixel.FlxSprite;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.util.FlxTimer;
import chimera.backend.Conductor;
import chimera.states.PlayState;

/**
 * Transcripción nativa del note type con eco de sprite animado (R-VIP-SWORD4.lua, sr2.lua, Sword_VC.lua, ...).
 * Se usa cuando falla la carga del .hx del note type (ver HScriptManager.tryFallbackNoteType).
 */
class SwordEchoNoteType
{
    public var noteTypeName:String;
    public var echoImage:String;
    public var echoAnimPrefix:String;
    public var textureName:String;
    public var offsetX:Float;
    public var offsetY:Float;
    public var instaKillOnMiss:Bool;
    public var shakeOnHit:Bool;

    var echoTimes:Array<Float> = [];
    var nextEchoIdx:Int = 0;
    var echoCount:Int = 0;

    public function new(config:{
        noteTypeName:String,
        echoImage:String,
        echoAnimPrefix:String,
        textureName:String,
        ?offsetX:Float,
        ?offsetY:Float,
        ?instaKillOnMiss:Bool,
        ?shakeOnHit:Bool
    })
    {
        noteTypeName = config.noteTypeName;
        echoImage = config.echoImage;
        echoAnimPrefix = config.echoAnimPrefix;
        textureName = config.textureName;
        offsetX = (config.offsetX != null) ? config.offsetX : -1000;
        offsetY = (config.offsetY != null) ? config.offsetY : -400;
        instaKillOnMiss = (config.instaKillOnMiss != null) ? config.instaKillOnMiss : true;
        shakeOnHit = (config.shakeOnHit != null) ? config.shakeOnHit : true;
    }

    public function onCreate():Void
    {
        var ps = PlayState.instance;
        if (ps == null) return;

        echoTimes = [];
        for (n in ps.unspawnNotes)
        {
            if (n.noteType == noteTypeName)
            {
                echoTimes.push(n.strumTime - 333);
                n.texture = textureName;
            }
        }
        echoTimes.sort(function(a, b) return Std.int(a - b));
        nextEchoIdx = 0;
        echoCount = 0;
    }

    public function onUpdate(elapsed:Float):Void
    {
        var ps = PlayState.instance;
        if (ps == null || ps.boyfriend == null) return;

        var songPos = Conductor.songPosition;
        while (nextEchoIdx < echoTimes.length && songPos >= echoTimes[nextEchoIdx])
        {
            nextEchoIdx++;
            echoCount++;
            spawnEcho();
        }
    }

    function spawnEcho():Void
    {
        var ps = PlayState.instance;
        var bf = ps.boyfriend;

        var randomX = -50 + Math.random() * 200;
        var randomY = -10 + Math.random() * 30;
        var x = bf.x + offsetX + randomX;
        var y = bf.y + offsetY + randomY;

        var spr = new FlxSprite(x, y);
        var atlas = chimera.backend.Paths.getSparrowAtlas(echoImage);
        if (atlas != null) spr.frames = atlas;
        spr.scale.set(1.4, 1.4);
        spr.updateHitbox();
        spr.cameras = [ps.camHUD];

        if (atlas != null)
        {
            spr.animation.addByPrefix("attack", echoAnimPrefix, 24, false);
            spr.animation.play("attack", true);
        }

        ps.add(spr);

        new FlxTimer().start(0.74, function(_) {
            if (spr != null && spr.exists)
            {
                FlxTween.tween(spr, {alpha: 0}, 0.3, {
                    ease: FlxEase.circOut,
                    onComplete: function(_) {
                        ps.remove(spr, true);
                        spr.destroy();
                    }
                });
            }
        });
    }

    public function goodNoteHit(noteType:String):Void
    {
        if (noteType != noteTypeName) return;
        var ps = PlayState.instance;
        if (ps == null || ps.boyfriend == null) return;

        var dodgeUp = Math.random() < 0.5;
        var anim = dodgeUp ? "dodgeUP" : "dodgeDOWN";
        if (ps.boyfriend.hasAnimation(anim))
            ps.boyfriend.playSpecialAnim(anim, true);

        if (shakeOnHit && ps.camGame != null)
            ps.camGame.shake(0.01, 0.2);
    }

    public function noteMiss(noteType:String):Void
    {
        if (noteType != noteTypeName) return;
        var ps = PlayState.instance;
        if (ps == null || ps.boyfriend == null) return;

        if (ps.boyfriend.hasAnimation("hurt"))
            ps.boyfriend.playSpecialAnim("hurt", true);

        if (instaKillOnMiss) ps.health = 0;
    }
}
