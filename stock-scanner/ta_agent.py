"""
TA Agent - Technical Analysis.

Membaca CSV OHLCV hasil data_agent.py, menghitung 7 indikator teknikal
(RSI, MACD, EMA20, EMA50, VWAP, ATR, ADX, Bollinger Bands) plus Auto-Fibonacci,
lalu menyimpan hasilnya ke folder indicators/.

Cara pakai:
    python data_agent.py                        # ambil data 1d dulu
    python data_agent.py --interval 60m --period 60d
    python ta_agent.py                          # hitung indikator utk semua CSV di data/
"""

import argparse
from pathlib import Path

import numpy as np
import pandas as pd

BASE_DIR = Path(__file__).parent
DATA_DIR = BASE_DIR / "data"
OUT_DIR = BASE_DIR / "indicators"

FIB_LEVELS = [0.0, 0.236, 0.382, 0.5, 0.618, 0.786, 1.0]


# ─────────────────────────────────────
# INDIKATOR
# ─────────────────────────────────────
def ema(series: pd.Series, length: int) -> pd.Series:
    return series.ewm(span=length, adjust=False).mean()


def rsi(close: pd.Series, length: int = 14) -> pd.Series:
    delta = close.diff()
    gain = delta.clip(lower=0)
    loss = -delta.clip(upper=0)
    avg_gain = gain.ewm(alpha=1 / length, adjust=False).mean()
    avg_loss = loss.ewm(alpha=1 / length, adjust=False).mean()
    rs = avg_gain / avg_loss.replace(0, np.nan)
    return 100 - (100 / (1 + rs))


def macd(close: pd.Series, fast: int = 12, slow: int = 26, signal: int = 9):
    macd_line = ema(close, fast) - ema(close, slow)
    signal_line = ema(macd_line, signal)
    histogram = macd_line - signal_line
    return macd_line, signal_line, histogram


def true_range(df: pd.DataFrame) -> pd.Series:
    prev_close = df["Close"].shift(1)
    ranges = pd.concat(
        [df["High"] - df["Low"], (df["High"] - prev_close).abs(), (df["Low"] - prev_close).abs()],
        axis=1,
    )
    return ranges.max(axis=1)


def atr(df: pd.DataFrame, length: int = 14) -> pd.Series:
    tr = true_range(df)
    return tr.ewm(alpha=1 / length, adjust=False).mean()


def adx(df: pd.DataFrame, length: int = 14) -> pd.Series:
    up_move = df["High"].diff()
    down_move = -df["Low"].diff()

    plus_dm = np.where((up_move > down_move) & (up_move > 0), up_move, 0.0)
    minus_dm = np.where((down_move > up_move) & (down_move > 0), down_move, 0.0)

    tr = true_range(df)
    atr_smooth = tr.ewm(alpha=1 / length, adjust=False).mean()

    plus_di = 100 * pd.Series(plus_dm, index=df.index).ewm(alpha=1 / length, adjust=False).mean() / atr_smooth
    minus_di = 100 * pd.Series(minus_dm, index=df.index).ewm(alpha=1 / length, adjust=False).mean() / atr_smooth

    dx = 100 * (plus_di - minus_di).abs() / (plus_di + minus_di).replace(0, np.nan)
    return dx.ewm(alpha=1 / length, adjust=False).mean()


def bollinger_bands(close: pd.Series, length: int = 20, std_mult: float = 2.0):
    mid = close.rolling(length).mean()
    std = close.rolling(length).std()
    upper = mid + std_mult * std
    lower = mid - std_mult * std
    return upper, mid, lower


def vwap(df: pd.DataFrame) -> pd.Series:
    """VWAP intraday, reset tiap hari (butuh index datetime)."""
    typical_price = (df["High"] + df["Low"] + df["Close"]) / 3
    tp_vol = typical_price * df["Volume"]
    day = df.index.date
    cum_tp_vol = pd.Series(tp_vol.values, index=df.index).groupby(day).cumsum()
    cum_vol = df["Volume"].groupby(day).cumsum()
    return cum_tp_vol / cum_vol.replace(0, np.nan)


def auto_fibonacci(df: pd.DataFrame, lookback: int = 50) -> dict:
    """Level Fibonacci retracement dari swing high/low N bar terakhir."""
    window = df.tail(lookback)
    swing_high = window["High"].max()
    swing_low = window["Low"].min()
    diff = swing_high - swing_low
    return {f"fib_{lvl}": swing_high - diff * lvl for lvl in FIB_LEVELS}


# ─────────────────────────────────────
# DRIVER
# ─────────────────────────────────────
def compute_indicators(df: pd.DataFrame, is_intraday: bool) -> pd.DataFrame:
    df = df.copy()
    df["EMA20"] = ema(df["Close"], 20)
    df["EMA50"] = ema(df["Close"], 50)
    df["RSI14"] = rsi(df["Close"], 14)
    df["MACD"], df["MACD_Signal"], df["MACD_Hist"] = macd(df["Close"])
    df["ATR14"] = atr(df, 14)
    df["ADX14"] = adx(df, 14)
    df["BB_Upper"], df["BB_Mid"], df["BB_Lower"] = bollinger_bands(df["Close"], 20, 2.0)
    if is_intraday:
        df["VWAP"] = vwap(df)
    return df


def run(lookback_fib: int) -> None:
    files = sorted(DATA_DIR.glob("*.csv"))
    if not files:
        print(f"Tidak ada file CSV di {DATA_DIR}. Jalankan data_agent.py dulu.")
        return

    OUT_DIR.mkdir(exist_ok=True)
    print(f"Menghitung indikator untuk {len(files)} file...")

    for i, file in enumerate(files, 1):
        ticker_interval = file.stem  # contoh: BBCA_1d
        interval = ticker_interval.rsplit("_", 1)[-1]
        is_intraday = interval != "1d"

        df = pd.read_csv(file, index_col="Date", parse_dates=True)
        if len(df) < 20:
            print(f"[{i}/{len(files)}] {ticker_interval}: data kurang dari 20 baris, dilewati")
            continue

        result = compute_indicators(df, is_intraday)
        fib = auto_fibonacci(df, lookback_fib)
        for key, value in fib.items():
            result[key] = value

        out_file = OUT_DIR / f"{ticker_interval}.csv"
        result.to_csv(out_file)

        last = result.iloc[-1]
        print(
            f"[{i}/{len(files)}] {ticker_interval}: Close={last['Close']:.0f} "
            f"RSI={last['RSI14']:.1f} EMA20={last['EMA20']:.0f} EMA50={last['EMA50']:.0f} "
            f"ADX={last['ADX14']:.1f} -> {out_file.name}"
        )

    print("\nSelesai.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Hitung indikator teknikal dari data OHLCV")
    parser.add_argument("--fib-lookback", type=int, default=50, help="Jumlah bar untuk swing high/low Fibonacci (default: 50)")
    args = parser.parse_args()

    run(args.fib_lookback)
