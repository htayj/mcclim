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
