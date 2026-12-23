-- Weather.lua for Darksidebar-11 (v2.0.0 - Rainmeter 5.0 Native)
-- Uses native WebParser JsonPointer measures, SKIN:SetVariable, and SKIN:WriteTextFile (UTF-8)

Weather = Weather or {}

local RETRY_BASE_SEC = 30
local RETRY_MAX_SEC = 300
local WAKE_DELAY_SEC = 15
local STARTUP_WATCHDOG_SEC = 90
local STALE_WATCHDOG_SEC = 1200
local REFETCH_COOLDOWN_SEC = 60

local cachePath = ""
local lastSuccessTime = 0
local lastRefetchTime = 0
local nextScheduledFetch = 0
local retryCount = 0
local lastSavedDate = ""
local lastSavedTime = ""
local lastCheckedDate = ""
local isManualRefreshing = false

local function getNow()
    if Weather._now then return Weather._now() end
    return os.time()
end

local function getDate(fmt)
    if Weather._date then return Weather._date(fmt) end
    return os.date(fmt)
end

local function GetWmoDescription(code, lang)
    code = math.floor(tonumber(code) or 0)
    if lang == "English" then
        if code == 0 then return "clear"
        elseif code == 1 then return "mainly clear"
        elseif code == 2 then return "partly cloudy"
        elseif code == 3 then return "overcast"
        elseif code == 45 or code == 48 then return "fog"
        elseif code == 51 then return "light drizzle"
        elseif code == 53 then return "moderate drizzle"
        elseif code == 55 then return "dense drizzle"
        elseif code == 61 then return "slight rain"
        elseif code == 63 then return "rain"
        elseif code == 65 then return "heavy rain"
        elseif code == 71 then return "slight snow"
        elseif code == 73 then return "snowfall"
        elseif code == 75 then return "heavy snow"
        elseif code == 77 then return "snow grains"
        elseif code == 80 then return "rain showers"
        elseif code == 81 then return "showers"
        elseif code == 82 then return "violent showers"
        elseif code == 85 then return "snow showers"
        elseif code == 86 then return "blizzard"
        elseif code == 95 then return "thunderstorm"
        elseif code == 96 then return "thunder & hail"
        elseif code == 99 then return "heavy storm"
        else return "cloudy" end
    else
        if code == 0 then return "ясно"
        elseif code == 1 then return "преим. ясно"
        elseif code == 2 then return "перем. облачность"
        elseif code == 3 then return "пасмурно"
        elseif code == 45 or code == 48 then return "туман"
        elseif code == 51 then return "легкая морось"
        elseif code == 53 then return "умеренная морось"
        elseif code == 55 then return "плотная морось"
        elseif code == 61 then return "небольшой дождь"
        elseif code == 63 then return "дождь"
        elseif code == 65 then return "сильный дождь"
        elseif code == 71 then return "небольшой снег"
        elseif code == 73 then return "снегопад"
        elseif code == 75 then return "сильный снегопад"
        elseif code == 77 then return "снежные зерна"
        elseif code == 80 then return "кратковр. дождь"
        elseif code == 81 then return "ливень"
        elseif code == 82 then return "сильный ливень"
        elseif code == 85 then return "кратковр. снег"
        elseif code == 86 then return "метель"
        elseif code == 95 then return "гроза"
        elseif code == 96 then return "гроза с градом"
        elseif code == 99 then return "сильная гроза"
        else return "облачно" end
    end
end

local function WrapDescription(desc)
    if not desc or desc == "" then return "" end
    local words = {}
    for w in desc:gmatch("%S+") do
        table.insert(words, w)
    end
    if #words <= 1 then
        return desc
    elseif #words == 2 then
        return words[1] .. "\n" .. words[2]
    end
    -- Split 3+ words into 2 balanced lines
    local bestIdx = 1
    local bestDiff = math.huge
    for i = 1, #words - 1 do
        local l1 = table.concat(words, " ", 1, i)
        local l2 = table.concat(words, " ", i + 1, #words)
        local diff = math.abs(#l1 - #l2)
        if diff < bestDiff then
            bestDiff = diff
            bestIdx = i
        end
    end
    return table.concat(words, " ", 1, bestIdx) .. "\n" .. table.concat(words, " ", bestIdx + 1, #words)
end

local function GetWeatherIcon(code)
    code = math.floor(tonumber(code) or 0)
    if code == 0 or code == 1 then return "sun"
    elseif code == 2 then return "cloud_sun"
    elseif code == 3 then return "cloud"
    elseif code == 45 or code == 48 then return "fog"
    elseif (code >= 51 and code <= 67) or (code >= 80 and code <= 82) then return "rain"
    elseif (code >= 71 and code <= 77) or (code >= 85 and code <= 86) then return "snow"
    elseif code >= 95 and code <= 99 then return "thunder"
    else return "cloud" end
end

local function GetWindDirection(deg, lang)
    local dirsRu = { "север", "северо-восток", "восток", "юго-восток", "юг", "юго-запад", "запад", "северо-запад" }
    local dirsEn = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
    local dirs = (lang == "English") and dirsEn or dirsRu
    local val = tonumber(deg) or 0
    local idx = math.floor((val + 22.5) / 45) % 8
    return dirs[idx + 1]
end

local function readMeasureNumber(name)
    local m = SKIN:GetMeasure(name)
    if not m then return nil end
    local s = m:GetStringValue()
    if not s or s == "" then return nil end
    return tonumber(s)
end

local function applyVariables(vars)
    if SKIN.SetVariable then
        for k, v in pairs(vars) do
            SKIN:SetVariable(k, tostring(v))
        end
    else
        for k, v in pairs(vars) do
            SKIN:Bang("!SetVariable", k, tostring(v))
        end
    end
end

local function writeCacheFile(path, content)
    if SKIN.WriteTextFile then
        SKIN:WriteTextFile(path, content, "UTF-8")
    else
        local f = io.open(path, "w")
        if f then
            f:write(content)
            f:close()
        end
    end
end

local function FormatUpdatedLabel(savedDate, savedTime, todayDate)
    if not savedTime or savedTime == "" or savedTime == "--" then
        return "--"
    end
    if savedDate and savedDate ~= "" and savedDate ~= todayDate then
        local _, m, d = savedDate:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
        if m and d then
            return string.format("%s.%s %s", d, m, savedTime)
        end
    end
    return savedTime
end

local function syncUpdatedLabel(redrawOnChange)
    if isManualRefreshing then return end
    local todayDate = getDate("%Y-%m-%d")
    local label = FormatUpdatedLabel(lastSavedDate, lastSavedTime, todayDate)
    if lastCheckedDate ~= todayDate or SKIN:GetVariable("WeatherLastUpdated", "") ~= label then
        lastCheckedDate = todayDate
        applyVariables({ WeatherLastUpdated = label })
        if redrawOnChange then
            SKIN:Bang("!UpdateMeter", "MeterWeatherUpdated")
            SKIN:Bang("!Redraw")
        end
    end
end

local function triggerRefetch(now)
    nextScheduledFetch = 0
    lastRefetchTime = now
    SKIN:Bang("!WebParser:Refetch", "MeasureWeatherParent")
    SKIN:Bang("!UpdateMeasure", "MeasureWeatherParent")
end

function Initialize()
    cachePath = SKIN:GetVariable("@") .. "Cache\\weather-data.inc"
    lastSuccessTime = 0
    lastRefetchTime = getNow()
    nextScheduledFetch = 0
    retryCount = 0
    isManualRefreshing = false

    lastSavedDate = SKIN:GetVariable("WeatherLastUpdatedDate", "")
    lastSavedTime = SKIN:GetVariable("WeatherLastUpdatedTime", "")
    if lastSavedTime == "" then
        lastSavedTime = SKIN:GetVariable("WeatherLastUpdated", "")
    end
    lastCheckedDate = ""
    syncUpdatedLabel(false)
end

function OnFetchError(reason)
    local now = getNow()
    retryCount = retryCount + 1
    local delay = math.min(RETRY_BASE_SEC * (2 ^ (retryCount - 1)), RETRY_MAX_SEC)
    nextScheduledFetch = now + delay
    lastRefetchTime = now
    if isManualRefreshing then
        isManualRefreshing = false
        lastCheckedDate = ""
        syncUpdatedLabel(true)
    end
end

function OnWake()
    local now = getNow()
    retryCount = 0
    nextScheduledFetch = now + WAKE_DELAY_SEC
    lastRefetchTime = now
end

function RefreshNow()
    isManualRefreshing = true
    retryCount = 0
    applyVariables({ WeatherLastUpdated = "..." })
    SKIN:Bang("!UpdateMeter", "MeterWeatherUpdated")
    SKIN:Bang("!Redraw")
    triggerRefetch(getNow())
end

function Update()
    local now = getNow()
    syncUpdatedLabel(true)

    if nextScheduledFetch > 0 then
        if now >= nextScheduledFetch then
            triggerRefetch(now)
        end
        return
    end

    if lastSuccessTime == 0 then
        local waitSec = math.min(STARTUP_WATCHDOG_SEC * (2 ^ retryCount), RETRY_MAX_SEC)
        if (now - lastRefetchTime) >= waitSec then
            retryCount = retryCount + 1
            triggerRefetch(now)
        end
        return
    end

    if (now - lastSuccessTime) >= STALE_WATCHDOG_SEC then
        local waitSec = math.min(REFETCH_COOLDOWN_SEC * (2 ^ retryCount), RETRY_MAX_SEC)
        if (now - lastRefetchTime) >= waitSec then
            retryCount = retryCount + 1
            triggerRefetch(now)
        end
    end
end

function Parse()
    local rawCurTemp = readMeasureNumber("MeasureWeatherTemp")
    local rawAppTemp = readMeasureNumber("MeasureWeatherApparent")
    local rawHumidity = readMeasureNumber("MeasureWeatherHumidity")
    local rawCode = readMeasureNumber("MeasureWeatherCode")
    local rawWindSpeed = readMeasureNumber("MeasureWeatherWindSpeed")
    local rawWindDir = readMeasureNumber("MeasureWeatherWindDir")

    local rawD1Code = readMeasureNumber("MeasureWeatherD1Code")
    local rawD1Min = readMeasureNumber("MeasureWeatherD1Min")
    local rawD1Max = readMeasureNumber("MeasureWeatherD1Max")
    local rawD2Code = readMeasureNumber("MeasureWeatherD2Code")
    local rawD2Min = readMeasureNumber("MeasureWeatherD2Min")
    local rawD2Max = readMeasureNumber("MeasureWeatherD2Max")
    local rawD3Code = readMeasureNumber("MeasureWeatherD3Code")
    local rawD3Min = readMeasureNumber("MeasureWeatherD3Min")
    local rawD3Max = readMeasureNumber("MeasureWeatherD3Max")

    if not rawCurTemp or not rawCode or not rawD1Min or not rawD1Max then
        OnFetchError("incomplete")
        return
    end

    local lang = SKIN:GetVariable("Language", "Russian")
    local tempUnit = SKIN:GetVariable("WeatherTempUnit", "C")

    local function toTemp(val)
        local n = tonumber(val) or 0
        if tempUnit == "F" then
            return math.floor(n * 9 / 5 + 32 + 0.5)
        end
        return math.floor(n + 0.5)
    end

    local curTemp = toTemp(rawCurTemp)
    local appTemp = toTemp(rawAppTemp or rawCurTemp)
    local humidity = math.floor((tonumber(rawHumidity) or 0) + 0.5)

    local windSpeed
    local windUnit
    if tempUnit == "F" then
        windSpeed = string.format("%.1f", (tonumber(rawWindSpeed) or 0) * 2.237)
        windUnit = "mph"
    else
        windSpeed = string.format("%.1f", tonumber(rawWindSpeed) or 0)
        windUnit = (lang == "English") and "m/s" or "м/с"
    end

    local now = getNow()
    lastSuccessTime = now
    lastRefetchTime = now
    nextScheduledFetch = 0
    retryCount = 0
    isManualRefreshing = false

    local windDir = GetWindDirection(rawWindDir, lang)
    local desc = GetWmoDescription(rawCode, lang)
    local descDisplay = WrapDescription(desc)
    local icon = GetWeatherIcon(rawCode)
    local todayDate = getDate("%Y-%m-%d")
    local timeStr = getDate("%H:%M")

    lastSavedDate = todayDate
    lastSavedTime = timeStr
    lastCheckedDate = todayDate

    local d1Min = toTemp(rawD1Min)
    local d1Max = toTemp(rawD1Max)
    local d1Desc = GetWmoDescription(rawD1Code, lang)

    local d2Min = toTemp(rawD2Min)
    local d2Max = toTemp(rawD2Max)
    local d2Desc = GetWmoDescription(rawD2Code, lang)

    local d3Min = toTemp(rawD3Min)
    local d3Max = toTemp(rawD3Max)
    local d3Desc = GetWmoDescription(rawD3Code, lang)

    local day1Name = (lang == "English") and "Today" or "Сегодня"
    local day2Name = (lang == "English") and "Tomorrow" or "Завтра"
    local day3Name = (lang == "English") and "Day after" or "Послезавтра"

    applyVariables({
        WeatherTemp = tostring(curTemp),
        WeatherApparent = tostring(appTemp),
        WeatherHumidity = tostring(humidity),
        WeatherWindSpeed = windSpeed,
        WeatherWindUnit = windUnit,
        WeatherWindDir = windDir,
        WeatherDesc = desc,
        WeatherDescDisplay = descDisplay,
        WeatherIcon = icon,
        WeatherLastUpdated = timeStr,
        WeatherLastUpdatedDate = todayDate,
        WeatherLastUpdatedTime = timeStr,
        WeatherDay1Name = day1Name,
        WeatherDay1Min = tostring(d1Min),
        WeatherDay1Max = tostring(d1Max),
        WeatherDay1Desc = d1Desc,
        WeatherDay2Name = day2Name,
        WeatherDay2Min = tostring(d2Min),
        WeatherDay2Max = tostring(d2Max),
        WeatherDay2Desc = d2Desc,
        WeatherDay3Name = day3Name,
        WeatherDay3Min = tostring(d3Min),
        WeatherDay3Max = tostring(d3Max),
        WeatherDay3Desc = d3Desc
    })

    SKIN:Bang("!UpdateMeterGroup", "WeatherGroup")
    SKIN:Bang("!Redraw")

    -- Persist to UTF-8 cache file for instant rendering on next launch (WITHOUT WeatherCity)
    if cachePath and cachePath ~= "" then
        local descIni = descDisplay:gsub("\n", "#CRLF#")
        local lines = {
            "[Variables]",
            "WeatherTemp=" .. curTemp,
            "WeatherApparent=" .. appTemp,
            "WeatherHumidity=" .. humidity,
            "WeatherWindSpeed=" .. windSpeed,
            "WeatherWindUnit=" .. windUnit,
            "WeatherWindDir=" .. windDir,
            "WeatherDesc=" .. desc,
            "WeatherDescDisplay=" .. descIni,
            "WeatherIcon=" .. icon,
            "WeatherLastUpdated=" .. timeStr,
            "WeatherLastUpdatedDate=" .. todayDate,
            "WeatherLastUpdatedTime=" .. timeStr,
            "WeatherStatus=Ok",
            "",
            "WeatherDay1Name=" .. day1Name,
            "WeatherDay1Min=" .. d1Min,
            "WeatherDay1Max=" .. d1Max,
            "WeatherDay1Desc=" .. d1Desc,
            "",
            "WeatherDay2Name=" .. day2Name,
            "WeatherDay2Min=" .. d2Min,
            "WeatherDay2Max=" .. d2Max,
            "WeatherDay2Desc=" .. d2Desc,
            "",
            "WeatherDay3Name=" .. day3Name,
            "WeatherDay3Min=" .. d3Min,
            "WeatherDay3Max=" .. d3Max,
            "WeatherDay3Desc=" .. d3Desc,
            ""
        }
        writeCacheFile(cachePath, table.concat(lines, "\n"))
    end
end

Weather = Weather or {}
Weather.WrapDescription = WrapDescription
Weather.GetWmoDescription = GetWmoDescription
Weather.GetWeatherIcon = GetWeatherIcon
Weather.GetWindDirection = GetWindDirection
Weather.FormatUpdatedLabel = FormatUpdatedLabel
Weather.Initialize = Initialize
Weather.OnFetchError = OnFetchError
Weather.OnWake = OnWake
Weather.RefreshNow = RefreshNow
Weather.Update = Update
Weather.Parse = Parse
