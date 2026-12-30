local _, ns = ...

local category

function ns.OpenOptions()
    Settings.OpenToCategory(category:GetID())
end

local function CreateOptions()
    local layout
    category, layout = Settings.RegisterVerticalLayoutCategory("aZeroToolBox " .. ns.LOGO)

    local function Checkbox(key, name, tooltip, get, set)
        local setting = Settings.RegisterProxySetting(category, "ZeroToolBox_" .. key,
            Settings.VarType.Boolean, name, true, get, set)
        Settings.CreateCheckbox(category, setting, tooltip)
    end

    local function ModuleCheckbox(module, name, tooltip)
        Checkbox(module, name, tooltip,
            function() return ns.IsOn(module) end,
            function(on) ns.SetOn(module, on) end)
    end

    local function Header(name)
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(name))
    end

    local function Button(name, text, onClick, tooltip)
        layout:AddInitializer(CreateSettingsButtonInitializer(name, text, onClick, tooltip, true))
    end

    Header("Stealth effect")
    ModuleCheckbox("stealth", "Enable stealth effect", "Darkens the screen edges while you are stealthed.")

    local intensity = Settings.RegisterProxySetting(category, "ZeroToolBox_intensity",
        Settings.VarType.Number, "Strength", ns.Stealth.DEFAULT_INTENSITY,
        function() return ns.DB("stealth").intensity end,
        function(value) ns.Stealth.SetIntensity(math.floor(value * 100 + 0.5) / 100) end)
    local sliderOptions = Settings.CreateSliderOptions(0, 1, 0.05)
    sliderOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
        return ("%d%%"):format(value * 100 + 0.5)
    end)
    Settings.CreateSlider(category, intensity, sliderOptions, "How dark the screen edges get.")
    Button("Preview", "Show / Hide", ns.Stealth.TogglePreview, "Shows the effect without stealthing. Click again to hide it.")

    Header("Copy Name-Realm")
    ModuleCheckbox("copy", "Enable Copy Name-Realm", "Adds Copy Name-Realm to the right-click menu of players.")
    Checkbox("closeOnCopy", "Close after copy", "Closes the copy window once you press CTRL+C.",
        function() return not ns.DB("copy").keepOpen end,
        function(on) ns.DB("copy").keepOpen = not on or nil end)

    Header("Addon profiles")
    Button("Profiles", "Open AddOns list", function()
        HideUIPanel(SettingsPanel)
        SlashCmdList.ADDONPROFIL()
    end, "Load, save, import or export profiles with the button at the top left of the AddOns list.")

    Button("Edit profiles", "Edit", function()
        HideUIPanel(SettingsPanel)
        ns.Profiles:ShowEditor()
    end, "Shows which addons of a profile are no longer installed and which ones are not in it, and lets you change them.")

    Settings.RegisterAddOnCategory(category)
end

-- Runs after the other modules' ADDON_LOADED, so their saved settings are ready
local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", CreateOptions)
