//+------------------------------------------------------------------+
//|                                                   RiskEngine.mqh |
//|                                   PROJECT GARUDA - Risk Engine   |
//+------------------------------------------------------------------+
#property strict

#ifndef GARUDA_RISK_RISKENGINE_MQH
#define GARUDA_RISK_RISKENGINE_MQH
#include "../Config/Config.mqh"
#include "../Utils/Utils.mqh"

//+------------------------------------------------------------------+
//| STRICT RULES: No Martingale. No Averaging Down. No removing SL.  |
//| No Revenge Trading. Risk is always based on current Equity.      |
//+------------------------------------------------------------------+
class CRiskEngine
  {
private:
   datetime m_dayStamp;
   double   m_dayStartEquity;
   datetime m_weekStamp;
   double   m_weekStartEquity;
   datetime m_monthStamp;
   double   m_monthStartEquity;
   double   m_equityPeak;
   int      m_consecutiveLosses;
   datetime m_pauseUntil;

   datetime DayStart(datetime t)
     {
      MqlDateTime dt;
      TimeToStruct(t, dt);
      dt.hour = 0; dt.min = 0; dt.sec = 0;
      return StructToTime(dt);
     }

   //--- Monday-anchored week start.
   datetime WeekStart(datetime t)
     {
      datetime day = DayStart(t);
      MqlDateTime dt;
      TimeToStruct(day, dt);
      int offset = (dt.day_of_week == 0) ? 6 : (dt.day_of_week - 1); // Sunday=0 -> 6 days since Monday
      return day - offset * 86400;
     }

   datetime MonthStart(datetime t)
     {
      MqlDateTime dt;
      TimeToStruct(t, dt);
      dt.day = 1; dt.hour = 0; dt.min = 0; dt.sec = 0;
      return StructToTime(dt);
     }

public:
   void Init()
     {
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      m_dayStamp          = DayStart(TimeCurrent());
      m_dayStartEquity    = equity;
      m_weekStamp         = WeekStart(TimeCurrent());
      m_weekStartEquity   = equity;
      m_monthStamp        = MonthStart(TimeCurrent());
      m_monthStartEquity  = equity;
      m_equityPeak        = equity;
      m_consecutiveLosses = 0;
      m_pauseUntil        = 0;
     }

   //--- Call once per tick/timer; rolls the daily/weekly/monthly baselines as they elapse.
   void OnHeartbeat()
     {
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);

      datetime today = DayStart(TimeCurrent());
      if(today != m_dayStamp)
        {
         m_dayStamp       = today;
         m_dayStartEquity = equity;
        }
      datetime thisWeek = WeekStart(TimeCurrent());
      if(thisWeek != m_weekStamp)
        {
         m_weekStamp       = thisWeek;
         m_weekStartEquity = equity;
        }
      datetime thisMonth = MonthStart(TimeCurrent());
      if(thisMonth != m_monthStamp)
        {
         m_monthStamp       = thisMonth;
         m_monthStartEquity = equity;
        }

      if(equity > m_equityPeak)
         m_equityPeak = equity;
     }

   double DailyPnLPercent()
     {
      if(m_dayStartEquity <= 0.0)
         return 0.0;
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      return (equity - m_dayStartEquity) / m_dayStartEquity * 100.0;
     }

   double WeeklyPnLPercent()
     {
      if(m_weekStartEquity <= 0.0)
         return 0.0;
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      return (equity - m_weekStartEquity) / m_weekStartEquity * 100.0;
     }

   double MonthlyPnLPercent()
     {
      if(m_monthStartEquity <= 0.0)
         return 0.0;
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      return (equity - m_monthStartEquity) / m_monthStartEquity * 100.0;
     }

   double CurrentDrawdownPercent()
     {
      if(m_equityPeak <= 0.0)
         return 0.0;
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      return (m_equityPeak - equity) / m_equityPeak * 100.0;
     }

   bool IsDailyLossLimitHit()
     {
      return DailyPnLPercent() <= -MathAbs(Inp_MaxDailyLossPercent);
     }

   bool IsWeeklyLossLimitHit()
     {
      return WeeklyPnLPercent() <= -MathAbs(Inp_MaxWeeklyLossPercent);
     }

   bool IsMonthlyLossLimitHit()
     {
      return MonthlyPnLPercent() <= -MathAbs(Inp_MaxMonthlyLossPercent);
     }

   bool IsMaxDrawdownHit()
     {
      return CurrentDrawdownPercent() >= Inp_MaxDrawdownPercent;
     }

   bool IsPausedForLossStreak()
     {
      return TimeCurrent() < m_pauseUntil;
     }

   //--- Feed each closed-trade result so the streak-guard can react.
   void RegisterTradeResult(double profit)
     {
      if(profit < 0.0)
        {
         m_consecutiveLosses++;
         if(m_consecutiveLosses >= Inp_MaxConsecutiveLosses)
           {
            m_pauseUntil = TimeCurrent() + Inp_PauseMinutesAfterStreak * 60;
            Print(StringFormat("GARUDA RiskEngine: %d consecutive losses, pausing until %s",
                                m_consecutiveLosses, TimeToString(m_pauseUntil)));
            m_consecutiveLosses = 0;
           }
        }
      else if(profit > 0.0)
        {
         m_consecutiveLosses = 0;
        }
     }

   //--- Money-at-risk for a given volume and stop-loss distance, as % of equity.
   double RiskPercentForVolume(const string symbol, double volume, double slDistancePrice)
     {
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      if(equity <= 0.0 || slDistancePrice <= 0.0)
         return 0.0;
      double tickValue = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
      double tickSize  = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
      if(tickSize <= 0.0)
         return 0.0;
      double riskMoney = (slDistancePrice / tickSize) * tickValue * volume;
      return riskMoney / equity * 100.0;
     }

   //--- Sum of risk across all currently-open GARUDA positions (real, SL-based).
   double GetTotalActiveRiskPercent()
     {
      double total = 0.0;
      for(int i = 0; i < PositionsTotal(); i++)
        {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0) continue;
         if(!PositionSelectByTicket(ticket)) continue;
         if(PositionGetInteger(POSITION_MAGIC) != Inp_MagicNumber) continue;

         string symbol = PositionGetString(POSITION_SYMBOL);
         double volume = PositionGetDouble(POSITION_VOLUME);
         double sl     = PositionGetDouble(POSITION_SL);
         double entry  = PositionGetDouble(POSITION_PRICE_OPEN);
         if(sl <= 0.0) continue; // no SL should never happen, but guard division
         double slDistance = MathAbs(entry - sl);
         total += RiskPercentForVolume(symbol, volume, slDistance);
        }
      return total;
     }

   int GetOpenPositionCount(const string symbol = "")
     {
      int count = 0;
      for(int i = 0; i < PositionsTotal(); i++)
        {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0) continue;
         if(!PositionSelectByTicket(ticket)) continue;
         if(PositionGetInteger(POSITION_MAGIC) != Inp_MagicNumber) continue;
         if(symbol != "" && PositionGetString(POSITION_SYMBOL) != symbol) continue;
         count++;
        }
      return count;
     }

   //--- Position sizing: solves volume from target risk% and SL distance, then
   //--- normalizes to the symbol's lot step/min/max.
   double CalculateLotSize(const string symbol, double slDistancePrice, double riskPercentOverride = -1.0)
     {
      double riskPercent = (riskPercentOverride > 0.0) ? riskPercentOverride : Inp_RiskPerTradePercent;
      double equity      = AccountInfoDouble(ACCOUNT_EQUITY);
      double tickValue    = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
      double tickSize     = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);

      if(equity <= 0.0 || slDistancePrice <= 0.0 || tickSize <= 0.0 || tickValue <= 0.0)
         return 0.0;

      double riskMoney   = equity * riskPercent / 100.0;
      double moneyPerLot = (slDistancePrice / tickSize) * tickValue;
      if(moneyPerLot <= 0.0)
         return 0.0;

      double volume = riskMoney / moneyPerLot;

      double lotStep = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
      double lotMin  = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
      double lotMax  = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);

      if(lotStep > 0.0)
         volume = MathFloor(volume / lotStep) * lotStep;
      if(volume < lotMin)
         volume = lotMin;
      if(volume > lotMax)
         volume = lotMax;

      return NormalizeDouble(volume, 2);
     }

   //--- Master gate: may the EA open ANY new trade right now?
   bool CanOpenNewTrade(string &reasonOut)
     {
      if(IsDailyLossLimitHit())
        {
         reasonOut = "daily loss limit reached";
         return false;
        }
      if(IsWeeklyLossLimitHit())
        {
         reasonOut = "weekly loss limit reached";
         return false;
        }
      if(IsMonthlyLossLimitHit())
        {
         reasonOut = "monthly loss limit reached";
         return false;
        }
      if(IsMaxDrawdownHit())
        {
         reasonOut = "max drawdown reached";
         return false;
        }
      if(IsPausedForLossStreak())
        {
         reasonOut = "paused after consecutive loss streak";
         return false;
        }
      if(GetTotalActiveRiskPercent() >= Inp_MaxActivePortfolioRisk)
        {
         reasonOut = "max active portfolio risk reached";
         return false;
        }
      if(GetOpenPositionCount() >= Inp_MaxSimultaneousPositions)
        {
         reasonOut = "max simultaneous positions reached";
         return false;
        }
      reasonOut = "ok";
      return true;
     }
  };

CRiskEngine g_RiskEngine;
//+------------------------------------------------------------------+
#endif // GARUDA_RISK_RISKENGINE_MQH
