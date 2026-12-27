# IMDPicks tests

The tests deploy the actual `src/IMDPicks.sol`, using the dependencies already
vendored in `lib/`. They require no RPC, network, environment-provided addresses,
or files from `.imd/reads/` or `test/scratch/`.

- `IMDPicks.t.sol` retains the original metadata, constructor mint, event,
  ERC-20, launch-transfer, and unavailable-admin-entrypoint tests.
- `IMDPicks.edges.t.sol` adds allowance lifecycle tests, aliased owner/spender/
  recipient cases, exact failure errors, rollback, maximum-value arithmetic,
  and six fuzz properties with 1,024 runs each.
- `IMDPicks.invariant.t.sol` extends the original four-actor handler. Eight
  actions exercise successful and rejected transfers, ordinary and boundary
  approvals, full-balance spending, zero-address rejection, and round trips.
  The campaign runs 256 sequences of depth 64. A deterministic sequence also
  exercises nonzero delegated spending, both finite and infinite approvals,
  revocation, and rollback.

The invariant properties cover the five supplied discovery perspectives:

| Perspective | Checks |
| --- | --- |
| Conservation | The supply remains exactly `1_000_000_000 * 10**18`; the four actors hold all tokens. Each balance equals its cumulative credited amount minus its cumulative debited amount. |
| State transitions | All 16 actor-to-actor allowances match approvals and successful spending. Failed calls leave the independent ledger unchanged, so the next invariant check verifies rollback for all actors. |
| Round trips | Sending an amount to another actor and back restores both balances. Splitting a delegated transfer has the same balances and remaining allowance as one combined transfer. No rounding tolerance is needed for integer token units. |
| Unauthorized value movement | Overspending balances or allowances reverts with the expected error. Revoked permissions cannot be spent, including permissions previously set to the infinite sentinel. Multiple spenders cannot collectively drain more than the holder owns. |
| ERC-20 behavior | Self-transfers, zero amounts, full balances, one-unit amounts, `uint256.max - 1`, and `uint256.max` are exercised. Approval replacement, immutable metadata, and zero-address restrictions are checked. |

The ghost ledger records requested amounts only after successful calls; it does
not copy observed token balances or allowances into its expected state. Invariant
targets are explicitly restricted to the handler actions. Test accounts receive
tokens by real transfers, without overriding token storage.

`IMDPicks` and its inherited ERC-20 implementation contain no `gasleft()` checks,
fixed-gas forwarding, external calls, or caught external failures. The supplied
wallet-gas helper therefore has no applicable production entrypoint. The local
launch tests cover token movements; the supplied protected suite separately owns
the actual factory/Uniswap integration checks.

Run from the repository root:

```sh
forge build --offline --out test/scratch/out --cache-path test/scratch/cache
FOUNDRY_FUZZ_SEED=0x6b0ceec0995e7593fea4913533116a259a92bd3d9e06ae9528881ad895765fbf forge test --offline --out test/scratch/out --cache-path test/scratch/cache
```

The output/cache flags keep generated artifacts inside the disposable scratch
directory. The tests also run with ordinary `forge build` and `forge test`.
