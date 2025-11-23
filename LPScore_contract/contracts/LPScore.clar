;; title: LPScore
;; version: 1.0.0
;; summary: Liquidity Provider Reputation and Performance Tracking System
;; description: Tracks LP pool stability, impermanent loss management, and long-term position performance with oracle-based metrics

;; traits
;;

;; token definitions
;;

;; constants
;;
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-POOL (err u101))
(define-constant ERR-POSITION-NOT-FOUND (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-ORACLE-NOT-FOUND (err u104))
(define-constant ERR-ALREADY-EXISTS (err u105))
(define-constant ERR-INVALID-SCORE (err u106))
(define-constant ERR-POOL-NOT-ACTIVE (err u107))

;; Scoring weights (out of 100)
(define-constant WEIGHT-STABILITY u40)
(define-constant WEIGHT-IL-MANAGEMENT u30)
(define-constant WEIGHT-DURATION u30)

;; Performance thresholds
(define-constant MIN-DURATION-FOR-BONUS u4320) ;; ~30 days in blocks
(define-constant STABILITY-THRESHOLD u80) ;; 80% stability score threshold
(define-constant MAX-SCORE u100)

;; data vars
;;
(define-data-var next-pool-id uint u0)
(define-data-var next-position-id uint u0)
(define-data-var oracle-enabled bool true)

;; data maps
;;

;; Pool registry - tracks liquidity pools
(define-map pools
    { pool-id: uint }
    {
        pool-name: (string-ascii 50),
        token-a: principal,
        token-b: principal,
        creator: principal,
        is-active: bool,
        total-liquidity: uint,
        created-at: uint
    }
)

;; LP Positions - tracks individual liquidity provider positions
(define-map positions
    { position-id: uint }
    {
        pool-id: uint,
        provider: principal,
        liquidity-amount: uint,
        entry-price-ratio: uint, ;; ratio * 1000000 for precision
        entry-block: uint,
        exit-block: (optional uint),
        is-active: bool
    }
)

;; LP Scores - reputation and performance metrics
(define-map lp-scores
    { provider: principal, pool-id: uint }
    {
        stability-score: uint, ;; 0-100
        il-management-score: uint, ;; 0-100
        duration-score: uint, ;; 0-100
        overall-score: uint, ;; 0-100
        total-positions: uint,
        active-positions: uint,
        total-liquidity-provided: uint,
        last-updated: uint
    }
)

;; Performance Oracle Data - tracks price ratios and metrics
(define-map oracle-data
    { pool-id: uint, block-height: uint }
    {
        price-ratio: uint, ;; ratio * 1000000 for precision
        total-volume: uint,
        volatility-index: uint, ;; 0-100
        reporter: principal
    }
)

;; Pool Performance Metrics
(define-map pool-metrics
    { pool-id: uint }
    {
        avg-volatility: uint,
        total-volume: uint,
        avg-il-rate: uint, ;; impermanent loss rate * 1000
        participant-count: uint
    }
)

;; Provider position lookup
(define-map provider-positions
    { provider: principal }
    { position-ids: (list 100 uint) }
)

;; public functions
;;

;; Register a new liquidity pool
(define-public (register-pool (pool-name (string-ascii 50)) (token-a principal) (token-b principal))
    (let
        (
            (pool-id (var-get next-pool-id))
        )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

        (map-set pools
            { pool-id: pool-id }
            {
                pool-name: pool-name,
                token-a: token-a,
                token-b: token-b,
                creator: tx-sender,
                is-active: true,
                total-liquidity: u0,
                created-at: stacks-block-height
            }
        )

        (map-set pool-metrics
            { pool-id: pool-id }
            {
                avg-volatility: u0,
                total-volume: u0,
                avg-il-rate: u0,
                participant-count: u0
            }
        )

        (var-set next-pool-id (+ pool-id u1))
        (ok pool-id)
    )
)

;; Open a liquidity position
(define-public (open-position (pool-id uint) (liquidity-amount uint) (entry-price-ratio uint))
    (let
        (
            (position-id (var-get next-position-id))
            (pool (unwrap! (map-get? pools { pool-id: pool-id }) ERR-INVALID-POOL))
            (provider tx-sender)
        )
        (asserts! (get is-active pool) ERR-POOL-NOT-ACTIVE)
        (asserts! (> liquidity-amount u0) ERR-INVALID-AMOUNT)

        ;; Create position
        (map-set positions
            { position-id: position-id }
            {
                pool-id: pool-id,
                provider: provider,
                liquidity-amount: liquidity-amount,
                entry-price-ratio: entry-price-ratio,
                entry-block: stacks-block-height,
                exit-block: none,
                is-active: true
            }
        )

        ;; Update pool total liquidity
        (map-set pools
            { pool-id: pool-id }
            (merge pool { total-liquidity: (+ (get total-liquidity pool) liquidity-amount) })
        )

        ;; Add position to provider's list
        (add-position-to-provider provider position-id)

        ;; Initialize or update LP score
        (try! (initialize-or-update-score provider pool-id liquidity-amount))

        (var-set next-position-id (+ position-id u1))
        (ok position-id)
    )
)

;; Close a liquidity position
(define-public (close-position (position-id uint) (exit-price-ratio uint))
    (let
        (
            (position (unwrap! (map-get? positions { position-id: position-id }) ERR-POSITION-NOT-FOUND))
            (provider (get provider position))
            (pool-id (get pool-id position))
        )
        (asserts! (is-eq tx-sender provider) ERR-NOT-AUTHORIZED)
        (asserts! (get is-active position) ERR-POSITION-NOT-FOUND)

        ;; Update position
        (map-set positions
            { position-id: position-id }
            (merge position {
                exit-block: (some stacks-block-height),
                is-active: false
            })
        )

        ;; Calculate and update scores
        (try! (calculate-position-performance position-id exit-price-ratio))

        (ok true)
    )
)

;; Submit oracle data for a pool
(define-public (submit-oracle-data (pool-id uint) (price-ratio uint) (volume uint) (volatility-index uint))
    (let
        (
            (pool (unwrap! (map-get? pools { pool-id: pool-id }) ERR-INVALID-POOL))
        )
        (asserts! (get is-active pool) ERR-POOL-NOT-ACTIVE)
        (asserts! (<= volatility-index u100) ERR-INVALID-SCORE)
        (asserts! (var-get oracle-enabled) ERR-NOT-AUTHORIZED)

        (map-set oracle-data
            { pool-id: pool-id, block-height: stacks-block-height }
            {
                price-ratio: price-ratio,
                total-volume: volume,
                volatility-index: volatility-index,
                reporter: tx-sender
            }
        )

        ;; Update pool metrics
        (try! (update-pool-metrics pool-id volatility-index volume))

        (ok true)
    )
)

;; Update LP score based on performance
(define-public (update-lp-score (provider principal) (pool-id uint))
    (let
        (
            (score (unwrap! (map-get? lp-scores { provider: provider, pool-id: pool-id }) ERR-POSITION-NOT-FOUND))
        )
        ;; Recalculate scores based on current metrics
        (let
            (
                (new-overall-score (calculate-overall-score
                    (get stability-score score)
                    (get il-management-score score)
                    (get duration-score score)
                ))
            )
            (map-set lp-scores
                { provider: provider, pool-id: pool-id }
                (merge score {
                    overall-score: new-overall-score,
                    last-updated: stacks-block-height
                })
            )
            (ok new-overall-score)
        )
    )
)

;; Admin function to toggle pool status
(define-public (toggle-pool-status (pool-id uint))
    (let
        (
            (pool (unwrap! (map-get? pools { pool-id: pool-id }) ERR-INVALID-POOL))
        )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

        (map-set pools
            { pool-id: pool-id }
            (merge pool { is-active: (not (get is-active pool)) })
        )
        (ok true)
    )
)

;; Admin function to toggle oracle
(define-public (set-oracle-enabled (enabled bool))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (var-set oracle-enabled enabled)
        (ok true)
    )
)

;; read only functions
;;

;; Get pool information
(define-read-only (get-pool (pool-id uint))
    (map-get? pools { pool-id: pool-id })
)

;; Get position details
(define-read-only (get-position (position-id uint))
    (map-get? positions { position-id: position-id })
)

;; Get LP score for a provider in a specific pool
(define-read-only (get-lp-score (provider principal) (pool-id uint))
    (map-get? lp-scores { provider: provider, pool-id: pool-id })
)

;; Get oracle data for a pool at a specific block
(define-read-only (get-oracle-data (pool-id uint) (block-height-param uint))
    (map-get? oracle-data { pool-id: pool-id, block-height: block-height-param })
)

;; Get pool metrics
(define-read-only (get-pool-metrics (pool-id uint))
    (map-get? pool-metrics { pool-id: pool-id })
)

;; Get provider's positions
(define-read-only (get-provider-positions (provider principal))
    (map-get? provider-positions { provider: provider })
)

;; Get current pool ID counter
(define-read-only (get-next-pool-id)
    (var-get next-pool-id)
)

;; Get current position ID counter
(define-read-only (get-next-position-id)
    (var-get next-position-id)
)

;; Calculate impermanent loss for a position
(define-read-only (calculate-impermanent-loss (entry-ratio uint) (exit-ratio uint))
    (let
        (
            (ratio-change (if (> exit-ratio entry-ratio)
                (/ (* (- exit-ratio entry-ratio) u1000000) entry-ratio)
                (/ (* (- entry-ratio exit-ratio) u1000000) entry-ratio)
            ))
            ;; Simplified IL calculation: IL approx (ratio_change^2) / 4
            (il-rate (/ (* ratio-change ratio-change) u4000000))
        )
        il-rate
    )
)

;; Check if provider has positions in pool
(define-read-only (has-position-in-pool (provider principal) (pool-id uint))
    (is-some (map-get? lp-scores { provider: provider, pool-id: pool-id }))
)

;; private functions
;;

;; Initialize or update LP score
(define-private (initialize-or-update-score (provider principal) (pool-id uint) (liquidity-amount uint))
    (match (map-get? lp-scores { provider: provider, pool-id: pool-id })
        existing-score
        ;; Update existing score
        (begin
            (map-set lp-scores
                { provider: provider, pool-id: pool-id }
                (merge existing-score {
                    total-positions: (+ (get total-positions existing-score) u1),
                    active-positions: (+ (get active-positions existing-score) u1),
                    total-liquidity-provided: (+ (get total-liquidity-provided existing-score) liquidity-amount),
                    last-updated: stacks-block-height
                })
            )
            (ok true)
        )
        ;; Create new score entry
        (begin
            (map-set lp-scores
                { provider: provider, pool-id: pool-id }
                {
                    stability-score: u50, ;; Initial neutral score
                    il-management-score: u50,
                    duration-score: u0,
                    overall-score: u33,
                    total-positions: u1,
                    active-positions: u1,
                    total-liquidity-provided: liquidity-amount,
                    last-updated: stacks-block-height
                }
            )
            ;; Update pool participant count
            (let
                (
                    (metrics (unwrap! (map-get? pool-metrics { pool-id: pool-id }) ERR-INVALID-POOL))
                )
                (map-set pool-metrics
                    { pool-id: pool-id }
                    (merge metrics { participant-count: (+ (get participant-count metrics) u1) })
                )
                (ok true)
            )
        )
    )
)

;; Calculate position performance and update scores
(define-private (calculate-position-performance (position-id uint) (exit-price-ratio uint))
    (let
        (
            (position (unwrap! (map-get? positions { position-id: position-id }) ERR-POSITION-NOT-FOUND))
            (provider (get provider position))
            (pool-id (get pool-id position))
            (duration (- stacks-block-height (get entry-block position)))
            (score (unwrap! (map-get? lp-scores { provider: provider, pool-id: pool-id }) ERR-POSITION-NOT-FOUND))

            ;; Calculate metrics
            (il-rate (calculate-impermanent-loss (get entry-price-ratio position) exit-price-ratio))
            (stability-score (calculate-stability-score duration il-rate))
            (il-management-score (calculate-il-score il-rate))
            (duration-score (calculate-duration-score duration))
            (overall-score (calculate-overall-score stability-score il-management-score duration-score))
        )
        ;; Update scores with weighted average of old and new scores
        (map-set lp-scores
            { provider: provider, pool-id: pool-id }
            {
                stability-score: (/ (+ (get stability-score score) stability-score) u2),
                il-management-score: (/ (+ (get il-management-score score) il-management-score) u2),
                duration-score: (/ (+ (get duration-score score) duration-score) u2),
                overall-score: (/ (+ (get overall-score score) overall-score) u2),
                total-positions: (get total-positions score),
                active-positions: (- (get active-positions score) u1),
                total-liquidity-provided: (get total-liquidity-provided score),
                last-updated: stacks-block-height
            }
        )
        (ok true)
    )
)

;; Calculate stability score based on duration and IL
(define-private (calculate-stability-score (duration uint) (il-rate uint))
    (let
        (
            ;; Higher duration and lower IL = better stability
            (duration-bonus (if (> duration MIN-DURATION-FOR-BONUS) u20 u0))
            ;; IL penalty: higher IL reduces score
            (il-penalty (/ il-rate u10000)) ;; Scale IL impact
            (base-score u80)
        )
        (if (> (+ base-score duration-bonus) il-penalty)
            (- (+ base-score duration-bonus) il-penalty)
            u0
        )
    )
)

;; Calculate IL management score
(define-private (calculate-il-score (il-rate uint))
    ;; Lower IL rate = higher score
    (let
        (
            (max-il u500000) ;; 50% IL as max reference
            (score (if (> il-rate max-il)
                u0
                (- u100 (/ (* il-rate u100) max-il))
            ))
        )
        score
    )
)

;; Calculate duration score
(define-private (calculate-duration-score (duration uint))
    ;; Reward longer positions
    (let
        (
            (score (if (>= duration (* MIN-DURATION-FOR-BONUS u4))
                u100
                (/ (* duration u100) (* MIN-DURATION-FOR-BONUS u4))
            ))
        )
        (if (> score u100) u100 score)
    )
)

;; Calculate overall score with weights
(define-private (calculate-overall-score (stability uint) (il-management uint) (duration uint))
    (/
        (+
            (* stability WEIGHT-STABILITY)
            (* il-management WEIGHT-IL-MANAGEMENT)
            (* duration WEIGHT-DURATION)
        )
        u100
    )
)

;; Update pool metrics
(define-private (update-pool-metrics (pool-id uint) (volatility uint) (volume uint))
    (let
        (
            (metrics (unwrap! (map-get? pool-metrics { pool-id: pool-id }) ERR-INVALID-POOL))
            (current-vol (get avg-volatility metrics))
            (current-volume (get total-volume metrics))
            ;; Simple moving average for volatility
            (new-avg-vol (/ (+ current-vol volatility) u2))
        )
        (map-set pool-metrics
            { pool-id: pool-id }
            (merge metrics {
                avg-volatility: new-avg-vol,
                total-volume: (+ current-volume volume)
            })
        )
        (ok true)
    )
)

;; Add position to provider's list
(define-private (add-position-to-provider (provider principal) (position-id uint))
    (match (map-get? provider-positions { provider: provider })
        existing-positions
        (map-set provider-positions
            { provider: provider }
            { position-ids: (unwrap-panic (as-max-len? (append (get position-ids existing-positions) position-id) u100)) }
        )
        (map-set provider-positions
            { provider: provider }
            { position-ids: (list position-id) }
        )
    )
)
