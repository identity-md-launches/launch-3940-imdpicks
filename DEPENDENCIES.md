# Vendored dependencies

All dependencies are ordinary source files under `lib/`. No symlinks,
submodules, package-manager installations, or network access are required to
build or test. Only the production ERC-20 dependency closure is included from
OpenZeppelin; forge-std is test support and is not part of the token bytecode.

| Dependency | Release | Immutable upstream revision | Files included | License |
| --- | --- | --- | --- | --- |
| OpenZeppelin Contracts | v5.0.2 | `dbb6104ce834628e473d2173bbc9d47f81a9eec3` | ERC20, IERC20, IERC20Metadata, Context, IERC6093 errors | MIT |
| forge-std | v1.9.7 | `77041d2ce690e692d6e03cc812b57d1ddaa4d505` | Upstream `src/` | MIT OR Apache-2.0 |

Sources were fetched from the official upstream archives at these revisions:

- [OpenZeppelin Contracts revision](https://github.com/OpenZeppelin/openzeppelin-contracts/tree/dbb6104ce834628e473d2173bbc9d47f81a9eec3)
- [forge-std revision](https://github.com/foundry-rs/forge-std/tree/77041d2ce690e692d6e03cc812b57d1ddaa4d505)

Vendored files are unmodified. Their upstream license texts are included as
`lib/openzeppelin-contracts/LICENSE`, `lib/forge-std/LICENSE-MIT`, and
`lib/forge-std/LICENSE-APACHE`. The SHA-256 inventory includes all vendored
source and license files. Check it from the repository root with:

```sh
sha256sum --check dependencies.sha256
```

The toolchain is supplied by the execution environment: Foundry and the
Solidity 0.8.26 compiler pinned in `foundry.toml`. No compiler binary is vendored.
