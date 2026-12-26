# switch-language.ps1
# Переключение языка интерфейса и адаптивный перевод текущего города
param(
    [string]$NewLang = "Russian"
)

$scriptsDir = $PSScriptRoot
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
$resourcesDir = Split-Path $scriptsDir
$settingsPath = Join-Path $resourcesDir "Settings.inc"

if (-not (Test-Path $settingsPath)) { exit }

$utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$cp1251 = [System.Text.Encoding]::GetEncoding(1251)
$bytes = [System.IO.File]::ReadAllBytes($settingsPath)
try { $content = $utf8Strict.GetString($bytes) } catch { $content = $cp1251.GetString($bytes) }

$currentCity = "London"
$currentLat = "51.5074"
$currentLon = "-0.1278"

if ($content -match '(?m)^WeatherCity=(.*)$') { $currentCity = $Matches[1].Trim() }
if ($content -match '(?m)^WeatherLat=(.*)$') { $currentLat = $Matches[1].Trim() }
if ($content -match '(?m)^WeatherLon=(.*)$') { $currentLon = $Matches[1].Trim() }

$dictRuToEn = @{
    "Лондон" = "London"
    "Москва" = "Moscow"
    "Санкт-Петербург" = "St. Petersburg"
    "Екатеринбург" = "Yekaterinburg"
    "Новосибирск" = "Novosibirsk"
    "Казань" = "Kazan"
    "Нижний Новгород" = "Nizhny Novgorod"
    "Самара" = "Samara"
    "Омск" = "Omsk"
    "Челябинск" = "Chelyabinsk"
    "Уфа" = "Ufa"
    "Красноярск" = "Krasnoyarsk"
}

$dictEnToRu = @{
    "London" = "Лондон"
    "Moscow" = "Москва"
    "St. Petersburg" = "Санкт-Петербург"
    "Saint Petersburg" = "Санкт-Петербург"
    "Yekaterinburg" = "Екатеринбург"
    "Ekaterinburg" = "Екатеринбург"
    "Novosibirsk" = "Новосибирск"
    "Kazan" = "Казань"
    "Nizhny Novgorod" = "Нижний Новгород"
    "Samara" = "Самара"
    "Omsk" = "Омск"
    "Chelyabinsk" = "Челябинск"
    "Ufa" = "Уфа"
    "Krasnoyarsk" = "Красноярск"
}

$newCity = $currentCity

if ($NewLang -eq "English") {
    if ($dictRuToEn.ContainsKey($currentCity)) {
        $newCity = $dictRuToEn[$currentCity]
    } else {
        try {
            $enc = [Uri]::EscapeDataString($currentCity)
            $url = "https://geocoding-api.open-meteo.com/v1/search?name=$enc&count=1&language=en&format=json"
            $res = Invoke-RestMethod -Uri $url -TimeoutSec 4 -Headers @{ "User-Agent" = "Darksidebar-11/1.0.0" }
            if ($res.results -and $res.results.Count -gt 0) {
                $newCity = $res.results[0].name
            }
        } catch { }
    }
} else {
    if ($dictEnToRu.ContainsKey($currentCity)) {
        $newCity = $dictEnToRu[$currentCity]
    } else {
        try {
            $enc = [Uri]::EscapeDataString($currentCity)
            $url = "https://geocoding-api.open-meteo.com/v1/search?name=$enc&count=1&language=ru&format=json"
            $res = Invoke-RestMethod -Uri $url -TimeoutSec 4 -Headers @{ "User-Agent" = "Darksidebar-11/1.0.0" }
            if ($res.results -and $res.results.Count -gt 0) {
                $newCity = $res.results[0].name
            }
        } catch { }
    }
}

$safeCity = $newCity -replace '\$', '$$$$'
$content = $content -replace '(?m)^Language=.*$', "Language=$NewLang"
$content = $content -replace '(?m)^WeatherCity=.*$', "WeatherCity=$safeCity"

[System.IO.File]::WriteAllText($settingsPath, $content, $utf8NoBom)

$persistentDir = "$env:APPDATA\Rainmeter\Darksidebar11-Config"
if (-not (Test-Path $persistentDir)) { New-Item -ItemType Directory -Path $persistentDir -Force | Out-Null }
Copy-Item $settingsPath (Join-Path $persistentDir "Settings.inc") -Force

# Purge any WeatherCity from cache file so cache never overrides translated city
$cachePath = Join-Path $resourcesDir "Cache\weather-data.inc"
if (Test-Path $cachePath) {
    try {
        $cb = [System.IO.File]::ReadAllBytes($cachePath)
        try { $c = $utf8Strict.GetString($cb) } catch { $c = $cp1251.GetString($cb) }
        $c = $c -replace '(?m)^WeatherCity=.*?\r?\n', ''
        [System.IO.File]::WriteAllText($cachePath, $c, $utf8NoBom)
    } catch { }
}

Write-Host "Switched to $NewLang, City: $newCity"
