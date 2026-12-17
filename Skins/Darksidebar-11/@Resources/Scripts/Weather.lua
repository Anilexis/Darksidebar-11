-- Weather.lua for Darksidebar-11 (v2.0.0 - Rainmeter 5.0 Native)
-- Uses native WebParser JsonPointer measures, SKIN:SetVariable batching, and SKIN:WriteTextFile (UTF-8)

local cachePath = ""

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
        SKIN:SetVariable(vars)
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

function Initialize()
    cachePath = SKIN:GetVariable("@") .. "Cache\\weather-data.inc"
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

    local windDir = GetWindDirection(rawWindDir, lang)
    local desc = GetWmoDescription(rawCode, lang)
    local descDisplay = WrapDescription(desc)
    local icon = GetWeatherIcon(rawCode)
    local timeStr = os.date("%H:%M")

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
Weather.Parse = Parse
