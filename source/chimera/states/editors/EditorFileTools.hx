package chimera.states.editors;

import flixel.FlxState;
import flixel.FlxCamera;
import haxe.Json;
import sys.FileSystem;
import sys.io.File;
using StringTools;

class EditorFileTools
{
    public static function merge(original:Dynamic, edited:Dynamic):Dynamic
    {
        var result:Dynamic = original != null ? Json.parse(Json.stringify(original)) : {};
        for (key in Reflect.fields(edited)) Reflect.setField(result, key, Reflect.field(edited, key));
        return result;
    }

    public static function safeName(name:String):String
    {
        var value = name == null ? "" : name.trim();
        if (value.length == 0 || value == "." || value == "..") throw "Nombre de archivo vacío o inválido.";
        for (character in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"])
            if (value.indexOf(character) >= 0) throw "Nombre de archivo inválido.";
        return value;
    }

    public static function number(value:Dynamic, label:String):Float
    {
        if ((!Std.isOfType(value, Int) && !Std.isOfType(value, Float)) || !Math.isFinite(cast value))
            throw label + ": se esperaba un número finito.";
        return cast value;
    }

    public static function pair(value:Dynamic, label:String):Array<Float>
    {
        if (!Std.isOfType(value, Array) || (cast value:Array<Dynamic>).length < 2) throw label + ": se esperaban dos valores.";
        return [number(value[0], label), number(value[1], label)];
    }

    public static function choose(state:FlxState, title:String, roots:Array<String>, selected:String->Void,
        error:String->Void, ?camera:FlxCamera):Void
    {
        var files:Array<String> = [];
        try
        {
            for (root in roots)
            {
                if (root == null || !FileSystem.exists(root) || !FileSystem.isDirectory(root)) continue;
                for (name in FileSystem.readDirectory(root))
                {
                    var path = root + "/" + name;
                    if (!FileSystem.isDirectory(path) && name.toLowerCase().endsWith(".json") && !files.contains(path)) files.push(path);
                }
            }
            files.sort(Reflect.compare);
            if (files.length == 0) { error("No se encontraron archivos JSON en las carpetas de este editor."); return; }
        }
        catch (e:Dynamic) { error(Std.string(e)); return; }
        function page(index:Int):Void
        {
            var panel = new EditorQuickPanel(title);

            panel.setOpener(state);
            if (camera != null) panel.setCamera(camera);
            panel.setSaveStyle('Elegir archivo · página ${index + 1}/${Math.ceil(files.length / 4)}');
            for (i in index * 4...Std.int(Math.min(files.length, index * 4 + 4)))
            {
                var path = files[i];
                panel.addDetailButton(haxe.io.Path.withoutDirectory(path), haxe.io.Path.directory(path), ChartEditorTheme.COL_TEXT, function() {
                    state.closeSubState();
                    selected(path);
                });
            }
            if (index > 0) panel.addButton("Anterior", ChartEditorTheme.COL_ACCENT, function() { state.closeSubState(); page(index - 1); });
            if ((index + 1) * 4 < files.length) panel.addButton("Siguiente", ChartEditorTheme.COL_ACCENT, function() { state.closeSubState(); page(index + 1); });
            panel.addButton("Cancelar", ChartEditorTheme.COL_TEXT_DIM, function() state.closeSubState());
            state.openSubState(panel);
        }
        page(0);
    }
}
