//+------------------------------------------------------------------+
//|                                                        Utils.mqh |
//|                                       PROJECT GARUDA - Utilities |
//+------------------------------------------------------------------+
#property strict

#ifndef GARUDA_UTILS_UTILS_MQH
#define GARUDA_UTILS_UTILS_MQH

//+------------------------------------------------------------------+
//| Pip helpers - correctly handle 3/5-digit brokers (JPY vs others). |
//+------------------------------------------------------------------+
double GarudaPipSize(const string symbol)
  {
   int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   if(digits == 3 || digits == 5)
      return point * 10.0;
   return point;
  }

double GarudaPipsToPrice(const string symbol, double pips)
  {
   return pips * GarudaPipSize(symbol);
  }

double GarudaPriceToPips(const string symbol, double priceDistance)
  {
   double pip = GarudaPipSize(symbol);
   if(pip <= 0.0)
      return 0.0;
   return priceDistance / pip;
  }

double GarudaSpreadPips(const string symbol)
  {
   double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
   return GarudaPriceToPips(symbol, ask - bid);
  }

//+------------------------------------------------------------------+
//| Currency-group correlation buckets (simplified).                 |
//| Pairs sharing a base or quote currency are treated as correlated.|
//+------------------------------------------------------------------+
string GarudaBaseCurrency(const string symbol)
  {
   return StringSubstr(symbol, 0, 3);
  }

string GarudaQuoteCurrency(const string symbol)
  {
   return StringSubstr(symbol, 3, 3);
  }

bool GarudaAreCorrelated(const string symbolA, const string symbolB)
  {
   if(symbolA == symbolB)
      return true;
   string baseA = GarudaBaseCurrency(symbolA);
   string quoteA = GarudaQuoteCurrency(symbolA);
   string baseB = GarudaBaseCurrency(symbolB);
   string quoteB = GarudaQuoteCurrency(symbolB);
   return (baseA == baseB || baseA == quoteB || quoteA == baseB || quoteA == quoteB);
  }

//+------------------------------------------------------------------+
//| Trading session helpers (uses TimeCurrent = broker/server time). |
//+------------------------------------------------------------------+
int GarudaCurrentHour()
  {
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   return dt.hour;
  }

bool GarudaInHourRange(int hour, int startHour, int endHour)
  {
   if(startHour <= endHour)
      return (hour >= startHour && hour < endHour);
   //--- wraps past midnight
   return (hour >= startHour || hour < endHour);
  }
//+------------------------------------------------------------------+
#endif // GARUDA_UTILS_UTILS_MQH
