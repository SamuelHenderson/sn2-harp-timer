
local HUD = {}

local UEHelpers = require("UEHelpers")
local Layout = require("hud_layout")
local Status = require("harp_status")

-- Fixed rendering and monitoring constants.
local CONFIG = {
    pollIntervalMs = 250,

    background = {
        R = 0.02, G = 0.06,
        B = 0.09
    },

    normalColor = {
        R = 0.4, G = 0.9,
        B = 1.0, A = 1.0
    },

    warningColor = {
        R = 1.0, G = 0.8,
        B = 0.1, A = 1.0
    },

    criticalColor = {
        R = 1.0, G = 0.2,
        B = 0.2, A = 1.0
    },

    titleColor = {
        R = 0.75, G = 0.88,
        B = 0.95, A = 1.0
    }
}

local layout = nil
local rectangularFallback = nil
local thresholds = nil
local logVisibilityChanges = false
local stateProvider = nil
local initialized = false

local widget = nil
local widgetWorld = nil

local widgetVisible = false
local lastVisibilityReason = nil

local VISIBILITY = {
    Collapsed = 1,
    HitTestInvisible = 3
}

local UI_LAYER = {
    HUD = 1,
    Modal = 3,
    AboveModal = 4,
    PauseScreen = 5,
    AbovePauseScreen = 6
}

local countdownText = nil
local statusText = nil
local progressBar = nil
local radialRing = nil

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

local function setTextColor(text, color)
    text:SetColorAndOpacity({
        SpecifiedColor = color,
        ColorUseRule = 0
    })
end

local function destroyWidget()
    if isValid(widget) then
        widget:SetVisibility(1)
        widget:RemoveFromParent()

        log("HUD widget removed")
    end

    widget = nil
    widgetWorld = nil
    widgetVisible = false
    lastVisibilityReason = nil
    countdownText = nil
    statusText = nil
    progressBar = nil
    radialRing = nil
end

local function shouldShow(state)
    return state ~= nil
        and state.worldAvailable == true
        and state.active == true
        and state.remaining > 0
        and state.lastError == nil
end

local function getGameplayVisibility()
    local pc = UEHelpers.GetPlayerController()

    if not isValid(pc) then
        return false, "PlayerController unavailable"
    end

    local nativeHUD = pc:GetHUD()

    if not isValid(nativeHUD) then
        return false, "Native HUD unavailable"
    end

    if not string.find(
        nativeHUD:GetFullName(),
        "SN2WorldHUD", 1, true
    ) then
        return false, "Not in gameplay"
    end

    -- Respect Unreal's native HUD visibility.
    if nativeHUD.bShowHUD == false then
        return false, "Native HUD disabled"
    end

    -- Detect PDA visibility using the native ViewModel.
    local pda = nativeHUD.PdaViewModel

    if isValid(pda) and pda.IsActive == true then
        return false, "PDA open"
    end

    -- Retrieve the game's window manager.
    local statics = findClass(
        "/Script/Subnautica2.Default__SN2Statics"
    )

    local wm = statics:GetWindowManager(pc)

    if not isValid(wm) then
        return false, "WindowManager unavailable"
    end

    if wm:IsHidden() then
        return false, "WindowManager hidden"
    end

    if wm:HasWidgetOnLayer(UI_LAYER.PauseScreen) then
        return false, "Pause menu open"
    end

    if wm:HasWidgetOnLayer(UI_LAYER.AbovePauseScreen) then
        return false, "Pause submenu open"
    end

    -- Detect a paused world as an additional safeguard.
    local gameplayStatics = findClass(
        "/Script/Engine.Default__GameplayStatics"
    )

    if gameplayStatics:IsGamePaused(pc) then
        return false, "Game paused"
    end

    return true, "Gameplay active"
end

local function setWidgetVisible(visible, reason)
    if lastVisibilityReason ~= reason then
        lastVisibilityReason = reason

        if logVisibilityChanges then
            log("Visibility: "
                .. (visible and "VISIBLE" or "HIDDEN")
                .. " | " .. tostring(reason))
        end
    end

    if not isValid(widget) then
        widgetVisible = false
        return
    end

    if widgetVisible == visible then
        return
    end

    if visible then
        widget:SetVisibility(
            VISIBILITY.HitTestInvisible
        )
    else
        widget:SetVisibility(
            VISIBILITY.Collapsed
        )
    end

    widgetVisible = visible
end

-- Position a child relative to its parent canvas.
local function addToCanvas(
    canvas, child, x, y, width, height
)
    local slot = canvas:AddChildToCanvas(child)

    if not isValid(slot) then
        error("Canvas slot creation failed")
    end

    slot:SetAnchors({
        Minimum = { X = 0, Y = 0 },
        Maximum = { X = 0, Y = 0 }
    })

    slot:SetAlignment({
        X = 0, Y = 0
    })

    slot:SetPosition({
        X = x, Y = y
    })

    slot:SetAutoSize(false)

    slot:SetSize({
        X = width, Y = height
    })

    return slot
end

local function createText(
    textClass, tree, canvas,
    value, x, y, width, height,
    fontSize, color, centered
)
    local text = StaticConstructObject(
        textClass, tree
    )

    if not isValid(text) then
        error("TextBlock creation failed")
    end

    text:SetText(FText(value))
    if centered then text:SetJustification(1) end

    setTextColor(text, color)

    -- Preserve the existing font and change its size.
    -- Font sizing is optional if struct access fails.
    local fontOK, fontError = pcall(function()
        local font = text.Font
        font.Size = fontSize
        text:SetFont(font)
    end)

    if not fontOK then
        log("Font sizing unavailable: "
            .. tostring(fontError))
    end

    text:SetShadowOffset({
        X = 1, Y = 1
    })

    text:SetShadowColorAndOpacity({
        R = 0, G = 0,
        B = 0, A = 0.8
    })

    text:SetVisibility(3)

    local slot = addToCanvas(
        canvas, text,
        x, y, width, height
    )
    if centered then slot:SetZOrder(1) end

    return text
end

-- Construct an independent radial widget; do not modify any native HUD instance.
local function createRadial(tree, canvas, radialClass)
    local ring = StaticConstructObject(radialClass, tree)
    if not isValid(ring) then error("RadialSlider creation failed") end
    ring.IsFocusable = false
    ring:SetLocked(true)
    ring:SetShowSliderHandle(false)
    ring:SetShowSliderHand(false)
    ring:SetSliderHandleStartAngle(0)
    ring:SetSliderHandleEndAngle(360)
    local alpha = layout.showRing and 1 or 0
    ring:SetSliderBarColor({ R = 0.1, G = 0.18, B = 0.23, A = alpha })
    ring:SetSliderProgressColor({
        R = CONFIG.normalColor.R, G = CONFIG.normalColor.G,
        B = CONFIG.normalColor.B, A = alpha
    })
    ring:SetCenterBackgroundColor({
        R = CONFIG.background.R, G = CONFIG.background.G,
        B = CONFIG.background.B, A = layout.opacity
    })
    local style = ring.WidgetStyle
    style.BarThickness = layout.thickness
    if math.abs(ring.WidgetStyle.BarThickness - layout.thickness) > 0.01 then
        ring.WidgetStyle = style
    end
    assert(math.abs(ring.WidgetStyle.BarThickness - layout.thickness) < 0.01,
        "RadialSlider thickness read-back mismatch")
    -- Mirror only the ring, so the depleted arc advances clockwise from 12.
    ring:SetRenderTransformPivot({ X = 0.5, Y = 0.5 })
    ring:SetRenderScale({ X = 1, Y = -1 })
    ring:SetValue(0)
    ring:SetVisibility(VISIBILITY.HitTestInvisible)
    local r = layout.background
    addToCanvas(canvas, ring, r.x, r.y, r.width, r.height):SetZOrder(0)
    return ring
end

local function createWidget(state)
    log("Beginning styled UMG widget creation")

    local pc = UEHelpers.GetPlayerController()

    if not isValid(pc) then
        return
    end

    local nativeHUD = pc:GetHUD()

    if not isValid(nativeHUD) then
        return
    end

    if not string.find(
        nativeHUD:GetFullName(),
        "SN2WorldHUD", 1, true
    ) then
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

    local circular = layout.style == "Circular"
    local C_Border, C_RadialSlider
    if circular then
        C_RadialSlider = findClass("/Script/AdvancedWidgets.RadialSlider")
    else
        C_Border = findClass("/Script/UMG.Border")
    end

    local C_ProgressBar
    if layout.progress then
        C_ProgressBar = findClass("/Script/UMG.ProgressBar")
    end

    local library = findClass(
        "/Script/UMG.Default__WidgetBlueprintLibrary"
    )

    log("UMG classes resolved")

    widget = library:Create(
        pc, C_UserWidget, pc
    )

    if not isValid(widget) then
        error("UserWidget creation failed")
    end

    local tree = StaticConstructObject(
        C_WidgetTree, widget
    )

    if not isValid(tree) then
        error("WidgetTree creation failed")
    end

    widget.WidgetTree = tree

    local canvas = StaticConstructObject(
        C_CanvasPanel, tree
    )

    if not isValid(canvas) then
        error("CanvasPanel creation failed")
    end

    tree.RootWidget = canvas

    if circular then
        radialRing = createRadial(tree, canvas, C_RadialSlider)
        log("Circular HUD ring created")
    else
        -- Translucent background.
        local background = StaticConstructObject(
            C_Border, tree
        )

        if not isValid(background) then
            error("Background creation failed")
        end

        background:SetBrushColor({
            R = CONFIG.background.R, G = CONFIG.background.G,
            B = CONFIG.background.B, A = layout.opacity
        })
        background:SetVisibility(3)

        local backgroundSlot = addToCanvas(
            canvas,
            background,
            layout.background.x,
            layout.background.y,
            layout.background.width,
            layout.background.height
        )

        backgroundSlot:SetZOrder(0)

        log("Background created")
    end

    -- Optional rows are not constructed when disabled.
    if layout.title then
        local r = layout.title
        createText(
            C_TextBlock, tree, canvas,
            circular and "LEVIATHAN\nHARP" or "LEVIATHAN HARP",
            r.x, r.y, r.width, r.height,
            r.fontSize, CONFIG.titleColor, circular
        )
        log("Title created")
    end

    -- The countdown is always present when the HUD is enabled.
    local r = layout.countdown
    countdownText = createText(
        C_TextBlock, tree, canvas,
        "",
        r.x, r.y, r.width, r.height,
        r.fontSize, CONFIG.normalColor, circular
    )
    log("Countdown text created")

    if layout.progress then
        progressBar = StaticConstructObject(
            C_ProgressBar, tree
        )

        if not isValid(progressBar) then
            error("ProgressBar creation failed")
        end

        progressBar:SetPercent(0)
        progressBar:SetIsMarquee(false)
        progressBar:SetVisibility(3)
        progressBar:SetFillColorAndOpacity(CONFIG.normalColor)

        local r = layout.progress
        addToCanvas(
            canvas, progressBar,
            r.x, r.y, r.width, r.height
        )
        log("Progress bar created")
    end

    if layout.status then
        local r = layout.status
        statusText = createText(
            C_TextBlock, tree, canvas,
            "",
            r.x, r.y, r.width, r.height,
            r.fontSize, CONFIG.normalColor, circular
        )
        log("Status text created")
    end

    -- Start hidden until all visibility checks pass.
    widget:SetVisibility(VISIBILITY.Collapsed)
    widget:AddToViewport(1000)

    widgetWorld = state.worldName
    widgetVisible = false
end

local function updateCountdown(state)
    if not isValid(countdownText)
        or (layout.status and not isValid(statusText))
        or (layout.progress and not isValid(progressBar))
        or (layout.style == "Circular" and not isValid(radialRing)) then

        error("HUD child widget unavailable")
    end

    local seconds = math.max(
        0, math.ceil(state.remaining)
    )

    local formatted = string.format(
        "%02d:%02d",
        math.floor(seconds / 60),
        seconds % 60
    )

    local color
    local status

    local severity = Status.classify(state.remaining, thresholds)
    if severity == "CRITICAL" then

        color = CONFIG.criticalColor
        status = "EXPIRING IMMINENTLY"

    elseif severity == "WARNING" then

        color = CONFIG.warningColor
        status = "EXPIRING SOON"

    else

        color = CONFIG.normalColor
        status = "COLLECTORS PACIFIED"

    end

    countdownText:SetText(FText(formatted))
    setTextColor(countdownText, color)

    if layout.status then
        if layout.style == "Circular" then
            status = status:gsub(" ", "\n")
        end
        statusText:SetText(FText(status))
        setTextColor(statusText, color)
    end

    if layout.progress then
        local percent = math.max(
            0, math.min(1, state.normalized)
        )
        progressBar:SetPercent(percent)
        progressBar:SetFillColorAndOpacity(color)
    elseif layout.style == "Circular" and layout.showRing then
        local percent = math.max(0, math.min(1, state.normalized))
        radialRing:SetSliderProgressColor(color)
        radialRing:SetValue(percent)
    end
end

local function update()
    local state = stateProvider
        and stateProvider() or nil

    -- HUD visibility and countdown lifecycle.
    if not shouldShow(state) then
        destroyWidget()
        failedWorld = nil
        return
    end

    -- Never retain a widget across worlds.
    if widgetWorld ~= nil
        and widgetWorld ~= state.worldName then

        destroyWidget()
    end

    if failedWorld == state.worldName then
        return
    end

    -- Check native gameplay visibility.
    local visible, reason = getGameplayVisibility()

    if not visible then
        setWidgetVisible(false, reason)
        return
    end

    -- Only construct our widget when it can be shown.
    if not isValid(widget) then
        widget = nil
        if layout.style == "Circular" then
            local ok, err = pcall(createWidget, state)
            if not ok then
                log("Circular HUD unavailable; using rectangular HUD for this session: " .. tostring(err))
                destroyWidget()
                layout = rectangularFallback
                createWidget(state)
            end
        else
            createWidget(state)
        end
    end

    if isValid(widget) then
        updateCountdown(state)
        setWidgetVisible(true, reason)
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

        failedWorld =
            state and state.worldName or nil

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

function HUD.initialize(provider, settings, warningThresholds, visibilityLogging)
    if initialized then
        return
    end

    layout = Layout.build(settings)
    if layout.style == "Circular" then
        rectangularFallback = Layout.build(settings, true)
    end
    thresholds = warningThresholds or Status.thresholds()
    logVisibilityChanges = visibilityLogging == true
    stateProvider = provider
    initialized = true

    -- Monitoring in main.lua is independent of HUD polling.
    if not layout.enabled then
        log("HUD disabled by configuration")
        return
    end

    LoopInGameThreadWithDelay(
        CONFIG.pollIntervalMs,
        function()
            safeUpdate()
            return false
        end
    )

    log("Configurable HUD initialized (" .. layout.style .. ")")
    log("Waiting for an active harp")
end

return HUD
