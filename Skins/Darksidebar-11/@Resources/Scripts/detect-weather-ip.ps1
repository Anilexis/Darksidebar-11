# detect-weather-ip.ps1
# Автоопределение города, координат и страны по текущему IP
param(
    [string]$SettingsFilePath = "",
    [string]$PersistentConfigDir = ""
)

[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12

$scriptsDir = $PSScriptRoot
$resourcesDir = Split-Path $scriptsDir
$settingsPath = if ($SettingsFilePath) { $SettingsFilePath } else { Join-Path $resourcesDir "Settings.inc" }

$city = ""
$lat = 0.0
$lon = 0.0
$countryCode = "RU"
$countryName = "Россия"

try {
    $res = Invoke-RestMethod -Uri "https://ipwho.is/" -TimeoutSec 5 -ErrorAction Stop
    if ($res.success) {
        $city = [string]$res.city
        $lat = [double]$res.latitude
        $lon = [double]$res.longitude
        if ($res.country_code) { $countryCode = [string]$res.country_code.ToUpperInvariant() }
        if ($res.country) { $countryName = [string]$res.country }
    }
} catch {
    try {
        $res = Invoke-RestMethod -Uri "http://ip-api.com/json/" -TimeoutSec 5 -ErrorAction Stop
        if ($res.status -eq 'success') {
            $city = [string]$res.city
            $lat = [double]$res.lat
            $lon = [double]$res.lon
            if ($res.countryCode) { $countryCode = [string]$res.countryCode.ToUpperInvariant() }
            if ($res.country) { $countryName = [string]$res.country }
        }
    } catch { }
}

if ($city -and ($lat -ne 0.0 -or $lon -ne 0.0)) {
    if (Test-Path $settingsPath) {
        $latStr = $lat.ToString("0.0000", [System.Globalization.CultureInfo]::InvariantCulture)
        $lonStr = $lon.ToString("0.0000", [System.Globalization.CultureInfo]::InvariantCulture)
        $safeCity = $city -replace '\$', '$$$$'
        $safeCountryName = $countryName -replace '\$', '$$$$'

        $utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        $bytes = [System.IO.File]::ReadAllBytes($settingsPath)
        try {
            $content = $utf8Strict.GetString($bytes)
        } catch {
            $content = [System.Text.Encoding]::GetEncoding(1251).GetString($bytes)
        }
        $content = $content -replace '(?m)^WeatherCity=.*$', "WeatherCity=$safeCity"
        $content = $content -replace '(?m)^WeatherLat=.*$', "WeatherLat=$latStr"
        $content = $content -replace '(?m)^WeatherLon=.*$', "WeatherLon=$lonStr"

        if ($content -match '(?m)^WeatherCountryCode=.*$') {
            $content = $content -replace '(?m)^WeatherCountryCode=.*$', "WeatherCountryCode=$countryCode"
        } else {
            $content += "`nWeatherCountryCode=$countryCode"
        }
        if ($content -match '(?m)^WeatherCountryName=.*$') {
            $content = $content -replace '(?m)^WeatherCountryName=.*$', "WeatherCountryName=$safeCountryName"
        } else {
            $content += "`nWeatherCountryName=$countryName"
        }

        [System.IO.File]::WriteAllText($settingsPath, $content, $utf8NoBom)

        $persistentDir = if ($PersistentConfigDir) { $PersistentConfigDir } else { "$env:APPDATA\Rainmeter\Darksidebar11-Config" }
        if (-not (Test-Path $persistentDir)) { New-Item -ItemType Directory -Path $persistentDir -Force | Out-Null }
        Copy-Item $settingsPath (Join-Path $persistentDir "Settings.inc") -Force

        Write-Host "Updated weather location: $city ($latStr, $lonStr), Country: $countryCode"

        # Обновляем праздники для определенной страны
        $fetchHolidays = Join-Path $scriptsDir "fetch-holidays.ps1"
        if ((Test-Path $fetchHolidays) -and (-not $SettingsFilePath)) {
            & $fetchHolidays -CountryCode $countryCode
        }
    }
}
