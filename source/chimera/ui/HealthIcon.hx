package chimera.ui;

import flixel.FlxSprite;
import flixel.FlxG;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.util.FlxColor;
import chimera.backend.Paths;
import chimera.backend.ClientPrefs;
import chimera.backend.ModContext;

class HealthIcon extends FlxSprite
{
    public var char:String = "bf";
    public var isPlayer:Bool = false;
    public var sprTracker:FlxSprite;
    static inline var ICON_SIZE:Int = 150;
    // Escala en reposo tras setGraphicSize(150,150): con frames que no miden 150 px no es 1.0 y bop() vuelve a ella.
    var baseScaleX:Float = 1;
    var baseScaleY:Float = 1;
    // Mod del que se carga el icono. Freeplay mezcla canciones de varios mods y pasa el de cada una;
    // si es null se usa ModContext.activeModDir.
    var iconModDir:String;

    public function new(char:String = "bf", isPlayer:Bool = false, ?modDir:String)
    {
        super();
        this.char = char;
        this.isPlayer = isPlayer;
        this.iconModDir = (modDir != null && modDir.length > 0) ? modDir : ModContext.activeModDir;
        loadIcon(char);
        setGraphicSize(ICON_SIZE, ICON_SIZE);
        updateHitbox();
        baseScaleX = scale.x;
        baseScaleY = scale.y;
        x = isPlayer ? FlxG.width - width - 20 : 20;
        y = 20;
        alpha = 1;
        visible = true;
        cameras = [FlxG.camera];
    }

    // Paths.image() nunca devuelve null: si falta el archivo entrega un placeholder transparente con key
    // "__default", que no cuenta como icono válido.
    static function _validIcon(g:flixel.graphics.FlxGraphic):Bool
    {
        return g != null && g.key != "__default" && g.bitmap != null && g.bitmap.width > 1;
    }

    // Usa Paths.exists porque cada Paths.image() fallido deja un trace de aviso. modDir va explícito: sin él
    // Paths recorre todos los mods instalados y puede devolver el icono de otro mod.
    static function _iconKey(char:String, ?modDir:String):String
    {
        var name:String = 'icons/$char';
        if (!Paths.exists('images/$name.png', modDir)) name = 'icons/icon-$char';
        // Sin icono con ese nombre: se usa el healthicon del personaje (V-Slice healthIcon.id: FINNPHASE1 -> finn).
        if (!Paths.exists('images/$name.png', modDir))
        {
            var alt:String = null;
            try { var d = chimera.objects.Character.getCharacterDataPublic(char); if (d != null) alt = d.healthicon; } catch (e:Dynamic) {}
            if (alt != null && alt.length > 0 && alt != char)
            {
                name = 'icons/$alt';
                if (!Paths.exists('images/$name.png', modDir)) name = 'icons/icon-$alt';
            }
        }
        if (!Paths.exists('images/$name.png', modDir)) name = 'icons/icon-face';
        return name;
    }

    public function loadIcon(char:String):Void
    {
        this.char = char;
        antialiasing = StringTools.endsWith(char, "-pixel") ? false : ClientPrefs.globalAntialiasing;

        var loaded = false;
        var graphic = Paths.image(_iconKey(char, iconModDir), null, iconModDir);

        if (_validIcon(graphic))
        {
            var bw:Int = graphic.bitmap.width;
            var bh:Int = graphic.bitmap.height;
            // Psych: una imagen larga (ancho/alto > 1.5) se corta por la mitad (normal | losing);
            // una casi cuadrada se usa entera.
            var nFrames:Int = ((bh > 0) && (bw / bh > 1.5)) ? 2 : 1;
            // Tiras de 3+ frames cuadrados (ancho múltiplo casi exacto del alto, p. ej. 450x150): un frame por cuadrado.
            // Las largas no cuadradas (259x101 = 2,56) se siguen cortando por la mitad.
            if (bh > 0)
            {
                var ratio:Float = bw / bh;
                var r:Int = Math.round(ratio);
                if (r >= 3 && Math.abs(ratio - r) < 0.08) nFrames = r;
            }
            var frameW:Int = Std.int(Math.floor(bw / nFrames));
            var frameH:Int = bh;
            loadGraphic(graphic, true, frameW, frameH);
            animation.add("idle", [0], 0, false);
            if (nFrames >= 2) animation.add("losing", [1], 0, false);
            if (nFrames >= 3) animation.add("winning", [2], 0, false);
            animation.play("idle");
            loaded = true;
        }

        if (!loaded)
        {
            var color:FlxColor = isPlayer ? FlxColor.BLUE : FlxColor.RED;
            makeGraphic(ICON_SIZE, ICON_SIZE, color);
            animation.add("idle", [0], 0, false);
            animation.play("idle");
            alpha = 1;
            visible = true;
            trace('[HealthIcon] Icono "$char" no encontrado, usando rectángulo de color ${color.toHexString()}');
        }
        updateHitbox();
    }

    public function changeIcon(newChar:String):Void
    {
        if (newChar == null || newChar.length == 0 || newChar == char) return;
        FlxTween.cancelTweensOf(scale); // un bop() en curso terminaría en la escala base del icono anterior
        loadIcon(newChar);
        setGraphicSize(ICON_SIZE, ICON_SIZE);
        updateHitbox();
        baseScaleX = scale.x;
        baseScaleY = scale.y;
    }

    public function setHealthAnim(health:Float, maxHealth:Float):Void
    {
        var ratio = health / maxHealth;
        if (animation.getByName("losing") != null && ratio < 0.2)
            animation.play("losing", false);
        else if (animation.getByName("winning") != null && ratio > 0.8)
            animation.play("winning", false);
        else if (animation.getByName("idle") != null)
            animation.play("idle", false);
    }

    public function bop():Void
    {
        FlxTween.cancelTweensOf(this);
        scale.set(baseScaleX * 1.2, baseScaleY * 1.2);
        FlxTween.tween(scale, {x: baseScaleX, y: baseScaleY}, 0.15, {ease: FlxEase.quadOut});
        angle = isPlayer ? 15 : -15;
        FlxTween.tween(this, {angle: 0}, 0.15, {ease: FlxEase.quadOut});
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        if (sprTracker != null)
            setPosition(sprTracker.x, sprTracker.y);
    }
}