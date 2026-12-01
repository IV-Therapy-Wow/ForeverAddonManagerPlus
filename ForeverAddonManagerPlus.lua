local ADDON_NAME = ...

local VERSION = "1.1.1"
local ADDON_FOLDER = ADDON_NAME or "ForeverAddonManagerPlus"

local LOCATION_TYPES = {
    { key = "world", label = "World" },
    { key = "city", label = "City" },
    { key = "instance", label = "Instance" },
    { key = "raid", label = "Raid" },
    { key = "battleground", label = "Battleground" },
    { key = "fishing", label = "Fishing" },
}

local LOCATION_LABELS = {}
for _, item in ipairs(LOCATION_TYPES) do
    LOCATION_LABELS[item.key] = item.label
end

local ROLE_TYPES = {
    { key = "DPS", label = "DPS" },
    { key = "Healer", label = "Healer" },
    { key = "Tank", label = "Tank" },
    { key = "Support", label = "Support" },
}

local CITY_ZONES = {
    ["stormwind city"] = true,
    ["orgrimmar"] = true,
    ["ironforge"] = true,
    ["darnassus"] = true,
    ["undercity"] = true,
    ["thunder bluff"] = true,
    ["silvermoon city"] = true,
    ["the exodar"] = true,
    ["shattrath city"] = true,
    ["dalaran"] = true,
    ["valdrakken"] = true,
    ["dornogal"] = true,
}

-- The Tram has used more than one map ID across clients.
local TRAM_INSTANCE_ID = 369
local TRAM_UI_MAP_ID = 499

local DEFAULT_IDLE_ALPHA = 1.0
local MINIMAP_FADE_DELAY = 2.0
local MINIMAP_FADE_SPEED = 1.8
-- Border animation uses embedded atlas tiles; LibDBIcon provides standard minimap integration.
local MINIMAP_BORDER_CONFIG = {
    defaultRainbowSpeed = 1.5,
    minRainbowSpeed = 0.1,
    maxRainbowSpeed = 3.5,
    minEffectSpeed = 0.25,
    maxEffectSpeed = 3.5,
    defaultEffectSpeed = 1.5,
    baseRotationSeconds = 4.5,
    solidTexCoords = { 0.5, 0.515625, 0, 0.03125 },
    rainbowTexCoords = { 0.65625, 0.671875, 0.21875, 0.25 },
    twirlTexCoords = { 0.8125, 0.828125, 0.4375, 0.46875 },
    pulsePeriodSeconds = 1.6,
    flashToggleRate = 2.4,
}
local MINIMAP_BUTTON_SIZE = 32
local MINIMAP_DBICON_NAME = "ForeverAddonManagerPlus"
local LibStub = _G and _G.LibStub
local LibDataBroker = LibStub and LibStub("LibDataBroker-1.1", true)
local LibDBIcon = LibStub and LibStub("LibDBIcon-1.0", true)
local MINIMAP_ICON = "Interface\\AddOns\\ForeverAddonManagerPlus\\Textures\\ForeverAddonManagerPlusMinimapIcon"
local RAINBOW_ADDON_NAME = "|cffff4545F|r|cffff9f43o|r|cfffff05ar|r|cff55e875e|r|cff85ddffv|r|cffc78bfae|r|cffff4545r|r|cffff9f43A|r|cfffff05ad|r|cff55e875d|r|cff85ddffo|r|cffc78bfan|r|cffff4545M|r|cffff9f43a|r|cfffff05an|r|cff55e875a|r|cff85ddffg|r|cffc78bfae|r|cffff4545r|r|cffff9f43P|r|cfffff05al|r|cff55e875u|r|cff85ddffs|r"
local NEBULA_BACKGROUND = "Interface\\AddOns\\ForeverAddonManagerPlus\\Textures\\NebulaBackground"

local db
local panel
local minimapButton
local CreateMinimapButton
local TryCreateMinimapButton
local TryCreatePanel
local panelCreationError
local minimapRetryElapsed = 0
local minimapRetryErrorShown = false
local minimapSizeHooked = false
-- Location transitions during a taxi/vehicle ride are intermediate, not destinations.
local fastTravelPollElapsed = 0
local fastTravelWasActive = false
local fastTravelArrivalCheckScheduled = false
-- Test location overrides are runtime-only and never stored in SavedVariables.
local activeTestLocationOverride
local activeTestLocationOverrideToken
local FAST_TRAVEL_POLL_INTERVAL = 0.25
local FAST_TRAVEL_ARRIVAL_SETTLE_DELAY = 1.25
local activeLocation = "world"
local activePage = "world"
local currentLocation = nil
local currentLocationName = "Unknown"
local installedAddons = {}
local addonRows = {}
local draft = { addons = {}, settings = {} }
local pendingNavigation
local unsavedDialog
local deleteDialog
local reloadPromptDialog
local pendingApplication = false
local pendingReload = false
local pendingReloadReason = nil
local pendingRoleApplication = false
local roleApplyChoicePending = false
local pendingRoleApplyReason = nil
local internalHide = false
local preserveDraftOnShow = false
local uiReady = false
local roleDropdown
local RefreshRoleDropdown
local showMissingCheck
local profileDropdown
local profileNameBox
local listContent
local listScroll
local footerStatus
local currentLocationText
local activeRulesetIndicator
local currentProfileText
local saveButton
local discardButton
local reloadButton
local tabButtons = {}
local toggleAddonsButton
local commandListButton
local commandListDialog
local commandCopyBox
local toggleAddonsDialog
-- Sync and copy operations change the draft outside the checkbox handler, so keep Save Page enabled for them.
local forceDraftDirty = false
local locationContent
local settingsContent
local showMinimapButtonCheck
local showTooltipAddonsCheck
local showTooltipRoleCheck
local showTooltipAddonsLabel
local showTooltipRoleLabel
local showTooltipZoneCheck
local settingsHint
local RefreshSettingsPage
local RefreshSynchronizationDisplays

local ApplyLocationProfile
local CheckLocation
local ReloadWithCurrentLocation
local GetSavedClassRoleProfileInfo
local GetSynchronizationStatus
local UpdateReloadPromptDialog
local ShowReloadPrompt
local IsDraftDirty
local RefreshAddonList
local RefreshLocationHeader
local RefreshProfileDropdown
local RefreshCopyProfileDropdown
local ShowSyncDialog
local CopySettingsFromTab
local SyncCurrentTabFromBlizzard
local SyncAllTabsFromBlizzard
local ShowSetupPrompt
local sessionHasSavedChange = false
local setupPromptShownThisSession = false
local copyProfileDropdown
local syncDialog
local syncConfirmDialog

local function Print(message)
    if db and db.enableChatLogMessages == false then
        return
    end
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cffd8a64bForeverAddonManagerPlus:|r " .. tostring(message))
    end
end

local function PrintLocationChange(locationKey)
    if db and db.enableChatLogMessages == false then
        return
    end
    if not (DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage) then
        return
    end

    local label = LOCATION_LABELS[locationKey] or tostring(locationKey)
    local message = RAINBOW_ADDON_NAME
        .. " |cffc78bfaYou entered a new location type: |r|cffffff00" .. label .. "|r"
    local classRoleLabel = GetSavedClassRoleProfileInfo and GetSavedClassRoleProfileInfo(locationKey)

    if classRoleLabel then
        message = message .. " |cffc78bfa- Found saved addon profile for |r|cffffff00"
            .. classRoleLabel .. "|r |cffc78bfa— location type: |r|cffffff00" .. label .. "|r"
    end

    message = message .. "|cffc78bfa.|r"
    DEFAULT_CHAT_FRAME:AddMessage(message)
end

local function SafeCall(func, ...)
    if type(func) ~= "function" then
        return false, nil
    end
    local ok, a, b, c, d, e, f = pcall(func, ...)
    if not ok then
        return false, nil, a
    end
    return true, a, b, c, d, e, f
end

local function IsPlayerOnFastTravelTransport()
    -- UnitOnTaxi covers griffin/bat flight paths. Vehicle checks cover other
    -- rideable transport implementations exposed through the unit API.
    local stateFunctions = {
        "UnitOnTaxi",
        "UnitInVehicle",
        "UnitUsingVehicle",
    }

    for _, functionName in ipairs(stateFunctions) do
        local stateFunction = _G and _G[functionName]
        if type(stateFunction) == "function" then
            local ok, active = pcall(stateFunction, "player")
            if ok and active == true then
                return true, functionName
            end
        end
    end

    -- The Deeprun Tram is not exposed consistently as a taxi/vehicle on this client.
    -- Recognize its known instance/map IDs and zone text, then suppress intermediate
    -- location changes until the player has actually left the tram.
    local instanceInfo = _G and _G.GetInstanceInfo
    if type(instanceInfo) == "function" then
        local ok, instanceName, _, _, _, _, _, instanceID = pcall(instanceInfo)
        local instanceNameIsTram = ok and type(instanceName) == "string"
            and instanceName:lower():find("tram", 1, true) ~= nil
        if ok and (tonumber(instanceID) == TRAM_INSTANCE_ID or instanceNameIsTram) then
            return true, "Deeprun Tram instance"
        end
    end
    local mapID
    local mapAPI = _G and _G.C_Map
    if mapAPI and type(mapAPI.GetBestMapForUnit) == "function" then
        local ok, value = pcall(mapAPI.GetBestMapForUnit, "player")
        if ok then mapID = value end
    end
    if tonumber(mapID) == TRAM_UI_MAP_ID then
        return true, "Deeprun Tram map"
    end
    local zoneFunctions = { "GetRealZoneText", "GetZoneText", "GetSubZoneText" }
    for _, functionName in ipairs(zoneFunctions) do
        local zoneFunction = _G and _G[functionName]
        if type(zoneFunction) == "function" then
            local ok, value = pcall(zoneFunction)
            if ok and type(value) == "string" and value:lower():find("tram", 1, true) then
                return true, "Tram zone text (" .. functionName .. ")"
            end
        end
    end

    return false
end

local function DeepCopy(value)
    if type(value) ~= "table" then
        return value
    end
    local result = {}
    for key, item in pairs(value) do
        result[key] = DeepCopy(item)
    end
    return result
end

local function Trim(value)
    value = tostring(value or "")
    return (value:gsub("^%s*(.-)%s*$", "%1"))
end

local function GetPlayerGUID()
    -- Forever writes per-character addon choices by GUID; a character name does not update the right AddOns.txt file.
    if type(UnitGUID) == "function" then
        local ok, guid = pcall(UnitGUID, "player")
        if ok and type(guid) == "string" and guid ~= "" then
            return guid
        end
    end
    return nil
end

local function IsInCombatLockdownSafe()
    if type(InCombatLockdown) ~= "function" then
        return false
    end
    local ok, value = pcall(InCombatLockdown)
    return ok and value == true
end

local function GetTimeSafe()
    if type(GetTime) == "function" then
        local ok, value = pcall(GetTime)
        if ok and type(value) == "number" then
            return value
        end
    end
    return 0
end

local function GetAddonCount()
    if C_AddOns and type(C_AddOns.GetNumAddOns) == "function" then
        local ok, count = pcall(C_AddOns.GetNumAddOns)
        if ok and type(count) == "number" then
            return count
        end
    end
    if type(GetNumAddOns) == "function" then
        local ok, count = pcall(GetNumAddOns)
        if ok and type(count) == "number" then
            return count
        end
    end
    return 0
end

local function GetAddonFolderName(index)
    if C_AddOns and type(C_AddOns.GetAddOnName) == "function" then
        local ok, name = pcall(C_AddOns.GetAddOnName, index)
        if ok and type(name) == "string" and name ~= "" then
            return name
        end
    end
    if type(GetAddOnInfo) == "function" then
        local ok, name = pcall(GetAddOnInfo, index)
        if ok and type(name) == "string" and name ~= "" then
            return name
        end
    end
    return nil
end

local function GetAddonTitle(folderName, index)
    if C_AddOns and type(C_AddOns.GetAddOnTitle) == "function" then
        local ok, title = pcall(C_AddOns.GetAddOnTitle, folderName)
        if ok and type(title) == "string" and title ~= "" then
            return title
        end
    end
    if C_AddOns and type(C_AddOns.GetAddOnInfo) == "function" then
        local ok, _, title = pcall(C_AddOns.GetAddOnInfo, folderName)
        if ok and type(title) == "string" and title ~= "" then
            return title
        end
    end
    if type(GetAddOnInfo) == "function" and index then
        local ok, _, title = pcall(GetAddOnInfo, index)
        if ok and type(title) == "string" and title ~= "" then
            return title
        end
    end
    return folderName
end

local function GetAddonLookupIdentifier(folderName, addonIndex)
    if type(folderName) == "string" and folderName:lower():match("^blizzard_") then
        return folderName
    end
    if type(addonIndex) == "number" then
        return addonIndex
    end
    local installed = installedAddons[folderName]
    return installed and installed.index or folderName
end

local function GetAddonEnabled(folderName, addonIndex)
    local addon = GetAddonLookupIdentifier(folderName, addonIndex)
    local character = GetPlayerGUID()
    if not addon or not character then
        return nil
    end

    local allEnabledState = 2
    if Enum and Enum.AddOnEnableState and type(Enum.AddOnEnableState.All) == "number" then
        allEnabledState = Enum.AddOnEnableState.All
    end

    if C_AddOns and type(C_AddOns.GetAddOnEnableState) == "function" then
        local ok, state = pcall(C_AddOns.GetAddOnEnableState, addon, character)
        if ok and type(state) == "number" then
            -- Match Blizzard's checkbox for this character, not an enable setting shared with other characters.
            return state >= allEnabledState
        end
    end

    if type(GetAddOnEnableState) == "function" then
        local ok, state = pcall(GetAddOnEnableState, character, addon)
        if ok and type(state) == "number" then
            return state >= allEnabledState
        end
    end
    return nil
end

local function IsAddonLoaded(folderName)
    if C_AddOns and type(C_AddOns.IsAddOnLoaded) == "function" then
        local ok, loadedOrLoading, loaded = pcall(C_AddOns.IsAddOnLoaded, folderName)
        if ok then
            if type(loaded) == "boolean" then
                return loaded
            end
            if type(loadedOrLoading) == "boolean" then
                return loadedOrLoading
            end
        end
    end
    if type(IsAddOnLoaded) == "function" then
        local ok, loadedOrLoading, loaded = pcall(IsAddOnLoaded, folderName)
        if ok then
            if type(loaded) == "boolean" then
                return loaded
            end
            if type(loadedOrLoading) == "boolean" then
                return loadedOrLoading
            end
        end
    end
    return nil
end

local function GetAddonLoadability(folderName, addonIndex)
    if not C_AddOns or type(C_AddOns.IsAddOnLoadable) ~= "function" then
        return nil, nil
    end
    local addon = GetAddonLookupIdentifier(folderName, addonIndex)
    local character = GetPlayerGUID()
    if not addon or not character then
        return nil, nil
    end
    local ok, loadable, reason = pcall(C_AddOns.IsAddOnLoadable, addon, character)
    if ok and type(loadable) == "boolean" then
        return loadable, reason
    end
    return nil, nil
end

local function IsManagerAddon(folderName)
    return type(folderName) == "string" and folderName:lower() == tostring(ADDON_FOLDER):lower()
end

local function IsBlizzardAddon(folderName)
    return type(folderName) == "string" and folderName:lower():match("^blizzard_") ~= nil
end

local function IsLockedAddon(folderName)
    return IsManagerAddon(folderName) or IsBlizzardAddon(folderName)
end

local function SetAddonEnabled(folderName, enabled)
    local character = GetPlayerGUID()
    if not character then
        return false, "Could not identify the current character; no addon state was changed."
    end
    if IsManagerAddon(folderName) then
        return false, "The manager cannot disable itself."
    end
    if IsBlizzardAddon(folderName) and not enabled then
        return false, "Blizzard UI addons cannot be disabled here."
    end

    local func
    if enabled then
        func = C_AddOns and C_AddOns.EnableAddOn or _G.EnableAddOn
    else
        func = C_AddOns and C_AddOns.DisableAddOn or _G.DisableAddOn
    end
    if type(func) ~= "function" then
        return false, "The client does not expose the addon enable/disable API."
    end

    local ok, result = pcall(func, folderName, character)
    if not ok then
        return false, tostring(result)
    end
    if result == false then
        return false, "The client rejected the request."
    end
    return true
end

local function HasSavedProfileChoices()
    local function storeHasChoices(store)
        if type(store) ~= "table" then
            return false
        end
        for _, locationData in pairs(store) do
            local profiles = type(locationData) == "table" and locationData.profiles or nil
            if type(profiles) == "table" then
                for _, profile in pairs(profiles) do
                    local addons = type(profile) == "table" and profile.addons or nil
                    if type(addons) == "table" then
                        for _, enabled in pairs(addons) do
                            if type(enabled) == "boolean" then
                                return true
                            end
                        end
                    end
                end
            end
        end
        return false
    end

    if storeHasChoices(db and db.locations) then
        return true
    end
    for _, classProfiles in pairs(db and db.classRoleProfiles or {}) do
        if type(classProfiles) == "table" then
            for _, roleProfile in pairs(classProfiles) do
                if type(roleProfile) == "table" and storeHasChoices(roleProfile.locations) then
                    return true
                end
            end
        end
    end
    return false
end

local function EnsureDatabase()
    if type(ForeverAddonManagerPlusDB) ~= "table" then
        ForeverAddonManagerPlusDB = {}
    end
    db = ForeverAddonManagerPlusDB
    local previousSchemaVersion = tonumber(db.schemaVersion) or 0
    db.enableChatLogMessages = db.enableChatLogMessages ~= false
    if type(db.reloadPromptPosition) ~= "table" then
        db.reloadPromptPosition = nil
    end
    if type(db.hasSavedAddonSettings) ~= "boolean" then
        db.hasSavedAddonSettings = HasSavedProfileChoices()
    end

    if type(db.addonRegistry) ~= "table" then
        db.addonRegistry = {}
    end
    if type(db.locations) ~= "table" then
        db.locations = {}
    end
    if type(db.classRoleProfiles) ~= "table" then
        db.classRoleProfiles = {}
    end
    if type(db.activeRoleByClass) ~= "table" then
        db.activeRoleByClass = {}
    end
    -- Older builds persisted /famp settype overrides per character. Drop them so
    -- test values can never mask real location detection after an upgrade.
    db.testLocationOverrides = nil
    db.sessionTestLocationOverride = nil
    db.sessionTestLocationOverrideToken = nil
    activeTestLocationOverride = nil
    activeTestLocationOverrideToken = nil
    if type(db.minimap) ~= "table" then
        db.minimap = {}
    end
    db.minimap.angle = tonumber(db.minimap.angle) or 225
    db.minimap.minimapPos = tonumber(db.minimap.minimapPos) or db.minimap.angle
    db.minimap.minimapPos = db.minimap.minimapPos % 360
    db.minimap.angle = db.minimap.minimapPos
    db.minimap.hidden = db.minimap.hidden == true
    if db.minimap.bronzeBorderMode ~= "behind"
        and db.minimap.bronzeBorderMode ~= "standalone"
        and db.minimap.bronzeBorderMode ~= "off" then
        db.minimap.bronzeBorderMode = "behind"
    end
    -- LibDBIcon and Leatrix Plus use these standard database keys.
    db.minimap.hide = db.minimap.hidden
    if previousSchemaVersion < 3 or type(db.minimap.showTooltipAddons) ~= "boolean" then
        db.minimap.showTooltipAddons = false
    end
    db.minimap.showTooltipRole = db.minimap.showTooltipRole ~= false
    db.minimap.showTooltipClass = db.minimap.showTooltipClass ~= false
    db.minimap.showTooltipSync = db.minimap.showTooltipSync ~= false
    db.minimap.showTooltipTitle = db.minimap.showTooltipTitle ~= false
    db.minimap.showTooltipLocationType = db.minimap.showTooltipLocationType ~= false
    db.minimap.showTooltipZone = db.minimap.showTooltipZone ~= false
    -- The button itself owns the border; the only master toggle is Show Minimap Button.
    db.minimap.syncBorderEnabled = true
    db.minimap.idleFadeEnabled = db.minimap.idleFadeEnabled == true
    db.minimap.showCPUUsage = db.minimap.showCPUUsage == true
    -- Both status states use the same colour/effect controls and independent saved values.
    db.minimap.syncBorderRainbow = db.minimap.syncBorderRainbow ~= false
    db.minimap.syncBorderRainbowUnsynced = db.minimap.syncBorderRainbowUnsynced == true
    db.minimap.syncBorderPulseSynced = db.minimap.syncBorderPulseSynced == true
    db.minimap.syncBorderTwirlSynced = db.minimap.syncBorderTwirlSynced ~= false
    db.minimap.syncBorderFlashSynced = db.minimap.syncBorderFlashSynced == true
    db.minimap.syncBorderPulseUnsynced = db.minimap.syncBorderPulseUnsynced ~= false
    db.minimap.syncBorderTwirlUnsynced = db.minimap.syncBorderTwirlUnsynced ~= false
    db.minimap.syncBorderFlashUnsynced = db.minimap.syncBorderFlashUnsynced == true
    db.minimap.syncBorderColorSynced = type(db.minimap.syncBorderColorSynced) == "table" and db.minimap.syncBorderColorSynced or { r = 0.20, g = 0.95, b = 0.38 }
    db.minimap.syncBorderColorUnsynced = type(db.minimap.syncBorderColorUnsynced) == "table" and db.minimap.syncBorderColorUnsynced or { r = 1.0, g = 0.12, b = 0.12 }

    local effectSteps = { 0.25, 0.40, 0.60, 1.00, 1.50, 1.75, 2.00, 2.50, 3.00, 3.50 }
    local function nearestEffectStep(oldValue)
        oldValue = tonumber(oldValue) or 1.5
        local bestIndex, bestDistance = 5, math.huge
        for index, value in ipairs(effectSteps) do
            local distance = math.abs(value - oldValue)
            if distance < bestDistance then bestIndex, bestDistance = index, distance end
        end
        return bestIndex
    end
    db.minimap.syncBorderPulseStepSynced = math.max(1, math.min(10, math.floor(tonumber(db.minimap.syncBorderPulseStepSynced) or nearestEffectStep(db.minimap.syncBorderPulseSpeedSynced) + 0.5)))
    db.minimap.syncBorderFlashStepSynced = math.max(1, math.min(10, math.floor(tonumber(db.minimap.syncBorderFlashStepSynced) or nearestEffectStep(db.minimap.syncBorderFlashSpeedSynced) + 0.5)))
    db.minimap.syncBorderPulseStepUnsynced = math.max(1, math.min(10, math.floor(tonumber(db.minimap.syncBorderPulseStepUnsynced) or nearestEffectStep(db.minimap.syncBorderPulseSpeedUnsynced) + 0.5)))
    db.minimap.syncBorderFlashStepUnsynced = math.max(1, math.min(10, math.floor(tonumber(db.minimap.syncBorderFlashStepUnsynced) or nearestEffectStep(db.minimap.syncBorderFlashSpeedUnsynced) + 0.5)))
    db.minimap.syncBorderPulseSpeedSynced = effectSteps[db.minimap.syncBorderPulseStepSynced]
    db.minimap.syncBorderFlashSpeedSynced = effectSteps[db.minimap.syncBorderFlashStepSynced]
    db.minimap.syncBorderPulseSpeedUnsynced = effectSteps[db.minimap.syncBorderPulseStepUnsynced]
    db.minimap.syncBorderFlashSpeedUnsynced = effectSteps[db.minimap.syncBorderFlashStepUnsynced]

    if previousSchemaVersion < 8 then
        -- Preserve the established synchronized border defaults while applying the updated speed presets.
        db.minimap.syncBorderTwirlSynced = true
        db.minimap.syncBorderTwirlSpeedSynced = 1.5
        db.minimap.syncBorderPulseStepUnsynced = 5
        db.minimap.syncBorderFlashStepUnsynced = 5
        db.minimap.syncBorderPulseSpeedUnsynced = effectSteps[5]
        db.minimap.syncBorderFlashSpeedUnsynced = effectSteps[5]
    end
    if previousSchemaVersion < 9 then
        -- 1.1.0 makes Twirl the default for both custom-colour states.
        db.minimap.syncBorderTwirlUnsynced = true
        db.minimap.syncBorderTwirlSpeedUnsynced = 1.5
    end
    db.minimap.syncBorderTwirlSpeedSynced = math.max(0.1, math.min(3.5, tonumber(db.minimap.syncBorderTwirlSpeedSynced) or 1.5))
    db.minimap.syncBorderTwirlSpeedUnsynced = math.max(0.1, math.min(3.5, tonumber(db.minimap.syncBorderTwirlSpeedUnsynced) or 1.5))
    if previousSchemaVersion < 11 then
        -- Convert the old five-position thickness controls proportionally so existing
        -- user choices keep approximately the same visual size after the finer controls.
        local oldInnerSynced = math.max(0, math.min(4, tonumber(db.minimap.syncBorderInnerThicknessSynced) or 0))
        local oldOuterSynced = math.max(0, math.min(4, tonumber(db.minimap.syncBorderOuterThicknessSynced) or 0))
        local oldInnerUnsynced = math.max(0, math.min(4, tonumber(db.minimap.syncBorderInnerThicknessUnsynced) or 0))
        local oldOuterUnsynced = math.max(0, math.min(4, tonumber(db.minimap.syncBorderOuterThicknessUnsynced) or 0))
        db.minimap.syncBorderInnerThicknessSynced = math.floor((oldInnerSynced / 4) * 25 + 0.5)
        db.minimap.syncBorderOuterThicknessSynced = math.floor((oldOuterSynced / 4) * 8 + 0.5)
        db.minimap.syncBorderInnerThicknessUnsynced = math.floor((oldInnerUnsynced / 4) * 25 + 0.5)
        db.minimap.syncBorderOuterThicknessUnsynced = math.floor((oldOuterUnsynced / 4) * 8 + 0.5)
    end
    db.minimap.syncBorderInnerThicknessSynced = math.max(0, math.min(25, math.floor(tonumber(db.minimap.syncBorderInnerThicknessSynced) or 0)))
    db.minimap.syncBorderOuterThicknessSynced = math.max(0, math.min(8, math.floor(tonumber(db.minimap.syncBorderOuterThicknessSynced) or 0)))
    db.minimap.syncBorderInnerThicknessUnsynced = math.max(0, math.min(25, math.floor(tonumber(db.minimap.syncBorderInnerThicknessUnsynced) or 0)))
    db.minimap.syncBorderOuterThicknessUnsynced = math.max(0, math.min(8, math.floor(tonumber(db.minimap.syncBorderOuterThicknessUnsynced) or 0)))
    db.minimap.rainbowSpeed = db.minimap.syncBorderTwirlSpeedSynced
    db.minimap.idleAlpha = tonumber(db.minimap.idleAlpha) or DEFAULT_IDLE_ALPHA
    db.minimap.idleAlpha = math.max(0, math.min(1, db.minimap.idleAlpha))
    -- Values below 15% intentionally hide the button when fading is active.
    if db.minimap.idleAlpha > 0 and db.minimap.idleAlpha < 0.15 then db.minimap.idleAlpha = 0 end
    db.schemaVersion = 11

    -- An addon may be reinstalled later, so keep its saved choices while it is missing.
    for _, location in ipairs(LOCATION_TYPES) do
        local key = location.key
        local locationData = db.locations[key]
        if type(locationData) ~= "table" then
            locationData = {}
            db.locations[key] = locationData
        end
        if type(locationData.profiles) ~= "table" then
            locationData.profiles = {}
        end
        if type(locationData.profiles.Default) ~= "table" then
            locationData.profiles.Default = { addons = {} }
        end
        if type(locationData.profiles.Default.addons) ~= "table" then
            locationData.profiles.Default.addons = {}
        end
        if type(locationData.activeProfile) ~= "string"
            or type(locationData.profiles[locationData.activeProfile]) ~= "table" then
            locationData.activeProfile = "Default"
        end
    end
end

local function ScanInstalledAddons()
    if not db then
        return
    end

    local seen = {}
    installedAddons = {}
    local count = GetAddonCount()
    for index = 1, count do
        local folderName = GetAddonFolderName(index)
        if folderName and not IsManagerAddon(folderName) then
            seen[folderName] = true
            local title = GetAddonTitle(folderName, index)
            local enabled = GetAddonEnabled(folderName, index)
            local registryEntry = db.addonRegistry[folderName]
            if type(registryEntry) ~= "table" then
                registryEntry = {}
                db.addonRegistry[folderName] = registryEntry
            end
            registryEntry.title = title or registryEntry.title or folderName
            registryEntry.folder = folderName
            registryEntry.installed = true
            registryEntry.lastSeen = date and date("%Y-%m-%d") or tostring(GetTimeSafe())
            registryEntry.blizzard = IsBlizzardAddon(folderName)

            local loaded = IsAddonLoaded(folderName)
            local loadOnDemand = false
            local loadOnDemandFunc = C_AddOns and C_AddOns.IsAddOnLoadOnDemand or _G.IsAddOnLoadOnDemand
            if type(loadOnDemandFunc) == "function" then
                local loadOnDemandOK, loadOnDemandValue = pcall(loadOnDemandFunc, folderName)
                if loadOnDemandOK and type(loadOnDemandValue) == "boolean" then
                    loadOnDemand = loadOnDemandValue
                end
            end
            if not loadOnDemand then
                local metadataFunc = C_AddOns and C_AddOns.GetAddOnMetadata or _G.GetAddOnMetadata
                if type(metadataFunc) == "function" then
                    local metadataOK, metadataValue = pcall(metadataFunc, folderName, "LoadOnDemand")
                    if metadataOK then
                        local normalizedMetadata = tostring(metadataValue or ""):lower()
                        loadOnDemand = normalizedMetadata == "1" or normalizedMetadata == "true"
                    end
                end
            end
            local loadable, loadReason = GetAddonLoadability(folderName, index)
            installedAddons[folderName] = {
                name = folderName,
                title = registryEntry.title,
                enabled = enabled,
                loaded = loaded,
                loadOnDemand = loadOnDemand,
                loadable = loadable,
                loadReason = loadReason,
                locked = IsLockedAddon(folderName),
                index = index,
            }

            -- Fill only empty profile entries: the first scan starts from Blizzard's settings, and later scans add new addons without replacing saved choices.
            if enabled ~= nil then
                local profileStores = { db.locations }
                for _, classProfiles in pairs(db.classRoleProfiles) do
                    if type(classProfiles) == "table" then
                        for _, roleProfile in pairs(classProfiles) do
                            if type(roleProfile) == "table" and type(roleProfile.locations) == "table" then
                                profileStores[#profileStores + 1] = roleProfile.locations
                            end
                        end
                    end
                end

                for _, store in ipairs(profileStores) do
                    for _, location in ipairs(LOCATION_TYPES) do
                        local locationData = store[location.key]
                        if type(locationData) == "table" and type(locationData.profiles) == "table" then
                            for profileName, profile in pairs(locationData.profiles) do
                                if type(profile) ~= "table" then
                                    profile = { addons = {} }
                                    locationData.profiles[profileName] = profile
                                end
                                if type(profile.addons) ~= "table" then
                                    profile.addons = {}
                                end
                                if profile.addons[folderName] == nil then
                                    profile.addons[folderName] = enabled
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    for folderName, registryEntry in pairs(db.addonRegistry) do
        if type(registryEntry) == "table" then
            registryEntry.installed = seen[folderName] == true
            if not seen[folderName] then
                registryEntry.title = registryEntry.title or folderName
            end
        end
    end

    -- Build a recursive map of optional dependency subtrees. A direct optional
    -- dependency is only needed when its parent feature is activated; every
    -- required or optional child beneath that optional module is conditional too.
    -- Required dependencies of normal installed addons are deliberately NOT
    -- ignored, so a genuinely missing required module can still trigger a reload.
    local ignored = {}
    local dependencyParent = {}
    local visited = {}
    local metadataFunc = C_AddOns and C_AddOns.GetAddOnMetadata or _G.GetAddOnMetadata

    local function readDependencies(addonName, optional)
        local apiName = optional and "GetAddOnOptionalDependencies" or "GetAddOnDependencies"
        local func = C_AddOns and C_AddOns[apiName] or _G[apiName]
        local dependencies = {}
        if type(func) == "function" then
            local function collect(...)
                for index = 1, select("#", ...) do
                    local value = select(index, ...)
                    if type(value) == "string" and value ~= "" then
                        dependencies[#dependencies + 1] = value
                    elseif type(value) == "table" then
                        for _, dependency in pairs(value) do
                            if type(dependency) == "string" and dependency ~= "" then
                                dependencies[#dependencies + 1] = dependency
                            end
                        end
                    end
                end
            end
            pcall(function() collect(func(addonName)) end)
        end

        -- Metadata fallbacks cover client builds where one of the list APIs
        -- is unavailable. TOC dependency fields are comma/space separated.
        if type(metadataFunc) == "function" then
            local field = optional and "OptionalDeps" or "Dependencies"
            local ok, value = pcall(metadataFunc, addonName, field)
            if ok and type(value) == "string" and value ~= "" then
                for dependency in value:gmatch("[^,%s]+") do
                    dependencies[#dependencies + 1] = dependency
                end
            end
        end
        return dependencies
    end

    local function visitConditionalDependency(addonName, parentName)
        local key = tostring(addonName):lower()
        if key == "" then return end
        ignored[key] = true
        if not dependencyParent[key] then
            dependencyParent[key] = tostring(parentName or "Optional dependency")
        end
        if visited[key] then return end
        visited[key] = true

        -- Once inside an optional subtree, both required and optional children
        -- inherit the parent's conditional loading behaviour.
        local childLists = {
            readDependencies(addonName, false),
            readDependencies(addonName, true),
        }
        for _, list in ipairs(childLists) do
            for _, childName in ipairs(list) do
                visitConditionalDependency(childName, addonName)
            end
        end
    end

    -- Only optional dependencies attached to installed root addons create a
    -- conditional subtree. Then recurse through every nested child of that tree.
    for folderName in pairs(installedAddons) do
        local optionalChildren = readDependencies(folderName, true)
        for _, dependencyName in ipairs(optionalChildren) do
            visitConditionalDependency(dependencyName, folderName)
        end
    end

    -- Safety net for the conditional modules confirmed in the user's install,
    -- in case an addon omits dependency metadata or the client does not expose it.
    local knownConditionalModules = {
        foreveraurasarchive = "ForeverAuras",
        foreveraurasmodelpaths = "ForeverAuras",
        foreveraurasoptions = "ForeverAuras",
        foreveraurastemplates = "ForeverAuras",
        tiptacoptions = "TipTac",
    }
    for name, parentName in pairs(knownConditionalModules) do
        ignored[name] = true
        dependencyParent[name] = dependencyParent[name] or parentName
    end

    for folderName, addon in pairs(installedAddons) do
        local key = tostring(folderName):lower()
        addon.situationalDependency = ignored[key] == true
        addon.situationalDependencyParent = dependencyParent[key]
    end
    db._syncIgnoredAddonDependencies = ignored
    db._syncIgnoredAddonDependencyParents = dependencyParent
    db._syncIgnoredForeverAurasDependencies = ignored -- compatibility with prior saved runtime state

end

local function EnsureProfileShape(profile)
    if type(profile) ~= "table" then
        profile = {}
    end
    if type(profile.addons) ~= "table" then
        profile.addons = {}
    end
    return profile
end

local function GetPlayerClass()
    if type(UnitClass) == "function" then
        local ok, localized, token = pcall(UnitClass, "player")
        if ok then
            return token or "UNKNOWN", localized or token or "Unknown class"
        end
    end
    return "UNKNOWN", "Unknown class"
end

local function GetActiveRole()
    if not db then
        return nil, "UNKNOWN", "Unknown class"
    end
    local classToken, className = GetPlayerClass()
    local role = db.activeRoleByClass[classToken]
    for _, item in ipairs(ROLE_TYPES) do
        if item.key == role then
            return role, classToken, className
        end
    end
    return nil, classToken, className
end

local function EnsureClassRoleProfile(role)
    local classToken = GetPlayerClass()
    if type(db.classRoleProfiles[classToken]) ~= "table" then
        db.classRoleProfiles[classToken] = {}
    end
    local profile = db.classRoleProfiles[classToken][role]
    if type(profile) ~= "table" then
        profile = { locations = DeepCopy(db.locations) }
        db.classRoleProfiles[classToken][role] = profile
    end
    if type(profile.locations) ~= "table" then
        profile.locations = DeepCopy(db.locations)
    end
    for _, location in ipairs(LOCATION_TYPES) do
        local locationData = profile.locations[location.key]
        if type(locationData) ~= "table" then
            local base = db.locations[location.key]
            locationData = DeepCopy(base or {})
            profile.locations[location.key] = locationData
        end
        if type(locationData.profiles) ~= "table" then
            locationData.profiles = {}
        end
        if type(locationData.profiles.Default) ~= "table" then
            locationData.profiles.Default = { addons = {} }
        end
        if type(locationData.profiles.Default.addons) ~= "table" then
            locationData.profiles.Default.addons = {}
        end
        if type(locationData.activeProfile) ~= "string"
            or type(locationData.profiles[locationData.activeProfile]) ~= "table" then
            locationData.activeProfile = "Default"
        end
    end
    return profile
end

local function GetLocationData(locationKey)
    if not db then
        return nil
    end
    local role, classToken = GetActiveRole()
    if role then
        local classProfiles = db.classRoleProfiles[classToken]
        local roleProfile = type(classProfiles) == "table" and classProfiles[role] or nil
        local roleLocations = type(roleProfile) == "table" and roleProfile.locations or nil
        local roleData = type(roleLocations) == "table" and roleLocations[locationKey] or nil
        if type(roleData) == "table" then
            return roleData
        end
    end
    local data = db.locations[locationKey]
    if type(data) ~= "table" then
        return nil
    end
    return data
end

local function GetActiveProfile(locationKey)
    local data = GetLocationData(locationKey)
    if not data then
        return nil
    end
    local name = data.activeProfile or "Default"
    local profile = data.profiles and data.profiles[name]
    if type(profile) ~= "table" then
        name = "Default"
        data.activeProfile = name
        profile = data.profiles[name]
    end
    if type(profile) ~= "table" then
        profile = { addons = {} }
        data.profiles[name] = profile
    end
    if type(profile.addons) ~= "table" then
        profile.addons = {}
    end
    return profile, name
end

GetSavedClassRoleProfileInfo = function(locationKey)
    if not db or type(locationKey) ~= "string" then
        return nil
    end

    local role, classToken, className = GetActiveRole()
    if not role then
        return nil
    end

    local classProfiles = db.classRoleProfiles and db.classRoleProfiles[classToken]
    local roleProfile = type(classProfiles) == "table" and classProfiles[role] or nil
    local roleLocations = type(roleProfile) == "table" and roleProfile.locations or nil
    local locationData = type(roleLocations) == "table" and roleLocations[locationKey] or nil
    if type(locationData) ~= "table" or type(locationData.profiles) ~= "table" then
        return nil
    end

    local profileName = locationData.activeProfile or "Default"
    local profile = locationData.profiles[profileName]
    if type(profile) ~= "table" then
        profile = locationData.profiles.Default
    end
    if type(profile) ~= "table" or type(profile.addons) ~= "table" then
        return nil
    end

    return tostring(className) .. " - " .. tostring(role)
end

local function GetReloadProfileSetLabel(locationKey)
    return GetSavedClassRoleProfileInfo(locationKey) or "Standard profiles"
end

local function GetZoneName()
    local candidates = { "GetRealZoneText", "GetZoneText", "GetSubZoneText" }
    for _, globalName in ipairs(candidates) do
        local func = _G[globalName]
        if type(func) == "function" then
            local ok, value = pcall(func)
            if ok and type(value) == "string" and value ~= "" then
                return value
            end
        end
    end
    return "Unknown area"
end

local function GetPlayerMapID()
    if C_Map and type(C_Map.GetBestMapForUnit) == "function" then
        local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
        if ok and type(mapID) == "number" then
            return mapID
        end
    end
    return nil
end

local function DetectLocation()
    local zoneName = GetZoneName()
    local mapID = GetPlayerMapID()
    local instanceName, instanceType, difficultyID, difficultyName, maxPlayers,
        dynamicDifficulty, isDynamic, instanceID

    if type(GetInstanceInfo) == "function" then
        local ok
        ok, instanceName, instanceType, difficultyID, difficultyName, maxPlayers,
            dynamicDifficulty, isDynamic, instanceID = pcall(GetInstanceInfo)
        if not ok then
            instanceName, instanceType, instanceID = nil, nil, nil
        end
    end
    if not instanceType and type(IsInInstance) == "function" then
        local ok, inside, detectedType = pcall(IsInInstance)
        if ok and inside and type(detectedType) == "string" then
            instanceType = detectedType
        end
    end

    local zoneLower = tostring(zoneName or ""):lower()
    local instanceLower = tostring(instanceName or ""):lower()

    -- Fishing takes priority over the normal outdoor/city classification whenever
    -- a fishing rod is equipped. Check both weapon slots for client compatibility.
    local function hasFishingRodEquipped()
        local getLink = _G and _G.GetInventoryItemLink
        if type(getLink) ~= "function" then return false end
        for _, slot in ipairs({ 16, 17 }) do
            local ok, link = pcall(getLink, "player", slot)
            if ok and type(link) == "string" and link ~= "" then
                local instant = _G and _G.GetItemInfoInstant
                if type(instant) == "function" then
                    local infoOK, _, itemType, itemSubType = pcall(instant, link)
                    if infoOK then
                        local typeText = tostring(itemType or ""):lower()
                        local subTypeText = tostring(itemSubType or ""):lower()
                        if subTypeText:find("fishing", 1, true)
                            or typeText:find("fishing", 1, true) then
                            return true
                        end
                    end
                end
                local getInfo = _G and _G.GetItemInfo
                if type(getInfo) == "function" then
                    local infoOK, itemName, _, _, _, _, _, subType = pcall(getInfo, link)
                    local nameText = tostring(itemName or ""):lower()
                    local subTypeText = tostring(subType or ""):lower()
                    if subTypeText:find("fishing", 1, true)
                        or nameText:find("fishing pole", 1, true)
                        or nameText:find("fishing rod", 1, true) then
                        return true
                    end
                end
                local bracketName = link:match("%[(.-)%]")
                if bracketName then
                    local nameText = bracketName:lower()
                    if nameText:find("fishing pole", 1, true)
                        or nameText:find("fishing rod", 1, true) then
                        return true
                    end
                end
            end
        end
        return false
    end

    if hasFishingRodEquipped() then
        return "fishing", zoneName, instanceName, mapID, instanceID, instanceType
    end

    if instanceType == "raid" then
        return "raid", zoneName, instanceName, mapID, instanceID, instanceType
    elseif instanceType == "pvp" or instanceType == "arena" then
        return "battleground", zoneName, instanceName, mapID, instanceID, instanceType
    elseif instanceType == "party" or instanceType == "scenario" then
        return "instance", zoneName, instanceName, mapID, instanceID, instanceType
    elseif instanceType and instanceType ~= "" and instanceType ~= "none" then
        -- Any other instanced activity uses the general Instance profile.
        return "instance", zoneName, instanceName, mapID, instanceID, instanceType
    end

    -- Only the named major hubs use the City profile; Stranglethorn Vale and
    -- smaller towns/inns remain World unless a fishing rod is equipped.
    if CITY_ZONES[zoneLower] or CITY_ZONES[instanceLower] then
        return "city", zoneName, instanceName, mapID, instanceID, instanceType
    end

    return "world", zoneName, instanceName, mapID, instanceID, instanceType
end

local function GetEffectiveLocation()
    local detectedKey, zoneName, instanceName = DetectLocation()
    local overrideKey = activeTestLocationOverride
    if type(overrideKey) == "string" and LOCATION_LABELS[overrideKey] then
        return overrideKey, zoneName, instanceName, true, detectedKey
    end

    return detectedKey, zoneName, instanceName, false, detectedKey
end

local function RefreshFooter()
    if not footerStatus then
        return
    end

    local dirty = IsDraftDirty()
    if activePage == "settings" and settingsContent and settingsContent.visit then
        -- The Settings page has its own fixed saved-change indicator and hover summary.
        footerStatus:SetText("")
        if settingsContent.savedStatus then settingsContent.savedStatus:Show() end
        if settingsContent.changesInfoButton then settingsContent.changesInfoButton:Show() end
        if settingsContent.resetDefaultsButton then settingsContent.resetDefaultsButton:Show() end
    else
        if settingsContent and settingsContent.savedStatus then settingsContent.savedStatus:Hide() end
        if settingsContent and settingsContent.changesInfoButton then settingsContent.changesInfoButton:Hide() end
        if settingsContent and settingsContent.resetDefaultsButton then settingsContent.resetDefaultsButton:Hide() end
    end
    if activePage ~= "settings" and dirty then
        footerStatus:SetText("|cffffcc66Changes not saved|r")
    elseif activePage ~= "settings" and pendingReload then
        footerStatus:SetText("|cff80ff80All changes saved|r  |cffffcc66(reload required)|r")
    elseif activePage ~= "settings" and pendingApplication then
        footerStatus:SetText("|cffffcc66Waiting for combat to end before applying profile|r")
    elseif activePage ~= "settings" and roleApplyChoicePending then
        footerStatus:SetText("|cffffcc66Choose when to apply the selected role profile|r")
    elseif activePage ~= "settings" and pendingRoleApplication then
        footerStatus:SetText("|cffffcc66Role profile will apply when settings close|r")
    elseif activePage ~= "settings" and sessionHasSavedChange then
        footerStatus:SetText("|cff80ff80All changes saved|r")
    elseif activePage ~= "settings" then
        footerStatus:SetText("")
    end

    if saveButton then
        if activePage == "settings" then
            saveButton:Hide()
        else
            saveButton:Show()
            saveButton:SetEnabled(dirty or db.hasSavedAddonSettings ~= true)
        end
    end
    if discardButton then
        if activePage == "settings" then
            discardButton:Hide()
        else
            discardButton:Show()
            discardButton:SetEnabled(dirty)
        end
    end
    if reloadButton then
        reloadButton:ClearAllPoints()
        if activePage == "settings" and settingsContent and settingsContent.resetDefaultsButton then
            reloadButton:SetPoint("RIGHT", settingsContent.resetDefaultsButton, "LEFT", -8, 0)
        elseif discardButton then
            reloadButton:SetPoint("RIGHT", discardButton, "LEFT", -8, 0)
        end
        if pendingReload then
            reloadButton:Show()
        else
            reloadButton:Hide()
        end
    end
end

local function ColorsEqual(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    return math.abs((tonumber(a.r) or 0) - (tonumber(b.r) or 0)) < 0.001
        and math.abs((tonumber(a.g) or 0) - (tonumber(b.g) or 0)) < 0.001
        and math.abs((tonumber(a.b) or 0) - (tonumber(b.b) or 0)) < 0.001
end

IsDraftDirty = function()
    if not uiReady then return false end
    if activePage ~= "settings" and forceDraftDirty then return true end
    if activePage == "settings" then
        local settings = draft.settings or {}
        return settings.chatLogMessages ~= (db.enableChatLogMessages ~= false)
            or settings.minimapEnabled ~= (db.minimap.hidden ~= true)
            or settings.bronzeBorderMode ~= (db.minimap.bronzeBorderMode or "behind")
            or settings.idleFadeEnabled ~= (db.minimap.idleFadeEnabled == true)
            or settings.tooltipShowAddons ~= (db.minimap.showTooltipAddons == true)
            or settings.tooltipShowRole ~= (db.minimap.showTooltipRole ~= false)
            or settings.tooltipShowClass ~= (db.minimap.showTooltipClass ~= false)
            or settings.tooltipShowSync ~= (db.minimap.showTooltipSync ~= false)
            or settings.tooltipShowTitle ~= (db.minimap.showTooltipTitle ~= false)
            or settings.tooltipShowLocationType ~= (db.minimap.showTooltipLocationType ~= false)
            or settings.tooltipShowZone ~= (db.minimap.showTooltipZone ~= false)
            or settings.syncBorderRainbow ~= (db.minimap.syncBorderRainbow == true)
            or settings.unsyncBorderRainbow ~= (db.minimap.syncBorderRainbowUnsynced == true)
            or settings.syncBorderPulse ~= (db.minimap.syncBorderPulseSynced == true)
            or settings.syncBorderTwirl ~= (db.minimap.syncBorderTwirlSynced == true)
            or settings.syncBorderFlash ~= (db.minimap.syncBorderFlashSynced == true)
            or settings.unsyncBorderPulse ~= (db.minimap.syncBorderPulseUnsynced == true)
            or settings.unsyncBorderTwirl ~= (db.minimap.syncBorderTwirlUnsynced == true)
            or settings.unsyncBorderFlash ~= (db.minimap.syncBorderFlashUnsynced == true)
            or settings.syncTwirlSpeed ~= (tonumber(db.minimap.syncBorderTwirlSpeedSynced) or 1.5)
            or settings.unsyncTwirlSpeed ~= (tonumber(db.minimap.syncBorderTwirlSpeedUnsynced) or 1.5)
            or settings.syncPulseStep ~= (tonumber(db.minimap.syncBorderPulseStepSynced) or 5)
            or settings.syncFlashStep ~= (tonumber(db.minimap.syncBorderFlashStepSynced) or 5)
            or settings.unsyncPulseStep ~= (tonumber(db.minimap.syncBorderPulseStepUnsynced) or 5)
            or settings.unsyncFlashStep ~= (tonumber(db.minimap.syncBorderFlashStepUnsynced) or 5)
            or settings.syncInnerThickness ~= (tonumber(db.minimap.syncBorderInnerThicknessSynced) or 0)
            or settings.syncOuterThickness ~= (tonumber(db.minimap.syncBorderOuterThicknessSynced) or 0)
            or settings.unsyncInnerThickness ~= (tonumber(db.minimap.syncBorderInnerThicknessUnsynced) or 0)
            or settings.unsyncOuterThickness ~= (tonumber(db.minimap.syncBorderOuterThicknessUnsynced) or 0)
            or math.abs((tonumber(settings.idleOpacity) or 100)
                - math.floor((tonumber(db.minimap.idleAlpha) or DEFAULT_IDLE_ALPHA) * 100 + 0.5)) > 0.5
            or not ColorsEqual(settings.syncBorderColor, db.minimap.syncBorderColorSynced)
            or not ColorsEqual(settings.unsyncBorderColor, db.minimap.syncBorderColorUnsynced)
    end
    local savedProfile = GetActiveProfile(activeLocation)
    local saved = savedProfile and savedProfile.addons or {}
    for name, value in pairs(saved) do
        if draft.addons[name] ~= value then return true end
    end
    for name, value in pairs(draft.addons) do
        if saved[name] ~= value then return true end
    end
    return false
end

local function LoadDraft()
    forceDraftDirty = false
    if activePage == "settings" then
        draft = {
            addons = {},
            settings = {
                chatLogMessages = db.enableChatLogMessages ~= false,
                minimapEnabled = db.minimap.hidden ~= true,
                bronzeBorderMode = db.minimap.bronzeBorderMode or "behind",
                idleFadeEnabled = db.minimap.idleFadeEnabled == true,
                tooltipShowAddons = db.minimap.showTooltipAddons == true,
                tooltipShowRole = db.minimap.showTooltipRole ~= false,
                tooltipShowClass = db.minimap.showTooltipClass ~= false,
                tooltipShowSync = db.minimap.showTooltipSync ~= false,
                tooltipShowTitle = db.minimap.showTooltipTitle ~= false,
                tooltipShowLocationType = db.minimap.showTooltipLocationType ~= false,
                tooltipShowZone = db.minimap.showTooltipZone ~= false,
                syncBorderRainbow = db.minimap.syncBorderRainbow == true,
                syncBorderPulse = db.minimap.syncBorderPulseSynced == true,
                syncBorderTwirl = db.minimap.syncBorderTwirlSynced ~= false,
                syncBorderFlash = db.minimap.syncBorderFlashSynced == true,
                syncBorderColor = DeepCopy(db.minimap.syncBorderColorSynced),
                unsyncBorderRainbow = db.minimap.syncBorderRainbowUnsynced == true,
                unsyncBorderPulse = db.minimap.syncBorderPulseUnsynced ~= false,
                unsyncBorderTwirl = db.minimap.syncBorderTwirlUnsynced ~= false,
                unsyncBorderFlash = db.minimap.syncBorderFlashUnsynced == true,
                unsyncBorderColor = DeepCopy(db.minimap.syncBorderColorUnsynced),
                syncTwirlSpeed = tonumber(db.minimap.syncBorderTwirlSpeedSynced) or 1.5,
                unsyncTwirlSpeed = tonumber(db.minimap.syncBorderTwirlSpeedUnsynced) or 1.5,
                syncPulseStep = tonumber(db.minimap.syncBorderPulseStepSynced) or 5,
                syncFlashStep = tonumber(db.minimap.syncBorderFlashStepSynced) or 5,
                unsyncPulseStep = tonumber(db.minimap.syncBorderPulseStepUnsynced) or 5,
                unsyncFlashStep = tonumber(db.minimap.syncBorderFlashStepUnsynced) or 5,
                syncInnerThickness = tonumber(db.minimap.syncBorderInnerThicknessSynced) or 0,
                syncOuterThickness = tonumber(db.minimap.syncBorderOuterThicknessSynced) or 0,
                unsyncInnerThickness = tonumber(db.minimap.syncBorderInnerThicknessUnsynced) or 0,
                unsyncOuterThickness = tonumber(db.minimap.syncBorderOuterThicknessUnsynced) or 0,
                idleOpacity = math.floor((tonumber(db.minimap.idleAlpha) or DEFAULT_IDLE_ALPHA) * 100 + 0.5),
            },
        }
        if RefreshSettingsPage then
            RefreshSettingsPage()
        end
        return
    end
    local profile = GetActiveProfile(activeLocation)
    draft = { addons = DeepCopy(profile and profile.addons or {}), settings = {} }
end

local function SaveDraft(suppressApply, suppressSettingsRefresh)
    local wasDirty = IsDraftDirty()
    if activePage == "settings" then
        local settings = draft.settings or {}
        db.enableChatLogMessages = settings.chatLogMessages ~= false
        db.minimap.hidden = settings.minimapEnabled ~= true
        db.minimap.hide = db.minimap.hidden
        local bronzeBorderMode = settings.bronzeBorderMode
        if bronzeBorderMode ~= "standalone" and bronzeBorderMode ~= "off" then
            bronzeBorderMode = "behind"
        end
        db.minimap.bronzeBorderMode = bronzeBorderMode
        db.minimap.idleFadeEnabled = settings.idleFadeEnabled == true
        db.minimap.showTooltipAddons = settings.tooltipShowAddons == true
        db.minimap.showTooltipRole = settings.tooltipShowRole ~= false
        db.minimap.showTooltipClass = settings.tooltipShowClass ~= false
        db.minimap.showTooltipSync = settings.tooltipShowSync ~= false
        db.minimap.showTooltipTitle = settings.tooltipShowTitle ~= false
        db.minimap.showTooltipLocationType = settings.tooltipShowLocationType ~= false
        db.minimap.showTooltipZone = settings.tooltipShowZone ~= false
        db.minimap.syncBorderEnabled = true
        db.minimap.syncBorderRainbow = settings.syncBorderRainbow == true
        db.minimap.syncBorderPulseSynced = settings.syncBorderPulse == true
        db.minimap.syncBorderTwirlSynced = settings.syncBorderTwirl == true
        db.minimap.syncBorderFlashSynced = settings.syncBorderFlash == true
        db.minimap.syncBorderRainbowUnsynced = settings.unsyncBorderRainbow == true
        db.minimap.syncBorderPulseUnsynced = settings.unsyncBorderPulse == true
        db.minimap.syncBorderTwirlUnsynced = settings.unsyncBorderTwirl == true
        db.minimap.syncBorderFlashUnsynced = settings.unsyncBorderFlash == true
        db.minimap.syncBorderColorSynced = DeepCopy(settings.syncBorderColor or { r = 0.20, g = 0.95, b = 0.38 })
        db.minimap.syncBorderColorUnsynced = DeepCopy(settings.unsyncBorderColor or { r = 1, g = 0.12, b = 0.12 })
        db.minimap.syncBorderTwirlSpeedSynced = math.max(0.1, math.min(3.5, tonumber(settings.syncTwirlSpeed) or 1.5))
        db.minimap.syncBorderTwirlSpeedUnsynced = math.max(0.1, math.min(3.5, tonumber(settings.unsyncTwirlSpeed) or 1.5))
        db.minimap.rainbowSpeed = db.minimap.syncBorderTwirlSpeedSynced

        local effectSteps = { 0.25, 0.40, 0.60, 1.00, 1.50, 1.75, 2.00, 2.50, 3.00, 3.50 }
        db.minimap.syncBorderPulseStepSynced = math.max(1, math.min(10, math.floor((tonumber(settings.syncPulseStep) or 5) + 0.5)))
        db.minimap.syncBorderFlashStepSynced = math.max(1, math.min(10, math.floor((tonumber(settings.syncFlashStep) or 5) + 0.5)))
        db.minimap.syncBorderPulseStepUnsynced = math.max(1, math.min(10, math.floor((tonumber(settings.unsyncPulseStep) or 5) + 0.5)))
        db.minimap.syncBorderFlashStepUnsynced = math.max(1, math.min(10, math.floor((tonumber(settings.unsyncFlashStep) or 5) + 0.5)))
        db.minimap.syncBorderPulseSpeedSynced = effectSteps[db.minimap.syncBorderPulseStepSynced]
        db.minimap.syncBorderFlashSpeedSynced = effectSteps[db.minimap.syncBorderFlashStepSynced]
        db.minimap.syncBorderPulseSpeedUnsynced = effectSteps[db.minimap.syncBorderPulseStepUnsynced]
        db.minimap.syncBorderFlashSpeedUnsynced = effectSteps[db.minimap.syncBorderFlashStepUnsynced]

        db.minimap.syncBorderInnerThicknessSynced = math.max(0, math.min(25, math.floor((tonumber(settings.syncInnerThickness) or 0) + 0.5)))
        db.minimap.syncBorderOuterThicknessSynced = math.max(0, math.min(8, math.floor((tonumber(settings.syncOuterThickness) or 0) + 0.5)))
        db.minimap.syncBorderInnerThicknessUnsynced = math.max(0, math.min(25, math.floor((tonumber(settings.unsyncInnerThickness) or 0) + 0.5)))
        db.minimap.syncBorderOuterThicknessUnsynced = math.max(0, math.min(8, math.floor((tonumber(settings.unsyncOuterThickness) or 0) + 0.5)))

        local idleOpacity = math.max(0, math.min(100, math.floor((tonumber(settings.idleOpacity) or 100) + 0.5)))
        if idleOpacity < 15 then idleOpacity = 0 end
        db.minimap.idleAlpha = idleOpacity / 100
        if minimapButton and minimapButton.UpdateBorderTexture then
            minimapButton:UpdateBorderTexture()
        end
        if minimapButton and minimapButton.ApplyMinimapBorderMode then
            minimapButton:ApplyMinimapBorderMode()
        end
        if minimapButton then
            if db.minimap.hidden then
                minimapButton:Hide()
            else
                minimapButton:Show()
                minimapButton:SetAlpha(1)
                minimapButton.lastHoverTime = GetTimeSafe()
                if minimapButton.UpdateBorderTexture then minimapButton:UpdateBorderTexture() end
            end
        end
        if RefreshSynchronizationDisplays then RefreshSynchronizationDisplays() end
        if wasDirty then
            sessionHasSavedChange = true
        end
        forceDraftDirty = false
        if RefreshSettingsPage and not suppressSettingsRefresh then
            RefreshSettingsPage()
        end
        RefreshFooter()
        return true
    end

    local profile = GetActiveProfile(activeLocation)
    if not profile then
        return false
    end
    profile.addons = DeepCopy(draft.addons or {})
    db.hasSavedAddonSettings = true
    forceDraftDirty = false
    if wasDirty then
        sessionHasSavedChange = true
    end
    RefreshFooter()
    if not suppressApply and currentLocation == activeLocation then
        ApplyLocationProfile("saved profile")
    end
    return true
end

local function DiscardDraft()
    LoadDraft()
    if activePage == "settings" then
        if RefreshSettingsPage then
            RefreshSettingsPage()
        end
    else
        RefreshAddonList()
    end
    RefreshFooter()
end

local function ApplyDeferredRoleProfile()
    if not pendingRoleApplication then
        return
    end
    local reason = pendingRoleApplyReason or "role profile selected for settings close"
    pendingRoleApplication = false
    pendingRoleApplyReason = nil
    ApplyLocationProfile(reason, true)
end

local function ClosePanelNow()
    if not panel then return end
    ApplyDeferredRoleProfile()
    internalHide = true
    panel:Hide()
    internalHide = false
    local showAfterClose = panel.reloadPromptAfterClose == true
    panel.reloadPromptAfterClose = false
    if showAfterClose and pendingReload then ShowReloadPrompt() end
end

ShowSetupPrompt = function()
    if not db or db.hasSavedAddonSettings == true or setupPromptShownThisSession then
        return
    end
    setupPromptShownThisSession = true
    if type(StaticPopupDialogs) ~= "table" or type(StaticPopup_Show) ~= "function" then
        Print("Forever Addon Manager Plus+ is not yet configured. Save your settings to stop this message from appearing in the future.")
        return
    end
    StaticPopupDialogs["FAMP_SETUP_REQUIRED"] = {
        text = "Forever Addon Manager Plus+ is not configured yet.\n\nOpen the manager and save your initial addon profiles to finish setup.",
        button1 = "Got It",
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
    StaticPopup_Show("FAMP_SETUP_REQUIRED")
end

local function CreateUnsavedDialog()
    if unsavedDialog then
        return
    end

    unsavedDialog = CreateFrame("Frame", "ForeverAddonManagerPlusUnsavedDialog", UIParent, "UIPanelDialogTemplate")
    unsavedDialog:SetSize(500, 190)
    unsavedDialog:SetPoint("CENTER")
    unsavedDialog:SetFrameStrata("DIALOG")
    unsavedDialog:SetFrameLevel(200)
    unsavedDialog:EnableMouse(true)
    unsavedDialog:Hide()

    unsavedDialog:SetScript("OnHide", function()
        if pendingNavigation then
            pendingNavigation = nil
        end
    end)

    local text = unsavedDialog:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("TOPLEFT", unsavedDialog, "TOPLEFT", 24, -34)
    text:SetPoint("TOPRIGHT", unsavedDialog, "TOPRIGHT", -24, -34)
    text:SetHeight(94)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    if text.SetWordWrap then text:SetWordWrap(true) end
    text:SetText("You have unsaved changes on this page.\n\nIf you leave without saving, these addon selections will be lost. Save this page before continuing, discard its changes, or stay here to keep editing.")

    local function centerDialogButtonText(button)
        local label = button and button.GetFontString and button:GetFontString()
        if not label then return end
        label:ClearAllPoints()
        label:SetPoint("CENTER", button, "CENTER", 0, 0)
        local availableWidth = math.max(12, button:GetWidth() - 14)
        label:SetWidth(availableWidth)
        label:SetJustifyH("CENTER")
        if label.SetJustifyV then label:SetJustifyV("MIDDLE") end
        if label.SetWordWrap then label:SetWordWrap(false) end
        local font, fontSize, fontFlags = label:GetFont()
        if font and fontSize and label.GetStringWidth then
            local fittedSize = fontSize
            while fittedSize > 9 and label:GetStringWidth() > availableWidth do
                fittedSize = fittedSize - 0.5
                label:SetFont(font, fittedSize, fontFlags)
            end
        end
    end

    local save = CreateFrame("Button", nil, unsavedDialog, "UIPanelButtonTemplate")
    save:SetSize(142, 28)
    save:SetPoint("BOTTOMLEFT", unsavedDialog, "BOTTOMLEFT", 29, 16)
    save:SetText("Save Page & Continue")
    centerDialogButtonText(save)
    save:SetScript("OnClick", function()
        local action = pendingNavigation
        pendingNavigation = nil
        unsavedDialog:Hide()
        -- This route saves the page only; the caller decides when to apply its addon changes.
        SaveDraft(true)
        if action then
            action()
        end
    end)

    local discard = CreateFrame("Button", nil, unsavedDialog, "UIPanelButtonTemplate")
    discard:SetSize(142, 28)
    discard:SetPoint("LEFT", save, "RIGHT", 8, 0)
    discard:SetText("Discard & Continue")
    centerDialogButtonText(discard)
    discard:SetScript("OnClick", function()
        local action = pendingNavigation
        pendingNavigation = nil
        unsavedDialog:Hide()
        DiscardDraft()
        if action then
            action()
        end
    end)

    local stay = CreateFrame("Button", nil, unsavedDialog, "UIPanelButtonTemplate")
    stay:SetSize(142, 28)
    stay:SetPoint("LEFT", discard, "RIGHT", 8, 0)
    stay:SetText("Stay Here")
    centerDialogButtonText(stay)
    stay:SetScript("OnClick", function()
        pendingNavigation = nil
        unsavedDialog:Hide()
    end)
end

local function RequestNavigation(action)
    if not IsDraftDirty() then
        if action then
            action()
        end
        return
    end

    CreateUnsavedDialog()
    pendingNavigation = action
    unsavedDialog:Show()
end

UpdateReloadPromptDialog = function()
    if not reloadPromptDialog then
        return
    end

    local locationLabel = LOCATION_LABELS[currentLocation] or "Detecting"
    local profileSetLabel = GetReloadProfileSetLabel(currentLocation)

    if reloadPromptDialog.locationText then
        reloadPromptDialog.locationText:SetText(
            "Current location type: |cffc78bfa" .. locationLabel .. "|r")
    end
    if reloadPromptDialog.profileText then
        reloadPromptDialog.profileText:SetText(
            "Profile set: |cffc78bfa" .. profileSetLabel .. "|r")
    end
end

local function CreateReloadPromptDialog()
    if reloadPromptDialog then
        return reloadPromptDialog
    end
    if type(CreateFrame) ~= "function" or not UIParent then
        return nil
    end

    local dialog = CreateFrame("Frame", "ForeverAddonManagerPlusReloadPrompt", UIParent, "UIPanelDialogTemplate")
    local function setReloadPromptEscapeTarget(promptVisible)
        if type(UISpecialFrames) ~= "table" then return end
        for index = #UISpecialFrames, 1, -1 do
            local name = UISpecialFrames[index]
            if name == "ForeverAddonManagerPlusReloadPrompt" or name == "ForeverAddonManagerPlusPanel" then
                table.remove(UISpecialFrames, index)
            end
        end
        if promptVisible then
            table.insert(UISpecialFrames, "ForeverAddonManagerPlusReloadPrompt")
        else
            table.insert(UISpecialFrames, "ForeverAddonManagerPlusPanel")
        end
    end
    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "ForeverAddonManagerPlusReloadPrompt")
    end
    dialog:SetScript("OnShow", function()
        setReloadPromptEscapeTarget(true)
    end)
    dialog:SetSize(500, 210)
    -- Keep the reminder in the upper-middle by default, then restore the player's last position.
    local savedPosition = db and db.reloadPromptPosition
    if type(savedPosition) == "table" and type(savedPosition.point) == "string"
        and type(savedPosition.relativePoint) == "string" then
        dialog:SetPoint(savedPosition.point, UIParent, savedPosition.relativePoint,
            tonumber(savedPosition.x) or 0, tonumber(savedPosition.y) or 0)
    else
        dialog:SetPoint("CENTER", UIParent, "CENTER", 0, UIParent:GetHeight() * 0.25)
    end
    dialog:SetFrameStrata("DIALOG")
    dialog:SetFrameLevel(250)
    dialog:EnableMouse(true)
    dialog:SetMovable(true)
    dialog:RegisterForDrag("LeftButton")
    dialog:SetClampedToScreen(true)
    dialog:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    dialog:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if db then
            local point, _, relativePoint, x, y = self:GetPoint(1)
            if type(point) == "string" and type(relativePoint) == "string" then
                db.reloadPromptPosition = {
                    point = point,
                    relativePoint = relativePoint,
                    x = tonumber(x) or 0,
                    y = tonumber(y) or 0,
                }
            end
        end
    end)
    if type(dialog.SetClampedToScreen) == "function" then
        dialog:SetClampedToScreen(true)
    end

    -- Use the dialog template's title strip so the rainbow name stays centered in the actual title bar.
    local titleText = dialog.title
    if not titleText then
        titleText = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        dialog.title = titleText
    end
    titleText:ClearAllPoints()
    titleText:SetPoint("TOPLEFT", dialog, "TOPLEFT", 12, -8)
    titleText:SetPoint("TOPRIGHT", dialog, "TOPRIGHT", -36, -24)
    titleText:SetHeight(16)
    titleText:SetJustifyH("CENTER")
    titleText:SetJustifyV("MIDDLE")
    titleText:SetWordWrap(false)
    titleText:SetText(RAINBOW_ADDON_NAME)

    local locationText = dialog:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    locationText:SetPoint("TOPLEFT", dialog, "TOPLEFT", 28, -48)
    locationText:SetPoint("TOPRIGHT", dialog, "TOPRIGHT", -24, -48)
    locationText:SetJustifyH("LEFT")
    dialog.locationText = locationText

    local profileText = dialog:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    profileText:SetPoint("TOPLEFT", locationText, "BOTTOMLEFT", 0, -8)
    profileText:SetPoint("TOPRIGHT", locationText, "BOTTOMRIGHT", 0, -8)
    profileText:SetJustifyH("LEFT")
    dialog.profileText = profileText

    local explanation = dialog:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    explanation:SetPoint("TOPLEFT", dialog, "TOPLEFT", 28, -108)
    explanation:SetPoint("TOPRIGHT", dialog, "TOPRIGHT", -24, -108)
    explanation:SetJustifyH("LEFT")
    explanation:SetJustifyV("TOP")
    explanation:SetHeight(42)
    if explanation.SetWordWrap then explanation:SetWordWrap(true) end
    explanation:SetText("Reload Now applies the profile for the location you're in when you click it, then reloads the UI.")
    dialog.explanationText = explanation

    local function centerPromptButtonText(button)
        local label = button and button.GetFontString and button:GetFontString()
        if not label then return end
        label:ClearAllPoints()
        label:SetPoint("CENTER", button, "CENTER", 0, 0)
        local availableWidth = math.max(12, button:GetWidth() - 14)
        label:SetWidth(availableWidth)
        label:SetJustifyH("CENTER")
        if label.SetJustifyV then label:SetJustifyV("MIDDLE") end
        if label.SetWordWrap then label:SetWordWrap(false) end
        local font, fontSize, fontFlags = label:GetFont()
        if font and fontSize and label.GetStringWidth then
            local fittedSize = fontSize
            while fittedSize > 9 and label:GetStringWidth() > availableWidth do
                fittedSize = fittedSize - 0.5
                label:SetFont(font, fittedSize, fontFlags)
            end
        end
    end

    local reloadButton = CreateFrame("Button", nil, dialog, "UIPanelButtonTemplate")
    reloadButton:SetSize(132, 26)
    reloadButton:SetPoint("BOTTOMLEFT", dialog, "BOTTOMLEFT", 22, 18)
    reloadButton:SetText("Reload Now")
    centerPromptButtonText(reloadButton)
    reloadButton:SetScript("OnClick", function()
        ReloadWithCurrentLocation()
    end)

    local laterButton = CreateFrame("Button", nil, dialog, "UIPanelButtonTemplate")
    laterButton:SetSize(100, 26)
    laterButton:SetPoint("LEFT", reloadButton, "RIGHT", 10, 0)
    laterButton:SetText("Later")
    centerPromptButtonText(laterButton)
    laterButton:SetScript("OnClick", function()
        dialog:Hide()
    end)

    local closeButton = dialog.CloseButton or _G[(dialog:GetName() or "") .. "Close"]
    if closeButton then
        closeButton:SetScript("OnClick", function()
            dialog:Hide()
        end)
    end

    dialog:SetScript("OnHide", function()
        setReloadPromptEscapeTarget(false)
        RefreshFooter()
    end)

    reloadPromptDialog = dialog
    UpdateReloadPromptDialog()
    return dialog
end

ShowReloadPrompt = function()
    if IsPlayerOnFastTravelTransport() then
        fastTravelWasActive = true
    end
    if fastTravelWasActive or fastTravelArrivalCheckScheduled then
        if reloadPromptDialog and reloadPromptDialog:IsShown() then
            reloadPromptDialog:Hide()
        end
        return
    end
    if not pendingReload or IsInCombatLockdownSafe() then
        return
    end
    if panel and panel:IsShown() then
        panel.reloadPromptAfterClose = true
        return
    end
    -- Coalesce repeated change events. The timer rechecks the actual live state before
    -- creating/showing any dialog, preventing a startup flash for transient mismatches.
    if panel and panel.reloadPromptScheduled then
        return
    end
    if panel then panel.reloadPromptScheduled = true end
    local function showIfStillNeeded()
        if panel then panel.reloadPromptScheduled = false end
        if IsPlayerOnFastTravelTransport() then
            fastTravelWasActive = true
            if reloadPromptDialog and reloadPromptDialog:IsShown() then reloadPromptDialog:Hide() end
            return
        end
        if fastTravelWasActive or fastTravelArrivalCheckScheduled or not pendingReload or IsInCombatLockdownSafe() then
            return
        end
        if type(GetSynchronizationStatus) ~= "function" then
            -- Login events can schedule this callback before the first scan initializes the function.
            if C_Timer and type(C_Timer.After) == "function" then
                C_Timer.After(0.5, function()
                    if pendingReload and not IsInCombatLockdownSafe() then ShowReloadPrompt() end
                end)
            end
            return
        end
        local synchronized, mismatchCount = GetSynchronizationStatus()
        RefreshSynchronizationDisplays()
        if synchronized or mismatchCount <= 0 or not pendingReload then
            return
        end
        if panel and panel:IsShown() then
            panel.reloadPromptAfterClose = true
            return
        end
        local dialog = CreateReloadPromptDialog()
        if not dialog then
            Print("Addon states have changed. Use the Reload UI button to finish applying them.")
            return
        end
        UpdateReloadPromptDialog()
        if not dialog:IsShown() then
            dialog:Show()
        end
        RefreshFooter()
    end
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(1.25, showIfStillNeeded)
    else
        showIfStillNeeded()
    end
end

local function ShowRoleApplyPrompt(selectionLabel)
    pendingRoleApplication = false
    pendingRoleApplyReason = "class/role profile selected: " .. tostring(selectionLabel)
    roleApplyChoicePending = true

    if type(StaticPopupDialogs) ~= "table" or type(StaticPopup_Show) ~= "function" then
        roleApplyChoicePending = false
        pendingRoleApplication = true
        Print("Selected " .. tostring(selectionLabel) .. ". Its addon profile will be applied when you close the settings window.")
        RefreshFooter()
        return
    end

    StaticPopupDialogs["FAMP_ROLE_APPLY"] = {
        text = "Selected " .. tostring(selectionLabel) .. ". Apply its addon profile now, or wait until you close the manager?",
        button1 = "Apply Now",
        button2 = "When Closing",
        OnAccept = function()
            roleApplyChoicePending = false
            pendingRoleApplication = false
            local reason = pendingRoleApplyReason or "class/role profile selection"
            pendingRoleApplyReason = nil
            ApplyLocationProfile(reason, true)
        end,
        OnCancel = function()
            roleApplyChoicePending = false
            pendingRoleApplication = true
            Print("The selected role profile will be applied when you close the addon settings.")
            RefreshFooter()
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = false,
        preferredIndex = 3,
    }

    local shown = StaticPopup_Show("FAMP_ROLE_APPLY")
    if not shown then
        roleApplyChoicePending = false
        pendingRoleApplication = true
        Print("Selected " .. tostring(selectionLabel) .. ". Its addon profile will be applied when you close the settings window.")
    end
    RefreshFooter()
end

ApplyLocationProfile = function(reason, force)
    if not db or not currentLocation then
        return
    end
    if not force and (roleApplyChoicePending or pendingRoleApplication) then
        pendingRoleApplyReason = pendingRoleApplyReason or reason or "role profile selection"
        RefreshFooter()
        return
    end
    if IsInCombatLockdownSafe() then
        pendingApplication = true
        pendingReloadReason = reason or "location change"
        RefreshFooter()
        return
    end

    pendingApplication = false
    local profile, profileName = GetActiveProfile(currentLocation)
    if not profile then
        return
    end

    local changedCount = 0
    local failures = {}
    local requestedChanges = {}
    for folderName, desired in pairs(profile.addons) do
        if type(desired) == "boolean" and installedAddons[folderName] and not IsLockedAddon(folderName) then
            local current = GetAddonEnabled(folderName)
            if current ~= nil and current ~= desired then
                local ok, err = SetAddonEnabled(folderName, desired)
                if ok then
                    requestedChanges[#requestedChanges + 1] = { name = folderName, enabled = desired }
                else
                    failures[#failures + 1] = folderName .. ": " .. tostring(err)
                end
            end
        end
    end

    if C_AddOns and type(C_AddOns.SaveAddOns) == "function" then
        pcall(C_AddOns.SaveAddOns)
    end

    -- Check the saved states after the batch is written, not while the client is still collecting changes.
    for _, change in ipairs(requestedChanges) do
        local actual = GetAddonEnabled(change.name)
        if actual ~= nil and actual ~= change.enabled then
            failures[#failures + 1] = change.name .. ": The client did not accept the requested state."
        else
            changedCount = changedCount + 1
            if installedAddons[change.name] then
                installedAddons[change.name].enabled = change.enabled
            end
        end
    end

    if changedCount > 0 then
        pendingReload = true
        pendingReloadReason = LOCATION_LABELS[currentLocation] .. " / " .. tostring(profileName)
        Print(tostring(changedCount) .. " addon state(s) staged for " .. pendingReloadReason .. ". A reload is required.")
        ShowReloadPrompt()
    end

    if #failures > 0 then
        Print(tostring(#failures) .. " addon state(s) could not be changed:")
        for index = 1, math.min(#failures, 8) do
            Print("  " .. failures[index])
        end
        if #failures > 8 then
            Print("  and " .. tostring(#failures - 8) .. " more.")
        end
    end

    if RefreshAddonList then
        RefreshAddonList()
    end
    RefreshSynchronizationDisplays()
    RefreshFooter()
end

local function ScheduleFastTravelArrivalCheck()
    if fastTravelArrivalCheckScheduled then
        return
    end

    fastTravelArrivalCheckScheduled = true
    local function finishArrivalCheck()
        fastTravelArrivalCheckScheduled = false
        -- A second ride may have started while the arrival data was settling.
        if IsPlayerOnFastTravelTransport() then
            fastTravelWasActive = true
            if reloadPromptDialog and reloadPromptDialog:IsShown() then
                reloadPromptDialog:Hide()
            end
            return
        end
        CheckLocation()
    end

    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(FAST_TRAVEL_ARRIVAL_SETTLE_DELAY, finishArrivalCheck)
    else
        finishArrivalCheck()
    end
end

CheckLocation = function()
    if not db then
        return
    end

    -- Do not select profiles or present reload reminders for zones crossed while
    -- the player is riding a flight path or another client-recognized vehicle.
    if IsPlayerOnFastTravelTransport() then
        fastTravelWasActive = true
        fastTravelArrivalCheckScheduled = false
        if reloadPromptDialog and reloadPromptDialog:IsShown() then
            reloadPromptDialog:Hide()
        end
        return
    end

    -- Wait briefly after the ride ends so the final zone/instance information is stable.
    if fastTravelWasActive then
        fastTravelWasActive = false
        ScheduleFastTravelArrivalCheck()
        return
    end
    if fastTravelArrivalCheckScheduled then
        return
    end

    local key, zoneName, instanceName = GetEffectiveLocation()
    currentLocationName = zoneName or instanceName or "Unknown area"

    if key ~= currentLocation then
        local previous = currentLocation
        currentLocation = key
        if previous then
            PrintLocationChange(key)
        end
        ApplyLocationProfile(previous and "location change" or "initial location")
        RefreshLocationHeader()
        if UpdateReloadPromptDialog then
            UpdateReloadPromptDialog()
        end
        -- If an earlier change still needs a reload, a newly detected type should bring back a dismissed reminder.
        if pendingReload then
            ShowReloadPrompt()
        end
    elseif pendingApplication and not IsInCombatLockdownSafe() then
        ApplyLocationProfile(pendingReloadReason or "deferred location change")
        if pendingReload then
            ShowReloadPrompt()
        end
    else
        RefreshLocationHeader()
    end
end

ReloadWithCurrentLocation = function()
    if not pendingReload then
        Print("No addon reload is waiting.")
        return
    end
    if IsInCombatLockdownSafe() then
        Print("Reload is unavailable during combat. The reload reminder will stay available.")
        return
    end

    -- Recheck and stage the profile for the player's location at the moment Reload Now is clicked.
    CheckLocation()
    if roleApplyChoicePending then
        Print("Choose how to apply the selected class/role profile before reloading.")
        return
    end
    if pendingRoleApplication then
        ApplyDeferredRoleProfile()
    end
    ApplyLocationProfile("reload requested for current location", true)

    if pendingApplication then
        Print("The current location profile is still waiting to be applied.")
        return
    end
    if type(ReloadUI) == "function" then
        ReloadUI()
    end
end

local function MakeButton(parent, text, width, height)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    local buttonWidth = width or 100
    button:SetSize(buttonWidth, height or 24)
    button:SetText(text or "")
    local label = button:GetFontString()
    if label then
        label:ClearAllPoints()
        label:SetPoint("CENTER", button, "CENTER", 0, 0)
        local availableWidth = math.max(12, buttonWidth - 16)
        label:SetWidth(availableWidth)
        label:SetJustifyH("CENTER")
        if label.SetJustifyV then label:SetJustifyV("MIDDLE") end
        if label.SetWordWrap then label:SetWordWrap(false) end
        -- Keep button captions inside their borders on all UI scales.
        local font, fontSize, fontFlags = label:GetFont()
        if font and fontSize and label.GetStringWidth then
            local fittedSize = fontSize
            while fittedSize > 9 and label:GetStringWidth() > availableWidth do
                fittedSize = fittedSize - 0.5
                label:SetFont(font, fittedSize, fontFlags)
            end
        end
    end
    return button
end

local function MakeLabel(parent, text, template)
    local label = parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormal")
    label:SetText(text or "")
    return label
end

local function ResetGameTooltipFonts()
    if not GameTooltip then
        return
    end
    for index = 1, 40 do
        local left = _G["GameTooltipTextLeft" .. index]
        if left and left.SetFontObject then
            if GameTooltipText then
                left:SetFontObject(GameTooltipText)
            end
        end
        local right = _G["GameTooltipTextRight" .. index]
        if right and right.SetFontObject and GameTooltipText then
            right:SetFontObject(GameTooltipText)
        end
    end
end

local function PrepareGameTooltip(owner, anchor)
    if not GameTooltip then
        return false
    end
    GameTooltip:Hide()
    GameTooltip:ClearLines()
    ResetGameTooltipFonts()
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    return true
end

local function AddHelpTooltip(frame, title, message)
    frame:SetScript("OnEnter", function(self)
        if not PrepareGameTooltip(self, "ANCHOR_RIGHT") then
            return
        end
        GameTooltip:AddLine(title, 1, 0.82, 0.25, true)
        GameTooltip:AddLine(message, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

local function AddonSort(a, b)
    local aTitle = (a.title or a.name):lower()
    local bTitle = (b.title or b.name):lower()
    if aTitle == bTitle then
        return a.name:lower() < b.name:lower()
    end
    return aTitle < bTitle
end

local function GetAddonRuntimePresentation(item)
    if not item.installed then
        return "Not installed • saved settings retained", 0.62, 0.66, 0.74
    end
    if item.currentEnabled == false then
        if item.loaded == true then
            return "Disabled • still loaded until reload", 1.0, 0.36, 0.36
        end
        return "Disabled", 1.0, 0.36, 0.36
    end
    if item.loaded == true and item.loadable ~= false then
        return "Running", 0.28, 1.0, 0.42
    end
    if item.currentEnabled == true and item.loaded == false
        and (item.loadOnDemand == true or item.situationalDependency == true) then
        return "Enabled • available when needed", 0.28, 1.0, 0.42
    end
    if item.loaded == false then
        if item.loadReason == "DEP_DISABLED" then
            return "Not running • dependency unavailable", 0.78, 0.72, 0.42
        end
        if item.currentEnabled == true then
            return "Enabled • not currently loaded", 0.78, 0.72, 0.42
        end
        return "Not running", 1.0, 0.36, 0.36
    end
    return "Current state unavailable", 0.68, 0.70, 0.76
end

RefreshAddonList = function()
    if not listContent or not db then
        return
    end

    local items = {}
    for folderName, registryEntry in pairs(db.addonRegistry) do
        if type(registryEntry) == "table" then
            local installed = installedAddons[folderName]
            local item = {
                name = folderName,
                title = (installed and installed.title) or registryEntry.title or folderName,
                installed = installed ~= nil,
                loaded = installed and installed.loaded or nil,
                loadable = installed and installed.loadable or nil,
                loadReason = installed and installed.loadReason or nil,
                loadOnDemand = installed and installed.loadOnDemand or false,
                situationalDependency = installed and installed.situationalDependency or false,
                locked = installed and installed.locked or IsLockedAddon(folderName),
            }
            if installed then
                local currentEnabled = GetAddonEnabled(folderName, installed.index)
                if currentEnabled ~= nil then
                    installed.enabled = currentEnabled
                end
                installed.loaded = IsAddonLoaded(folderName)
                installed.loadable, installed.loadReason = GetAddonLoadability(folderName, installed.index)
                item.loaded = installed.loaded
                item.loadable = installed.loadable
                item.loadReason = installed.loadReason
                item.currentEnabled = installed.enabled
            end
            items[#items + 1] = item
        end
    end
    table.sort(items, AddonSort)

    local includeMissing = not showMissingCheck or showMissingCheck:GetChecked()
    local visible = {}
    for _, item in ipairs(items) do
        if item.installed or includeMissing then
            visible[#visible + 1] = item
        end
    end

    local rowHeight = 38
    local width = listScroll and math.max(400, listScroll:GetWidth() - 24) or 900
    listContent:SetWidth(width)
    listContent:SetHeight(math.max(1, #visible * rowHeight))

    for _, row in ipairs(addonRows) do
        row:Hide()
    end

    for index, item in ipairs(visible) do
        local row = addonRows[index]
        if not row then
            row = CreateFrame("Frame", nil, listContent)
            row:SetHeight(rowHeight)
            local background = row:CreateTexture(nil, "BACKGROUND")
            background:SetAllPoints(row)
            row.background = background

            row:EnableMouseWheel(true)
            row:SetScript("OnMouseWheel", function(_, delta)
                if listScroll and listScroll.wheelHandler then
                    listScroll.wheelHandler(delta)
                end
            end)

            local check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
            check:SetPoint("LEFT", row, "LEFT", 4, 0)
            check:EnableMouseWheel(true)
            check:SetScript("OnMouseWheel", function(_, delta)
                if listScroll and listScroll.wheelHandler then
                    listScroll.wheelHandler(delta)
                end
            end)
            row.check = check

            local title = MakeLabel(row, "", "GameFontNormal")
            title:SetPoint("LEFT", check, "RIGHT", 4, 0)
            title:SetWidth(490)
            title:SetJustifyH("LEFT")
            row.title = title

            local state = MakeLabel(row, "", "GameFontHighlightSmall")
            state:SetPoint("RIGHT", row, "RIGHT", -12, 0)
            state:SetWidth(205)
            state:SetJustifyH("LEFT")
            row.state = state

            local statusIcon = row:CreateTexture(nil, "ARTWORK")
            statusIcon:SetSize(14, 14)
            statusIcon:SetPoint("RIGHT", state, "LEFT", -5, 0)
            row.statusIcon = statusIcon

            addonRows[index] = row
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", listContent, "TOPLEFT", 0, -((index - 1) * rowHeight))
        row:SetPoint("TOPRIGHT", listContent, "TOPRIGHT", 0, -((index - 1) * rowHeight))
        row.background:SetColorTexture(index % 2 == 0 and 0.08 or 0.11, 0.09, 0.12, 0.9)

        local profileValue = draft.addons[item.name]
        row.check:SetChecked(profileValue == true)
        row.check:SetEnabled(not item.locked)
        row.check:SetScript("OnClick", function(self)
            draft.addons[item.name] = self:GetChecked() and true or false
            RefreshFooter()
        end)

        local statusText, red, green, blue = GetAddonRuntimePresentation(item)
        local statusTexture = "Interface\\COMMON\\Indicator-Gray"
        if item.installed then
            local running = item.currentEnabled == true and item.loaded == true and item.loadable ~= false
            local availableWhenNeeded = item.currentEnabled == true and item.loaded == false
                and (item.loadOnDemand == true or item.situationalDependency == true)
            if running or availableWhenNeeded then
                statusTexture = "Interface\\COMMON\\Indicator-Green"
            elseif item.currentEnabled == true then
                statusTexture = "Interface\\COMMON\\Indicator-Yellow"
            else
                statusTexture = "Interface\\COMMON\\Indicator-Red"
            end
        end
        row.title:SetText(item.title .. " (" .. item.name .. ")")
        row.title:SetTextColor(0.91, 0.93, 0.97)
        row.statusIcon:SetTexture(statusTexture)
        row.state:SetText(statusText)
        row.state:SetTextColor(red, green, blue)
        row:Show()
    end

    for index = #visible + 1, #addonRows do
        addonRows[index]:Hide()
    end


    if type(listScroll.UpdateScrollChildRect) == "function" then
        listScroll:UpdateScrollChildRect()
    end
    if listScroll then
        local range = listScroll:GetVerticalScrollRange()
        listScroll.targetScroll = math.max(0, math.min(range, listScroll.targetScroll or listScroll:GetVerticalScroll()))
    end
    RefreshSynchronizationDisplays()
end


local function RefreshTabButtonStates()
    for key, button in pairs(tabButtons) do
        local selected = key == activePage
        if button.selectedBorder then
            if selected then
                button.selectedBorder:Show()
            else
                button.selectedBorder:Hide()
            end
        end
        local fontString = button:GetFontString()
        if fontString and button.originalFont then
            local fontPath, fontSize, fontFlags = unpack(button.originalFont)
            fontString:SetFont(fontPath, fontSize, selected and "OUTLINE" or fontFlags)
            if selected then
                fontString:SetTextColor(1, 1, 1)
            else
                fontString:SetTextColor(0.72, 0.74, 0.80)
            end
        end
    end
end

GetSynchronizationStatus = function()
    if not db or not currentLocation then
        return false, 0, 0, "Location not detected", {}
    end
    local profile, profileName = GetActiveProfile(currentLocation)
    if not profile or type(profile.addons) ~= "table" then
        return false, 0, 0, "No saved profile", {}
    end

    local compared, mismatched = 0, 0
    local conflicts = {}
    for folderName, addon in pairs(installedAddons) do
        local desired = profile.addons[folderName]
        if type(desired) == "boolean" and not IsLockedAddon(folderName) then
            local enabled = GetAddonEnabled(folderName, addon.index)
            local loaded = IsAddonLoaded(folderName)
            if type(enabled) == "boolean" then
                compared = compared + 1
                local enabledMismatch = enabled ~= desired
                -- Enabled LoadOnDemand add-ons and declared/known conditional child
                -- modules may remain unloaded until their parent or feature requests them.
                -- Only suppress that runtime-only difference; the actual enabled checkbox
                -- is still compared above and can never be hidden by this exception.
                local dependencyRuntimeIgnored = db._syncIgnoredAddonDependencies
                    and db._syncIgnoredAddonDependencies[tostring(folderName):lower()] == true
                local expectedDeferredLoad = desired == true and enabled == true and loaded == false
                    and (addon.loadOnDemand == true or dependencyRuntimeIgnored)
                local runtimeMismatch = false
                if not enabledMismatch and type(loaded) == "boolean" and loaded ~= desired then
                    runtimeMismatch = not expectedDeferredLoad
                end
                if enabledMismatch or runtimeMismatch then
                    mismatched = mismatched + 1
                    local reason
                    if enabledMismatch then
                        reason = "Saved profile enable state differs from the current character setting."
                    elseif desired == true and enabled == true and loaded == false then
                        reason = "The add-on is enabled but is not loaded, and it is not marked as a LoadOnDemand or conditional dependency module."
                    else
                        reason = "The add-on is disabled but remains loaded until the UI is reloaded."
                    end
                    conflicts[#conflicts + 1] = {
                        name = folderName,
                        title = addon.title or folderName,
                        desired = desired,
                        enabled = enabled,
                        loaded = loaded,
                        loadOnDemand = addon.loadOnDemand == true,
                        situationalDependency = dependencyRuntimeIgnored == true,
                        dependencyParent = addon.situationalDependencyParent,
                        reason = reason,
                    }
                end
            end
        end
    end

    table.sort(conflicts, AddonSort)
    if compared == 0 then
        return false, 0, 0, "No installed addons in this profile", conflicts
    end
    if mismatched > 0 then
        return false, mismatched, compared, tostring(profileName or "Default"), conflicts
    end
    return true, 0, compared, tostring(profileName or "Default"), conflicts
end

local function GetZoneControlColor()
    local pvpType, _, factionName
    if type(GetZonePVPInfo) == "function" then
        local ok, a, b, c = pcall(GetZonePVPInfo)
        if ok then pvpType, factionName = a, c end
    end
    if pvpType == "contested" then
        return "ffffd34e", 1.0, 0.82, 0.30
    end
    local playerFaction
    if type(UnitFactionGroup) == "function" then
        local ok, faction = pcall(UnitFactionGroup, "player")
        if ok then playerFaction = faction end
    end
    local normalizedZoneFaction = type(factionName) == "string" and factionName:lower() or nil
    local normalizedPlayerFaction = type(playerFaction) == "string" and playerFaction:lower() or nil
    if pvpType == "friendly" or (normalizedZoneFaction and normalizedPlayerFaction and normalizedZoneFaction == normalizedPlayerFaction) then
        return "ff54e879", 0.33, 0.91, 0.47
    elseif pvpType == "hostile" or (normalizedZoneFaction and normalizedPlayerFaction and normalizedZoneFaction ~= normalizedPlayerFaction) then
        return "ffff5555", 1.0, 0.33, 0.33
    end
    return "ffd0d3dc", 0.82, 0.84, 0.88
end

RefreshSynchronizationDisplays = function()
    local synchronized, mismatched, compared, detail, conflicts = GetSynchronizationStatus()
    local reloadStateChanged = false
    if currentLocation then
        if mismatched > 0 then
            local reason = tostring(LOCATION_LABELS[currentLocation] or currentLocation) .. " / " .. tostring(detail or "Default")
            if not pendingReload or pendingReloadReason ~= reason then
                reloadStateChanged = true
            end
            pendingReload = true
            pendingReloadReason = reason
        elseif pendingReload then
            pendingReload = false
            pendingReloadReason = nil
            reloadStateChanged = true
            if reloadPromptDialog then
                reloadPromptDialog:Hide()
            end
        end
    end
    if settingsContent.syncStatusLabel then
        if synchronized then
            settingsContent.syncStatusLabel:SetText("|TInterface\\COMMON\\Indicator-Green:16:16:0:0|t  |cff54e879SYNCHRONIZED|r  |cffc5cad4(" .. compared .. " addons match " .. detail .. ")|r")
        elseif compared > 0 then
            local mismatchText = mismatched == 1 and "1 addon state differs" or (tostring(mismatched) .. " addon states differ")
            settingsContent.syncStatusLabel:SetText("|TInterface\\COMMON\\Indicator-Red:16:16:0:0|t  |cffff6868UNSYNCHRONIZED|r  |cffffd36b(" .. mismatchText .. " — reload required)|r")
        else
            settingsContent.syncStatusLabel:SetText("|TInterface\\COMMON\\Indicator-Gray:16:16:0:0|t  |cffffd36b" .. tostring(detail) .. "|r")
        end
    end
    if settingsContent.showConflictsButton then
        if mismatched > 0 then
            settingsContent.showConflictsButton:SetText("Show Conflicts")
            settingsContent.showConflictsButton:Show()
        else
            settingsContent.showConflictsButton:Hide()
        end
    end
    if minimapButton and minimapButton.syncBorder then
        minimapButton.syncBorderState = synchronized and "synced" or "unsynced"
    end
    if reloadStateChanged then
        RefreshFooter()
    end
    return synchronized, mismatched, compared, detail
end

RefreshLocationHeader = function()
    if currentLocationText then
        local zoneColor = GetZoneControlColor()
        currentLocationText:SetText("|cff54e879Current Location Type:|r |cff54e879" .. tostring(LOCATION_LABELS[currentLocation] or "Detecting")
            .. "|r  -  |cffc5cad4Zone:|r |c" .. zoneColor .. tostring(currentLocationName or "Unknown area") .. "|r")
    end
    RefreshSynchronizationDisplays()

    local viewingActiveRuleset = activePage ~= "settings" and currentLocation ~= nil
        and activePage == currentLocation
    if activeRulesetIndicator then
        if viewingActiveRuleset then
            activeRulesetIndicator:Show()
        else
            activeRulesetIndicator:Hide()
        end
    end

    if currentProfileText then
        currentProfileText:SetText("Profile:")
    end

    if RefreshRoleDropdown then
        RefreshRoleDropdown()
    end
    RefreshTabButtonStates()
    if UpdateReloadPromptDialog then
        UpdateReloadPromptDialog()
    end
end

RefreshProfileDropdown = function()
    if not profileDropdown or not UIDropDownMenu_Initialize then
        return
    end
    local locationData = GetLocationData(activeLocation)
    local profileName = locationData and locationData.activeProfile or "Default"
    UIDropDownMenu_SetText(profileDropdown, profileName)
    UIDropDownMenu_Initialize(profileDropdown, function(self, level)
        local names = {}
        for name in pairs(locationData.profiles) do
            names[#names + 1] = name
        end
        table.sort(names)
        for _, name in ipairs(names) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = name
            info.value = name
            info.checked = name == profileName
            info.func = function()
                if name ~= profileName then
                    RequestNavigation(function()
                        locationData.activeProfile = name
                        LoadDraft()
                        RefreshProfileDropdown()
                        RefreshLocationHeader()
                        RefreshAddonList()
                        RefreshFooter()
                        if activeLocation == currentLocation then
                            ApplyLocationProfile("profile selection")
                        end
                    end)
                end
                CloseDropDownMenus()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
end

RefreshRoleDropdown = function()
    if not roleDropdown or not UIDropDownMenu_Initialize or not db then
        return
    end
    local role, classToken, className = GetActiveRole()
    UIDropDownMenu_SetText(roleDropdown, role and (className .. " - " .. role) or "Standard")
    UIDropDownMenu_Initialize(roleDropdown, function(self, level)
        local standard = UIDropDownMenu_CreateInfo()
        standard.text = "Standard location profiles"
        standard.value = "__STANDARD__"
        standard.checked = role == nil
        standard.func = function()
            if role ~= nil then
                RequestNavigation(function()
                    db.activeRoleByClass[classToken] = nil
                    LoadDraft()
                    RefreshRoleDropdown()
                    RefreshProfileDropdown()
                    RefreshCopyProfileDropdown()
                    RefreshLocationHeader()
                    RefreshAddonList()
                    RefreshFooter()
                    ShowRoleApplyPrompt("Standard location profiles")
                end)
            end
            CloseDropDownMenus()
        end
        UIDropDownMenu_AddButton(standard, level)

        for _, item in ipairs(ROLE_TYPES) do
            local selectedRole = item.key
            local selectedLabel = item.label
            local info = UIDropDownMenu_CreateInfo()
            info.text = className .. " - " .. selectedLabel
            info.value = selectedRole
            info.checked = role == selectedRole
            info.func = function()
                if role ~= selectedRole then
                    RequestNavigation(function()
                        EnsureClassRoleProfile(selectedRole)
                        db.activeRoleByClass[classToken] = selectedRole
                        LoadDraft()
                        RefreshRoleDropdown()
                        RefreshProfileDropdown()
                        RefreshCopyProfileDropdown()
                        RefreshLocationHeader()
                        RefreshAddonList()
                        RefreshFooter()
                        ShowRoleApplyPrompt(className .. " - " .. selectedLabel)
                    end)
                end
                CloseDropDownMenus()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
end

local function UpdatePageVisibility()
    if not locationContent or not settingsContent then
        return
    end
    if activePage == "settings" then
        locationContent:Hide()
        settingsContent:Show()
        if saveButton then saveButton:Hide() end
        if discardButton then discardButton:Hide() end
        if RefreshSettingsPage then RefreshSettingsPage() end
    else
        settingsContent:Hide()
        locationContent:Show()
        if saveButton then saveButton:Show() end
        if discardButton then discardButton:Show() end
    end
end

local function SwitchLocation(key)
    if not LOCATION_LABELS[key] or key == activePage then
        return
    end
    RequestNavigation(function()
        if activePage == "settings" then
            settingsContent.visit.active = false
            settingsContent.visit.changed = {}
            settingsContent.visit.order = {}
            settingsContent.visit.snapshot = nil
        end
        activeLocation = key
        activePage = key
        LoadDraft()
        UpdatePageVisibility()
        RefreshLocationHeader()
        RefreshProfileDropdown()
        RefreshCopyProfileDropdown()
        RefreshRoleDropdown()
        RefreshAddonList()
        RefreshFooter()
    end)
end

local function SwitchToSettings()
    if activePage == "settings" then
        return
    end
    RequestNavigation(function()
        activePage = "settings"
        settingsContent.visit.active = true
        settingsContent.visit.changed = {}
        settingsContent.visit.order = {}
        settingsContent.visit.snapshot = nil
        LoadDraft()
        settingsContent.visit.snapshot = DeepCopy(draft.settings or {})
        UpdatePageVisibility()
        RefreshLocationHeader()
        RefreshFooter()
    end)
end

local function CreateProfileCopy()
    local name = Trim(profileNameBox and profileNameBox:GetText() or "")
    if name == "" then
        Print("Enter a name for the new profile.")
        return
    end
    if #name > 32 then
        Print("Profile names must be 32 characters or fewer.")
        return
    end
    local locationData = GetLocationData(activeLocation)
    if locationData.profiles[name] then
        Print("A profile with that name already exists.")
        return
    end

    RequestNavigation(function()
        local source = GetActiveProfile(activeLocation)
        locationData.profiles[name] = DeepCopy(source or { addons = {} })
        locationData.profiles[name] = EnsureProfileShape(locationData.profiles[name])
        locationData.activeProfile = name
        db.hasSavedAddonSettings = true
        sessionHasSavedChange = true
        if profileNameBox then
            profileNameBox:SetText("")
        end
        LoadDraft()
        RefreshProfileDropdown()
        RefreshCopyProfileDropdown()
        RefreshLocationHeader()
        RefreshAddonList()
        RefreshFooter()
        if activeLocation == currentLocation then
            ApplyLocationProfile("profile created")
        end
        Print("Created profile '" .. name .. "' for " .. LOCATION_LABELS[activeLocation] .. ".")
    end)
end

local function DeleteActiveProfile()
    local locationData = GetLocationData(activeLocation)
    local name = locationData and locationData.activeProfile
    if not name or name == "Default" then
        Print("The Default profile cannot be deleted.")
        return
    end
    RequestNavigation(function()
        StaticPopupDialogs["FAMP_DELETE_PROFILE"] = {
            text = "Delete the '" .. name .. "' profile for " .. LOCATION_LABELS[activeLocation] .. "?\n\nOnly this location profile is deleted. Other profiles and missing-addon settings are kept.",
            button1 = "Delete Profile",
            button2 = "Cancel",
            OnAccept = function()
                if locationData.profiles[name] then
                    locationData.profiles[name] = nil
                end
                locationData.activeProfile = "Default"
                sessionHasSavedChange = true
                LoadDraft()
                RefreshProfileDropdown()
                RefreshLocationHeader()
                RefreshAddonList()
                RefreshFooter()
                if activeLocation == currentLocation then
                    ApplyLocationProfile("profile deleted")
                end
                Print("Deleted profile '" .. name .. "'.")
            end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
        }
        StaticPopup_Show("FAMP_DELETE_PROFILE")
    end)
end

local function RefreshInstalledList()
    RequestNavigation(function()
        ScanInstalledAddons()
        LoadDraft()
        RefreshAddonList()
        RefreshFooter()
        Print("Installed addon list refreshed. Missing addons and their saved profiles were retained.")
    end)
end

local function OpenBlizzardAddonList()
    if IsInCombatLockdownSafe() then
        Print("The Blizzard addon list cannot be opened safely during combat.")
        return
    end

    ClosePanelNow()

    if not AddonList and C_AddOns and type(C_AddOns.LoadAddOn) == "function" then
        pcall(C_AddOns.LoadAddOn, "Blizzard_AddOnManager")
    end

    if AddonList then
        if type(ShowUIPanel) == "function" then
            ShowUIPanel(AddonList)
        else
            AddonList:Show()
        end
    else
        Print("The Blizzard AddOns list frame (AddonList) is not available on this client.")
    end
end

local function ShowToggleAddonsDialog()
    if not IsDraftDirty() then
        OpenBlizzardAddonList()
        return
    end

    if not toggleAddonsDialog then
        toggleAddonsDialog = CreateFrame("Frame", "ForeverAddonManagerPlusToggleAddonsDialog", UIParent, "UIPanelDialogTemplate")
        toggleAddonsDialog:SetSize(520, 214)
        toggleAddonsDialog:SetPoint("CENTER")
        toggleAddonsDialog:SetFrameStrata("DIALOG")
        toggleAddonsDialog:SetFrameLevel(212)
        toggleAddonsDialog:EnableMouse(true)
        toggleAddonsDialog:Hide()

        local title = MakeLabel(toggleAddonsDialog, "Open Blizzard's AddOns Window", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", toggleAddonsDialog, "TOPLEFT", 22, -22)
        local message = MakeLabel(toggleAddonsDialog,
            "Opening Blizzard's AddOns window will close ForeverAddonManagerPlus. You have unsaved changes on this page. If you discard them, those edits will be lost.\n\nChoose whether to cancel, discard your edits, or save this page before continuing.",
            "GameFontHighlight")
        message:SetPoint("TOPLEFT", toggleAddonsDialog, "TOPLEFT", 22, -54)
        message:SetPoint("TOPRIGHT", toggleAddonsDialog, "TOPRIGHT", -22, -54)
        message:SetHeight(104)
        message:SetJustifyH("LEFT")
        message:SetJustifyV("TOP")
        if message.SetWordWrap then message:SetWordWrap(true) end

        local cancel = MakeButton(toggleAddonsDialog, "Cancel", 90, 26)
        cancel:SetPoint("BOTTOMLEFT", toggleAddonsDialog, "BOTTOMLEFT", 20, 18)
        cancel:SetScript("OnClick", function()
            toggleAddonsDialog:Hide()
        end)

        local discard = MakeButton(toggleAddonsDialog, "Discard & Continue", 150, 26)
        discard:SetPoint("LEFT", cancel, "RIGHT", 8, 0)
        discard:SetScript("OnClick", function()
            toggleAddonsDialog:Hide()
            DiscardDraft()
            OpenBlizzardAddonList()
        end)

        local save = MakeButton(toggleAddonsDialog, "Save & Continue", 140, 26)
        save:SetPoint("LEFT", discard, "RIGHT", 8, 0)
        save:SetScript("OnClick", function()
            if SaveDraft(false) then
                toggleAddonsDialog:Hide()
                OpenBlizzardAddonList()
            end
        end)
    end
    toggleAddonsDialog:Show()
end

local PANEL_BASE_WIDTH = 1030
local PANEL_BASE_HEIGHT = 860
local PANEL_SCREEN_FILL = 0.92

local function GetExpandedPanelScale()
    if not UIParent or type(UIParent.GetWidth) ~= "function" or type(UIParent.GetHeight) ~= "function" then
        return 1.0
    end

    local okWidth, parentWidth = pcall(UIParent.GetWidth, UIParent)
    local okHeight, parentHeight = pcall(UIParent.GetHeight, UIParent)
    if not okWidth or not okHeight or type(parentWidth) ~= "number" or type(parentHeight) ~= "number"
        or parentWidth <= 0 or parentHeight <= 0 then
        return 1.0
    end

    -- Allow the panel to scale below 0.85 on compact UI viewports; a hard 0.85
    -- floor can make the panel wider than the available screen area.
    return math.max(0.65, math.min(
        (parentWidth * PANEL_SCREEN_FILL) / PANEL_BASE_WIDTH,
        (parentHeight * PANEL_SCREEN_FILL) / PANEL_BASE_HEIGHT
    ))
end

local function UpdatePanelScale()
    if panel and type(panel.SetScale) == "function" then
        local scale = GetExpandedPanelScale()
        local currentScale = type(panel.GetScale) == "function" and panel:GetScale() or nil
        if currentScale ~= scale then
            panel:SetScale(scale)
            panel:ClearAllPoints()
            panel:SetPoint("CENTER")
        end
    end
end

local function CreatePanelShell()
    panel = CreateFrame("Frame", "ForeverAddonManagerPlusPanel", UIParent)
    panel:SetSize(PANEL_BASE_WIDTH, PANEL_BASE_HEIGHT)
    panel:SetScale(GetExpandedPanelScale())
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:SetFrameLevel(40)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetClampedToScreen(true)
    panel:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
    end)

    local nebulaBackground = panel:CreateTexture(nil, "BACKGROUND", nil, -2)
    nebulaBackground:SetAllPoints(panel)
    nebulaBackground:SetTexture(NEBULA_BACKGROUND)
    nebulaBackground:SetTexCoord(0, 0.5, 0.17, 0.83)
    nebulaBackground:SetAlpha(0.88)

    local background = panel:CreateTexture(nil, "BACKGROUND", nil, -1)
    background:SetAllPoints(panel)
    background:SetColorTexture(0.008, 0.012, 0.028, 0.58)

    local borderOK = pcall(function()
        local borderFrame = CreateFrame("Frame", nil, panel, "BackdropTemplate")
        borderFrame:SetPoint("TOPLEFT", panel, "TOPLEFT", -2, 2)
        borderFrame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 2, -2)
        borderFrame:SetFrameStrata(panel:GetFrameStrata())
        borderFrame:SetFrameLevel(panel:GetFrameLevel() + 1)
        borderFrame:EnableMouse(false)
        borderFrame:SetBackdrop({
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 16,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        borderFrame:SetBackdropBorderColor(0.58, 0.62, 0.70, 0.92)
    end)
    if not borderOK then
        local borderColor = { 0.58, 0.62, 0.70, 0.92 }
        local top = panel:CreateTexture(nil, "OVERLAY")
        top:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -1)
        top:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -1)
        top:SetHeight(1.5)
        top:SetColorTexture(unpack(borderColor))
        local bottom = panel:CreateTexture(nil, "OVERLAY")
        bottom:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 8, 1)
        bottom:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 1)
        bottom:SetHeight(1.5)
        bottom:SetColorTexture(unpack(borderColor))
        local left = panel:CreateTexture(nil, "OVERLAY")
        left:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -8)
        left:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 1, 8)
        left:SetWidth(1.5)
        left:SetColorTexture(unpack(borderColor))
        local right = panel:CreateTexture(nil, "OVERLAY")
        right:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -1, -8)
        right:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -1, 8)
        right:SetWidth(1.5)
        right:SetColorTexture(unpack(borderColor))
    end

    local title = MakeLabel(panel, RAINBOW_ADDON_NAME .. "  |cff00ff00v" .. VERSION .. "|r", "GameFontNormalLarge")
    title:SetPoint("TOP", panel, "TOP", 0, -17)
    title:SetWidth(PANEL_BASE_WIDTH - 80)
    title:SetHeight(26)
    title:SetJustifyH("CENTER")
    local titleFont, titleSize, titleFlags = title:GetFont()
    if titleFont and titleSize then
        title:SetFont(titleFont, titleSize + 2, titleFlags)
    end

    local subtitle = MakeLabel(panel, "Manage addon setups by location and class/role. Changes take effect after a UI reload.", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", panel, "TOPLEFT", 24, -48)

    local close = MakeButton(panel, "X", 30, 26)
    close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -12)
    if close:GetFontString() then
        close:GetFontString():ClearAllPoints()
        close:GetFontString():SetPoint("CENTER", close, "CENTER", 0, 0)
        close:GetFontString():SetWidth(18)
        close:GetFontString():SetJustifyH("CENTER")
        if close:GetFontString().SetJustifyV then close:GetFontString():SetJustifyV("MIDDLE") end
    end
    close:SetScript("OnClick", function()
        RequestNavigation(ClosePanelNow)
    end)
end


local function CopyProfileFromLocation(sourceKey)
    if not LOCATION_LABELS[sourceKey] or sourceKey == activeLocation then
        return
    end
    local sourceProfile = GetActiveProfile(sourceKey)
    if not sourceProfile then
        Print("There is no saved profile to copy from that tab.")
        return
    end
    draft.addons = DeepCopy(sourceProfile.addons or {})
    forceDraftDirty = true
    if RefreshCopyProfileDropdown then
        RefreshCopyProfileDropdown()
    end
    RefreshAddonList()
    RefreshFooter()
    Print("Copied " .. LOCATION_LABELS[sourceKey] .. " settings to " .. LOCATION_LABELS[activeLocation]
        .. ". Save this page to keep the copied settings.")
end

CopySettingsFromTab = function(sourceKey)
    if not LOCATION_LABELS[sourceKey] or sourceKey == activeLocation then
        return
    end
    StaticPopupDialogs["FAMP_COPY_TAB_CONFIRM"] = {
        text = "Copy the " .. tostring(LOCATION_LABELS[sourceKey]) .. " settings into the current "
            .. tostring(LOCATION_LABELS[activeLocation]) .. " tab?\n\nThis replaces the current tab's draft only. Review the list, then use Save Page to keep it.",
        button1 = "Copy Settings",
        button2 = "Cancel",
        OnAccept = function()
            CopyProfileFromLocation(sourceKey)
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
    StaticPopup_Show("FAMP_COPY_TAB_CONFIRM")
end

RefreshCopyProfileDropdown = function()
    if not copyProfileDropdown or not UIDropDownMenu_Initialize then
        return
    end
    UIDropDownMenu_SetText(copyProfileDropdown, "Choose tab")
    UIDropDownMenu_Initialize(copyProfileDropdown, function(self, level)
        for _, location in ipairs(LOCATION_TYPES) do
            if location.key ~= activeLocation then
                local info = UIDropDownMenu_CreateInfo()
                info.text = location.label
                info.value = location.key
                info.func = function()
                    CopySettingsFromTab(location.key)
                    CloseDropDownMenus()
                end
                UIDropDownMenu_AddButton(info, level)
            end
        end
    end)
end

local function CaptureBlizzardAddonSettings()
    ScanInstalledAddons()
    local snapshot = {}
    for folderName, addon in pairs(installedAddons) do
        local enabled = GetAddonEnabled(folderName, addon.index)
        if type(enabled) == "boolean" then
            snapshot[folderName] = enabled
        end
    end
    return snapshot
end

SyncCurrentTabFromBlizzard = function()
    local snapshot = CaptureBlizzardAddonSettings()
    for folderName, enabled in pairs(snapshot) do
        draft.addons[folderName] = enabled
    end
    forceDraftDirty = true
    RefreshAddonList()
    RefreshFooter()
    Print("Blizzard's AddOns settings were copied to the " .. LOCATION_LABELS[activeLocation]
        .. " tab. Save Page to keep them.")
end

local function GetCurrentProfileSetLabel()
    local role, _, className = GetActiveRole()
    if role then
        return tostring(className) .. " - " .. tostring(role)
    end
    return "Standard profiles"
end

SyncAllTabsFromBlizzard = function()
    local snapshot = CaptureBlizzardAddonSettings()
    local role = GetActiveRole()
    if role then
        EnsureClassRoleProfile(role)
    end

    local changed = false
    for _, location in ipairs(LOCATION_TYPES) do
        local profile = GetActiveProfile(location.key)
        if profile then
            for folderName, enabled in pairs(snapshot) do
                if profile.addons[folderName] ~= enabled then
                    changed = true
                end
                profile.addons[folderName] = enabled
            end
        end
    end

    db.hasSavedAddonSettings = true
    if changed then
        sessionHasSavedChange = true
    end
    LoadDraft()
    RefreshAddonList()
    RefreshFooter()
    Print("Blizzard's AddOns settings were copied to the active profile on every location tab in "
        .. GetCurrentProfileSetLabel() .. ". Other named profile copies and other class/role sets were left alone.")
end

local function CreateSyncDialogs()
    if not syncDialog then
        syncDialog = CreateFrame("Frame", "ForeverAddonManagerPlusSyncDialog", UIParent, "UIPanelDialogTemplate")
        syncDialog:SetSize(540, 250)
        syncDialog:SetPoint("CENTER")
        syncDialog:SetFrameStrata("DIALOG")
        syncDialog:SetFrameLevel(210)
        syncDialog:EnableMouse(true)
        syncDialog:Hide()

        local title = MakeLabel(syncDialog, "Synchronize from Blizzard Settings", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", syncDialog, "TOPLEFT", 24, -22)
        local text = MakeLabel(syncDialog,
            "Copy the enabled/disabled settings from Blizzard's AddOns window.\n\nUpdate This Tab replaces the selected profile on the current tab, including any unsaved edits. Afterward, click Save Page to keep it. Update All Tabs replaces the active profile on every location tab in the current profile set. This only copies settings; it does not change addon states in the game.",
            "GameFontHighlight")
        text:SetPoint("TOPLEFT", syncDialog, "TOPLEFT", 24, -54)
        text:SetPoint("TOPRIGHT", syncDialog, "TOPRIGHT", -24, -54)
        text:SetHeight(124)
        text:SetJustifyH("LEFT")
        text:SetJustifyV("TOP")
        if text.SetWordWrap then text:SetWordWrap(true) end

        local updateTab = MakeButton(syncDialog, "Update This Tab", 145, 26)
        updateTab:SetPoint("BOTTOMLEFT", syncDialog, "BOTTOMLEFT", 30, 18)
        updateTab:SetScript("OnClick", function()
            syncDialog:Hide()
            SyncCurrentTabFromBlizzard()
        end)

        local updateAll = MakeButton(syncDialog, "Update All Tabs", 145, 26)
        updateAll:SetPoint("LEFT", updateTab, "RIGHT", 8, 0)
        updateAll:SetScript("OnClick", function()
            syncDialog:Hide()
            if syncConfirmDialog then
                syncConfirmDialog.confirmText:SetText(
                    "This will replace the active profile on all nine location tabs in " .. GetCurrentProfileSetLabel()
                    .. " with your current Blizzard AddOns settings. Other named profile copies and other class/role sets will not change. Any unsaved edits on this tab will be replaced.\n\nThis is a bigger change. Are you sure you want to continue?")
                syncConfirmDialog:Show()
            end
        end)

        local cancel = MakeButton(syncDialog, "Cancel", 90, 26)
        cancel:SetPoint("LEFT", updateAll, "RIGHT", 8, 0)
        cancel:SetScript("OnClick", function()
            syncDialog:Hide()
        end)
    end

    if not syncConfirmDialog then
        syncConfirmDialog = CreateFrame("Frame", "ForeverAddonManagerPlusSyncConfirmDialog", UIParent, "UIPanelDialogTemplate")
        syncConfirmDialog:SetSize(520, 250)
        syncConfirmDialog:SetPoint("CENTER")
        syncConfirmDialog:SetFrameStrata("DIALOG")
        syncConfirmDialog:SetFrameLevel(211)
        syncConfirmDialog:EnableMouse(true)
        syncConfirmDialog:Hide()

        local title = MakeLabel(syncConfirmDialog, "Confirm Update All Tabs", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", syncConfirmDialog, "TOPLEFT", 24, -22)
        local confirmText = MakeLabel(syncConfirmDialog, "", "GameFontHighlight")
        confirmText:SetPoint("TOPLEFT", syncConfirmDialog, "TOPLEFT", 24, -54)
        confirmText:SetPoint("TOPRIGHT", syncConfirmDialog, "TOPRIGHT", -24, -54)
        confirmText:SetHeight(132)
        confirmText:SetJustifyH("LEFT")
        confirmText:SetJustifyV("TOP")
        if confirmText.SetWordWrap then confirmText:SetWordWrap(true) end
        syncConfirmDialog.confirmText = confirmText

        local confirm = MakeButton(syncConfirmDialog, "Yes, Update All Tabs", 180, 26)
        confirm:SetPoint("BOTTOMLEFT", syncConfirmDialog, "BOTTOMLEFT", 90, 18)
        confirm:SetScript("OnClick", function()
            syncConfirmDialog:Hide()
            SyncAllTabsFromBlizzard()
        end)
        local cancel = MakeButton(syncConfirmDialog, "Cancel", 100, 26)
        cancel:SetPoint("LEFT", confirm, "RIGHT", 10, 0)
        cancel:SetScript("OnClick", function()
            syncConfirmDialog:Hide()
        end)
    end
end

ShowSyncDialog = function()
    CreateSyncDialogs()
    if syncDialog then
        syncDialog:Show()
    end
end

local function AddSelectedTabBorder(button)
    local border = CreateFrame("Frame", nil, button, "BackdropTemplate")
    border:SetPoint("TOPLEFT", button, "TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2)
    border:SetFrameLevel(button:GetFrameLevel() + 4)
    border:EnableMouse(false)
    border:SetBackdrop({
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    border:SetBackdropBorderColor(0.0, 1.0, 0.08, 1.0)
    border:Hide()
    button.selectedBorder = border

    local fontString = button:GetFontString()
    if fontString then
        button.originalFont = { fontString:GetFont() }
    end
end

local function CreatePanelTabsAndPages()
    local tabX = 18
    local tabY = -76
    local tabGap = 4
    local tabCount = #LOCATION_TYPES + 1 -- location types plus Settings
    local tabWidth = math.floor((PANEL_BASE_WIDTH - 36 - tabGap * (tabCount - 1)) / tabCount)
    for _, location in ipairs(LOCATION_TYPES) do
        local button = CreateFrame("Button", "ForeverAddonManagerPlusTab_" .. location.key, panel, "UIPanelButtonTemplate")
        button:SetSize(tabWidth, 28)
        button:SetText(location.label)
        button:SetPoint("TOPLEFT", panel, "TOPLEFT", tabX, tabY)
        AddSelectedTabBorder(button)
        button:SetScript("OnClick", function()
            SwitchLocation(location.key)
        end)
        tabButtons[location.key] = button
        tabX = tabX + tabWidth + tabGap
    end

    local settingsTab = CreateFrame("Button", "ForeverAddonManagerPlusSettingsTab", panel, "UIPanelButtonTemplate")
    settingsTab:SetSize(tabWidth, 28)
    settingsTab:SetText("Settings")
    settingsTab:SetPoint("TOPLEFT", panel, "TOPLEFT", tabX, tabY)
    AddSelectedTabBorder(settingsTab)
    settingsTab:SetScript("OnClick", function()
        SwitchToSettings()
    end)
    tabButtons.settings = settingsTab

    locationContent = CreateFrame("Frame", "ForeverAddonManagerPlusLocationContent", panel)
    locationContent:SetAllPoints(panel)
    settingsContent = CreateFrame("ScrollFrame", "ForeverAddonManagerPlusSettingsContent", panel, "UIPanelScrollFrameTemplate")
    settingsContent:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -112)
    settingsContent:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -34, 64)
    settingsContent:EnableMouseWheel(true)
    settingsContent.child = CreateFrame("Frame", "ForeverAddonManagerPlusSettingsScrollChild", settingsContent)
    settingsContent.visit = { active = false, changed = {}, order = {}, snapshot = nil }
    settingsContent.child:SetSize(PANEL_BASE_WIDTH - 72, 950)
    settingsContent:SetScrollChild(settingsContent.child)
    settingsContent:SetScript("OnSizeChanged", function(self, width)
        if self.child and width and width > 300 then
            self.child:SetWidth(width - 24)
            if self.child.SetHeight then self.child:SetHeight(950) end
        end
    end)
    settingsContent:SetScript("OnMouseWheel", function(self, delta)
        local current = self:GetVerticalScroll() or 0
        local range = self:GetVerticalScrollRange() or 0
        self:SetVerticalScroll(math.max(0, math.min(range, current - (delta * 92))))
    end)
    settingsContent:Hide()
end

local function ConfigureAddonListScrolling()
    if not listScroll then
        return
    end

    listScroll.targetScroll = 0
    listScroll.scrollStep = 54
    listScroll:EnableMouseWheel(true)
    listScroll.wheelHandler = function(delta)
        local range = listScroll:GetVerticalScrollRange()
        local target = listScroll.targetScroll or listScroll:GetVerticalScroll()
        listScroll.targetScroll = math.max(0, math.min(range, target - (delta * 114)))
    end
    listScroll:SetScript("OnMouseWheel", function(_, delta)
        listScroll.wheelHandler(delta)
    end)

    -- Keep a target position so wheel and arrow input glide instead of jumping by a page.
    listScroll:SetScript("OnUpdate", function(self, elapsed)
        local range = self:GetVerticalScrollRange()
        local target = math.max(0, math.min(range, self.targetScroll or self:GetVerticalScroll()))
        self.targetScroll = target
        local current = self:GetVerticalScroll()
        local difference = target - current
        if math.abs(difference) < 0.5 then
            self.isAnimating = true
            self:SetVerticalScroll(target)
            self.isAnimating = false
            return
        end
        self.isAnimating = true
        self:SetVerticalScroll(current + difference * math.min(1, (elapsed or 0) * 14))
        self.isAnimating = false
    end)

    local scrollBar = _G["ForeverAddonManagerPlusAddonScrollScrollBar"]
    if not scrollBar then
        return
    end
    scrollBar:Show()
    scrollBar:SetScript("OnValueChanged", function(self, value)
        if not listScroll.isAnimating then
            listScroll.targetScroll = value
        end
        listScroll:SetVerticalScroll(value)
    end)

    local upButton = _G[scrollBar:GetName() .. "ScrollUpButton"]
    if upButton then
        upButton:Show()
        upButton:SetScript("OnClick", function()
            local target = listScroll.targetScroll or listScroll:GetVerticalScroll()
            listScroll.targetScroll = math.max(0, target - listScroll.scrollStep)
        end)
    end
    local downButton = _G[scrollBar:GetName() .. "ScrollDownButton"]
    if downButton then
        downButton:Show()
        downButton:SetScript("OnClick", function()
            local target = listScroll.targetScroll or listScroll:GetVerticalScroll()
            local range = listScroll:GetVerticalScrollRange()
            listScroll.targetScroll = math.min(range, target + listScroll.scrollStep)
        end)
    end
end

local function CreatePanelLocationControls()
    currentLocationText = MakeLabel(locationContent, "", "GameFontHighlightSmall")
    currentLocationText:SetPoint("TOPLEFT", panel, "TOPLEFT", 22, -116)
    currentLocationText:SetWidth(350)
    currentLocationText:SetJustifyH("LEFT")
    if currentLocationText.SetWordWrap then currentLocationText:SetWordWrap(false) end
    local locationFont, locationFontSize, locationFontFlags = currentLocationText:GetFont()
    if locationFont and locationFontSize then
        currentLocationText:SetFont(locationFont, math.max(9, locationFontSize - 2), locationFontFlags)
    end

    activeRulesetIndicator = CreateFrame("Frame", nil, locationContent)
    activeRulesetIndicator:SetSize(250, 24)
    activeRulesetIndicator:SetPoint("CENTER", panel, "TOP", 0, -116)
    local activeText = MakeLabel(activeRulesetIndicator, "LOCATION TYPE ACTIVE", "GameFontNormalSmall")
    activeText:SetWidth(230)
    activeText:SetPoint("CENTER", activeRulesetIndicator, "CENTER", 0, 0)
    activeText:SetJustifyH("CENTER")
    activeText:SetTextColor(0.36, 1.0, 0.48)
    activeRulesetIndicator:Hide()

    currentProfileText = MakeLabel(locationContent, "Profile:", "GameFontNormal")
    currentProfileText:SetPoint("TOPLEFT", panel, "TOPLEFT", 22, -140)

    profileDropdown = CreateFrame("Frame", "ForeverAddonManagerPlusProfileDropdown", locationContent, "UIDropDownMenuTemplate")
    profileDropdown:SetPoint("LEFT", currentProfileText, "RIGHT", 4, 0)
    UIDropDownMenu_SetWidth(profileDropdown, 120)

    local profileNameLabel = MakeLabel(locationContent, "Create profile copy:", "GameFontHighlightSmall")
    profileNameLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 285, -143)

    profileNameBox = CreateFrame("EditBox", nil, locationContent, "InputBoxTemplate")
    profileNameBox:SetSize(105, 24)
    profileNameBox:SetPoint("LEFT", profileNameLabel, "RIGHT", 6, 0)
    profileNameBox:SetAutoFocus(false)
    profileNameBox:SetMaxLetters(32)

    local createProfileButton = MakeButton(locationContent, "Create Copy", 84, 24)
    createProfileButton:SetPoint("LEFT", profileNameBox, "RIGHT", 6, 0)
    createProfileButton:SetScript("OnClick", CreateProfileCopy)

    local deleteProfileButton = MakeButton(locationContent, "Delete", 78, 24)
    deleteProfileButton:SetPoint("LEFT", createProfileButton, "RIGHT", 6, 0)
    deleteProfileButton:SetScript("OnClick", DeleteActiveProfile)

    local roleLabel = MakeLabel(locationContent, "Class + Role:", "GameFontHighlightSmall")
    roleLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 730, -143)
    roleDropdown = CreateFrame("Frame", "ForeverAddonManagerPlusRoleDropdown", locationContent, "UIDropDownMenuTemplate")
    roleDropdown:SetPoint("LEFT", roleLabel, "RIGHT", 6, 0)
    UIDropDownMenu_SetWidth(roleDropdown, 150)

    local copySettingsLabel = MakeLabel(locationContent, "Copy settings from:", "GameFontHighlightSmall")
    copySettingsLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 22, -181)

    copyProfileDropdown = CreateFrame("Frame", "ForeverAddonManagerPlusCopySettingsDropdown", locationContent, "UIDropDownMenuTemplate")
    copyProfileDropdown:SetPoint("LEFT", copySettingsLabel, "RIGHT", 4, 0)
    UIDropDownMenu_SetWidth(copyProfileDropdown, 135)

    local syncButton = MakeButton(locationContent, "Synchronize from Blizzard Settings", 240, 24)
    syncButton:SetPoint("LEFT", copyProfileDropdown, "RIGHT", 22, 0)
    syncButton:SetScript("OnClick", ShowSyncDialog)
    AddHelpTooltip(syncButton, "Synchronize from Blizzard Settings",
        "Copy the on/off choices from Blizzard's AddOns window into your saved setup. You can update just this tab or every tab. It doesn't turn addons on or off right away.")

    showMissingCheck = CreateFrame("CheckButton", nil, locationContent, "UICheckButtonTemplate")
    showMissingCheck:SetPoint("TOPLEFT", panel, "TOPLEFT", 22, -216)
    -- Keep missing entries out of the way; their saved choices stay in the registry.
    showMissingCheck:SetChecked(false)
    local missingLabel = MakeLabel(locationContent, "Show missing addons", "GameFontHighlightSmall")
    missingLabel:SetPoint("LEFT", showMissingCheck, "RIGHT", 2, 0)
    showMissingCheck:SetScript("OnClick", function()
        RefreshAddonList()
    end)
    AddHelpTooltip(showMissingCheck, "Show missing addons",
        "Turn this on to show addons you don't have installed right now but have saved settings for. Their settings stay safe; this only shows or hides them.")
    local refreshButton = MakeButton(locationContent, "Refresh Addon List", 140, 24)
    refreshButton:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -22, -213)
    refreshButton:SetScript("OnClick", RefreshInstalledList)

    listScroll = CreateFrame("ScrollFrame", "ForeverAddonManagerPlusAddonScroll", locationContent, "UIPanelScrollFrameTemplate")
    -- Keep the addon list viewport centered within the main window frame.
    listScroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 32, -248)
    listScroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -32, 72)
    listScroll:SetClipsChildren(true)
    listScroll.scrollBarHideable = false

    listContent = CreateFrame("Frame", nil, listScroll)
    listContent:SetSize(940, 1)
    listScroll:SetScrollChild(listContent)
    ConfigureAddonListScrolling()
    RefreshCopyProfileDropdown()
end

local function CreatePanelSettingsControls()
    local settingLabels = {
        chatLogMessages = "Chat log messages",
        minimapEnabled = "Show Minimap Button",
        bronzeBorderMode = "Blizzard Bronze Border",
        idleFadeEnabled = "Fade After Idle",
        idleOpacity = "Idle opacity",
        tooltipShowAddons = "Tooltip addon list",
        tooltipShowRole = "Tooltip character role",
        tooltipShowClass = "Tooltip character class",
        tooltipShowSync = "Tooltip synchronization status",
        tooltipShowTitle = "Tooltip addon title",
        tooltipShowLocationType = "Tooltip location type",
        tooltipShowZone = "Tooltip zone name",
        syncBorderRainbow = "Synchronized border colour mode",
        syncBorderPulse = "Synchronized Pulse effect",
        syncBorderTwirl = "Synchronized Twirl effect",
        syncBorderFlash = "Synchronized Flash effect",
        syncBorderColor = "Synchronized custom border colour",
        syncTwirlSpeed = "Synchronized Twirl speed",
        syncPulseStep = "Synchronized Pulse speed",
        syncFlashStep = "Synchronized Flash speed",
        syncInnerThickness = "Synchronized inner border thickness",
        syncOuterThickness = "Synchronized outer border thickness",
        unsyncBorderRainbow = "Unsynchronized border colour mode",
        unsyncBorderPulse = "Unsynchronized Pulse effect",
        unsyncBorderTwirl = "Unsynchronized Twirl effect",
        unsyncBorderFlash = "Unsynchronized Flash effect",
        unsyncBorderColor = "Unsynchronized custom border colour",
        unsyncTwirlSpeed = "Unsynchronized Twirl speed",
        unsyncPulseStep = "Unsynchronized Pulse speed",
        unsyncFlashStep = "Unsynchronized Flash speed",
        unsyncInnerThickness = "Unsynchronized inner border thickness",
        unsyncOuterThickness = "Unsynchronized outer border thickness",
    }

    local function settingsValuesEqual(a, b)
        if type(a) == "table" or type(b) == "table" then
            return ColorsEqual(a, b)
        end
        return a == b
    end

    local function recordSettingsChanges()
        if not settingsContent.visit.active then return end
        local before = settingsContent.visit.snapshot or {}
        local now = draft.settings or {}
        for key, value in pairs(now) do
            if not settingsValuesEqual(value, before[key]) and not settingsContent.visit.changed[key] then
                settingsContent.visit.changed[key] = true
                settingsContent.visit.order[#settingsContent.visit.order + 1] = settingLabels[key] or key
            end
        end
        settingsContent.visit.snapshot = DeepCopy(now)
    end

    local function commitSettingsImmediately()
        if uiReady and activePage == "settings" then
            recordSettingsChanges()
            SaveDraft(true, true)
            if settingsContent and settingsContent.savedStatus then
                settingsContent.savedStatus:SetText(#settingsContent.visit.order > 0 and "All changes saved" or "Settings unchanged")
                settingsContent.savedStatus:SetTextColor(#settingsContent.visit.order > 0 and 0.40 or 0.65,
                    #settingsContent.visit.order > 0 and 1 or 0.68, #settingsContent.visit.order > 0 and 0.50 or 0.75)
            end
        end
    end

    local function section(title, description, y, height)
        local frame = CreateFrame("Frame", nil, settingsContent.child, "BackdropTemplate")
        frame:SetPoint("TOPLEFT", settingsContent.child, "TOPLEFT", 0, y)
        frame:SetPoint("TOPRIGHT", settingsContent.child, "TOPRIGHT", 0, y)
        frame:SetHeight(height or 132)
        frame:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        frame:SetBackdropColor(0.025, 0.035, 0.065, 0.82)
        frame:SetBackdropBorderColor(0.42, 0.45, 0.58, 0.75)
        local heading = MakeLabel(frame, title, "GameFontNormal")
        heading:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -12)
        local sub = MakeLabel(frame, description, "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -33)
        sub:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -16, -33)
        sub:SetJustifyH("LEFT")
        if sub.SetWordWrap then sub:SetWordWrap(true) end
        return frame, sub
    end

    local function setLabelEnabled(label, enabled)
        if label and label.SetTextColor then
            local c = enabled and 1 or 0.48
            label:SetTextColor(c, c, c)
        end
    end

    local function makeValueSlider(parent, x, y, width, settingKey, minimum, maximum, step, formatter, normalizer)
        local slider = CreateFrame("Slider", nil, parent)
        slider:SetSize(width, 14)
        slider:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        slider:SetOrientation("HORIZONTAL")
        slider:SetMinMaxValues(minimum, maximum)
        slider:SetValueStep(step)
        if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
        local track = slider:CreateTexture(nil, "BACKGROUND")
        track:SetColorTexture(0.10, 0.12, 0.18, 1)
        track:SetPoint("CENTER", slider, "CENTER", 0, 0)
        track:SetSize(width, 4)
        slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
        local thumb = slider:GetThumbTexture()
        if thumb then thumb:SetSize(14, 16) end
        local valueText = MakeLabel(parent, "", "GameFontHighlightSmall")
        valueText:SetPoint("LEFT", slider, "RIGHT", 7, 0)
        valueText:SetWidth(48)
        valueText:SetJustifyH("RIGHT")
        local function updateText(value)
            valueText:SetText(formatter(value))
        end
        slider:SetScript("OnValueChanged", function(self, value)
            if self.refreshing or self.normalizing then return end
            local normalized = normalizer and normalizer(value) or value
            if math.abs(normalized - value) > 0.001 then
                self.normalizing = true
                self:SetValue(normalized)
                self.normalizing = false
            end
            draft.settings[settingKey] = normalized
            updateText(normalized)
            commitSettingsImmediately()
            RefreshFooter()
        end)
        local control = {}
        function control.refresh(value)
            value = normalizer and normalizer(value) or value
            slider.refreshing = true
            slider:SetValue(value)
            slider.refreshing = false
            updateText(value)
        end
        function control.setEnabled(enabled)
            slider:SetEnabled(enabled)
            setLabelEnabled(valueText, enabled)
        end
        control.slider = slider
        control.valueText = valueText
        return control
    end

    local function makeCheck(parent, x, y, caption, settingKey, onChange)
        local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
        check:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        local label = MakeLabel(parent, caption, "GameFontHighlightSmall")
        label:SetPoint("LEFT", check, "RIGHT", 3, 0)
        check:SetScript("OnClick", function(self)
            draft.settings[settingKey] = self:GetChecked() == true
            commitSettingsImmediately()
            if onChange then onChange() end
            RefreshFooter()
            if RefreshSettingsPage then RefreshSettingsPage() end
        end)
        return check, label
    end

    -- Settings are committed as they change; this helper sits above the first section.
    settingsHint = MakeLabel(settingsContent.child, "Settings automatically save when changed.", "GameFontHighlightSmall")
    settingsHint:SetPoint("TOPLEFT", settingsContent.child, "TOPLEFT", 14, -5)
    settingsHint:SetTextColor(0.72, 0.78, 0.90)

    -- MINIMAP BUTTON: heading/description, visibility, idle fade row, then two equal border panes.
    local minimapGroup = section("Minimap Button",
        "Configure the button and give synchronized and unsynchronized borders their own appearance and animation.", -28, 438)

    showMinimapButtonCheck = CreateFrame("CheckButton", "ForeverAddonManagerPlusShowMinimapButton", minimapGroup, "UICheckButtonTemplate")
    showMinimapButtonCheck:SetPoint("TOPLEFT", minimapGroup, "TOPLEFT", 12, -57)
    local showMinimapButtonLabel = MakeLabel(minimapGroup, "Show Minimap Button", "GameFontHighlightSmall")
    showMinimapButtonLabel:SetPoint("LEFT", showMinimapButtonCheck, "RIGHT", 4, 0)
    showMinimapButtonCheck:SetScript("OnClick", function(self)
        draft.settings.minimapEnabled = self:GetChecked() == true
        commitSettingsImmediately()
        RefreshFooter()
        if RefreshSettingsPage then RefreshSettingsPage() end
    end)
    AddHelpTooltip(showMinimapButtonCheck, "Show Minimap Button",
        "When disabled, all minimap-specific controls below are disabled immediately. Their existing selections are preserved and restored when you enable the button again.")

    local bronzeBorderLabel = MakeLabel(minimapGroup, "Bronze Border", "GameFontHighlightSmall")
    bronzeBorderLabel:SetPoint("TOPLEFT", minimapGroup, "TOPLEFT", 270, -57)
    local bronzeBorderDropdown = CreateFrame("Frame", "ForeverAddonManagerPlusBronzeBorderDropdown", minimapGroup, "UIDropDownMenuTemplate")
    bronzeBorderDropdown:SetPoint("TOPLEFT", minimapGroup, "TOPLEFT", 365, -44)
    UIDropDownMenu_SetWidth(bronzeBorderDropdown, 160)
    if UIDropDownMenu_JustifyText then UIDropDownMenu_JustifyText(bronzeBorderDropdown, "LEFT") end

    local bronzeBorderOptions = {
        { value = "behind", text = "Behind Status Glow" },
        { value = "standalone", text = "Bronze Only" },
        { value = "off", text = "Off" },
    }
    local bronzeBorderOptionText = {
        behind = "Behind Status Glow",
        standalone = "Bronze Only",
        off = "Off",
    }
    local function RefreshBronzeBorderDropdown()
        local mode = draft.settings.bronzeBorderMode or "behind"
        UIDropDownMenu_SetText(bronzeBorderDropdown, bronzeBorderOptionText[mode] or "Behind Status Glow")
    end
    UIDropDownMenu_Initialize(bronzeBorderDropdown, function(_, level)
        for _, option in ipairs(bronzeBorderOptions) do
            local selectedOption = option
            local info = UIDropDownMenu_CreateInfo()
            info.text = selectedOption.text
            info.checked = (draft.settings.bronzeBorderMode or "behind") == selectedOption.value
            info.func = function()
                draft.settings.bronzeBorderMode = selectedOption.value
                commitSettingsImmediately()
                RefreshBronzeBorderDropdown()
                RefreshFooter()
                if RefreshSettingsPage then RefreshSettingsPage() end
                CloseDropDownMenus()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    bronzeBorderDropdown:HookScript("OnEnter", function(self)
        if PrepareGameTooltip(self, "ANCHOR_RIGHT") then
            GameTooltip:AddLine("Blizzard Bronze Border", 1, 0.82, 0.25, true)
            GameTooltip:AddLine("Behind Status Glow: shows the native Blizzard tracking border underneath the synchronized or unsynchronized glow. Bronze Only: shows the native border without the coloured status glow. Off: hides the bronze border while leaving the status glow available. This setting applies to both synchronization states.", 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    bronzeBorderDropdown:HookScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    local idleFadeCheck, idleFadeLabel = makeCheck(minimapGroup, 12, -88, "Fade After Idle", "idleFadeEnabled")
    settingsContent.idleFadeCheck = idleFadeCheck
    settingsContent.idleFadeLabel = idleFadeLabel
    local opacityLabel = MakeLabel(minimapGroup, "Opacity", "GameFontHighlightSmall")
    opacityLabel:SetPoint("TOPLEFT", minimapGroup, "TOPLEFT", 168, -92)
    local idleOpacityControl = makeValueSlider(minimapGroup, 240, -97, 545, "idleOpacity", 0, 100, 1,
        function(value) return value < 15 and "Hidden" or string.format("%d%%", value) end,
        function(value)
            value = math.max(0, math.min(100, math.floor(value + 0.5)))
            if value < 15 then return 0 end
            return value
        end)
    AddHelpTooltip(idleOpacityControl.slider, "Idle opacity",
        "After two seconds without hovering the button or minimap, the button fades to this opacity. Values below 15% hide it completely. Fading is off by default.")

    local function makeBorderStatePane(x, title, statePrefix, defaultColor)
        local valuePrefix = statePrefix == "syncBorder" and "sync" or "unsync"
        local twirlSpeedKey = valuePrefix .. "TwirlSpeed"
        local pulseStepKey = valuePrefix .. "PulseStep"
        local flashStepKey = valuePrefix .. "FlashStep"
        local innerThicknessKey = valuePrefix .. "InnerThickness"
        local outerThicknessKey = valuePrefix .. "OuterThickness"
        local childWidth = settingsContent.child:GetWidth() or (PANEL_BASE_WIDTH - 72)
        local paneWidth = math.floor((childWidth - 42) / 2)
        local pane = CreateFrame("Frame", nil, minimapGroup, "BackdropTemplate")
        pane:SetPoint("TOPLEFT", minimapGroup, "TOPLEFT", x, -124)
        pane:SetSize(paneWidth, 298)
        pane:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        pane:SetBackdropColor(0.018, 0.026, 0.050, 0.90)
        pane:SetBackdropBorderColor(0.50, 0.54, 0.68, 0.90)
        local paneTitle = MakeLabel(pane, title, "GameFontNormal")
        paneTitle:SetPoint("TOPLEFT", pane, "TOPLEFT", 12, -11)

        local borderColorLabel = MakeLabel(pane, "Border Color", "GameFontHighlightSmall")
        borderColorLabel:SetPoint("TOPLEFT", pane, "TOPLEFT", 12, -42)
        local dropdown = CreateFrame("Frame", nil, pane, "UIDropDownMenuTemplate")
        dropdown:SetPoint("TOPLEFT", pane, "TOPLEFT", 88, -29)
        UIDropDownMenu_SetWidth(dropdown, 112)
        if UIDropDownMenu_JustifyText then UIDropDownMenu_JustifyText(dropdown, "LEFT") end

        local colorButton = CreateFrame("Button", nil, pane, "UIPanelButtonTemplate")
        colorButton:SetSize(146, 28)
        colorButton:SetPoint("TOPLEFT", pane, "TOPLEFT", 250, -32)
        colorButton:SetText("Choose Color")
        local buttonText = colorButton:GetFontString()
        if buttonText then
            buttonText:ClearAllPoints()
            buttonText:SetPoint("LEFT", colorButton, "LEFT", 30, 0)
            buttonText:SetPoint("RIGHT", colorButton, "RIGHT", -7, 0)
            buttonText:SetJustifyH("CENTER")
        end
        local swatch = colorButton:CreateTexture(nil, "OVERLAY")
        swatch:SetSize(14, 14)
        swatch:SetPoint("LEFT", colorButton, "LEFT", 9, 0)

        local function getColor()
            local c = draft.settings[statePrefix .. "Color"] or defaultColor
            return tonumber(c.r) or defaultColor.r, tonumber(c.g) or defaultColor.g, tonumber(c.b) or defaultColor.b
        end
        local function isRainbow()
            return draft.settings[statePrefix .. "Rainbow"] == true
        end
        local function refreshColor()
            local r, g, b = getColor()
            local rainbow = isRainbow()
            swatch:SetColorTexture(r, g, b, 1)
            colorButton:SetEnabled(not rainbow)
            colorButton:SetAlpha(rainbow and 0.50 or 1)
            UIDropDownMenu_SetText(dropdown, rainbow and "Rainbow" or "Custom Color")
            if rainbow then
                swatch:SetColorTexture(1, 1, 1, 1)
            end
        end
        UIDropDownMenu_Initialize(dropdown, function(self, level)
            local currentRainbow = isRainbow()
            local custom = UIDropDownMenu_CreateInfo()
            custom.text = "Custom Color"
            custom.checked = not currentRainbow
            custom.func = function()
                draft.settings[statePrefix .. "Rainbow"] = false
                commitSettingsImmediately()
                refreshColor()
                RefreshFooter()
                if RefreshSettingsPage then RefreshSettingsPage() end
                CloseDropDownMenus()
            end
            UIDropDownMenu_AddButton(custom, level)
            local rainbow = UIDropDownMenu_CreateInfo()
            rainbow.text = "Rainbow"
            rainbow.checked = currentRainbow
            rainbow.func = function()
                draft.settings[statePrefix .. "Rainbow"] = true
                commitSettingsImmediately()
                refreshColor()
                RefreshFooter()
                if RefreshSettingsPage then RefreshSettingsPage() end
                CloseDropDownMenus()
            end
            UIDropDownMenu_AddButton(rainbow, level)
        end)
        colorButton:SetScript("OnClick", function()
            if not ColorPickerFrame then return end
            local r, g, b = getColor()
            local previous = { r = r, g = g, b = b }
            local function applyColor(nr, ng, nb)
                draft.settings[statePrefix .. "Color"] = { r = nr, g = ng, b = nb }
                commitSettingsImmediately()
                refreshColor()
                RefreshFooter()
            end
            if ColorPickerFrame.SetupColorPickerAndShow then
                ColorPickerFrame:SetupColorPickerAndShow({
                    r = r, g = g, b = b, hasOpacity = false,
                    swatchFunc = function()
                        local nr, ng, nb = ColorPickerFrame:GetColorRGB()
                        applyColor(nr, ng, nb)
                    end,
                    cancelFunc = function() applyColor(previous.r, previous.g, previous.b) end,
                })
            else
                ColorPickerFrame.func = function()
                    local nr, ng, nb = ColorPickerFrame:GetColorRGB()
                    applyColor(nr, ng, nb)
                end
                ColorPickerFrame.cancelFunc = function() applyColor(previous.r, previous.g, previous.b) end
                ColorPickerFrame.hasOpacity = false
                ColorPickerFrame:SetColorRGB(r, g, b)
                ColorPickerFrame:Show()
            end
        end)

        local twirlCheck, twirlLabel = makeCheck(pane, 10, -76, "Twirl", statePrefix .. "Twirl")
        local twirlSpeedLabel = MakeLabel(pane, "Twirl speed", "GameFontHighlightSmall")
        twirlSpeedLabel:SetPoint("TOPLEFT", pane, "TOPLEFT", 10, -81)
        twirlSpeedLabel:Hide()
        local pulseCheck, pulseLabel = makeCheck(pane, 10, -116, "Pulse", statePrefix .. "Pulse")
        local flashCheck, flashLabel = makeCheck(pane, 10, -156, "Flash", statePrefix .. "Flash")

        local function formatMultiplier(value) return string.format("%.2fx", value) end
        local twirlSpeed = makeValueSlider(pane, 146, -82, 226, twirlSpeedKey, 0.1, 3.5, 0.1,
            formatMultiplier, function(value)
                return math.max(0.1, math.min(3.5, math.floor(value * 10 + 0.5) / 10))
            end)
        local speedValues = { 0.25, 0.40, 0.60, 1.00, 1.50, 1.75, 2.00, 2.50, 3.00, 3.50 }
        local function speedStepText(step)
            return string.format("%.2fx", speedValues[math.max(1, math.min(10, math.floor(step + 0.5)))])
        end
        local pulseSpeed = makeValueSlider(pane, 146, -122, 226, pulseStepKey, 1, 10, 1,
            speedStepText, function(value) return math.max(1, math.min(10, math.floor(value + 0.5))) end)
        local flashSpeed = makeValueSlider(pane, 146, -162, 226, flashStepKey, 1, 10, 1,
            speedStepText, function(value) return math.max(1, math.min(10, math.floor(value + 0.5))) end)

        local function innerThicknessText(value)
            value = math.max(0, math.min(25, math.floor(value + 0.5)))
            if value == 0 then return "Default" end
            if value == 25 then return "Fill icon" end
            return string.format("%d%%", math.floor((value / 25) * 100 + 0.5))
        end
        local function outerThicknessText(value)
            value = math.max(0, math.min(8, math.floor(value + 0.5)))
            if value == 0 then return "Default" end
            return string.format("+%.1f%%", value * 2.5)
        end
        local innerLabel = MakeLabel(pane, "Inner thickness", "GameFontHighlightSmall")
        innerLabel:SetPoint("TOPLEFT", pane, "TOPLEFT", 12, -212)
        local innerSlider = makeValueSlider(pane, 128, -219, 244, innerThicknessKey, 0, 25, 1,
            innerThicknessText,
            function(value) return math.max(0, math.min(25, math.floor(value + 0.5))) end)
        AddHelpTooltip(innerSlider.slider, "Inner border thickness",
            "Increase the ring inward. The maximum setting fills the entire minimap icon face with the selected border colour or rainbow.")
        local outerLabel = MakeLabel(pane, "Outer thickness", "GameFontHighlightSmall")
        outerLabel:SetPoint("TOPLEFT", pane, "TOPLEFT", 12, -254)
        local outerSlider = makeValueSlider(pane, 128, -261, 244, outerThicknessKey, 0, 8, 1,
            outerThicknessText,
            function(value) return math.max(0, math.min(8, math.floor(value + 0.5))) end)
        AddHelpTooltip(outerSlider.slider, "Outer border thickness",
            "Increase the ring outward in small steps. The maximum setting expands the outside diameter by 20% beyond its default size.")

        local controls = {
            dropdown = dropdown,
            colorButton = colorButton,
            twirlCheck = twirlCheck, twirlLabel = twirlLabel, twirlSpeed = twirlSpeed,
            pulseCheck = pulseCheck, pulseLabel = pulseLabel, pulseSpeed = pulseSpeed,
            flashCheck = flashCheck, flashLabel = flashLabel, flashSpeed = flashSpeed,
            innerLabel = innerLabel, innerSlider = innerSlider,
            outerLabel = outerLabel, outerSlider = outerSlider,
            pane = pane,
        }
        function controls.refresh()
            local rainbow = isRainbow()
            twirlCheck:SetChecked(rainbow or draft.settings[statePrefix .. "Twirl"] == true)
            pulseCheck:SetChecked(draft.settings[statePrefix .. "Pulse"] == true)
            flashCheck:SetChecked(draft.settings[statePrefix .. "Flash"] == true)
            twirlSpeed.refresh(draft.settings[twirlSpeedKey] or 1.5)
            pulseSpeed.refresh(draft.settings[pulseStepKey] or 5)
            flashSpeed.refresh(draft.settings[flashStepKey] or 5)
            innerSlider.refresh(draft.settings[innerThicknessKey] or 0)
            outerSlider.refresh(draft.settings[outerThicknessKey] or 0)
            refreshColor()
            twirlCheck:SetShown(not rainbow)
            twirlLabel:SetShown(not rainbow)
            twirlSpeedLabel:SetShown(rainbow)
            setLabelEnabled(twirlSpeedLabel, true)
            twirlCheck:SetEnabled(not rainbow)
            setLabelEnabled(twirlLabel, not rainbow)
            twirlSpeed.setEnabled(rainbow or draft.settings[statePrefix .. "Twirl"] == true)
            pulseSpeed.setEnabled(draft.settings[statePrefix .. "Pulse"] == true)
            flashSpeed.setEnabled(draft.settings[statePrefix .. "Flash"] == true)
        end
        function controls.setEnabled(enabled)
            pane:SetAlpha(enabled and 1 or 0.42)
            if enabled then
                UIDropDownMenu_EnableDropDown(dropdown)
            else
                UIDropDownMenu_DisableDropDown(dropdown)
            end
            dropdown:SetAlpha(enabled and 1 or 0.42)
            local rainbow = isRainbow()
            colorButton:SetEnabled(enabled and not rainbow)
            colorButton:SetAlpha(enabled and (rainbow and 0.50 or 1) or 0.42)
            twirlCheck:SetShown(not rainbow)
            twirlLabel:SetShown(not rainbow)
            twirlSpeedLabel:SetShown(rainbow)
            twirlSpeedLabel:SetTextColor(enabled and 1 or 0.48, enabled and 1 or 0.48, enabled and 1 or 0.48)
            twirlCheck:SetEnabled(enabled and not rainbow)
            pulseCheck:SetEnabled(enabled)
            flashCheck:SetEnabled(enabled)
            setLabelEnabled(twirlLabel, enabled and not rainbow)
            setLabelEnabled(pulseLabel, enabled)
            setLabelEnabled(flashLabel, enabled)
            twirlSpeed.setEnabled(enabled and (rainbow or draft.settings[statePrefix .. "Twirl"] == true))
            pulseSpeed.setEnabled(enabled and draft.settings[statePrefix .. "Pulse"] == true)
            flashSpeed.setEnabled(enabled and draft.settings[statePrefix .. "Flash"] == true)
            innerSlider.setEnabled(enabled)
            outerSlider.setEnabled(enabled)
            setLabelEnabled(innerLabel, enabled)
            setLabelEnabled(outerLabel, enabled)
        end
        return controls
    end

    local childWidth = settingsContent.child:GetWidth() or (PANEL_BASE_WIDTH - 72)
    local paneWidth = math.floor((childWidth - 42) / 2)
    local leftPane = makeBorderStatePane(14, "SYNCHRONIZED", "syncBorder", { r = 0.20, g = 0.95, b = 0.38 })
    local rightPane = makeBorderStatePane(28 + paneWidth, "NOT SYNCHRONIZED", "unsyncBorder", { r = 1, g = 0.12, b = 0.12 })

    local tooltipGroup = section("Tooltips",
        "Choose exactly which information appears when hovering over the minimap button.", -480, 190)
    settingsContent.tooltipSyncCheck = CreateFrame("CheckButton", "ForeverAddonManagerPlusTooltipShowSync", tooltipGroup, "UICheckButtonTemplate")
    settingsContent.tooltipSyncCheck:SetPoint("TOPLEFT", tooltipGroup, "TOPLEFT", 12, -50)
    local syncLabel = MakeLabel(tooltipGroup, "Show synchronization status", "GameFontHighlightSmall")
    syncLabel:SetPoint("LEFT", settingsContent.tooltipSyncCheck, "RIGHT", 4, 0)
    settingsContent.tooltipSyncCheck:SetScript("OnClick", function(self)
        draft.settings.tooltipShowSync = self:GetChecked() == true
        commitSettingsImmediately()
        RefreshFooter()
    end)

    settingsContent.tooltipTitleCheck = CreateFrame("CheckButton", "ForeverAddonManagerPlusTooltipShowTitle", tooltipGroup, "UICheckButtonTemplate")
    settingsContent.tooltipTitleCheck:SetPoint("TOPLEFT", tooltipGroup, "TOPLEFT", 500, -50)
    local titleLabel = MakeLabel(tooltipGroup, "Show addon name at top", "GameFontHighlightSmall")
    titleLabel:SetPoint("LEFT", settingsContent.tooltipTitleCheck, "RIGHT", 4, 0)
    settingsContent.tooltipTitleCheck:SetScript("OnClick", function(self)
        draft.settings.tooltipShowTitle = self:GetChecked() == true
        commitSettingsImmediately()
        RefreshFooter()
    end)

    settingsContent.tooltipClassCheck = CreateFrame("CheckButton", "ForeverAddonManagerPlusTooltipShowClass", tooltipGroup, "UICheckButtonTemplate")
    settingsContent.tooltipClassCheck:SetPoint("TOPLEFT", tooltipGroup, "TOPLEFT", 12, -78)
    local classLabel = MakeLabel(tooltipGroup, "Show character class and icon", "GameFontHighlightSmall")
    classLabel:SetPoint("LEFT", settingsContent.tooltipClassCheck, "RIGHT", 4, 0)
    settingsContent.tooltipClassCheck:SetScript("OnClick", function(self)
        draft.settings.tooltipShowClass = self:GetChecked() == true
        commitSettingsImmediately()
        RefreshFooter()
    end)

    showTooltipRoleCheck = CreateFrame("CheckButton", "ForeverAddonManagerPlusTooltipShowRole", tooltipGroup, "UICheckButtonTemplate")
    showTooltipRoleCheck:SetPoint("TOPLEFT", tooltipGroup, "TOPLEFT", 500, -78)
    showTooltipRoleLabel = MakeLabel(tooltipGroup, "Show selected role and Blizzard role icon", "GameFontHighlightSmall")
    showTooltipRoleLabel:SetPoint("LEFT", showTooltipRoleCheck, "RIGHT", 4, 0)
    showTooltipRoleCheck:SetScript("OnClick", function(self)
        draft.settings.tooltipShowRole = self:GetChecked() == true
        commitSettingsImmediately()
        RefreshFooter()
    end)

    settingsContent.tooltipLocationTypeCheck = CreateFrame("CheckButton", "ForeverAddonManagerPlusTooltipShowLocationType", tooltipGroup, "UICheckButtonTemplate")
    settingsContent.tooltipLocationTypeCheck:SetPoint("TOPLEFT", tooltipGroup, "TOPLEFT", 12, -106)
    local locationTypeLabel = MakeLabel(tooltipGroup, "Show location type", "GameFontHighlightSmall")
    locationTypeLabel:SetPoint("LEFT", settingsContent.tooltipLocationTypeCheck, "RIGHT", 4, 0)
    settingsContent.tooltipLocationTypeCheck:SetScript("OnClick", function(self)
        draft.settings.tooltipShowLocationType = self:GetChecked() == true
        commitSettingsImmediately()
        RefreshFooter()
    end)

    showTooltipZoneCheck = CreateFrame("CheckButton", "ForeverAddonManagerPlusTooltipShowZone", tooltipGroup, "UICheckButtonTemplate")
    showTooltipZoneCheck:SetPoint("TOPLEFT", tooltipGroup, "TOPLEFT", 500, -106)
    local zoneLabel = MakeLabel(tooltipGroup, "Show zone name", "GameFontHighlightSmall")
    zoneLabel:SetPoint("LEFT", showTooltipZoneCheck, "RIGHT", 4, 0)
    showTooltipZoneCheck:SetScript("OnClick", function(self)
        draft.settings.tooltipShowZone = self:GetChecked() == true
        commitSettingsImmediately()
        RefreshFooter()
    end)

    showTooltipAddonsCheck = CreateFrame("CheckButton", "ForeverAddonManagerPlusTooltipShowAddons", tooltipGroup, "UICheckButtonTemplate")
    showTooltipAddonsCheck:SetPoint("TOPLEFT", tooltipGroup, "TOPLEFT", 12, -134)
    showTooltipAddonsLabel = MakeLabel(tooltipGroup, "Show enabled/disabled addon list", "GameFontHighlightSmall")
    showTooltipAddonsLabel:SetPoint("LEFT", showTooltipAddonsCheck, "RIGHT", 4, 0)
    showTooltipAddonsCheck:SetScript("OnClick", function(self)
        draft.settings.tooltipShowAddons = self:GetChecked() == true
        commitSettingsImmediately()
        RefreshFooter()
    end)

    local tooltipHelp = CreateFrame("Button", nil, tooltipGroup)
    tooltipHelp:SetSize(16, 16)
    tooltipHelp:SetPoint("LEFT", showTooltipAddonsLabel, "RIGHT", 6, 0)
    local helpText = tooltipHelp:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    helpText:SetPoint("CENTER")
    helpText:SetText("?")
    helpText:SetTextColor(0.55, 0.75, 1.0)
    tooltipHelp:SetScript("OnEnter", function(self)
        if PrepareGameTooltip(self, "ANCHOR_RIGHT") then
            GameTooltip:AddLine("Addon status colors", 1, 1, 1, true)
            GameTooltip:AddLine("Green: Running, or enabled and available when needed.", 0.28, 1.0, 0.42, true)
            GameTooltip:AddLine("Yellow: Enabled but not currently loaded; check the conflict report if this persists.", 1.0, 0.82, 0.25, true)
            GameTooltip:AddLine("Red: Disabled. Disabled add-ons that remain loaded still need a reload to finish unloading.", 1.0, 0.36, 0.36, true)
            GameTooltip:AddLine("Grey: Not installed; saved profile settings are retained.", 0.62, 0.66, 0.74, true)
            GameTooltip:Show()
        end
    end)
    tooltipHelp:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    local chatMessagesGroup = section("Chat Messages",
        "Control diagnostic and location-change messages sent to chat.", -684, 78)
    settingsContent.chatLogMessagesCheck = CreateFrame("CheckButton", "ForeverAddonManagerPlusEnableChatLogMessages", chatMessagesGroup, "UICheckButtonTemplate")
    settingsContent.chatLogMessagesCheck:SetPoint("TOPLEFT", chatMessagesGroup, "TOPLEFT", 12, -42)
    local chatLogMessagesLabel = MakeLabel(chatMessagesGroup, "Enable Chat Log Messages", "GameFontHighlightSmall")
    chatLogMessagesLabel:SetPoint("LEFT", settingsContent.chatLogMessagesCheck, "RIGHT", 4, 0)
    settingsContent.chatLogMessagesCheck:SetScript("OnClick", function(self)
        draft.settings.chatLogMessages = self:GetChecked() == true
        commitSettingsImmediately()
        RefreshFooter()
    end)
    AddHelpTooltip(settingsContent.chatLogMessagesCheck, "Enable Chat Log Messages",
        "When unchecked, ForeverAddonManagerPlus stops printing its diagnostic, action, and location-change messages. The manager continues working normally.")

    local statusGroup = section("Live Synchronization Status",
        "The status compares this location profile with enabled states and required runtime states. It never reloads automatically.", -776, 110)
    settingsContent.syncStatusLabel = MakeLabel(statusGroup, "", "GameFontHighlightSmall")
    settingsContent.syncStatusLabel:SetPoint("TOPLEFT", statusGroup, "TOPLEFT", 18, -61)
    settingsContent.syncStatusLabel:SetHeight(28)
    settingsContent.syncStatusLabel:SetJustifyH("LEFT")
    if settingsContent.syncStatusLabel.SetWordWrap then settingsContent.syncStatusLabel:SetWordWrap(true) end

    settingsContent.showConflictsButton = MakeButton(statusGroup, "Show Conflicts", 116, 26)
    settingsContent.showConflictsButton:SetPoint("TOPRIGHT", statusGroup, "TOPRIGHT", -14, -57)
    settingsContent.syncStatusLabel:SetPoint("RIGHT", settingsContent.showConflictsButton, "LEFT", -8, 0)
    settingsContent.showConflictsButton:Hide()

    local conflictDialog
    local conflictEditBox
    local function showConflictsDialog()
        local _, _, _, _, conflicts = GetSynchronizationStatus()
        conflicts = conflicts or {}
        table.sort(conflicts, AddonSort)
        if not conflictDialog then
            conflictDialog = CreateFrame("Frame", "ForeverAddonManagerPlusConflictsDialog", UIParent, "UIPanelDialogTemplate")
            conflictDialog:SetSize(650, 520)
            conflictDialog:SetPoint("CENTER")
            conflictDialog:SetFrameStrata("DIALOG")
            conflictDialog:SetFrameLevel(225)
            conflictDialog:EnableMouse(true)
            conflictDialog:Hide()

            local title = MakeLabel(conflictDialog, "Synchronization Conflicts", "GameFontNormalLarge")
            title:SetPoint("TOPLEFT", conflictDialog, "TOPLEFT", 24, -22)
            local instruction = MakeLabel(conflictDialog,
                "Select All, then press Ctrl+C to copy the list.", "GameFontHighlightSmall")
            instruction:SetPoint("TOPLEFT", conflictDialog, "TOPLEFT", 24, -50)

            local scroll = CreateFrame("ScrollFrame", "ForeverAddonManagerPlusConflictsScroll", conflictDialog, "UIPanelScrollFrameTemplate")
            scroll:SetPoint("TOPLEFT", conflictDialog, "TOPLEFT", 24, -78)
            scroll:SetPoint("BOTTOMRIGHT", conflictDialog, "BOTTOMRIGHT", -44, 66)
            scroll:SetClipsChildren(true)
            conflictEditBox = CreateFrame("EditBox", nil, scroll)
            conflictEditBox:SetMultiLine(true)
            conflictEditBox:SetAutoFocus(false)
            conflictEditBox:SetMaxLetters(30000)
            conflictEditBox:SetFontObject(GameFontHighlightSmall)
            conflictEditBox:SetJustifyH("LEFT")
            conflictEditBox:SetJustifyV("TOP")
            conflictEditBox:SetTextInsets(8, 8, 8, 8)
            conflictEditBox:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, 0)
            conflictEditBox:SetWidth(560)
            conflictEditBox:SetHeight(360)
            conflictEditBox:SetScript("OnEscapePressed", function() conflictDialog:Hide() end)
            scroll:SetScrollChild(conflictEditBox)
            scroll:SetScript("OnSizeChanged", function(self, width)
                if width and width > 100 then conflictEditBox:SetWidth(width - 10) end
            end)

            local selectAll = MakeButton(conflictDialog, "Select All", 112, 26)
            selectAll:SetPoint("BOTTOMLEFT", conflictDialog, "BOTTOMLEFT", 24, 20)
            selectAll:SetScript("OnClick", function()
                conflictEditBox:SetFocus()
                conflictEditBox:HighlightText()
            end)
            local close = MakeButton(conflictDialog, "Close", 90, 26)
            close:SetPoint("BOTTOMRIGHT", conflictDialog, "BOTTOMRIGHT", -24, 20)
            close:SetScript("OnClick", function() conflictDialog:Hide() end)
        end

        local lines = {
            "Location type: " .. tostring(LOCATION_LABELS[currentLocation] or currentLocation or "Unknown"),
            "Profile: " .. tostring(select(2, GetActiveProfile(currentLocation)) or "Default"),
            "",
        }
        if #conflicts == 0 then
            lines[#lines + 1] = "No synchronization conflicts are currently detected."
        else
            for index, conflict in ipairs(conflicts) do
                lines[#lines + 1] = string.format("%d. %s (%s)", index,
                    tostring(conflict.title or conflict.name), tostring(conflict.name))
                lines[#lines + 1] = "   Saved profile: " .. (conflict.desired and "Enabled" or "Disabled")
                lines[#lines + 1] = "   Current character setting: " .. (conflict.enabled and "Enabled" or "Disabled")
                if conflict.loaded == true then
                    lines[#lines + 1] = "   Runtime: Currently loaded"
                elseif conflict.loaded == false then
                    lines[#lines + 1] = "   Runtime: Not currently loaded"
                else
                    lines[#lines + 1] = "   Runtime: Unknown"
                end
                lines[#lines + 1] = "   Load on demand: " .. (conflict.loadOnDemand and "Yes" or "No")
                lines[#lines + 1] = "   Conditional dependency: " .. (conflict.situationalDependency and "Yes" or "No")
                if conflict.dependencyParent then
                    lines[#lines + 1] = "   Dependency parent: " .. tostring(conflict.dependencyParent)
                end
                lines[#lines + 1] = "   Conflict: " .. tostring(conflict.reason or "State differs")
                lines[#lines + 1] = ""
            end
        end
        local text = table.concat(lines, "\n")
        conflictEditBox:SetText(text)
        local lineCount = 0
        for _ in text:gmatch("\n") do lineCount = lineCount + 1 end
        conflictEditBox:SetHeight(math.max(360, (lineCount + 2) * 18))
        conflictDialog:Show()
        conflictEditBox:SetFocus()
        conflictEditBox:HighlightText()
    end
    settingsContent.showConflictsButton:SetScript("OnClick", showConflictsDialog)

    local resetDefaultsButton = MakeButton(panel, "Reset Defaults", 126, 28)
    resetDefaultsButton:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -22, 22)
    resetDefaultsButton:Hide()
    settingsContent.resetDefaultsButton = resetDefaultsButton
    resetDefaultsButton:SetScript("OnClick", function()
        StaticPopupDialogs["FAMP_RESET_SETTINGS"] = {
            text = "Reset the Settings page to its default values?\n\nThis only resets preferences shown on the Settings tab. Your saved addon profiles for every location type and class/role will be kept.",
            button1 = "Reset Defaults",
            button2 = CANCEL,
            OnAccept = function()
                db.enableChatLogMessages = true
                local savedAngle = db.minimap.angle
                local cpuEnabled = db.minimap.showCPUUsage
                db.minimap.hidden = false
                db.minimap.hide = false
                db.minimap.bronzeBorderMode = "behind"
                db.minimap.idleFadeEnabled = false
                db.minimap.idleAlpha = 1.0
                db.minimap.showTooltipAddons = false
                db.minimap.showTooltipRole = true
                db.minimap.showTooltipClass = true
                db.minimap.showTooltipSync = true
                db.minimap.showTooltipTitle = true
                db.minimap.showTooltipLocationType = true
                db.minimap.showTooltipZone = true
                db.minimap.syncBorderEnabled = true
                db.minimap.syncBorderRainbow = true
                db.minimap.syncBorderRainbowUnsynced = false
                db.minimap.syncBorderPulseSynced = false
                db.minimap.syncBorderTwirlSynced = true
                db.minimap.syncBorderFlashSynced = false
                db.minimap.syncBorderPulseUnsynced = true
                db.minimap.syncBorderTwirlUnsynced = true
                db.minimap.syncBorderFlashUnsynced = false
                db.minimap.syncBorderColorSynced = { r = 0.20, g = 0.95, b = 0.38 }
                db.minimap.syncBorderColorUnsynced = { r = 1.0, g = 0.12, b = 0.12 }
                db.minimap.syncBorderTwirlSpeedSynced = 1.5
                db.minimap.syncBorderTwirlSpeedUnsynced = 1.5
                db.minimap.rainbowSpeed = 1.5
                db.minimap.syncBorderPulseStepSynced = 5
                db.minimap.syncBorderFlashStepSynced = 5
                db.minimap.syncBorderPulseStepUnsynced = 5
                db.minimap.syncBorderFlashStepUnsynced = 5
                db.minimap.syncBorderPulseSpeedSynced = 1.5
                db.minimap.syncBorderFlashSpeedSynced = 1.5
                db.minimap.syncBorderPulseSpeedUnsynced = 1.5
                db.minimap.syncBorderFlashSpeedUnsynced = 1.5
                db.minimap.syncBorderInnerThicknessSynced = 0
                db.minimap.syncBorderOuterThicknessSynced = 0
                db.minimap.syncBorderInnerThicknessUnsynced = 0
                db.minimap.syncBorderOuterThicknessUnsynced = 0
                db.minimap.angle = savedAngle or 225
                db.minimap.showCPUUsage = cpuEnabled == true
                LoadDraft()
                settingsContent.visit.active = true
                settingsContent.visit.changed = { settingsDefaults = true }
                settingsContent.visit.order = { "Settings-page preferences reset to defaults" }
                settingsContent.visit.snapshot = DeepCopy(draft.settings or {})
                if minimapButton then
                    db.minimap.hide = db.minimap.hidden
                    if db.minimap.hidden then
                        minimapButton:Hide()
                    else
                        minimapButton:Show()
                        minimapButton:SetAlpha(1)
                        minimapButton.lastHoverTime = GetTimeSafe()
                    end
                    if minimapButton.UpdateBorderTexture then minimapButton:UpdateBorderTexture() end
                    if minimapButton.ApplyMinimapBorderMode then minimapButton:ApplyMinimapBorderMode() end
                end
                if RefreshSettingsPage then RefreshSettingsPage() end
                RefreshFooter()
                Print("Settings-page preferences were reset to their defaults. Saved addon profiles were not changed.")
            end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            preferredIndex = 3,
        }
        StaticPopup_Show("FAMP_RESET_SETTINGS")
    end)
    AddHelpTooltip(resetDefaultsButton, "Reset Defaults",
        "Restore the preferences on this Settings page only. Saved addon profiles are not affected.")

    settingsContent.savedStatus = MakeLabel(panel, "Settings unchanged", "GameFontHighlightSmall")
    settingsContent.savedStatus:SetJustifyH("LEFT")
    settingsContent.savedStatus:Hide()
    settingsContent.changesInfoButton = CreateFrame("Button", nil, panel)
    settingsContent.changesInfoButton:SetSize(18, 18)
    settingsContent.changesInfoButton:Hide()
    local infoText = settingsContent.changesInfoButton:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    infoText:SetPoint("CENTER")
    infoText:SetText("i")
    infoText:SetTextColor(0.55, 0.78, 1.0)
    settingsContent.changesInfoButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Changes made during this Settings visit", 1, 0.84, 0.25, true)
        if #settingsContent.visit.order == 0 then
            GameTooltip:AddLine("No settings have been changed yet.", 0.82, 0.84, 0.90, true)
        else
            for _, changedLabel in ipairs(settingsContent.visit.order) do
                GameTooltip:AddLine("• " .. changedLabel, 0.86, 0.90, 1.0, true)
            end
        end
        GameTooltip:Show()
    end)
    settingsContent.changesInfoButton:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    RefreshSettingsPage = function()
        if not draft.settings then return end
        settingsContent.chatLogMessagesCheck:SetChecked(draft.settings.chatLogMessages ~= false)
        showMinimapButtonCheck:SetChecked(draft.settings.minimapEnabled == true)
        RefreshBronzeBorderDropdown()
        idleFadeCheck:SetChecked(draft.settings.idleFadeEnabled == true)
        idleOpacityControl.refresh(draft.settings.idleOpacity or 100)
        leftPane.refresh()
        rightPane.refresh()
        showTooltipAddonsCheck:SetChecked(draft.settings.tooltipShowAddons == true)
        showTooltipRoleCheck:SetChecked(draft.settings.tooltipShowRole ~= false)
        settingsContent.tooltipClassCheck:SetChecked(draft.settings.tooltipShowClass ~= false)
        settingsContent.tooltipSyncCheck:SetChecked(draft.settings.tooltipShowSync ~= false)
        settingsContent.tooltipTitleCheck:SetChecked(draft.settings.tooltipShowTitle ~= false)
        settingsContent.tooltipLocationTypeCheck:SetChecked(draft.settings.tooltipShowLocationType ~= false)
        showTooltipZoneCheck:SetChecked(draft.settings.tooltipShowZone ~= false)
        if settingsContent.savedStatus then
            if #settingsContent.visit.order > 0 then
                settingsContent.savedStatus:SetText("All changes saved")
                settingsContent.savedStatus:SetTextColor(0.40, 1.0, 0.50)
            else
                settingsContent.savedStatus:SetText("Settings unchanged")
                settingsContent.savedStatus:SetTextColor(0.68, 0.72, 0.80)
            end
        end

        local minimapEnabled = draft.settings.minimapEnabled == true
        if minimapEnabled then
            if UIDropDownMenu_EnableDropDown then UIDropDownMenu_EnableDropDown(bronzeBorderDropdown) end
        else
            if UIDropDownMenu_DisableDropDown then UIDropDownMenu_DisableDropDown(bronzeBorderDropdown) end
        end
        setLabelEnabled(bronzeBorderLabel, minimapEnabled)
        idleFadeCheck:SetEnabled(minimapEnabled)
        setLabelEnabled(idleFadeLabel, minimapEnabled)
        idleOpacityControl.setEnabled(minimapEnabled and draft.settings.idleFadeEnabled == true)
        opacityLabel:SetTextColor((minimapEnabled and draft.settings.idleFadeEnabled) and 1 or 0.48,
            (minimapEnabled and draft.settings.idleFadeEnabled) and 1 or 0.48,
            (minimapEnabled and draft.settings.idleFadeEnabled) and 1 or 0.48)
        leftPane.setEnabled(minimapEnabled)
        rightPane.setEnabled(minimapEnabled)
        showMinimapButtonLabel:SetTextColor(minimapEnabled and 1 or 0.48, minimapEnabled and 1 or 0.48, minimapEnabled and 1 or 0.48)
        RefreshSynchronizationDisplays()
    end
    RefreshSettingsPage()
end

local function ShowCommandListDialog()
    if not commandListDialog then
        commandListDialog = CreateFrame("Frame", "ForeverAddonManagerPlusCommandListDialog", UIParent, "UIPanelDialogTemplate")
        commandListDialog:SetSize(760, 640)
        commandListDialog:SetPoint("CENTER")
        commandListDialog:SetFrameStrata("DIALOG")
        commandListDialog:SetFrameLevel(213)
        commandListDialog:EnableMouse(true)
        commandListDialog:Hide()

        local title = MakeLabel(commandListDialog, "ForeverAddonManagerPlus Commands", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", commandListDialog, "TOPLEFT", 24, -22)
        local instruction = MakeLabel(commandListDialog,
            "Click a command to select it below, then press Ctrl+C to copy it.", "GameFontHighlightSmall")
        instruction:SetPoint("TOPLEFT", commandListDialog, "TOPLEFT", 24, -48)

        local scroll = CreateFrame("ScrollFrame", "ForeverAddonManagerPlusCommandScroll", commandListDialog, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", commandListDialog, "TOPLEFT", 24, -76)
        scroll:SetPoint("BOTTOMRIGHT", commandListDialog, "BOTTOMRIGHT", -44, 70)
        scroll:EnableMouseWheel(true)
        local commandContent = CreateFrame("Frame", nil, scroll)
        commandContent:SetSize(660, 700)
        scroll:SetScrollChild(commandContent)
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local current = self:GetVerticalScroll() or 0
            local range = self:GetVerticalScrollRange() or 0
            self:SetVerticalScroll(math.max(0, math.min(range, current - delta * 90)))
        end)

        commandCopyBox = CreateFrame("EditBox", nil, commandListDialog, "InputBoxTemplate")
        commandCopyBox:SetSize(280, 24)
        commandCopyBox:SetPoint("BOTTOMLEFT", commandListDialog, "BOTTOMLEFT", 24, 22)
        commandCopyBox:SetAutoFocus(false)
        commandCopyBox:SetText("/famp")

        local commands = {
            { "/famp", "Open or close the manager window." },
            { "/foreveraddonsplus", "Alias for opening or closing the manager." },
            { "/famp scan", "Refresh the installed-addon inventory." },
            { "/famp refresh", "Same as scan; refresh the installed-addon inventory." },
            { "/famp minimap", "Toggle the minimap button." },
            { "/famp cpu", "Toggle the minimap tooltip CPU readout. Requires scriptProfile 1 and a UI reload for profiling." },
            { "/famp location", "Print the detected location type and zone." },
            { "/famp reload", "Apply the current profile and reload when changes are pending." },
            { "/famp status", "Show manager startup and minimap initialization status." },
            { "/famp reset all", "Delete every saved ForeverAddonManagerPlus profile and preference, then restart with fresh defaults." },
            { "/famp settype world", "Temporarily test the World profile. Cleared by a location/equipment change, /reload, or after 60 seconds." },
            { "/famp settype city", "Temporarily test the City profile. Cleared by a location/equipment change, /reload, or after 60 seconds." },
            { "/famp settype instance", "Temporarily test the Instance location profile." },
            { "/famp settype raid", "Temporarily test the Raid location profile." },
            { "/famp settype battleground", "Temporarily test the Battleground location profile." },
            { "/famp settype fishing", "Temporarily test the Fishing location profile." },
            { "/famp settype here", "Clear the temporary override and return to actual location detection." },
            { "/famp settype <type>", "Valid types: world, city, instance, raid, battleground, fishing, here." },
        }

        for index, entry in ipairs(commands) do
            local commandText, descriptionText = entry[1], entry[2]
            local rowHeight = 42
            local commandButton = MakeButton(commandContent, commandText, 205, 26)
            commandButton:SetPoint("TOPLEFT", commandContent, "TOPLEFT", 0, -((index - 1) * rowHeight))
            commandButton:SetScript("OnClick", function()
                commandCopyBox:SetText(commandText)
                commandCopyBox:SetFocus()
                commandCopyBox:HighlightText()
            end)
            AddHelpTooltip(commandButton, commandText, "Click to select this command. Press Ctrl+C in the box below to copy it.")
            local description = MakeLabel(commandContent, descriptionText, "GameFontHighlightSmall")
            description:SetPoint("LEFT", commandButton, "RIGHT", 12, 0)
            description:SetWidth(420)
            description:SetHeight(38)
            description:SetJustifyH("LEFT")
            description:SetJustifyV("MIDDLE")
            if description.SetWordWrap then description:SetWordWrap(true) end
        end
        commandContent:SetHeight(#commands * 42 + 4)

        local close = MakeButton(commandListDialog, "Close", 90, 26)
        close:SetPoint("BOTTOMRIGHT", commandListDialog, "BOTTOMRIGHT", -24, 20)
        close:SetScript("OnClick", function() commandListDialog:Hide() end)
    end
    commandListDialog:Show()
end

local function CreatePanelFooterControls()
    toggleAddonsButton = MakeButton(panel, "Toggle Addons", 140, 28)
    toggleAddonsButton:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 22, 22)
    toggleAddonsButton:SetScript("OnClick", ShowToggleAddonsDialog)
    AddHelpTooltip(toggleAddonsButton, "Toggle Addons",
        "This closes this window and opens Blizzard's AddOns window. If you've changed something here but haven't saved it, you'll be asked what to do first.")

    commandListButton = MakeButton(panel, "Command List", 112, 28)
    commandListButton:SetPoint("LEFT", toggleAddonsButton, "RIGHT", 8, 0)
    commandListButton:SetScript("OnClick", ShowCommandListDialog)

    saveButton = CreateFrame("Button", "ForeverAddonManagerPlusSavePageButton", panel, "UIPanelButtonTemplate")
    saveButton:SetSize(120, 28)
    saveButton:SetText("Save Page")
    saveButton:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -22, 22)
    saveButton:SetScript("OnClick", function()
        if SaveDraft(false) then
            if activePage == "settings" then
                Print("Saved manager settings.")
            else
                Print("Saved the " .. LOCATION_LABELS[activeLocation] .. " page profile.")
                RefreshAddonList()
            end
        end
    end)

    discardButton = MakeButton(panel, "Discard Changes", 130, 28)
    discardButton:SetPoint("RIGHT", saveButton, "LEFT", -8, 0)
    discardButton:SetScript("OnClick", function()
        if IsDraftDirty() then
            DiscardDraft()
            Print("Unsaved changes discarded.")
        end
    end)

    reloadButton = MakeButton(panel, "Reload UI", 105, 28)
    reloadButton:SetPoint("RIGHT", discardButton, "LEFT", -8, 0)
    reloadButton:SetScript("OnClick", function()
        if IsInCombatLockdownSafe() then
            Print("Reload is unavailable during combat.")
            return
        end
        ReloadWithCurrentLocation()
    end)
    reloadButton:Hide()

    footerStatus = MakeLabel(panel, "", "GameFontHighlightSmall")
    footerStatus:SetPoint("LEFT", commandListButton, "RIGHT", 12, 0)
    footerStatus:SetPoint("RIGHT", reloadButton, "LEFT", -12, 0)
    footerStatus:SetJustifyH("LEFT")

    -- Settings have their own fixed-footer saved indicator and Reset Defaults action.
    -- The status and its hover summary remain visible even when the content is scrolled.
    if settingsContent and settingsContent.savedStatus then
        settingsContent.savedStatus:ClearAllPoints()
        settingsContent.savedStatus:SetPoint("LEFT", commandListButton, "RIGHT", 12, 0)
        settingsContent.savedStatus:SetWidth(156)
        settingsContent.savedStatus:SetHeight(22)
        settingsContent.savedStatus:SetJustifyH("LEFT")
        settingsContent.changesInfoButton:ClearAllPoints()
        settingsContent.changesInfoButton:SetPoint("LEFT", settingsContent.savedStatus, "RIGHT", 3, 0)
    end
end

local function ConfigurePanelScripts()
    panel:SetScript("OnShow", function()
        UpdatePanelScale()
        if preserveDraftOnShow then
            return
        end
        CheckLocation()
        -- Every fresh open starts on the actual location-type tab, never on World by default.
        if currentLocation and LOCATION_LABELS[currentLocation] then
            activeLocation = currentLocation
            activePage = currentLocation
        end
        uiReady = true
        LoadDraft()
        UpdatePageVisibility()
        RefreshLocationHeader()
        RefreshProfileDropdown()
        RefreshAddonList()
        RefreshFooter()
        ShowSetupPrompt()
    end)

    panel:SetScript("OnHide", function(self)
        if reloadPromptDialog and reloadPromptDialog:IsShown() then
            reloadPromptDialog:Hide()
        end
        if activePage == "settings" then
            settingsContent.visit.active = false
            settingsContent.visit.changed = {}
            settingsContent.visit.order = {}
            settingsContent.visit.snapshot = nil
        end
        if internalHide or not uiReady then
            return
        end
        if IsDraftDirty() then
            preserveDraftOnShow = true
            self:Show()
            preserveDraftOnShow = false
            RequestNavigation(ClosePanelNow)
        else
            ApplyDeferredRoleProfile()
            local showAfterClose = self.reloadPromptAfterClose == true
            self.reloadPromptAfterClose = false
            if showAfterClose and pendingReload then ShowReloadPrompt() end
        end
    end)

    panel:Hide()

    if type(UISpecialFrames) == "table" then
        local found = false
        for _, name in ipairs(UISpecialFrames) do
            if name == "ForeverAddonManagerPlusPanel" then
                found = true
                break
            end
        end
        if not found then
            table.insert(UISpecialFrames, "ForeverAddonManagerPlusPanel")
        end
        -- Both names are registered here; when the prompt is shown it temporarily
        -- replaces the manager in UISpecialFrames so one Escape closes only the prompt.
        for index = #UISpecialFrames, 1, -1 do
            if UISpecialFrames[index] == "ForeverAddonManagerPlusReloadPrompt" then
                table.remove(UISpecialFrames, index)
            end
        end
        table.insert(UISpecialFrames, "ForeverAddonManagerPlusReloadPrompt")
    end
end

local function CreatePanel()
    if panel then
        return
    end

    CreatePanelShell()
    CreatePanelTabsAndPages()
    CreatePanelLocationControls()
    CreatePanelSettingsControls()
    CreatePanelFooterControls()
    ConfigurePanelScripts()
end

local function RefreshMinimapButtonPosition()
    if not minimapButton or not Minimap or not LibDBIcon
        or type(LibDBIcon.Refresh) ~= "function" then
        return
    end

    -- Leatrix Plus reparents bagged buttons into its bag frame.  Do not move
    -- those buttons back onto the minimap when the minimap itself is resized.
    if minimapButton.GetParent and minimapButton:GetParent() ~= Minimap then
        return
    end

    local buttonDB = db and db.minimap
    if not buttonDB then return end
    local position = tonumber(buttonDB.minimapPos) or tonumber(buttonDB.angle) or 225
    buttonDB.minimapPos = position % 360
    LibDBIcon:Refresh(MINIMAP_DBICON_NAME, buttonDB)
end

local function ToggleMinimapButton()
    if not db then
        Print("The saved settings are not ready yet. Try again shortly.")
        return
    end

    if not minimapButton then
        minimapRetryErrorShown = false
        if not Minimap then
            db.minimap.hidden = false
            db.minimap.hide = false
            Print("The minimap is not ready yet. The button will appear when the minimap loads.")
            return
        end
        if not TryCreateMinimapButton() then
            Print("The minimap button could not be created. Use /famp status for details.")
            return
        end
        if not db.minimap.hidden then
            minimapButton:Show()
            minimapButton:SetAlpha(1)
            Print("Minimap button is enabled.")
            return
        end
    end

    db.minimap.hidden = not db.minimap.hidden
    db.minimap.hide = db.minimap.hidden
    if db.minimap.hidden then
        minimapButton:Hide()
        Print("Minimap button hidden.")
    else
        minimapButton:Show()
        minimapButton:SetAlpha(1)
        minimapButton.lastHoverTime = GetTimeSafe()
        Print("Minimap button shown.")
    end
end

local CLASS_ICON_FALLBACK_COORDS = {
    WARRIOR = { 0, 0.25, 0, 0.25 },
    MAGE = { 0.25, 0.49609375, 0, 0.25 },
    ROGUE = { 0.49609375, 0.7421875, 0, 0.25 },
    DRUID = { 0.7421875, 0.98828125, 0, 0.25 },
    HUNTER = { 0, 0.25, 0.25, 0.5 },
    SHAMAN = { 0.25, 0.49609375, 0.25, 0.5 },
    PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 },
    WARLOCK = { 0.7421875, 0.98828125, 0.25, 0.5 },
    PALADIN = { 0, 0.25, 0.5, 0.75 },
}

local function GetClassIconMarkup(classToken)
    local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classToken]
        or CLASS_ICON_FALLBACK_COORDS[classToken]
    if type(coords) ~= "table" then
        return "|TInterface\\Icons\\INV_Misc_QuestionMark:16:16|t "
    end
    return string.format(
        "|TInterface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes:16:16:0:0:256:256:%d:%d:%d:%d|t ",
        math.floor(coords[1] * 256 + 0.5), math.floor(coords[2] * 256 + 0.5),
        math.floor(coords[3] * 256 + 0.5), math.floor(coords[4] * 256 + 0.5))
end

local function GetRoleIconMarkup(role)
    if role == "DPS" then
        return "|TInterface\\LFGFrame\\UI-LFG-ICON-ROLES:16:16:0:0:256:64:64:128:0:64|t "
    elseif role == "Healer" then
        return "|TInterface\\LFGFrame\\UI-LFG-ICON-ROLES:16:16:0:0:256:64:192:256:0:64|t "
    elseif role == "Tank" then
        return "|TInterface\\LFGFrame\\UI-LFG-ICON-ROLES:16:16:0:0:256:64:128:192:0:64|t "
    elseif role == "Support" then
        return "|TInterface\\Icons\\INV_Misc_QuestionMark:16:16|t "
    end
    return ""
end

CreateMinimapButton = function()
    if minimapButton then
        return
    end
    if not Minimap then
        return
    end
    if not LibDataBroker or not LibDBIcon then
        error("LibDataBroker-1.1 or LibDBIcon-1.0 could not be loaded.")
    end

    db.minimap.minimapPos = tonumber(db.minimap.minimapPos) or tonumber(db.minimap.angle) or 225
    db.minimap.minimapPos = db.minimap.minimapPos % 360
    db.minimap.angle = db.minimap.minimapPos
    db.minimap.hide = db.minimap.hidden == true

    local dataObject = LibDataBroker:GetDataObjectByName(MINIMAP_DBICON_NAME)
    if not dataObject then
        dataObject = LibDataBroker:NewDataObject(MINIMAP_DBICON_NAME, {
            type = "launcher",
            text = "Forever Addon Manager Plus",
            label = "Forever Addon Manager Plus",
            icon = MINIMAP_ICON,
            OnEnter = function(self)
                self.lastHoverTime = GetTimeSafe()
        self:SetAlpha(1)
        if PrepareGameTooltip(self, "ANCHOR_NONE") then
            GameTooltip:ClearAllPoints()
            local cursorX, cursorY
            if type(GetCursorPosition) == "function" then
                cursorX, cursorY = GetCursorPosition()
            end
            local scale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
            if cursorX and cursorY and scale and scale > 0 then
                -- Keep the list to the left of the cursor so it doesn't cover the minimap.
                GameTooltip:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMLEFT", cursorX / scale - 14, cursorY / scale)
            else
                GameTooltip:SetPoint("BOTTOMRIGHT", self, "TOPLEFT", -8, 0)
            end
            if type(GameTooltip.SetClampedToScreen) == "function" then
                GameTooltip:SetClampedToScreen(true)
            end

            self.cpuTooltipVisible = db.minimap.showCPUUsage == true
            self.cpuTooltipRightLine = nil
            if self.cpuTooltipVisible then
                local initialCPUText = self.cpuUsageText or "CPU: Measuring..."
                GameTooltip:AddDoubleLine("", initialCPUText, 0.65, 0.68, 0.74, 0.88, 0.92, 1.0)
                local lineNumber = GameTooltip.NumLines and GameTooltip:NumLines() or 1
                self.cpuTooltipRightLine = _G["GameTooltipTextRight" .. tostring(lineNumber)]
                self.cpuPreviousCPU = nil
                self.cpuPreviousSampleTime = nil
                self.cpuSampleElapsed = 0
                if self.SampleCPUUsage then self:SampleCPUUsage(true) end
            end
            if db.minimap.showTooltipTitle ~= false then
                GameTooltip:AddLine(RAINBOW_ADDON_NAME, 1, 1, 1, true)
            end
            local function AddSynchronizationTooltipLine()
                local synchronized = GetSynchronizationStatus()
                if synchronized then
                    GameTooltip:AddLine("|TInterface\\COMMON\\Indicator-Green:14:14:0:0|t  |cff54e879Synchronized|r", 1, 1, 1, true)
                else
                    GameTooltip:AddLine("|TInterface\\COMMON\\Indicator-Red:14:14:0:0|t  |cffff6868Not Synchronized|r", 1, 1, 1, true)
                end
            end
            if db.minimap.showTooltipClass ~= false or db.minimap.showTooltipRole ~= false then
                local role, classToken, className = GetActiveRole()
                if db.minimap.showTooltipClass ~= false then
                    GameTooltip:AddLine("Class: " .. GetClassIconMarkup(classToken) .. tostring(className), 1, 1, 1, true)
                end
                if db.minimap.showTooltipRole ~= false then
                    if role then
                        GameTooltip:AddLine("Role: " .. GetRoleIconMarkup(role) .. role, 1, 1, 1, true)
                    else
                        GameTooltip:AddLine("Role: Standard location profiles", 1, 1, 1, true)
                    end
                end
            end
            if db.minimap.showTooltipLocationType ~= false then
                GameTooltip:AddLine("Location type: |cff54e879" .. tostring(LOCATION_LABELS[currentLocation] or "Detecting") .. "|r", 0.55, 0.85, 1, true)
            end
            if db.minimap.showTooltipZone ~= false then
                local zoneColor = GetZoneControlColor()
                GameTooltip:AddLine("Zone: |c" .. zoneColor .. tostring(currentLocationName or "Unknown area") .. "|r",
                    0.55, 0.85, 1, true)
            end

            if db.minimap.showTooltipAddons == true then
                local addons = {}
                for folderName, addon in pairs(installedAddons) do
                    local enabled = GetAddonEnabled(folderName, addon.index)
                    local loaded = IsAddonLoaded(folderName)
                    local loadable, loadReason = GetAddonLoadability(folderName, addon.index)
                    addons[#addons + 1] = {
                        name = folderName,
                        title = addon.title or folderName,
                        installed = true,
                        currentEnabled = enabled,
                        loaded = loaded,
                        loadable = loadable,
                        loadReason = loadReason,
                        loadOnDemand = addon.loadOnDemand == true,
                        situationalDependency = addon.situationalDependency == true,
                        locked = addon.locked,
                    }
                end
                table.sort(addons, function(a, b)
                    local aTitle = tostring(a.title):lower()
                    local bTitle = tostring(b.title):lower()
                    if aTitle == bTitle then
                        return a.name:lower() < b.name:lower()
                    end
                    return aTitle < bTitle
                end)
                GameTooltip:AddLine(" ")
                if db.minimap.showTooltipSync ~= false then
                    AddSynchronizationTooltipLine()
                end
                GameTooltip:AddLine("Addons", 1, 0.82, 0.25)
                if #addons == 0 then
                    GameTooltip:AddLine("No installed addons found", 0.7, 0.7, 0.7)
                else
                    for _, addon in ipairs(addons) do
                        local isAvailable = addon.currentEnabled == true
                            and (addon.loaded == true or addon.loadOnDemand == true or addon.situationalDependency == true)
                        local marker
                        if isAvailable then
                            marker = "|TInterface\\COMMON\\Indicator-Green:10:10:0:-2|t  "
                        elseif addon.currentEnabled == true then
                            marker = "|TInterface\\COMMON\\Indicator-Yellow:10:10:0:-2|t  "
                        else
                            marker = "|TInterface\\COMMON\\Indicator-Red:10:10:0:-2|t  "
                        end
                        GameTooltip:AddLine(marker .. addon.title, 1, 1, 1, true)
                    end
                end
            elseif db.minimap.showTooltipSync ~= false then
                GameTooltip:AddLine(" ")
                AddSynchronizationTooltipLine()
            end
            GameTooltip:Show()
        end
            end,
            OnLeave = function(self)
                self.lastHoverTime = GetTimeSafe()
        self.cpuTooltipVisible = false
        self.cpuTooltipRightLine = nil
        if GameTooltip then
            GameTooltip:Hide()
        end
            end,
            OnClick = function(self, mouseButton)
                if mouseButton ~= "LeftButton" then
            return
        end
        if self.lastDragStop and GetTimeSafe() - self.lastDragStop < 0.25 then
            return
        end
        if not TryCreatePanel() then
            return
        end
        if panel:IsShown() then
            RequestNavigation(ClosePanelNow)
        else
            CheckLocation()
            if currentLocation and LOCATION_LABELS[currentLocation] then
                activeLocation = currentLocation
                activePage = currentLocation
            end
            RefreshSynchronizationDisplays()
            panel:Show()
        end
            end,
        })
    end

    if not LibDBIcon:IsRegistered(MINIMAP_DBICON_NAME) then
        LibDBIcon:Register(MINIMAP_DBICON_NAME, dataObject, db.minimap)
    end

    local button = LibDBIcon:GetMinimapButton(MINIMAP_DBICON_NAME)
    if not button then
        error("LibDBIcon registered the manager button but did not return its frame.")
    end

    -- Keep the standard LibDBIcon button, but style its textures directly so
    -- this addon does not depend on optional Leatrix-specific LibDBIcon helpers.
    button:SetSize(MINIMAP_BUTTON_SIZE, MINIMAP_BUTTON_SIZE)
    if button.background then
        button.background:Hide()
    end
    if button.border then
        if type(LibDBIcon.ResetButtonBorder) == "function" then
            LibDBIcon:ResetButtonBorder(MINIMAP_DBICON_NAME)
        end
        if db.minimap.bronzeBorderMode == "off" then
            button.border:Hide()
        else
            button.border:Show()
        end
    end

    local icon = button.icon
    if icon then
        icon:SetTexture(MINIMAP_ICON)
        icon:SetSize(24, 24)
        icon:ClearAllPoints()
        icon:SetPoint("CENTER")
        if type(icon.UpdateCoord) == "function" then
            icon:UpdateCoord()
        end

        -- The minimap-specific copy of the artwork has a circular alpha channel,
        -- so the icon has no square corners behind its custom synchronization ring.
    end

    local syncBorder = button:CreateTexture(nil, "OVERLAY", nil, 1)
    syncBorder:SetTexture(NEBULA_BACKGROUND)
    syncBorder:SetTexCoord(unpack(MINIMAP_BORDER_CONFIG.solidTexCoords))
    syncBorder:SetSize(36.4, 36.4)
    syncBorder:SetPoint("CENTER", icon, "CENTER", 0, 0)
    syncBorder:SetBlendMode("BLEND")
    syncBorder:SetVertexColor(0.20, 0.95, 0.38, 1)
    button.syncBorder = syncBorder

    local twirlBorder = button:CreateTexture(nil, "OVERLAY", nil, 2)
    twirlBorder:SetTexture(NEBULA_BACKGROUND)
    twirlBorder:SetTexCoord(unpack(MINIMAP_BORDER_CONFIG.twirlTexCoords))
    twirlBorder:SetSize(36.4, 36.4)
    twirlBorder:SetPoint("CENTER", icon, "CENTER", 0, 0)
    twirlBorder:SetBlendMode("BLEND")
    twirlBorder:SetVertexColor(1, 1, 1, 1)
    twirlBorder:Hide()
    button.syncBorderTwirl = twirlBorder

    -- The native LibDBIcon tracking border is the independent bronze layer.
    -- OVERLAY sublevel 0 places it underneath the addon's sublevel 1/2 glow.
    function button:ApplyMinimapBorderMode()
        local mode = db and db.minimap and db.minimap.bronzeBorderMode or "behind"
        if mode ~= "standalone" and mode ~= "off" then
            mode = "behind"
        end

        if self.border then
            if mode == "off" then self.border:Hide() else self.border:Show() end
        end
        if self.syncBorder then
            if mode == "standalone" or not db or not db.minimap or db.minimap.syncBorderEnabled == false then
                self.syncBorder:Hide()
                if self.syncBorderTwirl then self.syncBorderTwirl:Hide() end
            else
                self.syncBorder:Show()
            end
        end
    end

    button.syncBorderState = "unsynced"
    button.syncBorderElapsed = 0

    local function setAtlasTile(texture, modeBase, innerLevel, outerLevel)
        innerLevel = math.max(0, math.min(25, math.floor((tonumber(innerLevel) or 0) + 0.5)))
        outerLevel = math.max(0, math.min(8, math.floor((tonumber(outerLevel) or 0) + 0.5)))
        local tileIndex = modeBase + (innerLevel * 9) + outerLevel
        local column = tileIndex % 32
        local row = math.floor(tileIndex / 32)
        local cell = 1 / 32
        local u1 = 0.5 + (column * cell * 0.5)
        local u2 = u1 + (cell * 0.5)
        local v1 = row * cell
        local v2 = v1 + cell
        texture:SetTexCoord(u1, u2, v1, v2)
    end

    function button:UpdateBorderTexture()
        local isSynced = self.syncBorderState == "synced"
        local suffix = isSynced and "Synced" or "Unsynced"
        local inner = tonumber(db.minimap["syncBorderInnerThickness" .. suffix]) or 0
        local outer = tonumber(db.minimap["syncBorderOuterThickness" .. suffix]) or 0
        inner = math.max(0, math.min(25, math.floor(inner + 0.5)))
        outer = math.max(0, math.min(8, math.floor(outer + 0.5)))
        local rainbow = isSynced and (db.minimap.syncBorderRainbow == true)
            or (not isSynced and db.minimap.syncBorderRainbowUnsynced == true)
        local base = rainbow and 234 or 0
        setAtlasTile(self.syncBorder, base, inner, outer)
        setAtlasTile(self.syncBorderTwirl, 468, inner, outer)

        -- The twirl atlas is a white highlight texture.  Tint it with the same
        -- selected colour as the main ring instead of allowing it to wash the
        -- custom colour out to white while it sits above the ring.
        local color = isSynced and db.minimap.syncBorderColorSynced or db.minimap.syncBorderColorUnsynced
        local r = tonumber(color and color.r) or (isSynced and 0.20 or 1.0)
        local g = tonumber(color and color.g) or (isSynced and 0.95 or 0.12)
        local b = tonumber(color and color.b) or (isSynced and 0.38 or 0.12)
        if rainbow then
            self.syncBorder:SetVertexColor(1, 1, 1, 1)
        else
            self.syncBorder:SetVertexColor(r, g, b, 1)
        end
        self.syncBorderTwirl:SetVertexColor(r, g, b, 1)
        self.syncBorderAtlasKey = suffix .. ":" .. tostring(inner) .. ":" .. tostring(outer) .. ":" .. tostring(rainbow)
    end

    function button:SampleCPUUsage(forceBaseline)
        if not db or not db.minimap or db.minimap.showCPUUsage ~= true then return end
        local updateFunc = _G.UpdateAddOnCPUUsage
        local getFunc = _G.GetAddOnCPUUsage
        if type(updateFunc) ~= "function" or type(getFunc) ~= "function" then
            self.cpuUsageText = "CPU: API unavailable"
        else
            local profiling = type(GetCVar) == "function" and GetCVar("scriptProfile") or nil
            if profiling ~= nil and tostring(profiling) ~= "1" then
                self.cpuUsageText = "CPU: Profiling off"
            else
                local okUpdate = pcall(updateFunc)
                local okValue, usage = pcall(getFunc, ADDON_FOLDER)
                if not okUpdate or not okValue or type(usage) ~= "number" then
                    self.cpuUsageText = "CPU: Unavailable"
                else
                    local now = GetTimeSafe()
                    if forceBaseline or not self.cpuPreviousCPU or not self.cpuPreviousSampleTime then
                        self.cpuPreviousCPU = usage
                        self.cpuPreviousSampleTime = now
                        self.cpuUsageText = "CPU: Measuring..."
                    else
                        local elapsed = math.max(0.1, now - self.cpuPreviousSampleTime)
                        local delta = math.max(0, usage - self.cpuPreviousCPU)
                        local msPerSecond = delta / elapsed
                        local percent = msPerSecond / 10
                        self.cpuUsageText = string.format("CPU: %.2f ms/s (%.2f%%)", msPerSecond, percent)
                        self.cpuPreviousCPU = usage
                        self.cpuPreviousSampleTime = now
                    end
                end
            end
        end
        if self.cpuTooltipVisible and self.cpuTooltipRightLine then
            self.cpuTooltipRightLine:SetText(self.cpuUsageText or "CPU: unavailable")
            if GameTooltip then GameTooltip:Show() end
        end
    end

    button:UpdateBorderTexture()
    button.lastHoverTime = GetTimeSafe()
    minimapButton = button
    button:ApplyMinimapBorderMode()

    -- HookScript preserves LibDBIcon's own OnUpdate drag handler.  The custom
    -- update work now runs alongside it instead of replacing it.
    button:HookScript("OnDragStart", function(self)
        self.dragging = true
        self.lastHoverTime = GetTimeSafe()
    end)
    button:HookScript("OnDragStop", function(self)
        self.dragging = false
        self.lastDragStop = GetTimeSafe()
        self.lastHoverTime = self.lastDragStop
        db.minimap.angle = tonumber(db.minimap.minimapPos) or db.minimap.angle or 225
    end)
    -- LibDBIcon assigns and clears the button's OnUpdate script while dragging.
    -- A HookScript on that button is therefore not a reliable home for persistent
    -- border animation.  Use a separate child driver so the visual effects keep
    -- updating without interfering with LibDBIcon's drag handler.
    local updateDriver = CreateFrame("Frame", nil, button)
    updateDriver:SetAllPoints(button)
    updateDriver:EnableMouse(false)
    updateDriver:SetScript("OnUpdate", function(_, elapsed)
        local self = button
        local overMinimap = Minimap and Minimap.IsMouseOver and Minimap:IsMouseOver()
        local overButton = self.IsMouseOver and self:IsMouseOver()
        local now = GetTimeSafe()
        if overMinimap or overButton or self.dragging then
            self.lastHoverTime = now
        end

        -- Let LibDBIcon own visibility animation when another minimap addon
        -- requests its standard ShowOnEnter behaviour (for example, Leatrix
        -- Plus's Hide addon buttons option).  Our custom idle fade remains
        -- available whenever that shared behaviour is not active.
        if self.showOnMouseover ~= true then
            if overMinimap or overButton or self.dragging then
                self:SetAlpha(1)
            elseif db and db.minimap and db.minimap.idleFadeEnabled == true then
                local lastHover = self.lastHoverTime or now
                if now - lastHover >= MINIMAP_FADE_DELAY then
                    local idleAlpha = tonumber(db.minimap.idleAlpha)
                    if idleAlpha == nil then idleAlpha = DEFAULT_IDLE_ALPHA end
                    if idleAlpha > 0 and idleAlpha < 0.15 then idleAlpha = 0 end
                    idleAlpha = math.max(0, math.min(1, idleAlpha))
                    local alpha = self:GetAlpha() or 1
                    alpha = math.max(idleAlpha, alpha - (elapsed * MINIMAP_FADE_SPEED))
                    self:SetAlpha(alpha)
                else
                    self:SetAlpha(1)
                end
            else
                self:SetAlpha(1)
            end
        end

        if self.cpuTooltipVisible and db and db.minimap and db.minimap.showCPUUsage == true then
            self.cpuSampleElapsed = (self.cpuSampleElapsed or 0) + (elapsed or 0)
            if self.cpuSampleElapsed >= 1.0 then
                self.cpuSampleElapsed = 0
                if self.SampleCPUUsage then self:SampleCPUUsage(false) end
            end
        end

        if self.syncBorder then
            local bronzeBorderMode = db and db.minimap and db.minimap.bronzeBorderMode or "behind"
            if not db or not db.minimap or db.minimap.syncBorderEnabled == false or bronzeBorderMode == "standalone" then
                self.syncBorder:Hide()
                if self.syncBorderTwirl then self.syncBorderTwirl:Hide() end
            else
                self.syncBorder:Show()
                local status = self.syncBorderState or "unknown"
                local isSynced = status == "synced"
                local suffix = isSynced and "Synced" or "Unsynced"
                local rainbow = isSynced and db.minimap.syncBorderRainbow == true
                    or (not isSynced and db.minimap.syncBorderRainbowUnsynced == true)
                local flashing = db.minimap["syncBorderFlash" .. suffix] == true
                local pulsing = db.minimap["syncBorderPulse" .. suffix] == true
                local twirling = db.minimap["syncBorderTwirl" .. suffix] == true
                local color = isSynced and db.minimap.syncBorderColorSynced or db.minimap.syncBorderColorUnsynced
                local r, g, b = tonumber(color and color.r) or (isSynced and 0.20 or 1),
                    tonumber(color and color.g) or (isSynced and 0.95 or 0.12),
                    tonumber(color and color.b) or (isSynced and 0.38 or 0.12)
                local now = GetTimeSafe()
                local twirlSpeed = tonumber(db.minimap["syncBorderTwirlSpeed" .. suffix]) or 1.5
                local pulseSpeed = tonumber(db.minimap["syncBorderPulseSpeed" .. suffix]) or 1.5
                local flashSpeed = tonumber(db.minimap["syncBorderFlashSpeed" .. suffix]) or 1.5
                local rotation = (now * (math.pi * 2 / MINIMAP_BORDER_CONFIG.baseRotationSeconds) * twirlSpeed) % (math.pi * 2)
                local inner = tonumber(db.minimap["syncBorderInnerThickness" .. suffix]) or 0
                local outer = tonumber(db.minimap["syncBorderOuterThickness" .. suffix]) or 0
                local tileKey = suffix .. ":" .. tostring(inner) .. ":" .. tostring(outer) .. ":" .. tostring(rainbow)
                if self.syncBorderAtlasKey ~= tileKey then
                    self:UpdateBorderTexture()
                end
                if rainbow then
                    if type(self.syncBorder.SetRotation) == "function" then self.syncBorder:SetRotation(rotation) end
                else
                    if type(self.syncBorder.SetRotation) == "function" then self.syncBorder:SetRotation(0) end
                end

                local alpha = 1
                if pulsing and status ~= "unknown" then
                    local pulseWave = (math.sin(now * (math.pi * 2 / MINIMAP_BORDER_CONFIG.pulsePeriodSeconds) * pulseSpeed) + 1) * 0.5
                    alpha = 0.35 + (0.65 * pulseWave)
                end
                if flashing and status ~= "unknown" then
                    alpha = alpha * ((math.floor(now * MINIMAP_BORDER_CONFIG.flashToggleRate * flashSpeed) % 2 == 0) and 1 or 0)
                end
                if status == "unknown" then
                    r, g, b, alpha = 0.55, 0.58, 0.66, 0.85
                    rainbow, pulsing, twirling = false, false, false
                end
                if rainbow then
                    self.syncBorder:SetVertexColor(1, 1, 1, alpha)
                else
                    self.syncBorder:SetVertexColor(r, g, b, alpha)
                end

                if twirling and not rainbow and status ~= "unknown" and self.syncBorderTwirl then
                    self.syncBorderTwirl:Show()
                    if type(self.syncBorderTwirl.SetRotation) == "function" then
                        self.syncBorderTwirl:SetRotation(rotation)
                    end
                    self.syncBorderTwirl:SetVertexColor(r, g, b, alpha)
                elseif self.syncBorderTwirl then
                    self.syncBorderTwirl:Hide()
                    if type(self.syncBorderTwirl.SetRotation) == "function" then
                        self.syncBorderTwirl:SetRotation(0)
                    end
                end
            end
        end
    end)
    updateDriver:Show()
    button.minimapUpdateDriver = updateDriver

    if not minimapSizeHooked and Minimap.HookScript then
        Minimap:HookScript("OnSizeChanged", function()
            if C_Timer and type(C_Timer.After) == "function" then
                C_Timer.After(0, RefreshMinimapButtonPosition)
            else
                RefreshMinimapButtonPosition()
            end
        end)
        minimapSizeHooked = true
    end

    button:ApplyMinimapBorderMode()
    if db.minimap.hidden then
        button:Hide()
    else
        button:Show()
    end
end


local function PrintMinimapLibraryStatus()
    if not LibDBIcon then
        Print("LibDBIcon: unavailable; the standard minimap library did not load.")
        return
    end

    local button
    if type(LibDBIcon.GetMinimapButton) == "function" then
        button = LibDBIcon:GetMinimapButton(MINIMAP_DBICON_NAME)
    end
    local registered = type(LibDBIcon.IsRegistered) == "function"
        and LibDBIcon:IsRegistered(MINIMAP_DBICON_NAME) or false
    local inList = false
    if type(LibDBIcon.GetButtonList) == "function" then
        for _, name in ipairs(LibDBIcon:GetButtonList()) do
            if name == MINIMAP_DBICON_NAME then
                inList = true
                break
            end
        end
    end

    local parentName = "none"
    if button and button.GetParent then
        local parent = button:GetParent()
        if parent then
            parentName = (parent.GetName and parent:GetName()) or "unnamed frame"
            if parent == Minimap then parentName = "Minimap" end
        end
    end
    local label = button and button.dataObject and button.dataObject.label or "none"
    local hidden = button and button.db and tostring(button.db.hide) or "no button database"
    local shown = button and button.IsShown and tostring(button:IsShown()) or "no button"
    local keepValue = _G.LeaPlusDB and _G.LeaPlusDB.MiniKeepButtons
        and _G.LeaPlusDB.MiniKeepButtons[string.lower(MINIMAP_DBICON_NAME)]
    local bagState = _G.LeaPlusLC and _G.LeaPlusLC["MinimapButtonBag"] or "unavailable"

    Print("LibDBIcon registration: " .. tostring(registered) .. "; button list: " .. tostring(inList) .. ".")
    Print("Button label: " .. tostring(label) .. "; db.hide: " .. tostring(hidden) .. "; visible: " .. shown .. "; parent: " .. parentName .. ".")
    Print("Leatrix Plus Button Bag: " .. tostring(bagState) .. "; Kept Buttons entry: " .. tostring(keepValue) .. ".")
    Print("For the bag, expect registration=true, db.hide=false, Button Bag=On, and Kept Buttons=nil/false.")
end

TryCreatePanel = function()
    if panelCreationError then
        Print("The settings window could not be created: " .. panelCreationError)
        return false
    end
    if panel then
        return true
    end

    local ok, err = pcall(CreatePanel)
    if not ok then
        panelCreationError = tostring(err)
        Print("Could not create the settings window: " .. panelCreationError)
        return false
    end
    return panel ~= nil
end

TryCreateMinimapButton = function()
    if minimapButton then
        return true
    end
    if not db or not Minimap then
        return false
    end

    local ok, err = pcall(CreateMinimapButton)
    if not ok then
        minimapRetryErrorShown = true
        Print("Could not create the minimap button: " .. tostring(err))
        return false
    end
    return minimapButton ~= nil
end

-- Isolate startup and event-registration locals from the main chunk's local-variable budget.
(function()
local function RunStartupStep(label, callback)
    local ok, err = pcall(callback)
    if not ok then
        Print("Startup issue while " .. label .. ": " .. tostring(err))
        return false
    end
    return true
end

local function SetTestLocationType(requestedType)
    requestedType = Trim(requestedType):lower()
    if not db then
        Print("Saved settings are not ready yet. Try again shortly.")
        return
    end

    if requestedType == "" then
        Print("Usage: /famp settype <world|city|instance|raid|battleground|fishing|here>. Test types expire after 60 seconds or on a real location/equipment change.")
        return
    end

    if requestedType == "here" then
        local previousOverride = activeTestLocationOverride
        activeTestLocationOverride = nil
        activeTestLocationOverrideToken = nil
        CheckLocation()
        if previousOverride then
            local actualKey = DetectLocation()
            Print("Temporary location test cleared. Following actual detection: "
                .. tostring(LOCATION_LABELS[actualKey] or actualKey) .. ".")
        else
            Print("Location detection is already following your actual location.")
        end
        return
    end

    if not LOCATION_LABELS[requestedType] then
        Print("Unknown location type. Use world, city, instance, raid, battleground, fishing, or here.")
        return
    end

    -- Test overrides are session-only. They are cleared by a real zone transition
    -- and never written to SavedVariables, so they cannot strand a character in a test profile.
    activeTestLocationOverride = requestedType
    local overrideToken = {}
    activeTestLocationOverrideToken = overrideToken
    local previousLocation = currentLocation
    CheckLocation()

    -- A test override lasts only long enough to inspect a profile. This is a
    -- failsafe in case the client misses a zone/equipment event; it never changes
    -- the underlying DetectLocation result and cannot survive /reload.
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(60, function()
            if activeTestLocationOverrideToken == overrideToken then
                activeTestLocationOverride = nil
                activeTestLocationOverrideToken = nil
                CheckLocation()
                Print("Temporary location test expired. Actual location detection is active again.")
            end
        end)
    end

    local label = LOCATION_LABELS[requestedType]
    if previousLocation == currentLocation then
        Print("Test location type is already active: " .. label .. ". Use /famp settype here to return to normal detection.")
    else
        Print("Test location type set to " .. label .. ". Use /famp settype here to return to normal detection.")
    end
end

local function CreateSlashCommands()
    if type(_G.SlashCmdList) ~= "table" then
        _G.SlashCmdList = {}
    end

    _G.SLASH_FOREVERADDONMANAGERPLUS1 = "/famp"
    _G.SLASH_FOREVERADDONMANAGERPLUS2 = "/foreveraddonsplus"
    _G.SlashCmdList.FOREVERADDONMANAGERPLUS = function(message)
        local ok, err = pcall(function()
            local command = Trim(message):lower()
            if command == "scan" or command == "refresh" then
                RefreshInstalledList()
            elseif command == "minimap" then
                ToggleMinimapButton()
            elseif command == "cpu" then
                if db and db.minimap then
                    db.minimap.showCPUUsage = not (db.minimap.showCPUUsage == true)
                    if db.minimap.showCPUUsage then
                        Print("Minimap tooltip CPU usage is enabled.")
                        local profiling = type(GetCVar) == "function" and GetCVar("scriptProfile") or nil
                        if profiling ~= "1" then
                            Print("CPU profiling is currently disabled. Enter /console scriptProfile 1, then /reload to enable CPU measurements.")
                        end
                    else
                        Print("Minimap tooltip CPU usage is disabled.")
                    end
                end
            elseif command == "settype" or command:match("^settype%s+") then
                SetTestLocationType(command:match("^settype%s*(.*)$") or "")
            elseif command == "reset all" then
                if IsInCombatLockdownSafe() then
                    Print("Reset All is unavailable during combat. Leave combat and try /famp reset all again.")
                else
                    StaticPopupDialogs["FAMP_RESET_ALL"] = {
                        text = "You are about to delete all saved ForeverAddonManagerPlus settings and start from a fresh addon install.\n\nThis clears every saved addon profile for every location type and class/role, along with all customization. You will need to configure everything again. Continue?",
                        button1 = "Reset All",
                        button2 = CANCEL,
                        OnAccept = function()
                            _G.ForeverAddonManagerPlusDB = nil
                            db = nil
                            if type(ReloadUI) == "function" then
                                ReloadUI()
                            else
                                Print("Saved settings were cleared. Please reload the UI to finish the reset.")
                            end
                        end,
                        timeout = 0,
                        whileDead = true,
                        hideOnEscape = true,
                        preferredIndex = 3,
                    }
                    StaticPopup_Show("FAMP_RESET_ALL")
                end
            elseif command == "reset" then
                Print("Usage: /famp reset all")
            elseif command == "location" then
                local key, zone, _, overrideActive, detectedKey = GetEffectiveLocation()
                if overrideActive then
                    Print("Temporary test override: " .. tostring(LOCATION_LABELS[key] or key)
                        .. ". Actual game detection: " .. tostring(LOCATION_LABELS[detectedKey] or detectedKey)
                        .. " in " .. tostring(zone) .. ".")
                    Print("Use /famp settype here to clear it. It also clears on a location/equipment change, /reload, or after 60 seconds.")
                else
                    Print("Detected " .. tostring(LOCATION_LABELS[key] or key) .. " in " .. tostring(zone) .. ".")
                end
            elseif command == "reload" then
                ReloadWithCurrentLocation()
            elseif command == "status" then
                Print("Settings: " .. (db and "ready" or "not initialized") .. "; window: " .. (panelCreationError and "error" or (panel and "created" or "not created")) .. "; minimap: " .. (minimapButton and (db and db.minimap.hidden and "hidden" or "created") or (Minimap and "waiting for creation" or "waiting for minimap")) .. ".")
                PrintMinimapLibraryStatus()
                local detectedKey, detectedZone, detectedInstance = GetEffectiveLocation()
                local currentMapID = GetPlayerMapID()
                local travelBlocked, travelReason = IsPlayerOnFastTravelTransport()
                Print("Location tracking: active=" .. tostring(currentLocation or "unset")
                    .. "; classifier=" .. tostring(detectedKey or "none")
                    .. "; zone=" .. tostring(detectedZone or "unknown")
                    .. "; instance=" .. tostring(detectedInstance or "none")
                    .. "; mapID=" .. tostring(currentMapID or "unknown") .. ".")
                Print("Travel gate: " .. tostring(travelBlocked)
                    .. (travelReason and (" (" .. tostring(travelReason) .. ")") or "")
                    .. "; previous travel=" .. tostring(fastTravelWasActive)
                    .. "; arrival check pending=" .. tostring(fastTravelArrivalCheckScheduled) .. ".")
                if panelCreationError then
                    Print("Window error: " .. panelCreationError)
                end
                if minimapRetryErrorShown then
                    Print("Minimap creation reported an error. Try /famp minimap to retry.")
                end
            elseif command == "help" then
                Print("/famp — open/close manager; scan or refresh — refresh addons; minimap — toggle minimap button; cpu — toggle tooltip CPU readout; location — report location; reload — apply and reload; status — startup status; reset all — clear all saved manager data.")
                Print("Test locations with /famp settype world|city|instance|raid|battleground|fishing. Use /famp settype here to return to normal detection. Test overrides clear on a location/equipment change, /reload, or after 60 seconds.")
                Print("Use /famp reset all to erase every saved ForeverAddonManagerPlus profile and preference.")
            else
                if not TryCreatePanel() then
                    return
                end
                if panel:IsShown() then
                    RequestNavigation(ClosePanelNow)
                else
                    CheckLocation()
                    if currentLocation and LOCATION_LABELS[currentLocation] then
                        activeLocation = currentLocation
                        activePage = currentLocation
                    end
                    panel:Show()
                end
            end
        end)
        if not ok then
            Print("Command failed: " .. tostring(err))
        end
    end
end

local driver = CreateFrame("Frame")
driver:RegisterEvent("ADDON_LOADED")
driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:RegisterEvent("ZONE_CHANGED")
driver:RegisterEvent("ZONE_CHANGED_INDOORS")
driver:RegisterEvent("ZONE_CHANGED_NEW_AREA")
driver:RegisterEvent("UPDATE_INSTANCE_INFO")
driver:RegisterEvent("PLAYER_UPDATE_RESTING")
driver:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
driver:RegisterEvent("PLAYER_REGEN_DISABLED")
driver:RegisterEvent("PLAYER_REGEN_ENABLED")
driver:RegisterEvent("DISPLAY_SIZE_CHANGED")
driver:RegisterEvent("UI_SCALE_CHANGED")

local initialized = false
driver:SetScript("OnUpdate", function(_, elapsed)
    elapsed = elapsed or 0

    -- UnitOnTaxi has no dedicated event in this client API, so poll it at a
    -- modest interval. Vehicle states are checked in the same pass.
    if initialized then
        fastTravelPollElapsed = fastTravelPollElapsed + elapsed
        if fastTravelPollElapsed >= FAST_TRAVEL_POLL_INTERVAL then
            fastTravelPollElapsed = 0
            if IsPlayerOnFastTravelTransport() then
                fastTravelWasActive = true
                if reloadPromptDialog and reloadPromptDialog:IsShown() then
                    reloadPromptDialog:Hide()
                end
            elseif fastTravelWasActive then
                -- CheckLocation detects the end of the ride and schedules the
                -- destination check after zone information has settled.
                CheckLocation()
            end
        end
    end

    if not initialized or minimapButton or minimapRetryErrorShown then
        return
    end
    minimapRetryElapsed = minimapRetryElapsed + elapsed
    if minimapRetryElapsed < 1 then
        return
    end
    minimapRetryElapsed = 0
    TryCreateMinimapButton()
end)

driver:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_FOLDER then
            RunStartupStep("registering slash commands", CreateSlashCommands)
            RunStartupStep("initializing saved settings", EnsureDatabase)
        end
        return
    end

    if event == "PLAYER_LOGIN" then
        if initialized then
            return
        end

        RunStartupStep("registering slash commands", CreateSlashCommands)
        local databaseReady = RunStartupStep("initializing saved settings", EnsureDatabase)
        if not databaseReady then
            Print("The manager could not initialize its saved settings. Slash commands are available for diagnosis.")
            return
        end

        initialized = true
        RunStartupStep("scanning installed addons", ScanInstalledAddons)
        local panelReady = TryCreatePanel()
        if not panelReady then
            Print("The manager loaded, but its settings window needs attention. Type /famp status for details.")
        end
        TryCreateMinimapButton()
        RunStartupStep("detecting the current location", CheckLocation)
        Print("Loaded. Type /famp to manage addon profiles by location and class/role.")
        Print("Your registry and profiles retain missing addons; the installed-addon scan never deletes saved entries.")
        return
    end

    if not initialized then
        return
    end

    if event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        UpdatePanelScale()
        RefreshMinimapButtonPosition()
        return
    end

    if event == "PLAYER_REGEN_DISABLED" then
        if reloadPromptDialog and reloadPromptDialog:IsShown() then
            reloadPromptDialog:Hide()
        end
        return
    end

    if event == "PLAYER_REGEN_ENABLED" then
        if pendingApplication then
            CheckLocation()
        end
        -- Recompute the real state after combat before deciding whether to restore the reminder.
        if not pendingApplication and type(GetSynchronizationStatus) == "function" then
            RefreshSynchronizationDisplays()
        end
        if pendingReload and not pendingApplication then
            ShowReloadPrompt()
        end
        return
    end

    if event == "PLAYER_ENTERING_WORLD"
        or event == "ZONE_CHANGED"
        or event == "ZONE_CHANGED_INDOORS"
        or event == "ZONE_CHANGED_NEW_AREA"
        or event == "UPDATE_INSTANCE_INFO"
        or event == "PLAYER_UPDATE_RESTING"
        or event == "PLAYER_EQUIPMENT_CHANGED" then
        local realContextTransition = event == "PLAYER_ENTERING_WORLD"
            or event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS"
            or event == "ZONE_CHANGED_NEW_AREA" or event == "UPDATE_INSTANCE_INFO"
            or event == "PLAYER_EQUIPMENT_CHANGED"
        if realContextTransition and activeTestLocationOverride then
            activeTestLocationOverride = nil
            activeTestLocationOverrideToken = nil
            Print("Temporary /famp settype override cleared after a real location or equipment change.")
        end
        TryCreateMinimapButton()
        if C_Timer and type(C_Timer.After) == "function" then
            C_Timer.After(0.25, CheckLocation)
        else
            CheckLocation()
        end
    end
end)
end)()
