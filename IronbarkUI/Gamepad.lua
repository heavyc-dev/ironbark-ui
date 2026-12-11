-------------------------------------------------------------------------------
--  Ironbark UI - controller (gamepad) support
--
--  WoW Forever has its own gamepad HUD (Options > Gameplay > Gamepad): four
--  action bars of 7 buttons on the D-pad and face buttons, switched by holding
--  LT, RT or both, in three sets (LB + RB + D-pad left/right).
--
--  /ibui pad (support): records how this client's gamepad mode is set up -
--  its settings, the controller buttons bound to commands, the gamepad frames
--  it has, and the action buttons on screen with the slots they use - into
--  IronbarkUIDB.padDump, readable from SavedVariables after a /reload.
-------------------------------------------------------------------------------
local _, ns = ...

local MAX_LINES = 400

-------------------------------------------------------------------------------
--  Which action slot sits under each physical button of the gamepad HUD.
--  The HUD shows four bars at once, one per trigger state:
--    none = Top bar (D-pad only: the face buttons are Interact / Jump / Back /
--    Inspect), lt = Left bar, rt = Right bar, both = Bottom bar.
--  Roles: UP RIGHT DOWN LEFT (D-pad), A B X Y (face, Xbox names).
--  Worked out from the button's own binding when the game gives one, else from
--  where the buttons sit (two diamonds: D-pad left, face right), else from
--  their order (D-pad first: Up Right Down Left, then Y B A X).
-------------------------------------------------------------------------------
local HUD = "GamepadMainActionBarFramePageUnit"
local PAD_BARS = {
    none = "TopCenteredAnchorTopBar", lt = "LeftCenteredAnchorLeftBar",
    rt = "RightCenteredAnchorRightBar", both = "BottomCenteredAnchorBottomBar",
}
local KEY_ROLE = {
    PADDUP = "UP", PADDRIGHT = "RIGHT", PADDDOWN = "DOWN", PADDLEFT = "LEFT",
    PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y",
}
local ORDER_DPAD, ORDER_FACE = { "UP", "RIGHT", "DOWN", "LEFT" }, { "Y", "B", "A", "X" }

-- the role in a diamond of four buttons: top, right, bottom, left
local function Diamond(group, names)
    if #group ~= 4 then return false end
    local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
    for _, b in ipairs(group) do
        minX, maxX = math.min(minX, b.x), math.max(maxX, b.x)
        minY, maxY = math.min(minY, b.y), math.max(maxY, b.y)
    end
    if maxY - minY < 4 or maxX - minX < 4 then return false end -- a row, not a diamond
    local byY = { unpack(group) }
    table.sort(byY, function(a, b) return a.y > b.y end)
    local top, bottom = byY[1], byY[4]
    local mid1, mid2 = byY[2], byY[3]
    local left, right = mid1, mid2
    if mid1.x > mid2.x then left, right = mid2, mid1 end
    top.role, right.role, bottom.role, left.role = names[1], names[2], names[3], names[4]
    return true
end

local function Roles(btns, dpadOnly)
    local how = "binding"
    for _, b in ipairs(btns) do
        local ok, key = pcall(GetBindingKey, "ACTIONBUTTON" .. b.slot)
        if ok and type(key) == "string" then
            local base = key:match("(PAD%w+)$")
            b.role = base and KEY_ROLE[base]
        end
        if not b.role then how = nil end
    end
    if not how then
        -- by position: two diamonds (or one, D-pad only)
        local placed = #btns > 0
        for _, b in ipairs(btns) do
            if type(b.x) ~= "number" or type(b.y) ~= "number" then placed = false end
        end
        if placed then
            local byX = { unpack(btns) }
            table.sort(byX, function(a, b) return a.x < b.x end)
            if dpadOnly then
                placed = Diamond(byX, ORDER_DPAD)
            else
                placed = Diamond({ byX[1], byX[2], byX[3], byX[4] }, ORDER_DPAD)
                    and Diamond({ byX[5], byX[6], byX[7], byX[8] }, { "Y", "B", "A", "X" })
            end
        end
        how = placed and "position" or "order"
        if not placed then
            for _, b in ipairs(btns) do
                b.role = b.i <= 4 and ORDER_DPAD[b.i] or ORDER_FACE[b.i - 4]
            end
        end
    end
    local map = {}
    for _, b in ipairs(btns) do
        if b.role then map[b.role] = b.slot end
    end
    return map, how
end

-- { none = { UP = slot, ... }, lt = {...}, rt = {...}, both = {...} }, how it
-- was worked out; nil when the gamepad HUD isn't there
function ns.PadSlots()
    if not GamepadMainActionBarFrame then return nil end
    local out, hows = {}, {}
    for mod, bar in pairs(PAD_BARS) do
        local btns = {}
        for i = 1, 8 do
            local b = _G[HUD .. bar .. "ActionButton" .. i]
            if b then
                local ok, slot, x, y = pcall(function()
                    local cx, cy = b:GetCenter()
                    return b.action, cx, cy
                end)
                if ok and type(slot) == "number" and slot > 0 then
                    btns[#btns + 1] = { i = i, slot = slot, x = x, y = y }
                end
            end
        end
        if #btns > 0 then
            local how
            out[mod], how = Roles(btns, mod == "none")
            hows[#hows + 1] = mod .. ":" .. how
        end
    end
    if not next(out) then return nil end
    table.sort(hows)
    return out, table.concat(hows, " ")
end

-- Attributes a gamepad bar might switch its buttons with.
local ACTION_ATTRS = {
    "action", "actionpage", "type", "ctrl-action", "shift-action", "alt-action",
    "ctrl-shift-action", "*action*", "action-1", "action-2", "action-3", "action-4",
}

local function Name(f)
    local ok, name = pcall(f.GetDebugName, f)
    if ok and name and name ~= "" then return name end
    ok, name = pcall(f.GetName, f)
    return ok and name or "?"
end

local function ActionText(slot)
    local kind, id = GetActionInfo(slot)
    if kind == "spell" then
        return ("spell %s"):format(tostring(C_Spell.GetSpellName(id)))
    elseif kind == "item" then
        return ("item %s"):format(tostring(C_Item.GetItemNameByID and C_Item.GetItemNameByID(id) or id))
    elseif kind == "macro" then
        return ("macro %s"):format(tostring(GetActionText(slot) or id))
    end
    return kind and tostring(kind) or "empty"
end

-------------------------------------------------------------------------------
--  Controller mode: while the gamepad HUD is on screen, ClickLegend's panel
--  (mouse-click casting, no use with a controller) is faded out and lets
--  clicks through; it comes back when the HUD goes. Only its display panel:
--  its click-casting frames are never touched.
-------------------------------------------------------------------------------
local function ControllerMode()
    local hud = GamepadMainActionBarFrame
    if not hud then return false end
    local ok, on = pcall(function() return hud:IsVisible() and true or false end)
    return ok and on
end
ns.ControllerMode = ControllerMode

local panelMouse -- whether ClickLegend's panel took clicks before we hid it

local function ApplyControllerMode()
    local panel = ClickLegendPanel
    if not panel then return end
    local hide = ControllerMode() and ns.db.padHideClickLegend ~= false
    if hide and panelMouse == nil then panelMouse = panel:IsMouseEnabled() end
    if not hide and panelMouse == nil then return end -- never hidden: leave it be
    panel:SetAlpha(hide and 0 or 1)
    if not (InCombatLockdown() and panel:IsProtected()) then
        panel:EnableMouse(not hide and panelMouse)
    end
    if not hide then panelMouse = nil end
end
ns.ApplyControllerMode = ApplyControllerMode

local hooked = false
local function HookControllerMode()
    if hooked then return end
    local hud = GamepadMainActionBarFrame
    if hud then
        hooked = true
        hud:HookScript("OnShow", function() C_Timer.After(0, ApplyControllerMode) end)
        hud:HookScript("OnHide", function() C_Timer.After(0, ApplyControllerMode) end)
    end
    if ClickLegendPanel and not ns.__clPanelHooked then
        ns.__clPanelHooked = true
        ClickLegendPanel:HookScript("OnShow", function() C_Timer.After(0, ApplyControllerMode) end)
    end
    ApplyControllerMode()
end

ns.OnLogin(function()
    HookControllerMode()
    C_Timer.After(2, HookControllerMode) -- ClickLegend and the HUD may be built a moment later
end)

function ns.DumpPad()
    local out, capped = {}, false
    local function add(fmt, ...)
        if #out >= MAX_LINES then capped = true return end
        out[#out + 1] = select("#", ...) > 0 and fmt:format(...) or fmt
    end

    -- 1. the gamepad API: on or off, the device, and what the API offers
    local GP = C_GamePad
    if GP then
        local enabled = GP.IsEnabled and GP.IsEnabled()
        local device = GP.GetActiveDeviceID and GP.GetActiveDeviceID()
        add("C_GamePad: enabled=%s activeDevice=%s", tostring(enabled), tostring(device))
        local names = {}
        for k in pairs(GP) do names[#names + 1] = k end
        table.sort(names)
        add("C_GamePad functions: %s", table.concat(names, " "))
    else
        add("C_GamePad: none")
    end
    add("bindingSet=%s actionPage=%s bonusOffset=%s",
        tostring(GetCurrentBindingSet and GetCurrentBindingSet()),
        tostring(GetActionBarPage and GetActionBarPage()),
        tostring(GetBonusBarOffset and GetBonusBarOffset()))

    -- 2. every setting with "pad" in its name (plus the known ones, in case the
    -- list of settings isn't available)
    do
        local seen, cvars = {}, {}
        local function Try(n)
            if seen[n] then return end
            seen[n] = true
            local ok, value = pcall(GetCVar, n)
            if ok and value ~= nil then cvars[#cvars + 1] = n .. "=" .. tostring(value) end
        end
        local all = (C_Console and C_Console.GetAllCommands and C_Console.GetAllCommands())
            or (ConsoleGetAllCommands and ConsoleGetAllCommands()) or {}
        for _, c in ipairs(all) do
            local n = c.command
            if n and n:lower():find("pad") and not n:lower():find("numpad") then Try(n) end
        end
        for _, n in ipairs({ "GamePadEnable", "GamePadEmulateShift", "GamePadEmulateCtrl", "GamePadEmulateAlt",
            "GamePadEmulateEsc", "GamePadCursorLeftClick", "GamePadCursorRightClick", "GamePadCameraYawSpeed",
            "GamePadCameraPitchSpeed", "GamePadFaceButtons", "GamePadOverlapMouse", "GamePadAnalogMovement",
            "GamePadSingleActiveID", "GamePadCursorAutoEnable", "GamePadTouchCursorEnable" }) do
            Try(n)
        end
        table.sort(cvars)
        add("cvars (%d of %d settings listed): %s", #cvars, #all, table.concat(cvars, " "))
    end

    -- 3. controller buttons bound to commands (PAD1, SHIFT-PADDUP...; not NUMPAD)
    local binds = {}
    for i = 1, (GetNumBindings and GetNumBindings() or 0) do
        local b = { GetBinding(i) }
        local command = b[1]
        for j = 3, #b do
            local key = b[j]
            if type(key) == "string" and (key:find("^PAD") or key:find("%-PAD")) then
                binds[#binds + 1] = key .. "=" .. tostring(command)
            end
        end
    end
    table.sort(binds)
    add("pad binds (%d): %s", #binds, table.concat(binds, " "))

    -- 4. globals that look like the gamepad HUD (frames and code tables)
    local frames, tables = {}, {}
    for name, value in pairs(_G) do
        if type(name) == "string" and type(value) == "table" then
            local low = name:lower()
            if (low:find("gamepad") or low:find("radial") or low:find("inputprompt"))
                and not name:find("Texture") and not name:find("Text%a*%d*$") then
                local okIdx, getType = pcall(function() return value.GetObjectType end)
                local isFrame = okIdx and type(getType) == "function"
                if isFrame then
                    local ok, text = pcall(function()
                        return ("%s(%s%s)"):format(name, value:GetObjectType(), value:IsShown() and ",shown" or "")
                    end)
                    frames[#frames + 1] = ok and text or (name .. "(?)")
                else
                    tables[#tables + 1] = name
                end
            end
        end
    end
    table.sort(frames)
    table.sort(tables)
    add("gamepad frames (%d): %s", #frames, table.concat(frames, " "))
    add("gamepad tables (%d): %s", #tables, table.concat(tables, " "))

    -- 5. every visible button that carries an action slot. Some frames answer
    -- with "secret" values that can't be tested; each frame is looked at in
    -- its own pcall so those are just skipped.
    local found = 0
    local function Inspect(f)
        if f.IsForbidden and f:IsForbidden() then return end
        if not (f.GetAttribute and f:IsVisible()) then return end
        do
            local slot = f.action
            local attrs = {}
            for _, a in ipairs(ACTION_ATTRS) do
                local ok, v = pcall(f.GetAttribute, f, a)
                if ok and v ~= nil then
                    attrs[#attrs + 1] = a .. "=" .. tostring(v)
                    if a == "action" and tonumber(v) then slot = tonumber(v) end
                end
            end
            if type(slot) == "number" then
                found = found + 1
                local parent = f:GetParent()
                add("button %s (parent %s) slot=%d %s | %s | %.0fx%.0f", Name(f),
                    parent and Name(parent) or "-", slot, ActionText(slot), table.concat(attrs, " "),
                    f:GetWidth() or 0, f:GetHeight() or 0)
            end
        end
    end
    local skipped = 0
    local f = EnumerateFrames()
    while f do
        if not pcall(Inspect, f) then skipped = skipped + 1 end
        f = EnumerateFrames(f)
    end
    add("frames skipped (secret values): %d", skipped)
    add("visible action buttons: %d%s", found, capped and " (list cut short)" or "")

    -- 6. the gamepad HUD itself: is it on screen, the helpers it is built
    -- from, and what each of its action buttons holds
    local function Try(fn)
        local ok, v = pcall(fn)
        return ok and tostring(v) or "?"
    end
    local hud = GamepadMainActionBarFrame
    if hud then
        add("GamepadMainActionBarFrame: shown=%s visible=%s alpha=%s parent=%s", Try(function() return hud:IsShown() end),
            Try(function() return hud:IsVisible() end), Try(function() return hud:GetAlpha() end),
            Try(function() return Name(hud:GetParent()) end))
    else
        add("GamepadMainActionBarFrame: none")
    end
    for _, n in ipairs({ "C_GamepadUI", "C_GamepadTargeting", "GamepadMode", "GamepadActionBarBindingUtil",
        "GamepadSharedUtility", "GamepadActionBarStyleUtil", "GamepadTargetingState", "EDIT_MODE_GAMEPAD_SYSTEM_MAP" }) do
        local t = _G[n]
        if type(t) == "table" then
            local fns, vals = {}, {}
            for k, val in pairs(t) do
                if type(val) == "function" then
                    fns[#fns + 1] = tostring(k)
                elseif type(val) ~= "table" then
                    vals[#vals + 1] = tostring(k) .. "=" .. tostring(val)
                else
                    vals[#vals + 1] = tostring(k) .. "={}"
                end
            end
            table.sort(fns)
            table.sort(vals)
            add("%s functions: %s", n, table.concat(fns, " "))
            if #vals > 0 then add("%s values: %s", n, table.concat(vals, " ")) end
        end
    end
    local padButtons = {}
    for name, value in pairs(_G) do
        if type(name) == "string" and type(value) == "table" and name:find("^Gamepad")
            and not name:find("EditFrame") and name:find("Button%d+$") then
            padButtons[#padButtons + 1] = name
        end
    end
    table.sort(padButtons)
    local FIELDS = { "action", "actionID", "actionSlot", "slot", "index", "buttonIndex", "bindingIndex",
        "page", "binding", "bindingAction", "commandName", "buttonType", "padButton", "inputButton" }
    for _, name in ipairs(padButtons) do
        local btn = _G[name]
        local ok, text = pcall(function()
            local slot = btn.action
            if slot == nil and btn.GetAttribute then slot = btn:GetAttribute("action") end
            local extra = {}
            for _, k in ipairs(FIELDS) do
                local val = btn[k]
                if val ~= nil and type(val) ~= "table" and type(val) ~= "function" then
                    extra[#extra + 1] = k .. "=" .. tostring(val)
                end
            end
            local what = tonumber(slot) and ActionText(tonumber(slot)) or ""
            return ("%s slot=%s %s | %s"):format(name, tostring(slot), what, table.concat(extra, " "))
        end)
        add("%s", ok and text or (name .. " (unreadable)"))
    end
    -- which slot sits under each physical button, as the controller layout sees it
    local okMap, map, how = pcall(ns.PadSlots)
    if okMap and map then
        for _, mod in ipairs({ "none", "lt", "rt", "both" }) do
            local parts = {}
            for role, slot in pairs(map[mod] or {}) do parts[#parts + 1] = role .. "=" .. slot end
            table.sort(parts)
            add("pad roles %s: %s", mod, table.concat(parts, " "))
        end
        add("pad roles worked out by: %s", tostring(how))
        for _, slot in ipairs({ 181, 185, 189, 193, 197 }) do
            local okKey, a, b = pcall(GetBindingKey, "ACTIONBUTTON" .. slot)
            add("binding key ACTIONBUTTON%d: %s %s", slot, okKey and tostring(a) or "?", okKey and tostring(b) or "")
        end
    else
        add("pad roles: %s", okMap and "no gamepad HUD" or tostring(map))
    end

    -- what one HUD action button can do (its methods)
    local sample = _G[padButtons[1] or ""]
    if type(sample) == "table" then
        local fns = {}
        for k, val in pairs(sample) do
            if type(val) == "function" then fns[#fns + 1] = tostring(k) end
        end
        table.sort(fns)
        add("%s methods: %s", padButtons[1], table.concat(fns, " "))
    end

    -- 7. where things sit on screen (left, bottom, width, height; UIParent
    -- is the reference), to place the UI around the HUD
    add("UIParent %s scale=%s", Try(function()
        return ("%.0fx%.0f"):format(UIParent:GetWidth(), UIParent:GetHeight())
    end), Try(function() return UIParent:GetEffectiveScale() end))
    local RECTS = {
        "GamepadMainActionBarFrame", HUD .. "TopCenteredAnchorTopBar", HUD .. "LeftCenteredAnchorLeftBar",
        HUD .. "RightCenteredAnchorRightBar", HUD .. "BottomCenteredAnchorBottomBar",
        HUD .. "ShortcutsActionBar", HUD .. "FriendlyTargetingActionBar", HUD .. "HostileTargetingActionBar",
        "GamepadBagBar", "GamepadPersistentInputLegend", "GamepadGroupTargetingFrame",
        "PlayerFrame", "TargetFrame", "FocusFrame", "PartyFrame", "CompactPartyFrame", "CompactRaidFrameContainer",
        "PlayerCastingBarFrame", "ChatFrame1", "MinimapCluster", "BuffFrame", "ObjectiveTrackerFrame",
        "MainStatusTrackingBarContainer", "ClickLegendPanel", "IronbarkBagFrame",
    }
    for _, n in ipairs(RECTS) do
        local f = _G[n]
        if f then
            add("rect %s: %s shown=%s scale=%s", n, Try(function()
                local l, b, w, h = f:GetRect()
                return ("%.0f %.0f %.0f %.0f"):format(l, b, w, h)
            end), Try(function() return f:IsVisible() end), Try(function() return f:GetEffectiveScale() end))
        end
    end
    -- what one HUD action button is drawn from: its textures (atlas / file,
    -- layer, size, masks) and child frames
    local anatomy = _G[HUD .. "RightCenteredAnchorRightBarActionButton5"]
    if anatomy then
        local okR, regions = pcall(function() return { anatomy:GetRegions() } end)
        for _, r in ipairs(okR and regions or {}) do
            add("region %s", Try(function()
                local key
                for k, v in pairs(anatomy) do
                    if v == r then key = k break end
                end
                local kind = r:GetObjectType()
                local art = kind == "Texture" and (r:GetAtlas() or tostring(r:GetTexture())) or (r.GetText and r:GetText()) or ""
                local masks = kind == "Texture" and r.GetNumMaskTextures and r:GetNumMaskTextures() or 0
                return ("%s key=%s %s layer=%s %.0fx%.0f masks=%s shown=%s"):format(kind, tostring(key), tostring(art),
                    tostring(r:GetDrawLayer()), r:GetWidth() or 0, r:GetHeight() or 0, tostring(masks), tostring(r:IsShown()))
            end))
        end
        local okC, kids = pcall(function() return { anatomy:GetChildren() } end)
        for _, c in ipairs(okC and kids or {}) do
            add("child %s", Try(function()
                local key
                for k, v in pairs(anatomy) do
                    if v == c then key = k break end
                end
                return ("%s key=%s %.0fx%.0f shown=%s"):format(c:GetObjectType(), tostring(key), c:GetWidth() or 0,
                    c:GetHeight() or 0, tostring(c:IsShown()))
            end))
        end
        add("button size %s", Try(function() return ("%.0fx%.0f"):format(anatomy:GetSize()) end))
    end

    ns.db.padDump = out
    ns.Print("Controller setup saved (%d lines). /reload so it can be read from SavedVariables.", #out)
end
