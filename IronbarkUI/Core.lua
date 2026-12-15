-------------------------------------------------------------------------------
--  Ironbark UI - Core
--  Namespace, saved settings, combat-safe queue, slash commands.
-------------------------------------------------------------------------------
local ADDON, ns = ...
_G.IronbarkUI = ns

ns.LAYOUT_NAME = "Ironbark UI"

-- Defaults for per-account settings. Layout data lives in Presets.lua.
-- Defaults. Only a handful are switches in the options panel; the rest are
-- simply how Ironbark behaves (kept as settings so code reads clearly).
ns.defaults = {
    -- options panel
    manageUIScale     = true,     -- Ironbark sets the game's UI scale
    uiScale           = 0.64,     -- that scale (slider; capped by ns.MaxUIScale)
    classColors       = true,     -- class-colored health on player/target/focus/party
    compactText       = true,     -- "961 | 100%" health/power text
    alwaysText        = true,     -- health/power numbers always shown (off: mouseover + combat)
    tooltipCursor     = true,     -- tooltips follow the mouse
    tooltipCombatHide = true,     -- combat: no friendly-unit / action button tooltips (Alt shows one)
    castBarAlways     = true,     -- empty cast bar frame stays on screen between casts
    meleeSwing        = true,     -- melee classes: the game's swing timers, on top of the cast bar
    buffReminders     = true,     -- missing-buff icons on you, party and raid frames
    buffCombat        = true,     -- ...kept up (and clickable) in combat
    hotIcons          = true,     -- your HoTs under the left side of party frames
    shockCooldown     = true,     -- shaman: shared shock cooldown beside your HoT row
    partyBlocks       = false,    -- raid-style party frames in the native look (PartyBlocks.lua)
    partyBlockScale   = 1,        -- their size next to your own frame's bars (0.9 - 1.1)
    partyShape        = "blocks", -- party frames as "blocks", or circles: "rings" / "split" (PartyRings.lua)
    selfCircle        = false,    -- your own frame as a circle (UnitCircles.lua)
    targetCircle      = false,    -- the target frame as a circle
    raidBlocks        = true,     -- raid frames in the same look
    dispelOutline     = true,     -- party / raid outline in the color of a debuff you can remove
    totFrame          = true,     -- Ironbark's target of target, right of the target frame
    focusFrame        = true,     -- Ironbark's focus frame, above the target frame
    petFrame          = true,     -- Ironbark's pet frame, left of your own frame
    tooltipStyle      = true,     -- bronze tooltip edge, class-colored names and health bar
    combinedBags      = true,     -- one bag window
    bagItemLevels     = true,     -- item level on weapons and armor in the bag window
    bankWindow        = true,     -- Ironbark's bank window (needs combinedBags)
    autoRepair        = false,    -- repair everything when a merchant who can opens (Merchant.lua)
    autoSellJunk      = false,    -- sell grey / marked-junk items when a merchant opens
    fastLoot          = false,    -- auto loot takes every slot at once (Loot.lua)
    chatPolish        = true,     -- master switch for every chat* below
    chatAutoHide      = true,     -- chat fades away 30s after the last activity that matters
    questTracker      = true,     -- Ironbark's own quest tracker
    questPlates       = true,     -- sword / bag icon on the nameplates of quest targets
    gatherPopups      = true,     -- "Light Leather +2 (14)" mid-screen when you gather
    lootPopups        = true,     -- the same for everything else you loot
    weaponPopups      = true,     -- weapon / Defense skill-ups float up beside the target frame
    craftPopups       = true,     -- what you craft, and crafting / cooking / first aid skill-ups
    minimapCollect    = true,     -- addon minimap buttons in one slide-out button
    meters            = true,     -- small damage + healing meters (instances / combat only)
    meterSession      = "overall", -- meters: "overall" (since reset) or "current" (this fight)

    -- fixed behavior
    hideMacroNames    = true,     -- no macro name text on action buttons
    gryphonFit        = true,     -- gryphons reach from the bottom bar to the top of Action Bar 1
    gryphonScale      = 1.3,      -- gryphon size if fitting isn't possible
    natureColors      = true,     -- cast bar colored by spell type, moonlight mana spark
    manaRegenSweep    = true,     -- 5-second-rule spark on the player mana bar
    buffGlow          = true,     -- pulsing glow on missing-buff icons
    nameplateTweaks   = true,     -- class colors, stacking, fade on Blizzard plates
    classTheme        = true,     -- class crest as the bag window portrait
    bagView           = "bags",   -- "bags" = real slot order, "sections" = grouped
    bagBarOpen        = false,    -- bag bar next to the micro menu starts collapsed
    bagStack          = true,     -- Sections view: stacks of the same item shown as one
    bagKeys           = false,    -- keyring section (the key button in the bag window)
    bankView          = "bags",   -- the bank window's view, like bagView
    bagColumns        = 10,       -- slots per row, bag and bank windows (the cog)
    bagSlotSize       = 37,       -- slot size in pixels (the cog: 32 / 37 / 42)
    chatShortTags     = true,     -- [T] [G] [P] instead of long channel names
    chatHideButtons   = true,     -- side buttons on mouseover only
    chatClearBg       = true,     -- background on mouseover only
    chatClassColors   = true,     -- class-colored names everywhere
    chatTimestamps    = true,     -- grey HH:MM
    chatShiftScroll   = true,     -- Shift+wheel to top/bottom
    chatUrls          = true,     -- clickable / copyable links
    chatCopy          = true,     -- corner button: copy a chat window's text
    chatStickyWhisper = true,     -- Enter keeps whispering the same person
    chatHistory       = true,     -- Up/Down recall typed lines, kept across reloads
    chatSpamFilter    = true,     -- hide repeats of the same message within 2 min
    chatOnlyMine      = true,     -- loot/crafting/opening: only you and your group
    questLevels       = true,     -- [level] before quest names
    questCollapse     = true,     -- completed quests as one "(Turn in)" line
    questSortLevel    = true,     -- quests sorted by level within a zone
    questFade         = true,     -- fade to 25% in combat, mouseover restores
    questDungeon      = true,     -- in an instance, only that instance's quests
    questItems        = true,     -- a use button beside quests whose item you use
    immersive         = false,    -- immersive mode is on (Immersive.lua; /ibui immersive)
    immersiveCamera   = true,     -- ...moves the camera in over your shoulder
    immersiveHud      = true,     -- ...one button row with health / mana above it, small target frame; the rest only when needed
    immersivePlate    = true,     -- ...the target at the top as its own nameplate (off: a party-style block)
    immersiveMark     = true,     -- ...two gold arrows over your target in the world
    immersiveSwing    = true,     -- ...swing timers above the health / mana bars
    welcomed          = false,    -- welcome popup answered
}

-- saved records needed to undo; /ibui reset keeps these
local BACKUP_KEYS = { "revert", "keybindBackup", "arrangeBackup", "clickLegendBackup", "chatBackup" }

-- Settings are per character (IronbarkUICharDB). What stays with the account
-- (IronbarkUIDB): records of game settings Ironbark changed, since those
-- settings are the account's too, so any character can put them back.
local SHARED = { revert = true, immersiveSaved = true, immersivePlates = true, swingTimerSet = true }
-- records that only ever belong to the character whose bars they are
local OWN_BARS = { "arrangeBackup", "padArrangeBackup", "clickLegendBackup", "arrangeClass", "arrangeKnown" }

local function DeepCopy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = DeepCopy(x) end
    return t
end

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if dst[k] == nil then dst[k] = v end
    end
end

function ns.Print(msg, ...)
    print("|cff8fbc5aIronbark UI|r: " .. string.format(msg, ...))
end

-------------------------------------------------------------------------------
--  ns.Try(label, fn, ...): run one step; an error is printed, kept in the
--  saved settings (errorLog, readable from SavedVariables after a /reload) and
--  noted in ns.failed, and the caller carries on. Returns true + fn's results,
--  or false.
-------------------------------------------------------------------------------
local printed = {}

local function OnError(err)
    return tostring(err) .. "\n" .. (debugstack and debugstack(2, 6, 0) or "")
end

local function TryDone(label, ok, ...)
    if ok then return true, ... end
    local text = tostring((...))
    local first = text:match("^[^\n]*") or text
    ns.failed = ns.failed or {}
    ns.failed[#ns.failed + 1] = label
    local log = ns.db and ns.db.errorLog
    if log then
        log[#log + 1] = ("%s | %s | %s"):format(date("%m/%d %H:%M:%S"), label, text)
        while #log > 30 do table.remove(log, 1) end
    end
    if not printed[first] then -- the same error on every button: say it once
        printed[first] = true
        print("|cff8fbc5aIronbark UI|r: |cffff5555error|r in " .. label .. ": " .. first)
    end
    return false
end

function ns.Try(label, fn, ...)
    return TryDone(label, xpcall(fn, OnError, ...))
end

-- Reload; if the game refuses (a reload asked for from a timer rather than a
-- click can be blocked), ask with a button instead: the click is allowed.
function ns.Reload(why)
    C_Timer.After(0.5, function() -- never runs when the reload went through
        StaticPopup_Show("IRONBARKUI_RELOAD", why or "Ironbark is applied.")
    end)
    ReloadUI()
end

-- "Interface action failed because of an AddOn": note which call the game
-- refused (it is not a Lua error, so nothing else reports it).
local blocked = CreateFrame("Frame")
blocked:RegisterEvent("ADDON_ACTION_FORBIDDEN")
blocked:RegisterEvent("ADDON_ACTION_BLOCKED")
blocked:SetScript("OnEvent", function(_, event, addon, func)
    if addon ~= ADDON then return end
    local log = ns.db and ns.db.errorLog
    if log then
        log[#log + 1] = ("%s | %s | %s | %s"):format(date("%m/%d %H:%M:%S"), event, tostring(func),
            -- top and bottom: the bottom names what started it
            debugstack and debugstack(2, 10, 14) or "")
        while #log > 30 do table.remove(log, 1) end
    end
    print("|cff8fbc5aIronbark UI|r: the game refused |cffff5555" .. tostring(func) .. "|r (noted for support).")
end)

-------------------------------------------------------------------------------
--  Lua errors in Ironbark's own code outside ns.Try (event handlers, hooks,
--  timers) go to the game's error handler, which shows nothing while
--  "Display Lua errors" is off. Keep them in errorLog as well, then hand every
--  error on, unchanged, to the handler that was there before.
-------------------------------------------------------------------------------
local MINE = "AddOns/IronbarkUI/"
local errorCount = {}
local function NoteLuaError(msg)
    local text = tostring(msg)
    local stack = debugstack and debugstack(4, 12, 0) or ""
    if not (text:find(MINE, 1, true) or stack:find(MINE, 1, true)) then return end
    local first = text:match("^[^\n]*") or text
    errorCount[first] = (errorCount[first] or 0) + 1
    if errorCount[first] > 3 then return end -- one that repeats: the first few are enough
    local log = ns.db and ns.db.errorLog
    if log then
        log[#log + 1] = ("%s | lua error | %s\n%s"):format(date("%m/%d %H:%M:%S"), text, stack)
        while #log > 30 do table.remove(log, 1) end
    end
    if errorCount[first] == 1 and GetCVar("scriptErrors") ~= "1" then
        print("|cff8fbc5aIronbark UI|r: |cffff5555error|r " .. first .. " (noted for support)")
    end
end

if seterrorhandler and geterrorhandler then
    local previous = geterrorhandler()
    pcall(seterrorhandler, function(msg, ...)
        pcall(NoteLuaError, msg)
        if previous then return previous(msg, ...) end
    end)
end

-------------------------------------------------------------------------------
--  Combat queue: protected work (Edit Mode writes, frame anchors) waits for
--  PLAYER_REGEN_ENABLED. Keyed so repeated requests collapse into one.
-------------------------------------------------------------------------------
-------------------------------------------------------------------------------
--  Click casting on our own unit buttons (circles, target of target, focus,
--  pet): offered through ClickCastFrames, the table click-cast addons
--  (Clique, Better Click Bindings / ClickLegend) read; nil takes one back.
--  Blizzard's own click bindings already work on them (SecureUnitButton).
-------------------------------------------------------------------------------
function ns.OfferClickCast(frame, on)
    ClickCastFrames = ClickCastFrames or {}
    ClickCastFrames[frame] = on and true or nil
end

local queued, queueOrder = {}, {}
function ns.RunOutOfCombat(key, fn)
    if not InCombatLockdown() then
        fn()
        return
    end
    if not queued[key] then queueOrder[#queueOrder + 1] = key end
    queued[key] = fn
end

-------------------------------------------------------------------------------
--  Module hooks: other files register init callbacks run at PLAYER_LOGIN.
-------------------------------------------------------------------------------
local initCallbacks = {}
function ns.OnLogin(fn) initCallbacks[#initCallbacks + 1] = fn end

-- Better Native Frames (the stand-alone version of the party / raid look and
-- the small frames) is loaded: Ironbark leaves those frames to it
function ns.NativeFramesLoaded()
    return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("BetterNativeFrames") or false
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        IronbarkUIDB = IronbarkUIDB or {}
        local acct = IronbarkUIDB
        -- this character's first login with per-character settings: it
        -- starts from the settings so far (the account's, as they were)
        if type(IronbarkUICharDB) ~= "table" then
            IronbarkUICharDB = DeepCopy(acct)
            -- but not the records of another character's bars: undoing them
            -- here would put that character's spells on these bars
            for _, k in ipairs(OWN_BARS) do IronbarkUICharDB[k] = nil end
        end
        local char = IronbarkUICharDB
        for k in pairs(SHARED) do char[k] = nil end
        -- settings for features that were removed
        for _, k in ipairs({ "woodFrames", "moonBackplate", "fadeStacks", "castTexture", "chatAltMenu",
            "lStacks", "barGap", "textAlways", "mirrorTarget", "partyAlwaysShow", "partyCentered",
            "partyStyle", "preset", "debug", "barDump", "padDump", "spellDump", "immersiveArcX", "immersiveArcY",
            "immersiveTarget",
            "manaRegenFlow", "manaShow", "manaLabels", "manaPos", "manaPeak", "manaSet" }) do
            char[k] = nil
            acct[k] = nil
        end
        -- tooltips-follow-mouse became the default (0.2.1)
        if not char.tooltipCursorV2 then
            char.tooltipCursorV2 = true
            char.tooltipCursor = true
        end
        CopyDefaults(ns.defaults, char)
        -- (the shared records read and write through to the account's table)
        setmetatable(char, {
            __index = function(_, k) if SHARED[k] then return acct[k] end end,
            __newindex = function(t, k, v) if SHARED[k] then acct[k] = v else rawset(t, k, v) end end,
        })
        ns.db = char
        if type(ns.db.errorLog) ~= "table" then ns.db.errorLog = {} end
    elseif event == "PLAYER_LOGIN" then
        for _, fn in ipairs(initCallbacks) do
            local ok, err = pcall(fn)
            if not ok then
                ns.loginErrors = ns.loginErrors or {} -- shown by /ibui debug
                ns.loginErrors[#ns.loginErrors + 1] = tostring(err)
                geterrorhandler()(err)
            end
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        local order = queueOrder
        queueOrder = {}
        for _, key in ipairs(order) do
            local fn = queued[key]
            queued[key] = nil
            if fn then fn() end
        end
    end
end)

-------------------------------------------------------------------------------
--  Slash: /ibui            options
--         /ibui apply      save + apply everything
--         /ibui revert     put everything back
--  (individual steps: chatsetup, keybinds [undo], arrange [undo]; support:
--   bars, debug, buffs test, meters [test], reset)
-------------------------------------------------------------------------------
local HELP = {
    { "/ibui", "options" },
    { "/ibui apply", "save your settings, then apply Ironbark (reloads)" },
    { "/ibui revert", "put back everything Ironbark changed" },
    { "/ibui layout", "re-apply just the Edit Mode layout (reloads)" },
    { "/ibui arrange [undo]", "your class's bar layout" },
    { "/ibui keybinds [undo]", "1-5 Q E R F Z X Tab, Shift and Ctrl rows" },
    { "/ibui controller [undo]", "your class's controller (gamepad HUD) layout" },
    { "/ibui immersive", "over-the-shoulder camera and one small strip of interface; again to leave" },
    { "/ibui chatsetup [undo]", "chat tabs: General, Combat Log, Social, World, Loot" },
    { "/ibui copy", "list the current chat tab's recent messages; pick some, Ctrl+C" },
    { "/ibui meters", "show / hide the meters now" },
    { "/ibui buffs test", "preview every buff reminder icon" },
    { "/ibui demo", "show the party, raid and target-of-target looks without a group" },
    { "/ibui party on|off", "raid-style party frames on / off (reloads)" },
    { "/ibui party blocks|rings|split", "party frames as blocks, or circles (reloads)" },
    { "/ibui probe", "support: 40s of notes on heals and auras, saved on /reload" },
    { "/ibui debug", "save diagnostics (then /reload)" },
    { "/ibui trace", "turn the game's taint log on or off (for blocked-action reports)" },
    { "/ibui bars", "save what's on every action slot (then /reload)" },
    { "/ibui plate", "immersive mode: say how the target at the top is being drawn" },
    { "/ibui spells", "save your spellbook: known spells and the ones to come (then /reload)" },
    { "/ibui pad", "save how the game's controller mode is set up (then /reload)" },
    { "/ibui reset", "Ironbark's options back to defaults (keeps your saved copies)" },
    { "/ibui help", "this list" },
}

function ns.PrintHelp()
    ns.Print("commands:")
    for _, h in ipairs(HELP) do
        print(("  |cffffd200%s|r  %s"):format(h[1], h[2]))
    end
end

SLASH_IRONBARKUI1 = "/ibui"
SLASH_IRONBARKUI2 = "/ironbark"
SlashCmdList.IRONBARKUI = function(msg)
    local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd == "help" or cmd == "?" then
        ns.PrintHelp()
    elseif cmd == "apply" then
        StaticPopup_Show("IRONBARKUI_APPLYALL")
    elseif cmd == "chatsetup" then
        if arg == "undo" then
            if InCombatLockdown() then
                ns.Print("Not in combat, please.")
            elseif ns.RestoreChat and ns.RestoreChat() then
                StaticPopup_Show("IRONBARKUI_RELOAD", "Your chat tabs were put back.")
            else
                ns.Print("No saved chat tabs to restore.")
            end
        else
            StaticPopup_Show("IRONBARKUI_CHATSETUP")
        end
    elseif cmd == "immersive" or cmd == "relax" then
        ns.ToggleImmersive()
    elseif cmd == "copy" then
        if ns.CopyChat then ns.CopyChat() end
    elseif cmd == "party" then
        if arg == "on" or arg == "off" then
            if ns.SetPartyBlocks then ns.SetPartyBlocks(arg == "on") end
        elseif arg == "blocks" or arg == "rings" or arg == "split" then
            ns.db.partyShape = arg
            if ns.SetPartyBlocks then ns.SetPartyBlocks(true) end
        elseif ns.ToggleDemo then
            ns.ToggleDemo()
        end
    elseif cmd == "demo" then
        if ns.ToggleDemo then ns.ToggleDemo() end
    elseif cmd == "buffs" and arg == "test" then
        if ns.ToggleBuffTest then ns.ToggleBuffTest() end
    elseif cmd == "probe" then
        if ns.Probe then ns.Probe() end
    elseif cmd == "meters" then
        if ns.ToggleMeterTest then ns.ToggleMeterTest() else ns.Print("Meters aren't available on this client.") end
    elseif cmd == "arrange" then
        if arg == "undo" then ns.UndoArrange() else StaticPopup_Show("IRONBARKUI_ARRANGE") end
    elseif cmd == "controller" then
        if arg == "undo" then ns.UndoArrangePad() else StaticPopup_Show("IRONBARKUI_PADARRANGE") end
    elseif cmd == "plate" then
        if ns.PlateStatus then ns.PlateStatus() end
    elseif cmd == "spells" then
        local ok, err = pcall(ns.DumpSpells)
        if not ok then ns.Print("Couldn't save the spellbook: %s", tostring(err)) end
    elseif cmd == "bars" then
        ns.DumpBars()
    elseif cmd == "keybinds" then
        if arg == "undo" then ns.UndoKeybinds() else StaticPopup_Show("IRONBARKUI_KEYBINDS") end
    elseif cmd == "trace" then
        -- the game writes Logs/taint.log: which addon code made Blizzard's untrusted
        local on = GetCVar("taintLog") ~= "1"
        SetCVar("taintLog", on and "1" or "0")
        ns.Print(on and "Taint log on: it fills Logs/taint.log as you play (written out on /reload or logout). /ibui trace again to turn it off."
            or "Taint log off.")
    elseif cmd == "pad" then
        -- an error here would leave the command stuck in the chat box
        local ok, err = pcall(ns.DumpPad)
        if not ok then ns.Print("Couldn't save the controller setup: %s", tostring(err)) end
    elseif cmd == "debug" then
        ns.Debug()
    elseif cmd == "layout" then
        ns.ApplyPreset("ironbark") -- just the Edit Mode layout + its game settings; reloads
    elseif cmd == "revert" then
        StaticPopup_Show("IRONBARKUI_REVERTALL")
    elseif cmd == "reset" then
        -- settings back to defaults; keep every saved copy so revert still works
        if ns.SetImmersive then ns.SetImmersive(false, true) end -- camera back first
        local keep = { welcomed = true, layoutVersion = ns.db.layoutVersion }
        for _, k in ipairs(BACKUP_KEYS) do
            if not SHARED[k] then keep[k] = ns.db[k] end -- (the shared ones stay with the account)
        end
        IronbarkUICharDB = keep
        ReloadUI()
    else
        ns.OpenOptions()
    end
end
