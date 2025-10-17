;; TrainRes Responder Registry Contract
;; Manages first responder profiles, qualifications, and organizational data

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_NOT_FOUND (err u201))
(define-constant ERR_ALREADY_EXISTS (err u202))
(define-constant ERR_INVALID_PARAMS (err u203))
(define-constant ERR_INACTIVE_STATUS (err u204))
(define-constant ERR_INVALID_ENDORSEMENT (err u205))

;; Status constants
(define-constant STATUS_ACTIVE "active")
(define-constant STATUS_INACTIVE "inactive")
(define-constant STATUS_SUSPENDED "suspended")
(define-constant STATUS_PENDING "pending")
(define-constant STATUS_RETIRED "retired")

;; Specialization constants
(define-constant SPEC_EMT "EMT")
(define-constant SPEC_PARAMEDIC "Paramedic")
(define-constant SPEC_FIREFIGHTER "Firefighter")
(define-constant SPEC_POLICE "Police")
(define-constant SPEC_HAZMAT "Hazmat")
(define-constant SPEC_RESCUE "Rescue")
(define-constant SPEC_DISPATCHER "Dispatcher")
(define-constant SPEC_SUPERVISOR "Supervisor")

;; Data variables
(define-data-var next-responder-id uint u1)
(define-data-var total-responders uint u0)
(define-data-var next-organization-id uint u1)

;; Data maps

;; Responder profiles
(define-map responder-profiles
  { id: uint }
  {
    name: (string-ascii 100),
    contact-info: (string-ascii 200),
    specializations: (list 10 (string-ascii 50)),
    organization-id: uint,
    badge-number: (string-ascii 20),
    status: (string-ascii 20),
    registration-date: uint,
    last-updated: uint,
    years-experience: uint,
    emergency-contact: (string-ascii 200),
    medical-clearance-date: uint,
    background-check-date: uint,
    registered-by: principal
  }
)

;; Organizations
(define-map organizations
  { id: uint }
  {
    name: (string-ascii 100),
    org-type: (string-ascii 50),
    address: (string-ascii 200),
    contact-person: (string-ascii 100),
    phone: (string-ascii 20),
    email: (string-ascii 100),
    jurisdiction: (string-ascii 100),
    certification-authority: bool,
    active: bool,
    created-at: uint,
    created-by: principal
  }
)

;; Responder qualifications
(define-map responder-qualifications
  { responder-id: uint, qualification: (string-ascii 50) }
  {
    certified-date: uint,
    expiration-date: uint,
    issuing-authority: principal,
    qualification-level: (string-ascii 20),
    active: bool,
    renewal-count: uint
  }
)

;; Organization members
(define-map organization-members
  { organization-id: uint }
  { member-ids: (list 500 uint) }
)

;; Responder endorsements
(define-map responder-endorsements
  { responder-id: uint, endorser-id: uint }
  {
    endorsement-type: (string-ascii 50),
    comments: (string-ascii 500),
    endorsement-date: uint,
    valid-until: uint,
    active: bool
  }
)

;; Authorized registrars (principals who can register responders)
(define-map authorized-registrars
  { registrar: principal }
  {
    organization-id: uint,
    permissions: (list 10 (string-ascii 50)),
    active: bool,
    authorized-at: uint,
    authorized-by: principal
  }
)

;; Emergency contact information
(define-map emergency-contacts
  { responder-id: uint }
  {
    primary-name: (string-ascii 100),
    primary-phone: (string-ascii 20),
    primary-relationship: (string-ascii 50),
    secondary-name: (string-ascii 100),
    secondary-phone: (string-ascii 20),
    secondary-relationship: (string-ascii 50),
    medical-info: (string-ascii 300)
  }
)

;; Private functions

(define-private (is-authorized-registrar (registrar principal))
  (match (map-get? authorized-registrars { registrar: registrar })
    auth-info (get active auth-info)
    false
  )
)

(define-private (is-valid-status (status (string-ascii 20)))
  (or
    (is-eq status STATUS_ACTIVE)
    (or
      (is-eq status STATUS_INACTIVE)
      (or
        (is-eq status STATUS_SUSPENDED)
        (or
          (is-eq status STATUS_PENDING)
          (is-eq status STATUS_RETIRED)
        )
      )
    )
  )
)

(define-private (add-member-to-organization (org-id uint) (responder-id uint))
  (let (
    (current-members (default-to
      { member-ids: (list) }
      (map-get? organization-members { organization-id: org-id })
    ))
    (current-ids (get member-ids current-members))
  )
    (begin
      (map-set organization-members
        { organization-id: org-id }
        { member-ids: (unwrap! (as-max-len? (append current-ids responder-id) u500) (err u999)) }
      )
      (ok true)
    )
  )
)

;; Public functions

;; Initialize contract
(define-public (initialize-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    ;; Create default system organization
    (map-set organizations
      { id: u1 }
      {
        name: "System Administration",
        org-type: "Government",
        address: "System",
        contact-person: "System Administrator",
        phone: "000-000-0000",
        email: "admin@system.local",
        jurisdiction: "System-wide",
        certification-authority: true,
        active: true,
        created-at: burn-block-height,
        created-by: CONTRACT_OWNER
      }
    )
    
    ;; Authorize contract owner as registrar
    (map-set authorized-registrars
      { registrar: CONTRACT_OWNER }
      {
        organization-id: u1,
        permissions: (list "register" "update" "suspend" "authorize"),
        active: true,
        authorized-at: burn-block-height,
        authorized-by: CONTRACT_OWNER
      }
    )
    
    (var-set next-organization-id u2)
    (ok true)
  )
)

;; Register new organization
(define-public (register-organization
  (name (string-ascii 100))
  (org-type (string-ascii 50))
  (address (string-ascii 200))
  (contact-person (string-ascii 100))
  (phone (string-ascii 20))
  (email (string-ascii 100))
  (jurisdiction (string-ascii 100))
  (certification-authority bool)
)
  (let (
    (org-id (var-get next-organization-id))
  )
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (is-authorized-registrar tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (> (len name) u0) ERR_INVALID_PARAMS)
    (asserts! (> (len contact-person) u0) ERR_INVALID_PARAMS)
    
    (map-set organizations
      { id: org-id }
      {
        name: name,
        org-type: org-type,
        address: address,
        contact-person: contact-person,
        phone: phone,
        email: email,
        jurisdiction: jurisdiction,
        certification-authority: certification-authority,
        active: true,
        created-at: burn-block-height,
        created-by: tx-sender
      }
    )
    
    ;; Initialize empty member list
    (map-set organization-members
      { organization-id: org-id }
      { member-ids: (list) }
    )
    
    (var-set next-organization-id (+ org-id u1))
    (ok org-id)
  )
)

;; Add authorized registrar
(define-public (add-authorized-registrar
  (registrar principal)
  (organization-id uint)
  (permissions (list 10 (string-ascii 50)))
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? organizations { id: organization-id })) ERR_NOT_FOUND)
    
    (map-set authorized-registrars
      { registrar: registrar }
      {
        organization-id: organization-id,
        permissions: permissions,
        active: true,
        authorized-at: burn-block-height,
        authorized-by: tx-sender
      }
    )
    (ok true)
  )
)

;; Register new responder
(define-public (register-responder
  (name (string-ascii 100))
  (contact-info (string-ascii 200))
  (specializations (list 10 (string-ascii 50)))
  (organization-id uint)
  (badge-number (string-ascii 20))
  (years-experience uint)
  (emergency-contact (string-ascii 200))
  (medical-clearance-date uint)
  (background-check-date uint)
)
  (let (
    (responder-id (var-get next-responder-id))
  )
    (asserts! (is-authorized-registrar tx-sender) ERR_UNAUTHORIZED)
    (asserts! (> (len name) u0) ERR_INVALID_PARAMS)
    (asserts! (is-some (map-get? organizations { id: organization-id })) ERR_NOT_FOUND)
    
    ;; Create responder profile
    (map-set responder-profiles
      { id: responder-id }
      {
        name: name,
        contact-info: contact-info,
        specializations: specializations,
        organization-id: organization-id,
        badge-number: badge-number,
        status: STATUS_ACTIVE,
        registration-date: burn-block-height,
        last-updated: burn-block-height,
        years-experience: years-experience,
        emergency-contact: emergency-contact,
        medical-clearance-date: medical-clearance-date,
        background-check-date: background-check-date,
        registered-by: tx-sender
      }
    )
    
    ;; Add to organization members
    (unwrap! (add-member-to-organization organization-id responder-id) ERR_INVALID_PARAMS)
    
    ;; Update counters
    (var-set next-responder-id (+ responder-id u1))
    (var-set total-responders (+ (var-get total-responders) u1))
    
    (ok responder-id)
  )
)

;; Update responder profile
(define-public (update-responder-profile
  (responder-id uint)
  (contact-info (string-ascii 200))
  (specializations (list 10 (string-ascii 50)))
  (years-experience uint)
  (emergency-contact (string-ascii 200))
)
  (let (
    (profile (unwrap! (map-get? responder-profiles { id: responder-id }) ERR_NOT_FOUND))
  )
    (asserts! (is-authorized-registrar tx-sender) ERR_UNAUTHORIZED)
    
    (map-set responder-profiles
      { id: responder-id }
      (merge profile {
        contact-info: contact-info,
        specializations: specializations,
        years-experience: years-experience,
        emergency-contact: emergency-contact,
        last-updated: burn-block-height
      })
    )
    (ok true)
  )
)

;; Update responder status
(define-public (update-responder-status (responder-id uint) (new-status (string-ascii 20)))
  (let (
    (profile (unwrap! (map-get? responder-profiles { id: responder-id }) ERR_NOT_FOUND))
  )
    (asserts! (is-authorized-registrar tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-valid-status new-status) ERR_INVALID_PARAMS)
    
    (map-set responder-profiles
      { id: responder-id }
      (merge profile {
        status: new-status,
        last-updated: burn-block-height
      })
    )
    (ok true)
  )
)

;; Add qualification to responder
(define-public (add-responder-qualification
  (responder-id uint)
  (qualification (string-ascii 50))
  (certified-date uint)
  (expiration-date uint)
  (qualification-level (string-ascii 20))
)
  (begin
    (asserts! (is-authorized-registrar tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? responder-profiles { id: responder-id })) ERR_NOT_FOUND)
    (asserts! (> (len qualification) u0) ERR_INVALID_PARAMS)
    
    (map-set responder-qualifications
      { responder-id: responder-id, qualification: qualification }
      {
        certified-date: certified-date,
        expiration-date: expiration-date,
        issuing-authority: tx-sender,
        qualification-level: qualification-level,
        active: true,
        renewal-count: u0
      }
    )
    (ok true)
  )
)

;; Add endorsement for responder
(define-public (add-responder-endorsement
  (responder-id uint)
  (endorser-id uint)
  (endorsement-type (string-ascii 50))
  (comments (string-ascii 500))
  (valid-until uint)
)
  (begin
    (asserts! (is-authorized-registrar tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? responder-profiles { id: responder-id })) ERR_NOT_FOUND)
    (asserts! (is-some (map-get? responder-profiles { id: endorser-id })) ERR_NOT_FOUND)
    (asserts! (not (is-eq responder-id endorser-id)) ERR_INVALID_ENDORSEMENT)
    
    (map-set responder-endorsements
      { responder-id: responder-id, endorser-id: endorser-id }
      {
        endorsement-type: endorsement-type,
        comments: comments,
        endorsement-date: burn-block-height,
        valid-until: valid-until,
        active: true
      }
    )
    (ok true)
  )
)

;; Set emergency contact information
(define-public (set-emergency-contact
  (responder-id uint)
  (primary-name (string-ascii 100))
  (primary-phone (string-ascii 20))
  (primary-relationship (string-ascii 50))
  (secondary-name (string-ascii 100))
  (secondary-phone (string-ascii 20))
  (secondary-relationship (string-ascii 50))
  (medical-info (string-ascii 300))
)
  (begin
    (asserts! (is-authorized-registrar tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? responder-profiles { id: responder-id })) ERR_NOT_FOUND)
    (asserts! (> (len primary-name) u0) ERR_INVALID_PARAMS)
    
    (map-set emergency-contacts
      { responder-id: responder-id }
      {
        primary-name: primary-name,
        primary-phone: primary-phone,
        primary-relationship: primary-relationship,
        secondary-name: secondary-name,
        secondary-phone: secondary-phone,
        secondary-relationship: secondary-relationship,
        medical-info: medical-info
      }
    )
    (ok true)
  )
)

;; Read-only functions

;; Get responder profile
(define-read-only (get-responder-profile (responder-id uint))
  (map-get? responder-profiles { id: responder-id })
)

;; Get organization info
(define-read-only (get-organization (organization-id uint))
  (map-get? organizations { id: organization-id })
)

;; Get organization members
(define-read-only (get-organization-members (organization-id uint))
  (map-get? organization-members { organization-id: organization-id })
)

;; Get responder qualifications
(define-read-only (get-responder-qualification (responder-id uint) (qualification (string-ascii 50)))
  (map-get? responder-qualifications { responder-id: responder-id, qualification: qualification })
)

;; Get responder endorsement
(define-read-only (get-responder-endorsement (responder-id uint) (endorser-id uint))
  (map-get? responder-endorsements { responder-id: responder-id, endorser-id: endorser-id })
)

;; Get emergency contact info
(define-read-only (get-emergency-contact (responder-id uint))
  (map-get? emergency-contacts { responder-id: responder-id })
)

;; Check if registrar is authorized
(define-read-only (is-registrar-authorized (registrar principal))
  (is-authorized-registrar registrar)
)

;; Get registrar info
(define-read-only (get-registrar-info (registrar principal))
  (map-get? authorized-registrars { registrar: registrar })
)

;; Check if responder is active
(define-read-only (is-responder-active (responder-id uint))
  (match (map-get? responder-profiles { id: responder-id })
    profile (is-eq (get status profile) STATUS_ACTIVE)
    false
  )
)

;; Get total responders count
(define-read-only (get-total-responders)
  (var-get total-responders)
)

;; Get next responder ID
(define-read-only (get-next-responder-id)
  (var-get next-responder-id)
)

;; Get next organization ID
(define-read-only (get-next-organization-id)
  (var-get next-organization-id)
)

;; Check if organization exists and is active
(define-read-only (is-organization-active (organization-id uint))
  (match (map-get? organizations { id: organization-id })
    org-info (get active org-info)
    false
  )
)

;; title: responder-registry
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

