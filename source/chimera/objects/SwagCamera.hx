package chimera.objects;

import flixel.FlxCamera;
import flixel.math.FlxPoint;
import flixel.math.FlxMath;
import flixel.FlxG;
import openfl.filters.BitmapFilter;
import openfl.filters.ShaderFilter;

class SwagCamera extends FlxCamera
{
    var _targetZoom:Float  = 1.0;
    var _zoomLerp:Float    = 0.05;
    var _zoomActive:Bool   = false;
    // Ronda 55y: filtros efectivos (sin los ShaderFilter neutros, ver ShaderManager.isIdentityShader).
    var _fxFilters:Array<BitmapFilter> = null;
    var _fxApplied:Bool = false;
    /** Ronda 169 (F8 en PlayState): índice del filtro que NO se dibuja, para encontrar cuál deja la cámara en negro. -1 = ninguno. */
    public var debugSkip:Int = -1;
    /** Ronda 169 (F9): no dibujar ningún filtro de esta cámara. */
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
     * Ronda 55y: omite los ShaderFilter cuyo shader es neutro este frame (pasada de pantalla completa que no
     * cambia nada). `filters` (lo que ven/modifican los scripts) no se toca; solo lo que se dibuja (flashSprite).
     * Sin filtros neutros se deja `filters` tal cual, igual que Flixel.
     */
    /**
     * Ronda 171: flixel 6.1 FlxCamera.render() hace "flashSprite.filters = filtersEnabled ? filters : null" CADA frame,
     * después de update(): lo que se ponía en update se pisaba (el salteo de filtros neutros de r55y nunca tuvo efecto, ni F8/F9).
     * Ahora se aplica en render(), después de super.render().
     */
    @:allow(flixel.system.frontEnds.CameraFrontEnd)
    override function render():Void
    {
        super.render();
        try { _applyEffectiveFilters(); } catch (e:Dynamic) {}
    }

    function _applyEffectiveFilters():Void
    {
        if (flashSprite == null) return;
        if (debugNoFilters || !filtersEnabled || filters == null || filters.length == 0)
        {
            if (debugNoFilters) flashSprite.filters = null;
            return; // sin filtros: queda lo que puso Flixel
        }
        var keep:Int = 0;
        for (k in 0...filters.length) if (!_skip(k)) keep++;
        if (keep == filters.length) return; // Flixel ya asignó "filters"
        // Array nuevo solo si cambió la composición (OpenFL puede cachear por referencia).
        var same:Bool = (_fxFilters != null && _fxFilters.length == keep);
        if (same)
        {
            var i:Int = 0;
            for (k in 0...filters.length) if (!_skip(k)) { if (_fxFilters[i] != filters[k]) { same = false; break; } i++; }
        }
        if (!same) _fxFilters = [for (k in 0...filters.length) if (!_skip(k)) filters[k]];
        flashSprite.filters = (_fxFilters.length > 0) ? _fxFilters : null;
    }

    inline function _skip(k:Int):Bool return k == debugSkip || _isNeutral(filters[k]);

    static inline function _isNeutral(f:BitmapFilter):Bool
    {
        return f != null && Std.isOfType(f, ShaderFilter) && chimera.backend.ShaderManager.isIdentityShader((cast f : ShaderFilter).shader);
    }

    override public function destroy():Void
    {
        super.destroy();
    }
}