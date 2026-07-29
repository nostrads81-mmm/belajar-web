//+------------------------------------------------------------------+
//|                                                   Dashboard.mqh |
//|                                    PROJECT GARUDA - Dashboard    |
//+------------------------------------------------------------------+
#property strict

#ifndef GARUDA_UTILS_DASHBOARD_MQH
#define GARUDA_UTILS_DASHBOARD_MQH
#include "../Config/Config.mqh"
#include "../Core/Version.mqh"
#include "../Core/StateMachine.mqh"
#include "../Risk/RiskEngine.mqh"
#include "../Statistics/StatisticsEngine.mqh"

#define GARUDA_DASH_PREFIX "GarudaDash_"

//+------------------------------------------------------------------+
//| On-chart panel: balance, equity, floating P/L, today's stats,    |
//| drawdown, risk, open positions, session, market status.           |
//+------------------------------------------------------------------+
class CDashboard
  {
private:
   int m_lineHeight;
   int m_x, m_y;

   void Label(const string name, const string text, int line, color clr = clrWhite)
     {
      string fullName = GARUDA_DASH_PREFIX + name;
      if(ObjectFind(0, fullName) < 0)
        {
         ObjectCreate(0, fullName, OBJ_LABEL, 0, 0, 0);
         ObjectSetInteger(0, fullName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, fullName, OBJPROP_XDISTANCE, m_x);
         ObjectSetInteger(0, fullName, OBJPROP_FONTSIZE, 9);
         ObjectSetString(0, fullName, OBJPROP_FONT, "Consolas");
         ObjectSetInteger(0, fullName, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, fullName, OBJPROP_HIDDEN, true);
        }
      ObjectSetInteger(0, fullName, OBJPROP_YDISTANCE, m_y + line * m_lineHeight);
      ObjectSetString(0, fullName, OBJPROP_TEXT, text);
      ObjectSetInteger(0, fullName, OBJPROP_COLOR, clr);
     }

public:
   void Init()
     {
      m_lineHeight = 16;
      m_x = 12;
      m_y = 20;
     }

   void Deinit()
     {
      ObjectsDeleteAll(0, GARUDA_DASH_PREFIX);
     }

   void Render(const string sessionLabel, const string marketStatusLabel)
     {
      if(!Inp_ShowDashboard)
         return;
      //--- Skip chart-object churn during headless backtests/optimization runs;
      //--- Strategy Tester Visual Mode still gets the full panel.
      if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE))
         return;

      double balance   = AccountInfoDouble(ACCOUNT_BALANCE);
      double equity     = AccountInfoDouble(ACCOUNT_EQUITY);
      double floating   = equity - balance;
      double activeRisk = g_RiskEngine.GetTotalActiveRiskPercent();
      double drawdown   = g_RiskEngine.CurrentDrawdownPercent();
      int    openCount  = g_RiskEngine.GetOpenPositionCount();

      int line = 0;
      Label("Title", "===== PROJECT GARUDA " + GARUDA_VERSION + " =====", line++, clrGold);
      Label("State", "State       : " + g_StateMachine.CurrentStateName() + (Inp_TestMode ? "  [TEST MODE]" : ""),
            line++, Inp_TestMode ? clrYellow : clrWhite);
      Label("Balance", StringFormat("Balance     : %.2f", balance), line++);
      Label("Equity", StringFormat("Equity      : %.2f", equity), line++);
      Label("Floating", StringFormat("Floating P/L: %.2f", floating), line++, floating >= 0 ? clrLime : clrTomato);
      Label("TodayProfit", StringFormat("Today Profit: %.2f (%d trades)", g_Stats.TodayProfit(), g_Stats.TodayTrades()), line++);
      Label("Drawdown", StringFormat("Drawdown    : %.2f%% (max %.2f%%)", drawdown, Inp_MaxDrawdownPercent), line++,
            drawdown > Inp_MaxDrawdownPercent * 0.7 ? clrOrange : clrWhite);
      Label("Risk", StringFormat("Active Risk : %.2f%% / %.2f%% (%d slots used)",
                                  activeRisk, Inp_MaxActivePortfolioRisk, openCount), line++);
      Label("Positions", StringFormat("Open Positions: %d / %d", openCount, Inp_MaxSimultaneousPositions), line++);
      Label("Session", "Session     : " + sessionLabel, line++);
      Label("Market", "Market      : " + marketStatusLabel, line++);
      Label("WinRate", StringFormat("Win Rate    : %.1f%% (PF %.2f, Exp %.2f)",
                                     g_Stats.WinRatePercent(), g_Stats.ProfitFactor(), g_Stats.Expectancy()), line++);
      Label("Streak", StringFormat("Best Streak : +%d win / -%d loss", g_Stats.BestWinStreak(), g_Stats.WorstLossStreak()), line++);
      Label("BestWorst", StringFormat("Best/Worst  : %s / %s", g_Stats.BestPair(), g_Stats.WorstPair()), line++);

      ChartRedraw(0);
     }
  };

CDashboard g_Dashboard;
//+------------------------------------------------------------------+
#endif // GARUDA_UTILS_DASHBOARD_MQH
