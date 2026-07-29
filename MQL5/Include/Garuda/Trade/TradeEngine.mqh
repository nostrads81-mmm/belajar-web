//+------------------------------------------------------------------+
//|                                                  TradeEngine.mqh |
//|                                   PROJECT GARUDA - Trade Engine  |
//+------------------------------------------------------------------+
#property strict

#ifndef GARUDA_TRADE_TRADEENGINE_MQH
#define GARUDA_TRADE_TRADEENGINE_MQH
#include <Trade/Trade.mqh>
#include "../Config/Config.mqh"
#include "../Utils/Utils.mqh"
#include "../Scanner/MarketScanner.mqh"
#include "../Signal/SignalEngine.mqh"
#include "../Risk/RiskEngine.mqh"
#include "../Logger/Logger.mqh"
#include "../Statistics/StatisticsEngine.mqh"
#include "TradeValidator.mqh"

//+------------------------------------------------------------------+
//| Owns all order placement/modification. No Martingale. No SL      |
//| removal. Every open/close is logged with a reason.                |
//+------------------------------------------------------------------+
class CTradeEngine
  {
private:
   CTrade m_trade;
   ulong  m_partiallyClosedTickets[];

   //--- Encode our own trade id inside the position comment: "GARUDA|<id>"
   string BuildComment(const string tradeId)
     {
      return StringFormat("%s|%s", Inp_TradeComment, tradeId);
     }

   string ExtractTradeId(const string comment)
     {
      int pos = StringFind(comment, "|");
      if(pos < 0)
         return comment;
      return StringSubstr(comment, pos + 1);
     }

   bool WasPartiallyClosed(ulong ticket)
     {
      for(int i = 0; i < ArraySize(m_partiallyClosedTickets); i++)
         if(m_partiallyClosedTickets[i] == ticket)
            return true;
      return false;
     }

   void MarkPartiallyClosed(ulong ticket)
     {
      int n = ArraySize(m_partiallyClosedTickets);
      ArrayResize(m_partiallyClosedTickets, n + 1);
      m_partiallyClosedTickets[n] = ticket;
     }

public:
   void Init()
     {
      m_trade.SetExpertMagicNumber(Inp_MagicNumber);
      m_trade.SetMarginMode();
      m_trade.LogLevel(LOG_LEVEL_ERRORS);
      //--- SetTypeFillingBySymbol is deliberately NOT called here: Garuda trades
      //--- up to 32 symbols, and each one's supported filling mode can differ
      //--- from the chart symbol's. It's set per-symbol in OpenPosition() instead.
     }

   //--- Opens a market position sized by the Risk Engine. Always attaches SL/TP.
   //--- Validated before send, retried on transient errors, simulated in Test Mode.
   bool OpenPosition(const SMarketSnapshot &snap, const SSignalCandidate &candidate, const string reasonEntry)
     {
      bool isBuy = (candidate.direction == SIGNAL_BUY);
      double price = isBuy ? snap.ask : snap.bid;

      double slDistance = GarudaPipsToPrice(snap.symbol, Inp_StopLossPips);
      double tpDistance = GarudaPipsToPrice(snap.symbol, Inp_TakeProfitPips);
      double sl = isBuy ? price - slDistance : price + slDistance;
      double tp = isBuy ? price + tpDistance : price - tpDistance;

      double lot = g_RiskEngine.CalculateLotSize(snap.symbol, slDistance);
      if(lot <= 0.0)
        {
         g_Logger.Decision(snap.symbol, "SKIP", "computed lot size is zero");
         return false;
        }

      int digits = (int)SymbolInfoInteger(snap.symbol, SYMBOL_DIGITS);
      sl = NormalizeDouble(sl, digits);
      tp = NormalizeDouble(tp, digits);

      string validationReason;
      if(!g_TradeValidator.Validate(snap.symbol, isBuy, lot, price, sl, tp, validationReason))
        {
         g_Logger.Decision(snap.symbol, "REJECTED", "trade validation failed: " + validationReason);
         return false;
        }

      string tradeId = g_Logger.NewTradeId();

      if(Inp_TestMode)
        {
         g_Logger.Info(StringFormat("[TEST MODE] would OPEN %s %s lot=%.2f price=%.5f sl=%.5f tp=%.5f (%s)",
                                     snap.symbol, isBuy ? "BUY" : "SELL", lot, price, sl, tp, tradeId));
         return true;
        }

      m_trade.SetDeviationInPoints(Inp_MaxSlippagePoints);
      m_trade.SetTypeFillingBySymbol(snap.symbol);
      bool sent = SendWithRetry(isBuy, snap.symbol, lot, price, sl, tp, BuildComment(tradeId));

      if(!sent)
        {
         g_Logger.Error(StringFormat("%s order send failed after retries: retcode=%d",
                                      snap.symbol, m_trade.ResultRetcode()));
         return false;
        }

      double riskPercent = g_RiskEngine.RiskPercentForVolume(snap.symbol, lot, slDistance);
      g_Logger.TradeOpened(tradeId, snap.symbol, isBuy ? "BUY" : "SELL", price, lot,
                            riskPercent, snap.spreadPips, snap.atrPips, candidate.score, reasonEntry);
      return true;
     }

private:
   //--- Retries only on transient/broker-side errors; never retries a rejected/invalid request.
   bool SendWithRetry(bool isBuy, const string symbol, double lot, double price,
                       double sl, double tp, const string comment)
     {
      for(int attempt = 1; attempt <= Inp_TradeRetryAttempts; attempt++)
        {
         bool sent = isBuy
                     ? m_trade.Buy(lot, symbol, price, sl, tp, comment)
                     : m_trade.Sell(lot, symbol, price, sl, tp, comment);
         if(sent)
            return true;

         int retcode = m_trade.ResultRetcode();
         if(!g_TradeValidator.IsRetryable(retcode) || attempt == Inp_TradeRetryAttempts)
           {
            g_Logger.Error(StringFormat("%s order attempt %d/%d failed, retcode=%d (%s)",
                                         symbol, attempt, Inp_TradeRetryAttempts, retcode,
                                         g_TradeValidator.IsRetryable(retcode) ? "retries exhausted" : "non-retryable"));
            return false;
           }

         g_Logger.Warning(StringFormat("%s order attempt %d/%d failed, retcode=%d, retrying...",
                                        symbol, attempt, Inp_TradeRetryAttempts, retcode));
         Sleep(Inp_TradeRetryDelayMs);
         //--- refresh price for the retry, otherwise a stale price invites another requote
         price = isBuy ? SymbolInfoDouble(symbol, SYMBOL_ASK) : SymbolInfoDouble(symbol, SYMBOL_BID);
        }
      return false;
     }

public:

   //--- Break-even, trailing stop and partial close for every open GARUDA position.
   void ManageOpenPositions()
     {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0) continue;
         if(!PositionSelectByTicket(ticket)) continue;
         if(PositionGetInteger(POSITION_MAGIC) != Inp_MagicNumber) continue;

         string symbol   = PositionGetString(POSITION_SYMBOL);
         bool   isBuy    = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
         double entry    = PositionGetDouble(POSITION_PRICE_OPEN);
         double sl       = PositionGetDouble(POSITION_SL);
         double tp       = PositionGetDouble(POSITION_TP);
         double volume   = PositionGetDouble(POSITION_VOLUME);
         double curPrice = isBuy ? SymbolInfoDouble(symbol, SYMBOL_BID) : SymbolInfoDouble(symbol, SYMBOL_ASK);

         double profitDistance = isBuy ? (curPrice - entry) : (entry - curPrice);
         double profitPips     = GarudaPriceToPips(symbol, profitDistance);
         int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);

         //--- Break-even
         if(Inp_UseBreakEven && profitPips >= Inp_BreakEvenTriggerPips)
           {
            double beOffset = GarudaPipsToPrice(symbol, Inp_BreakEvenOffsetPips);
            double beLevel  = isBuy ? entry + beOffset : entry - beOffset;
            bool needUpdate = isBuy ? (sl < beLevel) : (sl > beLevel || sl == 0.0);
            if(needUpdate)
              {
               beLevel = NormalizeDouble(beLevel, digits);
               m_trade.PositionModify(ticket, beLevel, tp);
               sl = beLevel;
              }
           }

         //--- Trailing stop (only ever tightens toward price, never loosens)
         if(Inp_UseTrailingStop && profitPips >= Inp_TrailingStartPips)
           {
            double trailDistance = GarudaPipsToPrice(symbol, Inp_TrailingStepPips);
            double newSl = isBuy ? curPrice - trailDistance : curPrice + trailDistance;
            newSl = NormalizeDouble(newSl, digits);
            bool better = isBuy ? (newSl > sl) : (newSl < sl || sl == 0.0);
            if(better)
               m_trade.PositionModify(ticket, newSl, tp);
           }

         //--- Partial close once, at the configured trigger
         if(Inp_UsePartialClose && profitPips >= Inp_PartialCloseTriggerPips && !WasPartiallyClosed(ticket))
           {
            double closeVolume = NormalizeDouble(volume * Inp_PartialClosePercent / 100.0, 2);
            double lotStep = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
            double lotMin  = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
            if(lotStep > 0.0)
               closeVolume = MathFloor(closeVolume / lotStep) * lotStep;
            if(closeVolume >= lotMin && closeVolume < volume)
              {
               if(m_trade.PositionClosePartial(ticket, closeVolume))
                 {
                  MarkPartiallyClosed(ticket);
                  g_Logger.Info(StringFormat("%s partial close %.2f lots at +%.1f pips",
                                              symbol, closeVolume, profitPips));
                 }
              }
           }
        }
     }

   //--- Call from OnTradeTransaction when a GARUDA position's deal closes it out.
   void HandleDealClosed(ulong dealTicket)
     {
      if(!HistoryDealSelect(dealTicket))
         return;
      if(HistoryDealGetInteger(dealTicket, DEAL_MAGIC) != Inp_MagicNumber)
         return;
      if(HistoryDealGetInteger(dealTicket, DEAL_ENTRY) != DEAL_ENTRY_OUT)
         return;

      string comment  = HistoryDealGetString(dealTicket, DEAL_COMMENT);
      string tradeId  = ExtractTradeId(comment);
      string symbol   = HistoryDealGetString(dealTicket, DEAL_SYMBOL);
      double exitPrice = HistoryDealGetDouble(dealTicket, DEAL_PRICE);
      double profit    = HistoryDealGetDouble(dealTicket, DEAL_PROFIT)
                        + HistoryDealGetDouble(dealTicket, DEAL_SWAP)
                        + HistoryDealGetDouble(dealTicket, DEAL_COMMISSION);
      ulong  posId     = (ulong)HistoryDealGetInteger(dealTicket, DEAL_POSITION_ID);

      long openTimeMsc = 0;
      if(HistorySelectByPosition(posId))
        {
         for(int i = 0; i < HistoryDealsTotal(); i++)
           {
            ulong dt = HistoryDealGetTicket(i);
            if(HistoryDealGetInteger(dt, DEAL_ENTRY) == DEAL_ENTRY_IN)
              {
               openTimeMsc = HistoryDealGetInteger(dt, DEAL_TIME);
               break;
              }
           }
        }
      int holdingSeconds = (openTimeMsc > 0) ? (int)(TimeCurrent() - (datetime)openTimeMsc) : 0;

      string reasonExit = (profit >= 0) ? "TP/trailing/manual (profit)" : "SL/manual (loss)";
      g_Logger.TradeClosed(tradeId, symbol, exitPrice, reasonExit, holdingSeconds, profit);
      g_RiskEngine.RegisterTradeResult(profit);
      g_Stats.RegisterTrade(symbol, holdingSeconds, profit);
     }
  };

CTradeEngine g_TradeEngine;
//+------------------------------------------------------------------+
#endif // GARUDA_TRADE_TRADEENGINE_MQH
