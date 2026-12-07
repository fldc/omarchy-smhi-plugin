import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Column {
  id: settingsView

  required property var panelRoot
  required property var strings
  property alias locationField: locationField

  spacing: Style.space(12)

  TextMetrics {
    id: autoLabelMetrics
    font.family: panelRoot.uiFont
    font.pixelSize: Style.font.bodySmall
    text: strings.t("settings.autoButton")
  }

  // ---- Location section ----
  Column {
    width: parent.width
    spacing: Style.space(6)

    Item {
      width: parent.width
      height: locationHeader.implicitHeight

      Text {
        id: locationHeader
        anchors.left: parent.left
        anchors.leftMargin: Style.space(16)
        textFormat: Text.PlainText
        text: strings.t("settings.location")
        color: Qt.darker(panelRoot.fgColor, 1.45)
        font.family: panelRoot.uiFont
        font.pixelSize: Style.font.caption
        font.letterSpacing: 1
      }

      Text {
        anchors.right: parent.right
        anchors.rightMargin: Style.space(16)
        textFormat: Text.PlainText
        text: panelRoot.autoLocation
          ? strings.t("settings.locationAuto")
          : strings.t("settings.locationPinned")
        color: Qt.darker(panelRoot.fgColor, 1.6)
        font.family: panelRoot.uiFont
        font.pixelSize: Style.font.caption
      }
    }

    Row {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.leftMargin: Style.space(16)
      anchors.rightMargin: Style.space(16)
      spacing: Style.space(8)

      TextField {
        id: locationField
        width: parent.width - autoBtn.width - Style.space(8)
        enabled: !panelRoot.savingLocation
        placeholderText: strings.t("searchCity")
        foreground: panelRoot.fgColor
        font.family: panelRoot.uiFont

        onTextChanged: if (panelRoot.settingsOpen && !panelRoot.savingLocation) panelRoot.restartGeocodeDebounce()

        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Escape) {
            if (panelRoot.locationSuggestions.length > 0) {
              panelRoot.clearSuggestions()
            } else {
              panelRoot.closeSettings()
            }
            event.accepted = true
          } else if (event.key === Qt.Key_Down) {
            if (panelRoot.suggestionIndex < panelRoot.locationSuggestions.length - 1) panelRoot.suggestionIndex++
            event.accepted = true
          } else if (event.key === Qt.Key_Up) {
            if (panelRoot.suggestionIndex > 0) panelRoot.suggestionIndex--
            event.accepted = true
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            panelRoot.commitLocation()
            event.accepted = true
          }
        }
      }

      Button {
        id: autoBtn
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(implicitWidth, Math.ceil(autoLabelMetrics.width) + horizontalPadding * 2 + Style.space(4))
        bordered: true
        text: panelRoot.savingLocation ? "" : strings.t("settings.autoButton")
        iconText: panelRoot.savingLocation ? "󰦖" : ""
        iconSpinning: panelRoot.savingLocation && !Style.reduceMotion
        enabled: !panelRoot.savingLocation && !panelRoot.autoLocation
        opacity: enabled ? 1.0 : 0.45
        foreground: panelRoot.fgColor
        fontFamily: panelRoot.uiFont
        fontSize: Style.font.bodySmall
        tooltipText: strings.t("settings.autoTooltip")
        onClicked: panelRoot.clearLocation()
      }
    }

    // Geocoding suggestions list
    Column {
      visible: !panelRoot.savingLocation && panelRoot.locationSuggestions.length > 0
      width: parent.width
      spacing: 0

      Repeater {
        model: panelRoot.locationSuggestions

        Rectangle {
          required property var modelData
          required property int index
          width: parent.width
          height: suggestionRow.implicitHeight + Style.space(10)
          radius: Style.cornerRadius
          color: index === panelRoot.suggestionIndex ? Style.hoverFillFor(panelRoot.fgColor, Commons.Color.accent) : "transparent"

          Row {
            id: suggestionRow
            anchors.left: parent.left
            anchors.leftMargin: Style.space(16)
            anchors.right: parent.right
            anchors.rightMargin: Style.space(16)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(8)

            Text {
              id: suggestionName
              textFormat: Text.PlainText
              text: modelData.name
              color: index === panelRoot.suggestionIndex ? Style.hoverStateColor(panelRoot.fgColor, Commons.Color.accent) : panelRoot.fgColor
              font.family: panelRoot.uiFont
              font.pixelSize: Style.font.body
              width: Math.min(implicitWidth, Math.max(Style.space(60), suggestionRow.width * 0.65))
              elide: Text.ElideRight
            }
            Text {
              textFormat: Text.PlainText
              visible: text !== ""
              text: modelData.description
              color: Qt.darker(panelRoot.fgColor, 1.5)
              font.family: panelRoot.uiFont
              font.pixelSize: Style.font.bodySmall
              anchors.verticalCenter: parent.verticalCenter
              width: Math.max(0, suggestionRow.width - suggestionName.width - suggestionRow.spacing)
              elide: Text.ElideRight
            }
          }

          MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPositionChanged: panelRoot.suggestionIndex = index
            onClicked: panelRoot.pickSuggestion(modelData)
          }
        }
      }
    }
  }

  // ---- Divider ----
  Rectangle {
    width: parent.width
    height: Style.spacing.hairline
    color: panelRoot.fgColor
    opacity: 0.12
  }

  // ---- Show temperature in bar ----
  Item {
    width: parent.width
    height: Math.max(barTempLabelCol.implicitHeight, barTempSwitch.implicitHeight)

    Column {
      id: barTempLabelCol
      anchors.left: parent.left
      anchors.leftMargin: Style.space(16)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(2)

      Text {
        textFormat: Text.PlainText
        text: strings.t("settings.showTemperature")
        color: panelRoot.fgColor
        font.family: panelRoot.uiFont
        font.pixelSize: Style.font.body
      }
    }

    ToggleSwitch {
      id: barTempSwitch
      anchors.right: parent.right
      anchors.rightMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      checked: panelRoot.showTemperature
      foreground: panelRoot.fgColor
      onToggled: panelRoot.setBarSetting("showTemperature", !panelRoot.showTemperature)
    }
  }

  // ---- Units ----
  Item {
    width: parent.width
    height: Math.max(unitsLabel.implicitHeight, unitsGroup.implicitHeight)

    Text {
      id: unitsLabel
      anchors.left: parent.left
      anchors.leftMargin: Style.space(16)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: strings.t("settings.units")
      color: panelRoot.fgColor
      font.family: panelRoot.uiFont
      font.pixelSize: Style.font.body
    }

    ButtonGroup {
      id: unitsGroup
      anchors.right: parent.right
      anchors.rightMargin: Style.space(16)
      anchors.verticalCenter: parent.verticalCenter
      foreground: panelRoot.fgColor
      fontFamily: panelRoot.uiFont
      fontSize: Style.font.bodySmall
      value: panelRoot.unitSetting
      options: [
        { value: "metric", label: "°C · m/s" },
        { value: "imperial", label: "°F · mph" }
      ]
      onChanged: function(v) { panelRoot.setBarSetting("unit", v) }
    }
  }

  // ---- Automatic refresh ----
  Item {
    width: parent.width
    height: Math.max(autoRefreshLabel.implicitHeight, autoRefreshSwitch.implicitHeight)

    Text {
      id: autoRefreshLabel
      anchors.left: parent.left
      anchors.leftMargin: Style.space(16)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: strings.t("settings.autoRefresh")
      color: panelRoot.fgColor
      font.family: panelRoot.uiFont
      font.pixelSize: Style.font.body
    }

    ToggleSwitch {
      id: autoRefreshSwitch
      anchors.right: parent.right
      anchors.rightMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      checked: panelRoot.autoRefresh
      foreground: panelRoot.fgColor
      onToggled: panelRoot.setBarSetting("autoRefresh", !panelRoot.autoRefresh)
    }
  }

  // ---- Refresh interval ----
  Item {
    width: parent.width
    height: Math.max(intervalLabel.implicitHeight, intervalGroup.implicitHeight)
    opacity: panelRoot.autoRefresh ? 1.0 : 0.45

    Text {
      id: intervalLabel
      anchors.left: parent.left
      anchors.leftMargin: Style.space(16)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: strings.t("settings.refreshInterval")
      color: panelRoot.fgColor
      font.family: panelRoot.uiFont
      font.pixelSize: Style.font.body
    }

    ButtonGroup {
      id: intervalGroup
      anchors.right: parent.right
      anchors.rightMargin: Style.space(16)
      anchors.verticalCenter: parent.verticalCenter
      enabled: panelRoot.autoRefresh
      foreground: panelRoot.fgColor
      fontFamily: panelRoot.uiFont
      fontSize: Style.font.bodySmall
      value: String(panelRoot.refreshMinutes)
      options: {
        var presets = [5, 15, 30, 60]
        if (presets.indexOf(panelRoot.refreshMinutes) === -1) {
          presets.push(panelRoot.refreshMinutes)
          presets.sort(function(a, b) { return a - b })
        }
        return presets.map(function(m) { return { value: String(m), label: m + "m" } })
      }
      onChanged: function(v) {
        var mins = parseInt(v, 10)
        if (!isNaN(mins)) panelRoot.setBarSetting("refreshMinutes", mins)
      }
    }
  }

  // ---- Footer: Refresh now ----
  Rectangle {
    width: parent.width
    height: Style.spacing.hairline
    color: panelRoot.fgColor
    opacity: 0.12
  }

  Item {
    width: parent.width
    height: refreshNowBtn.implicitHeight

    Text {
      anchors.left: parent.left
      anchors.leftMargin: Style.space(16)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: "SMHI SNOW1g v1"
      color: Qt.darker(panelRoot.fgColor, 1.6)
      font.family: panelRoot.uiFont
      font.pixelSize: Style.font.caption
    }

    Button {
      id: refreshNowBtn
      anchors.right: parent.right
      anchors.rightMargin: Style.space(16)
      anchors.verticalCenter: parent.verticalCenter
      bordered: true
      iconText: "󰑐"
      iconSpinning: panelRoot.fetchInFlight && !Style.reduceMotion
      text: strings.t("settings.refreshNow")
      foreground: panelRoot.fgColor
      fontFamily: panelRoot.uiFont
      fontSize: Style.font.bodySmall
      onClicked: panelRoot.refresh(true)
    }
  }
}
