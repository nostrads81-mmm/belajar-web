//+------------------------------------------------------------------+
//|                                              PortfolioEngine.mqh |
//|                              PROJECT GARUDA - Portfolio Engine   |
//+------------------------------------------------------------------+
#property strict

#ifndef GARUDA_PORTFOLIO_PORTFOLIOENGINE_MQH
#define GARUDA_PORTFOLIO_PORTFOLIOENGINE_MQH
#include "../Config/Config.mqh"
#include "../Utils/Utils.mqh"
#include "../Signal/SignalEngine.mqh"

//+------------------------------------------------------------------+
//| Manages exposure across all pairs; avoids correlation clustering |
//| and concentration of risk in one currency.                        |
//+------------------------------------------------------------------+
class CPortfolioEngine
  {
public:
   //--- Count open GARUDA positions correlated with `symbol` that share `direction`.
   int CountCorrelatedSameDirection(const string symbol, ENUM_SIGNAL_DIRECTION direction)
     {
      int count = 0;
      long wantType = (direction == SIGNAL_BUY) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;

      for(int i = 0; i < PositionsTotal(); i++)
        {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0) continue;
         if(!PositionSelectByTicket(ticket)) continue;
         if(PositionGetInteger(POSITION_MAGIC) != Inp_MagicNumber) continue;

         string posSymbol = PositionGetString(POSITION_SYMBOL);
         if(!GarudaAreCorrelated(posSymbol, symbol))
            continue;
         if(PositionGetInteger(POSITION_TYPE) != wantType)
            continue;

         count++;
        }
      return count;
     }

   //--- True if opening `direction` on `symbol` would breach the correlation cap.
   bool WouldExceedCorrelationLimit(const string symbol, ENUM_SIGNAL_DIRECTION direction)
     {
      if(!Inp_UseCorrelationFilter)
         return false;
      return CountCorrelatedSameDirection(symbol, direction) >= Inp_MaxSameDirectionGroup;
     }

   //--- Net exposure (in lots, signed +buy/-sell) for a single currency across all pairs.
   double NetCurrencyExposure(const string currency)
     {
      double net = 0.0;
      for(int i = 0; i < PositionsTotal(); i++)
        {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0) continue;
         if(!PositionSelectByTicket(ticket)) continue;
         if(PositionGetInteger(POSITION_MAGIC) != Inp_MagicNumber) continue;

         string posSymbol = PositionGetString(POSITION_SYMBOL);
         double volume    = PositionGetDouble(POSITION_VOLUME);
         bool isBuy       = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
         double signedVol = isBuy ? volume : -volume;

         if(GarudaBaseCurrency(posSymbol) == currency)
            net += signedVol;
         else if(GarudaQuoteCurrency(posSymbol) == currency)
            net -= signedVol;
        }
      return net;
     }
  };

CPortfolioEngine g_PortfolioEngine;
//+------------------------------------------------------------------+
#endif // GARUDA_PORTFOLIO_PORTFOLIOENGINE_MQH
