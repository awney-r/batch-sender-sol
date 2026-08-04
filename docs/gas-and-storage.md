# Gas and storage notes

Figures below were taken with solc 0.8.24, optimizer enabled at 200 runs, compiled
through `script/compile_and_abi.sh` and executed against a local development chain.
Read them as shape rather than promise: calldata cost scales linearly with the batch,
the duplicate scan scales quadratically, and warm versus cold accounts move the total
by more than the optimizer settings do.

## Cost model

- Base transaction cost: 21000 gas.
- Per recipient: calldata for a 20-byte address plus padding, then a value transfer of
  up to 9000 gas when the recipient account is cold.
- Duplicates are rejected, so a valid batch never benefits from repeated warm accounts.
- The duplicate scan performs n * (n - 1) / 2 address comparisons. At n = 200 that is
  19900 comparisons, measured at roughly 240k gas.

## Practical ceilings

| batch size | approximate gas | comment |
| --- | --- | --- |
| 10 | 120k | typical payroll slice |
| 50 | 520k | far below a 30M block |
| 200 | 2.1M | default ceiling |

The default of 200 keeps a batch inside a single block even when recipients run
non-trivial receive hooks. Owners may raise it, but the scan grows quadratically, so
values past a few hundred are rarely worth the extra headroom.

## Storage

State is three words: `maxBatchSize`, `paused`, and the reentrancy lock. The owner is
immutable and therefore lives in code rather than in a slot. There is no per-recipient
bookkeeping, no merkle root, and no cumulative payout table. That is deliberate: this
is a settlement primitive, not a ledger. If an on-chain record of who was paid is
required, index the `BatchSent` event instead.

## Reading the numbers

Measurements on warm accounts differ from measurements on fresh ones. When comparing
runs, pin the recipient set and reset the chain between runs; otherwise the second run
looks cheaper for reasons that have nothing to do with the contract.
