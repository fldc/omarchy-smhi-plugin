import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "fredrik.smhi-weather"
  ipcTarget: "fredrik.smhi-weather"
  manageIpc: false

  property var anchorItem: null
  property bool openedFromHotkey: false
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  readonly property color fgColor: root.bar ? root.bar.foreground : Commons.Color.foreground
  readonly property string uiFont: root.bar ? root.bar.fontFamily : Style.font.family
  readonly property string userAgent: "omarchy-smhi-weather/1.0 (+https://github.com/omacom/omarchy)"

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  function open() {
    openedFromHotkey = false
    root.now = new Date()
    root.controller.show()
    locationFile.reload()
    root.refresh()
  }

  function openFromHotkey() {
    openedFromHotkey = true
    root.now = new Date()
    root.controller.show()
    locationFile.reload()
    root.refresh()
  }

  function close() {
    if (root.editingLocation) root.cancelEditingLocation()
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.openFromHotkey()
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.barIdentity, direction)
    return false
  }

  // Parsed SMHI SNOW1g v1 report. Kept on transient failure so stale data stays visible.
  property var smhiReport: null
  property var now: new Date()
  property string errorKey: ""
  property bool fetchInFlight: false

  // Configured location, read from weather.json (shared with omarchy-weather-location).
  property var configuredLocationState: ({ name: "", latitude: null, longitude: null })
  readonly property string configuredLocation: configuredLocationState.name

  // Auto-detected location from geo.omarchy.org when weather.json is unset.
  property var detectedLocationState: ({ name: "", latitude: null, longitude: null })
  property bool detectingLocation: false
  readonly property bool autoLocation: Model.isAutoLocation(configuredLocationState)
  onAutoLocationChanged: if (autoLocation) detectLocation()

  readonly property var locationState: Model.effectiveLocation(configuredLocationState, detectedLocationState)
  readonly property bool hasCoordinates: Model.hasValidCoordinates(locationState)
  readonly property string locationKey: Model.locationKey(locationState)

  onLocationKeyChanged: {
    if (savingLocation) savingLocationQueryStarted = true
    smhiRetries = 0
    smhiRetryTimer.stop()
    smhiFetchGen++
    smhiProc.running = false
    if (hasCoordinates) {
      Qt.callLater(function() { refresh(true) })
    } else if (locationState.name !== "") {
      // Hand-edited weather.json with only a name: resolve coordinates via geocoding.
      resolveNamedLocation(locationState.name)
    }
  }

  property FileView locationFile: FileView {
    path: Quickshell.env("HOME") + "/.local/state/omarchy/settings/weather.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.configuredLocationState = Model.parseLocationFile(text())
    onLoadFailed: root.configuredLocationState = Model.parseLocationFile("")
  }

  Timer {
    interval: 1500
    running: true
    onTriggered: locationFile.reload()
  }

  property int smhiRetries: 0
  property int smhiFetchGen: 0
  property int smhiActiveGen: 0

  // Click-to-edit state for the location label.
  property bool editingLocation: false
  property bool savingLocation: false
  property bool savingLocationQueryStarted: false
  property var locationSuggestions: []
  property int suggestionIndex: 0
  property string geocodePendingQuery: ""
  property string geocodeActiveQuery: ""

  // Shared hero/bar icon state, updated with each successful SMHI SNOW1g response.
  property string label: ""

  readonly property bool useImperial: Model.shouldUseImperial(setting("unit", ""), Qt.locale().name)
  readonly property bool autoRefresh: setting("autoRefresh", true) !== false
  readonly property int refreshMinutes: Math.max(5, Math.min(180, parseInt(setting("refreshMinutes", 15), 10) || 15))

  readonly property var current: Model.smhiCurrentCondition(smhiReport, root.now, locationState.latitude, locationState.longitude)
  readonly property var forecastDays: Model.smhiForecastDays(smhiReport, Model.localDateKey(root.now), 3)

  readonly property string reportLocation: configuredLocation || (autoLocation ? detectedLocationState.name : "")
  readonly property string reportTempNum: current ? displayNumber(useImperial ? current.tempFRounded : current.tempCRounded) : ""
  readonly property string tempUnit: "°" + (useImperial ? "F" : "C")
  readonly property string barTempLabel: reportTempNum !== "" ? (reportTempNum + "°") : ""
  readonly property string reportFeels: current ? formatTemp(useImperial ? current.feelsLikeFRounded : current.feelsLikeCRounded) : ""
  readonly property string reportWind: current ? Model.formatWind(current.windSpeedMs, useImperial, Commons.I18n.formatNumber) : ""
  readonly property string reportGust: current && current.windGustMs !== null
    ? Model.formatWind(current.windGustMs, useImperial, Commons.I18n.formatNumber) : ""
  readonly property string reportHumidity: current && current.humidity !== "" ? (displayNumber(current.humidity) + "%") : ""
  readonly property string reportPrecip: current && current.precipitationRateMmH !== null
    ? Model.formatPrecipitation(current.precipitationRateMmH, Commons.I18n.formatNumber) : ""
  readonly property string reportCondition: {
    if (!current) return ""
    var key = Model.conditionKeyForSmhiCode(current.symbolCode)
    return key ? strings.t(key) : ""
  }
  readonly property string reportUpdated: smhiReport ? Model.localTimeHHMM(smhiReport.createdTime) : ""

  function displayNumber(value) {
    if (value === undefined || value === null || value === "") return ""
    return Commons.I18n.formatNumber(value)
  }

  function formatTemp(value) {
    return Model.formatTemp(value, useImperial, Commons.I18n.formatNumber)
  }

  function dayName(dateString) {
    var locale = Qt.locale(Commons.I18n.formatLocale)
    return Model.dayName(dateString, function(date) {
      return locale.standaloneDayName(date.getDay(), Locale.LongFormat)
    })
  }

  function bareTempForDay(day, kind) {
    return Model.bareTempForDay(day, kind, useImperial, Commons.I18n.formatNumber)
  }

  function dayIcon(day) {
    return Model.dayIcon(day)
  }

  function notifyCurrentWeather() {
    if (!current) {
      notifyProc.command = ["omarchy-notification-send", strings.t("title"), strings.t("status.unavailable")]
      notifyProc.running = true
      return
    }
    var loc = Model.sanitizeText(reportLocation || strings.t("title"), 60)
    var temp = formatTemp(useImperial ? current.tempFRounded : current.tempCRounded)
    var summary = strings.t("notification.body")
      .arg(loc)
      .arg(temp)
      .arg(reportWind)
    if (reportCondition !== "") summary = summary + " · " + reportCondition
    notifyProc.command = ["omarchy-notification-send", strings.t("title"), summary]
    notifyProc.running = true
  }

  function refresh(force) {
    root.now = new Date()
    smhiRetries = 0
    smhiRetryTimer.stop()
    if (detectingLocation && !hasCoordinates) return
    if (!hasCoordinates) {
      if (autoLocation) detectLocation()
      else if (locationState.name !== "") resolveNamedLocation(locationState.name)
      return
    }
    fetchSmhi(force === true)
  }

  function fetchSmhi(force) {
    var url = Model.smhiForecastUrl(locationState.latitude, locationState.longitude)
    if (!url) return
    if (smhiProc.running && !force) return
    errorKey = ""
    fetchInFlight = true
    smhiFetchGen++
    var gen = smhiFetchGen
    var cmd = [
      "curl", "-sS",
      "--max-time", "10",
      "--max-filesize", "524288",
      "-A", root.userAgent,
      "-w", "\n%{http_code}",
      url
    ]
    if (smhiProc.running) {
      // Stop the in-flight request while smhiActiveGen still holds the old
      // generation so its closing stream is ignored, then start on next tick.
      smhiProc.running = false
      Qt.callLater(function() {
        if (gen !== root.smhiFetchGen) return
        root.smhiActiveGen = gen
        smhiProc.command = cmd
        smhiProc.running = true
      })
    } else {
      smhiActiveGen = gen
      smhiProc.command = cmd
      smhiProc.running = true
    }
  }

  function detectLocation() {
    if (locationProc.running) return
    detectingLocation = true
    locationProc.running = true
  }

  function resolveNamedLocation(name) {
    var query = Model.sanitizeText(name, 80)
    if (query.length < 2 || namedResolveProc.running) return
    namedResolveProc.command = [
      "curl", "-fsS",
      "--max-time", "5",
      "--max-filesize", "65536",
      "-A", root.userAgent,
      "https://geocoding-api.open-meteo.com/v1/search?name=" + encodeURIComponent(query) + "&count=1&language=en&format=json"
    ]
    namedResolveProc.running = true
  }

  function scheduleSmhiRetry() {
    if (smhiRetries >= 3) {
      if (!smhiReport) errorKey = "error.unavailable"
      return
    }
    smhiRetries++
    smhiRetryTimer.restart()
  }

  // ---- Location editing ----
  function locationInput() {
    return panel.loadedContent ? panel.loadedContent.locationField : null
  }

  function startEditingLocation() {
    editingLocation = true
    savingLocation = false
    savingLocationQueryStarted = false
    locationSuggestions = []
    suggestionIndex = 0
    Qt.callLater(function() {
      var locationField = root.locationInput()
      if (!locationField) return
      locationField.text = root.configuredLocation
      locationField.selectAll()
      locationField.forceActiveFocus()
    })
  }

  function cancelEditingLocation() {
    editingLocation = false
    savingLocation = false
    savingLocationQueryStarted = false
    locationSuggestions = []
    geocodeDebounce.stop()
    Qt.callLater(function() { if (panel.loadedContent) panel.loadedContent.forceActiveFocus() })
  }

  function commitLocation() {
    var locationField = root.locationInput()
    if (!locationField) return
    var location = Model.locationCommit(locationField.text, locationSuggestions, suggestionIndex)
    if (location.name === "") {
      clearLocation()
      return
    }
    savingLocation = true
    savingLocationQueryStarted = false
    configuredLocationState = {
      name: location.name,
      latitude: location.latitude,
      longitude: location.longitude
    }
    persistLocation(location.name, location.latitude, location.longitude)
  }

  function clearLocation() {
    persistLocation("", null, null)
    cancelEditingLocation()
  }

  function pickSuggestion(suggestion) {
    if (!suggestion) return
    savingLocation = true
    savingLocationQueryStarted = false
    configuredLocationState = {
      name: suggestion.name,
      latitude: suggestion.latitude,
      longitude: suggestion.longitude
    }
    persistLocation(suggestion.name, suggestion.latitude, suggestion.longitude)
  }

  function finishSavingLocation() {
    if (savingLocation && savingLocationQueryStarted) cancelEditingLocation()
  }

  function persistLocation(name, latitude, longitude) {
    if (name && latitude !== null && longitude !== null)
      locationSaveProc.command = ["omarchy-weather-location", "--set", name, latitude + "," + longitude]
    else if (name)
      locationSaveProc.command = ["omarchy-weather-location", "--set", name]
    else
      locationSaveProc.command = ["omarchy-weather-location", "--clear"]
    locationSaveProc.running = true
  }

  function restartGeocodeDebounce() {
    geocodeDebounce.restart()
  }

  function requestGeocode() {
    var locationField = root.locationInput()
    var query = locationField ? locationField.text.trim() : ""
    if (query.length < 2) {
      locationSuggestions = []
      return
    }
    geocodePendingQuery = query
    if (!geocodeProc.running) startGeocode()
  }

  function startGeocode() {
    geocodeActiveQuery = geocodePendingQuery
    geocodeProc.command = [
      "curl", "-fsS",
      "--max-time", "5",
      "--max-filesize", "65536",
      "-A", root.userAgent,
      "https://geocoding-api.open-meteo.com/v1/search?name=" + encodeURIComponent(geocodeActiveQuery) + "&count=5&language=en&format=json"
    ]
    geocodeProc.running = true
  }

  Process {
    id: smhiProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (root.smhiActiveGen !== root.smhiFetchGen) return
        root.fetchInFlight = false
        var response = Model.splitCurlResponse(text)
        if (response.status === 404 || response.status === 400) {
          root.smhiReport = null
          root.errorKey = "error.outOfCoverage"
          root.smhiRetries = 0
          if (root.label === "") root.label = ""
          root.finishSavingLocation()
          return
        }
        if (response.status < 200 || response.status >= 300 || !response.body) {
          root.scheduleSmhiRetry()
          return
        }
        var parsed = Model.parseSmhiReport(response.body)
        if (!parsed) {
          root.scheduleSmhiRetry()
          return
        }
        root.errorKey = ""
        root.now = new Date()
        root.smhiReport = parsed
        var cur = Model.smhiCurrentCondition(parsed, root.now, root.locationState.latitude, root.locationState.longitude)
        root.label = Model.currentIcon(cur, root.label || "")
        root.smhiRetries = 0
        root.finishSavingLocation()
      }
    }
  }

  Timer {
    id: smhiRetryTimer
    interval: 2500
    onTriggered: root.fetchSmhi()
  }

  Process {
    id: namedResolveProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var matches = Model.parseGeocodingResults(text)
        if (matches.length > 0) {
          var first = matches[0]
          root.configuredLocationState = {
            name: root.configuredLocation || first.name,
            latitude: first.latitude,
            longitude: first.longitude
          }
        } else {
          root.errorKey = "error.unavailable"
          root.finishSavingLocation()
        }
      }
    }
  }

  Process {
    id: geocodeProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.locationSuggestions = root.editingLocation ? Model.parseGeocodingResults(text) : []
        root.suggestionIndex = 0
        if (root.geocodePendingQuery !== root.geocodeActiveQuery) Qt.callLater(root.startGeocode)
      }
    }
  }

  Timer {
    id: geocodeDebounce
    interval: 300
    onTriggered: root.requestGeocode()
  }

  Process {
    id: locationSaveProc
    onExited: function(exitCode) {
      if (exitCode !== 0 || !root.savingLocation) return
      locationFile.reload()
      if (!root.savingLocationQueryStarted) {
        root.savingLocationQueryStarted = true
        root.smhiRetries = 0
        root.smhiFetchGen++
        smhiProc.running = false
        Qt.callLater(function() { root.refresh(true) })
      }
    }
  }

  Process {
    id: locationProc
    command: ["curl", "-fsS", "--max-time", "4", "--max-filesize", "4096", "https://geo.omarchy.org/"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.detectingLocation = false
        var detected = Model.parseLocationFile(text)
        var key = Model.locationKey(detected)
        if (key !== "" && key !== root.locationKey)
          root.detectedLocationState = detected
        else if (root.hasCoordinates)
          root.refresh()
      }
    }
  }

  Process {
    id: notifyProc
  }

  readonly property bool online: Networking.connectivity === NetworkConnectivity.Full
  onOnlineChanged: if (online && autoRefresh) refreshTimer.restart()

  Timer {
    id: refreshTimer
    interval: root.refreshMinutes * 60 * 1000
    running: root.autoRefresh
    repeat: true
    triggeredOnStart: true
    onTriggered: {
      if (root.autoLocation) root.detectLocation()
      root.refresh()
    }
  }

  ShellIpc {
    target: root.ipcTarget

    function open(): void { root.openFromHotkey() }
    function close(): void { root.close() }
    function show(): void { root.openFromHotkey() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): void { root.refresh() }
    function edit(): void { root.openFromHotkey(); root.startEditingLocation() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    centerOnBar: false
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(496))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      id: keyCatcher
      property alias locationField: weatherColumn.locationField
      implicitHeight: weatherColumn.implicitHeight
      anchors.fill: parent
      blocked: root.editingLocation
      onReturnRequested: root.startEditingLocation()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Flickable {
        id: weatherScroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: weatherColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        PanelCard {
          id: weatherColumn
          width: weatherScroll.width
          panelRoot: root
          strings: strings
        }
      }
    }
  }
}
