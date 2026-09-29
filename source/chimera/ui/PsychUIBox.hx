package chimera.ui;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxCamera;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxPoint;
import flixel.util.FlxColor;

typedef UIStyleData = {
    var bgColor:FlxColor;
    var textColor:FlxColor;
    var bgAlpha:Float;
}

/**
 * Ventana flotante arrastrable con pestañas — la base real del sistema de
 * UI de Psych. Cada pestaña (PsychUITab) tiene su propio grupo de
 * widgets, y solo el contenido de la pestaña seleccionada se dibuja.
 * Doble-click en la pestaña activa minimiza/restaura la ventana.
 */
class PsychUIBox extends FlxSpriteGroup
{
    public static final CLICK_EVENT = "uibox_click";
    public static final MINIMIZE_EVENT = "uibox_minimize";
    public static final DRAG_EVENT = "uibox_drag";
    public static final DROP_EVENT = "uibox_drop";

    public var tabs(default, null):Array<PsychUITab> = [];
    public var selectedTab(default, set):PsychUITab = null;
    public var selectedIndex(default, set):Int = -1;
    public var selectedName(default, set):String = null;

    public var bg:FlxSprite;

    public var selectedStyle:UIStyleData = { bgColor: FlxColor.WHITE, textColor: FlxColor.BLACK, bgAlpha: 1 };
    public var hoverStyle:UIStyleData = { bgColor: FlxColor.WHITE, textColor: FlxColor.BLACK, bgAlpha: 0.6 };
    public var unselectedStyle:UIStyleData = { bgColor: FlxColor.BLACK, textColor: FlxColor.WHITE, bgAlpha: 0.6 };

    public var canMove:Bool = true;
    public var canMinimize(default, set):Bool = true;
    public var isMinimized(default, set):Bool = false;
    public var minimizeOnFocusLost:Bool = false;

    public function new(x:Float, y:Float, width:Int, height:Int, ?tabNames:Array<String>)
    {
        super(x, y);

        bg = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
        bg.color = FlxColor.BLACK;
        bg.alpha = 0.6;
        add(bg);

        if (tabNames != null)
        {
            for (name in tabNames)
            {
                var createdTab = new PsychUITab(name);
                tabs.push(createdTab);
                add(createdTab);
            }
        }

        resize(width, height);
        selectedIndex = 0;
        forceCheckNext = true;
    }

    var _draggingPos:FlxPoint;
    var _draggingPoint:FlxPoint;
    var _pressedBox:Bool = false;
    var _draggingBox:Bool = false;
    var _lastTab:PsychUITab;
    var _lastClick:Float = 0;

    public var forceCheckNext:Bool = false;
    public var broadcastBoxEvents:Bool = true;

    override public function update(elapsed:Float):Void
    {
        super.update(elapsed);

        _lastClick += elapsed;
        if (!FlxG.mouse.released && _draggingBox && canMove)
        {
            var newPoint = FlxG.mouse.getViewPosition(camera);
            setPosition(_draggingPos.x - (_draggingPoint.x - newPoint.x), _draggingPos.y - (_draggingPoint.y - newPoint.y));
        }
        else
        {
            var wasDragging = _draggingBox;
            _draggingPos = null;
            _draggingPoint = null;
            _draggingBox = false;
            if (FlxG.mouse.released)
            {
                if (_pressedBox) forceCheckNext = true;
                _pressedBox = false;
            }
            if (wasDragging && broadcastBoxEvents) PsychUIEventHandler.event(DROP_EVENT, this);
        }

        for (tab in tabs)
        {
            tab.scrollFactor.set(scrollFactor.x, scrollFactor.y);
            tab.text.scrollFactor.set(scrollFactor.x, scrollFactor.y);
        }

        var ignoreTabUpdate = false;
        if (forceCheckNext || FlxG.mouse.justMoved || FlxG.mouse.justPressed || FlxG.mouse.justReleased)
        {
            forceCheckNext = false;
            for (tab in tabs)
            {
                if (FlxG.mouse.overlaps(tab, camera))
                {
                    tab.color = hoverStyle.bgColor;
                    tab.alpha = hoverStyle.bgAlpha;
                    tab.text.color = hoverStyle.textColor;

                    if (FlxG.mouse.justPressed) _pressedBox = true;

                    if (!_draggingBox && canMove && _pressedBox && FlxG.mouse.pressed &&
                        (Math.abs(FlxG.mouse.deltaViewX) > 1 || Math.abs(FlxG.mouse.deltaViewY) > 1))
                    {
                        _draggingPos = FlxPoint.weak(x, y);
                        _draggingPoint = FlxG.mouse.getViewPosition(camera);
                        _draggingBox = true;
                        if (broadcastBoxEvents) PsychUIEventHandler.event(DRAG_EVENT, this);
                    }

                    if (FlxG.mouse.justReleased && canMinimize && _lastClick < 0.15 && selectedTab == tab && _lastTab == selectedTab)
                    {
                        ignoreTabUpdate = true;
                        isMinimized = !isMinimized;
                        _lastClick = 0;
                    }

                    if (FlxG.mouse.justPressed)
                    {
                        if (selectedTab != tab)
                        {
                            isMinimized = false;
                            ignoreTabUpdate = true;
                        }
                        _lastTab = selectedTab;
                        selectedTab = tab;
                        _lastClick = 0;
                        if (broadcastBoxEvents) PsychUIEventHandler.event(CLICK_EVENT, this);
                    }
                    else if (selectedTab != tab) continue;
                }

                var style = (selectedTab == tab) ? selectedStyle : unselectedStyle;
                tab.color = style.bgColor;
                tab.alpha = style.bgAlpha;
                tab.text.color = style.textColor;
            }
        }

        if (ignoreTabUpdate)
        {
            if (broadcastBoxEvents) PsychUIEventHandler.event(MINIMIZE_EVENT, this);
        }
        else if (selectedTab != null && !isMinimized)
            selectedTab.updateMenu(this, elapsed);

        if (minimizeOnFocusLost && FlxG.mouse.justPressed && !isMinimized && !FlxG.mouse.overlaps(bg, camera))
        {
            isMinimized = true;
            if (broadcastBoxEvents) PsychUIEventHandler.event(MINIMIZE_EVENT, this);
        }
    }

    override function set_cameras(v:Array<FlxCamera>):Array<FlxCamera>
    {
        for (tab in tabs) tab.cameras = v;
        return super.set_cameras(v);
    }

    override function set_camera(v:FlxCamera):FlxCamera
    {
        for (tab in tabs) tab.camera = v;
        return super.set_camera(v);
    }

    override public function draw():Void
    {
        super.draw();
        if (selectedTab != null && !isMinimized) selectedTab.drawMenu(this);
    }

    override public function destroy():Void
    {
        tabs = null;
        selectedTab = null;
        super.destroy();
    }

    public function addTab(name:String):Void
    {
        var createdTab = new PsychUITab(name);
        tabs.push(createdTab);
        add(createdTab);
        updateTabs();
        if (selectedTab == null) selectedTab = createdTab;
    }

    public var tabHeight:Int = 20;

    public function updateTabs():Void
    {
        var wid = Std.int(bg.width / tabs.length);
        for (num in 0...tabs.length)
        {
            var tab = tabs[num];
            tab.x = x + wid * num;
            tab.resize(wid, tabHeight);
            tab.cameras = cameras;
        }
    }

    var _originalHeight:Int = 0;

    public function resize(width:Int, height:Int):Void
    {
        _originalHeight = height;
        bg.setGraphicSize(width, height);
        bg.updateHitbox();
        updateTabs();
    }

    function set_selectedTab(v:PsychUITab):PsychUITab
    {
        // Escribe los campos "espejo" DIRECTO (sin pasar por sus propios
        // setters) — el original usaba @:bypassAccessor para esto mismo:
        // set_selectedName llama selectedTab = tab, así que si este
        // método llamara "selectedName = v.name" (el setter público) en
        // vez de escribir el campo directo, se generaría una recursión
        // infinita real entre set_selectedTab <-> set_selectedName.
        if (v != null)
        {
            selectedName = v.name; // seguro: ver comentario en set_selectedName
            @:bypassAccessor selectedIndex = tabs.indexOf(v);
        }
        else
        {
            @:bypassAccessor selectedName = null;
            @:bypassAccessor selectedIndex = -1;
        }
        return selectedTab = v;
    }

    function set_selectedName(v:String):String
    {
        if (v == null || v.trim().length < 1) { @:bypassAccessor selectedTab = null; return v; }
        for (tab in tabs)
            if (tab.name == v) { @:bypassAccessor selectedTab = tab; return v; }
        return null;
    }

    function set_selectedIndex(v:Int):Int
    {
        v = Std.int(Math.max(Math.min(v, tabs.length - 1), -1));
        if (v > -1) { @:bypassAccessor selectedTab = tabs[v]; } else { @:bypassAccessor selectedTab = null; }
        return v;
    }

    public function getTab(name:String):PsychUITab
    {
        for (tab in tabs) if (tab.name == name) return tab;
        return null;
    }

    function set_canMinimize(v:Bool):Bool
    {
        isMinimized = false;
        return canMinimize = v;
    }

    function set_isMinimized(v:Bool):Bool
    {
        if (!v) { bg.scale.y = _originalHeight; bg.updateHitbox(); }
        else { bg.scale.y = tabHeight + 20; bg.updateHitbox(); selectedTab = null; }
        return isMinimized = v;
    }
}
