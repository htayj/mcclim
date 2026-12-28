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

(defclass observed-wait-queue (climi::concurrent-queue)
  ((waiting :initform (bt:make-semaphore) :reader waiting-readers)))

(defvar *schedule-reads* nil)

;; The first look is in CHECK-SCHEDULE, the second under the queue lock just
;; before CONDITION-WAIT releases it. A producer must take that same lock.
(defmethod climi::event-schedule-time :after ((queue observed-wait-queue))
  (when (and *schedule-reads* (= 2 (incf *schedule-reads*)))
    (bt:signal-semaphore (waiting-readers queue))))

(defun start-waiting-reader (queue function)
  (let ((reader (start-own-process (lambda ()
                                     (let ((*schedule-reads* 0))
                                       (funcall function))))))
    (unless (bt:wait-on-semaphore (waiting-readers queue) :timeout 5)
      (climi::queue-append queue :stop)
      (join-own-process reader :timeout 5)
      (error "Reader did not reach the wait"))
    reader))

(defun check-shared-wakeup (listen)
  (let* ((queue (make-instance 'observed-wait-queue))
         (winner t)
         (readers nil))
    (labels ((first-woken ()
               (clim-sys:with-lock-held ((climi::queue-lock queue))
                 (when (climi::queue-head queue) (shiftf winner nil))))
             (wait-for-input ()
               (if listen
                   (climi::queue-listen-or-wait queue nil nil)
                   (multiple-value-bind (event reason)
                       (climi::queue-read-or-wait queue nil #'first-woken)
                     (or event reason)))))
      (unwind-protect
           (progn
             (loop repeat 2 do (push (start-waiting-reader queue #'wait-for-input) readers))
             (climi::queue-append queue :event)
             (let ((results (loop for reader in readers collect (join-own-process reader :timeout 3))))
               (if listen
                   (progn
                     (is (equal results '(t t)))
                     (is (eq :event (climi::queue-read-no-hang queue))))
                   (is (null (set-exclusive-or results '(:wait-function :event)))))))
        (dolist (reader readers)
          (climi::queue-append queue :stop)
          (join-own-process reader :timeout 5))))))

(test locks.both-listeners-wake
  (check-shared-wakeup t))

(test locks.predicate-passes-wakeup
  (check-shared-wakeup nil))

(defun check-aborted-wait (operation)
  (let ((queue (make-instance 'observed-wait-queue))
        (abort-first t)
        (readers nil))
    (flet ((abort-after-wait (function cv lock &rest options)
             (multiple-value-prog1 (apply function cv lock options)
               (when (and (eq lock (climi::queue-lock queue)) (shiftf abort-first nil))
                 (throw 'abort-wait :aborted))))
           (read-one ()
             (catch 'abort-wait
               (ecase operation
                 (:read (climi::queue-read queue))
                 (:timed (climi::queue-read-or-wait queue nil nil))
                 (:listen (climi::queue-listen-or-wait queue nil nil)
                          (climi::queue-read-no-hang queue))))))
      (sb-int:encapsulate 'clim-sys:condition-wait 'abort-wait #'abort-after-wait)
      (unwind-protect
           (progn
             (loop repeat 2 do (push (start-waiting-reader queue #'read-one) readers))
             (climi::queue-append queue :event)
             (let ((results (loop for reader in readers collect (join-own-process reader :timeout 3))))
               (is (null (set-exclusive-or results '(:aborted :event))))))
        (sb-int:unencapsulate 'clim-sys:condition-wait 'abort-wait)
        (dolist (reader readers)
          (climi::queue-append queue :stop)
          (join-own-process reader :timeout 5))))))

(test locks.first-queue-waiter-unwinds
  (mapc #'check-aborted-wait '(:read :timed :listen)))

(defclass waiting-window (climi::top-level-sheet-mixin standard-sheet-input-mixin basic-sheet)
  ((frame :initarg :frame :reader pane-frame)))

(defclass waiting-frame (standard-application-frame) ())

(defmethod climi::frame-query-io ((frame waiting-frame)) nil)
(defmethod climi::frame-stays-open-p ((frame waiting-frame)) t)

(defun make-waiting-frame (queue &optional caller)
  (let ((frame (make-instance 'waiting-frame :name 'waiting-frame :state :enabled
                              :calling-frame caller
                              :command-table (find-command-table 'global-command-table))))
    (setf (slot-value frame 'climi::top-level-sheet)
          (make-instance 'waiting-window :frame frame :%event-queue queue))
    frame))

(test locks.frame-end-belongs-to-its-reader
  (let* ((queue (make-instance 'observed-wait-queue))
         (frame (make-waiting-frame queue))
         (sheet (frame-top-level-sheet frame))
         (other (frame-top-level-sheet (make-waiting-frame queue)))
         (timer (make-instance 'timer-event :sheet sheet))
         (ready (bt:make-semaphore))
         (resume (bt:make-semaphore))
         (reader (start-own-process
                  (lambda ()
                    (setf (climi::frame-process frame) (clim-sys:current-process))
                    (bt:signal-semaphore ready)
                    (bt:wait-on-semaphore resume)
                    (handler-case (when (event-listen sheet)
                                    (handle-event sheet (event-read-no-hang sheet)))
                      (frame-exit (exit) (frame-exit-frame exit)))))))
    (unwind-protect
         (progn
           (is (bt:wait-on-semaphore ready :timeout 5))
           (frame-exit frame)
           (queue-event sheet timer)
           (is (eq timer (event-peek other)))
           (is (eq timer (event-read-no-hang other)))
           (is (not (event-listen other)))
           (is (null (climi::queue-drain queue)))
           (bt:signal-semaphore resume)
           (is (eq frame (join-own-process reader :timeout 5))))
      (bt:signal-semaphore resume)
      (join-own-process reader :timeout 5))))

(test locks.foreign-delivery-wakes-command-reader
  (let* ((queue (make-instance 'observed-wait-queue))
         (frame (make-waiting-frame queue))
         (sheet (frame-top-level-sheet frame))
         (command '(com-wake-reader))
         (reader (start-waiting-reader
                  queue (lambda ()
                          (let ((*application-frame* frame))
                            (setf (climi::frame-process frame) (clim-sys:current-process))
                            (catch 'stop-reader (read-frame-command frame :stream nil)))))))
    (unwind-protect
         (let ((*application-frame* (make-waiting-frame queue)))
           (handle-event sheet (make-instance 'climi::execute-command-event
                                              :frame frame :sheet sheet :command command))
           (is (equal command (join-own-process reader :timeout 3)))
           (is (null (climi::queue-read-no-hang (climi::frame-command-queue frame)))))
      (queue-event sheet (make-instance 'climi::lambda-event :sheet sheet
                                        :thunk (lambda () (throw 'stop-reader nil))))
      (join-own-process reader :timeout 5))))

(defun check-command-during-dialog (foreignp &optional mismatchp)
  (let* ((queue (make-instance 'observed-wait-queue))
         (outer (make-waiting-frame queue))
         (inner (make-waiting-frame queue outer))
         (sheet (frame-top-level-sheet outer))
         (command '(com-after-dialog))
         (event (if mismatchp
                    (make-instance 'climi::presentation-event :sheet sheet :frame outer
                                   :value command :presentation-type 'expression)
                    (make-instance 'climi::execute-command-event
                                   :sheet sheet :frame outer :command command)))
         (opened (bt:make-semaphore))
         (reader nil))
    (flet ((post (thunk)
             (queue-event sheet (make-instance 'climi::lambda-event :sheet sheet :thunk thunk)))
           (dialog ()
             (bt:signal-semaphore opened)
             (catch 'close-dialog (climi::simple-event-loop inner)))
           (read-one ()
             (catch 'stop-reader (read-frame-command outer :stream nil))))
      (unwind-protect
           (progn
             (post (lambda () (climi::run-taken-frame inner nil #'dialog)))
             (setf reader (start-own-process
                           (lambda () (climi::run-taken-frame outer nil #'read-one))))
             (is (bt:wait-on-semaphore opened :timeout 5))
             (if foreignp
                 (let ((*application-frame* nil)) (handle-event sheet event))
                 (queue-event sheet event))
             (post (lambda () (throw 'close-dialog nil)))
             (post (lambda () (throw 'stop-reader :still-waiting)))
             (is (equal (if mismatchp :still-waiting command)
                        (join-own-process reader :timeout 5)))
             (is (equal (and mismatchp command)
                        (climi::queue-read-no-hang (climi::frame-command-queue outer)))))
        (post (lambda () (throw 'stop-reader nil)))
        (when reader (join-own-process reader :timeout 5))))))

(test locks.dialog-handles-callers-command
  (check-command-during-dialog nil))

(test locks.dialog-handles-callers-notice
  (check-command-during-dialog t))

(test locks.dialog-keeps-callers-input-context
  (check-command-during-dialog t t))

(define-condition reader-ended (error) ())

(defun check-ended-run (throwp)
  (let* ((queue (make-instance 'observed-wait-queue))
         (outer (make-waiting-frame queue))
         (inner (make-waiting-frame queue))
         (ready (bt:make-semaphore))
         (resume (bt:make-semaphore)))
    (flet ((leave-without-reading ()
             (bt:signal-semaphore ready)
             (bt:wait-on-semaphore resume)
             (if throwp (throw 'leave nil) (error 'reader-ended))))
      (let ((reader (start-own-process
                     (lambda ()
                       (when throwp (setf (climi::frame-process outer) (clim-sys:current-process)))
                       (catch 'leave (climi::run-taken-frame inner nil #'leave-without-reading))
                       (climi::run-taken-frame inner nil (lambda () (climi::queue-drain queue)))))))
        (unwind-protect
             (progn
               (is (bt:wait-on-semaphore ready :timeout 5))
               (when throwp (climi::wake-ended-frame outer))
               (climi::wake-ended-frame inner)
               (bt:signal-semaphore resume)
               (if throwp
                   (let ((events (join-own-process reader :timeout 5)))
                     (is (equal (list (frame-top-level-sheet outer)) (mapcar #'event-sheet events))))
                   (signals reader-ended (join-own-process reader :timeout 5)))
               (is (null (climi::frame-process inner)))
               (is (null (climi::queue-wakeups queue))))
          (bt:signal-semaphore resume)
          (handler-case (join-own-process reader :timeout 5) (reader-ended () nil)))))))

(test locks.throw-keeps-only-outer-wakeup
  (check-ended-run t))

(test locks.failed-reader-leaves-no-wakeup
  (check-ended-run nil))

(defvar *before-wakeup* nil)

(defmethod sheet-event-queue :before ((window waiting-window))
  (when *before-wakeup* (funcall *before-wakeup*)))

(test locks.late-wakeup-does-not-cross-runs
  (let* ((queue (make-instance 'observed-wait-queue))
         (frame (make-waiting-frame queue))
         (ready (bt:make-semaphore))
         (resume (bt:make-semaphore))
         (publisher nil))
    (setf (climi::frame-process frame) (clim-sys:current-process))
    (unwind-protect
         (progn
           (setf publisher (start-own-process
                            (lambda ()
                              (let ((*before-wakeup* (lambda ()
                                                       (bt:signal-semaphore ready)
                                                       (bt:wait-on-semaphore resume))))
                                (climi::wake-ended-frame frame)))))
           (is (bt:wait-on-semaphore ready :timeout 5))
           (setf (climi::frame-process frame) nil
                 (climi::frame-process frame) (clim-sys:current-process))
           (bt:signal-semaphore resume)
           (join-own-process publisher :timeout 5)
           (is (null (climi::queue-drain queue))))
      (bt:signal-semaphore resume)
      (when publisher (join-own-process publisher :timeout 5))
      (setf (climi::frame-process frame) nil))))

(defvar *changing-waiter-count* nil)

(defmethod (setf climi::queue-waiters) :before (value (queue observed-wait-queue))
  (when (and *changing-waiter-count* (zerop value))
    (funcall *changing-waiter-count*)))

(defvar *abort-on-waiter-change* nil)

(defmethod (setf climi::queue-waiters) :after (value (queue observed-wait-queue))
  (declare (ignore value))
  (when (and *abort-on-waiter-change* (zerop (decf *abort-on-waiter-change*)))
    (throw 'abort-wait :aborted)))

(defun interrupt-waiter-change (change)
  (let* ((queue (make-instance 'observed-wait-queue))
         (empty (climi::queue-waiters queue))
         (reader (start-waiting-reader
                  queue (lambda ()
                          (let ((*abort-on-waiter-change* change))
                            (catch 'abort-wait (climi::queue-read queue)))))))
    (climi::queue-append queue :event)
    (is (eq :aborted (join-own-process reader :timeout 5)))
    (is (eql empty (climi::queue-waiters queue)))
    (is (eq :event (climi::queue-read-no-hang queue)))))

(test locks.interrupted-registration
  (interrupt-waiter-change 1))

(test locks.interrupted-withdrawal
  (interrupt-waiter-change 2))

(test locks.wait-unwinds-without-lock
  (let* ((queue (make-instance 'observed-wait-queue))
         (unlocked nil)
         (lock (climi::queue-lock queue))
         (*changing-waiter-count*
           (lambda ()
             (setf unlocked
                   (call-in-own-process
                    (lambda ()
                      (when (bt:acquire-lock lock nil)
                        (bt:release-lock lock)
                        t)))))))
    (flet ((abort-unlocked (function cv mutex &rest options)
             (if (eq mutex lock)
                 (progn (bt:release-lock mutex) (throw 'abort-wait :aborted))
                 (apply function cv mutex options))))
      (sb-int:encapsulate 'clim-sys:condition-wait 'abort-wait #'abort-unlocked)
      (unwind-protect
           (is (eq :aborted (catch 'abort-wait (climi::queue-read queue))))
        (sb-int:unencapsulate 'clim-sys:condition-wait 'abort-wait)))
    (is (not unlocked))
    (is (zerop (climi::queue-waiters queue)))))

(defvar *before-recheck* nil)

(defmethod climi::event-schedule-time :before ((queue observed-wait-queue))
  (when (and *before-recheck* (eql *schedule-reads* 2))
    (funcall *before-recheck*)))

(test locks.abort-before-read
  (let ((queue (make-instance 'observed-wait-queue))
        (abort-first t)
        (readers nil))
    (flet ((read-one ()
             (let ((*before-recheck* (lambda ()
                                       (when (shiftf abort-first nil)
                                         (throw 'abort-wait :aborted)))))
               (catch 'abort-wait (climi::queue-read queue)))))
      (unwind-protect
           (progn
             (loop repeat 2 do (push (start-waiting-reader queue #'read-one) readers))
             (climi::queue-append queue :event)
             (let ((results (loop for reader in readers collect (join-own-process reader :timeout 3))))
               (is (null (set-exclusive-or results '(:aborted :event))))))
        (dolist (reader readers)
          (climi::queue-append queue :stop)
          (join-own-process reader :timeout 5))))))

(test locks.typed-peek-keeps-frame-end
  (let* ((queue (make-instance 'observed-wait-queue))
         (frame (make-waiting-frame queue))
         (sheet (frame-top-level-sheet frame))
         (timer (make-instance 'timer-event :sheet sheet)))
    (setf (climi::frame-process frame) (clim-sys:current-process))
    (unwind-protect
         (progn
           (climi::wake-ended-frame frame)
           (let ((end (event-peek sheet)))
             (is (typep end 'climi::frame-ended-event))
             (queue-event sheet (make-instance 'climi::lambda-event :sheet sheet :thunk #'identity))
             (queue-event sheet timer)
             (is (eq timer (event-peek sheet 'timer-event)))
             (is (eq end (event-read-no-hang sheet)))
             (is (eq timer (event-read-no-hang sheet)))))
      (setf (climi::frame-process frame) nil))))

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
