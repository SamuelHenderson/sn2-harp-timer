
local MOD_NAME = "SN2 Harp Timer"
local VERSION = "0.1.0-dev"

local function log(message)
    print("[" .. MOD_NAME .. "] " .. tostring(message) .. "\n")
end

local function inspect(label, callback)
    local ok, value = pcall(callback)

    if ok then
        log("    " .. label .. " = " .. tostring(value))
    else
        log("    " .. label .. " FAILED: " .. tostring(value))
    end

    return ok, value
end

local function inspectHarp(component)
    log("Harp component: " .. component:GetFullName())

    inspect("HarpTotalPlayTime", function()
        return component.HarpTotalPlayTime
    end)

    inspect("HarpEndServerWorldTime", function()
        return component.HarpEndServerWorldTime
    end)

    inspect("bIsTuning", function()
        return component.bIsTuning
    end)

    inspect("IsHarpActive()", function()
        return component:IsHarpActive()
    end)

    inspect("IsHarpTuning()", function()
        return component:IsHarpTuning()
    end)

    inspect("GetHarpTotalPlayTime()", function()
        return component:GetHarpTotalPlayTime()
    end)

    local ok, remaining = inspect(
        "GetHarpRemainingPlayTime()", function()
            return component:GetHarpRemainingPlayTime()
        end
    )

    inspect("GetHarpRemainingPlayTimeNormalized()", function()
        return component:GetHarpRemainingPlayTimeNormalized()
    end)

    if ok and type(remaining) == "number" then
        local seconds = math.max(0, math.ceil(remaining))
        local minutes = math.floor(seconds / 60)

        log(string.format(
            "    COUNTDOWN = %02d:%02d",
            minutes,
            seconds % 60
        ))
    end
end

local function runDiagnostics()
    log("========================================")
    log("Phase 2B - Native countdown diagnostics")
    log("========================================")

    local gameStates = FindAllOf("SN2GameState") or {}
    local found = false

    log("GameState instances: " .. #gameStates)

    for _, gameState in ipairs(gameStates) do
        if gameState:IsValid() then
            log("GameState: " .. gameState:GetFullName())

            local ok, component = pcall(function()
                return gameState.HarpGameStateComponent
            end)

            if ok and component and component:IsValid() then
                inspectHarp(component)
                found = true
            end
        end
    end

    if not found then
        log("Trying direct component discovery...")

        local components =
            FindAllOf("SN2HarpGameStateComponent") or {}

        log("Component instances: " .. #components)

        for _, component in ipairs(components) do
            if component:IsValid() then
                inspectHarp(component)
                found = true
            end
        end
    end

    if not found then
        log("No live harp component found")
    end

    log("Diagnostics complete")
    log("========================================")
end

RegisterKeyBind(Key.F8, {ModifierKey.CONTROL}, function()
    ExecuteInGameThread(function()
        local ok, err = pcall(runDiagnostics)

        if not ok then
            log("Diagnostic error: " .. tostring(err))
        end
    end)
end)

log("Version " .. VERSION .. " loaded")
log("Phase 2B - Native countdown diagnostics")
log("Press Ctrl+F8 to read the harp countdown")
