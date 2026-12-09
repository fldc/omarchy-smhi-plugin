import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import "Model.js" as Model

// Shared SMHI SNOW1g weather service. One instance runs per shell session and
// serves every monitor's BarWidget/Panel so multi-monitor setups avoid
// duplicate API polling and stay in sync after location edits.
Item {
  id: service

  property var shell: null
  readonly property string userAgent: "omarchy-smhi-weather/1.0 (+https://github.com/omacom/omarchy)"

  property var smhiReport: null
  property var now: new Date()
  property string label: ""
  property string errorKey: ""
  property bool fetchInFlight: false

  property bool autoRefresh: true
  property int refreshMinutes: 15

  property bool locationFileLoaded: false
  property var configuredLocationState: ({ name: "", latitude: null, longitude: null })
  readonly property string configuredLocation: configuredLocationState.name
  property var detectedLocationState: ({ name: "", latitude: null, longitude: null })
  property bool detectingLocation: false

  readonly property bool autoLocation: Model.isAutoLocation(configuredLocationState)
  onAutoLocationChanged: {
    if (autoLocation) {
      cancelNamedResolve()
      if (locationFileLoaded) detectLocation()
    }
  }

  readonly property var locationState: Model.effectiveLocation(configuredLocationState, detectedLocationState)
  readonly property bool hasCoordinates: Model.hasValidCoordinates(locationState)
  readonly property string locationKey: Model.locationKey(locationState)

  readonly property var current: Model.smhiCurrentCondition(smhiReport, now, locationState.latitude, locationState.longitude)
  readonly property var hourlyForecast: Model.smhiHourlyForecast(smhiReport, now, locationState.latitude, locationState.longitude, 24)
  readonly property var forecastDays: Model.smhiForecastDays(smhiReport, Model.localDateKey(now), 3)
  readonly property string reportLocation: configuredLocation || (autoLocation ? detectedLocationState.name : "")
  readonly property string reportUpdated: smhiReport ? Model.localTimeHHMM(smhiReport.createdTime) : ""

  property int smhiRetries: 0
  property int smhiFetchGen: 0
  property int smhiActiveGen: 0
  property int namedResolveGen: 0
  property int namedResolveActiveGen: 0
  property string namedResolveTargetKey: ""
  property bool savingLocation: false
  property bool savingLocationQueryStarted: false
  property var pendingLocationSaveCmd: null

  signal locationSaveFinished()

  function ensureFallbackIcon() {
    if (label === "") label = ""
  }

  function onInitialLocationLoaded() {
    if (autoLocation) detectLocation()
  }

  function configure(nextAutoRefresh, nextRefreshMinutes) {
    var ar = nextAutoRefresh !== false
    var mins = Math.max(5, Math.min(180, parseInt(nextRefreshMinutes, 10) || 15))
    if (autoRefresh !== ar) autoRefresh = ar
    if (refreshMinutes !== mins) refreshMinutes = mins
  }

  function touchNow() {
    now = new Date()
    if (smhiReport) {
      var cur = Model.smhiCurrentCondition(smhiReport, now, locationState.latitude, locationState.longitude)
      label = Model.currentIcon(cur, label || "")
    }
  }

  function reloadLocation() {
    locationFile.reload()
  }

  function refresh(force) {
    touchNow()
    smhiRetries = 0
    smhiRetryTimer.stop()
    if (detectingLocation && !hasCoordinates) return
    if (!hasCoordinates) {
      if (autoLocation) detectLocation()
      else if (configuredLocation !== "") resolveNamedLocation(configuredLocation, force === true)
      return
    }
    fetchSmhi(force === true)
  }

  function setLocation(name, latitude, longitude) {
    cancelNamedResolve()
    savingLocation = true
    savingLocationQueryStarted = false
    configuredLocationState = {
      name: name,
      latitude: latitude,
      longitude: longitude
    }
    persistLocation(name, latitude, longitude)
  }

  function clearLocation() {
    cancelNamedResolve()
    savingLocation = false
    savingLocationQueryStarted = false
    configuredLocationState = { name: "", latitude: null, longitude: null }
    persistLocation("", null, null)
  }

  function finishSavingLocation() {
    if (savingLocation && savingLocationQueryStarted) {
      savingLocation = false
      savingLocationQueryStarted = false
      locationSaveFinished()
    }
  }

  function persistLocation(name, latitude, longitude) {
    var cmd
    if (name && latitude !== null && longitude !== null)
      cmd = ["omarchy-weather-location", "--set", name, latitude + "," + longitude]
    else if (name)
      cmd = ["omarchy-weather-location", "--set", name]
    else
      cmd = ["omarchy-weather-location", "--clear"]

    if (locationSaveProc.running) {
      pendingLocationSaveCmd = cmd
      return
    }
    pendingLocationSaveCmd = null
    locationSaveProc.command = cmd
    locationSaveProc.running = true
  }

  function detectLocation() {
    if (locationProc.running) return
    detectingLocation = true
    locationProc.running = true
  }

  function cancelNamedResolve() {
    namedResolveGen++
    namedResolveActiveGen = 0
    namedResolveTargetKey = ""
    namedResolveProc.running = false
  }

  function resolveNamedLocation(name, force) {
    var query = Model.sanitizeText(name, 80)
    var targetKey = Model.locationKey(configuredLocationState)
    if (!Model.canApplyNamedResolve(configuredLocationState, targetKey)) {
      cancelNamedResolve()
      return
    }
    if (query.length < 2) {
      cancelNamedResolve()
      errorKey = "error.unavailable"
      ensureFallbackIcon()
      finishSavingLocation()
      return
    }
    if (namedResolveProc.running && force !== true && namedResolveTargetKey === targetKey
        && namedResolveActiveGen === namedResolveGen && namedResolveActiveGen > 0) {
      return
    }
    var wasRunning = namedResolveProc.running
    cancelNamedResolve()
    namedResolveGen++
    var gen = namedResolveGen
    namedResolveTargetKey = targetKey
    var cmd = [
      "curl", "-fsS",
      "--max-time", "5",
      "--max-filesize", "65536",
      "-A", service.userAgent,
      "https://geocoding-api.open-meteo.com/v1/search?name=" + encodeURIComponent(query) + "&count=1&language=en&format=json"
    ]
    if (wasRunning) {
      Qt.callLater(function() {
        if (gen !== service.namedResolveGen) return
        if (!Model.canApplyNamedResolve(service.configuredLocationState, targetKey)) return
        service.namedResolveActiveGen = gen
        namedResolveProc.command = cmd
        namedResolveProc.running = true
      })
    } else {
      namedResolveActiveGen = gen
      namedResolveProc.command = cmd
      namedResolveProc.running = true
    }
  }

  function fetchSmhi(force) {
    var url = Model.smhiForecastUrl(locationState.latitude, locationState.longitude)
    if (!url) {
      fetchInFlight = false
      finishSavingLocation()
      return
    }
    if (smhiProc.running && !force) return
    errorKey = ""
    fetchInFlight = true
    smhiFetchGen++
    var gen = smhiFetchGen
    var cmd = [
      "curl", "-sS",
      "--max-time", "10",
      "--max-filesize", "524288",
      "-A", service.userAgent,
      "-w", "\n%{http_code}",
      url
    ]
    if (smhiProc.running) {
      smhiProc.running = false
      Qt.callLater(function() {
        if (gen !== service.smhiFetchGen) return
        service.smhiActiveGen = gen
        smhiProc.command = cmd
        smhiProc.running = true
      })
    } else {
      smhiActiveGen = gen
      smhiProc.command = cmd
      smhiProc.running = true
    }
  }

  function scheduleSmhiRetry() {
    if (smhiRetries >= 3) {
      if (!smhiReport) errorKey = "error.unavailable"
      ensureFallbackIcon()
      finishSavingLocation()
      return
    }
    smhiRetries++
    smhiRetryTimer.restart()
  }

  onLocationKeyChanged: {
    if (savingLocation) savingLocationQueryStarted = true
    smhiRetries = 0
    smhiRetryTimer.stop()
    smhiFetchGen++
    smhiProc.running = false
    fetchInFlight = false
    cancelNamedResolve()
    smhiReport = null
    errorKey = ""
    if (hasCoordinates) {
      Qt.callLater(function() { refresh(true) })
    } else if (!autoLocation && configuredLocation !== "") {
      var targetName = configuredLocation
      var targetKey = locationKey
      Qt.callLater(function() {
        if (Model.canApplyNamedResolve(service.configuredLocationState, targetKey)) {
          service.resolveNamedLocation(targetName, true)
        }
      })
    }
  }

  FileView {
    id: locationFile
    path: Quickshell.env("HOME") + "/.local/state/omarchy/settings/weather.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var firstLoad = !service.locationFileLoaded
      service.locationFileLoaded = true
      service.configuredLocationState = Model.parseLocationFile(text())
      if (firstLoad) service.onInitialLocationLoaded()
    }
    onLoadFailed: {
      var firstLoad = !service.locationFileLoaded
      service.locationFileLoaded = true
      service.configuredLocationState = Model.parseLocationFile("")
      if (firstLoad) service.onInitialLocationLoaded()
    }
  }

  Timer {
    interval: 1500
    running: true
    onTriggered: if (!service.locationFileLoaded) locationFile.reload()
  }

  Process {
    id: smhiProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (service.smhiActiveGen !== service.smhiFetchGen) return
        service.fetchInFlight = false
        var response = Model.splitCurlResponse(text)
        if (response.status === 404 || response.status === 400) {
          service.smhiReport = null
          service.errorKey = "error.outOfCoverage"
          service.smhiRetries = 0
          service.ensureFallbackIcon()
          service.finishSavingLocation()
          return
        }
        if (response.status < 200 || response.status >= 300 || !response.body) {
          service.scheduleSmhiRetry()
          return
        }
        var parsed = Model.parseSmhiReport(response.body)
        if (!parsed) {
          service.scheduleSmhiRetry()
          return
        }
        service.errorKey = ""
        service.now = new Date()
        service.smhiReport = parsed
        var cur = Model.smhiCurrentCondition(parsed, service.now, service.locationState.latitude, service.locationState.longitude)
        service.label = Model.currentIcon(cur, service.label || "")
        service.smhiRetries = 0
        service.finishSavingLocation()
      }
    }
  }

  Timer {
    id: smhiRetryTimer
    interval: 2500
    onTriggered: service.fetchSmhi(false)
  }

  Process {
    id: namedResolveProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (service.namedResolveActiveGen === 0 || service.namedResolveActiveGen !== service.namedResolveGen) return
        var targetKey = service.namedResolveTargetKey
        service.namedResolveActiveGen = 0
        service.namedResolveTargetKey = ""
        if (!Model.canApplyNamedResolve(service.configuredLocationState, targetKey)) return
        var matches = Model.parseGeocodingResults(text)
        if (matches.length > 0) {
          var first = matches[0]
          service.configuredLocationState = {
            name: service.configuredLocation || first.name,
            latitude: first.latitude,
            longitude: first.longitude
          }
        } else {
          service.errorKey = "error.unavailable"
          service.ensureFallbackIcon()
          service.finishSavingLocation()
        }
      }
    }
  }

  Process {
    id: locationSaveProc
    onExited: function(exitCode) {
      if (service.pendingLocationSaveCmd) {
        var nextCmd = service.pendingLocationSaveCmd
        service.pendingLocationSaveCmd = null
        Qt.callLater(function() {
          locationSaveProc.command = nextCmd
          locationSaveProc.running = true
        })
        return
      }
      if (exitCode !== 0) {
        if (service.savingLocation) {
          service.savingLocation = false
          service.savingLocationQueryStarted = false
          service.errorKey = "error.unavailable"
          service.ensureFallbackIcon()
          service.locationSaveFinished()
        }
        locationFile.reload()
        return
      }
      locationFile.reload()
      if (!service.savingLocation) return
      if (!service.savingLocationQueryStarted) {
        service.savingLocationQueryStarted = true
        service.smhiRetries = 0
        service.smhiFetchGen++
        smhiProc.running = false
        service.fetchInFlight = false
        Qt.callLater(function() { service.refresh(true) })
      }
    }
  }

  Process {
    id: locationProc
    command: ["curl", "-fsS", "--max-time", "4", "--max-filesize", "4096", "https://geo.omarchy.org/"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        service.detectingLocation = false
        var detected = Model.parseLocationFile(text)
        var key = Model.locationKey(detected)
        if (key !== "" && key !== Model.locationKey(service.detectedLocationState)) {
          service.detectedLocationState = detected
        } else if (service.autoLocation && service.hasCoordinates) {
          service.refresh(false)
        } else if (service.autoLocation) {
          service.errorKey = "error.unavailable"
          service.ensureFallbackIcon()
        }
      }
    }
  }

  readonly property bool online: Networking.connectivity === NetworkConnectivity.Full
  onOnlineChanged: {
    if (online && autoRefresh && locationFileLoaded) {
      refreshTimer.restart()
      if (autoLocation) detectLocation()
      else refresh(false)
    }
  }

  Timer {
    id: refreshTimer
    interval: service.refreshMinutes * 60 * 1000
    running: service.autoRefresh && service.locationFileLoaded
    repeat: true
    triggeredOnStart: false
    onTriggered: {
      if (service.autoLocation) service.detectLocation()
      else service.refresh(false)
    }
  }
}
