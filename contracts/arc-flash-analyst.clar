;; Industrial Electrical Arc Flash Hazard Analysis
;; Calculate hazard levels, label electrical equipment, determine PPE requirements, train workers, and prevent electrical injuries

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-EQUIPMENT (err u101))
(define-constant ERR-EQUIPMENT-EXISTS (err u102))
(define-constant ERR-INVALID-WORKER (err u103))
(define-constant ERR-INVALID-ANALYST (err u104))
(define-constant ERR-INVALID-HAZARD (err u105))
(define-constant ERR-NOT-FOUND (err u106))
(define-constant ERR-INVALID-PPE (err u107))
(define-constant ERR-TRAINING-EXPIRED (err u108))

;; Hazard Risk Categories per NFPA 70E
(define-constant HRC-0 u0)
(define-constant HRC-1 u1)
(define-constant HRC-2 u2)
(define-constant HRC-3 u3)
(define-constant HRC-4 u4)

;; Data Variables
(define-data-var equipment-counter uint u0)
(define-data-var analysis-counter uint u0)
(define-data-var worker-counter uint u0)
(define-data-var label-counter uint u0)
(define-data-var total-equipment uint u0)
(define-data-var total-analyses uint u0)

;; Data Maps

;; Safety analyst registration
(define-map analysts
  principal
  {
    name: (string-ascii 100),
    certification: (string-ascii 100),
    active: bool,
    analyses-completed: uint,
    registered-at: uint
  }
)

;; Electrical equipment registry
(define-map equipment
  uint
  {
    equipment-id: (string-ascii 100),
    location: (string-ascii 200),
    voltage: uint,
    equipment-type: (string-ascii 100),
    manufacturer: (string-ascii 100),
    installed-date: uint,
    registered-by: principal,
    registered-at: uint,
    last-analysis: (optional uint)
  }
)

;; Arc flash hazard analysis results
(define-map hazard-analyses
  uint
  {
    equipment-ref: uint,
    analyst: principal,
    analysis-date: uint,
    incident-energy: uint,
    arc-flash-boundary: uint,
    working-distance: uint,
    hazard-risk-category: uint,
    short-circuit-current: uint,
    clearing-time: uint,
    calculation-method: (string-ascii 50),
    notes: (string-ascii 500)
  }
)

;; Equipment labels
(define-map equipment-labels
  uint
  {
    equipment-ref: uint,
    analysis-ref: uint,
    label-date: uint,
    hazard-category: uint,
    ppe-required: (string-ascii 200),
    arc-flash-boundary: uint,
    incident-energy: uint,
    nominal-voltage: uint,
    generated-by: principal,
    verified: bool
  }
)

;; PPE requirements by hazard category
(define-map ppe-requirements
  uint
  {
    hazard-category: uint,
    arc-rating-min: uint,
    clothing-required: (string-ascii 300),
    face-protection: (string-ascii 100),
    hand-protection: (string-ascii 100),
    additional-ppe: (string-ascii 200)
  }
)

;; Worker training certifications
(define-map worker-certifications
  uint
  {
    worker-id: (string-ascii 100),
    worker-name: (string-ascii 100),
    qualification-level: (string-ascii 50),
    certification-date: uint,
    expiration-date: uint,
    training-topics: (list 5 (string-ascii 100)),
    certified-by: principal,
    active: bool
  }
)

;; Equipment to analysis mapping
(define-map equipment-analysis-map
  { equipment-id: (string-ascii 100) }
  { analysis-id: uint }
)

;; Worker authorization for equipment
(define-map worker-equipment-auth
  { worker-id: (string-ascii 100), equipment-ref: uint }
  { authorized: bool, authorization-date: uint }
)

;; Public Functions

;; Register safety analyst
(define-public (register-analyst (name (string-ascii 100)) (certification (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set analysts tx-sender
      {
        name: name,
        certification: certification,
        active: true,
        analyses-completed: u0,
        registered-at: block-height
      }
    ))
  )
)

;; Register electrical equipment
(define-public (register-equipment
  (equipment-id (string-ascii 100))
  (location (string-ascii 200))
  (voltage uint)
  (equipment-type (string-ascii 100))
  (manufacturer (string-ascii 100))
  (installed-date uint)
)
  (let
    (
      (new-id (+ (var-get equipment-counter) u1))
      (analyst-data (unwrap! (map-get? analysts tx-sender) ERR-INVALID-ANALYST))
    )
    (asserts! (get active analyst-data) ERR-NOT-AUTHORIZED)
    (asserts! (> (len equipment-id) u0) ERR-INVALID-EQUIPMENT)
    
    (map-set equipment new-id
      {
        equipment-id: equipment-id,
        location: location,
        voltage: voltage,
        equipment-type: equipment-type,
        manufacturer: manufacturer,
        installed-date: installed-date,
        registered-by: tx-sender,
        registered-at: block-height,
        last-analysis: none
      }
    )
    
    (var-set equipment-counter new-id)
    (var-set total-equipment (+ (var-get total-equipment) u1))
    
    (ok new-id)
  )
)

;; Calculate arc flash hazard
(define-public (calculate-arc-flash-hazard
  (equipment-ref uint)
  (incident-energy uint)
  (arc-flash-boundary uint)
  (working-distance uint)
  (hazard-risk-category uint)
  (short-circuit-current uint)
  (clearing-time uint)
  (calculation-method (string-ascii 50))
  (notes (string-ascii 500))
)
  (let
    (
      (analysis-id (+ (var-get analysis-counter) u1))
      (analyst-data (unwrap! (map-get? analysts tx-sender) ERR-INVALID-ANALYST))
      (equip-data (unwrap! (map-get? equipment equipment-ref) ERR-INVALID-EQUIPMENT))
    )
    (asserts! (get active analyst-data) ERR-NOT-AUTHORIZED)
    (asserts! (<= hazard-risk-category HRC-4) ERR-INVALID-HAZARD)
    
    (map-set hazard-analyses analysis-id
      {
        equipment-ref: equipment-ref,
        analyst: tx-sender,
        analysis-date: block-height,
        incident-energy: incident-energy,
        arc-flash-boundary: arc-flash-boundary,
        working-distance: working-distance,
        hazard-risk-category: hazard-risk-category,
        short-circuit-current: short-circuit-current,
        clearing-time: clearing-time,
        calculation-method: calculation-method,
        notes: notes
      }
    )
    
    ;; Update equipment with latest analysis
    (map-set equipment equipment-ref
      (merge equip-data { last-analysis: (some analysis-id) })
    )
    
    ;; Update mapping
    (map-set equipment-analysis-map
      { equipment-id: (get equipment-id equip-data) }
      { analysis-id: analysis-id }
    )
    
    ;; Update analyst stats
    (map-set analysts tx-sender
      (merge analyst-data { analyses-completed: (+ (get analyses-completed analyst-data) u1) })
    )
    
    (var-set analysis-counter analysis-id)
    (var-set total-analyses (+ (var-get total-analyses) u1))
    
    (ok analysis-id)
  )
)

;; Generate equipment label
(define-public (generate-equipment-label
  (equipment-ref uint)
  (analysis-ref uint)
  (ppe-required (string-ascii 200))
)
  (let
    (
      (label-id (+ (var-get label-counter) u1))
      (analyst-data (unwrap! (map-get? analysts tx-sender) ERR-INVALID-ANALYST))
      (analysis-data (unwrap! (map-get? hazard-analyses analysis-ref) ERR-NOT-FOUND))
      (equip-data (unwrap! (map-get? equipment equipment-ref) ERR-INVALID-EQUIPMENT))
    )
    (asserts! (get active analyst-data) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get equipment-ref analysis-data) equipment-ref) ERR-INVALID-HAZARD)
    
    (map-set equipment-labels label-id
      {
        equipment-ref: equipment-ref,
        analysis-ref: analysis-ref,
        label-date: block-height,
        hazard-category: (get hazard-risk-category analysis-data),
        ppe-required: ppe-required,
        arc-flash-boundary: (get arc-flash-boundary analysis-data),
        incident-energy: (get incident-energy analysis-data),
        nominal-voltage: (get voltage equip-data),
        generated-by: tx-sender,
        verified: false
      }
    )
    
    (var-set label-counter label-id)
    (ok label-id)
  )
)

;; Define PPE requirements for hazard category
(define-public (set-ppe-requirements
  (hazard-category uint)
  (arc-rating-min uint)
  (clothing-required (string-ascii 300))
  (face-protection (string-ascii 100))
  (hand-protection (string-ascii 100))
  (additional-ppe (string-ascii 200))
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (<= hazard-category HRC-4) ERR-INVALID-HAZARD)
    
    (ok (map-set ppe-requirements hazard-category
      {
        hazard-category: hazard-category,
        arc-rating-min: arc-rating-min,
        clothing-required: clothing-required,
        face-protection: face-protection,
        hand-protection: hand-protection,
        additional-ppe: additional-ppe
      }
    ))
  )
)

;; Certify worker training
(define-public (certify-worker-training
  (worker-id (string-ascii 100))
  (worker-name (string-ascii 100))
  (qualification-level (string-ascii 50))
  (expiration-date uint)
  (training-topics (list 5 (string-ascii 100)))
)
  (let
    (
      (cert-id (+ (var-get worker-counter) u1))
      (analyst-data (unwrap! (map-get? analysts tx-sender) ERR-INVALID-ANALYST))
    )
    (asserts! (get active analyst-data) ERR-NOT-AUTHORIZED)
    (asserts! (> (len worker-id) u0) ERR-INVALID-WORKER)
    (asserts! (> expiration-date block-height) ERR-TRAINING-EXPIRED)
    
    (map-set worker-certifications cert-id
      {
        worker-id: worker-id,
        worker-name: worker-name,
        qualification-level: qualification-level,
        certification-date: block-height,
        expiration-date: expiration-date,
        training-topics: training-topics,
        certified-by: tx-sender,
        active: true
      }
    )
    
    (var-set worker-counter cert-id)
    (ok cert-id)
  )
)

;; Authorize worker for equipment
(define-public (authorize-worker-for-equipment (worker-id (string-ascii 100)) (equipment-ref uint))
  (let
    (
      (analyst-data (unwrap! (map-get? analysts tx-sender) ERR-INVALID-ANALYST))
      (equip-data (unwrap! (map-get? equipment equipment-ref) ERR-INVALID-EQUIPMENT))
    )
    (asserts! (get active analyst-data) ERR-NOT-AUTHORIZED)
    
    (ok (map-set worker-equipment-auth
      { worker-id: worker-id, equipment-ref: equipment-ref }
      { authorized: true, authorization-date: block-height }
    ))
  )
)

;; Verify label placement
(define-public (verify-label (label-id uint))
  (let
    (
      (analyst-data (unwrap! (map-get? analysts tx-sender) ERR-INVALID-ANALYST))
      (label-data (unwrap! (map-get? equipment-labels label-id) ERR-NOT-FOUND))
    )
    (asserts! (get active analyst-data) ERR-NOT-AUTHORIZED)
    
    (ok (map-set equipment-labels label-id
      (merge label-data { verified: true })
    ))
  )
)

;; Read-only Functions

;; Get equipment details
(define-read-only (get-equipment (equipment-ref uint))
  (map-get? equipment equipment-ref)
)

;; Get hazard analysis
(define-read-only (get-hazard-analysis (analysis-id uint))
  (map-get? hazard-analyses analysis-id)
)

;; Get equipment label
(define-read-only (get-equipment-label (label-id uint))
  (map-get? equipment-labels label-id)
)

;; Get PPE requirements
(define-read-only (get-ppe-requirements (hazard-category uint))
  (map-get? ppe-requirements hazard-category)
)

;; Get worker certification
(define-read-only (get-worker-certification (cert-id uint))
  (map-get? worker-certifications cert-id)
)

;; Check worker authorization
(define-read-only (check-worker-authorization (worker-id (string-ascii 100)) (equipment-ref uint))
  (map-get? worker-equipment-auth { worker-id: worker-id, equipment-ref: equipment-ref })
)

;; Get analyst details
(define-read-only (get-analyst (analyst principal))
  (map-get? analysts analyst)
)

;; Get system statistics
(define-read-only (get-system-statistics)
  (ok {
    total-equipment: (var-get total-equipment),
    total-analyses: (var-get total-analyses),
    equipment-counter: (var-get equipment-counter),
    analysis-counter: (var-get analysis-counter),
    worker-counter: (var-get worker-counter),
    label-counter: (var-get label-counter)
  })
)

;; Verify compliance status for equipment
(define-read-only (verify-equipment-compliance (equipment-ref uint))
  (match (map-get? equipment equipment-ref)
    equip
      (match (get last-analysis equip)
        analysis-id (ok true)
        (ok false)
      )
    (ok false)
  )
)


;; title: arc-flash-analyst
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

