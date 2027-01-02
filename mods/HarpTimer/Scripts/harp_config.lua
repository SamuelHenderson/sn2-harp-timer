-- Phase 5A: data-only INI configuration, with no external dependencies.
local M = {}

local function bool(value)
    local v = value:lower()
    if v == "true" then return true end
    if v == "false" then return false end
end

local function numberIn(minimum, maximum, integer)
    return function(value)
        local n = tonumber(value)
        if n and n == n and n >= minimum and n <= maximum
            and (not integer or n % 1 == 0) then
            return n
        end
    end
end

local function hudStyle(value)
    local v = value:lower()
    if v == "rectangular" then return "Rectangular" end
    if v == "circular" then return "Circular" end
end

local function hotkey(value)
    local key = value:upper():match("^CTRL%+F(%d+)$")
    local n = tonumber(key)
    if n and n >= 1 and n <= 12 and n ~= 8 then
        return "Ctrl+F" .. n
    end
end

-- Circular is the default HUD style; existing monitor settings are unchanged.
local schema = {
    HUD = {
        Enabled = {true, bool},
        Style = {"Circular", hudStyle},
        Diameter = {160, numberIn(120, 800, true)},
        PositionX = {40, numberIn(0, 8192, true)},
        PositionY = {300, numberIn(0, 8192, true)},
        Width = {240, numberIn(200, 1200, true)},
        Height = {112, numberIn(112, 800, true)},
        Opacity = {0.80, numberIn(0, 1, false)},
        ShowTitle = {true, bool},
        ShowProgressBar = {true, bool},
        ShowStatus = {true, bool}
    },
    Warnings = {
        WarningSeconds = {120, numberIn(1, 600, true)},
        CriticalSeconds = {60, numberIn(1, 600, true)}
    },
    Hotkeys = {
        Diagnostics = {"Ctrl+F10", hotkey},
        ToggleVerboseLogging = {"Ctrl+F11", hotkey}
    },
    Logging = {
        Verbose = {false, bool},
        LogVisibilityChanges = {false, bool},
        LogReplenishment = {true, bool}
    }
}

local lookup = {}
for section, fields in pairs(schema) do
    local entry = {name = section, keys = {}}
    lookup[section:lower()] = entry
    for key in pairs(fields) do entry.keys[key:lower()] = key end
end

local function defaults()
    local result = {}
    for section, fields in pairs(schema) do
        result[section] = {}
        for key, spec in pairs(fields) do
            result[section][key] = spec[1]
        end
    end
    return result
end

local function trim(value)
    return value:match("^%s*(.-)%s*$")
end

function M.parse(content)
    local config, warnings = defaults(), {}
    local section
    local lineNumber = 0
    local function warn(message)
        if #warnings < 20 then
            warnings[#warnings + 1] = message
        elseif #warnings == 20 then
            warnings[#warnings + 1] = "Further configuration warnings suppressed"
        end
    end

    -- Accept UTF-8 BOM and Windows CRLF (trim also removes CR).
    content = content:gsub("^\239\187\191", "")
    for raw in (content .. "\n"):gmatch("([^\n]*)\n") do
        lineNumber = lineNumber + 1
        local line = trim(raw)
        if line ~= "" and not line:match("^[;#]") then
            local heading = line:match("^%[([^%[%]]+)%]$")
            if heading then
                section = lookup[trim(heading):lower()]
            elseif line:sub(1, 1) == "[" then
                section = nil
                warn("Malformed section at line " .. lineNumber)
            else
                local key, value = line:match("^([^=]+)=(.*)$")
                if not key then
                    warn("Malformed entry at line " .. lineNumber)
                elseif section then
                    key = section.keys[trim(key):lower()]
                    if key then
                        local spec = schema[section.name][key]
                        local parsed = spec[2](trim(value))
                        if parsed == nil then
                            config[section.name][key] = spec[1]
                            warn(section.name .. "." .. key
                                .. " invalid at line " .. lineNumber
                                .. "; using default")
                        else
                            config[section.name][key] = parsed
                        end
                    end
                end
            end
        end
    end

    -- Reject contradictory settings as a pair.
    if config.Warnings.CriticalSeconds >= config.Warnings.WarningSeconds then
        config.Warnings = defaults().Warnings
        warn("Warning thresholds must satisfy CriticalSeconds < WarningSeconds; using defaults")
    end
    if config.Hotkeys.Diagnostics == config.Hotkeys.ToggleVerboseLogging then
        config.Hotkeys = defaults().Hotkeys
        warn("Hotkeys must differ; using defaults")
    end

    return config, warnings
end

local function locate()
    -- Resolve relative to this module, not the game's working directory.
    local source
    if debug and type(debug.getinfo) == "function" then
        local info = debug.getinfo(locate, "S")
        source = info and info.source
        if source and source:sub(1, 1) == "@" then
            source = source:sub(2)
        else
            source = nil
        end
    end
    local directory = source and source:match("^(.*[/\\])harp_config%.lua$")
    if not directory and package and type(package.searchpath) == "function" then
        source = package.searchpath("harp_config", package.path)
        directory = source and source:match("^(.*[/\\])harp_config%.lua$")
    end
    if directory then return directory .. "../config.ini" end
end

function M.load(path)
    local info = {source = "defaults", path = path, warnings = {}}
    local ok, config = pcall(function()
        info.path = path or locate()
        if not info.path then
            info.warnings = {"Configuration path unavailable; using defaults"}
            return defaults()
        end
        local file, openError = io.open(info.path, "rb")
        if not file then
            info.warnings = {"Could not open configuration; using defaults: " .. tostring(openError)}
            return defaults()
        end
        local readOK, content, readError = pcall(file.read, file, 65537)
        file:close()
        if not readOK or readError or (content ~= nil and type(content) ~= "string") then
            error("Configuration read failed")
        end
        content = content or ""
        if #content > 65536 then error("Configuration exceeds 64 KiB") end
        if content:find("\0", 1, true) then error("Configuration contains NUL bytes; use UTF-8") end
        local parsed, warnings = M.parse(content)
        info.source, info.warnings = "file", warnings
        return parsed
    end)
    if not ok then
        info.source = "defaults"
        info.warnings = {"Configuration unavailable; using defaults: " .. tostring(config)}
        config = defaults()
    end
    return config, info
end

-- Deterministic output, useful for diagnostics and in-game verification.
function M.describe(config)
    local result = {}
    for _, section in ipairs({"HUD", "Warnings", "Hotkeys", "Logging"}) do
        local keys = {}
        for key in pairs(schema[section]) do keys[#keys + 1] = key end
        table.sort(keys)
        for _, key in ipairs(keys) do
            result[#result + 1] = section .. "." .. key .. "=" .. tostring(config[section][key])
        end
    end
    return result
end

return M
