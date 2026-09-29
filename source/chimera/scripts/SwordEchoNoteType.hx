package chimera.scripts;

import flixel.FlxSprite;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.util.FlxTimer;
import chimera.backend.Conductor;
import chimera.states.PlayState;

/**
 * SwordEchoNoteType — transcripción a Haxe nativo del patrón real
 * "note type con eco de sprite animado" visto en múltiples mods casi
 * idénticos: R-VIP-SWORD4.lua, sr2.lua, Sword_VC.lua, SwordRiv.lua,
 * R-VIP-PUNCH3.lua, Sword_Note.lua.
 *
 * Estos scripts fallan al cargar como .hx real vía HScriptManager (uso de
 * construcciones que hscript.Interp no procesa de forma confiable:
 * closures triplemente anidadas con object-literals de tween dentro de
 * callbacks de FlxTimer). En vez de intentar hacer el parser genérico más
 * tolerante a ciegas, se reconoce el patrón por config y se ejecuta como
 * código Haxe compilado real — igual estrategia que FixRHC para
 * runHaxeCode, pero activada automáticamente cuando la carga de un .hx de
 * note type falla (ver HScriptManager.tryFallbackNoteType).
 *
 * Comportamiento replicado 1:1 del original:
 *  - En onCreate: cambia la textura de toda nota de este tipo, y agenda
 *    "ecos" (strumTime - 333ms) para cada una.
 *  - En cada eco: spawnea un sprite animado cerca del boyfriend con
 *    offset aleatorio, reproduce su animación de ataque una vez, y lo
 *    destruye con fade tras 0.74s.
 *  - goodNoteHit: esquiva (dodge arriba/abajo aleatorio) + shake de cámara.
 *  - noteMiss: animación de daño + vida a 0 (instakill, como el original).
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

    // ── onCreate: retextura las notas de este tipo y agenda los ecos ──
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

    // ── onUpdate: dispara los ecos cuya hora ya llegó ──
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

        var randomX = -50 + Math.random() * 200;   // rango real: -50..150
        var randomY = -10 + Math.random() * 30;    // rango real: -10..20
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

    // ── goodNoteHit: esquiva + shake ──
    public function goodNoteHit(noteType:String):Void
    {
        if (noteType != noteTypeName) return;
        var ps = PlayState.instance;
        if (ps == null || ps.boyfriend == null) return;

        var dodgeUp = Math.random() < 0.5;
        var anim = dodgeUp ? "dodgeUP" : "dodgeDOWN";
        if (ps.boyfriend.hasAnimation(anim))
            ps.boyfriend.playAnim(anim, true);
        ps.boyfriend.specialAnim = true;

        if (shakeOnHit && ps.camGame != null)
            ps.camGame.shake(0.01, 0.2);
    }

    // ── noteMiss: daño/instakill ──
    public function noteMiss(noteType:String):Void
    {
        if (noteType != noteTypeName) return;
        var ps = PlayState.instance;
        if (ps == null || ps.boyfriend == null) return;

        if (ps.boyfriend.hasAnimation("hurt"))
            ps.boyfriend.playAnim("hurt", true);
        ps.boyfriend.specialAnim = true;

        if (instaKillOnMiss) ps.health = 0;
    }
}
