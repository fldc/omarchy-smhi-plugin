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
  const parsed = Model.parseSmhiReport({
    createdTime: "2026-11-28T16:00:00Z",
    timeSeries: [
      { time: "2026-11-28T18:00:00Z", data: { air_temperature: 0.0, symbol_code: 1 } },
      { time: "2026-11-29T05:00:00Z", data: { air_temperature: -4.2, symbol_code: 6 } },
      { time: "2026-11-29T11:00:00Z", data: { air_temperature: 2.6, symbol_code: 3 } },
      { time: "2026-11-29T20:00:00Z", data: { air_temperature: -1.1, symbol_code: 18 } },
      { time: "2026-11-30T11:00:00Z", data: { air_temperature: 5.1, symbol_code: 19 } },
      { time: "2026-12-01T11:00:00Z", data: { air_temperature: 1.4, symbol_code: 25 } },
      { time: "2026-12-02T11:00:00Z", data: { air_temperature: 0.0, symbol_code: 1 } }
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
})
