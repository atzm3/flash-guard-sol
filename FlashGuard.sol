// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title Same Block Flash Guard
/// @notice Rejects repeated guarded calls from the same account inside a block window.
/// @dev Standalone file. No imports, no constructor dependencies, solc >=0.8.20.
interface IFlashGuard {
    /// @notice Emitted when an account arms the guard.
    event GuardArmed(address indexed account, uint256 indexed blockNumber, bytes32 indexed tag);

    /// @notice Emitted when an admin clears an account marker.
    event GuardCleared(address indexed account, uint256 indexed blockNumber);

    /// @notice Emitted when the guard window changes.
    event GuardWindowUpdated(uint256 previousWindow, uint256 newWindow);

    /// @notice Emitted when pause state changes.
    event GuardPauseUpdated(bool paused);

    /// @notice Emitted when admin changes.
    event AdminChanged(address indexed previousAdmin, address indexed newAdmin);

    /// @notice The caller already armed a marker inside the active window.
    error SameBlockGuard(address account, uint256 lastBlock);

    /// @notice Guard is paused by admin.
    error GuardPaused();

    /// @notice Caller is not admin.
    error Unauthorized(address caller);

    /// @notice Address argument is zero.
    error ZeroAddress();

    /// @notice Guard window outside supported bounds.
    error InvalidWindow(uint256 window);

    /// @notice Tag argument is zero.
    error EmptyTag();

    /// @notice Account has no marker to clear.
    error NoGuard(address account);

    /// @notice Batch view input is too large.
    error BatchTooLarge(uint256 length);

    /// @notice Arm a marker for msg.sender.
    function guarded() external returns (bool);

    /// @notice Arm a marker with a caller supplied tag.
    function guardedWithTag(bytes32 tag) external returns (bool);

    /// @notice True when the account is still inside its guard window.
    function isGuarded(address account) external view returns (bool);

    /// @notice Block number of the account's last armed marker.
    function lastGuardedBlock(address account) external view returns (uint256);
}

/// @title Guard Window Math
/// @notice Small helpers for block window checks.
library GuardWindow {
    /// @notice Returns true when lastBlock is non-zero and inside window.
    function contains(uint256 lastBlock, uint256 currentBlock, uint256 window) internal pure returns (bool) {
        if (lastBlock == 0) {
            return false;
        }
        return currentBlock - lastBlock < window;
    }

    /// @notice Returns blocks remaining before another guarded call is accepted.
    function remaining(uint256 lastBlock, uint256 currentBlock, uint256 window) internal pure returns (uint256) {
        if (lastBlock == 0) {
            return 0;
        }
        uint256 elapsed = currentBlock - lastBlock;
        if (elapsed >= window) {
            return 0;
        }
        return window - elapsed;
    }
}

/// @title FlashGuard
/// @notice Per-account same-block marker with custom errors and admin controls.
/// @dev The marker is not cleared after a call. A later block outside the window overwrites it.
contract FlashGuard is IFlashGuard {
    /// @notice Admin allowed to tune the window, pause the guard, and clear markers.
    address public admin;

    /// @notice Number of blocks that must pass before the same account can arm again.
    uint256 public guardWindow;

    /// @notice When true, all new guarded calls revert.
    bool public paused;

    mapping(address => uint256) private _lastBlock;
    mapping(address => bytes32) private _lastTag;
    mapping(address => uint256) private _armCount;

    modifier onlyAdmin() {
        if (msg.sender != admin) {
            revert Unauthorized(msg.sender);
        }
        _;
    }

    /// @notice Deploy with an initial admin.
    /// @param initialAdmin Address allowed to administer the guard.
    constructor(address initialAdmin) {
        if (initialAdmin == address(0)) {
            revert ZeroAddress();
        }
        admin = initialAdmin;
        guardWindow = 1;
        emit AdminChanged(address(0), initialAdmin);
        emit GuardWindowUpdated(0, 1);
    }

    /// @notice Arm a marker for msg.sender.
    /// @return armed Always true on success.
    function guarded() external returns (bool) {
        return _arm(msg.sender, bytes32(0));
    }

    /// @notice Arm a marker with a tag for msg.sender.
    /// @param tag Non-zero tag stored with the marker.
    /// @return armed Always true on success.
    function guardedWithTag(bytes32 tag) external returns (bool) {
        if (tag == bytes32(0)) {
            revert EmptyTag();
        }
        return _arm(msg.sender, tag);
    }

    /// @notice Internal marker writer shared by guarded entry points.
    /// @param account Account that owns the marker.
    /// @param tag Tag stored with the marker.
    /// @return armed Always true on success.
    function _arm(address account, bytes32 tag) private returns (bool) {
        if (paused) {
            revert GuardPaused();
        }
        uint256 currentBlock = block.number;
        uint256 lastBlock = _lastBlock[account];
        if (GuardWindow.contains(lastBlock, currentBlock, guardWindow)) {
            revert SameBlockGuard(account, lastBlock);
        }
        _lastBlock[account] = currentBlock;
        _lastTag[account] = tag;
        _armCount[account] += 1;
        emit GuardArmed(account, currentBlock, tag);
        return true;
    }

    /// @notice True when account is still inside its guard window.
    /// @param account Account to inspect.
    /// @return armed Guard state for account.
    function isGuarded(address account) public view returns (bool) {
        return GuardWindow.contains(_lastBlock[account], block.number, guardWindow);
    }

    /// @notice Block number of the last marker for account.
    /// @param account Account to inspect.
    /// @return blockNumber Last armed block, zero when never armed.
    function lastGuardedBlock(address account) external view returns (uint256) {
        return _lastBlock[account];
    }

    /// @notice Last tag stored for account.
    /// @param account Account to inspect.
    /// @return tag Last tag, zero when never armed.
    function lastTag(address account) external view returns (bytes32) {
        return _lastTag[account];
    }

    /// @notice Number of successful arms for account.
    /// @param account Account to inspect.
    /// @return count Successful arm count.
    function armCount(address account) external view returns (uint256) {
        return _armCount[account];
    }

    /// @notice Blocks remaining before account can arm again.
    /// @param account Account to inspect.
    /// @return blocks Remaining blocks, zero when available.
    function remainingBlocks(address account) external view returns (uint256) {
        return GuardWindow.remaining(_lastBlock[account], block.number, guardWindow);
    }

    /// @notice Packed status view for one account.
    /// @param account Account to inspect.
    /// @return armed Guard state.
    /// @return lastBlock Last armed block.
    /// @return remaining Remaining blocks.
    /// @return tag Last tag.
    function guardStatus(address account)
        external
        view
        returns (bool armed, uint256 lastBlock, uint256 remaining, bytes32 tag)
    {
        lastBlock = _lastBlock[account];
        armed = GuardWindow.contains(lastBlock, block.number, guardWindow);
        remaining = GuardWindow.remaining(lastBlock, block.number, guardWindow);
        tag = _lastTag[account];
    }

    /// @notice Batch status view for many accounts.
    /// @param accounts Accounts to inspect.
    /// @return armed Guard states.
    /// @return blocks Last armed blocks.
    /// @return tags Last tags.
    function guardStatusBatch(address[] calldata accounts)
        external
        view
        returns (bool[] memory armed, uint256[] memory blocks, bytes32[] memory tags)
    {
        uint256 length = accounts.length;
        if (length > 128) {
            revert BatchTooLarge(length);
        }
        armed = new bool[](length);
        blocks = new uint256[](length);
        tags = new bytes32[](length);
        for (uint256 i = 0; i < length; i++) {
            address account = accounts[i];
            uint256 lastBlock = _lastBlock[account];
            blocks[i] = lastBlock;
            armed[i] = GuardWindow.contains(lastBlock, block.number, guardWindow);
            tags[i] = _lastTag[account];
        }
    }

    /// @notice Update the guard window.
    /// @param newWindow New window in blocks, between 1 and 256.
    function setGuardWindow(uint256 newWindow) external onlyAdmin {
        if (newWindow == 0 || newWindow > 256) {
            revert InvalidWindow(newWindow);
        }
        uint256 previous = guardWindow;
        guardWindow = newWindow;
        emit GuardWindowUpdated(previous, newWindow);
    }

    /// @notice Pause or resume guarded calls.
    /// @param newPaused New pause state.
    function setPaused(bool newPaused) external onlyAdmin {
        paused = newPaused;
        emit GuardPauseUpdated(newPaused);
    }

    /// @notice Transfer admin rights.
    /// @param newAdmin New admin address.
    function transferAdmin(address newAdmin) external onlyAdmin {
        if (newAdmin == address(0)) {
            revert ZeroAddress();
        }
        address previous = admin;
        admin = newAdmin;
        emit AdminChanged(previous, newAdmin);
    }

    /// @notice Clear an account marker in an emergency.
    /// @param account Account whose marker is cleared.
    function clearGuard(address account) external onlyAdmin {
        uint256 lastBlock = _lastBlock[account];
        if (lastBlock == 0) {
            revert NoGuard(account);
        }
        delete _lastBlock[account];
        delete _lastTag[account];
        emit GuardCleared(account, lastBlock);
    }
}
