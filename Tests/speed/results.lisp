(in-package "FORK-SCRIPTS")

;;; Reads the results that measure.lisp wrote.

(defun median (numbers)
  (let ((sorted (sort (copy-list numbers) #'<)))
    (elt sorted (floor (1- (length sorted)) 2))))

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

(defun read-results (side directory)
  (dolist (file (uiop:directory-files (uiop:ensure-directory-pathname directory)
                                      (format nil "~A-*.tsv" side)))
    (dolist (line (uiop:read-file-lines file))
      (destructuring-bind (action measure value) (uiop:split-string line :separator '(#\Tab))
        (pushnew action *actions* :test #'string=)
        (push (read-value measure value) (gethash (list side action measure) *values*))))))

(defun failure (side action)
  (first (gethash (list side action "failed") *values*)))

(defun number-text (number)
  (cond ((< number 100) (format nil "~,1F" number))
        (t (format nil "~:D" (round number)))))
