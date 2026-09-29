local holdSteps = 8
local zoomAmount = 0.1
local zoomTime = 0.25
local bfHold = 0
local dadHold = 0
local isZoomed = false
local defaultZoom = 1

local sustainHeal = 0.023
local sustainMissDamage = 0.045
local sustainMissMultiplier = 2
local singTimer = 0

local glitchChars = {'#','@','%','&','?','!','/','\\','*','+'}
local glitchIntensity = 0.2
local offsetStrength = 1.5
local baseAlpha = {Base = 1, R = 0.35, G = 0.35, B = 0.35}

local disableLyrics = false
local colorLyrics = nil
local textLyrics = ''
local LyricsInExecutation = false

local SAVE_NAME='pibby_collection'
local SYNC_INTERVAL=30
local SYNC_START_TH=140
local SYNC_STOP_TH=45
local SYNC_MAX_PULL=10
local SYNC_PULL_RATIO=0.05
local SYNC_COOLDOWN=150
local conductorOffset=0
local syncActive=true
local lastFixTime=-99999
local syncTimer=0
local queue={}
local qHead=1
local qTail=0
local seen={}
local built=false
local KIND_IMG=1
local KIND_SND=2
local KIND_SHADER=3
local KIND_DATA=4
local preloadSounds={'confirmMenu','cancelMenu','pause','scrollMenu'}
local customNotes={'bothchr','DodgeNote','GF Glitch','GF Sing Alt','Glitch','Second Char Glitch','Second Char Sing','Shifter','shootNote','Sword','Sword-finn-black'}
local chartSuffixes={'','easy','normal','hard','erect','nightmare'}

local interpStrength = 0.85
local noteInterpStrength = 0.82
local tracked = {}
local lastNotes = {}

local safeX = {}
local safeY = {}
local safeScaleX = {}
local safeScaleY = {}

local TRAIL_BF = {delay = 0.5, alpha = 0.27, life = 0.2, max = 4}
local TRAIL_DAD = {delay = 0.5, alpha = 0.27, life = 0.2, max = 4}
local TRAIL_GF = {delay = 0.5, alpha = 0.27, life = 0.2, max = 4}
local TRAIL_BY_ROLE = {boyfriend = TRAIL_BF, dad = TRAIL_DAD, gf = TRAIL_GF}
local ROLE_FROM_EVENT = {
	['boyfriend'] = 'boyfriend', ['bf'] = 'boyfriend', ['0'] = 'boyfriend',
	['dad'] = 'dad', ['opponent'] = 'dad', ['1'] = 'dad',
	['gf'] = 'gf', ['girlfriend'] = 'gf', ['2'] = 'gf'
}

local msCount = 0
local glitchOn = false
local gfPrevAnim = ''
local colorH = {'80FF00','FF8000','FF0600','007FFF','9200FF','FD00FF','FFE600','00F3FF','FF0061','00FF5E'}

local function forceSettings()
    setPropertyFromClass('ClientPrefs', 'hideOpponentArrows', true)
    setPropertyFromClass('ClientPrefs', 'middleScroll', true)
    setPropertyFromClass('ClientPrefs', 'shaders', true)
    setPropertyFromClass('ClientPrefs', 'globalAntialiasing', true)
end

local function setBorderlessWindow()
    setPropertyFromClass('openfl.Lib', 'application.window.fullscreen', false)
    setPropertyFromClass('openfl.Lib', 'application.window.borderless', true)
    setPropertyFromClass('openfl.Lib', 'application.window.maximized', true)
end

local function backBorders()
    doTweenY('backBlack1','blackBorderLyrics1',-170,2,'quartOut')
    doTweenY('backBlack2','blackBorderLyrics2',screenHeight,2,'quartOut')
end

local function wasSeen(kind,path)
    local k=kind..path
    if seen[k] then return true end
    seen[k]=true
    return false
end

local function push(kind,path)
    if not path or path=='' then return end
    if wasSeen(kind,path) then return end
    qTail=qTail+1
    queue[qTail]={k=kind,p=path}
end

local function pImg(p) push(KIND_IMG,p) end
local function pSnd(p) push(KIND_SND,p) end
local function pShader(p) push(KIND_SHADER,p) end
local function pData(p) push(KIND_DATA,p) end
local function pNote(n)
    pImg(n)
    pImg('noteSkins/'..n)
    pImg('noteskins/'..n)
end

local function runJob(job)
    if not job then return end
    if job.k==KIND_IMG then pcall(precacheImage,job.p)
    elseif job.k==KIND_SND then pcall(precacheSound,job.p)
    elseif job.k==KIND_SHADER then pcall(precacheShader,job.p)
    elseif job.k==KIND_DATA then pcall(function() getTextFromFile(job.p,true) end)
    end
end

local function drainOne()
    if qHead>qTail then return end
    runJob(queue[qHead])
    queue[qHead]=nil
    qHead=qHead+1
end

local function addAlwaysNeeded()
    for _,snd in ipairs(preloadSounds) do pSnd(snd) end
    for _,note in ipairs(customNotes) do pNote(note) end
    pShader('glitch')
    pShader('chromatic')
    pShader('blur')
end

local function parseChart()
    local low=songName:lower():gsub(' ','-')
    local path=nil
    for _,suf in ipairs(chartSuffixes) do
        local leaf=suf=='' and low or (low..'-'..suf)
        local test='data/'..low..'/'..leaf..'.json'
        local txt=getTextFromFile(test,true)
        if txt and txt~='' then path=test break end
    end
    if not path then return end
    local raw=getTextFromFile(path,true)
    if not raw or raw=='' then return end
    local data=nil
    pcall(function() data=json.decode(raw) end)
    if not data then return end
    pData(path)
    pData('data/'..low..'/events.json')
    pSnd('songs/'..low..'/Inst')
    pSnd('songs/'..low..'/Voices')
    if data.song then
        if data.song.stage then
            pImg(data.song.stage)
            pImg('stages/'..data.song.stage)
        end
        if data.song.player1 then pImg('characters/'..data.song.player1) end
        if data.song.player2 then pImg('characters/'..data.song.player2) end
        if data.song.gfVersion then pImg('characters/'..data.song.gfVersion) end
        if data.song.notes then
            for _,section in ipairs(data.song.notes) do
                if section.sectionNotes then
                    for _,note in ipairs(section.sectionNotes) do
                        local noteType=note[4]
                        if type(noteType)=='string' and noteType~='' then
                            pNote(noteType)
                        end
                    end
                end
            end
        end
    end
end

local function doSyncCheck()
    if not syncActive then return end
    local instTime=getSoundTime('')
    if instTime<=10 then return end
    local songPos=getSongPosition()
    local drift=songPos-(instTime+conductorOffset)
    if math.abs(drift)<=SYNC_STOP_TH then return end
    if math.abs(drift)<SYNC_START_TH then return end
    if songPos-lastFixTime<SYNC_COOLDOWN then return end
    local pull=math.min(math.abs(drift)*SYNC_PULL_RATIO, SYNC_MAX_PULL)
    if drift>0 then
        setPropertyFromClass('backend.Conductor','songPosition',songPos-pull)
    else
        setPropertyFromClass('backend.Conductor','songPosition',songPos+pull)
    end
    lastFixTime=songPos
end

local function updateTracked()
    for _, char in ipairs({'boyfriend', 'dad', 'gf'}) do
        if getProperty(char..'.x') ~= nil then
            local t = tracked[char]
            t.x = getProperty(char..'.x')
            t.y = getProperty(char..'.y')
            t.angle = getProperty(char..'.angle') or 0
            t.sx = getProperty(char..'.scale.x')
            t.sy = getProperty(char..'.scale.y')
        end
    end
end

local function lerp(a, b, t)
    return a + (b - a) * t
end

local function lerpAngle(a, b, t)
    local diff = (b - a + 180) % 360 - 180
    return a + diff * t
end

local function trim(s)
    if s == nil then return '' end
    return (tostring(s):gsub('^%s+', ''):gsub('%s+$', ''))
end

local function roleFromEvent(v1)
    if v1 == nil or v1 == '' then return nil end
    local key = string.lower(trim(v1))
    return ROLE_FROM_EVENT[key] or (tonumber(key) and ({[0]='boyfriend',[1]='dad',[2]='gf'})[tonumber(key)])
end

local function resetTrailForRole(role)
    local config = TRAIL_BY_ROLE[role]
    if config ~= nil then
        runHaxeFunction('trailRebuild', {role, config.max})
    end
end

local function createLayer(tag, color, alpha)
    makeLuaText(tag, '', screenWidth, 0, 0)
    setTextSize(tag, 20)
    setTextAlignment(tag, 'center')
    setObjectCamera(tag, 'hud')
    setTextColor(tag, color)
    setProperty(tag..'.alpha', alpha)
    addLuaText(tag)
end

local function applyToLayers(prefix, text)
    setTextString(prefix..'Base', text)
    setTextString(prefix..'R', text)
    setTextString(prefix..'G', text)
    setTextString(prefix..'B', text)
end

local function applyOffsets(prefix, baseX, baseY)
    local ox = math.random(-offsetStrength, offsetStrength)
    local oy = math.random(-offsetStrength, offsetStrength)
    setProperty(prefix..'Base.x', baseX)
    setProperty(prefix..'Base.y', baseY)
    setProperty(prefix..'R.x', baseX + ox)
    setProperty(prefix..'R.y', baseY + oy)
    setProperty(prefix..'G.x', baseX - ox)
    setProperty(prefix..'G.y', baseY - oy)
    setProperty(prefix..'B.x', baseX + oy)
    setProperty(prefix..'B.y', baseY - ox)
end

local function applyAlpha(prefix, hudAlpha)
    setProperty(prefix..'Base.alpha', baseAlpha.Base * hudAlpha)
    setProperty(prefix..'R.alpha', baseAlpha.R * hudAlpha)
    setProperty(prefix..'G.alpha', baseAlpha.G * hudAlpha)
    setProperty(prefix..'B.alpha', baseAlpha.B * hudAlpha)
end

local function getGrade(r)
    if r >= 98 then return 'S+' end
    if r >= 94 then return 'S' end
    if r >= 88 then return 'A' end
    if r >= 80 then return 'B' end
    if r >= 70 then return 'C' end
    if r >= 59 then return 'E' end
    return 'N/A'
end

local function applyGlitch(str)
    local result = ''
    for i = 1, #str do
        local c = str:sub(i,i)
        if math.random() < glitchIntensity then
            c = glitchChars[math.random(#glitchChars)]
        end
        result = result .. c
    end
    return result
end

local function cycleColor()
    setProperty('glitchOverlay.color', getColorFromHex(colorH[math.random(#colorH)]))
end

local function triggerGlitch()
    if glitchOn then return end
    glitchOn = true
    setProperty('glitchOverlay.alpha', 0.5)
    cycleColor()
    runTimer('glitchCycle', 0.06, 6)
    runTimer('glitchEnd', 0.4)
end

function onCreate()
    forceSettings()
    setPropertyFromClass('ClientPrefs', 'saveSettings', true)
    luaDebugMode = false

    initSaveData(SAVE_NAME)
    if getDataFromSave(SAVE_NAME,'initialized')~=true then
        setDataFromSave(SAVE_NAME,'initialized',true)
        flushSaveData(SAVE_NAME)
    end
    precacheImage('DTSR')
    precacheSound('FRes')

    setPropertyFromClass('ClientPrefs', 'globalAntialiasing', true)
    addHaxeLibrary('FlxG', 'flixel')
    addHaxeLibrary('FlxSprite', 'flixel')
    addHaxeLibrary('FlxTween', 'flixel.tweens')
    addHaxeLibrary('PsychAnimationController', 'backend.animation')

    runHaxeCode([[
        FlxG.autoPause = false;
        FlxG.fixedTimestep = false;

        function trailGetChar(name) {
            switch(name) {
                case "boyfriend": return game.boyfriend;
                case "dad": return game.dad;
                case "gf": return game.gf;
            }
            return null;
        }

        function trailGetGroup(name) {
            switch(name) {
                case "boyfriend": return game.boyfriendGroup;
                case "dad": return game.dadGroup;
                case "gf": return game.gfGroup;
            }
            return null;
        }

        function trailVarFloat(char, suffix) {
            var v = game.variables.get(char + suffix);
            return v == null ? 0.0 : v;
        }

        function trailVarStr(char, suffix) {
            var v = game.variables.get(char + suffix);
            return v == null ? "" : Std.string(v);
        }

        function trailFrameKey(c) {
            if (c == null) return "";
            if (c.isAnimateAtlas) return "atlas|" + c.curCharacter;
            if (c.animation != null && c.animation.curAnim != null) {
                var anim = c.animation.curAnim;
                var frameName = (c.frame != null && c.frame.name != null) ? c.frame.name : "";
                return anim.name + "|" + anim.curFrame + "|" + frameName;
            }
            if (c.frame != null && c.frame.name != null)
                return c.frame.name;
            return "";
        }

        function trailHidePiece(front) {
            if (front == null) return;
            FlxTween.cancelTweensOf(front);
            front.visible = false;
            front.alpha = 0;
        }

        function trailFindFreeSlot(char, max) {
            var start = Std.int(trailVarFloat(char, "_idx"));
            for (n in 0...max) {
                var i = (start + n) % max;
                var front = game.variables.get(char + "_f" + i);
                if (front == null || !front.visible || front.alpha <= 0.01) return i;
            }
            return start;
        }

        function trailClear(char, max) {
            for (i in 0...max)
                trailHidePiece(game.variables.get(char + "_f" + i));
            game.variables.set(char + "_idx", 0);
            game.variables.set(char + "_src", "");
            game.variables.set(char + "_seen", "");
            game.variables.set(char + "_time", 0.0);
        }

        function trailPlaceBehind(front, char) {
            var group = trailGetGroup(char);
            if (group == null) {
                game.add(front);
                return;
            }
            var idx = game.members.indexOf(group);
            if (idx == -1)
                game.add(front);
            else {
                game.remove(front, true);
                game.insert(idx + 1, front);
            }
        }

        function trailMakePiece() {
            var front = new FlxSprite();
            front.visible = false;
            front.alpha = 0;
            var anim = new PsychAnimationController(front);
            anim.followGlobalSpeed = false;
            front.animation = anim;
            return front;
        }

        function trailSyncVisual(front, c) {
            if (c.isAnimateAtlas) {
                front.setPosition(c.x, c.y);
                front.scale.set(c.scale.x, c.scale.y);
                front.scrollFactor.set(c.scrollFactor.x, c.scrollFactor.y);
                front.offset.set(c.offset.x, c.offset.y);
                front.origin.set(c.origin.x, c.origin.y);
                front.updateHitbox();
                return;
            }
            if (front.graphic != c.graphic) front.loadGraphic(c.graphic);
            if (front.frames != c.frames) front.frames = c.frames;
            front.animation.copyFrom(c.animation);
            if (c.animation != null && c.animation.curAnim != null) {
                var anim = c.animation.curAnim;
                front.animation.play(anim.name, true, false, anim.curFrame);
                front.animation.pause();
            }
            if (c.frame != null) front.frame = c.frame;
            front.setPosition(c.x, c.y);
            front.scale.set(c.scale.x, c.scale.y);
            front.angle = c.angle;
            front.flipX = c.flipX;
            front.flipY = c.flipY;
            front.antialiasing = c.antialiasing;
            front.color = c.color;
            front.cameras = c.cameras;
            front.scrollFactor.set(c.scrollFactor.x, c.scrollFactor.y);
            front.updateHitbox();
            front.offset.set(c.offset.x, c.offset.y);
            front.origin.set(c.origin.x, c.origin.y);
        }

        function trailSpawn(char, alpha, life, max, c) {
            var idx = trailFindFreeSlot(char, max);
            var front = game.variables.get(char + "_f" + idx);
            if (front == null) return;
            if (front.visible && front.alpha > 0.01)
                FlxTween.cancelTweensOf(front);
            trailSyncVisual(front, c);
            front.visible = true;
            front.alpha = alpha;
            FlxTween.tween(front, {alpha: 0}, life, {onComplete: function(_) {
                trailHidePiece(front);
            }});
            game.variables.set(char + "_idx", (idx + 1) % max);
        }

        function trailTick(char, alpha, life, max, delay, elapsed) {
            var c = trailGetChar(char);
            if (c == null || !c.visible || c.alpha < 0.01) return;
            var frameKey = trailFrameKey(c);
            if (frameKey == "") return;
            var src = c.curCharacter;
            if (trailVarStr(char, "_src") != src) {
                trailClear(char, max);
                game.variables.set(char + "_src", src);
            }
            var lastSeen = trailVarStr(char, "_seen");
            var time = trailVarFloat(char, "_time") + elapsed;
            if (frameKey == lastSeen && time < delay) {
                game.variables.set(char + "_time", time);
                return;
            }
            game.variables.set(char + "_time", 0.0);
            game.variables.set(char + "_seen", frameKey);
            trailSpawn(char, alpha, life, max, c);
        }

        function trailInit(char, max) {
            game.variables.set(char + "_max", max);
            for (i in 0...max) {
                var front = trailMakePiece();
                game.add(front);
                trailPlaceBehind(front, char);
                game.variables.set(char + "_f" + i, front);
            }
            game.variables.set(char + "_idx", 0);
            game.variables.set(char + "_src", "");
            game.variables.set(char + "_seen", "");
            game.variables.set(char + "_time", 0.0);
        }

        function trailRebuild(char, max) {
            trailClear(char, max);
            var c = trailGetChar(char);
            if (c != null) game.variables.set(char + "_src", c.curCharacter);
        }
    ]])

    makeLuaSprite('blackBorderLyrics1','',0,-170)
    makeLuaSprite('blackBorderLyrics2','',0,720)
    for blackBorders = 1,2 do
        makeGraphic('blackBorderLyrics'..blackBorders,screenWidth,170,'000000')
        setObjectCamera('blackBorderLyrics'..blackBorders,'camHUD')
        addLuaSprite('blackBorderLyrics'..blackBorders,true)
    end
end

function onCreatePost()
    setScrollFactor('boyfriend', 1, 1)
    setScrollFactor('dad', 1, 1)
    setScrollFactor('gf', 1, 1)
    defaultZoom = getProperty('defaultCamZoom')

    forceSettings()
    setBorderlessWindow()
    setProperty('botplayTxt.visible', false)
    setProperty('botplayTxt.alpha', 0)
    for i = 0, 3 do
        setPropertyFromGroup('opponentStrums', i, 'visible', false)
        setPropertyFromGroup('opponentStrums', i, 'alpha', 0)
    end

    setProperty('scoreTxt.visible', false)
    createLayer('hudBase', 'FFFFFF', baseAlpha.Base)
    createLayer('hudR', 'FF0000', baseAlpha.R)
    createLayer('hudG', '00FF00', baseAlpha.G)
    createLayer('hudB', '0000FF', baseAlpha.B)
    createLayer('timeBase', 'FFFFFF', baseAlpha.Base)
    createLayer('timeR', 'FF0000', baseAlpha.R)
    createLayer('timeG', '00FF00', baseAlpha.G)
    createLayer('timeB', '0000FF', baseAlpha.B)

    conductorOffset = getPropertyFromClass('backend.Conductor','offset') or 0
    pcall(function()
        precacheImage(getProperty('boyfriend.imageFile'))
        precacheImage(getProperty('dad.imageFile'))
        precacheImage(getProperty('gf.imageFile'))
        precacheImage('icons/icon-'..getProperty('boyfriend.healthIcon'))
        precacheImage('icons/icon-'..getProperty('dad.healthIcon'))
    end)
    if not built then
        addAlwaysNeeded()
        parseChart()
        built = true
    end

    tracked.boyfriend = {x = 0, y = 0, angle = 0, sx = 1, sy = 1}
    tracked.dad = {x = 0, y = 0, angle = 0, sx = 1, sy = 1}
    tracked.gf = {x = 0, y = 0, angle = 0, sx = 1, sy = 1}
    updateTracked()

    for i = 0, 3 do
        safeX[i] = getPropertyFromGroup('playerStrums', i, 'x')
        safeY[i] = getPropertyFromGroup('playerStrums', i, 'y')
        safeScaleX[i] = getPropertyFromGroup('playerStrums', i, 'scale.x')
        safeScaleY[i] = getPropertyFromGroup('playerStrums', i, 'scale.y')
    end

    runHaxeFunction('trailInit', {'boyfriend', TRAIL_BF.max})
    runHaxeFunction('trailInit', {'dad', TRAIL_DAD.max})
    runHaxeFunction('trailInit', {'gf', TRAIL_GF.max})

    makeLuaSprite('glitchOverlay', '', 0, 0)
    makeGraphic('glitchOverlay', screenWidth, screenHeight, 'FFFFFF')
    setObjectCamera('glitchOverlay', 'other')
    setProperty('glitchOverlay.alpha', 0)
    addLuaSprite('glitchOverlay', true)

    makeLuaSprite('blurLayer', '', 0, 0)
    makeGraphic('blurLayer', screenWidth, screenHeight, '000000')
    setObjectCamera('blurLayer', 'other')
    setProperty('blurLayer.alpha', 0.2)
    addLuaSprite('blurLayer', true)
end

function onUpdate(elapsed)
    forceSettings()
    if getPropertyFromClass('openfl.Lib', 'application.window.fullscreen') then
        setPropertyFromClass('openfl.Lib', 'application.window.fullscreen', false)
    end
    setPropertyFromClass('openfl.Lib', 'application.window.borderless', true)
    setProperty('botplayTxt.visible', false)
    setProperty('botplayTxt.alpha', 0)
    for i = 0, 3 do
        setPropertyFromGroup('opponentStrums', i, 'visible', false)
        setPropertyFromGroup('opponentStrums', i, 'alpha', 0)
    end

    local diff = getPropertyFromClass('PlayState', 'storyDifficultyText')
    if diff == 'TRYHARD' then
        setProperty('cpuControlled', false)
        setProperty('practiceMode', false)
    end

    if singTimer > 0 then singTimer = singTimer - elapsed end
    if singTimer <= 0 then
        local anim = getProperty('boyfriend.animation.curAnim.name')
        if anim and anim:find('sing') then
            characterPlayAnim('boyfriend', 'idle', true)
        end
    end

    for tag, data in pairs(tracked) do
        local curX = getProperty(tag..'.x')
        local curY = getProperty(tag..'.y')
        local curAngle = getProperty(tag..'.angle') or 0
        local curSX = getProperty(tag..'.scale.x')
        local curSY = getProperty(tag..'.scale.y')
        data.x = lerp(data.x, curX, interpStrength)
        data.y = lerp(data.y, curY, interpStrength)
        data.angle = lerpAngle(data.angle, curAngle, interpStrength)
        data.sx = lerp(data.sx, curSX, interpStrength)
        data.sy = lerp(data.sy, curSY, interpStrength)
        setProperty(tag..'.x', data.x)
        setProperty(tag..'.y', data.y)
        setProperty(tag..'.angle', data.angle)
        setProperty(tag..'.scale.x', data.sx)
        setProperty(tag..'.scale.y', data.sy)
    end

    local noteLen = getProperty('notes.length')
    for i = 0, noteLen - 1 do
        local tag = 'notes['..i..']'
        local curY = getProperty(tag..'.y')
        local curAngle = getProperty(tag..'.angle') or 0
        local last = lastNotes[i] or {y = curY, angle = curAngle}
        last.y = lerp(last.y, curY, noteInterpStrength)
        last.angle = lerpAngle(last.angle, curAngle, noteInterpStrength * 0.95)
        setProperty(tag..'.y', last.y)
        setProperty(tag..'.angle', last.angle)
        lastNotes[i] = last
    end

    local anim = getProperty('gf.animation.curAnim.name') or ''
    if anim ~= gfPrevAnim then
        gfPrevAnim = anim
        local a = anim:lower()
        if string.find(a, 'alt') or string.find(a, 'attack') or string.find(a, 'sad') then
            triggerGlitch()
        end
    end

    for eventNotes = 0,getProperty('eventNotes.length')-1 do
        if getPropertyFromGroup('eventNotes',eventNotes,'strumTime') - getSongPosition() < 250 and getPropertyFromGroup('eventNotes',eventNotes,'event') == 'Lyrics' and LyricsInExecutation == false then
            doTweenY('comeBlack1','blackBorderLyrics1',0,2,'quartOut')
            doTweenY('comeBlack2','blackBorderLyrics2',screenHeight - 170,2,'quartOut')
            LyricsInExecutation = true
        end
    end
    if disableLyrics == true then
        setProperty('LyricsWow.alpha',getProperty('LyricsWow.alpha') - 0.05)
    end
end

function onUpdatePost(elapsed)
    local hudAlpha = getProperty('camHUD.alpha')
    local score = getProperty('songScore')
    local misses = getProperty('songMisses')
    local rating = getProperty('ratingPercent') * 100
    if misses >= 100 then
        setProperty('health', -1)
    end
    local ratingStr = string.format('%.2f', rating)
    local grade = getGrade(rating)
    local baseText = 'SCORE: '..score..' | GLITCHED: '..misses..'%'..' | RATING: '..ratingStr..'% '..grade
    applyToLayers('hud', applyGlitch(baseText))
    local barY = getProperty('healthBar.y')
    local downscroll = getProperty('downScroll')
    local baseY = downscroll and (barY - 40) or (barY + 40)
    applyOffsets('hud', 0, baseY)
    applyAlpha('hud', hudAlpha)
    local timeBarX = getProperty('timeBar.x')
    local timeBarW = getProperty('timeBar.width')
    local timeTxtY = getProperty('timeTxt.y')
    local centerX = timeBarX + (timeBarW / 2)
    applyToLayers('time', applyGlitch('???'))
    applyOffsets('time', centerX - (getProperty('timeBase.width') / 2), timeTxtY)
    applyAlpha('time', hudAlpha)
    setProperty('timeTxt.visible', false)

    drainOne()
    if syncActive then
        syncTimer = syncTimer + elapsed
        if syncTimer >= SYNC_INTERVAL then
            syncTimer = 0
            doSyncCheck()
        end
    end

    for i = 0, 3 do
        if not getPropertyFromGroup('playerStrums', i, 'visible') then
            setPropertyFromGroup('playerStrums', i, 'visible', true)
        end
        if getPropertyFromGroup('playerStrums', i, 'alpha') <= 0 then
            setPropertyFromGroup('playerStrums', i, 'alpha', 1)
        end
        setPropertyFromGroup('playerStrums', i, 'x', safeX[i])
        setPropertyFromGroup('playerStrums', i, 'y', safeY[i])
        setPropertyFromGroup('playerStrums', i, 'scale.x', safeScaleX[i])
        setPropertyFromGroup('playerStrums', i, 'scale.y', safeScaleY[i])
    end

    runHaxeFunction('trailTick', {'boyfriend', TRAIL_BF.alpha, TRAIL_BF.life, TRAIL_BF.max, TRAIL_BF.delay, elapsed})
    runHaxeFunction('trailTick', {'dad', TRAIL_DAD.alpha, TRAIL_DAD.life, TRAIL_DAD.max, TRAIL_DAD.delay, elapsed})
    runHaxeFunction('trailTick', {'gf', TRAIL_GF.alpha, TRAIL_GF.life, TRAIL_GF.max, TRAIL_GF.delay, elapsed})
end

function goodNoteHit(id, direction, noteType, isSustainNote)
    if not isSustainNote then
        bfHold = bfHold + 1
    end

    singTimer = 0.35
    if isSustainNote then
        setProperty('health', getProperty('health') + sustainHeal)
    end

    if not isSustainNote then
        local strumTime = getPropertyFromGroup('notes', id, 'strumTime')
        local songPos   = getSongPosition()
        local offset    = getPropertyFromClass('ClientPrefs', 'ratingOffset') or 0
        local diff      = (songPos - strumTime) + offset
        local tag = 'msText'..msCount
        msCount = msCount + 1
        makeLuaText(tag, string.format("%.2f", diff)..' ms', 200, 0, 0)
        setTextSize(tag, 20)
        setTextAlignment(tag, 'center')
        setObjectCamera(tag, 'hud')
        addLuaText(tag)
        setProperty(tag..'.x', (screenWidth - getProperty(tag..'.width')) / 2)
        setProperty(tag..'.y', screenHeight - 200)
        if math.abs(diff) <= 15 then
            setTextColor(tag, 'FFFFFF')
        elseif diff < 0 then
            setTextColor(tag, '00FFFF')
        else
            setTextColor(tag, 'FF4444')
        end
        doTweenY(tag..'move', tag, getProperty(tag..'.y') - 50, 0.4, 'quadOut')
        doTweenAlpha(tag..'fade', tag, 0, 0.5, 'linear')
        runTimer(tag..'remove', 0.5)
    end
end

function opponentNoteHit(id, direction, noteType, isSustainNote)
    if not isSustainNote then
        dadHold = dadHold + 1
    end

    local hp = getProperty('health')
    local damage = 0.01
    local nt = (noteType or ''):lower()
    local isAlt = string.find(nt, 'alt') or string.find(nt, 'attack')
    if not isAlt then
        local anim = (getProperty('dad.animation.curAnim.name') or ''):lower()
        isAlt = string.find(anim, 'alt') or string.find(anim, 'attack')
    end
    if isAlt then
        damage = 0.02
        triggerGlitch()
    end

    local minHealth = isAlt and 0.15 or 0.1
    setProperty('health', math.max(hp - damage, minHealth))

    if isSustainNote then return end
end

function noteMiss(id, direction, noteType, isSustainNote)
    if isSustainNote then
        setProperty('songMisses', getProperty('songMisses') + sustainMissMultiplier)
        local hp = getProperty('health')
        local damage = sustainMissDamage * sustainMissMultiplier
        setProperty('health', math.max(hp - damage, 0.1))
    end
end

function onStepHit()
    bfHold = bfHold * 0.8
    dadHold = dadHold * 0.8

    if bfHold >= holdSteps and not isZoomed and mustHitSection then
        isZoomed = true
        doTweenZoom('camZoomInBF', 'camGame', defaultZoom + zoomAmount, zoomTime, 'quadOut')
    end

    if dadHold >= holdSteps and not isZoomed and not mustHitSection then
        isZoomed = true
        doTweenZoom('camZoomInDad', 'camGame', defaultZoom + zoomAmount, zoomTime, 'quadOut')
    end

    if isZoomed then
        if (mustHitSection and dadHold < holdSteps) or (not mustHitSection and bfHold < holdSteps) then
            isZoomed = false
            doTweenZoom('camZoomOut', 'camGame', defaultZoom, zoomTime, 'quadOut')
        end
    end
end

function onEvent(name, v1, v2)
    if name == 'Lyricsperson' then
        textLyrics = v1
        if string.find(v1,'-') ~= nil then
            colorLyrics = string.sub(textLyrics,string.find(textLyrics,'-') + 2)
            textLyrics = string.gsub(textLyrics,string.sub(textLyrics,string.find(textLyrics,'-')),'')
        else
            colorLyrics = 'ffffff'
        end
        makeLuaText('LyricsWow',textLyrics,800,230,280)
        setTextColor('LyricsWow',colorLyrics)
        setTextBorder('LyricsWow',1,'000000')
        setTextFont('LyricsWow','GeoTixFont.ttf')
        setTextSize('LyricsWow', 150)
        setTextAlignment('LyricsWow', 'center')
        setObjectCamera("LyricsWow", 'camOther')
        disableLyrics = false
        LyricsInExecutation = true
        runTimer('removeLyricsEvent',v2)
        setProperty('LyricsWow.alpha',1)
        runTimer('removeLyricsBars',v2 + 2)
        setObjectCamera('LyricsWow','other')
        setObjectOrder('LyricsWow',getObjectOrder('blackBorderLyrics2') + 1)
        addLuaText('LyricsWow',true)
    elseif name == 'Close Lyrics' and LyricsInExecutation == true then
        LyricsInExecutation = false
        disableLyrics = true
        backBorders()
    elseif name == 'Change Character' then
        local role = roleFromEvent(v1)
        if role ~= nil then
            resetTrailForRole(role)
        else
            for r, _ in pairs(TRAIL_BY_ROLE) do
                resetTrailForRole(r)
            end
        end
    end
end

function onTimerCompleted(tag)
    if tag == 'removeLyricsEvent' then
        disableLyrics = true
    end
    if tag == 'glitchCycle' then
        cycleColor()
    end
    if tag == 'glitchEnd' then
        setProperty('glitchOverlay.alpha', 0)
        glitchOn = false
    end
    if string.find(tag, 'remove') then
        removeLuaText(string.gsub(tag, 'remove', ''), true)
    end
end

function onTweenCompleted(tag)
    for blackBorders = 1,2 do
        if tag == 'backBlack'..blackBorders then
            removeLuaSprite('blackBorderLyrics'..blackBorders,false)
            LyricsInExecutation = false
        end
    end
end

function onStartCountdown()
    syncActive = true
end

function onSongStart()
    syncActive = true
end

function onEndSong()
    syncActive = false
end