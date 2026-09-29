package chimera.states;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.util.FlxColor;
import chimera.backend.Paths;
import chimera.backend.Conductor;
import chimera.backend.ClientPrefs;
import chimera.objects.Note;

/**
 * ════════════════════════════════════════════════════════════════════
 *  CALIBRACIÓN DE LATENCIA DE AUDIO
 * ════════════════════════════════════════════════════════════════════
 *
 * Compensación de audio-offset: distintos sistemas/dispositivos de audio
 * tienen distinto delay entre "cuándo el motor pide reproducir un sonido"
 * y "cuándo el jugador realmente lo escucha" — esta pantalla deja al
 * jugador ajustar Conductor.offset escuchando un metrónomo simple contra
 * notas cayendo en tiempo real, hasta que se sientan sincronizados.
 *
 * Gap real que esto resuelve: Conductor.offset ya existía en el motor,
 * pero PlayState nunca lo restaba de songPosition — así que aunque un
 * mod o el usuario lo cambiara manualmente, no tenía ningún efecto real
 * en el juego. Se conectó en PlayState.update() y se persiste en
 * ClientPrefs junto con el resto de las opciones.
 */
class LatencyState extends FlxState
{
    var offsetText:FlxText;
    var hintText:FlxText;
    var noteGrp:FlxTypedGroup<Note>;
    var strumLine:FlxSprite;
    var beatPulse:FlxSprite;

    var musicKey:String;
    var lastBeat:Int = -1;

    override public function create():Void
    {
        super.create();
        FlxG.autoPause = false;

        add(new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.fromRGB(20, 16, 30)));

        Conductor.changeBPM(120);

        musicKey = "soundTest";
        var snd = Paths.sound(musicKey);
        if (snd != null) FlxG.sound.playMusic(snd);
        else trace('[LatencyState] No se encontró el sonido "$musicKey" para calibración — probá con otra pista de referencia.');

        strumLine = new FlxSprite(0, 150).makeGraphic(FlxG.width, 4, FlxColor.WHITE);
        add(strumLine);

        beatPulse = new FlxSprite(FlxG.width / 2 - 25, strumLine.y - 25).makeGraphic(50, 50, FlxColor.fromRGB(184, 107, 255));
        add(beatPulse);

        noteGrp = new FlxTypedGroup<Note>();
        add(noteGrp);
        for (i in 0...32)
        {
            var note = new Note(Conductor.crochet * i, 1);
            note.antialiasing = ClientPrefs.globalAntialiasing;
            noteGrp.add(note);
        }

        var font = Paths.font("vcr.ttf");
        if (font == null) font = "_sans";

        var title = new FlxText(0, 30, FlxG.width, "CALIBRACIÓN DE LATENCIA DE AUDIO", 26);
        title.setFormat(font, 26, FlxColor.WHITE, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.fromRGB(70, 20, 110));
        add(title);

        offsetText = new FlxText(0, 200, FlxG.width, "", 22);
        offsetText.setFormat(font, 22, FlxColor.fromRGB(184, 107, 255), FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        add(offsetText);

        hintText = new FlxText(0, FlxG.height - 90, FlxG.width, "", 16);
        hintText.setFormat(font, 16, FlxColor.fromRGB(180, 180, 195), FlxTextAlign.CENTER);
        add(hintText);
        hintText.text =
            "Ajustá el offset hasta que las notas lleguen a la línea EXACTAMENTE cuando suena el golpe del metrónomo.\n" +
            "FLECHAS: ±1ms (SHIFT: ±10ms)   ESPACIO: reiniciar la prueba   ENTER: guardar y salir   ESC: salir sin guardar";

        updateOffsetText();
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        if (FlxG.sound.music != null && FlxG.sound.music.playing)
            Conductor.songPosition = FlxG.sound.music.time - Conductor.offset;
        else
            Conductor.songPosition += elapsed * 1000;

        var multiply:Float = FlxG.keys.pressed.SHIFT ? 10 : 1;

        if (FlxG.keys.justPressed.RIGHT) { Conductor.offset += 1 * multiply; updateOffsetText(); }
        if (FlxG.keys.justPressed.LEFT)  { Conductor.offset -= 1 * multiply; updateOffsetText(); }

        if (FlxG.keys.justPressed.SPACE)
        {
            if (FlxG.sound.music != null) { FlxG.sound.music.stop(); FlxG.sound.music.play(); }
            Conductor.songPosition = 0;
            lastBeat = -1;
            for (n in noteGrp) n.revive();
        }

        if (FlxG.keys.justPressed.ENTER)
        {
            ClientPrefs.saveSettings();
            FlxG.switchState(() -> new chimera.states.OptionsState());
            return;
        }
        if (FlxG.keys.justPressed.ESCAPE)
        {
            FlxG.switchState(() -> new chimera.states.OptionsState());
            return;
        }

        // Pulso visual en cada beat, sincronizado igual que las notas —
        // referencia visual adicional además del audio.
        var curBeat = Math.floor(Conductor.songPosition / Conductor.crochet);
        if (curBeat != lastBeat)
        {
            lastBeat = curBeat;
            beatPulse.scale.set(1.3, 1.3);
        }
        beatPulse.scale.x += (1 - beatPulse.scale.x) * Math.min(1, elapsed * 10);
        beatPulse.scale.y = beatPulse.scale.x;

        noteGrp.forEach(function(n:Note) {
            n.y = strumLine.y - (Conductor.songPosition - n.strumTime) * 0.45;
            n.x = strumLine.x + FlxG.width / 2 - 30;
            if (n.y < strumLine.y - 400) n.kill();
        });
    }

    function updateOffsetText():Void
    {
        var sign = Conductor.offset >= 0 ? "+" : "";
        offsetText.text = 'Offset actual: $sign${Math.round(Conductor.offset)}ms';
    }

    override public function destroy():Void
    {
        if (FlxG.sound.music != null) FlxG.sound.music.stop();
        super.destroy();
    }
}
