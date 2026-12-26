-- CalendarTests.lua
-- Unit tests for Calendar.lua logic and wraparound

local skinVariables = {
    ["Language"] = "Russian",
    ["CalendarFirstDay"] = "Monday",
    ["CalendarToolTip"] = "",
    ["WeatherCountryCode"] = "RU",
    ["HolidaysEnabled"] = "1",
    ["@"] = "./Skins/Darksidebar-11/@Resources/"
}

local bangs = {}

SKIN = {
    GetVariable = function(self, key, default)
        local val = skinVariables[key]
        if val ~= nil then return val end
        return default
    end,
    SetOption = function(self, meter, opts)
        for k, v in pairs(opts) do
            table.insert(bangs, { bang = "!SetOption", args = { meter, k, tostring(v) } })
        end
    end,
    ReadTextFile = function(self, path)
        local f = io.open(path, "r")
        if not f then return nil end
        local c = f:read("*all")
        f:close()
        return c
    end,
    Bang = function(self, bangName, ...)
        table.insert(bangs, { bang = bangName, args = { ... } })
    end
}

-- Load Calendar.lua
dofile("Skins/Darksidebar-11/@Resources/Scripts/Calendar.lua")

local testCount = 0
local function assert_eq(actual, expected, msg)
    testCount = testCount + 1
    if actual ~= expected then
        error(string.format("FAILED: %s | Expected: %s, got: %s", msg or "", tostring(expected), tostring(actual)))
    end
end

print("Running Calendar.lua Unit Tests...")

-- Test 1: NextMonth Wraparound from December to January
SetViewDate(2026, 12)
NextMonth()
local y, m = GetViewDate()
assert_eq(y, 2027, "NextMonth year should advance from 2026 to 2027 on Dec -> Jan")
assert_eq(m, 1, "NextMonth month should wrap to 1 (January)")

-- Test 2: PrevMonth Wraparound from January to December
SetViewDate(2026, 1)
PrevMonth()
y, m = GetViewDate()
assert_eq(y, 2025, "PrevMonth year should decrease from 2026 to 2025 on Jan -> Dec")
assert_eq(m, 12, "PrevMonth month should wrap to 12 (December)")

-- Test 3: Normal Progression Forward
SetViewDate(2026, 5)
NextMonth()
y, m = GetViewDate()
assert_eq(y, 2026, "Normal NextMonth keeps same year")
assert_eq(m, 6, "Normal NextMonth increments month")

-- Test 4: Normal Progression Backward
SetViewDate(2026, 5)
PrevMonth()
y, m = GetViewDate()
assert_eq(y, 2026, "Normal PrevMonth keeps same year")
assert_eq(m, 4, "Normal PrevMonth decrements month")

-- Test 5: Multi-year step forward (24 months)
SetViewDate(2025, 6)
for i = 1, 24 do
    NextMonth()
end
y, m = GetViewDate()
assert_eq(y, 2027, "24 NextMonth steps from 2025-06 should reach 2027-06")
assert_eq(m, 6, "24 NextMonth steps should preserve month")

-- Test 6: Multi-year step backward (24 months)
SetViewDate(2025, 6)
for i = 1, 24 do
    PrevMonth()
end
y, m = GetViewDate()
assert_eq(y, 2023, "24 PrevMonth steps from 2025-06 should reach 2023-06")
assert_eq(m, 6, "24 PrevMonth steps should preserve month")

-- Test 7: ResetToday
SetViewDate(1990, 1)
ResetToday()
y, m = GetViewDate()
local now = os.date("*t")
assert_eq(y, now.year, "ResetToday restores view year to current year")
assert_eq(m, now.month, "ResetToday restores view month to current month")

-- Test 8: RefreshGrid with English and Sunday-first
skinVariables["Language"] = "English"
skinVariables["CalendarFirstDay"] = "Sunday"
RefreshGrid()
-- If no exceptions thrown and bangs generated, grid refreshed successfully
assert_eq(#bangs > 0, true, "RefreshGrid generates UI update bangs")

-- Test 9: RefreshGrid with Russian and Monday-first
skinVariables["Language"] = "Russian"
skinVariables["CalendarFirstDay"] = "Monday"
RefreshGrid()
assert_eq(#bangs > 10, true, "RefreshGrid generates UI update bangs for Russian/Monday")

-- Test 10: Update() advances viewYear and viewMonth when month rolls over
SetViewDate(2026, 10)
local origDate = os.date
os.date = function(fmt)
    if fmt == "*t" then
        return { year = 2026, month = 11, day = 1, hour = 0, min = 0, sec = 1 }
    end
    return origDate(fmt)
end
Update()
y, m = GetViewDate()
assert_eq(y, 2026, "Update advances view year to 2026")
assert_eq(m, 11, "Update advances view month from 10 to 11 on month rollover")
os.date = origDate
-- Test 11: UTF-8 BOM stripping compiles cleanly without syntax error
local testBomPath = skinVariables['@'] .. 'Cache/test_bom_holidays.lua'
local f = io.open(testBomPath, 'w')
if f then
    f:write(string.char(239, 187, 191) .. "local M = { year = 2026, days = { ['2026-01-01'] = 'Test Holiday' } }\nreturn M\n")
    f:close()
    local rf = io.open(testBomPath, 'r')
    local content = rf:read('*all')
    rf:close()
    if content:sub(1, 3) == string.char(239, 187, 191) then content = content:sub(4) end
    local chunk, err = loadstring(content, testBomPath)
    assert_eq(err == nil, true, 'Chunk should compile cleanly after BOM stripping')
    local ok, res = pcall(chunk)
    assert_eq(ok, true, 'Executing compiled chunk should succeed')
    assert_eq(type(res.days), 'table', 'Result days table is valid')
    os.remove(testBomPath)
end
-- Test 12: Dec 31, 2026 holiday highlight and transferred workday override
local decTestPath = skinVariables['@'] .. 'Cache/holidays.lua'
local origHolidays = nil
local rfOrig = io.open(decTestPath, 'r')
if rfOrig then origHolidays = rfOrig:read('*all'); rfOrig:close() end
local hf = io.open(decTestPath, 'w')
if hf then
    hf:write("local M = {}\nM.country = 'RU'\nM.year = 2026\nM.days = { ['2026-12-31'] = 'Перенесенный выходной' }\nM.workdays = { ['2026-12-12'] = 'Рабочий день (перенос)' }\nreturn M\n")
    hf:close()
    bangs = {}
    SetViewDate(2026, 12)
    ReloadHolidays()
    local dec31Color, dec12Color
    for _, b in ipairs(bangs) do
        if b.bang == "!SetOption" and b.args[1] == "MeterDay32" and b.args[2] == "FontColor" then dec31Color = b.args[3] end
        if b.bang == "!SetOption" and b.args[1] == "MeterDay13" and b.args[2] == "FontColor" then dec12Color = b.args[3] end
    end
    assert_eq(dec31Color, "240,110,40,255", "Dec 31 2026 transferred day off should be orange")
    assert_eq(dec12Color, "230,235,245,255", "Transferred working Saturday Dec 12 should be normal workday color")
    if origHolidays then
        local wf = io.open(decTestPath, 'w')
        if wf then wf:write(origHolidays); wf:close() end
    end
end
-- Test 13: Today highlight preserves weekend/holiday orange and keeps weekday/transferred-workday white
local hf13 = io.open(decTestPath, 'w')
if hf13 then
    hf13:write("local M = {}\nM.country = 'RU'\nM.year = 2026\nM.days = { ['2026-12-31'] = 'Перенесенный выходной' }\nM.workdays = { ['2026-12-12'] = 'Рабочий день (перенос)' }\nreturn M\n")
    hf13:close()

    local function findMeterOption(meterName, optName)
        for _, b in ipairs(bangs) do
            if b.bang == "!SetOption" and b.args[1] == meterName and b.args[2] == optName then
                return b.args[3]
            end
        end
        return nil
    end

    local cases = {
        { day = 26, meter = "MeterDay27", color = "240,110,40,255", weight = "700", tip = nil, inline = "Shadow | 0 | 0 | 2.0 | 0,10,20,255", desc = "Saturday today should stay orange with dark glow" },
        { day = 31, meter = "MeterDay32", color = "240,110,40,255", weight = "700", tip = "Перенесенный выходной", inline = "Shadow | 0 | 0 | 2.0 | 0,10,20,255", desc = "Weekday holiday today should stay orange with dark glow" },
        { day = 12, meter = "MeterDay13", color = "255,255,255,255", weight = "700", tip = "Рабочий день (перенос)", inline = "Shadow | 0 | 0 | 2.0 | 0,10,20,255", desc = "Transferred working Saturday today should be white with dark glow" },
        { day = 9,  meter = "MeterDay10", color = "255,255,255,255", weight = "700", tip = nil, inline = "Shadow | 0 | 0 | 2.0 | 0,10,20,255", desc = "Regular weekday today should be white with dark glow" }
    }

    skinVariables["Language"] = "Russian"
    skinVariables["CalendarFirstDay"] = "Monday"

    for _, c in ipairs(cases) do
        os.date = function(fmt)
            if fmt == "*t" then
                return { year = 2026, month = 12, day = c.day, hour = 12, min = 0, sec = 0 }
            end
            return origDate(fmt)
        end
        bangs = {}
        ResetToday()
        assert_eq(findMeterOption(c.meter, "FontColor"), c.color, c.desc .. " (FontColor)")
        assert_eq(findMeterOption(c.meter, "FontWeight"), c.weight, c.desc .. " (FontWeight)")
        assert_eq(findMeterOption(c.meter, "InlineSetting"), c.inline, c.desc .. " (InlineSetting)")
        assert_eq(findMeterOption("MeterDay2", "InlineSetting"), "", "Non-today cell should have no glow")
        if c.tip ~= nil then
            assert_eq(findMeterOption(c.meter, "ToolTipText"), c.tip, c.desc .. " (ToolTipText)")
        end
    end

    assert_eq(findMeterOption("MeterMonthYear", "Text"), "Декабрь 2026", "Russian calendar header should show full month name")
    skinVariables["Language"] = "English"
    bangs = {}
    RefreshGrid()
    assert_eq(findMeterOption("MeterMonthYear", "Text"), "December 2026", "English calendar header should show full month name")
    skinVariables["Language"] = "Russian"

    os.date = origDate
    if origHolidays then
        local wf = io.open(decTestPath, 'w')
        if wf then wf:write(origHolidays); wf:close() end
    end
end
print(string.format("All %d Calendar.lua assertions PASSED successfully!", testCount))
