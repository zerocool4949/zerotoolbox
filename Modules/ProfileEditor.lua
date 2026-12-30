local _, ns = ...
local AP = ns.Profiles

local ROW_HEIGHT = 22
local MISSING, OUTSIDE, INCLUDED = 1, 2, 3 -- also the order in the list

local editor
local profile -- slot of the profile being edited
local rows = {}

local function FindAddon(set, name)
    for i, addonName in ipairs(set) do
        if addonName == name then return i end
    end
end

local function SetIncluded(name, included)
    local set = AP:GetProfileAddons(profile)
    local index = FindAddon(set, name)
    if included and not index then
        table.insert(set, name)
    elseif not included and index then
        table.remove(set, index)
    end
end

-- Rows keep the state they had when the list was built, so a change stays visible and can be undone
local function BuildRows()
    local set = AP:GetProfileAddons(profile)
    local installed = {}
    rows = {}
    for name in AP.EachAddonName() do
        installed[name] = true
        if not AP.IsProtectedAddon(name) then
            rows[#rows + 1] = { name = name, state = FindAddon(set, name) and INCLUDED or OUTSIDE }
        end
    end
    for _, name in ipairs(set) do
        if not installed[name] then
            rows[#rows + 1] = { name = name, state = MISSING }
        end
    end
    table.sort(rows, function(a, b)
        if a.state ~= b.state then return a.state < b.state end
        return a.name:lower() < b.name:lower()
    end)
end

local function StatusText(row, included)
    if row.state == OUTSIDE then
        return included and "|cff40ff40added|r" or "|cffffd100not in profile|r"
    elseif not included then
        return "|cffff8040removed|r"
    end
    return row.state == MISSING and "|cffff4040not installed|r" or ""
end

local function UpdateSummary()
    local set = AP:GetProfileAddons(profile)
    local missing, outside = 0, 0
    for _, row in ipairs(rows) do
        local included = FindAddon(set, row.name)
        if row.state == MISSING then
            if included then missing = missing + 1 end
        elseif not included then
            outside = outside + 1
        end
    end
    editor.summary:SetText(("%d in profile, |cffff4040%d not installed|r, |cffffd100%d installed but not in profile|r")
        :format(#set, missing, outside))
    editor.removeMissing:SetEnabled(missing > 0)
end

local function UpdateRow(frame)
    local row = frame.row
    local included = FindAddon(AP:GetProfileAddons(profile), row.name) ~= nil
    frame.check:SetChecked(included)
    frame.name:SetText(row.name)
    frame.status:SetText(StatusText(row, included))
end

local function Changed()
    editor.list:ForEachFrame(UpdateRow)
    UpdateSummary()
    AP:UpdateButtonLabel()
end

local function InitRow(frame, row)
    if not frame.check then
        frame.check = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
        frame.check:SetSize(ROW_HEIGHT, ROW_HEIGHT)
        frame.check:SetPoint("LEFT", 2, 0)
        frame.check:EnableMouse(false) -- the whole row is clickable
        frame.status = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        frame.status:SetPoint("RIGHT", -6, 0)
        frame.name = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        frame.name:SetPoint("LEFT", frame.check, "RIGHT", 4, 0)
        frame.name:SetPoint("RIGHT", frame.status, "LEFT", -6, 0)
        frame.name:SetJustifyH("LEFT")
        frame.name:SetWordWrap(false)
        frame:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        frame:SetScript("OnClick", function(self)
            SetIncluded(self.row.name, not self.check:GetChecked())
            Changed()
        end)
    end
    frame.row = row
    UpdateRow(frame)
end

local function ShowProfile(slot)
    profile = slot
    BuildRows()
    editor.list:SetDataProvider(CreateDataProvider(rows))
    editor.dropdown:GenerateMenu()
    UpdateSummary()
end

local function CreateEditor()
    local f = CreateFrame("Frame", "ZeroToolBoxProfileEditor", UIParent, "ButtonFrameTemplate")
    f:Hide()
    f:SetSize(460, 560)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(500) -- above the profile button in the AddOns list
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    ButtonFrameTemplate_HidePortrait(f)
    ButtonFrameTemplate_HideButtonBar(f)
    f.Inset:Hide()
    f:SetTitle(ns.LOGO .. " Edit addon profile")
    table.insert(UISpecialFrames, "ZeroToolBoxProfileEditor") -- closes with Escape

    f.dropdown = CreateFrame("DropdownButton", nil, f, "WowStyle1DropdownTemplate")
    f.dropdown:SetPoint("TOPLEFT", 18, -34)
    f.dropdown:SetWidth(200)
    f.dropdown:SetupMenu(function(_, root)
        for _, slot in ipairs(AP:GetSavedProfiles()) do
            root:CreateRadio(AP:GetProfileName(slot), function(s) return s == profile end, ShowProfile, slot)
        end
    end)

    f.removeMissing = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.removeMissing:SetSize(180, 24)
    f.removeMissing:SetPoint("TOPRIGHT", -14, -34)
    f.removeMissing:SetText("Remove not installed")
    f.removeMissing:SetScript("OnClick", function()
        for _, row in ipairs(rows) do
            if row.state == MISSING then SetIncluded(row.name, false) end
        end
        Changed()
    end)

    f.summary = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.summary:SetPoint("TOPLEFT", 20, -68)

    f.list = CreateFrame("Frame", nil, f, "WowScrollBoxList")
    f.list:SetPoint("TOPLEFT", 16, -88)
    f.list:SetPoint("BOTTOMRIGHT", -32, 34)
    local scrollBar = CreateFrame("EventFrame", nil, f, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", f.list, "TOPRIGHT", 6, 0)
    scrollBar:SetPoint("BOTTOMLEFT", f.list, "BOTTOMRIGHT", 6, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(ROW_HEIGHT)
    view:SetElementInitializer("Button", InitRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(f.list, scrollBar, view)

    local hint = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("BOTTOM", 0, 14)
    hint:SetText("Changes are saved right away. Load the profile to apply them.")

    editor = f
end

-- Opens the given profile, or else the active one, or else the first
function AP:ShowEditor(slot)
    local saved = self:GetSavedProfiles()
    if #saved == 0 then
        self:Print("No saved profile to edit. Create one with /ap first.")
        return
    end

    if not slot then
        local active = self:GetActiveProfile()
        slot = tContains(saved, active) and active or saved[1]
    end

    if not editor then CreateEditor() end
    ShowProfile(slot)
    editor:Show()
    editor:Raise()
end
