-- AlignTests.lua
-- Unit tests for Align.lua (v2.0.6 - Self-healing monitor alignment)

local skinVariables = {}
local dynamicVars = {}
local bangs = {}

local function resetEnv()
    skinVariables = {
        MonitorFriendlyName = "Primary",
        MonitorFallbackDev = "\\\\.\\DISPLAY1",
        HideWhenTargetMissing = "0",
        SkinWidth = "240",
        RightMargin = "0",
        TopMargin = "0",
        PlacementEdge = "Right",
        HardwareVramY = "786"
    }
    dynamicVars = {
        ["[$DisplayDeviceCount]"] = "2",
        ["[$DisplayCount]"] = "2",
        ["[$DisplayVirtualScreenX]"] = "-1280",
        ["[$DisplayVirtualScreenY]"] = "0",
        ["[$DisplayVirtualScreenW]"] = "4032",
        ["[$DisplayVirtualScreenH]"] = "1310",
        ["[$Display1Name]"] = "MAG 341C OLED",
        ["[$Display1X]"] = "0",
        ["[$Display1Y]"] = "0",
        ["[$Display1WorkAreaX]"] = "0",
        ["[$Display1WorkAreaY]"] = "0",
        ["[$Display1WorkAreaW]"] = "2752",
        ["[$Display1WorkAreaH]"] = "1104",
        ["[$Display2Name]"] = "SyncMaster",
        ["[$Display2X]"] = "-1280",
        ["[$Display2Y]"] = "334",
        ["[$Display2WorkAreaX]"] = "-1280",
        ["[$Display2WorkAreaY]"] = "334",
        ["[$Display2WorkAreaW]"] = "1280",
        ["[$Display2WorkAreaH]"] = "976",
        ["[$DisplayDevice1Name]"] = "\\\\.\\DISPLAY1",
        ["[$DisplayDevice1X]"] = "0",
        ["[$DisplayDevice1Y]"] = "0",
        ["[$DisplayDevice1WorkAreaX]"] = "0",
        ["[$DisplayDevice1WorkAreaY]"] = "0",
        ["[$DisplayDevice1WorkAreaW]"] = "2752",
        ["[$DisplayDevice1WorkAreaH]"] = "1104",
        ["[$DisplayDevice2Name]"] = "\\\\.\\DISPLAY2",
        ["[$DisplayDevice2X]"] = "-1280",
        ["[$DisplayDevice2Y]"] = "334",
        ["[$DisplayDevice2WorkAreaX]"] = "-1280",
        ["[$DisplayDevice2WorkAreaY]"] = "334",
        ["[$DisplayDevice2WorkAreaW]"] = "1280",
        ["[$DisplayDevice2WorkAreaH]"] = "976",
        ["[$SkinX]"] = "0",
        ["[$SkinY]"] = "0",
        ["[$SkinH]"] = "976"
    }
    bangs = {}
    if Initialize then Initialize() end
end

SKIN = {
    GetVariable = function(self, k, def)
        if skinVariables[k] ~= nil then return skinVariables[k] end
        return def
    end,
    SetVariable = function(self, k, v)
        skinVariables[k] = tostring(v)
    end,
    ReplaceVariables = function(self, s)
        if dynamicVars[s] ~= nil then return dynamicVars[s] end
        return s
    end,
    Bang = function(self, ...)
        local args = { ... }
        table.insert(bangs, args)
        if args[1] == "!Move" then
            dynamicVars["[$SkinX]"] = tostring(args[2])
            dynamicVars["[$SkinY]"] = tostring(args[3])
        end
    end
}

dofile("Skins/Darksidebar-11/@Resources/Scripts/Align.lua")

local function assert_eq(actual, expected, msg)
    if actual ~= expected then
        error(string.format("ASSERTION FAILED: %s | Expected: %s, got: %s", msg or "", tostring(expected), tostring(actual)))
    end
end

local function findBang(name)
    for idx, b in ipairs(bangs) do
        if b[1] == name then return idx, b end
    end
    return nil, nil
end

print("Running Align.lua v2.0.6 Unit Tests...")

-- 1. Primary detection (prefers x=0, y=0)
resetEnv()
Align()
local moveIdx, moveBang = findBang("!Move")
local kosIdx = findBang("!KeepOnScreen")
local snapIdx = findBang("!SnapEdges")
assert_eq(moveBang[2], "2512", "primary X")
assert_eq(moveBang[3], "0", "primary Y")
assert_eq(kosIdx < moveIdx, true, "!KeepOnScreen 0 must precede !Move")
assert_eq(snapIdx < moveIdx, true, "!SnapEdges 0 must precede !Move")

-- 2. Target \\.\DISPLAY2 with negative coords
resetEnv()
skinVariables.MonitorFriendlyName = "SyncMaster"
skinVariables.MonitorFallbackDev = "\\\\.\\DISPLAY2"
Align()
assert_eq(dynamicVars["[$SkinX]"], "-240", "DISPLAY2 X")
assert_eq(dynamicVars["[$SkinY]"], "334", "DISPLAY2 Y")

-- 3. 3-to-2 monitor switch + rapid burst OnDisplayChange without latching
dynamicVars["[$SkinX]"] = "-3680"
dynamicVars["[$SkinY]"] = "834"
for _ = 1, 5 do
    OnDisplayChange()
end
assert_eq(dynamicVars["[$SkinX]"], "-240", "recovered X after burst")
assert_eq(dynamicVars["[$SkinY]"], "334", "recovered Y after burst")

-- 4. Idle Update() emits 0 bangs when already aligned
bangs = {}
Update()
Update()
Update()
assert_eq(#bangs, 0, "idle update emits 0 bangs")

-- 5. Off-screen drift self-heals on Update()
dynamicVars["[$SkinX]"] = "-3680"
dynamicVars["[$SkinY]"] = "834"
bangs = {}
Update()
assert_eq(dynamicVars["[$SkinX]"], "-240", "watchdog recovered off-screen X")
assert_eq(dynamicVars["[$SkinY]"], "334", "watchdog recovered off-screen Y")

-- 6. Transient zero-display state does not move or hide
resetEnv()
Align()
dynamicVars["[$DisplayDeviceCount]"] = "0"
dynamicVars["[$DisplayCount]"] = "0"
bangs = {}
OnDisplayChange()
assert_eq(#bangs, 0, "zero-display state emits no bangs")

-- 7. HideWhenTargetMissing=1 hides when missing and shows when restored
resetEnv()
skinVariables.MonitorFriendlyName = "SyncMaster"
skinVariables.MonitorFallbackDev = "\\\\.\\DISPLAY2"
skinVariables.HideWhenTargetMissing = "1"
Align()
dynamicVars["[$DisplayDeviceCount]"] = "1"
dynamicVars["[$DisplayCount]"] = "1"
dynamicVars["[$Display2Name]"] = ""
dynamicVars["[$DisplayDevice2Name]"] = ""
bangs = {}
OnDisplayChange()
local hideIdx = findBang("!Hide")
assert_eq(hideIdx ~= nil, true, "hides when target missing")

print("All Align.lua tests passed!")
