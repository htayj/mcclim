(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.gadgets
  :in :mcclim.ledger)

(define-application-frame ledger-button-frame ()
  ()
  (:menu-bar nil)
  (:panes (plain :push-button :label "plain")
          (aligned :push-button :label "aligned" :align-x :right :align-y :top)
          (default-button :push-button :label "default" :show-as-default t))
  (:layouts (default (vertically () plain aligned default-button))))

(test ledger.gadget-label-alignment
  "The alignment a gadget is made with can be read, set and is used to draw."
  (with-ledger-frame (frame 'ledger-button-frame)
    (let ((plain (find-pane-named frame 'plain))
          (aligned (find-pane-named frame 'aligned)))
      (is (eq :center (gadget-label-align-x plain)))
      (is (eq :center (gadget-label-align-y plain)))
      (is (eq :right (gadget-label-align-x aligned)))
      (is (eq :top (gadget-label-align-y aligned)))
      (is (eq :left (setf (gadget-label-align-x aligned) :left)))
      (is (eq :bottom (setf (gadget-label-align-y aligned) :bottom)))
      (is (eq :left (climi::pane-align-x aligned)))
      (is (eq :bottom (climi::pane-align-y aligned))))))

(test ledger.labelled-gadget-initargs
  "Every labelled gadget class takes the alignment initargs."
  (dolist (class '(push-button toggle-button slider))
    (let ((gadget (make-instance class :label "a" :align-x :right :align-y :bottom)))
      (is (eq :right (gadget-label-align-x gadget)))
      (is (eq :bottom (gadget-label-align-y gadget))))))

