(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.repaint
  :in :mcclim.ledger)

(defclass ledger-repainting-sheet (standard-repainting-mixin climi::basic-pane)
  ((repainted :initform '() :accessor repainted)))

(defmethod handle-repaint ((sheet ledger-repainting-sheet) region)
  (push region (repainted sheet)))

(define-application-frame ledger-repaint-frame ()
  ()
  (:menu-bar nil)
  (:panes (sheet (make-pane 'ledger-repainting-sheet)))
  (:layouts (default sheet)))

(test ledger.queue-repaint
  "A sheet with the standard repainting mixin is repainted from its event queue."
  (with-ledger-frame (frame 'ledger-repaint-frame :width 100 :height 100)
    (let* ((sheet (find-pane-named frame 'sheet))
           (region (make-rectangle* 10 10 20 20))
           (repaints (lambda (event) (and (typep event 'window-repaint-event)
                                          (eq sheet (event-sheet event))))))
      (loop while (event-read-no-hang sheet))
      (setf (repainted sheet) '())
      (queue-repaint sheet (make-instance 'window-repaint-event :sheet sheet :region region))
      (is (null (repainted sheet)) "The repaint did not wait for the event queue")
      (let ((event (loop for event = (event-read-no-hang sheet)
                         while event
                         when (funcall repaints event) return event)))
        (is (not (null event)) "No repaint event was queued")
        (when event
          (is (region-equal region (window-event-region event)))
          (handle-event sheet event)
          (is (= 1 (length (repainted sheet)))))))))
