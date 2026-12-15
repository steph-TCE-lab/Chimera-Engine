package chimera.states.editors.modchart;

import chimera.states.editors.modchart.VisualModchartDocument.VisualModchartBlock;
import haxe.Json;
import haxe.crypto.Base64;
import haxe.crypto.Sha256;
import haxe.io.Bytes;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;

class VisualModchartLua
{
    static inline final HEADER:String = "-- chimera-visual-modchart-v1 ";
    static final KINDS = ["camera", "zoom", "shake", "bass", "tint", "alpha", "scale", "position", "visibility", "flash", "particle", "shader", "roll", "cameraRelease", "mirror", "character", "animation", "scroll"];
    static final EASES = ["linear", "quadIn", "quadOut", "quadInOut"];

    public static function encode(doc:VisualModchartDocument):String
    {
        var blocks = doc.blocks.map(normalize);
        var rows = [];
        for (b in blocks)
        {
            var fields = [
                Std.string(b.startMs), Std.string(b.durationMs), quote(b.kind), quote(b.target),
                Std.string(b.x), Std.string(b.y), Std.string(b.value), quote(b.color), quote(b.easing),
                quote(b.difficulty), quote(b.alias), quote(b.shader), quote(b.uniform), Std.string(b.speed),
                Std.string(b.angle), Std.string(b.size), Std.string(b.life), quote(b.colorEnd)
            ];
            rows.push("    {" + fields.join(", ") + "},");
        }
        var body = "local blocks = {\n" + rows.join("\n") + "\n}\n" + RUNTIME;
        return HEADER + Base64.encode(Bytes.ofString(Json.stringify(blocks))) + " " + Sha256.encode(body) + "\n" + body;
    }

    public static function decode(source:String):Null<VisualModchartDocument>
    {
        if (source == null || source.length > 1500000) return null;
        var text = StringTools.replace(source, "\r\n", "\n");
        if (!StringTools.startsWith(text, HEADER)) return null;
        var end = text.indexOf("\n");
        if (end <= HEADER.length) return null;
        var fields = text.substring(HEADER.length, end).split(" ");
        if (fields.length != 2 || Sha256.encode(text.substr(end + 1)) != fields[1]) return null;
        try
        {
            var decoded:Dynamic = Json.parse(Base64.decode(fields[0]).toString());
            if (!Std.isOfType(decoded, Array)) return null;
            var data:Array<Dynamic> = cast decoded;
            if (data.length > VisualModchartDocument.BLOCK_LIMIT) return null;
            var blocks = [];
            for (row in data)
            {
                if (!Reflect.isObject(row) || !KINDS.contains(Reflect.field(row, "kind"))) return null;
                blocks.push(normalize(cast row));
            }
            return VisualModchartDocument.fromBlocks(blocks);
        }
        catch (_:Dynamic) return null;
    }

    public static function save(doc:VisualModchartDocument, path:String):Null<String>
    {
        if (path == null || path.length == 0) return "La canción no tiene una carpeta escribible.";
        var temp:String = null;
        var backup:String = null;
        var originalMoved = false;
        try
        {
            var parent = Path.directory(path);
            if (parent != "" && !FileSystem.exists(parent)) FileSystem.createDirectory(parent);
            var source = encode(doc);
            if (!FileSystem.exists(path))
            {
                temp = availablePath(path, ".visual.tmp");
                File.saveContent(temp, source);
                if (FileSystem.exists(path)) throw "El destino cambió mientras se guardaba.";
                FileSystem.rename(temp, path);
                return null;
            }
            var original = File.getContent(path);
            if (decode(original) == null)
            {
                var alternative = availablePath(Path.withoutExtension(path), ".visual.lua.txt");
                File.saveContent(alternative, source);
                return "Se conservó el modchart manual. Copia del editor guardada en " + alternative;
            }
            temp = availablePath(path, ".visual.tmp");
            backup = availablePath(path, ".visual.bak");
            File.saveContent(temp, source);
            if (File.getContent(path) != original) throw "El archivo cambió mientras se guardaba.";
            FileSystem.rename(path, backup);
            originalMoved = true;
            FileSystem.rename(temp, path);
            originalMoved = false;
            try FileSystem.deleteFile(backup) catch (_:Dynamic) {}
            return null;
        }
        catch (e:Dynamic)
        {
            if (originalMoved && !FileSystem.exists(path))
                try { FileSystem.rename(backup, path); originalMoved = false; } catch (_:Dynamic) {}
            if (temp != null && FileSystem.exists(temp)) try FileSystem.deleteFile(temp) catch (_:Dynamic) {}
            var recovery = originalMoved ? " Respaldo recuperable: " + backup : "";
            return "No se pudo guardar el modchart. " + Std.string(e) + recovery;
        }
    }

    static function availablePath(base:String, suffix:String):String
    {
        var path = base + suffix;
        var number = 1;
        while (FileSystem.exists(path)) path = base + "." + number++ + suffix;
        return path;
    }

    static function normalize(b:VisualModchartBlock):VisualModchartBlock
    {
        var kind = KINDS.contains(b.kind) ? b.kind : "tint";
        var target = switch (kind)
        {
            case "camera" | "zoom" | "bass" | "cameraRelease" | "mirror": "game";
            case "shader" | "roll" | "flash" | "shake": switch (b.target) { case "hud": "hud"; case "other": "other"; default: "game"; };
            case "particle": b.target == "hud" ? "hud" : "game";
            case "character" | "animation": switch (b.target) { case "dad": "dad"; case "gf": "gf"; default: "boyfriend"; };
            default: identifier(b.target) != "" ? identifier(b.target) : "boyfriend";
        };
        var bounds = switch (kind)
        {
            case "zoom" | "scale": [0.25, 2.0];
            case "shake": [0.0, 0.025];
            case "bass": [0.0, 0.1];
            case "particle": [1.0, 64.0];
            case "shader": [-32.0, 32.0];
            case "roll": [-360.0, 360.0];
            case "scroll": [0.1, 6.0];
            default: [0.0, 1.0];
        };
        var color = colorOr(b.color, "FFFFFF");
        var defaultValue = switch (kind) { case "bass": 0.035; case "particle": 12; case "shake": 0.01; default: 1; };
        return {
            startMs: number(b.startMs, 0, 14400000, 0),
            durationMs: ["cameraRelease", "mirror", "character", "animation"].contains(kind) ? 0 : number(b.durationMs, 0, 3600000, 0),
            kind: kind, target: target,
            x: kind == "bass" ? number(b.x, 0, 1, 0.3) : number(b.x, -8192, 8192, 0),
            y: number(b.y, -8192, 8192, 0),
            value: number(b.value, bounds[0], bounds[1], defaultValue),
            color: color,
            easing: EASES.contains(b.easing) ? b.easing : "linear",
            difficulty: boundedText(b.difficulty, 80),
            alias: switch (kind)
            {
                case "animation": boundedText(b.alias, 80);
                case "character":
                    var name = boundedText(b.alias, 80);
                    ~/^[A-Za-z0-9_][A-Za-z0-9_-]*$/.match(name) ? name : "";
                default: identifier(b.alias);
            },
            shader: identifier(b.shader),
            uniform: identifier(b.uniform),
            speed: number(b.speed, 0, 700, 50),
            angle: number(b.angle, -180, 180, -90),
            size: number(b.size, 1, 32, 6),
            life: number(b.life, 0.05, 3, 0.8),
            colorEnd: colorOr(b.colorEnd, color)
        };
    }

    static function colorOr(value:Dynamic, fallback:String):String
    {
        var s = boundedText(value, 8);
        if (StringTools.startsWith(s, "#")) s = s.substr(1);
        return ~/^[a-fA-F0-9]{6}$/.match(s) ? s.toUpperCase() : fallback;
    }

    static function boundedText(value:Dynamic, max:Int):String
        return Std.isOfType(value, String) ? StringTools.trim(cast value).substr(0, max) : "";

    static function identifier(value:Dynamic):String
    {
        var s = boundedText(value, 80);
        return ~/^[A-Za-z_][A-Za-z_0-9-]*$/.match(s) ? s : "";
    }

    static function number(value:Dynamic, min:Float, max:Float, fallback:Float):Float
    {
        if (!Std.isOfType(value, Float) && !Std.isOfType(value, Int)) return fallback;
        var n:Float = value;
        return Math.isFinite(n) ? Math.max(min, Math.min(max, n)) : fallback;
    }

    static function quote(value:String):String
    {
        var out = new StringBuf();
        out.add('"');
        var bytes = Bytes.ofString(value);
        for (i in 0...bytes.length)
        {
            var b = bytes.get(i);
            if (b < 32 || b > 126 || b == 34 || b == 92)
                out.add("\\" + StringTools.lpad(Std.string(b), "0", 3));
            else out.addChar(b);
        }
        out.add('"');
        return out.toString();
    }

    static final RUNTIME = '
local ordered, tracks, ranged, emitters, filters = {}, {}, {}, {}, {}
local bassWindows, bassEnd, bassOffset = {}, -1, 0
local cameraReleases, mirrors, characterTracks = {}, {}, {}
local mirrorOwned, originalMirror = false, nil
local cursor, lastMs = 1, -1
local ready, cameraOwned = false, false
local originalCamera, lastRelease

local function slug(value)
    return (string.lower(tostring(value or "")):gsub("[^%w]", ""))
end

local function matchesDifficulty(condition, current)
    if condition == "" then return true end
    for entry in string.gmatch(condition, "[^,]+") do
        if slug(entry) == current then return true end
    end
    return false
end

local function progress(ms, start, duration, easing)
    if duration <= 0 or ms >= start + duration then return 1 end
    local t = math.max(0, (ms - start) / duration)
    if easing == "quadIn" then return t * t end
    if easing == "quadOut" then return t * (2 - t) end
    if easing == "quadInOut" then
        if t < 0.5 then return 2 * t * t end
        return 1 - 2 * (1 - t) * (1 - t)
    end
    return t
end

local function channel(value, shift)
    return math.floor(value / shift) % 256
end

local function mix(from, to, t, color)
    if not color then return from + (to - from) * t end
    local function blend(shift)
        local a, b = channel(from, shift), channel(to, shift)
        return math.floor(a + (b - a) * t + 0.5) * shift
    end
    return blend(65536) + blend(256) + blend(1)
end

local function valueAt(change, ms, color)
    return mix(change.from, change.to, progress(ms, change.ms, change.duration, change.easing), color)
end

local function ensureTrack(path, color, camera, boolean)
    local track = tracks[path]
    if not track then
        local initial = getProperty(path)
        if boolean and type(initial) == "boolean" then initial = initial and 1 or 0 end
        if type(initial) ~= "number" then return end
        if color then initial = initial % 16777216 end
        track = {initial = initial, changes = {}, color = color, camera = camera, boolean = boolean}
        tracks[path] = track
    end
    return track
end

local function addTrack(path, b, value, color, camera, boolean)
    local track = ensureTrack(path, color, camera, boolean)
    if not track then return end
    local changes = track.changes
    local previous = changes[#changes]
    local from = previous and valueAt(previous, b[1], color) or track.initial
    if color then value = mix(track.initial, value, b[7], true) end
    changes[#changes + 1] = {
        ms = b[1], duration = boolean and 0 or b[2], easing = b[9], from = from, to = value
    }
end

local function compileTracks()
    local current = slug(difficultyName)
    for i, b in ipairs(blocks) do
        if matchesDifficulty(b[10], current) then
            ordered[#ordered + 1] = {index = i, block = b}
        end
    end
    table.sort(ordered, function(a, b)
        if a.block[1] == b.block[1] then return a.index < b.index end
        return a.block[1] < b.block[1]
    end)
    for _, event in ipairs(ordered) do
        local b = event.block
        local kind, target = b[3], b[4]
        if kind == "camera" then
            addTrack("camFollow.x", b, b[5], false, true)
            addTrack("camFollow.y", b, b[6], false, true)
        elseif kind == "zoom" then
            addTrack("camGame.zoom", b, b[7], false, true)
        elseif kind == "roll" then
            local camera = target == "hud" and "camHUD" or (target == "other" and "camOther" or "camGame")
            addTrack(camera .. ".angle", b, b[7])
        elseif kind == "cameraRelease" then
            cameraReleases[#cameraReleases + 1] = {ms = b[1]}
        elseif kind == "mirror" then
            mirrors[#mirrors + 1] = {ms = b[1], visible = b[7] >= 0.5}
        elseif kind == "character" and b[11] ~= "" then
            local track = characterTracks[target]
            if not track then
                track = {initial = getProperty(target .. ".curCharacter"), changes = {}}
                characterTracks[target] = track
            end
            track.changes[#track.changes + 1] = {ms = b[1], id = b[11]}
        elseif kind == "bass" then
            ensureTrack("camGame.zoom", false, true)
            local expires = b[2] > 0 and b[1] + b[2] or math.huge
            bassWindows[#bassWindows + 1] = {ms = b[1], expires = expires, threshold = b[5], intensity = b[7]}
            bassEnd = math.max(bassEnd, expires)
        elseif kind == "scroll" then
            addTrack("eventScrollMult", b, b[7])
        elseif kind == "position" then
            addTrack(target .. ".x", b, b[5])
            addTrack(target .. ".y", b, b[6])
        elseif kind == "alpha" then
            addTrack(target .. ".alpha", b, b[7])
        elseif kind == "scale" then
            addTrack(target .. ".scale.x", b, b[7])
            addTrack(target .. ".scale.y", b, b[7])
        elseif kind == "visibility" then
            addTrack(target .. ".visible", b, b[7], false, false, true)
        elseif kind == "tint" then
            addTrack(target .. ".color", b, tonumber(b[8], 16), true)
        elseif kind == "shader" or (kind == "particle" and b[2] > 0) then
            ranged[#ranged + 1] = event
        end
    end
end

local function write(path, track, value)
    if track.color then value = getColorFromHex(string.format("%06X", value))
    elseif track.boolean then value = value >= 0.5 end
    setProperty(path, value)
end

local function latestIndex(changes, ms)
    local lo, hi = 1, #changes
    while lo <= hi do
        local mid = math.floor((lo + hi) / 2)
        if changes[mid].ms <= ms then lo = mid + 1
        else hi = mid - 1 end
    end
    return hi
end

local function readBass(ms, seeking, release)
    local window
    if ms < bassEnd then
        local i = latestIndex(bassWindows, ms)
        while i > 0 and ms >= bassWindows[i].expires do i = i - 1 end
        if i > 0 and bassWindows[i].ms >= release then window = bassWindows[i] end
    end
    if seeking then bassOffset = 0; return window ~= nil end
    local desired = 0
    if window and type(getInstrumentalBass) == "function" then
        local level = getInstrumentalBass()
        if type(level) == "number" and level > window.threshold then
            local weight = math.min(1, (level - window.threshold) / math.max(0.05, 1 - window.threshold))
            desired = window.intensity * weight
        end
    end
    local dt = math.max(0, math.min(100, ms - lastMs)) / 1000
    if desired ~= bassOffset then
        local tau = desired > bassOffset and 0.055 or 0.14
        bassOffset = desired + (bassOffset - desired) * math.exp(-dt / tau)
        if math.abs(bassOffset - desired) < 0.0001 then bassOffset = desired end
    end
    return window ~= nil or bassOffset > 0
end

local function releaseCamera()
    if not cameraOwned then return end
    if originalCamera == nil then removeVar("scriptedCamera")
    else setVar("scriptedCamera", originalCamera) end
    cameraOwned = false
    if type(refreshVisualChartCamera) == "function" then refreshVisualChartCamera() end
end

local function applyMirror(ms)
    local event = mirrors[latestIndex(mirrors, ms)]
    if event and not event.visible then
        if not mirrorOwned then
            originalMirror = getVar("visualModchartMirrorHidden")
            setVar("visualModchartMirrorHidden", true)
            mirrorOwned = true
        end
    elseif mirrorOwned then
        if originalMirror == nil then removeVar("visualModchartMirrorHidden")
        else setVar("visualModchartMirrorHidden", originalMirror) end
        mirrorOwned = false
    end
end

local function applyCharacters(ms)
    local changed = false
    for target, track in pairs(characterTracks) do
        local event = track.changes[latestIndex(track.changes, ms)]
        if event ~= track.last then
            local id = event and event.id or track.initial
            if type(id) == "string" and id ~= "" and id ~= getProperty(target .. ".curCharacter") then
                triggerEvent("Change Character", target, id)
                changed = true
            end
            track.last = event
        end
    end
    if changed and type(refreshVisualChartCamera) == "function" then refreshVisualChartCamera() end
end

local function applyTracks(ms, seeking)
    local hasCamera = false
    local release = cameraReleases[latestIndex(cameraReleases, ms)]
    local releasedAt = release and release.ms or -1
    if release ~= lastRelease then bassOffset = 0; lastRelease = release end
    local bassActive = readBass(ms, seeking, releasedAt)
    applyMirror(ms)
    applyCharacters(ms)
    for path, track in pairs(tracks) do
        local event = track.changes[latestIndex(track.changes, ms)]
        if track.camera and event and event.ms < releasedAt then event = nil end
        local zoom = path == "camGame.zoom"
        if event or (zoom and bassActive) then
            if not event and track.dynamicBase == nil then
                track.dynamicBase = track.last ~= nil and track.initial or (tonumber(getProperty(path)) or track.initial)
            end
            local value = event and valueAt(event, ms, track.color) or track.dynamicBase
            if zoom then value = math.min(2, math.max(0.25, value + bassOffset)) end
            if track.last ~= value then write(path, track, value) end
            track.last = value
            hasCamera = hasCamera or track.camera
        elseif track.last ~= nil then
            write(path, track, track.dynamicBase or track.initial)
            track.last = nil
            track.dynamicBase = nil
        end
    end
    if hasCamera and not cameraOwned then
        originalCamera = getVar("scriptedCamera")
        setVar("scriptedCamera", true)
        cameraOwned = true
    elseif not hasCamera then releaseCamera() end
end

local function countActive(map)
    local count = 0
    for _ in pairs(map) do count = count + 1 end
    return count
end

local shaderDefaults = {
    rtx_bloom = {uIntensity = 0.35, uThreshold = 0.55, uRadius = 3, uQuality = 0.5},
    rtx_grade = {uExposure = 1, uContrast = 1, uSaturation = 1},
    rtx_blur = {uStrength = 2, uFocus = 0.22, uFocusX = 0.5, uFocusY = 0.5},
    rtx_rays = {uIntensity = 0.30, uThreshold = 0.65, uLength = 0.40, uDecay = 0.85, uLightX = 0.5, uLightY = 0.1},
    clubssr_lens = {vignette = 0.30, diffusion = 0.08}
}

local function launch(event, ms)
    local b, kind = event.block, event.block[3]
    local id = "chimera_visual_" .. event.index
    if kind == "particle" then
        if countActive(emitters) >= (lowQuality and 3 or 8) then return end
        local quantity = math.floor(b[7])
        if not createParticleEmitter(id, b[5], b[6], 0, 0, quantity, "circle", math.floor(b[16])) then return end
        local speed, angle, life = b[14], math.rad(b[15]), b[17]
        local vx, vy = speed * math.cos(angle), speed * math.sin(angle)
        local spread = speed * 0.25
        configureParticleEmitter(id, b[8], b[18], vx - spread, vy - spread, vx + spread, vy + spread,
            life * 0.75, life, 0.75, 0, 0.85, 0.4)
        setParticleEmitterCamera(id, b[4])
        if b[2] > 0 then startParticleEmitter(id, math.max(0.04, 1 / quantity))
        else burstParticleEmitter(id, quantity) end
        emitters[id] = {stop = b[2] > 0 and b[1] + b[2] or nil, expires = (b[2] > 0 and b[1] + b[2] or ms) + life * 1000 + 50}
    elseif kind == "shader" then
        if not shadersEnabled or lowQuality or countActive(filters) >= 2 then return end
        local asset = b[12] ~= "" and b[12] or b[11]
        if asset == "" then return end
        id = id .. "_" .. b[11]
        if asset:sub(1, 7) == "legacy_" then
            if type(addVisualLegacyShader) ~= "function" or not addVisualLegacyShader(id, b[4], asset, b[7]) then return end
        else
            if not initShader(id, asset) then return end
            local defaults = shaderDefaults[asset]
            if defaults then
                for uniform, value in pairs(defaults) do setShaderProperty(id, uniform, value) end
            end
            setShaderProperty(id, b[13] ~= "" and b[13] or "uIntensity", b[7])
            setCameraShader(b[4], id)
        end
        filters[id] = {camera = b[4], expires = b[2] > 0 and b[1] + b[2] or math.huge}
    elseif kind == "animation" then
        if b[11] ~= "" then triggerEvent("Play Animation", b[11], b[4]) end
    elseif kind == "flash" then
        if flashingLights ~= false then cameraFlash(b[4], b[8], math.max(0.08, math.min(1.25, b[2] / 1000)), false) end
    elseif kind == "shake" then
        cameraShake(b[4], b[7], math.max(0.05, math.min(0.35, b[2] / 1000)))
    end
end

local function prune(ms)
    for id, emitter in pairs(emitters) do
        if ms >= emitter.expires then
            destroyParticleEmitter(id)
            emitters[id] = nil
        elseif emitter.stop and ms >= emitter.stop then
            stopParticleEmitter(id)
            emitter.stop = nil
        end
    end
    for id, filter in pairs(filters) do
        if ms >= filter.expires then
            removeCameraShader(filter.camera, id)
            filters[id] = nil
        end
    end
end

local function clearResources()
    for id in pairs(emitters) do destroyParticleEmitter(id) end
    for id, filter in pairs(filters) do removeCameraShader(filter.camera, id) end
    emitters, filters = {}, {}
end

function onCreatePost()
    if ready then return end
    ready = true
    compileTracks()
end

function visualModchartSeek(ms)
    if not ready then onCreatePost() end
    ms = math.max(-1, tonumber(ms) or 0)
    clearResources()
    applyTracks(ms, true)
    for _, event in ipairs(ranged) do
        local b = event.block
        if b[1] <= ms and (b[2] == 0 or ms < b[1] + b[2]) then launch(event, ms) end
    end
    local lo, hi = 1, #ordered
    while lo <= hi do
        local mid = math.floor((lo + hi) / 2)
        if ordered[mid].block[1] <= ms then lo = mid + 1
        else hi = mid - 1 end
    end
    cursor, lastMs = lo, ms
end

function onUpdatePost()
    if not ready then onCreatePost() end
    local ms = getSongPosition()
    if ms < 0 then return end
    if ms < lastMs - 25 or ms - lastMs > 250 then
        visualModchartSeek(ms)
        return
    end
    if ms < lastMs then return end
    prune(ms)
    applyTracks(ms)
    while ordered[cursor] and ordered[cursor].block[1] <= ms do
        launch(ordered[cursor], ms)
        cursor = cursor + 1
    end
    lastMs = ms
end

function onDestroy()
    clearResources()
    applyMirror(-1)
    applyCharacters(-1)
    for path, track in pairs(tracks) do
        if track.last ~= nil then write(path, track, track.dynamicBase or track.initial) end
    end
    releaseCamera()
    ordered, tracks, ranged = {}, {}, {}
    bassWindows, bassEnd, bassOffset = {}, -1, 0
    cameraReleases, mirrors, characterTracks, lastRelease = {}, {}, {}, nil
    ready, cursor, lastMs = false, 1, -1
end
';
}
