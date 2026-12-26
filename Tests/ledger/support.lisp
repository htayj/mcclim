(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger
  :in :mcclim)

(defun call-with-ledger-frame (continuation name &rest initargs)
  (let* ((port (find-port :server-path '(:null)))
         (manager (find-frame-manager :port port))
         (frame (apply #'make-application-frame name :frame-manager manager initargs))
         (*application-frame* frame))
    (unwind-protect
         (progn
           (enable-frame frame)
           (funcall continuation frame))
      (destroy-frame frame)
      (destroy-port port))))

(defmacro with-ledger-frame ((frame name &rest initargs) &body body)
  `(call-with-ledger-frame (lambda (,frame) ,@body) ,name ,@initargs))

(define-presentation-type genera-arguments-type ())

(define-presentation-type tall-object ())
