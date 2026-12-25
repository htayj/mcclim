(load (merge-pathnames "../../scripts/setup.lisp" *load-truename*))
(in-package "FORK-SCRIPTS")

(let ((systems (merge-pathnames
                "systems" (uiop:ensure-directory-pathname (uiop:getenv "GUI_CASE")))))
  (dolist (system (if (probe-file systems)
                      (remove "" (uiop:read-file-lines systems) :test #'string=)
                      '("mcclim")))
    (handler-bind ((sb-kernel:redefinition-warning #'muffle-warning))
      (asdf:load-system system))))
(assert-loaded-from-checkout)
(load (merge-pathnames "log.lisp" *load-truename*))
(finish-output)
(in-package "COMMON-LISP-USER")
