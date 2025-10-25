;; ScholarChain - Decentralized Academic Credential Verification

;; Error Codes
(define-constant ERR_ACCESS_DENIED (err u300))
(define-constant ERR_CONTROLLER_ONLY (err u301))
(define-constant ERR_ENTITY_EXISTS (err u302))
(define-constant ERR_ENTITY_MISSING (err u303))
(define-constant ERR_BAD_REQUEST (err u304))
(define-constant ERR_OFFLINE_MODE (err u305))
(define-constant ERR_CAPACITY_LIMIT (err u306))

(define-constant CONTROLLER tx-sender)
(define-constant VERIFICATION_COST u50)
(define-constant MAX_CREDENTIALS_PER_INSTITUTION u800)

;; Global State
(define-data-var reserve-pool uint u0)
(define-data-var credential-id-counter uint u0)
(define-data-var verification-counter uint u0)
(define-data-var platform-online bool true)

;; Entity Registries
(define-map academic-institutions principal
    {
        accredited: bool,
        issued-credentials: uint,
        credibility-rating: uint,
        active: bool,
        founded-block: uint,
        last-update: uint,
        total-fees-collected: uint
    }
)

(define-map credential-validators principal
    {
        validating: bool,
        validation-task-id: uint,
        domain-expertise: (string-ascii 64),
        service-charge: uint,
        validations-performed: uint,
        validator-score: uint
    }
)

(define-map academic-credentials uint
    {
        holder-address: principal,
        credential-category: (string-ascii 64),
        verification-cost: uint,
        achievement-level: uint,
        publicly-visible: bool,
        endorsements: uint,
        issued-block: uint,
        effective-date: uint,
        expiry-date: uint,
        credential-details: (string-ascii 256),
        institution-name: (string-ascii 128),
        verified-status: bool
    }
)

(define-map verification-records uint
    {
        verifier-address: principal,
        cost-paid: uint,
        verification-outcome: (string-ascii 20),
        verified-at: uint,
        purpose-statement: (string-ascii 256),
        endorsed-by: (optional principal),
        credential-count: uint,
        proof-hash: (string-ascii 128)
    }
)

;; Helper Methods
(define-private (check-controller)
    (is-eq tx-sender CONTROLLER)
)

(define-private (valid-cost (cost uint))
    (>= cost VERIFICATION_COST)
)

(define-private (valid-level (level uint))
    (and (> level u0) (<= level u10))
)

(define-private (valid-category (cat (string-ascii 64)))
    (let ((cat-length (len cat)))
        (and (> cat-length u0) (<= cat-length u64))
    )
)

(define-private (calculate-service-fee (amount uint))
    (/ (* amount u75) u10000)
)

;; Read-Only Methods
(define-read-only (get-institution (addr principal))
    (map-get? academic-institutions addr)
)

(define-read-only (get-validator (addr principal))
    (map-get? credential-validators addr)
)

(define-read-only (get-credential (id uint))
    (map-get? academic-credentials id)
)

(define-read-only (get-verification (id uint))
    (map-get? verification-records id)
)

(define-read-only (check-reserve)
    (var-get reserve-pool)
)

(define-read-only (is-online)
    (var-get platform-online)
)

;; Public Methods
(define-public (join-as-institution)
    (let ((current (map-get? academic-institutions tx-sender)))
    (asserts! (var-get platform-online) ERR_OFFLINE_MODE)
    (asserts! (is-none current) ERR_ENTITY_EXISTS)
    (map-set academic-institutions tx-sender
        {
            accredited: true,
            issued-credentials: u0,
            credibility-rating: u100,
            active: true,
            founded-block: block-height,
            last-update: block-height,
            total-fees-collected: u0
        }
    )
    (ok true))
)

(define-public (join-as-validator (domain (string-ascii 64)))
    (let ((current (map-get? credential-validators tx-sender)))
    (asserts! (var-get platform-online) ERR_OFFLINE_MODE)
    (asserts! (is-none current) ERR_ENTITY_EXISTS)
    (map-set credential-validators tx-sender
        {
            validating: false,
            validation-task-id: u0,
            domain-expertise: domain,
            service-charge: u0,
            validations-performed: u0,
            validator-score: u300
        }
    )
    (ok true))
)

(define-public (issue-credential
    (credential-category (string-ascii 64))
    (verification-cost uint)
    (achievement-level uint)
    (effective-date uint)
    (expiry-date uint)
    (credential-details (string-ascii 256))
    (institution-name (string-ascii 128))
    (verified-status bool)
)
    (let (
        (institution (unwrap! (map-get? academic-institutions tx-sender) ERR_ENTITY_MISSING))
        (new-credential-id (var-get credential-id-counter))
    )
    (asserts! (var-get platform-online) ERR_OFFLINE_MODE)
    (asserts! (get accredited institution) ERR_ACCESS_DENIED)
    (asserts! (get active institution) ERR_ACCESS_DENIED)
    (asserts! (< (get issued-credentials institution) MAX_CREDENTIALS_PER_INSTITUTION) ERR_CAPACITY_LIMIT)
    (asserts! (valid-cost verification-cost) ERR_BAD_REQUEST)
    (asserts! (valid-level achievement-level) ERR_BAD_REQUEST)
    (asserts! (>= expiry-date effective-date) ERR_BAD_REQUEST)
    (asserts! (valid-category credential-category) ERR_BAD_REQUEST)
    
    (map-set academic-credentials new-credential-id
        {
            holder-address: tx-sender,
            credential-category: credential-category,
            verification-cost: verification-cost,
            achievement-level: achievement-level,
            publicly-visible: true,
            endorsements: u0,
            issued-block: block-height,
            effective-date: effective-date,
            expiry-date: expiry-date,
            credential-details: credential-details,
            institution-name: institution-name,
            verified-status: verified-status
        }
    )
    
    (map-set academic-institutions tx-sender
        (merge institution { 
            issued-credentials: (+ (get issued-credentials institution) u1),
            last-update: block-height
        })
    )
    
    (var-set credential-id-counter (+ new-credential-id u1))
    (ok new-credential-id))
)

(define-public (toggle-platform (status bool))
    (begin
        (asserts! (check-controller) ERR_CONTROLLER_ONLY)
        (var-set platform-online status)
        (ok true)
    )
)