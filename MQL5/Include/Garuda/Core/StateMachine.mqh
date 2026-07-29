//+------------------------------------------------------------------+
//|                                                 StateMachine.mqh |
//|                              PROJECT GARUDA - Core State Machine |
//+------------------------------------------------------------------+
#property strict

#ifndef GARUDA_CORE_STATEMACHINE_MQH
#define GARUDA_CORE_STATEMACHINE_MQH
#include "../Logger/Logger.mqh"

enum ENUM_GARUDA_STATE
  {
   STATE_INITIALIZING,
   STATE_SCANNING,
   STATE_ANALYZING,
   STATE_WAITING,
   STATE_OPENING,
   STATE_MANAGING,
   STATE_CLOSING,
   STATE_STOPPED
  };

//+------------------------------------------------------------------+
//| The Core Engine is a finite state machine. Every transition is   |
//| explicit and logged, so the current phase is always inspectable. |
//+------------------------------------------------------------------+
class CGarudaStateMachine
  {
private:
   ENUM_GARUDA_STATE m_state;
   datetime          m_enteredAt;

public:
   void Init()
     {
      m_state     = STATE_INITIALIZING;
      m_enteredAt = TimeCurrent();
     }

   ENUM_GARUDA_STATE State() { return m_state; }

   string StateName(ENUM_GARUDA_STATE s)
     {
      switch(s)
        {
         case STATE_INITIALIZING: return "INITIALIZING";
         case STATE_SCANNING:     return "SCANNING";
         case STATE_ANALYZING:    return "ANALYZING";
         case STATE_WAITING:      return "WAITING";
         case STATE_OPENING:      return "OPENING";
         case STATE_MANAGING:     return "MANAGING";
         case STATE_CLOSING:      return "CLOSING";
         case STATE_STOPPED:      return "STOPPED";
         default:                 return "UNKNOWN";
        }
     }

   void TransitionTo(ENUM_GARUDA_STATE newState, const string reason)
     {
      if(newState == m_state)
         return;
      g_Logger.Trace(StringFormat("state %s -> %s (%s)", StateName(m_state), StateName(newState), reason));
      m_state     = newState;
      m_enteredAt = TimeCurrent();
     }

   string CurrentStateName() { return StateName(m_state); }
  };

CGarudaStateMachine g_StateMachine;
//+------------------------------------------------------------------+
#endif // GARUDA_CORE_STATEMACHINE_MQH
