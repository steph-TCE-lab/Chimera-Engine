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
    // Escala "en reposo" tras setGraphicSize(150,150): con frames que no miden 150 px no es 1.0 y bop()
    // debe volver a ella (antes volvía a 1.0 y el icono saltaba a su tamaño nativo tras el primer beat).
    var baseScaleX:Float = 1;
    var baseScaleY:Float = 1;
    // Bug real reportado por el usuario: "los iconos se mezclan entre
    // mods activos (visto en freeplay y posiblemente en playstate)".
    // FreeplayState real arma UNA lista combinada con canciones de
    // VARIOS mods a la vez (WeekData.weeksList agrega semanas de todos
    // los mods habilitados) -- ModContext.activeModDir (un solo valor
    // global) no alcanza ahí, cada fila necesita el modDir REAL de SU
    // propia canción. iconModDir guarda ese valor explícito cuando se
    // pasa (Freeplay: song.modDir); si no se pasa (PlayState, un solo
    // mod activo real durante gameplay), cae a ModContext.activeModDir.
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

    // ---------- MODIFICADO: mejor visibilidad y trazabilidad ----------
    // Sesión 10: resolución de archivo y recorte de frames como Psych (HealthIcon.changeIcon):
    // 'icons/<char>' -> 'icons/icon-<char>' -> 'icons/icon-face'; nº de frames = round(ancho/alto)
    // (1 idle, 2 idle+losing, 3 +winning) con frame de ancho/nFrames. Antes el frame era fijo de 150x150,
    // así que un icono de otra resolución (300x300, 600x300...) mostraba solo su esquina superior izquierda.
    // Paths.image() nunca devuelve null: ante un archivo faltante entrega un placeholder transparente de
    // 100x100 con key "__default" (Paths.getDefaultGraphic), que no debe contar como icono válido.
    static function _validIcon(g:flixel.graphics.FlxGraphic):Bool
    {
        return g != null && g.key != "__default" && g.bitmap != null && g.bitmap.width > 1;
    }

    // Elige la key de archivo sin llamar a Paths.image() en vano (cada intento fallido deja un trace de aviso).
    // Bug real reportado por el usuario: "los iconos se mezclan entre
    // mods activos (visto en freeplay y posiblemente en playstate),
    // lo correcto es que el chart use el que viene en su mod y no el
    // de otro". Causa real confirmada: ni este método ni loadIcon()
    // pasaban modDir a Paths.exists()/Paths.image() -- Paths.
    // resolveModPath() sin modDir cae a Mods.currentModDirectory y,
    // si el archivo no está ahí, ITERA TODOS los mods instalados
    // (Mods.getGlobalMods()/getModsList()) como último recurso --
    // exactamente el comportamiento genérico que ModContext fue creado
    // para evitar en charts/scripts (ver comentario real de
    // ModContext.hx), pero HealthIcon nunca lo usaba. Con 2+ mods
    // instalados que casualmente definen un icono con el mismo nombre
    // de archivo (ej. "icon-bf.png" propio de cada uno), el icono real
    // mostrado podía terminar siendo el de OTRO mod activo, no el de
    // la canción actual. Fix: pasar modDir (real: ModContext.
    // activeModDir, ya fijado por LoadingState antes de crear
    // PlayState) explícito en cada paso de resolución.
    static function _iconKey(char:String, ?modDir:String):String
    {
        var name:String = 'icons/$char';
        if (!Paths.exists('images/$name.png', modDir)) name = 'icons/icon-$char';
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
            // Ronda 8/9 (reportes reales del usuario sobre Bob&Bosip 0.7.3
            // -- amor.png 259x101, bob.png 244x86, bosip.png 255x112, ver
            // faltantes_pgm28engine.txt), confirmado explícitamente por el
            // usuario en vivo: el método real de Psych para health icons es
            // simple -- si la imagen es "larga" (no cuadrada), se corta
            // 50/50 (mitad izquierda = icono normal, mitad derecha =
            // "losing"); si es "chica" (~cuadrada), se usa completa sin
            // recortar nada. NO hay caso de 3 frames vía aspect ratio -- el
            // algoritmo anterior (ronda 8) que intentaba distinguir 2 vs 3
            // frames por tolerancia de múltiplo exacto era una
            // sobre-ingeniería innecesaria que el propio usuario corrigió.
            // ancho/2 (no ancho/alto) es el corte real, así que funciona
            // igual de bien con frames cuadrados (300x150 -> 150x150 c/u,
            // mismo resultado que antes) o rectangulares (259x101 ->
            // 129x101 c/u, el caso real de amor.png).
            var nFrames:Int = ((bh > 0) && (bw / bh > 1.5)) ? 2 : 1;
            // Ronda 109: tiras de frames CUADRADOS de 3+ (normal/perdiendo/ganando, ej. voidmatt 450x150): ancho múltiplo
            // casi exacto del alto -> un frame por cuadrado. Cortar a la mitad mostraba 1,5 caras. Las imágenes largas
            // no cuadradas (amor.png 259x101 = 2,56) siguen cortándose a la mitad.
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
            // nFrames tope real 2 (ver arriba) -- no existe caso "winning"
            // de 3 frames en el método real confirmado.
            if (nFrames >= 2) animation.add("losing", [1], 0, false);
            if (nFrames >= 3) animation.add("winning", [2], 0, false); // Ronda 109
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

    /** Sesión 10: cambia el icono en caliente (evento/Change Character); mantiene el tamaño estándar. */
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