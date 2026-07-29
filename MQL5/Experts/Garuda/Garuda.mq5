//+------------------------------------------------------------------+
//|                                                       Garuda.mq5 |
//|                       PROJECT GARUDA - Multi-Currency Scalping EA |
//|                                                    Version Alpha 1.0 |
//+------------------------------------------------------------------+
#property copyright "Project Garuda"
#property version   "1.10"
#property strict

#include <Garuda/Config/Config.mqh>
#include <Garuda/Core/Version.mqh>
#include <Garuda/Core/StateMachine.mqh>
#include <Garuda/Logger/Logger.mqh>
#include <Garuda/Utils/Utils.mqh>
#include <Garuda/Scanner/MarketScanner.mqh>
#include <Garuda/Signal/SignalEngine.mqh>
#include <Garuda/Signal/AIInterface.mqh>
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
   g_StateMachine.Init();
   g_Config.Init();
   g_Logger.Init();

   g_Logger.Info(StringFormat("PROJECT GARUDA %s starting...", GarudaVersionString()));
   if(Inp_TestMode)
      g_Logger.Warning("TEST MODE is ON - no real orders will be sent.");

   if(g_Config.SymbolCount == 0)
     {
      g_Logger.Error("no symbols configured, aborting init");
      return INIT_PARAMETERS_INCORRECT;
     }

   if(!g_Scanner.Init())
     {
      g_Logger.Error("Market Scanner failed to initialize");
      return INIT_FAILED;
     }

   g_RiskEngine.Init();
   g_Stats.Init();
   g_TradeEngine.Init();
   g_Dashboard.Init();

   //--- Pluggable engines: created behind their interfaces so a future strategy
   //--- or AI provider can be swapped in without touching Core/Risk/Portfolio.
   g_SignalEngine = GarudaCreateSignalEngine();
   g_AIProvider   = GarudaCreateAIProvider();
   if(g_SignalEngine == NULL)
     {
      g_Logger.Error("failed to allocate Signal Engine");
      return INIT_FAILED;
     }
   g_Logger.Info("Signal Engine: " + g_SignalEngine.Name());
   g_Logger.Info("AI Provider: " + (g_AIProvider != NULL ? g_AIProvider.Name() : "none"));

   EventSetTimer(Inp_TimerSeconds);

   g_StateMachine.TransitionTo(STATE_SCANNING, "init complete");
   g_Logger.Info(StringFormat("PROJECT GARUDA %s initialized with %d symbols.",
                               GarudaVersionString(), g_Config.SymbolCount));
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   g_StateMachine.TransitionTo(STATE_STOPPED, "deinit reason " + (string)reason);
   EventKillTimer();
   g_Scanner.Deinit();
   g_Dashboard.Deinit();

   if(g_SignalEngine != NULL) { delete g_SignalEngine; g_SignalEngine = NULL; }
   if(g_AIProvider   != NULL) { delete g_AIProvider;   g_AIProvider   = NULL; }

   g_Logger.Deinit();
  }

//+------------------------------------------------------------------+
//| One full decision cycle, driven as explicit state transitions:   |
//| SCANNING -> ANALYZING -> (WAITING | OPENING) -> MANAGING          |
//| Runs on the timer only - this is the "heavy" path (indicators,    |
//| filters, order placement). OnTick stays cheap by design.          |
//+------------------------------------------------------------------+
void GarudaRunCycle()
  {
   g_RiskEngine.OnHeartbeat();
   g_Stats.OnHeartbeat();

   string haltReason;
   bool tradingHalted = !g_RiskEngine.CanOpenNewTrade(haltReason);
   g_StateMachine.TransitionTo(tradingHalted ? STATE_STOPPED : STATE_SCANNING, haltReason);

   g_Scanner.ScanAll();

   g_StateMachine.TransitionTo(STATE_ANALYZING, "evaluating candidates");
   for(int i = 0; i < g_Config.SymbolCount; i++)
     {
      SMarketSnapshot snap = g_Scanner.Snapshots[i];
      if(!snap.valid)
         continue;

      SSignalCandidate candidate = g_SignalEngine.Evaluate(snap);

      string reason;
      bool approved = (!tradingHalted) && g_DecisionEngine.Evaluate(snap, candidate, reason);

      if(approved)
        {
         g_StateMachine.TransitionTo(STATE_OPENING, snap.symbol + " candidate approved");
         string dir = (candidate.direction == SIGNAL_BUY) ? "BUY" : "SELL";
         g_Logger.Decision(snap.symbol, dir, reason + StringFormat(" (score %d)", candidate.score));
         g_TradeEngine.OpenPosition(snap, candidate, reason);
        }
      else
        {
         g_StateMachine.TransitionTo(STATE_WAITING, snap.symbol + " no action");
         g_Logger.Decision(snap.symbol, "WAIT", tradingHalted ? haltReason : reason);
        }
     }

   g_StateMachine.TransitionTo(STATE_MANAGING, "managing open positions");
   g_TradeEngine.ManageOpenPositions();

   string sessionLabel = GarudaSessionLabel();
   string marketLabel  = (g_Config.SymbolCount > 0) ? GarudaMarketModeLabel(g_Scanner.Snapshots[0].mode) : "-";
   g_Dashboard.Render(sessionLabel, marketLabel);
  }

//+------------------------------------------------------------------+
//| Expert tick function - intentionally cheap.                       |
//| No indicator scanning, no signal scoring, no decision filters     |
//| here; those only run on the timer. OnTick just keeps stop-loss    |
//| management (break-even/trailing/partial close) tight between      |
//| timer cycles, using data already cached on the position itself.   |
//+------------------------------------------------------------------+
void OnTick()
  {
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
