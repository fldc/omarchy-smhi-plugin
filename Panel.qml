import QtQuick
import Quickshell
import Quickshell.Io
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

  // Prefer the shell-managed shared service so multi-monitor setups poll SMHI
  // once and stay in sync. Fall back to a local instance in standalone previews.
  readonly property var sharedService: root.bar && root.bar.shell && typeof root.bar.shell.serviceFor === "function"
    ? root.bar.shell.serviceFor("fredrik.smhi-weather")
    : null

  Loader {
    id: localServiceLoader
    active: !root.sharedService
    source: Qt.resolvedUrl("Service.qml")
    onLoaded: root.syncServiceSettings()
  }

  readonly property var service: root.sharedService || localServiceLoader.item

  readonly property bool useImperial: Model.shouldUseImperial(setting("unit", ""), Qt.locale().name)
  readonly property bool autoRefresh: setting("autoRefresh", true) !== false
  readonly property int refreshMinutes: Math.max(5, Math.min(180, parseInt(setting("refreshMinutes", 15), 10) || 15))

  function syncServiceSettings() {
    if (service && typeof service.configure === "function")
      service.configure(root.autoRefresh, root.refreshMinutes)
  }

  onServiceChanged: syncServiceSettings()
  onAutoRefreshChanged: syncServiceSettings()
  onRefreshMinutesChanged: syncServiceSettings()

  Connections {
    target: root.service
    function onLocationSaveFinished() {
      if (root.editingLocation) root.cancelEditingLocation()
    }
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  function open() {
    openedFromHotkey = false
    if (service) service.touchNow()
    root.controller.show()
    if (service) {
      service.reloadLocation()
      service.refresh(false)
    }
  }

  function openFromHotkey() {
    openedFromHotkey = true
    if (service) service.touchNow()
    root.controller.show()
    if (service) {
      service.reloadLocation()
      service.refresh(false)
    }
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

  function refresh(force) {
    if (service) service.refresh(force === true)
  }

  // Click-to-edit state for the location label (per-panel UI state).
  property bool editingLocation: false
  readonly property bool savingLocation: service ? service.savingLocation : false
  property var locationSuggestions: []
  property int suggestionIndex: 0
  property string geocodePendingQuery: ""
  property string geocodeActiveQuery: ""

  readonly property string label: service ? service.label : ""
  readonly property string errorKey: service ? service.errorKey : ""
  readonly property string configuredLocation: service ? service.configuredLocation : ""
  readonly property var current: service ? service.current : null
  readonly property var forecastDays: service ? service.forecastDays : []

  readonly property string reportLocation: service ? service.reportLocation : ""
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
  readonly property string reportUpdated: service ? service.reportUpdated : ""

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

  // ---- Location editing ----
  function locationInput() {
    return panel.loadedContent ? panel.loadedContent.locationField : null
  }

  function startEditingLocation() {
    editingLocation = true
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
    if (service) service.setLocation(location.name, location.latitude, location.longitude)
  }

  function clearLocation() {
    if (service) service.clearLocation()
    cancelEditingLocation()
  }

  function pickSuggestion(suggestion) {
    if (!suggestion) return
    if (service) service.setLocation(suggestion.name, suggestion.latitude, suggestion.longitude)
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
    id: notifyProc
  }

  ShellIpc {
    target: root.ipcTarget

    function open(): void { root.openFromHotkey() }
    function close(): void { root.close() }
    function show(): void { root.openFromHotkey() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): void { root.refresh(true) }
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
