local _, ns = ...

-- Modules that can be switched off. Profiles are always on.
local MODULES = { "stealth", "copy" }

-- The logo as part of a text, at the height of that text
ns.LOGO = "|TInterface\\AddOns\\aZeroToolBox\\Media\\Logo:0|t"

-- Called after a module is switched on or off, for modules that need to refresh
ns.OnToggle = {}

-- Saved settings of one module. Only call this once the addon has loaded.
function ns.DB(module)
    ZeroToolBoxDB = ZeroToolBoxDB or {}
    ZeroToolBoxDB[module] = ZeroToolBoxDB[module] or {}
    return ZeroToolBoxDB[module]
end

function ns.IsOn(module)
    return not ns.DB(module).disabled
end

function ns.SetOn(module, on)
    ns.DB(module).disabled = not on or nil
    if ns.OnToggle[module] then ns.OnToggle[module]() end
end

function ns.Print(message)
    DEFAULT_CHAT_FRAME:AddMessage(ns.LOGO .. " |cFF33FF99aZeroToolBox|r: " .. tostring(message))
end

local function State(module)
    return module .. " is " .. (ns.IsOn(module) and "on" or "off")
end

SLASH_ZEROTOOLBOX1 = "/ztb"
SLASH_ZEROTOOLBOX2 = "/zerotoolbox"
SlashCmdList.ZEROTOOLBOX = function(msg)
    local wanted = msg:lower():match("%S*")
    for _, module in ipairs(MODULES) do
        if module == wanted then
            ns.SetOn(module, not ns.IsOn(module))
            ns.Print(State(module))
            return
        end
    end
    if wanted == "edit" then
        ns.Profiles:ShowEditor()
        return
    end
    -- The settings window can't be opened by addons in combat
    if wanted == "" and not InCombatLockdown() then
        ns.OpenOptions()
        return
    end
    ns.Print("/ztb opens the settings (not in combat)")
    ns.Print("/ap opens the addon profiles, /ztb edit edits them")
    ns.Print("/js sets the stealth effect. /ztb stealth turns it on or off (" .. State("stealth") .. ")")
    ns.Print("/ztb copy turns the right-click Copy Name-Realm on or off (" .. State("copy") .. ")")
end
