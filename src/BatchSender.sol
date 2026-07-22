// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title DisperseMath
/// @notice Arithmetic helpers shared by the batch sender.
/// @dev Kept separate so the total-value formula has a single definition.
library DisperseMath {
    /// @notice Returns count * amount.
    /// @dev Checked arithmetic from solc 0.8 reverts on overflow.
    function totalFor(uint256 count, uint256 amount) internal pure returns (uint256) {
        return count * amount;
    }
}

/// @title BatchSender
/// @notice Pays an equal amount of wei to every address in one atomic call.
/// @dev Self-contained file: no imports, no framework base contracts, solc >=0.8.20.
contract BatchSender {
    /* ------------------------------- errors ------------------------------- */

    /// @notice Thrown when the recipient array is empty.
    error EmptyBatch();

    /// @notice Thrown when the per-recipient amount is zero.
    error ZeroAmount();

    /// @notice Thrown when msg.value differs from the quoted total.
    error ValueMismatch(uint256 expected, uint256 received);

    /// @notice Thrown when one address appears more than once in a batch.
    error DuplicateRecipient(address recipient);

    /// @notice Thrown when a batch is larger than the configured ceiling.
    error BatchTooLarge(uint256 count, uint256 maximum);

    /// @notice Thrown when a payout call fails.
    error TransferFailed(address recipient, uint256 amount);

    /// @notice Thrown when the zero address is supplied.
    error ZeroAddress();

    /// @notice Thrown when a caller other than the owner invokes an admin path.
    error NotOwner(address caller);

    /// @notice Thrown when the batch ceiling is set to zero.
    error InvalidMaxBatchSize(uint256 value);

    /// @notice Thrown when the pause flag blocks disbursement.
    error IsPaused();

    /// @notice Thrown when the reentrancy lock is already held.
    error Reentrancy();

    /// @notice Thrown when a sweep is attempted with an empty balance.
    error NothingToSweep();

    /* ------------------------------- events ------------------------------- */

    /// @notice Emitted once per settled batch.
    event BatchSent(
        address indexed sender,
        uint256 indexed recipientCount,
        uint256 amountEach,
        uint256 total
    );

    /// @notice Emitted when the owner retunes the batch ceiling.
    event MaxBatchSizeUpdated(uint256 previous, uint256 current);

    /// @notice Emitted when the pause flag flips.
    event PausedSet(bool paused);

    /// @notice Emitted when the owner sweeps a stray balance.
    event Swept(address indexed to, uint256 amount);

    /* ------------------------------- storage ------------------------------ */

    /// @notice Owner allowed to pause, retune the ceiling, and sweep strays.
    address public immutable owner;

    /// @notice Largest accepted batch, counted in recipients.
    uint256 public maxBatchSize;

    /// @notice When true, disperse reverts.
    bool public paused;

    /// @dev 1 means unlocked, 2 means the payout loop is running.
    uint256 private _lock = 1;

    /* ------------------------------ modifiers ----------------------------- */

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner(msg.sender);
        _;
    }

    modifier whenNotPaused() {
        if (paused) revert IsPaused();
        _;
    }

    modifier nonReentrant() {
        if (_lock != 1) revert Reentrancy();
        _lock = 2;
        _;
        _lock = 1;
    }

    /// @param initialMaxBatchSize Recipient ceiling for the first batch.
    constructor(uint256 initialMaxBatchSize) {
        if (initialMaxBatchSize == 0) revert InvalidMaxBatchSize(initialMaxBatchSize);
        owner = msg.sender;
        maxBatchSize = initialMaxBatchSize;
        emit MaxBatchSizeUpdated(0, initialMaxBatchSize);
    }

    /* ------------------------------- payout ------------------------------- */

    /// @notice Sends amount wei to each recipient, requiring an exact msg.value.
    /// @param recipients Addresses to pay; each may appear at most once.
    /// @param amount Wei paid to every recipient.
    /// @return total Wei spent, equal to recipients.length * amount.
    function disperse(address[] calldata recipients, uint256 amount)
        external
        payable
        whenNotPaused
        nonReentrant
        returns (uint256 total)
    {
        uint256 count = recipients.length;
        if (count == 0) revert EmptyBatch();
        if (amount == 0) revert ZeroAmount();
        if (count > maxBatchSize) revert BatchTooLarge(count, maxBatchSize);

        total = DisperseMath.totalFor(count, amount);
        if (msg.value != total) revert ValueMismatch(total, msg.value);

        _rejectDuplicates(recipients);

        for (uint256 i = 0; i < count; ++i) {
            _send(recipients[i], amount);
        }

        emit BatchSent(msg.sender, count, amount, total);
    }

    /* -------------------------------- views ------------------------------- */

    /// @notice Mirrors the value check inside disperse without touching state.
    /// @param recipients Addresses that would be paid.
    /// @param amount Wei that would be paid to each.
    /// @return Wei the caller would have to attach.
    function quote(address[] calldata recipients, uint256 amount) external pure returns (uint256) {
        return DisperseMath.totalFor(recipients.length, amount);
    }

    /// @notice Reports whether count fits the current ceiling.
    /// @param count Proposed number of recipients.
    /// @return True when the batch would pass the size check.
    function acceptsBatchSize(uint256 count) external view returns (bool) {
        return count > 0 && count <= maxBatchSize;
    }

    /* -------------------------------- admin ------------------------------- */

    /// @notice Retunes the batch ceiling.
    /// @param newMaxBatchSize Replacement ceiling in recipients.
    function setMaxBatchSize(uint256 newMaxBatchSize) external onlyOwner {
        if (newMaxBatchSize == 0) revert InvalidMaxBatchSize(newMaxBatchSize);
        emit MaxBatchSizeUpdated(maxBatchSize, newMaxBatchSize);
        maxBatchSize = newMaxBatchSize;
    }

    /// @notice Flips the pause flag that guards disperse.
    /// @param shouldPause New value of the flag.
    function setPaused(bool shouldPause) external onlyOwner {
        paused = shouldPause;
        emit PausedSet(shouldPause);
    }

    /// @notice Sends any balance held by the contract to a chosen address.
    /// @param to Recipient of the stray balance.
    function sweep(address payable to) external onlyOwner nonReentrant {
        if (to == address(0)) revert ZeroAddress();
        uint256 balance = address(this).balance;
        if (balance == 0) revert NothingToSweep();
        (bool ok, ) = to.call{value: balance}("");
        if (!ok) revert TransferFailed(to, balance);
        emit Swept(to, balance);
    }

    /* ------------------------------ internals ----------------------------- */

    /// @dev Rejects zero addresses and any repeated recipient.
    function _rejectDuplicates(address[] calldata recipients) private pure {
        uint256 count = recipients.length;
        for (uint256 i = 0; i < count; ++i) {
            address current = recipients[i];
            if (current == address(0)) revert ZeroAddress();
            for (uint256 j = i + 1; j < count; ++j) {
                if (recipients[j] == current) revert DuplicateRecipient(current);
            }
        }
    }

    /// @dev Forwards wei with a bare call and reverts on failure.
    function _send(address recipient, uint256 amount) private {
        (bool ok, ) = payable(recipient).call{value: amount}("");
        if (!ok) revert TransferFailed(recipient, amount);
    }
}
