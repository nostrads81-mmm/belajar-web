//+------------------------------------------------------------------+
//|                                                      Version.mqh |
//|                                  PROJECT GARUDA - Build Identity |
//+------------------------------------------------------------------+
#property strict

#ifndef GARUDA_CORE_VERSION_MQH
#define GARUDA_CORE_VERSION_MQH

//--- Bump these on every meaningful release. Kept separate from the
//--- .mq5 #property version so runtime code (dashboard/logger) can read it.
#define GARUDA_VERSION      "Alpha 1.1"
#define GARUDA_BUILD_NUMBER 2
#define GARUDA_BUILD_DATE   "2026-07-29"

string GarudaVersionString()
  {
   return StringFormat("%s (build %d, %s)", GARUDA_VERSION, GARUDA_BUILD_NUMBER, GARUDA_BUILD_DATE);
  }
//+------------------------------------------------------------------+
#endif // GARUDA_CORE_VERSION_MQH
