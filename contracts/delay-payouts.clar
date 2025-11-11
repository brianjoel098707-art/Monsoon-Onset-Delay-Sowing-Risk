;; title: delay-payouts
;; version: 1.0.0
;; summary: Manages insurance payouts for monsoon onset delays
;; description: Handles premium collection, claim validation, and escalating payouts

;; constants and error codes
(define-constant ERR-NOT-ADMIN (err u300))
(define-constant ERR-POLICY-NOT-FOUND (err u301))
(define-constant ERR-INSUFFICIENT-FUNDS (err u302))
(define-constant ERR-CLAIM-ALREADY-PROCESSED (err u303))
(define-constant ERR-INVALID-DELAY (err u304))
(define-constant ERR-POLICY-EXPIRED (err u305))
(define-constant ERR-POLICY-NOT-ACTIVE (err u306))
(define-constant ERR-UNAUTHORIZED (err u307))
(define-constant ERR-ADMIN-ALREADY-SET (err u308))
(define-constant ERR-INVALID-PREMIUM (err u309))
(define-constant ERR-POOL-EMPTY (err u310))

;; Payout calculation constants
(define-constant BASE-PAYOUT-RATE u100)
(define-constant ESCALATION-MULTIPLIER u120)
(define-constant TIER-1-THRESHOLD u5)
(define-constant TIER-2-THRESHOLD u10)
(define-constant TIER-3-THRESHOLD u15)
(define-constant MAX-PAYOUT-MULTIPLIER u300)

;; Premium constants (in microSTX)
(define-constant STANDARD-PREMIUM u1000000)
(define-constant PREMIUM-POOL-RESERVE-RATIO u20)

;; data vars
(define-data-var admin (optional principal) none)
(define-data-var total-policies uint u0)
(define-data-var total-claims uint u0)
(define-data-var premium-pool uint u0)
(define-data-var total-payouts-issued uint u0)
(define-data-var pool-reserve uint u0)

;; data maps

;; Insurance policies
(define-map policies
  { policy-id: uint }
  {
    farmer: principal,
    region-id: uint,
    crop-id: uint,
    coverage-amount: uint,
    premium-paid: uint,
    start-date: uint,
    end-date: uint,
    status: (string-ascii 20),
    created-at: uint
  }
)

;; Claims
(define-map claims
  { claim-id: uint }
  {
    policy-id: uint,
    farmer: principal,
    delay-days: uint,
    trigger-date: uint,
    payout-amount: uint,
    status: (string-ascii 20),
    submitted-at: uint,
    processed-at: uint
  }
)

;; Premium payments tracking
(define-map premium-payments
  { payment-id: uint }
  {
    policy-id: uint,
    farmer: principal,
    amount: uint,
    payment-date: uint
  }
)

;; Payout history
(define-map payout-history
  { payout-id: uint }
  {
    claim-id: uint,
    policy-id: uint,
    farmer: principal,
    amount: uint,
    delay-days: uint,
    payout-date: uint
  }
)

;; Farmer account balances
(define-map farmer-balances
  { farmer: principal }
  { balance: uint, total-received: uint }
)

;; Policy statistics by region
(define-map regional-stats
  { region-id: uint }
  {
    total-policies: uint,
    total-claims: uint,
    total-payouts: uint,
    active-policies: uint
  }
)

;; private helpers
(define-private (get-admin-or-panic)
  (unwrap-panic (var-get admin))
)

(define-private (require-admin)
  (ok (asserts! (is-eq (some tx-sender) (var-get admin)) ERR-NOT-ADMIN))
)

;; public functions

;; Set admin once
(define-public (set-admin (who principal))
  (begin
    (asserts! (is-none (var-get admin)) ERR-ADMIN-ALREADY-SET)
    (var-set admin (some who))
    (ok who)
  )
)

;; Create insurance policy
(define-public (create-policy
  (policy-id uint)
  (region-id uint)
  (crop-id uint)
  (coverage-amount uint)
  (start-date uint)
  (end-date uint)
)
  (let
    (
      (premium STANDARD-PREMIUM)
    )
    (asserts! (> coverage-amount u0) ERR-INVALID-PREMIUM)
    (asserts! (> end-date start-date) ERR-POLICY-EXPIRED)

    ;; Transfer premium from farmer to contract
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))

    ;; Create policy
    (map-set policies
      { policy-id: policy-id }
      {
        farmer: tx-sender,
        region-id: region-id,
        crop-id: crop-id,
        coverage-amount: coverage-amount,
        premium-paid: premium,
        start-date: start-date,
        end-date: end-date,
        status: "active",
        created-at: stacks-block-height
      }
    )

    ;; Update premium pool
    (var-set premium-pool (+ (var-get premium-pool) premium))
    (var-set total-policies (+ (var-get total-policies) u1))

    ;; Record premium payment
    (map-set premium-payments
      { payment-id: (var-get total-policies) }
      {
        policy-id: policy-id,
        farmer: tx-sender,
        amount: premium,
        payment-date: stacks-block-height
      }
    )

    (ok true)
  )
)

;; Submit claim for delay
(define-public (submit-claim
  (claim-id uint)
  (policy-id uint)
  (delay-days uint)
  (trigger-date uint)
)
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND))
      (payout (calculate-payout delay-days (get coverage-amount policy)))
    )
    (asserts! (is-eq (get farmer policy) tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status policy) "active") ERR-POLICY-NOT-ACTIVE)
    (asserts! (> delay-days u0) ERR-INVALID-DELAY)
    (asserts! (<= trigger-date (get end-date policy)) ERR-POLICY-EXPIRED)

    ;; Create claim
    (map-set claims
      { claim-id: claim-id }
      {
        policy-id: policy-id,
        farmer: tx-sender,
        delay-days: delay-days,
        trigger-date: trigger-date,
        payout-amount: payout,
        status: "pending",
        submitted-at: stacks-block-height,
        processed-at: u0
      }
    )

    (var-set total-claims (+ (var-get total-claims) u1))
    (ok claim-id)
  )
)

;; Process claim and issue payout
(define-public (process-claim (claim-id uint))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-POLICY-NOT-FOUND))
      (policy (unwrap! (map-get? policies { policy-id: (get policy-id claim) }) ERR-POLICY-NOT-FOUND))
      (payout-amount (get payout-amount claim))
      (current-pool (var-get premium-pool))
    )
    (try! (require-admin))
    (asserts! (is-eq (get status claim) "pending") ERR-CLAIM-ALREADY-PROCESSED)
    (asserts! (>= current-pool payout-amount) ERR-INSUFFICIENT-FUNDS)

    ;; Update claim status
    (map-set claims
      { claim-id: claim-id }
      (merge claim {
        status: "approved",
        processed-at: stacks-block-height
      })
    )

    ;; Transfer payout
    (try! (as-contract (stx-transfer? payout-amount tx-sender (get farmer claim))))

    ;; Update pool and stats
    (var-set premium-pool (- current-pool payout-amount))
    (var-set total-payouts-issued (+ (var-get total-payouts-issued) payout-amount))

    ;; Record payout
    (map-set payout-history
      { payout-id: (var-get total-claims) }
      {
        claim-id: claim-id,
        policy-id: (get policy-id claim),
        farmer: (get farmer claim),
        amount: payout-amount,
        delay-days: (get delay-days claim),
        payout-date: stacks-block-height
      }
    )

    ;; Update farmer balance
    (update-farmer-balance (get farmer claim) payout-amount)

    (ok payout-amount)
  )
)

;; Deposit funds to premium pool
(define-public (deposit-to-pool (amount uint))
  (begin
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set premium-pool (+ (var-get premium-pool) amount))
    (ok true)
  )
)

;; Cancel policy
(define-public (cancel-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND))
      (is-admin (is-ok (require-admin)))
    )
    (asserts! (or (is-eq (get farmer policy) tx-sender) is-admin) ERR-UNAUTHORIZED)

    (ok (map-set policies
      { policy-id: policy-id }
      (merge policy { status: "cancelled" })
    ))
  )
)

;; Reject claim
(define-public (reject-claim (claim-id uint) (reason (string-ascii 100)))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-POLICY-NOT-FOUND))
    )
    (try! (require-admin))
    (asserts! (is-eq (get status claim) "pending") ERR-CLAIM-ALREADY-PROCESSED)

    (ok (map-set claims
      { claim-id: claim-id }
      (merge claim {
        status: "rejected",
        processed-at: stacks-block-height
      })
    ))
  )
)

;; read only functions

;; Get policy details
(define-read-only (get-policy (policy-id uint))
  (map-get? policies { policy-id: policy-id })
)

;; Get claim details
(define-read-only (get-claim (claim-id uint))
  (map-get? claims { claim-id: claim-id })
)

;; Get premium payment
(define-read-only (get-premium-payment (payment-id uint))
  (map-get? premium-payments { payment-id: payment-id })
)

;; Get payout record
(define-read-only (get-payout-record (payout-id uint))
  (map-get? payout-history { payout-id: payout-id })
)

;; Get farmer balance
(define-read-only (get-farmer-balance (farmer principal))
  (map-get? farmer-balances { farmer: farmer })
)

;; Get pool statistics
(define-read-only (get-pool-stats)
  {
    total-pool: (var-get premium-pool),
    total-payouts: (var-get total-payouts-issued),
    reserve: (var-get pool-reserve),
    total-policies: (var-get total-policies),
    total-claims: (var-get total-claims)
  }
)

;; Calculate payout for delay
(define-read-only (calculate-payout-preview (delay-days uint) (coverage-amount uint))
  (calculate-payout delay-days coverage-amount)
)

;; Check policy status
(define-read-only (is-policy-active (policy-id uint))
  (match (map-get? policies { policy-id: policy-id })
    policy (is-eq (get status policy) "active")
    false
  )
)

;; Get regional statistics
(define-read-only (get-regional-stats (region-id uint))
  (map-get? regional-stats { region-id: region-id })
)

;; private functions

;; Calculate payout based on delay days
(define-private (calculate-payout (delay-days uint) (coverage-amount uint))
  (let
    (
      (tier-multiplier (get-tier-multiplier delay-days))
      (base-amount (* delay-days BASE-PAYOUT-RATE))
      (escalated-amount (* base-amount tier-multiplier))
      (final-amount (/ escalated-amount u100))
    )
    (if (<= final-amount coverage-amount)
      final-amount
      coverage-amount
    )
  )
)

;; Get multiplier based on delay tier
(define-private (get-tier-multiplier (delay-days uint))
  (if (>= delay-days TIER-3-THRESHOLD)
    MAX-PAYOUT-MULTIPLIER
    (if (>= delay-days TIER-2-THRESHOLD)
      (* u2 u100)
      (if (>= delay-days TIER-1-THRESHOLD)
        u150
        u100
      )
    )
  )
)

;; Update farmer balance tracking
(define-private (update-farmer-balance (farmer principal) (amount uint))
  (match (map-get? farmer-balances { farmer: farmer })
    existing
      (map-set farmer-balances
        { farmer: farmer }
        {
          balance: (+ (get balance existing) amount),
          total-received: (+ (get total-received existing) amount)
        }
      )
    (map-set farmer-balances
      { farmer: farmer }
      { balance: amount, total-received: amount }
    )
  )
)
