//+------------------------------------------------------------------+
//|                                               ISignalEngine.mqh |
//|                    PROJECT GARUDA - Signal Engine Contract       |
//+------------------------------------------------------------------+
#property strict

#ifndef GARUDA_SIGNAL_ISIGNALENGINE_MQH
#define GARUDA_SIGNAL_ISIGNALENGINE_MQH
#include "../Scanner/MarketScanner.mqh"

enum ENUM_SIGNAL_DIRECTION
  {
   SIGNAL_NONE,
   SIGNAL_BUY,
   SIGNAL_SELL
  };

struct SSignalCandidate
  {
   string                  symbol;
   ENUM_SIGNAL_DIRECTION   direction;
   int                     score;      // 0-100
   string                  reason;
  };

//+------------------------------------------------------------------+
//| Any strategy (GARUDA Scalping, Trend, Swing, Gold, News, or a     |
//| future AI-scored engine) implements this and plugs into Core      |
//| without the Core/Risk/Portfolio/Decision engines changing at all. |
//+------------------------------------------------------------------+
class ISignalEngine
  {
public:
   virtual SSignalCandidate Evaluate(const SMarketSnapshot &snap) = 0;
   virtual string           Name() = 0;
   virtual ~ISignalEngine() {}
  };
//+------------------------------------------------------------------+
#endif // GARUDA_SIGNAL_ISIGNALENGINE_MQH
