import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_symbols: symbolsArea.text
    property alias cfg_refreshInterval: refresh.value
    property string cfg_range
    property alias cfg_columns: columnsBox.value
    property alias cfg_showSparkline: spark.checked
    property alias cfg_showChange: change.checked
    property alias cfg_tileOpacity: opacity.value
    property alias cfg_fontScale: fscale.value
    property string cfg_symbolsDefault
    property int cfg_refreshIntervalDefault
    property string cfg_rangeDefault
    property int cfg_columnsDefault
    property bool cfg_showSparklineDefault
    property bool cfg_showChangeDefault
    property int cfg_tileOpacityDefault
    property int cfg_fontScaleDefault
    property alias cfg_altCurrency: altCur.text
    property alias cfg_showRangeBar: rangeBar.checked
    property alias cfg_showIndicators: indicators.checked
    property string cfg_altCurrencyDefault
    property bool cfg_showRangeBarDefault
    property bool cfg_showIndicatorsDefault
    property alias cfg_showRangeSelector: rangeSel.checked
    property bool cfg_showRangeSelectorDefault

    readonly property var ranges: ["1d", "5d", "1mo", "3mo", "6mo", "1y"]

    Kirigami.FormLayout {
        QQC2.TextArea {
            id: symbolsArea
            Kirigami.FormData.label: i18n("Tiles (one per line):")
            Kirigami.FormData.labelAlignment: Qt.AlignTop
            Layout.preferredWidth: Kirigami.Units.gridUnit * 24
            Layout.preferredHeight: Kirigami.Units.gridUnit * 10
            font.family: "monospace"
            wrapMode: TextEdit.NoWrap
        }
        QQC2.Label {
            Layout.preferredWidth: Kirigami.Units.gridUnit * 24
            wrapMode: Text.WordWrap
            opacity: 0.7
            font: Kirigami.Theme.smallFont
            text: i18n("SYMBOL | label | >70000 | <50000 | qty=0.5 | cost=52000\n"
                + "SYMBOL is a Yahoo Finance ticker (AAPL, BTC-USD, BRL=X) or a pair "
                + "BASE-QUOTE for any conversion (BTC-BRL, EUR-BRL, AAPL-EUR).\n"
                + "> and < raise a desktop notification when the price crosses them; "
                + "qty shows the value of your holding, cost (average buy price) adds profit/loss "
                + "and a holdings total.")
        }
        QQC2.SpinBox { id: columnsBox; Kirigami.FormData.label: i18n("Columns:"); from: 1; to: 8 }
        QQC2.ComboBox {
            Kirigami.FormData.label: i18n("Chart / change range:")
            model: ["1 day", "5 days", "1 month", "3 months", "6 months", "1 year"]
            currentIndex: Math.max(0, ranges.indexOf(cfg_range))
            onActivated: cfg_range = ranges[currentIndex]
        }
        QQC2.SpinBox { id: refresh; Kirigami.FormData.label: i18n("Refresh (seconds):"); from: 15; to: 3600; stepSize: 15 }
        QQC2.CheckBox { id: change; Kirigami.FormData.label: i18n("Show:"); text: i18n("Change %") }
        QQC2.CheckBox { id: spark; text: i18n("Sparkline") }
        QQC2.CheckBox { id: rangeSel; text: i18n("Range buttons on top") }
        QQC2.CheckBox { id: rangeBar; text: i18n("Range low/high bar") }
        QQC2.CheckBox { id: indicators; text: i18n("Indicators (Selic, CDI, IPCA, dólar turismo, BTC dominance, Fear & Greed)") }
        QQC2.TextField {
            id: altCur
            Kirigami.FormData.label: i18n("Also show prices in:")
            placeholderText: "BRL"
            maximumLength: 3
            Layout.preferredWidth: Kirigami.Units.gridUnit * 4
        }
        QQC2.SpinBox { id: opacity; Kirigami.FormData.label: i18n("Tile opacity (%):"); from: 0; to: 100; stepSize: 5 }
        QQC2.SpinBox { id: fscale; Kirigami.FormData.label: i18n("Text size (%):"); from: 60; to: 250; stepSize: 10 }
    }
}
