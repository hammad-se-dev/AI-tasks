//+------------------------------------------------------------------+
//|                                                  TrendRiskEA.mq5 |
//|                         Starter Expert Advisor for MetaTrader 5  |
//+------------------------------------------------------------------+
#property copyright "AI-tasks"
#property version   "1.00"
#property strict

#include <Trade/Trade.mqh>

CTrade trade;

input group "General"
input ulong           InpMagicNumber       = 27052026;
input ENUM_TIMEFRAMES InpSignalTimeframe   = PERIOD_CURRENT;
input bool            InpTradeOnNewBarOnly = true;
input int             InpDeviationPoints   = 10;
input int             InpMaxSpreadPoints   = 30;

input group "Risk"
input double InpRiskPercent    = 1.0;
input double InpFixedLots      = 0.0;
input int    InpAtrPeriod      = 14;
input double InpAtrStopMultiple = 2.0;
input double InpRewardRiskRatio = 2.0;

input group "Trend Signal"
input int                InpFastMAPeriod = 20;
input int                InpSlowMAPeriod = 50;
input ENUM_MA_METHOD     InpMAMethod     = MODE_EMA;
input ENUM_APPLIED_PRICE InpMAPrice      = PRICE_CLOSE;

input group "RSI Filter"
input bool   InpUseRsiFilter = true;
input int    InpRsiPeriod    = 14;
input double InpRsiBuyMin    = 50.0;
input double InpRsiSellMax   = 50.0;

input group "Trading Hours"
input bool InpUseTradingHours = false;
input int  InpStartHour       = 7;
input int  InpEndHour         = 20;

input group "Trailing Stop"
input bool   InpUseTrailingStop  = false;
input double InpTrailAtrMultiple = 1.5;

int      fastMaHandle = INVALID_HANDLE;
int      slowMaHandle = INVALID_HANDLE;
int      rsiHandle    = INVALID_HANDLE;
int      atrHandle    = INVALID_HANDLE;
datetime lastBarTime  = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   if(InpFastMAPeriod <= 0 || InpSlowMAPeriod <= 0 || InpFastMAPeriod >= InpSlowMAPeriod)
   {
      Print("Invalid moving average periods. Fast MA must be positive and lower than Slow MA.");
      return INIT_PARAMETERS_INCORRECT;
   }

   if(InpDeviationPoints < 0 || InpMaxSpreadPoints < 0)
   {
      Print("Invalid execution settings.");
      return INIT_PARAMETERS_INCORRECT;
   }

   if(InpRiskPercent < 0.0 || InpFixedLots < 0.0 || InpAtrPeriod <= 0 ||
      InpAtrStopMultiple <= 0.0 || InpRewardRiskRatio <= 0.0)
   {
      Print("Invalid risk settings.");
      return INIT_PARAMETERS_INCORRECT;
   }

   if(InpRsiPeriod <= 0 || InpRsiBuyMin < 0.0 || InpRsiBuyMin > 100.0 ||
      InpRsiSellMax < 0.0 || InpRsiSellMax > 100.0)
   {
      Print("Invalid RSI settings.");
      return INIT_PARAMETERS_INCORRECT;
   }

   if(InpUseTradingHours && (InpStartHour < 0 || InpStartHour > 23 || InpEndHour < 0 || InpEndHour > 23))
   {
      Print("Invalid trading-hour settings. Hours must be between 0 and 23.");
      return INIT_PARAMETERS_INCORRECT;
   }

   ENUM_TIMEFRAMES timeframe = SignalTimeframe();
   fastMaHandle = iMA(_Symbol, timeframe, InpFastMAPeriod, 0, InpMAMethod, InpMAPrice);
   slowMaHandle = iMA(_Symbol, timeframe, InpSlowMAPeriod, 0, InpMAMethod, InpMAPrice);
   rsiHandle    = iRSI(_Symbol, timeframe, InpRsiPeriod, PRICE_CLOSE);
   atrHandle    = iATR(_Symbol, timeframe, InpAtrPeriod);

   if(fastMaHandle == INVALID_HANDLE || slowMaHandle == INVALID_HANDLE ||
      rsiHandle == INVALID_HANDLE || atrHandle == INVALID_HANDLE)
   {
      Print("Failed to create indicator handles. Error: ", GetLastError());
      return INIT_FAILED;
   }

   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpDeviationPoints);

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(fastMaHandle != INVALID_HANDLE)
      IndicatorRelease(fastMaHandle);
   if(slowMaHandle != INVALID_HANDLE)
      IndicatorRelease(slowMaHandle);
   if(rsiHandle != INVALID_HANDLE)
      IndicatorRelease(rsiHandle);
   if(atrHandle != INVALID_HANDLE)
      IndicatorRelease(atrHandle);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   ManageTrailingStop();

   if(InpTradeOnNewBarOnly && !IsNewBar())
      return;

   if(!CanEvaluateTrade())
      return;

   if(HasOpenPosition())
      return;

   int signal = GetTradeSignal();
   if(signal == 0)
      return;

   OpenPosition(signal);
}

ENUM_TIMEFRAMES SignalTimeframe()
{
   if(InpSignalTimeframe == PERIOD_CURRENT)
      return (ENUM_TIMEFRAMES)_Period;

   return InpSignalTimeframe;
}

bool IsNewBar()
{
   datetime currentBarTime = iTime(_Symbol, SignalTimeframe(), 0);
   if(currentBarTime == 0)
      return false;

   if(currentBarTime == lastBarTime)
      return false;

   lastBarTime = currentBarTime;
   return true;
}

bool CanEvaluateTrade()
{
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED))
      return false;

   if((ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) == SYMBOL_TRADE_MODE_DISABLED)
      return false;

   if(InpUseTradingHours && !IsWithinTradingHours())
      return false;

   if(CurrentSpreadPoints() > InpMaxSpreadPoints)
      return false;

   return true;
}

bool IsWithinTradingHours()
{
   MqlDateTime serverTime;
   TimeToStruct(TimeCurrent(), serverTime);

   if(InpStartHour == InpEndHour)
      return true;

   if(InpStartHour < InpEndHour)
      return serverTime.hour >= InpStartHour && serverTime.hour < InpEndHour;

   return serverTime.hour >= InpStartHour || serverTime.hour < InpEndHour;
}

int CurrentSpreadPoints()
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0.0 || bid <= 0.0)
      return INT_MAX;

   return (int)MathRound((ask - bid) / _Point);
}

bool HasOpenPosition()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !PositionSelectByTicket(ticket))
         continue;

      if(PositionGetString(POSITION_SYMBOL) == _Symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
      {
         return true;
      }
   }

   return false;
}

int GetTradeSignal()
{
   double fastMa[3];
   double slowMa[3];
   double rsi[2];

   ArraySetAsSeries(fastMa, true);
   ArraySetAsSeries(slowMa, true);
   ArraySetAsSeries(rsi, true);

   if(CopyBuffer(fastMaHandle, 0, 0, 3, fastMa) != 3 ||
      CopyBuffer(slowMaHandle, 0, 0, 3, slowMa) != 3)
   {
      return 0;
   }

   bool crossedUp = fastMa[2] <= slowMa[2] && fastMa[1] > slowMa[1];
   bool crossedDown = fastMa[2] >= slowMa[2] && fastMa[1] < slowMa[1];

   if(!crossedUp && !crossedDown)
      return 0;

   if(InpUseRsiFilter)
   {
      if(CopyBuffer(rsiHandle, 0, 0, 2, rsi) != 2)
         return 0;

      if(crossedUp && rsi[1] < InpRsiBuyMin)
         return 0;

      if(crossedDown && rsi[1] > InpRsiSellMax)
         return 0;
   }

   if(crossedUp)
      return 1;

   if(crossedDown)
      return -1;

   return 0;
}

void OpenPosition(const int signal)
{
   double atr = CurrentAtr();
   if(atr <= 0.0)
      return;

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0.0 || bid <= 0.0)
      return;

   double entry = signal > 0 ? ask : bid;
   double stopDistance = MinimumStopDistance(atr * InpAtrStopMultiple);
   double stopLoss = signal > 0 ? entry - stopDistance : entry + stopDistance;
   double takeProfit = signal > 0 ? entry + (stopDistance * InpRewardRiskRatio)
                                  : entry - (stopDistance * InpRewardRiskRatio);

   stopLoss = NormalizePrice(stopLoss);
   takeProfit = NormalizePrice(takeProfit);

   double volume = CalculatePositionSize(signal, entry, stopLoss);
   if(volume <= 0.0)
   {
      Print("Position size is below the broker minimum or could not be calculated.");
      return;
   }

   bool placed = false;
   if(signal > 0)
      placed = trade.Buy(volume, _Symbol, ask, stopLoss, takeProfit, "TrendRiskEA buy");
   else
      placed = trade.Sell(volume, _Symbol, bid, stopLoss, takeProfit, "TrendRiskEA sell");

   if(!placed)
      Print("Trade placement failed. Retcode: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
}

double CurrentAtr()
{
   double atr[2];
   ArraySetAsSeries(atr, true);

   if(CopyBuffer(atrHandle, 0, 0, 2, atr) != 2)
      return 0.0;

   return atr[1];
}

double MinimumStopDistance(const double requestedDistance)
{
   double stopLevel = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double freezeLevel = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * _Point;
   double brokerMinimum = MathMax(stopLevel, freezeLevel) + _Point;

   return MathMax(requestedDistance, brokerMinimum);
}

double CalculatePositionSize(const int signal, const double entry, const double stopLoss)
{
   if(InpFixedLots > 0.0)
      return NormalizeVolume(InpFixedLots);

   if(InpRiskPercent <= 0.0)
      return 0.0;

   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskAmount = balance * (InpRiskPercent / 100.0);

   ENUM_ORDER_TYPE orderType = signal > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double profitAtStop = 0.0;
   if(!OrderCalcProfit(orderType, _Symbol, 1.0, entry, stopLoss, profitAtStop))
   {
      Print("OrderCalcProfit failed. Error: ", GetLastError());
      return 0.0;
   }

   double lossPerLot = MathAbs(profitAtStop);
   if(lossPerLot <= 0.0)
      return 0.0;

   return NormalizeVolume(riskAmount / lossPerLot);
}

double NormalizeVolume(const double requestedVolume)
{
   double minVolume = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxVolume = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   if(step <= 0.0 || requestedVolume < minVolume)
      return 0.0;

   double adjusted = MathFloor(requestedVolume / step) * step;
   adjusted = MathMin(adjusted, maxVolume);

   if(adjusted < minVolume)
      return 0.0;

   return NormalizeDouble(adjusted, VolumeDigits(step));
}

int VolumeDigits(const double step)
{
   for(int digits = 0; digits <= 8; digits++)
   {
      if(MathAbs(step - NormalizeDouble(step, digits)) < 0.00000001)
         return digits;
   }

   return 8;
}

double NormalizePrice(const double price)
{
   return NormalizeDouble(price, (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS));
}

void ManageTrailingStop()
{
   if(!InpUseTrailingStop)
      return;

   double atr = CurrentAtr();
   if(atr <= 0.0)
      return;

   double trailDistance = MinimumStopDistance(atr * InpTrailAtrMultiple);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !PositionSelectByTicket(ticket))
         continue;

      if(PositionGetString(POSITION_SYMBOL) != _Symbol ||
         (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber)
      {
         continue;
      }

      long positionType = PositionGetInteger(POSITION_TYPE);
      double currentStop = PositionGetDouble(POSITION_SL);
      double takeProfit = PositionGetDouble(POSITION_TP);
      double newStop = currentStop;

      if(positionType == POSITION_TYPE_BUY && bid > 0.0)
      {
         newStop = NormalizePrice(bid - trailDistance);
         if(currentStop > 0.0 && newStop <= currentStop)
            continue;
      }
      else if(positionType == POSITION_TYPE_SELL && ask > 0.0)
      {
         newStop = NormalizePrice(ask + trailDistance);
         if(currentStop > 0.0 && newStop >= currentStop)
            continue;
      }
      else
      {
         continue;
      }

      if(!trade.PositionModify(ticket, newStop, takeProfit))
         Print("Trailing stop update failed. Ticket: ", ticket, " Retcode: ", trade.ResultRetcode());
   }
}
