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

(defvar *drag-feedback* '())

(defun note-drag-feedback (frame presentation stream initial-x initial-y x y state)
  (declare (ignore frame presentation initial-x initial-y))
  (push (list state stream x y) *drag-feedback*))

(define-command-table drag-feedback-table)

(define-drag-and-drop-translator drag-until-release
    (integer string string drag-feedback-table
     :multiple-window t :finish-on-release t :feedback note-drag-feedback)
    (object)
  object)

(define-drag-and-drop-translator drag-until-press
    (integer string string drag-feedback-table
     :multiple-window t :finish-on-release nil :feedback note-drag-feedback)
    (object)
  object)

(defun feedback-after-drag (translator queue-events)
  "The calls of the feedback function in a drag that the events end."
  (with-degraft-frame (frame near far)
    (let ((*drag-feedback* '())
          (source (present-box 42 'integer near)))
      (setf (frame-command-table frame) 'drag-feedback-table)
      (queue-pointer near 'pointer-enter-event 150 50)
      (funcall queue-events near far)
      (catch 'leave-drag
        (within-seconds (10)
          (climi::invoke-drag-and-drop translator 'drag-feedback-table source 'string
                                       frame nil t near 5 5)))
      (reverse *drag-feedback*))))

(defun feedback-erased-p (calls)
  "Whether each call that shows feedback is followed by one that erases it there."
  (and calls
       (evenp (length calls))
       (loop for (shown erased) on calls by #'cddr
             always (and (eq :highlight (first shown))
                         (eq :unhighlight (first erased))
                         (equal (rest shown) (rest erased))))))

(test ledger.drag-feedback.release
  "Feedback is erased where it was drawn, not where the button was released."
  (let ((calls (feedback-after-drag
                'drag-until-release
                (lambda (near far)
                  (declare (ignore far))
                  (queue-pointer near 'pointer-motion-event 150 50)
                  (queue-pointer near 'pointer-button-release-event 170 60
                                 :button +pointer-left-button+)))))
    (is (feedback-erased-p calls) "~S" calls)))

(test ledger.drag-feedback.press
  "A press that ends a drag erases the feedback where it was drawn."
  (let ((calls (feedback-after-drag
                'drag-until-press
                (lambda (near far)
                  (declare (ignore far))
                  (queue-pointer near 'pointer-motion-event 150 50)
                  (queue-pointer near 'pointer-button-press-event 150 50
                                 :button +pointer-left-button+)))))
    (is (feedback-erased-p calls) "~S" calls)))

(test ledger.drag-feedback.other-window
  "Feedback is erased on the window that shows it."
  (let ((calls (feedback-after-drag
                'drag-until-release
                (lambda (near far)
                  (queue-pointer far 'pointer-motion-event 150 50)
                  (queue-pointer near 'pointer-button-release-event 150 50
                                 :button +pointer-left-button+)))))
    (is (feedback-erased-p calls) "~S" calls)))

(test ledger.drag-feedback.non-local-exit
  "Feedback is erased when something else than a button ends the drag."
  (let ((calls (feedback-after-drag
                'drag-until-release
                (lambda (near far)
                  (declare (ignore far))
                  (queue-pointer near 'pointer-motion-event 150 50)
                  (queue-thunk near (lambda () (throw 'leave-drag nil)))))))
    (is (feedback-erased-p calls) "~S" calls)))

(define-application-frame ledger-canvas-frame ()
  ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil))
  (:layouts (default canvas)))

(defvar *cleared-areas* nil)

(defmethod medium-clear-area :after ((medium clim-null:null-medium) left top right bottom)
  (when *cleared-areas*
    (vector-push-extend (mapcar #'round
                                (multiple-value-list
                                 (bounding-rectangle*
                                  (transform-region (medium-transformation medium)
                                                    (make-rectangle* left top right bottom)))))
                        *cleared-areas*)))

(test ledger.medium-clear-area
  "Clearing an area of a stream reaches the window and leaves the history alone."
  (with-ledger-frame (frame 'ledger-canvas-frame :width 100 :height 100)
    (let ((stream (find-pane-named frame 'canvas))
          (*cleared-areas* (make-array 0 :adjustable t :fill-pointer t)))
      (draw-rectangle* stream 0 0 50 50)
      (with-translation (stream 5 7)
        (medium-clear-area stream 10 10 20 20))
      (is (equalp #((15 17 25 27)) *cleared-areas*))
      (is (= 1 (output-record-count (stream-output-history stream))))
      (with-output-recording-options (stream :draw nil)
        (medium-clear-area stream 10 10 20 20))
      (is (= 1 (length *cleared-areas*)))
      (with-output-recording-options (stream :record nil)
        (medium-clear-area stream 10 10 20 20))
      (is (= 2 (length *cleared-areas*))))))

(test ledger.replay
  "Replaying a record draws it, does not record it again, and obeys the drawing switch."
  (with-ledger-frame (frame 'ledger-canvas-frame :width 100 :height 100)
    (let* ((stream (find-pane-named frame 'canvas))
           (history (stream-output-history stream))
           (record (with-new-output-record (stream)
                     (draw-rectangle* stream 0 0 50 50)))
           (*filled-areas* (make-array 0 :adjustable t :fill-pointer t)))
      (declare (special *filled-areas*))
      (flet ((drawn-p ()
               (prog1 (not (null (find '(0 0 50 50) *filled-areas*
                                       :key #'first :test #'equal)))
                 (setf (fill-pointer *filled-areas*) 0))))
        (finish-output stream)
        (drawn-p)
        (replay record stream)
        (is (drawn-p))
        (is (= 1 (output-record-count history)))
        (is (stream-recording-p stream))
        (with-output-recording-options (stream :draw nil)
          (replay record stream))
        (is (not (drawn-p)))
        (is (= 1 (output-record-count history)))))))
