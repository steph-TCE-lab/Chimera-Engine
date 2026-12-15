package chimera.objects;

import flixel.FlxCamera;
import flixel.math.FlxPoint;
import flixel.math.FlxMath;
import flixel.math.FlxRect;
import flixel.FlxG;
import chimera.backend.BackgroundMirror;
import openfl.filters.BitmapFilter;
import openfl.filters.ShaderFilter;

class SwagCamera extends FlxCamera
{
    public var sceneMirror:BackgroundMirror = null;
    var _targetZoom:Float  = 1.0;
    var _zoomLerp:Float    = 0.05;
    var _zoomActive:Bool   = false;
    // Filtros efectivos: filters sin los ShaderFilter neutros (ver ShaderManager.isIdentityShader).
    var _fxFilters:Array<BitmapFilter> = null;
    var _fxApplied:Bool = false;
    var _reuseShaderFilters:Bool = false;
    public var debugSkip:Int = -1;
    public var debugNoFilters:Bool = false;

    public function new(x:Int = 0, y:Int = 0, width:Int = 0, height:Int = 0, zoom:Float = 1)
    {
        if (width <= 0) width = FlxG.width;
        if (height <= 0) height = FlxG.height;
        super(x, y, width, height, zoom);
        if (scroll == null) scroll = FlxPoint.get();
    }

    override public function snapToTarget():Void
    {
        if (target == null) return;
        scroll.x = target.x - width * 0.5;
        scroll.y = target.y - height * 0.5;
    }

    public function lerpZoomTo(target:Float, lerp:Float = 0.05):Void
    {
        _targetZoom  = target;
        _zoomLerp    = lerp;
        _zoomActive  = true;
    }

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);
        if (_zoomActive)
        {
            zoom = FlxMath.lerp(zoom, _targetZoom, _zoomLerp * 60 * elapsed);
            if (Math.abs(zoom - _targetZoom) < 0.001)
            {
                zoom        = _targetZoom;
                _zoomActive = false;
            }
        }
    }

    /**
     * Omite los ShaderFilter neutros solo al dibujar (flashSprite); filters, lo que ven los scripts, no se toca.
     * La ruta de filtros nativos conserva super.render(); los ShaderFilter reutilizan su composición.
     */
    @:allow(flixel.system.frontEnds.CameraFrontEnd)
    override function render():Void
    {
        // Flixel 6.2 render resets filters before drawing the same stack. ShaderFilter clones
        // share their shader, so keep that composition and invalidate the applied instances.
        _reuseShaderFilters = true;
        if (filtersEnabled && filters != null)
            for (filter in filters)
                if (!Std.isOfType(filter, ShaderFilter)) { _reuseShaderFilters = false; break; }
        if (_reuseShaderFilters)
        {
            @:privateAccess var item = _headOfDrawStack;
            while (item != null)
            {
                item.render(this);
                item = item.next;
            }
        }
        else super.render();
        if (sceneMirror != null) sceneMirror.renderScene();
        try { _applyEffectiveFilters(); } catch (e:Dynamic) {}
        try { _clipFilterBounds(); } catch (e:Dynamic) {}
    }

    override public function fill(color:flixel.util.FlxColor, blendAlpha:Bool = true, fxAlpha:Float = 1.0,
        ?graphics:openfl.display.Graphics):Void
    {
        if (FlxG.renderTile && graphics == null && sceneMirror != null && sceneMirror.fillBackground(color, blendAlpha, fxAlpha)) return;
        super.fill(color, blendAlpha, fxAlpha, graphics);
    }

    override public function containsRect(rect:FlxRect):Bool
    {
        if (sceneMirror != null && sceneMirror.captureCulling)
        {
            var area = sceneMirror.captureBounds;
            if (rect.right > area.x && rect.x < area.right && rect.bottom > area.y && rect.y < area.bottom)
            {
                rect.putWeak();
                return true;
            }
        }
        return super.containsRect(rect);
    }

    override public function containsPoint(point:FlxPoint, width:Float = 0, height:Float = 0):Bool
    {
        if (sceneMirror != null && sceneMirror.captureCulling)
        {
            var area = sceneMirror.captureBounds;
            if (point.x + width > area.x && point.x < area.right && point.y + height > area.y && point.y < area.bottom)
            {
                point.putWeak();
                return true;
            }
        }
        return super.containsPoint(point, width, height);
    }

    var _clipShiftX:Float = 0;
    var _clipShiftY:Float = 0;
    var _clipLastX:Float = Math.NaN;
    var _clipLastY:Float = Math.NaN;

    /**
     * Con filtros, OpenFL crea un bitmap por filtro con los bounds de flashSprite, que incluyen todo lo dibujado fuera de pantalla
     * (camGame de rejVIP 7279x5571 con 6 filtros; 'white' de Hello2021 1.3M px). Costo de GPU enorme o fallo de textura.
     * scrollRect de flashSprite = vista de la cámara (OpenFL traslada el contenido por -scrollRect.x/y, así que flashSprite.x/y
     * se compensa en el mismo valor; Flixel reasigna x/y en update() cada frame, por eso se re-aplica acá).
     */
    function _clipFilterBounds():Void
    {
        var fs = flashSprite;
        if (fs == null) return;
        var holder = (canvas != null) ? canvas.parent : null;
        // OpenFL clones scrollRect and copies filters in their public getters.
        // Read the live objects here; writes still go through the public setter.
        @:privateAccess var view = (holder != null) ? holder.__scrollRect : null;
        @:privateAccess var applied = fs.__filters;
        @:privateAccess var cur = fs.__scrollRect;
        var want = applied != null && applied.length > 0 && view != null && view.width > 0 && view.height > 0;
        if (want)
        {
            var rx = holder.x + view.x * holder.scaleX;
            var ry = holder.y + view.y * holder.scaleY;
            var rw = view.width * holder.scaleX;
            var rh = view.height * holder.scaleY;
            if (cur == null || cur.x != rx || cur.y != ry || cur.width != rw || cur.height != rh)
                fs.scrollRect = new openfl.geom.Rectangle(rx, ry, rw, rh);
            // Flixel dejó fs.x/y frescos en update(): si coinciden con lo último escrito acá, ya están compensados.
            if (!(fs.x == _clipLastX && fs.y == _clipLastY && _clipShiftX == rx && _clipShiftY == ry))
            {
                fs.x += rx;
                fs.y += ry;
                _clipShiftX = rx;
                _clipShiftY = ry;
            }
            _clipLastX = fs.x;
            _clipLastY = fs.y;
        }
        else if (cur != null)
        {
            if (fs.x == _clipLastX && fs.y == _clipLastY) { fs.x -= _clipShiftX; fs.y -= _clipShiftY; }
            fs.scrollRect = null;
            _clipShiftX = _clipShiftY = 0;
            _clipLastX = _clipLastY = Math.NaN;
        }
    }

    function _applyEffectiveFilters():Void
    {
        if (flashSprite == null) return;
        if (debugNoFilters || !filtersEnabled)
        {
            if (debugNoFilters || _reuseShaderFilters)
            {
                flashSprite.filters = null;
                _fxFilters = null;
            }
            return;
        }
        var keep:Int = 0;
        if (filters != null) for (k in 0...filters.length) if (!_skip(k)) keep++;
        // Array nuevo solo si cambió la composición (OpenFL puede cachear por referencia).
        var same:Bool = (_fxFilters != null && _fxFilters.length == keep);
        if (same)
        {
            var i:Int = 0;
            if (filters != null) for (k in 0...filters.length) if (!_skip(k)) { if (_fxFilters[i] != filters[k]) { same = false; break; } i++; }
        }
        if (same && _reuseShaderFilters)
        {
            @:privateAccess var applied = flashSprite.__filters;
            if ((applied == null ? 0 : applied.length) != keep) same = false;
            else for (i in 0...keep)
            {
                var expected:ShaderFilter = cast _fxFilters[i];
                if (!Std.isOfType(applied[i], ShaderFilter)) { same = false; break; }
                var actual:ShaderFilter = cast applied[i];
                if (actual.shader != expected.shader || actual.blendMode != expected.blendMode
                    || actual.topExtension != expected.topExtension || actual.bottomExtension != expected.bottomExtension
                    || actual.leftExtension != expected.leftExtension || actual.rightExtension != expected.rightExtension)
                { same = false; break; }
            }
        }
        if (same && (_reuseShaderFilters || (filters == null ? keep == 0 : keep == filters.length)))
        {
            if (_reuseShaderFilters)
            {
                @:privateAccess var applied = flashSprite.__filters;
                if (applied != null)
                    for (filter in applied)
                        if (Std.isOfType(filter, ShaderFilter)) (cast filter:ShaderFilter).invalidate();
            }
            return;
        }
        if (!same)
        {
            _fxFilters = filters == null ? [] : [for (k in 0...filters.length) if (!_skip(k)) filters[k]];
        }
        flashSprite.filters = (_fxFilters.length > 0) ? _fxFilters : null;
    }

    inline function _skip(k:Int):Bool return k == debugSkip || _isNeutral(filters[k]);

    static inline function _isNeutral(f:BitmapFilter):Bool
    {
        return f != null && Std.isOfType(f, ShaderFilter) && chimera.backend.ShaderManager.isIdentityShader((cast f : ShaderFilter).shader);
    }

    override public function destroy():Void
    {
        if (sceneMirror != null) sceneMirror.destroy();
        super.destroy();
    }
}
