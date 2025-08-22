;; Financial Fraud Investigation Asset Tracing Contract
;; Manages asset discovery, tracking, and recovery coordination

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-ASSET-NOT-FOUND (err u201))
(define-constant ERR-INVALID-STATUS (err u202))
(define-constant ERR-INVALID-TYPE (err u203))
(define-constant ERR-ALREADY-EXISTS (err u204))
(define-constant ERR-INVALID-INPUT (err u205))
(define-constant ERR-ASSET-FROZEN (err u206))
(define-constant ERR-INSUFFICIENT-PERMISSIONS (err u207))

;; Data Variables
(define-data-var next-asset-id uint u1)
(define-data-var contract-active bool true)
(define-data-var total-assets-value uint u0)
(define-data-var total-recovered-value uint u0)

;; Data Maps
(define-map assets
  { asset-id: uint }
  {
    case-id: uint,
    asset-type: (string-ascii 30),
    identifier: (string-ascii 100),
    description: (string-ascii 300),
    estimated-value: uint,
    current-location: (string-ascii 100),
    status: (string-ascii 20),
    recovery-potential: (string-ascii 10),
    is-frozen: bool,
    discovered-by: principal,
    discovered-at: uint,
    updated-at: uint,
    is-active: bool
  }
)

(define-map asset-locations
  { asset-id: uint, location-id: uint }
  {
    location: (string-ascii 100),
    location-type: (string-ascii 30),
    coordinates: (optional (string-ascii 50)),
    jurisdiction: (string-ascii 50),
    verified: bool,
    timestamp: uint,
    updated-by: principal,
    notes: (string-ascii 200)
  }
)

(define-map asset-location-counter
  { asset-id: uint }
  { count: uint }
)

(define-map asset-custody-chain
  { asset-id: uint, custody-id: uint }
  {
    custodian: (string-ascii 100),
    custodian-type: (string-ascii 30),
    custody-start: uint,
    custody-end: (optional uint),
    transfer-reason: (string-ascii 100),
    authorized-by: principal,
    documentation: (string-ascii 200),
    is-current: bool
  }
)

(define-map asset-custody-counter
  { asset-id: uint }
  { count: uint }
)

(define-map freeze-orders
  { asset-id: uint }
  {
    ordered-by: principal,
    order-date: uint,
    court-order: (optional (string-ascii 100)),
    reason: (string-ascii 200),
    jurisdiction: (string-ascii 50),
    expiry-date: (optional uint),
    is-active: bool
  }
)

(define-map recovery-attempts
  { asset-id: uint, attempt-id: uint }
  {
    attempt-date: uint,
    method: (string-ascii 50),
    status: (string-ascii 20),
    amount-recovered: uint,
    costs-incurred: uint,
    notes: (string-ascii 300),
    handled-by: principal
  }
)

(define-map recovery-attempt-counter
  { asset-id: uint }
  { count: uint }
)

(define-map user-permissions
  { user: principal }
  {
    can-register: bool,
    can-update: bool,
    can-freeze: bool,
    can-recover: bool,
    role: (string-ascii 20)
  }
)

;; Authorization Functions
(define-private (is-contract-owner (user principal))
  (is-eq user CONTRACT-OWNER)
)

(define-private (has-permission (user principal) (permission (string-ascii 20)))
  (match (map-get? user-permissions { user: user })
    perms
    (if (is-eq permission "register")
      (get can-register perms)
      (if (is-eq permission "update")
        (get can-update perms)
        (if (is-eq permission "freeze")
          (get can-freeze perms)
          (get can-recover perms)
        )
      )
    )
    false
  )
)

(define-private (can-access-asset (user principal) (asset-id uint))
  (or
    (is-contract-owner user)
    (has-permission user "update")
    (match (map-get? assets { asset-id: asset-id })
      asset-data (is-eq (get discovered-by asset-data) user)
      false
    )
  )
)

;; Validation Functions
(define-private (is-valid-asset-type (asset-type (string-ascii 30)))
  (or
    (is-eq asset-type "cryptocurrency")
    (is-eq asset-type "bank-account")
    (is-eq asset-type "real-estate")
    (is-eq asset-type "securities")
    (is-eq asset-type "vehicle")
    (is-eq asset-type "jewelry")
    (is-eq asset-type "art")
    (is-eq asset-type "other")
  )
)

(define-private (is-valid-status (status (string-ascii 20)))
  (or
    (is-eq status "discovered")
    (is-eq status "verified")
    (is-eq status "located")
    (is-eq status "frozen")
    (is-eq status "seized")
    (is-eq status "recovered")
    (is-eq status "lost")
  )
)

(define-private (is-valid-recovery-potential (potential (string-ascii 10)))
  (or
    (is-eq potential "high")
    (is-eq potential "medium")
    (is-eq potential "low")
    (is-eq potential "none")
  )
)

(define-private (is-valid-location-type (location-type (string-ascii 30)))
  (or
    (is-eq location-type "bank")
    (is-eq location-type "exchange")
    (is-eq location-type "wallet")
    (is-eq location-type "property")
    (is-eq location-type "institution")
    (is-eq location-type "individual")
    (is-eq location-type "unknown")
  )
)

;; Public Functions

;; Initialize contract
(define-public (initialize-contract)
  (begin
    (asserts! (is-contract-owner tx-sender) ERR-NOT-AUTHORIZED)
    (map-set user-permissions
      { user: tx-sender }
      {
        can-register: true,
        can-update: true,
        can-freeze: true,
        can-recover: true,
        role: "admin"
      }
    )
    (ok true)
  )
)

;; Register a new asset
(define-public (register-asset
  (case-id uint)
  (asset-type (string-ascii 30))
  (identifier (string-ascii 100))
  (description (string-ascii 300))
  (estimated-value uint)
  (current-location (string-ascii 100))
  (recovery-potential (string-ascii 10))
)
  (let
    (
      (asset-id (var-get next-asset-id))
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    )
    (begin
      (asserts! (has-permission tx-sender "register") ERR-NOT-AUTHORIZED)
      (asserts! (is-valid-asset-type asset-type) ERR-INVALID-TYPE)
      (asserts! (is-valid-recovery-potential recovery-potential) ERR-INVALID-INPUT)
      (asserts! (> (len identifier) u0) ERR-INVALID-INPUT)
      (asserts! (> (len description) u0) ERR-INVALID-INPUT)
      (asserts! (> case-id u0) ERR-INVALID-INPUT)

      ;; Register the asset
      (map-set assets
        { asset-id: asset-id }
        {
          case-id: case-id,
          asset-type: asset-type,
          identifier: identifier,
          description: description,
          estimated-value: estimated-value,
          current-location: current-location,
          status: "discovered",
          recovery-potential: recovery-potential,
          is-frozen: false,
          discovered-by: tx-sender,
          discovered-at: current-time,
          updated-at: current-time,
          is-active: true
        }
      )

      ;; Initialize location counter
      (map-set asset-location-counter
        { asset-id: asset-id }
        { count: u0 }
      )

      ;; Initialize custody counter
      (map-set asset-custody-counter
        { asset-id: asset-id }
        { count: u0 }
      )

      ;; Initialize recovery attempt counter
      (map-set recovery-attempt-counter
        { asset-id: asset-id }
        { count: u0 }
      )

      ;; Update total assets value
      (var-set total-assets-value (+ (var-get total-assets-value) estimated-value))

      ;; Increment asset ID counter
      (var-set next-asset-id (+ asset-id u1))

      (ok asset-id)
    )
  )
)

;; Update asset status
(define-public (update-asset-status (asset-id uint) (new-status (string-ascii 20)))
  (let
    (
      (asset-data (unwrap! (map-get? assets { asset-id: asset-id }) ERR-ASSET-NOT-FOUND))
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    )
    (begin
      (asserts! (can-access-asset tx-sender asset-id) ERR-NOT-AUTHORIZED)
      (asserts! (is-valid-status new-status) ERR-INVALID-STATUS)
      (asserts! (get is-active asset-data) ERR-ASSET-NOT-FOUND)

      ;; Update asset status
      (map-set assets
        { asset-id: asset-id }
        (merge asset-data { status: new-status, updated-at: current-time })
      )

      ;; If recovered, update total recovered value
      (if (is-eq new-status "recovered")
        (var-set total-recovered-value
          (+ (var-get total-recovered-value) (get estimated-value asset-data)))
        true
      )

      (ok true)
    )
  )
)

;; Add asset location
(define-public (add-asset-location
  (asset-id uint)
  (location (string-ascii 100))
  (location-type (string-ascii 30))
  (coordinates (optional (string-ascii 50)))
  (jurisdiction (string-ascii 50))
  (notes (string-ascii 200))
)
  (let
    (
      (asset-data (unwrap! (map-get? assets { asset-id: asset-id }) ERR-ASSET-NOT-FOUND))
      (counter-data (unwrap! (map-get? asset-location-counter { asset-id: asset-id }) ERR-ASSET-NOT-FOUND))
      (location-id (get count counter-data))
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    )
    (begin
      (asserts! (can-access-asset tx-sender asset-id) ERR-NOT-AUTHORIZED)
      (asserts! (is-valid-location-type location-type) ERR-INVALID-INPUT)
      (asserts! (get is-active asset-data) ERR-ASSET-NOT-FOUND)
      (asserts! (> (len location) u0) ERR-INVALID-INPUT)

      ;; Add location entry
      (map-set asset-locations
        { asset-id: asset-id, location-id: location-id }
        {
          location: location,
          location-type: location-type,
          coordinates: coordinates,
          jurisdiction: jurisdiction,
          verified: false,
          timestamp: current-time,
          updated-by: tx-sender,
          notes: notes
        }
      )

      ;; Update location counter
      (map-set asset-location-counter
        { asset-id: asset-id }
        { count: (+ location-id u1) }
      )

      ;; Update asset current location
      (map-set assets
        { asset-id: asset-id }
        (merge asset-data { current-location: location, updated-at: current-time })
      )

      (ok location-id)
    )
  )
)

;; Freeze asset
(define-public (freeze-asset
  (asset-id uint)
  (court-order (optional (string-ascii 100)))
  (reason (string-ascii 200))
  (jurisdiction (string-ascii 50))
  (expiry-date (optional uint))
)
  (let
    (
      (asset-data (unwrap! (map-get? assets { asset-id: asset-id }) ERR-ASSET-NOT-FOUND))
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    )
    (begin
      (asserts! (has-permission tx-sender "freeze") ERR-NOT-AUTHORIZED)
      (asserts! (get is-active asset-data) ERR-ASSET-NOT-FOUND)
      (asserts! (not (get is-frozen asset-data)) ERR-ASSET-FROZEN)
      (asserts! (> (len reason) u0) ERR-INVALID-INPUT)

      ;; Create freeze order
      (map-set freeze-orders
        { asset-id: asset-id }
        {
          ordered-by: tx-sender,
          order-date: current-time,
          court-order: court-order,
          reason: reason,
          jurisdiction: jurisdiction,
          expiry-date: expiry-date,
          is-active: true
        }
      )

      ;; Update asset freeze status
      (map-set assets
        { asset-id: asset-id }
        (merge asset-data {
          is-frozen: true,
          status: "frozen",
          updated-at: current-time
        })
      )

      (ok true)
    )
  )
)

;; Record recovery attempt
(define-public (record-recovery-attempt
  (asset-id uint)
  (method (string-ascii 50))
  (status (string-ascii 20))
  (amount-recovered uint)
  (costs-incurred uint)
  (notes (string-ascii 300))
)
  (let
    (
      (asset-data (unwrap! (map-get? assets { asset-id: asset-id }) ERR-ASSET-NOT-FOUND))
      (counter-data (unwrap! (map-get? recovery-attempt-counter { asset-id: asset-id }) ERR-ASSET-NOT-FOUND))
      (attempt-id (get count counter-data))
      (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    )
    (begin
      (asserts! (has-permission tx-sender "recover") ERR-NOT-AUTHORIZED)
      (asserts! (get is-active asset-data) ERR-ASSET-NOT-FOUND)
      (asserts! (> (len method) u0) ERR-INVALID-INPUT)

      ;; Record recovery attempt
      (map-set recovery-attempts
        { asset-id: asset-id, attempt-id: attempt-id }
        {
          attempt-date: current-time,
          method: method,
          status: status,
          amount-recovered: amount-recovered,
          costs-incurred: costs-incurred,
          notes: notes,
          handled-by: tx-sender
        }
      )

      ;; Update recovery attempt counter
      (map-set recovery-attempt-counter
        { asset-id: asset-id }
        { count: (+ attempt-id u1) }
      )

      ;; If successful recovery, update asset status and total recovered
      (if (and (> amount-recovered u0) (is-eq status "successful"))
        (begin
          (unwrap-panic (update-asset-status asset-id "recovered"))
          (var-set total-recovered-value
            (+ (var-get total-recovered-value) amount-recovered))
        )
        true
      )

      (ok attempt-id)
    )
  )
)

;; Set user permissions
(define-public (set-user-permissions
  (user principal)
  (can-register bool)
  (can-update bool)
  (can-freeze bool)
  (can-recover bool)
  (role (string-ascii 20))
)
  (begin
    (asserts! (is-contract-owner tx-sender) ERR-NOT-AUTHORIZED)

    (map-set user-permissions
      { user: user }
      {
        can-register: can-register,
        can-update: can-update,
        can-freeze: can-freeze,
        can-recover: can-recover,
        role: role
      }
    )

    (ok true)
  )
)

;; Read-only Functions

;; Get asset details
(define-read-only (get-asset (asset-id uint))
  (ok (map-get? assets { asset-id: asset-id }))
)

;; Get asset location
(define-read-only (get-asset-location (asset-id uint) (location-id uint))
  (ok (map-get? asset-locations { asset-id: asset-id, location-id: location-id }))
)

;; Get freeze order
(define-read-only (get-freeze-order (asset-id uint))
  (ok (map-get? freeze-orders { asset-id: asset-id }))
)

;; Get recovery attempt
(define-read-only (get-recovery-attempt (asset-id uint) (attempt-id uint))
  (ok (map-get? recovery-attempts { asset-id: asset-id, attempt-id: attempt-id }))
)

;; Get user permissions
(define-read-only (get-user-permissions (user principal))
  (ok (map-get? user-permissions { user: user }))
)

;; Get location count for asset
(define-read-only (get-location-count (asset-id uint))
  (ok (map-get? asset-location-counter { asset-id: asset-id }))
)

;; Get recovery attempt count for asset
(define-read-only (get-recovery-attempt-count (asset-id uint))
  (ok (map-get? recovery-attempt-counter { asset-id: asset-id }))
)

;; Get total assets value
(define-read-only (get-total-assets-value)
  (ok (var-get total-assets-value))
)

;; Get total recovered value
(define-read-only (get-total-recovered-value)
  (ok (var-get total-recovered-value))
)

;; Get next asset ID
(define-read-only (get-next-asset-id)
  (ok (var-get next-asset-id))
)

;; Calculate recovery rate
(define-read-only (get-recovery-rate)
  (let ((total-assets (var-get total-assets-value)))
    (if (> total-assets u0)
      (ok (/ (* (var-get total-recovered-value) u100) total-assets))
      (ok u0)
    )
  )
)
