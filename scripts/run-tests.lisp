(load (merge-pathnames "setup.lisp" *load-truename*))
(in-package "FORK-SCRIPTS")

(defvar *this-file* *load-truename*)
(defvar *seen* '())
(defvar *warnings* '())
(defvar *skipped* '())
(defvar *tests-to-ask-for* '("SELF-COMPILATION-TEST")
  "Tests that a complete run leaves out.")

(deftype excluded-warning ()
  '(or sb-kernel:redefinition-warning uiop:compile-condition))

(defun source-file ()
  (let ((file (or *compile-file-truename* *load-truename*)))
    (if (and file (uiop:subpathp file *root*) (not (equal file *this-file*)))
        (uiop:native-namestring (uiop:enough-pathname file *root*))
        "-")))

(defun one-line (string)
  (let ((words (uiop:split-string string :separator '(#\Space #\Tab #\Newline #\Return))))
    (format nil "~{~A~^ ~}" (remove "" words :test #'string=))))

(defun record-warning (condition)
  (unless (or (typep condition 'excluded-warning)
              (member condition *seen* :test #'eq))
    (push condition *seen*)
    (push (format nil "~A ~A ~A"
                  (source-file)
                  (if (typep condition 'style-warning) "STYLE-WARNING" "WARNING")
                  (one-line (let ((*package* (find-package "KEYWORD")))
                              (princ-to-string condition))))
          *warnings*)))

(defun seconds-since (start)
  (/ (- (get-internal-real-time) start) internal-time-units-per-second 1.0))

(defun peak-memory ()
  (with-open-file (stream "/proc/self/status")
    (loop for line = (read-line stream nil)
          while line
          when (uiop:string-prefix-p "VmHWM:" line)
            return (one-line (subseq line 6)))))

(let ((start (get-internal-real-time)))
  (handler-bind ((warning #'record-warning))
    (asdf:load-system "mcclim/test")
    (asdf:load-system "silex/tests"))
  (assert-loaded-from-checkout)
  (format t "~&Build: ~,1F s~%" (seconds-since start)))

(with-open-file (stream (uiop:getenv "MCCLIM_WARNINGS")
                        :direction :output :if-exists :supersede)
  (format stream "~{~A~%~}" *warnings*))

(defun record-skip (result)
  (flet ((value (reader object)
           (uiop:symbol-call "FIVEAM" reader object)))
    (let ((name (string (value "NAME" (value "TEST-CASE" result)))))
      (unless (member name *tests-to-ask-for* :test #'string=)
        (pushnew (format nil "~A: ~A" name (one-line (value "REASON" result)))
                 *skipped* :test #'string=)))))

(defun record-skips ()
  (eval `(defmethod initialize-instance :after
             ((result ,(uiop:find-symbol* "TEST-SKIPPED" "FIVEAM")) &key)
           (record-skip result))))

(defun run-suite (package)
  (let* ((start (get-internal-real-time))
         (passed (uiop:symbol-call package "RUN-TESTS")))
    (format t "~&Tests of ~A: ~,1F s~%" package (seconds-since start))
    passed))

(defun load-drei ()
  "Load Drei and its tests.  Drei adds methods to ACCEPT, so this must come after
the other suites, which test the toolkit without it."
  (let ((start (get-internal-real-time)))
    (asdf:load-system "drei-mcclim/test")
    (assert-loaded-from-checkout)
    (format t "~&Build of Drei: ~,1F s~%" (seconds-since start))))

(defun load-scigraph ()
  (let ((start (get-internal-real-time)))
    (asdf:load-system "scigraph/test")
    (assert-loaded-from-checkout)
    (format t "~&Build of Scigraph: ~,1F s~%" (seconds-since start))))

(record-skips)

(let* ((silex-passed (run-suite "SILEX/TESTS"))
       (clim-passed (run-suite "CLIM-TESTS"))
       (drei-passed (progn (load-drei) (run-suite "DREI-TESTS")))
       (scigraph-passed (progn (load-scigraph) (run-suite "SCIGRAPH.TEST"))))
  (format t "~&Peak memory of the SBCL process: ~A~%" (peak-memory))
  (with-open-file (stream (uiop:getenv "MCCLIM_SKIPPED")
                          :direction :output :if-exists :supersede)
    (format stream "~{~A~%~}" (reverse *skipped*)))
  (finish-output)
  (uiop:quit (if (and silex-passed clim-passed drei-passed scigraph-passed) 0 1)))
