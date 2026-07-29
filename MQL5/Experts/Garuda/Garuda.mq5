//+------------------------------------------------------------------+
//|                                                       Garuda.mq5 |
//|                       PROJECT GARUDA - Multi-Currency Scalping EA |
//|                                                    Version Alpha 1.0 |
//+------------------------------------------------------------------+
#property copyright "Project Garuda"
#property version   "1.00"
#property strict

#include <Garuda/Config/Config.mqh>
#include <Garuda/Logger/Logger.mqh>
#include <Garuda/Utils/Utils.mqh>
#include <Garuda/Scanner/MarketScanner.mqh>
#include <Garuda/Signal/SignalEngine.mqh>
#include <Garuda/Risk/RiskEngine.mqh>
#include <Garuda/Portfolio/PortfolioEngine.mqh>
#include <Garuda/Decision/DecisionEngine.mqh>
#include <Garuda/Trade/TradeEngine.mqh>
#include <Garuda/Statistics/StatisticsEngine.mqh>
#include <Garuda/Utils/Dashboard.mqh>

//+------------------------------------------------------------------+
//| Core Engine: initialization, scheduling, module coordination.    |
//+------------------------------------------------------------------+
string GarudaSessionLabel()
  {
   int hour = GarudaCurrentHour();
   bool inLondon  = GarudaInHourRange(hour, Inp_LondonStartHour, Inp_LondonEndHour);
   bool inNewYork = GarudaInHourRange(hour, Inp_NewYorkStartHour, Inp_NewYorkEndHour);
   if(inLondon && inNewYork) return "London-NewYork Overlap";
   if(inLondon)              return "London";
   if(inNewYork)             return "New York";
   return "Off-session";
  }

string GarudaMarketModeLabel(ENUM_MARKET_MODE mode)
  {
   switch(mode)
     {
      case MARKET_MODE_TRENDING:         return "Trending";
      case MARKET_MODE_SIDEWAYS:         return "Sideways";
      case MARKET_MODE_HIGH_VOLATILITY:  return "High Volatility";
      case MARKET_MODE_LOW_VOLATILITY:   return "Low Volatility";
      case MARKET_MODE_ABNORMAL_SPREAD:  return "Abnormal Spread";
      default:                           return "Unknown";
     }
  }

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_Config.Init();
   if(g_Config.SymbolCount == 0)
     {
      Print("GARUDA: no symbols configured, aborting init");
      return INIT_PARAMETERS_INCORRECT;
     }

   g_Logger.Init();
   g_Logger.Info(StringFormat("Initializing with %d symbols", g_Config.SymbolCount));

   if(!g_Scanner.Init())
     {
      Print("GARUDA: Market Scanner failed to initialize");
      return INIT_FAILED;
     }

   g_RiskEngine.Init();
   g_Stats.Init();
   g_TradeEngine.Init();
   g_Dashboard.Init();

   EventSetTimer(Inp_TimerSeconds);

   g_Logger.Info("PROJECT GARUDA Alpha 1.0 initialized.");
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   g_Scanner.Deinit();
   g_Dashboard.Deinit();
   g_Logger.Deinit();
  }

//+------------------------------------------------------------------+
//| One full decision cycle: scan -> signal -> decision -> trade.    |
//+------------------------------------------------------------------+
void GarudaRunCycle()
  {
   g_RiskEngine.OnHeartbeat();
   g_Stats.OnHeartbeat();

   g_Scanner.ScanAll();
   g_TradeEngine.ManageOpenPositions();

   for(int i = 0; i < g_Config.SymbolCount; i++)
     {
      SMarketSnapshot snap = g_Scanner.Snapshots[i];
      if(!snap.valid)
         continue;

      SSignalCandidate candidate = g_SignalEngine.Evaluate(snap);

      string reason;
      bool approved = g_DecisionEngine.Evaluate(snap, candidate, reason);

      if(approved)
        {
         string dir = (candidate.direction == SIGNAL_BUY) ? "BUY" : "SELL";
         g_Logger.Decision(snap.symbol, dir, reason + StringFormat(" (score %d)", candidate.score));
         g_TradeEngine.OpenPosition(snap, candidate, reason);
        }
      else
        {
         g_Logger.Decision(snap.symbol, "WAIT", reason);
        }
     }

   string sessionLabel = GarudaSessionLabel();
   string marketLabel  = (g_Config.SymbolCount > 0) ? GarudaMarketModeLabel(g_Scanner.Snapshots[0].mode) : "-";
   g_Dashboard.Render(sessionLabel, marketLabel);
  }

//+------------------------------------------------------------------+
//| Expert tick function                                              |
//+------------------------------------------------------------------+
void OnTick()
  {
   //--- Position management (BE/trailing/partial) reacts every tick for precision.
   g_TradeEngine.ManageOpenPositions();
  }

//+------------------------------------------------------------------+
//| Timer function - drives the full scan/signal/decision cycle.     |
//+------------------------------------------------------------------+
void OnTimer()
  {
   GarudaRunCycle();
  }

//+------------------------------------------------------------------+
//| Trade transaction handler - captures closed deals for logging    |
//| and to feed the Risk/Statistics engines with real outcomes.       |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                         const MqlTradeRequest &request,
                         const MqlTradeResult &result)
  {
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD)
      return;

   ulong dealTicket = trans.deal;
   if(!HistoryDealSelect(dealTicket))
      return;
   if(HistoryDealGetInteger(dealTicket, DEAL_MAGIC) != Inp_MagicNumber)
      return;
   if(HistoryDealGetInteger(dealTicket, DEAL_ENTRY) != DEAL_ENTRY_OUT)
      return;

   //--- HandleDealClosed logs the closure and feeds both the Risk and
   //--- Statistics engines with the real outcome (profit, holding time).
   g_TradeEngine.HandleDealClosed(dealTicket);
  }
//+------------------------------------------------------------------+
