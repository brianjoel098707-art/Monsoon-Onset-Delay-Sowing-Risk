;; title: onset-oracle
;; version: 1.0.0
;; summary: Monitors meteorological indicators for monsoon onset determination
;; description: Tracks rainfall patterns, MJO/ENSO signals, and regional weather data

;; constants and error codes
(define-constant ERR-NOT-ADMIN (err u100))
(define-constant ERR-INVALID-RAINFALL (err u101))
(define-constant ERR-INVALID-MJO-PHASE (err u102))
(define-constant ERR-INVALID-ENSO-INDEX (err u103))
(define-constant ERR-STATION-NOT-FOUND (err u104))
(define-constant ERR-ONSET-ALREADY-DECLARED (err u105))
(define-constant ERR-INVALID-DATE (err u106))
(define-constant ERR-ADMIN-ALREADY-SET (err u107))

;; Rainfall thresholds (in mm)
(define-constant MINIMUM-ONSET-RAINFALL u50)
(define-constant CRITICAL-RAINFALL-THRESHOLD u100)

;; MJO phases (1-8 represent different phases)
(define-constant FAVORABLE-MJO-PHASE-START u2)
(define-constant FAVORABLE-MJO-PHASE-END u4)

;; ENSO index ranges (-2.5 to +2.5, scaled by 10 for integer math)
(define-constant ENSO-NEUTRAL-MIN -5)  ;; int
(define-constant ENSO-NEUTRAL-MAX 5)   ;; int

;; data vars
(define-data-var admin (optional principal) none)
(define-data-var monsoon-onset-declared bool false)
(define-data-var onset-date uint u0)
(define-data-var total-stations uint u0)
(define-data-var current-mjo-phase uint u0)
(define-data-var current-enso-index int 0)
(define-data-var onset-confidence-score uint u0)

;; data maps
;; Weather station data tracking
(define-map weather-stations
  { station-id: uint }
  {
    region: (string-ascii 50),
    latitude: int,
    longitude: int,
    active: bool,
    cumulative-rainfall: uint,
    last-update: uint
  }
)

;; Daily rainfall records
(define-map daily-rainfall
  { station-id: uint, date: uint }
  { rainfall: uint, recorded-at: uint }
)

;; MJO phase history
(define-map mjo-history
  { date: uint }
  { phase: uint, amplitude: uint }
)

;; ENSO index history
(define-map enso-history
  { date: uint }
  { index: int, category: (string-ascii 20) }
)

;; Onset validation records
(define-map onset-validations
  { validation-id: uint }
  {
    date: uint,
    rainfall-met: bool,
    mjo-favorable: bool,
    enso-favorable: bool,
    confidence: uint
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

;; Register a new weather station
(define-public (register-station (station-id uint) (region (string-ascii 50)) (lat int) (lon int))
  (begin
    (try! (require-admin))
    (map-set weather-stations
      { station-id: station-id }
      {
        region: region,
        latitude: lat,
        longitude: lon,
        active: true,
        cumulative-rainfall: u0,
        last-update: stacks-block-height
      }
    )
    (var-set total-stations (+ (var-get total-stations) u1))
    (ok true)
  )
)

;; Update rainfall data for a station
(define-public (update-rainfall (station-id uint) (date uint) (rainfall uint))
  (let
    (
      (station (unwrap! (map-get? weather-stations { station-id: station-id }) ERR-STATION-NOT-FOUND))
      (current-cumulative (get cumulative-rainfall station))
    )
    (try! (require-admin))
    (asserts! (> rainfall u0) ERR-INVALID-RAINFALL)
    (asserts! (> date u0) ERR-INVALID-DATE)

    ;; Update daily rainfall record
    (map-set daily-rainfall
      { station-id: station-id, date: date }
      { rainfall: rainfall, recorded-at: stacks-block-height }
    )

    ;; Update station cumulative rainfall
    (map-set weather-stations
      { station-id: station-id }
      (merge station {
        cumulative-rainfall: (+ current-cumulative rainfall),
        last-update: stacks-block-height
      })
    )

    (ok true)
  )
)

;; Update MJO phase data
(define-public (update-mjo-phase (date uint) (phase uint) (amplitude uint))
  (begin
    (try! (require-admin))
    (asserts! (and (>= phase u1) (<= phase u8)) ERR-INVALID-MJO-PHASE)
    (asserts! (> date u0) ERR-INVALID-DATE)

    (map-set mjo-history
      { date: date }
      { phase: phase, amplitude: amplitude }
    )

    (var-set current-mjo-phase phase)
    (ok true)
  )
)

;; Update ENSO index
(define-public (update-enso-index (date uint) (index int) (category (string-ascii 20)))
  (begin
    (try! (require-admin))
    (asserts! (and (>= index -25) (<= index 25)) ERR-INVALID-ENSO-INDEX)
    (asserts! (> date u0) ERR-INVALID-DATE)

    (map-set enso-history
      { date: date }
      { index: index, category: category }
    )

    (var-set current-enso-index index)
    (ok true)
  )
)

;; Declare monsoon onset
(define-public (declare-onset (date uint) (validation-id uint))
  (let
    (
      (rainfall-met (is-rainfall-threshold-met))
      (mjo-favorable (is-mjo-favorable))
      (enso-favorable (is-enso-favorable))
      (confidence (calculate-confidence rainfall-met mjo-favorable enso-favorable))
    )
    (try! (require-admin))
    (asserts! (not (var-get monsoon-onset-declared)) ERR-ONSET-ALREADY-DECLARED)
    (asserts! (> date u0) ERR-INVALID-DATE)

    ;; Store validation record
    (map-set onset-validations
      { validation-id: validation-id }
      {
        date: date,
        rainfall-met: rainfall-met,
        mjo-favorable: mjo-favorable,
        enso-favorable: enso-favorable,
        confidence: confidence
      }
    )

    (var-set monsoon-onset-declared true)
    (var-set onset-date date)
    (var-set onset-confidence-score confidence)

    (ok true)
  )
)

;; Deactivate a weather station
(define-public (deactivate-station (station-id uint))
  (let
    (
      (station (unwrap! (map-get? weather-stations { station-id: station-id }) ERR-STATION-NOT-FOUND))
    )
    (try! (require-admin))

    (ok (map-set weather-stations
      { station-id: station-id }
      (merge station { active: false })
    ))
  )
)

;; read only functions

;; Get weather station data
(define-read-only (get-station-data (station-id uint))
  (map-get? weather-stations { station-id: station-id })
)

;; Get daily rainfall for a station
(define-read-only (get-daily-rainfall (station-id uint) (date uint))
  (map-get? daily-rainfall { station-id: station-id, date: date })
)

;; Get MJO phase for a date
(define-read-only (get-mjo-data (date uint))
  (map-get? mjo-history { date: date })
)

;; Get ENSO index for a date
(define-read-only (get-enso-data (date uint))
  (map-get? enso-history { date: date })
)

;; Get onset status
(define-read-only (get-onset-status)
  {
    declared: (var-get monsoon-onset-declared),
    date: (var-get onset-date),
    confidence: (var-get onset-confidence-score)
  }
)

;; Get validation record
(define-read-only (get-validation-record (validation-id uint))
  (map-get? onset-validations { validation-id: validation-id })
)

;; Check if rainfall threshold is met
(define-read-only (is-rainfall-threshold-met)
  (>= (get-average-rainfall) MINIMUM-ONSET-RAINFALL)
)

;; Check if MJO is in favorable phase
(define-read-only (is-mjo-favorable)
  (let
    (
      (current-phase (var-get current-mjo-phase))
    )
    (and
      (>= current-phase FAVORABLE-MJO-PHASE-START)
      (<= current-phase FAVORABLE-MJO-PHASE-END)
    )
  )
)

;; Check if ENSO is favorable (neutral or weak)
(define-read-only (is-enso-favorable)
  (let
    (
      (current-index (var-get current-enso-index))
    )
    (and
      (>= current-index ENSO-NEUTRAL-MIN)
      (<= current-index ENSO-NEUTRAL-MAX)
    )
  )
)

;; private functions

;; Calculate average rainfall across active stations
(define-private (get-average-rainfall)
  ;; Simplified: returns a placeholder value
  ;; In production, would iterate through all active stations
  u75
)

;; Calculate confidence score based on multiple factors
(define-private (calculate-confidence (rainfall-ok bool) (mjo-ok bool) (enso-ok bool))
  (let
    (
      (rainfall-score (if rainfall-ok u40 u0))
      (mjo-score (if mjo-ok u30 u0))
      (enso-score (if enso-ok u30 u0))
    )
    (+ (+ rainfall-score mjo-score) enso-score)
  )
)
