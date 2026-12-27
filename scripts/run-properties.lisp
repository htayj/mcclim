(load (merge-pathnames "setup.lisp" *load-truename*))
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
  (dolist (system '("mcclim/test-util" "mcclim-raster-image" "mcclim-svg" "check-it"))
    (asdf:load-system system))
  (assert-loaded-from-checkout)
  (handler-bind ((warning #'record-warning))
    (asdf:load-system "mcclim/properties" :force '("mcclim/properties")))
  (uiop:symbol-call "CLIM-PROPERTIES" "BACKEND-LOAD-SYSTEMS")
  (format t "~&Warnings in the property system: ~D~%~{  ~A~%~}"
          (length *warnings*) (reverse *warnings*))
  (null *warnings*))

(defun run ()
  (let ((*standard-output* (make-broadcast-stream))
        (*error-output* (make-broadcast-stream)))
    (asdf:load-system "mcclim/properties")
    (uiop:symbol-call "CLIM-PROPERTIES" "BACKEND-LOAD-SYSTEMS"))
  (assert-loaded-from-checkout)
  (uiop:symbol-call "CLIM-PROPERTIES" "MAIN"))

(let ((passed (if (equal (uiop:getenv "MCCLIM_PROPERTY_STAGE") "build")
                  (build)
                  (run))))
  (finish-output)
  (end-run passed))
