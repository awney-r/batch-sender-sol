# Deployment checklist

A short manual sequence for shipping the contract. There is no deployment framework in
the tree, so every step is explicit.

## Before deploying

1. Run `./script/compile_and_abi.sh` and confirm solc reports no warnings other than
   the expected optimizer notice.
2. Decide the initial batch ceiling. 200 is the measured default; lower it if the
   recipients are contracts with heavy receive hooks.
3. Confirm the owner address is a multisig or a timelocked controller. The owner can
   pause disbursement, retune the ceiling, and sweep a stray balance, so it should not
   be a single hot key on a laptop.

## Deploy

1. Deploy `BatchSender` with the chosen ceiling as the constructor argument.
2. Read back `owner()` and `maxBatchSize()` and compare them with the intended values.
3. Run a one-recipient batch with a small amount, then verify the `BatchSent` event
   fields: sender, recipient count, amount each, and total.

## After deploying

1. Publish the ABI from `build/` to whoever integrates the contract.
2. Announce the ceiling and the pause policy, since both change how callers size
   batches.
3. Keep the source hash of the compiled file next to the deployment record so the
   bytecode can be reproduced later.

## Failure drills

- Send a batch with an off-by-one value and confirm the revert reason is
  `ValueMismatch`.
- Send a batch containing a duplicate address and confirm `DuplicateRecipient`.
- Pause, attempt a batch, and confirm `IsPaused`.
