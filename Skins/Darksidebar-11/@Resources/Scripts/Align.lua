-- Align.lua for Darksidebar-11 (v2.0.6 - Rainmeter 5.0 Native)
-- Self-healing, zero-process logical DPI-aware monitor alignment using [$DisplayDevice...] variables & !SetZoomFactor

local isSidebar = false
local pendingRechecks = 0
local tickCount = 0
local lastKey = nil
local lastState = nil
local lastTargetX = nil
local lastTargetY = nil
local lastDriftSig = nil
local lastTopoSig = nil
local driftRetries = 0

local WATCHDOG_TICKS = 5
local WORKAREA_TICKS = 15
local RECHECK_TICKS = 3

local function trim(s)
    if not s then return "" end
    return (s:gsub("^%s*(.-)%s*$", "%1"))
end

local function setVar(name, val)
    if SKIN.SetVariable then
        SKIN:SetVariable(name, tostring(val))
    else
        SKIN:Bang("!SetVariable", name, tostring(val))
    end
end

local function isUnresolved(s)
    return s == "" or s:sub(1, 2) == "[$"
end

local function getDeviceInfo(idx)
    local prefix = "[$DisplayDevice" .. idx
    local dev = trim(SKIN:ReplaceVariables(prefix .. "Name]"))
    if isUnresolved(dev) then return nil end

    local wx = tonumber(SKIN:ReplaceVariables(prefix .. "WorkAreaX]"))
    local wy = tonumber(SKIN:ReplaceVariables(prefix .. "WorkAreaY]"))
    local ww = tonumber(SKIN:ReplaceVariables(prefix .. "WorkAreaW]"))
    local wh = tonumber(SKIN:ReplaceVariables(prefix .. "WorkAreaH]"))
    if not wx or not wy or not ww or not wh or ww <= 0 or wh <= 0 then
        return nil
    end

    local x = tonumber(SKIN:ReplaceVariables(prefix .. "X]"))
    local y = tonumber(SKIN:ReplaceVariables(prefix .. "Y]"))

    return {
        id = "dev:" .. dev,
        index = idx,
        dev = dev,
        x = x or wx,
        y = y or wy,
        wx = wx,
        wy = wy,
        ww = ww,
        wh = wh
    }
end

local function getDisplayInfo(idx)
    local prefix = "[$Display" .. idx
    local name = trim(SKIN:ReplaceVariables(prefix .. "Name]"))
    if isUnresolved(name) then return nil end

    local wx = tonumber(SKIN:ReplaceVariables(prefix .. "WorkAreaX]"))
    local wy = tonumber(SKIN:ReplaceVariables(prefix .. "WorkAreaY]"))
    local ww = tonumber(SKIN:ReplaceVariables(prefix .. "WorkAreaW]"))
    local wh = tonumber(SKIN:ReplaceVariables(prefix .. "WorkAreaH]"))
    if not wx or not wy or not ww or not wh or ww <= 0 or wh <= 0 then
        return nil
    end

    local x = tonumber(SKIN:ReplaceVariables(prefix .. "X]"))
    local y = tonumber(SKIN:ReplaceVariables(prefix .. "Y]"))

    return {
        id = "disp:" .. idx .. ":" .. name,
        index = idx,
        name = name,
        x = x or wx,
        y = y or wy,
        wx = wx,
        wy = wy,
        ww = ww,
        wh = wh
    }
end

local function findPrimary(displays, devices)
    for _, d in ipairs(displays) do
        if d.x == 0 and d.y == 0 then
            return d
        end
    end
    for _, d in ipairs(devices) do
        if d.x == 0 and d.y == 0 then
            return d
        end
    end
    return displays[1] or devices[1]
end

local function findTargetDisplay()
    local targetFriendly = trim(SKIN:GetVariable("MonitorFriendlyName", "Primary"))
    local fallbackDev = trim(SKIN:GetVariable("MonitorFallbackDev", "\\\\.\\DISPLAY1"))
    local hideWhenMissing = (trim(SKIN:GetVariable("HideWhenTargetMissing", "0")) == "1")

    local devCount = tonumber(SKIN:ReplaceVariables("[$DisplayDeviceCount]")) or 0
    local devices = {}
    for i = 1, devCount do
        local d = getDeviceInfo(i)
        if d then
            table.insert(devices, d)
        end
    end

    local dispCount = tonumber(SKIN:ReplaceVariables("[$DisplayCount]")) or 0
    local displays = {}
    for i = 1, dispCount do
        local d = getDisplayInfo(i)
        if d then
            table.insert(displays, d)
        end
    end

    local primary = findPrimary(displays, devices)
    if not primary then
        return nil, "none"
    end

    -- 1. Primary explicit default
    if (targetFriendly == "" or targetFriendly:lower() == "primary") and (fallbackDev == "" or fallbackDev:lower() == "\\\\.\\display1") then
        return primary, "primary"
    end

    -- 2. Match by Windows display device name (e.g. \\.\DISPLAY2)
    if fallbackDev ~= "" then
        local devNeedle = fallbackDev:lower()
        for _, d in ipairs(devices) do
            if d.dev:lower() == devNeedle then
                return d, "device"
            end
        end
    end

    -- 3. Match by MonitorFriendlyName against [$Display<i>Name]
    if targetFriendly ~= "" and targetFriendly:lower() ~= "primary" then
        local needle = targetFriendly:lower()
        for _, d in ipairs(displays) do
            if d.name:lower():find(needle, 1, true) then
                return d, "friendly"
            end
        end
    end

    -- 4. Target monitor missing
    if hideWhenMissing then
        return nil, "missing"
    end
    return primary, "fallback"
end

local function isOnVirtualScreen(x, y, w, h)
    local vx = tonumber(SKIN:ReplaceVariables("[$DisplayVirtualScreenX]"))
    local vy = tonumber(SKIN:ReplaceVariables("[$DisplayVirtualScreenY]"))
    local vw = tonumber(SKIN:ReplaceVariables("[$DisplayVirtualScreenW]"))
    local vh = tonumber(SKIN:ReplaceVariables("[$DisplayVirtualScreenH]"))
    if not vx or not vy or not vw or not vh or vw <= 0 or vh <= 0 then
        return true
    end
    return (x + w > vx + 20) and (x < vx + vw - 20) and (y + h > vy + 20) and (y < vy + vh - 20)
end

local function clamp(val, minVal, maxVal)
    if val < minVal then return minVal end
    if val > maxVal then return maxVal end
    return val
end

function Initialize()
    isSidebar = false
    pendingRechecks = 0
    tickCount = 0
    lastKey = nil
    lastState = nil
    lastTargetX = nil
    lastTargetY = nil
    lastDriftSig = nil
    lastTopoSig = nil
    driftRetries = 0
end

function Align(force)
    if force == nil then force = true end
    isSidebar = true

    local disp, reason = findTargetDisplay()
    if not disp then
        if reason == "none" then
            if pendingRechecks < RECHECK_TICKS then
                pendingRechecks = RECHECK_TICKS
            end
            return
        end
        if reason == "missing" then
            if force or lastState ~= "hidden" then
                SKIN:Bang("!Hide")
            end
            lastState = "hidden"
            lastKey = nil
            lastTargetX = nil
            lastTargetY = nil
            return
        end
    end

    local panelWidth = tonumber(SKIN:GetVariable("SkinWidth", "240")) or 240
    local rightMargin = tonumber(SKIN:GetVariable("RightMargin", "0")) or 0
    local topMargin = tonumber(SKIN:GetVariable("TopMargin", "0")) or 0
    local placementEdge = trim(SKIN:GetVariable("PlacementEdge", "Right"))
    local vramY = tonumber(SKIN:GetVariable("HardwareVramY", "786")) or 786
    local contentMinHeight = vramY + 52

    local availH = disp.wh - topMargin
    if availH < 400 then availH = 400 end

    local zoom = 1.0
    local skinH = availH
    if availH < contentMinHeight then
        zoom = math.floor((availH / contentMinHeight) * 1000 + 0.5) / 1000
        if zoom < 0.60 then zoom = 0.60 end
        skinH = math.ceil(availH / zoom)
    end

    local effW = math.floor(panelWidth * zoom + 0.5)
    local targetX
    if placementEdge:lower() == "left" then
        targetX = disp.wx + rightMargin
    else
        targetX = disp.wx + disp.ww - effW - rightMargin
    end
    local targetY = disp.wy + topMargin

    local maxX = math.max(disp.wx, disp.wx + disp.ww - effW)
    local maxY = math.max(disp.wy, disp.wy + disp.wh - 100)
    targetX = clamp(targetX, disp.wx, maxX)
    targetY = clamp(targetY, disp.wy, maxY)

    local zoomStr = (zoom >= 0.999) and "1" or string.format("%.3f", zoom)
    local key = string.format("%s|%d|%d|%d|%d|%d|%s", disp.id, targetX, targetY, skinH, effW, disp.wh, zoomStr)

    local curX = tonumber(SKIN:ReplaceVariables("[$SkinX]"))
    local curY = tonumber(SKIN:ReplaceVariables("[$SkinY]"))
    local curH = tonumber(SKIN:ReplaceVariables("[$SkinH]"))

    local keyChanged = (lastKey ~= key)
    local wasHidden = (lastState == "hidden")
    local posDrift = (curX == nil or curY == nil or math.abs(curX - targetX) > 2 or math.abs(curY - targetY) > 2)
    local sizeDrift = (curH == nil or math.abs(curH - skinH) > 2)

    if not force and not keyChanged and not wasHidden then
        if not posDrift and not sizeDrift then
            driftRetries = 0
            lastDriftSig = nil
            return
        end

        local driftSig = string.format("%s|%s|%s", tostring(curX), tostring(curY), key)
        if curX and curY and isOnVirtualScreen(curX, curY, effW, disp.wh) then
            if lastDriftSig == driftSig then
                driftRetries = driftRetries + 1
                if driftRetries > 3 then
                    return
                end
            else
                lastDriftSig = driftSig
                driftRetries = 1
            end
        else
            driftRetries = 0
            lastDriftSig = nil
        end
    else
        driftRetries = 0
        lastDriftSig = nil
    end

    setVar("SkinHeight", tostring(skinH))
    SKIN:Bang("!KeepOnScreen", "0")
    SKIN:Bang("!SnapEdges", "0")
    SKIN:Bang("!SetZoomFactor", zoomStr)
    SKIN:Bang("!UpdateMeter", "MeterBackground")
    SKIN:Bang("!Move", tostring(targetX), tostring(targetY))
    SKIN:Bang("!ZPos", "0")
    SKIN:Bang("!Show")
    SKIN:Bang("!Draggable", "0")
    SKIN:Bang("!Redraw")

    lastKey = key
    lastState = "shown"
    lastTargetX = targetX
    lastTargetY = targetY
end

function OnDisplayChange()
    isSidebar = true
    pendingRechecks = RECHECK_TICKS
    driftRetries = 0
    lastDriftSig = nil
    Align(true)
end

function Update()
    if not isSidebar then
        return 0
    end

    tickCount = tickCount + 1

    if pendingRechecks > 0 then
        pendingRechecks = pendingRechecks - 1
        Align(false)
        return 1
    end

    local curX = tonumber(SKIN:ReplaceVariables("[$SkinX]"))
    local curY = tonumber(SKIN:ReplaceVariables("[$SkinY]"))
    if lastTargetX and lastTargetY and (curX == nil or curY == nil or math.abs(curX - lastTargetX) > 2 or math.abs(curY - lastTargetY) > 2) then
        Align(false)
        return 1
    end

    if tickCount % WATCHDOG_TICKS == 0 then
        local topoSig = string.format("%s|%s|%s|%s|%s",
            SKIN:ReplaceVariables("[$DisplayCount]"),
            SKIN:ReplaceVariables("[$DisplayVirtualScreenX]"),
            SKIN:ReplaceVariables("[$DisplayVirtualScreenY]"),
            SKIN:ReplaceVariables("[$DisplayVirtualScreenW]"),
            SKIN:ReplaceVariables("[$DisplayVirtualScreenH]"))
        if topoSig ~= lastTopoSig or (tickCount % WORKAREA_TICKS == 0) then
            lastTopoSig = topoSig
            Align(false)
        end
    end

    return 0
end

function AlignSettings()
    local disp = findTargetDisplay()
    if not disp then
        return
    end

    local settingsW = tonumber(SKIN:GetVariable("SkinWidth", "380")) or 380
    local rightMargin = tonumber(SKIN:GetVariable("RightMargin", "0")) or 0
    local topMargin = tonumber(SKIN:GetVariable("TopMargin", "0")) or 0
    local placementEdge = trim(SKIN:GetVariable("PlacementEdge", "Right"))

    local targetX
    if placementEdge:lower() == "left" then
        targetX = disp.wx + rightMargin
    else
        targetX = disp.wx + disp.ww - settingsW - rightMargin
    end
    local targetY = disp.wy + topMargin

    local maxX = math.max(disp.wx, disp.wx + disp.ww - settingsW)
    local maxY = math.max(disp.wy, disp.wy + disp.wh - 100)
    targetX = clamp(targetX, disp.wx, maxX)
    targetY = clamp(targetY, disp.wy, maxY)

    SKIN:Bang("!Move", tostring(targetX), tostring(targetY))
    SKIN:Bang("!ZPos", "0")
    SKIN:Bang("!Show")
    SKIN:Bang("!Redraw")
end

AlignModule = {
    Initialize = Initialize,
    Align = Align,
    OnDisplayChange = OnDisplayChange,
    Update = Update,
    AlignSettings = AlignSettings
}
