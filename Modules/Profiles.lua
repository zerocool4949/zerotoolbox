local ADDON_NAME, ns = ...
local PROFILE_LIMIT = 30
local DEFAULT_PROFILE = "__default"
local EXPORT_PREFIX = "AddonProfil:1:" -- old addon name, kept so existing export strings still import

local AP = {}
ns.Profiles = AP

local AddOns = C_AddOns or {}
local EnableAddOn = AddOns.EnableAddOn or EnableAddOn
local DisableAddOn = AddOns.DisableAddOn or DisableAddOn
local GetNumAddOns = AddOns.GetNumAddOns or GetNumAddOns
local GetAddOnInfo = AddOns.GetAddOnInfo or GetAddOnInfo
local IsAddOnLoaded = AddOns.IsAddOnLoaded or IsAddOnLoaded

local function GetAddOnMetadata(name, tag)
    local api = AddOns.GetAddOnMetadata or _G.GetAddOnMetadata
    if not api then return end

    local ok, value = pcall(api, name, tag)
    if ok then return value end
end

local function GetAddOnEnableState(character, name)
    if AddOns.GetAddOnEnableState then
        return AddOns.GetAddOnEnableState(name, character)
    end

    return _G.GetAddOnEnableState(character, name)
end

local function PlayerKey()
    if UnitGUID then
        return UnitGUID("player")
    end
end

local function AddonName(index)
    local name = GetAddOnInfo(index)
    return name
end

local function EachAddonName()
    local i = 0
    local total = GetNumAddOns()
    return function()
        i = i + 1
        while i <= total do
            local name = AddonName(i)
            if name then return name end
            i = i + 1
        end
    end
end

local function IsProtectedAddon(name)
    return name == ADDON_NAME or GetAddOnMetadata(name, "X-Protected") == "true"
end

AP.EachAddonName = EachAddonName
AP.IsProtectedAddon = IsProtectedAddon

local function FilterProtected(list)
    local result = {}
    for _, name in ipairs(list) do
        if not IsProtectedAddon(name) then
            table.insert(result, name)
        end
    end
    return result
end

local function SetsEqual(a, b)
    if #a ~= #b then return false end

    local lookup = {}
    for _, name in ipairs(a) do
        lookup[name] = true
    end

    for _, name in ipairs(b) do
        if not lookup[name] then return false end
    end

    return true
end

local function ShortProfileLabel(name)
    name = tostring(name or "")
    if #name <= 18 then
        return name
    end

    return name:sub(1, 17) .. "..."
end

local function CountSavedProfiles(data)
    local count = 0
    for i = 1, PROFILE_LIMIT do
        if data.AddonSet[i] then
            count = count + 1
        end
    end
    return count
end

local function ShouldShowDefaultProfile(data)
    return not data.hideDefaultProfile or CountSavedProfiles(data) == 0
end

local function HexEncode(value)
    return (tostring(value or ""):gsub(".", function(char)
        return string.format("%02X", string.byte(char))
    end))
end

local function HexDecode(value)
    if type(value) ~= "string" or (#value % 2) ~= 0 or value:find("[^0-9A-Fa-f]") then
        return
    end

    local decoded = {}
    for i = 1, #value, 2 do
        decoded[#decoded + 1] = string.char(tonumber(value:sub(i, i + 1), 16))
    end
    return table.concat(decoded)
end

local function AddPayloadField(fields, value)
    value = tostring(value or "")
    fields[#fields + 1] = tostring(#value)
    fields[#fields + 1] = ":"
    fields[#fields + 1] = value
end

local function ReadPayloadField(payload, index)
    local lengthEnd = payload:find(":", index, true)
    if not lengthEnd then return end

    local length = tonumber(payload:sub(index, lengthEnd - 1))
    if not length or length < 0 then return end

    local valueStart = lengthEnd + 1
    local valueEnd = valueStart + length - 1
    if valueEnd > #payload then return end

    return payload:sub(valueStart, valueEnd), valueEnd + 1
end

local function EncodeProfileExport(name, addons)
    local fields = {}
    AddPayloadField(fields, name)
    for _, addonName in ipairs(addons) do
        AddPayloadField(fields, addonName)
    end
    return EXPORT_PREFIX .. HexEncode(table.concat(fields))
end

local function DecodeProfileExport(text)
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text:sub(1, #EXPORT_PREFIX) ~= EXPORT_PREFIX then
        return
    end

    local payload = HexDecode(text:sub(#EXPORT_PREFIX + 1))
    if not payload then return end

    local name, index = ReadPayloadField(payload, 1)
    if not name then return end

    local addons = {}
    while index <= #payload do
        local addonName
        addonName, index = ReadPayloadField(payload, index)
        if not addonName then return end
        addons[#addons + 1] = addonName
    end

    return name, addons
end

local function RefreshAddonList()
    if AddonList_Update then
        AddonList_Update()
    elseif _G.AddonList and _G.AddonList:IsShown() then
        _G.AddonList:Hide()
        _G.AddonList:Show()
    end
end

function AP:Print(message)
    ns.Print(message)
end

function AP:EnsureData()
    local data = ns.DB("profiles")
    data.AddonSet = data.AddonSet or {}
    return data
end

function AP:GetProfileName(profile)
    if profile == DEFAULT_PROFILE then
        return "Default"
    end

    local data = self:EnsureData()
    local set = data.AddonSet and data.AddonSet[profile]
    return set and set.name or ("Profile " .. tostring(profile))
end

function AP:CaptureEnabledAddons()
    local enabled = {}
    local character = PlayerKey()

    for name in EachAddonName() do
        if GetAddOnEnableState(character, name) > 0 then
            table.insert(enabled, name)
        end
    end

    return enabled
end

function AP:CaptureDefault()
    if not self.defaultSet then
        self.defaultSet = self:CaptureEnabledAddons()
    end
end

-- Determines the active profile by comparing currently-enabled addons
-- against saved sets. A stored active profile is preferred so a loaded
-- profile does not get hidden by the freshly captured Default after reload.
function AP:GetActiveProfile()
    local current = FilterProtected(self:CaptureEnabledAddons())
    local data = self:EnsureData()
    local stored = data.activeProfile
    local showDefault = ShouldShowDefaultProfile(data)

    if stored == DEFAULT_PROFILE and showDefault then
        if data.reloadRequired or (self.defaultSet and SetsEqual(current, FilterProtected(self.defaultSet))) then
            return DEFAULT_PROFILE
        end
    elseif stored and data.AddonSet[stored] then
        if data.reloadRequired or SetsEqual(current, data.AddonSet[stored]) then
            return stored
        end
    end

    for i = 1, PROFILE_LIMIT do
        local set = data.AddonSet[i]
        if set and SetsEqual(current, set) then
            data.activeProfile = i
            return i
        end
    end

    if showDefault and self.defaultSet and SetsEqual(current, FilterProtected(self.defaultSet)) then
        data.activeProfile = DEFAULT_PROFILE
        return DEFAULT_PROFILE
    end

    data.activeProfile = nil
end

function AP:GetActiveProfileName()
    local active = self:GetActiveProfile()
    return active and self:GetProfileName(active) or "Custom"
end

function AP:FindNextProfileSlot()
    local data = self:EnsureData()

    for i = 1, PROFILE_LIMIT do
        if not data.AddonSet[i] then
            return i
        end
    end
end

function AP:GetSavedProfiles()
    local data = self:EnsureData()
    local slots = {}
    for i = 1, PROFILE_LIMIT do
        if data.AddonSet[i] then
            slots[#slots + 1] = i
        end
    end
    return slots
end

function AP:GetProfileAddons(profile)
    if profile == DEFAULT_PROFILE then
        return self.defaultSet
    end

    local data = self:EnsureData()
    return data.AddonSet and data.AddonSet[profile]
end

function AP:SaveProfile(profile, name)
    local data = self:EnsureData()
    local profileName = name or self:GetProfileName(profile)
    data.AddonSet[profile] = {}

    for _, addonName in ipairs(self:CaptureEnabledAddons()) do
        if addonName ~= ADDON_NAME and not IsProtectedAddon(addonName) then
            table.insert(data.AddonSet[profile], addonName)
        end
    end

    data.AddonSet[profile].name = profileName
    self:Print(("Profile [%s] saved."):format(data.AddonSet[profile].name))
    self:UpdateButtonLabel()
end

function AP:CreateProfile(name)
    local profile = self:FindNextProfileSlot()
    if not profile then
        self:Print("No free profile slots.")
        return
    end

    local profileName = name and name:match("%S") and name or ("Profile " .. profile)
    self:SaveProfile(profile, profileName)
    CloseDropDownMenus(1)
end

function AP:DeleteProfile(profile)
    local data = self:EnsureData()
    local name = self:GetProfileName(profile)

    if profile == DEFAULT_PROFILE then
        if CountSavedProfiles(data) == 0 then
            self:Print("Default cannot be deleted until another profile exists.")
            return
        end

        data.hideDefaultProfile = true
        if data.activeProfile == DEFAULT_PROFILE then
            data.activeProfile = nil
        end
        self:Print("Profile [Default] deleted.")
        CloseDropDownMenus(1)
        self:UpdateButtonLabel()
        return
    end

    data.AddonSet[profile] = nil
    if data.activeProfile == profile then
        data.activeProfile = nil
    end
    self:Print(("Profile [%s] deleted."):format(name))
    CloseDropDownMenus(1)
    self:UpdateButtonLabel()
end

function AP:ApplyProfile(profile)
    local source
    local data = self:EnsureData()
    if profile == DEFAULT_PROFILE then
        source = self.defaultSet or {}
    else
        source = data.AddonSet and data.AddonSet[profile]
    end

    if not source then return end

    local enabled = {}
    for _, addonName in ipairs(source) do
        enabled[addonName] = true
    end

    local character = PlayerKey()
    for name in EachAddonName() do
        if not IsProtectedAddon(name) then
            if enabled[name] then
                EnableAddOn(name, character)
            else
                DisableAddOn(name, character)
            end
        end
    end

    EnableAddOn(ADDON_NAME, character)
    data.activeProfile = profile
    data.reloadRequired = true
    StaticPopup_Show("ZEROTOOLBOX_RELOAD")
    RefreshAddonList()
    self:UpdateButtonLabel()
end

function AP:ShowCreateDialog()
    StaticPopup_Show("ZEROTOOLBOX_CREATE")
end

function AP:ShowCopyDialog(profile)
    self.copyTarget = profile
    StaticPopup_Show("ZEROTOOLBOX_COPY", self:GetProfileName(profile))
end

function AP:ShowImportDialog()
    StaticPopup_Show("ZEROTOOLBOX_IMPORT")
end

function AP:ShowExportDialog(profile)
    local source = self:GetProfileAddons(profile)
    if not source then
        self:Print("Profile not found.")
        return
    end

    self.exportText = EncodeProfileExport(self:GetProfileName(profile), FilterProtected(source))
    StaticPopup_Show("ZEROTOOLBOX_EXPORT", self:GetProfileName(profile))
end

function AP:ImportProfile(text)
    local name, addons = DecodeProfileExport(text)
    if not name then
        self:Print("Invalid profile export string.")
        return false
    end

    local profile = self:FindNextProfileSlot()
    if not profile then
        self:Print("No free profile slots.")
        return false
    end

    local data = self:EnsureData()
    data.AddonSet[profile] = {}
    for _, addonName in ipairs(addons) do
        if addonName ~= ADDON_NAME and not IsProtectedAddon(addonName) then
            table.insert(data.AddonSet[profile], addonName)
        end
    end

    data.AddonSet[profile].name = name:match("%S") and name or ("Imported Profile " .. profile)
    self:Print(("Profile [%s] imported."):format(data.AddonSet[profile].name))
    CloseDropDownMenus(1)
    self:UpdateButtonLabel()
    return true
end

local function AddMenuItem(level, text, opts)
    local info = UIDropDownMenu_CreateInfo()
    info.text = text
    if opts then
        for key, value in pairs(opts) do
            info[key] = value
        end
    end

    if info.checked == nil and not info.keepShownOnClick then
        info.notCheckable = 1
    end

    UIDropDownMenu_AddButton(info, level)
end

function AP:PopulateProfilesMenu(level)
    if level == 1 then
        local data = self:EnsureData()
        local active = self:GetActiveProfile()
        AddMenuItem(level, "Active: " .. (active and self:GetProfileName(active) or "Custom"), { isTitle = 1 })
        AddMenuItem(level, "New Profile", { func = function() AP:ShowCreateDialog() end })
        AddMenuItem(level, "Import Profile", { func = function() AP:ShowImportDialog() end })
        if ShouldShowDefaultProfile(data) then
            AddMenuItem(level, "Default", {
                func = function() AP:ApplyProfile(DEFAULT_PROFILE) end,
                checked = active == DEFAULT_PROFILE,
                isNotRadio = 1,
            })
        end

        for i = 1, PROFILE_LIMIT do
            if data.AddonSet[i] then
                local profile = i
                AddMenuItem(level, self:GetProfileName(i), {
                    func = function() AP:ApplyProfile(profile) end,
                    checked = active == i,
                    isNotRadio = 1,
                })
            end
        end

        AddMenuItem(level, "Profile Options", { isTitle = 1 })
        if ShouldShowDefaultProfile(data) and CountSavedProfiles(data) > 0 then
            AddMenuItem(level, "Default Options", {
                value = DEFAULT_PROFILE,
                hasArrow = 1,
            })
        end

        for i = 1, PROFILE_LIMIT do
            if data.AddonSet[i] then
                AddMenuItem(level, self:GetProfileName(i) .. " Options", {
                    value = i,
                    hasArrow = 1,
                })
            end
        end

        return
    end

    if level == 2 then
        local profile = UIDROPDOWNMENU_MENU_VALUE
        AddMenuItem(level, self:GetProfileName(profile), { isTitle = 1 })

        if profile ~= DEFAULT_PROFILE then
            AddMenuItem(level, "Edit Addons", { func = function()
                CloseDropDownMenus(1)
                AP:ShowEditor(profile)
            end })
            AddMenuItem(level, "Save Current Addons Here", { func = function() AP:ShowCopyDialog(profile) end })
            AddMenuItem(level, "Export Profile", { func = function() AP:ShowExportDialog(profile) end })
            AddMenuItem(level, "Delete", { func = function() AP:DeleteProfile(profile) end })
        elseif CountSavedProfiles(self:EnsureData()) > 0 then
            AddMenuItem(level, "Export Profile", { func = function() AP:ShowExportDialog(profile) end })
            AddMenuItem(level, "Delete", { func = function() AP:DeleteProfile(profile) end })
        end
    end
end

function AP:ToggleProfilesMenu(button)
    if not self.dropDownFrame then
        self.dropDownFrame = CreateFrame("Frame", "ZeroToolBoxProfilesDropDown", nil, "UIDropDownMenuTemplate")
        UIDropDownMenu_Initialize(self.dropDownFrame, function(_, level)
            AP:PopulateProfilesMenu(level)
        end, "MENU")
    end

    ToggleDropDownMenu(1, nil, self.dropDownFrame, button, 0, 0)
end

function AP:UpdateButtonLabel()
    local button = _G.ZeroToolBoxProfilesButton
    if not button then return end

    button:SetText("Profile: " .. ShortProfileLabel(self:GetActiveProfileName()))

    local fontString = button:GetFontString()
    local width = fontString and (fontString:GetStringWidth() + 30) or 90
    button:SetWidth(math.max(90, width))
end

function AP:AttachButton()
    local parent = _G.AddonList
    if not parent then return end

    local button = _G.ZeroToolBoxProfilesButton
    if not button then
        button = CreateFrame("Button", "ZeroToolBoxProfilesButton", parent, "UIPanelButtonTemplate")
        button:SetText("Profiles")
        button:SetSize(90, 22)
        button:SetScript("OnClick", function(self)
            AP:ToggleProfilesMenu(self)
        end)
    end

    button:SetParent(parent)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, -6)
    button:SetFrameStrata("DIALOG")
    button:SetFrameLevel((parent:GetFrameLevel() or 0) + 100)
    button:Raise()
    button:Show()
    self:UpdateButtonLabel()

    if not parent.zeroToolBoxHooked then
        parent:HookScript("OnShow", function()
            AP:AttachButton()
        end)
        parent.zeroToolBoxHooked = true
    end
end

StaticPopupDialogs["ZEROTOOLBOX_RELOAD"] = {
    text = "Reload UI to apply addon profile changes?",
    button1 = "Reload UI",
    button2 = "Later",
    OnAccept = function()
        ReloadUI()
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

StaticPopupDialogs["ZEROTOOLBOX_CREATE"] = {
    text = "New profile name:",
    button1 = "Create",
    button2 = "Cancel",
    hasEditBox = 1,
    OnAccept = function(self)
        local editBox = self.editBox or self.EditBox
        AP:CreateProfile(editBox:GetText())
    end,
    OnShow = function(self)
        local editBox = self.editBox or self.EditBox
        editBox:SetText("")
        editBox:SetFocus()
    end,
    EditBoxOnEnterPressed = function(self)
        AP:CreateProfile(self:GetText())
        self:GetParent():Hide()
    end,
    EditBoxOnEscapePressed = function(self)
        self:GetParent():Hide()
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

StaticPopupDialogs["ZEROTOOLBOX_COPY"] = {
    text = "Save current addon selection to [%s]?",
    button1 = "Save",
    button2 = "Cancel",
    OnAccept = function()
        if AP.copyTarget then
            AP:SaveProfile(AP.copyTarget)
            AP.copyTarget = nil
        end
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

StaticPopupDialogs["ZEROTOOLBOX_EXPORT"] = {
    text = "Copy export string for [%s]:",
    button1 = "Close",
    hasEditBox = 1,
    OnShow = function(self)
        local editBox = self.editBox or self.EditBox
        editBox:SetMaxLetters(99999)
        editBox:SetText(AP.exportText or "")
        editBox:SetFocus()
        editBox:HighlightText()
    end,
    EditBoxOnEscapePressed = function(self)
        self:GetParent():Hide()
    end,
    OnHide = function()
        AP.exportText = nil
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

StaticPopupDialogs["ZEROTOOLBOX_IMPORT"] = {
    text = "Paste profile export string:",
    button1 = "Import",
    button2 = "Cancel",
    hasEditBox = 1,
    OnAccept = function(self)
        local editBox = self.editBox or self.EditBox
        AP:ImportProfile(editBox:GetText())
    end,
    OnShow = function(self)
        local editBox = self.editBox or self.EditBox
        editBox:SetMaxLetters(99999)
        editBox:SetText("")
        editBox:SetFocus()
    end,
    EditBoxOnEnterPressed = function(self)
        if AP:ImportProfile(self:GetText()) then
            self:GetParent():Hide()
        end
    end,
    EditBoxOnEscapePressed = function(self)
        self:GetParent():Hide()
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

SLASH_ADDONPROFIL1 = "/addonprofil"
SLASH_ADDONPROFIL2 = "/ap"
SlashCmdList["ADDONPROFIL"] = function()
    AP:AttachButton()
    if _G.AddonList and not _G.AddonList:IsShown() then
        ShowUIPanel(_G.AddonList)
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name ~= ADDON_NAME then
        AP:AttachButton()
        return
    end

    local data = AP:EnsureData()
    AP:CaptureDefault()
    AP:AttachButton()

    if data.reloadRequired and IsAddOnLoaded and IsAddOnLoaded(ADDON_NAME) then
        data.reloadRequired = nil
    end
end)
