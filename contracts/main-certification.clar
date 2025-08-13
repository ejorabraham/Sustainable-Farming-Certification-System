;; Sustainable Farming Certification - Main Certification Contract
;; Core certification logic and standards management

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-FARM-NOT-FOUND (err u201))
(define-constant ERR-CERTIFICATE-NOT-FOUND (err u202))
(define-constant ERR-INVALID-LEVEL (err u203))
(define-constant ERR-FARM-NOT-VERIFIED (err u204))
(define-constant ERR-CERTIFICATE-EXPIRED (err u205))
(define-constant ERR-INVALID-INPUT (err u206))

;; Certification levels
(define-constant LEVEL-BRONZE u1)
(define-constant LEVEL-SILVER u2)
(define-constant LEVEL-GOLD u3)
(define-constant LEVEL-PLATINUM u4)

;; Certificate validity period (blocks)
(define-constant CERTIFICATE-VALIDITY u52560) ;; Approximately 1 year

;; Data Variables
(define-data-var next-certificate-id uint u1)

;; Data Maps
(define-map certificates
  { certificate-id: uint }
  {
    farm-id: uint,
    level: uint,
    issue-date: uint,
    expiry-date: uint,
    issuer: principal,
    active: bool,
    carbon-score: uint,
    soil-score: uint,
    sustainability-score: uint
  }
)

(define-map farm-certificates
  { farm-id: uint }
  { certificate-ids: (list 20 uint) }
)

(define-map certification-standards
  { level: uint }
  {
    name: (string-ascii 50),
    min-carbon-score: uint,
    min-soil-score: uint,
    min-sustainability-score: uint,
    premium-multiplier: uint
  }
)

;; Initialize certification standards
(map-set certification-standards { level: LEVEL-BRONZE }
  {
    name: "Bronze Sustainable",
    min-carbon-score: u50,
    min-soil-score: u40,
    min-sustainability-score: u45,
    premium-multiplier: u110 ;; 10% premium
  }
)

(map-set certification-standards { level: LEVEL-SILVER }
  {
    name: "Silver Organic",
    min-carbon-score: u70,
    min-soil-score: u65,
    min-sustainability-score: u70,
    premium-multiplier: u125 ;; 25% premium
  }
)

(map-set certification-standards { level: LEVEL-GOLD }
  {
    name: "Gold Regenerative",
    min-carbon-score: u85,
    min-soil-score: u80,
    min-sustainability-score: u85,
    premium-multiplier: u150 ;; 50% premium
  }
)

(map-set certification-standards { level: LEVEL-PLATINUM }
  {
    name: "Platinum Carbon-Negative",
    min-carbon-score: u95,
    min-soil-score: u90,
    min-sustainability-score: u95,
    premium-multiplier: u200 ;; 100% premium
  }
)

;; Public Functions

;; Apply for certification
(define-public (apply-for-certification (farm-id uint) (requested-level uint) (carbon-score uint) (soil-score uint) (sustainability-score uint))
  (let
    (
      (standards (unwrap! (map-get? certification-standards { level: requested-level }) ERR-INVALID-LEVEL))
      (certificate-id (var-get next-certificate-id))
      (current-block block-height)
      (expiry-block (+ current-block CERTIFICATE-VALIDITY))
    )
    ;; Validate inputs
    (asserts! (and (>= requested-level LEVEL-BRONZE) (<= requested-level LEVEL-PLATINUM)) ERR-INVALID-LEVEL)
    (asserts! (<= carbon-score u100) ERR-INVALID-INPUT)
    (asserts! (<= soil-score u100) ERR-INVALID-INPUT)
    (asserts! (<= sustainability-score u100) ERR-INVALID-INPUT)

    ;; Check if scores meet standards
    (asserts! (>= carbon-score (get min-carbon-score standards)) ERR-INVALID-INPUT)
    (asserts! (>= soil-score (get min-soil-score standards)) ERR-INVALID-INPUT)
    (asserts! (>= sustainability-score (get min-sustainability-score standards)) ERR-INVALID-INPUT)

    ;; Issue certificate
    (map-set certificates
      { certificate-id: certificate-id }
      {
        farm-id: farm-id,
        level: requested-level,
        issue-date: current-block,
        expiry-date: expiry-block,
        issuer: tx-sender,
        active: true,
        carbon-score: carbon-score,
        soil-score: soil-score,
        sustainability-score: sustainability-score
      }
    )

    ;; Update farm certificates list
    (let
      (
        (current-certs (default-to (list) (get certificate-ids (map-get? farm-certificates { farm-id: farm-id }))))
        (updated-certs (unwrap! (as-max-len? (append current-certs certificate-id) u20) ERR-INVALID-INPUT))
      )
      (map-set farm-certificates { farm-id: farm-id } { certificate-ids: updated-certs })
    )

    ;; Increment certificate ID
    (var-set next-certificate-id (+ certificate-id u1))

    (ok certificate-id)
  )
)

;; Renew certificate
(define-public (renew-certificate (certificate-id uint) (carbon-score uint) (soil-score uint) (sustainability-score uint))
  (let
    (
      (cert-data (unwrap! (map-get? certificates { certificate-id: certificate-id }) ERR-CERTIFICATE-NOT-FOUND))
      (standards (unwrap! (map-get? certification-standards { level: (get level cert-data) }) ERR-INVALID-LEVEL))
      (current-block block-height)
      (expiry-block (+ current-block CERTIFICATE-VALIDITY))
    )
    ;; Only issuer can renew
    (asserts! (is-eq tx-sender (get issuer cert-data)) ERR-NOT-AUTHORIZED)

    ;; Validate scores meet standards
    (asserts! (>= carbon-score (get min-carbon-score standards)) ERR-INVALID-INPUT)
    (asserts! (>= soil-score (get min-soil-score standards)) ERR-INVALID-INPUT)
    (asserts! (>= sustainability-score (get min-sustainability-score standards)) ERR-INVALID-INPUT)

    ;; Update certificate
    (map-set certificates
      { certificate-id: certificate-id }
      (merge cert-data {
        issue-date: current-block,
        expiry-date: expiry-block,
        active: true,
        carbon-score: carbon-score,
        soil-score: soil-score,
        sustainability-score: sustainability-score
      })
    )

    (ok true)
  )
)

;; Revoke certificate
(define-public (revoke-certificate (certificate-id uint))
  (let
    (
      (cert-data (unwrap! (map-get? certificates { certificate-id: certificate-id }) ERR-CERTIFICATE-NOT-FOUND))
    )
    ;; Only issuer or contract owner can revoke
    (asserts! (or (is-eq tx-sender (get issuer cert-data)) (is-eq tx-sender CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)

    (map-set certificates
      { certificate-id: certificate-id }
      (merge cert-data { active: false })
    )

    (ok true)
  )
)

;; Read-only Functions

;; Get certificate information
(define-read-only (get-certificate (certificate-id uint))
  (map-get? certificates { certificate-id: certificate-id })
)

;; Get certificates for a farm
(define-read-only (get-farm-certificates (farm-id uint))
  (map-get? farm-certificates { farm-id: farm-id })
)

;; Check if certificate is valid
(define-read-only (is-certificate-valid (certificate-id uint))
  (match (map-get? certificates { certificate-id: certificate-id })
    cert-data (and (get active cert-data) (< block-height (get expiry-date cert-data)))
    false
  )
)

;; Get certification standards
(define-read-only (get-certification-standards (level uint))
  (map-get? certification-standards { level: level })
)

;; Get highest valid certification for farm
(define-read-only (get-farm-highest-certification (farm-id uint))
  (match (map-get? farm-certificates { farm-id: farm-id })
    farm-certs
    (let
      (
        (cert-ids (get certificate-ids farm-certs))
      )
      (fold get-highest-valid-cert cert-ids u0)
    )
    u0
  )
)

;; Private function to find highest valid certification
(define-private (get-highest-valid-cert (cert-id uint) (current-highest uint))
  (match (map-get? certificates { certificate-id: cert-id })
    cert-data
    (if (and (get active cert-data) (< block-height (get expiry-date cert-data)))
      (if (> (get level cert-data) current-highest)
        (get level cert-data)
        current-highest
      )
      current-highest
    )
    current-highest
  )
)

;; Get total certificates issued
(define-read-only (get-total-certificates)
  (- (var-get next-certificate-id) u1)
)
