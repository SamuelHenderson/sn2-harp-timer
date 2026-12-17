
local HUD = {}

local UEHelpers = require("UEHelpers")

-- HUD appearance and positioning.
local CONFIG = {
    x = 40,
    y = 100,
    width = 240,
    height = 112,

    pollIntervalMs = 250,

    warningSeconds = 120,
    criticalSeconds = 60,

    background = {
        R = 0.02, G = 0.06,
        B = 0.09, A = 0.80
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

        log("Visibility: "
            .. (visible and "VISIBLE" or "HIDDEN")
            .. " | " .. tostring(reason))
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
    fontSize, color
)
    local text = StaticConstructObject(
        textClass, tree
    )

    if not isValid(text) then
        error("TextBlock creation failed")
    end

    text:SetText(FText(value))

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

    addToCanvas(
        canvas, text,
        x, y, width, height
    )

    return text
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

    local C_Border = findClass(
        "/Script/UMG.Border"
    )

    local C_ProgressBar = findClass(
        "/Script/UMG.ProgressBar"
    )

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

    -- Translucent background.
    local background = StaticConstructObject(
        C_Border, tree
    )

    if not isValid(background) then
        error("Background creation failed")
    end

    background:SetBrushColor(CONFIG.background)
    background:SetVisibility(3)

    local backgroundSlot = addToCanvas(
        canvas,
        background,
        CONFIG.x,
        CONFIG.y,
        CONFIG.width,
        CONFIG.height
    )

    backgroundSlot:SetZOrder(0)

    log("Background created")

    -- Title.
    createText(
        C_TextBlock, tree, canvas,
        "LEVIATHAN HARP",
        CONFIG.x + 12,
        CONFIG.y + 6,
        CONFIG.width - 24,
        22,
        12,
        CONFIG.titleColor
    )

    log("Title created")

    -- Large countdown.
    countdownText = createText(
        C_TextBlock, tree, canvas,
        "",
        CONFIG.x + 12,
        CONFIG.y + 26,
        CONFIG.width - 24,
        40,
        28,
        CONFIG.normalColor
    )

    log("Countdown text created")

    -- Native UMG progress bar.
    progressBar = StaticConstructObject(
        C_ProgressBar, tree
    )

    if not isValid(progressBar) then
        error("ProgressBar creation failed")
    end

    progressBar:SetPercent(0)
    progressBar:SetIsMarquee(false)
    progressBar:SetVisibility(3)

    progressBar:SetFillColorAndOpacity(
        CONFIG.normalColor
    )

    addToCanvas(
        canvas,
        progressBar,
        CONFIG.x + 12,
        CONFIG.y + 68,
        CONFIG.width - 24,
        8
    )

    log("Progress bar created")

    -- Status description.
    statusText = createText(
        C_TextBlock, tree, canvas,
        "",
        CONFIG.x + 12,
        CONFIG.y + 82,
        CONFIG.width - 24,
        22,
        11,
        CONFIG.normalColor
    )

    log("Status text created")

    -- Start hidden until all visibility checks pass.
    widget:SetVisibility(VISIBILITY.Collapsed)
    widget:AddToViewport(1000)

    widgetWorld = state.worldName
    widgetVisible = false
end

local function updateCountdown(state)
    if not isValid(countdownText)
        or not isValid(statusText)
        or not isValid(progressBar) then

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

    if state.remaining <= CONFIG.criticalSeconds then

        color = CONFIG.criticalColor
        status = "EXPIRING IMMINENTLY"

    elseif state.remaining <= CONFIG.warningSeconds then

        color = CONFIG.warningColor
        status = "EXPIRING SOON"

    else

        color = CONFIG.normalColor
        status = "COLLECTORS PACIFIED"

    end

    countdownText:SetText(FText(formatted))
    setTextColor(countdownText, color)

    statusText:SetText(FText(status))
    setTextColor(statusText, color)

    local percent = math.max(
        0, math.min(1, state.normalized)
    )

    progressBar:SetPercent(percent)
    progressBar:SetFillColorAndOpacity(color)
end

local function update()
    local state = stateProvider
        and stateProvider() or nil

    -- Spoiler protection and countdown lifecycle.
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
        createWidget(state)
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

function HUD.initialize(provider)
    if initialized then
        return
    end

    stateProvider = provider
    initialized = true

    LoopInGameThreadWithDelay(
        CONFIG.pollIntervalMs,
        function()
            safeUpdate()
            return false
        end
    )

    log("Phase 4E.1 - HUD visibility initialized")
    log("Waiting for an active harp")
end

return HUD
