import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground | PlasmaCore.Types.ConfigurableBackground

    readonly property var cfg: Plasmoid.configuration
    readonly property color upColor: "#3fb950"
    readonly property color downColor: "#f85149"
    readonly property real fs: cfg.fontScale / 100
    property var tiles: []          // parsed config lines
    property var quotes: ({})       // spec -> result
    property var alertState: ({})   // "spec>70000" -> fired
    property string updated: ""
    property bool failed: false
    property double lastOk: 0       // ms of last good quote fetch
    property double now: Date.now()
    property var ind: ({})          // indicators (Selic, CDI, IPCA, turismo, ...)
    readonly property string altCur: (cfg.altCurrency || "").toUpperCase()
    readonly property var rangeNames: ({ "1d": "1D", "5d": "5D", "1mo": "1M", "3mo": "3M", "6mo": "6M", "1y": "1Y" })
    readonly property string rangeName: rangeNames[cfg.range] || cfg.range
    readonly property bool stale: failed || (lastOk > 0 && now - lastOk > Math.max(15, cfg.refreshInterval) * 3000)
    // holdings total, in the home currency where a rate is known
    readonly property var total: {
        var v = 0, pl = 0, cost = 0, cur = "", n = 0
        for (var i = 0; i < tiles.length; i++) {
            var t = tiles[i], q = quotes[t.spec]
            if (!q || q.error || isNaN(t.qty)) continue
            var f = q.alt !== undefined ? q.altRate : 1
            var c = q.alt !== undefined ? q.altCur : q.cur
            if (cur && c !== cur) continue
            cur = c; n++
            v += q.price * t.qty * f
            if (!isNaN(t.cost)) { pl += (q.price - t.cost) * t.qty * f; cost += t.cost * t.qty * f }
        }
        return { n: n, value: v, pl: pl, cost: cost, cur: cur }
    }

    // ── config parsing ────────────────────────────────────────────────────
    function defaultLabel(spec) {
        var m = /^([A-Z]{3})([A-Z]{3})=X$/.exec(spec)
        if (m) return m[1] + "/" + m[2]
        if (/^[A-Z]{3}=X$/.test(spec)) return "USD/" + spec.slice(0, 3)
        return spec.replace("-", "/")
    }
    function parse() {
        var out = []
        var lines = (cfg.symbols || "").split("\n")
        for (var i = 0; i < lines.length; i++) {
            var parts = lines[i].split("|")
            var spec = parts[0].trim().replace(/[^A-Za-z0-9.^=\/_-]/g, "")
            if (!spec) continue
            var t = { spec: spec, label: "", above: NaN, below: NaN, qty: NaN, cost: NaN }
            for (var k = 1; k < parts.length; k++) {
                var p = parts[k].trim()
                if (p[0] === ">") t.above = parseFloat(p.slice(1))
                else if (p[0] === "<") t.below = parseFloat(p.slice(1))
                else if (/^qty\s*=/i.test(p)) t.qty = parseFloat(p.split("=")[1])
                else if (/^cost\s*=/i.test(p)) t.cost = parseFloat(p.split("=")[1])
                else if (p && !t.label) t.label = p
            }
            if (!t.label) t.label = defaultLabel(spec.toUpperCase() === spec ? spec : spec.toUpperCase())
            out.push(t)
        }
        tiles = out
    }

    // ── formatting ────────────────────────────────────────────────────────
    readonly property var curSym: ({ USD: "$", BRL: "R$", EUR: "€", GBP: "£", JPY: "¥", CNY: "¥", CAD: "C$", AUD: "A$", CHF: "CHF ", INR: "₹" })
    function fmt(v, cur, compactPrefix) {
        if (v === undefined || v === null || isNaN(v)) return "—"
        var d = v >= 1000 ? 0 : v >= 100 ? 2 : v >= 1 ? 2 : v >= 0.01 ? 4 : 6
        if (cur && v >= 1000 && v < 10000) d = 0
        var s = Number(v).toLocaleString(Qt.locale("en_US"), "f", d)
        var p = cur ? (curSym[cur] !== undefined ? curSym[cur] : cur + " ") : ""
        return p + s
    }
    function pctText(p) { return (p >= 0 ? "▲ " : "▼ ") + Math.abs(p).toFixed(2) + "%" }
    function fmtCompact(v, cur) {
        if (v === undefined || v === null || isNaN(v)) return "—"
        var a = Math.abs(v), s
        if (a >= 1e9) s = (v / 1e9).toFixed(2) + "B"
        else if (a >= 1e6) s = (v / 1e6).toFixed(2) + "M"
        else if (a >= 1e4) s = (v / 1e3).toFixed(1) + "k"
        else return fmt(v, cur)
        return (cur ? (curSym[cur] !== undefined ? curSym[cur] : cur + " ") : "") + s
    }
    function signed(v, cur) { return (v >= 0 ? "+" : "−") + fmtCompact(Math.abs(v), cur) }
    function fngColor(v) { return v < 25 ? downColor : v < 45 ? "#e3a03b" : v <= 55 ? "#aab2c5" : upColor }

    // ── fetching ──────────────────────────────────────────────────────────
    readonly property string script: Qt.resolvedUrl("../scripts/fetch.py").toString().replace("file://", "")
    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: function (src, data) {
            disconnectSource(src)

            if (src.indexOf("notify-send") === 0) return
            if (src.indexOf("--indicators") >= 0) {
                try { root.ind = JSON.parse(data["stdout"]) } catch (e) {}
                return
            }
            try {
                var arr = JSON.parse(data["stdout"])
                var q = {}
                for (var i = 0; i < arr.length; i++) q[arr[i].spec] = arr[i]
                root.quotes = q
                root.failed = false
                root.updated = Qt.formatTime(new Date(), "hh:mm")
                root.lastOk = Date.now()
                root.checkAlerts()
            } catch (e) {
                root.failed = true
            }
        }
    }
    function refresh() {

        if (!tiles.length) return
        var args = tiles.map(function (t) { return "'" + t.spec + "'" }).join(" ")
        var alt = /^[A-Z]{3}$/.test(altCur) ? " --alt=" + altCur : ""
        exec.connectSource("python3 '" + script + "' " + cfg.range + alt + " " + args)
    }
    function refreshIndicators() {
        if (cfg.showIndicators) exec.connectSource("python3 '" + script + "' --indicators")
    }
    Timer { interval: 30 * 60 * 1000; running: true; repeat: true; onTriggered: root.refreshIndicators() }
    Timer { interval: 30000; running: true; repeat: true; onTriggered: root.now = Date.now() }
    Timer { interval: Math.max(15, cfg.refreshInterval) * 1000; running: true; repeat: true; onTriggered: root.refresh() }
    Connections {
        target: Plasmoid.configuration
        function onSymbolsChanged() { root.parse(); root.refresh() }
        function onRangeChanged() { root.refresh() }
        function onAltCurrencyChanged() { root.refresh() }
        function onShowIndicatorsChanged() { root.refreshIndicators() }
    }
    Component.onCompleted: { parse(); refresh(); refreshIndicators() }

    function checkAlerts() {
        for (var i = 0; i < tiles.length; i++) {
            var t = tiles[i], q = quotes[t.spec]
            if (!q || q.error) continue
            var conds = [["above", !isNaN(t.above) && q.price > t.above, ">" + t.above],
                         ["below", !isNaN(t.below) && q.price < t.below, "<" + t.below]]
            for (var c = 0; c < 2; c++) {
                var key = t.spec + conds[c][2]
                if (conds[c][1] && !alertState[key]) {
                    alertState[key] = true
                    var msg = t.label + " " + (c ? "fell below " : "rose above ") + conds[c][2].slice(1) + " (now " + fmt(q.price, q.cur) + ")"
                    exec.connectSource("notify-send -i view-statistics 'Market alert' '" + msg.replace(/'/g, "") + "'")
                } else if (!conds[c][1]) {
                    alertState[key] = false
                }
            }
        }
    }

    // ── UI ────────────────────────────────────────────────────────────────
    fullRepresentation: Item {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 8
        // constant hints = the size it was arranged at; content-derived ones made the shell
        // resize (and shove) the widget on every plasmashell start
        Layout.preferredWidth: root.cfg.widgetWidth
        Layout.preferredHeight: root.cfg.widgetHeight

    Rectangle {
        id: panel
        // inset to line up with the framed glance/HA widgets below
        anchors { fill: parent; leftMargin: 9; rightMargin: 9; topMargin: 9; bottomMargin: 9 }
        radius: Kirigami.Units.smallSpacing * 2
        color: Qt.rgba(0.17, 0.19, 0.25, root.cfg.tileOpacity / 100)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.14 * root.cfg.tileOpacity / 100)

        ColumnLayout {
        id: body
        anchors { fill: parent; margins: Kirigami.Units.smallSpacing }
        spacing: 0
        // ── range selector ──────────────────────────────────────────────
        RowLayout {
            visible: root.cfg.showRangeSelector
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.rightMargin: Kirigami.Units.largeSpacing
            Layout.topMargin: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.smallSpacing / 2
            Repeater {
                model: ["1d", "5d", "1mo", "3mo", "6mo", "1y"]
                delegate: Rectangle {
                    required property string modelData
                    readonly property bool active: root.cfg.range === modelData
                    Layout.fillWidth: true
                    implicitHeight: rl.implicitHeight + Kirigami.Units.smallSpacing * 1.5
                    radius: height / 2
                    color: active ? Qt.rgba(1, 1, 1, 0.16) : rma.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : "transparent"
                    Text {
                        id: rl
                        anchors.centerIn: parent
                        text: root.rangeNames[modelData]
                        color: active ? "#ffffff" : "#8a93a8"
                        font.bold: active
                        font.pixelSize: Kirigami.Units.gridUnit * 0.65 * root.fs
                    }
                    MouseArea {
                        id: rma
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Plasmoid.configuration.range = modelData
                    }
                }
            }
        }

        // everything below the range buttons scrolls when the widget is shorter than its content
        QQC2.ScrollView {
        id: sv
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredHeight: content.implicitHeight
        contentWidth: availableWidth
        clip: true
        QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff
        ColumnLayout {
        id: content
        width: sv.availableWidth
        spacing: 0
        GridLayout {
        id: grid
        Layout.fillWidth: true
        Layout.minimumWidth: Kirigami.Units.gridUnit * 8
        // fixed width, same as the glance/HA page widgets (not scaled by column count)
        Layout.preferredWidth: Kirigami.Units.gridUnit * 26 * root.fs - Kirigami.Units.largeSpacing
        Layout.preferredHeight: implicitHeight
        rowSpacing: 0
        columnSpacing: Kirigami.Units.smallSpacing
        columns: Math.max(1, Math.min(root.cfg.columns, root.tiles.length))

        Repeater {
            model: root.tiles
            delegate: Rectangle {
                id: tile
                required property var modelData
                required property int index
                readonly property var q: root.quotes[modelData.spec]
                readonly property bool ok: q !== undefined && !q.error
                readonly property color accent: ok && q.pct < 0 ? root.downColor : root.upColor
                readonly property bool hasHolding: ok && !isNaN(modelData.qty)
                readonly property bool hasCost: hasHolding && !isNaN(modelData.cost)
                readonly property bool showAlt: ok && q.alt !== undefined
                readonly property real pos: ok && q.rhigh > q.rlow ? Math.max(0, Math.min(1, (q.price - q.rlow) / (q.rhigh - q.rlow))) : 0.5
                readonly property real small: Kirigami.Units.gridUnit * 0.68 * root.fs
                Layout.fillWidth: true
                Layout.preferredHeight: col.implicitHeight + Kirigami.Units.largeSpacing * 1.2
                radius: Kirigami.Units.smallSpacing * 1.5
                color: ma.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
                clip: true
                Rectangle {
                    visible: index < root.tiles.length - (grid.columns > 1 ? grid.columns : 1)
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Kirigami.Units.smallSpacing }
                    height: 1
                    color: Qt.rgba(1, 1, 1, 0.1)
                }

                Sparkline {
                    visible: root.cfg.showSparkline && tile.ok
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: parent.height * 0.5
                    opacity: 0.8
                    values: tile.ok ? tile.q.spark : []
                    lineColor: tile.accent
                }

                MouseArea {
                    id: ma
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    QQC2.ToolTip.visible: containsMouse && tile.ok
                    QQC2.ToolTip.delay: 400
                    QQC2.ToolTip.text: tile.ok ? (tile.q.name
                        + "\nToday  high " + root.fmt(tile.q.high, tile.q.cur) + "   low " + root.fmt(tile.q.low, tile.q.cur)
                        + "\n" + root.rangeName + "  high " + root.fmt(tile.q.rhigh, tile.q.cur) + "   low " + root.fmt(tile.q.rlow, tile.q.cur)
                        + "\n" + root.rangeName + " start " + root.fmt(tile.q.prev, tile.q.cur)
                        + (tile.showAlt ? "\nIn " + tile.q.altCur + ": " + root.fmt(tile.q.alt, tile.q.altCur) : "")
                        + (tile.q.t ? "\nLast trade " + Qt.formatDateTime(new Date(tile.q.t * 1000), "ddd hh:mm") : "")
                        + "\nUpdated " + root.updated) : ""
                    onClicked: Qt.openUrlExternally("https://finance.yahoo.com/quote/" + encodeURIComponent(
                        tile.ok && /^[A-Za-z0-9]+-[A-Za-z]{3}$/.test(modelData.spec) && tile.q.cur !== "USD" ? modelData.spec.split("-")[0] : modelData.spec))
                }

                ColumnLayout {
                    id: col
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: Kirigami.Units.largeSpacing }
                    spacing: Kirigami.Units.smallSpacing / 2
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: modelData.label
                            color: "#dfe3ee"
                            font.bold: true
                            font.pixelSize: Kirigami.Units.gridUnit * 0.8 * root.fs
                            elide: Text.ElideRight
                            // long labels elide instead of pushing the price out of the tile
                            Layout.fillWidth: true
                            Layout.minimumWidth: Kirigami.Units.gridUnit * 2
                            Layout.preferredWidth: implicitWidth
                            Layout.maximumWidth: implicitWidth
                        }
                        // dark pill keeps the change readable over the sparkline fill
                        Rectangle {
                            visible: root.cfg.showChange && tile.ok
                            color: Qt.rgba(0.10, 0.11, 0.15, 0.78)
                            radius: height / 2
                            implicitWidth: chg.implicitWidth + Kirigami.Units.smallSpacing * 3
                            implicitHeight: chg.implicitHeight + 2
                            Row {
                                id: chg
                                anchors.centerIn: parent
                                spacing: Kirigami.Units.smallSpacing * 1.5
                                Text {
                                    visible: tile.ok && tile.q.pct1d !== null && tile.q.pct1d !== undefined && root.cfg.range !== "1d"
                                    text: tile.ok && tile.q.pct1d !== null && tile.q.pct1d !== undefined ? root.pctText(tile.q.pct1d) + " 1D" : ""
                                    color: tile.ok && tile.q.pct1d < 0 ? root.downColor : root.upColor
                                    font.pixelSize: tile.small
                                    font.bold: true
                                }
                                Text {
                                    text: tile.ok ? root.pctText(tile.q.pct) + " " + root.rangeName : ""
                                    color: tile.accent
                                    font.pixelSize: tile.small
                                    font.bold: true
                                }
                            }
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: tile.ok ? root.fmt(tile.q.price, tile.q.cur) : (tile.q ? "n/a" : "…")
                            color: "#ffffff"
                            font.bold: true
                            font.pixelSize: Kirigami.Units.gridUnit * 0.95 * root.fs
                        }
                    }
                    RowLayout {
                        visible: tile.ok && (tile.hasHolding || tile.showAlt)
                        Layout.fillWidth: true
                        Item { Layout.fillWidth: true }
                        Rectangle {
                            visible: tile.hasHolding || tile.showAlt
                            color: Qt.rgba(0.10, 0.11, 0.15, 0.78)
                            radius: height / 2
                            implicitWidth: rhs.implicitWidth + Kirigami.Units.smallSpacing * 3
                            implicitHeight: rhs.implicitHeight + 2
                            Text {
                                id: rhs
                                anchors.centerIn: parent
                                color: "#aab2c5"
                                font.pixelSize: tile.small
                                textFormat: Text.StyledText
                                text: !tile.ok ? "" : tile.hasHolding
                                    ? "= " + root.fmtCompact(tile.q.price * modelData.qty, tile.q.cur)
                                      + (tile.hasCost ? " <font color='" + ((tile.q.price >= modelData.cost) ? root.upColor : root.downColor) + "'>"
                                         + root.signed((tile.q.price - modelData.cost) * modelData.qty, tile.q.cur) + " ("
                                         + ((tile.q.price / modelData.cost - 1) * 100).toFixed(1) + "%)</font>" : "")
                                    : "≈ " + root.fmtCompact(tile.q.alt, tile.q.altCur)
                            }
                        }
                    }
                    // where the price sits inside the range's low..high
                    RowLayout {
                        visible: tile.ok && root.cfg.showRangeBar
                        Layout.fillWidth: true
                        Layout.preferredWidth: parent.width * 0.6
                        spacing: Kirigami.Units.smallSpacing
                        Text { text: tile.ok ? root.fmtCompact(tile.q.rlow, tile.q.cur) : ""; color: "#aab2c5"; style: Text.Outline; styleColor: "#1a1c26"; font.pixelSize: tile.small * 0.85 }
                        Item {
                            Layout.fillWidth: true
                            Layout.maximumWidth: Kirigami.Units.gridUnit * 7
                            implicitHeight: 8
                            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 3; radius: 1.5; color: Qt.rgba(1, 1, 1, 0.18) }
                            Rectangle {
                                width: 8; height: 8; radius: 4
                                x: tile.pos * (parent.width - width)
                                color: tile.accent
                                border.width: 1; border.color: "#1a1c26"
                            }
                        }
                        Text { text: tile.ok ? root.fmtCompact(tile.q.rhigh, tile.q.cur) : ""; color: "#aab2c5"; style: Text.Outline; styleColor: "#1a1c26"; font.pixelSize: tile.small * 0.85 }
                        Item { Layout.fillWidth: true }
                    }
                }
            }
        }
        }

        // ── holdings total ──────────────────────────────────────────────
        RowLayout {
            visible: root.total.n > 0
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            Layout.bottomMargin: 0
            Text { text: "Holdings"; color: "#dfe3ee"; font.bold: true; font.pixelSize: Kirigami.Units.gridUnit * 0.75 * root.fs; Layout.fillWidth: true }
            Text {
                textFormat: Text.StyledText
                font.pixelSize: Kirigami.Units.gridUnit * 0.75 * root.fs
                color: "#ffffff"
                text: root.fmtCompact(root.total.value, root.total.cur) + (root.total.cost > 0
                    ? "  <font color='" + (root.total.pl >= 0 ? root.upColor : root.downColor) + "'>" + root.signed(root.total.pl, root.total.cur)
                      + " (" + (root.total.pl / root.total.cost * 100).toFixed(1) + "%)</font>" : "")
            }
        }

        // ── indicators ──────────────────────────────────────────────────
        Rectangle {
            visible: root.cfg.showIndicators
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.rightMargin: Kirigami.Units.smallSpacing
            Layout.topMargin: Kirigami.Units.smallSpacing
            height: 1
            color: Qt.rgba(1, 1, 1, 0.1)
        }
        GridLayout {
            id: indGrid
            visible: root.cfg.showIndicators
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            // two columns only when there is room for "USD turismo  R$6.35 +7.0%" twice
            columns: width >= Kirigami.Units.gridUnit * 24 * root.fs ? 2 : 1
            rowSpacing: Kirigami.Units.smallSpacing / 2
            columnSpacing: Kirigami.Units.largeSpacing
            readonly property real px: Kirigami.Units.gridUnit * 0.68 * root.fs
            readonly property var i: root.ind
            function v(k) { return i[k] ? i[k].value : NaN }
            function pc(x, d) { return isNaN(x) ? "—" : x.toFixed(d === undefined ? 2 : d) + "%" }
            // fixed model (static list), values bound by key: avoids re-creating delegates each refresh
            Repeater {
                model: [
                    { k: "selic",   name: "Selic",       tip: "Selic target rate (BCB SGS 432)" },
                    { k: "cdi",     name: "CDI",         tip: "CDI, annualised (BCB SGS 4389)" },
                    { k: "ipca12m", name: "IPCA 12m",    tip: "IPCA inflation, last 12 months (BCB SGS 13522)" },
                    { k: "turismo", name: "USD turismo", tip: "Dólar turismo, sell (AwesomeAPI); % = spread over the Wise mid-market rate" },
                    { k: "wise",    name: "USD Wise",    tip: "Wise mid-market USD→BRL" },
                    { k: "btcdom",  name: "BTC dom.",    tip: "Bitcoin share of total crypto market cap (CoinGecko)" },
                    { k: "fng",     name: "Fear & Greed", tip: "Crypto Fear & Greed index (alternative.me), 0 = extreme fear, 100 = extreme greed" }
                ]
                delegate: RowLayout {
                    required property var modelData
                    readonly property var d: indGrid.i[modelData.k]
                    Layout.fillWidth: true
                    // last (odd) item spans both columns so its value sits on the right edge
                    Layout.columnSpan: modelData.k === "fng" ? indGrid.columns : 1
                    spacing: Kirigami.Units.smallSpacing
                    Text { text: modelData.name; color: "#8a93a8"; font.pixelSize: indGrid.px; Layout.fillWidth: true; elide: Text.ElideRight; Layout.minimumWidth: 0
                        MouseArea { id: tipMa; anchors.fill: parent; hoverEnabled: true
                            QQC2.ToolTip.visible: containsMouse; QQC2.ToolTip.delay: 400
                            QQC2.ToolTip.text: modelData.tip + (d && d.date ? "\nAs of " + d.date : "") } }
                    Text {
                        font.pixelSize: indGrid.px
                        font.bold: true
                        textFormat: Text.StyledText
                        color: modelData.k === "fng" && d ? root.fngColor(d.value) : "#dfe3ee"
                        text: {
                            var k = modelData.k, x = indGrid.v(k)
                            if (!d) return "—"
                            if (k === "turismo") {
                                var w = indGrid.v("wise")
                                return root.fmt(x, "BRL") + (isNaN(w) ? "" : " <font color='#8a93a8'>+" + ((x / w - 1) * 100).toFixed(1) + "%</font>")
                            }
                            if (k === "wise") return root.fmt(x, "BRL")
                            if (k === "btcdom") return indGrid.pc(x, 1)
                            if (k === "fng") return x + " " + d.label
                            return indGrid.pc(x)
                        }
                    }
                }
            }
        }

        Text {
            Layout.alignment: Qt.AlignRight
            Layout.rightMargin: Kirigami.Units.largeSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            text: root.updated ? (root.stale ? "⚠ stale · updated " : "Updated ") + root.updated : (root.failed ? "⚠ fetch failed" : "Loading…")
            color: root.stale ? root.downColor : "#6c7489"
            font.pixelSize: Kirigami.Units.gridUnit * 0.6 * root.fs
        }
        }
        }
        }
    }
    }
}
