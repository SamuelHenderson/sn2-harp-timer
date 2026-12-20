-- Run from repository root with Lua 5.4: lua tests/test_hud.lua
package.path = "mods/HarpTimer/Scripts/?.lua;" .. package.path
local Config = require("harp_config")
local Layout = require("hud_layout")
local passed = 0
local function test(name, fn)
    fn()
    passed = passed + 1
    print("PASS: " .. name)
end
local function equal(a,b)
    assert(a == b, tostring(a) .. " ~= " .. tostring(b))
end
local function near(a,b)
    assert(math.abs(a-b)<1e-8, tostring(a) .. " ~= " .. tostring(b))
end
local function settings(text)
    local c,w = Config.parse(text or "")
    equal(#w,0)
    return c.HUD
end
local function rect(r,x,y,w,h,font)
    near(r.x,x); near(r.y,y); near(r.width,w); near(r.height,h)
    equal(r.fontSize,font)
end

test("Default layout exactly matches Phase 4 canvas coordinates",function()
    local l = Layout.build(settings())
    equal(l.enabled,true)
    equal(l.opacity,0.8)
    rect(l.background,40,100,240,112)
    rect(l.title,52,106,216,22,12)
    rect(l.countdown,52,126,216,40,28)
    rect(l.progress,52,168,216,8)
    rect(l.status,52,182,216,22,11)
end)
test("Missing configuration module fallback preserves layout",function()
    local l=Layout.build(nil)
    rect(l.background,40,100,240,112)
    rect(l.countdown,52,126,216,40,28)
    equal(l.opacity,0.8)
end)
test("Position, size, font scale and background opacity",function()
    local l=Layout.build(settings("[HUD]\nPositionX=300\nPositionY=200\nWidth=480\nHeight=224\nOpacity=0.25"))
    rect(l.background,300,200,480,224)
    rect(l.title,324,212,432,44,24)
    rect(l.countdown,324,252,432,80,56)
    rect(l.progress,324,336,432,16)
    rect(l.status,324,364,432,44,22)
    equal(l.opacity,0.25)
end)
test("Hidden title compacts following rows",function()
    local l=Layout.build(settings("[HUD]\nShowTitle=false"))
    equal(l.title,nil)
    rect(l.countdown,52,106,216,40,28)
    rect(l.progress,52,148,216,8)
    rect(l.status,52,162,216,22,11)
    equal(l.background.height,92)
end)
test("Hidden progress compacts status row",function()
    local l=Layout.build(settings("[HUD]\nShowProgressBar=false"))
    equal(l.progress,nil)
    rect(l.status,52,168,216,22,11)
    equal(l.background.height,98)
end)
test("Hidden status reduces background height",function()
    local l=Layout.build(settings("[HUD]\nShowStatus=false"))
    equal(l.status,nil)
    equal(l.background.height,84)
    rect(l.progress,52,168,216,8)
end)
test("Countdown-only layout remains padded",function()
    local l=Layout.build(settings("[HUD]\nShowTitle=false\nShowProgressBar=false\nShowStatus=false"))
    equal(l.title,nil); equal(l.progress,nil); equal(l.status,nil)
    rect(l.countdown,52,106,216,40,28)
    equal(l.background.height,50)
end)
test("Disabled HUD has no rendering rectangles",function()
    local l=Layout.build(settings("[HUD]\nEnabled=false"))
    equal(l.enabled,false); equal(l.background,nil); equal(l.countdown,nil)
end)
test("All visibility combinations stay inside panel at min/max dimensions",function()
    for _,w in ipairs({200,240,1200}) do
        for _,h in ipairs({112,224,800}) do
            for i=0,7 do
                local c=settings()
                c.Width=w; c.Height=h
                c.ShowTitle=i&1~=0; c.ShowProgressBar=i&2~=0; c.ShowStatus=i&4~=0
                local l=Layout.build(c)
                for _,name in ipairs({"title","countdown","progress","status"}) do
                    local r=l[name]
                    if r then
                        assert(r.width>0 and r.height>0)
                        assert(r.x>=l.background.x and r.y>=l.background.y)
                        assert(r.x+r.width<=l.background.x+l.background.width+1e-8)
                        assert(r.y+r.height<=l.background.y+l.background.height+1e-8)
                        if r.fontSize then assert(r.fontSize>0 and r.fontSize<=r.height) end
                    end
                end
            end
        end
    end
end)

-- A small mock of the already validated UE4SS/UMG calls. Unexpected
-- method names fail instead of being silently accepted.
local function mockHUD(c, initialState, thresholds, visibilityLogging)
    local m={objects={}, logs={}, classes={}, viewport={}, polls=0}
    local function new(kind)
        local o={kind=kind, valid=true, Font={Size=0}, children={}}
        m.objects[#m.objects+1]=o
        function o:IsValid() return self.valid end
        function o:SetVisibility(v) self.visibility=v end
        if kind=="UserWidget" then
            function o:AddToViewport(z) self.z=z; m.viewport[#m.viewport+1]=self end
            function o:RemoveFromParent() self.removed=true end
        elseif kind=="CanvasPanel" then
            function o:AddChildToCanvas(child)
                self.children[#self.children+1]=child
                local slot=new("CanvasSlot")
                child.slot=slot
                return slot
            end
        elseif kind=="CanvasSlot" then
            function o:SetAnchors(v) self.anchors=v end
            function o:SetAlignment(v) self.alignment=v end
            function o:SetPosition(v) self.position=v end
            function o:SetAutoSize(v) self.autoSize=v end
            function o:SetSize(v) self.size=v end
            function o:SetZOrder(v) self.z=v end
        elseif kind=="TextBlock" then
            function o:SetText(v) self.text=v end
            function o:SetColorAndOpacity(v) self.color=v.SpecifiedColor end
            function o:SetFont(v) self.Font=v end
            function o:SetShadowOffset(v) self.shadowOffset=v end
            function o:SetShadowColorAndOpacity(v) self.shadowColor=v end
        elseif kind=="Border" then
            function o:SetBrushColor(v) self.brush=v end
        elseif kind=="ProgressBar" then
            function o:SetPercent(v) self.percent=v end
            function o:SetIsMarquee(v) self.marquee=v end
            function o:SetFillColorAndOpacity(v) self.color=v end
        end
        return o
    end
    local pda=new("PDA"); pda.IsActive=false
    local native=new("NativeHUD"); native.bShowHUD=true; native.PdaViewModel=pda
    function native:GetFullName() return "BP_SN2WorldHUD_C" end
    local pc=new("PlayerController")
    function pc:GetHUD() return native end
    local wm=new("WindowManager")
    function wm:IsHidden() return m.windowHidden==true end
    function wm:HasWidgetOnLayer(layer) return m.pauseLayer==layer end
    package.loaded.UEHelpers={GetPlayerController=function() m.nativeCalls=(m.nativeCalls or 0)+1; return pc end}
    StaticFindObject=function(path)
        local kind=path:match("%.([^%.]+)$")
        m.classes[kind]=true
        if kind=="Default__SN2Statics" then
            local o=new(kind); function o:GetWindowManager() return wm end; return o
        elseif kind=="Default__GameplayStatics" then
            local o=new(kind); function o:IsGamePaused() return m.paused==true end; return o
        elseif kind=="Default__WidgetBlueprintLibrary" then
            local o=new(kind); function o:Create(_,class) return new(class.kind) end; return o
        end
        return new(kind)
    end
    StaticConstructObject=function(class) return new(class.kind) end
    FText=function(v) return v end
    LoopInGameThreadWithDelay=function(ms,fn) equal(ms,250); m.polls=m.polls+1; m.tick=fn end
    m.state=initialState or {worldAvailable=true,worldName="world1",active=true,remaining=462,normalized=0.77}
    m.pda=pda; m.native=native
    local prevPrint=print
    print=function(s) m.logs[#m.logs+1]=s end
    package.loaded.hud=nil
    local H=require("hud")
    H.initialize(function() return m.state end,c,thresholds,visibilityLogging)
    H.initialize(function() return m.state end,c,thresholds,visibilityLogging) -- no duplicate timers
    print=prevPrint
    function m.run()
        assert(m.tick,"HUD timer missing")
        local prev=print
        print=function(s) m.logs[#m.logs+1]=s end
        local ok,err=pcall(m.tick)
        print=prev
        assert(ok,err)
        for _,log in ipairs(m.logs) do
            assert(not log:find("UMG error:",1,true),log)
            assert(not log:find("Font sizing unavailable:",1,true),log)
            assert(not log:find("Cleanup error:",1,true),log)
        end
    end
    function m.find(kind)
        local found={}
        for _,o in ipairs(m.objects) do
            if o.kind==kind and o.slot then found[#found+1]=o end
        end
        return found
    end
    return m
end

test("HUD disabled schedules no HUD loop or native access",function()
    local m=mockHUD(settings("[HUD]\nEnabled=false"))
    equal(m.polls,0); equal(#m.viewport,0); equal(m.nativeCalls,nil)
end)
test("All optional widget combinations render and update without errors",function()
    for i=0,7 do
        local c=settings()
        c.ShowTitle=i&1~=0; c.ShowProgressBar=i&2~=0; c.ShowStatus=i&4~=0
        local m=mockHUD(c)
        equal(m.polls,1)
        m.run(); m.run()
        equal(#m.viewport,1)
        equal(m.viewport[1].visibility,3)
        local texts=m.find("TextBlock")
        local ix=c.ShowTitle and 2 or 1
        equal(#texts,1+(c.ShowTitle and 1 or 0)+(c.ShowStatus and 1 or 0))
        equal(texts[ix].text,"07:42")
        equal(#m.find("ProgressBar"),c.ShowProgressBar and 1 or 0)
        if not c.ShowProgressBar then equal(m.classes.ProgressBar,nil) end
        m.state.remaining=45; m.state.normalized=0.075
        m.run()
        equal(texts[ix].text,"00:45")
        near(texts[ix].color.R,1.0); near(texts[ix].color.G,0.2)
        if c.ShowStatus then equal(texts[#texts].text,"EXPIRING IMMINENTLY") end
        if c.ShowProgressBar then near(m.find("ProgressBar")[1].percent,0.075) end
    end
end)
test("Custom layout and opacity reach actual mock canvas slots",function()
    local c=settings("[HUD]\nPositionX=300\nPositionY=200\nWidth=480\nHeight=224\nOpacity=0.25")
    local m=mockHUD(c); m.run()
    local b=m.find("Border")[1]; local t=m.find("TextBlock")[2]
    near(b.brush.A,0.25); near(b.slot.position.X,300); near(b.slot.position.Y,200)
    near(b.slot.size.X,480); near(b.slot.size.Y,224)
    near(t.slot.position.X,324); near(t.slot.position.Y,252); equal(t.Font.Size,56)
    near(t.color.A,1)
end)
test("Spoiler protection and menu visibility unchanged with custom layout",function()
    local m=mockHUD(settings("[HUD]\nShowTitle=false"),{worldAvailable=true,worldName="new",active=false,remaining=0})
    m.run(); equal(#m.viewport,0); equal(m.nativeCalls,nil)
    m.state.active=true; m.state.remaining=300; m.state.normalized=0.5
    m.pda.IsActive=true; m.run(); equal(#m.viewport,0)
    m.pda.IsActive=false; m.run(); equal(#m.viewport,1)
    m.pda.IsActive=true; m.run(); equal(m.viewport[1].visibility,1)
    m.pda.IsActive=false; m.pauseLayer=5; m.run(); equal(m.viewport[1].visibility,1)
    m.pauseLayer=nil; m.native.bShowHUD=false; m.run(); equal(m.viewport[1].visibility,1)
    m.native.bShowHUD=true; m.run(); equal(m.viewport[1].visibility,3); equal(#m.viewport,1)
    m.state.active=false; m.run(); equal(m.viewport[1].removed,true)
    m.state.active=true; m.run(); equal(#m.viewport,2)
    m.state.worldName="other"; m.run(); equal(m.viewport[2].removed,true); equal(#m.viewport,3)
    m.state.worldAvailable=false; m.run(); equal(m.viewport[3].removed,true)
end)
test("Custom warning thresholds drive HUD text, status and progress colours",function()
    local Status=require("harp_status")
    local m=mockHUD(settings(),nil,Status.thresholds({WarningSeconds=180,CriticalSeconds=90}))
    local cases={
        {180.01,"COLLECTORS PACIFIED",0.4,0.9,1.0},
        {180,"EXPIRING SOON",1.0,0.8,0.1},
        {90.01,"EXPIRING SOON",1.0,0.8,0.1},
        {90,"EXPIRING IMMINENTLY",1.0,0.2,0.2},
        {60,"EXPIRING IMMINENTLY",1.0,0.2,0.2},
        {181,"COLLECTORS PACIFIED",0.4,0.9,1.0}
    }
    for _,case in ipairs(cases) do
        m.state.remaining=case[1]; m.state.normalized=case[1]/600
        m.run()
        local texts=m.find("TextBlock")
        local bar=m.find("ProgressBar")[1]
        equal(texts[3].text,case[2])
        for _,color in ipairs({texts[2].color,texts[3].color,bar.color}) do
            near(color.R,case[3]); near(color.G,case[4]); near(color.B,case[5])
        end
        near(bar.percent,case[1]/600)
    end
    equal(#m.viewport,1)
end)
test("Visibility logging toggle changes logs only, never menu visibility",function()
    for _,enabled in ipairs({false,true}) do
        local m=mockHUD(settings(),nil,nil,enabled)
        m.run(); equal(m.viewport[1].visibility,3)
        m.pda.IsActive=true; m.run(); equal(m.viewport[1].visibility,1)
        m.run() -- no repeated visibility log
        m.pda.IsActive=false; m.run(); equal(m.viewport[1].visibility,3)
        m.pauseLayer=5; m.run(); equal(m.viewport[1].visibility,1)
        m.pauseLayer=nil; m.run(); equal(m.viewport[1].visibility,3)
        local n=0
        for _,log in ipairs(m.logs) do
            if log:find("Visibility:",1,true) then n=n+1 end
        end
        equal(n,enabled and 5 or 0)
        equal(#m.viewport,1)
    end
end)
print(string.format("%d HUD layout and mocked-widget tests passed",passed))
