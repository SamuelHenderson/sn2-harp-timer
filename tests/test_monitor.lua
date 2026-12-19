-- From repository root: lua tests/test_monitor.lua
package.path="mods/HarpTimer/Scripts/?.lua;"..package.path
local C=require("harp_config")
local S=require("harp_status")
local passed=0
local function test(name,fn) fn(); passed=passed+1; print("PASS: "..name) end
local function equal(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end

-- Standalone Lua simulation of the already validated native component.
local function boot(ini,options)
    options=options or {}
    local m={logs={},bindings={},timers={},remaining=300,active=true,endTime=1234}
    local originalPrint,originalLoad=print,C.load
    C.load=function()
        if options.loadFailure then error("simulated config failure") end
        local c,w=C.parse(ini or "")
        return c,{source="test",path="test.ini",warnings=w}
    end
    Key=options.keys or {}
    if not options.keys then for i=1,12 do Key["F"..i]=i end end
    ModifierKey={CONTROL=99}
    RegisterKeyBind=function(key,mods,fn)
        equal(#mods,1); equal(mods[1],99)
        if options.reject==key then error("simulated registration failure") end
        if options.returnFalse==key then return false end
        assert(not m.bindings[key],"duplicate key registration")
        m.bindings[key]=fn
    end
    ExecuteInGameThread=function(fn) fn() end
    LoopInGameThreadWithDelay=function(ms,fn) m.timers[ms]=fn end
    local component={HarpEndServerWorldTime=m.endTime}
    function component:IsValid() return true end
    function component:IsHarpActive() return m.active end
    function component:IsHarpTuning() return false end
    function component:GetHarpRemainingPlayTime() return m.remaining end
    function component:GetHarpTotalPlayTime() return 600 end
    function component:GetHarpRemainingPlayTimeNormalized() return m.remaining/600 end
    local gs={HarpGameStateComponent=component}
    function gs:IsValid() return true end
    function gs:GetFullName() return "BP_SN2GameState_C DemoWorld" end
    FindAllOf=function() return m.noWorld and {} or {gs} end
    package.loaded.hud={initialize=function(provider,settings,thresholds)
        m.provider=provider; m.hudSettings=settings; m.thresholds=thresholds
    end}
    local function capture(fn)
        print=function(s) m.logs[#m.logs+1]=s end
        local ok,err=pcall(fn)
        print=originalPrint
        assert(ok,err)
    end
    capture(function() dofile("mods/HarpTimer/Scripts/main.lua") end)
    C.load=originalLoad
    assert(m.timers[1000],"monitor timer missing")
    assert(m.provider and m.thresholds,"HUD initialization not reached")
    function m.tick(remaining)
        if remaining~=nil then m.remaining=remaining end
        component.HarpEndServerWorldTime=m.endTime
        capture(m.timers[1000])
    end
    function m.press(key)
        assert(m.bindings[key],"key not registered: "..key)
        capture(m.bindings[key])
    end
    function m.count(pattern)
        local n=0
        for _,line in ipairs(m.logs) do if line:find(pattern,1,true) then n=n+1 end end
        return n
    end
    return m
end

test("Shared severity boundaries and defaults",function()
    local t=S.thresholds()
    equal(t.warningSeconds,120); equal(t.criticalSeconds,60)
    equal(S.classify(120.01,t),"ACTIVE"); equal(S.classify(120,t),"WARNING")
    equal(S.classify(60.01,t),"WARNING"); equal(S.classify(60,t),"CRITICAL")
    local x=S.thresholds({WarningSeconds=180,CriticalSeconds=90})
    equal(S.classify(180.01,x),"ACTIVE"); equal(S.classify(180,x),"WARNING")
    equal(S.classify(90.01,x),"WARNING"); equal(S.classify(90,x),"CRITICAL")
end)
test("Invalid shared thresholds fall back",function()
    for _,bad in ipairs({{}, {WarningSeconds=30,CriticalSeconds=60},
        {WarningSeconds=601,CriticalSeconds=60},{WarningSeconds=120,CriticalSeconds=0},
        {WarningSeconds=180.5,CriticalSeconds=90}}) do
        local t=S.thresholds(bad)
        equal(t.warningSeconds,120); equal(t.criticalSeconds,60)
    end
end)
test("Default keybinds and effective diagnostics",function()
    local m=boot()
    assert(m.bindings[10] and m.bindings[11])
    equal(m.count("Press Ctrl+F10 for diagnostics"),1)
    equal(m.count("Press Ctrl+F11 for verbose logging toggle"),1)
    m.press(10); equal(m.count("Effective warning seconds: 120"),1)
    equal(m.count("Verbose logging: false"),1)
    m.press(11); equal(m.count("Verbose logging: true"),1)
end)
test("Custom keybinds replace defaults and execute the correct actions",function()
    local m=boot("[Hotkeys]\nDiagnostics=Ctrl+F6\nToggleVerboseLogging=Ctrl+F7")
    assert(m.bindings[6] and m.bindings[7])
    equal(m.bindings[10],nil); equal(m.bindings[11],nil)
    equal(m.count("Press Ctrl+F6 for diagnostics"),1)
    equal(m.count("Press Ctrl+F7 for verbose logging toggle"),1)
    m.press(6); equal(m.count("Diagnostics hotkey: Ctrl+F6"),1)
    equal(m.count("Verbose toggle hotkey: Ctrl+F7"),1)
    m.press(7); equal(m.count("Verbose logging: true"),1)
end)
test("Custom monitor warning boundaries and HUD threshold forwarding",function()
    local m=boot("[Warnings]\nWarningSeconds=180\nCriticalSeconds=90")
    equal(m.thresholds.warningSeconds,180); equal(m.thresholds.criticalSeconds,90)
    m.tick(180.01); equal(m.count("WARNING: Harp expires"),0)
    m.tick(180); equal(m.count("WARNING: Harp expires"),1)
    m.tick(179); equal(m.count("WARNING: Harp expires"),1)
    m.tick(90.01); equal(m.count("CRITICAL: Harp expires"),0)
    m.tick(90); equal(m.count("CRITICAL: Harp expires"),1)
    m.tick(89); equal(m.count("CRITICAL: Harp expires"),1)
    m.press(10); equal(m.count("Status: CRITICAL"),1)
    equal(m.count("Effective warning seconds: 180"),1)
    equal(m.provider().remaining,89)
end)
test("Default warning boundaries preserved",function()
    local m=boot()
    m.tick(121); equal(m.count("WARNING: Harp expires"),0)
    m.tick(120); equal(m.count("WARNING: Harp expires"),1)
    m.tick(61); equal(m.count("CRITICAL: Harp expires"),0)
    m.tick(60); equal(m.count("CRITICAL: Harp expires"),1)
end)
test("Conflicting config falls back to default warning and hotkey pairs",function()
    local m=boot("[Warnings]\nWarningSeconds=20\nCriticalSeconds=30\n[Hotkeys]\nDiagnostics=Ctrl+F6\nToggleVerboseLogging=Ctrl+F6")
    equal(m.thresholds.warningSeconds,120); equal(m.thresholds.criticalSeconds,60)
    assert(m.bindings[10] and m.bindings[11]); equal(m.bindings[6],nil)
end)
test("Missing configuration loader falls back and continues monitoring",function()
    local m=boot("",{loadFailure=true})
    equal(m.thresholds.warningSeconds,120); equal(m.thresholds.criticalSeconds,60)
    assert(m.bindings[10] and m.bindings[11])
    m.tick(120); equal(m.count("WARNING: Harp expires"),1)
end)
test("Unsupported configured UE4SS key falls back before registration",function()
    local m=boot("[Hotkeys]\nDiagnostics=Ctrl+F6\nToggleVerboseLogging=Ctrl+F7",{keys={F7=7,F10=10,F11=11}})
    assert(m.bindings[10] and m.bindings[11]); equal(m.bindings[7],nil)
    equal(m.count("Configured hotkeys unavailable"),1)
end)
test("Registration exception does not stop monitor or other hotkey",function()
    local m=boot("",{reject=10})
    equal(m.bindings[10],nil); assert(m.bindings[11])
    equal(m.count("Hotkey registration failed: Ctrl+F10"),1)
    equal(m.count("Press Ctrl+F10"),0)
    m.tick(120); equal(m.count("WARNING: Harp expires"),1)
end)
test("Explicit false registration result and unavailable keys handled",function()
    local m=boot("",{returnFalse=11})
    assert(m.bindings[10]); equal(m.bindings[11],nil)
    m.press(10); equal(m.count("Verbose toggle hotkey: unavailable"),1)
    local n=boot("",{keys={}})
    equal(n.count("Hotkey unavailable:"),2)
    n.tick(60); equal(n.count("CRITICAL: Harp expires"),1)
end)
test("No world or inactive harp produces no warning",function()
    local m=boot()
    m.noWorld=true; m.tick(10)
    m.noWorld=false; m.active=false; m.tick(10)
    equal(m.count("CRITICAL: Harp expires"),0)
    equal(m.count("WARNING: Harp expires"),0)
    assert(not m.provider().active)
end)
print(string.format("%d monitor and hotkey tests passed",passed))
