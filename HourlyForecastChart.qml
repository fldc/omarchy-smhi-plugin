import QtQuick
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

Column {
  id: chartRoot

  required property var panelRoot
  required property var strings

  readonly property var hourly: panelRoot && panelRoot.hourlyForecast ? panelRoot.hourlyForecast : []
  readonly property bool useImperial: panelRoot ? panelRoot.useImperial : false
  readonly property color fgColor: panelRoot ? panelRoot.fgColor : Commons.Color.foreground
  readonly property string uiFont: panelRoot ? panelRoot.uiFont : Style.font.family

  readonly property real sideMargin: Style.space(16)
  readonly property real innerWidth: Math.max(Style.space(180), width - sideMargin * 2)
  readonly property real leftAxisWidth: Style.space(32)
  readonly property real rightAxisWidth: Style.space(22)
  readonly property real plotLeft: leftAxisWidth
  readonly property real plotWidth: Math.max(Style.space(120), innerWidth - leftAxisWidth - rightAxisWidth)
  readonly property real plotTopPad: Style.space(6)
  readonly property real plotHeight: Style.space(82)
  readonly property real xAxisHeight: Style.space(20)
  readonly property real maxBarHeight: plotHeight * 0.56
  readonly property real slotWidth: hourly.length > 0 ? plotWidth / hourly.length : plotWidth

  property int hoveredIndex: -1

  readonly property var tempScale: {
    var temps = []
    for (var i = 0; i < hourly.length; i++) {
      temps.push(useImperial ? hourly[i].tempF : hourly[i].tempC)
    }
    return Model.computeTempScale(temps)
  }

  readonly property real precipScaleMax: Model.computePrecipScaleMax(hourly)
  readonly property bool hasPrecip: {
    for (var i = 0; i < hourly.length; i++) {
      if (hourly[i] && hourly[i].precipRounded > 0) return true
    }
    return false
  }

  readonly property var hoveredItem: hoveredIndex >= 0 && hoveredIndex < hourly.length
    ? hourly[hoveredIndex]
    : null

  readonly property string hoveredSummary: {
    if (!hoveredItem) return ""
    var parts = [
      hoveredItem.timeLabel,
      panelRoot.formatTemp(useImperial ? hoveredItem.tempFRounded : hoveredItem.tempCRounded)
    ]
    if (hoveredItem.precipRounded > 0) {
      parts.push(formatPrecipLabel(hoveredItem.precipRounded) + " mm")
    }
    var cond = panelRoot.conditionText(hoveredItem.symbolCode)
    if (cond !== "") parts.push(cond)
    return parts.join(" · ")
  }

  function columnCenterX(index) {
    return slotWidth * (index + 0.5)
  }

  function tempToY(value) {
    var range = tempScale.max - tempScale.min
    if (range <= 0) return plotTopPad + plotHeight / 2
    var ratio = (value - tempScale.min) / range
    return plotTopPad + (1 - ratio) * plotHeight
  }

  function barHeightFor(precipRounded) {
    if (!precipRounded || precipRounded <= 0) return 0
    return Math.max(3, (precipRounded / precipScaleMax) * maxBarHeight)
  }

  function formatPrecipLabel(value) {
    if (value >= 10) return Commons.I18n.formatNumber(Math.round(value))
    return Commons.I18n.formatNumber(value, 1)
  }

  function rgba(c, alpha) {
    return "rgba("
      + Math.round(c.r * 255) + ","
      + Math.round(c.g * 255) + ","
      + Math.round(c.b * 255) + ","
      + alpha + ")"
  }

  function repaintChart() {
    if (chartCanvas.available) chartCanvas.requestPaint()
  }

  onHourlyChanged: {
    if (hoveredIndex >= hourly.length) hoveredIndex = -1
    repaintChart()
  }
  onUseImperialChanged: repaintChart()
  onFgColorChanged: repaintChart()
  onHoveredIndexChanged: repaintChart()
  onPlotWidthChanged: repaintChart()

  spacing: Style.space(6)

  // ---- Header: "NEXT 24 HOURS" on the left, live hover readout on the right ----
  Item {
    x: chartRoot.sideMargin
    width: chartRoot.innerWidth
    height: Math.max(sectionTitle.implicitHeight, hoverReadout.implicitHeight)

    Text {
      id: sectionTitle
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: strings.t("next24Hours")
      color: Qt.darker(chartRoot.fgColor, 1.45)
      font.family: chartRoot.uiFont
      font.pixelSize: Style.font.caption
      font.letterSpacing: 1
    }

    Text {
      id: hoverReadout
      visible: chartRoot.hoveredSummary !== ""
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: Math.min(implicitWidth, Math.max(Style.space(60), parent.width - sectionTitle.implicitWidth - Style.space(12)))
      horizontalAlignment: Text.AlignRight
      elide: Text.ElideRight
      textFormat: Text.PlainText
      text: chartRoot.hoveredSummary
      color: Qt.darker(chartRoot.fgColor, 1.2)
      font.family: chartRoot.uiFont
      font.pixelSize: Style.font.caption
    }
  }

  // ---- Chart body (icons + plot canvas + axes), kept left-to-right for timeline continuity ----
  Item {
    id: chartBody
    x: chartRoot.sideMargin
    width: chartRoot.innerWidth
    height: iconStrip.height + Style.space(4) + chartRoot.plotTopPad + chartRoot.plotHeight + chartRoot.xAxisHeight
    LayoutMirroring.enabled: false

    // 24 hourly weather condition icons aligned with each hour column
    Item {
      id: iconStrip
      x: chartRoot.plotLeft
      y: 0
      width: chartRoot.plotWidth
      height: Style.space(18)

      Repeater {
        model: chartRoot.hourly

        Text {
          required property var modelData
          required property int index
          textFormat: Text.PlainText
          text: modelData.icon
          x: Math.round(chartRoot.columnCenterX(index) - implicitWidth / 2)
          anchors.verticalCenter: parent.verticalCenter
          color: chartRoot.hoveredIndex === index
            ? chartRoot.fgColor
            : Qt.darker(chartRoot.fgColor, 1.25)
          font.family: chartRoot.uiFont
          font.pixelSize: Style.font.bodySmall
        }
      }
    }

    // Plot region below icon strip
    Item {
      id: plotContainer
      x: 0
      y: iconStrip.height + Style.space(4)
      width: parent.width
      height: chartRoot.plotTopPad + chartRoot.plotHeight + chartRoot.xAxisHeight

      // Left Y-axis temperature tick labels
      Repeater {
        model: chartRoot.tempScale.ticks

        Text {
          required property var modelData
          textFormat: Text.PlainText
          text: Commons.I18n.formatNumber(modelData) + "°"
          x: 0
          width: chartRoot.leftAxisWidth - Style.space(6)
          y: Math.round(chartRoot.tempToY(modelData) - implicitHeight / 2)
          horizontalAlignment: Text.AlignRight
          color: Qt.darker(chartRoot.fgColor, 1.45)
          font.family: chartRoot.uiFont
          font.pixelSize: Style.font.caption
        }
      }

      // Vector canvas: gridlines, area fill, precipitation bars, smooth temp curve, dots
      Canvas {
        id: chartCanvas
        x: chartRoot.plotLeft
        y: 0
        width: chartRoot.plotWidth
        height: chartRoot.plotTopPad + chartRoot.plotHeight + 2
        renderStrategy: Canvas.Cooperative
        antialiasing: true

        onAvailableChanged: if (available) requestPaint()

        onPaint: {
          var ctx = getContext("2d")
          ctx.clearRect(0, 0, width, height)

          var items = chartRoot.hourly
          if (!items || items.length < 2) return

          var fg = chartRoot.fgColor
          var scale = chartRoot.tempScale
          var baseY = chartRoot.plotTopPad + chartRoot.plotHeight

          // 1. Horizontal gridlines at each temperature tick
          ctx.save()
          ctx.strokeStyle = chartRoot.rgba(fg, 0.11)
          ctx.lineWidth = 1
          for (var t = 0; t < scale.ticks.length; t++) {
            var gy = Math.round(chartRoot.tempToY(scale.ticks[t])) + 0.5
            ctx.beginPath()
            ctx.moveTo(0, gy)
            ctx.lineTo(width, gy)
            ctx.stroke()
          }
          ctx.restore()

          // Compute temperature curve points
          var pts = []
          for (var i = 0; i < items.length; i++) {
            var tempVal = chartRoot.useImperial ? items[i].tempF : items[i].tempC
            pts.push({
              x: chartRoot.columnCenterX(i),
              y: chartRoot.tempToY(tempVal)
            })
          }
          var segments = Model.computeSplineSegments(pts)

          // 2. Subtle area fill under temperature curve
          ctx.save()
          var grad = ctx.createLinearGradient(0, chartRoot.plotTopPad, 0, baseY)
          grad.addColorStop(0, chartRoot.rgba(fg, 0.10))
          grad.addColorStop(1, chartRoot.rgba(fg, 0.01))
          ctx.fillStyle = grad
          ctx.beginPath()
          ctx.moveTo(pts[0].x, baseY)
          ctx.lineTo(pts[0].x, pts[0].y)
          for (var s = 0; s < segments.length; s++) {
            var seg = segments[s]
            ctx.bezierCurveTo(seg.cp1x, seg.cp1y, seg.cp2x, seg.cp2y, seg.x, seg.y)
          }
          ctx.lineTo(pts[pts.length - 1].x, baseY)
          ctx.closePath()
          ctx.fill()
          ctx.restore()

          // 3. Precipitation bars
          var barW = Math.max(4, Math.min(10, chartRoot.slotWidth * 0.58))
          ctx.save()
          for (var b = 0; b < items.length; b++) {
            var pVal = items[b].precipRounded
            if (!pVal || pVal <= 0) continue
            var barH = chartRoot.barHeightFor(pVal)
            var bx = pts[b].x - barW / 2
            var by = baseY - barH
            var r = Math.min(1.5, barW / 2, barH / 2)
            ctx.fillStyle = chartRoot.rgba(fg, chartRoot.hoveredIndex === b ? 0.55 : 0.34)
            ctx.beginPath()
            ctx.moveTo(bx, baseY)
            ctx.lineTo(bx, by + r)
            ctx.quadraticCurveTo(bx, by, bx + r, by)
            ctx.lineTo(bx + barW - r, by)
            ctx.quadraticCurveTo(bx + barW, by, bx + barW, by + r)
            ctx.lineTo(bx + barW, baseY)
            ctx.closePath()
            ctx.fill()
          }
          ctx.restore()

          // 4. Smooth temperature curve
          ctx.save()
          ctx.strokeStyle = chartRoot.rgba(fg, 0.72)
          ctx.lineWidth = 1.75
          ctx.lineCap = "round"
          ctx.lineJoin = "round"
          ctx.beginPath()
          ctx.moveTo(pts[0].x, pts[0].y)
          for (var c = 0; c < segments.length; c++) {
            var segC = segments[c]
            ctx.bezierCurveTo(segC.cp1x, segC.cp1y, segC.cp2x, segC.cp2y, segC.x, segC.y)
          }
          ctx.stroke()
          ctx.restore()

          // 5. Hover vertical guide line
          var hi = chartRoot.hoveredIndex
          if (hi >= 0 && hi < pts.length) {
            ctx.save()
            ctx.strokeStyle = chartRoot.rgba(fg, 0.24)
            ctx.lineWidth = 1
            var hx = Math.round(pts[hi].x) + 0.5
            ctx.beginPath()
            ctx.moveTo(hx, chartRoot.plotTopPad)
            ctx.lineTo(hx, baseY)
            ctx.stroke()
            ctx.restore()
          }

          // 6. Current hour dot at index 0
          ctx.save()
          ctx.fillStyle = chartRoot.rgba(fg, 0.85)
          ctx.beginPath()
          ctx.arc(pts[0].x, pts[0].y, 3, 0, Math.PI * 2)
          ctx.fill()
          ctx.restore()

          // 7. Highlighted hover dot
          if (hi >= 0 && hi < pts.length) {
            ctx.save()
            ctx.fillStyle = chartRoot.rgba(fg, 0.2)
            ctx.beginPath()
            ctx.arc(pts[hi].x, pts[hi].y, 5.5, 0, Math.PI * 2)
            ctx.fill()
            ctx.fillStyle = chartRoot.rgba(fg, 1.0)
            ctx.beginPath()
            ctx.arc(pts[hi].x, pts[hi].y, 3, 0, Math.PI * 2)
            ctx.fill()
            ctx.restore()
          }
        }
      }

      // Precipitation numeric value labels above each bar
      Repeater {
        model: chartRoot.hourly

        Text {
          required property var modelData
          required property int index
          visible: modelData.precipRounded > 0
          textFormat: Text.PlainText
          text: chartRoot.formatPrecipLabel(modelData.precipRounded)
          x: Math.round(chartRoot.plotLeft + chartRoot.columnCenterX(index) - implicitWidth / 2)
          y: Math.max(0, Math.round(chartRoot.plotTopPad + chartRoot.plotHeight - chartRoot.barHeightFor(modelData.precipRounded) - implicitHeight - 2))
          color: chartRoot.hoveredIndex === index
            ? chartRoot.fgColor
            : Qt.darker(chartRoot.fgColor, 1.35)
          font.family: chartRoot.uiFont
          font.pixelSize: Math.max(9, Style.font.caption - 2)
        }
      }

      // Right Y-axis "mm" precipitation unit label
      Text {
        visible: chartRoot.hasPrecip
        textFormat: Text.PlainText
        text: "mm"
        x: chartRoot.plotLeft + chartRoot.plotWidth + Style.space(6)
        y: Math.round(chartRoot.plotTopPad + chartRoot.plotHeight * 0.44 - implicitHeight / 2)
        color: Qt.darker(chartRoot.fgColor, 1.5)
        font.family: chartRoot.uiFont
        font.pixelSize: Style.font.caption
      }

      // Bottom X-axis 3-hour labels
      Repeater {
        model: chartRoot.hourly

        Text {
          required property var modelData
          required property int index
          visible: index % 3 === 0
          textFormat: Text.PlainText
          text: modelData.hourLabel
          x: Math.round(chartRoot.plotLeft + chartRoot.columnCenterX(index) - implicitWidth / 2)
          y: chartRoot.plotTopPad + chartRoot.plotHeight + Style.space(5)
          color: chartRoot.hoveredIndex === index
            ? chartRoot.fgColor
            : Qt.darker(chartRoot.fgColor, 1.45)
          font.family: chartRoot.uiFont
          font.pixelSize: Style.font.caption
        }
      }
    }

    // Hover scrubbing across the full 24-hour chart & icon strip
    MouseArea {
      x: chartRoot.plotLeft
      y: 0
      width: chartRoot.plotWidth
      height: parent.height
      hoverEnabled: true
      acceptedButtons: Qt.NoButton

      function updateHover(mx) {
        if (!chartRoot.hourly || chartRoot.hourly.length === 0) {
          chartRoot.hoveredIndex = -1
          return
        }
        var idx = Math.floor(mx / chartRoot.slotWidth)
        chartRoot.hoveredIndex = Math.max(0, Math.min(chartRoot.hourly.length - 1, idx))
      }

      onEntered: updateHover(mouseX)
      onPositionChanged: function(mouse) { updateHover(mouse.x) }
      onExited: chartRoot.hoveredIndex = -1
    }
  }
}
