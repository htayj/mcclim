(load (merge-pathnames "../../scripts/setup.lisp" *load-truename*))
(in-package "FORK-SCRIPTS")
(load (merge-pathnames "results.lisp" *load-truename*))

;;; Compares the results that measure.lisp wrote for two checkouts, prints a table in
;;; Markdown, and says with its exit status whether something became slower.

(defstruct (measure (:copier nil))
  name title unit
  (factor 1) ; the candidate may be so many times the base,
  (margin 0)) ; and so much more

(defparameter *strict-p* (uiop:getenvp "MCCLIM_SPEED_STRICT"))

(defparameter *measures*
  (list (make-measure :name "processor" :title "Processor time" :unit "ms"
                      :factor (if *strict-p* 1.1 1.2) :margin (if *strict-p* 0.1 0.5))
        (make-measure :name "elapsed" :title "Elapsed time" :unit "ms" :factor 1.3 :margin 1)
        (make-measure :name "bytes" :title "Allocated" :unit "kB" :factor 1.05 :margin 16)
        (make-measure :name "requests" :title "X requests" :unit "" :factor 1.05 :margin 5)
        (make-measure :name "sent" :title "Sent to X" :unit "kB" :factor 1.05 :margin 1)
        (make-measure :name "records" :title "Records visited" :unit "" :factor 1.05
                      :margin 20)
        (make-measure :name "repaints" :title "Repaints" :unit "" :factor 1.05 :margin 1)
        (make-measure :name "layouts" :title "Layouts" :unit "" :factor 1.05 :margin 1))
  "The limits are justified in Documentation/Fork/reports/slow-check.md.")

(defun result (side action measure)
  (gethash (list side action (measure-name measure)) *values*))

(defun measured-p (side action)
  (some (lambda (measure) (result side action measure)) *measures*))

(defun broken-p (action)
  (or (failure "candidate" action) (not (measured-p "candidate" action))))

(defun compared-p (action)
  (and (measured-p "base" action) (not (broken-p action))))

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
              (cond ((not (and base candidate)) nil)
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

(defun print-limits ()
  (let ((measure (first *measures*)))
    (format t "~:[Usual~;Strict~] limits: processor time ~A times and ~A ms, in ~D % of all ~
               pairs of rounds.~%~%"
            *strict-p* (measure-factor measure) (measure-margin measure)
            (round (* 100 *enough-pairs*)))))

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
  (let ((slower (remove-if-not (lambda (action) (changed-p action :more)) *actions*))
        (faster (remove-if-not (lambda (action) (changed-p action :less)) *actions*))
        (broken (remove-if-not #'broken-p *actions*))
        (compared (count-if #'compared-p *actions*)))
    (assert *actions* () "There are no results")
    (when *strict-p*
      (dolist (action (remove-if-not #'compared-p *actions*))
        (assert (>= (rounds action) *enough-rounds*) ()
                "The strict limits need ~D rounds, and ~A has ~D" *enough-rounds* action
                (rounds action))))
    (format t "## Speed~%~%")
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
    (print-probable-slowdowns)
    (print-section "Less than before"
                   (remove-if (lambda (action) (member action slower)) faster))
    (format t "<details><summary>All ~D actions</summary>~%~%" (length *actions*))
    (print-table *actions*)
    (format t "</details>~%")
    (and (plusp compared) (null slower) (null broken))))

(end-run (compare))
