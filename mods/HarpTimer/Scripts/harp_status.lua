-- Shared warning policy for the monitor and HUD.
local Status = {}

-- Normal input comes from the validated INI schema. Keep a safe
-- fallback if the configuration loader is unavailable.
function Status.thresholds(settings)
    if type(settings) == "table" then
        local w, c = settings.WarningSeconds, settings.CriticalSeconds
        if type(w) == "number" and type(c) == "number"
            and c >= 1 and w <= 600 and c < w
            and w % 1 == 0 and c % 1 == 0 then
            return {warningSeconds = w, criticalSeconds = c}
        end
    end
    return {warningSeconds = 120, criticalSeconds = 60}
end

-- Only called for an active harp. Boundary checks are inclusive.
function Status.classify(remaining, thresholds)
    if remaining <= thresholds.criticalSeconds then
        return "CRITICAL"
    elseif remaining <= thresholds.warningSeconds then
        return "WARNING"
    end
    return "ACTIVE"
end

return Status
