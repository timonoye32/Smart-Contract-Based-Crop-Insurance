(define-constant ERR_LISTING_NOT_FOUND (err u400))
(define-constant ERR_NOT_POLICY_OWNER (err u401))
(define-constant ERR_POLICY_NOT_TRANSFERABLE (err u402))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u403))
(define-constant ERR_ALREADY_LISTED (err u404))
(define-constant ERR_BUYER_IS_SELLER (err u405))

(define-map policy-listings
  { policy-id: uint }
  {
    seller: principal,
    asking-price: uint,
    listed-at: uint,
    transfer-discount: uint,
    accepts-offers: bool
  }
)

(define-map active-listings
  { seller: principal }
  { listed-policies: (list 5 uint) }
)

(define-map transfer-history
  { transfer-id: uint }
  {
    policy-id: uint,
    from-farmer: principal,
    to-farmer: principal,
    transfer-price: uint,
    completed-at: uint
  }
)

(define-data-var next-transfer-id uint u1)

(define-public (list-policy-for-sale (policy-id uint) (price uint) (discount uint) (allow-offers bool))
  (let
    (
      (policy (unwrap! (contract-call? .Smart-Contract-Based-Crop-Insurance get-policy policy-id) (err u101)))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq (get farmer policy) tx-sender) ERR_NOT_POLICY_OWNER)
    (asserts! (get is-active policy) ERR_POLICY_NOT_TRANSFERABLE)
    (asserts! (not (get claim-processed policy)) ERR_POLICY_NOT_TRANSFERABLE)
    (asserts! (is-none (map-get? policy-listings { policy-id: policy-id })) ERR_ALREADY_LISTED)
    (map-set policy-listings
      { policy-id: policy-id }
      { seller: tx-sender, asking-price: price, listed-at: current-block, transfer-discount: discount, accepts-offers: allow-offers }
    )
    (let
      (
        (current-listings (default-to { listed-policies: (list) } (map-get? active-listings { seller: tx-sender })))
        (updated-list (unwrap-panic (as-max-len? (append (get listed-policies current-listings) policy-id) u5)))
      )
      (map-set active-listings { seller: tx-sender } { listed-policies: updated-list })
    )
    (ok policy-id)
  )
)

(define-public (delist-policy (policy-id uint))
  (let ((listing (unwrap! (map-get? policy-listings { policy-id: policy-id }) ERR_LISTING_NOT_FOUND)))
    (asserts! (is-eq (get seller listing) tx-sender) ERR_NOT_POLICY_OWNER)
    (map-delete policy-listings { policy-id: policy-id })
    (ok true)
  )
)

(define-public (purchase-listed-policy (policy-id uint))
  (let
    (
      (listing (unwrap! (map-get? policy-listings { policy-id: policy-id }) ERR_LISTING_NOT_FOUND))
      (policy (unwrap! (contract-call? .Smart-Contract-Based-Crop-Insurance get-policy policy-id) (err u101)))
      (seller (get seller listing))
      (price (get asking-price listing))
    )
    (asserts! (not (is-eq tx-sender seller)) ERR_BUYER_IS_SELLER)
    (asserts! (>= (stx-get-balance tx-sender) price) ERR_INSUFFICIENT_PAYMENT)
    (try! (stx-transfer? price tx-sender seller))
    (map-delete policy-listings { policy-id: policy-id })
    (map-set transfer-history
      { transfer-id: (var-get next-transfer-id) }
      { policy-id: policy-id, from-farmer: seller, to-farmer: tx-sender, transfer-price: price, completed-at: stacks-block-height }
    )
    (var-set next-transfer-id (+ (var-get next-transfer-id) u1))
    (ok policy-id)
  )
)

(define-read-only (get-policy-listing (policy-id uint))
  (map-get? policy-listings { policy-id: policy-id })
)

(define-read-only (get-seller-listings (seller principal))
  (map-get? active-listings { seller: seller })
)

(define-read-only (get-transfer-record (transfer-id uint))
  (map-get? transfer-history { transfer-id: transfer-id })
)
