(load (merge-pathnames "setup.lisp" *load-truename*))
(load (merge-pathnames "library-guard.lisp" *load-truename*))
(in-package "FORK-SCRIPTS")

(defvar *warnings* '())

(defun record-warning (condition)
  (unless (typep condition '(or sb-kernel:redefinition-warning uiop:compile-condition))
    (pushnew (format nil "~@[~A: ~]~A"
                     (when *compile-file-truename*
                       (uiop:enough-pathname *compile-file-truename* *root*))
                     condition)
             *warnings* :test #'string=)))

(defun build ()
  (dolist (system (asdf:system-depends-on (asdf:find-system "mcclim/properties")))
    (if (equal system "mcclim/test-util")
        (load-test-system system)
        (asdf:load-system system)))
  (assert-loaded-from-checkout)
  (let ((library (definitions))
        (replaced '()))
    (handler-bind ((warning #'record-warning))
      (load-test-system "mcclim/properties"))
    (setf replaced (replaced-definitions library))
    (uiop:symbol-call "CLIM-PROPERTIES" "BACKEND-LOAD-SYSTEMS")
    (format t "~&Warnings in the property system: ~D~%~{  ~A~%~}"
            (length *warnings*) (reverse *warnings*))
    (format t "~&Definitions of the library that the property system replaces: ~D~%~
               ~:{  ~S (~(~A~))~%~}"
            (length replaced) replaced)
    (and (check-test-definitions) (null *warnings*) (null replaced))))

(defun run ()
  (let ((*standard-output* (make-broadcast-stream))
        (*error-output* (make-broadcast-stream)))
    (asdf:load-system "mcclim/properties")
    (uiop:symbol-call "CLIM-PROPERTIES" "BACKEND-LOAD-SYSTEMS"))
  (assert-loaded-from-checkout)
  (uiop:symbol-call "CLIM-PROPERTIES" "MAIN"))

(defun load-only ()
  (asdf:load-system "mcclim/properties")
  (uiop:symbol-call "CLIM-PROPERTIES" "BACKEND-LOAD-SYSTEMS")
  t)

(let* ((stage (uiop:getenv "MCCLIM_PROPERTY_STAGE"))
       (passed (cond ((equal stage "build") (build))
                     ((equal stage "load") (load-only))
                     (t (run)))))
  (finish-output)
  (end-run passed))
