;; GearStamp
;; Issues NFTs as immutable certificates of authenticity for tools and equipment.
;; Provenance staked on-chain, tamper-resistant by design.

;; ============================================================
;; TRAITS
;; ============================================================

(define-trait nft-trait
  (
    (get-last-token-id () (response uint uint))
    (get-token-uri (uint) (response (optional (string-ascii 256)) uint))
    (get-owner (uint) (response (optional principal) uint))
    (transfer (uint principal principal) (response bool uint))
  )
)

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-NOT-OWNER             (err u100))
(define-constant ERR-NOT-TOKEN-OWNER       (err u101))
(define-constant ERR-TOKEN-NOT-FOUND       (err u102))
(define-constant ERR-ALREADY-EXISTS        (err u103))
(define-constant ERR-UNAUTHORIZED          (err u104))
(define-constant ERR-INVALID-PARAM         (err u105))
(define-constant ERR-CERT-REVOKED          (err u106))
(define-constant ERR-NOT-ISSUER            (err u107))
(define-constant ERR-ISSUER-EXISTS         (err u108))
(define-constant ERR-ISSUER-NOT-FOUND      (err u109))
(define-constant ERR-TRANSFER-LOCKED       (err u110))

;; ============================================================
;; DATA VARS
;; ============================================================

;; Counter for token IDs (starts at 1)
(define-data-var last-token-id uint u0)

;; Whether new issuers can be registered permissionlessly or only by owner
(define-data-var open-issuer-registration bool false)

;; ============================================================
;; NFT DEFINITION
;; ============================================================

(define-non-fungible-token gear-stamp uint)

;; ============================================================
;; DATA MAPS
;; ============================================================

;; Core certificate metadata - stored immutably at mint time
(define-map certificates
  { token-id: uint }
  {
    ;; Human-readable name of the item
    item-name:        (string-ascii 128),
    ;; Category / type of equipment (e.g. "power-tool", "hand-tool", "instrument")
    item-category:    (string-ascii 64),
    ;; Serial number or unique identifier on the physical item
    serial-number:    (string-ascii 64),
    ;; Manufacturer name
    manufacturer:     (string-ascii 128),
    ;; Year of manufacture (stored as string to allow "unknown")
    manufacture-year: (string-ascii 8),
    ;; IPFS CID or HTTPS URI pointing to supporting documents / images
    evidence-uri:     (string-ascii 256),
    ;; SHA-256 hash (hex string) of the evidence document for integrity verification
    evidence-hash:    (string-ascii 64),
    ;; Principal that issued this certificate
    issuer:           principal,
    ;; Block height at mint
    minted-at:        uint,
    ;; Whether this certificate has been revoked by the issuer
    revoked:          bool,
    ;; Optional note from issuer at mint time
    notes:            (string-ascii 256)
  }
)

;; Maps a serial-number + manufacturer combination to a token-id to prevent duplicates
(define-map serial-index
  { manufacturer: (string-ascii 128), serial-number: (string-ascii 64) }
  { token-id: uint }
)

;; Registered issuers - only approved issuers may mint certificates
(define-map issuers
  { issuer: principal }
  {
    name:          (string-ascii 128),
    registered-at: uint,
    active:        bool
  }
)

;; Per-token transfer lock - issuer can lock transfers to keep cert with original owner
(define-map transfer-locked
  { token-id: uint }
  { locked: bool }
)

;; Token URI override per token (falls back to none if not set)
(define-map token-uri-map
  { token-id: uint }
  { uri: (string-ascii 256) }
)

;; ============================================================
;; READ-ONLY FUNCTIONS
;; ============================================================

;; SIP-009 compliance
(define-read-only (get-last-token-id)
  (ok (var-get last-token-id))
)

(define-read-only (get-token-uri (token-id uint))
  (match (map-get? token-uri-map { token-id: token-id })
    entry (ok (some (get uri entry)))
    (ok none)
  )
)

(define-read-only (get-owner (token-id uint))
  (ok (nft-get-owner? gear-stamp token-id))
)

;; Get full certificate details
(define-read-only (get-certificate (token-id uint))
  (map-get? certificates { token-id: token-id })
)

;; Check whether a serial number is already certified
(define-read-only (get-cert-by-serial
    (manufacturer (string-ascii 128))
    (serial-number (string-ascii 64)))
  (map-get? serial-index { manufacturer: manufacturer, serial-number: serial-number })
)

;; Check issuer details
(define-read-only (get-issuer (issuer principal))
  (map-get? issuers { issuer: issuer })
)

(define-read-only (is-active-issuer (issuer principal))
  (match (map-get? issuers { issuer: issuer })
    entry (get active entry)
    false
  )
)

;; Check if a certificate is revoked
(define-read-only (is-revoked (token-id uint))
  (match (map-get? certificates { token-id: token-id })
    cert (get revoked cert)
    false
  )
)

;; Check if transfers are locked for a token
(define-read-only (is-transfer-locked (token-id uint))
  (match (map-get? transfer-locked { token-id: token-id })
    entry (get locked entry)
    false
  )
)

;; Verify authenticity - returns true if cert exists, is not revoked, and evidence hash matches
(define-read-only (verify-authenticity (token-id uint) (evidence-hash (string-ascii 64)))
  (match (map-get? certificates { token-id: token-id })
    cert
      (and
        (not (get revoked cert))
        (is-eq (get evidence-hash cert) evidence-hash)
      )
    false
  )
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-token-owner (token-id uint) (who principal))
  (match (nft-get-owner? gear-stamp token-id)
    owner (is-eq owner who)
    false
  )
)

(define-private (mint-next-token (recipient principal))
  (let ((next-id (+ (var-get last-token-id) u1)))
    (try! (nft-mint? gear-stamp next-id recipient))
    (var-set last-token-id next-id)
    (ok next-id)
  )
)

;; ============================================================
;; ISSUER MANAGEMENT
;; ============================================================

;; Contract owner registers a trusted issuer
(define-public (register-issuer (issuer principal) (name (string-ascii 128)))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (asserts! (is-none (map-get? issuers { issuer: issuer })) ERR-ISSUER-EXISTS)
    (asserts! (> (len name) u0) ERR-INVALID-PARAM)
    (map-set issuers
      { issuer: issuer }
      {
        name:          name,
        registered-at: stacks-block-height,
        active:        true
      }
    )
    (ok true)
  )
)

;; Issuer self-registers when open registration is enabled
(define-public (self-register-issuer (name (string-ascii 128)))
  (begin
    (asserts! (var-get open-issuer-registration) ERR-UNAUTHORIZED)
    (asserts! (is-none (map-get? issuers { issuer: tx-sender })) ERR-ISSUER-EXISTS)
    (asserts! (> (len name) u0) ERR-INVALID-PARAM)
    (map-set issuers
      { issuer: tx-sender }
      {
        name:          name,
        registered-at: stacks-block-height,
        active:        true
      }
    )
    (ok true)
  )
)

;; Owner can deactivate / reactivate an issuer
(define-public (set-issuer-active (issuer principal) (active bool))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (match (map-get? issuers { issuer: issuer })
      entry
        (begin
          (map-set issuers
            { issuer: issuer }
            (merge entry { active: active })
          )
          (ok true)
        )
      ERR-ISSUER-NOT-FOUND
    )
  )
)

;; Toggle open issuer registration
(define-public (set-open-issuer-registration (open bool))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (var-set open-issuer-registration open)
    (ok true)
  )
)

;; ============================================================
;; MINTING
;; ============================================================

;; Mint a new GearStamp certificate NFT.
;; Only active issuers may call this.
;; Each unique (manufacturer, serial-number) pair may only be certified once.
(define-public (mint-certificate
    (recipient        principal)
    (item-name        (string-ascii 128))
    (item-category    (string-ascii 64))
    (serial-number    (string-ascii 64))
    (manufacturer     (string-ascii 128))
    (manufacture-year (string-ascii 8))
    (evidence-uri     (string-ascii 256))
    (evidence-hash    (string-ascii 64))
    (notes            (string-ascii 256))
    (lock-transfer    bool)
  )
  (begin
    ;; Caller must be an active issuer
    (asserts! (is-active-issuer tx-sender) ERR-NOT-ISSUER)

    ;; Validate required fields are non-empty
    (asserts! (> (len item-name) u0)     ERR-INVALID-PARAM)
    (asserts! (> (len serial-number) u0) ERR-INVALID-PARAM)
    (asserts! (> (len manufacturer) u0)  ERR-INVALID-PARAM)
    (asserts! (> (len evidence-hash) u0) ERR-INVALID-PARAM)

    ;; Prevent duplicate certification of the same physical item
    (asserts!
      (is-none (map-get? serial-index { manufacturer: manufacturer, serial-number: serial-number }))
      ERR-ALREADY-EXISTS
    )

    ;; Mint the NFT and get the new token ID
    (let ((token-id (try! (mint-next-token recipient))))

      ;; Store immutable certificate data
      (map-set certificates
        { token-id: token-id }
        {
          item-name:        item-name,
          item-category:    item-category,
          serial-number:    serial-number,
          manufacturer:     manufacturer,
          manufacture-year: manufacture-year,
          evidence-uri:     evidence-uri,
          evidence-hash:    evidence-hash,
          issuer:           tx-sender,
          minted-at:        stacks-block-height,
          revoked:          false,
          notes:            notes
        }
      )

      ;; Record the serial index so the item cannot be double-certified
      (map-set serial-index
        { manufacturer: manufacturer, serial-number: serial-number }
        { token-id: token-id }
      )

      ;; Optionally lock transfers
      (map-set transfer-locked
        { token-id: token-id }
        { locked: lock-transfer }
      )

      (ok token-id)
    )
  )
)

;; ============================================================
;; CERTIFICATE MANAGEMENT (ISSUER ACTIONS)
;; ============================================================

;; Revoke a certificate (issuer only).
;; Revocation is permanent and recorded on-chain.
(define-public (revoke-certificate (token-id uint) (reason (string-ascii 256)))
  (match (map-get? certificates { token-id: token-id })
    cert
      (begin
        ;; Only the original issuer may revoke
        (asserts! (is-eq tx-sender (get issuer cert)) ERR-NOT-ISSUER)
        (asserts! (not (get revoked cert)) ERR-CERT-REVOKED)
        (map-set certificates
          { token-id: token-id }
          (merge cert { revoked: true })
        )
        (ok true)
      )
    ERR-TOKEN-NOT-FOUND
  )
)

;; Allow issuer to update the evidence URI (e.g. migrate IPFS pin).
;; The evidence hash remains unchanged to preserve integrity.
(define-public (update-evidence-uri (token-id uint) (new-uri (string-ascii 256)))
  (match (map-get? certificates { token-id: token-id })
    cert
      (begin
        (asserts! (is-eq tx-sender (get issuer cert)) ERR-NOT-ISSUER)
        (asserts! (not (get revoked cert)) ERR-CERT-REVOKED)
        (asserts! (> (len new-uri) u0) ERR-INVALID-PARAM)
        (map-set certificates
          { token-id: token-id }
          (merge cert { evidence-uri: new-uri })
        )
        (ok true)
      )
    ERR-TOKEN-NOT-FOUND
  )
)

;; Issuer can set or clear the transfer lock on a certificate
(define-public (set-transfer-lock (token-id uint) (locked bool))
  (match (map-get? certificates { token-id: token-id })
    cert
      (begin
        (asserts! (is-eq tx-sender (get issuer cert)) ERR-NOT-ISSUER)
        (map-set transfer-locked { token-id: token-id } { locked: locked })
        (ok true)
      )
    ERR-TOKEN-NOT-FOUND
  )
)

;; Issuer can set a custom token URI for a certificate
(define-public (set-token-uri (token-id uint) (uri (string-ascii 256)))
  (match (map-get? certificates { token-id: token-id })
    cert
      (begin
        (asserts! (is-eq tx-sender (get issuer cert)) ERR-NOT-ISSUER)
        (asserts! (> (len uri) u0) ERR-INVALID-PARAM)
        (map-set token-uri-map { token-id: token-id } { uri: uri })
        (ok true)
      )
    ERR-TOKEN-NOT-FOUND
  )
)

;; ============================================================
;; SIP-009 TRANSFER
;; ============================================================

(define-public (transfer (token-id uint) (sender principal) (recipient principal))
  (begin
    ;; Caller must be the sender
    (asserts! (is-eq tx-sender sender) ERR-NOT-TOKEN-OWNER)
    ;; Sender must own the token
    (asserts! (is-token-owner token-id sender) ERR-NOT-TOKEN-OWNER)
    ;; Certificate must not be revoked
    (asserts! (not (is-revoked token-id)) ERR-CERT-REVOKED)
    ;; Transfer must not be locked
    (asserts! (not (is-transfer-locked token-id)) ERR-TRANSFER-LOCKED)
    ;; Execute the transfer
    (nft-transfer? gear-stamp token-id sender recipient)
  )
)

;; ============================================================
;; ADMIN
;; ============================================================

;; Emergency: contract owner can unlock a transfer-locked token
;; (for lost-key recovery scenarios at owner discretion)
(define-public (admin-unlock-transfer (token-id uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (asserts! (is-some (map-get? certificates { token-id: token-id })) ERR-TOKEN-NOT-FOUND)
    (map-set transfer-locked { token-id: token-id } { locked: false })
    (ok true)
  )
)
