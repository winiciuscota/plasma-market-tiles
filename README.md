# Market Tiles

A KDE Plasma 6 desktop widget for crypto, stocks, ETFs, commodities and currencies. Each symbol gets a
row with its price, its daily change and the change over the selected range. Each row also has a sparkline,
a low/high range bar and the price converted to your home currency. Quotes come from Yahoo Finance,
and you don't need an API key.

<p>
  <img src="screenshots/6m.png" width="32%" alt="6 month range on the desktop">
  <img src="screenshots/1d.png" width="32%" alt="1 day range with indices and currencies">
  <img src="screenshots/holdings.png" width="32%" alt="1 year range with holdings and profit/loss">
</p>

## Features

- Any Yahoo Finance ticker: `AAPL`, `VOO`, `BTC-USD`, `^GSPC`, `GC=F`, `BRL=X`.
- Pairs Yahoo doesn't list are computed from FX cross rates, for example `BTC-BRL`, `EUR-BRL`, `AAPL-EUR`.
- Range buttons (1D, 5D, 1M, 3M, 6M, 1Y) switch the sparkline and the range change. The 1D change
  stays visible next to it.
- The sparkline marks the latest price with a dot. The range bar shows where the price sits between
  the range low and high.
- Price in a home currency (default BRL; set it empty to turn this off).
- Price alerts: a desktop notification when a price crosses a level.
- Holdings: quantity and average cost give you position value, P/L and a total.
- Indicators footer (optional, Brazil-oriented): Selic, CDI, IPCA 12m, US dollar "turismo" vs Wise rate,
  BTC dominance, and the crypto Fear & Greed index. It refreshes every 30 minutes.
- Click a row to open it on Yahoo Finance. Hover a row to see the day's high and low and the
  previous close.
- Dims stale data when fetches fail.

## Requirements

- KDE Plasma 6
- `python3` and `curl`
- `notify-send` (libnotify) for price alerts

## Install

From the AUR:

    yay -S plasma6-applets-market-tiles

From a release, download `market-tiles-<version>.plasmoid` and run:

    kpackagetool6 -t Plasma/Applet -i market-tiles-1.0.0.plasmoid

From source:

    git clone https://github.com/winiciuscota/plasma-market-tiles
    kpackagetool6 -t Plasma/Applet -i plasma-market-tiles/package    # -u to upgrade

Then right-click the desktop, choose **Add Widgets…** and add **Market Tiles**.

## Configuration

Right-click the widget and choose **Configure**. Symbols take one line per row:

    SYMBOL | label | >70000 | <50000 | qty=0.5 | cost=52000

| Field | Meaning |
|---|---|
| `SYMBOL` | Yahoo ticker (`AAPL`, `BTC-USD`, `BRL=X`) or a pair `BASE-QUOTE` (`BTC-BRL`, `EUR-BRL`, `AAPL-EUR`) |
| `label` | Display name. Defaults to the symbol |
| `>N` / `<N` | Notify when the price goes above / below N |
| `qty=` | Amount held. Shows the position value |
| `cost=` | Average buy price in the quote currency. Adds P/L and the Holdings total |

Every field after the symbol is optional and can go in any order. Other settings cover the refresh
interval, home currency, columns, tile opacity, font scale, and toggles for the sparkline, range
bar, range selector and indicators.

## Data sources

The widget reads quotes from the public Yahoo Finance chart endpoint. The indicators come from the
Banco Central do Brasil SGS API (Selic, CDI, IPCA), AwesomeAPI (dólar turismo), Wise, CoinGecko and
alternative.me (Fear & Greed). These are unofficial, free endpoints. If one of them changes or goes
down, only its row is affected.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
