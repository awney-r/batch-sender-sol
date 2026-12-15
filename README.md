# batch-sender-sol

Equal-amount batch disbursement for EVM chains. One payable call pays N recipients the
same wei amount and reverts unless `msg.value` equals exactly `N * amount`. The whole
contract is a single self-contained file aimed at solc 0.8.20 or newer, with no imports
and no framework dependency.

## Why it exists

Payroll runs, airdrop top-ups, and grant tranches share one shape: many addresses, one
identical amount. Sending those as N separate transfers invites partial execution and
bookkeeping drift. This contract makes the batch atomic and the total explicit.

## Behaviour

- `disperse(address[] recipients, uint256 amount)` is payable and returns the total spent.
- The value check is exact: overpayment reverts, so no dust is left behind.
- Empty batches, zero amounts, duplicate recipients, and oversized batches revert.
- Each payout is a low-level `call`; one failure reverts the entire batch.
- A reentrancy lock covers the payout loop and the owner sweep path.
- `quote()` reproduces the value check off-chain; `acceptsBatchSize()` reports the ceiling.

## Usage

```solidity
BatchSender sender = new BatchSender(200);
sender.disperse{value: 3 ether}(recipients, 1 ether);
```

Every recipient appears at most once. The duplicate scan compares pairs, so cost grows
quadratically with batch size; the ceiling defaults to 200 and the owner can retune it.

## Caveats

- A recipient whose fallback consumes more than 2300 gas makes the batch revert.
- Contract recipients with expensive receive hooks can price out valid batches.
- The duplicate scan is quadratic; see `docs/integration-notes.md` for sizing guidance.
- The owner can pause disbursement and change the ceiling, but cannot move funds that
  are already inside a settling transaction.

## Development

`./script/compile_and_abi.sh` compiles the contract and writes the ABI to `build/`.
Gas and storage measurements live in `docs/gas-and-storage.md`; the manual verification
sequence lives in `docs/deployment-checklist.md`.
