-------------------------------------------------------------------------------
--  Ironbark UI - Options (Esc > Options > AddOns > Ironbark UI, or /ibui)
--  Built on Blizzard's own Settings panel so it looks native. Kept short on
--  purpose: everything else is simply how Ironbark works. The main page is
--  setup; Frames, Bags, Chat & quests and Minimap & meters are sub-pages.
-------------------------------------------------------------------------------
local _, ns = ...

local category

-- the chat features behind the single "Chat polish" switch
local CHAT_FLAGS = {
    "chatShortTags", "chatHideButtons", "chatClearBg", "chatClassColors", "chatTimestamps",
    "chatShiftScroll", "chatUrls", "chatCopy", "chatStickyWhisper", "chatHistory", "chatSpamFilter", "chatOnlyMine",
}

StaticPopupDialogs["IRONBARKUI_PARTYBLOCKS"] = {
    text = "%s\n\nThis saves your Edit Mode layout and reloads.",
    button1 = ACCEPT or "Accept",
    button2 = CANCEL,
    OnAccept = function(_, on) if ns.SetPartyBlocks then ns.SetPartyBlocks(on) end end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function Build()
    if not (Settings and Settings.RegisterVerticalLayoutCategory) then return end
    local root, rootLayout = Settings.RegisterVerticalLayoutCategory("Ironbark UI")
    category = root
    -- the page the helpers below add to: the main page, then one sub-page
    -- per area (Page). Without sub-page support it all stays on one page.
    local cat, layout = root, rootLayout
    local canSplit = Settings.RegisterVerticalLayoutSubcategory ~= nil

    local function Checkbox(key, label, tooltip, onChange)
        local setting = Settings.RegisterAddOnSetting(cat, "IRONBARKUI_" .. key, key,
            ns.db, Settings.VarType.Boolean, label, ns.defaults[key])
        if onChange then setting:SetValueChangedCallback(onChange) end
        Settings.CreateCheckbox(cat, setting, tooltip)
    end
    local function Button(label, onClick, tooltip)
        layout:AddInitializer(CreateSettingsButtonInitializer("", label, onClick, tooltip, true))
    end
    local function Header(text)
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
    end
    local function Page(name)
        if canSplit then
            local ok, sub, subLayout = pcall(Settings.RegisterVerticalLayoutSubcategory, root, name)
            if ok and sub and subLayout then
                cat, layout = sub, subLayout
                return
            end
            canSplit = false
        end
        cat, layout = root, rootLayout
        Header(name)
    end

    Header("Setup")
    Button("Apply Ironbark", function() StaticPopup_Show("IRONBARKUI_APPLYALL") end,
        "Saves your current layout, keybinds, bars, chat tabs and game options, then applies Ironbark and reloads.")
    Button("Revert everything", function() StaticPopup_Show("IRONBARKUI_REVERTALL") end,
        "Puts back everything Ironbark changed, from the copy saved when you applied it.")
    Checkbox("manageUIScale", "Let Ironbark set the UI scale",
        "Ironbark sets the game's UI scale to the slider below. Off: your own scale is put back and Ironbark leaves it alone.",
        function() ns.ManageUIScaleChanged() end)

    -- UI scale: live once the layout is applied (it is the same layout at any
    -- scale); before that it is simply what Apply will use. The top of the
    -- slider is the biggest scale this screen fits without groups touching.
    if Settings.CreateSlider and Settings.CreateSliderOptions then
        local min, max = ns.MIN_UI_SCALE, ns.MaxUIScale()
        ns.db.uiScale = ns.LayoutScale()
        local scale = Settings.RegisterAddOnSetting(cat, "IRONBARKUI_uiScale", "uiScale",
            ns.db, Settings.VarType.Number, "UI scale", ns.defaults.uiScale)
        local pending, hinted
        scale:SetValueChangedCallback(function()
            if not (ns.db.manageUIScale and ns.db.revert) then return end -- used on Apply
            if pending then return end
            pending = true
            -- wait for the drag to settle: rescaling moves the slider itself
            C_Timer.After(0.4, function()
                pending = nil
                ns.ApplyUIScale()
                if hinted then return end
                hinted = true
                if (ns.db.layoutVersion or 1) < ns.LAYOUT_VERSION then
                    ns.Print("Your layout is from an older version: /ibui layout re-applies it so frames stay clear of each other at any scale.")
                else
                    ns.Print("UI scale set. /reload if anything looks out of place.")
                end
            end)
        end)
        if max > min then
            local opts = Settings.CreateSliderOptions(min, max, 0.01)
            if opts.SetLabelFormatter and MinimalSliderWithSteppersMixin then
                opts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right,
                    function(v) return ("%d%%"):format(v * 100 + 0.5) end)
            end
            Settings.CreateSlider(cat, scale, opts,
                "How big the whole interface is. Every part of the layout grows from its own screen edge, so nothing overlaps; the slider stops at the biggest size your screen fits. 64% is Ironbark's default.")
        end
    end

    -- the same steps "Apply Ironbark" runs, one at a time; each asks first
    -- and saves what it replaces the first time, like the full apply does
    Header("Apply one part")
    Button("Screen layout", function() StaticPopup_Show("IRONBARKUI_LAYOUT") end,
        "Just where things sit: the Edit Mode layout, UI scale and the game options that go with it. Reloads. Keybinds, bars and chat aren't touched. Undo: Revert everything.")
    Button("Keybinds", function() StaticPopup_Show("IRONBARKUI_KEYBINDS") end,
        "Just the keys: 1-5 Q E R F Z X Tab, with Shift and Ctrl for the bars below. Undo: /ibui keybinds undo")
    Button("Bar spells", function()
        if ns.HasArrangeLayout and ns.HasArrangeLayout() then
            StaticPopup_Show("IRONBARKUI_ARRANGE")
        else
            ns.Print("No bar layout for your class.")
        end
    end, "Just your class's spells on the three bars; spells you learn later go to their place by themselves. Undo: /ibui arrange undo")
    Button("Chat tabs", function() StaticPopup_Show("IRONBARKUI_CHATSETUP") end,
        "Just the chat tabs: General, Combat Log, Social, World, Loot. Undo: /ibui chatsetup undo")

    Page("Frames")
    Checkbox("classColors", "Class-colored health",
        "Player, target, focus and party health in class colors. Turning off needs /reload.", ns.RefreshFrames)
    Checkbox("compactText", "Compact health text (961 | 100%)",
        "One line of value | percent instead of the game's own wording.", ns.RefreshFrames)
    Checkbox("alwaysText", "Always show health / mana numbers",
        "On your own, target and party frames. Off: only on mouseover and in combat.", ns.RefreshFrames)
    Checkbox("selfCircle", "Your frame as a circle",
        "Your portrait in a ring of health and power, on the portrait's spot, with your name under it and the level on the rim (the party circles' look; their shape if that is the split ring). Blizzard's frame art and bars are hidden; your class resource bar stays. Click: target yourself.",
        function() if ns.RefreshSelfCircle then ns.RefreshSelfCircle() end end)
    Checkbox("targetCircle", "Target frame as a circle",
        "The target's portrait in a ring of health and power, on the portrait's spot, name under it, level on the rim and its raid marker on top. The rim shows your threat on it. Its buffs, debuffs and cast bar stay where they are.",
        function() if ns.RefreshTargetCircle then ns.RefreshTargetCircle() end end)
    Checkbox("castBarAlways", "Always show cast bar",
        "Keep an empty cast bar frame on screen between casts.",
        function() if ns.UpdateCastGhost then ns.UpdateCastGhost() end end)
    Checkbox("meleeSwing", "Swing timer on melee classes",
        "Warriors, rogues, paladins and shamans: a swing timer on top of the cast bar, the cast bar's size and frame, filled in your class color (main hand; off hand or ranged above it). Fills over each swing and goes after the fight.",
        function() if ns.RefreshSwingTimer then ns.RefreshSwingTimer() end end)
    Checkbox("tooltipCursor", "Tooltips follow mouse",
        "Tooltips that normally sit in the bottom-right corner appear beside your cursor instead. Off: they stay in the corner, above the meters.")
    Checkbox("tooltipStyle", "Tooltips in the Ironbark look",
        "Bronze tooltip edge, players' names and health bar in their class color. Turning off needs /reload.",
        function() if ns.RefreshTooltips then ns.RefreshTooltips() end end)
    Checkbox("tooltipCombatHide", "Fewer tooltips in combat",
        "In combat, no tooltips for friendly units (players, pets, NPCs and their frames) or action buttons. Enemies, items, loot, buffs and debuffs, the minimap and interface buttons keep theirs. Hold Alt to see a hidden one anyway.")

    Header("Party & raid")
    -- party size next to your own frame's bars; the frames are saved in the
    -- Edit Mode layout, so a change offers to re-save it (reload)
    local function PartySizeSlider()
        if not (Settings.CreateSlider and Settings.CreateSliderOptions) then return end
        local setting = Settings.RegisterAddOnSetting(cat, "IRONBARKUI_partyBlockScale", "partyBlockScale",
            ns.db, Settings.VarType.Number, "Party frame size", ns.defaults.partyBlockScale)
        local pending
        setting:SetValueChangedCallback(function()
            if pending or not ns.db.partyBlocks then return end
            pending = true
            C_Timer.After(0.6, function()
                pending = nil
                local w, h = ns.PartyBlockSize()
                StaticPopup_Show("IRONBARKUI_PARTYBLOCKS",
                    ("Resize your party frames to %d%% (%dx%d)?"):format(ns.db.partyBlockScale * 100 + 0.5, w, h), nil, true)
            end)
        end)
        local opts = Settings.CreateSliderOptions(0.9, 1.1, 0.05)
        if opts.SetLabelFormatter and MinimalSliderWithSteppersMixin then
            opts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right,
                function(v) return ("%d%%"):format(v * 100 + 0.5) end)
        end
        Settings.CreateSlider(cat, setting, opts,
            "Raid-style party frames next to your own frame's bars: 100% is the same size. The demo shows the size right away; the frames themselves are re-saved in your layout (reloads).")
    end
    Checkbox("partyBlocks", "Raid-style party frames",
        "Your party as blocks (Blizzard's raid-style frames) in the same spot and row, sized and drawn like your own frame's bars: the same width, bar texture and rounded bronze edges, names in gold on a plate above the health bar, class icons and levels. Buff reminders, HoTs and health text come along. Switching saves your Edit Mode layout and reloads.",
        function()
            local on = ns.db.partyBlocks
            ns.db.partyBlocks = not on -- until the switch goes through
            StaticPopup_Show("IRONBARKUI_PARTYBLOCKS", on and "Switch your party frames to blocks?"
                or "Switch back to the classic party frames?", nil, on)
        end)
    -- blocks or circles (PartyRings.lua); a different size, so the layout
    -- is re-saved (reload), and choosing circles switches the party look on
    local function PartyShapeDropdown()
        if not (Settings.CreateDropdown and Settings.CreateControlTextContainer) then return end
        local names = { blocks = "Blocks", rings = "Circles: two rings", split = "Circles: split ring" }
        local setting = Settings.RegisterAddOnSetting(cat, "IRONBARKUI_partyShape", "partyShape",
            ns.db, Settings.VarType.String, "Party frame shape", ns.defaults.partyShape)
        setting:SetValueChangedCallback(function()
            if not ns.db.partyBlocks and ns.db.partyShape == "blocks" then return end
            StaticPopup_Show("IRONBARKUI_PARTYBLOCKS",
                ("Switch your party frames to %s?"):format(names[ns.PartyShape()]:lower()), nil, true)
        end)
        local function Options()
            local c = Settings.CreateControlTextContainer()
            c:Add("blocks", names.blocks, "Bars in rounded bronze edges, the name on a plate above them.")
            c:Add("rings", names.rings, "The class icon in a circle: health in a ring around it, power in a thin ring inside, both filling clockwise from the top.")
            c:Add("split", names.split, "The class icon in a circle: one ring, health up the left half, power up the right.")
            return c:GetData()
        end
        Settings.CreateDropdown(cat, setting, Options,
            "How the raid-style party frames are drawn. Circles are as big as your own portrait (times the party size slider); the level sits on the rim at the lower left, as on a portrait; the name and role go under the circle; the rim takes the threat and dispel colors, and a gold ring marks your target. Switching saves your Edit Mode layout and reloads.")
    end
    PartyShapeDropdown()
    PartySizeSlider()
    Checkbox("raidBlocks", "Raid frames in the same look",
        "Raid frames get the same bar texture and rounded bronze outlines (smaller: the name stays inside the health bar). Turning off needs a reload.",
        function() if ns.RaidBlocksChanged then ns.RaidBlocksChanged() end end)
    Checkbox("dispelOutline", "Dispel color on the outline",
        "When a party or raid member has a debuff you can remove, their frame's outline takes its type's color (magic blue, curse purple, poison green, disease brown). White if the game hides the type in combat.",
        function() if ns.SkinPartyBlocks then ns.SkinPartyBlocks() end end)
    Checkbox("totFrame", "Target of target",
        "Who your target is targeting, in the same look, right of the target frame on the cast bar's line. Click it to target them. Replaces Blizzard's small one.",
        function() if ns.RefreshToT then ns.RefreshToT() end end)
    Checkbox("focusFrame", "Focus frame",
        "Your focus in the same look, just above the target frame, with its cast bar on top. Click it to target them. Replaces Blizzard's focus frame.",
        function() if ns.RefreshFocus then ns.RefreshFocus() end end)
    Checkbox("petFrame", "Pet frame",
        "Your pet in the same look, left of your own frame on the cast bar's line (the target of target's mirror image). Click it to target your pet. Replaces Blizzard's pet frame.",
        function() if ns.RefreshPet then ns.RefreshPet() end end)
    Button("Demo", function() if ns.ToggleDemo then ns.ToggleDemo() end end,
        "Shows the party row (you and four made-up teammates, with threat on two), two raid groups, the target of target, focus and pet where they sit, no group needed. Click again to close. Same as /ibui demo.")
    Checkbox("buffReminders", "Missing buff reminders",
        "Glowing icons on you, party and raid frames for your buffs they're missing and debuffs you can remove (click to cast).",
        function() if ns.RefreshBuffReminders then ns.RefreshBuffReminders() end end)
    Checkbox("buffCombat", "Reminders in combat too",
        "Keeps the buff and dispel icons clickable in combat: bright while needed, hidden while not (the game hides auras in combat, so buffs go by what was missing just before the pull; debuffs you can remove are drawn by the game itself on party frames, and sit dim in raids). Their spots are fixed when combat starts, so a hidden spot still casts if you click it.",
        function() if ns.RefreshBuffReminders then ns.RefreshBuffReminders() end end)
    Checkbox("hotIcons", "Your HoTs on your, party and raid frames",
        "Your heal-over-time spells and shields (Rejuvenation, Regrowth, Renew, Power Word: Shield; a shaman's Lightning Shield with its charges) under the left side of your own and each teammate's frame (inside the top-right corner of raid frames), with a timer. Updates in combat.",
        function() if ns.RefreshHots then ns.RefreshHots() end end)
    if select(2, UnitClass("player")) == "SHAMAN" then
        Checkbox("shockCooldown", "Shock cooldown",
            "When you cast Earth, Flame or Frost Shock, its icon shows beside Lightning Shield under your frame with the time until you can shock again.",
            function() if ns.RefreshShock then ns.RefreshShock() end end)
    end
    Button("Preview buff icons", function() if ns.ToggleBuffTest then ns.ToggleBuffTest() end end,
        "Shows every buff reminder icon on your frames so you can see where they sit. Click again to stop. Same as /ibui buffs test.")

    Page("Bags")
    Checkbox("combinedBags", "One bag window",
        "All bags in one window: search, a category sort, a Sections view with pinned items and stacks shown as one, the keyring, and Sell junk at merchants. Hold Alt and click an item to pin it; Alt-right-click to mark it as junk or move it to a section. Stands down while EllesmereUI's bags are enabled. Turning off needs /reload.",
        function() if ns.RefreshBags then ns.RefreshBags() end end)
    Checkbox("bagItemLevels", "Item levels on gear",
        "The item level of weapons and armor in the corner of their bag slot, in the item's quality color.",
        function() if ns.RefreshBags then ns.RefreshBags() end end)
    Checkbox("bankWindow", "Ironbark bank window",
        "The bank as one window like the bags: search, Sections view, pins and the category sort. Its Bank bags button shows the game's own bank window for buying slots and swapping bank bags. Needs \"One bag window\". Takes effect the next time you open the bank.")

    Header("Looting")
    Checkbox("fastLoot", "Fast auto loot",
        "Auto loot takes everything at once instead of one item at a time. Follows the game's auto loot setting and its modifier key. The loot window stays out of sight, and appears only for what can't be taken (full bags, bind confirmations, rolls).")

    Header("Merchants")
    Checkbox("autoRepair", "Repair automatically",
        "Repairs all your gear with your own gold as soon as you open a merchant who can repair, and says what it cost.")
    Checkbox("autoSellJunk", "Sell junk automatically",
        "Sells grey items, and anything you marked as junk (Alt-right-click in the bag window), as soon as you open a merchant. The merchant's buyback tab is the undo.")

    Page("Chat & quests")
    Header("Chat")
    local chat = Settings.RegisterAddOnSetting(cat, "IRONBARKUI_chatPolish", "chatPolish",
        ns.db, Settings.VarType.Boolean, "Chat polish", ns.defaults.chatPolish)
    chat:SetValueChangedCallback(function(_, value)
        for _, k in ipairs(CHAT_FLAGS) do ns.db[k] = value and true or false end
        if ns.RefreshChat then ns.RefreshChat() end
    end)
    Settings.CreateCheckbox(cat, chat,
        "Short channel tags, buttons and background on mouseover, class-colored names, timestamps, clickable links, copying (right-click a chat tab, or the Copy label in the chat's corner), sticky whispers, message history, spam filter and loot from your group only. Turning off needs /reload.")

    Checkbox("chatAutoHide", "Auto-hide chat",
        "Chat fades away 30 seconds after the last activity: your mouse over it, typing, or a message from a person (say, whispers, party, raid, guild). World channels and loot don't count. Hover where it sits, type, or get a whisper to bring it back.",
        function() if ns.ChatActivity then ns.ChatActivity() end end)

    Header("Quests")
    Checkbox("questTracker", "Ironbark quest tracker",
        "Grouped by zone under the minimap. Click a zone to collapse, Ctrl-click to pin; Shift-click a quest to link it in chat; right-click a quest, zone or the title for a menu (stop tracking, share, abandon...). Mouse wheel scrolls. Drag its bottom-left corner to resize.",
        function() if ns.RefreshQuest then ns.RefreshQuest() end end)
    Checkbox("questPlates", "Quest icons on nameplates",
        "A small icon beside the nameplate of anything one of your quests still needs: a sword for something to kill, a bag for something to loot from. It goes when that objective is done.",
        function() if ns.RefreshQuestPlates then ns.RefreshQuestPlates() end end)
    Checkbox("questItems", "Quest item buttons",
        "A button beside a quest whose item you use (\"Use: ...\"): click it to use the item. Uses the game's own quest items and, with Questie, the items Questie knows each quest needs. Set out of combat; in combat the list holds still so the buttons stay beside their quests.",
        function() if ns.RefreshQuest then ns.RefreshQuest() end end)

    Checkbox("gatherPopups", "Gathering pop-ups",
        "What you skin, mine, pick or fish flashes mid-screen like quest progress does: \"Light Leather +2 (14)\", the bracket being how many you now carry. Gathering skill-ups too.")
    Checkbox("craftPopups", "Crafting pop-ups",
        "What you make flashes the same way: \"Linen Bandage +1 (12)\", in the item's quality color. Skill-ups in crafting professions, Cooking and First Aid too: \"Tailoring: 87\".")
    Checkbox("weaponPopups", "Weapon skill pop-ups",
        "When a weapon skill or Defense goes up, \"Maces +1\" with \"23/45\" under it floats up and fades beside your target's frame, on the side away from the middle of the screen.")
    Checkbox("lootPopups", "Loot pop-ups",
        "Everything else you pick up flashes the same way, the name in the item's quality color: drops, quest rewards, things you buy.")

    Page("Immersive mode")
    Checkbox("immersive", "Immersive mode",
        "A calmer way to play with the same layout: the camera sits over your shoulder and the interface stays out of sight until you need it. Switch any time, in combat too, with /ibui immersive or a key (Options > Keybindings > AddOns > Ironbark UI). Turning it off puts the camera back where it was.",
        function() ns.SetImmersive(ns.db.immersive, true) end)
    Checkbox("immersiveCamera", "Over-the-shoulder camera",
        "In immersive mode the camera zooms in and moves to one side, with you standing lower left of the middle (the game's own action camera; its motion-sickness options \"Keep Character Centered\" and \"Reduce Camera Motion\" are switched off meanwhile). Your zoom and camera settings are saved and put back when you leave.",
        function() ns.RefreshImmersive() end)
    Checkbox("immersiveHud", "Interface only when needed",
        "In immersive mode the interface is one strip at the bottom middle: Action Bar 1, with your health (left) and mana (right) as two slim bars above it (hold Shift or Ctrl to see those rows), and your target at the top middle, like a boss bar (the nameplate over its head is hidden; the others stay). They show in combat, with a target, or while health or mana isn't full, then fade. Your own frame and the target frame are hidden. The micro menu, bags, buffs and quest tracker show under your mouse only; the minimap and XP bar stay; chat hides until someone talks or you hover it. Party and raid frames stay.",
        function() ns.RefreshImmersive() end)
    Checkbox("immersivePlate", "Target shown as its nameplate",
        "The target's own nameplate is moved from over its head to the top middle, exactly as the game draws it. While the target has no nameplate (an ally, or something too far away or off screen) a stand-in drawn like a nameplate takes its place, with health and name only. Off: a wide block like a party member's instead.",
        function() ns.RefreshImmersive() end)
    Checkbox("immersiveSwing", "Swing timers",
        "A thin bar above your health and mana fills over each weapon swing (main hand; off hand or ranged above it). The game's own swing timer bars are hidden meanwhile.",
        function() ns.RefreshImmersive() end)
    Checkbox("immersiveMark", "Arrows over your target",
        "Two small gold arrows face each other over your target in the world, where its nameplate would be, so you can tell which one it is with the nameplate moved to the top.",
        function() ns.RefreshImmersive() end)

    Page("Minimap & meters")
    Header("Minimap")
    Checkbox("minimapCollect", "Tuck addon buttons into one button",
        "Addon minimap buttons slide out from one button on the minimap's edge. Turning off needs /reload.",
        function() if ns.RefreshMinimapButtons then ns.RefreshMinimapButtons() end end)

    Header("Meters")
    Checkbox("meters", "Damage and healing meters",
        "Two small meters at the bottom-right: always in dungeons and raids, elsewhere only in combat. Shift-click a title to reset, right-click for this fight only.",
        function() if ns.RefreshMeters then ns.RefreshMeters() end end)
    Button("Show / hide meters now", function() if ns.ToggleMeterTest then ns.ToggleMeterTest() end end,
        "Shows the meters right away (sample numbers until a real fight) so you can see them. Click again to hide. Same as /ibui meters.")

    Settings.RegisterAddOnCategory(root)
end

function ns.OpenOptions()
    if category and Settings and Settings.OpenToCategory then
        -- the game only lets an addon open Settings out of combat
        if InCombatLockdown() then
            ns.Print("Options open when this fight ends.")
            ns.RunOutOfCombat("openOptions", ns.OpenOptions)
            return
        end
        Settings.OpenToCategory(category:GetID())
    else
        if ns.PrintHelp then ns.PrintHelp() else ns.Print("Commands: /ibui apply, /ibui revert") end
    end
end

ns.OnLogin(function()
    local ok, err = pcall(Build)
    if not ok then
        ns.Print("Options panel unavailable (%s). Slash commands still work: /ibui", tostring(err))
    end
end)
