(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_INVALID_STATE (err u102))
(define-constant ERR_INSUFFICIENT_FUNDS (err u103))
(define-constant ERR_EXPIRED (err u104))

(define-constant ERR_ALREADY_RATED (err u105))
(define-constant ERR_INVALID_RATING (err u106))
(define-constant ERR_NOT_COMPLETED (err u107))


(define-data-var next-appointment-id uint u1)

(define-map appointments
  { appointment-id: uint }
  {
    patient: principal,
    provider: principal,
    amount: uint,
    state: (string-ascii 20),
    created-at: uint,
    expires-at: uint,
    completed-at: (optional uint)
  }
)

(define-map escrow-balances
  { appointment-id: uint }
  { amount: uint }
)

(define-public (create-appointment (provider principal) (amount uint) (duration-blocks uint))
  (let
    (
      (appointment-id (var-get next-appointment-id))
      (current-block stacks-block-height)
      (expires-at (+ current-block duration-blocks))
    )
    (asserts! (> amount u0) ERR_INSUFFICIENT_FUNDS)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set appointments
      { appointment-id: appointment-id }
      {
        patient: tx-sender,
        provider: provider,
        amount: amount,
        state: "pending",
        created-at: current-block,
        expires-at: expires-at,
        completed-at: none
      }
    )
    (map-set escrow-balances
      { appointment-id: appointment-id }
      { amount: amount }
    )
    (var-set next-appointment-id (+ appointment-id u1))
    (ok appointment-id)
  )
)

(define-public (confirm-completion (appointment-id uint))
  (let
    (
      (appointment (unwrap! (map-get? appointments { appointment-id: appointment-id }) ERR_NOT_FOUND))
      (escrow (unwrap! (map-get? escrow-balances { appointment-id: appointment-id }) ERR_NOT_FOUND))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get patient appointment)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get state appointment) "pending") ERR_INVALID_STATE)
    (asserts! (< current-block (get expires-at appointment)) ERR_EXPIRED)
    
    (try! (as-contract (stx-transfer? (get amount escrow) tx-sender (get provider appointment))))
    
    (map-set appointments
      { appointment-id: appointment-id }
      (merge appointment {
        state: "completed",
        completed-at: (some current-block)
      })
    )
    (map-delete escrow-balances { appointment-id: appointment-id })
    (ok true)
  )
)

(define-public (cancel-appointment (appointment-id uint))
  (let
    (
      (appointment (unwrap! (map-get? appointments { appointment-id: appointment-id }) ERR_NOT_FOUND))
      (escrow (unwrap! (map-get? escrow-balances { appointment-id: appointment-id }) ERR_NOT_FOUND))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get patient appointment)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get state appointment) "pending") ERR_INVALID_STATE)
    (asserts! (< current-block (get expires-at appointment)) ERR_EXPIRED)
    
    (try! (as-contract (stx-transfer? (get amount escrow) tx-sender (get patient appointment))))
    
    (map-set appointments
      { appointment-id: appointment-id }
      (merge appointment { state: "cancelled" })
    )
    (map-delete escrow-balances { appointment-id: appointment-id })
    (ok true)
  )
)

(define-public (claim-expired (appointment-id uint))
  (let
    (
      (appointment (unwrap! (map-get? appointments { appointment-id: appointment-id }) ERR_NOT_FOUND))
      (escrow (unwrap! (map-get? escrow-balances { appointment-id: appointment-id }) ERR_NOT_FOUND))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get patient appointment)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get state appointment) "pending") ERR_INVALID_STATE)
    (asserts! (>= current-block (get expires-at appointment)) ERR_INVALID_STATE)
    
    (try! (as-contract (stx-transfer? (get amount escrow) tx-sender (get patient appointment))))
    
    (map-set appointments
      { appointment-id: appointment-id }
      (merge appointment { state: "expired" })
    )
    (map-delete escrow-balances { appointment-id: appointment-id })
    (ok true)
  )
)

(define-read-only (get-appointment (appointment-id uint))
  (map-get? appointments { appointment-id: appointment-id })
)

(define-read-only (get-escrow-balance (appointment-id uint))
  (map-get? escrow-balances { appointment-id: appointment-id })
)

(define-read-only (get-next-appointment-id)
  (var-get next-appointment-id)
)

(define-read-only (is-appointment-active (appointment-id uint))
  (match (map-get? appointments { appointment-id: appointment-id })
    appointment (and 
                  (is-eq (get state appointment) "pending")
                  (< stacks-block-height (get expires-at appointment))
                )
    false
  )
)

(define-read-only (get-patient-appointments (patient principal))
  (ok patient)
)

(define-read-only (get-provider-appointments (provider principal))
  (ok provider)
)


(define-map appointment-ratings
  { appointment-id: uint }
  { rating: uint, rated-at: uint }
)

(define-map provider-ratings
  { provider: principal }
  {
    total-ratings: uint,
    rating-sum: uint,
    average-rating: uint
  }
)

(define-public (rate-provider (appointment-id uint) (rating uint))
  (let
    (
      (appointment (unwrap! (map-get? appointments { appointment-id: appointment-id }) ERR_NOT_FOUND))
      (current-block stacks-block-height)
      (provider-principal (get provider appointment))
      (existing-rating (map-get? appointment-ratings { appointment-id: appointment-id }))
      (provider-stats (default-to 
        { total-ratings: u0, rating-sum: u0, average-rating: u0 }
        (map-get? provider-ratings { provider: provider-principal })
      ))
    )
    (asserts! (is-eq tx-sender (get patient appointment)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get state appointment) "completed") ERR_NOT_COMPLETED)
    (asserts! (and (>= rating u1) (<= rating u5)) ERR_INVALID_RATING)
    (asserts! (is-none existing-rating) ERR_ALREADY_RATED)
    
    (map-set appointment-ratings
      { appointment-id: appointment-id }
      { rating: rating, rated-at: current-block }
    )
    
    (let
      (
        (new-total (+ (get total-ratings provider-stats) u1))
        (new-sum (+ (get rating-sum provider-stats) rating))
        (new-average (/ new-sum new-total))
      )
      (map-set provider-ratings
        { provider: provider-principal }
        {
          total-ratings: new-total,
          rating-sum: new-sum,
          average-rating: new-average
        }
      )
      (ok true)
    )
  )
)

(define-read-only (get-appointment-rating (appointment-id uint))
  (map-get? appointment-ratings { appointment-id: appointment-id })
)

(define-read-only (get-provider-rating (provider principal))
  (map-get? provider-ratings { provider: provider })
)

(define-read-only (get-provider-average-rating (provider principal))
  (match (map-get? provider-ratings { provider: provider })
    stats (get average-rating stats)
    u0
  )
)