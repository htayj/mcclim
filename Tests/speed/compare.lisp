(load (merge-pathnames "../../scripts/setup.lisp" *load-truename*))
(in-package "FORK-SCRIPTS")
(load (merge-pathnames "results.lisp" *load-truename*))

;;; Compares the results that measure.lisp wrote for two checkouts, prints a table in
;;; Markdown, and says with its exit status whether something became slower.

(defstruct (measure (:copier nil))
  name title unit
  steady-p ; it is the same number in every run, with any backend
  (factor 1) ; the candidate may be so many times the base,
  (margin 0)) ; and so much more

(defparameter *strict-p* (uiop:getenvp "MCCLIM_SPEED_STRICT"))
(defparameter *counts-only-p* (uiop:getenvp "MCCLIM_SPEED_COUNTS_ONLY"))

(defparameter *measures*
  (list (make-measure :name "processor" :title "Processor time" :unit "ms"
                      :factor 1.2 :margin 0.5)
        (make-measure :name "elapsed" :title "Elapsed time" :unit "ms" :factor 1.3 :margin 1)
        (make-measure :name "bytes" :title "Allocated" :unit "kB" :factor 1.05 :margin 16)
        (make-measure :name "requests" :title "X requests" :unit "" :factor 1.05 :margin 5)
        (make-measure :name "sent" :title "Sent to X" :unit "kB" :factor 1.05 :margin 1)
        (make-measure :name "records" :title "Records visited" :unit "" :factor 1.05
                      :margin 20 :steady-p t)
        (make-measure :name "repaints" :title "Repaints" :unit "" :factor 1.05 :margin 1
                      :steady-p t)
        (make-measure :name "layouts" :title "Layouts" :unit "" :factor 1.05 :margin 1
                      :steady-p t))
  "The limits are justified in Documentation/Fork/reports/slow-check.md.")

(defun result (side action measure)
  (gethash (list side action (measure-name measure)) *values*))

(defun measured-p (side action)
  (some (lambda (measure) (result side action measure)) *measures*))

(defun broken-p (action)
  (or (failure "candidate" action) (not (measured-p "candidate" action))))

(defun compared-p (action)
  (and (measured-p "base" action) (not (broken-p action))))

(defun judged-p (measure)
  (or (measure-steady-p measure) (not *counts-only-p*)))

(defun share-of-higher-pairs (numbers others)
  "How many of all pairs of one of NUMBERS and one of OTHERS have the higher one in NUMBERS."
  (/ (loop for number in numbers
           sum (count-if (lambda (other) (> number other)) others))
     (* (length numbers) (length others))))

(defparameter *enough-pairs* 95/100
  "A disturbed round changes few pairs, however many rounds there are.")

(defparameter *many-pairs* 80/100
  "So many slower pairs hint at a slowdown that is below the limit.")

(defparameter *enough-rounds* 8
  "With fewer rounds the same code often looks slower by chance.")

;;; The strict comparison has the code at other places in memory in each round. That scatters the
;;; times so much that few pairs agree, so it compares means and knows their error.

(defparameter *strict-factor* 1.05)
(defparameter *strict-margin* 0.1)

(defun trimmed-mean (numbers)
  "The mean of NUMBERS without the lowest and the highest tenth, and the square of its error."
  (let* ((sorted (sort (copy-list numbers) #'<))
         (count (length sorted))
         (trimmed (max 1 (floor count 10)))
         (kept (subseq sorted trimmed (- count trimmed)))
         (all (append (make-list trimmed :initial-element (first kept)) kept
                      (make-list trimmed :initial-element (first (last kept)))))
         (mean (/ (reduce #'+ all) count)))
    (values (/ (reduce #'+ kept) (length kept))
            (/ (loop for number in all sum (expt (- number mean) 2))
               (* (length kept) (1- (length kept)))))))

(defun ratio-of-means (base candidate)
  "How many times BASE the CANDIDATE takes, as a logarithm, and its error."
  (flet ((logarithms (times)
           (mapcar (lambda (time) (log (max time 0.001))) times)))
    (multiple-value-bind (base-mean base-square) (trimmed-mean (logarithms base))
      (multiple-value-bind (mean square) (trimmed-mean (logarithms candidate))
        (values (- mean base-mean) (sqrt (+ square base-square)))))))

(defun strict-change (base candidate)
  "One of :MORE, :LESS, :OPEN for a slowdown that more rounds could confirm, :SMALL for one that
is certain but below the limit, or NIL."
  (multiple-value-bind (ratio error) (ratio-of-means base candidate)
    (let ((enough-p (and (>= (abs ratio) (log *strict-factor*))
                         (>= (abs (- (median candidate) (median base))) *strict-margin*))))
      (cond ((<= ratio (* -3 error)) (when enough-p :less))
            ((<= ratio (* 2 error)) nil)
            ((<= ratio (* 3 error)) :open)
            (enough-p :more)
            (t :small)))))

(defun visible-slowdown (error)
  "The slowdown that a comparison with this ERROR finds nine times out of ten."
  (max *strict-factor* (exp (* 4.3 error))))

(defparameter *certain-factor* 1.1
  "Two builds with the same instructions have differed by 7 %, as the code lay elsewhere within a
file. No round moves it there, so the error does not include that.")

(defparameter *more-instructions* 1.01)

(defun instructions (action)
  "The median of the million instructions of the base and of the candidate, or NIL."
  (let ((base (gethash (list "base" action "instructions") *values*))
        (candidate (gethash (list "candidate" action "instructions") *values*)))
    (when (and base candidate)
      (list (median base) (median candidate)))))

(defun strict-verdict (action base candidate)
  "As STRICT-CHANGE, but a slowdown that two builds can have by chance needs more instructions as
well. Without them it is :UNCOUNTED, and :SAME-WORK if there are no more."
  (let ((change (strict-change base candidate))
        (instructions (instructions action)))
    (cond ((not (eq change :more)) change)
          ((>= (ratio-of-means base candidate) (log *certain-factor*)) :more)
          ((null instructions) :uncounted)
          ((>= (second instructions) (* *more-instructions* (first instructions))) :more)
          (t :same-work))))

(defun strict-measure-p (measure)
  (and *strict-p* (string= (measure-name measure) "processor")))

(defun change (action measure)
  "The medians of the base and of the candidate, and :MORE, :LESS or NIL. There is a change
if one median is beyond the limit for the other one, and nearly all pairs of rounds agree."
  (let ((base (result "base" action measure))
        (candidate (result "candidate" action measure)))
    (flet ((beyond-p (more less)
             (and (> (median more)
                     (+ (* (median less) (measure-factor measure)) (measure-margin measure)))
                  (>= (share-of-higher-pairs more less) *enough-pairs*))))
      (values (and base (median base))
              (and candidate (median candidate))
              (cond ((not (and base candidate (judged-p measure))) nil)
                    ((strict-measure-p measure)
                     (case (strict-verdict action base candidate)
                       ((:more :uncounted) :more)
                       (:less :less)))
                    ((beyond-p candidate base) :more)
                    ((beyond-p base candidate) :less))))))

(defun rounds (action)
  (min (length (gethash (list "base" action "processor") *values*))
       (length (gethash (list "candidate" action "processor") *values*))))

(defun probable-slowdowns (action)
  "For each time that is below its limit but higher in many pairs: the measure and their share."
  (when (>= (rounds action) *enough-rounds*)
    (loop for measure in *measures*
          for base = (result "base" action measure)
          for candidate = (result "candidate" action measure)
          when (and (string= (measure-unit measure) "ms") base candidate
                    (judged-p measure)
                    (not (strict-measure-p measure))
                    (not (eq (nth-value 2 (change action measure)) :more)))
            unless (< (share-of-higher-pairs candidate base) *many-pairs*)
              collect (cons measure (share-of-higher-pairs candidate base)))))

(defun print-probable-slowdowns ()
  (let ((rows (loop for action in *actions*
                    nconc (loop for (measure . share) in (probable-slowdowns action)
                                collect (list action measure share)))))
    (when rows
      (format t "### Probably slower~%~%Below the limit, but higher in at least ~D % of all ~
                 pairs of rounds.~%~%" (round (* 100 *many-pairs*)))
      (format t "| Action | Time | Base, ms | Candidate, ms | Times | Higher pairs |~%~
                 |---|---|---:|---:|---:|---:|~%")
      (loop for (action measure share) in rows
            do (multiple-value-bind (base candidate) (change action measure)
                 (format t "| ~A | ~A | ~,2F | ~,2F | ~,2F | ~D % |~%" action
                         (measure-title measure) base candidate (/ candidate base)
                         (round (* 100 share)))))
      (terpri))))

(defun instructions-text (action)
  (destructuring-bind (&optional base candidate) (instructions action)
    (if base
        (format nil "~,2F to ~,2F, ~,1@F %" base candidate (* 100 (1- (/ candidate base))))
        "")))

(defun write-actions-to-count (pathname)
  "Write the names of the actions that take more time and have no count yet."
  (with-open-file (stream pathname :direction :output :if-exists :supersede)
    (format stream "~{~A~^;~}"
            (loop with processor = (first *measures*)
                  for action in *actions*
                  for base = (result "base" action processor)
                  for candidate = (result "candidate" action processor)
                  when (and *strict-p* base candidate (null (instructions action))
                            (eq (strict-change base candidate) :more))
                    collect action))))

(defun print-strict-comparison ()
  (format t "### Processor time over ~D rounds~%~%A slowdown smaller than the one in ~
             the column \"Seen from\" can stay hidden here.~%~%"
          (reduce #'min (mapcar #'rounds (remove-if-not #'compared-p *actions*))))
  (format t "| Action | Base, ms | Candidate, ms | Change, % | Error, % | Seen from, % | ~
             Instructions, million | |~%|---|---:|---:|---:|---:|---:|---:|---|~%")
  (dolist (action (remove-if-not #'compared-p *actions*))
    (let ((base (result "base" action (first *measures*)))
          (candidate (result "candidate" action (first *measures*))))
      (multiple-value-bind (ratio error) (ratio-of-means base candidate)
        (format t "| ~A | ~,2F | ~,2F | ~,1@F | ~,1F | ~,1F | ~A | ~A |~%" action
                (median base) (median candidate) (* 100 (1- (exp ratio))) (* 100 error)
                (* 100 (1- (visible-slowdown error)))
                (instructions-text action)
                (ecase (strict-verdict action base candidate)
                  (:more "**more**")
                  (:uncounted "**count the instructions first**")
                  (:same-work "more time for the same instructions")
                  (:less "less")
                  (:open "**open, more layouts**")
                  (:small "more, below the limit")
                  ((nil) ""))))))
  (terpri))

(defun print-limits ()
  (let ((measure (first *measures*)))
    (cond (*counts-only-p*
           (format t "Only~{ ~A~^,~} are compared. The other columns show the base.~%~%"
                   (mapcar (lambda (measure) (string-downcase (measure-title measure)))
                           (remove-if-not #'judged-p *measures*))))
          (*strict-p*
           (format t "Strict limits: processor time ~D % and ~A ms, and three times its ~
                      error.~%~%"
                   (round (* 100 (1- *strict-factor*))) *strict-margin*))
          (t
           (format t "Usual limits: processor time ~A times and ~A ms, in ~D % of all pairs of ~
                      rounds.~%~%"
                   (measure-factor measure) (measure-margin measure)
                   (round (* 100 *enough-pairs*)))))))

(defun change-text (action measure)
  (multiple-value-bind (base candidate change) (change action measure)
    (cond ((and (null base) (null candidate)) "-")
          ((null base) (format nil "new: ~A" (number-text candidate)))
          ((null candidate) (format nil "~A, now none" (number-text base)))
          (t (format nil "~:[~*~A~;**~A to ~A**~]" change (number-text base)
                     (number-text candidate))))))

(defun shown-measures ()
  (remove-if-not (lambda (measure)
                   (some (lambda (action)
                           (plusp (or (first (result "candidate" action measure)) 0)))
                         *actions*))
                 *measures*))

(defun print-table (actions)
  (let ((measures (shown-measures)))
    (format t "| Action |~{ ~A |~}~%|---|~{~A|~}~%"
            (mapcar (lambda (measure)
                      (format nil "~A~@[, ~A~]" (measure-title measure)
                              (when (plusp (length (measure-unit measure)))
                                (measure-unit measure))))
                    measures)
            (mapcar (constantly "---:") measures))
    (dolist (action actions)
      (format t "| ~A |~{ ~A |~}~%" action
              (mapcar (lambda (measure) (change-text action measure)) measures)))
    (terpri)))

(defun changed-p (action kind)
  (some (lambda (measure) (eq kind (nth-value 2 (change action measure)))) *measures*))

(defun print-section (title actions)
  (when actions
    (format t "### ~A~%~%" title)
    (print-table actions)))

(defun compare ()
  "Print the report. Return true if actions were compared, none became slower and none is broken."
  (dolist (side '("base" "candidate"))
    (read-results side (uiop:getenv "MCCLIM_SPEED_RESULTS")))
  (setf *actions* (reverse *actions*))
  (when *strict-p*
    (dolist (action (remove-if-not #'compared-p *actions*))
      (assert (>= (rounds action) *enough-rounds*) ()
              "The strict limits need ~D rounds, and ~A has ~D" *enough-rounds* action
              (rounds action))))
  (let ((to-count (uiop:getenvp "MCCLIM_SPEED_TO_COUNT")))
    (when to-count
      (write-actions-to-count to-count)))
  (let ((slower (remove-if-not (lambda (action) (changed-p action :more)) *actions*))
        (faster (remove-if-not (lambda (action) (changed-p action :less)) *actions*))
        (broken (remove-if-not #'broken-p *actions*))
        (compared (count-if #'compared-p *actions*)))
    (assert *actions* () "There are no results")
    (format t "## Speed~@[ with ~A~]~%~%" (uiop:getenvp "MCCLIM_SPEED_BACKEND"))
    (print-limits)
    (when (< compared (length *actions*))
      (format t "Only ~D of ~D actions could be compared.~%~%" compared (length *actions*)))
    (when (plusp compared)
      (format t "~:[~D of ~D actions need more than before~;Nothing needs more~*~*~].~%~%"
              (null slower) (length slower) compared))
    (dolist (action broken)
      (format t "**~A** fails~:[ now~;, also with the base~]: ~A~%~%" action
              (failure "base" action)
              (or (failure "candidate" action) "no figures")))
    (print-section "More than before" slower)
    (when (and *strict-p* (plusp compared))
      (print-strict-comparison))
    (print-probable-slowdowns)
    (print-section "Less than before"
                   (remove-if (lambda (action) (member action slower)) faster))
    (format t "<details><summary>All ~D actions</summary>~%~%" (length *actions*))
    (print-table *actions*)
    (format t "</details>~%")
    (and (plusp compared) (null slower) (null broken))))

(end-run (compare))
