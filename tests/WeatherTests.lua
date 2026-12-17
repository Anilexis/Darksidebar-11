-- WeatherTests.lua
-- Unit tests for Weather.lua (v2.0.0 - Rainmeter 5.0 JsonPointer, WrapDescription, UTF-8)

local skinVariables = {
    ["@"] = "./Skins/Darksidebar-11/@Resources/",
    ["Language"] = "Russian",
    ["WeatherTempUnit"] = "C"
}

local measureValues = {
    MeasureWeatherTemp = "-11.4",
    MeasureWeatherApparent = "-17.6",
    MeasureWeatherHumidity = "69",
    MeasureWeatherCode = "71",
    MeasureWeatherWindSpeed = "6.1",
    MeasureWeatherWindDir = "225",
    MeasureWeatherD1Code = "71",
    MeasureWeatherD1Min = "-14.2",
    MeasureWeatherD1Max = "-9.8",
    MeasureWeatherD2Code = "73",
    MeasureWeatherD2Min = "-12.1",
    MeasureWeatherD2Max = "-8.0",
    MeasureWeatherD3Code = "3",
    MeasureWeatherD3Min = "-8.4",
    MeasureWeatherD3Max = "-5.1"
}

local writtenFiles = {}
local bangs = {}

SKIN = {
    GetVariable = function(self, k, def)
        if skinVariables[k] ~= nil then return skinVariables[k] end
        return def
    end,
    SetVariable = function(self, tbl, val)
        if type(tbl) == "table" then
            for k, v in pairs(tbl) do skinVariables[k] = tostring(v) end
        else
            skinVariables[tbl] = tostring(val)
        end
    end,
    GetMeasure = function(self, name)
        if measureValues[name] == nil then return nil end
        return {
            GetStringValue = function() return measureValues[name] end
        }
    end,
    WriteTextFile = function(self, path, content, enc)
        writtenFiles[path] = { content = content, enc = enc }
        return true
    end,
    Bang = function(self, ...)
        table.insert(bangs, { ... })
    end
}

dofile("Skins/Darksidebar-11/@Resources/Scripts/Weather.lua")

local testCount = 0
local function assert_eq(actual, expected, msg)
    testCount = testCount + 1
    if actual ~= expected then
        error(string.format("ASSERTION FAILED: %s | Expected: %s, got: %s", msg or "", tostring(expected), tostring(actual)))
    end
end

print("Running Weather.lua v2.0.0 Unit Tests...")

-- 1. WrapDescription tests (1 word, 2 words, 3+ words)
assert_eq(Weather.WrapDescription(""), "", "empty description")
assert_eq(Weather.WrapDescription("пасмурно"), "пасмурно", "1-word Russian description stays single line")
assert_eq(Weather.WrapDescription("overcast"), "overcast", "1-word English description stays single line")
assert_eq(Weather.WrapDescription("небольшой снег"), "небольшой\nснег", "2-word Russian description wraps across 2 lines")
assert_eq(Weather.WrapDescription("перем. облачность"), "перем.\nоблачность", "2-word Russian abbreviated description wraps")
assert_eq(Weather.WrapDescription("partly cloudy"), "partly\ncloudy", "2-word English description wraps across 2 lines")
assert_eq(Weather.WrapDescription("гроза с градом"), "гроза\nс градом", "3-word Russian description splits balanced")
assert_eq(Weather.WrapDescription("thunder & hail"), "thunder &\nhail", "3-word English description splits balanced")

-- 2. WMO descriptions & icons
assert_eq(Weather.GetWmoDescription(3, "Russian"), "пасмурно", "WMO 3 RU")
assert_eq(Weather.GetWmoDescription(71, "Russian"), "небольшой снег", "WMO 71 RU")
assert_eq(Weather.GetWmoDescription(2, "English"), "partly cloudy", "WMO 2 EN")
assert_eq(Weather.GetWeatherIcon(0), "sun", "icon sun")
assert_eq(Weather.GetWeatherIcon(2), "cloud_sun", "icon cloud_sun")
assert_eq(Weather.GetWeatherIcon(71), "snow", "icon snow")
assert_eq(Weather.GetWindDirection(225, "Russian"), "юго-запад", "wind dir SW RU")
assert_eq(Weather.GetWindDirection(225, "English"), "SW", "wind dir SW EN")

-- 3. Parse() with JsonPointer measures
Initialize()
Parse()
assert_eq(skinVariables["WeatherTemp"], "-11", "parsed current temp")
assert_eq(skinVariables["WeatherApparent"], "-18", "parsed apparent temp")
assert_eq(skinVariables["WeatherHumidity"], "69", "parsed humidity")
assert_eq(skinVariables["WeatherDesc"], "небольшой снег", "unwrapped WeatherDesc for tooltip")
assert_eq(skinVariables["WeatherDescDisplay"], "небольшой\nснег", "wrapped WeatherDescDisplay for card")
assert_eq(skinVariables["WeatherIcon"], "snow", "parsed icon")
assert_eq(skinVariables["WeatherDay1Name"], "Сегодня", "day 1 name RU")
assert_eq(skinVariables["WeatherDay1Min"], "-14", "day 1 min")
assert_eq(skinVariables["WeatherDay1Max"], "-10", "day 1 max")

local cacheFile = writtenFiles["./Skins/Darksidebar-11/@Resources/Cache\\weather-data.inc"]
assert_eq(cacheFile ~= nil, true, "cache file written via SKIN:WriteTextFile")
assert_eq(cacheFile.enc, "UTF-8", "cache file written in UTF-8")
assert_eq(cacheFile.content:find("WeatherDescDisplay=небольшой#CRLF#снег", 1, true) ~= nil, true, "cache file stores #CRLF# for wrapped description")

print(string.format("All %d Weather.lua assertions PASSED successfully!", testCount))
