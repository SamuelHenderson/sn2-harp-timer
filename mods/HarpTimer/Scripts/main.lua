
local MOD_NAME = "SN2 Harp Timer"
local VERSION = "0.1.0-dev-phase5d"

local Status = require("harp_status")

-- Configuration
local CONFIG = {
    pollIntervalMs = 1000,
    verboseLogging = false,
    logVisibilityChanges = false,
    logReplenishment = true,
    replenishmentToleranceSeconds = 0.25,
    replenishmentQuietPolls = 3
}

-- Current monitoring state.
-- Store primitive values rather than persistent Unreal objects.
local state = {
    worldAvailable = false,
    worldName = nil,
    active = false,
    endTime = 0,
    remaining = 0,
    total = 0,
    normalized = 0,
    lastDisplayedSecond = nil,
    warningIssued = false,
    criticalIssued = false,
    replenishFrom = nil,
    replenishPeak = nil,
    replenishQuiet = 0,
    lastError = nil
}

local function log(message)
    print("[" .. MOD_NAME .. "] "
        .. tostring(message) .. "\n")
end

-- Load configuration before registering timers or hotkeys.
local loadedConfig, configInfo, configModule

local configOK, configError = pcall(function()
    configModule = require("harp_config")
    loadedConfig, configInfo = configModule.load()
    CONFIG.verboseLogging = loadedConfig.Logging.Verbose
    CONFIG.logVisibilityChanges = loadedConfig.Logging.LogVisibilityChanges
    CONFIG.logReplenishment = loadedConfig.Logging.LogReplenishment
end)

if configOK then
    log("Configuration source: " .. configInfo.source)
    log("Configuration path: " .. tostring(configInfo.path))
    for _, warning in ipairs(configInfo.warnings) do
        log("Configuration warning: " .. warning)
    end
else
    loadedConfig, configInfo = nil, nil
    CONFIG.verboseLogging = false
    CONFIG.logVisibilityChanges = false
    CONFIG.logReplenishment = true
    log("Configuration loader unavailable; using built-in defaults: "
        .. tostring(configError))
end

local thresholds = Status.thresholds(loadedConfig and loadedConfig.Warnings)
local defaultHotkeys = {
    Diagnostics = "Ctrl+F10",
    ToggleVerboseLogging = "Ctrl+F11"
}
local hotkeys = loadedConfig and loadedConfig.Hotkeys or defaultHotkeys
local registeredHotkeys = {}

-- UE4SS exposes Key.F10 etc.; use the validated function key name
-- as the table index. Check both keys before registering either.
local function resolveKey(label)
    local ok, value = pcall(function()
        local name = label:match("^Ctrl%+(F%d+)$")
        return name and Key[name] or nil
    end)
    if ok then return value end
end

local diagnosticKey = resolveKey(hotkeys.Diagnostics)
local verboseKey = resolveKey(hotkeys.ToggleVerboseLogging)
if diagnosticKey == nil or verboseKey == nil or diagnosticKey == verboseKey then
    log("Configured hotkeys unavailable in UE4SS; trying defaults")
    hotkeys = defaultHotkeys
    diagnosticKey = resolveKey(hotkeys.Diagnostics)
    verboseKey = resolveKey(hotkeys.ToggleVerboseLogging)
end

local function formatTime(seconds)
    seconds = math.max(0, math.ceil(seconds))

    return string.format(
        "%02d:%02d",
        math.floor(seconds / 60),
        seconds % 60
    )
end

local function clearReplenishment()
    state.replenishFrom = nil
    state.replenishPeak = nil
    state.replenishQuiet = 0
end

-- Report the observed peak, not the remaining time after the quiet period.
local function flushReplenishment()
    if CONFIG.logReplenishment and state.replenishFrom ~= nil then
        local from = formatTime(state.replenishFrom)
        local peak = formatTime(state.replenishPeak)
        if state.replenishPeak > state.replenishFrom and peak ~= from then
            log("REPLENISHED: " .. from .. " -> " .. peak)
        else
            -- The native expiration can advance while the timer is capped
            -- or while time passes between samples. Avoid claiming a gain.
            log("REPLENISHED: timer extended (observed peak " .. peak .. ")")
        end
    end
    clearReplenishment()
end

local function observeReplenishment(snapshot, scheduled)
    if not CONFIG.logReplenishment then
        return
    end

    local remaining = math.max(0, snapshot.remaining)
    local tolerance = CONFIG.replenishmentToleranceSeconds

    -- A later native end timestamp indicates a timer extension, even if
    -- normal elapsed time offsets the gain. Tuning also permits detecting
    -- a visible time increase before the timestamp catches up.
    local extended = snapshot.endTime > state.endTime + tolerance
        or (snapshot.tuning == true and remaining > state.remaining + tolerance)

    if extended then
        if state.replenishFrom == nil then
            state.replenishFrom = state.remaining
            state.replenishPeak = remaining
        end
        state.replenishQuiet = 0
    end

    if state.replenishFrom ~= nil then
        state.replenishPeak = math.max(state.replenishPeak, remaining)
        if snapshot.tuning == true then
            state.replenishQuiet = 0
        elseif not extended and scheduled then
            state.replenishQuiet = state.replenishQuiet + 1
            if state.replenishQuiet >= CONFIG.replenishmentQuietPolls then
                flushReplenishment()
            end
        end
    end
end

local function resetCountdown()
    state.active = false
    state.endTime = 0
    state.remaining = 0
    state.total = 0
    state.normalized = 0
    state.lastDisplayedSecond = nil
    state.warningIssued = false
    state.criticalIssued = false
    clearReplenishment()
end

local function findHarpComponent()
    local gameStates = FindAllOf("SN2GameState") or {}

    for _, gameState in ipairs(gameStates) do
        if gameState:IsValid() then
            local name = gameState:GetFullName()

            -- Ignore class default objects.
            if not string.find(name, "Default__", 1, true) then
                local component =
                    gameState.HarpGameStateComponent

                if component and component:IsValid() then
                    return component, name
                end
            end
        end
    end

    return nil, nil
end

local function readHarpState()
    local component, worldName = findHarpComponent()

    if not component then
        return nil
    end

    local snapshot = {
        worldName = worldName,
        active = component:IsHarpActive(),
        tuning = component:IsHarpTuning(),
        remaining = component:GetHarpRemainingPlayTime(),
        total = component:GetHarpTotalPlayTime(),
        normalized =
            component:GetHarpRemainingPlayTimeNormalized(),
        endTime = component.HarpEndServerWorldTime
    }

    -- Validate native return values.
    if type(snapshot.active) ~= "boolean"
        or type(snapshot.remaining) ~= "number"
        or type(snapshot.total) ~= "number"
        or type(snapshot.normalized) ~= "number"
        or type(snapshot.endTime) ~= "number" then

        error("Unexpected native harp state")
    end

    return snapshot
end

local function getStatus()
    if not state.worldAvailable then
        return "NO WORLD"
    elseif not state.active then
        return "INACTIVE"
    end
    return Status.classify(state.remaining, thresholds)
end

local function updateCountdown(snapshot, scheduled)

    -- Main menu or world not yet available.
    if not snapshot then
        flushReplenishment()
        if state.worldAvailable then
            log("World unavailable - resetting monitor")
        end

        state.worldAvailable = false
        state.worldName = nil
        resetCountdown()
        return
    end

    -- Detect world changes.
    if not state.worldAvailable
        or state.worldName ~= snapshot.worldName then

        flushReplenishment()
        resetCountdown()

        state.worldAvailable = true
        state.worldName = snapshot.worldName

        log("Game world detected")
        log("GameState: " .. snapshot.worldName)
    end

    -- Harp is inactive.
    if not snapshot.active then
        flushReplenishment()
        if state.active then
            log("EXPIRED: Leviathan Harp is no longer active")
        end

        resetCountdown()
        return
    end

    -- Activation is a transition from inactive to active in this world.
    -- Timestamp changes during an active harp are not new activations.
    if not state.active then
        state.warningIssued = false
        state.criticalIssued = false
        state.lastDisplayedSecond = nil

        log("ACTIVE: Harp activation detected")
        log("Total duration: "
            .. formatTime(snapshot.total))
        log("Remaining duration: "
            .. formatTime(snapshot.remaining))
    else
        observeReplenishment(snapshot, scheduled)
    end

    -- Publish current native values.
    state.active = true
    state.endTime = snapshot.endTime
    state.remaining = math.max(0, snapshot.remaining)
    state.total = math.max(0, snapshot.total)
    state.normalized =
        math.max(0, math.min(1, snapshot.normalized))

    -- Rearm each threshold independently, only after native remaining
    -- time rises above it. This is independent of replenishment logging.
    if state.remaining > thresholds.warningSeconds then
        state.warningIssued = false
    end
    if state.remaining > thresholds.criticalSeconds then
        state.criticalIssued = false
    end

    local severity = Status.classify(state.remaining, thresholds)
    if severity == "CRITICAL" then
        if not state.criticalIssued then
            state.criticalIssued = true
            state.warningIssued = true

            log("CRITICAL: Harp expires in "
                .. formatTime(state.remaining))
        end

    elseif severity == "WARNING" then
        if not state.warningIssued then
            state.warningIssued = true

            log("WARNING: Harp expires in "
                .. formatTime(state.remaining))
        end
    end

    -- Log only when the displayed second changes.
    local displaySecond = math.ceil(state.remaining)

    if CONFIG.verboseLogging
        and displaySecond ~= state.lastDisplayedSecond then

        log(string.format(
            "COUNTDOWN: %s | %s | %.1f%%",
            formatTime(state.remaining),
            getStatus(),
            state.normalized * 100
        ))

        state.lastDisplayedSecond = displaySecond
    end
end

local function poll(scheduled)
    local ok, err = pcall(function()
        local snapshot = readHarpState()
        updateCountdown(snapshot, scheduled)
    end)

    if not ok then
        local message = tostring(err)

        if state.lastError ~= message then
            log("Monitoring error: " .. message)
        end

        state.lastError = message
        state.worldAvailable = false
        state.worldName = nil
        resetCountdown()
    else
        if state.lastError then
            log("Monitoring recovered")
        end

        state.lastError = nil
    end
end

local function printDiagnostics()
    poll(false)

    log("========================================")
    log("Automatic monitoring diagnostics")
    log("Version: " .. VERSION)
    log("World available: "
        .. tostring(state.worldAvailable))
    log("World: " .. tostring(state.worldName))
    log("Harp active: " .. tostring(state.active))
    log("Status: " .. getStatus())
    log("Remaining: " .. formatTime(state.remaining))
    log("Total: " .. formatTime(state.total))
    log("Native remaining seconds: "
        .. tostring(state.remaining))
    log("Normalized: " .. tostring(state.normalized))
    log("Expiration timestamp: "
        .. tostring(state.endTime))
    log("Warning issued: "
        .. tostring(state.warningIssued))
    log("Critical issued: "
        .. tostring(state.criticalIssued))
    log("Verbose logging: "
        .. tostring(CONFIG.verboseLogging))
    log("Visibility logging: " .. tostring(CONFIG.logVisibilityChanges))
    log("Replenishment logging: " .. tostring(CONFIG.logReplenishment))
    log("Replenishment pending: " .. tostring(state.replenishFrom ~= nil))
    log("Effective warning seconds: " .. thresholds.warningSeconds)
    log("Effective critical seconds: " .. thresholds.criticalSeconds)
    log("Diagnostics hotkey: " .. (registeredHotkeys.Diagnostics or "unavailable"))
    log("Verbose toggle hotkey: " .. (registeredHotkeys.ToggleVerboseLogging or "unavailable"))
    if loadedConfig then
        log("Configuration source: " .. configInfo.source)
        log("Configuration path: " .. tostring(configInfo.path))
        log("Loaded settings (Phase 5D: all configuration settings applied):")
        for _, line in ipairs(configModule.describe(loadedConfig)) do
            log("  " .. line)
        end
    end
    log("========================================")
end

-- A failed keybind must not prevent native monitoring or the HUD.
-- Do not retry a registration that threw: it may have partly succeeded.
local function registerHotkey(action, key, description, callback)
    local label = hotkeys[action]
    if key == nil or (diagnosticKey ~= nil and diagnosticKey == verboseKey) then
        log("Hotkey unavailable: " .. label .. " for " .. description)
        return
    end

    local ok, result = pcall(function()
        return RegisterKeyBind(key, {ModifierKey.CONTROL}, function()
            ExecuteInGameThread(callback)
        end)
    end)
    if not ok or result == false then
        log("Hotkey registration failed: " .. label .. " for "
            .. description .. ": " .. tostring(result))
        return
    end

    registeredHotkeys[action] = label
    log("Press " .. label .. " for " .. description)
end

log("Version " .. VERSION .. " loaded")
log("Phase 5D - Replenishment and logging")
log("Warning thresholds: " .. thresholds.warningSeconds
    .. "s warning, " .. thresholds.criticalSeconds .. "s critical")

registerHotkey("Diagnostics", diagnosticKey, "diagnostics", printDiagnostics)
registerHotkey("ToggleVerboseLogging", verboseKey, "verbose logging toggle", function()
    CONFIG.verboseLogging = not CONFIG.verboseLogging
    state.lastDisplayedSecond = nil
    log("Verbose logging: " .. tostring(CONFIG.verboseLogging))
end)

-- Prefer the UE4SS v4 game-thread timer API.
-- Retain compatibility with builds exposing only LoopAsync.
if type(LoopInGameThreadWithDelay) == "function" then

    LoopInGameThreadWithDelay(
        CONFIG.pollIntervalMs,
        function()
            poll(true)
            return false
        end
    )

    log("Monitoring started using game-thread timer")

else

    local pending = false

    LoopAsync(CONFIG.pollIntervalMs, function()
        if not pending then
            pending = true

            ExecuteInGameThread(function()
                poll(true)
                pending = false
            end)
        end

        return false
    end)

    log("Monitoring started using LoopAsync fallback")
end

-- Validated Phase 4 HUD integration.
local hudOK, hudError = pcall(function()
    local HUD = require("hud")

    HUD.initialize(function()
        return state
    end, loadedConfig and loadedConfig.HUD or nil, thresholds,
        CONFIG.logVisibilityChanges)
end)

if not hudOK then
    log("HUD initialization failed: "
        .. tostring(hudError))
end