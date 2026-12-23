import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Layout.js" as Layout

BarWidget {
  id: root
  moduleName: "rafael.controlcenter"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property bool popupOpen: false
  function close() { popupOpen = false; editing = false; configuring = false; page = "" }

  property bool editing: false
  property bool configuring: false

  // Holding (or right-clicking) Wi-Fi, Bluetooth or Sound opens its list.
  readonly property var pages: ["wifi", "bluetooth", "sound"]
  property string page: ""
  property var items: []
  property string asking: ""
  property string failure: ""
  readonly property bool busy: link.running || scan.running
  function open(key) { editing = false; configuring = false; items = []; asking = ""; failure = ""; page = key; load(false) }
  function load(rescan) {
    if (page !== "wifi" && page !== "bluetooth") return
    if (scan.running) return
    scan.kind = page
    scan.command = page === "wifi" ? ["omarchy", "network", "wifi", "list", "--json"].concat(rescan ? ["--rescan"] : [])
      : rescan ? ["omarchy", "bluetooth", "scan", "--timeout", "8", "--json"]
      : ["omarchy", "bluetooth", "list", "--paired", "--json"]
    scan.again = page === "wifi" && !rescan
    scan.running = true
  }
  // Network and device names come from outside: they are passed as arguments,
  // never through a shell.
  function run(command, secret) {
    if (link.running) return
    failure = ""
    link.secret = secret ?? ""
    link.command = command
    link.stdinEnabled = true
    link.running = true
  }
  function pick(item) {
    if (page === "bluetooth")
      return run(["omarchy", "bluetooth", item.connected ? "disconnect" : item.paired ? "connect" : "pair", item.address])
    if (page === "sound") { Pipewire.preferredDefaultAudioSink = item.node; return }
    if (item.connected) return
    if (!item.known && item.security !== "open") { asking = item.ssid; return }
    run(["omarchy", "network", "wifi", "connect", "--", item.ssid])
  }
  function join(secret) {
    run(["omarchy", "network", "wifi", "connect", "--password-stdin", "--", asking], secret)
    asking = ""
  }
  readonly property var outputs: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)
  readonly property var rows: page !== "sound" ? items
    : outputs.map(n => ({ node: n, name: n.description || n.name, connected: n === sink }))

  Process {
    id: scan
    property string kind: ""
    property bool again: false
    stdout: StdioCollector {
      onStreamFinished: if (scan.kind === root.page) {
        const found = root.parse(text)
        if (Array.isArray(found)) root.items = found.slice(0, 30).sort((a, b) => b.connected - a.connected)
      }
    }
    // The cached list shows at once; a fresh scan follows it.
    onExited: if (scan.again && scan.kind === root.page) Qt.callLater(root.load, true)
      else if (scan.kind !== root.page) Qt.callLater(root.load, false)
  }
  Process {
    id: link
    property string secret: ""
    onStarted: { if (secret !== "") write(secret + "\n"); secret = ""; stdinEnabled = false }
    onExited: function(code) {
      if (code !== 0) root.failure = strings.t("failed")
      root.refresh(); root.load(false)
    }
  }

  // How it looks and where it opens, both picked under Settings.
  readonly property var looks: ["glass", "clear", "solid"]
  readonly property var modes: ["float", "offcanvas", "center"]
  property string look: looks.indexOf(setting("style", "")) === -1 ? "glass" : setting("style", "")
  property string mode: modes.indexOf(setting("mode", "")) === -1 ? "float" : setting("mode", "")

  onPopupOpenChanged: {
    if (popupOpen) { refresh(); bar?.requestPopout(root) }
    else if (bar?.activePopout === root) bar.releasePopout(root)
  }

  // `omarchy-shell rafael.controlcenter toggle`, for a keybinding.
  IpcHandler {
    target: "rafael.controlcenter"
    function toggle(): void { root.popupOpen = !root.popupOpen }
  }

  // Each control's allowed sizes in grid columns x rows, the first being its default.
  // The key order is the default order.
  readonly property var round: [[1, 1], [3, 1], [6, 1]]
  readonly property var wide: [[3, 1], [6, 1], [1, 1]]
  readonly property var choices: ({
    wifi: wide, media: [[3, 2], [6, 2]], bluetooth: round, nightlight: round, awake: round, dnd: wide,
    screenshot: round, record: round, mic: round, display: [[6, 1], [3, 1]], sound: [[6, 1], [3, 1]],
    calculator: round, lock: round, touchpad: round, keylight: round, gaps: round, terminal: round,
    files: round, browser: round, menu: round, picker: round
  })
  // Offered in the gallery until added.
  readonly property var extras: ["touchpad", "keylight", "gaps", "terminal", "files", "browser", "menu", "picker"]
  readonly property var toggles: Object.keys(choices).filter(k => ["media", "display", "sound"].indexOf(k) === -1)
  property var order: Layout.complete(setting("order", []), Object.keys(choices))
  property var removed: setting("removed", extras)
  property var sizes: setting("sizes", ({}))
  property string dragKey: ""

  readonly property var placed: {
    const spans = {}
    for (const k in choices) {
      const saved = sizes[k]
      spans[k] = choices[k].find(c => saved && c[0] === saved[0] && c[1] === saved[1]) ?? choices[k][0]
    }
    const keys = order.filter(k => !removed.includes(k) && (k !== "display" || brightness >= 0))
    return Layout.pack(keys, spans, 6)
  }
  function save() {
    settings = Object.assign({}, settings, { order: order, removed: removed, sizes: sizes, style: look, mode: mode, opacity: levels })
    bar?.shell?.updateEntryInline(moduleName, settings)
  }
  function reset() {
    order = Object.keys(choices)
    removed = extras
    sizes = ({})
    look = "glass"
    mode = "float"
    levels = ({})
    save()
  }
  function remove(key) { removed = removed.concat(key); save() }
  function add(key) { removed = removed.filter(k => k !== key); save() }
  function resize(key, size) { sizes = Object.assign({}, sizes, { [key]: size }) }

  readonly property var icons: ({
    wifi: "\u{F05A9}", bluetooth: "\u{F00AF}", nightlight: "\u{F059A}", awake: "\u{F0176}", dnd: "\u{F0594}",
    screenshot: "\u{F0100}", record: "\u{F044A}", mic: "\u{F036D}", calculator: "\u{F00EC}", lock: "\u{F033E}",
    touchpad: "\u{F07F8}", keylight: "\u{F030C}", gaps: "\u{F0570}", terminal: "\u{F018D}", files: "\u{F024B}",
    browser: "\u{F059F}", menu: "\u{F035C}", picker: "\u{F020A}"
  })
  readonly property var toggleCommands: ({
    wifi: "omarchy network wifi toggle", bluetooth: "omarchy bluetooth toggle", nightlight: "omarchy toggle nightlight",
    awake: "omarchy toggle idle", dnd: "omarchy toggle notification silencing", mic: "omarchy audio input mute",
    touchpad: "omarchy device touchpad toggle", keylight: "omarchy brightness keyboard cycle",
    gaps: "omarchy hyprland window gaps toggle"
  })
  // These take over the screen or open a window, so the card closes first.
  readonly property var launchCommands: ({
    screenshot: "omarchy capture screenshot", record: "omarchy capture screenrecording", calculator: "omacalc",
    lock: "omarchy system lock", terminal: "omarchy launch terminal", files: "omarchy launch files",
    browser: "omarchy launch browser", menu: "omarchy menu toggle", picker: "hyprpicker -a"
  })
  function trigger(key) {
    if (toggleCommands[key]) act(toggleCommands[key])
    else launch(launchCommands[key])
  }
  function isActive(key) {
    if (key === "wifi") return wifi.radio === "on"
    if (key === "bluetooth") return bt.powered === true
    if (key === "nightlight") return night
    if (key === "awake") return awake
    return key === "dnd" && dnd
  }
  function detail(key) {
    if (key === "wifi") return wifi.radio !== "on" ? strings.t("off") : (wifi.connected ? wifi.ssid : strings.t("notConnected"))
    if (key === "bluetooth" || key === "nightlight" || key === "awake" || key === "dnd")
      return strings.t(isActive(key) ? "on" : "off")
    return ""
  }

  property var wifi: ({})
  property var bt: ({})
  property bool night: false
  property bool awake: false
  property bool dnd: false
  property int brightness: -1

  readonly property var players: Mpris.players.values
  readonly property var player: players.find(p => p.isPlaying) ?? players.find(p => p.trackTitle) ?? null
  readonly property var sink: Pipewire.defaultAudioSink
  readonly property color ink: Commons.Color.popups.text
  readonly property color base: Commons.Color.popups.background
  function wash(color, alpha) { return Qt.rgba(color.r, color.g, color.b, alpha) }
  // Each control carries its own backing. Glass stays above the blur rule's
  // ignore_alpha (0.2) and clear below it, so only glass frosts.
  readonly property var ranges: ({ glass: [0.25, 0.95], clear: [0, 0.18] })
  property var levels: setting("opacity", ({}))
  function level(name) { const v = Number(levels[name]); return v >= 0 && v <= 1 ? v : name === "glass" ? 0.25 : 0.75 }
  readonly property real alpha: look === "solid" ? 1 : ranges[look][0] + level(look) * (ranges[look][1] - ranges[look][0])
  readonly property color tint: look === "solid" ? Qt.tint(base, wash(ink, 0.09)) : wash(base, alpha)
  readonly property color edge: wash(ink, look === "solid" ? 0.08 : 0.22)
  readonly property color backing: look === "solid" ? base
    : mode !== "offcanvas" ? "transparent" : wash(base, alpha * 0.7)
  readonly property real unit: Style.space(58)
  readonly property real gap: Style.space(10)

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  PwObjectTracker { objects: root.sink ? [root.sink] : [] }

  function parse(line) { try { return JSON.parse(line) } catch (e) { return {} } }
  function refresh() { if (!status.running) status.running = true }
  // Only fixed command strings reach the shell.
  function act(command) { action.command = ["bash", "-lc", command]; action.running = true }
  function launch(command) { close(); bar.run("sleep 0.4; " + command) }

  Process {
    id: status
    command: ["bash", "-lc", "omarchy network wifi status --json | tr -d '\\n'; echo; omarchy bluetooth status --json | tr -d '\\n'; echo; omarchy toggle nightlight --status; omarchy toggle idle status; omarchy-shell notifications isDnd; omarchy-brightness-display"]
    stdout: StdioCollector {
      onStreamFinished: {
        var lines = text.split("\n")
        root.wifi = root.parse(lines[0])
        root.bt = root.parse(lines[1])
        root.night = root.parse(lines[2]).enabled === true
        root.awake = root.parse(lines[3]).enabled === true
        root.dnd = lines[4] === "on"
        var level = parseInt(lines[5], 10)
        root.brightness = isNaN(level) ? -1 : level
      }
    }
  }
  Process { id: action; onExited: root.refresh() }
  Process { id: dim }
  Timer {
    id: dimDelay
    interval: 80
    onTriggered: {
      if (dim.running) { restart(); return }
      dim.command = ["omarchy-brightness-display", "--no-osd", Math.max(1, root.brightness) + "%"]
      dim.running = true
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    hasVisualContent: true
    fixedWidth: vertical ? -1 : Style.bar.iconSlot
    fixedHeight: vertical ? Style.bar.iconSlot : -1
    tooltipText: strings.t("title")
    onPressed: root.popupOpen = !root.popupOpen

    Column {
      anchors.centerIn: parent
      spacing: Style.space(1.5)
      scale: button.pressScale
      Repeater {
        model: 2
        Rectangle {
          id: capsule
          required property int index
          width: Style.space(11)
          height: Style.space(5)
          radius: height / 2
          antialiasing: true
          // Top switch is an outline, bottom one solid, as on macOS.
          color: index === 0 ? "transparent" : button.foreground
          border.width: index === 0 ? Math.max(1, Style.space(1)) : 0
          border.color: button.foreground
          Rectangle {
            width: capsule.index === 0 ? capsule.height : capsule.height - Style.space(2)
            height: width
            radius: height / 2
            antialiasing: true
            anchors.verticalCenter: parent.verticalCenter
            x: capsule.index === 0 ? 0 : capsule.width - width - Style.space(1)
            color: capsule.index === 0 ? button.foreground : Commons.Color.background
          }
        }
      }
    }
  }

  PanelWindow {
    id: window
    readonly property string side: root.bar ? root.bar.position : "top"
    readonly property real inset: (root.bar ? root.bar.barSize : 0) + Style.gapsOut
    readonly property real pad: Style.space(14)
    readonly property real cardWidth: root.unit * 6 + root.gap * 5 + pad * 2
    property real shown: root.popupOpen ? 1 : 0
    Behavior on shown { NumberAnimation { duration: Style.duration(root.popupOpen ? 220 : 140); easing.type: Easing.OutCubic } }

    screen: root.QsWindow.window?.screen ?? null
    visible: root.popupOpen || shown > 0
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "rafael-controlcenter"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.popupOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: Region { item: root.popupOpen ? backdrop : null }

    Item {
      id: backdrop
      anchors.fill: parent
      focus: true
      Keys.onEscapePressed: root.page !== "" ? root.page = "" : root.close()
      MouseArea { anchors.fill: parent; onClicked: root.close() }

      Rectangle {
        id: card
        readonly property bool drawer: root.mode === "offcanvas"
        readonly property bool fromLeft: window.side === "left"
        readonly property real room: parent.height - (window.side === "top" || window.side === "bottom" ? window.inset : Style.gapsOut) - Style.gapsOut
        width: window.cardWidth
        height: drawer ? room : Math.min(room, column.implicitHeight + window.pad * 2)
        x: root.mode === "center" ? (parent.width - width) / 2
          : fromLeft ? window.inset - (drawer ? (1 - window.shown) * (width + window.inset) : 0)
          : parent.width - width - (window.side === "right" ? window.inset : Style.gapsOut)
            + (drawer ? (1 - window.shown) * (width + window.inset) : 0)
        y: root.mode === "center" ? (parent.height - height) / 2
          : window.side === "bottom" ? parent.height - height - window.inset
          : window.side === "top" ? window.inset : Style.gapsOut
        radius: Style.space(24)
        color: root.backing
        opacity: window.shown
        scale: drawer ? 1 : 0.97 + 0.03 * window.shown
        // Clicks between controls stay on the card.
        MouseArea { anchors.fill: parent }

        Flickable {
          anchors.fill: parent
          anchors.margins: window.pad
          contentWidth: width
          contentHeight: column.implicitHeight
          interactive: contentHeight > height
          boundsBehavior: Flickable.StopAtBounds
          // Room for the badges that overhang the outer controls.
          clip: interactive

        Column {
          id: column
          width: parent.parent.width
          spacing: root.gap

          Tile {
            width: parent.width
            height: list.implicitHeight + Style.space(24)
            visible: root.page !== ""
            Column {
              id: list
              anchors.centerIn: parent
              width: parent.width - Style.space(24)
              spacing: Style.space(4)

              Item {
                width: parent.width
                height: Style.space(32)
                Label {
                  anchors.verticalCenter: parent.verticalCenter
                  font.bold: true
                  font.pixelSize: Style.font.subtitle
                  text: "\u2039  " + (root.page === "sound" ? strings.t("sound") : root.page === "wifi" ? "Wi-Fi" : "Bluetooth")
                  MouseArea { anchors.fill: parent; anchors.margins: -Style.space(8); cursorShape: Qt.PointingHandCursor; onClicked: root.page = "" }
                }
                Row {
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(10)
                  Rectangle {
                    visible: root.page !== "sound" && root.isActive(root.page)
                    width: Style.space(28)
                    height: width
                    radius: height / 2
                    anchors.verticalCenter: parent.verticalCenter
                    color: again.containsMouse ? root.wash(root.ink, 0.18) : root.wash(root.ink, 0.08)
                    Icon {
                      anchors.fill: parent
                      text: "\u{F0450}"
                      paintedSize: Style.space(14)
                      RotationAnimator on rotation {
                        running: scan.running && window.visible && !Style.reduceMotion
                        from: 0; to: 360; duration: 900; loops: Animation.Infinite
                        onRunningChanged: if (!running) target.rotation = 0
                      }
                    }
                    MouseArea { id: again; anchors.fill: parent; hoverEnabled: true; enabled: !root.busy; cursorShape: Qt.PointingHandCursor; onClicked: root.load(true)
                      Tip { over: again.containsMouse; text: strings.t("refresh") } }
                  }
                ToggleSwitch {
                  anchors.verticalCenter: parent.verticalCenter
                  visible: root.page !== "sound"
                  checked: root.isActive(root.page)
                  foreground: root.ink
                  onToggled: root.trigger(root.page)
                }
                }
              }

              Label {
                opacity: 0.6
                visible: text !== ""
                text: root.failure !== "" ? root.failure : link.running ? strings.t("connecting")
                  : scan.running && root.rows.length > 0 ? strings.t("scanning") : ""
              }

              Column {
                id: blank
                readonly property bool off: root.page !== "sound" && !root.isActive(root.page)
                visible: off || root.rows.length === 0
                width: parent.width
                topPadding: Style.space(18)
                bottomPadding: Style.space(18)
                spacing: Style.space(6)
                Item {
                  width: parent.width
                  height: Style.space(84)
                  // Rings spread from the icon while a scan runs.
                  Repeater {
                    model: 2
                    Rectangle {
                      id: ring
                      required property int index
                      property real t: 0
                      anchors.centerIn: parent
                      width: Style.space(56) + Style.space(30) * t
                      height: width
                      radius: height / 2
                      color: "transparent"
                      border.width: 1
                      border.color: root.ink
                      visible: ringing.running
                      opacity: 0.45 * (1 - t)
                      SequentialAnimation {
                        id: ringing
                        running: scan.running && blank.visible && window.visible && !Style.reduceMotion
                        PauseAnimation { duration: ring.index * 700 }
                        NumberAnimation { target: ring; property: "t"; from: 0; to: 1; duration: 1400; loops: Animation.Infinite }
                      }
                    }
                  }
                  Rectangle {
                    anchors.centerIn: parent
                    width: Style.space(56)
                    height: width
                    radius: height / 2
                    color: root.wash(root.ink, 0.1)
                    Icon { anchors.fill: parent; paintedSize: Style.space(24); text: root.page === "sound" ? "\u{F075F}" : root.icons[root.page] ?? "" }
                  }
                }
                Label {
                  width: parent.width
                  horizontalAlignment: Text.AlignHCenter
                  font.bold: true
                  text: blank.off ? strings.t("isOff") : scan.running ? strings.t("scanning") : strings.t("empty")
                }
                Label {
                  width: parent.width
                  horizontalAlignment: Text.AlignHCenter
                  wrapMode: Text.WordWrap
                  opacity: 0.6
                  text: blank.off ? strings.t("turnOn") : scan.running ? strings.t("wait") : root.page === "bluetooth" ? strings.t("pairHint") : strings.t("retry")
                }
              }

              Flickable {
                width: parent.width
                visible: !blank.visible
                height: Math.min(entries.implicitHeight, Style.space(320))
                contentHeight: entries.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                  id: entries
                  width: parent.width
                  Repeater {
                    model: root.rows
                    Column {
                      id: entry
                      required property var modelData
                      readonly property string title: modelData.ssid ?? modelData.alias ?? modelData.name ?? ""
                      width: entries.width
                      Rectangle {
                        width: parent.width
                        height: Style.space(42)
                        radius: Style.space(12)
                        color: hover.containsMouse ? root.wash(root.ink, 0.1) : "transparent"
                        Circle {
                          id: dot
                          x: Style.space(4)
                          anchors.verticalCenter: parent.verticalCenter
                          width: Style.space(30)
                          height: width
                          active: entry.modelData.connected === true
                          icon: root.page === "sound" ? "\u{F057E}" : root.icons[root.page]
                        }
                        Label {
                          anchors.left: dot.right
                          anchors.leftMargin: Style.space(10)
                          anchors.right: lockMark.left
                          anchors.rightMargin: Style.space(6)
                          anchors.verticalCenter: parent.verticalCenter
                          text: entry.title
                        }
                        Icon {
                          id: lockMark
                          anchors.right: parent.right
                          anchors.rightMargin: Style.space(8)
                          anchors.verticalCenter: parent.verticalCenter
                          width: Style.space(16)
                          height: width
                          paintedSize: Style.space(12)
                          opacity: 0.6
                          text: root.page === "wifi" && entry.modelData.security !== "open" ? "\u{F033E}" : ""
                        }
                        MouseArea { id: hover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.pick(entry.modelData) }
                      }
                      Loader {
                        width: parent.width
                        active: root.page === "wifi" && root.asking === entry.title
                        visible: active
                        sourceComponent: TextField {
                          password: true
                          placeholderText: strings.t("password")
                          foreground: root.ink
                          Component.onCompleted: forceActiveFocus()
                          onAccepted: root.join(text)
                        }
                      }
                    }
                  }
                }
              }

              Label {
                text: strings.t("more")
                MouseArea {
                  anchors.fill: parent
                  anchors.margins: -Style.space(6)
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.launch("omarchy-shell " + (root.page === "wifi" ? "omarchy.network" : root.page === "bluetooth" ? "omarchy.bluetooth" : "omarchy.audio") + " toggle")
                }
              }
            }
          }
          Item {
            id: grid
            visible: root.page === ""
            width: parent.width
            height: Math.max(0, root.placed.rows * (root.unit + root.gap) - root.gap)

            Repeater {
              model: root.toggles
              Control { required property string modelData; key: modelData }
            }
            Cell {
              key: "media"
              Tile {
                anchors.fill: parent
                Column {
                  anchors.centerIn: parent
                  width: parent.width - root.gap * 2
                  spacing: Style.space(6)

                  Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.bold: true; text: root.player?.trackTitle || strings.t("noMedia") }
                  Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; opacity: 0.6; text: root.player?.trackArtist || ""; visible: text !== "" }
                  Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Style.space(20)
                    opacity: root.player ? 1 : 0.4
                    Glyph { text: "\u{F04AE}"; MouseArea { id: previousArea; anchors.fill: parent; anchors.margins: -Style.space(8); hoverEnabled: true; onClicked: root.player?.previous(); Tip { over: previousArea.containsMouse; text: strings.t("previous") } } }
                    Glyph { text: root.player?.isPlaying ? "\u{F03E4}" : "\u{F040A}"; MouseArea { id: playArea; anchors.fill: parent; anchors.margins: -Style.space(8); hoverEnabled: true; onClicked: root.player?.togglePlaying(); Tip { over: playArea.containsMouse; text: strings.t("playPause") } } }
                    Glyph { text: "\u{F04AD}"; MouseArea { id: nextArea; anchors.fill: parent; anchors.margins: -Style.space(8); hoverEnabled: true; onClicked: root.player?.next(); Tip { over: nextArea.containsMouse; text: strings.t("next") } } }
                  }
                }
              }
            }
            SliderTile {
              key: "display"
              slides: true
              title: strings.t("display")
              icon: "\u{F00E0}"
              value: root.brightness / 100
              onMoved: function(v) { root.brightness = Math.round(v * 100); dimDelay.restart() }
            }
            SliderTile {
              key: "sound"
              slides: true
              title: strings.t("sound")
              icon: root.sink?.audio?.muted ? "\u{F075F}" : "\u{F057E}"
              value: root.sink?.audio?.volume ?? 0
              onMoved: function(v) { if (root.sink?.audio) { root.sink.audio.muted = false; root.sink.audio.volume = v } }
              onIconClicked: if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted
          more: true
          onOpened: root.open("sound")
            }
          }

          // Controls not on the card, drawn as they will look. A click adds one.
          Flow {
            width: parent.width
            spacing: root.gap
            visible: root.editing
            Repeater {
              model: root.removed
              Column {
                id: spare
                required property string modelData
                width: root.unit
                spacing: Style.space(4)
                Item {
                  width: root.unit
                  height: root.unit
                  Circle { anchors.fill: parent; icon: root.icons[spare.modelData] ?? "\u{F0415}"; onClicked: root.add(spare.modelData); tip: strings.t("add") + " " + strings.t(spare.modelData) }
                  Badge { x: -Style.space(4); y: -Style.space(4); text: "\u{F0415}" }
                }
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: Style.font.caption; text: strings.t(spare.modelData) }
              }
            }
          }

          Tile {
            width: parent.width
            height: options.implicitHeight + Style.space(24)
            visible: root.configuring
            Column {
              id: options
              anchors.centerIn: parent
              width: parent.width - Style.space(24)
              spacing: Style.space(8)
              Label { font.bold: true; text: strings.t("style") }
              Segments { choices: root.looks; current: root.look; onPicked: function(v) { root.look = v; root.save() } }
              Label { font.bold: true; text: strings.t("layout") }
              Segments { choices: root.modes; current: root.mode; onPicked: function(v) { root.mode = v; root.save() } }
              Item {
                visible: root.look !== "solid"
                width: parent.width
                height: opacityName.implicitHeight
                Label { id: opacityName; font.bold: true; text: strings.t("opacity") }
                Label { anchors.right: parent.right; opacity: 0.6; text: Commons.I18n.formatNumber(Math.round(root.level(root.look) * 100)) + "%" }
              }
              PanelSlider {
                visible: root.look !== "solid"
                width: parent.width
                bar: root.bar
                fillColor: root.ink
                knobColor: root.ink
                trackColor: root.wash(root.ink, 0.22)
                value: root.look === "solid" ? 1 : root.level(root.look)
                onMoved: function(v) { root.levels = Object.assign({}, root.levels, { [root.look]: v }) }
                onReleased: root.save()
              }
              // It throws the arrangement away, so it asks for a second click.
              Chip {
                id: wipe
                property bool armed: false
                anchors.horizontalCenter: parent.horizontalCenter
                text: strings.t(armed ? "resetConfirm" : "reset")
                on: armed
                onClicked: { if (armed) root.reset(); armed = !armed }
                onVisibleChanged: armed = false
                Timer { running: wipe.armed; interval: 4000; onTriggered: wipe.armed = false }
              }
            }
          }

          Row {
            visible: root.page === ""
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: root.gap
            Chip { text: strings.t(root.editing ? "done" : "edit"); onClicked: { root.configuring = false; root.editing = !root.editing } }
            Chip { text: strings.t("settings"); on: root.configuring; onClicked: { root.editing = false; root.configuring = !root.configuring } }
          }
        }

        }
      }
    }
  }

  component Label: Text {
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: root.ink
    font.family: "sans-serif"
    font.pixelSize: Style.font.body
  }

  component Glyph: Label {
    elide: Text.ElideNone
    font.family: root.bar ? root.bar.fontFamily : Style.font.family
    font.pixelSize: Math.round(root.unit * 0.36)
  }

  // A control's place in the grid. Dragging it rearranges, at any time; while
  // editing, its badges remove and resize it.
  component Cell: Item {
    id: cell
    property string key: ""
    // A slider's own drag must win outside edit mode.
    property bool slides: false
    default property alias content: holder.data
    readonly property var slot: root.placed.slots[key]
    readonly property bool dragged: root.dragKey === key
    property string lastTarget: ""

    visible: !!slot
    width: slot ? slot.w * (root.unit + root.gap) - root.gap : 0
    height: slot ? slot.h * (root.unit + root.gap) - root.gap : 0
    z: dragged ? 10 : 0
    scale: dragged ? 1.05 : 1
    Binding on x { when: !cell.dragged && !!cell.slot; value: cell.slot ? cell.slot.x * (root.unit + root.gap) : 0; restoreMode: Binding.RestoreNone }
    Binding on y { when: !cell.dragged && !!cell.slot; value: cell.slot ? cell.slot.y * (root.unit + root.gap) : 0; restoreMode: Binding.RestoreNone }
    Behavior on x { enabled: root.popupOpen && !cell.dragged; NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
    Behavior on y { enabled: root.popupOpen && !cell.dragged; NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

    function reorder() {
      const cx = (x + width / 2) / (root.unit + root.gap), cy = (y + height / 2) / (root.unit + root.gap)
      const slots = root.placed.slots
      const target = Object.keys(slots).find(k => k !== key
        && cx >= slots[k].x && cx < slots[k].x + slots[k].w && cy >= slots[k].y && cy < slots[k].y + slots[k].h) || ""
      // Only on entering another control, so a reflow under the pointer can't flicker.
      if (target !== "" && target !== lastTarget) root.order = Layout.move(root.order, key, target)
      lastTarget = target
    }
    onXChanged: if (dragged) reorder()
    onYChanged: if (dragged) reorder()

    MouseArea {
      anchors.fill: parent
      drag.target: root.editing || !cell.slides ? cell : null
      drag.filterChildren: true
      drag.threshold: 8
      preventStealing: true
      drag.onActiveChanged: {
        if (drag.active) { cell.lastTarget = ""; root.dragKey = cell.key }
        else if (cell.dragged) { root.dragKey = ""; root.save() }
      }

      Item { id: holder; anchors.fill: parent }
      // Keeps clicks from the control while it is being arranged.
      MouseArea {
        anchors.fill: parent
        visible: root.editing
        cursorShape: cell.dragged ? Qt.ClosedHandCursor : Qt.OpenHandCursor
      }
    }

    Badge {
      x: -Style.space(4)
      y: -Style.space(4)
      text: "\u{F0374}"
      MouseArea { id: minus; anchors.fill: parent; anchors.margins: -Style.space(3); hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.remove(cell.key); Tip { over: minus.containsMouse; text: strings.t("removeHint") } }
    }
    // Drag to size, or click to step through the sizes.
    Badge {
      x: cell.width - width + Style.space(4)
      y: cell.height - height + Style.space(4)
      text: "\u{F0043}"
      MouseArea {
        property real originX: 0
        property real originY: 0
        property bool moved: false
        anchors.fill: parent
        anchors.margins: -Style.space(3)
        preventStealing: true
        id: grip
        hoverEnabled: true
        cursorShape: Qt.SizeFDiagCursor
        Tip { over: grip.containsMouse && !grip.pressed; text: strings.t("resizeHint") }
        onPressed: { originX = cell.x; originY = cell.y; moved = false }
        onPositionChanged: function(mouse) {
          if (!pressed) return
          const p = mapToItem(cell.parent, mouse.x, mouse.y)
          const w = (p.x - originX) / (root.unit + root.gap), h = (p.y - originY) / (root.unit + root.gap)
          const off = c => Math.abs(c[0] - w) + Math.abs(c[1] - h)
          const best = root.choices[cell.key].reduce((a, c) => off(c) < off(a) ? c : a)
          if (best[0] !== cell.slot.w || best[1] !== cell.slot.h) { moved = true; root.resize(cell.key, best) }
        }
        onReleased: {
          if (!moved) {
            const all = root.choices[cell.key]
            const at = all.findIndex(c => c[0] === cell.slot.w && c[1] === cell.slot.h)
            root.resize(cell.key, all[(at + 1) % all.length])
          }
          root.save()
        }
      }
    }
  }

  component Tip: PanelToolTip {
    property bool over: false
    fontFamily: "sans-serif"
    visible: over && text !== "" && root.dragKey === ""
  }

  component Chip: Tile {
    id: chip
    property string text: ""
    property bool on: false
    signal clicked()
    width: word.implicitWidth + Style.space(28)
    height: word.implicitHeight + Style.space(14)
    radius: height / 2
    color: on ? root.ink : root.tint
    Label { id: word; anchors.centerIn: parent; text: chip.text; color: chip.on ? root.base : root.ink }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: chip.clicked() }
  }

  component Segments: Row {
    id: segments
    property var choices: []
    property string current: ""
    signal picked(string value)
    spacing: Style.space(6)
    Repeater {
      model: segments.choices
      Chip {
        required property string modelData
        text: strings.t(modelData)
        on: segments.current === modelData
        onClicked: segments.picked(modelData)
      }
    }
  }

  component Badge: Rectangle {
    property alias text: mark.text
    visible: root.editing
    width: Style.space(18)
    height: width
    radius: height / 2
    color: root.ink
    Icon { id: mark; anchors.fill: parent; paintedSize: Math.round(width * 0.6); color: root.base }
  }

  // Round at one column, a labelled pill when wider.
  component Control: Cell {
    id: control
    readonly property bool long: !!slot && slot.w > 1
    readonly property bool paged: root.pages.indexOf(key) !== -1
    function more() { paged ? root.open(key) : root.trigger(key) }
    readonly property string hint: {
      const state = root.detail(key)
      const line = strings.t(key) + (state !== "" ? ": " + state : "")
      return paged ? line + "\n" + strings.t("holdHint") : line
    }
    Circle {
      anchors.fill: parent
      visible: !control.long
      icon: root.icons[control.key]
      active: root.isActive(control.key)
      onClicked: root.trigger(control.key)
      onHeld: control.more()
      tip: control.hint
    }
    Tile {
      anchors.fill: parent
      visible: control.long
      radius: height / 2
      Circle {
        id: mark
        x: Style.space(7)
        anchors.verticalCenter: parent.verticalCenter
        width: root.unit - Style.space(14)
        height: width
        icon: root.icons[control.key]
        active: root.isActive(control.key)
        z: 1
        onClicked: root.trigger(control.key)
        onHeld: control.more()
        tip: control.hint
      }
      Column {
        anchors.left: mark.right
        anchors.leftMargin: Style.space(8)
        anchors.right: parent.right
        anchors.rightMargin: Style.space(12)
        anchors.verticalCenter: parent.verticalCenter
        Label { width: parent.width; font.bold: true; text: strings.t(control.key) }
        Label { width: parent.width; opacity: 0.6; text: root.detail(control.key); visible: text !== "" }
      }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: control.paged ? root.open(control.key) : root.trigger(control.key)
        onPressAndHold: control.more()
        id: body
        hoverEnabled: true
        Tip { over: body.containsMouse; text: control.hint }
      }
    }
  }

  // Centres the glyph's ink, not its line box.
  component Icon: OpticalGlyph {
    fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
    fontSize: Math.round(root.unit * 0.36)
    paintedSize: fontSize
    color: root.ink
  }

  component Tile: Rectangle {
    radius: Style.space(20)
    color: root.tint
    border.width: 1
    border.color: root.edge
  }

  // A round button; filled with the text color when its control is on.
  component Circle: Rectangle {
    id: circle
    property string icon: ""
    property bool active: false
    signal clicked()
    signal held()
    property string tip: ""
    width: root.unit
    height: root.unit
    radius: height / 2
    color: active ? root.ink : root.tint
    border.width: 1
    border.color: root.edge
    scale: area.pressed ? 0.95 : 1
    Icon { anchors.fill: parent; text: circle.icon; color: circle.active ? root.base : root.ink; paintedSize: Math.round(circle.width * 0.38) }
    MouseArea {
      id: area
      anchors.fill: parent
      hoverEnabled: true
      Tip { over: area.containsMouse; text: circle.tip }
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onClicked: function(mouse) { mouse.button === Qt.RightButton ? circle.held() : circle.clicked() }
      onPressAndHold: circle.held()
    }
  }

  component SliderTile: Cell {
    id: tile
    property string title: ""
    property string icon: ""
    property real value: 0
    signal moved(real v)
    signal iconClicked()
    property bool more: false
    signal opened()

    Tile {
    anchors.fill: parent

    Label { x: Style.space(18); y: Style.space(10); font.bold: true; text: tile.title + (tile.more ? "  \u203A" : "")
      MouseArea { anchors.fill: parent; anchors.margins: -Style.space(6); enabled: tile.more; cursorShape: Qt.PointingHandCursor; onClicked: tile.opened() }
    }
    Glyph {
      id: mark
      x: Style.space(18)
      anchors.verticalCenter: slider.verticalCenter
      text: tile.icon
      MouseArea { anchors.fill: parent; anchors.margins: -Style.space(6); onClicked: tile.iconClicked(); onPressAndHold: if (tile.more) tile.opened()
        id: iconArea
        hoverEnabled: true
        Tip { over: iconArea.containsMouse; text: tile.more ? strings.t("muteHint") : "" } }
    }
    PanelSlider {
      id: slider
      bar: root.bar
      anchors.left: mark.right
      anchors.leftMargin: Style.space(10)
      anchors.right: parent.right
      anchors.rightMargin: Style.space(14)
      anchors.bottom: parent.bottom
      anchors.bottomMargin: Style.space(8)
      fillColor: root.ink
      knobColor: root.ink
      trackColor: root.wash(root.ink, 0.22)
      value: tile.value
      onMoved: function(v) { tile.moved(v) }
    }
    }
  }
}
