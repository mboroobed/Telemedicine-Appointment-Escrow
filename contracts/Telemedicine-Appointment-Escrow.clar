(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_INVALID_STATE (err u102))
(define-constant ERR_INSUFFICIENT_FUNDS (err u103))
(define-constant ERR_EXPIRED (err u104))

(define-constant ERR_ALREADY_RATED (err u105))
(define-constant ERR_INVALID_RATING (err u106))
(define-constant ERR_NOT_COMPLETED (err u107))

(define-constant ERR_DISPUTE_EXISTS (err u108))
(define-constant ERR_DISPUTE_NOT_FOUND (err u109))
(define-constant ERR_NOT_ARBITRATOR (err u110))
(define-constant ERR_DISPUTE_RESOLVED (err u111))

(define-constant ERR_EMERGENCY_REQUEST_EXISTS (err u112))
(define-constant ERR_EMERGENCY_REQUEST_NOT_FOUND (err u113))
(define-constant ERR_EMERGENCY_DELAY_NOT_MET (err u114))

(define-data-var emergency-withdrawal-delay uint u144)

(define-data-var contract-owner principal tx-sender)
(define-data-var next-dispute-id uint u1)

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

(define-map arbitrators
  { arbitrator: principal }
  { authorized: bool, cases-resolved: uint }
)

(define-map disputes
  { dispute-id: uint }
  {
    appointment-id: uint,
    provider: principal,
    patient: principal,
    evidence-uri: (string-ascii 256),
    status: (string-ascii 20),
    created-at: uint,
    resolved-at: (optional uint),
    resolved-by: (optional principal),
    resolution: (optional (string-ascii 20))
  }
)

(define-map appointment-disputes
  { appointment-id: uint }
  { dispute-id: uint }
)

(define-public (register-arbitrator (arbitrator principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
    (ok (map-set arbitrators
      { arbitrator: arbitrator }
      { authorized: true, cases-resolved: u0 }
    ))
  )
)

(define-public (initiate-dispute (appointment-id uint) (evidence-uri (string-ascii 256)))
  (let
    (
      (appointment (unwrap! (map-get? appointments { appointment-id: appointment-id }) ERR_NOT_FOUND))
      (existing-dispute (map-get? appointment-disputes { appointment-id: appointment-id }))
      (dispute-id (var-get next-dispute-id))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get provider appointment)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get state appointment) "pending") ERR_INVALID_STATE)
    (asserts! (is-none existing-dispute) ERR_DISPUTE_EXISTS)
    (asserts! (>= current-block (get expires-at appointment)) ERR_INVALID_STATE)
    
    (map-set disputes
      { dispute-id: dispute-id }
      {
        appointment-id: appointment-id,
        provider: (get provider appointment),
        patient: (get patient appointment),
        evidence-uri: evidence-uri,
        status: "open",
        created-at: current-block,
        resolved-at: none,
        resolved-by: none,
        resolution: none
      }
    )
    (map-set appointment-disputes
      { appointment-id: appointment-id }
      { dispute-id: dispute-id }
    )
    (var-set next-dispute-id (+ dispute-id u1))
    (ok dispute-id)
  )
)

(define-public (resolve-dispute (dispute-id uint) (favor-provider bool))
  (let
    (
      (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) ERR_DISPUTE_NOT_FOUND))
      (arbitrator-record (unwrap! (map-get? arbitrators { arbitrator: tx-sender }) ERR_NOT_ARBITRATOR))
      (appointment (unwrap! (map-get? appointments { appointment-id: (get appointment-id dispute) }) ERR_NOT_FOUND))
      (escrow (unwrap! (map-get? escrow-balances { appointment-id: (get appointment-id dispute) }) ERR_NOT_FOUND))
      (current-block stacks-block-height)
      (resolution-status (if favor-provider "provider" "patient"))
      (recipient (if favor-provider (get provider dispute) (get patient dispute)))
    )
    (asserts! (get authorized arbitrator-record) ERR_NOT_ARBITRATOR)
    (asserts! (is-eq (get status dispute) "open") ERR_DISPUTE_RESOLVED)
    
    (try! (as-contract (stx-transfer? (get amount escrow) tx-sender recipient)))
    
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute {
        status: "resolved",
        resolved-at: (some current-block),
        resolved-by: (some tx-sender),
        resolution: (some resolution-status)
      })
    )
    (map-set appointments
      { appointment-id: (get appointment-id dispute) }
      (merge appointment { state: "disputed-resolved" })
    )
    (map-delete escrow-balances { appointment-id: (get appointment-id dispute) })
    (map-set arbitrators
      { arbitrator: tx-sender }
      (merge arbitrator-record { cases-resolved: (+ (get cases-resolved arbitrator-record) u1) })
    )
    (ok true)
  )
)

(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes { dispute-id: dispute-id })
)

(define-read-only (get-appointment-dispute (appointment-id uint))
  (map-get? appointment-disputes { appointment-id: appointment-id })
)

(define-read-only (is-arbitrator (arbitrator principal))
  (match (map-get? arbitrators { arbitrator: arbitrator })
    record (get authorized record)
    false
  )
)


(define-map emergency-withdrawals
  { appointment-id: uint }
  {
    requested-by: principal,
    requested-at: uint,
    executable-at: uint
  }
)

(define-public (request-emergency-withdrawal (appointment-id uint))
  (let
    (
      (appointment (unwrap! (map-get? appointments { appointment-id: appointment-id }) ERR_NOT_FOUND))
      (existing-request (map-get? emergency-withdrawals { appointment-id: appointment-id }))
      (current-block stacks-block-height)
      (delay-blocks (var-get emergency-withdrawal-delay))
      (executable-at (+ current-block delay-blocks))
    )
    (asserts! (is-eq tx-sender (get provider appointment)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get state appointment) "pending") ERR_INVALID_STATE)
    (asserts! (< current-block (get expires-at appointment)) ERR_EXPIRED)
    (asserts! (is-none existing-request) ERR_EMERGENCY_REQUEST_EXISTS)
    
    (map-set emergency-withdrawals
      { appointment-id: appointment-id }
      {
        requested-by: tx-sender,
        requested-at: current-block,
        executable-at: executable-at
      }
    )
    (ok true)
  )
)

(define-public (execute-emergency-withdrawal (appointment-id uint))
  (let
    (
      (appointment (unwrap! (map-get? appointments { appointment-id: appointment-id }) ERR_NOT_FOUND))
      (escrow (unwrap! (map-get? escrow-balances { appointment-id: appointment-id }) ERR_NOT_FOUND))
      (emergency-request (unwrap! (map-get? emergency-withdrawals { appointment-id: appointment-id }) ERR_EMERGENCY_REQUEST_NOT_FOUND))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get requested-by emergency-request)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get state appointment) "pending") ERR_INVALID_STATE)
    (asserts! (>= current-block (get executable-at emergency-request)) ERR_EMERGENCY_DELAY_NOT_MET)
    
    (try! (as-contract (stx-transfer? (get amount escrow) tx-sender (get provider appointment))))
    
    (map-set appointments
      { appointment-id: appointment-id }
      (merge appointment {
        state: "emergency-released",
        completed-at: (some current-block)
      })
    )
    (map-delete escrow-balances { appointment-id: appointment-id })
    (map-delete emergency-withdrawals { appointment-id: appointment-id })
    (ok true)
  )
)

(define-public (cancel-emergency-request (appointment-id uint))
  (let
    (
      (emergency-request (unwrap! (map-get? emergency-withdrawals { appointment-id: appointment-id }) ERR_EMERGENCY_REQUEST_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get requested-by emergency-request)) ERR_UNAUTHORIZED)
    (map-delete emergency-withdrawals { appointment-id: appointment-id })
    (ok true)
  )
)

(define-read-only (get-emergency-withdrawal (appointment-id uint))
  (map-get? emergency-withdrawals { appointment-id: appointment-id })
)

(define-read-only (is-emergency-executable (appointment-id uint))
  (match (map-get? emergency-withdrawals { appointment-id: appointment-id })
    request (>= stacks-block-height (get executable-at request))
    false
  )
)