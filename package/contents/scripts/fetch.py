#!/usr/bin/env python3
"""Market Tiles helper: fetch quotes from Yahoo Finance and print JSON.

usage: fetch.py RANGE [--alt=BRL] SPEC [SPEC...]
       fetch.py --indicators
SPEC is a Yahoo symbol (AAPL, BTC-USD, BRL=X) or a pair BASE-QUOTE / BASE/QUOTE
for anything Yahoo does not list directly (BTC-BRL, EUR-BRL, AAPL-BRL, VOO-EUR).
"""
import sys, json, subprocess, urllib.parse, time
from concurrent.futures import ThreadPoolExecutor

RANGES = {"1d": "5m", "5d": "30m", "1mo": "1d", "3mo": "1d", "6mo": "1d", "1y": "1wk"}
_cache = {}
FIAT = set("USD EUR GBP JPY CHF CAD AUD NZD CNY HKD SGD SEK NOK DKK PLN CZK HUF TRY ZAR MXN BRL ARS CLP COP PEN UYU INR KRW TWD THB IDR MYR PHP ILS AED SAR RUB UAH".split())


def get_json(url):
    # curl -4: IPv6 connects to Yahoo can stall ~10s on dual-stack LANs
    raw = subprocess.run(["curl", "-4", "-s", "--max-time", "8", "-H", "User-Agent: Mozilla/5.0 (X11; Linux x86_64)", url],
                         capture_output=True, text=True, timeout=12).stdout
    return json.loads(raw)


def yahoo(sym, rng):
    key = (sym, rng)
    if key in _cache:
        return _cache[key]
    url = ("https://query1.finance.yahoo.com/v8/finance/chart/%s?range=%s&interval=%s"
           % (urllib.parse.quote(sym), rng, RANGES[rng]))
    out = None
    try:
        res = get_json(url)["chart"]["result"][0]
        m = res["meta"]
        closes = [c for c in res["indicators"]["quote"][0].get("close", []) if c is not None]
        price = m.get("regularMarketPrice")
        if price is None and closes:
            price = closes[-1]
        if price is not None:
            prev = (m.get("chartPreviousClose") or m.get("previousClose") or price) if rng == "1d" \
                else (closes[0] if closes else price)
            out = {"price": price, "prev": prev, "cur": m.get("currency", "USD"),
                   "high": m.get("regularMarketDayHigh"), "low": m.get("regularMarketDayLow"),
                   "rhigh": max(closes + [price]), "rlow": min(closes + [price]),
                   "t": m.get("regularMarketTime"),
                   "spark": closes, "name": m.get("shortName") or m.get("longName") or sym}
    except Exception:
        out = None
    _cache[key] = out
    return out


def scale(q, f, fprev, cur):
    return {"price": q["price"] * f, "prev": q["prev"] * fprev, "cur": cur,
            "high": q["high"] * f if q["high"] else None, "low": q["low"] * f if q["low"] else None,
            "rhigh": q["rhigh"] * f, "rlow": q["rlow"] * f, "t": q["t"],
            "spark": [c * f for c in q["spark"]], "name": q["name"]}


def resolve(spec, rng):
    sep = "/" if "/" in spec else "-"
    a, _, b = spec.partition(sep)
    if not (sep in spec and len(b) == 3 and b.isalpha() and a.isalnum()):
        return yahoo(spec, rng)            # plain symbol (AAPL, BRK-B, BRL=X)
    a, b = a.upper(), b.upper()
    # Pair BASE-QUOTE. Yahoo's own "BTC-BRL" style tickers are other assets, so
    # only trust fiat crosses (EURBRL=X) and crypto/stock-in-USD directly.
    q = None
    if a in FIAT and b in FIAT:
        q = yahoo(a + b + "=X", rng)
    elif b == "USD":
        q = yahoo(a + "-USD", rng)
    if q:
        return q
    base = yahoo(a + "-USD", rng) or yahoo(a, rng)   # crypto in USD first (BTC is also an ETF ticker), else stock/ETF
    if not base:
        return None
    if base["cur"] == b:
        return base
    rate = yahoo(base["cur"] + b + "=X", rng) if b in FIAT else None
    return scale(base, rate["price"], rate["prev"], b) if rate else None


def pct(q):
    return (q["price"] - q["prev"]) / q["prev"] * 100 if q["prev"] else 0.0


def one(spec, rng, alt):
    q = resolve(spec, rng)
    if not q:
        return {"spec": spec, "error": "not found"}
    q = dict(q)
    q.update({"spec": spec, "pct": round(pct(q), 4)})
    d = q if rng == "1d" else resolve(spec, "1d")   # daily change next to the range change
    q["pct1d"] = round(pct(d), 4) if d else None
    if d and rng != "1d":
        q["high"], q["low"] = d["high"], d["low"]
    if alt and q["cur"] != alt and alt in FIAT:     # price in the home currency
        r = yahoo(q["cur"] + alt + "=X", "1d")
        if r:
            q["alt"], q["altRate"], q["altCur"] = q["price"] * r["price"], r["price"], alt
    n = len(q["spark"])
    if n > 60:  # thin out the sparkline
        step = n / 60.0
        q["spark"] = [q["spark"][int(i * step)] for i in range(60)] + [q["spark"][-1]]
    return q


def indicators():
    """Brazilian benchmarks + crypto sentiment, each source optional."""
    def sgs(series):
        v = get_json("https://api.bcb.gov.br/dados/serie/bcdata.sgs.%d/dados/ultimos/1?formato=json" % series)[0]
        return {"value": float(v["valor"]), "date": v["data"]}

    def turismo():
        v = get_json("https://economia.awesomeapi.com.br/json/last/USD-BRLT")["USDBRLT"]
        return {"value": float(v["ask"])}

    def wise():
        return {"value": float(get_json("https://wise.com/rates/live?source=USD&target=BRL")["value"])}

    def btcdom():
        return {"value": get_json("https://api.coingecko.com/api/v3/global")["data"]["market_cap_percentage"]["btc"]}

    def fng():
        v = get_json("https://api.alternative.me/fng/?limit=1")["data"][0]
        return {"value": int(v["value"]), "label": v["value_classification"]}

    jobs = {"selic": lambda: sgs(432), "cdi": lambda: sgs(4389), "ipca12m": lambda: sgs(13522),
            "turismo": turismo, "wise": wise, "btcdom": btcdom, "fng": fng}

    def safe(f):
        try:
            return f()
        except Exception:
            return None
    with ThreadPoolExecutor(max_workers=len(jobs)) as ex:
        res = dict(zip(jobs, ex.map(safe, jobs.values())))
    res["ts"] = int(time.time())
    return res


def main():
    if sys.argv[1:2] == ["--indicators"]:
        print(json.dumps(indicators()))
        return
    rng = sys.argv[1] if sys.argv[1] in RANGES else "1d"
    specs = sys.argv[2:]
    alt = None
    if specs and specs[0].startswith("--alt="):
        alt = specs.pop(0)[6:].upper() or None
    if not specs:
        print("[]")
        return
    with ThreadPoolExecutor(max_workers=min(8, len(specs))) as ex:
        print(json.dumps(list(ex.map(lambda s: one(s, rng, alt), specs))))


if __name__ == "__main__":
    main()
