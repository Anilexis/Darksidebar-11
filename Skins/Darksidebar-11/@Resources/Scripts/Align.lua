-- Align.lua for Darksidebar-11 (v2.0.0 - Rainmeter 5.0 Native)
-- Zero-process logical DPI-aware monitor alignment using [$DisplayDevice...] variables & !SetZoomFactor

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

local function getDeviceInfo(idx)
    local prefix = "[$DisplayDevice" .. idx
    local dev = trim(SKIN:ReplaceVariables(prefix .. "Name]"))
    local wx = tonumber(SKIN:ReplaceVariables(prefix .. "WorkAreaX]")) or 0
    local wy = tonumber(SKIN:ReplaceVariables(prefix .. "WorkAreaY]")) or 0
    local ww = tonumber(SKIN:ReplaceVariables(prefix .. "WorkAreaW]")) or 1920
    local wh = tonumber(SKIN:ReplaceVariables(prefix .. "WorkAreaH]")) or 1040
    return {
        index = idx,
        dev = dev,
        wx = wx,
        wy = wy,
        ww = ww,
        wh = wh
    }
end

local function getDisplayInfo(idx)
    local prefix = "[$Display" .. idx
    local name = trim(SKIN:ReplaceVariables(prefix .. "Name]"))
    local wx = tonumber(SKIN:ReplaceVariables(prefix .. "WorkAreaX]")) or 0
    local wy = tonumber(SKIN:ReplaceVariables(prefix .. "WorkAreaY]")) or 0
    local ww = tonumber(SKIN:ReplaceVariables(prefix .. "WorkAreaW]")) or 1920
    local wh = tonumber(SKIN:ReplaceVariables(prefix .. "WorkAreaH]")) or 1040
    return {
        index = idx,
        name = name,
        wx = wx,
        wy = wy,
        ww = ww,
        wh = wh
    }
end

local function findTargetDisplay()
    local targetFriendly = trim(SKIN:GetVariable("MonitorFriendlyName", "Primary"))
    local fallbackDev = trim(SKIN:GetVariable("MonitorFallbackDev", "\\\\.\\DISPLAY1"))
    local hideWhenMissing = (trim(SKIN:GetVariable("HideWhenTargetMissing", "0")) == "1")

    local devCount = tonumber(SKIN:ReplaceVariables("[$DisplayDeviceCount]")) or 1
    if devCount < 1 then devCount = 1 end

    local devices = {}
    for i = 1, devCount do
        local d = getDeviceInfo(i)
        if d.dev ~= "" and d.ww > 0 and d.wh > 0 then
            table.insert(devices, d)
        end
    end

    local dispCount = tonumber(SKIN:ReplaceVariables("[$DisplayCount]")) or 1
    if dispCount < 1 then dispCount = 1 end
    local displays = {}
    for i = 1, dispCount do
        displays[i] = getDisplayInfo(i)
    end

    -- 1. Primary explicit default
    if (targetFriendly == "" or targetFriendly:lower() == "primary") and (fallbackDev == "" or fallbackDev:lower() == "\\\\.\\display1") then
        return displays[1]
    end

    -- 2. Match by Windows display device name (e.g. \\.\DISPLAY2)
    if fallbackDev ~= "" then
        local devNeedle = fallbackDev:lower()
        for _, d in ipairs(devices) do
            if d.dev:lower() == devNeedle then
                return d
            end
        end
    end

    -- 3. Match by MonitorFriendlyName against [$Display<i>Name]
    if targetFriendly ~= "" and targetFriendly:lower() ~= "primary" then
        local needle = targetFriendly:lower()
        for _, d in ipairs(displays) do
            if d.name:lower():find(needle, 1, true) then
                return d
            end
        end
    end

    -- 4. Target monitor missing
    if hideWhenMissing then
        return nil
    end
    return displays[1]
end

function Align()
    local disp = findTargetDisplay()
    if not disp then
        SKIN:Bang("!Hide")
        return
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

    local zoomStr = (zoom >= 0.999) and "1" or string.format("%.3f", zoom)

    setVar("SkinHeight", tostring(skinH))
    SKIN:Bang("!SetZoomFactor", zoomStr)
    SKIN:Bang("!UpdateMeter", "MeterBackground")
    SKIN:Bang("!Move", tostring(targetX), tostring(targetY))
    SKIN:Bang("!KeepOnScreen", "0")
    SKIN:Bang("!SnapEdges", "0")
    SKIN:Bang("!ZPos", "0")
    SKIN:Bang("!Show")
    SKIN:Bang("!Draggable", "0")
    SKIN:Bang("!Redraw")
end

function AlignSettings()
    local disp = findTargetDisplay() or getDisplayInfo(1)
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

    SKIN:Bang("!Move", tostring(targetX), tostring(targetY))
    SKIN:Bang("!ZPos", "0")
    SKIN:Bang("!Show")
    SKIN:Bang("!Redraw")
end