-- Calendar.lua for Darksidebar-11 (v2.0.0 - Rainmeter 5.0 Native)
local monthsRu = {
    "Январь", "Февраль", "Март", "Апрель", "Май", "Июнь",
    "Июль", "Август", "Сентябрь", "Октябрь", "Ноябрь", "Декабрь"
}

local monthsEn = {
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December"
}

local headerMeters = {
    "MeterHeaderMon", "MeterHeaderTue", "MeterHeaderWed",
    "MeterHeaderThu", "MeterHeaderFri", "MeterHeaderSat", "MeterHeaderSun"
}
local labelsRuMon = {"Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"}
local labelsRuSun = {"Вс", "Пн", "Вт", "Ср", "Чт", "Пт", "Сб"}
local labelsEnMon = {"Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"}
local labelsEnSun = {"Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"}

local defaultRuHolidays = {
    ["01-01"] = "Новый год", ["01-02"] = "Новогодние каникулы", ["01-03"] = "Новогодние каникулы",
    ["01-04"] = "Новогодние каникулы", ["01-05"] = "Новогодние каникулы", ["01-06"] = "Новогодние каникулы",
    ["01-07"] = "Рождество Христово", ["01-08"] = "Новогодние каникулы",
    ["02-23"] = "День защитника Отечества", ["03-08"] = "Международный женский день",
    ["05-01"] = "Праздник Весны и Труда", ["05-09"] = "День Победы",
    ["06-12"] = "День России", ["11-04"] = "День народного единства"
}

local holidaysData = nil
local workdaysData = nil
local lastLoadedYear = 0
local lastLoadedCountry = ""
local requestedFetch = {}

local function setMeterOptions(meterName, opts)
    for k, v in pairs(opts) do
        SKIN:Bang("!SetOption", meterName, k, tostring(v))
    end
end

local function readText(path)
    if SKIN.ReadTextFile then
        return SKIN:ReadTextFile(path)
    end
    local f = io.open(path, "r")
    if f then
        local c = f:read("*all")
        f:close()
        return c
    end
    return nil
end

local function triggerFetchHolidays(country, year)
    local key = country .. ":" .. tostring(year)
    if requestedFetch[key] then return end
    requestedFetch[key] = true
    SKIN:Bang("!SetOption", "MeasureFetchHolidays", "Parameter",
        string.format('powershell.exe -NoProfile -ExecutionPolicy Bypass -File "#@#Scripts\\fetch-holidays.ps1" -CountryCode "%s" -Year %d', country, year))
    SKIN:Bang("!UpdateMeasure", "MeasureFetchHolidays")
    SKIN:Bang("!RunCommand:Run", "MeasureFetchHolidays")
end

local function loadHolidays(year, allowFetch)
    local enabled = (SKIN:GetVariable("HolidaysEnabled", "1") ~= "0")
    if not enabled then
        holidaysData = nil
        workdaysData = nil
        lastLoadedYear = year
        lastLoadedCountry = ""
        return
    end

    local country = SKIN:GetVariable("WeatherCountryCode", "")
    if country then country = country:upper() else country = "" end

    local resPath = SKIN:GetVariable("@", "")
    local path = resPath .. "Cache/holidays.lua"
    local content = readText(path)
    if content and #content > 0 then
        -- Strip UTF-8 BOM if present (\xEF\xBB\xBF)
        if content:sub(1, 3) == "\239\187\191" then
            content = content:sub(4)
        end
        local chunk = loadstring(content, path)
        if chunk then
            local ok, h = pcall(chunk)
            if ok and type(h) == "table" and type(h.days) == "table" and next(h.days) ~= nil then
                local hYear = tonumber(h.year) or 0
                local hCountry = (type(h.country) == "string") and h.country:upper() or ""
                if hYear == year and (country == "" or hCountry == country) then
                    holidaysData = h.days
                    workdaysData = (type(h.workdays) == "table") and h.workdays or nil
                    lastLoadedYear = hYear
                    lastLoadedCountry = hCountry
                    return
                end
            end
        end
    end

    holidaysData = nil
    workdaysData = nil
    if allowFetch ~= false and country ~= "" then
        triggerFetchHolidays(country, year)
    end
end

function ReloadHolidays()
    loadHolidays(viewYear, false)
    RefreshGrid()
end

local viewYear = 2026
local viewMonth = 10
local todayYear = 2026
local todayMonth = 10
local todayDay = 13

local colCenters = { 26, 58, 89, 120, 151, 182, 214 }
local gridTop = 290
local rowHeight = 17

local function isLeapYear(y)
    return (y % 4 == 0 and y % 100 ~= 0) or (y % 400 == 0)
end

local function getDaysInMonth(y, m)
    if m == 2 then
        return isLeapYear(y) and 29 or 28
    elseif m == 4 or m == 6 or m == 9 or m == 11 then
        return 30
    else
        return 31
    end
end

local function getFirstDayCol(y, m, isMondayFirst)
    local t = {0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4}
    local yAdj = (m < 3) and (y - 1) or y
    local sunBased = (yAdj + math.floor(yAdj/4) - math.floor(yAdj/100) + math.floor(yAdj/400) + t[m] + 1) % 7
    if isMondayFirst then
        return (sunBased + 6) % 7
    else
        return sunBased
    end
end

function Initialize()
    local now = os.date("*t")
    todayYear, todayMonth, todayDay = now.year, now.month, now.day
    viewYear, viewMonth = todayYear, todayMonth
    loadHolidays(viewYear)
    RefreshGrid()
end

function Update()
    local now = os.date("*t")
    if now.day ~= todayDay or now.month ~= todayMonth or now.year ~= todayYear then
        local wasViewingCurrent = (viewYear == todayYear and viewMonth == todayMonth)
        local monthChanged = (now.month ~= todayMonth or now.year ~= todayYear)

        todayYear, todayMonth, todayDay = now.year, now.month, now.day

        if wasViewingCurrent or monthChanged then
            viewYear, viewMonth = todayYear, todayMonth
        end

        loadHolidays(viewYear)
        RefreshGrid()
    end
end

function PrevMonth()
    viewMonth = viewMonth - 1
    if viewMonth < 1 then
        viewMonth = 12
        viewYear = viewYear - 1
        loadHolidays(viewYear)
    end
    RefreshGrid()
end

function NextMonth()
    viewMonth = viewMonth + 1
    if viewMonth > 12 then
        viewMonth = 1
        viewYear = viewYear + 1
        loadHolidays(viewYear)
    end
    RefreshGrid()
end

function SetViewDate(y, m)
    viewYear = y
    viewMonth = m
end

function GetViewDate()
    return viewYear, viewMonth
end

function ResetToday()
    local now = os.date("*t")
    todayYear, todayMonth, todayDay = now.year, now.month, now.day
    viewYear, viewMonth = todayYear, todayMonth
    loadHolidays(viewYear)
    RefreshGrid()
end

function RefreshGrid()
    local lang = SKIN:GetVariable("Language", "Russian")
    local firstDaySetting = SKIN:GetVariable("CalendarFirstDay", "Monday")
    local isMondayFirst = (firstDaySetting ~= "Sunday")
    local calTip = SKIN:GetVariable("CalendarToolTip", "")

    local months = (lang == "English") and monthsEn or monthsRu
    local titleText = string.format("%s %d", months[viewMonth], viewYear)
    setMeterOptions("MeterMonthYear", { Text = titleText })

    local labels = (lang == "English")
        and (isMondayFirst and labelsEnMon or labelsEnSun)
        or (isMondayFirst and labelsRuMon or labelsRuSun)

    for i = 1, 7 do
        local isWk
        if isMondayFirst then
            isWk = (i == 6 or i == 7)
        else
            isWk = (i == 1 or i == 7)
        end
        local c = isWk and "#ColorToday#" or "#ColorTextMuted#"
        setMeterOptions(headerMeters[i], { Text = labels[i], FontColor = c })
    end

    local firstCol = getFirstDayCol(viewYear, viewMonth, isMondayFirst)
    local totalDaysCurrent = getDaysInMonth(viewYear, viewMonth)

    local prevMonth = (viewMonth > 1) and (viewMonth - 1) or 12
    local prevYear = (viewMonth > 1) and viewYear or (viewYear - 1)
    local totalDaysPrev = getDaysInMonth(prevYear, prevMonth)
    local dayPrevStart = totalDaysPrev - firstCol + 1

    local todayVisible = false

    for cell = 1, 42 do
        local meterName = "MeterDay" .. cell
        local dayText = ""
        local color = "80,85,95,140"
        local weight = "400"
        local tip = calTip
        local padding = "0,0,0,0"
        local inlinePattern = ""
        local inlineSetting = ""
        local inlineSetting2 = ""
        local col = ((cell - 1) % 7)
        local row = math.floor((cell - 1) / 7)

        local isWeekend
        if isMondayFirst then
            isWeekend = (col == 5 or col == 6)
        else
            isWeekend = (col == 0 or col == 6)
        end
        local mx = colCenters[col + 1]
        local my = gridTop + row * rowHeight + 9

        if cell <= firstCol then
            dayText = tostring(dayPrevStart + (cell - 1))
            color = "80,85,95,140"
            tip = ""
        elseif cell <= firstCol + totalDaysCurrent then
            local d = cell - firstCol
            dayText = tostring(d)

            local dateKey = string.format("%04d-%02d-%02d", viewYear, viewMonth, d)
            local shortKey = string.format("%02d-%02d", viewMonth, d)
            local holidayName = nil
            local workdayName = workdaysData and workdaysData[dateKey] or nil
            if holidaysData then
                holidayName = holidaysData[dateKey]
            elseif lang == "Russian" then
                holidayName = defaultRuHolidays[shortKey]
            end
            local isHoliday = (holidayName ~= nil)

            local isToday = (viewYear == todayYear and viewMonth == todayMonth and d == todayDay)

            if isHoliday then
                color = "240,110,40,255"
                weight = "600"
                tip = holidayName
            elseif workdayName then
                color = "230,235,245,255"
                tip = workdayName
            elseif isWeekend then
                color = "240,110,40,255"
            else
                color = "230,235,245,255"
            end

            if isToday then
                if not isHoliday and (workdayName or not isWeekend) then
                    color = "255,255,255,255"
                end
                weight = "700"
                padding = "4,4,4,4"
                inlinePattern = ".*"
                inlineSetting = "Shadow | 0 | 0 | 2.0 | 0,10,20,255"
                inlineSetting2 = "Shadow | 0 | 0 | 1.0 | 0,10,20,255"
                todayVisible = true

                setMeterOptions("MeterTodayHighlight", { X = tostring(mx), Y = tostring(my) })
                SKIN:Bang("!ShowMeter", "MeterTodayHighlight")
            end
        else
            dayText = tostring(cell - (firstCol + totalDaysCurrent))
            color = "80,85,95,140"
            tip = ""
        end

        setMeterOptions(meterName, {
            Text = dayText,
            FontColor = color,
            FontWeight = weight,
            ToolTipText = tip,
            Padding = padding,
            InlinePattern = inlinePattern,
            InlineSetting = inlineSetting,
            InlineSetting2 = inlineSetting2
        })
    end

    if not todayVisible then
        SKIN:Bang("!HideMeter", "MeterTodayHighlight")
    end

    SKIN:Bang("!UpdateMeterGroup", "CalendarGroup")
    SKIN:Bang("!Redraw")
end
