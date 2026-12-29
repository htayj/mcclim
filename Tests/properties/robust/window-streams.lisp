(cl:in-package #:clim-properties)

;;; Window streams that take the input buffer of a frame, whose process then reads their events

(defun window-stream-loops ()
  (remove "Window Stream event loop" (clim-sys:all-processes)
          :key #'clim-sys:process-name :test-not #'equal))

(defproperty robust.window-stream.its-caller-reads-its-events
    ((steps (list (gen-member :caller :window :close) :max-length 8)))
    (:suite :mcclim.properties.robust :cost :heavy)
  "The events of the caller and of the window come in the order of their dispatch. The window goes
when the caller reads the request to close it, and the caller reads on."
  (with-ending-port (port manager)
    (let* ((caller (make-application-frame 'ending-frame :frame-manager manager))
           (loops (window-stream-loops))
           (seen '())
           (expected '()))
      (enable-frame caller)
      (let* ((window (pane-frame (open-window-stream
                                  :port port :input-buffer (climi::frame-input-buffer caller))))
             (sheets (list :caller (frame-top-level-sheet caller)
                           :window (frame-top-level-sheet window))))
        (holds (subsetp (window-stream-loops) loops) "the window has a process of its own")
        (flet ((read-events ()
                 (loop for event = (event-read-no-hang (getf sheets :caller))
                       while event
                       do (handle-event (event-sheet event) event)))
               (send (kind)
                 (let ((note (list kind (length expected))) (sheet (getf sheets kind)))
                   (push note expected)
                   (dispatch-event sheet (make-instance 'climi::lambda-event
                                                        :sheet sheet
                                                        :thunk (lambda () (push note seen)))))))
          (dolist (step steps)
            (if (eq step :close)
                (dispatch-event (getf sheets :window)
                                (make-instance 'window-manager-delete-event
                                               :sheet (getf sheets :window)))
                (send step)))
          (read-events)
          (holds (equal expected seen))
          (holds (eq (null (member :close steps)) (eq (frame-manager window) manager)))
          (holds (eq (frame-manager caller) manager))
          (close (climi::encapsulating-stream-stream window))
          (holds (null (frame-manager window)))
          (send :caller)
          (read-events)
          (holds (equal expected seen) "the caller cannot read after the window has gone"))))))

(defproperty robust.window-stream.only-the-closed-one-goes ((closed (gen-member :reader :other)))
    (:suite :mcclim.properties.robust :cost :heavy)
  "The process of a window stream reads for another one too. The user closes one of them."
  (with-ending-port (port manager)
    (let* ((reader (pane-frame (open-window-stream :port port)))
           (other (pane-frame (open-window-stream
                               :port port :input-buffer (climi::frame-input-buffer reader)))))
      (multiple-value-bind (goes stays)
          (if (eq closed :reader) (values reader other) (values other reader))
        (let ((sheet (frame-top-level-sheet goes)))
          (dispatch-event sheet (make-instance 'window-manager-delete-event :sheet sheet)))
        (loop repeat 500
              while (and (frame-manager goes) (frame-manager stays))
              do (sleep 1/100))
        (holds (eq (frame-manager stays) manager) "the wrong window has gone")
        (holds (null (frame-manager goes)))
        (when (eq stays reader)
          (let ((read (sb-thread:make-semaphore))
                (sheet (frame-top-level-sheet reader)))
            (dispatch-event sheet (make-instance 'climi::lambda-event
                                                 :sheet sheet
                                                 :thunk (lambda ()
                                                          (sb-thread:signal-semaphore read))))
            (holds (sb-thread:wait-on-semaphore read :timeout 5) "the reader does not read on")))))))

(define-planted-defect robust.window-streams-keep-their-events
    (:suite :mcclim.properties.robust
     :method (climi::frame-event-queue (climi::a-window-stream)))
  (lambda (frame)
    (declare (ignore frame))
    nil))

(define-regression robust.window-stream.its-caller-reads-its-events.closed-between
    robust.window-stream.its-caller-reads-its-events
  (:caller :window :close :caller))

(define-regression robust.window-stream.only-the-closed-one-goes.other
    robust.window-stream.only-the-closed-one-goes
  :other)
