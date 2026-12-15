package chimera.states.editors;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxBasic;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import chimera.backend.Paths;
import chimera.ui.PsychUIBox;
import chimera.ui.PsychUIButton;
import chimera.ui.PsychUIInputText;
import chimera.ui.PsychUICheckBox;
import chimera.ui.PsychUIRadioGroup;

/** Chart workspace layout uses the native Chimera palette and fonts. */
class ChartEditorTheme
{
    public static inline var COL_BG:Int=EditorTheme.COL_BG;
    public static inline var COL_PANEL:Int=EditorTheme.COL_PANEL;
    public static inline var COL_PANEL_EDGE:Int=EditorTheme.COL_PANEL_EDGE;
    public static inline var COL_ACCENT:Int=EditorTheme.COL_ACCENT;
    public static inline var COL_TEXT:Int=EditorTheme.COL_TEXT;
    public static inline var COL_TEXT_DIM:Int=EditorTheme.COL_TEXT_DIM;
    public static inline var COL_SELECTED_BG:Int=EditorTheme.COL_SELECTED_BG;
    public static inline var COL_OK:Int=EditorTheme.COL_OK;
    public static inline var COL_WARN:Int=EditorTheme.COL_WARN;

    public static function bodyFont():String {
        var font=Paths.font("vcr.ttf");return font!=null ? font : "_sans";
    }
    public static function titleFont():String {
        var font=Paths.font("HTF.ttf");return font!=null ? font : bodyFont();
    }
    public static function buildBackground():FlxSprite {
        var background=EditorTheme.buildBackground();background.color=0xFF544565;background.active=false;return background;
    }
    public static function addWorkspace(state:FlxState,x:Float,y:Float,w:Int,h:Int,label:String):Void {
        var bg=new FlxSprite(x,y).makeGraphic(w,h,COL_BG);bg.active=false;state.add(bg);
        var edge=new FlxSprite(x,y).makeGraphic(w,3,COL_PANEL_EDGE);edge.active=false;state.add(edge);
        var text=new FlxText(x+12,y+8,w-24,label,12);text.setFormat(bodyFont(),12,COL_TEXT_DIM);text.active=false;state.add(text);
    }
    public static function styleState(state:FlxState):Void {
        for(member in state.members) if(Std.isOfType(member,PsychUIBox) || Std.isOfType(member,PsychUIButton)) styleWidget(member);
    }
    public static function styleWidget(member:FlxBasic):Void {
        if(member==null) return;
        if(Std.isOfType(member,PsychUIBox)) {
            var box:PsychUIBox=cast member;box.bg.color=COL_PANEL;box.bg.alpha=1;
            box.selectedStyle={bgColor:COL_ACCENT,textColor:COL_BG,bgAlpha:1};
            box.hoverStyle={bgColor:COL_SELECTED_BG,textColor:COL_TEXT,bgAlpha:1};
            box.unselectedStyle={bgColor:COL_BG,textColor:COL_TEXT_DIM,bgAlpha:1};
            for(tab in box.tabs) {tab.text.font=bodyFont();tab.text.size=12;for(child in tab.menu.members) styleWidget(child);}
            box.forceCheckNext=true;
        } else if(Std.isOfType(member,PsychUIButton)) {
            var button:PsychUIButton=cast member;
            button.normalStyle={bgColor:COL_BG,textColor:COL_TEXT,bgAlpha:1};
            button.hoverStyle={bgColor:COL_SELECTED_BG,textColor:COL_TEXT,bgAlpha:1};
            button.clickStyle={bgColor:COL_ACCENT,textColor:COL_BG,bgAlpha:1};
            button.text.font=bodyFont();button.text.size=12;button.text.wordWrap=false;button.text.updateHitbox();
            button.text.x=button.bg.x;button.text.y=button.bg.y+(button.bg.height-button.text.height)/2;button.forceCheckNext=true;
        } else if(Std.isOfType(member,PsychUIInputText)) {
            var input:PsychUIInputText=cast member;input.bg.color=COL_PANEL_EDGE;input.behindText.color=COL_BG;
            input.textObj.color=COL_TEXT;input.selection.color=COL_SELECTED_BG;input.caret.color=COL_TEXT;
        } else if(Std.isOfType(member,PsychUICheckBox)) {
            var check:PsychUICheckBox=cast member;check.box.color=COL_SELECTED_BG;check.checkMark.color=COL_ACCENT;check.text.color=COL_TEXT;
        } else if(Std.isOfType(member,PsychUIRadioGroup)) {
            var radio:PsychUIRadioGroup=cast member;for(item in radio.radios) styleWidget(item);
        } else if(Std.isOfType(member,FlxText)) {
            var label:FlxText=cast member;if(label.color!=COL_ACCENT && label.color!=COL_WARN && label.color!=COL_OK) label.color=COL_TEXT;
        } else if(Std.isOfType(member,FlxSpriteGroup)) {
            var group:FlxSpriteGroup=cast member;for(child in group.members) styleWidget(child);
        }
    }
}
