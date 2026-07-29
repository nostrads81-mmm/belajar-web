//+------------------------------------------------------------------+
//|                                                 AIInterface.mqh |
//|                    PROJECT GARUDA - Future AI Decision Interface |
//+------------------------------------------------------------------+
#property strict

#ifndef GARUDA_SIGNAL_AIINTERFACE_MQH
#define GARUDA_SIGNAL_AIINTERFACE_MQH
#include "ISignalEngine.mqh"

//+------------------------------------------------------------------+
//| Not implemented yet, by design. This interface exists so a future |
//| AI model can be plugged in WITHOUT rewriting Core/Decision/Risk.  |
//|                                                                    |
//| Contract: the AI provider only ever hands back a probability      |
//| (0.0-1.0) that a direction is correct for a symbol. It never       |
//| opens, sizes, or blocks a trade itself - the Decision Engine       |
//| remains the sole place a trade is approved or rejected.            |
//+------------------------------------------------------------------+
class IAIProbabilityProvider
  {
public:
   //--- Returns false when no opinion is available (e.g. not yet trained/loaded);
   //--- the Decision Engine must treat "unavailable" as "no AI influence".
   virtual bool GetProbability(const string symbol, ENUM_SIGNAL_DIRECTION direction, double &probabilityOut) = 0;
   virtual string Name() = 0;
   virtual ~IAIProbabilityProvider() {}
  };

//+------------------------------------------------------------------+
//| Default no-op provider. Always "unavailable" - zero behavior      |
//| change until a real model is wired in behind this same interface. |
//+------------------------------------------------------------------+
class CNullAIProvider : public IAIProbabilityProvider
  {
public:
   string Name() { return "None (AI disabled)"; }

   bool GetProbability(const string symbol, ENUM_SIGNAL_DIRECTION direction, double &probabilityOut)
     {
      probabilityOut = 0.5;
      return false;
     }
  };

IAIProbabilityProvider *g_AIProvider = NULL;

IAIProbabilityProvider *GarudaCreateAIProvider()
  {
   return new CNullAIProvider();
  }
//+------------------------------------------------------------------+
#endif // GARUDA_SIGNAL_AIINTERFACE_MQH
