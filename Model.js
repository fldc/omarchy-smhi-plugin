// Pure data model for the SMHI Weather Omarchy shell plugin.
// Uses SMHI's new point forecast API: SNOW1g v1
// https://opendata-download-metfcst.smhi.se/api/category/snow1g/version/1/geotype/point/lon/{lon}/lat/{lat}/data.json

var MAX_TEXT_LENGTH = 120
var MAX_SERIES_ENTRIES = 240
var MAX_GEOCODE_RESULTS = 5
var SENTINEL_MISSING = 9990

// Neutralize untrusted strings before display or notification delivery:
// strip control characters, collapse whitespace, neutralize HTML/markup
// brackets, and cap length.
function sanitizeText(value, maxLength) {
  var limit = maxLength && maxLength > 0 ? maxLength : MAX_TEXT_LENGTH
  var s = String(value === undefined || value === null ? "" : value)
  s = s.replace(/[\u0000-\u001F\u007F]/g, " ")
  s = s.replace(/[<>]/g, "")
  s = s.replace(/\s+/g, " ").replace(/^\s+|\s+$/g, "")
  if (s.length > limit) s = s.slice(0, limit)
  return s
}

function parseFiniteNumber(value) {
  if (typeof value === "number") return isFinite(value) ? value : null
  if (typeof value === "string") {
    var trimmed = value.replace(/^\s+|\s+$/g, "")
    if (trimmed === "") return null
    var n = Number(trimmed)
    return isFinite(n) ? n : null
  }
  return null
}

function cleanNumber(value) {
  var n = parseFiniteNumber(value)
  if (n === null) return null
  // SMHI SNOW1g uses 9999 as the missing-value sentinel.
  if (n >= SENTINEL_MISSING || n <= -SENTINEL_MISSING) return null
  return n
}

function roundCoordinate(value) {
  var n = parseFiniteNumber(value)
  if (n === null) return null
  return Math.round(n * 1000000) / 1000000
}

// weather.json holds {"name": ..., "latitude": ..., "longitude": ...} (shared
// with omarchy-weather-location). Missing, blank, or unparseable means
// auto-detect via geo.omarchy.org.
function parseLocationFile(raw) {
  var unset = { name: "", latitude: null, longitude: null }
  try {
    var data = JSON.parse(String(raw || ""))
    if (!data || typeof data !== "object") return unset

    var latitude = roundCoordinate(data.latitude)
    var longitude = roundCoordinate(data.longitude)
    var hasCoordinates = latitude !== null && longitude !== null
      && Math.abs(latitude) <= 90 && Math.abs(longitude) <= 180
    return {
      name: typeof data.name === "string" ? sanitizeText(data.name, 80) : "",
      latitude: hasCoordinates ? latitude : null,
      longitude: hasCoordinates ? longitude : null
    }
  } catch (e) {
    return unset
  }
}

function isAutoLocation(state) {
  var s = state || {}
  return sanitizeText(s.name, 80) === "" && !hasValidCoordinates(s)
}

function effectiveLocation(configured, detected) {
  return isAutoLocation(configured) && detected ? detected : (configured || { name: "", latitude: null, longitude: null })
}

function hasValidCoordinates(state) {
  if (!state) return false
  var lat = roundCoordinate(state.latitude)
  var lon = roundCoordinate(state.longitude)
  return lat !== null && lon !== null && Math.abs(lat) <= 90 && Math.abs(lon) <= 180
}

function locationKey(state) {
  if (!state) return ""
  if (hasValidCoordinates(state)) {
    return roundCoordinate(state.latitude) + "," + roundCoordinate(state.longitude)
  }
  return sanitizeText(state.name, 80)
}

function canApplyNamedResolve(configuredState, expectedTargetKey) {
  var expected = sanitizeText(expectedTargetKey, 80)
  if (expected === "") return false
  if (!configuredState || isAutoLocation(configuredState) || hasValidCoordinates(configuredState)) return false
  return locationKey(configuredState) === expected
}

// Build the SMHI SNOW1g v1 point forecast URL. SMHI rejects coordinates with
// more than 6 decimal places, so coordinates are rounded to 6 decimals.
function smhiForecastUrl(latitude, longitude) {
  var lat = roundCoordinate(latitude)
  var lon = roundCoordinate(longitude)
  if (lat === null || lon === null) return ""
  if (Math.abs(lat) > 90 || Math.abs(lon) > 180) return ""
  return "https://opendata-download-metfcst.smhi.se/api/category/snow1g/version/1/geotype/point/lon/"
    + encodeURIComponent(String(lon))
    + "/lat/"
    + encodeURIComponent(String(lat))
    + "/data.json"
}

// Open-Meteo geocoding response -> bounded, sanitized suggestion rows.
function parseGeocodingResults(raw) {
  try {
    var data = JSON.parse(String(raw || "{}"))
    var results = data && data.results
    if (!results || !results.length) return []

    var out = []
    var limit = Math.min(results.length, MAX_GEOCODE_RESULTS)
    for (var i = 0; i < limit; i++) {
      var r = results[i]
      if (!r || !r.name || r.latitude === undefined || r.longitude === undefined) continue
      var lat = roundCoordinate(r.latitude)
      var lon = roundCoordinate(r.longitude)
      if (lat === null || lon === null || Math.abs(lat) > 90 || Math.abs(lon) > 180) continue
      var name = sanitizeText(r.name, 80)
      if (!name) continue
      var parts = []
      var admin = sanitizeText(r.admin1, 60)
      var country = sanitizeText(r.country, 60)
      if (admin) parts.push(admin)
      if (country) parts.push(country)
      out.push({
        name: name,
        description: parts.join(", "),
        latitude: lat,
        longitude: lon
      })
    }
    return out
  } catch (e) {
    return []
  }
}

function locationCommit(text, suggestions, selectedIndex) {
  var name = sanitizeText(text, 80)
  if (name === "") return { name: "", latitude: null, longitude: null }

  var choices = suggestions || []
  var index = Math.max(0, Math.min(parseInt(selectedIndex, 10) || 0, choices.length - 1))
  var suggestion = choices[index]
  if (suggestion) return suggestion

  return { name: name, latitude: null, longitude: null }
}

// Parse SMHI SNOW1g v1 JSON response into a bounded, validated object.
function parseSmhiReport(raw) {
  try {
    var payload = typeof raw === "string" ? JSON.parse(raw) : raw
    if (!payload || typeof payload !== "object" || !Array.isArray(payload.timeSeries)) return null

    var entries = []
    var limit = Math.min(payload.timeSeries.length, MAX_SERIES_ENTRIES)
    for (var i = 0; i < limit; i++) {
      var row = payload.timeSeries[i]
      if (!row || typeof row !== "object" || typeof row.time !== "string") continue
      var ms = Date.parse(row.time)
      if (!isFinite(ms)) continue
      var d = row.data
      if (!d || typeof d !== "object") continue

      var tempC = cleanNumber(d.air_temperature)
      if (tempC === null || tempC < -100 || tempC > 70) continue

      var sym = cleanNumber(d.symbol_code)
      var symbolCode = sym !== null && sym >= 1 && sym <= 27 ? Math.round(sym) : null

      var rh = cleanNumber(d.relative_humidity)
      if (rh !== null && (rh < 0 || rh > 100)) rh = null

      var ws = cleanNumber(d.wind_speed)
      if (ws !== null && ws < 0) ws = null

      var gust = cleanNumber(d.wind_speed_of_gust)
      if (gust !== null && gust < 0) gust = null

      var wd = cleanNumber(d.wind_from_direction)
      if (wd !== null && (wd < 0 || wd > 360)) wd = null

      var msl = cleanNumber(d.air_pressure_at_mean_sea_level)
      if (msl !== null && (msl < 800 || msl > 1100)) msl = null

      var pmean = cleanNumber(d.precipitation_amount_mean)
      if (pmean !== null && pmean < 0) pmean = null

      var intervalHours = 1
      if (typeof row.intervalParametersStartTime === "string") {
        var startMs = Date.parse(row.intervalParametersStartTime)
        if (isFinite(startMs) && ms > startMs) {
          var hours = (ms - startMs) / 3600000
          if (hours >= 0.25 && hours <= 48) intervalHours = hours
        }
      }

      var pop = cleanNumber(d.probability_of_precipitation)
      if (pop !== null && (pop < 0 || pop > 100)) pop = null

      entries.push({
        time: row.time,
        timestampMs: ms,
        intervalHours: intervalHours,
        air_temperature: tempC,
        wind_speed: ws,
        wind_speed_of_gust: gust,
        wind_from_direction: wd,
        relative_humidity: rh,
        air_pressure_at_mean_sea_level: msl,
        precipitation_amount_mean: pmean,
        precipitation_rate_mm_h: pmean !== null ? pmean / intervalHours : null,
        probability_of_precipitation: pop,
        symbol_code: symbolCode
      })
    }

    if (entries.length === 0) return null

    var coords = null
    if (payload.geometry && Array.isArray(payload.geometry.coordinates) && payload.geometry.coordinates.length >= 2) {
      var geoLon = roundCoordinate(payload.geometry.coordinates[0])
      var geoLat = roundCoordinate(payload.geometry.coordinates[1])
      if (geoLon !== null && geoLat !== null && Math.abs(geoLat) <= 90 && Math.abs(geoLon) <= 180) {
        coords = [geoLon, geoLat]
      }
    }

    return {
      createdTime: typeof payload.createdTime === "string" ? sanitizeText(payload.createdTime, 40) : "",
      referenceTime: typeof payload.referenceTime === "string" ? sanitizeText(payload.referenceTime, 40) : "",
      coordinates: coords,
      entries: entries
    }
  } catch (e) {
    return null
  }
}

// Split curl's stdout when invoked with `-w "\n%{http_code}"`.
function splitCurlResponse(raw) {
  var text = String(raw || "")
  var idx = text.lastIndexOf("\n")
  if (idx < 0) {
    var codeOnly = parseInt(text.trim(), 10)
    return { status: isFinite(codeOnly) ? codeOnly : 0, body: "" }
  }
  var status = parseInt(text.slice(idx + 1).trim(), 10)
  return {
    status: isFinite(status) ? status : 0,
    body: text.slice(0, idx)
  }
}

// Compute solar elevation angle (degrees) using NOAA's fractional-year equations.
// Returns true when the sun is below the horizon (-0.833 deg accounts for refraction).
function isNightAt(date, latitude, longitude) {
  var d = date instanceof Date ? date : new Date(date)
  var lat = parseFiniteNumber(latitude)
  var lon = parseFiniteNumber(longitude)
  if (isNaN(d.getTime()) || lat === null || lon === null) return false
  if (Math.abs(lat) > 90 || Math.abs(lon) > 180) return false

  var startOfYear = Date.UTC(d.getUTCFullYear(), 0, 1)
  var dayOfYear = Math.floor((d.getTime() - startOfYear) / 86400000) + 1
  var utcHour = d.getUTCHours() + d.getUTCMinutes() / 60 + d.getUTCSeconds() / 3600

  var gamma = (2 * Math.PI / 365) * (dayOfYear - 1 + (utcHour - 12) / 24)
  var eqTime = 229.18 * (
    0.000075
    + 0.001868 * Math.cos(gamma)
    - 0.032077 * Math.sin(gamma)
    - 0.014615 * Math.cos(2 * gamma)
    - 0.040849 * Math.sin(2 * gamma)
  )
  var decl = 0.006918
    - 0.399912 * Math.cos(gamma)
    + 0.070257 * Math.sin(gamma)
    - 0.006758 * Math.cos(2 * gamma)
    + 0.000907 * Math.sin(2 * gamma)
    - 0.002697 * Math.cos(3 * gamma)
    + 0.00148 * Math.sin(3 * gamma)

  var trueSolarMinutes = (utcHour * 60 + eqTime + 4 * lon) % 1440
  if (trueSolarMinutes < 0) trueSolarMinutes += 1440
  var hourAngleRad = ((trueSolarMinutes / 4) - 180) * Math.PI / 180
  var latRad = lat * Math.PI / 180

  var sinAlt = Math.sin(latRad) * Math.sin(decl) + Math.cos(latRad) * Math.cos(decl) * Math.cos(hourAngleRad)
  sinAlt = Math.max(-1, Math.min(1, sinAlt))
  var altDeg = Math.asin(sinAlt) * 180 / Math.PI
  return altDeg < -0.833
}

// Compute "feels like" temperature in Celsius from air_temperature (C),
// wind_speed (m/s), and relative_humidity (%).
function apparentTemperatureC(tempC, windSpeedMs, humidityPct) {
  var t = parseFiniteNumber(tempC)
  if (t === null) return null
  var wsRaw = parseFiniteNumber(windSpeedMs)
  var ws = wsRaw !== null && wsRaw >= 0 ? wsRaw : 0
  var vKmh = ws * 3.6

  // Wind chill (Osczevski-Bluestein / SMHI standard)
  if (t <= 10 && vKmh >= 4.8) {
    var vPow = Math.pow(vKmh, 0.16)
    return 13.12 + 0.6215 * t - 11.37 * vPow + 0.3965 * t * vPow
  }

  // NOAA Rothfusz heat index for warm, humid conditions (continuous at 26.7°C / 40% RH)
  var rh = parseFiniteNumber(humidityPct)
  if (t >= 26.7 && rh !== null && rh >= 40) {
    var tf = t * 9 / 5 + 32
    var hiF = -42.379
      + 2.04901523 * tf
      + 10.14333127 * rh
      - 0.22475541 * tf * rh
      - 0.00683783 * tf * tf
      - 0.05481717 * rh * rh
      + 0.00122874 * tf * tf * rh
      + 0.00085282 * tf * rh * rh
      - 0.00000199 * tf * tf * rh * rh
    var hiC = (hiF - 32) * 5 / 9
    return Math.max(t, hiC)
  }

  return t
}

function roundedTemp(value) {
  if (value === undefined || value === null || value === "") return ""
  var n = parseFloat(String(value))
  return isNaN(n) ? "" : String(Math.round(n))
}

function celsiusToFahrenheit(value) {
  if (value === undefined || value === null || value === "") return ""
  var n = parseFloat(String(value))
  return isNaN(n) ? "" : (n * 9 / 5) + 32
}

function displayNumber(fmt) {
  return typeof fmt === "function" ? fmt : function(v, d) {
    return d === undefined ? String(v) : Number(v).toFixed(d)
  }
}

function formatTemp(value, useImperial, fmt) {
  if (value === undefined || value === null || value === "") return ""
  return displayNumber(fmt)(value) + "°" + (useImperial ? "F" : "C")
}

// SMHI reports wind in m/s; metric stays in m/s (Swedish standard), imperial converts to mph.
function formatWind(speedMs, useImperial, fmt) {
  if (speedMs === undefined || speedMs === null || !isFinite(speedMs)) return ""
  var f = displayNumber(fmt)
  if (useImperial) {
    return f(Math.round(speedMs * 2.236936)) + " mph"
  }
  var rounded = Math.round(speedMs * 10) / 10
  return f(rounded, rounded % 1 === 0 ? 0 : 1) + " m/s"
}

function formatPrecipitation(mm, fmt) {
  if (mm === undefined || mm === null || !isFinite(mm)) return ""
  var rounded = Math.round(mm * 10) / 10
  return displayNumber(fmt)(rounded, 1) + " mm/h"
}

function formatNotificationBody(template, location, temp, wind, condition) {
  var loc = sanitizeText(location, 60)
  var t = sanitizeText(temp, 20)
  var w = sanitizeText(wind, 30)
  var cond = sanitizeText(condition, 60)
  var body = ""
  if (w !== "" && typeof template === "string" && template.indexOf("%1") !== -1) {
    var values = { "1": loc, "2": t, "3": w }
    body = template.replace(/%([1-3])/g, function(_, idx) {
      return values[idx] !== undefined ? values[idx] : ""
    })
  } else {
    var parts = []
    if (loc) parts.push(loc)
    if (t) parts.push(t)
    body = parts.join(" · ")
  }
  if (cond !== "") body = body !== "" ? (body + " · " + cond) : cond
  return body
}

function normalizedUnit(value) {
  return String(value || "").replace(/^\s+|\s+$/g, "").toLowerCase()
}

function shouldUseImperial(unitOverride) {
  var unit = normalizedUnit(unitOverride)
  if (unit === "imperial") return true
  if (unit === "metric") return false
  // SMHI covers the Nordic region where metric is standard; only respect an
  // explicit imperial override (never flip Sweden to °F just because LANG=en_US).
  return false
}

function pad2(n) {
  return n < 10 ? "0" + n : String(n)
}

function localDateKey(date) {
  var d = date instanceof Date ? date : new Date(date)
  if (isNaN(d.getTime())) return ""
  return d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate())
}

function localTimeHHMM(isoString) {
  if (!isoString) return ""
  var d = new Date(isoString)
  if (isNaN(d.getTime())) return ""
  return pad2(d.getHours()) + ":" + pad2(d.getMinutes())
}

function isFutureForecastDate(dateString, todayString) {
  if (!dateString) return false
  return String(dateString).slice(0, 10) > String(todayString || "")
}

function dayName(dateString, formatter) {
  if (!dateString) return ""
  var d = new Date(dateString + "T12:00:00")
  if (isNaN(d.getTime())) return ""
  if (formatter) return formatter(d)
  return ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][d.getDay()]
}

// Pick the entry in SMHI's timeSeries closest to `nowDate`.
function smhiCurrentCondition(parsedReport, nowDate, latitude, longitude) {
  if (!parsedReport || !parsedReport.entries || parsedReport.entries.length === 0) return null
  var now = nowDate instanceof Date ? nowDate : new Date()
  var nowMs = now.getTime()

  var best = parsedReport.entries[0]
  var bestDiff = Math.abs(best.timestampMs - nowMs)
  for (var i = 1; i < parsedReport.entries.length; i++) {
    var entry = parsedReport.entries[i]
    var diff = Math.abs(entry.timestampMs - nowMs)
    if (diff < bestDiff) {
      bestDiff = diff
      best = entry
    }
  }

  var parsedLat = parseFiniteNumber(latitude)
  var parsedLon = parseFiniteNumber(longitude)
  var lat = parsedLat !== null && Math.abs(parsedLat) <= 90
    ? parsedLat
    : (parsedReport.coordinates ? parsedReport.coordinates[1] : 59.33)
  var lon = parsedLon !== null && Math.abs(parsedLon) <= 180
    ? parsedLon
    : (parsedReport.coordinates ? parsedReport.coordinates[0] : 18.07)

  var feelsC = apparentTemperatureC(best.air_temperature, best.wind_speed, best.relative_humidity)
  var night = isNightAt(now, lat, lon)

  return {
    time: best.time,
    tempC: best.air_temperature,
    tempCRounded: roundedTemp(best.air_temperature),
    tempFRounded: roundedTemp(celsiusToFahrenheit(best.air_temperature)),
    feelsLikeCRounded: roundedTemp(feelsC),
    feelsLikeFRounded: roundedTemp(celsiusToFahrenheit(feelsC)),
    windSpeedMs: best.wind_speed,
    windGustMs: best.wind_speed_of_gust,
    windDirectionDeg: best.wind_from_direction,
    humidity: best.relative_humidity !== null ? roundedTemp(best.relative_humidity) : "",
    pressureHpa: best.air_pressure_at_mean_sea_level !== null ? roundedTemp(best.air_pressure_at_mean_sea_level) : "",
    precipitationMm: best.precipitation_amount_mean,
    precipitationRateMmH: best.precipitation_rate_mm_h,
    precipProbPct: best.probability_of_precipitation,
    symbolCode: best.symbol_code,
    isNight: night
  }
}

// Extract the next `maxHours` (default 24) forecast entries starting from the
// entry closest to `nowDate`, with solar day/night icons and hourly precip.
function smhiHourlyForecast(parsedReport, nowDate, latitude, longitude, maxHours) {
  if (!parsedReport || !parsedReport.entries || parsedReport.entries.length === 0) return []
  var count = maxHours && maxHours > 0 ? Math.min(maxHours, 48) : 24
  var now = nowDate instanceof Date ? nowDate : new Date()
  var nowMs = now.getTime()

  var startIdx = 0
  var bestDiff = Math.abs(parsedReport.entries[0].timestampMs - nowMs)
  for (var i = 1; i < parsedReport.entries.length; i++) {
    var diff = Math.abs(parsedReport.entries[i].timestampMs - nowMs)
    if (diff < bestDiff) {
      bestDiff = diff
      startIdx = i
    }
  }

  var parsedLat = parseFiniteNumber(latitude)
  var parsedLon = parseFiniteNumber(longitude)
  var lat = parsedLat !== null && Math.abs(parsedLat) <= 90
    ? parsedLat
    : (parsedReport.coordinates ? parsedReport.coordinates[1] : 59.33)
  var lon = parsedLon !== null && Math.abs(parsedLon) <= 180
    ? parsedLon
    : (parsedReport.coordinates ? parsedReport.coordinates[0] : 18.07)

  var result = []
  var endIdx = Math.min(parsedReport.entries.length, startIdx + count)
  for (var j = startIdx; j < endIdx; j++) {
    var entry = parsedReport.entries[j]
    var d = new Date(entry.timestampMs)
    var night = isNightAt(d, lat, lon)
    var precipRaw = entry.precipitation_rate_mm_h !== null
      ? entry.precipitation_rate_mm_h
      : (entry.precipitation_amount_mean !== null ? entry.precipitation_amount_mean : 0)
    if (!isFinite(precipRaw) || precipRaw < 0) precipRaw = 0
    var precipRounded = Math.round(precipRaw * 10) / 10

    result.push({
      time: entry.time,
      timestampMs: entry.timestampMs,
      hourLabel: pad2(d.getHours()),
      timeLabel: pad2(d.getHours()) + ":" + pad2(d.getMinutes()),
      tempC: entry.air_temperature,
      tempF: celsiusToFahrenheit(entry.air_temperature),
      tempCRounded: roundedTemp(entry.air_temperature),
      tempFRounded: roundedTemp(celsiusToFahrenheit(entry.air_temperature)),
      precipMm: precipRaw,
      precipRounded: precipRounded,
      windSpeedMs: entry.wind_speed,
      symbolCode: entry.symbol_code,
      isNight: night,
      icon: iconForSmhiCode(entry.symbol_code, night)
    })
  }
  return result
}

// Compute clean Y-axis temperature ticks (3-4 gridlines) covering `temps`.
function computeTempScale(temps) {
  var valid = []
  if (Array.isArray(temps)) {
    for (var i = 0; i < temps.length; i++) {
      var n = parseFiniteNumber(temps[i])
      if (n !== null) valid.push(n)
    }
  }
  if (valid.length === 0) {
    return { min: 0, max: 10, step: 5, ticks: [0, 5, 10] }
  }

  var minVal = valid[0]
  var maxVal = valid[0]
  for (var j = 1; j < valid.length; j++) {
    if (valid[j] < minVal) minVal = valid[j]
    if (valid[j] > maxVal) maxVal = valid[j]
  }

  var steps = [1, 2, 5, 10, 20, 50]
  var chosenStep = 50
  var lo = 0
  var hi = 100

  for (var s = 0; s < steps.length; s++) {
    var step = steps[s]
    var pad = step >= 5 ? 0.4 : 0.25
    var candLo = Math.floor((minVal - pad) / step) * step
    var candHi = Math.ceil((maxVal + pad) / step) * step
    if (candHi - candLo < 2 * step) {
      var needed = 2 * step - (candHi - candLo)
      var down = Math.floor(needed / (2 * step)) * step
      candLo -= down
      candHi += needed - down
    }
    var intervals = Math.round((candHi - candLo) / step)
    if (intervals <= 3 || s === steps.length - 1) {
      chosenStep = step
      lo = candLo
      hi = candHi
      break
    }
  }

  var ticks = []
  var tickCount = Math.round((hi - lo) / chosenStep)
  for (var t = 0; t <= tickCount; t++) {
    ticks.push(lo + t * chosenStep)
  }
  return { min: lo, max: hi, step: chosenStep, ticks: ticks }
}

// Reference maximum (in mm) for scaling precipitation bar heights so light
// drizzle doesn't fill the chart while heavy rain stays bounded.
function computePrecipScaleMax(hourly) {
  var maxP = 0
  if (Array.isArray(hourly)) {
    for (var i = 0; i < hourly.length; i++) {
      var p = hourly[i] && parseFiniteNumber(hourly[i].precipRounded)
      if (p !== null && p > maxP) maxP = p
    }
  }
  return Math.max(1.0, maxP)
}

// Compute Fritsch-Carlson monotone cubic Bezier control points for a series of
// {x, y} points (ordered by increasing x) so the curve is smooth without overshoot.
function computeSplineSegments(points) {
  if (!Array.isArray(points) || points.length < 2) return []
  var n = points.length
  var d = []
  var h = []
  for (var i = 0; i < n - 1; i++) {
    var dx = points[i + 1].x - points[i].x
    h.push(dx)
    d.push(dx !== 0 ? (points[i + 1].y - points[i].y) / dx : 0)
  }

  var m = new Array(n)
  m[0] = d[0]
  m[n - 1] = d[n - 2]
  for (var j = 1; j < n - 1; j++) {
    if (d[j - 1] * d[j] <= 0) {
      m[j] = 0
    } else {
      m[j] = (d[j - 1] + d[j]) / 2
    }
  }

  for (var k = 0; k < n - 1; k++) {
    if (d[k] === 0) {
      m[k] = 0
      m[k + 1] = 0
    } else {
      var alpha = m[k] / d[k]
      var beta = m[k + 1] / d[k]
      var magSq = alpha * alpha + beta * beta
      if (magSq > 9) {
        var tau = 3 / Math.sqrt(magSq)
        m[k] = tau * alpha * d[k]
        m[k + 1] = tau * beta * d[k]
      }
    }
  }

  var segments = []
  for (var s = 0; s < n - 1; s++) {
    var step = h[s] / 3
    segments.push({
      cp1x: points[s].x + step,
      cp1y: points[s].y + m[s] * step,
      cp2x: points[s + 1].x - step,
      cp2y: points[s + 1].y - m[s + 1] * step,
      x: points[s + 1].x,
      y: points[s + 1].y
    })
  }
  return segments
}

// Group SMHI timeSeries into future local calendar days (default 3 days).
// Representative icon is the entry closest to 12:00 local time.
function smhiForecastDays(parsedReport, todayString, maxDays) {
  if (!parsedReport || !parsedReport.entries || parsedReport.entries.length === 0) return []
  var cap = maxDays && maxDays > 0 ? maxDays : 3
  var today = todayString || localDateKey(new Date())

  var buckets = {}
  var order = []

  for (var i = 0; i < parsedReport.entries.length; i++) {
    var entry = parsedReport.entries[i]
    var d = new Date(entry.timestampMs)
    var key = localDateKey(d)
    if (!isFutureForecastDate(key, today)) continue

    if (!buckets[key]) {
      if (order.length >= cap) continue
      buckets[key] = {
        date: key,
        minC: entry.air_temperature,
        maxC: entry.air_temperature,
        bestSymbolCode: entry.symbol_code,
        bestNoonDist: Math.abs(d.getHours() * 60 + d.getMinutes() - 720),
        precipSum: entry.precipitation_amount_mean || 0
      }
      order.push(key)
    } else {
      var b = buckets[key]
      if (entry.air_temperature < b.minC) b.minC = entry.air_temperature
      if (entry.air_temperature > b.maxC) b.maxC = entry.air_temperature
      var dist = Math.abs(d.getHours() * 60 + d.getMinutes() - 720)
      if (entry.symbol_code !== null && (b.bestSymbolCode === null || dist < b.bestNoonDist)) {
        b.bestNoonDist = dist
        b.bestSymbolCode = entry.symbol_code
      }
      if (entry.precipitation_amount_mean !== null) {
        b.precipSum += entry.precipitation_amount_mean
      }
    }
  }

  var result = []
  for (var j = 0; j < order.length; j++) {
    var day = buckets[order[j]]
    result.push({
      date: day.date,
      maxtempC: roundedTemp(day.maxC),
      mintempC: roundedTemp(day.minC),
      maxtempF: roundedTemp(celsiusToFahrenheit(day.maxC)),
      mintempF: roundedTemp(celsiusToFahrenheit(day.minC)),
      symbolCode: day.bestSymbolCode,
      precipMm: Math.round(day.precipSum * 10) / 10
    })
  }
  return result
}

function bareTempForDay(day, kind, useImperial, fmt) {
  if (!day) return ""
  var v = useImperial
    ? (kind === "max" ? day.maxtempF : day.mintempF)
    : (kind === "max" ? day.maxtempC : day.mintempC)
  if (v === undefined || v === null || v === "") return ""
  return displayNumber(fmt)(v) + "°"
}

// Map SMHI SNOW1g `symbol_code` (1..27) to Nerd Font weather glyphs matching
// Omarchy's built-in weather widget iconography.
function iconForSmhiCode(code, night) {
  var c = parseInt(String(code || "0"), 10)
  switch (c) {
    case 1: return night ? "" : ""                  // Clear sky
    case 2: case 3: case 4: return night ? "" : ""  // Nearly clear / variable / halfclear
    case 5: case 6: return ""                        // Cloudy / overcast
    case 7: return night ? "\ue346" : "\ue313"         // Fog
    case 8: return night ? "" : ""                  // Light rain showers
    case 9: case 10: return ""                       // Moderate / heavy rain showers
    case 11: case 21: return ""                      // Thunderstorm / thunder
    case 12: case 13: case 14:                         // Sleet showers
    case 22: case 23: case 24: return ""             // Sleet
    case 15: case 25: return night ? "" : ""        // Light snowfall showers / light snowfall
    case 16: case 17:                                  // Moderate / heavy snowfall showers
    case 26: case 27: return ""                      // Moderate / heavy snowfall
    case 18: case 19: case 20: return ""             // Rain
    default: return ""
  }
}

function conditionKeyForSmhiCode(code) {
  var c = parseInt(String(code || "0"), 10)
  if (c >= 1 && c <= 27) return "condition." + c
  return ""
}

function currentIcon(current, fallback) {
  if (!current || current.symbolCode === null || current.symbolCode === undefined) return fallback || ""
  return iconForSmhiCode(current.symbolCode, !!current.isNight)
}

function dayIcon(day) {
  if (!day || day.symbolCode === null || day.symbolCode === undefined) return ""
  return iconForSmhiCode(day.symbolCode, false)
}

if (typeof module !== "undefined") {
  module.exports = {
    sanitizeText: sanitizeText,
    cleanNumber: cleanNumber,
    roundCoordinate: roundCoordinate,
    parseLocationFile: parseLocationFile,
    isAutoLocation: isAutoLocation,
    effectiveLocation: effectiveLocation,
    hasValidCoordinates: hasValidCoordinates,
    locationKey: locationKey,
    canApplyNamedResolve: canApplyNamedResolve,
    smhiForecastUrl: smhiForecastUrl,
    parseGeocodingResults: parseGeocodingResults,
    locationCommit: locationCommit,
    parseSmhiReport: parseSmhiReport,
    splitCurlResponse: splitCurlResponse,
    isNightAt: isNightAt,
    apparentTemperatureC: apparentTemperatureC,
    roundedTemp: roundedTemp,
    celsiusToFahrenheit: celsiusToFahrenheit,
    formatTemp: formatTemp,
    formatWind: formatWind,
    formatPrecipitation: formatPrecipitation,
    formatNotificationBody: formatNotificationBody,
    normalizedUnit: normalizedUnit,
    shouldUseImperial: shouldUseImperial,
    localDateKey: localDateKey,
    localTimeHHMM: localTimeHHMM,
    isFutureForecastDate: isFutureForecastDate,
    dayName: dayName,
    smhiCurrentCondition: smhiCurrentCondition,
    smhiHourlyForecast: smhiHourlyForecast,
    computeTempScale: computeTempScale,
    computePrecipScaleMax: computePrecipScaleMax,
    computeSplineSegments: computeSplineSegments,
    smhiForecastDays: smhiForecastDays,
    bareTempForDay: bareTempForDay,
    iconForSmhiCode: iconForSmhiCode,
    conditionKeyForSmhiCode: conditionKeyForSmhiCode,
    currentIcon: currentIcon,
    dayIcon: dayIcon
  }
}
