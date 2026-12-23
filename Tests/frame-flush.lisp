(cl:in-package #:clim-tests)

(def-suite* :mcclim.frame-flush
  :in :mcclim)

(define-application-frame flush-frame ()
  ()
  (:menu-bar nil)
  (:panes (near :application)
          (far :application)
          (button :push-button
                  :activate-callback (lambda (gadget)
                                       (declare (ignore gadget))
                                       (draw-box (find-pane-named *application-frame* 'far)))))
  (:layouts (default (vertically () near far button))))

(defun draw-box (stream)
  (draw-rectangle* stream 0 0 20 20))

(defun pending-p (stream)
  (and (climi::stream-output-pending-p stream) t))

(defun call-with-flush-frame (continuation &rest initargs)
  (let* ((port (find-port :server-path '(:null)))
         (manager (find-frame-manager :port port))
         (frame (apply #'make-application-frame 'flush-frame
                       :frame-manager manager initargs))
         (*application-frame* frame))
    (unwind-protect
         (progn
           (enable-frame frame)
           (climi::force-frame-output frame)
           (funcall continuation frame
                    (find-pane-named frame 'near)
                    (find-pane-named frame 'far)))
      (destroy-frame frame)
      (destroy-port port))))

(defmacro with-flush-frame ((frame near far &rest initargs) &body body)
  `(call-with-flush-frame (lambda (,frame ,near ,far)
                            (declare (ignorable ,frame ,near ,far))
                            ,@body)
                          ,@initargs))

(defun wait-for-input (stream)
  (stream-read-gesture stream :timeout 0))

(test frame-flush.kinds-of-output
  "Drawn, erased, added and written output is shown when the frame waits."
  (with-flush-frame (frame near far)
    (let ((record (with-new-output-record (near) (draw-box near))))
      (flet ((check (name)
               (is (pending-p near) "~A left nothing pending" name)
               (wait-for-input near)
               (is (not (pending-p near)) "~A was not flushed" name)))
        (check "drawing")
        (erase-output-record record near)
        (check "erasing")
        (stream-add-output-record near record)
        (check "adding")
        (write-string "text" near)
        (check "writing")))))

(test frame-flush.other-pane
  "Waiting on one pane shows the output of the other panes of the frame."
  (with-flush-frame (frame near far)
    (draw-box far)
    (wait-for-input near)
    (is (not (pending-p far)))))

(test frame-flush.callback
  "The output of a callback that ran while the frame waited is shown."
  (with-flush-frame (frame near far)
    (let ((button (find-pane-named frame 'button)))
      (queue-event button (make-instance 'climi::lambda-event
                                         :sheet button
                                         :thunk (lambda ()
                                                  (activate-callback button nil nil)))))
    (wait-for-input near)
    (is (plusp (output-record-count (stream-output-history far))))
    (is (not (pending-p far)))))

(test frame-flush.simple-event-loop
  "SIMPLE-EVENT-LOOP shows the output of one event before it reads the next."
  (with-flush-frame (frame near far)
    (flet ((enqueue (thunk)
             (queue-event near (make-instance 'climi::lambda-event
                                              :sheet near :thunk thunk))))
      (enqueue (lambda () (draw-box far)))
      (is (eq :shown
              (block waiting
                (enqueue (lambda ()
                           (return-from waiting (if (pending-p far) :pending :shown))))
                (clim-extensions:simple-event-loop frame)))))))

(test frame-flush.calling-frame
  "Output drawn before a dialog was opened is shown while the dialog waits."
  (with-flush-frame (caller caller-near caller-far)
    (draw-box caller-far)
    (with-flush-frame (dialog near far :calling-frame caller)
      (wait-for-input near))
    (is (not (pending-p caller-far)))))

(test frame-flush.buffered
  "A pane that buffers output is flushed only after it stops buffering."
  (with-flush-frame (frame near far)
    (setf (medium-buffering-output-p near) t)
    (draw-box near)
    (draw-box far)
    (wait-for-input near)
    (is (pending-p near))
    (is (not (pending-p far)))
    (setf (medium-buffering-output-p near) nil)
    (wait-for-input near)
    (is (not (pending-p near)))))
