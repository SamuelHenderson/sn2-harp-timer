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

local function rectSettings(text)
    local c=settings(text)
    c.Style="Rectangular"
    return c
end

test("Explicit rectangular layout matches previous canvas coordinates",function()
    local l = Layout.build(rectSettings())
    equal(l.enabled,true)
    equal(l.opacity,0.8)
    rect(l.background,40,300,240,112)
    rect(l.title,52,306,216,22,12)
    rect(l.countdown,52,326,216,40,28)
    rect(l.progress,52,368,216,8)
    rect(l.status,52,382,216,22,11)
end)
test("Missing configuration module fallback uses circular layout",function()
    local l=Layout.build(nil)
    equal(l.style,"Circular")
    rect(l.background,40,300,160,160)
    rect(l.countdown,58,357,124,42,27)
    equal(l.opacity,0.8)
    local fallback=Layout.build(nil,true)
    equal(fallback.style,"Rectangular")
    rect(fallback.background,40,300,240,112)
end)
test("Position, size, font scale and background opacity",function()
    local l=Layout.build(rectSettings("[HUD]\nPositionX=300\nPositionY=200\nWidth=480\nHeight=224\nOpacity=0.25"))
    rect(l.background,300,200,480,224)
    rect(l.title,324,212,432,44,24)
    rect(l.countdown,324,252,432,80,56)
    rect(l.progress,324,336,432,16)
    rect(l.status,324,364,432,44,22)
    equal(l.opacity,0.25)
end)
test("Hidden title compacts following rows",function()
    local l=Layout.build(rectSettings("[HUD]\nShowTitle=false"))
    equal(l.title,nil)
    rect(l.countdown,52,306,216,40,28)
    rect(l.progress,52,348,216,8)
    rect(l.status,52,362,216,22,11)
    equal(l.background.height,92)
end)
test("Hidden progress compacts status row",function()
    local l=Layout.build(rectSettings("[HUD]\nShowProgressBar=false"))
    equal(l.progress,nil)
    rect(l.status,52,368,216,22,11)
    equal(l.background.height,98)
end)
test("Hidden status reduces background height",function()
    local l=Layout.build(rectSettings("[HUD]\nShowStatus=false"))
    equal(l.status,nil)
    equal(l.background.height,84)
    rect(l.progress,52,368,216,8)
end)
test("Countdown-only layout remains padded",function()
    local l=Layout.build(rectSettings("[HUD]\nShowTitle=false\nShowProgressBar=false\nShowStatus=false"))
    equal(l.title,nil); equal(l.progress,nil); equal(l.status,nil)
    rect(l.countdown,52,306,216,40,28)
    equal(l.background.height,50)
end)
test("Disabled HUD has no rendering rectangles",function()
    local l=Layout.build(rectSettings("[HUD]\nEnabled=false"))
    equal(l.enabled,false); equal(l.background,nil); equal(l.countdown,nil)
end)
test("All visibility combinations stay inside panel at min/max dimensions",function()
    for _,w in ipairs({200,240,1200}) do
        for _,h in ipairs({112,224,800}) do
            for i=0,7 do
                local c=rectSettings()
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
            function o:SetJustification(v) self.justification=v end
            function o:SetColorAndOpacity(v) self.color=v.SpecifiedColor end
            function o:SetFont(v) self.Font=v end
            function o:SetShadowOffset(v) self.shadowOffset=v end
            function o:SetShadowColorAndOpacity(v) self.shadowColor=v end
        elseif kind=="Border" then
            function o:SetBrushColor(v) self.brush=v end
        elseif kind=="RadialSlider" then
            o.WidgetStyle={BarThickness=4}
            function o:SetLocked(v) self.locked=v end
            function o:SetShowSliderHandle(v) self.handle=v end
            function o:SetShowSliderHand(v) self.hand=v end
            function o:SetSliderHandleStartAngle(v) self.startAngle=v end
            function o:SetSliderHandleEndAngle(v) self.endAngle=v end
            function o:SetSliderBarColor(v) self.trackColor=v end
            function o:SetSliderProgressColor(v) self.color=v end
            function o:SetCenterBackgroundColor(v) self.background=v end
            function o:SetRenderTransformPivot(v) self.pivot=v end
            function o:SetRenderScale(v)
                if m.radialSetupFails then error("radial setup unavailable") end
                self.scale=v
            end
            function o:SetValue(v) self.value=v end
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
        if kind=="RadialSlider" and m.radialUnavailable then return nil end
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
    local m=mockHUD(rectSettings("[HUD]\nEnabled=false"))
    equal(m.polls,0); equal(#m.viewport,0); equal(m.nativeCalls,nil)
end)
test("All optional widget combinations render and update without errors",function()
    for i=0,7 do
        local c=rectSettings()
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
    local c=rectSettings("[HUD]\nPositionX=300\nPositionY=200\nWidth=480\nHeight=224\nOpacity=0.25")
    local m=mockHUD(c); m.run()
    local b=m.find("Border")[1]; local t=m.find("TextBlock")[2]
    near(b.brush.A,0.25); near(b.slot.position.X,300); near(b.slot.position.Y,200)
    near(b.slot.size.X,480); near(b.slot.size.Y,224)
    near(t.slot.position.X,324); near(t.slot.position.Y,252); equal(t.Font.Size,56)
    near(t.color.A,1)
end)
test("HUD visibility behaviour unchanged with custom layout",function()
    local m=mockHUD(rectSettings("[HUD]\nShowTitle=false"),{worldAvailable=true,worldName="new",active=false,remaining=0})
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
    local m=mockHUD(rectSettings(),nil,Status.thresholds({WarningSeconds=180,CriticalSeconds=90}))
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
        local m=mockHUD(rectSettings(),nil,nil,enabled)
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
test("Default, legacy and missing-config HUD construct circular widgets",function()
    for _,c in ipairs({settings(),settings("[HUD]\nWidth=360\nPositionX=123")}) do
        local m=mockHUD(c); m.run()
        equal(#m.find("RadialSlider"),1); equal(#m.find("ProgressBar"),0)
        near(m.find("RadialSlider")[1].slot.position.X,c.PositionX)
        near(m.find("RadialSlider")[1].slot.size.X,160)
    end
    local m=mockHUD(nil); m.run()
    equal(#m.find("RadialSlider"),1)
    local legacy=settings(); legacy.Style=nil
    local l=Layout.build(legacy)
    equal(l.style,"Circular")
    local fallback=Layout.build(legacy,true)
    equal(fallback.style,"Rectangular")
end)
test("Circular layout scales all coordinates and ring thickness",function()
    local l=Layout.build(settings("[HUD]\nStyle=Circular"))
    equal(l.style,"Circular"); equal(l.showRing,true)
    rect(l.background,40,300,160,160)
    rect(l.title,58,323,124,32,11)
    rect(l.countdown,58,357,124,42,27)
    rect(l.status,58,398,124,35,10)
    near(l.thickness,14)
    l=Layout.build(settings("[HUD]\nStyle=Circular\nDiameter=320\nWidth=1000\nHeight=800\nPositionX=100\nPositionY=200"))
    rect(l.background,100,200,320,320)
    rect(l.countdown,136,314,248,84,54)
    near(l.thickness,28)
end)
test("Circular optional elements preserve centered layout at supported sizes",function()
    for _,d in ipairs({120,160,800}) do
        for i=0,7 do
            local c=settings("[HUD]\nStyle=Circular")
            c.Diameter=d; c.ShowTitle=i&1~=0
            c.ShowProgressBar=i&2~=0; c.ShowStatus=i&4~=0
            local l=Layout.build(c)
            equal(l.title~=nil,c.ShowTitle); equal(l.status~=nil,c.ShowStatus)
            equal(l.showRing,c.ShowProgressBar); equal(l.progress,nil)
            near(l.background.height,d)
            local radius=d/2
            -- Rectangles stay inside the outer bounding box. Actual text
            -- glyph fit is checked in the game, not by this geometry test.
            for _,key in ipairs({"title","countdown","status"}) do
                local r=l[key]
                if r then
                    assert(r.x>=l.background.x and r.y>=l.background.y)
                    assert(r.x+r.width<=l.background.x+d+1e-8)
                    assert(r.y+r.height<=l.background.y+d+1e-8)
                    near(r.x+r.width/2,l.background.x+radius)
                end
            end
        end
    end
end)
test("Circular widget configures independent locked clockwise radial ring",function()
    local m=mockHUD(settings("[HUD]\nStyle=Circular\nDiameter=240\nOpacity=0.25"))
    m.run()
    equal(#m.viewport,1); equal(#m.find("Border"),0); equal(#m.find("ProgressBar"),0)
    local ring=m.find("RadialSlider")[1]; local t=m.find("TextBlock")
    equal(ring.locked,true); equal(ring.IsFocusable,false)
    equal(ring.handle,false); equal(ring.hand,false); equal(ring.visibility,3)
    equal(ring.startAngle,0); equal(ring.endAngle,360)
    near(ring.pivot.X,0.5); near(ring.pivot.Y,0.5)
    equal(ring.scale.X,1); equal(ring.scale.Y,-1)
    near(ring.WidgetStyle.BarThickness,21); near(ring.background.A,0.25)
    near(ring.slot.size.X,240); near(ring.slot.size.Y,240)
    equal(ring.slot.z,0); near(ring.value,0.77)
    equal(t[1].text,"LEVIATHAN\nHARP"); equal(t[2].text,"07:42")
    equal(t[3].text,"COLLECTORS\nPACIFIED")
    for _,label in ipairs(t) do equal(label.justification,1); equal(label.slot.z,1) end
end)
test("Circular optional elements and hidden progress ring",function()
    for i=0,7 do
        local c=settings("[HUD]\nStyle=Circular")
        c.ShowTitle=i&1~=0; c.ShowProgressBar=i&2~=0; c.ShowStatus=i&4~=0
        local m=mockHUD(c); m.run()
        local ring=m.find("RadialSlider")[1]
        local t=m.find("TextBlock")
        equal(#t,1+(c.ShowTitle and 1 or 0)+(c.ShowStatus and 1 or 0))
        near(ring.trackColor.A,c.ShowProgressBar and 1 or 0)
        near(ring.color.A,c.ShowProgressBar and 1 or 0)
        m.state.remaining=30; m.state.normalized=0.05; m.run()
        equal(t[c.ShowTitle and 2 or 1].text,"00:30")
        near(ring.color.A,c.ShowProgressBar and 1 or 0)
        near(ring.value,c.ShowProgressBar and 0.05 or 0)
        near(ring.background.A,0.8)
    end
end)
test("Circular ring follows native progress, threshold boundaries and replenishment",function()
    local m=mockHUD(settings("[HUD]\nStyle=Circular"),nil,
        require("harp_status").thresholds({WarningSeconds=180,CriticalSeconds=90}))
    local cases={{600,1,"COLLECTORS\nPACIFIED",0.4,0.9},
        {180,0.3,"EXPIRING\nSOON",1,0.8},
        {90,0.15,"EXPIRING\nIMMINENTLY",1,0.2},
        {300,0.5,"COLLECTORS\nPACIFIED",0.4,0.9},
        {600,1.2,"COLLECTORS\nPACIFIED",0.4,0.9},
        {0.01,-0.1,"EXPIRING\nIMMINENTLY",1,0.2}}
    for _,c in ipairs(cases) do
        m.state.remaining=c[1]; m.state.normalized=c[2]; m.run()
        local ring=m.find("RadialSlider")[1]; local t=m.find("TextBlock")
        near(ring.value,math.max(0,math.min(1,c[2]))); equal(t[3].text,c[3])
        for _,color in ipairs({ring.color,t[2].color,t[3].color}) do
            near(color.R,c[4]); near(color.G,c[5])
        end
    end
    equal(#m.viewport,1)
    m.state.remaining=0; m.run(); equal(m.viewport[1].removed,true)
end)
test("Circular HUD respects menus, inactivity and world transitions",function()
    local m=mockHUD(settings("[HUD]\nStyle=Circular"))
    m.pda.IsActive=true; m.run(); equal(#m.viewport,0)
    m.pda.IsActive=false; m.run(); equal(#m.viewport,1)
    m.pda.IsActive=true; m.run(); equal(m.viewport[1].visibility,1)
    m.pda.IsActive=false; m.pauseLayer=5; m.run(); equal(m.viewport[1].visibility,1)
    m.pauseLayer=nil; m.run(); equal(m.viewport[1].visibility,3)
    m.native.bShowHUD=false; m.run(); equal(m.viewport[1].visibility,1)
    m.native.bShowHUD=true; m.run()
    m.state.worldName="world2"; m.run(); equal(m.viewport[1].removed,true)
    equal(#m.viewport,2)
    m.state.active=false; m.run(); equal(m.viewport[2].removed,true)
    m.state.active=true; m.run(); equal(#m.viewport,3)
    m.state.worldAvailable=false; m.run(); equal(m.viewport[3].removed,true)
end)
test("Unavailable radial class or setup falls back to rectangular for session",function()
    for _,failure in ipairs({"radialUnavailable","radialSetupFails"}) do
        local c=settings("[HUD]\nStyle=Circular")
        local m=mockHUD(c); m[failure]=true; m.run(); m.run()
        equal(#m.viewport,1); equal(#m.find("ProgressBar"),1)
        equal(m.find("TextBlock")[#m.find("TextBlock")].text,"COLLECTORS PACIFIED")
        equal(c.Style,"Circular")
        local n=0
        for _,log in ipairs(m.logs) do
            if log:find("Circular HUD unavailable",1,true) then n=n+1 end
        end
        equal(n,1)
        m.state.worldName="world2"; m.run(); equal(#m.viewport,2)
        equal(#m.find("ProgressBar"),2)
    end
end)
print(string.format("%d HUD layout and mocked-widget tests passed",passed))
