(cl:in-package #:clim-properties)

;;; The scripted server of the sheets module as a backend that keeps the contract.
;;; It waits in real time where the sheets module ends its script.

(defclass backend-scripted-port (sheets-port) ()
  (:documentation "The port of the server path (:BACKEND-SCRIPTED)."))

(defmethod initialize-instance :after ((port backend-scripted-port) &key)
  (setf (sheets-port-echo-p port) t))

(defmethod climb:find-port-type ((type (eql :backend-scripted)))
  (values 'backend-scripted-port 'identity))

(defclass backend-scripted-graft (sheets-graft) ())

(defmethod climb:make-graft ((port backend-scripted-port)
                             &key (orientation :default) (units :device))
  (make-instance 'backend-scripted-graft
                 :port port :mirror (sheets-port-root port)
                 :region (make-bounding-rectangle 0 0 1000 1000)
                 :orientation orientation :units units))

(defmethod process-next-event ((port backend-scripted-port) &key wait-function timeout)
  (let ((deadline (and timeout (+ (backend-now) timeout))))
    (loop
      (cond ((and wait-function (funcall wait-function))
             (return (values nil :wait-function)))
            ((sheets-port-pending port)
             (sheets-process-server-event port)
             (return t))
            ((and deadline (>= (backend-now) deadline))
             (return (values nil :timeout)))
            (t
             (sleep 1/1000))))))

(define-backend-subject :scripted
  :server-path '(:backend-scripted)
  :lacks '(:fonts :x-windows :iconify :iconify-events :geometry-is-final
           :cursors :text-input
           :pixels :read-pixels :copy-area :copy-functions :move-pixels :buffering
           :external-clipboard :connection-loss :files :pages :event-loop-thread))
