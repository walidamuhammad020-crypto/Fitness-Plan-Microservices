;; title: cardio-circuit-breaker
;; version: 1.0.0
;; summary: Implements a circuit breaker pattern for cardio workouts to prevent overexertion
;; description: Trips at 130 bpm to prevent progress and ensure user safety during cardio exercises

;; traits
;;

;; token definitions
;;

;; constants
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_HEART_RATE (err u101))
(define-constant ERR_CIRCUIT_BREAKER_ACTIVE (err u102))
(define-constant ERR_SESSION_NOT_FOUND (err u103))
(define-constant ERR_INVALID_DURATION (err u104))
(define-constant ERR_INVALID_WORKOUT_TYPE (err u105))

(define-constant MAX_HEART_RATE u130)
(define-constant MIN_HEART_RATE u60)
(define-constant MAX_SESSION_DURATION u7200) ;; 2 hours in seconds
(define-constant COOLDOWN_PERIOD u300) ;; 5 minutes cooldown

;; data vars
(define-data-var next-session-id uint u1)
(define-data-var contract-owner principal tx-sender)

;; data maps
(define-map workout-sessions 
  { user: principal, session-id: uint }
  {
    start-time: uint,
    end-time: (optional uint),
    workout-type: (string-ascii 20),
    current-heart-rate: uint,
    max-heart-rate: uint,
    duration: uint,
    calories-burned: uint,
    circuit-breaker-triggered: bool,
    is-active: bool
  }
)

(define-map user-stats
  { user: principal }
  {
    total-sessions: uint,
    total-duration: uint,
    total-calories: uint,
    circuit-breaker-count: uint,
    last-session-end: uint,
    safety-override-enabled: bool
  }
)

(define-map heart-rate-history
  { user: principal, session-id: uint, timestamp: uint }
  {
    heart-rate: uint,
    workout-intensity: (string-ascii 10)
  }
)

;; private functions
(define-private (is-authorized (user principal))
  (or (is-eq user tx-sender) (is-eq tx-sender (var-get contract-owner)))
)

(define-private (calculate-workout-intensity (heart-rate uint))
  (if (<= heart-rate u100)
    "low"
    (if (<= heart-rate u120)
      "moderate"
      "high"
    )
  )
)

(define-private (calculate-calories (duration uint) (avg-heart-rate uint))
  (let ((base-rate (/ (* duration avg-heart-rate) u100)))
    (if (> avg-heart-rate u120)
      (+ base-rate (/ base-rate u2))
      base-rate
    )
  )
)

(define-private (is-circuit-breaker-active (user principal))
  (let ((user-data (default-to 
    { total-sessions: u0, total-duration: u0, total-calories: u0, circuit-breaker-count: u0, last-session-end: u0, safety-override-enabled: false }
    (map-get? user-stats { user: user })
  )))
    (and 
      (> (get circuit-breaker-count user-data) u0)
      (< (- stacks-block-height (get last-session-end user-data)) COOLDOWN_PERIOD)
      (not (get safety-override-enabled user-data))
    )
  )
)

(define-private (trigger-circuit-breaker (user principal) (session-id uint))
  (let ((session-data (unwrap! (map-get? workout-sessions { user: user, session-id: session-id }) false))
        (user-data (default-to 
          { total-sessions: u0, total-duration: u0, total-calories: u0, circuit-breaker-count: u0, last-session-end: u0, safety-override-enabled: false }
          (map-get? user-stats { user: user })
        )))
    (begin
      ;; Update session to mark circuit breaker triggered
      (map-set workout-sessions { user: user, session-id: session-id }
        (merge session-data { circuit-breaker-triggered: true, is-active: false, end-time: (some stacks-block-height) })
      )
      ;; Update user stats
      (map-set user-stats { user: user }
        (merge user-data { circuit-breaker-count: (+ (get circuit-breaker-count user-data) u1), last-session-end: stacks-block-height })
      )
      true
    )
  )
)

;; public functions

;; Start a new workout session
(define-public (start-workout-session (workout-type (string-ascii 20)))
  (let ((session-id (var-get next-session-id))
        (user tx-sender))
    (begin
      ;; Check if circuit breaker is active
      (asserts! (not (is-circuit-breaker-active user)) ERR_CIRCUIT_BREAKER_ACTIVE)
      
      ;; Validate workout type
      (asserts! (> (len workout-type) u0) ERR_INVALID_WORKOUT_TYPE)
      
      ;; Create new session
      (map-set workout-sessions { user: user, session-id: session-id }
        {
          start-time: stacks-block-height,
          end-time: none,
          workout-type: workout-type,
          current-heart-rate: u0,
          max-heart-rate: u0,
          duration: u0,
          calories-burned: u0,
          circuit-breaker-triggered: false,
          is-active: true
        }
      )
      
      ;; Increment session ID for next use
      (var-set next-session-id (+ session-id u1))
      
      (ok session-id)
    )
  )
)

;; Update heart rate during workout
(define-public (update-heart-rate (session-id uint) (heart-rate uint))
  (let ((user tx-sender)
        (session-data (unwrap! (map-get? workout-sessions { user: user, session-id: session-id }) ERR_SESSION_NOT_FOUND)))
    (begin
      ;; Validate heart rate range
      (asserts! (and (>= heart-rate MIN_HEART_RATE) (<= heart-rate u220)) ERR_INVALID_HEART_RATE)
      
      ;; Check if session is active
      (asserts! (get is-active session-data) ERR_SESSION_NOT_FOUND)
      
      ;; Record heart rate in history
      (map-set heart-rate-history { user: user, session-id: session-id, timestamp: stacks-block-height }
        {
          heart-rate: heart-rate,
          workout-intensity: (calculate-workout-intensity heart-rate)
        }
      )
      
      ;; Update session with current heart rate
      (map-set workout-sessions { user: user, session-id: session-id }
        (merge session-data {
          current-heart-rate: heart-rate,
          max-heart-rate: (if (> heart-rate (get max-heart-rate session-data)) heart-rate (get max-heart-rate session-data))
        })
      )
      
      ;; Check if circuit breaker should trigger
      (if (> heart-rate MAX_HEART_RATE)
        (begin
          (trigger-circuit-breaker user session-id)
          ERR_CIRCUIT_BREAKER_ACTIVE
        )
        (ok true)
      )
    )
  )
)

;; End workout session
(define-public (end-workout-session (session-id uint))
  (let ((user tx-sender)
        (session-data (unwrap! (map-get? workout-sessions { user: user, session-id: session-id }) ERR_SESSION_NOT_FOUND))
        (duration (- stacks-block-height (get start-time session-data)))
        (calories (calculate-calories duration (get current-heart-rate session-data)))
        (user-data (default-to 
          { total-sessions: u0, total-duration: u0, total-calories: u0, circuit-breaker-count: u0, last-session-end: u0, safety-override-enabled: false }
          (map-get? user-stats { user: user })
        )))
    (begin
      ;; Validate session is active
      (asserts! (get is-active session-data) ERR_SESSION_NOT_FOUND)
      
      ;; Validate duration
      (asserts! (<= duration MAX_SESSION_DURATION) ERR_INVALID_DURATION)
      
      ;; Update session
      (map-set workout-sessions { user: user, session-id: session-id }
        (merge session-data {
          end-time: (some stacks-block-height),
          duration: duration,
          calories-burned: calories,
          is-active: false
        })
      )
      
      ;; Update user stats
      (map-set user-stats { user: user }
        (merge user-data {
          total-sessions: (+ (get total-sessions user-data) u1),
          total-duration: (+ (get total-duration user-data) duration),
          total-calories: (+ (get total-calories user-data) calories),
          last-session-end: stacks-block-height
        })
      )
      
      (ok { duration: duration, calories: calories })
    )
  )
)

;; Enable safety override (only for contract owner)
(define-public (enable-safety-override (user principal))
  (let ((user-data (default-to 
    { total-sessions: u0, total-duration: u0, total-calories: u0, circuit-breaker-count: u0, last-session-end: u0, safety-override-enabled: false }
    (map-get? user-stats { user: user })
  )))
    (begin
      (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
      
      (map-set user-stats { user: user }
        (merge user-data { safety-override-enabled: true })
      )
      
      (ok true)
    )
  )
)

;; Disable safety override
(define-public (disable-safety-override)
  (let ((user tx-sender)
        (user-data (default-to 
          { total-sessions: u0, total-duration: u0, total-calories: u0, circuit-breaker-count: u0, last-session-end: u0, safety-override-enabled: false }
          (map-get? user-stats { user: user })
        )))
    (begin
      (map-set user-stats { user: user }
        (merge user-data { safety-override-enabled: false })
      )
      
      (ok true)
    )
  )
)

;; read only functions

(define-read-only (get-session-data (user principal) (session-id uint))
  (map-get? workout-sessions { user: user, session-id: session-id })
)

(define-read-only (get-user-stats (user principal))
  (map-get? user-stats { user: user })
)

(define-read-only (get-heart-rate-history (user principal) (session-id uint) (timestamp uint))
  (map-get? heart-rate-history { user: user, session-id: session-id, timestamp: timestamp })
)

(define-read-only (is-circuit-breaker-triggered (user principal))
  (is-circuit-breaker-active user)
)

(define-read-only (get-current-session-id)
  (var-get next-session-id)
)

