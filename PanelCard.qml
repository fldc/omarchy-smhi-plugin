import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Column {
  id: cardContent

  required property var panelRoot
  required property var strings
  property alias locationField: locationField

  function formatPlaceholder(key, value) {
    if (!value) return ""
    var tpl = strings.t(key)
    return tpl.indexOf("%1") !== -1 ? tpl.arg(value) : ""
  }

  spacing: Style.space(14)

  // ---- Hero row: big icon + temp + condition on the left; location and stats stacked on the right.
  Item {
    width: parent.width
    height: Math.max(heroLeft.implicitHeight, heroRight.implicitHeight)

    Row {
      id: heroLeft
      anchors.left: parent.left
      anchors.leftMargin: Style.space(16)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(14)

      Text {
        id: heroIcon
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 2
        text: panelRoot.label || "—"
        color: panelRoot.fgColor
        font.family: panelRoot.uiFont
        font.pixelSize: 64
      }

      Column {
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(0)

        Row {
          spacing: Style.space(2)
          LayoutMirroring.enabled: false

          Text {
            id: tempBig
            textFormat: Text.PlainText
            text: panelRoot.reportTempNum || "—"
            color: panelRoot.fgColor
            font.family: panelRoot.uiFont
            font.pixelSize: 56
            font.bold: true
          }
          Text {
            textFormat: Text.PlainText
            text: panelRoot.current ? panelRoot.tempUnit : ""
            color: panelRoot.fgColor
            font.family: panelRoot.uiFont
            font.pixelSize: Style.font.display
            anchors.top: tempBig.top
            anchors.topMargin: Style.space(10)
          }
        }

        Text {
          visible: panelRoot.reportCondition !== ""
          textFormat: Text.PlainText
          text: panelRoot.reportCondition
          color: Qt.darker(panelRoot.fgColor, 1.45)
          font.family: panelRoot.uiFont
          font.pixelSize: Style.font.bodySmall
          width: Math.min(implicitWidth, Style.space(165))
          elide: Text.ElideRight
        }
      }
    }

    Column {
      id: heroRight
      width: Math.max(weatherStats.implicitWidth, locationDisplayRow.implicitWidth, panelRoot.editingLocation ? Style.space(214) : 0)
      anchors.right: parent.right
      anchors.rightMargin: Style.space(20)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(12)

      Row {
        id: locationDisplayRow
        visible: !panelRoot.editingLocation && panelRoot.reportLocation !== ""
        spacing: Style.space(6)

        TapHandler {
          onTapped: panelRoot.startEditingLocation()
        }
        HoverHandler {
          cursorShape: Qt.PointingHandCursor
        }

        Text {
          textFormat: Text.PlainText
          text: ""
          color: Qt.darker(panelRoot.fgColor, 1.4)
          font.family: panelRoot.uiFont
          font.pixelSize: Style.font.body
          anchors.verticalCenter: parent.verticalCenter
        }
        Text {
          textFormat: Text.PlainText
          text: (panelRoot.reportLocation || "").toUpperCase()
          color: Qt.darker(panelRoot.fgColor, 1.4)
          font.family: panelRoot.uiFont
          font.pixelSize: Style.font.body
          font.letterSpacing: 1
          anchors.verticalCenter: parent.verticalCenter
        }
      }

      Row {
        visible: panelRoot.editingLocation
        spacing: Style.space(6)

        TextField {
          id: locationField
          width: Style.space(190)
          enabled: !panelRoot.savingLocation
          placeholderText: strings.t("searchCity")
          foreground: panelRoot.fgColor
          font.family: panelRoot.uiFont

          onTextChanged: if (panelRoot.editingLocation && !panelRoot.savingLocation) panelRoot.restartGeocodeDebounce()

          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
              panelRoot.cancelEditingLocation()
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

        Rectangle {
          width: Style.space(18)
          height: Style.space(18)
          anchors.verticalCenter: parent.verticalCenter
          radius: Math.min(4, Style.cornerRadius)
          color: !panelRoot.savingLocation && clearLocationArea.containsMouse ? Style.hoverFillFor(panelRoot.fgColor, Commons.Color.accent) : "transparent"

          Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: panelRoot.savingLocation ? "󰦖" : "✕"
            font.family: panelRoot.uiFont
            color: Qt.darker(panelRoot.fgColor, 1.4)
            font.pixelSize: Style.font.bodySmall

            RotationAnimator on rotation {
              running: panelRoot.savingLocation && !Style.reduceMotion
              from: 0; to: 360
              duration: Style.duration(800)
              loops: Animation.Infinite
            }
          }

          MouseArea {
            id: clearLocationArea
            anchors.fill: parent
            enabled: !panelRoot.savingLocation
            hoverEnabled: true
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: panelRoot.clearLocation()
          }
        }
      }

      Row {
        id: weatherStats
        visible: !!panelRoot.current
        spacing: Style.space(28)

        Column {
          spacing: Style.space(5)
          Text {
            text: strings.t("feels")
            textFormat: Text.PlainText
            color: Qt.darker(panelRoot.fgColor, 1.5)
            font.family: panelRoot.uiFont
            font.pixelSize: Style.font.bodySmall
            font.letterSpacing: 1
          }
          Text {
            textFormat: Text.PlainText
            text: panelRoot.reportFeels
            color: panelRoot.fgColor
            font.family: panelRoot.uiFont
            font.pixelSize: Style.font.title
          }
        }

        Column {
          spacing: Style.space(5)
          Text {
            text: strings.t("wind")
            textFormat: Text.PlainText
            color: Qt.darker(panelRoot.fgColor, 1.5)
            font.family: panelRoot.uiFont
            font.pixelSize: Style.font.bodySmall
            font.letterSpacing: 1
          }
          Text {
            textFormat: Text.PlainText
            text: panelRoot.reportWind
            color: panelRoot.fgColor
            font.family: panelRoot.uiFont
            font.pixelSize: Style.font.title
          }
        }

        Column {
          spacing: Style.space(5)
          Text {
            text: strings.t("humid")
            textFormat: Text.PlainText
            color: Qt.darker(panelRoot.fgColor, 1.5)
            font.family: panelRoot.uiFont
            font.pixelSize: Style.font.bodySmall
            font.letterSpacing: 1
          }
          Text {
            textFormat: Text.PlainText
            text: panelRoot.reportHumidity
            color: panelRoot.fgColor
            font.family: panelRoot.uiFont
            font.pixelSize: Style.font.title
          }
        }
      }
    }
  }

  // ---- Geocoding suggestions while the location is being edited.
  Column {
    visible: panelRoot.editingLocation && !panelRoot.savingLocation && panelRoot.locationSuggestions.length > 0
    width: parent.width
    spacing: 0

    Repeater {
      model: panelRoot.locationSuggestions

      Rectangle {
        required property var modelData
        required property int index
        width: parent.width
        height: suggestionRow.implicitHeight + Style.space(12)
        radius: Style.cornerRadius
        color: index === panelRoot.suggestionIndex ? Style.hoverFillFor(panelRoot.fgColor, Commons.Color.accent) : "transparent"

        Row {
          id: suggestionRow
          anchors.left: parent.left
          anchors.leftMargin: Style.space(16)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            text: modelData.name
            color: index === panelRoot.suggestionIndex ? Style.hoverStateColor(panelRoot.fgColor, Commons.Color.accent) : panelRoot.fgColor
            font.family: panelRoot.uiFont
            font.pixelSize: Style.font.body
          }
          Text {
            textFormat: Text.PlainText
            visible: text !== ""
            text: modelData.description
            color: Qt.darker(panelRoot.fgColor, 1.5)
            font.family: panelRoot.uiFont
            font.pixelSize: Style.font.bodySmall
            anchors.verticalCenter: parent.verticalCenter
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

  Text {
    visible: !panelRoot.current
    width: parent.width - Style.space(16)
    leftPadding: Style.space(16)
    wrapMode: Text.WordWrap
    text: panelRoot.errorKey !== "" ? strings.t(panelRoot.errorKey) : strings.t("fetching")
    textFormat: Text.PlainText
    color: Qt.darker(panelRoot.fgColor, 1.5)
    font.family: panelRoot.uiFont
    font.pixelSize: Style.font.bodySmall
    font.italic: true
  }

  // ---- Divider between current conditions and forecast.
  Rectangle {
    visible: panelRoot.forecastDays.length > 0
    width: parent.width
    height: Style.spacing.hairline
    color: panelRoot.fgColor
    opacity: 0.12
  }

  // ---- 3-day forecast row.
  Item {
    visible: panelRoot.forecastDays.length > 0
    width: parent.width
    height: forecastRow.height

    Row {
      id: forecastRow
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Style.space(44)

      Repeater {
        model: panelRoot.forecastDays

        Row {
          required property var modelData
          required property int index
          spacing: Style.space(10)

          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: panelRoot.dayIcon(modelData)
            color: panelRoot.fgColor
            font.family: panelRoot.uiFont
            font.pixelSize: Style.font.display
          }

          Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Text {
              textFormat: Text.PlainText
              text: panelRoot.dayName(modelData.date).toUpperCase()
              color: Qt.darker(panelRoot.fgColor, 1.4)
              font.family: panelRoot.uiFont
              font.pixelSize: Style.font.caption
              font.letterSpacing: 1
            }

            Row {
              spacing: Style.space(6)

              Text {
                textFormat: Text.PlainText
                text: panelRoot.bareTempForDay(modelData, "max")
                color: panelRoot.fgColor
                font.family: panelRoot.uiFont
                font.pixelSize: Style.font.body
              }
              Text {
                textFormat: Text.PlainText
                text: panelRoot.bareTempForDay(modelData, "min")
                color: Qt.darker(panelRoot.fgColor, 1.5)
                font.family: panelRoot.uiFont
                font.pixelSize: Style.font.body
              }
            }
          }
        }
      }
    }
  }

  // ---- Subtle SMHI details & attribution footer.
  Item {
    visible: !!panelRoot.current
    width: parent.width
    height: footerLeft.implicitHeight

    Row {
      id: footerLeft
      anchors.left: parent.left
      anchors.leftMargin: Style.space(16)
      spacing: Style.space(12)

      Text {
        textFormat: Text.PlainText
        visible: text !== ""
        text: cardContent.formatPlaceholder("gust", panelRoot.reportGust)
        color: Qt.darker(panelRoot.fgColor, 1.6)
        font.family: panelRoot.uiFont
        font.pixelSize: Style.font.caption
      }

      Text {
        textFormat: Text.PlainText
        visible: text !== ""
        text: cardContent.formatPlaceholder("precip", panelRoot.reportPrecip)
        color: Qt.darker(panelRoot.fgColor, 1.6)
        font.family: panelRoot.uiFont
        font.pixelSize: Style.font.caption
      }
    }

    Text {
      anchors.right: parent.right
      anchors.rightMargin: Style.space(20)
      textFormat: Text.PlainText
      text: cardContent.formatPlaceholder("sourceUpdated", panelRoot.reportUpdated) || "SMHI SNOW1g"
      color: Qt.darker(panelRoot.fgColor, 1.6)
      font.family: panelRoot.uiFont
      font.pixelSize: Style.font.caption
    }
  }
}
