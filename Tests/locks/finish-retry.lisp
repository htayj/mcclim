(cl:in-package #:clim-tests)

(in-suite :mcclim.locks)

(defun check-abandoned-finish (running-p &optional waiter-mode)
  (with-flush-frame (frame near far)
    (let ((window (frame-top-level-sheet frame))
          (ready (sb-thread:make-semaphore))
          (lock (climi::immediate-repainiting-mixin-lock near))
          (worker nil)
          (waiter nil))
      (flet ((leave-request ()
               (let ((*application-frame* frame))
                 (climi::with-mirror-locked (window :test)
                   (draw-box near)
                   (finish-output near)
                   (sb-thread:signal-semaphore ready))
                 :returned))
             (force-later ()
               (let ((*application-frame* frame))
                 (climi::with-painting-later (near) (force-output near))
                 :retried))
             (waiting (function cv mutex &rest args)
               (when (eq mutex lock) (sb-thread:signal-semaphore ready))
               (apply function cv mutex args))
             (next-retry ()
               (loop for event = (event-read-no-hang near)
                     while event
                     when (and (typep event 'climi::lambda-event)
                               (eq (event-sheet event) near))
                       return event)))
        (sb-int:encapsulate 'clim-sys:condition-wait 'retry-finish #'waiting)
        (unwind-protect
             (progn
               (when running-p
                 (setf (climi::frame-process frame) (clim-sys:current-process)))
               (is (eq :left
                       (catch 'leave
                         (climi::call-with-stream-finish
                          near (lambda ()
                                 (unless (eq waiter-mode :alone)
                                   (setf worker (start-own-process #'leave-request))
                                   (unless (sb-thread:wait-on-semaphore ready :timeout 5)
                                     (error "The requester did not return")))
                                 (when waiter-mode
                                   (setf waiter (start-own-process #'force-later))
                                   (unless (sb-thread:wait-on-semaphore ready :timeout 5)
                                     (error "The waiter never reached the owner"))
                                   (unless (eq waiter-mode :retry)
                                     (sb-thread:with-mutex (lock) (values))
                                     (sb-thread:terminate-thread waiter)
                                     (sb-thread:join-thread waiter :timeout 5 :default nil)
                                     (when (sb-thread:thread-alive-p waiter)
                                       (error "The waiter did not leave"))))
                                 (throw 'leave :left))))))
               (when worker (is (eq :returned (join-own-process worker :timeout 5))))
               (cond ((eq waiter-mode :retry)
                      (is (eq :retried (join-own-process waiter :timeout 5))))
                     (worker (is (pending-p near) "Do not repaint during unwind")))
               (let ((retry (next-retry)))
                 (is (eq (and running-p worker (not (eq waiter-mode :retry)))
                         (not (null retry))))
                 (when retry (handle-event near retry))
                 (is (not (next-retry))))
               (unless running-p (finish-output near))
               (is (not (pending-p near))))
          (setf (climi::frame-process frame) nil)
          (sb-int:unencapsulate 'clim-sys:condition-wait 'retry-finish)
          (dolist (thread (remove nil (list worker waiter)))
            (when (sb-thread:thread-alive-p thread) (sb-thread:terminate-thread thread))
            (sb-thread:join-thread thread :default nil)))))))

(test locks.finish-left-to-an-owner-who-throws
  (check-abandoned-finish t))

(test locks.waiter-inherits-the-request-to-paint
  (check-abandoned-finish t :retry))

(test locks.withdrawn-waiter-cannot-retry
  (check-abandoned-finish t :withdraw)
  (check-abandoned-finish t :alone))

(test locks.no-retry-event-without-a-frame-process
  (check-abandoned-finish nil))
