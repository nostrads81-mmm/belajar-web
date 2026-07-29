//+------------------------------------------------------------------+
//|                                            StatisticsEngine.mqh |
//|                             PROJECT GARUDA - Statistics Engine   |
//+------------------------------------------------------------------+
#property strict

#ifndef GARUDA_STATISTICS_STATISTICSENGINE_MQH
#define GARUDA_STATISTICS_STATISTICSENGINE_MQH
#include "../Config/Config.mqh"

struct SSymbolStats
  {
   string symbol;
   int    trades;
   int    wins;
   double profitSum;
  };

//+------------------------------------------------------------------+
//| Collects performance statistics for the Dashboard and analysis.  |
//+------------------------------------------------------------------+
class CStatisticsEngine
  {
private:
   int    m_totalTrades;
   int    m_totalWins;
   int    m_totalLosses;
   double m_grossProfit;
   double m_grossLoss;
   long   m_totalHoldingSeconds;

   int    m_currentStreak;   // positive = win streak, negative = loss streak
   int    m_bestWinStreak;
   int    m_worstLossStreak;

   int    m_todayTrades;
   double m_todayProfit;
   datetime m_todayStamp;

   SSymbolStats m_bySymbol[GARUDA_MAX_SYMBOLS];
   int          m_symbolCount;

   datetime DayStart(datetime t)
     {
      MqlDateTime dt;
      TimeToStruct(t, dt);
      dt.hour = 0; dt.min = 0; dt.sec = 0;
      return StructToTime(dt);
     }

   int FindOrAddSymbol(const string symbol)
     {
      for(int i = 0; i < m_symbolCount; i++)
         if(m_bySymbol[i].symbol == symbol)
            return i;
      if(m_symbolCount < GARUDA_MAX_SYMBOLS)
        {
         m_bySymbol[m_symbolCount].symbol    = symbol;
         m_bySymbol[m_symbolCount].trades    = 0;
         m_bySymbol[m_symbolCount].wins      = 0;
         m_bySymbol[m_symbolCount].profitSum = 0.0;
         m_symbolCount++;
         return m_symbolCount - 1;
        }
      return -1;
     }

public:
   void Init()
     {
      m_totalTrades = 0; m_totalWins = 0; m_totalLosses = 0;
      m_grossProfit = 0.0; m_grossLoss = 0.0; m_totalHoldingSeconds = 0;
      m_currentStreak = 0; m_bestWinStreak = 0; m_worstLossStreak = 0;
      m_todayTrades = 0; m_todayProfit = 0.0;
      m_todayStamp = DayStart(TimeCurrent());
      m_symbolCount = 0;
     }

   void OnHeartbeat()
     {
      datetime today = DayStart(TimeCurrent());
      if(today != m_todayStamp)
        {
         m_todayStamp  = today;
         m_todayTrades = 0;
         m_todayProfit = 0.0;
        }
     }

   void RegisterTrade(const string symbol, int holdingSeconds, double profit)
     {
      m_totalTrades++;
      m_todayTrades++;
      m_todayProfit += profit;
      m_totalHoldingSeconds += holdingSeconds;

      if(profit >= 0.0)
        {
         m_totalWins++;
         m_grossProfit += profit;
         m_currentStreak = (m_currentStreak > 0) ? m_currentStreak + 1 : 1;
         if(m_currentStreak > m_bestWinStreak) m_bestWinStreak = m_currentStreak;
        }
      else
        {
         m_totalLosses++;
         m_grossLoss += MathAbs(profit);
         m_currentStreak = (m_currentStreak < 0) ? m_currentStreak - 1 : -1;
         if(m_currentStreak < -m_worstLossStreak) m_worstLossStreak = -m_currentStreak;
        }

      int idx = FindOrAddSymbol(symbol);
      if(idx >= 0)
        {
         m_bySymbol[idx].trades++;
         if(profit >= 0.0) m_bySymbol[idx].wins++;
         m_bySymbol[idx].profitSum += profit;
        }
     }

   double WinRatePercent()   { return (m_totalTrades > 0) ? (double)m_totalWins / m_totalTrades * 100.0 : 0.0; }
   double ProfitFactor()     { return (m_grossLoss > 0.0) ? m_grossProfit / m_grossLoss : ((m_grossProfit > 0.0) ? 999.0 : 0.0); }
   double Expectancy()       { return (m_totalTrades > 0) ? (m_grossProfit - m_grossLoss) / m_totalTrades : 0.0; }
   double AvgHoldingSeconds(){ return (m_totalTrades > 0) ? (double)m_totalHoldingSeconds / m_totalTrades : 0.0; }
   int    TotalTrades()      { return m_totalTrades; }
   int    TodayTrades()      { return m_todayTrades; }
   double TodayProfit()      { return m_todayProfit; }
   int    BestWinStreak()    { return m_bestWinStreak; }
   int    WorstLossStreak()  { return m_worstLossStreak; }

   //--- Recovery factor = net profit / max drawdown in currency (drawdown supplied by RiskEngine as %)
   double RecoveryFactor(double maxDrawdownMoney)
     {
      double net = m_grossProfit - m_grossLoss;
      return (maxDrawdownMoney > 0.0) ? net / maxDrawdownMoney : 0.0;
     }

   string BestPair()
     {
      string best = "-"; double bestVal = -DBL_MAX;
      for(int i = 0; i < m_symbolCount; i++)
         if(m_bySymbol[i].profitSum > bestVal) { bestVal = m_bySymbol[i].profitSum; best = m_bySymbol[i].symbol; }
      return best;
     }

   string WorstPair()
     {
      string worst = "-"; double worstVal = DBL_MAX;
      for(int i = 0; i < m_symbolCount; i++)
         if(m_bySymbol[i].profitSum < worstVal) { worstVal = m_bySymbol[i].profitSum; worst = m_bySymbol[i].symbol; }
      return worst;
     }
  };

CStatisticsEngine g_Stats;
//+------------------------------------------------------------------+
#endif // GARUDA_STATISTICS_STATISTICSENGINE_MQH
