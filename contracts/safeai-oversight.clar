;; SafeAI: On-Chain Predictive Policing (Ethical Oversight)
;; One-contract design, no traits, no cross-contract calls.
;; Focus: transparent forecasts, auditor reviews, and outcomes logging.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants & Error Codes
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-constant ERR_UNAUTHORIZED u100)
(define-constant ERR_FROZEN u101)
(define-constant ERR_BAD_ARGS u102)
(define-constant ERR_NOT_FOUND u103)
(define-constant ERR_DUPLICATE u104)
(define-constant ERR_TIME u105)
(define-constant ERR_ALREADY_REVIEWED u106)
(define-constant ERR_NOT_AUDITOR u107)
(define-constant ERR_STATUS u108)

(define-constant MAX_TAGS u8)
(define-constant MAX_TAG_LEN u16)
(define-constant MAX_AREA_LEN u128)
(define-constant MAX_URI_LEN u160)
(define-constant MAX_COMMENT_HASH u32)
(define-constant MAX_MODEL_HASH u32)
(define-constant MAX_JUST_HASH u32)

(define-constant LABEL_UNDECIDED u0)
(define-constant LABEL_COMPLIANT u1)
(define-constant LABEL_NONCOMPLIANT u2)

(define-constant STATUS_DRAFT u0)
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_CLOSED u2)
(define-constant STATUS_WITHDRAWN u3)

(define-constant BASIS_POINTS u10000) ;; 100.00% in basis points

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data Vars (mutable singletons)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-data-var admin principal tx-sender)
(define-data-var submissions-frozen bool false)
(define-data-var next-forecast-id uint u1)
(define-data-var min-approvals uint u1) ;; number of compliant labels suggested before being "green"

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data Maps (persistent tables)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Forecast metadata registry
(define-map forecasts
  { id: uint }
  { area: (string-ascii 128),
    start-height: uint,
    end-height: uint,
    model-hash: (buff 32),
    confidence-bps: uint,
    risk-score-bps: uint,
    justification-hash: (buff 32),
    tags: (list 8 (string-ascii 16)),
    created-by: principal,
    created-at: uint,
    status: uint }
)

;; Auditor registry
(define-map auditors
  { who: principal }
  { active: bool,
    joined-at: uint }
)

;; Reviews: one per (forecast, auditor)
(define-map reviews
  { id: uint, who: principal }
  { transparency: uint,  ;; 0..10
    privacy: uint,       ;; 0..10
    fairness: uint,      ;; 0..10
    label: uint,         ;; LABEL_* constant
    comment-hash: (buff 32),
    created-at: uint }
)

;; Outcome reporting post-forecast
(define-map outcomes
  { id: uint }
  { observed: uint,  ;; domain-specific; e.g., 1 = event, 2 = no-event
    ref-uri: (string-ascii 160),
    reported-by: principal,
    reported-at: uint }
)

;; Aggregate counts for quick summaries
(define-map forecast-stats
  { id: uint }
  { review-count: uint,
    approvals: uint,
    rejections: uint }
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Private helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-private (is-admin (who principal))
  (is-eq who (var-get admin))
)

(define-private (assert-admin)
  (begin
    (if (is-eq tx-sender (var-get admin)) (ok true) (err ERR_UNAUTHORIZED))
  )
)

(define-private (forecast-exists (id uint))
  (is-some (map-get? forecasts { id: id }))
)

(define-private (auditor-active? (who principal))
  (match (map-get? auditors { who: who })
    auditor (get active auditor)
    false
  )
)

(define-private (uint-between? (x uint) (lo uint) (hi uint))
  (and (>= x lo) (<= x hi))
)

(define-private (inc (x uint)) (+ x u1))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Admin functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-public (set-admin (new-admin principal))
  (begin
    (try! (assert-admin))
    (var-set admin new-admin)
    (ok true)
  )
)

(define-public (freeze-submissions (flag bool))
  (begin
    (try! (assert-admin))
    (var-set submissions-frozen flag)
    (ok flag)
  )
)

(define-public (set-min-approvals (n uint))
  (begin
    (try! (assert-admin))
    (if (<= n u1000)
        (begin (var-set min-approvals n) (ok n))
        (err ERR_BAD_ARGS))
  )
)

(define-public (update-forecast-status (id uint) (status uint))
  (begin
    (try! (assert-admin))
    (if (not (forecast-exists id))
        (err ERR_NOT_FOUND)
        (if (or (is-eq status STATUS_DRAFT)
                (is-eq status STATUS_ACTIVE)
                (is-eq status STATUS_CLOSED)
                (is-eq status STATUS_WITHDRAWN))
            (let ((f (unwrap! (map-get? forecasts { id: id }) (err ERR_NOT_FOUND))))
              (map-set forecasts { id: id }
                {
                  area: (get area f),
                  start-height: (get start-height f),
                  end-height: (get end-height f),
                  model-hash: (get model-hash f),
                  confidence-bps: (get confidence-bps f),
                  risk-score-bps: (get risk-score-bps f),
                  justification-hash: (get justification-hash f),
                  tags: (get tags f),
                  created-by: (get created-by f),
                  created-at: (get created-at f),
                  status: status
                })
              (ok status))
            (err ERR_STATUS)))
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Auditor functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-public (register-auditor)
  (begin
    (if (auditor-active? tx-sender)
        (err ERR_DUPLICATE)
        (begin
(map-set auditors { who: tx-sender } { active: true, joined-at: u0 })
          (ok true)))
  )
)

(define-public (unregister-auditor)
  (begin
    (if (auditor-active? tx-sender)
        (begin
(map-set auditors { who: tx-sender } { active: false, joined-at: u0 })
          (ok true))
        (err ERR_NOT_AUDITOR))
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Forecast lifecycle
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-public (submit-forecast
  (area (string-ascii 128))
  (start-height uint)
  (end-height uint)
  (model-hash (buff 32))
  (confidence-bps uint)
  (risk-score-bps uint)
  (justification-hash (buff 32))
  (tags (list 8 (string-ascii 16))))
  (begin
    (if (var-get submissions-frozen)
        (err ERR_FROZEN)
        (if (or (<= end-height start-height)
                (not (uint-between? confidence-bps u0 BASIS_POINTS))
                (not (uint-between? risk-score-bps u0 BASIS_POINTS)))
            (err ERR_BAD_ARGS)
            (let ((id (var-get next-forecast-id)))
              (map-set forecasts { id: id }
                {
                  area: area,
                  start-height: start-height,
                  end-height: end-height,
                  model-hash: model-hash,
                  confidence-bps: confidence-bps,
                  risk-score-bps: risk-score-bps,
                  justification-hash: justification-hash,
                  tags: tags,
                  created-by: tx-sender,
created-at: u0,
                  status: STATUS_ACTIVE
                })
              (map-set forecast-stats { id: id } { review-count: u0, approvals: u0, rejections: u0 })
              (var-set next-forecast-id (inc id))
              (ok id))))
  )
)

(define-public (report-outcome
  (id uint)
  (observed uint) ;; domain-specific encoding
  (ref-uri (string-ascii 160)))
  (begin
    (if (not (forecast-exists id))
        (err ERR_NOT_FOUND)
        (let ((f (unwrap! (map-get? forecasts { id: id }) (err ERR_NOT_FOUND))))
(if (not (is-eq (get status f) STATUS_CLOSED))
              (err ERR_TIME)
              (match (map-get? outcomes { id: id })
                existing (err ERR_DUPLICATE)
                (begin
(map-set outcomes { id: id }
                    { observed: observed,
                      ref-uri: ref-uri,
                      reported-by: tx-sender,
                      reported-at: u0 })
                  (ok true))))))
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Reviews & oversight
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-public (review-forecast
  (id uint)
  (transparency uint)
  (privacy uint)
  (fairness uint)
  (label uint)
  (comment-hash (buff 32)))
  (begin
    (if (not (auditor-active? tx-sender))
        (err ERR_NOT_AUDITOR)
        (if (not (forecast-exists id))
            (err ERR_NOT_FOUND)
            (if (or (> transparency u10) (> privacy u10) (> fairness u10))
                (err ERR_BAD_ARGS)
                (if (or (is-eq label LABEL_COMPLIANT) (is-eq label LABEL_NONCOMPLIANT) (is-eq label LABEL_UNDECIDED))
                    (match (map-get? reviews { id: id, who: tx-sender })
                      some-review (err ERR_ALREADY_REVIEWED)
                      (begin
(map-set reviews { id: id, who: tx-sender }
                          { transparency: transparency,
                            privacy: privacy,
                            fairness: fairness,
                            label: label,
                            comment-hash: comment-hash,
                            created-at: u0 })
                        ;; update stats
                        (let ((st (unwrap! (map-get? forecast-stats { id: id }) (err ERR_NOT_FOUND))))
                          (map-set forecast-stats { id: id }
                            {
                              review-count: (inc (get review-count st)),
                              approvals: (if (is-eq label LABEL_COMPLIANT) (inc (get approvals st)) (get approvals st)),
                              rejections: (if (is-eq label LABEL_NONCOMPLIANT) (inc (get rejections st)) (get rejections st))
                            }))
                        (ok true)))
                    (err ERR_BAD_ARGS)))))
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Read-only views
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-read-only (get-config)
  {
    admin: (var-get admin),
    submissions-frozen: (var-get submissions-frozen),
    next-forecast-id: (var-get next-forecast-id),
    min-approvals: (var-get min-approvals)
  }
)

(define-read-only (is-auditor (who principal))
  (auditor-active? who)
)

(define-read-only (get-forecast (id uint))
  (map-get? forecasts { id: id })
)

(define-read-only (get-forecast-status (id uint))
  (match (map-get? forecasts { id: id })
    f (some (get status f))
    none
  )
)

(define-read-only (get-stats (id uint))
  (map-get? forecast-stats { id: id })
)

(define-read-only (get-outcome (id uint))
  (map-get? outcomes { id: id })
)

(define-read-only (get-review (id uint) (who principal))
  (map-get? reviews { id: id, who: who })
)

(define-read-only (is-greenlit (id uint))
  (match (map-get? forecast-stats { id: id })
    st (>= (get approvals st) (var-get min-approvals))
    false
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Utility operations
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
(define-public (withdraw-forecast (id uint))
  (begin
    (let ((f? (map-get? forecasts { id: id })))
(match f?
        some-f
          (if (is-eq (get created-by some-f) tx-sender)
              (begin
                (map-set forecasts { id: id }
                  {
                    area: (get area some-f),
                    start-height: (get start-height some-f),
                    end-height: (get end-height some-f),
                    model-hash: (get model-hash some-f),
                    confidence-bps: (get confidence-bps some-f),
                    risk-score-bps: (get risk-score-bps some-f),
                    justification-hash: (get justification-hash some-f),
                    tags: (get tags some-f),
                    created-by: (get created-by some-f),
                    created-at: (get created-at some-f),
                    status: STATUS_WITHDRAWN
                  })
                (ok true))
              (err ERR_UNAUTHORIZED))
        (err ERR_NOT_FOUND)))
  )
)

(define-public (close-forecast (id uint))
  (begin
    (let ((f? (map-get? forecasts { id: id })))
(match f?
        some-f
          (if (or (is-eq (get created-by some-f) tx-sender)
                  (is-admin tx-sender))
              (begin
                (map-set forecasts { id: id }
                  {
                    area: (get area some-f),
                    start-height: (get start-height some-f),
                    end-height: (get end-height some-f),
                    model-hash: (get model-hash some-f),
                    confidence-bps: (get confidence-bps some-f),
                    risk-score-bps: (get risk-score-bps some-f),
                    justification-hash: (get justification-hash some-f),
                    tags: (get tags some-f),
                    created-by: (get created-by some-f),
                    created-at: (get created-at some-f),
                    status: STATUS_CLOSED
                  })
                (ok true))
              (err ERR_UNAUTHORIZED))
        (err ERR_NOT_FOUND)))
  )
)
