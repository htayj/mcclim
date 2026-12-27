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
  :lacks '(:iconify :iconify-events :geometry-is-final
           :cursors :text-input
           :pixels :read-pixels :copy-area :copy-functions :move-pixels :buffering
           :external-clipboard :connection-loss :pages :event-loop-thread))

(define-backend-subject :null
  :server-path '(:null)
  :lacks '(:inner-mirrors :stacking :title :icon :iconify :iconify-events :geometry-events
           :events :pointer :pointer-warp :grab :cursors :keys :text-input
           :pixels :read-pixels :copy-area :copy-functions :move-pixels :buffering
           :external-clipboard :connection-loss :pages :event-loop-thread)
  :known-failures
  '((backend.port.modifier-state "port-modifier-state returns NIL, not 0" 0)
    (backend.graft.region-is-its-size "graft-width and graft-height return NIL" 0)
    (backend.graft.units-agree "graft-width and graft-height return NIL" :horizontal)
    (backend.graft.screen-is-one "graft-width and graft-height return NIL" :horizontal)
    (backend.refusal.stacking "raise-mirror and bury-mirror have no method" :raise)
    (backend.refusal.title "set-mirror-name has no method" "")
    (backend.refusal.icon "set-mirror-icon has no method" nil)
    (backend.refusal.pointer-warp "the default method signals an error" (:point 0 0))
    (backend.refusal.grab-is-silent "the default method warns" nil)))
