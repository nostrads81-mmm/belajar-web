"""
Data Agent - Pengumpul Data OHLCV saham BEI (Bursa Efek Indonesia).

Mengambil data harga (Open, High, Low, Close, Volume) dari Yahoo Finance
untuk daftar ticker di tickers.txt, lalu menyimpannya sebagai CSV di folder data/.

Cara pakai:
    pip install -r requirements.txt
    python data_agent.py                # ambil data Daily, 1 tahun terakhir
    python data_agent.py --interval 60m --period 60d   # ambil data 60 menit-an
"""

import argparse
import time
from pathlib import Path

import pandas as pd
import yfinance as yf

BASE_DIR = Path(__file__).parent
TICKERS_FILE = BASE_DIR / "tickers.txt"
DATA_DIR = BASE_DIR / "data"


def load_tickers(path: Path = TICKERS_FILE) -> list[str]:
    tickers = []
    for line in path.read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        tickers.append(line)
    return tickers


def fetch_ohlcv(ticker: str, interval: str, period: str) -> pd.DataFrame | None:
    symbol = f"{ticker}.JK"
    df = yf.Ticker(symbol).history(period=period, interval=interval)
    if df.empty:
        return None
    df.index.name = "Date"
    return df[["Open", "High", "Low", "Close", "Volume"]]


def run(interval: str, period: str, delay: float) -> None:
    tickers = load_tickers()
    DATA_DIR.mkdir(exist_ok=True)

    print(f"Mengambil data {len(tickers)} saham (interval={interval}, period={period})...")

    ok, failed = 0, []
    for i, ticker in enumerate(tickers, 1):
        try:
            df = fetch_ohlcv(ticker, interval, period)
            if df is None:
                failed.append(ticker)
                print(f"[{i}/{len(tickers)}] {ticker}: tidak ada data")
                continue

            out_file = DATA_DIR / f"{ticker}_{interval}.csv"
            df.to_csv(out_file)
            ok += 1
            print(f"[{i}/{len(tickers)}] {ticker}: {len(df)} baris -> {out_file.name}")
        except Exception as e:
            failed.append(ticker)
            print(f"[{i}/{len(tickers)}] {ticker}: ERROR - {e}")

        time.sleep(delay)  # hindari rate-limit Yahoo Finance

    print(f"\nSelesai. Berhasil: {ok}, Gagal: {len(failed)}")
    if failed:
        print("Ticker gagal:", ", ".join(failed))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Ambil data OHLCV saham BEI dari Yahoo Finance")
    parser.add_argument("--interval", default="1d", help="Interval candle: 1d, 60m, 15m, dst (default: 1d)")
    parser.add_argument("--period", default="1y", help="Rentang waktu: 1y, 6mo, 60d, dst (default: 1y)")
    parser.add_argument("--delay", type=float, default=0.5, help="Jeda antar request (detik) untuk hindari rate-limit")
    args = parser.parse_args()

    run(args.interval, args.period, args.delay)
