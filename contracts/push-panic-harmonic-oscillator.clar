;; Push Panic Harmonic Oscillator Contract
;; Tunes notifications to hit right when you've entered deep work (per EEG-level focus detection)

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-focus-level (err u101))
(define-constant err-alert-not-found (err u102))
(define-constant err-user-not-registered (err u103))
(define-constant err-invalid-interval (err u104))
(define-constant err-already-registered (err u105))
(define-constant err-invalid-phase (err u106))

;; Focus level constants (0-100 scale)
(define-constant max-focus-level u100)
(define-constant deep-work-threshold u75)
(define-constant disruption-multiplier u2)

;; Harmonic oscillation constants
(define-constant base-frequency u1000)
(define-constant phase-shift-increment u314) ;; Approximation of PI * 100
(define-constant amplitude-max u50)

;; Data Variables
(define-data-var alert-counter uint u0)
(define-data-var global-frequency uint base-frequency)
(define-data-var disruption-enabled bool true)

;; Data Maps

;; User focus state tracking
(define-map user-focus-state
  principal
  {
    focus-level: uint,
    last-update: uint,
    deep-work-sessions: uint,
    total-disruptions: uint,
    is-registered: bool
  }
)

;; Alert scheduling system
(define-map scheduled-alerts
  uint
  {
    user: principal,
    trigger-block: uint,
    focus-at-schedule: uint,
    oscillation-phase: uint,
    executed: bool
  }
)

;; Harmonic oscillation state per user
(define-map user-oscillation
  principal
  {
    current-phase: uint,
    amplitude: uint,
    last-trigger-block: uint,
    disruption-count: uint
  }
)

;; Statistical tracking
(define-map disruption-statistics
  principal
  {
    total-alerts: uint,
    successful-disruptions: uint,
    average-focus-at-disruption: uint,
    longest-deep-work-streak: uint
  }
)

;; Read-only functions

;; Get user focus state
(define-read-only (get-focus-state (user principal))
  (default-to
    {
      focus-level: u0,
      last-update: u0,
      deep-work-sessions: u0,
      total-disruptions: u0,
      is-registered: false
    }
    (map-get? user-focus-state user)
  )
)

;; Get scheduled alert details
(define-read-only (get-alert-details (alert-id uint))
  (map-get? scheduled-alerts alert-id)
)

;; Get user oscillation state
(define-read-only (get-oscillation-state (user principal))
  (default-to
    {
      current-phase: u0,
      amplitude: u0,
      last-trigger-block: u0,
      disruption-count: u0
    }
    (map-get? user-oscillation user)
  )
)

;; Get disruption statistics
(define-read-only (get-statistics (user principal))
  (default-to
    {
      total-alerts: u0,
      successful-disruptions: u0,
      average-focus-at-disruption: u0,
      longest-deep-work-streak: u0
    }
    (map-get? disruption-statistics user)
  )
)

;; Calculate harmonic disruption timing
(define-read-only (calculate-disruption-interval (focus-level uint) (phase uint))
  (let
    (
      (focus-factor (/ (* focus-level u10) max-focus-level))
      (phase-modulation (mod phase u360))
      (harmonic-value (+ base-frequency (* focus-factor phase-modulation)))
    )
    harmonic-value
  )
)

;; Check if user is in deep work state
(define-read-only (is-deep-work (user principal))
  (let
    (
      (focus-state (get-focus-state user))
      (focus (get focus-level focus-state))
    )
    (>= focus deep-work-threshold)
  )
)

;; Get current alert counter
(define-read-only (get-alert-counter)
  (var-get alert-counter)
)

;; Get global frequency
(define-read-only (get-global-frequency)
  (var-get global-frequency)
)

;; Public functions

;; Register user in the system
(define-public (register-user)
  (let
    (
      (existing-state (map-get? user-focus-state tx-sender))
      (current-block stacks-block-height)
    )
    (asserts! (is-none existing-state) err-already-registered)
    (map-set user-focus-state tx-sender
      {
        focus-level: u0,
        last-update: current-block,
        deep-work-sessions: u0,
        total-disruptions: u0,
        is-registered: true
      }
    )
    (map-set user-oscillation tx-sender
      {
        current-phase: u0,
        amplitude: u25,
        last-trigger-block: current-block,
        disruption-count: u0
      }
    )
    (map-set disruption-statistics tx-sender
      {
        total-alerts: u0,
        successful-disruptions: u0,
        average-focus-at-disruption: u0,
        longest-deep-work-streak: u0
      }
    )
    (ok true)
  )
)

;; Update user focus level
(define-public (update-focus-level (new-level uint))
  (let
    (
      (current-state (get-focus-state tx-sender))
      (current-block stacks-block-height)
    )
    (asserts! (get is-registered current-state) err-user-not-registered)
    (asserts! (<= new-level max-focus-level) err-invalid-focus-level)
    (map-set user-focus-state tx-sender
      (merge current-state
        {
          focus-level: new-level,
          last-update: current-block,
          deep-work-sessions: (if (>= new-level deep-work-threshold)
            (+ (get deep-work-sessions current-state) u1)
            (get deep-work-sessions current-state)
          )
        }
      )
    )
    (ok new-level)
  )
)

;; Schedule an alert based on harmonic oscillation
(define-public (schedule-harmonic-alert)
  (let
    (
      (current-state (get-focus-state tx-sender))
      (osc-state (get-oscillation-state tx-sender))
      (alert-id (+ (var-get alert-counter) u1))
      (current-phase (get current-phase osc-state))
      (new-phase (+ current-phase phase-shift-increment))
      (interval (calculate-disruption-interval (get focus-level current-state) current-phase))
      (current-block stacks-block-height)
      (trigger-block (+ current-block interval))
    )
    (asserts! (get is-registered current-state) err-user-not-registered)
    
    ;; Update alert counter
    (var-set alert-counter alert-id)
    
    ;; Schedule the alert
    (map-set scheduled-alerts alert-id
      {
        user: tx-sender,
        trigger-block: trigger-block,
        focus-at-schedule: (get focus-level current-state),
        oscillation-phase: current-phase,
        executed: false
      }
    )
    
    ;; Update oscillation state
    (map-set user-oscillation tx-sender
      (merge osc-state
        {
          current-phase: (mod new-phase u360),
          last-trigger-block: current-block
        }
      )
    )
    
    (ok alert-id)
  )
)

;; Execute a scheduled alert (trigger disruption)
(define-public (execute-alert (alert-id uint))
  (let
    (
      (alert-data (unwrap! (map-get? scheduled-alerts alert-id) err-alert-not-found))
      (user (get user alert-data))
      (current-state (get-focus-state user))
      (stats (get-statistics user))
      (osc-state (get-oscillation-state user))
      (current-block stacks-block-height)
    )
    (asserts! (not (get executed alert-data)) err-alert-not-found)
    (asserts! (>= current-block (get trigger-block alert-data)) err-invalid-interval)
    
    ;; Mark alert as executed
    (map-set scheduled-alerts alert-id
      (merge alert-data { executed: true })
    )
    
    ;; Update disruption count
    (map-set user-focus-state user
      (merge current-state
        {
          total-disruptions: (+ (get total-disruptions current-state) u1)
        }
      )
    )
    
    ;; Update statistics
    (map-set disruption-statistics user
      (merge stats
        {
          total-alerts: (+ (get total-alerts stats) u1),
          successful-disruptions: (if (>= (get focus-level current-state) deep-work-threshold)
            (+ (get successful-disruptions stats) u1)
            (get successful-disruptions stats)
          )
        }
      )
    )
    
    ;; Update oscillation disruption count
    (map-set user-oscillation user
      (merge osc-state
        {
          disruption-count: (+ (get disruption-count osc-state) u1)
        }
      )
    )
    
    (ok true)
  )
)

;; Adjust harmonic amplitude
(define-public (adjust-amplitude (new-amplitude uint))
  (let
    (
      (osc-state (get-oscillation-state tx-sender))
      (current-state (get-focus-state tx-sender))
    )
    (asserts! (get is-registered current-state) err-user-not-registered)
    (asserts! (<= new-amplitude amplitude-max) err-invalid-phase)
    (map-set user-oscillation tx-sender
      (merge osc-state { amplitude: new-amplitude })
    )
    (ok new-amplitude)
  )
)

;; Admin: Toggle disruption system
(define-public (toggle-disruption)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set disruption-enabled (not (var-get disruption-enabled)))
    (ok (var-get disruption-enabled))
  )
)

;; Admin: Update global frequency
(define-public (update-global-frequency (new-frequency uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-frequency u0) err-invalid-interval)
    (var-set global-frequency new-frequency)
    (ok new-frequency)
  )
)

;; title: push-panic-harmonic-oscillator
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

