# SMHI Weather

An Omarchy shell bar widget, shared service, and forecast panel powered by SMHI's **new SNOW1g v1** meteorological point forecast API (`https://opendata-download-metfcst.smhi.se/api/category/snow1g/version/1/...`).

![SMHI Weather widget and forecast panel](preview.png)

## Install

Requires Omarchy with shell plugin support and `curl`.

```bash
omarchy plugin add https://github.com/fldc/omarchy-smhi-plugin.git --enable
```

Click the weather widget to open the forecast, middle-click to refresh, or right-click for a current-conditions notification. Use the gear in the panel to set a location, change units, or turn off automatic refresh.

The plugin fetches forecasts from SMHI, sends city searches to Open-Meteo, and uses `geo.omarchy.org` for IP-based location when no location is set. Changing or clearing the location in the panel updates Omarchy's shared weather location.

## Remove

Run the plugin remover and select **SMHI Weather**.

```bash
omarchy plugin remove
```

## Features

- Uses SMHI's new **SNOW1g v1** API (flat `data` parameters, `symbol_code`, 6-decimal coordinate rounding, `9999` sentinel filtering, and `intervalParametersStartTime` precipitation-rate normalization).
- Shared background `Service.qml` so multi-monitor setups poll SMHI once and stay synchronized across all displays.
- Live current conditions with icon, temperature, localized SMHI condition label, calculated apparent ("feels like") temperature, wind speed (`m/s`), wind gusts, humidity, precipitation (`mm/h`), and astronomical solar day/night icons.
- 3-day local forecast with representative midday weather symbols and high/low temperatures.
- Shares `~/.local/state/omarchy/settings/weather.json` with Omarchy's built-in weather location config, supports auto-detection via `geo.omarchy.org`, and inline city search.
- English (`en`) and Swedish (`sv`) live translations.

## Options (Omarchy Bar Settings / `shell.json`)

Exposed via `barWidget.schema` in `manifest.json`:

- `showTemperature` (`boolean`, default `false`): show rounded temperature next to the bar icon on horizontal bars.
- `autoRefresh` (`boolean`, default `true`): enable/disable periodic background refresh.
- `refreshMinutes` (`integer`, default `15`, 5–180): periodic refresh interval in minutes.
- `unit` (`"metric"` | `"imperial"`, default `"metric"`): override temperature and wind units.

## Keybinding

To replace Omarchy's default weather shortcut, add this binding to `~/.config/hypr/bindings.lua` and replace `PLUGIN_ID` with the `id` from [manifest.json](manifest.json).

```lua
o.rebind("SUPER + CTRL + ALT + W", "Toggle SMHI weather", { panel = "PLUGIN_ID" })
```

## Testing

```bash
node --test tests/model.test.mjs
```
