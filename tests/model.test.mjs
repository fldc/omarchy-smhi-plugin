import test from "node:test"
import assert from "node:assert/strict"
import { createRequire } from "node:module"
import fs from "node:fs"
import path from "node:path"

const require = createRequire(import.meta.url)
const Model = require("../Model.js")

test("smhiForecastUrl builds SNOW1g v1 URL and rounds coordinates to 6 decimals", () => {
  const url = Model.smhiForecastUrl(58.325951234, 15.123659876)
  assert.equal(
    url,
    "https://opendata-download-metfcst.smhi.se/api/category/snow1g/version/1/geotype/point/lon/15.12366/lat/58.325951/data.json"
  )
  assert.equal(Model.smhiForecastUrl(95, 15), "")
  assert.equal(Model.smhiForecastUrl("bad", 15), "")
  assert.equal(Model.smhiForecastUrl(null, null), "")
  assert.equal(Model.smhiForecastUrl("", ""), "")
  assert.equal(Model.smhiForecastUrl(false, true), "")
})

test("parseSmhiReport parses SNOW1g flat data objects and filters 9999 sentinels", () => {
  const sample = {
    createdTime: "2026-11-28T16:14:29Z",
    referenceTime: "2026-11-28T16:00:00Z",
    geometry: { type: "Point", coordinates: [15.12365, 58.32595] },
    timeSeries: [
      {
        time: "2026-11-28T17:00:00Z",
        data: {
          air_temperature: -1.3,
          wind_speed: 2.8,
          wind_speed_of_gust: 4.7,
          wind_from_direction: 138,
          relative_humidity: 89,
          air_pressure_at_mean_sea_level: 1039.3,
          precipitation_amount_mean: 0.0,
          probability_of_precipitation: 0,
          symbol_code: 2
        }
      },
      {
        time: "2026-11-28T18:00:00Z",
        data: {
          air_temperature: -2.2,
          wind_speed: 9999,
          wind_speed_of_gust: 9999,
          relative_humidity: 9999,
          precipitation_amount_mean: 0.4,
          symbol_code: 15
        }
      }
    ]
  }

  const parsed = Model.parseSmhiReport(JSON.stringify(sample))
  assert.ok(parsed)
  assert.equal(parsed.entries.length, 2)
  assert.equal(parsed.entries[0].air_temperature, -1.3)
  assert.equal(parsed.entries[0].symbol_code, 2)
  assert.equal(parsed.entries[1].wind_speed, null)
  assert.equal(parsed.entries[1].wind_speed_of_gust, null)
  assert.equal(parsed.entries[1].relative_humidity, null)
  assert.equal(parsed.entries[1].precipitation_amount_mean, 0.4)
})

test("smhiCurrentCondition picks nearest time step, computes wind chill and solar day/night", () => {
  const parsed = Model.parseSmhiReport({
    createdTime: "2026-11-28T16:14:29Z",
    geometry: { type: "Point", coordinates: [15.12365, 58.32595] },
    timeSeries: [
      {
        time: "2026-11-28T16:00:00Z",
        data: { air_temperature: -1.0, wind_speed: 4.0, wind_speed_of_gust: 7.0, relative_humidity: 88, precipitation_amount_mean: 0.0, symbol_code: 1 }
      },
      {
        time: "2026-11-28T17:00:00Z",
        data: { air_temperature: -2.0, wind_speed: 5.0, wind_speed_of_gust: 8.5, relative_humidity: 90, precipitation_amount_mean: 0.2, symbol_code: 1 }
      }
    ]
  })

  // 16:45 UTC in November in Mjölby (58.3N) is after sunset -> night moon icon
  const nightNow = new Date("2026-11-28T16:45:00Z")
  const curNight = Model.smhiCurrentCondition(parsed, nightNow, 58.32595, 15.12365)
  assert.equal(curNight.tempCRounded, "-2")
  assert.equal(curNight.isNight, true)
  assert.equal(Model.currentIcon(curNight), "")
  // Wind chill at -2C and 5 m/s (18 km/h) should feel noticeably colder than -2C
  assert.ok(Number(curNight.feelsLikeCRounded) < -2)

  // Midday in June in Mjölby -> daytime sun icon
  assert.equal(Model.isNightAt(new Date("2026-06-21T11:00:00Z"), 58.32595, 15.12365), false)
  assert.equal(Model.iconForSmhiCode(1, false), "")
})

test("smhiForecastDays groups future days and picks noon symbol and min/max temps", () => {
  // Build local-time instants so the test is independent of the runner's TZ.
  const localIso = (y, m, d, h) => new Date(y, m - 1, d, h, 0, 0).toISOString()
  const parsed = Model.parseSmhiReport({
    createdTime: localIso(2026, 11, 28, 17),
    timeSeries: [
      { time: localIso(2026, 11, 28, 19), data: { air_temperature: 0.0, symbol_code: 1 } },
      { time: localIso(2026, 11, 29, 6), data: { air_temperature: -4.2, symbol_code: 6 } },
      { time: localIso(2026, 11, 29, 12), data: { air_temperature: 2.6, symbol_code: 3 } },
      { time: localIso(2026, 11, 29, 21), data: { air_temperature: -1.1, symbol_code: 18 } },
      { time: localIso(2026, 11, 30, 12), data: { air_temperature: 5.1, symbol_code: 19 } },
      { time: localIso(2026, 12, 1, 12), data: { air_temperature: 1.4, symbol_code: 25 } },
      { time: localIso(2026, 12, 2, 12), data: { air_temperature: 0.0, symbol_code: 1 } }
    ]
  })

  const days = Model.smhiForecastDays(parsed, "2026-11-28", 3)
  assert.equal(days.length, 3)
  assert.equal(days[0].date, "2026-11-29")
  assert.equal(days[0].maxtempC, "3")
  assert.equal(days[0].mintempC, "-4")
  assert.equal(days[0].symbolCode, 3)
  assert.equal(days[1].date, "2026-11-30")
  assert.equal(days[2].date, "2026-12-01")
})

test("all 27 SMHI symbol_code values map to icons and have en + sv translations", () => {
  const en = JSON.parse(fs.readFileSync(path.resolve("i18n/en.json"), "utf8"))
  const sv = JSON.parse(fs.readFileSync(path.resolve("i18n/sv.json"), "utf8"))
  for (let code = 1; code <= 27; code++) {
    assert.ok(Model.iconForSmhiCode(code, false).length > 0)
    assert.ok(Model.iconForSmhiCode(code, true).length > 0)
    const key = Model.conditionKeyForSmhiCode(code)
    assert.equal(key, `condition.${code}`)
    assert.ok(typeof en[key] === "string" && en[key].length > 0, `missing en ${key}`)
    assert.ok(typeof sv[key] === "string" && sv[key].length > 0, `missing sv ${key}`)
  }
})

test("parseSmhiReport normalizes precipitation_amount_mean by intervalParametersStartTime", () => {
  const parsed = Model.parseSmhiReport({
    createdTime: "2026-11-28T16:14:29Z",
    geometry: { type: "Point", coordinates: [15.12365, 58.32595] },
    timeSeries: [
      {
        time: "2026-12-08T18:00:00Z",
        intervalParametersStartTime: "2026-12-08T12:00:00Z",
        data: { air_temperature: 1.0, precipitation_amount_mean: 3.0, symbol_code: 19 }
      }
    ]
  })
  assert.ok(parsed)
  assert.equal(parsed.entries[0].intervalHours, 6)
  assert.equal(parsed.entries[0].precipitation_rate_mm_h, 0.5)
  const cur = Model.smhiCurrentCondition(parsed, new Date("2026-12-08T18:00:00Z"), 58.32595, 15.12365)
  assert.equal(cur.precipitationRateMmH, 0.5)
  assert.equal(Model.formatPrecipitation(cur.precipitationRateMmH), "0.5 mm/h")
})

test("UI safety: neutralizes markup-shaped inputs, control characters, and bounds sizes", () => {
  const loc = Model.parseLocationFile(JSON.stringify({
    name: '<img src="https://example.invalid/x">Stockholm\n\r\t',
    latitude: 59.3293,
    longitude: 18.0686
  }))
  assert.ok(!loc.name.includes("<"))
  assert.ok(!loc.name.includes(">"))
  assert.ok(!loc.name.includes("\n"))
  assert.ok(loc.name.includes("Stockholm"))

  const geo = Model.parseGeocodingResults(JSON.stringify({
    results: Array.from({ length: 20 }, (_, i) => ({
      name: `<b>City ${i}</b>`,
      admin1: "<script>alert(1)</script>",
      country: "Sweden",
      latitude: 59 + i * 0.01,
      longitude: 18
    }))
  }))
  assert.equal(geo.length, 5)
  assert.ok(!geo[0].name.includes("<"))
  assert.ok(!geo[0].description.includes("<"))

  // splitCurlResponse handles HTTP 404 out-of-coverage cleanly
  const resp = Model.splitCurlResponse('{"error":"out of bounds"}\n404')
  assert.equal(resp.status, 404)
  assert.equal(resp.body, '{"error":"out of bounds"}')
  assert.deepEqual(Model.splitCurlResponse("503"), { status: 503, body: "" })
  assert.deepEqual(Model.splitCurlResponse("not-a-status"), { status: 0, body: "" })
})

test("numeric and coordinate guards reject null, blanks, booleans, and partial coords", () => {
  for (const bad of [null, undefined, "", "   ", false, true, [], {}, "59abc"]) {
    assert.equal(Model.roundCoordinate(bad), null)
    assert.equal(Model.cleanNumber(bad), null)
  }
  assert.equal(Model.roundCoordinate(0), 0)
  assert.equal(Model.cleanNumber(0), 0)
  assert.equal(Model.isNightAt(new Date("2026-11-28T16:45:00Z"), null, null), false)

  // Geocoding skips entries with null coordinates instead of coercing to (0, 0)
  const geo = Model.parseGeocodingResults(JSON.stringify({
    results: [
      { name: "NullIsland", latitude: null, longitude: null },
      { name: "Uppsala", admin1: "Uppsala", country: "Sweden", latitude: 59.8586, longitude: 17.6389 }
    ]
  }))
  assert.equal(geo.length, 1)
  assert.equal(geo[0].name, "Uppsala")

  // Partial coordinates are not valid and unnamed partial state counts as auto-location
  assert.equal(Model.hasValidCoordinates({ name: "", latitude: 59.33, longitude: null }), false)
  assert.equal(Model.isAutoLocation({ name: "", latitude: 59.33, longitude: null }), true)
  assert.equal(Model.isAutoLocation({ name: "Stockholm", latitude: null, longitude: null }), false)

  const committed = Model.locationCommit("Uppsala", geo, 0)
  assert.equal(committed.latitude, 59.8586)
  assert.deepEqual(Model.locationCommit("   ", geo, 0), { name: "", latitude: null, longitude: null })
})

test("apparentTemperatureC is continuous at 20C and computes heat index when hot and humid", () => {
  assert.equal(Model.apparentTemperatureC(19.9, 5.0, 50), 19.9)
  assert.equal(Model.apparentTemperatureC(20.0, 5.0, 50), 20.0)
  assert.ok(Model.apparentTemperatureC(30.0, 1.0, 70) > 33)
  assert.equal(Model.apparentTemperatureC(null, 5.0, 50), null)
})

test("formatNotificationBody prevents placeholder injection and handles missing wind", () => {
  const safe = Model.formatNotificationBody("%1 · %2 · Wind %3", "City %2 %3", "5°C", "3 m/s", "Clear sky")
  assert.equal(safe, "City %2 %3 · 5°C · Wind 3 m/s · Clear sky")

  const noWind = Model.formatNotificationBody("%1 · %2 · Wind %3", "Stockholm", "5°C", "", "Cloudy")
  assert.equal(noWind, "Stockholm · 5°C · Cloudy")
})

test("canApplyNamedResolve only allows results matching an active unresolved named location", () => {
  const unresolvedStockholm = { name: "Stockholm", latitude: null, longitude: null }
  assert.equal(Model.canApplyNamedResolve(unresolvedStockholm, "Stockholm"), true)
  assert.equal(Model.canApplyNamedResolve({ name: "  Stockholm  ", latitude: null, longitude: null }, "Stockholm"), true)
  assert.equal(Model.canApplyNamedResolve({ name: "Stockholm", latitude: 59.33, longitude: null }, "Stockholm"), true)

  // Reject once coordinates are already present (same or different location)
  assert.equal(Model.canApplyNamedResolve({ name: "Stockholm", latitude: 59.3293, longitude: 18.0686 }, "Stockholm"), false)
  assert.equal(Model.canApplyNamedResolve({ name: "Malmö", latitude: 55.605, longitude: 13.0038 }, "Stockholm"), false)

  // Reject cleared / auto-location state
  assert.equal(Model.canApplyNamedResolve({ name: "", latitude: null, longitude: null }, "Stockholm"), false)

  // Reject when active location changed to another name or expected target is empty
  assert.equal(Model.canApplyNamedResolve({ name: "Uppsala", latitude: null, longitude: null }, "Stockholm"), false)
  assert.equal(Model.canApplyNamedResolve(unresolvedStockholm, ""), false)
  assert.equal(Model.canApplyNamedResolve(unresolvedStockholm, "   "), false)
  assert.equal(Model.canApplyNamedResolve(null, "Stockholm"), false)
})

test("smhiHourlyForecast extracts 24 hours from nearest entry with day/night icons and precip", () => {
  const baseMs = Date.UTC(2026, 5, 21, 7, 0, 0) // June 21 summer solstice
  const series = Array.from({ length: 30 }, (_, i) => ({
    time: new Date(baseMs + i * 3600000).toISOString(),
    data: {
      air_temperature: 10 + Math.sin(i / 4) * 5,
      wind_speed: 3.2,
      precipitation_amount_mean: i === 2 ? 0.74 : (i === 3 ? 0.04 : 0),
      symbol_code: i === 2 ? 18 : 1
    }
  }))
  const parsed = Model.parseSmhiReport({
    createdTime: series[0].time,
    geometry: { type: "Point", coordinates: [18.07, 59.33] },
    timeSeries: series
  })

  // Start near index 2 (09:00 UTC = daytime in Stockholm in June)
  const now = new Date(baseMs + 2 * 3600000 + 10 * 60000)
  const hourly = Model.smhiHourlyForecast(parsed, now, 59.33, 18.07, 24)
  assert.equal(hourly.length, 24)
  assert.equal(hourly[0].time, series[2].time)
  assert.equal(hourly[0].precipRounded, 0.7)
  assert.equal(hourly[0].icon, "")
  // 0.04 rounds to 0.0 so no spurious bar is drawn
  assert.equal(hourly[1].precipRounded, 0)
  assert.equal(hourly[1].isNight, false)
  assert.equal(hourly[1].icon, "")
  assert.match(hourly[0].hourLabel, /^\d{2}$/)
  assert.match(hourly[0].timeLabel, /^\d{2}:\d{2}$/)
  assert.equal(Math.round(hourly[0].tempF), Math.round(hourly[0].tempC * 9 / 5 + 32))

  // Empty report returns empty array
  assert.deepEqual(Model.smhiHourlyForecast(null, now, 59.33, 18.07, 24), [])
})

test("computeTempScale picks clean 3-4 tick intervals across diverse ranges", () => {
  const mild = Model.computeTempScale([6.5, 10.2, 13.8, 11.0])
  assert.deepEqual(mild.ticks, [5, 10, 15])
  assert.equal(mild.min, 5)
  assert.equal(mild.max, 15)

  const flatCold = Model.computeTempScale([-0.9, -0.7, -0.6, -0.8])
  assert.ok(flatCold.ticks.length >= 3 && flatCold.ticks.length <= 4)
  assert.ok(flatCold.min <= -0.9 && flatCold.max >= -0.6)

  const wideF = Model.computeTempScale([32, 45, 58, 41])
  assert.ok(wideF.ticks.length >= 3 && wideF.ticks.length <= 4)
  assert.ok(wideF.min <= 32 && wideF.max >= 58)

  const fallback = Model.computeTempScale([])
  assert.deepEqual(fallback.ticks, [0, 5, 10])
})

test("computePrecipScaleMax and computeSplineSegments preserve bounds and monotonicity", () => {
  assert.equal(Model.computePrecipScaleMax([{ precipRounded: 0 }, { precipRounded: 0.4 }]), 1.0)
  assert.equal(Model.computePrecipScaleMax([{ precipRounded: 3.2 }, { precipRounded: 0.5 }]), 3.2)

  // Flat plateau followed by step must not overshoot above 10 or below 0
  const pts = [
    { x: 0, y: 10 },
    { x: 10, y: 10 },
    { x: 20, y: 0 },
    { x: 30, y: 0 }
  ]
  const segs = Model.computeSplineSegments(pts)
  assert.equal(segs.length, 3)
  for (const seg of segs) {
    assert.ok(seg.cp1y >= 0 && seg.cp1y <= 10)
    assert.ok(seg.cp2y >= 0 && seg.cp2y <= 10)
  }
  assert.deepEqual(Model.computeSplineSegments([{ x: 0, y: 0 }]), [])

  const en = JSON.parse(fs.readFileSync(path.resolve("i18n/en.json"), "utf8"))
  const sv = JSON.parse(fs.readFileSync(path.resolve("i18n/sv.json"), "utf8"))
  assert.ok(typeof en.next24Hours === "string" && en.next24Hours.length > 0)
  assert.ok(typeof sv.next24Hours === "string" && sv.next24Hours.length > 0)
  assert.ok(typeof en.next3Days === "string" && en.next3Days.length > 0)
  assert.ok(typeof sv.next3Days === "string" && sv.next3Days.length > 0)
})
