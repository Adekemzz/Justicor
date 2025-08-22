;; Justicor - Justice Executor Contract
;; A simplified contract for automated justice execution and enforcement

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ARBITER_CONTRACT .arbiter)

;; Error Constants
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_EXECUTION_NOT_FOUND (err u201))
(define-constant ERR_INVALID_STATUS (err u202))
(define-constant ERR_INVALID_PARAMETERS (err u203))
(define-constant ERR_INSUFFICIENT_FUNDS (err u204))
(define-constant ERR_ALREADY_EXECUTED (err u206))
(define-constant ERR_TRANSFER_FAILED (err u208))
(define-constant ERR_INVALID_EXECUTION_TYPE (err u209))

;; Status Constants
(define-constant EXECUTION_PENDING u0)
(define-constant EXECUTION_COMPLETED u1)
(define-constant EXECUTION_FAILED u2)
(define-constant EXECUTION_CANCELLED u3)

;; Execution Type Constants
(define-constant EXECUTION_PAYMENT u0)
(define-constant EXECUTION_REPUTATION_UPDATE u1)
(define-constant EXECUTION_ASSET_FREEZE u2)

;; Data Maps
(define-map executions
  { execution-id: uint }
  {
    dispute-id: uint,
    execution-type: uint,
    winner: principal,
    loser: principal,
    amount: uint,
    created-at: uint,
    status: uint,
    executor: (optional principal)
  }
)

(define-map executor-registry
  { executor: principal }
  {
    authorized: bool,
    total-executions: uint,
    successful-executions: uint,
    stake-amount: uint
  }
)

(define-map escrow-accounts
  { account-id: uint }
  {
    dispute-id: uint,
    holder: principal,
    amount: uint,
    released: bool,
    released-to: (optional principal)
  }
)

(define-map frozen-assets
  { owner: principal }
  {
    amount: uint,
    frozen-at: uint,
    reason: (string-ascii 100)
  }
)

(define-map reputation-scores
  { user: principal }
  {
    score: uint,
    penalties: uint,
    last-updated: uint
  }
)

;; Data Variables
(define-data-var next-execution-id uint u1)
(define-data-var next-account-id uint u1)
(define-data-var min-executor-stake uint u500000)

;; Authorization Functions
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

(define-private (is-authorized-executor (executor principal))
  (default-to false 
    (get authorized (map-get? executor-registry { executor: executor }))
  )
)

(define-private (is-arbiter-contract)
  (is-eq contract-caller ARBITER_CONTRACT)
)

;; Core Functions
(define-public (create-execution
  (dispute-id uint)
  (execution-type uint)
  (winner principal)
  (loser principal)
  (amount uint)
)
  (let ((execution-id (var-get next-execution-id)))
    (asserts! (or (is-arbiter-contract) (is-contract-owner)) ERR_UNAUTHORIZED)
    (asserts! (> dispute-id u0) ERR_INVALID_PARAMETERS)
    (asserts! (<= execution-type EXECUTION_ASSET_FREEZE) ERR_INVALID_EXECUTION_TYPE)
    (asserts! (not (is-eq winner loser)) ERR_INVALID_PARAMETERS)
    
    (map-set executions
      { execution-id: execution-id }
      {
        dispute-id: dispute-id,
        execution-type: execution-type,
        winner: winner,
        loser: loser,
        amount: amount,
        created-at: stacks-block-height,
        status: EXECUTION_PENDING,
        executor: none
      }
    )
    
    (var-set next-execution-id (+ execution-id u1))
    
    (print {
      event: "execution-created",
      execution-id: execution-id,
      dispute-id: dispute-id,
      execution-type: execution-type
    })
    
    (ok execution-id)
  )
)

(define-public (execute-justice (execution-id uint))
  (let ((execution (unwrap! (map-get? executions { execution-id: execution-id }) ERR_EXECUTION_NOT_FOUND)))
    (asserts! (is-eq (get status execution) EXECUTION_PENDING) ERR_INVALID_STATUS)
    (asserts! (is-authorized-executor tx-sender) ERR_UNAUTHORIZED)
    
    (let ((exec-type (get execution-type execution)))
      (let ((result 
        (if (is-eq exec-type EXECUTION_PAYMENT)
          (execute-payment-internal execution)
          (if (is-eq exec-type EXECUTION_REPUTATION_UPDATE)
            (execute-reputation-internal execution)
            (if (is-eq exec-type EXECUTION_ASSET_FREEZE)
              (execute-freeze-internal execution)
              ERR_INVALID_EXECUTION_TYPE
            )
          )
        )
      ))
        (match result
          success (begin
            (map-set executions
              { execution-id: execution-id }
              (merge execution {
                status: EXECUTION_COMPLETED,
                executor: (some tx-sender)
              })
            )
            (update-executor-success tx-sender)
            (print { event: "execution-completed", execution-id: execution-id })
            (ok true)
          )
          error (begin
            (map-set executions
              { execution-id: execution-id }
              (merge execution {
                status: EXECUTION_FAILED,
                executor: (some tx-sender)
              })
            )
            (print { event: "execution-failed", execution-id: execution-id })
            (err error)
          )
        )
      )
    )
  )
)

(define-private (execute-payment-internal (execution {dispute-id: uint, execution-type: uint, winner: principal, loser: principal, amount: uint, created-at: uint, status: uint, executor: (optional principal)}))
  (let (
    (winner (get winner execution))
    (loser (get loser execution))
    (amount (get amount execution))
  )
    (if (>= (stx-get-balance loser) amount)
      (stx-transfer? amount loser winner)
      (freeze-assets-internal loser amount "Insufficient funds for payment")
    )
  )
)

(define-private (execute-reputation-internal (execution {dispute-id: uint, execution-type: uint, winner: principal, loser: principal, amount: uint, created-at: uint, status: uint, executor: (optional principal)}))
  (let (
    (target (get loser execution))
    (penalty (get amount execution))
    (current-rep (default-to { score: u100, penalties: u0, last-updated: u0 } 
                    (map-get? reputation-scores { user: target })))
  )
    (map-set reputation-scores
      { user: target }
      {
        score: (if (> (get score current-rep) penalty) 
                 (- (get score current-rep) penalty) 
                 u0),
        penalties: (+ (get penalties current-rep) u1),
        last-updated: stacks-block-height
      }
    )
    (ok true)
  )
)

(define-private (execute-freeze-internal (execution {dispute-id: uint, execution-type: uint, winner: principal, loser: principal, amount: uint, created-at: uint, status: uint, executor: (optional principal)}))
  (let (
    (target (get loser execution))
    (amount (get amount execution))
  )
    (freeze-assets-internal target amount "Asset freeze enforcement")
  )
)

(define-private (freeze-assets-internal (target principal) (amount uint) (reason (string-ascii 100)))
  (begin
    (map-set frozen-assets
      { owner: target }
      {
        amount: amount,
        frozen-at: stacks-block-height,
        reason: reason
      }
    )
    (ok true)
  )
)

(define-private (update-executor-success (executor principal))
  (let ((current-stats (default-to 
                         { authorized: false, total-executions: u0, successful-executions: u0, stake-amount: u0 }
                         (map-get? executor-registry { executor: executor }))))
    (map-set executor-registry
      { executor: executor }
      (merge current-stats {
        total-executions: (+ (get total-executions current-stats) u1),
        successful-executions: (+ (get successful-executions current-stats) u1)
      })
    )
  )
)

;; Executor Management
(define-public (register-executor (stake-amount uint))
  (begin
    (asserts! (>= stake-amount (var-get min-executor-stake)) ERR_INSUFFICIENT_FUNDS)
    
    (map-set executor-registry
      { executor: tx-sender }
      {
        authorized: false,
        total-executions: u0,
        successful-executions: u0,
        stake-amount: stake-amount
      }
    )
    
    (print { event: "executor-registered", executor: tx-sender })
    (ok true)
  )
)

(define-public (authorize-executor (executor principal))
  (let ((executor-info (unwrap! (map-get? executor-registry { executor: executor }) ERR_UNAUTHORIZED)))
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (asserts! (not (get authorized executor-info)) ERR_INVALID_STATUS)
    
    (map-set executor-registry
      { executor: executor }
      (merge executor-info { authorized: true })
    )
    
    (print { event: "executor-authorized", executor: executor })
    (ok true)
  )
)

;; Escrow Functions
(define-public (create-escrow-account (dispute-id uint) (amount uint))
  (let ((account-id (var-get next-account-id)))
    (asserts! (> dispute-id u0) ERR_INVALID_PARAMETERS)
    (asserts! (> amount u0) ERR_INVALID_PARAMETERS)
    (asserts! (>= (stx-get-balance tx-sender) amount) ERR_INSUFFICIENT_FUNDS)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set escrow-accounts
      { account-id: account-id }
      {
        dispute-id: dispute-id,
        holder: tx-sender,
        amount: amount,
        released: false,
        released-to: none
      }
    )
    
    (var-set next-account-id (+ account-id u1))
    
    (print { event: "escrow-created", account-id: account-id, amount: amount })
    (ok account-id)
  )
)

(define-public (release-escrow (account-id uint) (recipient principal))
  (let ((account (unwrap! (map-get? escrow-accounts { account-id: account-id }) ERR_EXECUTION_NOT_FOUND)))
    (asserts! (not (get released account)) ERR_ALREADY_EXECUTED)
    (asserts! (or (is-contract-owner) (is-eq tx-sender (get holder account))) ERR_UNAUTHORIZED)
    
    (try! (as-contract (stx-transfer? (get amount account) tx-sender recipient)))
    
    (map-set escrow-accounts
      { account-id: account-id }
      (merge account {
        released: true,
        released-to: (some recipient)
      })
    )
    
    (print { event: "escrow-released", account-id: account-id, recipient: recipient })
    (ok true)
  )
)

;; Integration with Arbiter
(define-public (notify-dispute-resolved 
  (dispute-id uint)
  (winner principal)
  (loser principal)
  (compensation-amount uint)
)
  (begin
    (asserts! (is-arbiter-contract) ERR_UNAUTHORIZED)
    
    (try! (create-execution dispute-id EXECUTION_PAYMENT winner loser compensation-amount))
    
    (print {
      event: "dispute-resolution-received",
      dispute-id: dispute-id,
      winner: winner,
      loser: loser,
      amount: compensation-amount
    })
    
    (ok true)
  )
)

;; Administrative Functions
(define-public (update-min-stake (new-stake uint))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (asserts! (> new-stake u0) ERR_INVALID_PARAMETERS)
    
    (var-set min-executor-stake new-stake)
    
    (print { event: "min-stake-updated", new-stake: new-stake })
    (ok true)
  )
)

(define-public (emergency-cancel-execution (execution-id uint))
  (let ((execution (unwrap! (map-get? executions { execution-id: execution-id }) ERR_EXECUTION_NOT_FOUND)))
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status execution) EXECUTION_PENDING) ERR_INVALID_STATUS)
    
    (map-set executions
      { execution-id: execution-id }
      (merge execution { status: EXECUTION_CANCELLED })
    )
    
    (print { event: "execution-cancelled", execution-id: execution-id })
    (ok true)
  )
)

(define-public (unfreeze-assets (owner principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? frozen-assets { owner: owner })) ERR_EXECUTION_NOT_FOUND)
    
    (map-delete frozen-assets { owner: owner })
    
    (print { event: "assets-unfrozen", owner: owner })
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-execution (execution-id uint))
  (map-get? executions { execution-id: execution-id })
)

(define-read-only (get-executor-info (executor principal))
  (map-get? executor-registry { executor: executor })
)

(define-read-only (get-escrow-account (account-id uint))
  (map-get? escrow-accounts { account-id: account-id })
)

(define-read-only (get-frozen-assets (owner principal))
  (map-get? frozen-assets { owner: owner })
)

(define-read-only (get-reputation-score (user principal))
  (map-get? reputation-scores { user: user })
)

(define-read-only (is-execution-pending (execution-id uint))
  (match (map-get? executions { execution-id: execution-id })
    execution (is-eq (get status execution) EXECUTION_PENDING)
    false
  )
)

(define-read-only (is-asset-frozen (owner principal))
  (is-some (map-get? frozen-assets { owner: owner }))
)

(define-read-only (get-platform-stats)
  {
    total-executions: (- (var-get next-execution-id) u1),
    total-escrow-accounts: (- (var-get next-account-id) u1),
    min-executor-stake: (var-get min-executor-stake)
  }
)

(define-read-only (get-executor-success-rate (executor principal))
  (match (map-get? executor-registry { executor: executor })
    executor-info 
      (if (> (get total-executions executor-info) u0)
        (/ (* (get successful-executions executor-info) u100) (get total-executions executor-info))
        u0
      )
    u0
  )
)