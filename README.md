# AI-tasks

This repository contains a starter MetaTrader 5 Expert Advisor (EA) for building
and testing a rules-based trading system.

## Expert Advisor

- `MQL5/Experts/TrendRiskEA.mq5`

`TrendRiskEA` is a configurable trend-following EA. It is intentionally written
as a clean foundation rather than a finished profitable strategy.

### Current strategy logic

The EA opens at most one position per symbol/magic number.

- **Buy setup:** fast moving average crosses above slow moving average.
- **Sell setup:** fast moving average crosses below slow moving average.
- **Optional RSI filter:** confirms momentum before entry.
- **Stops:** ATR-based stop loss.
- **Targets:** reward-to-risk multiple from the stop distance.
- **Sizing:** fixed lot size or account-balance percentage risk.
- **Controls:** max spread filter, optional trading session, optional ATR trailing stop.

## How to use

1. Open MetaTrader 5.
2. Go to `File -> Open Data Folder`.
3. Copy `MQL5/Experts/TrendRiskEA.mq5` from this repo into the terminal's
   `MQL5/Experts` folder.
4. Open MetaEditor and compile `TrendRiskEA.mq5`.
5. Backtest it in the MT5 Strategy Tester before using it on any live account.

## Suggested optimization workflow

1. Start with one market and one timeframe.
2. Backtest using real ticks where available.
3. Optimize only a small parameter set at a time:
   - fast MA period
   - slow MA period
   - ATR stop multiple
   - reward/risk ratio
   - RSI thresholds
4. Validate optimized settings on an out-of-sample date range.
5. Forward test on demo before considering live trading.

## Important risk note

This code is for engineering and research purposes only. It is not financial
advice, and it does not guarantee profitable trading results. Always test with
historical and demo data before risking capital.
