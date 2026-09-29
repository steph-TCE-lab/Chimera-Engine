package chimera.scripts;

import flixel.FlxSprite;
import flixel.FlxG;
import flixel.group.FlxSpriteGroup;
import chimera.backend.Conductor;
import chimera.backend.Paths;
import chimera.states.PlayState;

/**
 * PunchEchoNoteType — transcripción a Haxe nativo de "punchstufflol.hx"
 * (confirmado real: mod Wii-Funkim-bside). El script original falla al
 * cargar como .hx real vía HScriptManager porque declara una clase
 * completa embebida ("class EchoSprite extends FlxSprite {...}"), algo
 * que hscript.Interp no soporta (solo procesa funciones/variables
 * sueltas, no declaraciones de clase) — mismo patrón real y ya conocido
 * que SwordEchoNoteType, pero con lógica lo bastante distinta (2 note
 * types con comportamientos diferentes, timing real basado en
 * comparación directa de Conductor.songPosition en vez de FlxTimer, y un
 * proyectil adicional disparado en un frame específico de la animación)
 * como para requerir su propia clase dedicada en vez de generalizar
 * SwordEchoNoteType.
 *
 * Comportamiento replicado 1:1 del original real:
 *  - onCreatePost: recorre unspawnNotes reales; por cada nota con
 *    noteType "White Punch" o "Purple Punch", agenda un "eco" visual con
 *    su propio timing y offset real.
 *  - White Punch: eco simple con la animación 'punch' de
 *    'Wiik2BSideECHO', offset (-250, -75) real respecto a BF.
 *  - Purple Punch: eco con animación de 'RejectedBSideECHO', y en el
 *    frame real número 8 de esa animación, dispara un proyectil
 *    adicional real (spritesheet 'projectile') que viaja horizontalmente
 *    a velocidad constante hasta autodestruirse al terminar su propia
 *    animación.
 *  - onUpdatePost: revisa cada frame real si algún eco debe volverse
 *    visible y arrancar su animación, según si Conductor.songPosition
 *    real cayó dentro de la ventana [strumTime-animTime, strumTime).
 */
class PunchEchoNoteType
{
    var echos:FlxSpriteGroup;

    public function new() {}

    public function onCreatePost():Void
    {
        if (PlayState.instance == null || PlayState.instance.boyfriendGroup == null) return;

        var bfGroup = PlayState.instance.boyfriendGroup;
        echos = new FlxSpriteGroup(bfGroup.x - 500, bfGroup.y + 250);
        PlayState.instance.add(echos);

        for (note in PlayState.instance.unspawnNotes)
        {
            if (note.noteType == "White Punch")
            {
                var echo = addEcho("Wiik2BSideECHO", "punch", note.strumTime);
                echo.x -= 250;
                echo.y -= 75;
            }
            else if (note.noteType == "Purple Punch")
            {
                var echo = addEcho("RejectedBSideECHO", "echo_punch_final", note.strumTime);
                echo.animTime = 1000 / 3;
                echo.x -= 300;
                echo.animation.onFrameChange.add(function(name:String, frameNumber:Int, frameIndex:Int)
                {
                    if (frameNumber == 8)
                    {
                        var proj = new EchoSprite(echo.x - 2450, echo.y - 850, -1);
                        try { proj.frames = Paths.getSparrowAtlas("projectile"); }
                        catch (e:Dynamic) { return; }
                        proj.animation.addByPrefix("proj", "echo_proj", 24, false);
                        proj.animation.play("proj");
                        proj.velocity.set(5000, 0);
                        echos.add(proj);
                        proj.animation.onFinish.add(function(_) { invalidateEcho(proj); });
                    }
                });
            }
        }
    }

    public function onUpdatePost(elapsed:Float):Void
    {
        if (echos == null) return;
        echos.forEachAlive(function(sprRaw:FlxSprite)
        {
            var echo:EchoSprite = cast sprRaw;
            if (echo.strumTime > 0
                && Math.floor(echo.strumTime) - echo.animTime <= Math.floor(Conductor.songPosition)
                && Math.floor(echo.strumTime) > Math.floor(Conductor.songPosition))
            {
                echo.visible = true;
                echo.animation.play("punch");
            }
        });
    }

    function addEcho(spritesheet:String, prefix:String, strumTime:Float):EchoSprite
    {
        var echo = new EchoSprite(FlxG.random.int(-50, 50), FlxG.random.int(-50, 50), strumTime);
        try { echo.frames = Paths.getSparrowAtlas(spritesheet); }
        catch (e:Dynamic) {}
        echo.animation.addByPrefix("punch", prefix, 24, false);
        echo.visible = false;
        echo.animTime = 1000 - ((((24 - 9) - 2) / 24) * 1000);
        echos.add(echo);
        echo.animation.onFinish.add(function(_) { invalidateEcho(echo); });
        return echo;
    }

    function invalidateEcho(echo:EchoSprite):Void
    {
        echo.kill();
        echos.remove(echo);
        echo.destroy();
    }
}

/**
 * Clase real auxiliar — equivalente exacto de "class EchoSprite extends
 * FlxSprite" del script original, ahora como Haxe nativo compilado real
 * (no embebido en hscript, evitando el error real de parseo).
 */
class EchoSprite extends FlxSprite
{
    public var strumTime:Float = 0.0;
    public var animTime:Float;

    public function new(x:Float, y:Float, _strumTime:Float)
    {
        super(x, y);
        strumTime = _strumTime;
    }
}
