(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.events
  :in :mcclim.ledger)

(test ledger.pointer-boundary-event-kind
  "A boundary event reports the kind it was made with."
  (dolist (class '(pointer-boundary-event pointer-enter-event pointer-exit-event))
    (dolist (kind '(:ancestor :virtual :inferior :nonlinear :nonlinear-virtual nil))
      (is (eq kind (pointer-boundary-event-kind
                    (make-instance class :sheet nil :pointer nil :button nil
                                         :x 0 :y 0 :modifier-state 0 :kind kind)))))
    (is (null (pointer-boundary-event-kind
               (make-instance class :sheet nil :pointer nil :x 0 :y 0 :modifier-state 0))))))

(test ledger.pointer-event-button-initarg
  "Every pointer event class takes :BUTTON; the button events report it."
  (dolist (class '(pointer-event pointer-motion-event pointer-enter-event))
    (finishes (make-instance class :sheet nil :pointer nil :x 0 :y 0 :modifier-state 0
                                   :button +pointer-left-button+)))
  (is (eql +pointer-left-button+
           (pointer-event-button
            (make-instance 'pointer-button-press-event
                           :sheet nil :pointer nil :x 0 :y 0 :modifier-state 0
                           :button +pointer-left-button+)))))
