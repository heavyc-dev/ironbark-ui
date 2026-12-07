-------------------------------------------------------------------------------
--  Runs IronbarkUI/ManaRegen.lua against a tiny fake of the game's API: every
--  display is built and redrawn through casting, regen ticks, the test sweep
--  and the slash command. Catches Lua errors, not how anything looks.
--
--    python -I tools/test-mana.py        (needs the `lupa` package)
--
--  The runner passes the source of ManaRegen.lua in as SOURCE.
-------------------------------------------------------------------------------
local frames, clock = {}, 100

local Frame = {}
Frame.__index = function(_, k)
    local f = rawget(Frame, k)
    if f then return f end
    -- any other widget method: accepted and ignored
    if type(k) == "string" and (k:match("^Set") or k:match("^Clear") or k:match("^Register")
        or k:match("^Enable") or k:match("^Start") or k:match("^Stop") or k:match("^Unregister")
        or k:match("^Add") or k == "Pause" or k == "Clear") then
        return function() end
    end
end
function Frame:Show() self.shown = true end
function Frame:Hide() self.shown = false end
function Frame:SetShown(on) self.shown = on and true or false end
function Frame:IsShown() return self.shown end
function Frame:IsVisible() return self.shown end
function Frame:SetScript(name, fn) self.scripts[name] = fn end
function Frame:GetFrameLevel() return 1 end
function Frame:GetWidth() return 120 end
function Frame:GetHeight() return 10 end
function Frame:GetCenter() return 400, 300 end
function Frame:SetAlpha(a) self.alpha = a end
function Frame:SetWidth(w) assert(type(w) == "number" and w > 0, "SetWidth needs a positive number") end
local function Region() return setmetatable({ scripts = {}, shown = true }, Frame) end
Frame.CreateTexture, Frame.CreateFontString, Frame.GetStatusBarTexture = Region, Region, Region
Frame.CreateMaskTexture, Frame.CreateLine = Region, Region
function Frame:SetHeight(h) assert(type(h) == "number" and h == h and h > 0, "SetHeight needs a positive number") end
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a } end

function CreateFrame(kind, name, parent, template)
    local f = setmetatable({ kind = kind, scripts = {}, shown = true }, Frame)
    frames[#frames + 1] = f
    return f
end
local function Fire(event, ...)
    for _, f in ipairs(frames) do
        if f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end
local function Tick(seconds, step)
    for _ = 1, math.floor(seconds / step) do
        clock = clock + step
        for _, f in ipairs(frames) do
            if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f, step) end
        end
    end
end

Enum = { PowerType = { Mana = 0 } }
local regenBase, regenCasting, powerType = 12, 3, 0
function GetTime() return clock end
function InCombatLockdown() return false end
function UnitName() return "Tester" end
function GetRealmName() return "Realm" end
function Frame:GetVertexColor() return 0.1, 0.4, 0.9, 1 end
function Frame:GetTexture() return 12345 end
function UnitClass() return "Druid", "DRUID" end
function UnitPowerType() return powerType end
function UnitPowerMax() return 1500 end
function GetManaRegen() return regenBase, regenCasting end
C_Spell = { GetSpellPowerCost = function() return { { type = 0, cost = 50 } } end }
UIParent = CreateFrame("Frame")
PlayerFrame = CreateFrame("Frame")
PlayerFrame.manabar, PlayerFrame.healthbar, PlayerFrame.portrait = CreateFrame("StatusBar"), CreateFrame("StatusBar"), Region()
PlayerCastingBarFrame = CreateFrame("StatusBar")
ActionButton1, ActionButton12 = CreateFrame("Button"), CreateFrame("Button")

local printed, login = {}, {}
local ns = {
    db = { manaRegenSweep = true, manaRegenFlow = true, natureColors = true },
    MOONLIGHT = { 0.72, 0.84, 1.00 },
    Print = function(msg, ...) printed[#printed + 1] = msg:format(...) end,
    OnLogin = function(fn) login[#login + 1] = fn end,
    RunOutOfCombat = function(_, fn) fn() end,
}
print = function() end -- the display list
assert((loadstring or load)(SOURCE, "ManaRegen.lua"))("IronbarkUI", ns)
for _, fn in ipairs(login) do fn() end

local function Check(label)
    for _, line in ipairs(printed) do
        assert(not line:find("stopped"), label .. ": " .. line)
    end
    local stats = ns.ManaRegenStats()
    assert(stats:find("failed=%[%]"), label .. ": " .. stats)
    return stats
end

Tick(3, 0.05)
local stats = Check("resting")
assert(stats:find("inFiveSec=false"), stats)

Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 774) -- a spell that costs mana
Tick(2, 0.05)
assert(Check("inside the five second rule"):find("inFiveSec=true"), "the cast did not start the five seconds")
Fire("UNIT_POWER_UPDATE", "player", "MANA")
Tick(4, 0.05)
assert(Check("after the five seconds"):find("inFiveSec=false"), "the five seconds never ended")

-- the tide is measured against this character's own range
local tide = tonumber(ns.ManaRegenStats():match("tide=([%d.]+)"))
assert(tide and tide > 0.99, "tide should be full at your highest regen, got " .. tostring(tide))
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-2", 774)
Tick(1, 0.05)
tide = tonumber(ns.ManaRegenStats():match("tide=([%d.]+)"))
assert(math.abs(tide - 0.5) < 0.01, "tide should be half full at your lowest regen, got " .. tostring(tide))
Tick(5, 0.05)
regenBase = 6                           -- lost a buff: half your usual regen
Tick(1, 0.05)
tide = tonumber(ns.ManaRegenStats():match("tide=([%d.]+)"))
assert(tide > 0.55 and tide < 0.9, "tide should sit part way at half your usual regen, got " .. tostring(tide))

regenBase, regenCasting = 0, 0          -- no regen at all
Tick(2, 0.05)
tide = tonumber(Check("no regen"):match("tide=([%d.]+)"))
assert(math.abs(tide - 1 / 3) < 0.01, "tide should be a third full with no regen, got " .. tostring(tide))
regenBase, regenCasting = 400, 400      -- drinking: boosted, off the scale
Tick(2, 0.05); Check("boosted")
powerType = 3                           -- cat form: the bar isn't mana
Tick(1, 0.05); Check("not showing mana")
powerType = 0

ns.ManaCommand("test"); Tick(20, 0.05); Check("test sweep"); ns.ManaCommand("test")
for _, arg in ipairs({ "", "labels", "none", "b e h", "zzz9", "all" }) do
    ns.ManaCommand(arg)
    Tick(1, 0.05)
    Check("/ibui mana " .. arg)
end
for key, on in pairs(ns.db.manaShow) do assert(on, "display " .. key .. " is off after 'all'") end

ns.db.manaRegenFlow = false
ns.RefreshManaRegen()
Tick(1, 0.05); Check("switched off")
io.write("mana regen: all checks passed\n")
