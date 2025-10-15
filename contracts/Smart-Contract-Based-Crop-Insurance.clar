(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_POLICY_NOT_FOUND (err u101))
(define-constant ERR_POLICY_EXPIRED (err u102))
(define-constant ERR_POLICY_ALREADY_EXISTS (err u103))
(define-constant ERR_INSUFFICIENT_PREMIUM (err u104))
(define-constant ERR_CLAIM_ALREADY_PROCESSED (err u105))
(define-constant ERR_INVALID_ORACLE_DATA (err u106))
(define-constant ERR_POLICY_NOT_ACTIVE (err u107))
(define-constant ERR_INSUFFICIENT_FUNDS (err u108))


(define-constant BASE_PREMIUM_RATE u100)
(define-constant LOCATION_RISK_MULTIPLIER u150)
(define-constant CROP_RISK_MULTIPLIER u120)
(define-constant COVERAGE_SCALING_FACTOR u80)
(define-constant SEASONAL_ADJUSTMENT_FACTOR u110)

(define-data-var next-policy-id uint u1)
(define-data-var total-pool-funds uint u0)
(define-data-var oracle-address principal CONTRACT_OWNER)

(define-map policies
  { policy-id: uint }
  {
    farmer: principal,
    crop-type: (string-ascii 50),
    coverage-amount: uint,
    premium-paid: uint,
    start-block: uint,
    end-block: uint,
    location: (string-ascii 100),
    min-yield-threshold: uint,
    max-weather-damage-threshold: uint,
    is-active: bool,
    claim-processed: bool
  }
)

(define-map farmer-policies
  { farmer: principal }
  { policy-ids: (list 10 uint) }
)

(define-map oracle-data
  { location: (string-ascii 100), block-height: uint }
  {
    temperature: uint,
    rainfall: uint,
    yield-data: uint,
    weather-damage-score: uint,
    timestamp: uint
  }
)

(define-map claims
  { policy-id: uint }
  {
    claim-amount: uint,
    claim-type: (string-ascii 20),
    processed-at: uint,
    oracle-data-block: uint
  }
)

(define-public (create-policy 
  (crop-type (string-ascii 50))
  (coverage-amount uint)
  (premium uint)
  (duration-blocks uint)
  (location (string-ascii 100))
  (min-yield-threshold uint)
  (max-weather-damage-threshold uint))
  (let
    (
      (policy-id (var-get next-policy-id))
      (current-block stacks-block-height)
      (end-block (+ current-block duration-blocks))
    )
    (asserts! (>= (stx-get-balance tx-sender) premium) ERR_INSUFFICIENT_PREMIUM)
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    (map-set policies
      { policy-id: policy-id }
      {
        farmer: tx-sender,
        crop-type: crop-type,
        coverage-amount: coverage-amount,
        premium-paid: premium,
        start-block: current-block,
        end-block: end-block,
        location: location,
        min-yield-threshold: min-yield-threshold,
        max-weather-damage-threshold: max-weather-damage-threshold,
        is-active: true,
        claim-processed: false
      }
    )
    (let
      (
        (current-policies (default-to { policy-ids: (list) } 
          (map-get? farmer-policies { farmer: tx-sender })))
        (updated-policies (unwrap-panic 
          (as-max-len? (append (get policy-ids current-policies) policy-id) u10)))
      )
      (map-set farmer-policies
        { farmer: tx-sender }
        { policy-ids: updated-policies }
      )
    )
    (var-set next-policy-id (+ policy-id u1))
    (var-set total-pool-funds (+ (var-get total-pool-funds) premium))
    (ok policy-id)
  )
)

(define-public (submit-oracle-data
  (location (string-ascii 100))
  (temperature uint)
  (rainfall uint)
  (yield-data uint)
  (weather-damage-score uint))
  (begin
    (asserts! (is-eq tx-sender (var-get oracle-address)) ERR_UNAUTHORIZED)
    (map-set oracle-data
      { location: location, block-height: stacks-block-height }
      {
        temperature: temperature,
        rainfall: rainfall,
        yield-data: yield-data,
        weather-damage-score: weather-damage-score,
        timestamp: stacks-block-height
      }
    )
    (ok true)
  )
)

(define-public (file-claim (policy-id uint) (claim-type (string-ascii 20)))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR_POLICY_NOT_FOUND))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq (get farmer policy) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (get is-active policy) ERR_POLICY_NOT_ACTIVE)
    (asserts! (<= current-block (get end-block policy)) ERR_POLICY_EXPIRED)
    (asserts! (not (get claim-processed policy)) ERR_CLAIM_ALREADY_PROCESSED)
    (let
      (
        (oracle-info (unwrap! 
          (map-get? oracle-data { location: (get location policy), block-height: current-block })
          ERR_INVALID_ORACLE_DATA))
        (payout-amount (calculate-payout policy oracle-info claim-type))
      )
      (asserts! (> payout-amount u0) ERR_INVALID_ORACLE_DATA)
      (asserts! (<= payout-amount (var-get total-pool-funds)) ERR_INSUFFICIENT_FUNDS)
      (try! (as-contract (stx-transfer? payout-amount tx-sender (get farmer policy))))
      (map-set policies
        { policy-id: policy-id }
        (merge policy { claim-processed: true, is-active: false })
      )
      (map-set claims
        { policy-id: policy-id }
        {
          claim-amount: payout-amount,
          claim-type: claim-type,
          processed-at: current-block,
          oracle-data-block: current-block
        }
      )
      (var-set total-pool-funds (- (var-get total-pool-funds) payout-amount))
      (ok payout-amount)
    )
  )
)

(define-private (calculate-payout 
  (policy { farmer: principal, crop-type: (string-ascii 50), coverage-amount: uint, premium-paid: uint, start-block: uint, end-block: uint, location: (string-ascii 100), min-yield-threshold: uint, max-weather-damage-threshold: uint, is-active: bool, claim-processed: bool })
  (oracle-info { temperature: uint, rainfall: uint, yield-data: uint, weather-damage-score: uint, timestamp: uint })
  (claim-type (string-ascii 20)))
  (if (is-eq claim-type "weather")
    (if (>= (get weather-damage-score oracle-info) (get max-weather-damage-threshold policy))
      (/ (* (get coverage-amount policy) u80) u100)
      u0)
    (if (is-eq claim-type "yield")
      (if (<= (get yield-data oracle-info) (get min-yield-threshold policy))
        (let
          (
            (yield-deficit (- (get min-yield-threshold policy) (get yield-data oracle-info)))
            (payout-percentage (if (> u100 (/ (* yield-deficit u100) (get min-yield-threshold policy)))
                                (/ (* yield-deficit u100) (get min-yield-threshold policy))
                                u100))
          )
          (/ (* (get coverage-amount policy) payout-percentage) u100)
        )
        u0)
      u0)
  )
)
(define-public (cancel-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR_POLICY_NOT_FOUND))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq (get farmer policy) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (get is-active policy) ERR_POLICY_NOT_ACTIVE)
    (asserts! (not (get claim-processed policy)) ERR_CLAIM_ALREADY_PROCESSED)
    (let
      (
        (refund-amount (/ (get premium-paid policy) u2))
      )
      (try! (as-contract (stx-transfer? refund-amount tx-sender (get farmer policy))))
      (map-set policies
        { policy-id: policy-id }
        (merge policy { is-active: false })
      )
      (var-set total-pool-funds (- (var-get total-pool-funds) refund-amount))
      (ok refund-amount)
    )
  )
)

(define-public (update-oracle-address (new-oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set oracle-address new-oracle)
    (ok true)
  )
)

(define-public (withdraw-excess-funds (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= amount (var-get total-pool-funds)) ERR_INSUFFICIENT_FUNDS)
    (try! (as-contract (stx-transfer? amount tx-sender CONTRACT_OWNER)))
    (var-set total-pool-funds (- (var-get total-pool-funds) amount))
    (ok amount)
  )
)

(define-read-only (get-policy (policy-id uint))
  (map-get? policies { policy-id: policy-id })
)

(define-read-only (get-farmer-policies (farmer principal))
  (map-get? farmer-policies { farmer: farmer })
)

(define-read-only (get-oracle-data (location (string-ascii 100)) (height uint))
  (map-get? oracle-data { location: location, block-height: height })
)

(define-read-only (get-claim (policy-id uint))
  (map-get? claims { policy-id: policy-id })
)

(define-read-only (get-pool-funds)
  (var-get total-pool-funds)
)

(define-read-only (get-next-policy-id)
  (var-get next-policy-id)
)

(define-read-only (get-oracle-address)
  (var-get oracle-address)
)

(define-map location-risk-scores
  { location: (string-ascii 100) }
  { risk-score: uint, last-updated: uint }
)


(define-map crop-risk-profiles
  { crop-type: (string-ascii 50) }
  { base-risk-score: uint, seasonal-factor: uint }
)

(define-map premium-calculations
  { calculation-id: uint }
  {
    location: (string-ascii 100),
    crop-type: (string-ascii 50),
    coverage-amount: uint,
    calculated-premium: uint,
    risk-factors: { location-risk: uint, crop-risk: uint, coverage-risk: uint },
    calculated-at: uint
  }
)

(define-data-var next-calculation-id uint u1)

(define-public (set-location-risk-score (location (string-ascii 100)) (risk-score uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= risk-score u100) (err u109))
    (map-set location-risk-scores
      { location: location }
      { risk-score: risk-score, last-updated: stacks-block-height }
    )
    (ok true)
  )
)

(define-public (set-crop-risk-profile (crop-type (string-ascii 50)) (base-risk-score uint) (seasonal-factor uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= base-risk-score u100) (err u109))
    (map-set crop-risk-profiles
      { crop-type: crop-type }
      { base-risk-score: base-risk-score, seasonal-factor: seasonal-factor }
    )
    (ok true)
  )
)

(define-public (calculate-premium (location (string-ascii 100)) (crop-type (string-ascii 50)) (coverage-amount uint))
  (let
    (
      (location-risk (get-location-risk-factor location))
      (crop-risk (get-crop-risk-factor crop-type))
      (coverage-risk (get-coverage-risk-factor coverage-amount))
      (base-premium (/ (* coverage-amount BASE_PREMIUM_RATE) u10000))
      (risk-adjusted-premium (apply-risk-factors base-premium location-risk crop-risk coverage-risk))
      (calculation-id (var-get next-calculation-id))
    )
    (map-set premium-calculations
      { calculation-id: calculation-id }
      {
        location: location,
        crop-type: crop-type,
        coverage-amount: coverage-amount,
        calculated-premium: risk-adjusted-premium,
        risk-factors: { location-risk: location-risk, crop-risk: crop-risk, coverage-risk: coverage-risk },
        calculated-at: stacks-block-height
      }
    )
    (var-set next-calculation-id (+ calculation-id u1))
    (ok risk-adjusted-premium)
  )
)

(define-private (get-location-risk-factor (location (string-ascii 100)))
  (let
    (
      (risk-data (map-get? location-risk-scores { location: location }))
    )
    (if (is-some risk-data)
      (get risk-score (unwrap-panic risk-data))
      u50
    )
  )
)

(define-private (get-crop-risk-factor (crop-type (string-ascii 50)))
  (let
    (
      (risk-profile (map-get? crop-risk-profiles { crop-type: crop-type }))
    )
    (if (is-some risk-profile)
      (get base-risk-score (unwrap-panic risk-profile))
      u50
    )
  )
)

(define-private (get-coverage-risk-factor (coverage-amount uint))
  (if (> coverage-amount u1000000)
    u80
    (if (> coverage-amount u500000)
      u70
      u60
    )
  )
)

(define-private (apply-risk-factors (base-premium uint) (location-risk uint) (crop-risk uint) (coverage-risk uint))
  (let
    (
      (location-adjustment (/ (* base-premium location-risk) u100))
      (crop-adjustment (/ (* location-adjustment crop-risk) u100))
      (final-premium (/ (* crop-adjustment coverage-risk) u100))
    )
    final-premium
  )
)

(define-read-only (get-location-risk-score (location (string-ascii 100)))
  (map-get? location-risk-scores { location: location })
)

(define-read-only (get-crop-risk-profile (crop-type (string-ascii 50)))
  (map-get? crop-risk-profiles { crop-type: crop-type })
)

(define-read-only (get-premium-calculation (calculation-id uint))
  (map-get? premium-calculations { calculation-id: calculation-id })
)
