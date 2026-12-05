# Verification evidence

## Mooncakes 0.1.0 publication on 2026-12-05

The release source was `16e2434b6637fc4f35adedc19aa19be3163782b6`. Its [GitHub Actions run](https://github.com/JingLan0v0/MoonContract/actions/runs/47473270809)
passed on Windows and Ubuntu. All 28 files of the local module
archive matched the tracked files in the source commit, and the full Debug
and Release verification passed after clean extraction.

The [public Mooncakes version](https://mooncakes.io/docs/JingLan0v0/contract@0.1.0) and [download](https://download.mooncakes.io/user/JingLan0v0/contract/0.1.0.zip)
were verified after publication. The public ZIP matched the publisher archive
and registry SHA-256 `06c61ee57baafe8412bea314b5a76882594a0c9dae2fea827c2a08e9177eec74`.
Registry publication timestamp: 2026-12-05T09:47:47.855811+00:00.

Two standalone build modes passed after installing `JingLan0v0/contract@0.1.0`
in a fresh anonymous tool home. All installed files matched the public ZIP.
The consumer verified a record accepted by the original contract and rejected by the tightened contract.

## Local MVP verification on 2026-12-04

On 2026-12-04, the pinned toolchain verified code commit b5d6f5fbe3af1ede45d882f02d4bdd91489ce394 in
Debug and Release. All 3 MoonBit tests passed in each mode.

All four command examples ran in each build mode. Three emitted witnesses were replayed through both contracts, and two findings checked the open-record boundary.

The local module archive contained 26 files matching the Git blobs
for this commit. A full second verification passed after clean extraction.
