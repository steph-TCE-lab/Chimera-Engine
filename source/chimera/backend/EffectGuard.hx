package chimera.backend;

import flixel.FlxCamera;
import openfl.display.Shader;
import openfl.filters.BitmapFilter;
import openfl.filters.ShaderFilter;

/**
 * Ronda 166: filtros de cámara que dejan la pantalla en negro por un valor inicial del mod.
 * Caso: Wii Funkin B-side (data/<canción>/Shaders.lua) aplica ColorOverrideEffect (color *= red/green/blue) con
 * red=green=blue=0 y solo el evento FadeScreenOut los sube a 1; Boxing Match no lo tiene -> canción entera en negro.
 * Regla: un ShaderFilter cuyo shader tiene uniforms red/green/blue que NUNCA fueron distintos de 0 se saca de la
 * cadena de la cámara. Si más tarde alguno pasa a != 0 (evento del mod), se vuelve a poner la cadena original.
 * Revisa cada 0.25 s, solo cámaras con filtros.
 */
class EffectGuard
{
    static var _timer:Float = 0;
    static var _seenNonZero:haxe.ds.ObjectMap<Shader, Bool> = new haxe.ds.ObjectMap();
    /** cámara -> {original, aplicada, shaders quitados} */
    static var _stripped:haxe.ds.ObjectMap<FlxCamera, {orig:Array<BitmapFilter>, applied:Array<BitmapFilter>, removed:Array<Shader>}> = new haxe.ds.ObjectMap();

    public static function reset():Void
    {
        _timer = 0;
        _seenNonZero = new haxe.ds.ObjectMap();
        _stripped = new haxe.ds.ObjectMap();
        _isMultiplier = new haxe.ds.ObjectMap();
        _diagDone = 0;
    }

    // Ronda 167: diagnóstico único (a los 3 s y 12 s de canción) de cadenas de filtros y tapas a pantalla completa,
    // para casos de "pantalla negra" sin error en el log. Va al archivo de EffectReport.
    static var _diagDone:Int = 0;
    static function diagnose(cams:Array<FlxCamera>):Void
    {
        var names = ["camGame", "camHUD", "camOther"];
        var lines:Array<String> = [];
        for (i in 0...cams.length)
        {
            var cam = cams[i];
            if (cam == null) continue;
            var n = i < names.length ? names[i] : "cam" + i;
            lines.push('$n: visible=${cam.visible} alpha=${cam.alpha} zoom=${Math.round(cam.zoom * 100) / 100} filtros=${cam.filters == null ? 0 : cam.filters.length}');
            if (cam.filters != null)
                for (f in cam.filters)
                {
                    if (!Std.isOfType(f, ShaderFilter)) { lines.push('   - ' + Type.getClassName(Type.getClass(f))); continue; }
                    var sh = (cast f : ShaderFilter).shader;
                    var sn:Dynamic = null;
                    try { sn = Reflect.field(sh, "shaderName"); } catch (e:Dynamic) {}
                    var vals:Array<String> = [];
                    try
                    {
                        var d:Dynamic = sh.data;
                        for (fld in Reflect.fields(d))
                        {
                            if (fld == "bitmap" || StringTools.startsWith(fld, "openfl_")) continue;
                            var p:Dynamic = Reflect.field(d, fld);
                            var v:Dynamic = (p != null) ? Reflect.field(p, "value") : null;
                            vals.push(fld + "=" + (v == null ? "sin asignar" : Std.string(v)));
                        }
                    }
                    catch (e:Dynamic) {}
                    lines.push('   - shader ${sn != null && Std.string(sn) != "" ? Std.string(sn) : Type.getClassName(Type.getClass(sh))}: ${vals.join(", ")}');
                }
        }
        // Ronda 170: lista real de cámaras de Flixel (orden de dibujo), incluidas las que agregan los mods.
        try
        {
            var list = flixel.FlxG.cameras.list;
            lines.push('FlxG.cameras (orden de dibujo, ${list.length}):');
            for (k in 0...list.length)
            {
                var c = list[k];
                if (c == null) { lines.push('   [$k] null'); continue; }
                var idx = cams.indexOf(c);
                var nm = idx >= 0 ? names[idx] : Type.getClassName(Type.getClass(c));
                var fs = c.flashSprite;
                var inGame = fs != null && fs.parent != null;
                lines.push('   [$k] $nm pos=(${Math.round(c.x)},${Math.round(c.y)}) ${c.width}x${c.height} zoom=${Math.round(c.zoom * 100) / 100} visible=${c.visible} alpha=${Math.round(c.alpha * 1000) / 1000}'
                    + ' bg=0x${StringTools.hex(c.bgColor, 8)} filtros=${c.filters == null ? 0 : c.filters.length}'
                    + ' flashSprite: enJuego=$inGame visible=${fs != null && fs.visible} alpha=${fs != null ? Math.round(fs.alpha * 1000) / 1000 : -1} x=${fs != null ? Math.round(fs.x) : 0}'
                    + ' filtrosDibujados=${fs != null && fs.filters != null ? fs.filters.length : 0}');
            }
            for (i in 0...cams.length)
                if (cams[i] != null && list.indexOf(cams[i]) == -1) lines.push('   ¡${i < names.length ? names[i] : "cam"} NO está en FlxG.cameras (no se dibuja)!');
        }
        catch (e:Dynamic) { lines.push('   (error listando cámaras: $e)'); }

        var ps = chimera.states.PlayState.instance;
        if (ps != null)
        {
            @:privateAccess for (tag => spr in ps.luaSprites)
            {
                if (spr == null || !spr.visible || spr.alpha < 0.5) continue;
                if (spr.width < flixel.FlxG.width * 0.9 || spr.height < flixel.FlxG.height * 0.9) continue;
                var camName = "?";
                try { var c = spr.cameras != null && spr.cameras.length > 0 ? spr.cameras[0] : null; var idx = cams.indexOf(c); camName = idx >= 0 ? names[idx] : "otra"; } catch (e:Dynamic) {}
                lines.push('sprite Lua "$tag" tapa la pantalla: cámara=$camName alpha=${Math.round(spr.alpha * 100) / 100} color=0x${StringTools.hex(spr.color, 6)} pos=(${Math.round(spr.x)},${Math.round(spr.y)}) tamaño=${Math.round(spr.width)}x${Math.round(spr.height)}');
            }
        }
        EffectReport.note('diag|' + _diagDone, 'DIAGNÓSTICO de cámaras:\n    ' + lines.join("\n    "));
    }

    public static function update(elapsed:Float, cams:Array<FlxCamera>):Void
    {
        var pos = chimera.backend.Conductor.songPosition;
        if ((_diagDone == 0 && pos > 3000) || (_diagDone == 1 && pos > 12000))
        {
            try { diagnose(cams); } catch (e:Dynamic) {}
            _diagDone++;
        }
        _timer += elapsed;
        if (_timer < 0.25) return;
        _timer = 0;
        for (cam in cams)
        {
            if (cam == null) continue;
            try { checkCamera(cam); } catch (e:Dynamic) {}
        }
    }

    // Ronda 166b: solo shaders que MULTIPLICAN el color por red/green/blue ("x.r *= red", "* red"). Antes cualquier
    // uniform red/green/blue contaba: VignetteEffect (VC), ColorFillEffect (Cage Fight: mezcla con fade) se quitaban
    // sin motivo (efectos perdidos en Banger, Immortal, Cage Fight).
    static var _isMultiplier:haxe.ds.ObjectMap<Shader, Bool> = new haxe.ds.ObjectMap();
    static var _mulRe:Array<EReg> = [~/\*=?\s*red\b/, ~/\*=?\s*green\b/, ~/\*=?\s*blue\b/];
    static function isMultiplier(sh:Shader):Bool
    {
        if (_isMultiplier.exists(sh)) return _isMultiplier.get(sh);
        var ok = false;
        try
        {
            var src:Dynamic = Reflect.getProperty(sh, "glFragmentSource");
            if (src != null)
            {
                var code:String = Std.string(src);
                ok = true;
                for (re in _mulRe) if (!re.match(code)) { ok = false; break; }
            }
        }
        catch (e:Dynamic) {}
        _isMultiplier.set(sh, ok);
        return ok;
    }

    /**
     * -1 = no aplica (sin uniforms rgb, no multiplica, o valores todavía sin asignar);
     * 0 = el mod asignó los tres en 0; 1 = alguno distinto de 0.
     */
    static function rgbState(sh:Shader):Int
    {
        if (sh == null || sh.data == null) return -1;
        var d:Dynamic = sh.data;
        var any = false;
        for (n in ["red", "green", "blue"])
        {
            var p:Dynamic = Reflect.field(d, n);
            if (p == null) return -1;
            var v:Dynamic = Reflect.field(p, "value");
            if (v == null || !Std.isOfType(v, Array) || (v : Array<Dynamic>).length == 0) return -1; // sin asignar
            var f:Float = (v : Array<Dynamic>)[0];
            if (!Math.isNaN(f) && Math.abs(f) > 0.0001) any = true;
        }
        if (any) return 1;
        return isMultiplier(sh) ? 0 : -1;
    }

    static function checkCamera(cam:FlxCamera):Void
    {
        var st = _stripped.get(cam);
        // restaurar si el mod ya encendió el canal
        if (st != null)
        {
            if (cam.filters != st.applied) { _stripped.remove(cam); st = null; } // el mod reasignó la cadena
            else
            {
                for (sh in st.removed) if (rgbState(sh) == 1) _seenNonZero.set(sh, true);
                var anyOn = false;
                for (sh in st.removed) if (_seenNonZero.exists(sh)) anyOn = true;
                if (anyOn)
                {
                    cam.filters = st.orig;
                    _stripped.remove(cam);
                    EffectReport.note('restore|' + Std.string(cam.ID), 'Filtro de color restaurado en la cámara: el mod cambió red/green/blue a un valor distinto de 0.');
                }
                return;
            }
        }
        var filters = cam.filters;
        if (filters == null || filters.length == 0) return;
        var keep:Array<BitmapFilter> = [];
        var removed:Array<Shader> = [];
        var nullRemoved = 0;
        for (f in filters)
        {
            if (f == null) { nullRemoved++; continue; }
            if (Std.isOfType(f, ShaderFilter))
            {
                var sh = (cast f : ShaderFilter).shader;
                // Ronda 168: ShaderFilter sin shader (createRuntimeShader de un archivo inexistente) -> sale negro.
                if (sh == null) { nullRemoved++; continue; }
                var s = rgbState(sh);
                if (s == 1) _seenNonZero.set(sh, true);
                if (s == 0 && !_seenNonZero.exists(sh)) { removed.push(sh); continue; }
            }
            keep.push(f);
        }
        if (removed.length == 0)
        {
            if (nullRemoved > 0)
            {
                cam.filters = keep;
                EffectReport.note('nullf|' + Std.string(cam.ID), 'Filtro de cámara sin shader quitado ($nullRemoved): el mod armó la cadena con un shader que no existe (pantalla negra).');
            }
            return;
        }
        cam.filters = keep;
        _stripped.set(cam, {orig: filters, applied: keep, removed: removed});
        EffectReport.note('rgb0|' + Std.string(cam.ID),
            'Filtro de cámara quitado: un shader multiplica el color por red/green/blue y el mod los dejó en 0 (pantalla negra). '
            + 'Se vuelve a poner si el mod los cambia (ej. Wii Funkin B-side ColorOverrideEffect sin evento FadeScreenOut).');
    }
}
