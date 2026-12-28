(cl:in-package #:clim-tests)

(in-suite :mcclim.locks)

(defun peek-while-prepending (peek)
  (let* ((queue (make-instance 'climi::concurrent-queue))
         (inside (sb-thread:make-semaphore))
         (producer (start-own-process
                    (lambda ()
                      (sb-thread:wait-on-semaphore inside)
                      (climi::queue-prepend queue :new)
                      :appended)))
         (joined nil)
         (seen nil))
    (climi::queue-append queue :old)
    (climi::queue-append queue :last)
    (flet ((keep (item)
             (unless seen
               (sb-thread:signal-semaphore inside)
               (setf joined (join-own-process producer :timeout 5)))
             (push item seen)
             (not (eq item :old))))
      (unwind-protect
           (let ((result (funcall peek #'keep queue)))
             (is (eq :appended joined) "The producer could not enter the queue during the test")
             (values result (climi::queue-drain queue)))
        (sb-thread:signal-semaphore inside)
        (join-own-process producer)))))

(test locks.peek-if
  (multiple-value-bind (result items) (peek-while-prepending #'climi::queue-peek-if)
    (is (eq :last result))
    (is (equal '(:new :old :last) items))))

(test locks.peek-discarding
  (multiple-value-bind (result items) (peek-while-prepending #'climi::queue-peek-discarding)
    (is (eq :new result))
    (is (equal '(:new :old :last) items))))

(test locks.peek-calls-the-same-queue
  (let ((queue (make-instance 'climi::concurrent-queue)))
    (climi::queue-append queue :discard)
    (climi::queue-append queue :keep)
    (flet ((keep (item)
             (climi::queue-listen queue)
             (eq item :keep)))
      (is (eq :keep (climi::queue-peek-if #'keep queue)))
      (is (eq :keep (climi::queue-peek-discarding #'keep queue)))
      (is (equal '(:keep) (climi::queue-drain queue))))))
