//+------------------------------------------------------------------+
//|                                               TradeValidator.mqh |
//|                             PROJECT GARUDA - Pre-Trade Validation |
//+------------------------------------------------------------------+
#property strict

#ifndef GARUDA_TRADE_TRADEVALIDATOR_MQH
#define GARUDA_TRADE_TRADEVALIDATOR_MQH
#include "../Config/Config.mqh"
#include "../Logger/Logger.mqh"
#include "../Risk/RiskEngine.mqh"
#include "../Utils/Utils.mqh"

//+------------------------------------------------------------------+
//| Fail-safe gate: every field an order needs is checked BEFORE it   |
//| is sent. No trade operation reaches the broker unvalidated.       |
//+------------------------------------------------------------------+
class CTradeValidator
  {
public:
   //--- Returns true only if every check passes; reasonOut always explains the result.
   bool Validate(const string symbol, bool isBuy, double volume, double price, double sl, double tp, string &reasonOut)
     {
      //--- 1. Trading permission (terminal, account, symbol level)
      if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
        {
         reasonOut = "Algo Trading disabled in terminal";
         return false;
        }
      if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
        {
         reasonOut = "EA trading not allowed (check Common tab permissions)";
         return false;
        }
      if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))
        {
         reasonOut = "account does not allow trading";
         return false;
        }
      if(AccountInfoInteger(ACCOUNT_TRADE_EXPERT) == 0)
        {
         reasonOut = "expert advisor trading disabled for this account";
         return false;
        }

      ENUM_SYMBOL_TRADE_MODE tradeMode = (ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(symbol, SYMBOL_TRADE_MODE);
      if(tradeMode == SYMBOL_TRADE_MODE_DISABLED)
        {
         reasonOut = symbol + " trading disabled";
         return false;
        }
      if(tradeMode == SYMBOL_TRADE_MODE_CLOSEONLY)
        {
         reasonOut = symbol + " is close-only";
         return false;
        }

      //--- 2. Market open (session state, not our London/NY preference filter)
      MqlDateTime nowDt;
      TimeToStruct(TimeCurrent(), nowDt);
      datetime sessFrom, sessTo;
      if(!SymbolInfoSessionTrade(symbol, (ENUM_DAY_OF_WEEK)nowDt.day_of_week, 0, sessFrom, sessTo))
        {
         reasonOut = symbol + " market appears closed (no trade session today)";
         return false;
        }

      //--- 3. Spread sanity (defensive re-check; Decision Engine already filters this)
      double spreadPips = GarudaSpreadPips(symbol);
      if(spreadPips <= 0.0)
        {
         reasonOut = symbol + " invalid/zero spread quote";
         return false;
        }

      //--- 4. Volume within broker limits
      double lotMin  = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
      double lotMax  = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
      double lotStep = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
      if(volume < lotMin || volume > lotMax)
        {
         reasonOut = StringFormat("volume %.2f outside broker range [%.2f, %.2f]", volume, lotMin, lotMax);
         return false;
        }
      if(lotStep > 0.0)
        {
         double steps = MathRound(volume / lotStep);
         if(MathAbs(volume - steps * lotStep) > 0.0000001)
           {
            reasonOut = StringFormat("volume %.2f is not a multiple of step %.2f", volume, lotStep);
            return false;
           }
        }

      //--- 5. Stop level (minimum broker distance for SL/TP from price)
      int stopLevelPoints = (int)SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
      double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
      double minDistance = stopLevelPoints * point;
      if(minDistance > 0.0)
        {
         if(sl > 0.0 && MathAbs(price - sl) < minDistance)
           {
            reasonOut = StringFormat("SL distance below broker stop level (%d points)", stopLevelPoints);
            return false;
           }
         if(tp > 0.0 && MathAbs(price - tp) < minDistance)
           {
            reasonOut = StringFormat("TP distance below broker stop level (%d points)", stopLevelPoints);
            return false;
           }
        }

      //--- 6. Free margin headroom (require a safety buffer beyond the raw requirement)
      double marginRequired = 0.0;
      ENUM_ORDER_TYPE orderType = isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
      if(!OrderCalcMargin(orderType, symbol, volume, price, marginRequired))
        {
         reasonOut = "unable to calculate required margin";
         return false;
        }
      double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      double requiredWithBuffer = marginRequired * (Inp_MinFreeMarginPercent / 100.0);
      if(freeMargin < requiredWithBuffer)
        {
         reasonOut = StringFormat("insufficient free margin: have %.2f, need %.2f (with buffer)",
                                   freeMargin, requiredWithBuffer);
         return false;
        }

      //--- 7. Existing exposure (defensive re-check; Decision/Risk Engines are the primary gate)
      if(g_RiskEngine.GetOpenPositionCount(symbol) >= Inp_MaxPositionsPerSymbol)
        {
         reasonOut = symbol + " already at max positions per symbol";
         return false;
        }
      if(g_RiskEngine.GetOpenPositionCount() >= Inp_MaxSimultaneousPositions)
        {
         reasonOut = "already at max simultaneous positions";
         return false;
        }

      reasonOut = "validated";
      return true;
     }

   //--- Transient/retryable broker error codes (network hiccup, requote, busy, timeout).
   bool IsRetryable(int retcode)
     {
      switch(retcode)
        {
         case TRADE_RETCODE_REQUOTE:
         case TRADE_RETCODE_TIMEOUT:
         case TRADE_RETCODE_PRICE_CHANGED:
         case TRADE_RETCODE_PRICE_OFF:
         case TRADE_RETCODE_CONNECTION:
         case TRADE_RETCODE_TOO_MANY_REQUESTS:
         case TRADE_RETCODE_SERVER_DISABLES_AT:
         case TRADE_RETCODE_CLIENT_DISABLES_AT:
            return true;
         default:
            return false;
        }
     }
  };

CTradeValidator g_TradeValidator;
//+------------------------------------------------------------------+
#endif // GARUDA_TRADE_TRADEVALIDATOR_MQH
