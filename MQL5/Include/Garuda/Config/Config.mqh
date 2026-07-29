//+------------------------------------------------------------------+
//|                                                       Config.mqh |
//|                                   PROJECT GARUDA - Configuration |
//+------------------------------------------------------------------+
#property strict

#ifndef GARUDA_CONFIG_CONFIG_MQH
#define GARUDA_CONFIG_CONFIG_MQH

//--- Every tunable parameter lives here. No hardcoded values elsewhere.

enum ENUM_GARUDA_LOG_LEVEL
  {
   GARUDA_LOG_ERROR   = 0,
   GARUDA_LOG_WARNING = 1,
   GARUDA_LOG_INFO    = 2,
   GARUDA_LOG_DEBUG   = 3,
   GARUDA_LOG_TRACE   = 4
  };

//====================== GENERAL ======================
input string  Inp_Section_General        = "==== GENERAL ====";   // ---
input int     Inp_MagicNumber             = 202607290;             // Magic Number
input string  Inp_TradeComment            = "GARUDA";              // Trade Comment Prefix
input string  Inp_Symbols                 = "EURUSD,GBPUSD,USDJPY,AUDUSD,USDCHF"; // Traded Symbols (CSV)
input ENUM_TIMEFRAMES Inp_SignalTimeframe = PERIOD_M5;              // Signal Timeframe

//====================== ENGINE / SAFETY ======================
input string  Inp_Section_Engine          = "==== ENGINE / SAFETY ===="; // ---
input bool    Inp_TestMode                = false;  // Test Mode (simulate only, never send real orders)
input ENUM_GARUDA_LOG_LEVEL Inp_LogLevel  = GARUDA_LOG_INFO; // Log Level (ERROR..TRACE)
input int     Inp_TradeRetryAttempts      = 3;       // Trade Retry Attempts On Transient Errors
input int     Inp_TradeRetryDelayMs       = 500;     // Delay Between Trade Retries (ms)
input double  Inp_MinFreeMarginPercent    = 150.0;  // Minimum Free Margin After Trade (% of required margin)
input int     Inp_MaxSlippagePoints       = 20;      // Maximum Allowed Slippage (points)

//====================== MONEY MANAGEMENT ======================
input string  Inp_Section_Risk            = "==== MONEY MANAGEMENT ===="; // ---
input double  Inp_RiskPerTradePercent     = 0.25;   // Risk Per Trade (% of Equity)
input double  Inp_MaxActivePortfolioRisk  = 2.0;    // Maximum Active Portfolio Risk (%)
input int     Inp_MaxRiskSlots            = 10;     // Number of Risk Slots
input int     Inp_MaxSimultaneousPositions= 10;     // Maximum Simultaneous Positions
input int     Inp_MaxPositionsPerSymbol   = 2;       // Maximum Positions Per Symbol
input double  Inp_MaxDailyLossPercent     = 3.0;    // Maximum Daily Loss (% of Equity)
input double  Inp_MaxWeeklyLossPercent    = 6.0;    // Maximum Weekly Loss (% of Equity)
input double  Inp_MaxMonthlyLossPercent   = 10.0;   // Maximum Monthly Loss (% of Equity)
input double  Inp_MaxDrawdownPercent      = 8.0;    // Maximum Overall Drawdown (%)
input int     Inp_MaxConsecutiveLosses    = 4;       // Max Consecutive Losses Before Pause
input int     Inp_PauseMinutesAfterStreak = 120;    // Pause Duration After Loss Streak (minutes)

//====================== ENTRY / EXIT (PIPS) ======================
input string  Inp_Section_Entry           = "==== ENTRY / EXIT ===="; // ---
input int     Inp_TakeProfitPips          = 8;      // Take Profit (pips)
input int     Inp_StopLossPips            = 8;      // Stop Loss (pips)
input bool    Inp_UseBreakEven            = true;   // Enable Break Even
input int     Inp_BreakEvenTriggerPips    = 5;       // Break Even Trigger (pips)
input int     Inp_BreakEvenOffsetPips     = 1;       // Break Even Offset (pips)
input bool    Inp_UseTrailingStop         = true;   // Enable Trailing Stop
input int     Inp_TrailingStartPips       = 6;       // Trailing Start (pips)
input int     Inp_TrailingStepPips        = 2;       // Trailing Step (pips)
input bool    Inp_UsePartialClose         = true;   // Enable Partial Close
input double  Inp_PartialClosePercent     = 50.0;   // Partial Close Volume (%)
input int     Inp_PartialCloseTriggerPips = 6;       // Partial Close Trigger (pips)

//====================== SIGNAL ENGINE ======================
input string  Inp_Section_Signal          = "==== SIGNAL ENGINE ===="; // ---
input int     Inp_EmaFastPeriod           = 5;       // EMA Fast Period
input int     Inp_EmaSlowPeriod           = 13;      // EMA Slow Period
input int     Inp_RsiPeriod               = 14;      // RSI Period
input double  Inp_RsiOverbought           = 70.0;   // RSI Overbought Level
input double  Inp_RsiOversold             = 30.0;   // RSI Oversold Level
input int     Inp_MinSignalScore          = 60;      // Minimum Signal Score To Trade (0-100)

//====================== AI DECISION SUPPORT (future-ready, disabled) ======================
input string  Inp_Section_AI              = "==== AI DECISION SUPPORT (future) ===="; // ---
input bool    Inp_UseAIProbabilityFilter  = false;  // Enable AI Probability Filter (no-op until a provider is wired in)
input double  Inp_MinAIProbability        = 0.55;   // Minimum AI Probability To Allow Trade (0.0-1.0)

//====================== DECISION FILTERS ======================
input string  Inp_Section_Decision        = "==== DECISION FILTERS ===="; // ---
input double  Inp_MaxSpreadPips           = 2.5;    // Maximum Allowed Spread (pips)
input int     Inp_AtrPeriod               = 14;      // ATR Period
input double  Inp_MinAtrPips              = 3.0;    // Minimum ATR To Trade (pips)
input double  Inp_MaxAtrPips              = 40.0;   // Maximum ATR To Trade (pips, abnormal volatility guard)
input bool    Inp_UseCorrelationFilter    = true;   // Enable Correlation Exposure Filter
input int     Inp_MaxSameDirectionGroup   = 2;       // Max Same-Direction Positions Per Correlation Group

//====================== SESSION FILTER ======================
input string  Inp_Section_Session         = "==== SESSION FILTER (Broker/Server Time) ===="; // ---
input bool    Inp_UseSessionFilter        = true;   // Enable Session Filter
input int     Inp_LondonStartHour         = 9;       // London Session Start Hour
input int     Inp_LondonEndHour           = 17;      // London Session End Hour
input int     Inp_NewYorkStartHour        = 14;      // New York Session Start Hour
input int     Inp_NewYorkEndHour          = 22;      // New York Session End Hour

//====================== NEWS FILTER ======================
input string  Inp_Section_News            = "==== NEWS FILTER ====";  // ---
input bool    Inp_UseNewsFilter           = true;   // Enable High-Impact News Filter
input int     Inp_NewsMinutesBefore       = 15;      // Minutes Before News To Block Trading
input int     Inp_NewsMinutesAfter        = 15;      // Minutes After News To Block Trading

//====================== DASHBOARD / LOGGING ======================
input string  Inp_Section_Dash            = "==== DASHBOARD / LOGGING ===="; // ---
input bool    Inp_ShowDashboard           = true;   // Show On-Chart Dashboard
input bool    Inp_EnableCsvLog            = true;   // Enable CSV Trade Log
input int     Inp_TimerSeconds            = 5;       // Core Engine Timer Interval (seconds)

//+------------------------------------------------------------------+
//| Parsed runtime configuration                                      |
//+------------------------------------------------------------------+
#define GARUDA_MAX_SYMBOLS 32

class CGarudaConfig
  {
public:
   string   Symbols[GARUDA_MAX_SYMBOLS];
   int      SymbolCount;

   void Init()
     {
      SymbolCount = 0;
      string parts[];
      int n = StringSplit(Inp_Symbols, ',', parts);
      for(int i = 0; i < n && SymbolCount < GARUDA_MAX_SYMBOLS; i++)
        {
         string s = parts[i];
         StringTrimLeft(s);
         StringTrimRight(s);
         if(StringLen(s) > 0)
           {
            Symbols[SymbolCount] = s;
            SymbolCount++;
           }
        }
     }
  };

CGarudaConfig g_Config;
//+------------------------------------------------------------------+
#endif // GARUDA_CONFIG_CONFIG_MQH
