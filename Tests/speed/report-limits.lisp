(load (merge-pathnames "../../scripts/setup.lisp" *load-truename*))
(in-package "FORK-SCRIPTS")
(load (merge-pathnames "results.lisp" *load-truename*))

;;; Compares what measure.lisp wrote with MCCLIM_SPEED_LIMITS for some backends with the
;;; limits in limits.lisp, and with a base. MCCLIM_SPEED_RESULTS has a directory for each.

(defvar *backends* (uiop:split-string (uiop:getenv "MCCLIM_SPEED_BACKENDS")))

(defstruct (row (:copier nil))
  backend action limit hourly values base first total failure)

(defun mean (numbers)
  (/ (reduce #'+ numbers) (length numbers)))

(defun slow (numbers)
  "One in ten takes longer."
  (let ((sorted (sort (copy-list numbers) #'<)))
    (elt sorted (min (1- (length sorted)) (floor (* 9 (length sorted)) 10)))))

(defun waiting (row)
  "Seconds beyond the limit in an hour of work."
  (/ (* (row-hourly row)
        (mean (mapcar (lambda (value) (max 0 (- value (row-limit row)))) (row-values row))))
     1000.0))

(defun verdict (row)
  (cond ((or (row-failure row) (null (row-values row))) :fails)
        ((> (median (row-values row)) (row-limit row)) :over)
        ((> (slow (row-values row)) (row-limit row)) :sometimes)
        (t :holds)))

(defun values-of (side action measure)
  (gethash (list side action measure) *values*))

(defun read-backend (backend)
  "The rows of BACKEND: those with times and those of the memory."
  (clrhash *values*)
  (setf *actions* '())
  (dolist (side '("base" "candidate"))
    (read-results side (format nil "~A/~A/" (uiop:getenv "MCCLIM_SPEED_RESULTS") backend)))
  (let ((rows (mapcar (lambda (action) (read-row backend action)) (reverse *actions*))))
    (values (remove-if #'row-total rows) (remove-if-not #'row-total rows))))

(defun read-row (backend action)
  (let ((memory (values-of "candidate" action "memory")))
    (make-row :backend backend :action action
              :limit (first (or (values-of "candidate" action "limit")
                                (values-of "base" action "limit")))
              :hourly (first (values-of "candidate" action "hourly"))
              :values (or memory (values-of "candidate" action "value"))
              :base (or (values-of "base" action "memory") (values-of "base" action "value"))
              :first (values-of "candidate" action "first")
              :total (first (values-of "candidate" action "total"))
              :failure (failure "candidate" action))))

(defun verdict-text (row)
  (ecase (verdict row)
    (:fails (format nil "**fails: ~A**" (or (row-failure row) "no figures")))
    (:over "**no**")
    (:sometimes "not always")
    (:holds "yes")))

(defun optional-number (numbers function)
  (if numbers (number-text (funcall function numbers)) "-"))

(defun print-times (backend rows)
  (format t "### ~A~%~%| Action | Limit, ms | Base | Now | One in ten above | First time | Holds |~%~
             |---|---:|---:|---:|---:|---:|---|~%" backend)
  (dolist (row rows)
    (format t "| ~A | ~A | ~A | ~A | ~A | ~A | ~A |~%" (row-action row) (row-limit row)
            (optional-number (row-base row) #'median)
            (optional-number (row-values row) #'median)
            (optional-number (row-values row) #'slow)
            (optional-number (row-first row) #'median)
            (verdict-text row)))
  (terpri))

(defun print-memory (rows)
  (when rows
    (format t "### Memory, growth in the second hour of work, kB~%~%~
               | Backend | Memory | Limit | Base | Now | In all | Holds |~%~
               |---|---|---:|---:|---:|---:|---|~%")
    (dolist (row rows)
      (format t "| ~A | ~A | ~A | ~A | ~A | ~A | ~A |~%" (row-backend row) (row-action row)
              (row-limit row) (optional-number (row-base row) #'median)
              (optional-number (row-values row) #'median) (number-text (row-total row))
              (verdict-text row)))
    (terpri)))

(defun print-broken (rows)
  "Those that a user notices most come first."
  (format t "## Limits that do not hold~%~%")
  (dolist (row (remove-if-not (lambda (row) (eq (verdict row) :fails)) rows))
    (format t "- ~A, ~A: ~A~%" (row-action row) (row-backend row) (verdict-text row)))
  (let ((late (sort (remove-if (lambda (row) (member (verdict row) '(:fails :holds))) rows)
                    #'> :key #'waiting)))
    (if late
        (format t "~%| Action | Backend | Limit, ms | Base | Now | One in ten above | Times ~
                   an hour | Waiting, s an hour |~%|---|---|---:|---:|---:|---:|---:|---:|~%")
        (format t "~%Every measured time is within its limit.~%"))
    (dolist (row late)
      (format t "| ~A | ~A | ~A | ~A | ~A | ~A | ~A | ~,1F |~%" (row-action row)
              (row-backend row) (row-limit row) (optional-number (row-base row) #'median)
              (number-text (median (row-values row))) (number-text (slow (row-values row)))
              (row-hourly row) (waiting row)))
    (terpri)))

(defun report ()
  "Print the report. Return true if all limits hold for the median."
  (let ((times '()) (memory '()))
    (dolist (backend *backends*)
      (multiple-value-bind (backend-times backend-memory) (read-backend backend)
        (assert backend-times () "There are no results for ~A" backend)
        (push backend-times times)
        (push backend-memory memory)))
    (let* ((times (reverse times))
           (memory (apply #'append (reverse memory)))
           (rows (append (apply #'append times) memory)))
      (print-broken (apply #'append times))
      (print-memory memory)
      (loop for backend in *backends*
            for rows in times
            do (print-times backend rows))
      (notany (lambda (row) (member (verdict row) '(:fails :over))) rows))))

(end-run (report))
