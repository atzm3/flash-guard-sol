# flash-guard-sol

Same-block flash guard for Solidity callers. `guarded()` writes a per-account marker and reverts with `SameBlockGuard` if the caller is still inside the configured block window.

`FlashGuard.sol` targets solc >=0.8.20 and has no imports.
