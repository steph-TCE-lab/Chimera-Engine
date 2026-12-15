package chimera.backend;

#if macro
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;

class AudioOutputRecoveryBuild
{
    public static function install():Void
    {
        if (Context.defined("windows") && Context.defined("cpp") && Context.defined("lime_openal"))
            Compiler.addGlobalMetadata("lime._internal.backend.native.NativeAudioSource",
                "@:build(chimera.backend.AudioOutputRecoveryBuild.instrument())", false);
    }

    public static macro function instrument():Array<Field>
    {
        var fields = Context.getBuildFields();
        for (field in fields)
        {
            if (field.name != "init") continue;
            switch (field.kind)
            {
                case FFun(fn):
                    var body = fn.expr;
                    fn.expr = macro {
                        $e{body};
                        chimera.backend.AudioOutputRecovery.registerSource(parent);
                    };
                    return fields;
                default:
            }
        }
        Context.error("Esta versión de Lime no tiene NativeAudioSource.init para registrar las fuentes de audio.", Context.currentPos());
        return fields;
    }
}
#end

