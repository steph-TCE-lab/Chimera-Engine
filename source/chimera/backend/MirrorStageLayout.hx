package chimera.backend;

/** Capas físicas por stage; cada fase empieza por su fondo y las fases posteriores tienen prioridad. */
class MirrorStageLayout
{
    static var baddies:Map<String, Array<Array<String>>> = buildBaddies();
    static var pibby:Map<String, Array<Array<String>>> = buildPibby();

    public static function get(mod:String, stage:String, ?song:String):Array<Array<String>>
    {
        if (mod == null || stage == null) return null;
        var folder = StringTools.replace(mod, "\\", "/").split("/");
        var key = folder[folder.length - 1].toLowerCase();
        return switch (key)
        {
            case "baddies reloaded alt":
                var songKey = song != null ? StringTools.replace(StringTools.trim(song).toLowerCase(), " ", "-") : "";
                var profile = baddies.get(stage.toLowerCase() + "::" + songKey);
                profile != null ? profile : baddies.get(stage.toLowerCase());
            case "pibby corrupted signals": pibby.get(stage.toLowerCase());
            default: null;
        };
    }

    static function buildBaddies():Map<String, Array<Array<String>>>
    {
        var layouts:Map<String, Array<Array<String>>> = new Map();
        layouts.set("avenue", [["sky","bg2","building","street","ground"],["transBG"],["interior","screenBG"]]);
        layouts.set("bathroomg", [["bathroomG"]]);
        layouts.set("cnbb", [["CN","DiscCN"]]);
        layouts.set("clubssr", [["ClubSSR"]]);
        layouts.set("disccc", [["DiscCC"]]);
        layouts.set("disccc2", [["DiscCC"]]);
        layouts.set("drifthighway", [["ground","skySimple","buildingBG","leftB","rightB"],["carBG","frontCarBG","seats"],["sky","cityshart","road","bridgeLOL"],["bgCity","stephanieShotBG"]]);
        layouts.set("ftbb", [["sky","water","floor"]]);
        layouts.set("gameshow", [["wall","wallBG","wallBG2","ground","bowl"]]);
        layouts.set("gameshow2", [["wall","wallBG","wallBG2","ground","bowl"]]);
        layouts.set("gunrange", [["wall","wallSide","counter"]]);
        layouts.set("jamaicaave", [["mainBG","street"]]);
        layouts.set("jamaicaavevs", [["mainBG","street"]]);
        layouts.set("market", [["bg","bgfridge","fridge","beam"],["bg-scared","fg-scared"],["t_bg","t_floor","t_shelf","t_box"],["boxbg","boxfg"],["bg2","boxFG"]]);
        layouts.set("meetup", [["city","clouds","floor","wall"]]);
        layouts.set("newyork", [["sky","buildingBG","wall","floor"]]);
        layouts.set("newyorkevil", [["wall","backAdvert2","advert","backAdvert","advertside","advert3","advert2","floor"]]);
        layouts.set("ny-nigth-shader", [["NY"]]);
        layouts.set("ny-nigth", [["NY"]]);
        layouts.set("nyab::no-mucho", [["nyabBg"]]);
        layouts.set("nyab::morning", [["nyabBg"]]);
        layouts.set("nyab::serpent", [["nyabBg"]]);
        layouts.set("nyab::you-will-always-be-mine", [["nyabBg"]]);
        layouts.set("parkn", [["park"]]);
        layouts.set("projects", [["building","bg","folliage","ground"]]);
        layouts.set("stephyroom", [["STproom","STproomSt"]]);
        layouts.set("stripclub", [["wall","floor","counterBacked","counterStageShit","stage","counter","rails"],["cutawaybg"]]);
        layouts.set("studiobb", [["StudioBB"]]);
        layouts.set("studiobbr", [["StudioBB"]]);
        layouts.set("studiobbvsc", [["StudioBBvsC"]]);
        layouts.set("timesquareevil", [["wall","backAdvert2","advert","backAdvert","advertside","advert3","advert2","floor"]]);
        layouts.set("timesquareevil2", [["stuff1","floor"]]);
        layouts.set("train", [["wall","moving","side","side-low","polesBg"]]);
        layouts.set("uhoh-r-int", [["BGHH","ligthHH","esconHH"]]);
        layouts.set("vampirecastle", [["vampStage_0","vampStage_4","vampStage_7","vampStage_8","vampStage_10"]]);
        layouts.set("victoriasecret", [["victoriaSecret"]]);
        return layouts;
    }

    static function buildPibby():Map<String, Array<Array<String>>>
    {
        var layouts:Map<String, Array<Array<String>>> = new Map();
        layouts.set("adventure", [["pes","pes2"]]);
        layouts.set("adventuretimebg", [["timebg"]]);
        layouts.set("baltic_sunset", [["20221023001231_1"]]);
        layouts.set("beach-v2", [["beach"]]);
        layouts.set("beach", [["beach"]]);
        layouts.set("bg", [["bg"]]);
        layouts.set("bg1", [["bg"]]);
        layouts.set("black", [["Sky","stagefront"]]);
        layouts.set("brotherlybond", [["place"]]);
        layouts.set("castle", [["sky","wall","midground","pillar"]]);
        layouts.set("corruptstage", [["stageback","stagefront","stagecurtains"]]);
        layouts.set("example", [["StageBG"]]);
        layouts.set("finnbg", [["finnbg2"]]);
        layouts.set("finnbsides", [["sunshine","over","sing","bsides"]]);
        layouts.set("finnstage", [["sunshine","over","sing"]]);
        layouts.set("fleet", [["fleet","sonic"]]);
        layouts.set("forest", [["Fortnite_battle_pass"]]);
        layouts.set("forest2", [["bg2"]]);
        layouts.set("house-gumball", [["bg"]]);
        layouts.set("house", [["beach"]]);
        layouts.set("iceking_bg", [["Moon","Cloud","Mountains","Ice2","Snow","Ice1"]]);
        layouts.set("idk", [["bg","bg2"]]);
        layouts.set("jakestage", [["sunshine","over","sing"]]);
        layouts.set("jenny", [["bg"]]);
        layouts.set("jennystate", [["jennystate"]]);
        layouts.set("kitchen", [["kitchen"]]);
        layouts.set("lab", [["lab_dark"]]);
        layouts.set("labinvisible", [["z"]]);
        layouts.set("labinvisiblewithpibby", [["z"]]);
        layouts.set("lablight", [["z"]]);
        layouts.set("lablightwithpibby", [["z"]]);
        layouts.set("minus", [["bg","pisito"]]);
        layouts.set("nook", [["BG","table"]]);
        layouts.set("og2", [["stagegg2","stagegg"]]);
        layouts.set("park", [["park","farol"]]);
        layouts.set("pibbyqt", [["Back","Ground","Deco"]]);
        layouts.set("place", [["place"]]);
        layouts.set("place2", [["place2"]]);
        layouts.set("rabbithunt-v2", [["bugsbun"]]);
        layouts.set("rabbithunt", [["bugsbun"]]);
        layouts.set("rain", [["Sky","stagefront"]]);
        layouts.set("room", [["bg2","shad"],["bg3","shad"]]);
        layouts.set("rosesroom", [["Background1","Sky","Mounts","Ground","Clouds"]]);
        layouts.set("season", [["timmys room"]]);
        layouts.set("shag", [["hall"]]);
        layouts.set("shaggystage", [["hall"]]);
        layouts.set("spin", [["sky"]]);
        layouts.set("spinel", [["spinel"]]);
        layouts.set("stage-de-gumball", [["place2"]]);
        layouts.set("stage2", [["BG_WALL","win","stage"]]);
        layouts.set("stagebg", [["StageBG"]]);
        layouts.set("stagebro", [["bg"]]);
        layouts.set("stagebrothers (2)", [["fondoQM"]]);
        layouts.set("stagebrothers", [["fondoQM"]]);
        layouts.set("stagebrotherslol", []);
        layouts.set("stagejake", [["fondoQM"]]);
        layouts.set("stagekv - copia", [["ADB_KV"]]);
        layouts.set("stagekv - copia2", [["WPAN"]]);
        layouts.set("stagekv", [["ADB_KV"]]);
        layouts.set("stageqm", [["fondoQM"]]);
        layouts.set("stageqm2", [["fondoQM"]]);
        layouts.set("stageqm_c", [["fondoQM_C"]]);
        layouts.set("stageqm_c2", [["fondoQM_C2"]]);
        layouts.set("steven-house-glitch-1-3", [["Steven-house-glitch"]]);
        layouts.set("steven-house-glitch-2", [["Steven-house-glitch-2"]]);
        layouts.set("steven-house-glitch", [["Steven-house-glitch"]]);
        layouts.set("steven-word", [["Steven-Word"]]);
        layouts.set("stevenuni", [["bg","xd"]]);
        layouts.set("stevenuni2", [["bg","xd"]]);
        layouts.set("week2bgtaki", [["week2bgtaki"]]);
        layouts.set("wpan", [["WPAN"]]);
        return layouts;
    }

}
