;; title: agronomic-calendar
;; version: 1.0.0
;; summary: Manages crop-specific sowing requirements and deadlines
;; description: Tracks planting windows, cultivar flexibility, and agronomic best practices

;; constants and error codes
(define-constant ERR-NOT-ADMIN (err u200))
(define-constant ERR-CROP-NOT-FOUND (err u201))
(define-constant ERR-CULTIVAR-NOT-FOUND (err u202))
(define-constant ERR-INVALID-DATE (err u203))
(define-constant ERR-INVALID-FLEXIBILITY (err u204))
(define-constant ERR-REGION-NOT-FOUND (err u205))
(define-constant ERR-DEADLINE-PASSED (err u206))
(define-constant ERR-ADMIN-ALREADY-SET (err u207))
(define-constant ERR-CROP-ALREADY-EXISTS (err u208))

;; Timing constants (days from ideal sowing date)
(define-constant EARLY-WINDOW-START u15)
(define-constant LATE-WINDOW-END u15)
(define-constant CRITICAL-DELAY-THRESHOLD u10)

;; data vars
(define-data-var admin (optional principal) none)
(define-data-var total-crops uint u0)
(define-data-var total-cultivars uint u0)
(define-data-var total-regions uint u0)
(define-data-var current-season-id uint u0)

;; data maps

;; Crop master data
(define-map crops
  { crop-id: uint }
  {
    name: (string-ascii 50),
    scientific-name: (string-ascii 100),
    typical-duration-days: uint,
    water-requirement: (string-ascii 20),
    active: bool
  }
)

;; Cultivar (variety) data
(define-map cultivars
  { cultivar-id: uint }
  {
    crop-id: uint,
    name: (string-ascii 50),
    maturity-days: uint,
    drought-tolerance: uint,
    flexibility-days: uint,
    active: bool
  }
)

;; Regional sowing calendars
(define-map regional-calendars
  { region-id: uint, crop-id: uint }
  {
    region-name: (string-ascii 50),
    ideal-sowing-start: uint,
    ideal-sowing-end: uint,
    absolute-deadline: uint,
    monsoon-dependent: bool
  }
)

;; Season-specific sowing windows
(define-map sowing-windows
  { season-id: uint, region-id: uint, crop-id: uint }
  {
    window-start: uint,
    window-end: uint,
    deadline: uint,
    flexibility-buffer: uint,
    status: (string-ascii 20)
  }
)

;; Farmer sowing registrations
(define-map sowing-registrations
  { registration-id: uint }
  {
    farmer: principal,
    crop-id: uint,
    cultivar-id: uint,
    region-id: uint,
    planned-date: uint,
    actual-date: uint,
    status: (string-ascii 20),
    registered-at: uint
  }
)

;; Cultivar recommendations by region
(define-map cultivar-recommendations
  { region-id: uint, crop-id: uint, cultivar-id: uint }
  {
    suitability-score: uint,
    yield-potential: uint,
    risk-level: (string-ascii 20)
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

;; Register a new crop
(define-public (register-crop
  (crop-id uint)
  (name (string-ascii 50))
  (scientific-name (string-ascii 100))
  (duration uint)
  (water-req (string-ascii 20))
)
  (begin
    (try! (require-admin))
    (asserts! (is-none (map-get? crops { crop-id: crop-id })) ERR-CROP-ALREADY-EXISTS)

    (map-set crops
      { crop-id: crop-id }
      {
        name: name,
        scientific-name: scientific-name,
        typical-duration-days: duration,
        water-requirement: water-req,
        active: true
      }
    )

    (var-set total-crops (+ (var-get total-crops) u1))
    (ok true)
  )
)

;; Register a cultivar (variety)
(define-public (register-cultivar
  (cultivar-id uint)
  (crop-id uint)
  (name (string-ascii 50))
  (maturity uint)
  (drought-tol uint)
  (flex-days uint)
)
  (let
    (
      (crop (unwrap! (map-get? crops { crop-id: crop-id }) ERR-CROP-NOT-FOUND))
    )
    (try! (require-admin))
    (asserts! (<= drought-tol u10) ERR-INVALID-FLEXIBILITY)

    (map-set cultivars
      { cultivar-id: cultivar-id }
      {
        crop-id: crop-id,
        name: name,
        maturity-days: maturity,
        drought-tolerance: drought-tol,
        flexibility-days: flex-days,
        active: true
      }
    )

    (var-set total-cultivars (+ (var-get total-cultivars) u1))
    (ok true)
  )
)

;; Set regional calendar for a crop
(define-public (set-regional-calendar
  (region-id uint)
  (crop-id uint)
  (region-name (string-ascii 50))
  (ideal-start uint)
  (ideal-end uint)
  (deadline uint)
  (monsoon-dep bool)
)
  (let
    (
      (crop (unwrap! (map-get? crops { crop-id: crop-id }) ERR-CROP-NOT-FOUND))
    )
    (try! (require-admin))
    (asserts! (and (> ideal-start u0) (> ideal-end ideal-start) (> deadline ideal-end)) ERR-INVALID-DATE)

    (map-set regional-calendars
      { region-id: region-id, crop-id: crop-id }
      {
        region-name: region-name,
        ideal-sowing-start: ideal-start,
        ideal-sowing-end: ideal-end,
        absolute-deadline: deadline,
        monsoon-dependent: monsoon-dep
      }
    )

    (ok true)
  )
)

;; Create sowing window for a season
(define-public (create-sowing-window
  (season-id uint)
  (region-id uint)
  (crop-id uint)
  (window-start uint)
  (window-end uint)
  (deadline uint)
  (flex-buffer uint)
)
  (begin
    (try! (require-admin))
    (asserts! (and (> window-start u0) (> window-end window-start) (>= deadline window-end)) ERR-INVALID-DATE)

    (map-set sowing-windows
      { season-id: season-id, region-id: region-id, crop-id: crop-id }
      {
        window-start: window-start,
        window-end: window-end,
        deadline: deadline,
        flexibility-buffer: flex-buffer,
        status: "active"
      }
    )

    (ok true)
  )
)

;; Register farmer's sowing plan
(define-public (register-sowing-plan
  (registration-id uint)
  (crop-id uint)
  (cultivar-id uint)
  (region-id uint)
  (planned-date uint)
)
  (let
    (
      (crop (unwrap! (map-get? crops { crop-id: crop-id }) ERR-CROP-NOT-FOUND))
      (cultivar (unwrap! (map-get? cultivars { cultivar-id: cultivar-id }) ERR-CULTIVAR-NOT-FOUND))
    )
    (asserts! (> planned-date u0) ERR-INVALID-DATE)

    (map-set sowing-registrations
      { registration-id: registration-id }
      {
        farmer: tx-sender,
        crop-id: crop-id,
        cultivar-id: cultivar-id,
        region-id: region-id,
        planned-date: planned-date,
        actual-date: u0,
        status: "planned",
        registered-at: stacks-block-height
      }
    )

    (ok true)
  )
)

;; Update actual sowing date
(define-public (update-actual-sowing (registration-id uint) (actual-date uint))
  (let
    (
      (registration (unwrap! (map-get? sowing-registrations { registration-id: registration-id }) ERR-CROP-NOT-FOUND))
    )
    (asserts! (is-eq (get farmer registration) tx-sender) ERR-NOT-ADMIN)
    (asserts! (> actual-date u0) ERR-INVALID-DATE)

    (ok (map-set sowing-registrations
      { registration-id: registration-id }
      (merge registration {
        actual-date: actual-date,
        status: "completed"
      })
    ))
  )
)

;; Add cultivar recommendation
(define-public (add-cultivar-recommendation
  (region-id uint)
  (crop-id uint)
  (cultivar-id uint)
  (suitability uint)
  (yield-pot uint)
  (risk (string-ascii 20))
)
  (let
    (
      (cultivar (unwrap! (map-get? cultivars { cultivar-id: cultivar-id }) ERR-CULTIVAR-NOT-FOUND))
    )
    (try! (require-admin))
    (asserts! (<= suitability u100) ERR-INVALID-FLEXIBILITY)

    (ok (map-set cultivar-recommendations
      { region-id: region-id, crop-id: crop-id, cultivar-id: cultivar-id }
      {
        suitability-score: suitability,
        yield-potential: yield-pot,
        risk-level: risk
      }
    ))
  )
)

;; Close sowing window
(define-public (close-sowing-window (season-id uint) (region-id uint) (crop-id uint))
  (let
    (
      (window (unwrap! (map-get? sowing-windows { season-id: season-id, region-id: region-id, crop-id: crop-id }) ERR-REGION-NOT-FOUND))
    )
    (try! (require-admin))

    (ok (map-set sowing-windows
      { season-id: season-id, region-id: region-id, crop-id: crop-id }
      (merge window { status: "closed" })
    ))
  )
)

;; read only functions

;; Get crop data
(define-read-only (get-crop-data (crop-id uint))
  (map-get? crops { crop-id: crop-id })
)

;; Get cultivar data
(define-read-only (get-cultivar-data (cultivar-id uint))
  (map-get? cultivars { cultivar-id: cultivar-id })
)

;; Get regional calendar
(define-read-only (get-regional-calendar (region-id uint) (crop-id uint))
  (map-get? regional-calendars { region-id: region-id, crop-id: crop-id })
)

;; Get sowing window
(define-read-only (get-sowing-window (season-id uint) (region-id uint) (crop-id uint))
  (map-get? sowing-windows { season-id: season-id, region-id: region-id, crop-id: crop-id })
)

;; Get sowing registration
(define-read-only (get-sowing-registration (registration-id uint))
  (map-get? sowing-registrations { registration-id: registration-id })
)

;; Get cultivar recommendation
(define-read-only (get-cultivar-recommendation (region-id uint) (crop-id uint) (cultivar-id uint))
  (map-get? cultivar-recommendations { region-id: region-id, crop-id: crop-id, cultivar-id: cultivar-id })
)

;; Check if deadline has passed
(define-read-only (is-deadline-passed (season-id uint) (region-id uint) (crop-id uint) (current-date uint))
  (match (map-get? sowing-windows { season-id: season-id, region-id: region-id, crop-id: crop-id })
    window (> current-date (get deadline window))
    false
  )
)

;; Calculate sowing delay
(define-read-only (calculate-sowing-delay (registration-id uint))
  (match (map-get? sowing-registrations { registration-id: registration-id })
    registration
      (let
        (
          (planned (get planned-date registration))
          (actual (get actual-date registration))
        )
        (if (> actual planned)
          (some (- actual planned))
          (some u0)
        )
      )
    none
  )
)

;; Check if within sowing window
(define-read-only (is-within-sowing-window (season-id uint) (region-id uint) (crop-id uint) (date uint))
  (match (map-get? sowing-windows { season-id: season-id, region-id: region-id, crop-id: crop-id })
    window
      (and
        (>= date (get window-start window))
        (<= date (get window-end window))
      )
    false
  )
)

;; Get statistics
(define-read-only (get-system-stats)
  {
    total-crops: (var-get total-crops),
    total-cultivars: (var-get total-cultivars),
    total-regions: (var-get total-regions),
    current-season: (var-get current-season-id)
  }
)

;; private functions

;; Calculate flexibility score
(define-private (calculate-flexibility-score (cultivar-id uint))
  (match (map-get? cultivars { cultivar-id: cultivar-id })
    cultivar (get flexibility-days cultivar)
    u0
  )
)
