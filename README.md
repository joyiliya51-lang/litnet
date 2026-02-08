LitNet is a simple Clarity smart contract that lets authors publish literary works as non‑fungible tokens (NFTs). Each work is assigned a unique immutable ID, on‑chain metadata (title, genre, content hash), and an author principal. Authors can mint works, transfer ownership, and optionally receive on‑chain royalty payments from buyers via STX transfers initiated by buyers.

Key properties
- One contract, no cross‑contract calls or traits
- Immutable authorship: authorship principal is recorded at mint time and never changes
- On‑chain metadata: title, genre, content hash (hash of off‑chain content)
- Simple NFTs: non‑fungible token per work ID
- Optional royalty logic: buyers can pay an author-defined royalty in a single function call

Core features
- Register author profile (name, bio)
- Publish a work (mints an NFT to the author; records metadata and royalty bps)
- Transfer a work NFT between principals
- Record a sale with STX payment split: author royalty and small platform fee
- Read‑only queries: ownership, work metadata, author profiles, counts

Data model
- work-nft: non‑fungible token using uint IDs
- authors: principal -> { name, bio, verified }
- works: uint -> { author, title, genre, content-hash, created-at, royalty-bps }
- next-id: incremental uint for new works
- platform: contract owner and platform fee in basis points (bps)

Development
- Contract file: `contracts/litnet.clar`
- Project tooling: Clarinet

Common commands
- Create contract scaffold: `clarinet contract new litnet`
- Type check: `clarinet check`
- Console REPL: `clarinet console`
- Test runner (JS/Vitest harness is scaffolded): `npm test`

Security/assumptions
- No traits, no external contract calls
- Royalties rely on the buyer calling `record-sale` which transfers STX from the buyer to recipients using `stx-transfer?`
- Metadata such as `content-hash` should be a cryptographic digest of the off‑chain artifact (e.g., SHA‑256) so integrity can be verified

License
- MIT (example). Update as appropriate for your project.
