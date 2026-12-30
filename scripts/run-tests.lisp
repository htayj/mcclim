(load (merge-pathnames "setup.lisp" *load-truename*))
(load (merge-pathnames "library-guard.lisp" *load-truename*))
(in-package "FORK-SCRIPTS")

(defvar *this-file* *load-truename*)
(defvar *seen* '())
(defvar *warnings* '())
(defvar *skipped* '())
(defvar *calls-that-ask* '() "Lists of file, function and keyword.")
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

(defun record-call-that-asks (condition)
  "The class of CONDITION comes with McCLIM, which is loaded later."
  (when (string= "CALL-THAT-ASKS" (type-of condition))
    (flet ((value (reader)
             (uiop:symbol-call "CLIM-INTERNALS" reader condition)))
      (dolist (keyword (value "KEYWORDS-ASKED-FOR"))
        (pushnew (list (source-file) (value "FUNCTION-ASKED") keyword) *calls-that-ask*
                 :test #'equal)))))

(defun calls-find-their-keyword-p ()
  "Whether some method takes the keyword of each call that asks for it when it runs."
  (let ((passed t))
    (loop for (file name keyword) in *calls-that-ask*
          unless (uiop:symbol-call "CLIM-INTERNALS" "KEYWORD-OF-SOME-METHOD-P" keyword name)
            do (setf passed nil)
               (format t "~&FAIL: ~A calls ~A with ~S, which no method takes~%" file
                       (let ((*package* (find-package "KEYWORD"))) (prin1-to-string name)) keyword))
    passed))

(defun seconds-since (start)
  (/ (- (get-internal-real-time) start) internal-time-units-per-second 1.0))

(defun peak-memory ()
  (with-open-file (stream "/proc/self/status")
    (loop for line = (read-line stream nil)
          while line
          when (uiop:string-prefix-p "VmHWM:" line)
            return (one-line (subseq line 6)))))

;;; Warnings and calls that ask are heard only while a file is compiled.
(let ((compiled (directory (merge-pathnames "**/*.fasl" (asdf:apply-output-translations *root*)))))
  (when compiled
    (format t "~&FAIL: the build directory holds ~D compiled files, first ~A~%"
            (length compiled) (first compiled))
    (finish-output)
    (end-run nil)))

(let ((start (get-internal-real-time)))
  (handler-bind ((warning #'record-warning)
                 (condition #'record-call-that-asks))
    (load-test-system "mcclim/test" "mcclim/test-util")
    (load-test-system "silex/tests"))
  (assert-loaded-from-checkout)
  (format t "~&Build: ~,1F s~%" (seconds-since start)))

(with-open-file (stream (uiop:getenv "MCCLIM_WARNINGS")
                        :direction :output :if-exists :supersede)
  (format stream "~{~A~%~}" *warnings*))

;;; The second definition replaces the first, so the results of the tests would mislead.
(when (test-definition-clashes)
  (check-test-definitions)
  (finish-output)
  (end-run nil))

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

(defun load-and-run-suite (system package)
  "Files that the tests write without a directory go to that of the run."
  (let ((start (get-internal-real-time))
        (*default-pathname-defaults*
          (uiop:pathname-directory-pathname (uiop:getenv "MCCLIM_WARNINGS"))))
    (handler-bind ((condition #'record-call-that-asks))
      (load-test-system system))
    (assert-loaded-from-checkout)
    (format t "~&Build of ~A: ~,1F s~%" system (seconds-since start))
    (run-suite package)))

(defun planted-defects-fit-p ()
  "Whether each planted defect of the property suites takes the arguments of what it replaces.
Those suites define some methods that a test here has too. They run in a Lisp of their own
otherwise, so the definitions are not compared."
  (let ((start (get-internal-real-time)))
    (asdf:load-system "mcclim/properties")
    (uiop:symbol-call "CLIM-PROPERTIES" "BACKEND-LOAD-SYSTEMS")
    (assert-loaded-from-checkout)
    (let ((passed (uiop:symbol-call "FIVEAM" "RUN!"
                                    (uiop:find-symbol* "SELF-TEST.NO-PLANTED-DEFECT-IS-STALE"
                                                       "CLIM-PROPERTIES"))))
      (format t "~&Planted defects compared with what they replace: ~,1F s~%"
              (seconds-since start))
      passed)))

(defun keyword-calls-pass-p ()
  (load (uiop:subpathname *root* "Tests/keyword-calls.lisp"))
  (handler-case (uiop:symbol-call "CLIM-USER" "CHECK-KEYWORD-CALLS")
    (error (condition)
      (format t "~&FAIL: calls with keywords: ~A~%" condition)
      nil)))

(record-skips)

;;; The suite mcclim-raster-image/test is left out, because writing to an image file fails: see
;;; the known failure commands.destination.image.
;;; Drei adds methods to ACCEPT, so the suites that test the toolkit without it come first.
;;; The examples of the manual define classes and commands, so they come last.
(let ((passed (list (run-suite "SILEX/TESTS")
                    (run-suite "CLIM-TESTS")
                    (keyword-calls-pass-p)
                    (load-and-run-suite "clim-postscript/test" "CLIM-POSTSCRIPT.TEST")
                    (load-and-run-suite "clim-pdf/test" "CLIM-PDF.TEST")
                    (load-and-run-suite "drei-mcclim/test" "DREI-TESTS")
                    (load-and-run-suite "scigraph/test" "SCIGRAPH.TEST")
                    (load-and-run-suite "clouseau/test" "CLOUSEAU.TEST")
                    (load-and-run-suite "mcclim-dot/test-core" "MCCLIM-DOT.TEST-CORE")
                    (load-and-run-suite "mcclim/test-manual" "MANUAL-TESTS")
                    (planted-defects-fit-p)
                    (calls-find-their-keyword-p))))
  (format t "~&Peak memory of the SBCL process: ~A~%" (peak-memory))
  (with-open-file (stream (uiop:getenv "MCCLIM_SKIPPED")
                          :direction :output :if-exists :supersede)
    (format stream "~{~A~%~}" (reverse *skipped*)))
  (finish-output)
  (end-run (and (check-test-definitions) (every #'identity passed))))
