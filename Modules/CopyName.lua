-- Based on Copy Name-Realm by Mellordo (MIT License, see LICENSE-CopyNameRealm.txt)
local _, ns = ...

local function NormalizeRealm(realm)
    -- Handle missing/empty realms first
    if not realm or realm == "" then
        realm = GetNormalizedRealmName()
    end

    -- 1. Ensure we don't process non-strings
    if type(realm) ~= "string" then return realm end

    -- 2. Clean up existing spaces first to avoid double-spacing (e.g., "Argent  Dawn")
    realm = realm:gsub("%s+", "")

    -- 3. Add a space before any uppercase letter that follows a lowercase letter
    -- This handles "TwistingNether" -> "Twisting Nether"
    realm = realm:gsub("(%l)(%u)", "%1 %2")

    return realm
end

local function FindNameRealm(owner, contextData)
    -- 1. Standard Unit Menus (Portraits, Targets, Roster frames)
    if contextData and contextData.unit then
        local name, realm = UnitName(contextData.unit)
        if name then return name, realm end
    end

    -- 2. Modern Chat Windows & Communities/Guild Roster Items
    if contextData and contextData.name then
        local name = contextData.name
        local realm = contextData.server
        if name then return name, realm end
    end

    -- 3. Battle.net Chat Dropdowns
    if contextData and contextData.bnetIDAccount then
        local accountInfo = C_BattleNet.GetAccountInfoByID(contextData.bnetIDAccount)
        if accountInfo and accountInfo.gameAccountInfo and accountInfo.gameAccountInfo.characterName then
            local name = accountInfo.gameAccountInfo.characterName
            local realm = accountInfo.gameAccountInfo.realmName
            return name, realm
        end
    end

    -- 4. LFG Applicant List (People applying to YOUR group)
    if owner and owner.memberIdx then
        local parent = owner:GetParent()
        if parent and parent.applicantID then
            local fullName = C_LFGList.GetApplicantMemberInfo(parent.applicantID, owner.memberIdx)
            if fullName then
                if issecretvalue(fullName) then return end
                local name, realm = strsplit("-", fullName)
                return name, realm
            end
        end
    end

    -- 5. LFG Search Result Leader (Browsing OTHER groups)
    if owner and owner.resultID then
        local info = C_LFGList.GetSearchResultInfo(owner.resultID)
        if info and info.leaderName then
            if issecretvalue(info.leaderName) then return end
            local name, realm = strsplit("-", info.leaderName)
            return name, realm
        end
    end
end

local function GetNameRealm(owner, contextData)
    local name, realm = FindNameRealm(owner, contextData)
    -- Names can be secret (e.g. in arenas), addons can't compare or edit those
    if issecretvalue(name) or issecretvalue(realm) or not name then return end
    return name, NormalizeRealm(realm)
end

local CopyMessage

local function ShowCopiedMessage(anchorFrame)
    local useUIParent = not ns.DB("copy").keepOpen or not anchorFrame or not anchorFrame:IsShown()
    local parent = useUIParent and UIParent or anchorFrame

    if not CopyMessage then
        CopyMessage = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        CopyMessage:SetFont(STANDARD_TEXT_FONT, 18, "OUTLINE")
        CopyMessage:SetTextColor(0, 1, 0)
    end

    CopyMessage:SetParent(parent)
    CopyMessage:ClearAllPoints()
    CopyMessage:SetPoint("CENTER", parent, "CENTER", 0, -20)
    CopyMessage:SetDrawLayer("OVERLAY", parent ~= UIParent and 7 or 0)

    CopyMessage:SetAlpha(1)
    CopyMessage:SetText("Copied to clipboard")
    CopyMessage:Show()
    UIFrameFadeOut(CopyMessage, 1.5, 1, 0)
end

local CopyFrame, CopyEditBox
local ctrlDown = false

local function CreateCopyFrame()
    if CopyFrame then return end

    local f = CreateFrame("Frame", "ZeroToolBoxCopyFrame", UIParent, "BackdropTemplate")
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\PVPFrame\\UI-Character-PVP-Highlight",
        edgeSize = 16,
        insets = { left = 8, right = 8, top = 8, bottom = 8 },
    })
    f:SetSize(420, 140)
    f:SetPoint("CENTER")

    -- Layering priority fixes
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(100)
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetMovable(true)

    f:SetScript("OnMouseDown", function(self, button) if button == "LeftButton" then self:StartMoving() end end)
    f:SetScript("OnMouseUp", function(self) self:StopMovingOrSizing() end)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -16)
    title:SetText("Copy Name-Realm")

    local eb = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    eb:SetSize(340, 32)
    eb:SetPoint("TOP", 0, -40)
    eb:SetAutoFocus(true)
    eb:SetMaxLetters(255)

    f:SetScript("OnHide", function() eb:ClearFocus() end)

    local close = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    close:SetSize(90, 22)
    close:SetPoint("BOTTOMRIGHT", -12, 12)
    close:SetText(CLOSE)
    close:SetScript("OnClick", function() f:Hide() end)

    local checkbox = CreateFrame("CheckButton", nil, f, "ChatConfigCheckButtonTemplate")
    checkbox:SetPoint("BOTTOMLEFT", 12, 12)
    checkbox.Text:SetText("Close after copy")
    -- Also changed from the settings page, so read it each time
    f:SetScript("OnShow", function() checkbox:SetChecked(not ns.DB("copy").keepOpen) end)
    checkbox:SetScript("OnClick", function(self) ns.DB("copy").keepOpen = not self:GetChecked() end)

    eb:SetScript("OnKeyDown", function(_, key)
        if key:find("CTRL") or key:find("META") then ctrlDown = true end
    end)

    eb:SetScript("OnKeyUp", function(_, key)
        if key:find("CTRL") or key:find("META") then
            C_Timer.After(0.1, function() ctrlDown = false end)
        end

        if ctrlDown and (key == "C" or key == "X") then
            ShowCopiedMessage(f)
            if not ns.DB("copy").keepOpen then
                C_Timer.After(0.1, function() f:Hide() end)
            end
        end
    end)

    eb:SetScript("OnEscapePressed", function() f:Hide() end)

    WorldFrame:HookScript("OnMouseDown", function()
        if f:IsShown() and not f:IsMouseOver() then f:Hide() end
    end)

    CopyFrame, CopyEditBox = f, eb
    f:Hide()
end

local function ShowCopyPopup(text)
    CreateCopyFrame()
    CopyEditBox:SetText(text or "")
    CopyEditBox:HighlightText()
    CopyEditBox:SetFocus()
    CopyFrame:Show()
end

local function AddCopyButton(owner, rootDescription, contextData)
    if not ns.IsOn("copy") then return end
    -- Adding a button to a menu with a secret position makes Blizzard's layout code error
    if owner and owner.GetLeft and issecretvalue(owner:GetLeft()) then return end

    local name, realm = GetNameRealm(owner, contextData)
    if not name or not realm then return end

    rootDescription:CreateButton("Copy Name-Realm", function()
        ShowCopyPopup(name .. "-" .. realm)
    end)
end

local function RegisterAddonMenus()
    local menuTags = {
        -- Portraits & Targets
        "MENU_UNIT_PLAYER", "MENU_UNIT_TARGET", "MENU_UNIT_ENEMY_PLAYER",
        "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER", "MENU_UNIT_FRIEND",

        -- Chat Integration
        "MENU_CHAT_PLAYER", "MENU_UNIT_BNET_FRIEND",

        -- Guild & Communities Roster Windows
        "MENU_UNIT_COMMUNITIES_MEMBER", "MENU_UNIT_COMMUNITIES_GUILD_MEMBER",

        -- LFG Menus
        "MENU_LFG_FRAME_SEARCH_ENTRY", "MENU_LFG_FRAME_MEMBER_APPLY",

        -- --- ADDED FOR BATTLE.NET FRIENDS LIST & WHISPERS ---
        "MENU_BATTLE_NET_FRIEND",
        "MENU_BATTLE_NET_PRESENCE",
        "MENU_CHAT_BATTLE_NET_FRIEND"
    }
    for _, tag in ipairs(menuTags) do
        pcall(Menu.ModifyMenu, tag, AddCopyButton)
    end
end

-- Hardware Event Bootstrapper
local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function()
    RegisterAddonMenus()
end)
