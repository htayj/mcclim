(cl:in-package #:clim-tests)

(in-suite :mcclim.locks)

(test locks.empty-recursive-flush
  (with-flush-frame (frame near far)
    (let ((calls 0))
      (flet ((flush ()
               (when (> (incf calls) 30) (error "Empty flushes never end"))
               (force-output near)))
        (climi::call-with-stream-finish near #'flush)
        (is (= 1 calls))))))

(test locks.layout-writes-on-every-pass
  (with-flush-frame (frame near far)
    (let ((calls 0))
      (flet ((layout (function stream)
               (when (eq stream near)
                 (when (> (incf calls) 40) (error "Layout never stops writing"))
                 (draw-box stream)
                 (setf (climi::needs-layout-p stream) t)
                 (finish-output stream))
               (funcall function stream)))
        (sb-int:encapsulate 'climi::output-changes-space-p 'endless-finish #'layout)
        (unwind-protect
             (progn
               (setf (climi::needs-layout-p near) t)
               (let ((failure (handler-case (force-output near)
                                (error (condition) condition))))
                 (is (eq 'climi::endless-stream-finish (type-of failure)))
                 (is (search (princ-to-string near) (princ-to-string failure)))
                 (is (<= 2 calls 40))))
          (sb-int:unencapsulate 'climi::output-changes-space-p 'endless-finish))
        (finish-output near)
        (is (not (pending-p near)))))))

(defun next-pass (stream)
  (slot-value stream 'climi::pending-finish))

(defun wait-until-true (function)
  (loop repeat 500 until (funcall function) do (sleep 1/100))
  (or (funcall function) (error "Nothing happened within five seconds")))

(defun check-flushes-in-turn (owner-asks-p)
  (with-flush-frame (frame near far)
    (let ((passes 0)
          (ended nil)
          (workers '()))
      (labels ((write-on ()
                 (let ((*application-frame* frame))
                   (loop until ended do (force-output near))
                   :done))
               (paint ()
                 (when (> (incf passes) 40)
                   (throw 'leave :kept))
                 (when (<= passes 2)
                   (push (start-own-process #'write-on) workers))
                 (when owner-asks-p
                   (force-output near))
                 (wait-until-true (lambda ()
                                    (and (next-pass near)
                                         (climi::finish-pass-waiters (next-pass near)))))))
        (unwind-protect
             (is (eq :returned
                     (catch 'leave
                       (climi::call-with-stream-finish near #'paint)
                       :returned))
                 "The first process still paints for the others after ~D passes" passes)
          (setf ended t)
          (dolist (worker workers)
            (is (eq :done (join-own-process worker :timeout 5)))
            (when (sb-thread:thread-alive-p worker) (sb-thread:terminate-thread worker))))))))

(test locks.owner-returns-while-others-flush-in-turn
  "Two processes that take turns to ask for one more pass do not keep the first one."
  (check-flushes-in-turn nil)
  (check-flushes-in-turn t))

(test locks.owner-returns-while-others-leave-work
  "Processes that ask for a pass and cannot wait for it do not keep the first one either."
  (with-flush-frame (frame near far)
    (let ((window (frame-top-level-sheet frame))
          (passes 0))
      (flet ((leave-request ()
               (let ((*application-frame* frame))
                 (climi::with-mirror-locked (window :test)
                   (draw-box near)
                   (finish-output near))
                 :returned))
             (next-retry ()
               (loop for event = (event-read-no-hang near)
                     while event
                     when (and (typep event 'climi::lambda-event) (eq (event-sheet event) near))
                       return event)))
        (setf (climi::frame-process frame) (clim-sys:current-process))
        (unwind-protect
             (progn
               (is (eq :returned
                       (catch 'leave
                         (climi::call-with-stream-finish
                          near (lambda ()
                                 (when (> (incf passes) 40) (throw 'leave :kept))
                                 (unless (eq :returned
                                             (join-own-process (start-own-process #'leave-request)
                                                               :timeout 5))
                                   (error "The requester did not return"))))
                         :returned))
                   "The first process still paints for the others after ~D passes" passes)
               (is (pending-p near))
               (let ((retry (next-retry)))
                 (is (not (null retry)) "Nobody paints what the others left")
                 (when retry (handle-event near retry)))
               (is (not (pending-p near))))
          (setf (climi::frame-process frame) nil))))))

(test locks.owner-waits-for-its-own-request
  "What a layout writes and flushes is painted when the flush that ran the layout returns, also if
another process does that pass."
  (with-flush-frame (frame near far)
    (let ((worker nil))
      (flet ((layout (function stream)
               (when (and (eq stream near) (not worker))
                 (setf worker (start-own-process
                               (lambda ()
                                 (let ((*application-frame* frame))
                                   (climi::with-painting-later (near) (force-output near))
                                   :done))))
                 (wait-until-true (lambda () (next-pass near)))
                 (draw-box near)
                 (finish-output near))
               (funcall function stream)))
        (sb-int:encapsulate 'climi::output-changes-space-p 'own-request #'layout)
        (unwind-protect
             (progn
               (setf (climi::needs-layout-p near) t)
               (force-output near)
               (is (not (pending-p near)))
               (is (eq :done (join-own-process worker :timeout 5))))
          (sb-int:unencapsulate 'climi::output-changes-space-p 'own-request))))))

(defun check-heir-that-leaves (other-waiter-p)
  (with-flush-frame (frame near far)
    (let ((window (frame-top-level-sheet frame))
          (lock (climi::immediate-repainiting-mixin-lock near))
          (heir nil)
          (other nil))
      (labels ((flush ()
                 (let ((*application-frame* frame))
                   (force-output near)
                   :done))
               (leave-request ()
                 (let ((*application-frame* frame))
                   (climi::with-mirror-locked (window :test)
                     (draw-box near)
                     (finish-output near))
                   :returned))
               (leaving (function cv mutex &rest args)
                 (multiple-value-prog1 (apply function cv mutex args)
                   (when (and (eq mutex lock) (eq heir (clim-sys:current-process))
                              (eq heir (slot-value near 'climi::finish-owner)))
                     (sb-thread:abort-thread))))
               (waiters ()
                 (and (next-pass near) (length (climi::finish-pass-waiters (next-pass near))))))
        (sb-int:encapsulate 'clim-sys:condition-wait 'heir-leaves #'leaving)
        (setf (climi::frame-process frame) (clim-sys:current-process))
        (unwind-protect
             (progn
               (climi::call-with-stream-finish
                near (lambda ()
                       (unless heir
                         (setf heir (start-own-process #'flush))
                         (wait-until-true (lambda () (eql 1 (waiters))))
                         (when other-waiter-p
                           (setf other (start-own-process #'flush))
                           (wait-until-true (lambda () (eql 2 (waiters)))))
                         (join-own-process (start-own-process #'leave-request) :timeout 5))))
               (join-own-process heir :timeout 5 :default nil)
               (is (not (sb-thread:thread-alive-p heir)))
               (when other
                 (is (eq :done (join-own-process other :timeout 5))))
               (is (null (slot-value near 'climi::finish-owner)))
               (loop for event = (event-read-no-hang near)
                     while event do (handle-event (event-sheet event) event))
               (is (not (pending-p near)) "The work of the third process is lost"))
          (setf (climi::frame-process frame) nil)
          (sb-int:unencapsulate 'clim-sys:condition-wait 'heir-leaves)
          (dolist (thread (remove nil (list heir other)))
            (when (sb-thread:thread-alive-p thread) (sb-thread:terminate-thread thread))))))))

(test locks.heir-that-leaves-passes-the-flush-on
  (check-heir-that-leaves nil)
  (check-heir-that-leaves t))
