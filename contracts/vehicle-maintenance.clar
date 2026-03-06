;; AutoProof Vehicle Maintenance Record System
;; A blockchain-based system for verified vehicle service history

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u1))
(define-constant ERR-VEHICLE-EXISTS (err u2))
(define-constant ERR-VEHICLE-NOT-FOUND (err u3))
(define-constant ERR-PROVIDER-EXISTS (err u4))
(define-constant ERR-PROVIDER-NOT-FOUND (err u5))
(define-constant ERR-INVALID-INPUT (err u6))
(define-constant ERR-RECORD-NOT-FOUND (err u7))
(define-constant ERR-INVALID-COST (err u8))
(define-constant ERR-PROVIDER-NOT-AUTHORIZED (err u9))

;; Data structures

;; Vehicle data structure
(define-map vehicles
  { vin: (string-ascii 17) }
  {
    owner: principal,
    make: (string-ascii 50),
    model: (string-ascii 50),
    year: uint,
    registered-at: uint,
    total-records: uint
  }
)

;; Service provider data structure
(define-map service-providers
  { provider-id: principal }
  {
    name: (string-ascii 100),
    contact: (string-ascii 200),
    certified: bool,
    reputation-score: uint,
    registered-at: uint,
    total-services: uint
  }
)

;; Maintenance record data structure
(define-map maintenance-records
  { record-id: uint }
  {
    vin: (string-ascii 17),
    provider: principal,
    service-type: (string-ascii 100),
    description: (string-ascii 500),
    cost: uint,
    parts-used: (string-ascii 300),
    timestamp: uint,
    verified: bool
  }
)

;; Vehicle authorization mapping (owner -> provider -> authorized)
(define-map vehicle-authorizations
  { vin: (string-ascii 17), provider: principal }
  { authorized: bool }
)

;; Vehicle maintenance history (VIN -> list of record IDs)
(define-map vehicle-records
  { vin: (string-ascii 17) }
  { record-ids: (list 1000 uint) }
)

;; Global counters
(define-data-var next-record-id uint u1)
(define-data-var contract-owner principal tx-sender)

;; Helper functions

;; Check if caller is contract owner
(define-private (is-contract-owner)
  (is-eq tx-sender (var-get contract-owner))
)

;; Check if caller owns the vehicle
(define-private (is-vehicle-owner (vin (string-ascii 17)))
  (match (map-get? vehicles { vin: vin })
    vehicle (is-eq tx-sender (get owner vehicle))
    false
  )
)

;; Check if provider is authorized for vehicle
(define-private (is-provider-authorized (vin (string-ascii 17)) (provider principal))
  (default-to false
    (get authorized 
      (map-get? vehicle-authorizations { vin: vin, provider: provider })
    )
  )
)

;; Validate VIN format (17 characters)
(define-private (is-valid-vin (vin (string-ascii 17)))
  (is-eq (len vin) u17)
)

;; Validate cost (must be positive)
(define-private (is-valid-cost (cost uint))
  (> cost u0)
)

;; Public functions

;; Register a new vehicle
(define-public (register-vehicle 
    (vin (string-ascii 17))
    (make (string-ascii 50))
    (model (string-ascii 50))
    (year uint)
  )
  (begin
    ;; Validate inputs
    (asserts! (is-valid-vin vin) ERR-INVALID-INPUT)
    (asserts! (> (len make) u0) ERR-INVALID-INPUT)
    (asserts! (> (len model) u0) ERR-INVALID-INPUT)
    (asserts! (> year u1900) ERR-INVALID-INPUT)
    
    ;; Check if vehicle already exists
    (asserts! (is-none (map-get? vehicles { vin: vin })) ERR-VEHICLE-EXISTS)
    
    ;; Register the vehicle
    (map-set vehicles
      { vin: vin }
      {
        owner: tx-sender,
        make: make,
        model: model,
        year: year,
        registered-at: stacks-block-height,
        total-records: u0
      }
    )
    
    ;; Initialize empty record list for vehicle
    (map-set vehicle-records
      { vin: vin }
      { record-ids: (list) }
    )
    
    (ok true)
  )
)

;; Transfer vehicle ownership
(define-public (transfer-vehicle-ownership
    (vin (string-ascii 17))
    (new-owner principal)
  )
  (begin
    ;; Check if vehicle exists and caller is owner
    (asserts! (is-vehicle-owner vin) ERR-NOT-AUTHORIZED)
    
    ;; Get current vehicle data
    (match (map-get? vehicles { vin: vin })
      vehicle 
      (begin
        ;; Update vehicle with new owner
        (map-set vehicles
          { vin: vin }
          (merge vehicle { owner: new-owner })
        )
        (ok true)
      )
      ERR-VEHICLE-NOT-FOUND
    )
  )
)

;; Register a service provider
(define-public (register-service-provider
    (name (string-ascii 100))
    (contact (string-ascii 200))
    (certified bool)
  )
  (begin
    ;; Validate inputs
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (> (len contact) u0) ERR-INVALID-INPUT)
    
    ;; Check if provider already exists
    (asserts! (is-none (map-get? service-providers { provider-id: tx-sender })) ERR-PROVIDER-EXISTS)
    
    ;; Register the provider
    (map-set service-providers
      { provider-id: tx-sender }
      {
        name: name,
        contact: contact,
        certified: certified,
        reputation-score: u100,
        registered-at: stacks-block-height,
        total-services: u0
      }
    )
    
    (ok true)
  )
)

;; Authorize a service provider for a vehicle
(define-public (authorize-provider
    (vin (string-ascii 17))
    (provider principal)
  )
  (begin
    ;; Check if caller owns the vehicle
    (asserts! (is-vehicle-owner vin) ERR-NOT-AUTHORIZED)
    
    ;; Check if provider exists
    (asserts! (is-some (map-get? service-providers { provider-id: provider })) ERR-PROVIDER-NOT-FOUND)
    
    ;; Authorize the provider
    (map-set vehicle-authorizations
      { vin: vin, provider: provider }
      { authorized: true }
    )
    
    (ok true)
  )
)

;; Revoke authorization for a service provider
(define-public (revoke-provider-authorization
    (vin (string-ascii 17))
    (provider principal)
  )
  (begin
    ;; Check if caller owns the vehicle
    (asserts! (is-vehicle-owner vin) ERR-NOT-AUTHORIZED)
    
    ;; Revoke authorization
    (map-set vehicle-authorizations
      { vin: vin, provider: provider }
      { authorized: false }
    )
    
    (ok true)
  )
)

;; Add a maintenance record
(define-public (add-maintenance-record
    (vin (string-ascii 17))
    (service-type (string-ascii 100))
    (description (string-ascii 500))
    (cost uint)
    (parts-used (string-ascii 300))
  )
  (let
    (
      (record-id (var-get next-record-id))
      (current-records (default-to (list) 
        (get record-ids (map-get? vehicle-records { vin: vin }))))
    )
    (begin
      ;; Validate inputs
      (asserts! (is-valid-vin vin) ERR-INVALID-INPUT)
      (asserts! (> (len service-type) u0) ERR-INVALID-INPUT)
      (asserts! (> (len description) u0) ERR-INVALID-INPUT)
      (asserts! (is-valid-cost cost) ERR-INVALID-COST)
      
      ;; Check if vehicle exists
      (asserts! (is-some (map-get? vehicles { vin: vin })) ERR-VEHICLE-NOT-FOUND)
      
      ;; Check if provider is registered and authorized
      (asserts! (is-some (map-get? service-providers { provider-id: tx-sender })) ERR-PROVIDER-NOT-FOUND)
      (asserts! (is-provider-authorized vin tx-sender) ERR-PROVIDER-NOT-AUTHORIZED)
      
      ;; Create maintenance record
      (map-set maintenance-records
        { record-id: record-id }
        {
          vin: vin,
          provider: tx-sender,
          service-type: service-type,
          description: description,
          cost: cost,
          parts-used: parts-used,
          timestamp: stacks-block-height,
          verified: true
        }
      )
      
      ;; Update vehicle record list
      (map-set vehicle-records
        { vin: vin }
        { record-ids: (unwrap! (as-max-len? (append current-records record-id) u1000) ERR-INVALID-INPUT) }
      )
      
      ;; Update vehicle total records count
      (match (map-get? vehicles { vin: vin })
        vehicle
        (map-set vehicles
          { vin: vin }
          (merge vehicle { total-records: (+ (get total-records vehicle) u1) })
        )
        false ;; This shouldn't happen as we checked above
      )
      
      ;; Update provider total services count
      (match (map-get? service-providers { provider-id: tx-sender })
        provider
        (map-set service-providers
          { provider-id: tx-sender }
          (merge provider { total-services: (+ (get total-services provider) u1) })
        )
        false ;; This shouldn't happen as we checked above
      )
      
      ;; Increment record counter
      (var-set next-record-id (+ record-id u1))
      
      (ok record-id)
    )
  )
)

;; Read-only functions

;; Get vehicle information
(define-read-only (get-vehicle-info (vin (string-ascii 17)))
  (map-get? vehicles { vin: vin })
)

;; Get service provider information
(define-read-only (get-service-provider-info (provider-id principal))
  (map-get? service-providers { provider-id: provider-id })
)

;; Get maintenance record
(define-read-only (get-maintenance-record (record-id uint))
  (map-get? maintenance-records { record-id: record-id })
)

;; Get vehicle maintenance history (returns list of record IDs)
(define-read-only (get-vehicle-maintenance-history (vin (string-ascii 17)))
  (get record-ids (map-get? vehicle-records { vin: vin }))
)

;; Check if provider is authorized for vehicle
(define-read-only (check-provider-authorization (vin (string-ascii 17)) (provider principal))
  (is-provider-authorized vin provider)
)

;; Get next record ID
(define-read-only (get-next-record-id)
  (var-get next-record-id)
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (var-get contract-owner)
)

;; Get total maintenance records for a vehicle
(define-read-only (get-vehicle-record-count (vin (string-ascii 17)))
  (match (map-get? vehicles { vin: vin })
    vehicle (ok (get total-records vehicle))
    ERR-VEHICLE-NOT-FOUND
  )
)

;; Get provider service count
(define-read-only (get-provider-service-count (provider-id principal))
  (match (map-get? service-providers { provider-id: provider-id })
    provider (ok (get total-services provider))
    ERR-PROVIDER-NOT-FOUND
  )
)

;; title: vehicle-maintenance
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

