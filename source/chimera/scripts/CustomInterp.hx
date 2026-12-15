package chimera.scripts;

import hscript.Interp;

/**
 * Subclase de hscript.Interp que replica el CustomInterp de Psych (psychlua/HScript.hx): los identificadores sueltos
 * (camHUD, healthBar...) se resuelven contra los campos públicos de parentInstance (PlayState.instance).
 */
class CustomInterp extends Interp
{
    public var parentInstance:Dynamic = null;
    // Resuelve "new paquete.Clase()" con rutas de Psych (states.MainMenuState...) que en Chimera viven bajo chimera.*.
    // HScriptManager asigna aquí su resolveClassSafe (alias + allowlist).
    public var classResolver:String->Dynamic = null;
    var _instanceFields:Array<String> = [];

    // Modo Codename (hscript-improved): variables públicas compartidas entre los scripts del pack, "this" = facade CnGame
    // con PlayState como respaldo, asignaciones a campos del juego y uniforms de shaders.
    public var codenameMode:Bool = false;
    /** Intérprete de un script V-Slice (.hxc): no puede modificar flechas (StrumNote) ni la skin de las notas. */
    public var vsliceLocked:Bool = false;
    static final VS_LOCK_STRUM:Array<String> = ["x", "y", "alpha", "visible", "texture", "frames", "angle", "scale", "color", "shader", "blend",
        "offset", "origin", "scrollFactor", "cameras", "exists", "alive", "flipX", "flipY", "width", "height", "antialiasing", "colorTransform"];
    static final VS_LOCK_NOTE:Array<String> = ["texture", "frames", "shader", "color", "blend", "antialiasing", "noteSplashTexture"];
    static final VS_LOCK_CALLS:Array<String> = ["kill", "destroy", "revive", "setPosition", "updateHitbox", "setGraphicSize", "centerOffsets",
        "screenCenter", "loadGraphic", "loadGraphicFromSprite", "makeGraphic", "reloadNote", "reloadNoteSkin", "reloadSkin", "loadSparrow", "setColorTransform"];
    public var sharedVars:Map<String, Dynamic> = null;
    public var publicNames:Array<String> = null;
    public var secondaryInstance:Dynamic = null;
    var _secondaryFields:Array<String> = [];
    /** Clase facade -> clase de respaldo para campos estáticos que el facade no define (CnCoolUtil -> CoolUtil...). */
    public static var classFallbacks:Array<{from:Dynamic, to:Dynamic}> = [];
    static var _classFieldCache:Map<String, Array<String>> = new Map();

    public function setSecondaryInstance(inst:Dynamic):Void
    {
        secondaryInstance = inst;
        try { _secondaryFields = (inst != null) ? Type.getInstanceFields(Type.getClass(inst)) : []; }
        catch (e:Dynamic) { _secondaryFields = []; }
    }

    static function instanceFieldsOf(o:Dynamic):Array<String>
    {
        var c = Type.getClass(o);
        if (c == null) return [];
        var n = Type.getClassName(c);
        var f = _classFieldCache.get(n);
        if (f == null) { f = Type.getInstanceFields(c); _classFieldCache.set(n, f); }
        return f;
    }

    static function staticFieldsOf(c:Dynamic):Array<String>
    {
        var n = Type.getClassName(c);
        var key = "static:" + n;
        var f = _classFieldCache.get(key);
        if (f == null) { f = Type.getClassFields(c); _classFieldCache.set(key, f); }
        return f;
    }

    override function get(o:Dynamic, f:String):Dynamic
    {
        if (o != null)
        {
            if (Std.isOfType(o, chimera.states.PlayState) && _PS_COMPAT.exists(f) && !instanceFieldsOf(o).contains(f))
                return _psCompatGet(f);
            if ((f == "x" || f == "y") && Std.isOfType(o, flixel.group.FlxSpriteGroup))
            {
                var ch = _charOfGroup(o);
                if (ch != null) return _groupPsychPos(ch, f == "x");
            }
            if (Std.isOfType(o, PsychShims.PsychControlsProxy)) return (cast o : PsychShims.PsychControlsProxy).field(f);
            if (Std.isOfType(o, flixel.addons.display.FlxRuntimeShader) && !instanceFieldsOf(o).contains(f))
            {
                var sh:flixel.addons.display.FlxRuntimeShader = cast o;
                var hasData = false;
                try { hasData = sh.data != null && Reflect.hasField(sh.data, f); } catch (e:Dynamic) {}
                if (hasData) return chimera.codename.CodenameShader.getParam(sh, f);
                if (chimera.codename.CodenameShader.hasMissing(sh, f)) return chimera.codename.CodenameShader.getMissing(sh, f);
            }
            else if (Std.isOfType(o, chimera.codename.CnGame) && !instanceFieldsOf(o).contains(f))
            {
                var g:chimera.codename.CnGame = cast o;
                if (g.ps != null) return Reflect.getProperty(g.ps, f);
            }
            else if (Std.isOfType(o, chimera.codename.CnEvent.CnDynamicFields) && !instanceFieldsOf(o).contains(f))
            {
                var d:chimera.codename.CnEvent.CnDynamicFields = cast o;
                if (d.__cnHas(f)) return d.__cnGet(f);
                if (Std.isOfType(o, chimera.codename.ScriptedClass.ScriptedSprite) || Std.isOfType(o, chimera.codename.ScriptedClass.ScriptedText)
                    || Std.isOfType(o, chimera.codename.ScriptedClass.ScriptedGroup) || Std.isOfType(o, chimera.codename.ScriptedClass.ScriptedSpriteGroup)
                    || Std.isOfType(o, chimera.codename.ScriptedClass.ScriptedBasic))
                {
                    var def:chimera.codename.ScriptedClass.ScriptedClassDef = Reflect.field(o, "__def");
                    if (def != null && def.hasMethod(f)) return Reflect.makeVarArgs(function(a:Array<Dynamic>) return def.callMethod(o, f, a));
                }
                if (chimera.vslice.VSliceRuntime.active != null && Std.isOfType(o, flixel.FlxSprite) && chimera.vslice.VSliceApi.FUNKIN_SPRITE_FIELDS.exists(f))
                    return chimera.vslice.VSliceApi.extraGet(o, f);
                return null;
            }
            else if (Std.isOfType(o, Class) && classFallbacks.length > 0)
            {
                for (cf in classFallbacks)
                    if (cf.from == o && !staticFieldsOf(o).contains(f))
                    {
                        // Las propiedades estáticas (get,never) del shim no figuran en getClassFields.
                        var own:Dynamic = null;
                        try { own = Reflect.getProperty(o, f); } catch (e:Dynamic) {}
                        return (own != null) ? own : Reflect.getProperty(cf.to, f);
                    }
            }
            if (chimera.vslice.VSliceRuntime.active != null && !Std.isOfType(o, Class)
                && (f == "zIndex" || Std.isOfType(o, chimera.objects.Character) || Std.isOfType(o, chimera.ui.HealthIcon)
                    || (Std.isOfType(o, flixel.FlxSprite) && chimera.vslice.VSliceApi.FUNKIN_SPRITE_FIELDS.exists(f)))
                && !instanceFieldsOf(o).contains(f))
            {
                var r = chimera.vslice.VSliceApi.extraGet(o, f);
                if (r != chimera.vslice.VSliceApi.NONE) return r;
            }
        }
        return super.get(o, f);
    }

    override function set(o:Dynamic, f:String, v:Dynamic):Dynamic
    {
        if (vsliceLocked && o != null
            && ((Std.isOfType(o, chimera.objects.StrumNote) && VS_LOCK_STRUM.indexOf(f) != -1)
                || (Std.isOfType(o, chimera.objects.Note) && VS_LOCK_NOTE.indexOf(f) != -1)))
            return v;
        if (o != null)
        {
            if (f == "frames" && Std.isOfType(v, PsychShims.PsychAtlasToken))
            {
                var tok:PsychShims.PsychAtlasToken = cast v;
                if (Std.isOfType(o, PsychShims.PsychAnimate)) (cast o : PsychShims.PsychAnimate).loadPsychAtlas(tok.key);
                else if (Std.isOfType(o, flxanimate.FlxAnimate))
                {
                    var dir = PsychShims.PsychAnimate.resolveAtlasDir(tok.key);
                    var built = dir != null ? HScriptManager._buildAnimateFramesSys(dir) : null;
                    if (built != null) (cast o : flxanimate.FlxAnimate).loadSeparateAtlas(built.anim, built.frames);
                }
                else trace('[CustomInterp] getTextureAtlas("${tok.key}") asignado a un sprite que no es FlxAnimate: ignorado');
                return v;
            }
            // cameras = [...] puede traer cámaras aún null (creadas en onCreatePost); se descartan:
            // FlxSprite.draw sobre una cámara null crashea.
            if (f == "cameras" && Std.isOfType(v, Array))
            {
                var arr:Array<Dynamic> = cast v;
                if (arr.indexOf(null) != -1) v = arr.filter(function(c) return c != null);
            }
            if (Std.isOfType(o, chimera.states.PlayState) && _PS_COMPAT.exists(f) && !instanceFieldsOf(o).contains(f))
                return v; // transitioning/...: sin equivalente, se ignora como no-op
            if ((f == "x" || f == "y") && Std.isOfType(o, flixel.group.FlxSpriteGroup) && (Std.isOfType(v, Float) || Std.isOfType(v, Int)))
            {
                var ch = _charOfGroup(o);
                if (ch != null)
                {
                    var g:flixel.group.FlxSpriteGroup = cast o;
                    var nv:Float = v;
                    if (f == "x") g.x += nv - _groupPsychPos(ch, true); else g.y += nv - _groupPsychPos(ch, false);
                    return v;
                }
            }
            if (Std.isOfType(o, flixel.addons.display.FlxRuntimeShader) && !instanceFieldsOf(o).contains(f))
            {
                if (chimera.codename.CodenameShader.setParam(cast o, f, v)) return v;
                // Uniform inexistente: Codename (FunkinShader.hset) lo guarda sin error.
                chimera.codename.CodenameShader.setMissing(cast o, f, v);
                return v;
            }
            else if (Std.isOfType(o, chimera.codename.CnGame) && !instanceFieldsOf(o).contains(f))
            {
                var g:chimera.codename.CnGame = cast o;
                if (g.ps != null) { Reflect.setProperty(g.ps, f, v); return v; }
            }
            else if (Std.isOfType(o, chimera.codename.CnEvent.CnDynamicFields) && !instanceFieldsOf(o).contains(f))
            {
                (cast o : chimera.codename.CnEvent.CnDynamicFields).__cnSet(f, v);
                return v;
            }
            else if (Std.isOfType(o, Class) && classFallbacks.length > 0)
            {
                for (cf in classFallbacks)
                    if (cf.from == o && !staticFieldsOf(o).contains(f)) { Reflect.setProperty(cf.to, f, v); return v; }
            }
            if (chimera.vslice.VSliceRuntime.active != null && (f == "zIndex" || f == "autoUpdate") && !Std.isOfType(o, Class)
                && !instanceFieldsOf(o).contains(f) && chimera.vslice.VSliceApi.extraSet(o, f, v))
                return v;
        }
        return super.set(o, f, v);
    }

    override function setVar(name:String, v:Dynamic)
    {
        if (!codenameMode || variables.exists(name)) return super.setVar(name, v);
        if (sharedVars != null && ((publicNames != null && publicNames.contains(name)) || sharedVars.exists(name)))
        {
            sharedVars.set(name, v);
            return v;
        }
        if (parentInstance != null && _instanceFields.contains(name))
        {
            try { Reflect.setProperty(parentInstance, name, v); return v; } catch (e:Dynamic) {}
        }
        if (secondaryInstance != null && _secondaryFields.contains(name))
        {
            try { Reflect.setProperty(secondaryInstance, name, v); return v; } catch (e:Dynamic) {}
        }
        return super.setVar(name, v);
    }

    public function new()
    {
        super();
    }

    public function setParentInstance(inst:Dynamic):Void
    {
        parentInstance = inst;
        try
        {
            _instanceFields = (inst != null) ? Type.getInstanceFields(Type.getClass(inst)) : [];
            // Propiedades solo-lectura (get, never) no figuran como campo; solo existe get_<nombre> (CnGame.downscroll, etc.).
            for (f in _instanceFields.copy())
                if (f.indexOf("get_") == 0 && f.length > 4 && !_instanceFields.contains(f.substr(4))) _instanceFields.push(f.substr(4));
        }
        catch (e:Dynamic)
        {
            _instanceFields = [];
        }
    }

    /**
     * Métodos de cámara que no existen en la flixel instalada: setFilters(arr) (Psych 0.6/0.7) -> filters = arr;
     * addShader/removeShader (fork de flixel de Codename) -> ShaderFilter en filters.
     */
    override function fcall(o:Dynamic, f:String, args:Array<Dynamic>):Dynamic
    {
        if (vsliceLocked && o != null && (Std.isOfType(o, chimera.objects.StrumNote) || Std.isOfType(o, chimera.objects.Note)) && VS_LOCK_CALLS.indexOf(f) != -1)
            return null;
        // members.indexOf(personaje) sobre PlayState.members devuelve el índice de su grupo (ver CnGame.remove/insert).
        if (f == "indexOf" && args != null && args.length > 0 && Std.isOfType(o, Array) && Std.isOfType(args[0], chimera.objects.Character))
        {
            var ps = chimera.states.PlayState.instance;
            if (ps != null && o == ps.members)
            {
                var i = ps.members.indexOf(args[0]);
                return i != -1 ? i : chimera.codename.CnGame.groupIndexOf(ps, args[0]);
            }
        }
        // game.remove(game.uiGroup / game.noteGroup) de Psych 1.0 oculta el HUD equivalente.
        if (o != null && (f == "remove") && args != null && args.length > 0 && Std.isOfType(args[0], PsychShims.PsychHudGroupProxy))
        {
            (cast args[0] : PsychShims.PsychHudGroupProxy).detach();
            return args[0];
        }
        // V-Slice cambia personajes con getDad().destroy() + addCharacter(nuevo): el personaje se conserva oculto
        // y addCharacter lo recarga con el id nuevo.
        if (f == "destroy" && chimera.vslice.VSliceRuntime.active != null && Std.isOfType(o, chimera.objects.Character))
        {
            var ps = chimera.states.PlayState.instance;
            if (ps != null && (o == ps.boyfriend || o == ps.dad || o == ps.gf))
            {
                if (chimera.vslice.VSliceRuntime.pendingDestroy.indexOf(o) == -1) chimera.vslice.VSliceRuntime.pendingDestroy.push(o);
                (cast o : chimera.objects.Character).visible = false;
                return null;
            }
        }
        if (o != null && Std.isOfType(o, flixel.FlxCamera))
        {
            var cam:flixel.FlxCamera = cast o;
            switch (f)
            {
                case "setFilters":
                    if (Reflect.field(o, "setFilters") == null)
                    {
                        cam.filters = (args != null && args.length > 0) ? cast args[0] : null;
                        return null;
                    }
                case "addShader":
                    if (Reflect.field(o, "addShader") == null && args != null && args.length > 0 && args[0] != null)
                    {
                        if (cam.filters == null) cam.filters = [];
                        var sf = new openfl.filters.ShaderFilter(cast args[0]);
                        cam.filters.push(sf);
                        cam.filters = cam.filters; // reasignar para que la cámara lo aplique
                        return sf;
                    }
                case "removeShader":
                    if (Reflect.field(o, "removeShader") == null && args != null && args.length > 0 && cam.filters != null)
                    {
                        var target:Dynamic = args[0];
                        var keep = [for (fl in cam.filters) if (!(Std.isOfType(fl, openfl.filters.ShaderFilter) && (cast fl : openfl.filters.ShaderFilter).shader == target)) fl];
                        cam.filters = keep;
                        return true;
                    }
            }
        }
        if (o != null && Std.isOfType(o, flixel.FlxGame) && (f == "addShader" || f == "removeShader") && Reflect.field(o, f) == null)
        {
            var game:flixel.FlxGame = cast o;
            var list:Array<openfl.filters.BitmapFilter> = game.filters != null ? game.filters.copy() : [];
            if (args == null || args.length == 0 || args[0] == null) return null;
            if (f == "addShader")
            {
                var sf = new openfl.filters.ShaderFilter(cast args[0]);
                list.push(sf);
                game.filters = list;
                return sf;
            }
            var target:Dynamic = args[0];
            game.filters = [for (fl in list) if (!(Std.isOfType(fl, openfl.filters.ShaderFilter) && (cast fl : openfl.filters.ShaderFilter).shader == target)) fl];
            return true;
        }
        try { return super.fcall(o, f, args); }
        catch (e:Dynamic)
        {
            // "Null Function Pointer" = método inexistente en un objeto nativo; hxcpp no dice cuál.
            // Se nombra una vez por clase.método y se relanza.
            if (Std.string(e).indexOf("Null Function Pointer") != -1)
            {
                var cn = "?";
                try { cn = Std.isOfType(o, Class) ? "Class<" + Type.getClassName(o) + ">" : Type.getClassName(Type.getClass(o)); } catch (e2:Dynamic) {}
                var k = cn + "." + f;
                if (!_nfpWarned.exists(k)) { _nfpWarned.set(k, true); trace('[CustomInterp] Null Function Pointer: $k() no existe'); }
            }
            throw e;
        }
    }
    static var _nfpWarned:Map<String, Bool> = new Map();

    // En Psych boyfriendGroup/dadGroup/gfGroup están en la posición del stage y el personaje en group + positionArray;
    // en Chimera los grupos están en (0,0). Se emula: posición del grupo = personaje - positionArray.
    public static function _charOfGroup(o:Dynamic):chimera.objects.Character
    {
        var ps = chimera.states.PlayState.instance;
        if (ps == null || o == null) return null;
        if (o == ps.boyfriendGroup) return ps.boyfriend;
        if (o == ps.dadGroup) return ps.dad;
        if (o == ps.gfGroup) return ps.gf;
        return null;
    }
    public static function _groupPsychPos(ch:chimera.objects.Character, isX:Bool):Float
    {
        var pa = ch.positionArray;
        var i = isX ? 0 : 1;
        var off:Float = (pa != null && pa.length > i) ? pa[i] : 0;
        return (isX ? ch.x : ch.y) - off;
    }

    static var _PS_COMPAT:Map<String, Bool> = ["vocals" => true, "opponentVocals" => true, "playbackRate" => true,
        "noteGroup" => true, "uiGroup" => true, "transitioning" => true, "checkForAchievement" => true, "controls" => true];
    static var _noteGroupProxy:PsychShims.PsychHudGroupProxy = null;
    static var _uiGroupProxy:PsychShims.PsychHudGroupProxy = null;
    static function _psCompatGet(f:String):Dynamic
    {
        var ch = chimera.backend.AudioManager.vocalsChannels;
        return switch (f)
        {
            case "vocals": (ch != null && ch.length > 0) ? ch[0] : chimera.backend.AudioManager.vocalsChannel;
            case "opponentVocals": (ch != null && ch.length > 1) ? ch[1] : null;
            case "playbackRate": (chimera.states.PlayState.instance != null) ? chimera.states.PlayState.instance.playbackRate : 1.0;
            case "transitioning": false;
            case "noteGroup": { if (_noteGroupProxy == null) _noteGroupProxy = new PsychShims.PsychHudGroupProxy("note"); _noteGroupProxy; }
            case "uiGroup": { if (_uiGroupProxy == null) _uiGroupProxy = new PsychShims.PsychHudGroupProxy("ui"); _uiGroupProxy; }
            case "checkForAchievement": Reflect.makeVarArgs(function(_) return null);
            case "controls": PsychShims.PsychControlsProxy.instance;
            default: null;
        };
    }

    override function cnew(cl:String, args:Array<Dynamic>):Dynamic
    {
        if (variables.exists(cl) && Std.isOfType(variables.get(cl), chimera.codename.ScriptedClass.ScriptedClassDef))
        {
            var def:chimera.codename.ScriptedClass.ScriptedClassDef = cast variables.get(cl);
            return def.create(args);
        }
        // new FlxBar(x, y, "LEFT_TO_RIGHT", ...): V-Slice/Polymod acepta el nombre del enum como String.
        if (args != null && args.length > 2 && Std.isOfType(args[2], String) && (cl == "FlxBar" || StringTools.endsWith(cl, ".FlxBar")))
        {
            try { args[2] = Type.createEnum(flixel.ui.FlxBar.FlxBarFillDirection, args[2]); } catch (e:Dynamic) { args[2] = null; }
        }
        if (HScriptManager._isEditorClassName(cl)) throw 'Los editores no se pueden abrir desde scripts ($cl)';
        if (classResolver != null && Type.resolveClass(cl) == null && !variables.exists(cl))
        {
            var c:Dynamic = classResolver(cl);
            if (c != null) return Type.createInstance(c, args);
        }
        return super.cnew(cl, args);
    }

    override function resolve(id:String):Dynamic
    {
        if (locals.exists(id) || variables.exists(id))
            return super.resolve(id);

        if (codenameMode && sharedVars != null && sharedVars.exists(id)) return sharedVars.get(id);

        if (parentInstance != null && _instanceFields.contains(id))
        {
            try { return Reflect.getProperty(parentInstance, id); }
            catch (e:Dynamic) {}
        }

        if (codenameMode)
        {
            if (secondaryInstance != null && _secondaryFields.contains(id))
            {
                try { return Reflect.getProperty(secondaryInstance, id); }
                catch (e:Dynamic) {}
            }
            // Codename: los sprites del stage XML son variables del script por su nombre.
            var ps = chimera.states.PlayState.instance;
            if (ps != null && ps.stage != null && ps.stage.stageSprites.exists(id)) return ps.stage.stageSprites.get(id);
        }

        return super.resolve(id);
    }
}
