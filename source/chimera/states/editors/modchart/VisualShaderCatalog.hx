package chimera.states.editors.modchart;

import chimera.backend.ModContext;
import chimera.backend.Mods;
import chimera.backend.ShaderManager;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;

typedef VisualShaderPreset =
{
    var title:String;
    var resource:String;
    var uniform:String;
    var value:Float;
}

class VisualShaderCatalog
{
    static final AUTOMATIC = ["iTime", "time", "uTime", "iResolution", "chimeraReducedShaderBudget"];

    public static function validId(value:String):Bool
        return value != null && ~/^[A-Za-z_][A-Za-z0-9_-]{0,79}$/.match(value);

    static function modFolder():String
    {
        var mod = ModContext.activeModDir;
        if (mod == null || mod == "" || mod == "." || mod == ".." || Path.withoutDirectory(mod) != mod) return null;
        return Path.join([Mods.getModsFolder(), mod]);
    }

    public static function modShaderFolder():String
    {
        var root = modFolder();
        return root != null ? Path.join([root, "shaders"]) : null;
    }

    static function files(folder:String, extensions:Array<String>):Array<String>
    {
        if (folder == null || !FileSystem.exists(folder) || !FileSystem.isDirectory(folder)) return [];
        var names = [for (name in FileSystem.readDirectory(folder))
            if (extensions.contains(Path.extension(name).toLowerCase()) && !FileSystem.isDirectory(Path.join([folder, name]))) name];
        names.sort(Reflect.compare);
        return names;
    }

    public static function characterIds():Array<String>
    {
        var root = modFolder();
        if (root == null) return [];
        return [for (name in files(Path.join([root, "characters"]), ["json"])) Path.withoutExtension(name)];
    }

    public static function exists(resource:String, builtins:Array<VisualShaderPreset>):Bool
    {
        if (!validId(resource)) return false;
        if (StringTools.startsWith(resource, "legacy_"))
            return Lambda.exists(builtins, preset -> preset.resource == resource);
        var path = ShaderManager.instance.resolveEditorShaderPath(resource);
        if (path == null) return false;
        var extension = Path.extension(path).toLowerCase();
        return extension == "frag" || extension == "glsl";
    }

    public static function build(builtins:Array<VisualShaderPreset>):Array<VisualShaderPreset>
    {
        var catalog = builtins.filter(preset -> exists(preset.resource, builtins));
        var included = [for (preset in catalog) preset.resource];
        var folders = [modShaderFolder(), "assets/shaders", "shaders"];
        var mod = ModContext.activeModDir;
        if (mod != null && modFolder() != null)
            for (layer in Mods.getContentLayers(mod))
                if (layer != "." && layer != ".." && Path.withoutDirectory(layer) == layer)
                    folders.push(Path.join([Mods.getModsFolder(), layer, "shaders"]));
        for (folder in folders)
            for (name in files(folder, ["frag", "glsl"]))
            {
                var id = Path.withoutExtension(name);
                if (included.contains(id) || !exists(id, builtins)) continue;
                var parameters = uniforms(id);
                included.push(id);
                catalog.push({title: id, resource: id, uniform: parameters.length > 0 ? parameters[0] : "", value: 0.5});
            }
        return catalog;
    }

    public static function uniforms(id:String):Array<String>
    {
        if (!validId(id) || StringTools.startsWith(id, "legacy_")) return [];
        var path = ShaderManager.instance.resolveEditorShaderPath(id);
        if (path == null || FileSystem.stat(path).size > 1048576) return [];
        var source = File.getContent(path);
        source = ~/\/\*[\s\S]*?\*\//g.replace(source, "");
        source = ~/\/\/[^\r\n]*/g.replace(source, "");
        var declaration = ~/\buniform\s+(?:(?:lowp|mediump|highp)\s+)?float\s+([A-Za-z_][A-Za-z0-9_]*)\s*;/g;
        var result:Array<String> = [];
        declaration.map(source, match -> {
            var parameter = match.matched(1);
            if (!AUTOMATIC.contains(parameter) && !result.contains(parameter)) result.push(parameter);
            return "";
        });
        return result;
    }

    public static function importFragment(source:String):String
    {
        var name = Path.withoutDirectory(source);
        var id = Path.withoutExtension(name);
        if (Path.extension(name).toLowerCase() != "frag" || !validId(id) || StringTools.startsWith(id, "legacy_"))
            throw "Elige un .frag con un nombre válido, sin espacios.";
        var folder = modShaderFolder();
        if (folder == null) throw "Abre una canción de un mod para importar filtros.";
        var vertex = Path.withoutExtension(source) + ".vert";
        var inputs = [{source: source, destination: Path.join([folder, id + ".frag"])}];
        if (FileSystem.exists(vertex) && !FileSystem.isDirectory(vertex))
            inputs.push({source: vertex, destination: Path.join([folder, id + ".vert"])});
        var existingResource = ShaderManager.instance.resolveEditorShaderPath(id);
        if (existingResource != null && !FileSystem.exists(inputs[0].destination))
        {
            var incoming = File.getBytes(source);
            if (FileSystem.stat(existingResource).size != incoming.length || File.getBytes(existingResource).compare(incoming) != 0)
                throw "Ese nombre ya identifica otro filtro. Renombra el archivo que quieres importar.";
        }
        var copies = [];
        for (entry in inputs)
        {
            if (FileSystem.stat(entry.source).size > 1048576) throw "El filtro supera el límite de 1 MiB.";
            var bytes = File.getBytes(entry.source);
            if (FileSystem.exists(entry.destination))
            {
                if (FileSystem.isDirectory(entry.destination) || FileSystem.stat(entry.destination).size != bytes.length
                    || File.getBytes(entry.destination).compare(bytes) != 0)
                    throw "Ya existe un archivo diferente con ese nombre en shaders/.";
            }
            else copies.push({path: entry.destination, bytes: bytes});
        }
        if (!FileSystem.exists(folder)) FileSystem.createDirectory(folder);
        for (entry in copies) File.saveBytes(entry.path, entry.bytes);
        return id;
    }
}
