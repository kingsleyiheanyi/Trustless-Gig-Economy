;; FreelanceChain - Decentralized Freelancer Reputation & Escrow Platform Contract
;; A trustless platform enabling freelance work agreements with built-in escrow,
;; reputation tracking, and community-driven dispute resolution through peer jury voting

;; Error code definitions for contract operations
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-RESOURCE-NOT-FOUND (err u101))
(define-constant ERR-INVALID-PAYMENT-AMOUNT (err u102))
(define-constant ERR-PROFILE-ALREADY-REGISTERED (err u103))
(define-constant ERR-INVALID-CONTRACT-STATE (err u104))
(define-constant ERR-INSUFFICIENT-JURY-STAKE (err u105))
(define-constant ERR-DISPUTE-VOTING-EXPIRED (err u106))

;; Contract deployer address stored at deployment
(define-constant contract-deployer tx-sender)

;; Platform configuration parameters
(define-data-var minimum-juror-stake-amount uint u1000000) ;; Minimum 1 STX required to join jury
(define-data-var dispute-voting-window uint u1008) ;; Approximately 7 days in Bitcoin blocks
(define-data-var jury-compensation-rate uint u10) ;; 10% of disputed amount distributed to jurors

;; Freelancer account information storage
(define-map freelancer-registry
  principal
  {
    reputation-points: uint,
    projects-completed: uint,
    lifetime-earnings: uint,
    favorable-dispute-outcomes: uint,
    unfavorable-dispute-outcomes: uint,
    account-status: bool
  }
)

;; Client account information storage
(define-map client-registry
  principal
  {
    contracts-initiated: uint,
    cumulative-spending: uint,
    reputation-points: uint,
    account-status: bool
  }
)

;; Work agreement records between clients and freelancers
(define-map project-agreements
  uint
  {
    hiring-client: principal,
    assigned-freelancer: principal,
    escrowed-payment: uint,
    work-description: (string-ascii 500),
    agreement-state: (string-ascii 20), ;; States: "pending", "active", "completed", "disputed"
    timestamp-created: uint,
    timestamp-completed: (optional uint),
    timestamp-disputed: (optional uint)
  }
)

;; Performance reviews submitted after project completion
(define-map project-feedback
  uint
  {
    client-satisfaction-score: uint,
    freelancer-satisfaction-score: uint,
    client-written-feedback: (string-ascii 500),
    freelancer-written-feedback: (string-ascii 500),
    feedback-timestamp: uint
  }
)

;; Dispute case records with jury voting mechanism
(define-map dispute-cases
  uint
  {
    disputed-project-id: uint,
    dispute-initiator: principal,
    dispute-justification: (string-ascii 500),
    case-status: (string-ascii 20), ;; States: "open", "voting", "resolved"
    timestamp-opened: uint,
    voting-deadline: uint,
    selected-jury-panel: (list 5 principal),
    client-favorable-votes: uint,
    freelancer-favorable-votes: uint,
    winning-party: (optional principal)
  }
)

;; Individual juror stakes and voting records per dispute
(define-map juror-participation
  { case-id: uint, juror-address: principal }
  { staked-amount: uint, submitted-vote: (optional bool) } ;; Vote: true supports client, false supports freelancer
)

;; Auto-incrementing identifier for new project agreements
(define-data-var next-project-identifier uint u1)

;; Auto-incrementing identifier for new dispute cases
(define-data-var next-dispute-identifier uint u1)

;; Creates a freelancer account profile in the platform
;; Returns success if registration completes, error if already registered
(define-public (register-as-freelancer)
  (let ((registering-user tx-sender))
    (asserts! (is-none (map-get? freelancer-registry registering-user)) ERR-PROFILE-ALREADY-REGISTERED)
    (ok (map-set freelancer-registry registering-user {
      reputation-points: u100,
      projects-completed: u0,
      lifetime-earnings: u0,
      favorable-dispute-outcomes: u0,
      unfavorable-dispute-outcomes: u0,
      account-status: true
    }))
  )
)

;; Creates a client account profile in the platform
;; Returns success if registration completes, error if already registered
(define-public (register-as-client)
  (let ((registering-user tx-sender))
    (asserts! (is-none (map-get? client-registry registering-user)) ERR-PROFILE-ALREADY-REGISTERED)
    (ok (map-set client-registry registering-user {
      contracts-initiated: u0,
      cumulative-spending: u0,
      reputation-points: u100,
      account-status: true
    }))
  )
)

;; Establishes a new work agreement with escrowed payment
;; Client funds are locked in contract until project completion or dispute resolution
;; Parameters: target freelancer, payment amount in microSTX, work description
;; Returns: unique project identifier
(define-public (establish-work-agreement (selected-freelancer principal) (payment-amount uint) (project-details (string-ascii 500)))
  (let (
    (new-project-id (var-get next-project-identifier))
    (initiating-client tx-sender)
  )
    (asserts! (> payment-amount u0) ERR-INVALID-PAYMENT-AMOUNT)
    (asserts! (> (len project-details) u0) ERR-INVALID-PAYMENT-AMOUNT)
    (asserts! (is-some (map-get? client-registry initiating-client)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-some (map-get? freelancer-registry selected-freelancer)) ERR-RESOURCE-NOT-FOUND)
    
    ;; Transfer payment to contract escrow
    (try! (stx-transfer? payment-amount initiating-client (as-contract tx-sender)))
    
    ;; Record the work agreement details
    (map-set project-agreements new-project-id {
      hiring-client: initiating-client,
      assigned-freelancer: selected-freelancer,
      escrowed-payment: payment-amount,
      work-description: project-details,
      agreement-state: "pending",
      timestamp-created: block-height,
      timestamp-completed: none,
      timestamp-disputed: none
    })
    
    ;; Update client's contract counter
    (match (map-get? client-registry initiating-client)
      client-record (map-set client-registry initiating-client (merge client-record {
        contracts-initiated: (+ (get contracts-initiated client-record) u1)
      }))
      false
    )
    
    ;; Increment global project counter
    (var-set next-project-identifier (+ new-project-id u1))
    (ok new-project-id)
  )
)

;; Freelancer accepts pending work agreement and activates project
;; Only the assigned freelancer can accept their project
;; Parameter: project identifier
;; Returns: success boolean
(define-public (accept-work-agreement (project-id uint))
  (let (
    (accepting-freelancer tx-sender)
    (agreement-record (unwrap! (map-get? project-agreements project-id) ERR-RESOURCE-NOT-FOUND))
  )
    (asserts! (is-eq accepting-freelancer (get assigned-freelancer agreement-record)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get agreement-state agreement-record) "pending") ERR-INVALID-CONTRACT-STATE)
    
    (ok (map-set project-agreements project-id (merge agreement-record {
      agreement-state: "active"
    })))
  )
)

;; Client marks project as complete and releases escrowed payment to freelancer
;; Updates both client and freelancer reputation and statistics
;; Parameter: project identifier
;; Returns: success boolean
(define-public (finalize-project-and-release-payment (project-id uint))
  (let (
    (completing-client tx-sender)
    (agreement-record (unwrap! (map-get? project-agreements project-id) ERR-RESOURCE-NOT-FOUND))
    (project-freelancer (get assigned-freelancer agreement-record))
    (payment-to-release (get escrowed-payment agreement-record))
  )
    (asserts! (is-eq completing-client (get hiring-client agreement-record)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get agreement-state agreement-record) "active") ERR-INVALID-CONTRACT-STATE)
    
    ;; Transfer payment from escrow to freelancer
    (try! (as-contract (stx-transfer? payment-to-release tx-sender project-freelancer)))
    
    ;; Update project status with completion timestamp
    (map-set project-agreements project-id (merge agreement-record {
      agreement-state: "completed",
      timestamp-completed: (some block-height)
    }))
    
    ;; Enhance freelancer profile with completion metrics
    (match (map-get? freelancer-registry project-freelancer)
      freelancer-record (map-set freelancer-registry project-freelancer (merge freelancer-record {
        projects-completed: (+ (get projects-completed freelancer-record) u1),
        lifetime-earnings: (+ (get lifetime-earnings freelancer-record) payment-to-release),
        reputation-points: (+ (get reputation-points freelancer-record) u5)
      }))
      false
    )
    
    ;; Update client spending record
    (match (map-get? client-registry completing-client)
      client-record (map-set client-registry completing-client (merge client-record {
        cumulative-spending: (+ (get cumulative-spending client-record) payment-to-release)
      }))
      false
    )
    
    (ok true)
  )
)

;; Allows clients or freelancers to submit performance reviews after completion
;; Reviews include numerical rating (1-5 stars) and written feedback
;; Parameters: project identifier, rating score, written review text
;; Returns: success boolean
(define-public (submit-performance-review (project-id uint) (star-rating uint) (written-review (string-ascii 500)))
  (let (
    (reviewing-user tx-sender)
    (agreement-record (unwrap! (map-get? project-agreements project-id) ERR-RESOURCE-NOT-FOUND))
  )
    (asserts! (is-eq (get agreement-state agreement-record) "completed") ERR-INVALID-CONTRACT-STATE)
    (asserts! (and (>= star-rating u1) (<= star-rating u5)) ERR-INVALID-PAYMENT-AMOUNT)
    (asserts! (> (len written-review) u0) ERR-INVALID-PAYMENT-AMOUNT)
    (asserts! (or (is-eq reviewing-user (get hiring-client agreement-record)) 
                  (is-eq reviewing-user (get assigned-freelancer agreement-record))) ERR-UNAUTHORIZED-ACCESS)
    
    (let ((existing-feedback (map-get? project-feedback project-id)))
      (if (is-some existing-feedback)
        ;; Append to existing review record
        (let ((feedback-record (unwrap-panic existing-feedback)))
          (if (is-eq reviewing-user (get hiring-client agreement-record))
            ;; Client submitting review
            (ok (map-set project-feedback project-id (merge feedback-record {
              client-satisfaction-score: star-rating,
              client-written-feedback: written-review
            })))
            ;; Freelancer submitting review
            (ok (map-set project-feedback project-id (merge feedback-record {
              freelancer-satisfaction-score: star-rating,
              freelancer-written-feedback: written-review
            })))
          )
        )
        ;; Create initial review record
        (if (is-eq reviewing-user (get hiring-client agreement-record))
          ;; Client creating first review
          (ok (map-set project-feedback project-id {
            client-satisfaction-score: star-rating,
            freelancer-satisfaction-score: u0,
            client-written-feedback: written-review,
            freelancer-written-feedback: "",
            feedback-timestamp: block-height
          }))
          ;; Freelancer creating first review
          (ok (map-set project-feedback project-id {
            client-satisfaction-score: u0,
            freelancer-satisfaction-score: star-rating,
            client-written-feedback: "",
            freelancer-written-feedback: written-review,
            feedback-timestamp: block-height
          }))
        )
      )
    )
  )
)

;; Opens a formal dispute case for active projects when conflicts arise
;; Changes project state to disputed and creates a case for jury voting
;; Parameters: project identifier, written justification for dispute
;; Returns: unique dispute case identifier
(define-public (open-dispute-case (project-id uint) (dispute-reasoning (string-ascii 500)))
  (let (
    (disputing-party tx-sender)
    (agreement-record (unwrap! (map-get? project-agreements project-id) ERR-RESOURCE-NOT-FOUND))
    (new-case-id (var-get next-dispute-identifier))
  )
    (asserts! (or (is-eq disputing-party (get hiring-client agreement-record)) 
                  (is-eq disputing-party (get assigned-freelancer agreement-record))) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get agreement-state agreement-record) "active") ERR-INVALID-CONTRACT-STATE)
    (asserts! (> (len dispute-reasoning) u0) ERR-INVALID-PAYMENT-AMOUNT)
    
    ;; Mark project as under dispute
    (map-set project-agreements project-id (merge agreement-record {
      agreement-state: "disputed",
      timestamp-disputed: (some block-height)
    }))
    
    ;; Initialize dispute case with voting parameters
    (map-set dispute-cases new-case-id {
      disputed-project-id: project-id,
      dispute-initiator: disputing-party,
      dispute-justification: dispute-reasoning,
      case-status: "open",
      timestamp-opened: block-height,
      voting-deadline: (+ block-height (var-get dispute-voting-window)),
      selected-jury-panel: (list),
      client-favorable-votes: u0,
      freelancer-favorable-votes: u0,
      winning-party: none
    })
    
    (var-set next-dispute-identifier (+ new-case-id u1))
    (ok new-case-id)
  )
)

;; Community members join as jurors by staking STX tokens
;; Jurors earn rewards for participating in dispute resolution
;; Requires minimum stake amount defined in contract parameters
;; Parameter: dispute case identifier
;; Returns: success boolean
(define-public (stake-and-join-jury (case-id uint))
  (let (
    (prospective-juror tx-sender)
    (case-record (unwrap! (map-get? dispute-cases case-id) ERR-RESOURCE-NOT-FOUND))
    (required-stake (var-get minimum-juror-stake-amount))
  )
    (asserts! (is-eq (get case-status case-record) "open") ERR-INVALID-CONTRACT-STATE)
    (asserts! (< (len (get selected-jury-panel case-record)) u5) ERR-INVALID-CONTRACT-STATE)
    
    ;; Lock juror's stake in contract
    (try! (stx-transfer? required-stake prospective-juror (as-contract tx-sender)))
    
    ;; Add juror to panel and transition to voting if panel full
    (map-set dispute-cases case-id (merge case-record {
      selected-jury-panel: (unwrap! (as-max-len? (append (get selected-jury-panel case-record) prospective-juror) u5) ERR-INVALID-CONTRACT-STATE),
      case-status: (if (is-eq (+ (len (get selected-jury-panel case-record)) u1) u5) "voting" "open")
    }))
    
    ;; Record juror's stake details
    (map-set juror-participation { case-id: case-id, juror-address: prospective-juror } {
      staked-amount: required-stake,
      submitted-vote: none
    })
    
    (ok true)
  )
)

;; Jurors cast their binding vote on dispute outcome
;; Votes determine whether client or freelancer receives escrowed funds
;; Parameters: dispute case identifier, vote direction (true=client, false=freelancer)
;; Returns: success boolean
(define-public (cast-jury-vote (case-id uint) (vote-supports-client bool))
  (let (
    (voting-juror tx-sender)
    (case-record (unwrap! (map-get? dispute-cases case-id) ERR-RESOURCE-NOT-FOUND))
    (juror-record (unwrap! (map-get? juror-participation { case-id: case-id, juror-address: voting-juror }) ERR-UNAUTHORIZED-ACCESS))
  )
    (asserts! (is-eq (get case-status case-record) "voting") ERR-INVALID-CONTRACT-STATE)
    (asserts! (< block-height (get voting-deadline case-record)) ERR-DISPUTE-VOTING-EXPIRED)
    (asserts! (is-none (get submitted-vote juror-record)) ERR-PROFILE-ALREADY-REGISTERED)
    
    ;; Permanently record juror's vote
    (map-set juror-participation { case-id: case-id, juror-address: voting-juror } (merge juror-record {
      submitted-vote: (some vote-supports-client)
    }))
    
    ;; Increment appropriate vote counter
    (if vote-supports-client
      (map-set dispute-cases case-id (merge case-record {
        client-favorable-votes: (+ (get client-favorable-votes case-record) u1)
      }))
      (map-set dispute-cases case-id (merge case-record {
        freelancer-favorable-votes: (+ (get freelancer-favorable-votes case-record) u1)
      }))
    )
    
    (ok true)
  )
)

;; Retrieves complete freelancer profile information
;; Parameter: freelancer's principal address
;; Returns: optional profile record with reputation and statistics
(define-read-only (fetch-freelancer-profile (freelancer-address principal))
  (map-get? freelancer-registry freelancer-address)
)

;; Retrieves complete client profile information
;; Parameter: client's principal address
;; Returns: optional profile record with spending and reputation
(define-read-only (fetch-client-profile (client-address principal))
  (map-get? client-registry client-address)
)

;; Retrieves work agreement details
;; Parameter: project identifier
;; Returns: optional agreement record with all project details
(define-read-only (fetch-project-agreement (project-id uint))
  (map-get? project-agreements project-id)
)

;; Retrieves performance reviews for completed project
;; Parameter: project identifier
;; Returns: optional review record with ratings and feedback from both parties
(define-read-only (fetch-project-feedback (project-id uint))
  (map-get? project-feedback project-id)
)

;; Retrieves dispute case information including voting status
;; Parameter: dispute case identifier
;; Returns: optional dispute record with jury panel and vote tallies
(define-read-only (fetch-dispute-details (case-id uint))
  (map-get? dispute-cases case-id)
)

;; Returns the next available project identifier
;; Returns: unsigned integer representing next project ID
(define-read-only (get-current-project-counter)
  (var-get next-project-identifier)
)

;; Returns the next available dispute case identifier
;; Returns: unsigned integer representing next dispute ID
(define-read-only (get-current-dispute-counter)
  (var-get next-dispute-identifier)
)