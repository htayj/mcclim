(sb-sys:enable-interrupt sb-unix:sigterm
  (lambda (signal info context)
    (declare (ignore signal info context))
    (sb-ext:exit :code 143 :abort t)))

(load (sb-ext:posix-getenv "ASDF"))

(defpackage "FORK-SCRIPTS"
  (:use "COMMON-LISP")
  (:export "*ROOT*" "ASSERT-LOADED-FROM-CHECKOUT"))

(in-package "FORK-SCRIPTS")

(defvar *root*
  (truename (uiop:ensure-directory-pathname (uiop:getenv "MCCLIM_ROOT"))))

(defun assert-loaded-from-checkout ()
  (let ((source (truename (asdf:system-source-file "mcclim"))))
    (format t "~&SBCL ~A, McCLIM from ~A~%" (lisp-implementation-version) source)
    (unless (uiop:subpathp source *root*)
      (error "McCLIM was loaded from ~A, not from ~A" source *root*))))

(defun end-run (passed &key (finish-output t))
  "Leave the Lisp as the last step of a run. RUN_TO_END in environment.sh takes a run that
did not come here for a failure, whatever its exit status is."
  (let ((mark (uiop:getenvp "MCCLIM_RUN_END")))
    (when mark
      (with-open-file (stream mark :direction :output :if-exists :supersede)
        (write-line "end" stream))))
  (uiop:quit (if passed 0 1) finish-output))
