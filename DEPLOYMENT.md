# Deployment checklist

1. Compile with solc >=0.8.20: `./scripts/compile.sh`.
2. Deploy `FlashGuard` with an admin address that is not a burn address.
3. Confirm `guardWindow()` returns 1.
4. Arm once from a test account and confirm `isGuarded()` returns true.
5. Advance one block and confirm `guarded()` succeeds again.
6. Pause, confirm `guarded()` reverts with `GuardPaused`.
7. Unpause and transfer admin to the final owner.
8. Keep `docs/gas-notes.md` with the deployment record.
