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

(defun leave-finish-to-an-owner-who-throws (stream)
  "Return the events that were queued on STREAM when its flush was left with the request of another
process."
  (let ((window (frame-top-level-sheet (pane-frame stream)))
        (queued '())
        (worker nil))
    (flet ((leave-request ()
             (let ((*application-frame* (pane-frame stream)))
               (climi::with-mirror-locked (window :test)
                 (draw-box stream)
                 (finish-output stream))
               :returned))
           (queueing (function sheet event)
             (when (eq sheet stream) (push event queued))
             (funcall function sheet event)))
      (sb-int:encapsulate 'climi::queue-event 'window-stream-retry #'queueing)
      (unwind-protect
           (progn
             (is (eq :left
                     (catch 'leave
                       (climi::call-with-stream-finish
                        stream (lambda ()
                                 (setf worker (start-own-process #'leave-request))
                                 (unless (eq :returned (join-own-process worker :timeout 5))
                                   (error "The requester did not return"))
                                 (throw 'leave :left))))))
             queued)
        (sb-int:unencapsulate 'climi::queue-event 'window-stream-retry)
        (when (and worker (sb-thread:thread-alive-p worker))
          (sb-thread:terminate-thread worker))))))

(test locks.finish-of-a-window-stream-left-to-an-owner-who-throws
  "The event loop of the window stream retries the flush."
  (let* ((port (find-port :server-path '(:null)))
         (stream (open-window-stream :port port))
         (queue (climi::sheet-event-queue stream)))
    (unwind-protect
         (progn
           (loop repeat 500 until (climi::queue-waiters queue) do (sleep 1/100))
           (is (climi::queue-waiters queue) "The event loop does not wait")
           (is (= 1 (length (leave-finish-to-an-owner-who-throws stream))))
           (loop repeat 500 while (pending-p stream) do (sleep 1/100))
           (is (not (pending-p stream))))
      (close stream)
      (destroy-port port))))

(defun check-window-stream-with-a-reader (reads-p)
  (with-flush-frame (caller near far)
    (let ((stream (open-window-stream :port (port caller)
                                      :input-buffer (climi::frame-input-buffer caller)))
          (window (frame-top-level-sheet caller)))
      (flet ((read-events ()
               (loop for event = (event-read-no-hang window)
                     while event do (handle-event (event-sheet event) event))))
        (unwind-protect
             (progn
               (when reads-p
                 (setf (climi::frame-process caller) (clim-sys:current-process)))
               (read-events)
               (is (= (if reads-p 1 0)
                      (length (leave-finish-to-an-owner-who-throws stream))))
               (is (pending-p stream) "Do not repaint during unwind")
               (read-events)
               (is (eq (not reads-p) (pending-p stream))))
          (setf (climi::frame-process caller) nil)
          (close stream))))))

(test locks.finish-of-a-window-stream-with-a-reader
  "The process that reads for the window stream retries the flush."
  (check-window-stream-with-a-reader t)
  (check-window-stream-with-a-reader nil))
