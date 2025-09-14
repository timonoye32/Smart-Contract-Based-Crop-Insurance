(define-constant ERR_POLICY_NOT_STAKEABLE (err u300))
(define-constant ERR_ALREADY_STAKED (err u301))
(define-constant ERR_NOT_STAKED (err u302))
(define-constant ERR_COOLDOWN_ACTIVE (err u303))
(define-constant ERR_POLICY_NOT_FOUND (err u101))
(define-constant ERR_UNAUTHORIZED (err u100))

(define-constant REWARD_RATE u5)
(define-constant COOLDOWN_BLOCKS u144)
(define-constant MIN_STAKE_DURATION u1000)

(define-data-var total-staked-value uint u0)
(define-data-var reward-pool uint u0)

(define-map staked-policies
  { policy-id: uint }
  {
    farmer: principal,
    staked-amount: uint,
    stake-start-block: uint,
    last-reward-block: uint,
    accumulated-rewards: uint,
    unstake-cooldown-end: (optional uint)
  }
)

(define-map farmer-stakes
  { farmer: principal }
  { staked-policy-ids: (list 5 uint), total-staked: uint }
)

(define-public (stake-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (contract-call? .Smart-Contract-Based-Crop-Insurance get-policy policy-id) ERR_POLICY_NOT_FOUND))
      (farmer (get farmer policy))
      (premium (get premium-paid policy))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq farmer tx-sender) ERR_UNAUTHORIZED)
    (asserts! (get is-active policy) ERR_POLICY_NOT_STAKEABLE)
    (asserts! (is-none (map-get? staked-policies { policy-id: policy-id })) ERR_ALREADY_STAKED)
    
    (map-set staked-policies
      { policy-id: policy-id }
      {
        farmer: farmer,
        staked-amount: premium,
        stake-start-block: current-block,
        last-reward-block: current-block,
        accumulated-rewards: u0,
        unstake-cooldown-end: none
      }
    )
    
    (let
      (
        (current-stakes (default-to { staked-policy-ids: (list), total-staked: u0 }
          (map-get? farmer-stakes { farmer: farmer })))
        (updated-ids (unwrap-panic (as-max-len? (append (get staked-policy-ids current-stakes) policy-id) u5)))
      )
      (map-set farmer-stakes
        { farmer: farmer }
        { staked-policy-ids: updated-ids, total-staked: (+ (get total-staked current-stakes) premium) }
      )
    )
    
    (var-set total-staked-value (+ (var-get total-staked-value) premium))
    (ok policy-id)
  )
)

(define-public (calculate-rewards (policy-id uint))
  (let
    (
      (stake-info (unwrap! (map-get? staked-policies { policy-id: policy-id }) ERR_NOT_STAKED))
      (current-block stacks-block-height)
      (blocks-staked (- current-block (get last-reward-block stake-info)))
      (reward-amount (/ (* (get staked-amount stake-info) (* blocks-staked REWARD_RATE)) u100000))
    )
    (map-set staked-policies
      { policy-id: policy-id }
      (merge stake-info {
        last-reward-block: current-block,
        accumulated-rewards: (+ (get accumulated-rewards stake-info) reward-amount)
      })
    )
    (ok reward-amount)
  )
)

(define-public (claim-rewards (policy-id uint))
  (let
    (
      (stake-info (unwrap! (map-get? staked-policies { policy-id: policy-id }) ERR_NOT_STAKED))
    )
    (asserts! (is-eq (get farmer stake-info) tx-sender) ERR_UNAUTHORIZED)
    (try! (calculate-rewards policy-id))
    (let
      (
        (updated-info (unwrap-panic (map-get? staked-policies { policy-id: policy-id })))
        (rewards (get accumulated-rewards updated-info))
      )
      (asserts! (>= (var-get reward-pool) rewards) (err u304))
      (var-set reward-pool (- (var-get reward-pool) rewards))
      (map-set staked-policies
        { policy-id: policy-id }
        (merge updated-info { accumulated-rewards: u0 })
      )
      (ok rewards)
    )
  )
)

(define-public (initiate-unstaking (policy-id uint))
  (let
    (
      (stake-info (unwrap! (map-get? staked-policies { policy-id: policy-id }) ERR_NOT_STAKED))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq (get farmer stake-info) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (>= (- current-block (get stake-start-block stake-info)) MIN_STAKE_DURATION) (err u305))
    (map-set staked-policies
      { policy-id: policy-id }
      (merge stake-info { unstake-cooldown-end: (some (+ current-block COOLDOWN_BLOCKS)) })
    )
    (ok true)
  )
)

(define-public (complete-unstaking (policy-id uint))
  (let
    (
      (stake-info (unwrap! (map-get? staked-policies { policy-id: policy-id }) ERR_NOT_STAKED))
      (current-block stacks-block-height)
      (cooldown-end (unwrap! (get unstake-cooldown-end stake-info) ERR_COOLDOWN_ACTIVE))
    )
    (asserts! (is-eq (get farmer stake-info) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (>= current-block cooldown-end) ERR_COOLDOWN_ACTIVE)
    (var-set total-staked-value (- (var-get total-staked-value) (get staked-amount stake-info)))
    (map-delete staked-policies { policy-id: policy-id })
    (ok (get staked-amount stake-info))
  )
)

(define-read-only (get-stake-info (policy-id uint))
  (map-get? staked-policies { policy-id: policy-id })
)

(define-read-only (get-farmer-stakes (farmer principal))
  (map-get? farmer-stakes { farmer: farmer })
)

(define-read-only (get-total-staked)
  (var-get total-staked-value)
)
