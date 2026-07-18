# batch-sender-sol

Equal-amount batch disbursement for EVM chains: one payable call pays N recipients the
same wei amount and reverts unless `msg.value` equals `N * amount`.

## Status

Early scaffold. The contract and the compile helper land in the next commits.
