(load (merge-pathnames "../../scripts/setup.lisp" *load-truename*))
(in-package "FORK-SCRIPTS")

;;; Compares the results that measure.lisp wrote for two checkouts, prints a table in
;;; Markdown, and says with its exit status whether something became slower.

(defun median (numbers)
  (let ((sorted (sort (copy-list numbers) #'<)))
    (elt sorted (floor (1- (length sorted)) 2))))

(defun lowest (numbers)
  (reduce #'min numbers))

(defstruct (measure (:copier nil))
  name title unit
  (factor 1) ; the candidate may be so many times the base,
  (margin 0)) ; and so much more

(defparameter *measures*
  (list (make-measure :name "processor" :title "Processor time" :unit "ms" :factor 1.2
                      :margin 0.5)
        (make-measure :name "elapsed" :title "Elapsed time" :unit "ms" :factor 1.3 :margin 1)
        (make-measure :name "bytes" :title "Allocated" :unit "kB" :factor 1.05 :margin 16)
        (make-measure :name "requests" :title "X requests" :unit "" :factor 1.05 :margin 5)
        (make-measure :name "sent" :title "Sent to X" :unit "kB" :factor 1.05 :margin 1)
        (make-measure :name "records" :title "Records visited" :unit "" :factor 1.05
                      :margin 20)
        (make-measure :name "repaints" :title "Repaints" :unit "" :factor 1.05 :margin 1)
        (make-measure :name "layouts" :title "Layouts" :unit "" :factor 1.05 :margin 1))
  "The limits are justified in Documentation/Fork/reports/slow-check.md.")

(defvar *values* (make-hash-table :test #'equal)
  "The values of all rounds for a list of side, action and measure.")

(defvar *actions* '())

(defun kilobytes-p (name)
  (member name '("bytes" "sent") :test #'string=))

(defun read-value (measure string)
  (if (string= measure "failed")
      string
      (let ((value (let ((*read-eval* nil)) (read-from-string string))))
        (if (kilobytes-p measure) (/ value 1024.0) value))))

(defun read-results (side)
  (dolist (file (uiop:directory-files (uiop:ensure-directory-pathname
                                       (uiop:getenv "MCCLIM_SPEED_RESULTS"))
                                      (format nil "~A-*.tsv" side)))
    (dolist (line (uiop:read-file-lines file))
      (destructuring-bind (action measure value) (uiop:split-string line :separator '(#\Tab))
        (pushnew action *actions* :test #'string=)
        (push (read-value measure value) (gethash (list side action measure) *values*))))))

(defun result (side action measure)
  (gethash (list side action (measure-name measure)) *values*))

(defun failure (side action)
  (first (gethash (list side action "failed") *values*)))

(defun measured-p (side action)
  (some (lambda (measure) (result side action measure)) *measures*))

(defun broken-p (action)
  (or (failure "candidate" action) (not (measured-p "candidate" action))))

(defun compared-p (action)
  (and (measured-p "base" action) (not (broken-p action))))

(defun change (action measure)
  "The medians of the base and of the candidate, and :MORE, :LESS or NIL. There is a change
only if all rounds of one side are beyond the median of the other one."
  (let ((base (result "base" action measure))
        (candidate (result "candidate" action measure)))
    (flet ((beyond-p (more less)
             (> (lowest more)
                (+ (* (median less) (measure-factor measure)) (measure-margin measure)))))
      (values (and base (median base))
              (and candidate (median candidate))
              (cond ((not (and base candidate)) nil)
                    ((beyond-p candidate base) :more)
                    ((beyond-p base candidate) :less))))))

(defun number-text (number)
  (cond ((< number 100) (format nil "~,1F" number))
        (t (format nil "~:D" (round number)))))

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
  (read-results "base")
  (read-results "candidate")
  (setf *actions* (reverse *actions*))
  (let ((slower (remove-if-not (lambda (action) (changed-p action :more)) *actions*))
        (faster (remove-if-not (lambda (action) (changed-p action :less)) *actions*))
        (broken (remove-if-not #'broken-p *actions*))
        (compared (count-if #'compared-p *actions*)))
    (assert *actions* () "There are no results")
    (format t "## Speed~%~%")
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
    (print-section "Less than before"
                   (remove-if (lambda (action) (member action slower)) faster))
    (format t "<details><summary>All ~D actions</summary>~%~%" (length *actions*))
    (print-table *actions*)
    (format t "</details>~%")
    (and (plusp compared) (null slower) (null broken))))

(end-run (compare))
