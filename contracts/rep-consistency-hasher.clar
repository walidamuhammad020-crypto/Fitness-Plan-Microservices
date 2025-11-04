;; title: rep-consistency-hasher
;; version: 1.0.0
;; summary: Validates workout repetition consistency by generating unique hashes
;; description: Ensures every set is a unique count and prevents duplicate rep tracking

;; traits
;;

;; token definitions
;;

;; constants
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_INVALID_REP_COUNT (err u201))
(define-constant ERR_DUPLICATE_SET_HASH (err u202))
(define-constant ERR_WORKOUT_NOT_FOUND (err u203))
(define-constant ERR_SET_NOT_FOUND (err u204))
(define-constant ERR_INVALID_WEIGHT (err u205))
(define-constant ERR_INVALID_EXERCISE (err u206))
(define-constant ERR_WORKOUT_ALREADY_COMPLETED (err u207))

(define-constant MAX_REPS_PER_SET u100)
(define-constant MIN_REPS_PER_SET u1)
(define-constant MAX_SETS_PER_WORKOUT u50)
(define-constant MAX_WEIGHT u1000) ;; max weight in units (kg or lbs)

;; data vars
(define-data-var next-workout-id uint u1)
(define-data-var next-set-id uint u1)
(define-data-var contract-owner principal tx-sender)

;; data maps
(define-map workout-sessions
  { user: principal, workout-id: uint }
  {
    exercise-name: (string-ascii 30),
    start-time: uint,
    end-time: (optional uint),
    total-sets: uint,
    total-reps: uint,
    total-volume: uint,
    is-completed: bool,
    workout-hash: (buff 32)
  }
)

(define-map set-records
  { user: principal, workout-id: uint, set-id: uint }
  {
    rep-count: uint,
    weight: uint,
    rest-time: uint,
    timestamp: uint,
    set-hash: (buff 32),
    is-valid: bool,
    notes: (string-ascii 50)
  }
)

(define-map set-hash-registry
  { set-hash: (buff 32) }
  {
    user: principal,
    workout-id: uint,
    set-id: uint,
    used-at: uint
  }
)

(define-map user-exercise-stats
  { user: principal, exercise-name: (string-ascii 30) }
  {
    total-workouts: uint,
    total-sets: uint,
    total-reps: uint,
    max-weight: uint,
    personal-best-reps: uint,
    last-workout-time: uint
  }
)

(define-map user-achievements
  { user: principal }
  {
    total-workouts: uint,
    total-sets: uint,
    total-reps: uint,
    unique-exercises: uint,
    consistency-score: uint
  }
)

;; private functions
(define-private (is-owner (user principal))
  (is-eq user tx-sender)
)

(define-private (generate-set-hash (user principal) (workout-id uint) (set-id uint) (rep-count uint) (weight uint) (timestamp uint))
  (sha256 (concat 
    (concat 
      (concat (unwrap-panic (to-consensus-buff? user)) (unwrap-panic (to-consensus-buff? workout-id)))
      (concat (unwrap-panic (to-consensus-buff? set-id)) (unwrap-panic (to-consensus-buff? rep-count)))
    )
    (concat (unwrap-panic (to-consensus-buff? weight)) (unwrap-panic (to-consensus-buff? timestamp)))
  ))
)

(define-private (is-hash-unique (set-hash (buff 32)))
  (is-none (map-get? set-hash-registry { set-hash: set-hash }))
)

(define-private (calculate-volume (rep-count uint) (weight uint))
  (* rep-count weight)
)

(define-private (validate-rep-count (rep-count uint))
  (and (>= rep-count MIN_REPS_PER_SET) (<= rep-count MAX_REPS_PER_SET))
)

(define-private (validate-weight (weight uint))
  (<= weight MAX_WEIGHT)
)

(define-private (update-user-achievements (user principal) (sets-added uint) (reps-added uint))
  (let ((achievements (default-to
    { total-workouts: u0, total-sets: u0, total-reps: u0, unique-exercises: u0, consistency-score: u0 }
    (map-get? user-achievements { user: user })
  )))
    (map-set user-achievements { user: user }
      (merge achievements {
        total-sets: (+ (get total-sets achievements) sets-added),
        total-reps: (+ (get total-reps achievements) reps-added)
      })
    )
  )
)

;; public functions

;; Start a new workout session
(define-public (start-workout (exercise-name (string-ascii 30)))
  (let ((workout-id (var-get next-workout-id))
        (user tx-sender)
        (initial-hash (sha256 (concat 
          (unwrap-panic (to-consensus-buff? user)) 
          (unwrap-panic (to-consensus-buff? workout-id))
        ))))
    (begin
      ;; Validate exercise name
      (asserts! (> (len exercise-name) u0) ERR_INVALID_EXERCISE)
      
      ;; Create new workout session
      (map-set workout-sessions { user: user, workout-id: workout-id }
        {
          exercise-name: exercise-name,
          start-time: stacks-block-height,
          end-time: none,
          total-sets: u0,
          total-reps: u0,
          total-volume: u0,
          is-completed: false,
          workout-hash: initial-hash
        }
      )
      
      ;; Increment workout ID
      (var-set next-workout-id (+ workout-id u1))
      
      (ok workout-id)
    )
  )
)

;; Record a set with automatic hash generation and validation
(define-public (record-set (workout-id uint) (rep-count uint) (weight uint) (rest-time uint) (notes (string-ascii 50)))
  (let ((user tx-sender)
        (set-id (var-get next-set-id))
        (workout-data (unwrap! (map-get? workout-sessions { user: user, workout-id: workout-id }) ERR_WORKOUT_NOT_FOUND))
        (set-hash (generate-set-hash user workout-id set-id rep-count weight stacks-block-height))
        (volume (calculate-volume rep-count weight)))
    (begin
      ;; Validate workout is not completed
      (asserts! (not (get is-completed workout-data)) ERR_WORKOUT_ALREADY_COMPLETED)
      
      ;; Validate rep count
      (asserts! (validate-rep-count rep-count) ERR_INVALID_REP_COUNT)
      
      ;; Validate weight
      (asserts! (validate-weight weight) ERR_INVALID_WEIGHT)
      
      ;; Check for duplicate hash
      (asserts! (is-hash-unique set-hash) ERR_DUPLICATE_SET_HASH)
      
      ;; Validate max sets per workout
      (asserts! (< (get total-sets workout-data) MAX_SETS_PER_WORKOUT) ERR_INVALID_REP_COUNT)
      
      ;; Record set
      (map-set set-records { user: user, workout-id: workout-id, set-id: set-id }
        {
          rep-count: rep-count,
          weight: weight,
          rest-time: rest-time,
          timestamp: stacks-block-height,
          set-hash: set-hash,
          is-valid: true,
          notes: notes
        }
      )
      
      ;; Register hash
      (map-set set-hash-registry { set-hash: set-hash }
        {
          user: user,
          workout-id: workout-id,
          set-id: set-id,
          used-at: stacks-block-height
        }
      )
      
      ;; Update workout totals
      (map-set workout-sessions { user: user, workout-id: workout-id }
        (merge workout-data {
          total-sets: (+ (get total-sets workout-data) u1),
          total-reps: (+ (get total-reps workout-data) rep-count),
          total-volume: (+ (get total-volume workout-data) volume)
        })
      )
      
      ;; Increment set ID
      (var-set next-set-id (+ set-id u1))
      
      ;; Update user achievements
      (update-user-achievements user u1 rep-count)
      
      (ok { set-id: set-id, set-hash: set-hash, volume: volume })
    )
  )
)

;; Complete workout session
(define-public (complete-workout (workout-id uint))
  (let ((user tx-sender)
        (workout-data (unwrap! (map-get? workout-sessions { user: user, workout-id: workout-id }) ERR_WORKOUT_NOT_FOUND))
        (exercise-name (get exercise-name workout-data))
        (exercise-stats (default-to
          { total-workouts: u0, total-sets: u0, total-reps: u0, max-weight: u0, personal-best-reps: u0, last-workout-time: u0 }
          (map-get? user-exercise-stats { user: user, exercise-name: exercise-name })
        ))
        (achievements (default-to
          { total-workouts: u0, total-sets: u0, total-reps: u0, unique-exercises: u0, consistency-score: u0 }
          (map-get? user-achievements { user: user })
        )))
    (begin
      ;; Validate workout is not already completed
      (asserts! (not (get is-completed workout-data)) ERR_WORKOUT_ALREADY_COMPLETED)
      
      ;; Validate at least one set was recorded
      (asserts! (> (get total-sets workout-data) u0) ERR_SET_NOT_FOUND)
      
      ;; Mark workout as completed
      (map-set workout-sessions { user: user, workout-id: workout-id }
        (merge workout-data {
          end-time: (some stacks-block-height),
          is-completed: true
        })
      )
      
      ;; Update exercise stats
      (map-set user-exercise-stats { user: user, exercise-name: exercise-name }
        (merge exercise-stats {
          total-workouts: (+ (get total-workouts exercise-stats) u1),
          total-sets: (+ (get total-sets exercise-stats) (get total-sets workout-data)),
          total-reps: (+ (get total-reps exercise-stats) (get total-reps workout-data)),
          last-workout-time: stacks-block-height
        })
      )
      
      ;; Update user achievements
      (map-set user-achievements { user: user }
        (merge achievements {
          total-workouts: (+ (get total-workouts achievements) u1),
          consistency-score: (+ (get consistency-score achievements) u10)
        })
      )
      
      (ok { 
        total-sets: (get total-sets workout-data), 
        total-reps: (get total-reps workout-data),
        total-volume: (get total-volume workout-data)
      })
    )
  )
)

;; Verify set hash authenticity
(define-public (verify-set-hash (user principal) (workout-id uint) (set-id uint))
  (let ((set-data (unwrap! (map-get? set-records { user: user, workout-id: workout-id, set-id: set-id }) ERR_SET_NOT_FOUND))
        (recorded-hash (get set-hash set-data))
        (calculated-hash (generate-set-hash user workout-id set-id (get rep-count set-data) (get weight set-data) (get timestamp set-data))))
    (ok (is-eq recorded-hash calculated-hash))
  )
)

;; read only functions

(define-read-only (get-workout-data (user principal) (workout-id uint))
  (map-get? workout-sessions { user: user, workout-id: workout-id })
)

(define-read-only (get-set-data (user principal) (workout-id uint) (set-id uint))
  (map-get? set-records { user: user, workout-id: workout-id, set-id: set-id })
)

(define-read-only (get-hash-registry-info (set-hash (buff 32)))
  (map-get? set-hash-registry { set-hash: set-hash })
)

(define-read-only (get-user-exercise-stats (user principal) (exercise-name (string-ascii 30)))
  (map-get? user-exercise-stats { user: user, exercise-name: exercise-name })
)

(define-read-only (get-user-achievements (user principal))
  (map-get? user-achievements { user: user })
)

(define-read-only (get-next-workout-id)
  (var-get next-workout-id)
)

(define-read-only (get-next-set-id)
  (var-get next-set-id)
)

(define-read-only (check-hash-uniqueness (set-hash (buff 32)))
  (is-hash-unique set-hash)
)

