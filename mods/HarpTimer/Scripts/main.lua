
local MOD_NAME = "SN2 Harp Timer"
local VERSION = "0.1.0-dev-phase5b"

-- Configuration
local CONFIG = {
    pollIntervalMs = 1000,
    warningSeconds = 120,
    criticalSeconds = 60,
    verboseLogging = false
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
    lastError = nil
}

local function log(message)
    print("[" .. MOD_NAME .. "] "
        .. tostring(message) .. "\n")
end

-- Phase 5A: load configuration before any timers or keybinds are registered.
-- Phase 5B also passes validated HUD settings to the HUD module.
-- Warning thresholds and hotkeys remain unchanged until Phase 5C.
local loadedConfig, configInfo, configModule

local configOK, configError = pcall(function()
    configModule = require("harp_config")
    loadedConfig, configInfo = configModule.load()
    CONFIG.verboseLogging = loadedConfig.Logging.Verbose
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
    log("Configuration loader unavailable; using built-in defaults: "
        .. tostring(configError))
end

local function formatTime(seconds)
    seconds = math.max(0, math.ceil(seconds))

    return string.format(
        "%02d:%02d",
        math.floor(seconds / 60),
        seconds % 60
    )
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
    elseif state.remaining <= CONFIG.criticalSeconds then
        return "CRITICAL"
    elseif state.remaining <= CONFIG.warningSeconds then
        return "WARNING"
    else
        return "ACTIVE"
    end
end

local function updateCountdown(snapshot)

    -- Main menu or world not yet available.
    if not snapshot then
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

        resetCountdown()

        state.worldAvailable = true
        state.worldName = snapshot.worldName

        log("Game world detected")
        log("GameState: " .. snapshot.worldName)
    end

    -- Harp is inactive.
    if not snapshot.active then
        if state.active then
            log("EXPIRED: Leviathan Harp is no longer active")
        end

        resetCountdown()
        return
    end

    -- Detect activation or a changed expiration timestamp.
    local newActivation =
        not state.active
        or state.endTime ~= snapshot.endTime

    if newActivation then
        state.warningIssued = false
        state.criticalIssued = false
        state.lastDisplayedSecond = nil

        log("ACTIVE: Harp activation detected")
        log("Total duration: "
            .. formatTime(snapshot.total))
        log("Remaining duration: "
            .. formatTime(snapshot.remaining))
    end

    -- Publish current native values.
    state.active = true
    state.endTime = snapshot.endTime
    state.remaining = math.max(0, snapshot.remaining)
    state.total = math.max(0, snapshot.total)
    state.normalized =
        math.max(0, math.min(1, snapshot.normalized))

    -- Issue each warning only once per activation.
    if state.remaining <= CONFIG.criticalSeconds then
        if not state.criticalIssued then
            state.criticalIssued = true
            state.warningIssued = true

            log("CRITICAL: Harp expires in "
                .. formatTime(state.remaining))
        end

    elseif state.remaining <= CONFIG.warningSeconds then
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

local function poll()
    local ok, err = pcall(function()
        local snapshot = readHarpState()
        updateCountdown(snapshot)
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
    poll()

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
    if loadedConfig then
        log("Configuration source: " .. configInfo.source)
        log("Configuration path: " .. tostring(configInfo.path))
        log("Loaded settings (Phase 5B: HUD and Logging.Verbose applied):")
        for _, line in ipairs(configModule.describe(loadedConfig)) do
            log("  " .. line)
        end
    end
    log("========================================")
end

-- Ctrl+F10: Manual diagnostic snapshot.
RegisterKeyBind(Key.F10, {ModifierKey.CONTROL}, function()
    ExecuteInGameThread(function()
        printDiagnostics()
    end)
end)

-- Ctrl+F11: Toggle verbose countdown logging.
RegisterKeyBind(Key.F11, {ModifierKey.CONTROL}, function()
    ExecuteInGameThread(function()
        CONFIG.verboseLogging =
            not CONFIG.verboseLogging

        state.lastDisplayedSecond = nil

        log("Verbose logging: "
            .. tostring(CONFIG.verboseLogging))
    end)
end)

log("Version " .. VERSION .. " loaded")
log("Phase 5B - Configurable HUD")
log("Press Ctrl+F10 for diagnostics")
log("Press Ctrl+F11 to toggle verbose logging")

-- Prefer the UE4SS v4 game-thread timer API.
-- Retain compatibility with builds exposing only LoopAsync.
if type(LoopInGameThreadWithDelay) == "function" then

    LoopInGameThreadWithDelay(
        CONFIG.pollIntervalMs,
        function()
            poll()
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
                poll()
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
    end, loadedConfig and loadedConfig.HUD or nil)
end)

if not hudOK then
    log("HUD initialization failed: "
        .. tostring(hudError))
end