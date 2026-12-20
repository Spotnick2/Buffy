-- The assertions are WowTestKit's (check / eq / done, globals the kit defines),
-- at the commit and build tests/kit.pin names. The kit is loaded here, so a
-- test that never loads the addon (test_manifest) has them too; LibGroupBuffs'
-- shared stub loads it again on every H.load, which the kit takes as
-- Kit.freshClient(): a fresh mock client, the pass/fail counts kept.
-- H.check / H.eq / H.done keep their names, so no test changes. The kit's
-- print goes to WoW.chat, not the terminal: done() writes the result line.
dofile("tests/kit.lua")
local H = {}
local library = os.getenv("LIBGROUPBUFFS") or "../LibGroupBuffs"
local glass = os.getenv("LIBGLASS") or "../LibGlass"
local function read(path)
    local f = assert(io.open(path, "rb"), path)
    local s = f:read("*a"):gsub("\r\n", "\n"); f:close(); return s
end
H.read = read
function H.check(ok, msg) check(ok, msg or "assertion") end
function H.eq(a, b, msg) eq(a, b, msg or "values") end
function H.near(a, b, msg) H.check(type(a) == "number" and math.abs(a-b)<0.0001, msg) end
-- The client passes every file of one addon the same two values: its folder name
-- and one private table, a different one per addon (embedded libraries included).
-- Family/ files rely on that table (docs/FAMILY.md), so a load gets one `ns`.
local function xml(root, path, ns)
    local dir = path:match("^(.*/)") or ""
    local s = read(root .. "/" .. path):gsub("<!%-%-.-%-%->", "")
    for tag, file in s:gmatch('<(%a+)%s+file="([^"]+)"') do
        local p = dir .. file:gsub("\\", "/")
        if tag == "Include" then xml(root, p, ns)
        elseif tag == "Script" then assert(loadfile(root .. "/" .. p))("Buffy", ns) end
    end
end
-- The parts of Blizzard's Settings panel and templates the options pages use (#116), from
-- wow-ui-source, branch forever, 1.60.1 (71346). The library's stub has only the category
-- registration and OpenToCategory (wow_stubs.lua:738); these extend it.
-- - SettingsPanel: DisplayLayout (Blizzard_SettingsPanel.lua:933) parents a canvas to the
--   SettingsCanvas and shows it; ClearCurrentCategoryCanvas (:918) detaches and hides the
--   outgoing one; SelectCategory (:841) switches in place; OpenToCategory (:313) opens the
--   panel first, whose Open wipes the pending changes (:305-326, :587-590): counted in
--   WoW.settings.wipes.
-- - MinimalSliderWithSteppersTemplate (Blizzard_SharedXML/Shared/Slider/MinimalSlider.lua,
--   MinimalSliderTemplates.xml:34): .Slider, .Back, .Forward and the mixin's Init (:126, steps
--   are intervals), SetEnabled (:185), SetValue (:202) and RegisterCallback (CallbackRegistry.lua
--   :112, the callback gets owner, value).
-- - WowStyle1DropdownTemplate (Blizzard_Menu/Mainline/MenuTemplates.xml:3, DropdownButtonMixin,
--   DropdownButton.lua:237 SetupMenu, :255 GenerateMenu): the generator runs on a description
--   that records its radios; H.choices / H.pick read and click them.
-- Mixin methods are set on the frame itself, as a mixin's are, so the methods check sees only
-- the widget API they call.
local function installSettings()
    local S = { categories = {}, wipes = 0, selected = {} }
    WoW.settings = S
    SettingsPanel = CreateFrame("Frame", "SettingsPanel", UIParent)
    SettingsPanel:Hide()
    local canvas = CreateFrame("Frame", nil, SettingsPanel)
    local function display(cat)
        if S.current == cat then return end
        local old = S.current and S.current.frame
        if old then old:SetParent(nil); old:ClearAllPoints(); old:Hide() end
        S.current = cat
        if cat and cat.frame then
            cat.frame:SetParent(canvas)
            cat.frame:ClearAllPoints()
            cat.frame:SetAllPoints(canvas)
            cat.frame:Show()
        end
    end
    local function register(frame, name, parent)
        local id = 100 + #S.categories
        local cat = { frame = frame, name = name, parent = parent, GetID = function() return id end }
        S.categories[#S.categories + 1] = cat
        S[name] = cat
        return cat
    end
    Settings.RegisterCanvasLayoutCategory = function(frame, name) return register(frame, name) end
    Settings.RegisterCanvasLayoutSubcategory = function(parent, frame, name) return register(frame, name, parent) end
    Settings.OpenToCategory = function(id)
        WoW.settingsOpenedTo = id
        S.wipes = S.wipes + 1
        SettingsPanel:Show()
        for _, cat in ipairs(S.categories) do if cat:GetID() == id then display(cat) end end
    end
    rawset(SettingsPanel, "SelectCategory", function(_, cat)
        S.selected[#S.selected + 1] = cat
        display(cat)
    end)
    -- The game menu's Escape registry (Blizzard_GameMenuEsc.lua:76-107) is present, as in the
    -- client, and refuses: an addon that registers there taints every Escape after it
    -- (SpellStopCasting, SpellStopTargeting and ClearTarget forbidden, #121). Kept, not removed,
    -- so a registration behind a rawget guard still fails a test instead of being skipped.
    GameMenuEscPriority = { Dialog = 1, Menu = 2, Casting = 4, FrameworkPre = 5, Framework = 6,
        FrameworkPost = 7, AddOn = 8, AddOnPost = 9, AddOnPost2 = 10, World = 11 }
    RegisterGameMenuEscHandler = function()
        error("Buffy must not register a game-menu Escape handler (#121)", 2)
    end
    MinimalSliderWithSteppersMixin = { Event = { OnValueChanged = "OnValueChanged" } }
    WoW.templates.MinimalSliderWithSteppersTemplate = function(w)
        w.Slider = CreateFrame("Slider", nil, w, "MinimalSliderTemplate")
        w.Back, w.Forward = CreateFrame("Button", nil, w), CreateFrame("Button", nil, w)
        local callbacks = {}
        rawset(w, "RegisterCallback", function(_, event, fn, owner) callbacks[event] = { fn, owner } end)
        rawset(w, "Init", function(self, value, lo, hi, steps)
            self.Slider:SetMinMaxValues(lo, hi)
            self.Slider:SetValueStep((hi - lo) / steps)
            self.Slider:SetValue(value)
            self.steps = steps
            self.Slider:SetScript("OnValueChanged", function(_, v)
                local c = callbacks.OnValueChanged
                if c then c[1](c[2], v) end
            end)
        end)
        rawset(w, "SetEnabled", function(self, on)
            self.sliderEnabled = on
            self.Slider:SetEnabled(on); self.Back:SetEnabled(on); self.Forward:SetEnabled(on)
        end)
        rawset(w, "SetValue", function(self, v) self.Slider:SetValue(v) end)
    end
    WoW.templates.WowStyle1DropdownTemplate = function(w)
        -- The template's own hover handlers (ButtonStateBehaviorMixin's OnEnter / OnLeave set and
        -- clear `over`, which drives the arrow's atlas), so a test sees whether they're kept.
        w:SetScript("OnEnter", function(self) self.over = true end)
        w:SetScript("OnLeave", function(self) self.over = false end)
        rawset(w, "SetupMenu", function(self, gen)
            self.menuGenerator = gen
            if self:IsShown() then self:GenerateMenu() end
        end)
        rawset(w, "GenerateMenu", function(self)
            local root = { radios = {} }
            function root:CreateRadio(text, isSelected, setSelected)
                self.radios[#self.radios + 1] = { text = text, isSelected = isSelected, setSelected = setSelected }
            end
            self.menuGenerator(self, root)
            self.menu = root
            self.generated = (self.generated or 0) + 1
            for _, r in ipairs(root.radios) do if r.isSelected() then self.selectedText = r.text end end
        end)
    end
end

-- The Settings page a name names, shown as the panel shows it (another one hides). The name is
-- Buffy's own key for the page ("Buffy", "Buffs", "Window"), else a category's display name: the
-- class sheet is shown as "<Class> buffs" (#116, step 2).
function H.openSettings(name)
    SettingsPanel:Show()
    local cats = Buffy and Buffy.Options and Buffy.Options.categories
    SettingsPanel:SelectCategory(cats and cats[name] or WoW.settings[name])
    WoW.flushTimers()
end
function H.closeSettings() SettingsPanel:Hide() end
-- A dropdown's radios, as { text = selected } and in order; H.pick clicks one by its text.
function H.choices(dd)
    dd:GenerateMenu()
    local list = {}
    for _, r in ipairs(dd.menu.radios) do list[#list + 1] = r.text end
    return list, dd.selectedText
end
function H.pick(dd, text)
    dd:GenerateMenu()
    for _, r in ipairs(dd.menu.radios) do if r.text == text then r.setSelected(); dd:GenerateMenu(); return true end end
    return false
end
-- A stepper slider moved by the player.
function H.slide(s, v) s.Slider:SetValue(v) end

function H.load(class, suite, beforeLogin)
    dofile(library .. "/tests/wow_stubs.lua")
    WoW.allowGlobal("Buffy", "BuffyDB", "BuffyAccountDB", "SLASH_BUFFY1", "GlassUI")
    -- Confirmed in Forever 1.60.1.70532's method dump; the shared stub covers the window only.
    WoW.allowMethod("SetNormalTexture", "SetPushedTexture", "SetHighlightTexture", "SetCheckedTexture", "EnableKeyboard")
    WoW.SetPlayerDefaults({ class = class or "PRIEST", name = "Buffy Test", level = 60 })
    WoW.reset()
    -- WowTestKit #158: the kit has no geterrorhandler. The client's reports the error and the
    -- caller goes on; here it is recorded in H.handled.
    WoW.allowGlobal("geterrorhandler")
    H.handled = {}
    geterrorhandler = function() return function(e) H.handled[#H.handled + 1] = e end end
    installSettings()
    Buffy, LibStub, BuffyDB, BuffyAccountDB = nil, nil, nil, nil
    GlassUI = suite and { Suite = suite } or nil
    local ns = {}
    H.ns = ns
    xml(glass, "LibGlass-1.0.xml", ns)
    xml(library, "LibGroupBuffs-1.0.xml", ns)
    for line in read("Buffy.toc"):gmatch("[^\n]+") do
        if line:match("^[^#].*%.lua$") then assert(loadfile(line))("Buffy", ns) end
    end
    if beforeLogin then beforeLogin() end
    WoW.dispatch("ADDON_LOADED", "Buffy")
    if Buffy.class then
        for _, d in ipairs(Buffy.class.defs) do
            WoW.Know(d.snglID, d.sngl)
            if d.grpID then WoW.DefineSpell(d.grpID, d.grp) end
        end
    end
    WoW.dispatch("PLAYER_LOGIN")
    WoW.flushTimers()
    return Buffy
end
-- "<name>: N passed, M failed", after the kit's own two checks (no stray "|"
-- in any printed line, no blocked operation on a secret swallowed by a pcall).
-- Exits with the result.
function H.done(name) done(name) end
return H
