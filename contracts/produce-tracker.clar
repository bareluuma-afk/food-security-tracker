;; Food Security Tracker - Produce Monitoring System
;; Tracks agricultural produce from farm to storage to market

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-quality (err u105))
(define-constant err-invalid-quantity (err u106))
(define-constant err-invalid-handler (err u107))
(define-constant err-already-verified (err u108))
(define-constant err-not-inspector (err u109))
(define-constant err-batch-sealed (err u110))

;; Status codes
(define-constant status-harvested u1)
(define-constant status-in-transit-storage u2)
(define-constant status-in-storage u3)
(define-constant status-in-transit-market u4)
(define-constant status-at-market u5)
(define-constant status-sold u6)
(define-constant status-spoiled u7)

;; Quality grades
(define-constant quality-premium u5)
(define-constant quality-grade-a u4)
(define-constant quality-grade-b u3)
(define-constant quality-grade-c u2)
(define-constant quality-rejected u1)

;; Data Variables
(define-data-var batch-counter uint u0)
(define-data-var inspector-counter uint u0)

;; Data Maps
(define-map produce-batches
  { batch-id: uint }
  {
    farmer: principal,
    product-type: (string-ascii 50),
    quantity-kg: uint,
    harvest-date: uint,
    quality-grade: uint,
    current-status: uint,
    current-handler: principal,
    current-location: (string-ascii 100),
    storage-entry-time: uint,
    storage-exit-time: uint,
    market-entry-time: uint,
    temperature-celsius: int,
    is-verified: bool,
    verified-by: (optional principal),
    verification-date: uint,
    notes: (string-ascii 200),
    is-sealed: bool
  }
)

(define-map batch-movement-history
  { batch-id: uint, movement-id: uint }
  {
    from-location: (string-ascii 100),
    to-location: (string-ascii 100),
    handler: principal,
    timestamp: uint,
    status-change: uint,
    quality-at-move: uint
  }
)

(define-map batch-movement-counter
  { batch-id: uint }
  { count: uint }
)

(define-map farmer-registry
  { farmer: principal }
  {
    farm-name: (string-ascii 100),
    location: (string-ascii 100),
    registration-date: uint,
    total-batches: uint,
    is-active: bool
  }
)

(define-map storage-facilities
  { facility-id: uint }
  {
    operator: principal,
    name: (string-ascii 100),
    location: (string-ascii 100),
    capacity-kg: uint,
    current-stock-kg: uint,
    temperature-controlled: bool,
    is-certified: bool
  }
)

(define-map facility-counter
  { key: (string-ascii 10) }
  { value: uint }
)

(define-map market-locations
  { market-id: uint }
  {
    vendor: principal,
    name: (string-ascii 100),
    location: (string-ascii 100),
    is-active: bool
  }
)

(define-map authorized-inspectors
  { inspector: principal }
  {
    name: (string-ascii 100),
    certification-number: (string-ascii 50),
    authorized-date: uint,
    is-active: bool,
    inspections-completed: uint
  }
)

(define-map quality-reports
  { batch-id: uint, report-id: uint }
  {
    inspector: principal,
    quality-grade: uint,
    temperature: int,
    condition-notes: (string-ascii 200),
    passed: bool,
    timestamp: uint
  }
)

(define-map quality-report-counter
  { batch-id: uint }
  { count: uint }
)

;; Private Functions
(define-private (is-valid-quality (grade uint))
  (and (>= grade quality-rejected) (<= grade quality-premium))
)

(define-private (is-valid-status (status uint))
  (and (>= status status-harvested) (<= status status-spoiled))
)

;; Public Functions

;; Register a new farmer
(define-public (register-farmer (farm-name (string-ascii 100)) (location (string-ascii 100)))
  (let
    (
      (farmer tx-sender)
    )
    (asserts! (is-none (map-get? farmer-registry { farmer: farmer })) err-already-exists)
    (ok (map-set farmer-registry
      { farmer: farmer }
      {
        farm-name: farm-name,
        location: location,
        registration-date: burn-block-height,
        total-batches: u0,
        is-active: true
      }
    ))
  )
)

;; Register a storage facility
(define-public (register-storage-facility 
  (name (string-ascii 100)) 
  (location (string-ascii 100)) 
  (capacity-kg uint)
  (temperature-controlled bool))
  (let
    (
      (current-count (default-to u0 (get value (map-get? facility-counter { key: "storage" }))))
      (new-id (+ current-count u1))
    )
    (map-set facility-counter { key: "storage" } { value: new-id })
    (ok (map-set storage-facilities
      { facility-id: new-id }
      {
        operator: tx-sender,
        name: name,
        location: location,
        capacity-kg: capacity-kg,
        current-stock-kg: u0,
        temperature-controlled: temperature-controlled,
        is-certified: false
      }
    ))
  )
)

;; Register a market location
(define-public (register-market (name (string-ascii 100)) (location (string-ascii 100)))
  (let
    (
      (current-count (default-to u0 (get value (map-get? facility-counter { key: "market" }))))
      (new-id (+ current-count u1))
    )
    (map-set facility-counter { key: "market" } { value: new-id })
    (ok (map-set market-locations
      { market-id: new-id }
      {
        vendor: tx-sender,
        name: name,
        location: location,
        is-active: true
      }
    ))
  )
)

;; Authorize an inspector
(define-public (authorize-inspector 
  (inspector principal) 
  (name (string-ascii 100)) 
  (cert-number (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-inspectors
      { inspector: inspector }
      {
        name: name,
        certification-number: cert-number,
        authorized-date: burn-block-height,
        is-active: true,
        inspections-completed: u0
      }
    ))
  )
)

;; Register a new produce batch
(define-public (register-produce-batch
  (product-type (string-ascii 50))
  (quantity-kg uint)
  (quality-grade uint)
  (location (string-ascii 100))
  (temperature int)
  (notes (string-ascii 200)))
  (let
    (
      (farmer tx-sender)
      (new-batch-id (+ (var-get batch-counter) u1))
      (farmer-data (map-get? farmer-registry { farmer: farmer }))
    )
    (asserts! (is-some farmer-data) err-unauthorized)
    (asserts! (> quantity-kg u0) err-invalid-quantity)
    (asserts! (is-valid-quality quality-grade) err-invalid-quality)
    
    (var-set batch-counter new-batch-id)
    
    (map-set produce-batches
      { batch-id: new-batch-id }
      {
        farmer: farmer,
        product-type: product-type,
        quantity-kg: quantity-kg,
        harvest-date: burn-block-height,
        quality-grade: quality-grade,
        current-status: status-harvested,
        current-handler: farmer,
        current-location: location,
        storage-entry-time: u0,
        storage-exit-time: u0,
        market-entry-time: u0,
        temperature-celsius: temperature,
        is-verified: false,
        verified-by: none,
        verification-date: u0,
        notes: notes,
        is-sealed: false
      }
    )
    
    (map-set batch-movement-counter { batch-id: new-batch-id } { count: u0 })
    (map-set quality-report-counter { batch-id: new-batch-id } { count: u0 })
    
    (match farmer-data
      farmer-info (map-set farmer-registry
        { farmer: farmer }
        (merge farmer-info { total-batches: (+ (get total-batches farmer-info) u1) })
      )
      false
    )
    
    (ok new-batch-id)
  )
)

;; Move produce to storage
(define-public (transfer-to-storage 
  (batch-id uint) 
  (storage-location (string-ascii 100))
  (temperature int))
  (let
    (
      (batch (unwrap! (map-get? produce-batches { batch-id: batch-id }) err-not-found))
      (movement-count (default-to u0 (get count (map-get? batch-movement-counter { batch-id: batch-id }))))
      (new-movement-id (+ movement-count u1))
    )
    (asserts! (is-eq (get farmer batch) tx-sender) err-unauthorized)
    (asserts! (not (get is-sealed batch)) err-batch-sealed)
    (asserts! (is-eq (get current-status batch) status-harvested) err-invalid-status)
    
    (map-set batch-movement-history
      { batch-id: batch-id, movement-id: new-movement-id }
      {
        from-location: (get current-location batch),
        to-location: storage-location,
        handler: tx-sender,
        timestamp: burn-block-height,
        status-change: status-in-transit-storage,
        quality-at-move: (get quality-grade batch)
      }
    )
    
    (map-set batch-movement-counter { batch-id: batch-id } { count: new-movement-id })
    
    (ok (map-set produce-batches
      { batch-id: batch-id }
      (merge batch {
        current-status: status-in-transit-storage,
        current-location: storage-location,
        temperature-celsius: temperature
      })
    ))
  )
)

;; Confirm arrival at storage
(define-public (confirm-storage-arrival (batch-id uint))
  (let
    (
      (batch (unwrap! (map-get? produce-batches { batch-id: batch-id }) err-not-found))
    )
    (asserts! (not (get is-sealed batch)) err-batch-sealed)
    (asserts! (is-eq (get current-status batch) status-in-transit-storage) err-invalid-status)
    
    (ok (map-set produce-batches
      { batch-id: batch-id }
      (merge batch {
        current-status: status-in-storage,
        current-handler: tx-sender,
        storage-entry-time: burn-block-height
      })
    ))
  )
)

;; Transfer produce to market
(define-public (transfer-to-market 
  (batch-id uint) 
  (market-location (string-ascii 100)))
  (let
    (
      (batch (unwrap! (map-get? produce-batches { batch-id: batch-id }) err-not-found))
      (movement-count (default-to u0 (get count (map-get? batch-movement-counter { batch-id: batch-id }))))
      (new-movement-id (+ movement-count u1))
    )
    (asserts! (not (get is-sealed batch)) err-batch-sealed)
    (asserts! (is-eq (get current-status batch) status-in-storage) err-invalid-status)
    
    (map-set batch-movement-history
      { batch-id: batch-id, movement-id: new-movement-id }
      {
        from-location: (get current-location batch),
        to-location: market-location,
        handler: tx-sender,
        timestamp: burn-block-height,
        status-change: status-in-transit-market,
        quality-at-move: (get quality-grade batch)
      }
    )
    
    (map-set batch-movement-counter { batch-id: batch-id } { count: new-movement-id })
    
    (ok (map-set produce-batches
      { batch-id: batch-id }
      (merge batch {
        current-status: status-in-transit-market,
        current-location: market-location,
        storage-exit-time: burn-block-height
      })
    ))
  )
)

;; Confirm arrival at market
(define-public (confirm-market-arrival (batch-id uint))
  (let
    (
      (batch (unwrap! (map-get? produce-batches { batch-id: batch-id }) err-not-found))
    )
    (asserts! (not (get is-sealed batch)) err-batch-sealed)
    (asserts! (is-eq (get current-status batch) status-in-transit-market) err-invalid-status)
    
    (ok (map-set produce-batches
      { batch-id: batch-id }
      (merge batch {
        current-status: status-at-market,
        current-handler: tx-sender,
        market-entry-time: burn-block-height
      })
    ))
  )
)

;; Mark produce as sold
(define-public (mark-as-sold (batch-id uint))
  (let
    (
      (batch (unwrap! (map-get? produce-batches { batch-id: batch-id }) err-not-found))
    )
    (asserts! (is-eq (get current-handler batch) tx-sender) err-unauthorized)
    (asserts! (not (get is-sealed batch)) err-batch-sealed)
    (asserts! (is-eq (get current-status batch) status-at-market) err-invalid-status)
    
    (ok (map-set produce-batches
      { batch-id: batch-id }
      (merge batch {
        current-status: status-sold,
        is-sealed: true
      })
    ))
  )
)

;; Mark produce as spoiled
(define-public (mark-as-spoiled (batch-id uint) (reason (string-ascii 200)))
  (let
    (
      (batch (unwrap! (map-get? produce-batches { batch-id: batch-id }) err-not-found))
    )
    (asserts! (or 
      (is-eq (get current-handler batch) tx-sender)
      (is-eq (get farmer batch) tx-sender)
    ) err-unauthorized)
    (asserts! (not (get is-sealed batch)) err-batch-sealed)
    
    (ok (map-set produce-batches
      { batch-id: batch-id }
      (merge batch {
        current-status: status-spoiled,
        notes: reason,
        is-sealed: true
      })
    ))
  )
)

;; Inspector verification
(define-public (verify-batch 
  (batch-id uint) 
  (quality-assessment uint)
  (temperature int)
  (condition-notes (string-ascii 200))
  (passed bool))
  (let
    (
      (batch (unwrap! (map-get? produce-batches { batch-id: batch-id }) err-not-found))
      (inspector-data (unwrap! (map-get? authorized-inspectors { inspector: tx-sender }) err-not-inspector))
      (report-count (default-to u0 (get count (map-get? quality-report-counter { batch-id: batch-id }))))
      (new-report-id (+ report-count u1))
    )
    (asserts! (get is-active inspector-data) err-not-inspector)
    (asserts! (not (get is-sealed batch)) err-batch-sealed)
    (asserts! (is-valid-quality quality-assessment) err-invalid-quality)
    
    (map-set quality-reports
      { batch-id: batch-id, report-id: new-report-id }
      {
        inspector: tx-sender,
        quality-grade: quality-assessment,
        temperature: temperature,
        condition-notes: condition-notes,
        passed: passed,
        timestamp: burn-block-height
      }
    )
    
    (map-set quality-report-counter { batch-id: batch-id } { count: new-report-id })
    
    (map-set authorized-inspectors
      { inspector: tx-sender }
      (merge inspector-data { inspections-completed: (+ (get inspections-completed inspector-data) u1) })
    )
    
    (ok (map-set produce-batches
      { batch-id: batch-id }
      (merge batch {
        is-verified: true,
        verified-by: (some tx-sender),
        verification-date: burn-block-height,
        quality-grade: quality-assessment,
        temperature-celsius: temperature
      })
    ))
  )
)

;; Update temperature reading
(define-public (update-temperature (batch-id uint) (temperature int))
  (let
    (
      (batch (unwrap! (map-get? produce-batches { batch-id: batch-id }) err-not-found))
    )
    (asserts! (is-eq (get current-handler batch) tx-sender) err-unauthorized)
    (asserts! (not (get is-sealed batch)) err-batch-sealed)
    
    (ok (map-set produce-batches
      { batch-id: batch-id }
      (merge batch { temperature-celsius: temperature })
    ))
  )
)

;; Read-only functions

(define-read-only (get-batch-info (batch-id uint))
  (map-get? produce-batches { batch-id: batch-id })
)

(define-read-only (get-batch-movement (batch-id uint) (movement-id uint))
  (map-get? batch-movement-history { batch-id: batch-id, movement-id: movement-id })
)

(define-read-only (get-movement-count (batch-id uint))
  (default-to u0 (get count (map-get? batch-movement-counter { batch-id: batch-id })))
)

(define-read-only (get-farmer-info (farmer principal))
  (map-get? farmer-registry { farmer: farmer })
)

(define-read-only (get-storage-facility (facility-id uint))
  (map-get? storage-facilities { facility-id: facility-id })
)

(define-read-only (get-market-location (market-id uint))
  (map-get? market-locations { market-id: market-id })
)

(define-read-only (get-inspector-info (inspector principal))
  (map-get? authorized-inspectors { inspector: inspector })
)

(define-read-only (get-quality-report (batch-id uint) (report-id uint))
  (map-get? quality-reports { batch-id: batch-id, report-id: report-id })
)

(define-read-only (get-quality-report-count (batch-id uint))
  (default-to u0 (get count (map-get? quality-report-counter { batch-id: batch-id })))
)

(define-read-only (get-total-batches)
  (var-get batch-counter)
)

(define-read-only (is-batch-verified (batch-id uint))
  (match (map-get? produce-batches { batch-id: batch-id })
    batch (ok (get is-verified batch))
    err-not-found
  )
)

(define-read-only (get-batch-status (batch-id uint))
  (match (map-get? produce-batches { batch-id: batch-id })
    batch (ok (get current-status batch))
    err-not-found
  )
)

(define-read-only (get-contract-owner)
  (ok contract-owner)
)

;; title: produce-tracker
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

