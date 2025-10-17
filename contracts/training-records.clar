;; TrainRes Training Records Contract
;; Manages immutable training records and certifications for first responders

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_PARAMS (err u103))
(define-constant ERR_EXPIRED (err u104))
(define-constant ERR_INVALID_STATUS (err u105))

;; Training status constants
(define-constant STATUS_ACTIVE "active")
(define-constant STATUS_EXPIRED "expired")
(define-constant STATUS_REVOKED "revoked")
(define-constant STATUS_PENDING "pending")

;; Data variables
(define-data-var next-training-id uint u1)
(define-data-var total-records uint u0)

;; Data maps
(define-map training-records
  { id: uint }
  {
    responder-id: uint,
    training-type: (string-ascii 50),
    completion-date: uint,
    expiration-date: uint,
    issuing-authority: principal,
    certification-hash: (buff 32),
    status: (string-ascii 20),
    score: uint,
    hours-completed: uint,
    instructor: (string-ascii 100),
    location: (string-ascii 100),
    created-at: uint
  }
)

;; Map for authorized training authorities
(define-map authorized-authorities
  { authority: principal }
  { 
    organization: (string-ascii 100),
    authorized-types: (list 20 (string-ascii 50)),
    active: bool,
    authorized-at: uint
  }
)

;; Map for responder training history (responder-id -> list of training-ids)
(define-map responder-training-history
  { responder-id: uint }
  { training-ids: (list 100 uint) }
)

;; Map for training type requirements
(define-map training-requirements
  { training-type: (string-ascii 50) }
  {
    min-hours: uint,
    validity-period: uint,
    min-score: uint,
    renewal-required: bool,
    prerequisites: (list 10 (string-ascii 50))
  }
)

;; Map for certification verification
(define-map certification-verification
  { cert-hash: (buff 32) }
  {
    training-id: uint,
    verified: bool,
    verification-date: uint,
    verifier: principal
  }
)

;; Private functions
(define-private (is-authorized-authority (authority principal))
  (match (map-get? authorized-authorities { authority: authority })
    auth-info (get active auth-info)
    false
  )
)

(define-private (is-valid-status (status (string-ascii 20)))
  (or
    (is-eq status STATUS_ACTIVE)
    (or
      (is-eq status STATUS_EXPIRED)
      (or
        (is-eq status STATUS_REVOKED)
        (is-eq status STATUS_PENDING)
      )
    )
  )
)

(define-private (add-to-responder-history (responder-id uint) (training-id uint))
  (let (
    (current-history (default-to
      { training-ids: (list) }
      (map-get? responder-training-history { responder-id: responder-id })
    ))
    (current-ids (get training-ids current-history))
  )
    (begin
      (map-set responder-training-history
        { responder-id: responder-id }
        { training-ids: (unwrap! (as-max-len? (append current-ids training-id) u100) (err u999)) }
      )
      (ok true)
    )
  )
)

;; Public functions

;; Initialize contract with owner as first authorized authority
(define-public (initialize-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set authorized-authorities
      { authority: CONTRACT_OWNER }
      {
        organization: "System Administrator",
        authorized-types: (list "CPR" "First-Aid" "EMT-Basic" "Fire-Safety" "Hazmat"),
        active: true,
        authorized-at: burn-block-height
      }
    )
    (ok true)
  )
)

;; Add authorized training authority
(define-public (add-authorized-authority
  (authority principal)
  (organization (string-ascii 100))
  (authorized-types (list 20 (string-ascii 50)))
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (> (len organization) u0) ERR_INVALID_PARAMS)
    (map-set authorized-authorities
      { authority: authority }
      {
        organization: organization,
        authorized-types: authorized-types,
        active: true,
        authorized-at: burn-block-height
      }
    )
    (ok true)
  )
)

;; Set training requirements for a specific type
(define-public (set-training-requirements
  (training-type (string-ascii 50))
  (min-hours uint)
  (validity-period uint)
  (min-score uint)
  (renewal-required bool)
  (prerequisites (list 10 (string-ascii 50)))
)
  (begin
    (asserts! (is-authorized-authority tx-sender) ERR_UNAUTHORIZED)
    (asserts! (> min-hours u0) ERR_INVALID_PARAMS)
    (asserts! (> validity-period u0) ERR_INVALID_PARAMS)
    (asserts! (<= min-score u100) ERR_INVALID_PARAMS)
    (map-set training-requirements
      { training-type: training-type }
      {
        min-hours: min-hours,
        validity-period: validity-period,
        min-score: min-score,
        renewal-required: renewal-required,
        prerequisites: prerequisites
      }
    )
    (ok true)
  )
)

;; Create new training record
(define-public (create-training-record
  (responder-id uint)
  (training-type (string-ascii 50))
  (completion-date uint)
  (expiration-date uint)
  (certification-hash (buff 32))
  (score uint)
  (hours-completed uint)
  (instructor (string-ascii 100))
  (location (string-ascii 100))
)
  (let (
    (training-id (var-get next-training-id))
  )
    (asserts! (is-authorized-authority tx-sender) ERR_UNAUTHORIZED)
    (asserts! (> responder-id u0) ERR_INVALID_PARAMS)
    (asserts! (> (len training-type) u0) ERR_INVALID_PARAMS)
    (asserts! (<= score u100) ERR_INVALID_PARAMS)
    (asserts! (> hours-completed u0) ERR_INVALID_PARAMS)
    (asserts! (is-none (map-get? training-records { id: training-id })) ERR_ALREADY_EXISTS)
    
    ;; Create the training record
    (map-set training-records
      { id: training-id }
      {
        responder-id: responder-id,
        training-type: training-type,
        completion-date: completion-date,
        expiration-date: expiration-date,
        issuing-authority: tx-sender,
        certification-hash: certification-hash,
        status: STATUS_ACTIVE,
        score: score,
        hours-completed: hours-completed,
        instructor: instructor,
        location: location,
        created-at: burn-block-height
      }
    )
    
    ;; Add certification verification
    (map-set certification-verification
      { cert-hash: certification-hash }
      {
        training-id: training-id,
        verified: true,
        verification-date: burn-block-height,
        verifier: tx-sender
      }
    )
    
    ;; Add to responder history
    (unwrap! (add-to-responder-history responder-id training-id) ERR_INVALID_PARAMS)
    
    ;; Update counters
    (var-set next-training-id (+ training-id u1))
    (var-set total-records (+ (var-get total-records) u1))
    
    (ok training-id)
  )
)

;; Update training record status
(define-public (update-training-status (training-id uint) (new-status (string-ascii 20)))
  (let (
    (record (unwrap! (map-get? training-records { id: training-id }) ERR_NOT_FOUND))
  )
    (asserts! (is-authorized-authority tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-valid-status new-status) ERR_INVALID_STATUS)
    
    (map-set training-records
      { id: training-id }
      (merge record { status: new-status })
    )
    (ok true)
  )
)

;; Verify certification by hash
(define-public (verify-certification (cert-hash (buff 32)))
  (match (map-get? certification-verification { cert-hash: cert-hash })
    cert-info (ok cert-info)
    ERR_NOT_FOUND
  )
)

;; Renew training certification
(define-public (renew-training
  (original-training-id uint)
  (new-completion-date uint)
  (new-expiration-date uint)
  (new-score uint)
  (new-hours uint)
  (instructor (string-ascii 100))
  (location (string-ascii 100))
)
  (let (
    (original-record (unwrap! (map-get? training-records { id: original-training-id }) ERR_NOT_FOUND))
    (training-id (var-get next-training-id))
    (new-cert-hash (keccak256 (concat (concat (unwrap-panic (to-consensus-buff? training-id)) (unwrap-panic (to-consensus-buff? new-completion-date))) (unwrap-panic (to-consensus-buff? tx-sender)))))
  )
    (asserts! (is-authorized-authority tx-sender) ERR_UNAUTHORIZED)
    (asserts! (<= new-score u100) ERR_INVALID_PARAMS)
    (asserts! (> new-hours u0) ERR_INVALID_PARAMS)
    
    ;; Create new training record for renewal
    (map-set training-records
      { id: training-id }
      {
        responder-id: (get responder-id original-record),
        training-type: (get training-type original-record),
        completion-date: new-completion-date,
        expiration-date: new-expiration-date,
        issuing-authority: tx-sender,
        certification-hash: new-cert-hash,
        status: STATUS_ACTIVE,
        score: new-score,
        hours-completed: new-hours,
        instructor: instructor,
        location: location,
        created-at: burn-block-height
      }
    )
    
    ;; Update original record status to expired
    (map-set training-records
      { id: original-training-id }
      (merge original-record { status: STATUS_EXPIRED })
    )
    
    ;; Add new certification verification
    (map-set certification-verification
      { cert-hash: new-cert-hash }
      {
        training-id: training-id,
        verified: true,
        verification-date: burn-block-height,
        verifier: tx-sender
      }
    )
    
    ;; Add to responder history
    (unwrap! (add-to-responder-history (get responder-id original-record) training-id) ERR_INVALID_PARAMS)
    
    ;; Update counters
    (var-set next-training-id (+ training-id u1))
    (var-set total-records (+ (var-get total-records) u1))
    
    (ok training-id)
  )
)

;; Read-only functions

;; Get training record by ID
(define-read-only (get-training-record (training-id uint))
  (map-get? training-records { id: training-id })
)

;; Get responder training history
(define-read-only (get-responder-training-history (responder-id uint))
  (map-get? responder-training-history { responder-id: responder-id })
)

;; Get training requirements for a type
(define-read-only (get-training-requirements (training-type (string-ascii 50)))
  (map-get? training-requirements { training-type: training-type })
)

;; Check if authority is authorized
(define-read-only (is-authority-authorized (authority principal))
  (is-authorized-authority authority)
)

;; Get authority information
(define-read-only (get-authority-info (authority principal))
  (map-get? authorized-authorities { authority: authority })
)

;; Check if training is currently valid
(define-read-only (is-training-valid (training-id uint))
  (match (map-get? training-records { id: training-id })
    record
      (and
        (is-eq (get status record) STATUS_ACTIVE)
        (> (get expiration-date record) burn-block-height)
      )
    false
  )
)

;; Get total number of training records
(define-read-only (get-total-records)
  (var-get total-records)
)

;; Get next training ID
(define-read-only (get-next-training-id)
  (var-get next-training-id)
)

;; Validate certification hash
(define-read-only (validate-certification (cert-hash (buff 32)))
  (is-some (map-get? certification-verification { cert-hash: cert-hash }))
)

;; title: training-records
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

