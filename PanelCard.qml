import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: cardContent

  required property var panelRoot
  required property var strings
  readonly property var locationField: settingsLoader.item ? settingsLoader.item.locationField : null

  implicitHeight: panelRoot.settingsOpen ? settingsColumn.implicitHeight : weatherColumn.implicitHeight

  function formatPlaceholder(key, value) {
    if (!value) return ""
    var tpl = strings.t(key)
    return tpl.indexOf("%1") !== -1 ? tpl.arg(value) : ""
  }

  // ---- Main weather view ----
  Column {
    id: weatherColumn
    visible: !panelRoot.settingsOpen
    width: parent.width
    spacing: Style.space(14)

    // ---- Hero row: big icon + temp + condition on the left; location and stats stacked on the right.
    Item {
      id: heroRow
      width: parent.width
      height: Math.max(heroLeft.implicitHeight, heroRight.implicitHeight)

      readonly property real rightColumnWidth: Math.max(weatherStats.implicitWidth, Style.space(170))
      readonly property real leftColumnMaxWidth: Math.max(Style.space(140), width - rightColumnWidth - Style.space(48))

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
            width: Math.min(implicitWidth, Math.max(Style.space(80), heroRow.leftColumnMaxWidth - heroIcon.implicitWidth - Style.space(14)))
            elide: Text.ElideRight
          }
        }
      }

      Column {
        id: heroRight
        readonly property real locationNeededWidth: locationPin.implicitWidth + Style.space(6) + locationText.implicitWidth + settingsToggleBtn.implicitWidth + Style.space(4)
        width: Math.max(weatherStats.implicitWidth, Math.min(locationNeededWidth, Style.space(195)))
        anchors.right: parent.right
        anchors.rightMargin: Style.space(20)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(12)

        Row {
          id: locationDisplayRow
          visible: panelRoot.reportLocation !== ""
          spacing: Style.space(6)

          TapHandler {
            onTapped: panelRoot.openSettings(true)
          }
          HoverHandler {
            cursorShape: Qt.PointingHandCursor
          }

          Text {
            id: locationPin
            textFormat: Text.PlainText
            text: ""
            color: Qt.darker(panelRoot.fgColor, 1.4)
            font.family: panelRoot.uiFont
            font.pixelSize: Style.font.body
            anchors.verticalCenter: parent.verticalCenter
          }
          Text {
            id: locationText
            textFormat: Text.PlainText
            text: (panelRoot.reportLocation || "").toUpperCase()
            color: Qt.darker(panelRoot.fgColor, 1.4)
            font.family: panelRoot.uiFont
            font.pixelSize: Style.font.body
            font.letterSpacing: 1
            // Reserve room on the right so the top-right settings gear never overlaps the city name.
            width: Math.min(
              implicitWidth,
              Math.max(Style.space(60), heroRight.width - locationPin.implicitWidth - Style.space(6) - settingsToggleBtn.implicitWidth - Style.space(4))
            )
            elide: Text.ElideRight
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        Row {
          id: weatherStats
          visible: !!panelRoot.current
          spacing: Style.space(22)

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

    // ---- Divider between current conditions and 24-hour forecast.
    Rectangle {
      visible: panelRoot.hourlyForecast.length >= 2
      width: parent.width
      height: Style.spacing.hairline
      color: panelRoot.fgColor
      opacity: 0.12
    }

    // ---- Next 24 hours temperature curve, precipitation bars, and hourly icons.
    HourlyForecastChart {
      visible: panelRoot.hourlyForecast.length >= 2
      width: parent.width
      panelRoot: cardContent.panelRoot
      strings: cardContent.strings
    }

    // ---- Divider between hourly and 3-day forecast.
    Rectangle {
      visible: panelRoot.forecastDays.length > 0
      width: parent.width
      height: Style.spacing.hairline
      color: panelRoot.fgColor
      opacity: 0.12
    }

    // ---- 3-day forecast section.
    Column {
      visible: panelRoot.forecastDays.length > 0
      width: parent.width
      spacing: Style.space(8)

      Item {
        width: parent.width
        height: next3DaysHeader.implicitHeight

        Text {
          id: next3DaysHeader
          anchors.left: parent.left
          anchors.leftMargin: Style.space(16)
          textFormat: Text.PlainText
          text: strings.t("next3Days")
          color: Qt.darker(panelRoot.fgColor, 1.45)
          font.family: panelRoot.uiFont
          font.pixelSize: Style.font.caption
          font.letterSpacing: 1
        }
      }

      Item {
        width: parent.width
        height: forecastRow.implicitHeight

        Row {
          id: forecastRow
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.leftMargin: Style.space(16)
          anchors.rightMargin: Style.space(16)

          Repeater {
            model: panelRoot.forecastDays

            Item {
              id: dayCell
              required property var modelData
              required property int index
              width: panelRoot.forecastDays.length > 0 ? forecastRow.width / panelRoot.forecastDays.length : 0
              height: dayContent.implicitHeight

              Row {
                id: dayContent
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Style.space(10)

                Text {
                  id: dayIconText
                  textFormat: Text.PlainText
                  anchors.verticalCenter: parent.verticalCenter
                  text: panelRoot.dayIcon(dayCell.modelData)
                  color: panelRoot.fgColor
                  font.family: panelRoot.uiFont
                  font.pixelSize: Style.font.display
                }

                Column {
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(2)

                  Text {
                    textFormat: Text.PlainText
                    text: panelRoot.dayName(dayCell.modelData.date).toUpperCase()
                    color: Qt.darker(panelRoot.fgColor, 1.4)
                    font.family: panelRoot.uiFont
                    font.pixelSize: Style.font.caption
                    font.letterSpacing: 1
                    width: Math.min(implicitWidth, Math.max(Style.space(48), dayCell.width - dayIconText.implicitWidth - Style.space(18)))
                    elide: Text.ElideRight
                  }

                  Row {
                    spacing: Style.space(6)

                    Text {
                      textFormat: Text.PlainText
                      text: panelRoot.bareTempForDay(dayCell.modelData, "max")
                      color: panelRoot.fgColor
                      font.family: panelRoot.uiFont
                      font.pixelSize: Style.font.body
                    }
                    Text {
                      textFormat: Text.PlainText
                      text: panelRoot.bareTempForDay(dayCell.modelData, "min")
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
      }
    }

    // ---- Subtle SMHI details & attribution footer.
    Item {
      visible: !!panelRoot.current
      width: parent.width
      height: Math.max(footerLeft.implicitHeight, footerRight.implicitHeight)

      Row {
        id: footerLeft
        anchors.left: parent.left
        anchors.leftMargin: Style.space(16)
        anchors.verticalCenter: parent.verticalCenter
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
        id: footerRight
        anchors.right: parent.right
        anchors.rightMargin: Style.space(20)
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: cardContent.formatPlaceholder("sourceUpdated", panelRoot.reportUpdated) || "SMHI SNOW1g"
        color: Qt.darker(panelRoot.fgColor, 1.6)
        font.family: panelRoot.uiFont
        font.pixelSize: Style.font.caption
      }
    }
  }

  // ---- Settings view ----
  Column {
    id: settingsColumn
    visible: panelRoot.settingsOpen
    width: parent.width
    spacing: Style.space(10)

    Item {
      width: parent.width
      height: Math.max(settingsTitle.implicitHeight, settingsToggleBtn.implicitHeight)

      Text {
        id: settingsTitle
        anchors.left: parent.left
        anchors.leftMargin: Style.space(16)
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: strings.t("settings.title")
        color: panelRoot.fgColor
        font.family: panelRoot.uiFont
        font.pixelSize: Style.font.subtitle
        font.bold: true
      }
    }

    Loader {
      id: settingsLoader
      width: parent.width
      onLoaded: cardContent.panelRoot.syncLocationField()
      Component.onCompleted: setSource(Qt.resolvedUrl("SettingsView.qml"), {
        panelRoot: cardContent.panelRoot,
        strings: cardContent.strings
      })
    }
  }

  // ---- Top-right settings gear / close button ----
  PanelActionButton {
    id: settingsToggleBtn
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.rightMargin: Style.space(12)
    z: 10
    iconText: panelRoot.settingsOpen ? "󰅖" : "󰒓"
    tooltipText: strings.t(panelRoot.settingsOpen ? "settings.close" : "settings.open")
    foreground: panelRoot.settingsOpen ? panelRoot.fgColor : Qt.darker(panelRoot.fgColor, 1.35)
    hoverColor: panelRoot.fgColor
    fontFamily: panelRoot.uiFont
    onClicked: panelRoot.toggleSettings()
  }
}
