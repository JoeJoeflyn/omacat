import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

// Omacat — a cat that runs faster when CPU is busy.
// 5 frames cycled at a speed proportional to CPU load.
// Idle CPU = slow stroll, high CPU = sprint.
BarWidget {
  id: root
  moduleName: "omacat"

  property int cpuPercent: 0
  property real prevIdle: -1
  property real prevTotal: -1
  property int frameIndex: 0
  readonly property int frameCount: 5
  readonly property int frameInterval: Math.max(80, 600 - cpuPercent * 5)

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  function parseCpu(text) {
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i].trim()
      if (line.indexOf("cpu") === 0) {
        var parts = line.split(/\s+/)
        if (parts.length >= 3) {
          var idle = Number(parts[1])
          var total = Number(parts[2])
          if (isFinite(idle) && isFinite(total) && total > 0) {
            if (root.prevTotal >= 0 && total > root.prevTotal) {
              var dTotal = total - root.prevTotal
              var dIdle = Math.max(0, idle - root.prevIdle)
              root.prevIdle = idle
              root.prevTotal = total
              return Math.max(0, Math.min(100, Math.round((1 - dIdle / dTotal) * 100)))
            }
            root.prevIdle = idle
            root.prevTotal = total
            return root.cpuPercent
          }
        }
        var pct = parseInt(parts[1], 10)
        return isFinite(pct) ? Math.max(0, Math.min(100, pct)) : 0
      }
    }
    return 0
  }

  function refresh() {
    if (!statsProc.running) statsProc.running = true
  }

  IpcHandler {
    target: "omacat"

    function refresh(): void {
      root.broadcast("refresh")
    }
  }

  Process {
    id: statsProc
    command: ["omarchy-system-stats", "--bar-widget"]
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.cpuPercent = root.parseCpu(text)
    }
  }

  Timer {
    interval: 2000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Timer {
    id: frameTimer
    interval: root.frameInterval
    repeat: true
    running: true
    onTriggered: root.frameIndex = (root.frameIndex + 1) % root.frameCount
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    slotSize: Style.bar.iconSlot
    tooltipText: "CPU " + root.cpuPercent + "%"

    iconComponent: Component {
      Item {
        anchors.centerIn: parent
        // The 32x32 frames hold a cat 32 wide and 20 tall (rows 6-25). Give
        // the bar a box of that shape, so it sizes the cat like the other
        // wide icons instead of shrinking it inside a square.
        width: Style.bar.iconCanvas
        height: Style.bar.iconCanvas * 20 / 32
        // The colour effect reports a larger box than the cat; clipping keeps
        // the bar's size measurement to the cat itself.
        clip: true

        Image {
          id: catImage
          anchors.centerIn: parent
          width: parent.width
          height: parent.height
          source: Qt.resolvedUrl("assets/cat_" + root.frameIndex + ".png")
          // Crop the empty rows above and below the cat, centred.
          fillMode: Image.PreserveAspectCrop
          smooth: false
          // Kept as a hidden layer so the effect can sample it as a texture.
          visible: false
          layer.enabled: true
        }

        MultiEffect {
          anchors.fill: catImage
          source: catImage
          colorization: 1.0
          colorizationColor: button.foreground
        }
      }
    }

    onPressed: function() {
      if (root.bar) root.bar.run("omarchy-launch-floating-terminal-with-presentation btop")
    }
  }
}
