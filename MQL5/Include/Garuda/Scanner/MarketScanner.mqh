//+------------------------------------------------------------------+
//|                                                MarketScanner.mqh |
//|                                PROJECT GARUDA - Market Scanner   |
//+------------------------------------------------------------------+
#property strict

#ifndef GARUDA_SCANNER_MARKETSCANNER_MQH
#define GARUDA_SCANNER_MARKETSCANNER_MQH
#include "../Config/Config.mqh"
#include "../Utils/Utils.mqh"

enum ENUM_MARKET_MODE
  {
   MARKET_MODE_TRENDING,
   MARKET_MODE_SIDEWAYS,
   MARKET_MODE_HIGH_VOLATILITY,
   MARKET_MODE_LOW_VOLATILITY,
   MARKET_MODE_ABNORMAL_SPREAD
  };

//+------------------------------------------------------------------+
//| Snapshot of one symbol's market state, refreshed every scan.     |
//+------------------------------------------------------------------+
struct SMarketSnapshot
  {
   string            symbol;
   double            emaFast;
   double            emaSlow;
   double            emaFastPrev;
   double            emaSlowPrev;
   double            rsi;
   double            atrPips;
   double            spreadPips;
   double            bid;
   double            ask;
   ENUM_MARKET_MODE  mode;
   bool              valid;
  };

//+------------------------------------------------------------------+
//| Scans all enabled symbols and builds a fresh snapshot for each.  |
//+------------------------------------------------------------------+
class CMarketScanner
  {
private:
   int      m_emaFastHandle[GARUDA_MAX_SYMBOLS];
   int      m_emaSlowHandle[GARUDA_MAX_SYMBOLS];
   int      m_rsiHandle[GARUDA_MAX_SYMBOLS];
   int      m_atrHandle[GARUDA_MAX_SYMBOLS];

public:
   SMarketSnapshot Snapshots[GARUDA_MAX_SYMBOLS];

   bool Init()
     {
      for(int i = 0; i < g_Config.SymbolCount; i++)
        {
         string sym = g_Config.Symbols[i];
         if(!SymbolSelect(sym, true))
           {
            Print("GARUDA Scanner: symbol not available: ", sym);
            m_emaFastHandle[i] = INVALID_HANDLE;
            continue;
           }
         m_emaFastHandle[i] = iMA(sym, Inp_SignalTimeframe, Inp_EmaFastPeriod, 0, MODE_EMA, PRICE_CLOSE);
         m_emaSlowHandle[i] = iMA(sym, Inp_SignalTimeframe, Inp_EmaSlowPeriod, 0, MODE_EMA, PRICE_CLOSE);
         m_rsiHandle[i]     = iRSI(sym, Inp_SignalTimeframe, Inp_RsiPeriod, PRICE_CLOSE);
         m_atrHandle[i]     = iATR(sym, Inp_SignalTimeframe, Inp_AtrPeriod);

         if(m_emaFastHandle[i] == INVALID_HANDLE || m_emaSlowHandle[i] == INVALID_HANDLE ||
            m_rsiHandle[i] == INVALID_HANDLE || m_atrHandle[i] == INVALID_HANDLE)
           {
            Print("GARUDA Scanner: failed to create indicator handle for ", sym);
            return false;
           }
        }
      return true;
     }

   void Deinit()
     {
      for(int i = 0; i < g_Config.SymbolCount; i++)
        {
         if(m_emaFastHandle[i] != INVALID_HANDLE) IndicatorRelease(m_emaFastHandle[i]);
         if(m_emaSlowHandle[i] != INVALID_HANDLE) IndicatorRelease(m_emaSlowHandle[i]);
         if(m_rsiHandle[i]     != INVALID_HANDLE) IndicatorRelease(m_rsiHandle[i]);
         if(m_atrHandle[i]     != INVALID_HANDLE) IndicatorRelease(m_atrHandle[i]);
        }
     }

   //--- Refresh snapshots for every configured symbol.
   void ScanAll()
     {
      for(int i = 0; i < g_Config.SymbolCount; i++)
         ScanOne(i);
     }

private:
   void ScanOne(const int idx)
     {
      //--- Not ZeroMemory(): SMarketSnapshot holds a `string` member, and
      //--- ZeroMemory() on a struct with string/dynamic fields corrupts its
      //--- reference-counted handle instead of releasing it (MQL5 docs warning).
      SMarketSnapshot snap;
      snap.symbol      = g_Config.Symbols[idx];
      snap.emaFast     = 0.0;
      snap.emaSlow     = 0.0;
      snap.emaFastPrev = 0.0;
      snap.emaSlowPrev = 0.0;
      snap.rsi         = 0.0;
      snap.atrPips     = 0.0;
      snap.spreadPips  = 0.0;
      snap.bid         = 0.0;
      snap.ask         = 0.0;
      snap.mode        = MARKET_MODE_SIDEWAYS;
      snap.valid       = false;

      if(m_emaFastHandle[idx] == INVALID_HANDLE)
        {
         Snapshots[idx] = snap;
         return;
        }

      double emaFastBuf[], emaSlowBuf[], rsiBuf[], atrBuf[];
      ArraySetAsSeries(emaFastBuf, true);
      ArraySetAsSeries(emaSlowBuf, true);
      ArraySetAsSeries(rsiBuf, true);
      ArraySetAsSeries(atrBuf, true);

      if(CopyBuffer(m_emaFastHandle[idx], 0, 0, 3, emaFastBuf) < 3) return;
      if(CopyBuffer(m_emaSlowHandle[idx], 0, 0, 3, emaSlowBuf) < 3) return;
      if(CopyBuffer(m_rsiHandle[idx], 0, 0, 2, rsiBuf) < 2) return;
      if(CopyBuffer(m_atrHandle[idx], 0, 0, 2, atrBuf) < 2) return;

      string sym = snap.symbol;
      snap.emaFast     = emaFastBuf[0];
      snap.emaSlow     = emaSlowBuf[0];
      snap.emaFastPrev = emaFastBuf[1];
      snap.emaSlowPrev = emaSlowBuf[1];
      snap.rsi         = rsiBuf[0];
      snap.atrPips     = GarudaPriceToPips(sym, atrBuf[0]);
      snap.bid         = SymbolInfoDouble(sym, SYMBOL_BID);
      snap.ask         = SymbolInfoDouble(sym, SYMBOL_ASK);
      snap.spreadPips  = GarudaSpreadPips(sym);

      //--- Market mode classification
      if(snap.spreadPips > Inp_MaxSpreadPips * 2.0)
         snap.mode = MARKET_MODE_ABNORMAL_SPREAD;
      else if(snap.atrPips > Inp_MaxAtrPips)
         snap.mode = MARKET_MODE_HIGH_VOLATILITY;
      else if(snap.atrPips < Inp_MinAtrPips)
         snap.mode = MARKET_MODE_LOW_VOLATILITY;
      else if(MathAbs(snap.emaFast - snap.emaSlow) > MathAbs(snap.emaFastPrev - snap.emaSlowPrev))
         snap.mode = MARKET_MODE_TRENDING;
      else
         snap.mode = MARKET_MODE_SIDEWAYS;

      snap.valid = true;
      Snapshots[idx] = snap;
     }
  };

CMarketScanner g_Scanner;
//+------------------------------------------------------------------+
#endif // GARUDA_SCANNER_MARKETSCANNER_MQH
