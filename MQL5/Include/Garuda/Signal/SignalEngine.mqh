//+------------------------------------------------------------------+
//|                                                 SignalEngine.mqh |
//|                                 PROJECT GARUDA - Signal Engine   |
//+------------------------------------------------------------------+
#property strict
#include "../Config/Config.mqh"
#include "../Scanner/MarketScanner.mqh"

enum ENUM_SIGNAL_DIRECTION
  {
   SIGNAL_NONE,
   SIGNAL_BUY,
   SIGNAL_SELL
  };

struct SSignalCandidate
  {
   string                  symbol;
   ENUM_SIGNAL_DIRECTION   direction;
   int                     score;      // 0-100
   string                  reason;
  };

//+------------------------------------------------------------------+
//| Generates BUY/SELL/WAIT candidates. Does NOT open trades.        |
//| Entry philosophy: many GOOD trades, not few PERFECT trades.      |
//+------------------------------------------------------------------+
class CSignalEngine
  {
public:
   SSignalCandidate Evaluate(const SMarketSnapshot &snap)
     {
      SSignalCandidate c;
      c.symbol    = snap.symbol;
      c.direction = SIGNAL_NONE;
      c.score     = 0;
      c.reason    = "no snapshot";

      if(!snap.valid)
        {
         c.reason = "invalid snapshot";
         return c;
        }

      bool emaCrossUp   = (snap.emaFastPrev <= snap.emaSlowPrev) && (snap.emaFast > snap.emaSlow);
      bool emaCrossDown = (snap.emaFastPrev >= snap.emaSlowPrev) && (snap.emaFast < snap.emaSlow);
      bool emaAboveTrend = snap.emaFast > snap.emaSlow;
      bool emaBelowTrend = snap.emaFast < snap.emaSlow;

      int score = 0;
      ENUM_SIGNAL_DIRECTION dir = SIGNAL_NONE;
      string reason = "no edge";

      //--- Fresh crossover carries the most weight (timely entries).
      if(emaCrossUp && snap.rsi < Inp_RsiOverbought)
        {
         dir = SIGNAL_BUY;
         score = 70;
         reason = "EMA fast crossed above slow";
        }
      else if(emaCrossDown && snap.rsi > Inp_RsiOversold)
        {
         dir = SIGNAL_SELL;
         score = 70;
         reason = "EMA fast crossed below slow";
        }
      //--- Established trend continuation, smaller score (still frequent, not perfect).
      else if(emaAboveTrend && snap.rsi > 50.0 && snap.rsi < Inp_RsiOverbought)
        {
         dir = SIGNAL_BUY;
         score = 55;
         reason = "EMA fast above slow, RSI bullish bias";
        }
      else if(emaBelowTrend && snap.rsi < 50.0 && snap.rsi > Inp_RsiOversold)
        {
         dir = SIGNAL_SELL;
         score = 55;
         reason = "EMA fast below slow, RSI bearish bias";
        }

      //--- Reward alignment with a clean trending market mode.
      if(dir != SIGNAL_NONE && snap.mode == MARKET_MODE_TRENDING)
        {
         score += 15;
         reason += " + trending mode";
        }
      //--- Penalize sideways/choppy conditions, still allowed if score clears threshold.
      if(dir != SIGNAL_NONE && snap.mode == MARKET_MODE_SIDEWAYS)
        {
         score -= 10;
         reason += " (sideways, reduced confidence)";
        }
      //--- RSI extremes near reversal zones: mild boost for mean-reversion confirmation.
      if(dir == SIGNAL_BUY && snap.rsi < Inp_RsiOversold + 10.0)
        {
         score += 5;
         reason += " + RSI near oversold";
        }
      if(dir == SIGNAL_SELL && snap.rsi > Inp_RsiOverbought - 10.0)
        {
         score += 5;
         reason += " + RSI near overbought";
        }

      if(score > 100) score = 100;
      if(score < 0)   score = 0;

      c.direction = dir;
      c.score     = score;
      c.reason    = reason;
      return c;
     }
  };

CSignalEngine g_SignalEngine;
//+------------------------------------------------------------------+
