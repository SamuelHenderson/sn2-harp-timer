
local HUD = {}

local UEHelpers = require("UEHelpers")

local stateProvider = nil
local initialized = false

local widget = nil
local countdownText = nil
local widgetWorld = nil
local lastError = nil
local failedWorld = nil

local function log(message)
    print("[SN2 Harp Timer HUD] "
        .. tostring(message) .. "\n")
end

local function isValid(object)
    return object ~= nil and object:IsValid()
end

local function findClass(path)
    local object = StaticFindObject(path)

    if not isValid(object) then
        error("Object not found: " .. path)
    end

    return object
end

local function destroyWidget()
    if isValid(widget) then
        widget:SetVisibility(1)
        widget:RemoveFromParent()

        log("HUD widget removed")
    end

    widget = nil
    countdownText = nil
    widgetWorld = nil
end

local function shouldShow(state)
    return state ~= nil
        and state.worldAvailable == true
        and state.active == true
        and state.remaining > 0
        and state.lastError == nil
end

local function createWidget(state)
    log("Beginning UMG widget creation")

    local pc = UEHelpers.GetPlayerController()

    if not isValid(pc) then
        log("PlayerController not ready")
        return
    end

    log("PlayerController: " .. pc:GetFullName())

    local nativeHUD = pc:GetHUD()

    if not isValid(nativeHUD) then
        log("Gameplay HUD not ready")
        return
    end

    log("Native HUD: " .. nativeHUD:GetFullName())

    if not string.find(
        nativeHUD:GetFullName(),
        "SN2WorldHUD",
        1,
        true
    ) then
        log("Not a gameplay HUD; creation skipped")
        return
    end

    local C_UserWidget = findClass(
        "/Script/UMG.UserWidget"
    )

    local C_WidgetTree = findClass(
        "/Script/UMG.WidgetTree"
    )

    local C_CanvasPanel = findClass(
        "/Script/UMG.CanvasPanel"
    )

    local C_TextBlock = findClass(
        "/Script/UMG.TextBlock"
    )

    local library = findClass(
        "/Script/UMG.Default__WidgetBlueprintLibrary"
    )

    log("UMG classes resolved")

    widget = library:Create(
        pc,
        C_UserWidget,
        pc
    )

    if not isValid(widget) then
        error("UserWidget creation failed")
    end

    log("UserWidget created")

    local tree = StaticConstructObject(
        C_WidgetTree,
        widget
    )

    if not isValid(tree) then
        error("WidgetTree creation failed")
    end

    widget.WidgetTree = tree

    log("WidgetTree created")

    local canvas = StaticConstructObject(
        C_CanvasPanel,
        tree
    )

    if not isValid(canvas) then
        error("CanvasPanel creation failed")
    end

    tree.RootWidget = canvas

    log("CanvasPanel created")

    local text = StaticConstructObject(
        C_TextBlock,
        tree
    )

    if not isValid(text) then
        error("TextBlock creation failed")
    end

    log("TextBlock created")
    countdownText = text

    text:SetColorAndOpacity({
        SpecifiedColor = {
            R = 0.4,
            G = 0.9,
            B = 1.0,
            A = 1.0
        },
        ColorUseRule = 0
    })

    text:SetShadowOffset({
        X = 2,
        Y = 2
    })

    text:SetShadowColorAndOpacity({
        R = 0,
        G = 0,
        B = 0,
        A = 1
    })

    local slot = canvas:AddChildToCanvas(text)

    if not isValid(slot) then
        error("Canvas slot creation failed")
    end

    slot:SetAnchors({
        Minimum = { X = 0, Y = 0 },
        Maximum = { X = 0, Y = 0 }
    })

    slot:SetAlignment({
        X = 0,
        Y = 0
    })

    slot:SetPosition({
        X = 40,
        Y = 100
    })

    slot:SetAutoSize(true)

    log("TextBlock configured")

    -- HitTestInvisible: neither the widget nor
    -- its children should intercept mouse input.
    widget:SetVisibility(3)

    widget:AddToViewport(1000)

    widgetWorld = state.worldName

    log("HUD widget added to viewport")
end


local function updateCountdownText(state)
    if not isValid(countdownText) then
        return
    end

    local seconds = math.max(
        0, math.ceil(state.remaining)
    )

    local formatted = string.format(
        "LEVIATHAN HARP  %02d:%02d",
        math.floor(seconds / 60),
        seconds % 60
    )

    countdownText:SetText(FText(formatted))

    local color

    if state.remaining <= 60 then
        -- Critical: red
        color = {
            R = 1.0, G = 0.2,
            B = 0.2, A = 1.0
        }

    elseif state.remaining <= 120 then
        -- Warning: yellow
        color = {
            R = 1.0, G = 0.8,
            B = 0.1, A = 1.0
        }

    else
        -- Normal: cyan
        color = {
            R = 0.4, G = 0.9,
            B = 1.0, A = 1.0
        }
    end

    countdownText:SetColorAndOpacity({
        SpecifiedColor = color,
        ColorUseRule = 0
    })
end

local function update()
    local state = stateProvider
        and stateProvider() or nil

    -- Fail closed: no visible UI before activation,
    -- during loading, after expiration or on errors.
    if not shouldShow(state) then
        destroyWidget()
        failedWorld = nil
        return
    end

    -- Never reuse a widget across different worlds.
    if widgetWorld ~= nil
        and widgetWorld ~= state.worldName then

        destroyWidget()
    end

    -- Avoid repeatedly attempting a failed creation.
    if failedWorld == state.worldName then
        return
    end

    if not isValid(widget) then
        widget = nil
        createWidget(state)
    end

    if isValid(widget) then
        updateCountdownText(state)
    end
end

local function safeUpdate()
    local ok, err = pcall(update)

    if not ok then
        local message = tostring(err)

        if lastError ~= message then
            log("UMG error: " .. message)
        end

        lastError = message

        local state = stateProvider
            and stateProvider() or nil

        failedWorld = state and state.worldName or nil

        local cleanupOK, cleanupError =
            pcall(destroyWidget)

        if not cleanupOK then
            log("Cleanup error: "
                .. tostring(cleanupError))
        end
    else
        lastError = nil
    end
end

function HUD.initialize(provider)
    if initialized then
        return
    end

    stateProvider = provider
    initialized = true

    LoopInGameThreadWithDelay(1000, function()
        safeUpdate()
        return false
    end)

    log("UMG prototype initialized")
    log("Waiting for an active harp")
end

return HUD
