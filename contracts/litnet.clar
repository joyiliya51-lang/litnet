;; LitNet - Smart NFT Literature Publishing (Immutable Copyrights)
;; One-contract implementation. No cross-contract calls. No traits.
;;
;; Summary
;; - Authors register a profile.
;; - Authors publish works: mint 1 NFT per work ID, store metadata and royalty bps.
;; - Buyers can send an on-chain royalty payment to the author (and platform fee) via a helper.
;; - Transfers move NFT ownership but never change recorded authorship metadata.
;;
;; ----------------------------------------------
;; Token definitions
;; ----------------------------------------------
(define-non-fungible-token work-nft uint)

;; ----------------------------------------------
;; Constants and error codes
;; ----------------------------------------------
(define-constant ERR-NOT-AUTHOR u100)
(define-constant ERR-ALREADY-INIT u101)
(define-constant ERR-NOT-PLATFORM u102)
(define-constant ERR-BAD-LEN u103)
(define-constant ERR-INVALID-ID u104)
(define-constant ERR-ROYALTY-BPS u105)
(define-constant ERR-NOT-OWNER u106)
(define-constant ERR-MINT-FAILED u107)
(define-constant ERR-STX-TRANSFER u108)

(define-constant MAX-NAME u64)
(define-constant MAX-BIO u256)
(define-constant MAX-TITLE u128)
(define-constant MAX-GENRE u64)
(define-constant ONE-HUNDRED-PCT u10000) ;; basis points denominator

;; ----------------------------------------------
;; Data vars
;; ----------------------------------------------
(define-data-var next-id uint u1)
(define-data-var initialized bool false)
(define-data-var platform (optional principal) none) ;; set by (initialize)
(define-data-var platform-fee-bps uint u250)          ;; default 2.50%

;; ----------------------------------------------
;; Data maps
;; ----------------------------------------------
(define-map authors
  { who: principal }
  {
    name: (string-utf8 64),
    bio: (string-utf8 256),
    verified: bool
  }
)

(define-map works
  { id: uint }
  {
    author: principal,
    title: (string-utf8 128),
    genre: (string-utf8 64),
    content-hash: (buff 32),
    created-at: uint,
    royalty-bps: uint
  }
)

;; ----------------------------------------------
;; Helpers
;; ----------------------------------------------
(define-read-only (is-initialized)
  (ok (var-get initialized))
)

(define-read-only (get-platform)
  (ok (var-get platform))
)

(define-read-only (get-platform-fee-bps)
  (ok (var-get platform-fee-bps))
)

(define-private (assert-len-ok (txt (string-utf8 1024)) (max-len uint))
  (begin
    (asserts! (> (len txt) u0) (err ERR-BAD-LEN))
    (asserts! (<= (len txt) max-len) (err ERR-BAD-LEN))
    (ok true)
  )
)

(define-private (is-owner (id uint) (who principal))
  (let ((owner-opt (nft-get-owner? work-nft id)))
    (is-eq owner-opt (some who))
  )
)

(define-read-only (owner-of (id uint))
  (nft-get-owner? work-nft id)
)

(define-read-only (get-next-id)
  (ok (var-get next-id))
)

(define-read-only (get-author (p principal))
  (map-get? authors { who: p })
)

(define-read-only (is-author-registered (p principal))
  (match (map-get? authors { who: p }) some-author (ok true) (ok false))
)

(define-read-only (get-work (id uint))
  (map-get? works { id: id })
)

;; ----------------------------------------------
;; Initialization and admin
;; ----------------------------------------------
(define-public (initialize)
  (begin
    (asserts! (not (var-get initialized)) (err ERR-ALREADY-INIT))
    (var-set platform (some tx-sender))
    (var-set initialized true)
    (ok true)
  )
)

(define-read-only (is-platform (who principal))
  (match (var-get platform)
    plat (is-eq plat who)
    false
  )
)

(define-public (set-platform (new principal))
  (begin
    (asserts! (is-platform tx-sender) (err ERR-NOT-PLATFORM))
    (var-set platform (some new))
    (ok true)
  )
)

(define-public (set-platform-fee-bps (bps uint))
  (begin
    (asserts! (is-platform tx-sender) (err ERR-NOT-PLATFORM))
    (asserts! (<= bps ONE-HUNDRED-PCT) (err ERR-ROYALTY-BPS))
    (var-set platform-fee-bps bps)
    (ok true)
  )
)

(define-public (verify-author (p principal) (flag bool))
  (begin
    (asserts! (is-platform tx-sender) (err ERR-NOT-PLATFORM))
    (match (map-get? authors { who: p })
      author-row
        (begin
          (map-set authors { who: p }
            {
              name: (get name author-row),
              bio: (get bio author-row),
              verified: flag
            }
          )
          (ok true)
        )
      (ok false)
    )
  )
)

;; ----------------------------------------------
;; Author registration
;; ----------------------------------------------
(define-public (register-author (name (string-utf8 64)) (bio (string-utf8 256)))
  (begin
    (unwrap-panic (assert-len-ok name MAX-NAME))
    (unwrap-panic (assert-len-ok bio MAX-BIO))
    (map-set authors { who: tx-sender }
      { name: name, bio: bio, verified: false }
    )
    (ok true)
  )
)

;; ----------------------------------------------
;; Publish works (mint NFTs)
;; ----------------------------------------------
(define-public (publish-work
  (title (string-utf8 128))
  (genre (string-utf8 64))
  (content-hash (buff 32))
  (royalty-bps uint)
)
  (begin
    (unwrap-panic (assert-len-ok title MAX-TITLE))
    (unwrap-panic (assert-len-ok genre MAX-GENRE))
    (asserts! (is-eq (len content-hash) u32) (err ERR-BAD-LEN))
    (asserts! (<= royalty-bps ONE-HUNDRED-PCT) (err ERR-ROYALTY-BPS))

    (let (
      (id (var-get next-id))
    )
      ;; write metadata first
      (map-set works { id: id }
        {
          author: tx-sender,
          title: title,
          genre: genre,
          content-hash: content-hash,
          created-at: u0,
          royalty-bps: royalty-bps
        }
      )
      ;; mint NFT to author (tx-sender)
      (asserts! (is-ok (nft-mint? work-nft id tx-sender)) (err ERR-MINT-FAILED))
      (var-set next-id (+ id u1))
      (ok id)
    )
  )
)

;; ----------------------------------------------
;; Transfers
;; ----------------------------------------------
(define-public (transfer (id uint) (to principal))
  (let ((owner-opt (nft-get-owner? work-nft id)))
    (begin
      (asserts! (is-some owner-opt) (err ERR-INVALID-ID))
      (asserts! (is-owner id tx-sender) (err ERR-NOT-OWNER))
      (asserts! (is-ok (nft-transfer? work-nft id tx-sender to)) (err ERR-MINT-FAILED))
      (ok true)
    )
  )
)

;; ----------------------------------------------
;; Royalties: buyer-initiated payment helper
;; ----------------------------------------------
;; Buyers can call this to pay an author-defined royalty amount and a platform fee out of a
;; single provided amount in uSTX. The function transfers:
;; - author-amount = amount * royalty-bps / 10000
;; - platform-amount = amount * platform-fee-bps / 10000
;; The remainder, if any, stays with the buyer. This call does not change ownership.
(define-public (record-sale (id uint) (amount-ustx uint))
  (begin
    (match (map-get? works { id: id })
      work
        (let (
          (rbps (get royalty-bps work))
          (pbps (var-get platform-fee-bps))
          (auth (get author work))
          (plat-opt (var-get platform))
          (author-amt (as-max-uint (/ (* amount-ustx rbps) ONE-HUNDRED-PCT)))
          (plat-amt (as-max-uint (/ (* amount-ustx pbps) ONE-HUNDRED-PCT)))
        )
          (begin
(if (> author-amt u0)
              (begin
                (unwrap-panic (stx-transfer? author-amt tx-sender auth))
                true
              )
              true
            )
(match plat-opt
              plat
                (if (> plat-amt u0)
                  (begin
                    (unwrap-panic (stx-transfer? plat-amt tx-sender plat))
                    true
                  )
                  true
                )
              true
            )
            (ok { author-paid: author-amt, platform-paid: plat-amt })
          )
        )
      (err ERR-INVALID-ID)
    )
  )
)

;; ----------------------------------------------
;; Read-only views for works and authors
;; ----------------------------------------------
(define-read-only (get-work-title (id uint))
  (match (map-get? works { id: id }) w (some (get title w)) none)
)

(define-read-only (get-work-author (id uint))
  (match (map-get? works { id: id }) w (some (get author w)) none)
)

(define-read-only (get-work-royalty-bps (id uint))
  (match (map-get? works { id: id }) w (some (get royalty-bps w)) none)
)

(define-read-only (author-of (id uint))
  (get-work-author id)
)

(define-read-only (total-supply)
  (ok (- (var-get next-id) u1))
)

;; ----------------------------------------------
;; Utility: bounded cast to uint (no-op for type, keeps intent clear)
;; ----------------------------------------------
(define-private (as-max-uint (x uint)) x)
