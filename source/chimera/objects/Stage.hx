package chimera.objects;

import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.FlxG;
import haxe.Json;
import chimera.backend.*;
#if HSCRIPT_ALLOWED
import chimera.scripts.HScriptManager;
import sys.io.File;
#end
using StringTools;

typedef StageFile = {
    var ?directory:String;
    var ?defaultZoom:Float;
    var ?boyfriend:Array<Float>;
    var ?opponent:Array<Float>;
    var ?girlfriend:Array<Float>;
    var ?hide_girlfriend:Bool;
    var ?camera_boyfriend:Array<Float>;
    var ?camera_opponent:Array<Float>;
    var ?camera_girlfriend:Array<Float>;
    var ?camera_speed:Float;
    var ?backgrounds:Array<Dynamic>;
    var ?isPixelStage:Bool;
    var ?stageUI:String;
    // Stage JSON de V-Slice convertido: las posiciones de personajes son pie-centro (PlayState resta width/2 y height).
    var ?vsliceOrigin:Bool;
    var ?vsliceCharScale:Array<Float>;
}

class Stage extends FlxSpriteGroup
{
    public var camZoom:Float = 1.05;
    public var data:StageFile;
    public var stageDir:String = "";
    public var hideGf:Bool = false;
    public var foregroundSprites:Array<FlxSprite> = [];
    public var backgroundImages:Array<FlxSprite> = [];
    public var stageSprites:Map<String, FlxSprite> = new Map();
    public var stagePath:String = "";
    #if HSCRIPT_ALLOWED
    public var scriptId:String = "";
    public var pendingSprites:Array<{tag:String, front:Bool}> = [];
    #end

    public function new(stageName:String)
    {
        super();
        try
        {
            if (stageName == null || stageName.length == 0) stageName = "stage";
            stagePath = 'assets/data/stages/$stageName.xml';
            data = loadStageData(stageName);
            camZoom = (data.defaultZoom != null && !Math.isNaN(data.defaultZoom)) ? data.defaultZoom : 1.05;
            hideGf = (data.hide_girlfriend != null) ? data.hide_girlfriend : false;
            stageDir = (data.directory != null) ? data.directory : "";
            if (stageDir.length > 0 && !stageDir.endsWith("/")) stageDir += "/";

            #if HSCRIPT_ALLOWED
            loadStageScript(stageName);
            #end

            // Stage armado por script (Psych: stages/<s>.lua|.hx): sin fondo genérico ni sondeo de "<stage>/bg".
            // Psych no agrega nada: el fondo es el color de la cámara.
            var hasStageScript:Bool = false;
            #if HSCRIPT_ALLOWED
            hasStageScript = (scriptId != null && scriptId.length > 0);
            #end
            if (!loadBackgrounds(stageName, hasStageScript) && !hasStageScript) buildDefaultBg();
        }
        catch(e:Dynamic)
        {
            trace('[Stage] Error en constructor: $e');
        }
    }

    #if HSCRIPT_ALLOWED
    public function startScript():Void
    {
        // onCreate() del script de stage se dispara acá, con personajes, notas y HUD ya creados, para que
        // addLuaSprite(tag, true) quede por encima de todo.
        if (scriptId != null && scriptId.length > 0)
        {
            try
            {
                HScriptManager.instance.call(scriptId, "onCreate", []);
            }
            catch(e:Dynamic) { trace('[Stage] Error en onCreate de script: $e'); }
        }
    }

    public function processPendingSprites():Void
    {
        for (p in pendingSprites)
        {
            HScriptManager.instance.addLuaSpriteNow(p.tag, p.front);
        }
        pendingSprites = [];
    }
    #end

    override public function add(sprite:FlxSprite):FlxSprite
    {
        if (sprite == null) return null;
        // FlxSpriteGroup.preAdd copia el scroll del grupo; el stage necesita conservar el parallax de cada capa.
        var scrollX = sprite.scrollFactor.x;
        var scrollY = sprite.scrollFactor.y;
        var result = super.add(sprite);
        sprite.scrollFactor.set(scrollX, scrollY);
        return result;
    }

    public function getBoyfriendPosition():Array<Float>
    {
        return (data.boyfriend != null && data.boyfriend.length >= 2) ? data.boyfriend : [770.0, 450.0];
    }

    public function getOpponentPosition():Array<Float>
    {
        return (data.opponent != null && data.opponent.length >= 2) ? data.opponent : [100.0, 100.0];
    }

    public function getGirlfriendPosition():Array<Float>
    {
        return (data.girlfriend != null && data.girlfriend.length >= 2) ? data.girlfriend : [400.0, 130.0];
    }

    public function getLargestBackgroundImage():FlxSprite
    {
        var largest:FlxSprite = null;
        var largestArea:Float = 0;
        for (image in backgroundImages)
        {
            if (image == null || !image.exists || !image.visible || image.alpha <= 0 || members.indexOf(image) < 0) continue;
            // Selección por tamaño dibujado: respeta scale aunque updateHitbox=false y no favorece un archivo 8K reducido a 3K.
            var drawWidth = image.frameWidth > 0 ? image.frameWidth * Math.abs(image.scale.x) : Math.abs(image.width);
            var drawHeight = image.frameHeight > 0 ? image.frameHeight * Math.abs(image.scale.y) : Math.abs(image.height);
            var area = drawWidth * drawHeight;
            if (!Math.isNaN(area) && area > largestArea)
            {
                largest = image;
                largestArea = area;
            }
        }
        return largest;
    }

    public function getCameraSpeed():Float
    {
        // Psych: camera_speed es un MULTIPLICADOR (default 1), no un lerp.
        return (data.camera_speed != null && !Math.isNaN(data.camera_speed)) ? data.camera_speed : 1.0;
    }

    public function getBoyfriendCameraOffset():Array<Float>
    {
        return (data.camera_boyfriend != null && data.camera_boyfriend.length >= 2) ? data.camera_boyfriend : [0.0, 0.0];
    }

    public function getOpponentCameraOffset():Array<Float>
    {
        return (data.camera_opponent != null && data.camera_opponent.length >= 2) ? data.camera_opponent : [0.0, 0.0];
    }

    public function getGirlfriendCameraOffset():Array<Float>
    {
        return (data.camera_girlfriend != null && data.camera_girlfriend.length >= 2) ? data.camera_girlfriend : [0.0, 0.0];
    }

    // Psych: stageUI del JSON si existe; si no, "pixel" si isPixelStage, si no "normal".
    public function getStageUI():String
    {
        if (data.stageUI != null && StringTools.trim(data.stageUI).length > 0) return StringTools.trim(data.stageUI);
        return (data.isPixelStage == true) ? "pixel" : "normal";
    }

    public function isPixelStage():Bool
    {
        return data.isPixelStage == true;
    }

    public function isVSliceOrigin():Bool
    {
        return data != null && data.vsliceOrigin == true;
    }

    /** Escala del stage V-Slice para el slot (0 bf, 1 dad, 2 gf). */
    public function getVSliceCharScale(slot:Int):Float
    {
        var a = data != null ? data.vsliceCharScale : null;
        return (a != null && slot >= 0 && slot < a.length && a[slot] > 0) ? a[slot] : 1;
    }

    public static function loadStageData(stageName:String):StageFile
    {
        var candidates:Array<String> = [
            Paths.modFolderPath('stages/$stageName.json'),
            Paths.modFolderPath('stages/${stageName.toLowerCase()}.json'),
            'assets/stages/$stageName.json',
            'assets/stages/${stageName.toLowerCase()}.json',
            'stages/$stageName.json'
        ];
        for (path in candidates)
        {
            if (Paths.exists(path))
            {
                var content = Paths.getTextFromFile(path);
                if (content != null && content.trim().length > 0)
                {
                    try
                    {
                        var parsed:Dynamic = CoolUtil.parseJsonLenient(content, path);
                        if (parsed != null && Reflect.hasField(parsed, "props") && !Reflect.hasField(parsed, "backgrounds"))
                            return vsliceStageToFile(parsed, path);
                        return cast parsed;
                    }
                    catch(e:Dynamic) { trace('[Stage] JSON inválido: $path ($e)'); continue; }
                }
            }
        }
        var cn = loadCodenameStageXml(stageName);
        if (cn != null) return cn;
        var vs = loadVSliceStageJson(stageName);
        if (vs != null) return vs;
        return {};
    }

    public static function loadVSliceStageJson(stageName:String):StageFile
    {
        var cands = [Paths.modFolderPath('data/stages/$stageName.json'), Paths.modFolderPath('data/stages/${stageName.toLowerCase()}.json'),
                     'assets/data/stages/$stageName.json'];
        for (path in cands)
        {
            if (path == null || !Paths.exists(path)) continue;
            try
            {
                var content = Paths.getTextFromFile(path);
                if (content == null || content.trim().length == 0) continue;
                var parsed:Dynamic = CoolUtil.parseJsonLenient(content, path);
                if (parsed == null || !Reflect.hasField(parsed, "props")) continue;
                return vsliceStageToFile(parsed, path);
            }
            catch (e:Dynamic) { trace('[Stage] Error leyendo stage V-Slice $path: $e'); }
        }
        return null;
    }

    /**
     * StageData de V-Slice -> StageFile: props por zIndex (sobre los personajes van al frente); "#RRGGBB" = sólido.
     * cameraOffsets: diferencia con los fijos de Psych (bf -100,-100 / dad 150,-100); "directory" no se usa.
     */
    static function vsliceStageToFile(j:Dynamic, path:String):StageFile
    {
        function num(v:Dynamic, def:Float):Float
        {
            if (v == null) return def;
            var n:Float = Std.parseFloat(Std.string(v));
            return Math.isNaN(n) ? def : n;
        }
        function pair(v:Dynamic, dx:Float, dy:Float):Array<Float>
        {
            if (v != null && Std.isOfType(v, Array))
            {
                var a:Array<Dynamic> = v;
                return [num(a.length > 0 ? a[0] : null, dx), num(a.length > 1 ? a[1] : (a.length > 0 ? a[0] : null), dy)];
            }
            if (v != null) { var n = num(v, dx); return [n, n]; }
            return [dx, dy];
        }
        var out:StageFile = {backgrounds: [], vsliceOrigin: true};
        out.defaultZoom = num(j.cameraZoom, 1.0);
        var chars:Dynamic = (j.characters != null) ? j.characters : {};
        var maxCharZ:Float = Math.NEGATIVE_INFINITY;
        function charData(key:String, alt:String):Dynamic
        {
            var c:Dynamic = Reflect.field(chars, key);
            if (c == null && alt != null) c = Reflect.field(chars, alt);
            if (c != null) { var z = num(c.zIndex, 0); if (z > maxCharZ) maxCharZ = z; }
            return c;
        }
        var bf = charData("bf", "boyfriend");
        var dad = charData("dad", "opponent");
        var gf = charData("gf", "girlfriend");
        if (maxCharZ == Math.NEGATIVE_INFINITY) maxCharZ = 0;
        out.boyfriend = pair(bf != null ? bf.position : null, 0, 0);
        out.opponent = pair(dad != null ? dad.position : null, 0, 0);
        out.girlfriend = pair(gf != null ? gf.position : null, 0, 0);
        out.vsliceCharScale = [bf != null ? num(bf.scale, 1) : 1, dad != null ? num(dad.scale, 1) : 1, gf != null ? num(gf.scale, 1) : 1];
        var cb = pair(bf != null ? bf.cameraOffsets : null, -100, -100);
        var co = pair(dad != null ? dad.cameraOffsets : null, 100, -100);
        out.camera_boyfriend = [cb[0] + 100, cb[1] + 100];
        out.camera_opponent = [co[0] - 150, co[1] + 100];
        out.camera_girlfriend = pair(gf != null ? gf.cameraOffsets : null, 0, 0);

        var props:Array<Dynamic> = (j.props != null && Std.isOfType(j.props, Array)) ? j.props : [];
        var sorted:Array<Dynamic> = props.copy();
        haxe.ds.ArraySort.sort(sorted, function(a, b) { var za = num(a.zIndex, 0), zb = num(b.zIndex, 0); return za < zb ? -1 : (za > zb ? 1 : 0); });
        var pixel = false;
        for (p in sorted)
        {
            if (p == null) continue;
            var asset:String = (p.assetPath != null) ? Std.string(p.assetPath) : "";
            if (asset.length == 0) continue;
            var isSolid = asset.startsWith("#");
            var sc = pair(p.scale, 1, 1);
            var sf = pair(p.scroll, 1, 1);
            var pos = pair(p.position, 0, 0);
            if (p.isPixel == true) pixel = true;
            var def:Dynamic = {
                codename: true, vslice: true, front: num(p.zIndex, 0) > maxCharZ,
                kind: isSolid ? "solid" : "sprite",
                path: isSolid ? null : asset, name: p.name,
                x: pos[0], y: pos[1],
                scrollX: sf[0], scrollY: sf[1],
                scaleX: isSolid ? 1.0 : sc[0], scaleY: isSolid ? 1.0 : sc[1],
                alpha: num(p.alpha, 1),
                width: isSolid ? sc[0] : 1, height: isSolid ? sc[1] : 1,
                color: isSolid ? asset : (p.color != null ? Std.string(p.color) : null),
                antialiasing: p.isPixel != true,
                flipX: p.flipX == true, flipY: p.flipY == true,
                angle: num(p.angle, 0),
                packer: p.animType == "packer",
                startAnim: (p.startingAnimation != null) ? Std.string(p.startingAnimation) : "",
                anims: []
            };
            var anims:Array<Dynamic> = (p.animations != null && Std.isOfType(p.animations, Array)) ? p.animations : [];
            for (a in anims)
            {
                if (a == null || a.name == null) continue;
                var idx:Array<Int> = null;
                if (a.frameIndices != null && Std.isOfType(a.frameIndices, Array))
                {
                    idx = [];
                    for (i in (a.frameIndices:Array<Dynamic>)) idx.push(Std.int(num(i, 0)));
                    if (idx.length == 0) idx = null;
                }
                (def.anims:Array<Dynamic>).push({name: Std.string(a.name), prefix: (a.prefix != null ? Std.string(a.prefix) : Std.string(a.name)),
                    fps: num(a.frameRate, 24), loop: a.looped == true, indices: idx});
            }
            out.backgrounds.push(def);
        }
        if (pixel) out.isPixelStage = true;
        trace('[Stage] Stage V-Slice convertido: $path (${out.backgrounds.length} props)');
        return out;
    }

    /**
     * Stage XML de Codename (data/stages/<nombre>.xml) -> StageFile: zoom -> defaultZoom, folder -> directory,
     * <sprite>/<solid>/<box> -> backgrounds; los declarados después del primer personaje van al frente.
     */
    public static function loadCodenameStageXml(stageName:String):StageFile
    {
        var cands = [Paths.modFolderPath('data/stages/$stageName.xml'), Paths.modFolderPath('stages/$stageName.xml'),
                     'assets/data/stages/$stageName.xml', 'assets/stages/$stageName.xml'];
        for (path in cands)
        {
            if (path == null || !Paths.exists(path)) continue;
            try
            {
                var root = Xml.parse(Paths.getTextFromFile(path)).firstElement();
                if (root == null) continue;
                function f(x:Xml, a:String, def:Float):Float { var v = x.get(a); var n = (v == null) ? Math.NaN : Std.parseFloat(v); return Math.isNaN(n) ? def : n; }
                var out:StageFile = {backgrounds: []};
                if (root.exists("zoom")) out.defaultZoom = f(root, "zoom", 1.05);
                var folder = root.get("folder");
                if (folder != null && folder.length > 0) out.directory = folder;
                var afterChars = false;
                for (node in root.elements())
                {
                    var n = node.nodeName.toLowerCase();
                    switch (n)
                    {
                        case "boyfriend" | "bf" | "player":
                            out.boyfriend = [f(node, "x", 770), f(node, "y", 100)];
                            out.camera_boyfriend = [f(node, "camxoffset", 0), f(node, "camyoffset", 0)];
                            afterChars = true;
                        case "dad" | "opponent":
                            out.opponent = [f(node, "x", 100), f(node, "y", 100)];
                            out.camera_opponent = [f(node, "camxoffset", 0), f(node, "camyoffset", 0)];
                            afterChars = true;
                        case "girlfriend" | "gf":
                            out.girlfriend = [f(node, "x", 400), f(node, "y", 130)];
                            out.camera_girlfriend = [f(node, "camxoffset", 0), f(node, "camyoffset", 0)];
                            afterChars = true;
                        case "sprite" | "spr" | "solid" | "box":
                            var scroll = f(node, "scroll", 1);
                            var scale = f(node, "scale", 1);
                            var def:Dynamic = {
                                codename: true, front: afterChars, kind: n,
                                path: node.get("sprite"), name: node.get("name"),
                                x: f(node, "x", 0), y: f(node, "y", 0),
                                scrollX: f(node, "scrollx", scroll), scrollY: f(node, "scrolly", scroll),
                                scaleX: f(node, "scalex", scale), scaleY: f(node, "scaley", scale),
                                alpha: f(node, "alpha", 1),
                                width: f(node, "width", 1), height: f(node, "height", 1),
                                color: node.get("color"),
                                antialiasing: node.get("antialiasing") != "false",
                                flipX: node.get("flipX") == "true" || node.get("flipx") == "true",
                                anims: [],
                                updateHitbox: node.get("updateHitbox") == "true",
                                animType: (node.get("type") != null ? node.get("type").toLowerCase() : "loop"),
                                beatInterval: Std.int(f(node, "beatInterval", f(node, "interval", 2))),
                                beatOffset: Std.int(f(node, "beatOffset", 0)),
                                graphicSize: node.get("graphicSize") != null ? Std.parseInt(node.get("graphicSize")) : null,
                                blend: node.get("blend"),
                                angle: f(node, "angle", 0)
                            };
                            for (a in node.elementsNamed("anim"))
                                (def.anims:Array<Dynamic>).push({name: a.get("name"), prefix: a.get("anim") != null ? a.get("anim") : a.get("prefix"),
                                    fps: f(a, "fps", 24), loop: a.get("loop") == "true",
                                    indices: cnNumberRange(a.get("indices")),
                                    offX: f(a, "x", 0), offY: f(a, "y", 0),
                                    type: a.get("type") != null ? a.get("type").toLowerCase() : null,
                                    forced: a.get("forced") == "true",
                                    label: a.get("label") == "true"});
                            if (def.path == null && n == "sprite") def.path = def.name;
                            out.backgrounds.push(def);
                        default:
                    }
                }
                trace('[Stage] Stage XML de Codename convertido: $path (${out.backgrounds.length} sprites)');
                return out;
            }
            catch (e:Dynamic) { trace('[Stage] Error leyendo stage XML $path: $e'); }
        }
        return null;
    }

    /** Codename CoolUtil.parseNumberRange: "0,2,4..7" -> [0,2,4,5,6,7]. */
    static function cnNumberRange(str:String):Array<Int>
    {
        var out:Array<Int> = [];
        if (str == null || str.trim().length == 0) return out;
        for (part in str.split(","))
        {
            var t = part.trim();
            var r = t.indexOf("..");
            if (r != -1)
            {
                var a = Std.parseInt(t.substr(0, r)), b = Std.parseInt(t.substr(r + 2));
                if (a == null || b == null) continue;
                if (a <= b) for (k in a...b + 1) out.push(k); else { var k = a; while (k >= b) { out.push(k); k--; } }
            }
            else { var n = Std.parseInt(t); if (n != null) out.push(n); }
        }
        return out;
    }

    var cnBeatSprites:Array<{spr:FlxSprite, anims:Array<{name:String, forced:Bool}>, interval:Int, offset:Int, counted:Int}> = [];

    var _pendingOffsets:Map<String, Array<Float>> = null;
    var cnAnimOffsets:haxe.ds.ObjectMap<FlxSprite, {base:Array<Float>, map:Map<String, Array<Float>>}> = new haxe.ds.ObjectMap();

    function cnPlay(spr:FlxSprite, name:String, forced:Bool):Void
    {
        var ao = cnAnimOffsets.get(spr);
        if (ao != null && ao.map.exists(name)) { var o = ao.map.get(name); spr.offset.set(ao.base[0] + o[0], ao.base[1] + o[1]); }
        if (Std.isOfType(spr, flxanimate.FlxAnimate))
        {
            var fa:flxanimate.FlxAnimate = cast spr;
            if (fa.anim != null) fa.anim.play(name, forced);
            return;
        }
        if (spr.animation.exists(name)) spr.animation.play(name, forced);
    }

    function buildCodenameSprite(d:Dynamic):FlxSprite
    {
        var spr:FlxSprite = null;
        if (d.kind == "solid" || d.kind == "box")
        {
            spr = new FlxSprite(d.x, d.y);
            var col:Int = 0xFF000000;
            if (d.color != null) { var c = flixel.util.FlxColor.fromString(Std.string(d.color)); if (c != null) col = c; }
            spr.makeGraphic(Std.int(Math.max(1, d.width)), Std.int(Math.max(1, d.height)), col);
        }
        else
        {
            var key:String = d.path;
            if (key == null || key.length == 0) return null;
            var full = (stageDir.length > 0 && !key.startsWith(stageDir)) ? stageDir + key : key;
            var anims:Array<Dynamic> = d.anims;
            var spriteType:String = d.animType != null ? d.animType : "loop";
            var beatList:Array<{name:String, forced:Bool}> = [];
            var offsets = new Map<String, Array<Float>>();
            _pendingOffsets = offsets;

            var animateDir:String = null;
            for (k in [full, key])
            {
                var p = Paths.modFolderPath('images/$k/Animation.json');
                if (p != null && sys.FileSystem.exists(p)) { animateDir = haxe.io.Path.directory(p); break; }
            }
            if (animateDir != null)
            {
                var fa = chimera.scripts.HScriptManager._loadAnimateAtlasSys(d.x, d.y, animateDir);
                if (fa == null) return null;
                spr = fa;
                if (anims != null)
                    for (a in anims)
                    {
                        if (a.name == null || a.prefix == null) continue;
                        try
                        {
                            var idx:Array<Int> = a.indices;
                            var fn:Dynamic = (idx != null && idx.length > 0) ? Reflect.field(fa.anim, "addBySymbolIndices") : null;
                            if (fn != null) Reflect.callMethod(fa.anim, fn, [a.name, a.prefix, idx, Std.int(a.fps), a.loop == true]);
                            else fa.anim.addBySymbol(a.name, a.prefix, Std.int(a.fps), a.loop == true);
                        }
                        catch (e:Dynamic) { trace('[Stage] anim de atlas "${a.name}": $e'); }
                    }
            }
            else
            {
                spr = new FlxSprite(d.x, d.y);
                var textureMax = chimera.backend.PerformanceManager.BACKGROUND_TEXTURE_MAX;
                var atlas = (d.packer == true) ? Paths.getPackerAtlas(full) : Paths.getSparrowAtlas(full, null, null, textureMax);
                if (atlas == null) atlas = (d.packer == true) ? Paths.getPackerAtlas(key) : Paths.getSparrowAtlas(key, null, null, textureMax);
                if (atlas != null && atlas.frames != null && atlas.frames.length > 0)
                {
                    spr.frames = atlas;
                    if (anims != null && anims.length > 0)
                    {
                        for (a in anims)
                        {
                            if (a.name == null) continue;
                            var idx:Array<Int> = a.indices;
                            if (idx != null && idx.length > 0)
                            {
                                if (a.prefix == null) spr.animation.add(a.name, idx, Std.int(a.fps), a.loop == true);
                                else spr.animation.addByIndices(a.name, a.prefix, idx, "", Std.int(a.fps), a.loop == true);
                            }
                            else if (a.prefix != null) spr.animation.addByPrefix(a.name, a.prefix, Std.int(a.fps), a.loop == true);
                        }
                    }
                    else
                    {
                        // Codename: sprite con atlas y sin <anim> -> "idle" con todos los frames (loop si el tipo es loop).
                        spr.animation.add("idle", [for (k in 0...atlas.frames.length) k], 24, spriteType == "loop");
                        anims = [{name: "idle", prefix: null, fps: 24, loop: spriteType == "loop", type: null, forced: false, offX: 0, offY: 0}];
                    }
                }
                else
                {
                    var g = Paths.image(full, null, null, textureMax);
                    if (g == null || g.bitmap == null || g.bitmap.width <= 1) g = Paths.image(key, null, null, textureMax);
                    if (g == null || g.bitmap == null || g.bitmap.width <= 1) return null;
                    spr.loadGraphic(g);
                    anims = null;
                }
            }
            // tipo de animación (XMLAnimType): loop -> se reproduce ya; beat -> en beatHit cada beatInterval; none -> nada
            if (anims != null)
            {
                var played = false;
                var startAnim:String = d.startAnim;
                for (a in anims)
                {
                    if (a.name == null) continue;
                    offsets.set(a.name, [a.offX != null ? a.offX : 0, a.offY != null ? a.offY : 0]);
                    var t:String = a.type != null ? a.type : spriteType;
                    if (t == "beat" || t == "onbeat") beatList.push({name: a.name, forced: true});
                    else if (t == "loop" && !played) { cnPlay(spr, a.name, a.forced == true); played = true; }
                }
                if (startAnim != null && startAnim.length > 0) cnPlay(spr, startAnim, true);
                else if (!played && beatList.length == 0 && anims.length > 0 && anims[0].name != null) cnPlay(spr, anims[0].name, false);
                if (beatList.length > 0)
                    cnBeatSprites.push({spr: spr, anims: beatList, interval: (d.beatInterval != null && d.beatInterval > 0) ? d.beatInterval : 2,
                        offset: d.beatOffset != null ? d.beatOffset : 0, counted: 0});
            }
            if (d.color != null) { var c2 = flixel.util.FlxColor.fromString(Std.string(d.color)); if (c2 != null) spr.color = c2; }
        }
        var sourceFrames = spr.frames;
        var textureRatio = sourceFrames != null ? Paths.imageResizeRatio(sourceFrames.parent) : 1.0;
        if (textureRatio <= 0 || Math.isNaN(textureRatio)) textureRatio = 1.0;
        spr.scale.set(d.scaleX / textureRatio, d.scaleY / textureRatio);
        if (d.graphicSize != null && d.graphicSize > 0) spr.setGraphicSize(d.graphicSize, d.graphicSize);
        var updatesHitbox = d.updateHitbox == true || d.kind == "solid" || d.kind == "box";
        // El origen centrado se recalcula al asignar el frame. Escala inversa conserva el encuadre original;
        // mover x/y aquí desplazaría el sprite cuando Codename deja updateHitbox desactivado.
        // Codename solo llama updateHitbox con updateHitbox="true"; los sprites de color (solid/box) siempre.
        if (updatesHitbox) spr.updateHitbox();
        if (_pendingOffsets != null)
        {
            var any = false;
            for (k => v in _pendingOffsets) if (v[0] != 0 || v[1] != 0) { any = true; break; }
            if (any) cnAnimOffsets.set(spr, {base: [spr.offset.x, spr.offset.y], map: _pendingOffsets});
            _pendingOffsets = null;
        }
        spr.scrollFactor.set(d.scrollX, d.scrollY);
        spr.alpha = d.alpha;
        spr.flipX = d.flipX == true;
        if (d.flipY == true) spr.flipY = true;
        if (d.angle != null && d.angle != 0) spr.angle = d.angle;
        if (d.blend != null)
        {
            // BlendMode.fromString es privado en openfl 9.5 -> mapeo propio (mismos nombres que Codename/openfl)
            var bm:Null<openfl.display.BlendMode> = switch (Std.string(d.blend).toLowerCase())
            {
                case "add": openfl.display.BlendMode.ADD;
                case "multiply": openfl.display.BlendMode.MULTIPLY;
                case "screen": openfl.display.BlendMode.SCREEN;
                case "overlay": openfl.display.BlendMode.OVERLAY;
                case "lighten": openfl.display.BlendMode.LIGHTEN;
                case "darken": openfl.display.BlendMode.DARKEN;
                case "difference": openfl.display.BlendMode.DIFFERENCE;
                case "subtract": openfl.display.BlendMode.SUBTRACT;
                case "invert": openfl.display.BlendMode.INVERT;
                case "hardlight": openfl.display.BlendMode.HARDLIGHT;
                case "normal": openfl.display.BlendMode.NORMAL;
                default: null;
            };
            if (bm != null) spr.blend = bm;
        }
        // A reduced texture is restored to its original stage scale above, so smooth that upscale
        // even when the global preference is off. Full-resolution pixel art keeps its own setting.
        spr.antialiasing = textureRatio < 1.0 || ((d.antialiasing == true) && ClientPrefs.globalAntialiasing);
        return spr;
    }

    #if HSCRIPT_ALLOWED
    function loadStageScript(stageName:String):Void
    {
        try
        {
            var scriptFile = 'stages/$stageName.hx';
            var path = Paths.modFolderPath(scriptFile);
            if (path == null || !sys.FileSystem.exists(path))
                path = Paths.getPreloadPath(scriptFile);

            if (path == null || !sys.FileSystem.exists(path))
            {
                var luaFile = 'stages/$stageName.lua';
                path = Paths.modFolderPath(luaFile);
                if (path == null || !sys.FileSystem.exists(path))
                    path = Paths.getPreloadPath(luaFile);
            }

            if (path != null && sys.FileSystem.exists(path))
            {
                // Mismo id que precachea LoadingState.taskLoadStageScript (sanitizeScriptId); si difiere, el script se carga dos veces.
                scriptId = "stage_" + HScriptManager.sanitizeScriptId(stageName);
                // callOnCreate = false: onCreate() se dispara en startScript(), cuando PlayState ya creó personajes/notas/HUD,
                // para que addLuaSprite(tag, true) quede por encima.
                HScriptManager.instance.loadScript(scriptId, path, false);
            }
        }
        catch(e:Dynamic) { trace('[Stage] Error cargando script: $e'); }
    }
    #end

    function loadBackgrounds(stageName:String, skipGeneric:Bool = false):Bool
    {
        if (data.backgrounds != null && data.backgrounds.length > 0)
        {
            var anyLoaded = false;
            for (bgDef in data.backgrounds)
            {
                if (bgDef != null && bgDef.codename == true)
                {
                    try
                    {
                        var cs = buildCodenameSprite(bgDef);
                        if (cs != null)
                        {
                            if (bgDef.name != null) stageSprites.set(Std.string(bgDef.name), cs);
                            if (bgDef.front == true) foregroundSprites.push(cs);
                            else
                            {
                                add(cs);
                                if (bgDef.kind != "solid" && bgDef.kind != "box") backgroundImages.push(cs);
                            }
                            anyLoaded = true;
                        }
                    }
                    catch (e:Dynamic) { trace('[Stage] Error en sprite XML: $e'); }
                    continue;
                }
                try
                {
                    var path:String = bgDef.path;
                    if (path == null || path.length == 0) continue;
                    var scrollX:Float = (bgDef.scrollX != null) ? bgDef.scrollX : 1.0;
                    var scrollY:Float = (bgDef.scrollY != null) ? bgDef.scrollY : 1.0;
                    var scaleX:Float = (bgDef.scaleX != null) ? bgDef.scaleX : 1.0;
                    var scaleY:Float = (bgDef.scaleY != null) ? bgDef.scaleY : 1.0;
                    var x:Float = (bgDef.x != null) ? bgDef.x : 0;
                    var y:Float = (bgDef.y != null) ? bgDef.y : 0;
                    var alpha:Float = (bgDef.alpha != null) ? bgDef.alpha : 1.0;
                    var color:Null<Int> = bgDef.color;
                    var finalPath = path;
                    if (stageDir.length > 0 && !finalPath.startsWith(stageDir))
                        finalPath = stageDir + finalPath;
                    var maxTexture = chimera.backend.PerformanceManager.BACKGROUND_TEXTURE_MAX;
                    var graphic = Paths.image(finalPath, null, null, maxTexture);
                    if (graphic == null || graphic.bitmap == null || graphic.bitmap.width <= 1)
                        graphic = Paths.image(path, null, null, maxTexture);
                    if (graphic != null && graphic.bitmap != null && graphic.bitmap.width > 1)
                    {
                        var bg = new FlxSprite(x, y);
                        bg.loadGraphic(graphic);
                        var textureRatio = Paths.imageResizeRatio(graphic);
                        if (textureRatio <= 0 || Math.isNaN(textureRatio)) textureRatio = 1.0;
                        bg.scale.set(scaleX / textureRatio, scaleY / textureRatio);
                        bg.updateHitbox();
                        bg.scrollFactor.set(scrollX, scrollY);
                        bg.antialiasing = Paths.needsResizeSmoothing(graphic) || ClientPrefs.globalAntialiasing;
                        bg.alpha = alpha;
                        if (color != null) bg.color = color;
                        add(bg);
                        backgroundImages.push(bg);
                        anyLoaded = true;
                    }
                }
                catch(e:Dynamic) { trace('[Stage] Error cargando fondo: $e'); }
            }
            if (anyLoaded) return true;
        }
        else if (!skipGeneric)
        {
            var basePaths:Array<String> = [];
            if (stageDir != null && stageDir.length > 0)
            {
                basePaths.push(stageDir + 'bg');
                basePaths.push('stages/' + stageDir + 'bg');
                basePaths.push('images/' + stageDir + 'bg');
                basePaths.push(Paths.modFolderPath('stages/' + stageDir + 'bg'));
                basePaths.push(Paths.modFolderPath('images/' + stageDir + 'bg'));
            }
            basePaths.push(stageName + '/bg');
            basePaths.push('stages/' + stageName + '/bg');
            basePaths.push('images/' + stageName + '/bg');
            basePaths.push(Paths.modFolderPath('stages/' + stageName + '/bg'));
            basePaths.push(Paths.modFolderPath('images/' + stageName + '/bg'));
            basePaths.push('bg');
            for (base in basePaths)
            {
                var graphic = Paths.image(base, null, null, chimera.backend.PerformanceManager.BACKGROUND_TEXTURE_MAX);
                if (graphic != null && graphic.bitmap != null && graphic.bitmap.width > 1)
                {
                    var bg = new FlxSprite(0, 0);
                    bg.loadGraphic(graphic);
                    var smoothResize = Paths.needsResizeSmoothing(graphic);
                    bg.setGraphicSize(Std.int(FlxG.width * 1.2), Std.int(FlxG.height * 1.2));
                    bg.updateHitbox();
                    bg.screenCenter();
                    bg.scrollFactor.set(1, 1);
                    bg.antialiasing = smoothResize || ClientPrefs.globalAntialiasing;
                    add(bg);
                    backgroundImages.push(bg);
                    return true;
                }
            }
        }
        return false;
    }

    function buildDefaultBg():Void
    {
        var bg = new FlxSprite().makeGraphic(Std.int(FlxG.width * 1.2), Std.int(FlxG.height * 1.2), 0xFF1a1a2e);
        bg.scrollFactor.set(1, 1);
        bg.screenCenter();
        // No asignar cameras aquí: un sprite con cameras propias no hereda el stage.cameras = [camGame]
        // que PlayState.setupStage() pone después de construir el Stage.
        add(bg);
    }

    public function updateScript(elapsed:Float):Void
    {
        #if HSCRIPT_ALLOWED
        // El despacho global (ModScriptManager.updateScripts) ya entrega onUpdate a los scripts activos; aquí se duplicaría.
        if (scriptId != null && scriptId.length > 0 && !HScriptManager.instance.isActive(scriptId))
        {
            try
            {
                HScriptManager.instance.call(scriptId, "onUpdate", [elapsed]);
            }
            catch(e:Dynamic) { trace('[Stage] Error en updateScript: $e'); }
        }
        #end
    }

    public function beatHit(curBeat:Int):Void
    {
        for (b in cnBeatSprites)
        {
            if (b.spr == null || !b.spr.exists || b.anims.length == 0) continue;
            if ((curBeat + b.offset) % b.interval != 0) continue;
            var a = b.anims[b.counted % b.anims.length];
            b.counted++;
            try { cnPlay(b.spr, a.name, a.forced); } catch (e:Dynamic) {}
        }
        #if HSCRIPT_ALLOWED
        if (scriptId != null && scriptId.length > 0 && !HScriptManager.instance.isActive(scriptId))
        {
            try
            {
                HScriptManager.instance.call(scriptId, "onBeatHit", [curBeat]);
            }
            catch(e:Dynamic) { trace('[Stage] Error en beatHit: $e'); }
        }
        #end
    }

    public function stepHit(curStep:Int):Void
    {
        #if HSCRIPT_ALLOWED
        if (scriptId != null && scriptId.length > 0 && !HScriptManager.instance.isActive(scriptId))
        {
            try
            {
                HScriptManager.instance.call(scriptId, "onStepHit", [curStep]);
            }
            catch(e:Dynamic) { trace('[Stage] Error en stepHit: $e'); }
        }
        #end
    }

    override public function destroy():Void
    {
        #if HSCRIPT_ALLOWED
        if (scriptId != null && scriptId.length > 0)
            HScriptManager.instance.unloadScript(scriptId);
        #end
        super.destroy();
    }
}
