(define-constant ERR_POOL_NOT_FOUND (err u500))
(define-constant ERR_UNAUTHORIZED_POOL_ACTION (err u501))
(define-constant ERR_POOL_FULL (err u502))
(define-constant ERR_ALREADY_IN_POOL (err u503))
(define-constant ERR_INSUFFICIENT_POOL_BALANCE (err u504))
(define-constant ERR_INVALID_POOL_PARAMETERS (err u505))

(define-data-var next-pool-id uint u1)

(define-map risk-pools
  { pool-id: uint }
  {
    pool-creator: principal,
    pool-name: (string-ascii 50),
    max-members: uint,
    current-members: uint,
    total-pooled-premium: uint,
    total-claims-paid: uint,
    pool-created-at: uint,
    is-active: bool,
    min-contribution: uint
  }
)

(define-map pool-memberships
  { pool-id: uint, member: principal }
  {
    policy-id: uint,
    contribution-amount: uint,
    joined-at: uint,
    share-percentage: uint,
    claims-received: uint
  }
)

(define-map member-pools
  { member: principal }
  { pool-ids: (list 3 uint) }
)

(define-public (create-risk-pool (pool-name (string-ascii 50)) (max-members uint) (min-contribution uint))
  (let
    (
      (pool-id (var-get next-pool-id))
      (current-block stacks-block-height)
    )
    (asserts! (and (> max-members u1) (<= max-members u10)) ERR_INVALID_POOL_PARAMETERS)
    (asserts! (> min-contribution u0) ERR_INVALID_POOL_PARAMETERS)
    (map-set risk-pools
      { pool-id: pool-id }
      {
        pool-creator: tx-sender,
        pool-name: pool-name,
        max-members: max-members,
        current-members: u0,
        total-pooled-premium: u0,
        total-claims-paid: u0,
        pool-created-at: current-block,
        is-active: true,
        min-contribution: min-contribution
      }
    )
    (var-set next-pool-id (+ pool-id u1))
    (ok pool-id)
  )
)

(define-public (join-pool (pool-id uint) (policy-id uint) (contribution uint))
  (let
    (
      (pool (unwrap! (map-get? risk-pools { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
      (policy (unwrap! (contract-call? .Smart-Contract-Based-Crop-Insurance get-policy policy-id) (err u101)))
    )
    (asserts! (get is-active pool) (err u506))
    (asserts! (< (get current-members pool) (get max-members pool)) ERR_POOL_FULL)
    (asserts! (>= contribution (get min-contribution pool)) ERR_INVALID_POOL_PARAMETERS)
    (asserts! (is-eq (get farmer policy) tx-sender) (err u100))
    (asserts! (is-none (map-get? pool-memberships { pool-id: pool-id, member: tx-sender })) ERR_ALREADY_IN_POOL)
    (try! (stx-transfer? contribution tx-sender (as-contract tx-sender)))
    (let
      (
        (new-total (+ (get total-pooled-premium pool) contribution))
        (share-pct (/ (* contribution u100) new-total))
      )
      (map-set pool-memberships
        { pool-id: pool-id, member: tx-sender }
        { policy-id: policy-id, contribution-amount: contribution, joined-at: stacks-block-height, share-percentage: share-pct, claims-received: u0 }
      )
      (map-set risk-pools
        { pool-id: pool-id }
        (merge pool { current-members: (+ (get current-members pool) u1), total-pooled-premium: new-total })
      )
      (let
        (
          (member-data (default-to { pool-ids: (list) } (map-get? member-pools { member: tx-sender })))
          (updated-pools (unwrap-panic (as-max-len? (append (get pool-ids member-data) pool-id) u3)))
        )
        (map-set member-pools { member: tx-sender } { pool-ids: updated-pools })
      )
      (ok true)
    )
  )
)

(define-public (distribute-claim-cost (pool-id uint) (claim-amount uint) (claimant principal))
  (let
    (
      (pool (unwrap! (map-get? risk-pools { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
      (membership (unwrap! (map-get? pool-memberships { pool-id: pool-id, member: claimant }) (err u507)))
    )
    (asserts! (>= (get total-pooled-premium pool) claim-amount) ERR_INSUFFICIENT_POOL_BALANCE)
    (try! (as-contract (stx-transfer? claim-amount tx-sender claimant)))
    (map-set risk-pools
      { pool-id: pool-id }
      (merge pool { total-pooled-premium: (- (get total-pooled-premium pool) claim-amount), total-claims-paid: (+ (get total-claims-paid pool) claim-amount) })
    )
    (map-set pool-memberships
      { pool-id: pool-id, member: claimant }
      (merge membership { claims-received: (+ (get claims-received membership) claim-amount) })
    )
    (ok claim-amount)
  )
)

(define-read-only (get-pool-info (pool-id uint))
  (map-get? risk-pools { pool-id: pool-id })
)

(define-read-only (get-membership-info (pool-id uint) (member principal))
  (map-get? pool-memberships { pool-id: pool-id, member: member })
)

(define-read-only (get-member-pools (member principal))
  (map-get? member-pools { member: member })
)
