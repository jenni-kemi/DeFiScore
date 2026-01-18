;; title: DeFiScore
;; version: 1.0.0
;; summary: DeFi-specific reputation contract for tracking protocol interactions and risk scoring
;; description: Tracks protocol interaction history, liquidation events, and borrower default patterns
;;              with dynamic risk scoring for DeFi participants

;; ============================
;; TRAITS
;; ============================

;; ============================
;; CONSTANTS
;; ============================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-USER-NOT-FOUND (err u101))
(define-constant ERR-PROTOCOL-NOT-FOUND (err u102))
(define-constant ERR-ALREADY-REGISTERED (err u103))
(define-constant ERR-INVALID-SCORE (err u104))
(define-constant ERR-INVALID-AMOUNT (err u105))
(define-constant ERR-PROTOCOL-NOT-AUTHORIZED (err u106))
(define-constant ERR-SELF-ACTION (err u107))

;; Score constants
(define-constant INITIAL-SCORE u500)           ;; Starting score (0-1000 scale)
(define-constant MAX-SCORE u1000)
(define-constant MIN-SCORE u0)

;; Score adjustment weights
(define-constant REPAYMENT-REWARD u10)         ;; Points gained per successful repayment
(define-constant LIQUIDATION-PENALTY u50)      ;; Points lost per liquidation
(define-constant DEFAULT-PENALTY u100)         ;; Points lost per default
(define-constant INTERACTION-REWARD u2)        ;; Points gained per protocol interaction
(define-constant LONGEVITY-BONUS u5)           ;; Bonus points for account age (per 1000 blocks)

;; Risk tier thresholds
(define-constant TIER-EXCELLENT u850)
(define-constant TIER-GOOD u700)
(define-constant TIER-FAIR u500)
(define-constant TIER-POOR u300)
;; Below TIER-POOR is considered HIGH-RISK

;; ============================
;; DATA VARIABLES
;; ============================

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; Total registered users
(define-data-var total-users uint u0)

;; Total registered protocols
(define-data-var total-protocols uint u0)

;; ============================
;; DATA MAPS
;; ============================

;; User profile with reputation data
(define-map user-profiles
  principal
  {
    score: uint,                    ;; Current reputation score (0-1000)
    total-interactions: uint,       ;; Total protocol interactions
    successful-repayments: uint,    ;; Number of successful loan repayments
    liquidations: uint,             ;; Number of liquidation events
    defaults: uint,                 ;; Number of defaults
    total-borrowed: uint,           ;; Total amount ever borrowed (in micro-units)
    total-repaid: uint,             ;; Total amount repaid
    registration-block: uint,       ;; Block when user registered
    last-activity-block: uint,      ;; Block of last activity
    is-active: bool                 ;; Whether account is active
  }
)

;; Authorized DeFi protocols that can report events
(define-map authorized-protocols
  principal
  {
    name: (string-ascii 64),
    protocol-type: (string-ascii 32),  ;; lending, dex, yield, etc.
    total-reports: uint,
    registration-block: uint,
    is-active: bool
  }
)

;; User interaction history per protocol
(define-map user-protocol-stats
  { user: principal, protocol: principal }
  {
    interactions: uint,
    repayments: uint,
    liquidations: uint,
    defaults: uint,
    last-interaction: uint
  }
)

;; Score history tracking (latest entry per user)
(define-map score-history
  principal
  {
    previous-score: uint,
    current-score: uint,
    change-reason: (string-ascii 32),
    block-height: uint
  }
)

;; ============================
;; PRIVATE FUNCTIONS
;; ============================

;; Check if caller is contract owner
(define-private (is-owner)
  (is-eq tx-sender (var-get contract-owner))
)

;; Check if caller is an authorized protocol
(define-private (is-authorized-protocol (protocol principal))
  (match (map-get? authorized-protocols protocol)
    protocol-data (get is-active protocol-data)
    false
  )
)

;; Calculate score adjustment ensuring bounds
(define-private (adjust-score (current-score uint) (adjustment int))
  (let (
    (adjusted (if (< adjustment 0)
                  (if (>= current-score (to-uint (* -1 adjustment)))
                      (- current-score (to-uint (* -1 adjustment)))
                      MIN-SCORE)
                  (let ((positive-adj (to-uint adjustment)))
                    (if (<= (+ current-score positive-adj) MAX-SCORE)
                        (+ current-score positive-adj)
                        MAX-SCORE))))
  )
    adjusted
  )
)

;; Calculate longevity bonus based on account age
(define-private (calculate-longevity-bonus (registration-block uint) (current-block uint))
  (let (
    (blocks-active (- current-block registration-block))
    (bonus-units (/ blocks-active u1000))
  )
    (* bonus-units LONGEVITY-BONUS)
  )
)

;; Update score history
(define-private (update-score-history (user principal) (old-score uint) (new-score uint) (reason (string-ascii 32)))
  (map-set score-history user {
    previous-score: old-score,
    current-score: new-score,
    change-reason: reason,
    block-height: stacks-block-height
  })
)

;; ============================
;; PUBLIC FUNCTIONS
;; ============================

;; Register a new user
(define-public (register-user)
  (let (
    (caller tx-sender)
  )
    (asserts! (is-none (map-get? user-profiles caller)) ERR-ALREADY-REGISTERED)
    (map-set user-profiles caller {
      score: INITIAL-SCORE,
      total-interactions: u0,
      successful-repayments: u0,
      liquidations: u0,
      defaults: u0,
      total-borrowed: u0,
      total-repaid: u0,
      registration-block: stacks-block-height,
      last-activity-block: stacks-block-height,
      is-active: true
    })
    (var-set total-users (+ (var-get total-users) u1))
    (ok true)
  )
)

;; Register an authorized protocol (owner only)
(define-public (register-protocol (protocol principal) (name (string-ascii 64)) (protocol-type (string-ascii 32)))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? authorized-protocols protocol)) ERR-ALREADY-REGISTERED)
    (map-set authorized-protocols protocol {
      name: name,
      protocol-type: protocol-type,
      total-reports: u0,
      registration-block: stacks-block-height,
      is-active: true
    })
    (var-set total-protocols (+ (var-get total-protocols) u1))
    (ok true)
  )
)

;; Record a successful repayment (called by authorized protocols)
(define-public (record-repayment (user principal) (amount uint))
  (let (
    (caller tx-sender)
  )
    (asserts! (is-authorized-protocol caller) ERR-PROTOCOL-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (match (map-get? user-profiles user)
      profile
        (let (
          (old-score (get score profile))
          (new-score (adjust-score old-score (to-int REPAYMENT-REWARD)))
          (new-interactions (+ (get total-interactions profile) u1))
          (new-repayments (+ (get successful-repayments profile) u1))
          (new-repaid (+ (get total-repaid profile) amount))
        )
          ;; Update user profile
          (map-set user-profiles user (merge profile {
            score: new-score,
            total-interactions: new-interactions,
            successful-repayments: new-repayments,
            total-repaid: new-repaid,
            last-activity-block: stacks-block-height
          }))
          ;; Update protocol stats
          (update-user-protocol-stats user caller u1 u1 u0 u0)
          ;; Update score history
          (update-score-history user old-score new-score "repayment")
          ;; Update protocol report count
          (update-protocol-reports caller)
          (ok new-score)
        )
      ERR-USER-NOT-FOUND
    )
  )
)

;; Record a liquidation event (called by authorized protocols)
(define-public (record-liquidation (user principal) (amount uint))
  (let (
    (caller tx-sender)
  )
    (asserts! (is-authorized-protocol caller) ERR-PROTOCOL-NOT-AUTHORIZED)
    (match (map-get? user-profiles user)
      profile
        (let (
          (old-score (get score profile))
          (new-score (adjust-score old-score (* -1 (to-int LIQUIDATION-PENALTY))))
          (new-interactions (+ (get total-interactions profile) u1))
          (new-liquidations (+ (get liquidations profile) u1))
        )
          ;; Update user profile
          (map-set user-profiles user (merge profile {
            score: new-score,
            total-interactions: new-interactions,
            liquidations: new-liquidations,
            last-activity-block: stacks-block-height
          }))
          ;; Update protocol stats
          (update-user-protocol-stats user caller u1 u0 u1 u0)
          ;; Update score history
          (update-score-history user old-score new-score "liquidation")
          ;; Update protocol report count
          (update-protocol-reports caller)
          (ok new-score)
        )
      ERR-USER-NOT-FOUND
    )
  )
)

;; Record a default event (called by authorized protocols)
(define-public (record-default (user principal) (amount uint))
  (let (
    (caller tx-sender)
  )
    (asserts! (is-authorized-protocol caller) ERR-PROTOCOL-NOT-AUTHORIZED)
    (match (map-get? user-profiles user)
      profile
        (let (
          (old-score (get score profile))
          (new-score (adjust-score old-score (* -1 (to-int DEFAULT-PENALTY))))
          (new-interactions (+ (get total-interactions profile) u1))
          (new-defaults (+ (get defaults profile) u1))
        )
          ;; Update user profile
          (map-set user-profiles user (merge profile {
            score: new-score,
            total-interactions: new-interactions,
            defaults: new-defaults,
            last-activity-block: stacks-block-height
          }))
          ;; Update protocol stats
          (update-user-protocol-stats user caller u1 u0 u0 u1)
          ;; Update score history
          (update-score-history user old-score new-score "default")
          ;; Update protocol report count
          (update-protocol-reports caller)
          (ok new-score)
        )
      ERR-USER-NOT-FOUND
    )
  )
)

;; Record a borrow event (called by authorized protocols)
(define-public (record-borrow (user principal) (amount uint))
  (let (
    (caller tx-sender)
  )
    (asserts! (is-authorized-protocol caller) ERR-PROTOCOL-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (match (map-get? user-profiles user)
      profile
        (let (
          (old-score (get score profile))
          (new-score (adjust-score old-score (to-int INTERACTION-REWARD)))
          (new-interactions (+ (get total-interactions profile) u1))
          (new-borrowed (+ (get total-borrowed profile) amount))
        )
          ;; Update user profile
          (map-set user-profiles user (merge profile {
            score: new-score,
            total-interactions: new-interactions,
            total-borrowed: new-borrowed,
            last-activity-block: stacks-block-height
          }))
          ;; Update protocol stats
          (update-user-protocol-stats user caller u1 u0 u0 u0)
          ;; Update protocol report count
          (update-protocol-reports caller)
          (ok new-score)
        )
      ERR-USER-NOT-FOUND
    )
  )
)

;; Record a general protocol interaction (called by authorized protocols)
(define-public (record-interaction (user principal))
  (let (
    (caller tx-sender)
  )
    (asserts! (is-authorized-protocol caller) ERR-PROTOCOL-NOT-AUTHORIZED)
    (match (map-get? user-profiles user)
      profile
        (let (
          (old-score (get score profile))
          (new-score (adjust-score old-score (to-int INTERACTION-REWARD)))
          (new-interactions (+ (get total-interactions profile) u1))
        )
          ;; Update user profile
          (map-set user-profiles user (merge profile {
            score: new-score,
            total-interactions: new-interactions,
            last-activity-block: stacks-block-height
          }))
          ;; Update protocol stats
          (update-user-protocol-stats user caller u1 u0 u0 u0)
          ;; Update protocol report count
          (update-protocol-reports caller)
          (ok new-score)
        )
      ERR-USER-NOT-FOUND
    )
  )
)

;; Deactivate a protocol (owner only)
(define-public (deactivate-protocol (protocol principal))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? authorized-protocols protocol)
      protocol-data
        (begin
          (map-set authorized-protocols protocol (merge protocol-data { is-active: false }))
          (ok true)
        )
      ERR-PROTOCOL-NOT-FOUND
    )
  )
)

;; Reactivate a protocol (owner only)
(define-public (reactivate-protocol (protocol principal))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? authorized-protocols protocol)
      protocol-data
        (begin
          (map-set authorized-protocols protocol (merge protocol-data { is-active: true }))
          (ok true)
        )
      ERR-PROTOCOL-NOT-FOUND
    )
  )
)

;; Transfer contract ownership (owner only)
(define-public (transfer-ownership (new-owner principal))
  (begin
    (asserts! (is-owner) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq new-owner tx-sender)) ERR-SELF-ACTION)
    (var-set contract-owner new-owner)
    (ok true)
  )
)

;; ============================
;; HELPER FUNCTIONS (PRIVATE)
;; ============================

;; Update user-protocol stats
(define-private (update-user-protocol-stats
  (user principal)
  (protocol principal)
  (interaction-count uint)
  (repayment-count uint)
  (liquidation-count uint)
  (default-count uint))
  (let (
    (current-stats (default-to
      { interactions: u0, repayments: u0, liquidations: u0, defaults: u0, last-interaction: u0 }
      (map-get? user-protocol-stats { user: user, protocol: protocol })))
  )
    (map-set user-protocol-stats { user: user, protocol: protocol } {
      interactions: (+ (get interactions current-stats) interaction-count),
      repayments: (+ (get repayments current-stats) repayment-count),
      liquidations: (+ (get liquidations current-stats) liquidation-count),
      defaults: (+ (get defaults current-stats) default-count),
      last-interaction: stacks-block-height
    })
  )
)

;; Update protocol report count
(define-private (update-protocol-reports (protocol principal))
  (match (map-get? authorized-protocols protocol)
    protocol-data
      (map-set authorized-protocols protocol (merge protocol-data {
        total-reports: (+ (get total-reports protocol-data) u1)
      }))
    false
  )
)

;; ============================
;; READ-ONLY FUNCTIONS
;; ============================

;; Get user profile
(define-read-only (get-user-profile (user principal))
  (map-get? user-profiles user)
)

;; Get user's current score
(define-read-only (get-user-score (user principal))
  (match (map-get? user-profiles user)
    profile (ok (get score profile))
    ERR-USER-NOT-FOUND
  )
)

;; Get user's risk tier
(define-read-only (get-user-risk-tier (user principal))
  (match (map-get? user-profiles user)
    profile
      (let ((score (get score profile)))
        (ok (if (>= score TIER-EXCELLENT)
                "excellent"
                (if (>= score TIER-GOOD)
                    "good"
                    (if (>= score TIER-FAIR)
                        "fair"
                        (if (>= score TIER-POOR)
                            "poor"
                            "high-risk"))))))
    ERR-USER-NOT-FOUND
  )
)

;; Get user's score with longevity bonus applied
(define-read-only (get-adjusted-score (user principal))
  (match (map-get? user-profiles user)
    profile
      (let (
        (base-score (get score profile))
        (longevity-bonus (calculate-longevity-bonus (get registration-block profile) stacks-block-height))
        (adjusted (+ base-score longevity-bonus))
      )
        (ok (if (> adjusted MAX-SCORE) MAX-SCORE adjusted))
      )
    ERR-USER-NOT-FOUND
  )
)

;; Get protocol info
(define-read-only (get-protocol-info (protocol principal))
  (map-get? authorized-protocols protocol)
)

;; Check if protocol is authorized
(define-read-only (is-protocol-authorized (protocol principal))
  (is-authorized-protocol protocol)
)

;; Get user stats for a specific protocol
(define-read-only (get-user-protocol-stats (user principal) (protocol principal))
  (map-get? user-protocol-stats { user: user, protocol: protocol })
)

;; Get score history for user
(define-read-only (get-score-history (user principal))
  (map-get? score-history user)
)

;; Get total registered users
(define-read-only (get-total-users)
  (var-get total-users)
)

;; Get total registered protocols
(define-read-only (get-total-protocols)
  (var-get total-protocols)
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (var-get contract-owner)
)

;; Calculate repayment ratio for a user
(define-read-only (get-repayment-ratio (user principal))
  (match (map-get? user-profiles user)
    profile
      (let (
        (borrowed (get total-borrowed profile))
        (repaid (get total-repaid profile))
      )
        (ok (if (is-eq borrowed u0)
                u100  ;; 100% if never borrowed
                (/ (* repaid u100) borrowed)))
      )
    ERR-USER-NOT-FOUND
  )
)

;; Get comprehensive risk assessment
(define-read-only (get-risk-assessment (user principal))
  (match (map-get? user-profiles user)
    profile
      (let (
        (score (get score profile))
        (liquidations (get liquidations profile))
        (defaults (get defaults profile))
        (repayments (get successful-repayments profile))
        (total-events (+ liquidations (+ defaults repayments)))
        (negative-event-ratio (if (is-eq total-events u0)
                                  u0
                                  (/ (* (+ liquidations defaults) u100) total-events)))
      )
        (ok {
          score: score,
          tier: (if (>= score TIER-EXCELLENT)
                    "excellent"
                    (if (>= score TIER-GOOD)
                        "good"
                        (if (>= score TIER-FAIR)
                            "fair"
                            (if (>= score TIER-POOR)
                                "poor"
                                "high-risk")))),
          liquidations: liquidations,
          defaults: defaults,
          successful-repayments: repayments,
          negative-event-ratio: negative-event-ratio,
          account-age-blocks: (- stacks-block-height (get registration-block profile))
        })
      )
    ERR-USER-NOT-FOUND
  )
)
