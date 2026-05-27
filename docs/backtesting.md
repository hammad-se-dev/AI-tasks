# Backtesting and Optimization Guide

Use this checklist to improve the EA without accidentally optimizing for noise.

## 1. Establish a baseline

Pick one symbol and timeframe first. Run the Strategy Tester with the default
inputs and record:

- net profit
- maximum drawdown
- profit factor
- total trades
- average win/loss
- largest losing streak

Do not optimize multiple symbols and timeframes at the same time until the
baseline behavior is understood.

## 2. Optimize a small parameter set

Start with the parameters most directly tied to the strategy:

- `InpFastMAPeriod`
- `InpSlowMAPeriod`
- `InpAtrPeriod`
- `InpAtrStopMultiple`
- `InpRewardRiskRatio`
- `InpRsiBuyMin`
- `InpRsiSellMax`

Keep the ranges realistic. Very wide ranges can produce attractive but fragile
results that fail on fresh data.

## 3. Use out-of-sample validation

Split testing into two windows:

- **Optimization window:** used to search parameters.
- **Validation window:** used only once to check whether the selected settings
  still behave reasonably.

If the EA only works on the optimization window, the settings are probably
overfit.

## 4. Watch execution assumptions

Backtests can look better than live trading when they ignore:

- high spreads
- slippage
- commission
- low-liquidity hours
- broker stop-level limits
- news events

The EA includes spread and session filters so those assumptions can be tested.

## 5. Forward test before live trading

Run the EA on a demo account after backtesting. Compare demo behavior against
the backtest for the same market conditions before considering any live account.
