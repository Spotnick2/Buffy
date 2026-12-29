-- test_class_sheet.lua - the settings layer shared with the standalones (#116 step 2,
-- docs/FAMILY.md "The shared settings layer"): each class's sheet built from its recipe, the
-- instance picker (D4), the overview page, and the same Family/ files driven by a
-- standalone-shaped host, alone and next to Buffy in one client.
local H = dofile("tests/harness.lua")

local function find(list, pred) for _, v in ipairs(list) do if pred(v) then return v end end end
local function defOf(B, id) return find(B.class.defs, function(d) return d.id == id end) end
local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end

-- ─── Each class's sheet, from its recipe's data ─────────────────────────────

do
    local B = H.load("PRIEST")
    H.openSettings("Buffs")
    local page = B.Options.pages.Buffs
    local sheet, c = page.sheet, B.Options.controls
    H.check(page.header.title:GetText():find(UnitClass("player") .. " buffs", 1, true) ~= nil,
        "Priest: the sheet's title names the class")
    H.check(sheet.rows.fort and sheet.rows.spirit, "Priest: Fortitude and Spirit under Tracked buffs")
    H.eq(sheet.rows.shadow, nil, "Priest: Shadow Protection isn't a plain tracked row")
    H.eq(sheet.rows.fort.name:GetText(), "Power Word: Fortitude", "Priest: the single's name")
    H.eq(sheet.rows.fort.sub:GetText(), "Prayer of Fortitude", "Priest: the group form under it")
    H.check(sheet.rows.fort.icon:GetTexture() ~= nil, "Priest: an icon")
    local cb = c.trackFort
    cb:SetChecked(false); cb:GetScript("OnClick")(cb)
    H.eq(B.Get("trackFort"), false, "Priest: Track writes its key")
    cb:SetChecked(true); cb:GetScript("OnClick")(cb)
    local card = sheet.cards.shadow
    H.check(card ~= nil, "Priest: Shadow Protection has a situational panel")
    H.eq(card.row.check, nil, "Priest: no Track box (Shadow Protection has no Track key)")
    local list = WoW.choices(card.mode)
    H.eq(table.concat(list, "|"), "Always|When detected on a group member|In selected instances",
        "Priest: the three modes")
    H.check(card.bg ~= nil, "Priest: the battleground row (the recipe's bgKeys, stored by Buffy)")
    card.bg:SetChecked(true); card.bg:GetScript("OnClick")(card.bg)
    H.eq(B.Get("shadowInBG"), true, "Priest: it writes shadowInBG")
    H.check(WoW.pick(card.mode, "Always"), "Priest: pick Always")
    H.eq(card.summary:IsShown(), false, "Priest: no instance summary unless in instances")
    H.eq(card.edit:GetParent():IsShown(), false, "Priest: no Edit button either")
    H.check(WoW.pick(card.mode, "In selected instances"), "Priest: pick instances")
    H.eq(B.Get("shadowMode"), "instance", "Priest: the mode written")
    H.check(card.summary:IsShown() and card.edit:GetParent():IsShown(), "Priest: summary and Edit shown")
    local raids, dungeons = 0, 0
    for _, e in ipairs(B.class.instances) do
        if B.Get("shadowInstances")[e.key] then
            if e.category == "Raids" then raids = raids + 1 else dungeons = dungeons + 1 end
        end
    end
    local text = card.summary:GetText()
    H.check(text:find(tostring(raids), 1, true) and text:find(tostring(dungeons) .. " dungeon", 1, true),
        "Priest: the summary counts the saved choices by category (" .. text .. ")")
    H.check(sheet.petNote:GetText():find("Power Word: Fortitude", 1, true) ~= nil,
        "Priest: the pets note names the buffs pets never take")
    H.check(c.trackPets ~= nil, "Priest: Include eligible pets")
    -- Step 3: the casting and restock rows left the sheet for their own page. Checked before
    -- that page is ever built, since every page shares O.controls (Codex F3 on step 3).
    H.eq(B.Options.pages.Casting.built, nil, "Priest: the Casting page isn't built yet")
    for _, key in ipairs({ "buffDuration", "groupMode", "groupMinCount", "autoBuyCandles", "candleTarget" }) do
        H.eq(c[key], nil, "Priest: no " .. key .. " on the class sheet")
    end
end

do
    local B = H.load("DRUID")
    H.openSettings("Buffs")
    local page = B.Options.pages.Buffs
    local sheet, c = page.sheet, B.Options.controls
    H.check(sheet.rows.mark ~= nil, "Druid: Mark of the Wild tracked")
    H.eq(count(sheet.cards), 1, "Druid: one panel, Thorns")
    local thorns = sheet.cards.thorns
    local list = WoW.choices(thorns.mode)
    H.eq(#list, 5, "Druid: Thorns' five targets")
    H.eq(list[1], "Automatic: tanks when assigned, otherwise yourself", "Druid: Automatic first")
    H.check(WoW.pick(thorns.mode, "Tanks only"), "Druid: pick Tanks only")
    H.eq(B.Get("thornsMode"), "tanks", "Druid: thornsMode written")
    H.eq(page.picker, nil, "Druid: no instance picker (no buff with instances)")
    local note = sheet.petNote:GetText()
    H.check(note:find("Mark of the Wild", 1, true) and note:find("Thorns includes pets only with Everyone", 1, true),
        "Druid: the pets note covers Mark and Thorns")
    H.check(c.autoBuyGift == nil and c.giftTarget == nil, "Druid: the Gift restock rows are on the Casting page")
end

do
    local B = H.load("MAGE")
    H.openSettings("Buffs")
    local page = B.Options.pages.Buffs
    local sheet, c = page.sheet, B.Options.controls
    H.check(sheet.rows.intellect ~= nil, "Mage: Arcane Intellect tracked")
    local amp, damp = sheet.cards.amplify, sheet.cards.dampen
    H.check(amp and damp, "Mage: two independent situational panels")
    H.check(amp.row.check ~= nil, "Mage: Amplify has its Track box")
    H.eq(amp.bg, nil, "Mage: no battleground row")
    H.check(amp.mode:GetParent():IsShown(), "Mage: Amplify's mode while tracked")
    amp.row.check:SetChecked(false); amp.row.check:GetScript("OnClick")(amp.row.check)
    H.eq(B.Get("trackAmplify"), false, "Mage: Track writes")
    H.eq(amp.mode:GetParent():IsShown(), false, "Mage: untracked, its mode rows hide")
    H.check(damp.mode:GetParent():IsShown(), "Mage: Dampen's stay")
    amp.row.check:SetChecked(true); amp.row.check:GetScript("OnClick")(amp.row.check)
    H.check(amp.mode:GetParent():IsShown(), "Mage: tracked again, back")
    H.check(c.autoBuyPowder == nil and c.powderTarget == nil, "Mage: the Powder restock rows are on the Casting page")
end

-- ─── The instance picker (D4) ───────────────────────────────────────────────

do
    local B = H.load("MAGE")
    H.openSettings("Buffs")
    local page = B.Options.pages.Buffs
    local picker = page.picker
    local dampen = defOf(B, "dampen")
    H.check(picker ~= nil, "a picker for the Mage")
    -- Building the page registered nothing with the game menu's Escape (#121): the harness's
    -- RegisterGameMenuEscHandler raises, so reaching here means no call.
    H.eq(picker.escape, nil, "no game-menu Escape handler (#121)")
    B.SetConfig("dampenMode", "instance")
    page.Relayout()
    local writes = {}
    local realSet = B.SetInstance
    B.SetInstance = function(id, key, on) writes[#writes + 1] = id .. ":" .. key .. "=" .. tostring(on); realSet(id, key, on) end

    local card = page.sheet.cards.dampen
    card.edit:GetScript("OnClick")(card.edit)
    H.check(picker.frame:IsShown(), "Edit instances opens it")
    H.eq(picker.def, dampen, "for that buff")
    H.eq(picker.title:GetText(), "Dampen Magic", "titled with the spell")
    local saved = B.Get("dampenInstances")
    local n = 0
    for _, e in ipairs(B.class.instances) do if saved[e.key] then n = n + 1 end end
    H.eq(picker.count:GetText(), n .. " of " .. #B.class.instances .. " instances selected", "the count from the saved choices")
    H.eq(#picker.shown, #B.class.instances, "All: every instance")
    local raids = 0
    for _, e in ipairs(B.class.instances) do if e.category == "Raids" then raids = raids + 1 end end
    H.eq(picker.headings[1]:GetText(), "Raids (" .. raids .. ")", "the Raids heading counts the data")
    picker.SetFilter("Raids")
    H.eq(#picker.shown, raids, "Raids only")
    for _, row in ipairs(picker.shown) do H.eq(row.entry.category, "Raids", "a raid row: " .. row.entry.key) end
    picker.SetFilter("all")
    picker.search:SetText("STRAT")
    picker.search:GetScript("OnTextChanged")(picker.search)
    H.eq(#picker.shown, 1, "search is case-insensitive, on the label")
    H.eq(picker.shown[1].entry.key, "Stratholme", "found Stratholme")
    -- The row's note is the class's own (C.instances, not the registry: Codex F1).
    local row = picker.shown[1]
    row:GetScript("OnEnter")(row)
    H.check(GameTooltip:IsShown(), "the row's encounter note")
    row:GetScript("OnLeave")(row)
    picker.search:SetText("")
    picker.search:GetScript("OnTextChanged")(picker.search)

    -- Staged only: a click changes the stage, nothing is written before Save.
    local before = saved.Stratholme == true
    local strat = find(picker.shown, function(r) return r.entry.key == "Stratholme" end)
    strat:SetChecked(not before); strat:GetScript("OnClick")(strat)
    H.eq(#writes, 0, "a tick writes nothing")
    H.eq(B.Get("dampenInstances").Stratholme == true, before, "and the saved choice is unchanged")
    picker.SetFilter("selected")
    for _, r in ipairs(picker.shown) do H.eq(picker.stage[r.entry.key], true, "Selected shows ticked ones") end
    picker.SetFilter("all")

    -- Cancel discards.
    picker.cancelButton:GetScript("OnClick")(picker.cancelButton)
    H.eq(picker.frame:IsShown(), false, "Cancel closes")
    H.eq(#writes, 0, "and writes nothing")
    H.eq(picker.stage, nil, "the stage is gone")

    -- Use recommended stages the class's recommendation, an explicit false included.
    local rowsMade = #picker.rows
    picker.Open(dampen)
    H.eq(#picker.rows, rowsMade, "reopening reuses the pooled rows")
    for _, e in ipairs(B.class.instances) do picker.stage[e.key] = not (e.dampen == true) end
    picker.UseRecommended()
    local wrong = {}
    for _, e in ipairs(B.class.instances) do
        if picker.stage[e.key] ~= (e.dampen == true) then wrong[#wrong + 1] = e.key end
    end
    H.eq(table.concat(wrong, ", "), "", "Use recommended stages each instance's recommendation")
    -- Save writes only what differs from the saved choices, over the whole list.
    for _, e in ipairs(B.class.instances) do B.SetInstance("dampen", e.key, e.dampen == true) end
    writes = {}
    picker.stage.Stratholme = not picker.stage.Stratholme
    picker.SetFilter("Raids")   -- Stratholme is hidden by the filter, and still saved
    picker.saveButton:GetScript("OnClick")(picker.saveButton)
    H.eq(#writes, 1, "Save writes the one change, hidden by the filter or not")
    H.eq(writes[1], "dampen:Stratholme=" .. tostring(not (find(B.class.instances, function(e)
        return e.key == "Stratholme" end).dampen == true)), "the key, through SetInstance")
    H.eq(picker.frame:IsShown(), false, "and closes")
    H.check(card.summary:GetText():find("selected", 1, true) ~= nil, "the panel's summary follows")

    -- The note follows a pooled row rebound under the pointer (Codex P3 on #118): under
    -- Selected, unticking the hovered row moves the next instance onto it.
    picker.Open(dampen)
    local raidsWithNotes = {}
    for _, e in ipairs(B.class.instances) do
        picker.stage[e.key] = false
        if e.category == "Raids" and e.tooltip and #raidsWithNotes < 2 then
            raidsWithNotes[#raidsWithNotes + 1] = e
            picker.stage[e.key] = true
        end
    end
    picker.SetFilter("selected")
    local first = picker.shown[1]
    H.eq(first.entry, raidsWithNotes[1], "Selected: the first raid on the first row")
    first:GetScript("OnEnter")(first)
    H.eq(GameTooltip._lines[1], raidsWithNotes[1].label or raidsWithNotes[1].key, "its note shown")
    first:SetChecked(false); first:GetScript("OnClick")(first)
    H.eq(first.entry, raidsWithNotes[2], "unticked: the next raid moves onto that row")
    H.check(GameTooltip:IsShown() and GameTooltip:GetOwner() == first, "the note stays on the row under the pointer")
    H.eq(GameTooltip._lines[1], raidsWithNotes[2].label or raidsWithNotes[2].key, "now the new instance's note")
    first:SetChecked(false); first:GetScript("OnClick")(first)
    H.eq(first.entry, nil, "the last one unticked: the row is put away")
    H.eq(GameTooltip:IsShown(), false, "and its note hidden")
    picker.Close()

    -- The search box's Escape closes the picker alone and discards; a bare Escape is the game's
    -- (#121), and reaches the picker only through the canvas hiding, below.
    writes = {}
    picker.Open(dampen)
    local savedStrat = picker.stage.Stratholme
    picker.stage.Stratholme = not savedStrat
    picker.search:GetScript("OnEscapePressed")(picker.search)
    H.eq(picker.frame:IsShown(), false, "the search box's Escape closes the picker")
    H.check(page:IsVisible(), "the class page stays open")
    H.eq(picker.stage, nil, "it discards the stage")
    H.eq(picker.def, nil, "no buff left open")
    H.eq(picker.onSaved, nil, "no Save callback left")
    H.eq(#writes, 0, "it writes nothing")
    picker.Open(dampen)
    H.eq(picker.stage.Stratholme, savedStrat, "reopening reads the saved choice")
    -- The X discards too.
    picker.stage.Stratholme = not savedStrat
    picker.closeButton:GetScript("OnClick")(picker.closeButton)
    H.eq(picker.frame:IsShown(), false, "the X closes it")
    H.eq(picker.stage, nil, "and discards the stage")
    H.eq(#writes, 0, "writing nothing")
    -- The canvas hiding (another page; Settings closing on a bare Escape hides it the same way).
    picker.Open(dampen)
    picker.stage.Stratholme = not savedStrat
    H.openSettings("Window")
    H.eq(picker.frame:IsShown(), false, "another page closes it")
    H.eq(picker.stage, nil, "discarding the stage")
    H.eq(#writes, 0, "writing nothing")
    H.openSettings("Buffs")
    H.eq(picker.frame:IsShown(), false, "and coming back doesn't bring it back")
    picker.Open(dampen)
    H.eq(picker.stage.Stratholme, savedStrat, "the saved choice is intact")
    picker.Close()
    B.SetInstance = realSet
end

-- ─── The overview ───────────────────────────────────────────────────────────

do
    local B = H.load("PRIEST")
    H.openSettings("Buffy")
    local page = B.Options.pages.Buffy
    H.check(page:IsVisible() and page.built, "the overview builds")
    H.check(page.scopeText:GetText():find("shared by every", 1, true) ~= nil, "it says where settings are saved")
    H.check(page.lookText:GetText():find("Buffy's own", 1, true) ~= nil, "and the look, not following Glass UI")
    -- The test window buttons (LibGroupBuffs r46, #131): a preview shows above the Settings
    -- panel (HIGH), so it opens in view; ending it puts the window back under the panels.
    local show5, show8, off = page.testButtons[1], page.testButtons[2], page.testButtons[3]
    H.eq(off:IsEnabled(), false, "nothing to end yet")
    show5:GetScript("OnClick")(show5)
    H.eq(B.previewActive, true, "Show 5 groups starts the test window")
    H.eq(B.ui:IsPreview(), true, "the library shows its preview")
    H.eq(B.ui.main:GetFrameStrata(), "DIALOG", "above the Settings panel, not under it")
    H.eq(off:IsEnabled(), true, "which can be ended here")
    off:GetScript("OnClick")(off)
    H.eq(B.previewActive, nil, "and ends")
    H.eq(B.ui.main:GetFrameStrata(), "LOW", "the window back under bags and panels")
    WoW.combat = true
    WoW.dispatch("PLAYER_REGEN_DISABLED")
    H.eq(show8:IsEnabled(), false, "in combat the test buttons are off")
    show8:GetScript("OnClick")(show8)
    H.eq(B.previewActive, nil, "and start nothing")
    WoW.combat = false
    WoW.dispatch("PLAYER_REGEN_ENABLED")
    H.eq(show8:IsEnabled(), true, "back after combat")
    show8:GetScript("OnClick")(show8)
    H.eq(B.ui.main:GetFrameStrata(), "DIALOG", "Show 8 groups above the panel too")
    off:GetScript("OnClick")(off)
    H.eq(B.previewActive, nil, "ended again")
    -- A preview started or ended elsewhere reaches the buttons (Codex P2 on #120).
    SlashCmdList.BUFFY("test 8")
    H.eq(B.previewActive, true, "/buffy test 8 with the overview open")
    H.eq(off:IsEnabled(), true, "End test window follows it")
    SlashCmdList.BUFFY("test off")
    H.eq(B.previewActive, nil, "/buffy test off")
    H.eq(off:IsEnabled(), false, "greys End test window")
    show5:GetScript("OnClick")(show5)
    WoW.combat = true
    WoW.dispatch("PLAYER_REGEN_DISABLED")
    SlashCmdList.BUFFY("test off")
    H.eq(B.previewActive, true, "in combat, the end waits for combat's end")
    H.eq(off:IsEnabled(), true, "End stays on while it waits")
    WoW.combat = false
    WoW.dispatch("PLAYER_REGEN_ENABLED")
    H.eq(B.previewActive, nil, "it ends with combat")
    H.eq(off:IsEnabled(), false, "and End greys then")
end

-- ─── A standalone's host, on the same Family/ files ─────────────────────────
-- What a standalone would load: the Family/ files in its own namespace, with Buffy's global
-- gone while they load and build, so a read of Buffy fails.

local function standalone(files, token, stores)
    local ns = {}
    for _, file in ipairs(files) do assert(loadfile(file))("Standalone", ns) end
    local store, writes = {}, {}
    for k, v in pairs(stores) do store[k] = v end
    local host = {
        Get = function(key) return store[key] end,
        SetConfig = function(key, value) store[key] = value; writes[#writes + 1] = key end,
        SetInstance = function(id, key, on)
            store[id .. "Instances"][key] = on; writes[#writes + 1] = id .. "Instances/" .. key
        end,
        Stores = function(key) return store[key] ~= nil end,
        IsBuffEnabled = function() return true end,
        title = "Standalone",
        scope = "Settings for this character.",
    }
    host.API = Buffy and Buffy.API
    local C = ns.family.recipes[token](host)
    local O = ns.family.Settings(host)
    return { ns = ns, host = host, store = store, writes = writes, C = C, O = O }
end

local DRUID_FILES = { "Family/Family.lua", "Family/Druid.lua", "Family/Settings.lua", "Family/ClassSheet.lua" }
local MAGE_FILES = { "Family/Family.lua", "Family/Instances.lua", "Family/Mage.lua", "Family/Settings.lua",
    "Family/ClassSheet.lua", "Family/InstancePicker.lua" }

do
    local B = H.load("DRUID")
    local api = B.API
    local before = B.Get("thornsMode")
    -- Wildly's keys (Codex F2): trackMark, thornsMode, trackPets. No restock, no reagents.
    local saved = Buffy
    Buffy = nil
    local s = standalone(DRUID_FILES, "DRUID", { trackMark = true, thornsMode = "default", trackPets = true })
    s.host.API = api
    local page = s.O.NewPage("Druid", s.ns.family.ClassSheet(s.O, s.host, s.C), { noClass = true })
    local cat = Settings.RegisterCanvasLayoutCategory(page, "Standalone")
    SettingsPanel:Show()
    local ok, err = pcall(SettingsPanel.SelectCategory, SettingsPanel, cat)
    WoW.flushTimers()
    Buffy = saved
    H.check(ok, "the standalone's sheet builds without Buffy: " .. tostring(err))
    H.check(page.built, "built")
    H.eq(page.header.title:GetText(), "Standalone \226\128\147 Druid", "titled with the standalone's name")
    H.eq(page.header.sub:GetText(), "Settings for this character.", "in its own words")
    local c = s.O.controls
    H.check(c.trackMark and c.thornsMode and c.trackPets, "the keys it stores have their controls")
    H.eq(c.autoBuyGift, nil, "no restock: it doesn't store it")
    H.eq(c.buffDuration, nil, "no Buffy-only rows")
    H.check(B.Options.controls ~= c, "its controls aren't Buffy's")
    H.check(WoW.pick(c.thornsMode, "Everyone"), "pick Everyone")
    H.eq(s.store.thornsMode, "everyone", "written to the standalone's store")
    H.eq(s.writes[#s.writes], "thornsMode", "through its SetConfig")
    H.eq(B.Get("thornsMode"), before, "Buffy's profile untouched")
    H.eq(page:GetName(), nil, "no global frame name")
end

-- Buffy and a Mage-shaped standalone in one client: two pickers, two Escape handlers, each
-- answering for its own; no write crosses over (Codex F6).
do
    local B = H.load("MAGE")
    local api = B.API
    H.openSettings("Buffs")
    local buffyPicker = B.Options.pages.Buffs.picker
    local saved = Buffy
    Buffy = nil
    -- Magely's keys, less trackAmplify: a key the host doesn't store gets no control (Codex F3).
    local stores = { trackIntellect = true, trackDampen = true,
        amplifyMode = "instance", dampenMode = "instance", trackPets = true,
        amplifyInstances = {}, dampenInstances = {} }
    local s = standalone(MAGE_FILES, "MAGE", stores)
    s.host.API = api
    local page
    page = s.O.NewPage("Mage", function(pg, content)
        pg.picker = s.ns.family.InstancePicker(s.O, s.host, s.C, pg)
        return s.ns.family.ClassSheet(s.O, s.host, s.C, { picker = pg.picker })(pg, content)
    end, { noClass = true })
    local cat = Settings.RegisterCanvasLayoutCategory(page, "Standalone")
    SettingsPanel:SelectCategory(cat)
    WoW.flushTimers()
    Buffy = saved
    local theirs = page.picker
    H.check(theirs ~= nil and theirs ~= buffyPicker, "the standalone has its own picker")
    H.eq(theirs.escape, nil, "neither registers a game-menu Escape handler (#121)")
    local amp = page.sheet.cards.amplify
    H.check(amp ~= nil and amp.row.check == nil, "no Track box for a key the host doesn't store")
    H.check(page.sheet.cards.dampen.row.check ~= nil, "one for a key it does")
    H.eq(s.O.controls.trackAmplify, nil, "and no control registered for it")
    local dampen = find(s.C.defs, function(d) return d.id == "dampen" end)
    theirs.Open(dampen)
    theirs.search:GetScript("OnEscapePressed")(theirs.search)
    H.eq(theirs.frame:IsShown(), false, "the standalone's search Escape closes its own picker")
    theirs.Open(dampen)
    theirs.stage.Stratholme = true
    local buffyBefore = B.Get("dampenInstances").Stratholme
    theirs.Save()
    H.eq(s.store.dampenInstances.Stratholme, true, "its Save writes its store")
    -- A host may wrap picker.Save: the Save button calls it through the table (priestly #165).
    local wrapped, realSave = 0, theirs.Save
    theirs.Save = function(...) wrapped = wrapped + 1; return realSave(...) end
    theirs.Open(dampen)
    theirs.saveButton:GetScript("OnClick")(theirs.saveButton)
    theirs.Save = realSave
    H.eq(wrapped, 1, "the Save button calls a host's wrap of picker.Save")
    H.eq(B.Get("dampenInstances").Stratholme, buffyBefore, "and not Buffy's")
    H.openSettings("Buffs")
    H.eq(page:IsShown(), false, "Buffy's sheet shown, the standalone's hidden")
    buffyPicker.Open(defOf(B, "dampen"))
    buffyPicker.search:GetScript("OnEscapePressed")(buffyPicker.search)
    H.eq(buffyPicker.frame:IsShown(), false, "Buffy's search Escape closes its own")
end

-- ─── The picker first built in combat (#121) ────────────────────────────────
-- Options opens in combat, and the page builds its picker then: nothing in that build may
-- need the game menu's Escape or a protected call.

do
    local B = H.load("PRIEST")
    WoW.combat = true
    H.openSettings("Buffs")
    local page = B.Options.pages.Buffs
    local picker = page.picker
    H.check(picker ~= nil, "in combat: the Priest's picker builds")
    local shadow = defOf(B, "shadow")
    local writes = {}
    local realSet = B.SetInstance
    B.SetInstance = function(id, key, on) writes[#writes + 1] = id .. ":" .. key; realSet(id, key, on) end
    picker.Open(shadow)
    H.check(picker.frame:IsShown(), "it opens in combat")
    local key = B.class.instances[1].key
    picker.stage[key] = not picker.stage[key]
    picker.cancelButton:GetScript("OnClick")(picker.cancelButton)
    H.eq(picker.stage, nil, "Cancel discards in combat")
    picker.Open(shadow)
    picker.stage[key] = not picker.stage[key]
    picker.search:GetScript("OnEscapePressed")(picker.search)
    H.eq(picker.frame:IsShown(), false, "the search box's Escape closes it in combat")
    H.eq(#writes, 0, "nothing written")
    B.SetInstance = realSet
    WoW.combat = false
end

H.done("class sheet")
