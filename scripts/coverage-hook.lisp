(load (sb-ext:posix-getenv "ASDF"))
(require "SB-COVER")

(defpackage "FORK-COVERAGE" (:use "COMMON-LISP"))
(in-package "FORK-COVERAGE")

;;; setup.lisp loads ASDF as well, which would take back the method below.
(sb-alien:alien-funcall
 (sb-alien:extern-alien "setenv" (function sb-alien:int sb-alien:c-string sb-alien:c-string
                                           sb-alien:int))
 "ASDF" (namestring (merge-pathnames "coverage-nothing.lisp" *load-truename*)) 1)

(defun measured-p (file)
  (let ((root (uiop:ensure-directory-pathname (uiop:getenv "MCCLIM_ROOT"))))
    (and (some (lambda (part) (uiop:subpathp file (merge-pathnames part root)))
               '("Silex/" "Toolkits/CLIM/" "Backends/"))
         (not (search "/tests/" (namestring file)))
         (not (search "/test/" (namestring file))))))

(defmethod asdf:perform :around ((operation asdf:compile-op) (file asdf:cl-source-file))
  (if (measured-p (asdf:component-pathname file))
      (progn
        (proclaim '(optimize (sb-cover:store-coverage-data 3)))
        (unwind-protect (call-next-method)
          (proclaim '(optimize (sb-cover:store-coverage-data 0)))))
      (call-next-method)))

(defun process-file (type)
  (format nil "~A/~D-~36R.~A" (uiop:getenv "MCCLIM_COVERAGE_PROCESSES")
          (sb-unix:unix-getpid) (get-universal-time) type))

(let ((started (process-file "started")))
  (with-open-file (stream started :direction :output :if-exists :supersede)
    (write-line "started" stream))
  (push (lambda ()
          (sb-cover:save-coverage-in-file (process-file "part"))
          ;; A program may call the exit hooks itself, so this can run more than once.
          (when (probe-file started)
            (rename-file started (make-pathname :type "ended" :defaults started))))
        sb-ext:*exit-hooks*))

(in-package "COMMON-LISP-USER")
