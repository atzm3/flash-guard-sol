# Gas notes

- `guarded()` writes two storage slots on first arm and one slot on later arms.
- `guardedWithTag()` adds no extra slot beyond the tag write.
- `isGuarded()` is a view and costs no gas in off-chain calls.
- `guardStatusBatch()` caps input at 128 accounts to keep RPC responses bounded.
- The marker is intentionally not cleared inside `_arm`; a new block outside `guardWindow` overwrites it.
