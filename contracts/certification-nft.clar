;; Learning Certification Platform - NFT Badge System
;; A decentralized platform for issuing micro-certification tokens

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-not-found (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-params (err u104))
(define-constant err-not-token-owner (err u105))
(define-constant err-transfer-disabled (err u106))
(define-constant err-already-revoked (err u107))
(define-constant err-course-not-found (err u108))

;; Data Variables
(define-data-var token-id-nonce uint u0)
(define-data-var course-id-nonce uint u0)
(define-data-var platform-active bool true)

;; NFT Definition
(define-non-fungible-token certification-badge uint)

;; Data Maps
(define-map authorized-providers principal bool)

(define-map courses
  uint
  {
    provider: principal,
    name: (string-ascii 100),
    description: (string-ascii 500),
    duration-hours: uint,
    difficulty: (string-ascii 20),
    created-at: uint,
    active: bool
  }
)

(define-map certifications
  uint
  {
    student: principal,
    course-id: uint,
    issue-date: uint,
    completion-date: uint,
    grade: uint,
    issuer: principal,
    revoked: bool,
    metadata-uri: (string-ascii 256)
  }
)

(define-map student-certifications
  principal
  (list 100 uint)
)

(define-map course-certifications
  uint
  (list 200 uint)
)

(define-map provider-stats
  principal
  {
    total-issued: uint,
    total-courses: uint,
    joined-at: uint
  }
)

;; Read-only functions
(define-read-only (get-last-token-id)
  (ok (var-get token-id-nonce))
)

(define-read-only (get-certification-owner (token-id uint))
  (ok (nft-get-owner? certification-badge token-id))
)

(define-read-only (get-certification-details (token-id uint))
  (ok (map-get? certifications token-id))
)

(define-read-only (get-course-details (course-id uint))
  (ok (map-get? courses course-id))
)

(define-read-only (is-authorized-provider (provider principal))
  (default-to false (map-get? authorized-providers provider))
)

(define-read-only (get-student-certifications (student principal))
  (ok (default-to (list) (map-get? student-certifications student)))
)

(define-read-only (get-course-certifications (course-id uint))
  (ok (default-to (list) (map-get? course-certifications course-id)))
)

(define-read-only (get-provider-stats (provider principal))
  (ok (map-get? provider-stats provider))
)

(define-read-only (get-platform-status)
  (ok (var-get platform-active))
)

(define-read-only (get-total-courses)
  (ok (var-get course-id-nonce))
)

(define-read-only (verify-certification (token-id uint) (student principal))
  (let
    (
      (cert (map-get? certifications token-id))
      (owner (nft-get-owner? certification-badge token-id))
    )
    (ok {
      exists: (is-some cert),
      owner-matches: (is-eq (some student) owner),
      revoked: (match cert details (get revoked details) false),
      valid: (and (is-some cert) (is-eq (some student) owner) (match cert details (not (get revoked details)) false))
    })
  )
)

;; Private helper functions
(define-private (add-to-student-list (student principal) (token-id uint))
  (let
    (
      (current-list (default-to (list) (map-get? student-certifications student)))
    )
    (map-set student-certifications student (unwrap-panic (as-max-len? (append current-list token-id) u100)))
  )
)

(define-private (add-to-course-list (course-id uint) (token-id uint))
  (let
    (
      (current-list (default-to (list) (map-get? course-certifications course-id)))
    )
    (map-set course-certifications course-id (unwrap-panic (as-max-len? (append current-list token-id) u200)))
  )
)

(define-private (increment-provider-stats (provider principal))
  (let
    (
      (stats (default-to 
        { total-issued: u0, total-courses: u0, joined-at: u0 }
        (map-get? provider-stats provider)))
    )
    (map-set provider-stats provider
      (merge stats { total-issued: (+ (get total-issued stats) u1) })
    )
  )
)

;; Public functions
(define-public (initialize-platform)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set platform-active true)
    (ok true)
  )
)

(define-public (toggle-platform-status)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set platform-active (not (var-get platform-active)))
    (ok (var-get platform-active))
  )
)

(define-public (authorize-provider (provider principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (is-authorized-provider provider)) err-already-exists)
    (map-set authorized-providers provider true)
    (map-set provider-stats provider
      { total-issued: u0, total-courses: u0, joined-at: stacks-block-height }
    )
    (ok true)
  )
)

(define-public (revoke-provider (provider principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-authorized-provider provider) err-not-found)
    (map-set authorized-providers provider false)
    (ok true)
  )
)

(define-public (create-course 
  (name (string-ascii 100))
  (description (string-ascii 500))
  (duration-hours uint)
  (difficulty (string-ascii 20))
)
  (let
    (
      (course-id (+ (var-get course-id-nonce) u1))
      (provider tx-sender)
    )
    (asserts! (var-get platform-active) err-not-authorized)
    (asserts! (is-authorized-provider provider) err-not-authorized)
    (asserts! (> (len name) u0) err-invalid-params)
    (asserts! (> duration-hours u0) err-invalid-params)
    
    (map-set courses course-id
      {
        provider: provider,
        name: name,
        description: description,
        duration-hours: duration-hours,
        difficulty: difficulty,
        created-at: stacks-block-height,
        active: true
      }
    )
    
    (let
      (
        (stats (unwrap-panic (map-get? provider-stats provider)))
      )
      (map-set provider-stats provider
        (merge stats { total-courses: (+ (get total-courses stats) u1) })
      )
    )
    
    (var-set course-id-nonce course-id)
    (ok course-id)
  )
)

(define-public (update-course-status (course-id uint) (active bool))
  (let
    (
      (course (unwrap! (map-get? courses course-id) err-course-not-found))
    )
    (asserts! (is-eq tx-sender (get provider course)) err-not-authorized)
    (map-set courses course-id (merge course { active: active }))
    (ok true)
  )
)

(define-public (issue-certification
  (student principal)
  (course-id uint)
  (completion-date uint)
  (grade uint)
  (metadata-uri (string-ascii 256))
)
  (let
    (
      (token-id (+ (var-get token-id-nonce) u1))
      (issuer tx-sender)
      (course (unwrap! (map-get? courses course-id) err-course-not-found))
    )
    (asserts! (var-get platform-active) err-not-authorized)
    (asserts! (is-authorized-provider issuer) err-not-authorized)
    (asserts! (get active course) err-not-authorized)
    (asserts! (is-eq issuer (get provider course)) err-not-authorized)
    (asserts! (<= grade u100) err-invalid-params)
    (asserts! (<= completion-date stacks-block-height) err-invalid-params)
    
    (try! (nft-mint? certification-badge token-id student))
    
    (map-set certifications token-id
      {
        student: student,
        course-id: course-id,
        issue-date: stacks-block-height,
        completion-date: completion-date,
        grade: grade,
        issuer: issuer,
        revoked: false,
        metadata-uri: metadata-uri
      }
    )
    
    (add-to-student-list student token-id)
    (add-to-course-list course-id token-id)
    (increment-provider-stats issuer)
    
    (var-set token-id-nonce token-id)
    (ok token-id)
  )
)

(define-public (revoke-certification (token-id uint))
  (let
    (
      (cert (unwrap! (map-get? certifications token-id) err-not-found))
      (course (unwrap! (map-get? courses (get course-id cert)) err-course-not-found))
    )
    (asserts! (or 
      (is-eq tx-sender contract-owner)
      (is-eq tx-sender (get issuer cert))
      (is-eq tx-sender (get provider course))
    ) err-not-authorized)
    (asserts! (not (get revoked cert)) err-already-revoked)
    
    (map-set certifications token-id (merge cert { revoked: true }))
    (ok true)
  )
)

(define-public (transfer (token-id uint) (sender principal) (recipient principal))
  (begin
    (asserts! false err-transfer-disabled)
    (ok false)
  )
)

(define-public (burn-certification (token-id uint))
  (let
    (
      (cert (unwrap! (map-get? certifications token-id) err-not-found))
      (owner (unwrap! (nft-get-owner? certification-badge token-id) err-not-found))
    )
    (asserts! (is-eq tx-sender owner) err-not-token-owner)
    (try! (nft-burn? certification-badge token-id owner))
    (ok true)
  )
)

;; title: certification-nft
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

