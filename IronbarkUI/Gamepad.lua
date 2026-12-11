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

    ns.db.padDump = out
    ns.Print("Controller setup saved (%d lines). /reload so it can be read from SavedVariables.", #out)
end
