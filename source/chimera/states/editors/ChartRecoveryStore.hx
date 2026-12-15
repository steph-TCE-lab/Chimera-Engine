package chimera.states.editors;

import haxe.Json;
import haxe.crypto.Sha256;
import sys.FileSystem;
import sys.io.File;
using StringTools;

/** Persistent copies are separate from build output and from the playable JSON. */
class ChartRecoveryStore
{
    public static function directory():String
    {
        var base=Sys.getEnv("LOCALAPPDATA");
        if(base==null || base.length==0) {
            base=Sys.getEnv("USERPROFILE");
            if(base==null || base.length==0) throw "No se encontró una carpeta de usuario para los borradores.";
            base += "/AppData/Local";
        }
        return base.replace("\\","/")+"/ChimeraEngine/ChartRecovery/ChimeraEngineBase";
    }

    public static function newId():String return Sha256.encode(Std.string(Date.now().getTime())+"|"+Std.string(Math.random()));

    /** Same-directory renames; keep the previous complete file until the replacement succeeds. */
    public static function atomicWrite(path:String,content:String):Void
    {
        Json.parse(content);
        FileSystem.createDirectory(haxe.io.Path.directory(path));
        var temporary=path+".writing";
        var previous=path+".previous";
        File.saveContent(temporary,content);
        if(File.getContent(temporary)!=content) throw "La verificación del archivo temporal falló.";
        Json.parse(File.getContent(temporary));
        var moved=false;
        if(FileSystem.exists(path)) {
            Json.parse(File.getContent(path));
            if(FileSystem.exists(previous)) FileSystem.deleteFile(previous);
            FileSystem.rename(path,previous);moved=true;
        }
        try {FileSystem.rename(temporary,path);}
        catch(e:Dynamic) {
            if(moved && !FileSystem.exists(path)) FileSystem.rename(previous,path);
            throw e;
        }
    }

    public static function write(id:String,data:Dynamic):Void
    {
        var pattern=~/^[0-9a-f]{64}$/;
        if(!pattern.match(id)) throw "ID de recuperación inválido.";
        var payload=Json.stringify(data);
        atomicWrite(directory()+"/"+id+".json",Json.stringify({version:1,payload:payload,checksum:Sha256.encode(payload)}));
    }

    public static function read(path:String):Dynamic
    {
        var last:Dynamic=null;
        for(candidate in [path+".writing",path,path+".previous"]) {
            if(!FileSystem.exists(candidate)) continue;
            try {
                var record:Dynamic=Json.parse(File.getContent(candidate));
                if(record.version!=1 || !Std.isOfType(record.payload,String) || record.checksum!=Sha256.encode(record.payload)) throw "Copia incompleta o alterada.";
                var data:Dynamic=Json.parse(record.payload);
                if(data==null || !Std.isOfType(data.state,String) || !Std.isOfType(data.song,String)) throw "Borrador inválido.";
                return data;
            } catch(e:Dynamic) {last=e;}
        }
        throw (last!=null ? last : "No se encontró una copia recuperable.");
    }

    public static function list():Array<String>
    {
        var root=directory();var files:Array<String>=[];
        if(!FileSystem.exists(root)) return files;
        var dates:Map<String,Float>=new Map();
        for(name in FileSystem.readDirectory(root)) {
            var base=name;
            if(base.endsWith(".previous")) base=base.substr(0,base.length-9);
            else if(base.endsWith(".writing")) base=base.substr(0,base.length-8);
            var pattern=~/^[0-9a-f]{64}\.json$/;
            if(!pattern.match(base)) continue;
            var path=root+"/"+base;
            if(!files.contains(path)) {files.push(path);dates.set(path,FileSystem.stat(root+"/"+name).mtime.getTime());}
        }
        files.sort(function(a,b) return dates.get(a)>dates.get(b) ? -1 : dates.get(a)<dates.get(b) ? 1 : Reflect.compare(a,b));
        return files;
    }

    public static function backupOriginal(path:String):Void
    {
        if(!FileSystem.exists(path)) return;
        var content=File.getContent(path);Json.parse(content);
        var backup=directory()+"/originals/"+Sha256.encode(FileSystem.absolutePath(path)+"|"+content)+".json";
        if(!FileSystem.exists(backup)) atomicWrite(backup,content);
    }

    /** Redirect build copies only when the matching source project is actually present. */
    public static function sourceDestination(path:String):String
    {
        var absolute=FileSystem.absolutePath(path).replace("\\","/");
        var folder=haxe.io.Path.directory(Sys.programPath()).replace("\\","/");
        for(i in 0...8) {
            if(FileSystem.exists(folder+"/Project.xml") && FileSystem.exists(folder+"/source/chimera")) {
                var prefix=folder+"/bin/windows/bin/";
                if(absolute.toLowerCase().startsWith(prefix.toLowerCase())) {
                    var relative=absolute.substr(prefix.length);
                    if(relative.startsWith("mods/") || relative.startsWith("assets/")) return folder+"/"+relative;
                }
                break;
            }
            var parent=haxe.io.Path.directory(folder);if(parent==folder || parent.length==0) break;folder=parent;
        }
        return absolute;
    }
}
