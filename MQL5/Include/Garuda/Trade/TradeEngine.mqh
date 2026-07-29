//+------------------------------------------------------------------+
//|                                                  TradeEngine.mqh |
//|                                   PROJECT GARUDA - Trade Engine  |
//+------------------------------------------------------------------+
#property strict
#include <Trade/Trade.mqh>
#include "../Config/Config.mqh"
#include "../Utils/Utils.mqh"
#include "../Scanner/MarketScanner.mqh"
#include "../Signal/SignalEngine.mqh"
#include "../Risk/RiskEngine.mqh"
#include "../Logger/Logger.mqh"
#include "../Statistics/StatisticsEngine.mqh"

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
      m_trade.SetTypeFillingBySymbol(_Symbol);
      m_trade.LogLevel(LOG_LEVEL_ERRORS);
     }

   //--- Opens a market position sized by the Risk Engine. Always attaches SL/TP.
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

      string tradeId = g_Logger.NewTradeId();
      m_trade.SetDeviationInPoints(20);

      bool sent = isBuy
                  ? m_trade.Buy(lot, snap.symbol, price, sl, tp, BuildComment(tradeId))
                  : m_trade.Sell(lot, snap.symbol, price, sl, tp, BuildComment(tradeId));

      if(!sent)
        {
         g_Logger.Decision(snap.symbol, "FAILED", StringFormat("order send failed: %d", m_trade.ResultRetcode()));
         return false;
        }

      double riskPercent = g_RiskEngine.RiskPercentForVolume(snap.symbol, lot, slDistance);
      g_Logger.TradeOpened(tradeId, snap.symbol, isBuy ? "BUY" : "SELL", price, lot,
                            riskPercent, snap.spreadPips, snap.atrPips, candidate.score, reasonEntry);
      return true;
     }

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
