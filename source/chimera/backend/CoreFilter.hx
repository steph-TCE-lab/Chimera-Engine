package chimera.backend;

import haxe.crypto.Base64;

/**
 * Filtro final de imagen del gameplay. El GLSL va embebido (no existe como archivo en assets ni en mods) y se registra
 * con un id interno, así ningún mod ni script puede sustituirlo, leerlo por nombre ni chocar con un shader propio llamado "S".
 */
class CoreFilter
{
    public static inline var ID:String = "__chimera_core";

    static var packed:String =
        "I3ByYWdtYSBoZWFkZXIKCnZvaWQgbWFpbigpIHsKICAgIHZlYzIgdXYgPSBvcGVuZmxfVGV4dHVyZUNvb3JkOwogICAgdmVjMiBw" +
        "ID0gMS4wIC8gb3BlbmZsX1RleHR1cmVTaXplOwoKICAgIHZlYzQgYyAgPSBmbGl4ZWxfdGV4dHVyZTJEKGJpdG1hcCwgdXYpOwog" +
        "ICAgdmVjNCBsICA9IGZsaXhlbF90ZXh0dXJlMkQoYml0bWFwLCB1diArIHZlYzIoLXAueCwgMC4wKSk7CiAgICB2ZWM0IHIgID0g" +
        "ZmxpeGVsX3RleHR1cmUyRChiaXRtYXAsIHV2ICsgdmVjMihwLngsIDAuMCkpOwogICAgdmVjNCB1ICA9IGZsaXhlbF90ZXh0dXJl" +
        "MkQoYml0bWFwLCB1diArIHZlYzIoMC4wLCAtcC55KSk7CiAgICB2ZWM0IGQgID0gZmxpeGVsX3RleHR1cmUyRChiaXRtYXAsIHV2" +
        "ICsgdmVjMigwLjAsIHAueSkpOwogICAgdmVjNCB1bCA9IGZsaXhlbF90ZXh0dXJlMkQoYml0bWFwLCB1diArIHZlYzIoLXAueCwg" +
        "LXAueSkpOwogICAgdmVjNCB1ciA9IGZsaXhlbF90ZXh0dXJlMkQoYml0bWFwLCB1diArIHZlYzIocC54LCAtcC55KSk7CiAgICB2" +
        "ZWM0IGRsID0gZmxpeGVsX3RleHR1cmUyRChiaXRtYXAsIHV2ICsgdmVjMigtcC54LCBwLnkpKTsKICAgIHZlYzQgZHIgPSBmbGl4" +
        "ZWxfdGV4dHVyZTJEKGJpdG1hcCwgdXYgKyB2ZWMyKHAueCwgcC55KSk7CgogICAgdmVjNCBzID0gKGMgKiA2LjAgKyAobCArIHIg" +
        "KyB1ICsgZCkgKiAyLjAgKyAodWwgKyB1ciArIGRsICsgZHIpKSAvIDE4LjA7CgogICAgdmVjMiBtYkRpciA9IHZlYzIocC54ICog" +
        "MS4yNSwgcC55ICogMC43NSk7CiAgICB2ZWM0IGIgPSBzOwogICAgYiArPSBmbGl4ZWxfdGV4dHVyZTJEKGJpdG1hcCwgdXYgLSBt" +
        "YkRpcik7CiAgICBiICs9IGZsaXhlbF90ZXh0dXJlMkQoYml0bWFwLCB1diAtIG1iRGlyICogMi4wKTsKICAgIGIgLz0gMy4wOwoK" +
        "ICAgIGIucmdiID0gKGIucmdiIC0gMC41ICogYi5hKSAqIDEuMDUgKyAwLjUgKiBiLmE7CgogICAgZ2xfRnJhZ0NvbG9yID0gYjsK" +
        "fQo=";

    public static function source():String
    {
        return Base64.decode(packed).toString();
    }
}
