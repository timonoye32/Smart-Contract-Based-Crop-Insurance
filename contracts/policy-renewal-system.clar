(define-constant ERR_RENEWAL_NOT_AUTHORIZED (err u200))
(define-constant ERR_RENEWAL_ALREADY_EXISTS (err u201))
(define-constant ERR_POLICY_NOT_RENEWABLE (err u202))
(define-constant ERR_INSUFFICIENT_RENEWAL_FUNDS (err u203))
(define-constant ERR_POLICY_NOT_FOUND (err u101))

(define-map renewal-preferences
  { farmer: principal }
  {
    auto-renew-enabled: bool,
    max-premium-increase: uint,
    preferred-duration: uint,
    renewal-buffer-blocks: uint
  }
)

(define-map policy-renewals
  { original-policy-id: uint }
  {
    renewed-policy-id: uint,
    renewal-premium: uint,
    premium-adjustment-factor: uint,
    renewed-at: uint
  }
)

(define-map farmer-claim-history
  { farmer: principal }
  {
    total-claims: uint,
    total-payouts: uint,
    claim-frequency-score: uint,
    last-updated: uint
  }
)

(define-public (set-renewal-preferences
  (auto-renew bool)
  (max-increase uint)
  (duration uint)
  (buffer-blocks uint))
  (begin
    (map-set renewal-preferences
      { farmer: tx-sender }
      {
        auto-renew-enabled: auto-renew,
        max-premium-increase: max-increase,
        preferred-duration: duration,
        renewal-buffer-blocks: buffer-blocks
      }
    )
    (ok true)
  )
)

(define-public (execute-policy-renewal (original-policy-id uint))
  (let
    (
      (original-policy (unwrap! (contract-call? .Smart-Contract-Based-Crop-Insurance get-policy original-policy-id) ERR_POLICY_NOT_FOUND))
      (farmer (get farmer original-policy))
      (preferences (unwrap! (map-get? renewal-preferences { farmer: farmer }) ERR_RENEWAL_NOT_AUTHORIZED))
      (current-block stacks-block-height)
      (policy-end (get end-block original-policy))
    )
    (asserts! (get auto-renew-enabled preferences) ERR_RENEWAL_NOT_AUTHORIZED)
    (asserts! (>= current-block (- policy-end (get renewal-buffer-blocks preferences))) ERR_POLICY_NOT_RENEWABLE)
    (asserts! (is-none (map-get? policy-renewals { original-policy-id: original-policy-id })) ERR_RENEWAL_ALREADY_EXISTS)
    (let
      (
        (claim-history (get-or-create-claim-history farmer))
        (adjustment-factor (calculate-premium-adjustment claim-history))
        (base-premium (get premium-paid original-policy))
        (adjusted-premium (/ (* base-premium adjustment-factor) u100))
        (premium-increase (if (> adjusted-premium base-premium) (- adjusted-premium base-premium) u0))
      )
      (asserts! (<= premium-increase (get max-premium-increase preferences)) ERR_INSUFFICIENT_RENEWAL_FUNDS)
      (asserts! (>= (stx-get-balance farmer) adjusted-premium) ERR_INSUFFICIENT_RENEWAL_FUNDS)
      (let
        (
          (new-policy-result (contract-call? .Smart-Contract-Based-Crop-Insurance create-policy
            (get crop-type original-policy)
            (get coverage-amount original-policy)
            adjusted-premium
            (get preferred-duration preferences)
            (get location original-policy)
            (get min-yield-threshold original-policy)
            (get max-weather-damage-threshold original-policy)))
        )
        (match new-policy-result
          success (begin
            (map-set policy-renewals
              { original-policy-id: original-policy-id }
              {
                renewed-policy-id: success,
                renewal-premium: adjusted-premium,
                premium-adjustment-factor: adjustment-factor,
                renewed-at: current-block
              }
            )
            (ok success))
          error (err error))
      )
    )
  )
)

(define-private (get-or-create-claim-history (farmer principal))
  (default-to
    { total-claims: u0, total-payouts: u0, claim-frequency-score: u100, last-updated: stacks-block-height }
    (map-get? farmer-claim-history { farmer: farmer }))
)

(define-private (calculate-premium-adjustment (history { total-claims: uint, total-payouts: uint, claim-frequency-score: uint, last-updated: uint }))
  (let
    (
      (base-adjustment u100)
      (claim-penalty (if (> (get total-claims history) u2) u120 u100))
      (payout-penalty (if (> (get total-payouts history) u500000) u115 u100))
    )
    (/ (* (/ (* base-adjustment claim-penalty) u100) payout-penalty) u100)
  )
)

(define-public (update-claim-history (farmer principal) (claim-amount uint))
  (let
    (
      (current-history (get-or-create-claim-history farmer))
      (new-total-claims (+ (get total-claims current-history) u1))
      (new-total-payouts (+ (get total-payouts current-history) claim-amount))
      (new-frequency-score (calculate-frequency-score new-total-claims))
    )
    (map-set farmer-claim-history
      { farmer: farmer }
      {
        total-claims: new-total-claims,
        total-payouts: new-total-payouts,
        claim-frequency-score: new-frequency-score,
        last-updated: stacks-block-height
      }
    )
    (ok true)
  )
)

(define-private (calculate-frequency-score (total-claims uint))
  (if (> total-claims u5)
    u80
    (if (> total-claims u3)
      u90
      u100))
)

(define-read-only (get-renewal-preferences (farmer principal))
  (map-get? renewal-preferences { farmer: farmer })
)

(define-read-only (get-policy-renewal (original-policy-id uint))
  (map-get? policy-renewals { original-policy-id: original-policy-id })
)

(define-read-only (get-farmer-claim-history (farmer principal))
  (map-get? farmer-claim-history { farmer: farmer })
)