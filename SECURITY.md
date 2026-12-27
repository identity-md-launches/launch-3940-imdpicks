# Local implementation review

Scope: `src/IMDPicks.sol` and its vendored OpenZeppelin ERC-20 dependency
closure. The supplied pinned eth-security reference was used to identify
relevant failure modes. This is the implementing contributor's review, not
an independent audit.

| Concern | Design and validation |
| --- | --- |
| Supply and decimals | Literal one-billion-token supply scaled by 18 decimals. The only `_mint` call is in the constructor. Metadata, mint log, exact base-unit supply, and conservation are tested. |
| Factory compatibility | Constructor credits `msg.sender` and makes no external call. A contract-deployment test uses a different transaction origin and verifies the factory retains all tokens. |
| Unauthorized movement | Transfers use the caller's balance or an explicit holder allowance. Deployer has no special rights. Insufficient allowance, absent allowance, revocation, and mint/freeze/seize probes are tested. |
| Failure atomicity | Underfunded and invalid-recipient delegated transfers revert without consuming allowance or moving balances. Stateful tests check rollback across changing allowances and balances. |
| Arithmetic and edge cases | Solidity 0.8.26 and the unchanged OpenZeppelin implementation check spend limits before subtraction. Tests cover zero amounts, self-transfers, entire supply, maximum approvals, and excessive spends. |
| External calls and reentrancy | Production constructors, transfers, approvals, and getters make no external calls and have no recipient hooks. There is no callback path requiring a reentrancy guard. |
| Launch flows | No fees or destination restrictions beyond the zero-address guard. Local tests model distribution, claims, and pool/trader transfers and check exact receipt amounts. |
| Upgrade and administrative risk | No owner, initializer, proxy, delegatecall, pause, blacklist, or administrative recovery path. Tests probe common privileged selectors from deployer and holder. |
| Website | Immutable string metadata; never fetched or trusted by contract execution. |
| External dependencies | Five production OpenZeppelin files, pinned and vendored with licenses and integrity hashes. No deployment-time external contracts or network dependencies. |

## Local verification

- `forge build`: passes with the configured Solidity 0.8.26 compiler.
- `forge test`: 35 tests pass, including five fuzz tests (1,024 cases each)
  and one stateful invariant (256 runs, 64 calls each), using
  `0x6b0ceec0995e7593fea4913533116a259a92bd3d9e06ae9528881ad895765fbf`.
- `forge fmt --check`: formatting is checked for the delivered project.
- A forced offline rebuild and offline tests with four threads also pass;
  all 36 vendored source/license files match `dependencies.sha256`.
- Artifact inspection confirms the exact intended ABI, an argument-free
  nonpayable constructor, no library link references, compiler 0.8.26, and
  `bytecodeHash = "none"`. The runtime is 1,814 bytes (below the 24,576-byte
  deployment limit) and passes the forbidden-opcode scan from the pinned
  token checks for `DELEGATECALL`, `CALLCODE`, and `SELFDESTRUCT`.

The protected harness depends on the launch service's additional contracts,
Uniswap dependencies, and resolved launch configuration. Its pinned source was
reviewed, but it was not run locally. Local transfer-flow tests are not a claim
that the full launch or Uniswap swap integration has been executed here.
Slither, Mythril, live-chain transactions, explorer verification, and an
independent adversarial audit were not performed in this assignment.

## Operational limits

The token has the standard ERC-20 allowance replacement race and supports
unlimited approvals when a holder explicitly grants one. Users must manage
spender trust and approvals. There is no signature-based permit or meta-
transaction system. There is no administrator to reverse mistakes, rescue
assets, freeze an account, or repair a deployed instance. The launch service
owns pool initialization and distribution; those operations are not part of
this token's code. Website availability and content are the requester's
off-chain responsibility.
