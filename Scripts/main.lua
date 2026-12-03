-- Skill Names (by RaPoZaUm)
-- Shows each perk's and ability's name next to its icon on the skill tree screen.
-- Names come from the game itself (TraitAsset.LocalizedName), so they follow the game language.
--
-- Safety rules (learned on Next Step):
--   * no Blueprint hooks; all work runs on the game thread from ONE frame loop
--   * text widgets are made with the game's own DWW_Text class and a style CLASS found by path
--   * the skill tree screen is searched for rarely and only until found

local VERSION = "dev"
local TAG = "[SkillNames] "
local function log(s) print(TAG .. tostring(s) .. "\n") end
log("Skill Names " .. VERSION)

local MOD_ID = "SkillNames"
local MOD_DIR
do
    local src = (debug and debug.getinfo and debug.getinfo(1, "S").source) or ""
    MOD_DIR = src:match("^@(.*)[\\/][Ss]cripts[\\/][^\\/]+$") or "Mods\\SkillNames"
end
local INI_PATH = MOD_DIR .. "\\config.ini"

---------------------------------------------------------------- settings (config.ini, Mod Settings Menu)
local OPT_ORDER = { "Enabled", "LabelSize", "Abilities", "DimLocked" }
local OPT_DEFAULTS = { Enabled = 1, LabelSize = 100, Abilities = 1, DimLocked = 1 }
local opt = {}
local function loadOpts()
    for k, v in pairs(OPT_DEFAULTS) do opt[k] = v end
    local f = io.open(INI_PATH, "r")
    if not f then
        local w = io.open(INI_PATH, "w")
        if w then
            w:write("; Skill Names player settings. Also editable in Mod Settings Menu (applied without restart).\n[SkillNames]\n")
            for _, k in ipairs(OPT_ORDER) do w:write(k .. " = " .. tostring(OPT_DEFAULTS[k]) .. "\n") end
            w:close()
        end
        return
    end
    local section
    for line in f:lines() do
        local s = line:match("^%s*%[(.-)%]")
        if s then section = s
        elseif section == "SkillNames" then
            local k, v = line:match("^%s*([%w_]+)%s*=%s*([%-%d%.]+)")
            if k and OPT_DEFAULTS[k] ~= nil then opt[k] = tonumber(v) end
        end
    end
    f:close()
end
loadOpts()
local function on(k) return (tonumber(opt[k]) or 0) ~= 0 end
local function sizeScale()
    local p = tonumber(opt.LabelSize) or 100
    if p < 50 then p = 50 elseif p > 200 then p = 200 end
    return p / 100
end

---------------------------------------------------------------- tuning
local BASE_SCALE   = 0.75   -- LabelSize 100% = this render scale of the HUD objective font
local WRAP_AT      = 150    -- px, inside the button (the icon area is 152 px wide)
local GAP_ABOVE    = 2      -- px between label and icon
local GAP_BELOW    = 6      -- px below the icon's box (ultimate perks)
local GAP_BELOW_ABILITY = 12 -- px below an ability's box (clears its level diamonds)
local SHADOW_OFFSET = 2     -- px drop shadow, keeps names readable over the tree's lines
local CREATE_MAX_PER_TICK = 8      -- labels made per loop tick at most...
local CREATE_BUDGET_S     = 0.008  -- ...and no more once a tick has spent 8 ms (at least 1)
local LOCKED_ALPHA = 0.55   -- opacity of labels on perks not bought yet
local ULTIMATE_TIER = 4
local ABILITY_TREE  = 8     -- ECharacterDevelopmentMode of the abilities column

---------------------------------------------------------------- helpers
local function live(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function get(o, k) local ok, v = pcall(function() return o[k] end); if ok then return v end; return nil end
local function fname(o) local ok, v = pcall(function() return o:GetFName():ToString() end); return ok and v or "?" end
local function clsname(o) local ok, v = pcall(function() return o:GetClass():GetFName():ToString() end); return ok and v or "?" end
local cache = {}
local function cdo(path)
    if live(cache[path]) then return cache[path] end
    local ok, r = pcall(StaticFindObject, path)
    if ok and live(r) then cache[path] = r; return r end
    return nil
end

-- step log: each message once, so a crash leaves the last step in UE4SS.log
local stepsSeen = {}
local function step(s) if not stepsSeen[s] then stepsSeen[s] = true; log(s) end end

---------------------------------------------------------------- perk state
local CD
local function charDev()
    if live(CD) then return CD end
    local ok, c = pcall(FindFirstOf, "CharacterDevelopmentSubsystem")
    if ok and live(c) then CD = c end
    return CD
end

local probeLogged, probeSeen = 0, {}
local function perkState(asset)
    -- returns level (number or nil), hidden (bool)
    local cd = charDev()
    local level, hidden
    if cd then
        local okL, l = pcall(function() return cd:GetTraitLevel(asset) end)
        if okL and type(l) == "number" then level = l end
        local okH, h = pcall(function() return cd:IsTraitHidden(asset) end)
        if okH and type(h) == "boolean" then hidden = h end
    end
    local descHidden = get(asset, "DescriptionHidden") == true
    -- debug probe: the asset's name is only looked up when it may actually be logged
    if probeLogged < 3 or descHidden then
        local pkey = fname(asset)
        if not probeSeen[pkey] then
            probeSeen[pkey] = true
            probeLogged = probeLogged + 1
            log(string.format("state %s: level=%s IsTraitHidden=%s DescriptionHidden=%s",
                pkey, tostring(level), tostring(hidden), tostring(descHidden)))
        end
    end
    if hidden == nil then
        -- fallback: the game hides these until discovered; show once any level is owned
        hidden = descHidden and not (level and level > 0)
    end
    return level, hidden
end

---------------------------------------------------------------- labels

local function textClass()
    local c = cdo("/Game/_Dawnwalker/UI/_Unified/BaseWidgets/DWW_Text.DWW_Text_C")
    if not live(c) then c = cdo("/Script/CommonUI.CommonTextBlock") end
    return c
end
-- Resolved once and kept. The HUD Objective style was tried first up to 1.0.2, but it doesn't
-- exist in this game (every version actually used BaseHUD), and each failed lookup cost ~30 ms
-- per label. Only BaseHUD is looked up now.
local styleCached
local function textStyle()
    if live(styleCached) then return styleCached end
    local s = cdo("/Game/_Dawnwalker/UI/_Unified/HUD/Styles/DWS_Text_BaseHUD.DWS_Text_BaseHUD_C")
    if live(s) then
        styleCached = s
        step("label style: " .. fname(s))
    end
    return s
end

local function placeLabel(L)
    -- render-only transforms: never change the tree's layout. Re-run on every refresh so the
    -- offset follows the label's real (wrapped) height once the game has laid it out.
    local s = BASE_SCALE * sizeScale()
    local tb = L.tb
    local h = 0
    pcall(function() h = tb:GetDesiredSize().Y end)
    if type(h) ~= "number" or h <= 0 then h = 32 end
    if L.lastH == h and L.lastS == s then return end
    L.lastH, L.lastS = h, s
    -- pivot on the edge that touches the icon, so scaling grows away from it
    pcall(function() tb:SetRenderTransformPivot({ X = 0.5, Y = L.below and 0.0 or 1.0 }) end)
    pcall(function() tb:SetRenderScale({ X = s, Y = s }) end)
    -- above: slot is top-aligned, move the whole box up by its height
    -- below: slot is bottom-aligned, move the whole box down by its height
    local gapBelow = L.ability and GAP_BELOW_ABILITY or GAP_BELOW
    local dy = L.below and (h + gapBelow) or -(h + GAP_ABOVE)
    pcall(function() tb:SetRenderTranslation({ X = 0, Y = dy }) end)
end

-- dark drop shadow; set after the widget is live, because the text style re-applies its own
local function applyShadow(tb)
    pcall(function() tb:SetShadowOffset({ X = SHADOW_OFFSET, Y = SHADOW_OFFSET }) end)
    pcall(function() tb:SetShadowColorAndOpacity({ R = 0, G = 0, B = 0, A = 1 }) end)
end

-- Overlay -> SizeBox (0x0, centred on the icon's top or bottom edge) -> CanvasPanel -> text.
-- The text's top (above) or bottom (below) edge lands on the icon's edge, exactly where the
-- old Top/Bottom-aligned Overlay slot put it, so placeLabel's offsets still apply unchanged.
local function addViaHolder(ov, outer, tb, below)
    local sbCls = cdo("/Script/UMG.SizeBox")
    local cvCls = cdo("/Script/UMG.CanvasPanel")
    if not (live(sbCls) and live(cvCls)) then step("SizeBox/CanvasPanel class not found"); return false end
    local okS, sb = pcall(StaticConstructObject, sbCls, outer)
    local okV, cv = pcall(StaticConstructObject, cvCls, outer)
    if not (okS and live(sb) and okV and live(cv)) then step("could not create label holder"); return false end
    pcall(function() sb:SetVisibility(3) end)                  -- HitTestInvisible
    pcall(function() cv:SetVisibility(3) end)
    local okW = pcall(function() sb:SetWidthOverride(0) end)
    local okH = pcall(function() sb:SetHeightOverride(0) end)
    if not (okW and okH) then step("could not zero the label holder"); return false end
    local okB, bslot = pcall(function() return sb:AddChild(cv) end)
    if not (okB and live(bslot)) then step("could not put canvas in holder"); return false end
    local okT, cslot = pcall(function() return cv:AddChildToCanvas(tb) end)
    if not (okT and live(cslot)) then step("could not put label in canvas"); return false end
    local okAS = pcall(function() cslot:SetAutoSize(true) end)  -- text keeps its own size
    if not okAS then step("could not auto-size label"); return false end
    pcall(function() cslot:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 0, Y = 0 } }) end)
    pcall(function() cslot:SetPosition({ X = 0, Y = 0 }) end)
    pcall(function() cslot:SetAlignment({ X = 0.5, Y = below and 1 or 0 }) end)
    local okO, oslot = pcall(function() return ov:AddChild(sb) end)
    if not (okO and live(oslot)) then step("could not add label holder to button"); return false end
    pcall(function() oslot:SetHorizontalAlignment(2) end)      -- HAlign_Center
    pcall(function() oslot:SetVerticalAlignment(below and 3 or 1) end)  -- Bottom / Top
    step("label holder added")
    return true
end

-- Where label building spends its time (1.0.2 logged ~40 ms per label around the style).
-- Summed per phase and logged once per screen build, so the log shows what to speed up.
local buildT, buildN = {}, 0
local BUILD_PHASES = { "construct", "style", "text", "holder", "prepass" }
local function phase(name, t0)
    local t1 = os.clock()
    buildT[name] = (buildT[name] or 0) + (t1 - t0)
    return t1
end
local function logBuildTimes()
    if buildN == 0 then return end
    local parts = {}
    for _, k in ipairs(BUILD_PHASES) do
        parts[#parts + 1] = string.format("%s %.1f", k, (buildT[k] or 0) * 1000 / buildN)
    end
    log(string.format("label build, average ms per label over %d: %s", buildN, table.concat(parts, ", ")))
    buildT, buildN = {}, 0
end

-- The style class is applied by writing the Style property before the text is added to the
-- button: the game applies it when it builds the text (SetStyle would apply it right away and
-- again at build). Falls back to SetStyle if the property can't be written.
local styleByProperty = true
local function setStyle(tb, style)
    if styleByProperty then
        local ok = pcall(function() tb.Style = style end)
        if ok then return end
        styleByProperty = false
        step("Style property not writable, using SetStyle")
    end
    pcall(function() tb:SetStyle(style) end)
end

local function makeLabel(btn, asset, below)
    local box = get(btn, "ScaleBoxMain")
    if not live(box) then step("button has no ScaleBoxMain"); return nil end
    local okO, ov = pcall(function() return box:GetChildAt(0) end)
    if not (okO and live(ov)) then step("button has no inner panel"); return nil end
    if clsname(ov) ~= "Overlay" then step("inner panel is " .. clsname(ov) .. ", expected Overlay"); return nil end
    local outer = get(btn, "WidgetTree")
    if not live(outer) then step("button has no WidgetTree"); return nil end
    local cls = textClass()
    if not live(cls) then step("text class not found"); return nil end
    local t = os.clock()
    local okC, tb = pcall(StaticConstructObject, cls, outer)
    if not (okC and live(tb)) then step("could not create text widget"); return nil end
    buildN = buildN + 1
    t = phase("construct", t)
    step("text widget created")
    local style = textStyle()
    if live(style) then setStyle(tb, style) end
    t = phase("style", t)
    step("style set")
    pcall(function() tb.WrapTextAt = WRAP_AT end)
    pcall(function() tb:SetJustification(1) end)               -- centre
    pcall(function() tb:SetText(asset.LocalizedName) end)
    pcall(function() tb:SetVisibility(3) end)                  -- HitTestInvisible: never takes clicks
    pcall(function() tb:SetRenderOpacity(0) end)               -- invisible until all are ready
    t = phase("text", t)
    step("adding label to button")
    -- The label must not add to the icon Overlay's desired size: a name wider than the icon
    -- would widen the Overlay, and the icon image (which fills the Overlay) would stretch.
    -- So the label sits in a 0x0 SizeBox holding a CanvasPanel; the canvas lets the text keep
    -- its own full size and simply overflow the empty box. If any of that fails, fall back to
    -- adding the text straight to the Overlay, as 1.0.1 did.
    if not addViaHolder(ov, outer, tb, below) then
        step("holder failed, adding label straight to the icon panel")
        local okA, slot = pcall(function() return ov:AddChild(tb) end)
        if not (okA and live(slot)) then step("could not add label to button"); return nil end
        pcall(function() slot:SetHorizontalAlignment(2) end)   -- HAlign_Center
        pcall(function() slot:SetVerticalAlignment(below and 3 or 1) end)   -- Bottom / Top
    end
    applyShadow(tb)
    t = phase("holder", t)
    -- measure the wrapped text now, so the label can be put in its final spot straight away
    pcall(function() tb:ForceLayoutPrepass() end)
    phase("prepass", t)
    step("label added to button")
    return tb
end

-- Each skill tree screen (the Character menu has one, the shrine level-up screen another) keeps
-- its own labels. S.revealF is 0 while its labels are being built, then fades to 1 so all its
-- names appear together.
local screens = {}     -- screen address -> S
local function newScreen(w)
    return { w = w, name = fname(w), labels = {}, skipped = {}, creating = true, revealF = 0,
             settle = 0, nextRebuild = 0 }
end
local function eachLabel(fn)
    for _, S in pairs(screens) do for _, L in pairs(S.labels) do fn(L, S) end end
end
local function applyAlpha(L)
    local a = (L.alpha or 1) * (L.S and L.S.revealF or 1)
    pcall(function() L.tb:SetRenderOpacity(a) end)
end

local function refreshLabel(L)
    if not live(L.tb) then return end
    if not on("Enabled") or (L.ability and not on("Abilities")) then
        pcall(function() L.tb:SetVisibility(1) end)            -- Collapsed
        return
    end
    local level, hidden = perkState(L.asset)
    if hidden then
        pcall(function() L.tb:SetVisibility(1) end)
        return
    end
    pcall(function() L.tb:SetVisibility(3) end)
    local alpha = 1.0
    if on("DimLocked") and level ~= nil and level <= 0 then alpha = LOCKED_ALPHA end
    L.alpha = alpha
    applyAlpha(L)
end

local function eachButton(S, fn)
    if not live(S.w) then return end
    pcall(function()
        S.w.TraitWidgetsMap:ForEach(function(k, v)
            local btn = v:get()
            if live(btn) then fn(btn) end
        end)
    end)
end

-- Makes new labels until this tick's time budget is spent (always at least one, at most
-- CREATE_MAX_PER_TICK). Buttons are keyed by address (Lua wrappers of the same object are
-- not ==, which made v0.1 rebuild all 90 labels every 1.5 s).
local firstBatchLogged = false
local function labelSome(S)
    local t0, made, missing = os.clock(), 0, 0
    local labels, skipped = S.labels, S.skipped   -- skipped: empty ability slots
    eachButton(S, function(btn)
        local okK, addr = pcall(function() return btn:GetAddress() end)
        if not okK then return end
        local key = tostring(addr)
        if skipped[key] then return end
        local L = labels[key]
        if L and live(L.tb) then return end
        if made >= CREATE_MAX_PER_TICK or (made > 0 and os.clock() - t0 >= CREATE_BUDGET_S) then
            missing = missing + 1; return
        end
        local asset = get(btn, "Trait")
        if not live(asset) then skipped[key] = true; return end   -- empty ability slot
        local tree = get(asset, "SkillTree")
        local tier = get(asset, "Tier")
        local ability = (tree == ABILITY_TREE)
        -- abilities go below (their top row would hit the "ABILITIES" header), and so do
        -- the ultimate perks (their row sits right under its divider)
        local below = ability or tier == ULTIMATE_TIER
        local tb = makeLabel(btn, asset, below)
        if tb then
            local L = { tb = tb, asset = asset, below = below, ability = ability, S = S,
                        watchHidden = get(asset, "DescriptionHidden") == true }
            placeLabel(L)            -- final spot right away (still invisible)
            labels[key] = L
            made = made + 1
        else
            skipped[key] = true
        end
    end)
    if made > 0 then
        if not firstBatchLogged then        -- once: the per-phase summary follows at the end
            firstBatchLogged = true
            log(string.format("first batch of %d labels took %.0f ms", made, (os.clock() - t0) * 1000))
        end
    end
    return made, missing
end

local refreshLogged = false
local function refreshAll(onlyS)
    local t0, n = os.clock(), 0
    for _, S in pairs(screens) do
        if onlyS == nil or S == onlyS then
            for _, L in pairs(S.labels) do
                if live(L.tb) then
                    placeLabel(L)
                    refreshLabel(L)
                    applyShadow(L.tb)
                    n = n + 1
                end
            end
        end
    end
    if not refreshLogged and n > 60 then
        refreshLogged = true
        log(string.format("full refresh of %d labels took %.1f ms", n, (os.clock() - t0) * 1000))
    end
end

-- A cheap fingerprint of everything that changes a label: perks bought or reset, and the two
-- hidden perks being discovered. Labels are only updated when it changes, so the screen costs
-- nothing while you just look at it or play.
local settingsRev = 0
local sigMethod
local function stateSig()
    local cd = charDev()
    if not cd then return "nocd" end
    local parts = { settingsRev }
    if sigMethod ~= "levels" then
        local okS, spent = pcall(function() return cd:GetSpentTraitPointAmount() end)
        local okB, bought = pcall(function() return cd:GetBoughtTraitsCount() end)
        if (okS and type(spent) == "number") or (okB and type(bought) == "number") then
            if not sigMethod then sigMethod = "counters"; log("change check: point counters") end
            parts[#parts + 1] = tostring(okS and spent) .. "/" .. tostring(okB and bought)
        else
            sigMethod = "levels"
            log("change check: point counters unavailable, using perk levels")
        end
    end
    -- one screen's labels are enough: every screen shows the same perks
    local _, S = next(screens)
    if S then
        for _, L in pairs(S.labels) do
            if sigMethod == "levels" then
                local okL, l = pcall(function() return cd:GetTraitLevel(L.asset) end)
                parts[#parts + 1] = tostring(okL and l)
            end
            if L.watchHidden then
                local okH, h = pcall(function() return cd:IsTraitHidden(L.asset) end)
                parts[#parts + 1] = tostring(okH and h)
            end
        end
    end
    return table.concat(parts, ",")
end

---------------------------------------------------------------- game-thread loop
-- one loop, registered once; ~every 10 frames
local tick = 0
local nextRefresh = 0
local lastSig

-- Finds skill tree screens we don't know yet. A full object search, so it only runs:
--   * every 3 s until the first screen exists (before you first open the menu), and
--   * for a few seconds after you start using a shrine (it has its own skill tree screen).
local function findScreens()
    local t0 = os.clock()
    local ok, all = pcall(FindAllOf, "WBP_Hub_CharacterDevelopment_Trees_C")
    local ms = (os.clock() - t0) * 1000
    local found = 0
    if ok and type(all) == "table" then
        for _, w in ipairs(all) do
            if live(w) and not fname(w):find("^Default__") then
                local okA, addr = pcall(function() return w:GetAddress() end)
                local key = okA and tostring(addr) or nil
                if key and not screens[key] then
                    screens[key] = newScreen(w)
                    found = found + 1
                    log(string.format("skill tree screen found: %s (search %.0f ms)", fname(w), ms))
                end
            end
        end
    end
    if found == 0 then step(string.format("no new skill tree screen (search %.0f ms)", ms)) end
    return found
end

-- The shrine: ChapelSystem.ActiveShrineWidget is set while a shrine menu is open (a plain
-- property read, cheap enough to check every tick).
local CHAPEL, nextChapelFind = nil, 0
local function shrineOpen(now)
    if not live(CHAPEL) then
        if now < nextChapelFind then return false end
        nextChapelFind = now + 10
        local ok, all = pcall(FindAllOf, "ChapelSystem")
        if ok and type(all) == "table" then
            for _, c in ipairs(all) do
                if live(c) and not fname(c):find("^Default__") then CHAPEL = c end
            end
        end
        if live(CHAPEL) then step("shrine watcher ready") else return false end
    end
    local w = get(CHAPEL, "ActiveShrineWidget")
    return live(w)
end

local nextSearch, shrineSearch, wasShrine = 0, false, false

-- Hub / shrine opening, seen through a NATIVE function (no Blueprint hook): CommonUI calls
-- ActivateWidget whenever a menu page opens (BetterSorting relies on the same call).
-- NotifyOnNewObject would be nicer, but it never fires for widgets in this game.
-- The callback only reads a class name and sets flags; all real work stays in the loop.
local HOOK_ON, hookSeen, searchBurst, menuOpened = false, false, 0, false
local pendingPage, pageTries = nil, 0
-- true when one of the screens we already labelled is on screen (a cheap check, no search)
local function knownScreenShowing()
    for _, S in pairs(screens) do
        local ok, vis = pcall(function() return S.w:IsVisible() end)
        if ok and vis then return true end
    end
    return false
end
local function onActivated(ctx)
    hookSeen = true
    menuOpened = true          -- the loop then checks whether a shrine menu is open
    local okW, w = pcall(function() return ctx:get() end)
    if not okW or w == nil then return end
    local n = clsname(w)
    step("menu page opened: " .. n)   -- once per class
    -- The Character menu and the shrine's perk screen both open a WBP_Hub_CharacterDevelopment_C
    -- page, each with its own skill tree screen. Every time one opens, the loop reads the tree
    -- straight from the page (no object search), so each opening gets its labels.
    if n == "WBP_Hub_CharacterDevelopment_C" then
        pendingPage = w
        pageTries = 4
        nextSearch = os.clock() + 0.2
    end
end

-- Reads the skill tree screen held by a Character page (its TreesQueue's active widget).
local function treeFromPage(page)
    if not live(page) then return nil end
    local q = get(page, "TreesQueue")
    if not live(q) then return nil end
    local ok, tw = pcall(function() return q:GetActiveWidget() end)
    if ok and live(tw) and clsname(tw) == "WBP_Hub_CharacterDevelopment_Trees_C" then return tw end
    return nil
end

local function workScreen(S, now)
    local visible = false
    pcall(function() visible = S.w:IsVisible() end)
    S.visible = visible
    if not visible then return false end
    if S.creating and on("Enabled") then
        -- labels are made over several ticks (every ~10 frames), within a time budget per
        -- tick, instead of all at once; they stay invisible until all are ready
        local made, missing = labelSome(S)
        if made > 0 then return true end
        if missing == 0 then
            S.creating = false
            local n = 0; for _ in pairs(S.labels) do n = n + 1 end
            refreshAll(S)                -- state, colour and final position, still invisible
            S.settle = 1
            -- the screen is now found right as it opens, before the game has laid it out, so
            -- wrapped names report one line at first: keep re-placing for a short while
            S.placeUntil = now + 2.0
            log(string.format("all labels made on %s (%d), revealing", S.name, n))
            logBuildTimes()
        end
    end
    -- follow each label's real height until layout has settled (placeLabel skips unchanged ones)
    if not S.creating and S.placeUntil and now < S.placeUntil then
        for _, L in pairs(S.labels) do if live(L.tb) then placeLabel(L) end end
    end
    -- reveal: all names on this screen fade in together over a few ticks
    if not S.creating and S.revealF < 1 then
        S.revealF = math.min(1, S.revealF + 0.25)
        for _, L in pairs(S.labels) do if live(L.tb) then applyAlpha(L) end end
        return true
    end
    -- a rebuilt button (screen rebuilt by the game) loses its label: make it again
    if not S.creating and now >= S.nextRebuild then
        S.nextRebuild = now + 15
        for _, L in pairs(S.labels) do if not live(L.tb) then S.creating = true; break end end
    end
    return false
end

local function loopBody()
    tick = tick + 1
    local now = os.clock()

    -- forget screens the game destroyed
    for k, S in pairs(screens) do if not live(S.w) then screens[k] = nil end end

    -- look for screens. A search is a full object scan (45-70 ms in this game), so:
    --   * with the activation hook (normal case): only a short burst right after the hub or a
    --     shrine menu opens, never during play
    --   * without it (fallback): until the first one exists, and right after a shrine opens
    if HOOK_ON then
        -- A Character page opened (Character menu or shrine perk screen): read its skill tree
        -- directly, a few tries 0.2 s apart. Only if that fails and no labelled tree is on
        -- screen does it fall back to one short search burst.
        menuOpened = false
        if pendingPage and now >= nextSearch then
            local tw = treeFromPage(pendingPage)
            if tw then
                local okA, addr = pcall(function() return tw:GetAddress() end)
                local key = okA and tostring(addr) or nil
                if key and not screens[key] then
                    screens[key] = newScreen(tw)
                    log("skill tree screen read from its page: " .. fname(tw))
                end
                pendingPage = nil
            else
                pageTries = pageTries - 1
                nextSearch = now + 0.2
                if pageTries <= 0 then
                    pendingPage = nil
                    if knownScreenShowing() then
                        step("page had no readable skill tree, but a labelled one is showing")
                    else
                        log("page had no readable skill tree, falling back to a search")
                        searchBurst = 2
                    end
                end
            end
        end
        if pendingPage then
            -- waiting on the direct read
        elseif searchBurst > 0 then
            if now >= nextSearch then
                searchBurst = searchBurst - 1
                nextSearch = now + 1.0
                if findScreens() > 0 then searchBurst = 0 end
            end
        elseif not hookSeen and next(screens) == nil and now >= nextSearch then
            -- safety net until the hook has fired once (any menu opening proves it works)
            nextSearch = now + 20
            findScreens()
        end
    else
        local shrine = shrineOpen(now)
        if shrine and not wasShrine then shrineSearch = true; nextSearch = now + 0.5 end
        if not shrine then shrineSearch = false end
        wasShrine = shrine
        if next(screens) == nil or shrineSearch then
            if now >= nextSearch then
                nextSearch = now + (shrineSearch and 1.5 or 3)
                if findScreens() > 0 then shrineSearch = false end
            end
        end
    end

    local busy, anyVisible = false, false
    for _, S in pairs(screens) do
        if workScreen(S, now) then busy = true end
        if S.visible then anyVisible = true end
    end
    if busy or now < nextRefresh then return end
    -- nothing on screen: no need to check for bought perks until a skill tree is showing
    if not anyVisible then return end
    nextRefresh = now + 1.5

    -- labels change only when perks are bought/reset or a hidden perk is discovered
    local settling = false
    for _, S in pairs(screens) do if S.settle > 0 then S.settle = S.settle - 1; settling = true end end
    local sig = stateSig()
    if settling or sig ~= lastSig then
        lastSig = sig
        refreshAll()
    end
end

local LOOP_ON = false
if type(LoopInGameThreadAfterFrames) == "function" then
    LOOP_ON = pcall(LoopInGameThreadAfterFrames, 10, function()
        local ok, err = pcall(loopBody)
        if not ok then step("loop error: " .. tostring(err)) end
    end)
end
log(LOOP_ON and "ready (game-thread loop)" or "LoopInGameThreadAfterFrames unavailable; mod inactive")
if LOOP_ON and type(RegisterHook) == "function" then
    local okH, err = pcall(RegisterHook, "/Script/CommonUI.CommonActivatableWidget:ActivateWidget",
        function() end,
        function(ctx) pcall(onActivated, ctx) end)
    HOOK_ON = okH
    log(okH and "menu opening hook on (no searching during play)"
             or ("menu opening hook unavailable, searching on a timer: " .. tostring(err)))
end

---------------------------------------------------------------- Mod Settings Menu (live apply)
local function onSettingsApplied()
    loadOpts()
    log("settings applied from Mod Settings Menu")
    -- applied by the loop on the game thread at its next refresh
    nextRefresh = 0
    settingsRev = settingsRev + 1      -- forces one full refresh
    for _, S in pairs(screens) do S.creating = true end
    eachLabel(function(L) L.lastH = nil end)
end
do
    local okA, API = pcall(require, "dmm_api")
    if okA and type(API) == "table" and type(API.subscribe) == "function" then
        local okS, err = pcall(API.subscribe, MOD_ID, onSettingsApplied)
        if okS then log("Mod Settings Menu linked") else log("Mod Settings Menu link failed: " .. tostring(err)) end
    end
end
