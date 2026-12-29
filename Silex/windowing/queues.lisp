;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2000 by Michael McDonald <mikemac@mikemac.com>
;;;  (c) Copyright 2002 by Gilbert Baumann <unk6@rz.uni-karlsruhe.de>
;;;  (c) Copyright 2014 by Robert Strandh <robert.strandh@gmail.com>
;;;  (c) Copyright 2023 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; The implementation of FIFO queues. There are special provisions for
;;; compressing events, but the queue may handle arbitrary items.
;;;
;;; SIMPLE-QUEUE is not thread-safe and works with immediate i/o mixins.
;;; CONCURRENT-QUEUE is thread-safe and works with standard  i/o mixins.
;;;
;;; The interface:
;;;
;;; - (queue-schedule queue item seconds) - the item is appended with delay
;;; - (queue-append   queue item) - the item is appended  immedietely (back)
;;; - (queue-prepend  queue item) - the item is prepended immedietely (front)
;;;
;;; - (queue-peek queue)
;;; - (queue-peek-if fun queue)
;;; - (queue-peek-discarding fun queue)
;;;
;;; - (queue-listen queue)
;;; - (queue-listen-or-wait queue timeout wait-function)
;;;
;;; - (queue-read queue)
;;; - (queue-read-no-hang queue)
;;; - (queue-read-or-wait queue timeout wait-function)

(in-package "CLIM-INTERNALS")

;; Event queues

(defstruct (schedule-entry
            (:constructor make-schedule-entry (time event))
            (:predicate nil)
            (:copier nil))
  (time  0   :type (real 0) :read-only t)
  (event nil                :read-only t))

(defclass schedule-mixin ()
  ((schedule-time :initform nil
                  :accessor event-schedule-time
                  :documentation "The next time an event should be scheduled.")
   (schedule :initform nil
             :accessor schedule-queue
             :documentation "Time ordered queue of events to schedule."))
  (:documentation "Experimental timer event extension."))

(declaim (inline now compute-decay))
(defun now ()
  (/ (get-internal-real-time)
     #.(float internal-time-units-per-second)))

;; Given two alarm times compute remaining time (in seconds). If both times are
;; NIL returns NIL.
(defun compute-decay (time-1 time-2)
  (cond ((and time-1 time-2) (max 0 (- (min time-1 time-2) (now))))
        (time-1              (max 0 (- time-1 (now))))
        (time-2              (max 0 (- time-2 (now))))
        (t                   nil)))

;;; Once the garbage collector has moved a cell to an old generation, everything that can be reached from
;;; it stays, also after the cell has left its queue. So a cell that is taken leads nowhere.
(defun detach-cell (cell)
  "Cut CELL, which has left its list, off from the cells after it, and return its element."
  (setf (cdr cell) nil)
  (first cell))

;; Inject the scheduled events that are due into the queue.
(defgeneric check-schedule (queue)
  (:method ((queue schedule-mixin))
    (when-let ((schedule-time (event-schedule-time queue)))
      (loop with now = (now)
            while (and schedule-time (>= now schedule-time))
            do (let* ((cell (schedule-queue queue))
                      (next-entry (second cell)))
                 (setf (schedule-queue queue) (rest cell)
                       schedule-time (and next-entry (schedule-entry-time next-entry))
                       (event-schedule-time queue) schedule-time)
                 (queue-append queue (schedule-entry-event (detach-cell cell))))))))

(defmethod queue-schedule ((queue schedule-mixin) event delay)
  (with-slots (schedule) queue
    (let* ((alarm (+ (now) delay))
           (entry (make-schedule-entry alarm event)))
      (cond ((null schedule) ; no other events scheduled
             (push entry schedule)
             (setf (event-schedule-time queue) alarm))
            ((< alarm (event-schedule-time queue)) ; EVENT is new earliest
             (push entry schedule)
             (setf (event-schedule-time queue) alarm))
            (t ; EVENT goes somewhere after the earliest event
             (do* ((previous schedule (rest previous))
                   (rest  (rest schedule) (rest rest))
                   (current #1=(first rest) #1#))
                  ((or (null rest)
                       (< alarm (schedule-entry-time current)))
                   (setf (cdr previous) (list* entry (cdr previous))))))))))


(defclass proto-queue-mixin ()
  ((head :initform nil
         :accessor queue-head
         :documentation "Head pointer of queue.")
   (tail :initform nil
         :accessor queue-tail
         :documentation "Tail pointer of queue.")))

(defun %queue-push-head (queue item)
  (if (null (queue-head queue))
      (setf (queue-tail queue)
            (setf (queue-head queue) (cons item nil)))
      (push item (queue-head queue))))

(defun %queue-push-tail (queue item)
  (if (null (queue-head queue))
      (setf (queue-tail queue)
            (setf (queue-head queue) (cons item nil)))
      (setf (queue-tail queue)
            (setf (cdr (queue-tail queue)) (cons item nil)))))

(defun %queue-read (queue)
  (when-let ((cell (queue-head queue)))
    (unless (setf (queue-head queue) (rest cell))
      (setf (queue-tail queue) nil))
    (detach-cell cell)))

(defun %queue-delete-if (predicate queue)
  (loop with previous = nil
        for cell = (queue-head queue) then next
        while cell
        for next = (rest cell)
        do (cond ((not (funcall predicate (first cell)))
                  (setf previous cell))
                 (t
                  (if previous
                      (setf (cdr previous) next)
                      (setf (queue-head queue) next))
                  (detach-cell cell)))
        finally (setf (queue-tail queue) previous)))

(defun %queue-peek-discarding (predicate queue)
  (loop while (queue-head queue)
        until (funcall predicate (first (queue-head queue)))
        do (%queue-read queue))
  (first (queue-head queue)))

(defun %queue-drain (queue)
  (let ((res (queue-head queue)))
    (unless (null res)
      (setf (queue-head queue) nil)
      (setf (queue-tail queue) nil))
    res))


(defclass simple-queue (queue proto-queue-mixin schedule-mixin)
  ((port :initform nil
         :initarg  :port
         :accessor queue-port
         :documentation "The port which will be generating events for the queue.")
   (last-reader :initform nil
                :accessor queue-last-reader
                :documentation "The process whose look for an event returned last, or NIL while
one looks. Written without a lock: a process finds itself here only between two looks of its own."))
  (:documentation "Event queue which works under assumption that there are no
concurrent threads. Most notably it calls process-next-event by itself. Doesn't
use condition-variables nor locks."))

;;; We want to force port output just in case we wait for an event yet to be
;;; performed by a user (which may be prompted on a screen). -- jd 2018-12-26
(defun do-port-force-output (port-queue)
  (setf (queue-last-reader port-queue) nil)
  (when-let ((port (queue-port port-queue)))
    (port-force-output port)))

(macrolet ((note-reader (&rest lambda-lists)
             `(progn
                ,@(loop for (name . lambda-list) in lambda-lists
                        for queue = (find 'queue lambda-list)
                        collect `(defmethod ,name :around
                                     ,(substitute '(queue simple-queue) queue lambda-list)
                                   (declare (ignorable ,@lambda-list))
                                   (multiple-value-prog1 (call-next-method)
                                     (setf (queue-last-reader queue) (current-process))))))))
  (note-reader (queue-read queue)
               (queue-read-no-hang queue)
               (queue-read-or-wait queue timeout wait-function)
               (queue-drain queue)
               (queue-peek queue)
               (queue-peek-if predicate queue)
               (queue-peek-discarding predicate queue)
               (queue-listen queue)
               (queue-listen-or-wait queue timeout wait-function)))

(defun queue-process-next-event (queue &key timeout wait-function)
  "Call PROCESS-NEXT-EVENT on the port of QUEUE. A queue has no port while its
sheet is not grafted: then only a scheduled event can still arrive."
  (if-let ((port (queue-port queue)))
    (process-next-event port :timeout timeout :wait-function wait-function)
    (loop with deadline = (and timeout (+ (now) timeout))
          do (cond ((maybe-funcall wait-function)
                    (return (values nil :wait-function)))
                   ((and deadline (>= (now) deadline))
                    (return (values nil :timeout)))
                   ((or deadline wait-function)
                    (sleep (if deadline (min 0.01 (- deadline (now))) 0.01)))
                   (t
                    (error 'sheet-is-not-grafted))))))

(defmethod queue-read ((queue simple-queue))
  (do-port-force-output queue)
  (check-schedule queue)
  (queue-process-next-event queue :timeout 0)
  (loop
     as result = (%queue-read queue)
     if result do (return result)
     else do
       (queue-process-next-event
        queue :timeout (compute-decay nil (event-schedule-time queue)))
       (check-schedule queue)))

(defmethod queue-drain ((queue simple-queue))
  (do-port-force-output queue)
  (check-schedule queue)
  (%queue-drain queue))

(defmethod queue-read-no-hang ((queue simple-queue))
  (do-port-force-output queue)
  (check-schedule queue)
  (queue-process-next-event queue :timeout 0)
  (%queue-read queue))

(defmethod queue-read-or-wait ((queue simple-queue) timeout wait-function)
  (multiple-value-bind (available reason) (queue-listen-or-wait queue timeout wait-function)
    (if available
        (%queue-read queue)
        (values nil reason))))

(defmethod queue-append ((queue simple-queue) item)
  (flet ((event-delete-if (predicate)
           (%queue-delete-if predicate queue)))
    (typecase item
      ;;
      ;; Motion Event Compression
      ;;
      ;; . find the (at most one) motion event
      ;; . delete it
      ;; . append item to queue
      ;;
      ;; But leave enter/exit events.
      ;;
      ((and pointer-motion-event (not pointer-boundary-event))
       (let ((sheet (event-sheet item)))
         (event-delete-if
          #'(lambda (x)
              (and (typep x 'pointer-motion-event)
                   (not (typep x 'pointer-boundary-event))
                   (eq (event-sheet x) sheet))))
         (%queue-push-tail queue item)))
      ;;
      ;; Resize event compression
      ;;
      ;; Configuration events must be prepended to the queue to ensure that
      ;; they are always before repaint events. Otherwise compressed repaint
      ;; could go before its window resize event and be clipped by the old
      ;; region (leaving part of the dirty region intact). When a separate
      ;; repaint queue is introduced, then do append again. -- jd 2022-06-01
      ;;
      (window-configuration-event
       (let ((sheet (event-sheet item)))
         (event-delete-if
          #'(lambda (ev)
              (and (typep ev 'window-configuration-event)
                   (eq (event-sheet ev) sheet)))))
       (%queue-push-head queue item))
      ;;
      ;; Repaint event compression
      ;;
      (window-repaint-event
       (let ((region (window-event-native-region item))
             (sheet  (event-sheet item))
             (move-count (window-event-move-count item))
             (did-something-p nil))
         (labels ((fun (xs)
                    (cond ((null xs)
                           ;; We reached the queue's tail: Append the new event,
                           ;; construct a new one if necessary.
                           (when did-something-p
                             (setf item
                                   (make-instance 'window-repaint-event
                                                  :timestamp (event-timestamp item)
                                                  :sheet     (event-sheet item)
                                                  :move-count move-count
                                                  :region    region)))
                           (setf (queue-tail queue) (cons item nil)) )
                          ((and (typep (car xs) 'window-repaint-event)
                                (eq (event-sheet (car xs)) sheet))
                           ;; This is a repaint event for the same
                           ;; sheet, delete it and combine its region
                           ;; into the new event.
                           (setf region
                                 (region-union region
                                               (window-event-native-region (car xs))))
                           ;; Here is an alternative, which just takes
                           ;; the bounding rectangle.
                           ;; NOTE: When doing this also take care that
                           ;; the new region really is cleared.
                           ;; (setf region
                           ;;   (let ((old-region (window-event-native-region (car xs))))
                           ;;     (make-rectangle*
                           ;;      (min (bounding-rectangle-min-x region)
                           ;;           (bounding-rectangle-min-x old-region))
                           ;;      (min (bounding-rectangle-min-y region)
                           ;;           (bounding-rectangle-min-y old-region))
                           ;;      (max (bounding-rectangle-max-x region)
                           ;;           (bounding-rectangle-max-x old-region))
                           ;;      (max (bounding-rectangle-max-y region)
                           ;;           (bounding-rectangle-max-y old-region)))))
                           (when-let ((older (window-event-move-count (car xs))))
                             (setf move-count (min older (or move-count older))))
                           (setf did-something-p t)
                           (fun (shiftf (cdr xs) nil)))
                          ;;
                          (t
                           (setf (cdr xs) (fun (cdr xs)))
                           xs))))
           (setf (queue-head queue) (fun (queue-head queue))))))
      ;; Regular events are just appended:
      (otherwise
       (%queue-push-tail queue item)))))

(defmethod queue-prepend ((queue simple-queue) item)
  (%queue-push-head queue item))

(defmethod queue-peek ((queue simple-queue))
  (do-port-force-output queue)
  (check-schedule queue)
  (queue-process-next-event queue :timeout 0)
  (first (queue-head queue)))

(defun queue-cell-after (queue cell)
  "The cell of QUEUE to go on with after CELL. If CELL was read meanwhile, so were all before it, and
what is left begins at the head."
  (if (or (rest cell) (eq cell (queue-tail queue)))
      (rest cell)
      (queue-head queue)))

(defmethod queue-peek-if (predicate (queue simple-queue))
  (do-port-force-output queue)
  (check-schedule queue)
  ;; Slurp as many elements as available.
  (loop while (queue-process-next-event queue :timeout 0))
  (loop for cell = (queue-head queue) then (queue-cell-after queue cell)
        while cell
        do (let ((event (first cell)))
             (when (funcall predicate event)
               (return event)))))

(defmethod queue-peek-discarding (predicate (queue simple-queue))
  (do-port-force-output queue)
  (check-schedule queue)
  (loop while (queue-process-next-event queue :timeout 0))
  (%queue-peek-discarding predicate queue))

(defmethod queue-listen-or-wait
    ((queue simple-queue) timeout wait-function)
  (do-port-force-output queue)
  (check-schedule queue)
  (multiple-value-bind (available reason)
      (queue-process-next-event queue :timeout 0 :wait-function wait-function)
    (declare (ignore available))
    (cond ((eq reason :wait-function)
           (return-from queue-listen-or-wait
             (values nil :wait-function)))
          ((queue-head queue)
           (return-from queue-listen-or-wait
             t))))
  (loop
    with timeout-time = (and timeout (+ timeout (now)))
    do (cond ((maybe-funcall wait-function)
              (return (values nil :wait-function)))
             ((queue-head queue)
              (return t))
             ((and timeout-time (> (now) timeout-time))
              (return (values nil :timeout)))
             (t
              (let* ((alarm (event-schedule-time queue))
                     (delay (compute-decay timeout-time alarm)))
                (multiple-value-bind (available reason)
                    (queue-process-next-event queue :timeout delay :wait-function wait-function)
                  (unless (or available
                              (and (eq reason :timeout) alarm
                                   (or (null timeout-time) (<= alarm timeout-time))))
                    (return (values nil reason))))
                (check-schedule queue))))))

(defmethod queue-listen ((queue simple-queue))
  (do-port-force-output queue)
  (check-schedule queue)
  (loop until (queue-head queue)
        while (queue-process-next-event queue :timeout 0))
  (not (null (queue-head queue))))


;;; XXX SBCL doesn't reacquire lock when condition-variable prematurely returns.
;;; This means that we can't use recursive locks. --jd 2019-06-26

(defclass concurrent-queue (simple-queue)
  ((lock :initform (make-lock "Event queue")
         :reader queue-lock)
   (processes :initform (make-condition-variable)
              :accessor queue-processes
              :documentation "Condition variable for waiting processes")
   (waiters :initform nil :accessor queue-waiters)
   (wakeups :initform nil :accessor queue-wakeups
            :documentation "Pairs of reader and event, newest first. One process may run nested readers.")
   (schedule-lock :initform (make-lock "Event queue schedule")
                  :reader schedule-queue-lock
                  :documentation "Protects SCHEDULE-TIME and SCHEDULE slots.")))

(defstruct (queue-reader (:constructor make-queue-reader (process)))
  process)

(defun retire-queue-reader (queue reader)
  (when (typep queue 'concurrent-queue)
    (with-lock-held ((queue-lock queue))
      (setf (queue-reader-process reader) nil
            (queue-wakeups queue) (delete reader (queue-wakeups queue) :key #'first)))))

(defun wake-queue-reader (queue reader event)
  (if (typep queue 'concurrent-queue)
      (with-lock-held ((queue-lock queue))
        (when (queue-reader-process reader)
          (push (list reader event) (queue-wakeups queue))
          ;; Only one reader can use this wakeup. Notify all current waiters before
          ;; any can reacquire the lock and go back to sleep.
          (dolist (waiter (queue-waiters queue))
            (declare (ignore waiter))
            (condition-notify (queue-processes queue)))))
      (queue-prepend queue event)))

(defun wakeup-process (entry)
  (queue-reader-process (first entry)))

(defun reader-wakeup (queue)
  (when-let ((wakeups (queue-wakeups queue)))
    (find (current-process) wakeups :key #'wakeup-process)))

(defun reader-head (queue)
  (or (cdr (reader-wakeup queue)) (queue-head queue)))

(defun read-for-current-process (queue)
  (if-let ((entry (reader-wakeup queue)))
    (progn
      (setf (queue-wakeups queue) (delete entry (queue-wakeups queue)))
      (second entry))
    (%queue-read queue)))

(defun reader-events (queue drainp)
  (let ((private (when-let ((wakeups (queue-wakeups queue)))
                   (loop with process = (current-process)
                         for entry in wakeups
                         when (eq process (wakeup-process entry)) collect (second entry)))))
    (when (and drainp private)
      (setf (queue-wakeups queue) (delete (current-process) (queue-wakeups queue)
                                         :key #'wakeup-process)))
    (nconc private (if drainp (%queue-drain queue) (copy-list (queue-head queue))))))

(defmethod queue-drain ((queue concurrent-queue))
  (do-port-force-output queue)
  (check-schedule queue)
  (with-lock-held ((queue-lock queue))
    (reader-events queue t)))

(defmethod queue-read-no-hang ((queue concurrent-queue))
  (do-port-force-output queue)
  (check-schedule queue)
  (with-lock-held ((queue-lock queue))
    (read-for-current-process queue)))

(defun withdraw-queue-waiter (queue)
  ;; The cleanup can run just before the push or just after this deletion.
  ;; A process can be asleep in only one wait at a time.
  (setf (queue-waiters queue) (delete (current-process) (queue-waiters queue) :count 1)))

(defun wait-for-queued-event (queue timeout wait-function readp)
  (do-port-force-output queue)
  (let ((deadline (and timeout (+ timeout (now))))
        (lock (queue-lock queue))
        (pass-wakeup nil))
    (unwind-protect
         (loop
           (check-schedule queue)
           (when (maybe-funcall wait-function)
             (return (values nil :wait-function)))
           (with-lock-held (lock)
             (when (reader-head queue)
               (unless readp (return t))
               (return (prog1 (read-for-current-process queue)
                         (setf pass-wakeup nil))))
             (when (and deadline (> (now) deadline))
               (return (values nil :timeout)))
             (let ((delay (compute-decay deadline (event-schedule-time queue))))
               (when (and wait-function (not readp))
                 (setf delay (min 0.01 (or delay 0.01))))
               (setf pass-wakeup :waiting)
               (push (current-process) (queue-waiters queue))
               (condition-wait (queue-processes queue) lock delay)
               (setf pass-wakeup (not (null (withdraw-queue-waiter queue)))))))
      ;; CONDITION-WAIT can unwind with or without the lock. Leave the lock
      ;; scope before taking it again to withdraw an interrupted waiter.
      (when pass-wakeup
        (with-lock-held (lock)
          (when (eq pass-wakeup :waiting)
            (withdraw-queue-waiter queue))
          (when (queue-waiters queue)
            (condition-notify (queue-processes queue))))))))

(defmethod queue-read ((queue concurrent-queue))
  (wait-for-queued-event queue nil nil t))

(defmethod queue-read-or-wait ((queue concurrent-queue) timeout wait-function)
  (wait-for-queued-event queue timeout wait-function t))

(defmethod queue-append ((queue concurrent-queue) item)
  (declare (ignore item))
  (with-lock-held ((queue-lock queue))
    (call-next-method)
    (condition-notify (queue-processes queue))))

(defmethod queue-prepend ((queue concurrent-queue) item)
  (declare (ignore item))
  (with-lock-held ((queue-lock queue))
    (call-next-method)
    (condition-notify (queue-processes queue))))

(defmethod queue-peek ((queue concurrent-queue))
  (do-port-force-output queue)
  (check-schedule queue)
  (with-lock-held ((queue-lock queue))
    (first (reader-head queue))))

(defmethod queue-peek-if (predicate (queue concurrent-queue))
  (do-port-force-output queue)
  (check-schedule queue)
  (find-if predicate (with-lock-held ((queue-lock queue))
                       (reader-events queue nil))))

(defmethod queue-peek-discarding (predicate (queue concurrent-queue))
  (do-port-force-output queue)
  (check-schedule queue)
  ;; Skip private wakeups without consuming them. A predicate can itself read
  ;; or prepend, so discard only the ordinary head we actually tested.
  (let ((skipped nil))
    (flet ((next-head ()
             (or (when-let ((wakeups (queue-wakeups queue)))
                   (loop with process = (current-process)
                         for entry in wakeups
                         when (and (eq process (wakeup-process entry))
                                   (not (member (cdr entry) skipped)))
                           return (cdr entry)))
                 (queue-head queue))))
      (loop
        (multiple-value-bind (head item)
            (with-lock-held ((queue-lock queue))
              (let ((head (next-head))) (values head (first head))))
          (unless head (return nil))
          (let ((keep (funcall predicate item)))
            (with-lock-held ((queue-lock queue))
              (when (and (eq head (next-head)) (eq item (first head)))
                (cond (keep (return item))
                      ((eq head (queue-head queue)) (%queue-read queue))
                      (t (push head skipped)))))))))))

(defmethod queue-listen-or-wait ((queue concurrent-queue) timeout wait-function)
  (wait-for-queued-event queue timeout wait-function nil))

(defmethod queue-listen ((queue concurrent-queue))
  (do-port-force-output queue)
  (check-schedule queue)
  (with-lock-held ((queue-lock queue))
    (not (null (reader-head queue)))))

(defmethod check-schedule :around ((queue concurrent-queue))
  (with-lock-held ((schedule-queue-lock queue))
    (call-next-method)))

(defmethod queue-schedule :around ((queue concurrent-queue) event delay)
  (declare (ignore event delay))
  (multiple-value-prog1 (with-lock-held ((schedule-queue-lock queue))
                          (call-next-method))
    (with-lock-held ((queue-lock queue))
      (condition-notify (queue-processes queue)))))
