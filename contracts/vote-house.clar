;; title: vote-house
;; version: 1.0.0
;; summary: Blockchain Parliament Voting System
;; description: Secure legislative sessions with transparent voting and immutable records

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-AUTHORIZED (err u101))
(define-constant ERR-INVALID-SESSION (err u102))
(define-constant ERR-SESSION-CLOSED (err u103))
(define-constant ERR-INVALID-PROPOSAL (err u104))
(define-constant ERR-ALREADY-VOTED (err u105))
(define-constant ERR-MEMBER-NOT-FOUND (err u106))
(define-constant ERR-SESSION-ACTIVE (err u107))
(define-constant ERR-INVALID-MEMBER (err u108))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u109))
(define-constant ERR-INVALID-PARAMETERS (err u110))

;; Data Variables
(define-data-var parliament-initialized bool false)
(define-data-var next-session-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var total-members uint u0)

;; Data Maps

;; Parliament member registry
(define-map members principal {
    name: (string-ascii 50),
    role: (string-ascii 30),
    active: bool,
    join-date: uint,
    vote-count: uint
})

;; Voting sessions
(define-map sessions uint {
    name: (string-ascii 100),
    creator: principal,
    start-height: uint,
    end-height: uint,
    active: bool,
    total-proposals: uint,
    total-votes: uint
})

;; Legislative proposals
(define-map proposals uint {
    session-id: uint,
    title: (string-ascii 100),
    description: (string-ascii 500),
    proposer: principal,
    created-height: uint,
    votes-for: uint,
    votes-against: uint,
    abstentions: uint,
    status: (string-ascii 20)
})

;; Individual votes
(define-map votes {session-id: uint, proposal-id: uint, voter: principal} {
    vote: bool,
    comment: (string-ascii 200),
    timestamp: uint
})

;; Member voting history
(define-map member-votes principal (list 100 uint))

;; Session proposals list
(define-map session-proposals uint (list 50 uint))

;; Public Functions

;; Initialize parliament system
(define-public (initialize-parliament)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (not (var-get parliament-initialized)) ERR-INVALID-PARAMETERS)
        (var-set parliament-initialized true)
        (map-set members CONTRACT-OWNER {
            name: "Parliament Leader",
            role: "Administrator",
            active: true,
            join-date: stacks-block-height,
            vote-count: u0
        })
        (var-set total-members u1)
        (ok true)
    )
)

;; Add new parliament member
(define-public (add-member (member principal) (name (string-ascii 50)) (role (string-ascii 30)))
    (begin
        (asserts! (var-get parliament-initialized) ERR-INVALID-PARAMETERS)
        (asserts! (is-authorized tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (is-none (map-get? members member)) ERR-INVALID-MEMBER)
        (map-set members member {
            name: name,
            role: role,
            active: true,
            join-date: stacks-block-height,
            vote-count: u0
        })
        (var-set total-members (+ (var-get total-members) u1))
        (ok true)
    )
)

;; Remove parliament member
(define-public (remove-member (member principal))
    (let ((member-info (unwrap! (map-get? members member) ERR-MEMBER-NOT-FOUND)))
        (asserts! (is-authorized tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (get active member-info) ERR-INVALID-MEMBER)
        (map-set members member (merge member-info { active: false }))
        (var-set total-members (- (var-get total-members) u1))
        (ok true)
    )
)

;; Create new voting session
(define-public (create-session (name (string-ascii 100)) (duration uint))
    (let ((session-id (var-get next-session-id)))
        (asserts! (var-get parliament-initialized) ERR-INVALID-PARAMETERS)
        (asserts! (is-authorized tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (> duration u0) ERR-INVALID-PARAMETERS)
        (map-set sessions session-id {
            name: name,
            creator: tx-sender,
            start-height: stacks-block-height,
            end-height: (+ stacks-block-height duration),
            active: true,
            total-proposals: u0,
            total-votes: u0
        })
        (var-set next-session-id (+ session-id u1))
        (ok session-id)
    )
)

;; Submit legislative proposal
(define-public (submit-proposal (session-id uint) (title (string-ascii 100)) (description (string-ascii 500)))
    (let (
        (proposal-id (var-get next-proposal-id))
        (session-info (unwrap! (map-get? sessions session-id) ERR-INVALID-SESSION))
        (current-proposals (default-to (list) (map-get? session-proposals session-id)))
    )
        (asserts! (var-get parliament-initialized) ERR-INVALID-PARAMETERS)
        (asserts! (is-member tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (get active session-info) ERR-SESSION-CLOSED)
        (asserts! (< stacks-block-height (get end-height session-info)) ERR-SESSION-CLOSED)
        (map-set proposals proposal-id {
            session-id: session-id,
            title: title,
            description: description,
            proposer: tx-sender,
            created-height: stacks-block-height,
            votes-for: u0,
            votes-against: u0,
            abstentions: u0,
            status: "active"
        })
        (map-set session-proposals session-id (unwrap! (as-max-len? (append current-proposals proposal-id) u50) ERR-INVALID-PARAMETERS))
        (map-set sessions session-id (merge session-info { total-proposals: (+ (get total-proposals session-info) u1) }))
        (var-set next-proposal-id (+ proposal-id u1))
        (ok proposal-id)
    )
)

;; Cast vote on proposal
(define-public (cast-vote (session-id uint) (proposal-id uint) (vote bool) (comment (string-ascii 200)))
    (let (
        (session-info (unwrap! (map-get? sessions session-id) ERR-INVALID-SESSION))
        (proposal-info (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
        (vote-key {session-id: session-id, proposal-id: proposal-id, voter: tx-sender})
        (member-info (unwrap! (map-get? members tx-sender) ERR-NOT-AUTHORIZED))
    )
        (asserts! (var-get parliament-initialized) ERR-INVALID-PARAMETERS)
        (asserts! (is-member tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (get active session-info) ERR-SESSION-CLOSED)
        (asserts! (< stacks-block-height (get end-height session-info)) ERR-SESSION-CLOSED)
        (asserts! (is-eq (get session-id proposal-info) session-id) ERR-INVALID-PROPOSAL)
        (asserts! (is-none (map-get? votes vote-key)) ERR-ALREADY-VOTED)
        
        ;; Record the vote
        (map-set votes vote-key {
            vote: vote,
            comment: comment,
            timestamp: stacks-block-height
        })
        
        ;; Update proposal vote counts
        (if vote
            (map-set proposals proposal-id (merge proposal-info { votes-for: (+ (get votes-for proposal-info) u1) }))
            (map-set proposals proposal-id (merge proposal-info { votes-against: (+ (get votes-against proposal-info) u1) }))
        )
        
        ;; Update session vote count
        (map-set sessions session-id (merge session-info { total-votes: (+ (get total-votes session-info) u1) }))
        
        ;; Update member vote count
        (map-set members tx-sender (merge member-info { vote-count: (+ (get vote-count member-info) u1) }))
        
        (ok true)
    )
)

;; Close voting session
(define-public (close-session (session-id uint))
    (let ((session-info (unwrap! (map-get? sessions session-id) ERR-INVALID-SESSION)))
        (asserts! (is-authorized tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (get active session-info) ERR-INVALID-SESSION)
        (map-set sessions session-id (merge session-info { active: false }))
        (ok true)
    )
)

;; Read-Only Functions

;; Check if user is authorized (parliament leader or admin)
(define-read-only (is-authorized (user principal))
    (or 
        (is-eq user CONTRACT-OWNER)
        (match (map-get? members user)
            member-data (and (get active member-data) (is-eq (get role member-data) "Administrator"))
            false
        )
    )
)

;; Check if user is parliament member
(define-read-only (is-member (user principal))
    (match (map-get? members user)
        member-data (get active member-data)
        false
    )
)

;; Get member information
(define-read-only (get-member-info (member principal))
    (map-get? members member)
)

;; Get session details
(define-read-only (get-session-details (session-id uint))
    (map-get? sessions session-id)
)

;; Get proposal details
(define-read-only (get-proposal-details (proposal-id uint))
    (map-get? proposals proposal-id)
)

;; Get vote record
(define-read-only (get-vote-record (session-id uint) (proposal-id uint) (voter principal))
    (map-get? votes {session-id: session-id, proposal-id: proposal-id, voter: voter})
)

;; Get session proposals
(define-read-only (get-session-proposals (session-id uint))
    (default-to (list) (map-get? session-proposals session-id))
)

;; Get proposal results
(define-read-only (get-proposal-results (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal-info (some {
            title: (get title proposal-info),
            votes-for: (get votes-for proposal-info),
            votes-against: (get votes-against proposal-info),
            abstentions: (get abstentions proposal-info),
            status: (get status proposal-info),
            passed: (> (get votes-for proposal-info) (get votes-against proposal-info))
        })
        none
    )
)

;; Get parliament statistics
(define-read-only (get-parliament-stats)
    {
        total-members: (var-get total-members),
        total-sessions: (- (var-get next-session-id) u1),
        total-proposals: (- (var-get next-proposal-id) u1),
        initialized: (var-get parliament-initialized)
    }
)

;; Check if session is active
(define-read-only (is-session-active (session-id uint))
    (match (map-get? sessions session-id)
        session-info (and 
            (get active session-info) 
            (< stacks-block-height (get end-height session-info))
        )
        false
    )
)
