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
    SetVariable = function(self, ...)
        local args = { ... }
        if type(args[1]) == "table" then
            -- Rainmeter 5.0 LuaBindingSkin.cpp accepts varargs of 2-element 1-indexed arrays: {name, value}
            -- Key-value hash tables are ignored by Rainmeter 5.0 (lua_rawgeti(L, i, 1) is nil).
            for _, pair in ipairs(args) do
                if type(pair) == "table" and type(pair[1]) == "string" and pair[2] ~= nil then
                    skinVariables[pair[1]] = tostring(pair[2])
                end
            end
        elseif type(args[1]) == "string" and args[2] ~= nil then
            skinVariables[args[1]] = tostring(args[2])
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

local fakeNow = 1000000
local fakeDate = "2026-12-23"
local fakeTime = "21:35"

Weather = Weather or {}
Weather._now = function() return fakeNow end
Weather._date = function(fmt)
    if fmt == "%Y-%m-%d" then return fakeDate end
    if fmt == "%H:%M" then return fakeTime end
    return os.date(fmt)
end

dofile("Skins/Darksidebar-11/@Resources/Scripts/Weather.lua")

local function countRefetchBangs()
    local c = 0
    for _, b in ipairs(bangs) do
        if b[1] == "!WebParser:Refetch" and b[2] == "MeasureWeatherParent" then
            c = c + 1
        end
    end
    return c
end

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
assert_eq(cacheFile.content:find("WeatherLastUpdatedDate=2026-12-23", 1, true) ~= nil, true, "cache file stores WeatherLastUpdatedDate")
assert_eq(cacheFile.content:find("WeatherLastUpdatedTime=21:35", 1, true) ~= nil, true, "cache file stores WeatherLastUpdatedTime")

-- 4. FormatUpdatedLabel tests
assert_eq(Weather.FormatUpdatedLabel("2026-12-23", "21:35", "2026-12-23"), "21:35", "same day keeps HH:MM")
assert_eq(Weather.FormatUpdatedLabel("2026-12-20", "21:35", "2026-12-23"), "20.12 21:35", "previous day shows DD.MM HH:MM")
assert_eq(Weather.FormatUpdatedLabel("", "21:35", "2026-12-23"), "21:35", "missing date keeps HH:MM")
assert_eq(Weather.FormatUpdatedLabel("2026-12-20", "--", "2026-12-23"), "--", "placeholder stays --")

-- 5. OnFetchError exponential backoff & reset on Parse()
fakeNow = 1000000
Initialize()
bangs = {}
OnFetchError("connect") -- retry 1 -> +30s
fakeNow = 1000029
Update()
assert_eq(countRefetchBangs(), 0, "no refetch before 30s backoff")
fakeNow = 1000030
Update()
assert_eq(countRefetchBangs(), 1, "refetch fires at 30s")

OnFetchError("connect") -- retry 2 -> +60s
fakeNow = 1000089
Update()
assert_eq(countRefetchBangs(), 1, "no refetch before 60s backoff")
fakeNow = 1000090
Update()
assert_eq(countRefetchBangs(), 2, "refetch fires at 60s")

OnFetchError("connect") -- retry 3 -> +120s
OnFetchError("connect") -- retry 4 -> +240s
OnFetchError("connect") -- retry 5 -> capped at +300s
fakeNow = 1000389
Update()
assert_eq(countRefetchBangs(), 2, "no refetch before 300s cap")
fakeNow = 1000390
Update()
assert_eq(countRefetchBangs(), 3, "refetch fires at 300s cap")

-- Parse() resets backoff
Parse()
OnFetchError("connect") -- should be back to 30s
fakeNow = 1000419
Update()
assert_eq(countRefetchBangs(), 3, "no refetch before reset 30s")
fakeNow = 1000420
Update()
assert_eq(countRefetchBangs(), 4, "backoff reset to 30s after Parse()")

-- 6. OnWake() delayed refetch (15s)
bangs = {}
fakeNow = 1001000
OnWake()
fakeNow = 1001014
Update()
assert_eq(countRefetchBangs(), 0, "no wake refetch before 15s")
fakeNow = 1001015
Update()
assert_eq(countRefetchBangs(), 1, "wake refetch fires at 15s")

-- 7. RefreshNow() immediate refetch + visual feedback & error restore
bangs = {}
fakeDate = "2026-12-23"
fakeTime = "21:35"
Parse()
bangs = {}
RefreshNow()
assert_eq(skinVariables["WeatherLastUpdated"], "...", "RefreshNow sets pending '...' label")
assert_eq(countRefetchBangs(), 1, "RefreshNow triggers immediate refetch")

OnFetchError("connect")
assert_eq(skinVariables["WeatherLastUpdated"], "21:35", "OnFetchError restores cached label after manual RefreshNow")

bangs = {}
fakeTime = "22:15"
RefreshNow()
assert_eq(skinVariables["WeatherLastUpdated"], "...", "RefreshNow sets pending '...' before Parse")
Parse()
assert_eq(skinVariables["WeatherLastUpdated"], "22:15", "Parse updates WeatherLastUpdated after RefreshNow")

-- 8. Startup watchdog (90s) and runtime stale watchdog (1200s)
fakeNow = 2000000
Initialize()
bangs = {}
fakeNow = 2000089
Update()
assert_eq(countRefetchBangs(), 0, "startup watchdog does not fire before 90s")
fakeNow = 2000090
Update()
assert_eq(countRefetchBangs(), 1, "startup watchdog fires at 90s")

Parse() -- sets lastSuccessTime = 2000090
bangs = {}
fakeNow = 2001289
Update()
assert_eq(countRefetchBangs(), 0, "stale watchdog does not fire before 1200s")
fakeNow = 2001290
Update()
assert_eq(countRefetchBangs(), 1, "stale watchdog fires at 1200s")

-- 9. Incomplete Parse() schedules retry instead of silent return
bangs = {}
local savedTemp = measureValues.MeasureWeatherTemp
measureValues.MeasureWeatherTemp = nil
fakeNow = 3000000
Parse()
measureValues.MeasureWeatherTemp = savedTemp
fakeNow = 3000030
Update()
assert_eq(countRefetchBangs(), 1, "incomplete Parse() schedules 30s retry")

print(string.format("All %d Weather.lua assertions PASSED successfully!", testCount))
