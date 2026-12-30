-- Idea from the addon JustStealth by Censure; written from scratch
local ADDON_NAME, ns = ...

local DEFAULT_INTENSITY = 0.25
local FADE_IN, FADE_OUT = 0.5, 0.3 -- seconds

local AURAS = {
    1784, 1856, 11327, 114018, 115191, 115192, 115193, 185313, -- Rogue
    5215, -- Druid
    66, 110959, 198158, -- Mage
    51753, 199483, -- Hunter
    58984, -- Night Elf
    206237,
}

local preview, queued
local target = 0

local overlay = CreateFrame("Frame", nil, UIParent)
overlay:SetFrameStrata("BACKGROUND")
overlay:SetAllPoints()
overlay:SetAlpha(0)
overlay:Hide()

local texture = overlay:CreateTexture(nil, "BACKGROUND")
texture:SetAllPoints()
texture:SetTexture("Interface\\FullScreenTextures\\OutOfControl")

-- The overlay's alpha is the fade (0 to 1), the texture's alpha is the intensity
overlay:SetScript("OnUpdate", function(self, elapsed)
    local alpha = self:GetAlpha()
    if alpha < target then
        self:SetAlpha(math.min(target, alpha + elapsed / FADE_IN))
    elseif alpha > target then
        self:SetAlpha(math.max(target, alpha - elapsed / FADE_OUT))
    elseif target == 0 then
        self:Hide()
    end
end)

local function IsHidden()
    for _, id in ipairs(AURAS) do
        if C_UnitAuras.GetPlayerAuraBySpellID(id) then return true end
    end
    return false
end

local function Update()
    queued = nil
    target = (preview or (ns.IsOn("stealth") and IsHidden())) and 1 or 0
    if target == 1 then overlay:Show() end
end

ns.OnToggle.stealth = Update

local function SetIntensity(value)
    ns.DB("stealth").intensity = value
    texture:SetAlpha(value)
end

local function TogglePreview()
    preview = not preview
    Update()
    ns.Print("stealth preview " .. (preview and "on, /js test to turn it off" or "off"))
end

ns.Stealth = {
    DEFAULT_INTENSITY = DEFAULT_INTENSITY,
    SetIntensity = SetIntensity,
    TogglePreview = TogglePreview,
}

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterUnitEvent("UNIT_AURA", "player")
events:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= ADDON_NAME then return end
        self:UnregisterEvent(event)
        SetIntensity(ns.DB("stealth").intensity or DEFAULT_INTENSITY)
    elseif not queued then -- auras change in bursts: check once per frame
        queued = true
        C_Timer.After(0, Update)
    end
end)

SLASH_STEALTHVIGNETTE1 = "/stealthvignette"
SLASH_STEALTHVIGNETTE2 = "/js"
SlashCmdList.STEALTHVIGNETTE = function(msg)
    local cmd, arg = msg:lower():match("^(%S*)%s*(%S*)")
    if cmd == "intensity" or cmd == "i" then
        local value = tonumber(arg)
        if value and value >= 0 and value <= 1 then
            SetIntensity(value)
            ns.Print("stealth intensity set to " .. value)
        else
            ns.Print("stealth intensity is " .. ns.DB("stealth").intensity .. ". Change it with /js intensity 0.0-1.0")
        end
    elseif cmd == "test" or cmd == "toggle" or cmd == "t" then
        TogglePreview()
    elseif cmd == "reset" or cmd == "r" then
        SetIntensity(DEFAULT_INTENSITY)
        ns.Print("stealth intensity reset to " .. DEFAULT_INTENSITY)
    else
        ns.Print("/js intensity 0.0-1.0, /js test, /js reset")
    end
end
