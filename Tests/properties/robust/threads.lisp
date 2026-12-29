(cl:in-package #:clim-properties)

(5am:def-suite :mcclim.properties.threads :in :mcclim.properties)

;;; Properties that use real threads. The descriptors are generated in the test thread.
;;; A trial depends on the scheduler, so a failure may need several replays.

(defparameter *threads-patience* 1
  "Seconds for which every thread must have slept to count as stuck.")

(defparameter *threads-longest* 20
  "Seconds after which a trial ends whose threads still run.")

(defvar *threads-running* (list '())
  "A list of the workers of the trial.")

(defvar *threads-while-mapping* nil
  "A function to call while a THREADS-PORT looks for a font, or NIL.")

(defparameter *threads-inherited*
  '(*threads-running* clim-sys:*multiprocessing-p* climi::*all-ports*
    climi::*default-frame-manager*
    climi::*portable-text-styles* climi::*extended-text-styles* climi::*named-colors*
    *threads-while-mapping*
    climi::*gesture-for-pointer-documetation-cache* *fault-site* *fault-action*
    *sheets-deliveries* *sheets-handled*)
  "Variables that the threads of a trial see as the test thread binds them.")

(defstruct (threads-worker (:copier nil))
  (thread nil)
  (values '())
  (condition nil)
  (backtrace nil))

(define-condition threads-failed (error)
  ((workers :initarg :workers :reader threads-failed-workers))
  (:report (lambda (failure stream)
             (dolist (worker (threads-failed-workers failure))
               (format stream "~A signalled ~A~%~A~%"
                       (sb-thread:thread-name (threads-worker-thread worker))
                       (threads-worker-condition worker)
                       (threads-worker-backtrace worker))))))

(define-condition threads-stuck (error)
  ((workers :initarg :workers :reader threads-stuck-workers))
  (:report (lambda (failure stream)
             (format stream "suspected deadlock, no thread goes on~%")
             (dolist (worker (threads-stuck-workers failure))
               (format stream "~A waits in~%~A~%"
                       (sb-thread:thread-name (threads-worker-thread worker))
                       (threads-worker-backtrace worker))))))

(defmethod law-failure-p ((condition threads-failed))
  (some (lambda (worker) (law-failure-p (threads-worker-condition worker)))
        (threads-failed-workers condition)))

(defmethod law-failure-p ((condition threads-stuck))
  t)

(define-condition threads-endless (threads-stuck sb-ext:timeout) ()
  (:documentation "Some thread was still running, so the machine may be to blame."))

;;; SBCL cannot describe every frame of a thread that was interrupted, and signals an error
;;; unless it is told to do what it can.

(defun threads-backtrace ()
  "What can be printed of the backtrace. This signals no error."
  (with-output-to-string (stream)
    (handler-case (sb-debug:print-backtrace :stream stream :count 25 :print-frame-source nil
                                            :emergency-best-effort t)
      (serious-condition (condition)
        (format stream "~&the backtrace ends with ~S~%" (type-of condition))))))

(defun threads-asleep-p (worker)
  "Whether the kernel neither runs the thread of WORKER nor would like to."
  (handler-case
      (with-open-file (in (format nil "/proc/self/task/~D/stat"
                                  (sb-thread:thread-os-tid (threads-worker-thread worker))))
        (let ((line (read-line in)))
          (not (find (char line (+ 2 (position #\) line :from-end t))) "RD"))))
    ((or file-error stream-error) () nil)))

(defun threads-start (name function)
  (let ((worker (make-threads-worker))
        (values (mapcar #'symbol-value *threads-inherited*)))
    (setf (threads-worker-thread worker)
          (sb-thread:make-thread
           (lambda ()
             (progv *threads-inherited* values
               (block nil
                 (handler-bind ((serious-condition
                                  (lambda (condition)
                                    (setf (threads-worker-condition worker) condition
                                          (threads-worker-backtrace worker) (threads-backtrace))
                                    (return))))
                   (setf (threads-worker-values worker)
                         (multiple-value-list (funcall function)))))))
           :name name))
    worker))

(defun threads-alive (workers)
  (remove-if-not #'sb-thread:thread-alive-p workers :key #'threads-worker-thread))

(defun threads-stop (workers)
  "End those of WORKERS that still run, and wait until they have ended."
  (let ((alive (threads-alive workers)))
    (dolist (worker alive)
      (ignore-errors (sb-thread:terminate-thread (threads-worker-thread worker))))
    (dolist (worker alive)
      (sb-thread:join-thread (threads-worker-thread worker)
                             :default nil :timeout *threads-longest*))))

(defmacro with-threads-ended ((workers) &body body)
  "Evaluate BODY. None of WORKERS, a form that is evaluated afterwards, outlives it."
  `(unwind-protect (progn ,@body)
     (threads-stop ,workers)))

(defun threads-give-up (workers)
  "Note where each of WORKERS is and end it."
  (let ((asleep (every #'threads-asleep-p workers)))
    (dolist (worker workers)
      (let ((noted (sb-thread:make-semaphore)))
        (ignore-errors
         (sb-thread:interrupt-thread (threads-worker-thread worker)
                                     (lambda ()
                                       (setf (threads-worker-backtrace worker)
                                             (threads-backtrace))
                                       (sb-thread:signal-semaphore noted)))
         (sb-thread:wait-on-semaphore noted :timeout 5))))
    (threads-stop workers)
    (error (if asleep 'threads-stuck 'threads-endless) :workers workers)))

(defun threads-wait (predicate workers)
  "Wait until PREDICATE is true, or all WORKERS have slept for a while or run for too
long. Return the value of PREDICATE."
  (loop with asleep-since = nil
        with looks = 0
        with end = (+ (wall-now) *threads-longest*)
        for value = (funcall predicate)
        until (or value
                  (> (wall-now) end)
                  (and asleep-since
                       (> looks 50)
                       (> (- (wall-now) asleep-since) *threads-patience*)))
        do (cond ((notevery #'threads-asleep-p (threads-alive workers))
                  (setf asleep-since nil looks 0))
                 (asleep-since (incf looks))
                 (t (setf asleep-since (wall-now))))
           (sleep 1/200)
        finally (return value)))

(defun threads-settle (workers)
  "Wait until every one of WORKERS waits or has ended."
  (threads-wait (lambda ()
                  (loop repeat 5
                        always (every #'threads-asleep-p (threads-alive workers))
                        do (sleep 1/200)))
                workers))

(defun threads-join (workers)
  "Return the lists of values of WORKERS. A condition or a deadlock in one of them fails
the trial."
  (unless (threads-wait (lambda () (null (threads-alive workers))) workers)
    (threads-give-up (threads-alive workers)))
  (let ((failed (remove nil workers :key #'threads-worker-condition)))
    (when failed
      (error 'threads-failed :workers failed)))
  (mapcar #'threads-worker-values workers))

(defun threads-run (&rest functions)
  "Call FUNCTIONS at once, each in a thread of its own."
  (let ((started nil) (*threads-running* (list '())))
    (let ((workers (loop for function in functions
                         for index from 0
                         collect (let ((function function))
                                   (threads-start (format nil "worker ~D" index)
                                                  (lambda ()
                                                    (loop until started
                                                          do (sb-ext:spin-loop-hint))
                                                    (funcall function)))))))
      (with-threads-ended (workers)
        (setf (first *threads-running*) workers
              started t)
        (threads-join workers)))))

(defun threads-share (count function)
  "Call FUNCTION with each index below COUNT, at once. Return the first values."
  (mapcar #'first
          (apply #'threads-run
                 (loop for index below count
                       collect (let ((index index))
                                 (lambda () (funcall function index)))))))

;;; Queues

(defparameter *threads-readers* '(:read :read-or-wait :timeout :listen :peek :no-hang)
  "The ways in which a frame takes events from its queue.")

(defun threads-read (queue how)
  "Wait for the next item of QUEUE and take it."
  (loop
    (let ((item (ecase how
                  (:read (climi::queue-read queue))
                  (:read-or-wait (climi::queue-read-or-wait queue nil nil))
                  (:timeout (climi::queue-read-or-wait queue 1/1000 nil))
                  (:listen (climi::queue-listen-or-wait queue nil nil)
                   (climi::queue-read-no-hang queue))
                  (:peek (climi::queue-peek queue)
                   (climi::queue-peek-if #'consp queue)
                   (climi::queue-read-no-hang queue))
                  (:no-hang (climi::queue-read-no-hang queue)))))
      (when item
        (return item))
      (sb-thread:thread-yield))))

(defun threads-consume (queue how)
  "Everything up to the first :STOP."
  (loop for item = (threads-read queue how)
        until (eq item :stop)
        collect item))

(defstruct (threads-item (:type list) (:copier nil))
  "An item that is never compressed."
  producer number)

(defun threads-make-item (kind producer number sheets)
  (ecase kind
    ((:item :front) (make-threads-item :producer producer :number number))
    ((:motion :configure :repaint)
     (input-make-event kind (aref sheets (mod number (length sheets)))
                       (mod number 9) (mod producer 9)))))

(define-generator gen-threads-producers ()
    (lambda (value)
      (every (lambda (kinds)
               (every (lambda (kind)
                        (member kind '(:item :front :motion :configure :repaint)))
                      kinds))
             value))
  (list (list (frequency (6 (gen-member :item))
                         (3 (gen-member :front :motion :configure :repaint)))
              :min-length 1 :max-length 6)
        :min-length 1 :max-length 4))

(define-generator gen-threads-readers ()
    (lambda (value) (every (lambda (how) (member how *threads-readers*)) value))
  (list (apply #'gen-member *threads-readers*) :min-length 1 :max-length 3))

(defun threads-increasing-p (numbers)
  (or (null numbers) (apply #'< numbers)))

(defun threads-check-items (sent received)
  "SENT and RECEIVED are lists for each thread of conses of a kind and an item."
  (let ((all-received (reduce #'append received)))
    (holds (= (length all-received) (length (remove-duplicates all-received :test #'eq)))
           "an item arrives twice")
    (let ((plain (loop for items in sent
                       append (loop for (kind . item) in items
                                    when (member kind '(:item :front))
                                      collect item)))
          (arrived (remove-if-not #'consp all-received)))
      (holds (null (set-difference plain arrived :test #'eq)) "items are lost")
      (holds (null (set-difference arrived plain :test #'eq))))
    (loop for items in sent
          for producer from 0
          for appended = (loop for (kind . item) in items
                               when (eq kind :item) collect item)
          do (dolist (taken received)
               (holds (threads-increasing-p
                       (loop for item in taken
                             when (member item appended :test #'eq)
                               collect (threads-item-number item)))
                      "items of producer ~D change their order" producer)))))

(defun threads-check-compressed (sent received sheets)
  (let ((sent (loop for items in sent append (mapcar #'rest items)))
        (received (remove-if #'consp (reduce #'append received))))
    (loop for sheet across sheets
          do (flet ((of-kind (kind events)
                      (remove-if-not (lambda (event)
                                       (and (not (consp event))
                                            (eq (event-sheet event) sheet)
                                            (typep event
                                                   (second (assoc kind *input-event-classes*)))))
                                     events)))
               (dolist (kind '(:motion :configure))
                 (holds (eq (null (of-kind kind sent)) (null (of-kind kind received)))
                        "no event of kind ~S arrives" kind))
               (flet ((covered (events)
                        (reduce #'region-union
                                (remove-duplicates (mapcar #'window-event-native-region events)
                                                   :test #'region-equal)
                                :initial-value +nowhere+)))
                 (holds (region-equal (covered (of-kind :repaint sent))
                                      (covered (of-kind :repaint received)))
                        "a repaint is lost"))))))

(defparameter *threads-repeats* 60
  "How often a thread repeats its operations.")

(defproperty threads.queue.events-arrive-once
    ((producers (gen-threads-producers)) (readers (gen-threads-readers)))
    (:suite :mcclim.properties.threads :cost :stateful)
  (let* ((queue (input-make-queue :concurrent))
         (sheets (input-make-sheets))
         (sent (loop for kinds in producers
                     for producer from 0
                     collect (loop for number from 0
                                     below (* *threads-repeats* (length kinds))
                                   for kind = (nth (mod number (length kinds)) kinds)
                                   collect (cons kind (threads-make-item kind producer number
                                                                         sheets)))))
         (unfinished (list (length producers))))
    (flet ((produce (items)
             (lambda ()
               (loop for (kind . item) in items
                     do (if (eq kind :front)
                            (climi::queue-prepend queue item)
                            (climi::queue-append queue item)))
               (when (= 1 (sb-ext:atomic-decf (car unfinished)))
                 (loop repeat (length readers)
                       do (climi::queue-append queue :stop)))
               '()))
           (consume (how)
             (lambda () (threads-consume queue how))))
      (let ((received (nthcdr (length producers)
                              (mapcar #'first
                                      (apply #'threads-run
                                             (append (mapcar #'produce sent)
                                                     (mapcar #'consume readers)))))))
        (threads-check-items sent received)
        (threads-check-compressed sent received sheets)
        (holds (null (climi::queue-head queue)))
        (holds (null (climi::queue-tail queue)))))))

;;; Timers

(define-generator gen-threads-delays ()
    (lambda (value)
      (every (lambda (delays)
               (every (lambda (delay) (typep delay '(integer 0 20))) delays))
             value))
  (list (list (gen-integer-in 0 20) :min-length 1 :max-length 6)
        :min-length 1 :max-length 4))

(defproperty threads.queue.timers-arrive-once
    ((schedulers (gen-threads-delays)) (readers (gen-integer-in 1 3)))
    (:suite :mcclim.properties.threads :cost :stateful)
  (let* ((queue (input-make-queue :concurrent))
         (repeats 10)
         (total (* repeats (reduce #'+ (mapcar #'length schedulers))))
         (unfinished (list (length schedulers))))
    (flet ((schedule (delays producer)
             (lambda ()
               (prog1 (loop for number below (* repeats (length delays))
                            for delay = (/ (nth (mod number (length delays)) delays) 1000)
                            for item = (make-threads-item :producer producer :number number)
                            collect (cons (climi::clock-deadline delay) item)
                            do (climi::queue-schedule queue item delay))
                 (sb-ext:atomic-decf (car unfinished)))))
           (consume ()
             (loop for idle = (and (zerop (car unfinished))
                                   (null (climi::schedule-queue queue)))
                   for item = (climi::queue-read-or-wait queue 1/1000 nil)
                   until (and idle (null item))
                   when item
                     collect (cons (climi::clock-time) item))))
      (let* ((results (mapcar #'first
                              (apply #'threads-run
                                     (append (loop for delays in schedulers
                                                   for producer from 0
                                                   collect (schedule delays producer))
                                             (loop repeat readers collect #'consume)))))
             (sent (reduce #'append (subseq results 0 (length schedulers))))
             (received (reduce #'append (nthcdr (length schedulers) results))))
        (holds (= (length received) total))
        (loop for (due . item) in sent
              for matches = (remove item received :key #'rest :test-not #'eq)
              do (holds (= (length matches) 1) "~S arrives ~D times" item (length matches))
                 (holds (>= (first (first matches)) due) "~S arrives too early" item))
        (holds (null (climi::schedule-queue queue)))))))

;;; A reader looks at the schedule once without the lock of the queue, and then with the
;;; lock, which it gives up only by waiting.

(defclass threads-observed-queue (climi::concurrent-queue)
  ((looks :initform 0 :accessor threads-queue-looks)))

(defmethod climi::event-schedule-time :after ((queue threads-observed-queue))
  (incf (threads-queue-looks queue)))

(defun threads-wait-for-reader (queue reader)
  (unless (threads-wait (lambda () (>= (threads-queue-looks queue) 2)) (list reader))
    (threads-give-up (list reader)))
  (climi::with-lock-held ((climi::queue-lock queue))))

(defproperty threads.queue.event-wakes-reader
    ((how (gen-member :read :read-or-wait :listen)) (front (gen-boolean)))
    (:suite :mcclim.properties.threads)
  (let* ((queue (make-instance 'threads-observed-queue))
         (reader (threads-start "reader" (lambda () (threads-read queue how)))))
    (with-threads-ended ((list reader))
      (threads-wait-for-reader queue reader)
      (if front
          (climi::queue-prepend queue :event)
          (climi::queue-append queue :event))
      (holds (equal (threads-join (list reader)) '((:event)))))))

(defproperty threads.queue.operations-wait-for-lock
    ((operation (gen-member :append :prepend :read :peek :drain :schedule)))
    (:suite :mcclim.properties.threads)
  (let* ((queue (input-make-queue :concurrent))
         (lock (if (eq operation :schedule)
                   (climi::schedule-queue-lock queue)
                   (climi::queue-lock queue)))
         (finished nil)
         (worker nil))
    (with-threads-ended ((and worker (list worker)))
      (climi::with-lock-held (lock)
        (setf worker (threads-start "worker"
                                    (lambda ()
                                      (ecase operation
                                        (:append (climi::queue-append queue :event))
                                        (:prepend (climi::queue-prepend queue :event))
                                        (:read (climi::queue-read-no-hang queue))
                                        (:peek (climi::queue-peek queue))
                                        (:drain (climi::queue-drain queue))
                                        (:schedule (climi::queue-schedule queue :event 0)))
                                      (setf finished t))))
        (threads-settle (list worker))
        (holds (not finished) "~S ignores the process that has the queue" operation))
      (threads-join (list worker)))))

(defproperty threads.queue.timer-wakes-reader
    ((how (gen-member :read :read-or-wait :listen)) (later (gen-boolean))
     (delay (gen-integer-in 0 20)))
    (:suite :mcclim.properties.threads)
  (let ((queue (make-instance 'threads-observed-queue)))
    (when later
      (climi::queue-schedule queue :late 3600)
      (setf (threads-queue-looks queue) 0))
    (let ((reader (threads-start "reader" (lambda () (threads-read queue how)))))
      (with-threads-ended ((list reader))
        (threads-wait-for-reader queue reader)
        (climi::queue-schedule queue :timer (/ delay 1000))
        (holds (equal (threads-join (list reader)) '((:timer))))))))

(defclass threads-port (sheets-port)
  ((server-lock :initform (sb-thread:make-mutex :name "server") :reader threads-server-lock))
  (:documentation "The window server handles one request at a time. The test thread
stands for the process of the port."))

(defmethod climb:find-port-type ((type (eql :threads)))
  (values 'threads-port 'identity))

(defmethod climi::restart-port ((port threads-port))
  t)

(macrolet ((define-serialized (&rest requests)
             `(progn
                ,@(loop for (name . rest) in requests
                        collect `(defmethod ,name :around ((port threads-port) sheet ,@rest)
                                   (declare (ignore sheet ,@rest))
                                   (sb-thread:with-recursive-lock ((threads-server-lock port))
                                     (call-next-method)))))))
  (define-serialized (realize-mirror) (destroy-mirror)
    (climb:set-mirror-geometry region) (climb:enable-mirror) (climb:disable-mirror)
    (climb:raise-mirror) (climb:bury-mirror)))

;;; Each call that reaches this method makes another object.
(defmethod climb:text-style-mapping ((port threads-port) (text-style text-style)
                                     &optional character-set window)
  (declare (ignore character-set window))
  (when *threads-while-mapping*
    (funcall *threads-while-mapping*))
  (list text-style))

(defmethod (setf climb:text-style-mapping)
    (mapping (port threads-port) (text-style text-style) &optional character-set window)
  "The null port ignores its fonts, so use the method that other ports have."
  (let ((method (find-method #'(setf climb:text-style-mapping) '()
                             (mapcar #'find-class '(t climi::port text-style)))))
    (funcall (sb-mop:method-function method)
             (list mapping port text-style character-set window) '())))

(defmacro with-threads-port ((port) &body body)
  `(let* ((climi::*all-ports* '())
          (climi::*default-frame-manager* nil)
          (,port (find-port :server-path '(:threads))))
     (unwind-protect (progn ,@body)
       (destroy-port ,port))))

;;; Sheets under the lock of the port

(define-generator gen-threads-sessions ()
    (lambda (value) (every #'sheets-operations-p value))
  (list (list (frequency (4 (gen-sheets-structure-operation))
                         (4 (gen-sheets-input-operation))
                         (1 (tuple :cursor (gen-natural) (gen-member :busy :move))))
              :min-length 1)
        :min-length 1 :max-length 3))

(defun threads-check-port (world)
  "Only grafted sheets are pressed or have a cursor."
  (let ((port (sheets-world-port world)))
    (holds (sheets-grafted-or-null-p (climi::port-pressed-sheet port)))
    (loop for sheet being the hash-keys of (climi::port-cursors port)
          do (holds (sheet-grafted-p sheet)))
    (holds (null (sheets-port-faults port)))))

(defun threads-place (sheet)
  "The edges of the region of SHEET and its position."
  (append (multiple-value-list (bounding-rectangle* (sheet-region sheet)))
          (multiple-value-list (transform-position (sheet-transformation sheet) 0 0))))

(defproperty threads.sheets.reports-keep-inner-windows
    ((x (gen-sheets-even -10 20)) (y (gen-sheets-even -10 20))
     (width (gen-sheets-even 1 20)) (height (gen-sheets-even 1 20)))
    (:suite :mcclim.properties.threads)
  (with-sheets-world (world)
    (setf (sheets-port-echo-p (sheets-world-port world)) t)
    (let* ((top (sheets-node-in world t :top))
           (outer (sheets-node-in world top :child :dx 18 :dy 18 :region (list 0 0 10 10)))
           (inner (sheets-node-in world outer :child :dx 6)))
      (sheets-process-events world)
      (sheets-perform :move-and-resize world 1 x y width height)
      (sheets-process-events world)
      (holds (equal (threads-place (sheets-node-sheet outer)) (list 0 0 width height x y)))
      (holds (equal (threads-place (sheets-node-sheet inner)) '(0 0 40 40 6 0))))))

(defun threads-perform (world operation)
  "Perform OPERATION with the preparations of SHEETS.EVENTS.DISTRIBUTION."
  (case (first operation)
    ((:motion :motion-into :press :release :key :focus :cursor))
    ((:adopt :disown :disown-from-parent)
     (sheets-withdraw-input world)
     (sheets-forget-focus world))
    (t (sheets-perform :release world)
       (sheets-process-events world)))
  (if (eq (first operation) :cursor)
      (let ((node (sheets-child-node world (second operation))))
        (when (and node (sheets-live-p node) (sheets-mirrored-p node))
          (setf (sheet-pointer-cursor (sheets-node-sheet node)) (third operation))))
      (sheets-perform-operation world operation))
  (sheets-process-events world))

(defproperty threads.sheets.port-lock-keeps-invariants
    ((sessions (gen-threads-sessions)))
    (:suite :mcclim.properties.threads :cost :stateful)
  (with-sheets-world (world)
    (let ((port (sheets-world-port world)))
      (setf (sheets-port-echo-p port) t)
      (sheets-standard-tree world)
      (sheets-pump-port port)
      (apply #'threads-run
             (loop for operations in sessions
                   collect (let ((operations operations))
                             (lambda ()
                               (dolist (operation operations)
                                 (climi::with-port-locked (port)
                                   (threads-perform world operation)))))))
      (sheets-check-world world)
      (threads-check-port world))))

;;; Tables that all frames share. SBCL signals an error, loses entries or damages its
;;; heap when one thread writes to a table that is not synchronized while another uses
;;; it. So these properties do not provoke that. They watch whether a second thread can
;;; use the table at that time, and do the real operations one after the other.

(defstruct (threads-watch (:copier nil))
  (inside '())
  (waited nil)
  (overlap nil))

(defun threads-call-watched (watch lock operation writes function)
  (let ((me (list sb-thread:*current-thread* operation writes)) (wait nil))
    (sb-thread:with-mutex (lock)
      (let ((other (find-if (lambda (entry) (or writes (third entry)))
                            (threads-watch-inside watch))))
        (when other
          (setf (threads-watch-overlap watch) (list (second other) operation))))
      (when (and writes (not (threads-watch-waited watch)))
        (setf (threads-watch-waited watch) t wait t))
      (push me (threads-watch-inside watch)))
    (when wait
      (threads-wait-for-others (lambda () (threads-watch-overlap watch))))
    (sb-thread:with-mutex (lock)
      (alexandria:removef (threads-watch-inside watch) me)
      (funcall function))))

(defun threads-wait-for-others (predicate)
  "Wait until PREDICATE is true or no other thread of the trial can run."
  (let ((others (remove sb-thread:*current-thread* (first *threads-running*)
                        :key #'threads-worker-thread)))
    (loop with quiet = 0
          until (or (funcall predicate) (= quiet 5))
          do (setf quiet (if (every #'threads-asleep-p (threads-alive others)) (1+ quiet) 0))
             (sleep 1/1000))))

(defun threads-watch-table (table)
  "Note in the watch that is returned when two threads use TABLE at once. TABLE must not
grow afterwards."
  (let ((watch (make-threads-watch)) (lock (sb-thread:make-mutex :name "table")))
    (macrolet ((watch-operation (accessor operation writes)
                 `(let ((original (,accessor table)))
                    (setf (,accessor table)
                          (lambda (&rest arguments)
                            (threads-call-watched watch lock ,operation ,writes
                                                  (lambda ()
                                                    (apply original arguments))))))))
      (unless (sb-ext:hash-table-synchronized-p table)
        (watch-operation sb-impl::hash-table-gethash-impl 'gethash nil)
        (watch-operation sb-impl::hash-table-puthash-impl 'puthash t)
        (watch-operation sb-impl::hash-table-remhash-impl 'remhash t)))
    watch))

(defun threads-fresh-table (table)
  "An empty table of the same kind that does not grow in a trial."
  (make-hash-table :test (hash-table-test table) :size 200
                   :weakness (sb-ext:hash-table-weakness table)
                   :synchronized (sb-ext:hash-table-synchronized-p table)))

(defun threads-check-table (table threads function)
  "Call FUNCTION with a number in each thread. No two threads may use TABLE at once if
one of them writes. Return the first values."
  (let* ((watch (threads-watch-table table))
         (values (threads-share threads function)))
    (holds (null (threads-watch-overlap watch))
           "two threads use the table at once, in ~{~A and ~A~}" (threads-watch-overlap watch))
    values))

(defmacro with-threads-table ((table place) &body body)
  "Evaluate BODY with an empty table in PLACE."
  (alexandria:with-gensyms (old)
    `(let* ((,old ,place) (,table (threads-fresh-table ,old)))
       (setf ,place ,table)
       (unwind-protect (progn ,@body)
         (setf ,place ,old)))))

(defun gen-threads-count ()
  (gen-integer-in 2 4))

(defun threads-numbers (make)
  "A function that calls MAKE with the same few numbers in each thread."
  (lambda (index)
    (declare (ignore index))
    (loop for number from 1 to 9 collect (funcall make number))))

;;; Text styles, fonts and glyphs are in tables that are read without a lock.

(define-generator gen-threads-table-operations ()
    (lambda (value)
      (every (lambda (operation)
               (typep operation '(cons (member :add :set :remove) (cons (integer 0 60)))))
             value))
  (list (frequency (6 (tuple :add (gen-integer-in 0 60) (gen-integer-in 0 9)))
                   (2 (tuple :set (gen-integer-in 0 60) (gen-integer-in 0 9)))
                   (1 (tuple :remove (gen-integer-in 0 9))))
        :max-length 60))

(defun threads-find (table key)
  (climi::find-shared-entry table key key #'eql))

(defproperty threads.tables.like-a-hash-table ((operations (gen-threads-table-operations)))
    (:suite :mcclim.properties.threads :cost :stateful)
  (let ((table (climi::make-shared-table #'eql #'identity)) (model (make-hash-table)))
    (flet ((value (number) (if (zerop number) nil number)))
      (loop for (kind first second) in operations
            do (ecase kind
                 (:add (holds (eql (climi::ensure-shared-entry (table first first #'eql)
                                     (value second))
                                   (alexandria:ensure-gethash first model (value second)))))
                 (:set (climi::set-shared-entry table first (value second))
                  (setf (gethash first model) (value second)))
                 (:remove (flet ((removed-p (value) (eql value (value first))))
                            (climi::remove-shared-entries table #'removed-p)
                            (maphash (lambda (key value)
                                       (when (removed-p value) (remhash key model)))
                                     model))))
               (holds (= (climi::shared-table-count table) (hash-table-count model)))
               (loop for key to 61
                     do (holds (equal (multiple-value-list (threads-find table key))
                                      (multiple-value-list (gethash key model)))))))))

(defproperty threads.tables.entries-stay-found
    ((writers (gen-integer-in 1 3)) (readers (gen-integer-in 1 3)))
    (:suite :mcclim.properties.threads :cost :stateful)
  (let* ((table (climi::make-shared-table #'eql #'identity))
         (size 400)
         (added (make-array writers :initial-element 0)))
    (labels ((key (writer number) (+ writer (* writers number)))
             (check (writer number)
               (multiple-value-bind (value found) (threads-find table (key writer number))
                 (holds found "an entry is lost")
                 (holds (equal value (list (key writer number))) "a value has another key")))
             (write-entries (writer)
               (dotimes (number size)
                 (let ((key (key writer number)))
                   (climi::ensure-shared-entry (table key key #'eql) (list key)))
                 (setf (svref added writer) (1+ number))))
             (read-entries ()
               (loop for sums = (copy-seq added)
                     do (dotimes (writer writers)
                          (loop for number from (max 0 (- (svref sums writer) 20))
                                  below (svref sums writer)
                                do (check writer number)))
                     until (every (lambda (sum) (= sum size)) sums))))
      (apply #'threads-run
             (append (loop for writer below writers
                           collect (let ((writer writer)) (lambda () (write-entries writer))))
                     (loop repeat readers collect #'read-entries)))
      (dotimes (writer writers)
        (dotimes (number size)
          (check writer number)))
      (holds (= (climi::shared-table-count table) (* writers size))))))

(defun threads-check-additions (table threads old new)
  "While this process has the lock of TABLE, another one finds the entry that OLD returns,
and none of THREADS processes gets the entry that NEW makes. Then all get the same one."
  (let ((kept (funcall old)) (makers '()) (reader nil))
    (with-threads-ended ((if reader (cons reader makers) makers))
      (climi::with-lock-held ((climi::shared-table-lock table))
        (setf makers (loop for index below threads
                           collect (threads-start (format nil "maker ~D" index) new)))
        (threads-settle makers)
        (holds (= (length (threads-alive makers)) threads) "an entry is added without the lock")
        (setf reader (threads-start "reader" old))
        (threads-settle (list reader))
        (holds (null (threads-alive (list reader))) "a lookup waits for the lock"))
      (holds (eq (first (first (threads-join (list reader)))) kept))
      (let ((made (mapcar #'first (threads-join makers))) (found (funcall new)))
        (holds (every (lambda (object) (eq object found)) made)
               "processes get different objects")))))

(defproperty threads.shared.text-styles ((threads (gen-threads-count)))
    (:suite :mcclim.properties.threads)
  (let ((climi::*portable-text-styles* (climi::make-shared-table #'eql #'identity)))
    (threads-check-additions climi::*portable-text-styles* threads
                             (lambda () (make-text-style nil nil nil))
                             (lambda () (make-text-style :fix :roman 11)))))

(defproperty threads.shared.extended-text-styles ((threads (gen-threads-count)))
    (:suite :mcclim.properties.threads)
  (let ((climi::*extended-text-styles* (climi::make-shared-table #'equal #'sxhash)))
    (threads-check-additions climi::*extended-text-styles* threads
                             (lambda () (make-text-style "Family" "Face" 10))
                             (lambda () (make-text-style (copy-seq "Family") "Face" 11)))))

(defproperty threads.shared.colors ((threads (gen-threads-count)))
    (:suite :mcclim.properties.threads)
  (let ((climi::*named-colors* (climi::make-shared-table #'equal #'sxhash)))
    (threads-check-additions climi::*named-colors* threads
                             (lambda () (climi::make-named-color "first" 1/2 0 0))
                             (lambda () (climi::make-named-color (copy-seq "second") 1/2 0 0)))))

;;; Fonts are kept for each port, and the glyphs for each font.

(defproperty threads.shared.text-style-mappings ((threads (gen-threads-count)))
    (:suite :mcclim.properties.threads)
  (with-threads-port (port)
    (let ((known (make-text-style :fix :roman 10)) (new (make-text-style :fix :roman 11)))
      (threads-check-additions (climi::port-text-style-mappings port) threads
                               (lambda () (climb:text-style-mapping port known))
                               (lambda () (climb:text-style-mapping port new))))))

(define-generator gen-threads-mapping-changes ()
    (lambda (value)
      (every (lambda (change) (typep change '(cons (integer 0 5) (cons (integer 0 5) null))))
             value))
  (list (tuple (gen-integer-in 0 5) (gen-integer-in 0 5)) :max-length 8))

(defproperty threads.shared.mapping-changes-are-seen
    ((changes (gen-threads-mapping-changes)))
    (:suite :mcclim.properties.threads :cost :stateful)
  "A change (FROM TO) maps a style to a later style, or else to a font."
  (with-threads-port (port)
    (let* ((sizes (loop for size from 10 to 15 collect size))
           (styles (loop for size in sizes collect (make-text-style :fix :roman size)))
           (model (make-array 6 :initial-element nil)))
      (labels ((expected (index)
                 (let ((mapping (svref model index)))
                   (cond ((null mapping) (list (nth index styles)))
                         ((integerp mapping) (expected mapping))
                         (t mapping))))
               (check ()
                 (let ((found (threads-start "reader"
                                             (lambda ()
                                               (loop for style in styles
                                                     collect (climb:text-style-mapping
                                                              port style))))))
                   (holds (equal (first (first (threads-join (list found))))
                                 (loop for index below 6 collect (expected index)))))))
        (check)
        (loop for (from to) in changes
              for font = (format nil "font ~D" to)
              do (setf (climb:text-style-mapping port (nth from styles))
                       (if (> to from)
                           (list :style :fix :roman (nth to sizes))
                           font)
                       (svref model from) (if (> to from) to font))
                 (check))))))

(defproperty threads.shared.mapping-changes-win ((change (gen-member :set :remove)))
    (:suite :mcclim.properties.threads)
  "A font that was looked for before a change does not replace the change."
  (with-threads-port (port)
    (let* ((style (make-text-style :fix :roman 11))
           (looking (sb-thread:make-semaphore)) (changed (sb-thread:make-semaphore))
           (reader (let ((*threads-while-mapping*
                           (lambda ()
                             (sb-thread:signal-semaphore looking)
                             (sb-thread:wait-on-semaphore changed))))
                     (threads-start "reader"
                                    (lambda () (climb:text-style-mapping port style))))))
      (with-threads-ended ((list reader))
        (holds (sb-thread:wait-on-semaphore looking :timeout *threads-longest*))
        (ecase change
          (:set (setf (climb:text-style-mapping port style) "font"))
          (:remove (climi::remove-shared-entries (climi::port-text-style-mappings port)
                                                 (constantly t))))
        (sb-thread:signal-semaphore changed)
        (let ((old (first (first (threads-join (list reader)))))
              (now (climb:text-style-mapping port style)))
          (ecase change
            (:set (holds (equal now "font")))
            (:remove (holds (not (eq now old)) "a font from before the change is kept"))))))))

(defproperty threads.shared.font-changes-are-seen ()
    (:suite :mcclim.properties.threads)
  (let* ((port (make-instance 'mcclim-raster-image::raster-image-port :server-path '(:raster)))
         (style (make-text-style :fix :roman 11)) (other (make-text-style :fix :roman 12))
         (font (climb:text-style-mapping port style)))
    (setf (climb:text-style-mapping port other) '(:style :fix :roman 11))
    (holds (eq (climb:text-style-mapping port other) font))
    (mcclim-truetype::invalidate-port-font-cache port)
    (let ((new (climb:text-style-mapping port style)))
      (holds (not (eq new font)) "a font is used whose file is closed")
      (holds (eq (climb:text-style-mapping port other) new)))
    (mcclim-truetype::invalidate-port-font-cache port)))

(defproperty threads.shared.fonts ((threads (gen-threads-count)))
    (:suite :mcclim.properties.threads)
  (let* ((port (robust-font-port))
         (styles (loop for size from 11 to 20 collect (make-text-style :fix :roman size)))
         (mappings (slot-value port 'climi::text-style-mappings)))
    (setf (slot-value port 'climi::text-style-mappings)
          (climi::make-shared-table #'eq #'sxhash))
    (unwind-protect
         (with-threads-table (table (slot-value port 'mcclim-truetype::text-style-cache))
           (let ((watch (threads-watch-table table))
                 (safe (sb-ext:hash-table-synchronized-p table)))
             (threads-share threads
                            (lambda (index)
                              (unless (zerop index)
                                (loop until (or safe (threads-watch-waited watch))
                                      do (sb-thread:thread-yield)))
                              (climb:text-style-mapping port (nth index styles))))
             (holds (null (threads-watch-overlap watch)))))
      (setf (slot-value port 'climi::text-style-mappings) mappings))))

(defproperty threads.shared.glyphs ((threads (gen-threads-count)))
    (:suite :mcclim.properties.threads)
  (let* ((font (climb:text-style-mapping (robust-font-port)
                                         (make-text-style :sans-serif :roman 10)))
         (glyphs (slot-value font 'mcclim-truetype::ltr-glyph-info))
         (table (mcclim-truetype::make-glyph-table)))
    (flet ((glyph (char)
             (lambda ()
               (mcclim-truetype::font-glyph-info
                font (mcclim-truetype::char-glyph-code char nil) :left-to-right))))
      (setf (slot-value font 'mcclim-truetype::ltr-glyph-info) table)
      (unwind-protect (threads-check-additions table threads (glyph #\a) (glyph #\b))
        (setf (slot-value font 'mcclim-truetype::ltr-glyph-info) glyphs)))))

;;; A port keeps the cursor of each window that shows one.

(defproperty threads.shared.cursors ((threads (gen-threads-count)))
    (:suite :mcclim.properties.threads)
  (with-sheets-port (port)
    (climi::port-cursors port)
    (with-threads-table (table (slot-value port 'climi::cursors))
      (threads-check-table table threads
                           (threads-numbers
                            (lambda (number)
                              (climi::set-sheet-pointer-cursor
                               port (make-instance 'basic-sheet) number)))))))

(defproperty threads.shared.gestures ((threads (gen-threads-count)))
    (:suite :mcclim.properties.threads)
  (with-threads-table (table climi::*gesture-for-pointer-documetation-cache*)
    (threads-check-table table threads
                         (lambda (index)
                           (declare (ignore index))
                           (mapcar #'climi::gestures-for-pointer-documentation
                                   '(:select :describe :menu :edit :delete))))))

(define-command-table threads-translators)

(defproperty threads.shared.translators ((threads (gen-threads-count)))
    (:suite :mcclim.properties.threads)
  (let ((translators (climi::presentation-translators
                      (find-command-table 'threads-translators))))
    (climi::presentation-translators-cache translators)
    (with-threads-table (table (slot-value translators 'climi::cache))
      (threads-check-table table threads
                           (lambda (index)
                             (declare (ignore index))
                             (dolist (type '(integer real string symbol pathname))
                               (climi::find-presentation-translators
                                type 'expression 'threads-translators)))))))

;;; Selections change their tables under the lock of the port.

(defclass threads-selecting-sheet (climi::standard-sheet-input-mixin basic-sheet) ())

(defproperty threads.shared.selections ((threads (gen-threads-count)))
    (:suite :mcclim.properties.threads)
  (with-sheets-port (port)
    (climi::port-selection-boxes port)
    (climi::port-selection-actions port)
    (with-threads-table (boxes (climi::ref-property port :selection-boxes))
      (with-threads-table (actions (climi::ref-property port :selection-actions))
        (let ((watch (threads-watch-table actions)))
          (threads-check-table
           boxes threads
           (threads-numbers
            (lambda (number)
              (climi::port-publish-selection
               port (nth number '(:primary :secondary :clipboard :local-selection
                                  a b c d e f))
               (climi::make-selection-publish (make-instance 'threads-selecting-sheet)
                                              number '(:object))))))
          (holds (null (threads-watch-overlap watch))))))))

;;; Two frames on one port, each in a process of its own

(defparameter *threads-fault-sites*
  '(:display :present :outline :command :repaint :repainted :highlight :activate))

(defun threads-run-frame (frame hook)
  (let ((sb-ext:*invoke-debugger-hook* hook))
    (handler-bind ((fault-injected #'invoke-debugger))
      (run-frame-top-level frame))))

(defun threads-call-with-frames (function hook)
  "Run a frame and its neighbour. Errors of the frame go to HOOK."
  (let ((clim-sys:*multiprocessing-p* t) (*fault-site* nil) (*fault-action* #'fault-signal))
    (with-threads-port (port)
      (let* ((manager (find-frame-manager :port port))
             (frame (make-application-frame 'robust-fault :frame-manager manager))
             (neighbour (make-application-frame 'robust-neighbour :frame-manager manager))
             (session (make-robust-session :port port :frame frame))
             (workers (list (threads-start "neighbour"
                                           (lambda () (run-frame-top-level neighbour)))
                            (threads-start "faulty"
                                           (lambda () (threads-run-frame frame hook))))))
        (unwind-protect
             (progn
               (unless (threads-wait (lambda ()
                                       (or (/= (length (threads-alive workers)) 2)
                                           (and (eq (frame-state frame) :enabled)
                                                (eq (frame-state neighbour) :enabled))))
                                     workers)
                 (threads-give-up (threads-alive workers)))
               (when (/= (length (threads-alive workers)) 2)
                 (threads-join workers))
               (threads-settle workers)
               (funcall function session neighbour workers))
          (threads-stop workers))))))

(defun threads-ask (frame command workers)
  "Send FRAME a command and wait until its count of answers rises."
  (let ((before (fault-answers frame)) (sheet (frame-top-level-sheet frame)))
    (queue-event sheet (make-instance 'climi::execute-command-event
                                      :sheet sheet :frame frame :command command))
    (threads-wait (lambda () (> (fault-answers frame) before)) workers)))

(defun threads-leave (frame)
  (let ((sheet (frame-top-level-sheet frame)))
    (queue-event sheet (make-instance 'climi::lambda-event
                                      :sheet sheet :thunk (lambda () (frame-exit frame))))))

(defun threads-check-isolation (site questions)
  "Hold a frame in its debugger at SITE while its neighbour answers QUESTIONS."
  (let ((held nil) (release (sb-thread:make-semaphore)))
    (threads-call-with-frames
     (lambda (session neighbour workers)
       (let ((frame (robust-frame session)) (port (robust-port session)))
         (fault-perform session
                        `(:do ,(lambda () (setf *fault-site* site))))
         (dolist (operation (rest (assoc site *fault-sites*)))
           (fault-perform session operation)
           (sheets-pump-port port))
         (holds (threads-wait (lambda () held) workers) "the place is not reached")
         (loop repeat questions
               do (holds (threads-ask neighbour '(com-neighbour-answer) workers)
                         "the other frame stops too"))
         (sb-thread:signal-semaphore release)
         (holds (threads-ask frame '(com-fault-answer) workers)
                "the frame does not go on after the debugger")
         (threads-leave frame)
         (threads-leave neighbour)
         (threads-join workers)
         (holds (null (sheets-port-faults port)))))
     (lambda (condition hook)
       (declare (ignore hook))
       (setf held condition)
       (sb-thread:wait-on-semaphore release)
       (let ((restart (or (find-restart 'climi::skip-redisplay condition)
                          (find-restart 'abort condition))))
         (invoke-restart restart))))))

(defproperty threads.frames.fault-does-not-stop-neighbour
    ((site (apply #'gen-member *threads-fault-sites*)) (questions (gen-integer-in 1 4)))
    (:suite :mcclim.properties.threads :cost :stateful)
  (threads-check-isolation site questions))

;;; Variables of an output stream

(define-application-frame threads-stream-frame ()
  ()
  (:menu-bar nil)
  (:panes (output :application :display-function nil :scroll-bars nil))
  (:layouts (default (horizontally (:width 200 :height 100) output))))

(defun threads-variable-processes (stream slot)
  "The processes that have an entry in the variable SLOT of the recording state of STREAM."
  (mapcar #'car (clim-sys/dynamic-vars::tls-table-entries
                 (clim-sys/dynamic-vars::dynamic-variable-tls-table
                  (clim-sys/dynamic-vars::slot-dvar*
                   (climi::stream-record-context stream) slot)))))

(defun threads-check-options (stream options)
  "Bind recording and drawing of STREAM to each of OPTIONS, one within the other, and
return whether this process always saw its own."
  (flet ((seen-p (record draw)
           (loop repeat 20
                 always (and (eq record (stream-recording-p stream))
                             (eq draw (stream-drawing-p stream)))
                 do (sb-thread:thread-yield))))
    (labels ((check (options record draw)
               (and (seen-p record draw)
                    (or (null options)
                        (destructuring-bind ((new-record new-draw) . rest) options
                          (with-output-recording-options (stream :record new-record
                                                                 :draw new-draw)
                            (check rest new-record new-draw))))
                    (seen-p record draw))))
      (check options t t))))

(define-generator gen-threads-options () #'listp
  (list (tuple (gen-boolean) (gen-boolean)) :min-length 1 :max-length 5))

(defproperty threads.streams.each-process-sees-its-own-state
    ((options (list (gen-threads-options) :min-length 2 :max-length 5)))
    (:suite :mcclim.properties.threads)
  (layout-call-with-frame
   (make-application-frame 'threads-stream-frame)
   (lambda (frame)
     (let ((stream (find-pane-named frame 'output)))
       (holds (every (lambda (values) (eq t (first values)))
                     (apply #'threads-run
                            (loop for mine in options
                                  collect (let ((mine mine))
                                            (lambda ()
                                              (threads-check-options stream mine)))))))
       (holds (threads-check-options stream (first options)))))))

(defproperty threads.streams.ended-processes-are-forgotten
    ((rounds (gen-integer-in 1 6)))
    (:suite :mcclim.properties.threads)
  (layout-call-with-frame
   (make-application-frame 'threads-stream-frame)
   (lambda (frame)
     (let ((stream (find-pane-named frame 'output))
           (processes '()))
       (stream-recording-p stream)
       (dotimes (round rounds)
         (threads-run (lambda ()
                        (stream-recording-p stream)
                        (push (clim-sys:current-process) processes)))
         (let ((present (threads-variable-processes stream 'climi::save-p)))
           (holds (member (first processes) present))
           (holds (member (clim-sys:current-process) present))
           (holds (null (intersection (rest processes) present)))))))))

;;; Layout

(defvar *threads-in-layout* nil
  "A function to call with a pane and :COMPOSE, :ALLOCATE or :RESIZED, or NIL.")

(defclass threads-pane (climi::sheet-leaf-mixin climi::basic-pane)
  ((size :initform 10 :accessor threads-pane-size)))

(defun threads-note-layout (pane point)
  (when *threads-in-layout*
    (funcall *threads-in-layout* pane point)))

(defmethod note-sheet-region-changed :after ((pane threads-pane) &key &allow-other-keys)
  (threads-note-layout pane :resized))

(defmethod compose-space ((pane threads-pane) &key width height)
  (declare (ignore width height))
  (let ((size (threads-pane-size pane)))
    (threads-note-layout pane :compose)
    (make-space-requirement :width size :min-width size :max-width +fill+
                            :height 20 :min-height 20 :max-height 20)))

(defmethod allocate-space ((pane threads-pane) width height)
  (declare (ignore width height))
  (threads-note-layout pane :allocate))

(define-application-frame threads-layout-frame () ()
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (left (make-pane 'threads-pane :name 'left))
          (right (make-pane 'threads-pane :name 'right)))
  (:layouts (default (horizontally () (1/2 left) (1/2 right))))
  (:geometry :width 100 :height 20))

(defun threads-ask-layout (frame name size)
  (let ((pane (find-pane-named frame name)))
    (setf (threads-pane-size pane) size)
    (change-space-requirements pane)))

(defun threads-geometry (frame)
  (cons (multiple-value-list (bounding-rectangle-size (frame-top-level-sheet frame)))
        (loop for name in '(left right)
              collect (layout-rectangle (find-pane-named frame name)))))

(defun threads-new-geometry (sizes resize)
  "The geometry of a new frame whose panes have SIZES."
  (layout-call-with-frame
   (make-application-frame 'threads-layout-frame :resize-frame resize)
   (lambda (frame)
     (loop for name in '(left right)
           for size in sizes
           do (threads-ask-layout frame name size))
     (threads-geometry frame))))

(defproperty threads.layout.ends-if-each-asks-for-another ((asks (gen-integer-in 0 40)))
    (:suite :mcclim.properties.threads)
  (layout-call-with-frame
   (make-application-frame 'threads-layout-frame)
   (lambda (frame)
     (let ((layouts 0) (warnings 0) (sheet (frame-top-level-sheet frame)))
       (handler-bind ((warning (lambda (condition)
                                 (when (search "asks for another" (princ-to-string condition))
                                   (incf warnings)
                                   (muffle-warning condition)))))
         (let ((*threads-in-layout*
                 (lambda (pane point)
                   (when (and (eq point :allocate) (eq (pane-name pane) 'left))
                     (incf layouts)
                     (when (<= layouts asks)
                       (threads-ask-layout frame 'right (+ 20 layouts)))))))
           (threads-ask-layout frame 'left 60)))
       (let ((most climi::*most-layouts-within-layouts*))
         (holds (= layouts (1+ (min asks most))))
         (holds (= warnings (if (< most asks) 1 0))))
       (holds (null (climi::layout-process sheet)))
       (threads-ask-layout frame 'right 70)
       (holds (equal (threads-geometry frame) (threads-new-geometry '(60 70) nil)))))))

(defproperty threads.layout.who-leaves-a-note-reads-the-old-size ()
    (:suite :mcclim.properties.threads)
  (layout-call-with-frame
   (make-application-frame 'threads-layout-frame)
   (lambda (frame)
     (flet ((width (name)
              (bounding-rectangle-width (find-pane-named frame name))))
       (let* ((seen '())
              (told nil)
              (*threads-in-layout*
                (lambda (pane point)
                  (when (and (eq point :resized) (eq (pane-name pane) 'right))
                    (setf told (width 'right)))
                  (when (and (null seen) (eq point :allocate) (eq (pane-name pane) 'left))
                    (setf seen (list (width 'right)))
                    (push (first (first (threads-run
                                         (lambda ()
                                           (threads-ask-layout frame 'right 70)
                                           (width 'right)))))
                          seen)))))
         (threads-ask-layout frame 'left 80)
         (holds (equal seen '(50 50)))
         (holds (eql told 70))
         (holds (= 70 (width 'right))))))))

(define-generator gen-threads-layouts ()
    (lambda (value)
      (and (consp value)
           (every (lambda (step)
                    (typep step '(cons (member left right)
                                  (cons (integer 0 200)
                                   (cons (member left right)
                                    (cons (member :compose :allocate)
                                     (cons (member left right)
                                      (cons (integer 0 200)
                                       (cons (member :worker :same :throw) null)))))))))
                  value)))
  (generator
   (list (tuple (gen-member 'left 'right) (gen-integer-in 0 200)
                (gen-member 'left 'right) (gen-member :compose :allocate)
                (gen-member 'left 'right) (gen-integer-in 0 200)
                (gen-member :worker :same :throw))
         :min-length 1 :max-length 4)))

(defun threads-lay-out (frame step)
  "Change a pane. While the layout is at a certain place, change a pane again, in another
thread or in this one, or throw out of the layout afterwards."
  (destructuring-bind (first first-size place point second second-size how) step
    (let* ((asked nil)
           (*threads-in-layout*
             (lambda (pane at)
               (when (and (not asked) (eq at point) (eq (pane-name pane) place))
                 (setf asked t)
                 (if (eq how :same)
                     (threads-ask-layout frame second second-size)
                     (let ((workers
                             (list (threads-start
                                    "worker"
                                    (lambda ()
                                      (threads-ask-layout frame second second-size))))))
                       (with-threads-ended (workers)
                         (threads-join workers))
                       (when (eq how :throw)
                         (throw 'layout nil))))))))
      (catch 'layout
        (threads-ask-layout frame first first-size))
      (when (and asked (eq how :throw))
        (relayout-frame frame)))))

(defproperty threads.layout.nothing-asked-is-lost
    ((steps (gen-threads-layouts)) (resize (gen-boolean)))
    (:suite :mcclim.properties.threads)
  (let ((frame (make-application-frame 'threads-layout-frame :resize-frame resize)))
    (layout-call-with-frame
     frame
     (lambda (frame)
       (dolist (step steps)
         (classify (first (last step)))
         (threads-lay-out frame step)
         (let ((geometry (threads-geometry frame))
               (expected (threads-new-geometry
                          (loop for name in '(left right)
                                collect (threads-pane-size (find-pane-named frame name)))
                          resize)))
           (holds (equal expected geometry)
                  "~S, but a new frame gives ~S" geometry expected)))))))
