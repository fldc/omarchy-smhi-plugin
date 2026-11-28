import QtQuick
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "fredrik.smhi-weather"

  // Optional overrides for previewing states (e.g. `omarchy agent look plugin --set label=`).
  property string label: ""
  property string tempLabel: ""

  readonly property bool showTemperature: panelLoader.item
    ? panelLoader.item.showTemperature
    : (setting("showTemperature", false) === true)
  readonly property string activeIcon: root.label !== "" ? root.label : (panelLoader.item ? panelLoader.item.label : "")
  readonly property string activeTemp: root.vertical ? "" : (root.tempLabel !== "" ? root.tempLabel
    : (root.showTemperature && panelLoader.item ? panelLoader.item.barTempLabel : ""))

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
  }

  function refresh() {
    if (panelLoader.item && panelLoader.item.refresh) panelLoader.item.refresh()
  }

  function togglePanel() {
    if (panelLoader.item && panelLoader.item.toggle) panelLoader.item.toggle()
  }

  // Shape contract for shell.summon/hide/toggle routing.
  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false

  function open() {
    if (panelLoader.item && panelLoader.item.openFromHotkey) panelLoader.item.openFromHotkey()
  }

  function close() {
    if (panelLoader.item && panelLoader.item.close) panelLoader.item.close()
  }

  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

  function closeForPopoutSwitch() {
    if (panelLoader.item) panelLoader.item.closeForPopoutSwitch()
  }

  visible: activeIcon !== ""
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  TextMetrics {
    id: tempMetrics
    font.family: button.fontFamily
    font.pixelSize: button.fontSize
    text: root.activeTemp
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.activeIcon
    labelText: root.activeTemp
    slotSize: Style.bar.statusSlot
    fixedWidth: vertical ? -1
      : (root.activeTemp !== ""
        ? Math.ceil(canvasSize + tempMetrics.width + Style.space(4) + scaledHorizontalMargin * 2)
        : slotSize)
    tooltipText: ""

    onPressed: function(b) {
      if (b === Qt.RightButton) {
        if (panelLoader.item && panelLoader.item.notifyCurrentWeather)
          panelLoader.item.notifyCurrentWeather()
      } else if (b === Qt.MiddleButton) {
        root.refresh()
      } else {
        root.togglePanel()
      }
    }
  }
}
