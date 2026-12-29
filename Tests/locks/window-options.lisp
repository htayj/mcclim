(cl:in-package #:clim-tests)

(in-suite :mcclim.locks)

(defun signal-and-await (reached go-on)
  (sb-thread:signal-semaphore reached)
  (sb-thread:wait-on-semaphore go-on :timeout 5))

(defun window-options-now (stream)
  (climi::window-options (climi::%sheet-medium stream) stream))

(defun plain-window-p (stream)
  (equal (window-options-now stream) (climi::plain-window-options)))

(defparameter *program-options*
  (let ((options (climi::plain-window-options)))
    (setf (first options) +red+
          (first (last options)) (make-rectangle* 40 40 60 60)
          (sixth options) (make-translation-transformation 7 3))
    options))

(defun program-window-p (stream)
  (equal (window-options-now stream) *program-options*))

(defun draw-with-program-options (function stream)
  (climi::call-with-window-options function stream *program-options*))

(defun call-with-stopped-history (stream function)
  "Call FUNCTION with a function that lets another process release the history of STREAM."
  (let* ((held (sb-thread:make-semaphore))
         (go-on (sb-thread:make-semaphore))
         (worker (start-own-process
                  (lambda ()
                    (climi::with-stream-history-locked (stream :test)
                      (signal-and-await held go-on))))))
    (unwind-protect
         (progn
           (is (not (null (sb-thread:wait-on-semaphore held :timeout 5))))
           (funcall function (lambda ()
                               (sb-thread:signal-semaphore go-on)
                               (join-own-process worker :timeout 5))))
      (sb-thread:signal-semaphore go-on)
      (join-own-process worker :timeout 5))))

(test locks.window-options.wait-under-a-mirror
  "A process that has no history waits for a busy one, also when it has the mirror."
  (with-flush-frame (frame near far)
    (call-with-stopped-history
     near
     (lambda (release)
       (let* ((inside (sb-thread:make-semaphore))
              (window (frame-top-level-sheet frame))
              (worker (start-own-process
                       (lambda ()
                         (climi::with-mirror-locked (window :test)
                           (draw-with-program-options
                            (lambda ()
                              (sb-thread:signal-semaphore inside)
                              (program-window-p near))
                            near))))))
         (is (null (sb-thread:wait-on-semaphore inside :timeout 3/10)))
         (funcall release)
         (is (eq t (join-own-process worker :timeout 5 :default :hangs))))))
    (is (plain-window-p near))))

(test locks.window-options.another-history-is-free
  (with-flush-frame (frame near far)
    (climi::with-stream-history-locked (far :test)
      (draw-with-program-options
       (lambda ()
         (is (program-window-p near))
         (draw-with-program-options (lambda ()) near)
         (is (program-window-p near)))
       near)
      (is (plain-window-p near)))))

(test locks.window-options.another-history-is-busy
  "Nothing waits, and the process that has the history takes the options away."
  (with-flush-frame (frame near far)
    (dolist (exit '(:return :throw))
      (call-with-stopped-history
       near
       (lambda (release)
         (catch 'leave
           (climi::with-stream-history-locked (far :test)
             (draw-with-program-options (lambda ()
                                          (is (program-window-p near))
                                          (when (eq exit :throw) (throw 'leave nil)))
                                        near)))
         (is (program-window-p near))
         (funcall release)))
      (is (plain-window-p near)))))

(test locks.window-options.throw
  (with-flush-frame (frame near far)
    (is (eq :left (catch 'leave
                    (draw-with-program-options (lambda () (throw 'leave :left)) near))))
    (is (plain-window-p near))))

(test locks.window-options.no-deadlock-at-the-end
  "The process that has the history waits for one that this process has."
  (with-flush-frame (frame near far)
    (let ((held (sb-thread:make-semaphore))
          (waiting (sb-thread:make-semaphore))
          (worker nil))
      (flet ((note (function wait)
               (prog1 (funcall function wait)
                 (sb-thread:signal-semaphore waiting))))
        (sb-int:encapsulate 'climi::begin-history-wait 'end-of-options #'note)
        (unwind-protect
             (progn
               (finishes
                 (climi::with-stream-history-locked (far :test)
                   (draw-with-program-options
                    (lambda ()
                      (setf worker (start-own-process
                                    (lambda ()
                                      (climi::with-stream-history-locked (near :test)
                                        (sb-thread:signal-semaphore held)
                                        (climi::with-stream-history-locked (far :test)
                                          :done)))))
                      (sb-thread:wait-on-semaphore held :timeout 5)
                      (is (not (null (sb-thread:wait-on-semaphore waiting :timeout 5)))))
                    near)))
               (is (eq :done (join-own-process worker :timeout 5 :default :hangs))))
          (sb-int:unencapsulate 'climi::begin-history-wait 'end-of-options)))
      (is (plain-window-p near)))))

(defun call-with-stopped-repaint (stream function)
  "Call FUNCTION with two functions: the first one starts a repaint in another process and returns
when it paints, the second one lets it end."
  (let ((painter nil)
        (painting (sb-thread:make-semaphore))
        (go-on (sb-thread:make-semaphore))
        (region (make-rectangle* 10 10 30 30)))
    (flet ((stop (function &rest arguments)
             (when (eq sb-thread:*current-thread* painter)
               (signal-and-await painting go-on))
             (apply function arguments))
           (paint ()
             (setf painter sb-thread:*current-thread*)
             (repaint-sheet stream region))
           (end (worker)
             (sb-thread:signal-semaphore go-on)
             (join-own-process worker :timeout 5)))
      (let ((worker nil))
        (sb-int:encapsulate 'climi::stream-replay 'stopped-repaint #'stop)
        (unwind-protect
             (funcall function
                      (lambda ()
                        (setf worker (start-own-process #'paint))
                        (is (not (null (sb-thread:wait-on-semaphore painting :timeout 5)))))
                      (lambda () (end worker)))
          (when worker (end worker))
          (sb-int:unencapsulate 'climi::stream-replay 'stopped-repaint))))))

(test locks.window-options.repaint-begins-and-ends-inside
  (with-flush-frame (frame near far)
    (call-with-stopped-repaint
     near
     (lambda (begin end)
       (draw-with-program-options (lambda ()
                                    (funcall begin)
                                    (is (not (program-window-p near)))
                                    (funcall end)
                                    (is (program-window-p near)))
                                  near)))
    (is (plain-window-p near))))

(test locks.window-options.repaint-ends-last
  "The repaint finds the options, and puts them back after their program has ended."
  (with-flush-frame (frame near far)
    (dolist (other-history '(nil t))
      (call-with-stopped-repaint
       near
       (lambda (begin end)
         (flet ((draw ()
                  (draw-with-program-options begin near)
                  (is (equal +identity-transformation+
                             (medium-transformation (climi::%sheet-medium near))))
                  (is (region-equal (make-rectangle* 10 10 30 30)
                                    (climi::medium-region (climi::%sheet-medium near))))))
           (if other-history
               (climi::with-stream-history-locked (far :test) (draw))
               (draw)))
         (funcall end)))
      (is (plain-window-p near)))))

(test locks.window-options.begin-during-a-repaint
  (with-flush-frame (frame near far)
    (call-with-stopped-repaint
     near
     (lambda (begin end)
       (funcall begin)
       (climi::with-stream-history-locked (far :test)
         (draw-with-program-options (lambda () (funcall end)) near))))
    (is (plain-window-p near))))

(test locks.repaint-paints-with-the-plain-options
  "Only the region is not compared: a repaint sets its own."
  (with-flush-frame (frame near far)
    (let ((seen '()))
      (flet ((note (function &rest arguments)
               (push (equal (butlast (window-options-now near))
                            (butlast (climi::plain-window-options)))
                     seen)
               (apply function arguments)))
        (sb-int:encapsulate 'climi::stream-replay 'plain-repaint #'note)
        (unwind-protect
             (draw-with-program-options (lambda ()
                                          (repaint-sheet near +everywhere+)
                                          (handle-repaint near +everywhere+)
                                          (is (program-window-p near)))
                                        near)
          (sb-int:unencapsulate 'climi::stream-replay 'plain-repaint)))
      (is (equal '(t t) seen)))))

(defun wait-until-painting-or-locked-out (painting process history)
  "Wait until PROCESS has signalled PAINTING or is waiting for the lock of HISTORY."
  (loop repeat 10000
          thereis (or (sb-thread:wait-on-semaphore painting :timeout 1/1000)
                      (eq (sb-thread::thread-waiting-for process)
                          (climi::output-history-lock history)))))

(test locks.clearing-leaves-no-transformation
  "A repaint that starts while an area is cleared does not keep the transformation."
  (with-flush-frame (frame near far)
    (let* ((clearer sb-thread:*current-thread*)
           (medium (climi::%sheet-medium near))
           (started (sb-thread:make-semaphore))
           (painting (sb-thread:make-semaphore))
           (go-on (sb-thread:make-semaphore))
           (arrived nil)
           (worker nil))
      (flet ((clear (function sheet &rest arguments)
               (when (and (eq sheet medium) (eq sb-thread:*current-thread* clearer)
                          (null worker))
                 (setf worker (start-own-process
                               (lambda ()
                                 (sb-thread:signal-semaphore started)
                                 (repaint-sheet near (make-rectangle* 10 10 30 30)))))
                 (sb-thread:wait-on-semaphore started :timeout 5)
                 (setf arrived (wait-until-painting-or-locked-out
                                painting worker (stream-output-history near))))
               (apply function sheet arguments))
             (replay-record (function record stream &rest arguments)
               (when (and worker (eq sb-thread:*current-thread* worker))
                 (signal-and-await painting go-on))
               (apply function record stream arguments)))
        (sb-int:encapsulate 'medium-clear-area 'stopped-clear #'clear)
        (sb-int:encapsulate 'replay-output-record 'stopped-clear #'replay-record)
        (unwind-protect
             (progn
               (with-translation (near 7 3)
                 (medium-clear-area near 0 0 20 20))
               (is (not (null worker)))
               (is (not (null arrived)))
               (sb-thread:signal-semaphore go-on)
               (when worker (join-own-process worker :timeout 5)))
          (sb-thread:signal-semaphore go-on)
          (sb-int:unencapsulate 'medium-clear-area 'stopped-clear)
          (sb-int:unencapsulate 'replay-output-record 'stopped-clear)))
      (is (identity-transformation-p (medium-transformation medium))))))

(test locks.window-options.throw-while-they-are-set
  "The mark of another process is not lost when setting the options is interrupted."
  (with-flush-frame (frame near far)
    (let ((history (stream-output-history near))
          (medium (climi::%sheet-medium near)))
      (dolist (place '(climi::window-options climi::set-window-options))
        (climi::set-window-options medium near *program-options*)
        (setf (climi::output-history-window-to-reset-p history) t)
        (let ((thrown nil))
          (flet ((leave (function &rest arguments)
                   (if thrown
                       (apply function arguments)
                       (throw 'leave (setf thrown t)))))
            (sb-int:encapsulate place 'interrupted #'leave)
            (unwind-protect
                 (catch 'leave (draw-with-program-options (lambda ()) near))
              (sb-int:unencapsulate place 'interrupted)))
          (is-true thrown))
        (is (plain-window-p near) "Options stay after a throw in ~S" place)))))

(test locks.displays-clear-and-replay-each-other
  "Each display has the history of its pane and only draws on the other one."
  (with-flush-frame (frame near far)
    (draw-box near)
    (draw-box far)
    (let ((near-ready (sb-thread:make-semaphore))
          (far-ready (sb-thread:make-semaphore)))
      (flet ((display (own other mine others)
               (start-own-process
                (lambda ()
                  (let ((*application-frame* frame))
                    (updating-output (own :unique-id 'clears-the-other)
                      (signal-and-await mine others)
                      (with-translation (other 7 3)
                        (medium-clear-area other 0 0 20 20))
                      (window-erase-viewport other)
                      (replay (stream-output-history other) other)
                      ;; Neither history is free before both are through.
                      (signal-and-await mine others)))
                  :done))))
        (let ((workers (list (display near far near-ready far-ready)
                             (display far near far-ready near-ready))))
          (dolist (worker workers)
            (is (eq :done (join-own-process worker :timeout 20 :default :hangs)))))))
    (is (plain-window-p near))
    (is (plain-window-p far))))

;;; What the tests above have to find

(defun reset-window-now (history)
  (let ((stream (climi::output-history-stream history)))
    (climi::set-window-options (climi::%sheet-medium stream) stream
                               (climi::plain-window-options))))

(defun clear-without-lock (stream &rest edges)
  (force-output stream)
  (let ((transformation (medium-transformation stream)))
    (climi::with-recording-context (stream :record nil)
      (climi::letf (((medium-transformation stream) transformation))
        (apply 'medium-clear-area (climi::%sheet-medium stream) edges)))))

(defparameter *window-option-defects*
  `((locks.window-options.repaint-ends-last climi::leave-window-plain
     ,(lambda (function history)
        (declare (ignore function))
        (climi::call-with-free-history history (lambda () (reset-window-now history)))))
    (locks.window-options.wait-under-a-mirror climi::call-with-history-if-possible
     ,(lambda (function history continuation)
        (declare (ignore function))
        (unless (climi::call-with-free-history history continuation)
          (funcall continuation))))
    (locks.window-options.no-deadlock-at-the-end climi::call-with-free-history
     ,(lambda (function history continuation)
        (declare (ignore function))
        (climi::call-with-second-history
         history
         (lambda ()
           (climi::letf (((climi::output-history-lock-owner history) sb-thread:*current-thread*))
             (funcall continuation))))
        t))
    (locks.repaint-paints-with-the-plain-options climi::invoke-with-repaint-state
     ,(lambda (function paint sheet)
        (declare (ignore function sheet))
        (funcall paint)))
    (locks.window-options.repaint-begins-and-ends-inside climi::invoke-with-repaint-state
     ,(lambda (function paint sheet)
        (funcall function paint sheet)
        (when (output-recording-stream-p sheet)
          (reset-window-now (stream-output-history sheet)))))
    (locks.clearing-leaves-no-transformation medium-clear-area
     ,(lambda (function medium &rest edges)
        (if (output-recording-stream-p medium)
            (apply #'clear-without-lock medium edges)
            (apply function medium edges)))))
  "Tests, each with a function and a defect of it that the test has to find.")

(defun test-passes-p (name)
  (let ((*test-dribble* (make-broadcast-stream)))
    (results-status (run name))))

(test locks.window-options.defects-are-found
  (loop for (name function defect) in *window-option-defects*
        do (is-true (test-passes-p name) "~S fails without a defect" name)
           (sb-int:encapsulate function 'planted defect)
           (unwind-protect
                (is (not (test-passes-p name)) "~S does not find the defect of ~S" name function)
             (sb-int:unencapsulate function 'planted))))
