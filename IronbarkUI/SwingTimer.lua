-------------------------------------------------------------------------------
--  Ironbark UI - swing timer on melee classes
--
--  The game's own swing timer bars (main hand, off hand, ranged: Edit Mode
--  systems that the Ironbark layout stacks on top of the cast bar, see
--  Presets.lua) show only while the game's swing timer setting is on. It is
--  set at each login: on for melee classes; on any other class it goes off
--  again if Ironbark was the one that turned it on (yours is left alone).
-------------------------------------------------------------------------------
local _, ns = ...

local CVAR = "showSwingTimer"
local MELEE = { WARRIOR = true, ROGUE = true, PALADIN = true, SHAMAN = true }

function ns.RefreshSwingTimer()
    if GetCVar(CVAR) == nil then return end -- a client without it
    -- /ibui revert puts back what it was before Ironbark
    local r = ns.db.revert
    if r and r.cvars and r.cvars[CVAR] == nil then r.cvars[CVAR] = GetCVar(CVAR) end
    local _, class = UnitClass("player")
    if ns.db.meleeSwing and MELEE[class] then
        if not GetCVarBool(CVAR) then
            SetCVar(CVAR, "1")
            ns.db.swingTimerSet = true -- (account-wide: any character can undo it)
        end
    elseif ns.db.swingTimerSet then
        SetCVar(CVAR, "0")
        ns.db.swingTimerSet = nil
    end
end

ns.OnLogin(function() ns.Try("swing timer", ns.RefreshSwingTimer) end)
