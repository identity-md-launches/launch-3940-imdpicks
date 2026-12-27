# IMDPicks (PICKS)

Fixed-supply ERC-20 for [imdpicks.com](https://imdpicks.com), implemented in
[`src/IMDPicks.sol`](src/IMDPicks.sol).

| Property | Value |
| --- | --- |
| Solidity contract | `IMDPicks` |
| Name / symbol | `IMDPicks` / `PICKS` |
| Decimals | `18` |
| Supply in whole tokens | `1,000,000,000` |
| Supply in base units | `1000000000000000000000000000` (`10^27`) |
| Initial recipient | Immediate constructor caller (`msg.sender`) |
| Constructor arguments | None |
| Website getter | `website()` returns `https://imdpicks.com` |
| Supply constant getter | `INITIAL_SUPPLY()` returns `10^27` |
| Administrative roles | None |

## Behavior and assumptions

The constructor mints the entire supply once and emits the standard
`Transfer(address(0), deployer, supply)` event. When the launch factory creates
the token, the factory receives all tokens; the transaction origin receives
none automatically. A direct wallet deployment instead credits that wallet.
There are no constructor calls to other contracts or subsequent initialization
requirements.

Transfers and approved `transferFrom` calls deliver exactly the amount requested.
There are no transfer fees, taxes, rebases, minting entrypoints, burning
entrypoints, pause controls, blocklists, seizure powers, owner, proxy, or upgrade
mechanism. The inherited internal mint/burn helpers are not callable through
the deployed contract's ABI. The supply stays fixed for the life of the token.

The ERC-20 operations are OpenZeppelin Contracts v5.0.2, without modifications:

- Successful `transfer`, `approve`, and `transferFrom` return `true`; invalid
  operations revert with ERC-6093 custom errors.
- Zero-value transfers and self-transfers are supported. Transfers to the zero
  address and approvals to the zero spender revert.
- `transferFrom` needs sufficient allowance and balance. Finite allowances
  decrease; `type(uint256).max` represents an unlimited allowance and stays
  unchanged. Any failed transfer rolls back both balances and allowance.
- Each transfer emits `Transfer`; explicit approvals emit `Approval`.
  OpenZeppelin v5.0.2 does not emit `Approval` when `transferFrom` spends an
  allowance, so indexers must query `allowance()` rather than infer it solely
  from approval logs.

“Include web: imdpicks.com” is interpreted as permanent informational website
metadata, exposed on chain and linked here. The token never contacts the site
and its operation does not depend on it. This assignment does not specify a
website application, lottery, wagering system, staking system, or other
application contract.

## Build and test

Run from the repository root with Foundry and Solidity **0.8.26** installed:

```sh
forge build
FOUNDRY_FUZZ_SEED=0x6b0ceec0995e7593fea4913533116a259a92bd3d9e06ae9528881ad895765fbf forge test
forge fmt --check
```

`foundry.toml` pins Solidity 0.8.26, the Cancun EVM target, optimization at 200
runs, and `bytecode_hash = "none"`. All required Solidity libraries and licenses
are ordinary files under `lib/`; no install step, submodule, RPC, credentials,
FFI, or filesystem permission is needed. An offline verifier needs only its
existing Foundry and pinned compiler. No test reads or writes environment
variables; the seed above configures Foundry itself.

The test suite includes 29 deterministic cases, five fuzz properties at 1,024
cases each, and a stateful invariant at 256 sequences of 64 calls. It covers
metadata, mint events, wallet and factory deployment, transfers, approvals,
allowance replacement/revocation, unlimited approvals, revert atomicity,
zero/maximum values, missing administrative entrypoints, full launch-style
distributions, and supply conservation. The invariant handler mixes valid and
invalid transfers with approval changes and delegated spending. Expected token
reverts are checked within the handler; unexpected handler reverts fail the
invariant.

The distribution test checks token accounting for factory, distributor, pool,
and trader roles. It does not deploy Uniswap or simulate its price/liquidity
math. The supplied protected tests perform the actual PoolManager integration
in the independent launch harness, which is not included in this project.

## Deployment handoff

The launch service deploys the creation bytecode for
`src/IMDPicks.sol:IMDPicks`, with **no constructor arguments, no ETH value, no
linked libraries, and no post-deployment initialization**. Only this contract
belongs in the launch; all contracts under `test/` are test fixtures.

The intended chain is Ethereum, chain ID `1`. The token itself does not embed a
chain restriction, factory address, pair token, distributor, or recipient.
There is no missing owner or service address to configure.

The supplied launch policy is external to the token:

| Parameter supplied by the assignment | Value |
| --- | --- |
| Paired currency (IMD, 18 decimals) | `0xd34a99bc0f67ae1bbd63c660e6d0b0dd03e263b7` |
| Pool fee | `12500` (1.25%, a pool fee, not a token transfer tax) |
| Tick spacing | `60` |
| Manifest initial-price field | `79228162514264337593543950336` |
| Pool allocation | `poolBps = 8000` (80% of total supply) |
| Opening market cap in IMD base units | `10957000000000000000000` |
| Remainder recipient | `0xb978a2ebea607db5544e7243d629eabc08a860e2` |

The factory distributes 10% to the launch's MerkleDistributor, allocates 80%
for pool seeding, and forwards the remaining 10% to the supplied recipient.
The factory/deployer computes the actual opening pool price from the supplied
market cap, supply, and currency ordering. These are launch-service parameters,
not token constructor arguments or token-side distribution logic. The token
does not allocate tokens to any other contract during construction.

The manifest is produced by the subsequent launch step; this repository does
not contain `launch.json`. Building and testing here do not deploy, broadcast,
or verify anything on a live chain.

## After launch

No setters, owners, operators, oracle subscriptions, keepers, or other token
configuration are required. The launch service is responsible for deployment,
the supply distribution, pool setup, and explorer source verification using the
pinned build settings. It should verify the metadata, constructor mint event,
and total supply against the values above.

The requester maintains the domain and website separately; the URL cannot be
changed on chain. Token holders control their balances and approvals. A holder
should grant only the spending allowance needed; an unlimited allowance permits
that spender to move all the holder's current and future token balance. When
changing a live allowance, revoking it to zero and waiting for confirmation
before granting another amount mitigates the standard ERC-20 allowance-change
race.

There is no recovery function. Sending PICKS to the token contract or to a
contract without a way to return them can permanently lock them. Normal ETH
transfers revert; any forcibly credited ETH or accidentally sent third-party
tokens cannot be rescued. The immutable token cannot undo transfers or patch
logic after deployment.

## Review and dependencies

Dependency revisions, licenses, and integrity hashes are recorded in
[`DEPENDENCIES.md`](DEPENDENCIES.md). The implementation review and verification
scope are recorded in [`SECURITY.md`](SECURITY.md). Tests and this local source
review are not an independent security audit; the launch's independent review
and production verification remain the launch service's responsibility.
