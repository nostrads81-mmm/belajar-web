//+------------------------------------------------------------------+
//|                                                       Logger.mqh |
//|                                     PROJECT GARUDA - Logger      |
//+------------------------------------------------------------------+
#property strict

#ifndef GARUDA_LOGGER_LOGGER_MQH
#define GARUDA_LOGGER_LOGGER_MQH
#include "../Config/Config.mqh"

//+------------------------------------------------------------------+
//| Every decision the EA makes must be recorded and explainable.    |
//+------------------------------------------------------------------+
class CGarudaLogger
  {
private:
   int      m_fileHandle;
   long     m_sequence;
   string   m_fileName;

   string DatePrefix()
     {
      MqlDateTime dt;
      TimeToStruct(TimeCurrent(), dt);
      return StringFormat("%04d%02d%02d", dt.year, dt.mon, dt.day);
     }

public:
   CGarudaLogger()
     {
      m_fileHandle = INVALID_HANDLE;
      m_sequence   = 0;
     }

   void Init()
     {
      if(!Inp_EnableCsvLog)
         return;

      m_fileName = StringFormat("Garuda_TradeLog_%s.csv", DatePrefix());
      bool exists = FileIsExist(m_fileName);
      m_fileHandle = FileOpen(m_fileName, FILE_READ|FILE_WRITE|FILE_CSV|FILE_ANSI|FILE_SHARE_READ, ',');
      if(m_fileHandle == INVALID_HANDLE)
        {
         Print("GARUDA Logger: failed to open log file, error ", GetLastError());
         return;
        }
      FileSeek(m_fileHandle, 0, SEEK_END);
      if(!exists)
        {
         FileWrite(m_fileHandle,
                    "TradeID","Time","Symbol","Direction","EntryPrice","ExitPrice",
                    "Lot","RiskPercent","Spread","ATR","SignalScore",
                    "ReasonEntry","ReasonExit","HoldingSeconds","Profit");
        }
     }

   void Deinit()
     {
      if(m_fileHandle != INVALID_HANDLE)
        {
         FileClose(m_fileHandle);
         m_fileHandle = INVALID_HANDLE;
        }
     }

   //--- Unique trade id: GARUDA-YYYYMMDD-NNNNNN
   string NewTradeId()
     {
      m_sequence++;
      return StringFormat("GARUDA-%s-%06d", DatePrefix(), (int)m_sequence);
     }

private:
   void Write(ENUM_GARUDA_LOG_LEVEL level, const string tag, const string message)
     {
      if(level > Inp_LogLevel)
         return;
      Print(StringFormat("[GARUDA][%s] %s", tag, message));
     }

public:
   void Error(const string message)   { Write(GARUDA_LOG_ERROR,   "ERROR", message); }
   void Warning(const string message) { Write(GARUDA_LOG_WARNING, "WARN",  message); }
   void Info(const string message)    { Write(GARUDA_LOG_INFO,    "INFO",  message); }
   void Debug(const string message)   { Write(GARUDA_LOG_DEBUG,   "DEBUG", message); }
   void Trace(const string message)   { Write(GARUDA_LOG_TRACE,   "TRACE", message); }

   //--- Call right after any WinAPI/MQL call that can silently fail; a clean
   //--- call leaves GetLastError()==0, so this only ever logs real faults.
   void CheckLastError(const string context)
     {
      int err = GetLastError();
      if(err != 0)
        {
         Error(StringFormat("unexpected error %d in %s", err, context));
         ResetLastError();
        }
     }

   void Decision(const string symbol, const string action, const string reason)
     {
      Write(GARUDA_LOG_INFO, symbol, StringFormat("%s -> %s", action, reason));
     }

   void TradeOpened(const string tradeId, const string symbol, const string direction,
                     double entryPrice, double lot, double riskPercent, double spreadPips,
                     double atrPips, int signalScore, const string reasonEntry)
     {
      Print(StringFormat("[GARUDA][%s] OPEN %s %s lot=%.2f risk=%.2f%% score=%d reason=%s",
                          tradeId, symbol, direction, lot, riskPercent, signalScore, reasonEntry));
      if(m_fileHandle != INVALID_HANDLE)
        {
         FileWrite(m_fileHandle, tradeId, TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS),
                    symbol, direction, DoubleToString(entryPrice, 5), "",
                    DoubleToString(lot, 2), DoubleToString(riskPercent, 2),
                    DoubleToString(spreadPips, 1), DoubleToString(atrPips, 1),
                    (string)signalScore, reasonEntry, "", "", "");
         FileFlush(m_fileHandle);
        }
     }

   void TradeClosed(const string tradeId, const string symbol, double exitPrice,
                      const string reasonExit, int holdingSeconds, double profit)
     {
      Print(StringFormat("[GARUDA][%s] CLOSE %s exit=%.5f reason=%s profit=%.2f",
                          tradeId, symbol, exitPrice, reasonExit, profit));
      if(m_fileHandle != INVALID_HANDLE)
        {
         FileWrite(m_fileHandle, tradeId, TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS),
                    symbol, "", "", DoubleToString(exitPrice, 5),
                    "", "", "", "", "", "", reasonExit, (string)holdingSeconds,
                    DoubleToString(profit, 2));
         FileFlush(m_fileHandle);
        }
     }
  };

CGarudaLogger g_Logger;
//+------------------------------------------------------------------+
#endif // GARUDA_LOGGER_LOGGER_MQH
