//+------------------------------------------------------------------+
//|                                                DecisionEngine.mqh |
//|                               PROJECT GARUDA - Decision Engine   |
//+------------------------------------------------------------------+
#property strict

#ifndef GARUDA_DECISION_DECISIONENGINE_MQH
#define GARUDA_DECISION_DECISIONENGINE_MQH
#include "../Config/Config.mqh"
#include "../Utils/Utils.mqh"
#include "../Scanner/MarketScanner.mqh"
#include "../Signal/SignalEngine.mqh"
#include "../Risk/RiskEngine.mqh"
#include "../Portfolio/PortfolioEngine.mqh"
#include "../Signal/AIInterface.mqh"

//+------------------------------------------------------------------+
//| A signal only becomes a trade if ALL filters pass here.          |
//| This module owns no state - it only judges.                       |
//+------------------------------------------------------------------+
class CDecisionEngine
  {
private:
   //--- Modular news filter: kept isolated so a richer provider can replace it later.
   bool IsHighImpactNewsWindow(const string symbol, string &reasonOut)
     {
      if(!Inp_UseNewsFilter)
         return false;

      string base  = GarudaBaseCurrency(symbol);
      string quote = GarudaQuoteCurrency(symbol);
      datetime now = TimeCurrent();
      datetime from = now - Inp_NewsMinutesBefore * 60;
      datetime to   = now + Inp_NewsMinutesAfter * 60;

      string currencies[2];
      currencies[0] = base;
      currencies[1] = quote;

      for(int c = 0; c < 2; c++)
        {
         MqlCalendarValue values[];
         int n = CalendarValueHistory(values, from, to, NULL, currencies[c]);
         if(n <= 0)
            continue;

         for(int i = 0; i < n; i++)
           {
            MqlCalendarEvent evt;
            if(!CalendarEventById(values[i].event_id, evt))
               continue;
            if(evt.importance == CALENDAR_IMPORTANCE_HIGH)
              {
               reasonOut = StringFormat("high-impact news window for %s (%s)", currencies[c], evt.name);
               return true;
              }
           }
        }
      return false;
     }

public:
   //--- Returns true if the candidate is cleared to trade; fills reasonOut either way.
   bool Evaluate(const SMarketSnapshot &snap, const SSignalCandidate &candidate, string &reasonOut)
     {
      if(candidate.direction == SIGNAL_NONE)
        {
         reasonOut = "no directional signal";
         return false;
        }

      if(candidate.score < Inp_MinSignalScore)
        {
         reasonOut = StringFormat("score %d below minimum %d", candidate.score, Inp_MinSignalScore);
         return false;
        }

      if(snap.mode == MARKET_MODE_ABNORMAL_SPREAD)
        {
         reasonOut = "abnormal spread";
         return false;
        }

      if(snap.spreadPips > Inp_MaxSpreadPips)
        {
         reasonOut = StringFormat("spread %.1f pips exceeds max %.1f", snap.spreadPips, Inp_MaxSpreadPips);
         return false;
        }

      if(snap.atrPips < Inp_MinAtrPips)
        {
         reasonOut = "ATR too low (dead market)";
         return false;
        }

      if(snap.atrPips > Inp_MaxAtrPips)
        {
         reasonOut = "ATR too high (abnormal volatility)";
         return false;
        }

      if(Inp_UseSessionFilter)
        {
         int hour = GarudaCurrentHour();
         bool inLondon = GarudaInHourRange(hour, Inp_LondonStartHour, Inp_LondonEndHour);
         bool inNewYork = GarudaInHourRange(hour, Inp_NewYorkStartHour, Inp_NewYorkEndHour);
         if(!inLondon && !inNewYork)
           {
            reasonOut = "outside preferred trading session";
            return false;
           }
        }

      string newsReason;
      if(IsHighImpactNewsWindow(snap.symbol, newsReason))
        {
         reasonOut = newsReason;
         return false;
        }

      string riskReason;
      if(!g_RiskEngine.CanOpenNewTrade(riskReason))
        {
         reasonOut = riskReason;
         return false;
        }

      if(g_RiskEngine.GetOpenPositionCount(snap.symbol) >= Inp_MaxPositionsPerSymbol)
        {
         reasonOut = "max positions per symbol reached";
         return false;
        }

      if(g_PortfolioEngine.WouldExceedCorrelationLimit(snap.symbol, candidate.direction))
        {
         reasonOut = "correlation exposure limit reached";
         return false;
        }

      //--- Future AI hook: the provider only ever offers a probability; if it has
      //--- no opinion (GetProbability returns false), it has zero effect. The
      //--- Decision Engine still makes the final call either way.
      if(Inp_UseAIProbabilityFilter && g_AIProvider != NULL)
        {
         double probability;
         if(g_AIProvider.GetProbability(snap.symbol, candidate.direction, probability))
           {
            if(probability < Inp_MinAIProbability)
              {
               reasonOut = StringFormat("AI probability %.2f below minimum %.2f", probability, Inp_MinAIProbability);
               return false;
              }
           }
        }

      reasonOut = candidate.reason;
      return true;
     }
  };

CDecisionEngine g_DecisionEngine;
//+------------------------------------------------------------------+
#endif // GARUDA_DECISION_DECISIONENGINE_MQH
