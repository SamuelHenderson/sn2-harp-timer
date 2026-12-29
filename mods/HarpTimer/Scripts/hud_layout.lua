-- Phase 5B: pure Lua layout math. No Unreal Engine dependencies.
local Layout = {}

-- Used only when the configuration module itself cannot be loaded.
-- Normal callers pass the validated HUD section from harp_config.lua.
local DEFAULTS = {
    Enabled = true,
    PositionX = 40,
    PositionY = 300,
    Width = 240,
    Height = 112,
    Opacity = 0.80,
    ShowTitle = true,
    ShowProgressBar = true,
    ShowStatus = true
}

function Layout.build(settings)
    settings = settings or DEFAULTS
    local result = {
        enabled = settings.Enabled,
        opacity = settings.Opacity
    }

    if not result.enabled then
        return result
    end

    -- Scale validated Phase 4 coordinates. Width and Height describe
    -- the full layout; hidden rows reduce the effective panel height.
    local sx = settings.Width / 240
    local sy = settings.Height / 112
    local fontScale = math.min(sx, sy)
    local removed = 0

    local function rect(y, height, fontSize)
        return {
            x = settings.PositionX + 12 * sx,
            y = settings.PositionY + (y - removed) * sy,
            width = 216 * sx,
            height = height * sy,
            fontSize = fontSize and math.max(1, math.floor(fontSize * fontScale + 0.5)) or nil
        }
    end

    if settings.ShowTitle then
        result.title = rect(6, 22, 12)
    else
        removed = removed + 20
    end

    result.countdown = rect(26, 40, 28)

    if settings.ShowProgressBar then
        result.progress = rect(68, 8)
    else
        removed = removed + 14
    end

    if settings.ShowStatus then
        result.status = rect(82, 22, 11)
    else
        removed = removed + 28
    end

    result.background = {
        x = settings.PositionX,
        y = settings.PositionY,
        width = settings.Width,
        height = (112 - removed) * sy
    }
    return result
end

return Layout
