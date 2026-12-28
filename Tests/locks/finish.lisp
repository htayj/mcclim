(cl:in-package #:clim-tests)

(in-suite :mcclim.locks)

(test locks.finish-from-layout
  (with-flush-frame (frame near far)
    (let ((called nil)
          (pending nil))
      (flet ((flush (function stream)
               (when (and (eq near stream) (not called))
                 (setf called t)
                 (draw-box stream)
                 (finish-output stream)
                 (setf pending (pending-p stream)))
               (funcall function stream)))
        (sb-int:encapsulate 'climi::output-changes-space-p 'recursive-finish #'flush)
        (unwind-protect
             (progn
               (setf (climi::needs-layout-p near) t)
               (force-output near)
               (is (and called pending))
               (is (not (pending-p near))))
          (sb-int:unencapsulate 'climi::output-changes-space-p 'recursive-finish))))))

(defun check-competing-finish (mode)
  (with-flush-frame (frame near far)
    (let ((ready (sb-thread:make-semaphore))
          (lock (climi::immediate-repainiting-mixin-lock near))
          (owner (clim-sys:current-process))
          (passes '())
          (worker nil))
      (flet ((other ()
               (let ((*application-frame* frame))
                 (setf (climi::needs-layout-p near) t)
                 (if (eq mode :history)
                     (climi::with-stream-history-locked (near :test)
                       (climi::seos-finish-output near)
                       (prog1 (length passes)
                         (sb-thread:signal-semaphore ready)))
                     (progn (force-output near) (length passes)))))
             (waiting (function cv mutex &rest args)
               (when (eq mutex lock)
                 (sb-thread:signal-semaphore ready))
               (apply function cv mutex args)))
        (flet ((layout (function stream)
                 (when (eq stream near)
                   (when (sb-thread:holding-mutex-p lock)
                     (error "The finish mutex is still held during layout"))
                   (push (clim-sys:current-process) passes)
                   (unless worker
                     (setf worker (start-own-process #'other))
                     (unless (sb-thread:wait-on-semaphore ready :timeout 5)
                       (error "The second flush never reached the first one"))
                     (when (eq mode :throw) (throw 'leave nil))))
                 (funcall function stream)))
          (sb-int:encapsulate 'clim-sys:condition-wait 'competing-finish #'waiting)
          (sb-int:encapsulate 'climi::output-changes-space-p 'competing-finish #'layout)
          (unwind-protect
               (progn
                 (setf (climi::needs-layout-p near) t)
                 (catch 'leave (force-output near))
                 (let ((returned (join-own-process worker :timeout 5)))
                   (is (= 2 (length passes)))
                   (is (eq (first passes) (if (eq mode :throw) worker owner)))
                   (is (eql returned (if (eq mode :history) 1 2)))))
            (sb-int:unencapsulate 'climi::output-changes-space-p 'competing-finish)
            (sb-int:unencapsulate 'clim-sys:condition-wait 'competing-finish)
            (when worker
              (when (sb-thread:thread-alive-p worker) (sb-thread:terminate-thread worker))
              (sb-thread:join-thread worker :default nil))))))))

(test locks.finish-waits-for-a-later-pass
  (check-competing-finish :wait))

(test locks.finish-retries-after-a-throw
  (check-competing-finish :throw))

(test locks.finish-does-not-wait-under-a-history
  (check-competing-finish :history))
