;; SME Invoice Rebate Marketplace
;; A decentralized platform for businesses to earn rebates on verified invoice payments

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-invalid-status (err u105))
(define-constant err-insufficient-balance (err u106))
(define-constant err-marketplace-paused (err u107))
(define-constant err-invalid-date (err u108))
(define-constant err-already-paid (err u109))
(define-constant err-not-initialized (err u110))
(define-constant err-invalid-rebate-rate (err u111))
(define-constant err-invalid-parameters (err u112))

;; Invoice status constants
(define-constant status-pending u1)
(define-constant status-paid u2)
(define-constant status-rebate-issued u3)
(define-constant status-cancelled u4)

;; Data Variables
(define-data-var marketplace-initialized bool false)
(define-data-var marketplace-paused bool false)
(define-data-var base-rebate-rate uint u250) ;; 2.5% in basis points (250/10000)
(define-data-var early-payment-bonus uint u150) ;; Additional 1.5% for early payment
(define-data-var minimum-invoice-amount uint u1000000) ;; Minimum 1 STX in microSTX
(define-data-var total-rebates-issued uint u0)
(define-data-var total-invoices-processed uint u0)
(define-data-var invoice-counter uint u0)
(define-data-var marketplace-fee-rate uint u50) ;; 0.5% marketplace fee

;; Data Maps

;; Invoice details storage
(define-map invoices
  { invoice-id: uint }
  {
    supplier: principal,
    buyer: principal,
    invoice-amount: uint,
    due-date: uint,
    submission-date: uint,
    payment-date: uint,
    status: uint,
    rebate-amount: uint,
    invoice-reference: (string-ascii 64)
  }
)

;; Supplier rebate balances
(define-map rebate-balances
  { supplier: principal }
  { balance: uint, total-earned: uint, total-withdrawn: uint }
)

;; Buyer payment history
(define-map buyer-payment-records
  { buyer: principal, invoice-id: uint }
  { paid: bool, payment-timestamp: uint, payment-amount: uint }
)

;; Supplier invoice tracking
(define-map supplier-invoices
  { supplier: principal, index: uint }
  { invoice-id: uint }
)

;; Supplier invoice count
(define-map supplier-invoice-count
  { supplier: principal }
  { count: uint }
)

;; Marketplace configuration
(define-map marketplace-config
  { config-key: (string-ascii 32) }
  { config-value: uint }
)

;; Administrative roles
(define-map administrators
  { admin: principal }
  { active: bool, added-at: uint }
)

;; Read-only functions

(define-read-only (get-invoice (invoice-id uint))
  (map-get? invoices { invoice-id: invoice-id })
)

(define-read-only (get-rebate-balance (supplier principal))
  (default-to 
    { balance: u0, total-earned: u0, total-withdrawn: u0 }
    (map-get? rebate-balances { supplier: supplier })
  )
)

(define-read-only (get-payment-record (buyer principal) (invoice-id uint))
  (map-get? buyer-payment-records { buyer: buyer, invoice-id: invoice-id })
)

(define-read-only (get-supplier-invoice (supplier principal) (index uint))
  (map-get? supplier-invoices { supplier: supplier, index: index })
)

(define-read-only (get-supplier-invoice-count (supplier principal))
  (default-to 
    { count: u0 }
    (map-get? supplier-invoice-count { supplier: supplier })
  )
)

(define-read-only (is-marketplace-initialized)
  (var-get marketplace-initialized)
)

(define-read-only (is-marketplace-paused)
  (var-get marketplace-paused)
)

(define-read-only (get-base-rebate-rate)
  (var-get base-rebate-rate)
)

(define-read-only (get-early-payment-bonus)
  (var-get early-payment-bonus)
)

(define-read-only (get-minimum-invoice-amount)
  (var-get minimum-invoice-amount)
)

(define-read-only (get-total-rebates-issued)
  (var-get total-rebates-issued)
)

(define-read-only (get-total-invoices-processed)
  (var-get total-invoices-processed)
)

(define-read-only (get-invoice-counter)
  (var-get invoice-counter)
)

(define-read-only (get-marketplace-fee-rate)
  (var-get marketplace-fee-rate)
)

(define-read-only (is-administrator (admin principal))
  (default-to 
    false
    (get active (map-get? administrators { admin: admin }))
  )
)

(define-read-only (calculate-rebate-amount (invoice-amount uint) (is-early-payment bool))
  (let
    (
      (base-rate (var-get base-rebate-rate))
      (bonus-rate (if is-early-payment (var-get early-payment-bonus) u0))
      (total-rate (+ base-rate bonus-rate))
      (rebate (/ (* invoice-amount total-rate) u10000))
    )
    (ok rebate)
  )
)

;; Private functions

(define-private (is-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (check-marketplace-active)
  (and 
    (var-get marketplace-initialized)
    (not (var-get marketplace-paused))
  )
)

;; Public functions

;; Initialize marketplace with configuration
(define-public (initialize-marketplace)
  (begin
    (asserts! (is-owner) err-owner-only)
    (asserts! (not (var-get marketplace-initialized)) err-already-exists)
    (var-set marketplace-initialized true)
    (map-set administrators 
      { admin: contract-owner }
      { active: true, added-at: burn-block-height }
    )
    (ok true)
  )
)

;; Add administrator
(define-public (add-administrator (new-admin principal))
  (begin
    (asserts! (is-owner) err-owner-only)
    (asserts! (var-get marketplace-initialized) err-not-initialized)
    (map-set administrators
      { admin: new-admin }
      { active: true, added-at: stacks-block-height }
    )
    (ok true)
  )
)

;; Remove administrator
(define-public (remove-administrator (admin principal))
  (begin
    (asserts! (is-owner) err-owner-only)
    (map-set administrators
      { admin: admin }
      { active: false, added-at: stacks-block-height }
    )
    (ok true)
  )
)

;; Pause marketplace
(define-public (pause-marketplace)
  (begin
    (asserts! (or (is-owner) (is-administrator tx-sender)) err-owner-only)
    (var-set marketplace-paused true)
    (ok true)
  )
)

;; Unpause marketplace
(define-public (unpause-marketplace)
  (begin
    (asserts! (is-owner) err-owner-only)
    (var-set marketplace-paused false)
    (ok true)
  )
)

;; Update base rebate rate
(define-public (update-base-rebate-rate (new-rate uint))
  (begin
    (asserts! (or (is-owner) (is-administrator tx-sender)) err-owner-only)
    (asserts! (<= new-rate u1000) err-invalid-rebate-rate) ;; Max 10%
    (var-set base-rebate-rate new-rate)
    (ok true)
  )
)

;; Update early payment bonus
(define-public (update-early-payment-bonus (new-bonus uint))
  (begin
    (asserts! (or (is-owner) (is-administrator tx-sender)) err-owner-only)
    (asserts! (<= new-bonus u500) err-invalid-rebate-rate) ;; Max 5%
    (var-set early-payment-bonus new-bonus)
    (ok true)
  )
)

;; Update minimum invoice amount
(define-public (update-minimum-invoice-amount (new-minimum uint))
  (begin
    (asserts! (or (is-owner) (is-administrator tx-sender)) err-owner-only)
    (asserts! (> new-minimum u0) err-invalid-amount)
    (var-set minimum-invoice-amount new-minimum)
    (ok true)
  )
)

;; Update marketplace fee rate
(define-public (update-marketplace-fee-rate (new-fee-rate uint))
  (begin
    (asserts! (is-owner) err-owner-only)
    (asserts! (<= new-fee-rate u200) err-invalid-rebate-rate) ;; Max 2%
    (var-set marketplace-fee-rate new-fee-rate)
    (ok true)
  )
)

;; Submit invoice
(define-public (submit-invoice 
    (buyer principal) 
    (invoice-amount uint) 
    (due-date uint)
    (invoice-reference (string-ascii 64))
  )
  (let
    (
      (new-invoice-id (+ (var-get invoice-counter) u1))
      (supplier tx-sender)
      (current-count (get count (get-supplier-invoice-count supplier)))
    )
    (asserts! (check-marketplace-active) err-marketplace-paused)
    (asserts! (>= invoice-amount (var-get minimum-invoice-amount)) err-invalid-amount)
    (asserts! (> due-date stacks-block-height) err-invalid-date)
    (asserts! (is-none (get-invoice new-invoice-id)) err-already-exists)
    
    ;; Create invoice record
    (map-set invoices
      { invoice-id: new-invoice-id }
      {
        supplier: supplier,
        buyer: buyer,
        invoice-amount: invoice-amount,
        due-date: due-date,
        submission-date: stacks-block-height,
        payment-date: u0,
        status: status-pending,
        rebate-amount: u0,
        invoice-reference: invoice-reference
      }
    )
    
    ;; Update supplier invoice tracking
    (map-set supplier-invoices
      { supplier: supplier, index: current-count }
      { invoice-id: new-invoice-id }
    )
    
    (map-set supplier-invoice-count
      { supplier: supplier }
      { count: (+ current-count u1) }
    )
    
    ;; Increment counter
    (var-set invoice-counter new-invoice-id)
    
    (ok new-invoice-id)
  )
)

;; Confirm payment and issue rebate
(define-public (confirm-payment (invoice-id uint))
  (let
    (
      (invoice-data (unwrap! (get-invoice invoice-id) err-not-found))
      (buyer tx-sender)
      (supplier (get supplier invoice-data))
      (invoice-amount (get invoice-amount invoice-data))
      (due-date (get due-date invoice-data))
      (current-status (get status invoice-data))
      (is-early (< stacks-block-height due-date))
      (rebate-calc (unwrap! (calculate-rebate-amount invoice-amount is-early) err-invalid-amount))
      (marketplace-fee (/ (* invoice-amount (var-get marketplace-fee-rate)) u10000))
      (net-rebate (if (> rebate-calc marketplace-fee) (- rebate-calc marketplace-fee) u0))
      (current-balance (get-rebate-balance supplier))
    )
    (asserts! (check-marketplace-active) err-marketplace-paused)
    (asserts! (is-eq buyer (get buyer invoice-data)) err-unauthorized)
    (asserts! (is-eq current-status status-pending) err-invalid-status)
    (asserts! (is-none (get-payment-record buyer invoice-id)) err-already-paid)
    
    ;; Record payment
    (map-set buyer-payment-records
      { buyer: buyer, invoice-id: invoice-id }
      {
        paid: true,
        payment-timestamp: stacks-block-height,
        payment-amount: invoice-amount
      }
    )
    
    ;; Update invoice status
    (map-set invoices
      { invoice-id: invoice-id }
      (merge invoice-data {
        status: status-rebate-issued,
        payment-date: stacks-block-height,
        rebate-amount: net-rebate
      })
    )
    
    ;; Update supplier rebate balance
    (map-set rebate-balances
      { supplier: supplier }
      {
        balance: (+ (get balance current-balance) net-rebate),
        total-earned: (+ (get total-earned current-balance) net-rebate),
        total-withdrawn: (get total-withdrawn current-balance)
      }
    )
    
    ;; Update marketplace statistics
    (var-set total-rebates-issued (+ (var-get total-rebates-issued) net-rebate))
    (var-set total-invoices-processed (+ (var-get total-invoices-processed) u1))
    
    (ok net-rebate)
  )
)

;; Withdraw rebate tokens
(define-public (withdraw-rebate (amount uint))
  (let
    (
      (supplier tx-sender)
      (current-balance (get-rebate-balance supplier))
      (available-balance (get balance current-balance))
    )
    (asserts! (check-marketplace-active) err-marketplace-paused)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= available-balance amount) err-insufficient-balance)
    
    ;; Update balance
    (map-set rebate-balances
      { supplier: supplier }
      {
        balance: (- available-balance amount),
        total-earned: (get total-earned current-balance),
        total-withdrawn: (+ (get total-withdrawn current-balance) amount)
      }
    )
    
    (ok amount)
  )
)

;; Cancel invoice (supplier only, before payment)
(define-public (cancel-invoice (invoice-id uint))
  (let
    (
      (invoice-data (unwrap! (get-invoice invoice-id) err-not-found))
      (supplier tx-sender)
      (current-status (get status invoice-data))
    )
    (asserts! (check-marketplace-active) err-marketplace-paused)
    (asserts! (is-eq supplier (get supplier invoice-data)) err-unauthorized)
    (asserts! (is-eq current-status status-pending) err-invalid-status)
    
    ;; Update invoice status
    (map-set invoices
      { invoice-id: invoice-id }
      (merge invoice-data { status: status-cancelled })
    )
    
    (ok true)
  )
)

;; Administrative function to adjust rebate (in case of disputes)
(define-public (admin-adjust-rebate (supplier principal) (adjustment int))
  (let
    (
      (current-balance (get-rebate-balance supplier))
      (current-amount (get balance current-balance))
      (new-balance (if (>= adjustment 0)
        (+ current-amount (to-uint adjustment))
        (if (>= current-amount (to-uint (* adjustment -1)))
          (- current-amount (to-uint (* adjustment -1)))
          u0
        )
      ))
    )
    (asserts! (or (is-owner) (is-administrator tx-sender)) err-owner-only)
    
    (map-set rebate-balances
      { supplier: supplier }
      {
        balance: new-balance,
        total-earned: (get total-earned current-balance),
        total-withdrawn: (get total-withdrawn current-balance)
      }
    )
    
    (ok new-balance)
  )
)

;; Get invoice details with calculated rebate preview
(define-read-only (get-invoice-with-rebate-preview (invoice-id uint))
  (let
    (
      (invoice-data (unwrap! (get-invoice invoice-id) err-not-found))
      (invoice-amount (get invoice-amount invoice-data))
      (due-date (get due-date invoice-data))
      (is-early (< stacks-block-height due-date))
      (estimated-rebate (unwrap! (calculate-rebate-amount invoice-amount is-early) err-invalid-amount))
    )
    (ok {
      invoice: invoice-data,
      estimated-rebate: estimated-rebate,
      would-be-early: is-early
    })
  )
)

;; Get marketplace statistics
(define-read-only (get-marketplace-stats)
  (ok {
    total-rebates-issued: (var-get total-rebates-issued),
    total-invoices-processed: (var-get total-invoices-processed),
    invoice-counter: (var-get invoice-counter),
    is-paused: (var-get marketplace-paused),
    base-rebate-rate: (var-get base-rebate-rate),
    early-payment-bonus: (var-get early-payment-bonus),
    minimum-invoice-amount: (var-get minimum-invoice-amount),
    marketplace-fee-rate: (var-get marketplace-fee-rate)
  })
)

;; title: invoice-rebate-marketplace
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

