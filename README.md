<img src="assets/icon.svg" width="64" height="64" alt="">

# SMHI Weather (`fredrik.smhi-weather`)

An Omarchy shell bar widget and forecast panel powered by SMHI's **new SNOW1g v1** meteorological point forecast API (`https://opendata-download-metfcst.smhi.se/api/category/snow1g/version/1/...`).

![SMHI Weather preview](assets/screenshot.png)

## Features

- Uses SMHI's new **SNOW1g v1** API (flat `data` parameters, `symbol_code`, 6-decimal coordinate rounding, `9999` sentinel filtering).
- Live current conditions with icon, temperature, localized SMHI condition label, calculated apparent ("feels like") temperature, wind speed (`m/s`), wind gusts, humidity, precipitation (`mm/h`), and astronomical solar day/night icons.
- 3-day local forecast with representative midday weather symbols and high/low temperatures.
- Shares `~/.local/state/omarchy/settings/weather.json` with Omarchy's built-in weather location config, supports auto-detection via `geo.omarchy.org`, and inline city search.
- English (`en`) and Swedish (`sv`) live translations.

## Options (`shell.json`)

- `showTemperature` (`boolean`, default `false`): show temperature next to the bar icon.
- `refreshMinutes` (`number`, default `15`): periodic refresh interval in minutes (5–180).
- `autoRefresh` (`boolean`, default `true`): enable/disable periodic background refresh.
- `unit` (`"metric"` | `"imperial"`, default `"metric"`): override temperature and wind units.

## Testing

```bash
node --test tests/model.test.mjs
```
