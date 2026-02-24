# GearStamp

GearStamp is a Stacks smart contract that issues NFTs as immutable certificates of authenticity for tools and equipment. Each certificate binds a physical item's provenance — serial number, manufacturer, evidence documents, and issuing authority — to a non-fungible token on the Stacks blockchain. Certificates are tamper-resistant by design: core metadata is written once at mint time and the evidence hash is never overwritten.

---

## Features

- **Permissioned issuance** — only registered, active issuers can mint certificates
- **Duplicate prevention** — each manufacturer/serial-number pair can only be certified once
- **On-chain revocation** — issuers can permanently revoke a certificate; revocation is recorded and publicly readable
- **Transfer locking** — issuers can lock a certificate to a specific owner; the contract owner can unlock in recovery scenarios
- **Evidence integrity** — a SHA-256 hash of supporting documents is stored at mint time and never altered; `verify-authenticity` lets anyone confirm a document matches
- **Updatable evidence URI** — IPFS pins and HTTPS links can be migrated without changing the integrity hash
- **Custom token URIs** — per-token metadata URIs for marketplace compatibility
- **SIP-009 compliant** — implements the standard NFT trait for wallet and marketplace interoperability
- **Open or closed issuer registration** — the contract owner can toggle permissionless issuer self-registration

---

## Contract Functions

### Read-Only

#### `get-last-token-id`
Returns the highest token ID minted so far.

| Parameter | Type | Description |
|-----------|------|-------------|
| — | — | None |

**Returns:** `(response uint uint)`

---

#### `get-token-uri`
Returns the token URI for a given token, if one has been set.

| Parameter | Type | Description |
|-----------|------|-------------|
| `token-id` | `uint` | The token ID to query |

**Returns:** `(response (optional (string-ascii 256)) uint)`

---

#### `get-owner`
Returns the current owner of a token.

| Parameter | Type | Description |
|-----------|------|-------------|
| `token-id` | `uint` | The token ID to query |

**Returns:** `(response (optional principal) uint)`

---

#### `get-certificate`
Returns the full certificate metadata for a token.

| Parameter | Type | Description |
|-----------|------|-------------|
| `token-id` | `uint` | The token ID to query |

**Returns:** `(optional { item-name, item-category, serial-number, manufacturer, manufacture-year, evidence-uri, evidence-hash, issuer, minted-at, revoked, notes })`

---

#### `get-cert-by-serial`
Looks up a token ID by manufacturer and serial number. Useful for checking whether a physical item has already been certified.

| Parameter | Type | Description |
|-----------|------|-------------|
| `manufacturer` | `(string-ascii 128)` | Manufacturer name |
| `serial-number` | `(string-ascii 64)` | Serial number on the physical item |

**Returns:** `(optional { token-id: uint })`

---

#### `get-issuer`
Returns registration details for a given issuer principal.

| Parameter | Type | Description |
|-----------|------|-------------|
| `issuer` | `principal` | The issuer principal to query |

**Returns:** `(optional { name, registered-at, active })`

---

#### `is-active-issuer`
Returns `true` if the given principal is a registered, active issuer.

| Parameter | Type | Description |
|-----------|------|-------------|
| `issuer` | `principal` | Principal to check |

**Returns:** `bool`

---

#### `is-revoked`
Returns `true` if the certificate for the given token has been revoked.

| Parameter | Type | Description |
|-----------|------|-------------|
| `token-id` | `uint` | The token ID to check |

**Returns:** `bool`

---

#### `is-transfer-locked`
Returns `true` if transfers are locked for the given token.

| Parameter | Type | Description |
|-----------|------|-------------|
| `token-id` | `uint` | The token ID to check |

**Returns:** `bool`

---

#### `verify-authenticity`
Returns `true` if the certificate exists, is not revoked, and the provided evidence hash matches the hash recorded at mint time.

| Parameter | Type | Description |
|-----------|------|-------------|
| `token-id` | `uint` | The token ID to verify |
| `evidence-hash` | `(string-ascii 64)` | SHA-256 hex hash of the evidence document |

**Returns:** `bool`

---

### Public — Issuer Management

#### `register-issuer`
Contract owner registers a new trusted issuer.

| Parameter | Type | Description |
|-----------|------|-------------|
| `issuer` | `principal` | Principal to register as an issuer |
| `name` | `(string-ascii 128)` | Display name for the issuer |

**Returns:** `(response bool uint)`
**Access:** Contract owner only

---

#### `self-register-issuer`
Allows any principal to register as an issuer when open registration is enabled.

| Parameter | Type | Description |
|-----------|------|-------------|
| `name` | `(string-ascii 128)` | Display name for the issuer |

**Returns:** `(response bool uint)`
**Access:** Any principal; requires `open-issuer-registration` to be `true`

---

#### `set-issuer-active`
Activates or deactivates an existing issuer.

| Parameter | Type | Description |
|-----------|------|-------------|
| `issuer` | `principal` | The issuer to update |
| `active` | `bool` | `true` to activate, `false` to deactivate |

**Returns:** `(response bool uint)`
**Access:** Contract owner only

---

#### `set-open-issuer-registration`
Toggles whether any principal can self-register as an issuer.

| Parameter | Type | Description |
|-----------|------|-------------|
| `open` | `bool` | `true` to allow open registration, `false` to restrict to owner |

**Returns:** `(response bool uint)`
**Access:** Contract owner only

---

### Public — Minting

#### `mint-certificate`
Mints a new GearStamp NFT certificate for a physical item. The caller must be an active issuer. The manufacturer/serial-number pair must not already be certified.

| Parameter | Type | Description |
|-----------|------|-------------|
| `recipient` | `principal` | Wallet that will receive the certificate NFT |
| `item-name` | `(string-ascii 128)` | Human-readable name of the item |
| `item-category` | `(string-ascii 64)` | Category (e.g. `power-tool`, `instrument`) |
| `serial-number` | `(string-ascii 64)` | Serial number on the physical item |
| `manufacturer` | `(string-ascii 128)` | Manufacturer name |
| `manufacture-year` | `(string-ascii 8)` | Year of manufacture or `"unknown"` |
| `evidence-uri` | `(string-ascii 256)` | IPFS CID or HTTPS URI for supporting documents |
| `evidence-hash` | `(string-ascii 64)` | SHA-256 hex hash of the evidence document |
| `notes` | `(string-ascii 256)` | Optional issuer notes |
| `lock-transfer` | `bool` | If `true`, the certificate cannot be transferred until unlocked |

**Returns:** `(response uint uint)` — the new token ID on success
**Access:** Active issuers only

---

### Public — Certificate Management

#### `revoke-certificate`
Permanently revokes a certificate. Revocation is irreversible.

| Parameter | Type | Description |
|-----------|------|-------------|
| `token-id` | `uint` | The certificate to revoke |
| `reason` | `(string-ascii 256)` | Human-readable revocation reason (stored off-chain in calldata) |

**Returns:** `(response bool uint)`
**Access:** Original issuer of the certificate only

---

#### `update-evidence-uri`
Updates the URI pointing to supporting documents. The evidence hash is not changed, preserving integrity.

| Parameter | Type | Description |
|-----------|------|-------------|
| `token-id` | `uint` | The certificate to update |
| `new-uri` | `(string-ascii 256)` | New IPFS CID or HTTPS URI |

**Returns:** `(response bool uint)`
**Access:** Original issuer of the certificate only; certificate must not be revoked

---

#### `set-transfer-lock`
Sets or clears the transfer lock on a certificate.

| Parameter | Type | Description |
|-----------|------|-------------|
| `token-id` | `uint` | The certificate to update |
| `locked` | `bool` | `true` to lock transfers, `false` to allow them |

**Returns:** `(response bool uint)`
**Access:** Original issuer of the certificate only

---

#### `set-token-uri`
Sets a custom token metadata URI for a certificate.

| Parameter | Type | Description |
|-----------|------|-------------|
| `token-id` | `uint` | The certificate to update |
| `uri` | `(string-ascii 256)` | The new token URI |

**Returns:** `(response bool uint)`
**Access:** Original issuer of the certificate only

---

### Public — Transfer (SIP-009)

#### `transfer`
Transfers a certificate NFT to a new owner. The certificate must not be revoked or transfer-locked.

| Parameter | Type | Description |
|-----------|------|-------------|
| `token-id` | `uint` | The certificate to transfer |
| `sender` | `principal` | Current owner (must equal `tx-sender`) |
| `recipient` | `principal` | New owner |

**Returns:** `(response bool uint)`
**Access:** Token owner only

---

### Public — Admin

#### `admin-unlock-transfer`
Emergency override that clears the transfer lock on a certificate. Intended for lost-key recovery scenarios.

| Parameter | Type | Description |
|-----------|------|-------------|
| `token-id` | `uint` | The certificate to unlock |

**Returns:** `(response bool uint)`
**Access:** Contract owner only

---

## Error Codes

| Constant | Code | Meaning |
|----------|------|---------|
| `ERR-NOT-OWNER` | `u100` | Caller is not the contract owner |
| `ERR-NOT-TOKEN-OWNER` | `u101` | Caller does not own the token |
| `ERR-TOKEN-NOT-FOUND` | `u102` | No certificate exists for the given token ID |
| `ERR-ALREADY-EXISTS` | `u103` | A certificate for this serial/manufacturer pair already exists |
| `ERR-UNAUTHORIZED` | `u104` | Action is not permitted under current settings |
| `ERR-INVALID-PARAM` | `u105` | A required parameter is empty or invalid |
| `ERR-CERT-REVOKED` | `u106` | The certificate has been revoked |
| `ERR-NOT-ISSUER` | `u107` | Caller is not the issuer of this certificate or not an active issuer |
| `ERR-ISSUER-EXISTS` | `u108` | The principal is already registered as an issuer |
| `ERR-ISSUER-NOT-FOUND` | `u109` | No issuer record found for the given principal |
| `ERR-TRANSFER-LOCKED` | `u110` | Transfers are locked for this certificate |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2 or later
- [Node.js](https://nodejs.org/) 18+ (optional, for test scripts)
- A [Hiro Wallet](https://wallet.hiro.so/) or compatible Stacks wallet for mainnet/testnet deployment

### Setup

```bash
# Install Clarinet (macOS/Linux via Homebrew)
brew install clarinet

# Clone the repository
git clone https://github.com/your-org/gearstamp.git
cd gearstamp

# Verify the project structure
clarinet check
```

### Running Tests

```bash
clarinet test
```

### Local REPL

```bash
clarinet console
```

Within the console you can call any public or read-only function directly:

```
>> (contract-call? .gear-stamp register-issuer tx-sender "Acme Labs")
>> (contract-call? .gear-stamp mint-certificate tx-sender "DeWalt Drill" "power-tool" "SN-00123" "DeWalt" "2023" "ipfs://Qm..." "abc123...hash" "" false)
>> (contract-call? .gear-stamp get-certificate u1)
```

---

## Deployment

### Testnet

```bash
# Deploy to Stacks testnet
clarinet deployments apply --testnet

# Or using the Stacks CLI directly
stx deploy_contract gear-stamp contracts/gear-stamp.clar \
  --testnet \
  --fee 2000 \
  --nonce <your-nonce> \
  --private-key <your-private-key>
```

### Mainnet

```bash
clarinet deployments apply --mainnet
```

After deployment, the deploying address becomes `CONTRACT-OWNER`. The owner must call `register-issuer` (or enable `set-open-issuer-registration`) before any certificates can be minted.

### Post-Deployment Checklist

1. Confirm deployment on the [Stacks Explorer](https://explorer.hiro.so/).
2. Call `register-issuer` with the first trusted issuer principal and a display name.
3. Optionally call `set-open-issuer-registration true` if permissionless registration is desired.
4. Verify the contract is SIP-009 compliant by querying `get-last-token-id` — it should return `(ok u0)`.

---

## License

MIT