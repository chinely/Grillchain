;; Food Truck Franchise Network Contract
;; Enables revenue sharing for food truck partnerships

;; Error constants
(define-constant ERR-NOT-PERMITTED (err u100))
(define-constant ERR-TRUCK-NOT-FOUND (err u101))
(define-constant ERR-INVALID-INPUT (err u102))
(define-constant ERR-ALREADY-OPERATING (err u103))
(define-constant ERR-INSUFFICIENT-PAYMENT (err u104))
(define-constant ERR-NO-REVENUE-SHARE (err u105))

;; Constants
(define-constant MAX-FRANCHISE-CUT u350) ;; 35%
(define-constant REVENUE-BASIS u1000) ;; 100% = 1000

;; Data structures
(define-map food-trucks
  { truck-id: uint }
  {
    truck-name: (string-utf8 128),
    head-chef: principal,
    daily-operating-fee: uint,
    franchise-cut: uint,
    operating: bool,
    licensed: bool
  }
)

(define-map partners
  { truck-id: uint, partner: principal }
  { revenue-share: uint, role: (string-ascii 32) }
)

(define-map revenue-shares
  { truck-id: uint, partner: principal }
  { pending-amount: uint }
)

;; Store list of partners for each truck
(define-map truck-partners
  { truck-id: uint }
  { partners: (list 50 principal) }
)

(define-data-var next-truck-id uint u1)

;; Register new food truck franchise
(define-public (register-truck 
                (truck-name (string-utf8 128))
                (daily-operating-fee uint)
                (franchise-cut uint))
  (let ((truck-id (var-get next-truck-id)))
    ;; Validate inputs
    (asserts! (> daily-operating-fee u0) ERR-INVALID-INPUT)
    (asserts! (<= franchise-cut MAX-FRANCHISE-CUT) ERR-INVALID-INPUT)
    (asserts! (> (len truck-name) u0) ERR-INVALID-INPUT)
    
    ;; Create truck entry
    (map-set food-trucks
      { truck-id: truck-id }
      {
        truck-name: truck-name,
        head-chef: tx-sender,
        daily-operating-fee: daily-operating-fee,
        franchise-cut: franchise-cut,
        operating: false,
        licensed: true
      })
    
    ;; Add head chef as primary partner
    (map-set partners
      { truck-id: truck-id, partner: tx-sender }
      { revenue-share: REVENUE-BASIS, role: "head-chef" })
    
    ;; Initialize partner list
    (map-set truck-partners
      { truck-id: truck-id }
      { partners: (list tx-sender) })
    
    ;; Increment counter
    (var-set next-truck-id (+ truck-id u1))
    (ok truck-id)))

;; Add business partner to truck
(define-public (add-partner
                (truck-id uint)
                (partner principal)
                (revenue-share uint)
                (role (string-ascii 32)))
  (let ((truck (unwrap! (map-get? food-trucks { truck-id: truck-id }) ERR-TRUCK-NOT-FOUND))
        (chef-data (unwrap! (map-get? partners { truck-id: truck-id, partner: (get head-chef truck) }) ERR-TRUCK-NOT-FOUND))
        (updated-chef-share (- (get revenue-share chef-data) revenue-share))
        (current-partners (get partners (unwrap! (map-get? truck-partners { truck-id: truck-id }) ERR-TRUCK-NOT-FOUND))))
    
    ;; Validate inputs
    (asserts! (> truck-id u0) ERR-INVALID-INPUT)
    (asserts! (is-eq tx-sender (get head-chef truck)) ERR-NOT-PERMITTED)
    (asserts! (not (get operating truck)) ERR-ALREADY-OPERATING)
    (asserts! (> revenue-share u0) ERR-INVALID-INPUT)
    (asserts! (<= revenue-share (get revenue-share chef-data)) ERR-INVALID-INPUT)
    (asserts! (not (is-eq partner tx-sender)) ERR-INVALID-INPUT) ;; Can't add self
    (asserts! (> (len role) u0) ERR-INVALID-INPUT)
    
    ;; Add partner
    (map-set partners
      { truck-id: truck-id, partner: partner }
      { revenue-share: revenue-share, role: role })
    
    ;; Update head chef's share
    (map-set partners
      { truck-id: truck-id, partner: (get head-chef truck) }
      { revenue-share: updated-chef-share, role: "head-chef" })
    
    ;; Add to partner list if not already present
    (map-set truck-partners
      { truck-id: truck-id }
      { partners: (unwrap! (as-max-len? (append current-partners partner) u50) ERR-INVALID-INPUT) })
    
    (ok true)))

;; Start daily operations
(define-public (start-operations (truck-id uint))
  (let ((truck (unwrap! (map-get? food-trucks { truck-id: truck-id }) ERR-TRUCK-NOT-FOUND))
        (fee (get daily-operating-fee truck)))
    
    ;; Validate inputs
    (asserts! (> truck-id u0) ERR-INVALID-INPUT)
    (asserts! (get licensed truck) ERR-INVALID-INPUT)
    (asserts! (not (get operating truck)) ERR-ALREADY-OPERATING)
    (asserts! (>= (stx-get-balance tx-sender) fee) ERR-INSUFFICIENT-PAYMENT)
    
    ;; Transfer operating fee to contract
    (try! (stx-transfer? fee tx-sender (as-contract tx-sender)))
    
    ;; Mark as operating
    (map-set food-trucks
      { truck-id: truck-id }
      (merge truck { operating: true }))
    
    ;; Pay head chef
    (let ((head-chef (get head-chef truck)))
      (as-contract (try! (stx-transfer? fee tx-sender head-chef))))
    
    (ok true)))

;; Process daily sales revenue
(define-public (process-daily-sales
                (truck-id uint)
                (cashier principal)
                (sales-revenue uint))
  (let ((truck (unwrap! (map-get? food-trucks { truck-id: truck-id }) ERR-TRUCK-NOT-FOUND))
        (franchise-fee (/ (* sales-revenue (get franchise-cut truck)) REVENUE-BASIS))
        (partner-revenue (- sales-revenue franchise-fee)))
    
    ;; Validate inputs
    (asserts! (> truck-id u0) ERR-INVALID-INPUT)
    (asserts! (get licensed truck) ERR-INVALID-INPUT)
    (asserts! (get operating truck) ERR-INVALID-INPUT)
    (asserts! (> sales-revenue u0) ERR-INVALID-INPUT)
    (asserts! (>= (stx-get-balance tx-sender) sales-revenue) ERR-INSUFFICIENT-PAYMENT)
    
    ;; Transfer sales revenue to contract
    (try! (stx-transfer? sales-revenue tx-sender (as-contract tx-sender)))
    
    ;; Pay franchise fee to head chef
    (if (> franchise-fee u0)
        (as-contract (try! (stx-transfer? franchise-fee tx-sender (get head-chef truck))))
        true)
    
    ;; Distribute remaining revenue to partners
    (try! (allocate-partner-revenue truck-id partner-revenue))
    
    (ok true)))

;; Distribute revenue among partners (FIXED VERSION)
(define-private (allocate-partner-revenue (truck-id uint) (total-revenue uint))
  (let ((partner-list (get partners (unwrap! (map-get? truck-partners { truck-id: truck-id }) ERR-TRUCK-NOT-FOUND))))
    (begin
      (fold distribute-to-partner partner-list { truck-id: truck-id, total-revenue: total-revenue, success: true })
      (ok true))))

;; Helper function to distribute revenue to individual partner
(define-private (distribute-to-partner 
                (partner principal) 
                (data { truck-id: uint, total-revenue: uint, success: bool }))
  (if (get success data)
      (let ((partner-data (map-get? partners { truck-id: (get truck-id data), partner: partner })))
        (if (is-some partner-data)
            (let ((partner-share (get revenue-share (unwrap-panic partner-data)))
                  (partner-cut (/ (* (get total-revenue data) partner-share) REVENUE-BASIS))
                  (current-shares (default-to { pending-amount: u0 }
                                 (map-get? revenue-shares { truck-id: (get truck-id data), partner: partner }))))
              
              ;; Add to pending revenue shares
              (map-set revenue-shares
                { truck-id: (get truck-id data), partner: partner }
                { pending-amount: (+ (get pending-amount current-shares) partner-cut) })
              
              data)
            data))
      data))

;; Withdraw accumulated revenue shares
(define-public (withdraw-revenue (truck-id uint))
  (let ((shares (unwrap! (map-get? revenue-shares { truck-id: truck-id, partner: tx-sender }) ERR-NO-REVENUE-SHARE))
        (amount (get pending-amount shares)))
    
    ;; Validate inputs
    (asserts! (> truck-id u0) ERR-INVALID-INPUT)
    (asserts! (> amount u0) ERR-NO-REVENUE-SHARE)
    
    ;; Reset pending shares
    (map-set revenue-shares
      { truck-id: truck-id, partner: tx-sender }
      { pending-amount: u0 })
    
    ;; Transfer revenue shares
    (as-contract (try! (stx-transfer? amount tx-sender tx-sender)))
    
    (ok amount)))

;; Toggle truck license status (head chef only)
(define-public (toggle-license-status (truck-id uint))
  (let ((truck (unwrap! (map-get? food-trucks { truck-id: truck-id }) ERR-TRUCK-NOT-FOUND)))
    
    ;; Validate inputs
    (asserts! (> truck-id u0) ERR-INVALID-INPUT)
    (asserts! (is-eq tx-sender (get head-chef truck)) ERR-NOT-PERMITTED)
    
    ;; Toggle license status
    (map-set food-trucks
      { truck-id: truck-id }
      (merge truck { licensed: (not (get licensed truck)) }))
    
    (ok true)))

;; Read-only functions
(define-read-only (get-truck (truck-id uint))
  (map-get? food-trucks { truck-id: truck-id }))

(define-read-only (get-partner (truck-id uint) (partner principal))
  (map-get? partners { truck-id: truck-id, partner: partner }))

(define-read-only (get-revenue-share (truck-id uint) (partner principal))
  (default-to { pending-amount: u0 }
              (map-get? revenue-shares { truck-id: truck-id, partner: partner })))

(define-read-only (get-truck-partners (truck-id uint))
  (map-get? truck-partners { truck-id: truck-id }))

(define-read-only (get-next-truck-id)
  (var-get next-truck-id))

(define-read-only (truck-exists (truck-id uint))
  (is-some (map-get? food-trucks { truck-id: truck-id })))

(define-read-only (get-total-trucks)
  (- (var-get next-truck-id) u1))