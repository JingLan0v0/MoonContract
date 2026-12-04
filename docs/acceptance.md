# Local MVP verification

On 2026-12-04, the pinned toolchain verified code commit b5d6f5fbe3af1ede45d882f02d4bdd91489ce394 in
Debug and Release. All 3 MoonBit tests passed in each mode.

All four command examples ran in each build mode. Three emitted witnesses were replayed through both contracts, and two findings checked the open-record boundary.

The local module archive contained 26 files matching the Git blobs
for this commit. A full second verification passed after clean extraction.

The repository and package are local. GitHub Actions and Mooncakes receipts
are pending first publication. Organizer review is separate from local MVP verification.
