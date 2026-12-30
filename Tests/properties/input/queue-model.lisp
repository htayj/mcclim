(cl:in-package #:clim-properties)

;;; A port that never produces an event

(defclass input-silent-port () ())

(defmethod climi::port-force-output ((port input-silent-port))
  nil)

(defmethod process-next-event ((port input-silent-port) &key wait-function timeout)
  (cond ((and wait-function (funcall wait-function)) (values nil :wait-function))
        (timeout (values nil :timeout))
        (t (error "Waiting for an event that cannot come."))))

(defclass input-child-sheet (standard-sheet-input-mixin basic-sheet) ())
(defclass input-top-sheet (climi::top-level-sheet-mixin input-child-sheet) ())

(defmethod sheet-native-transformation ((sheet input-child-sheet))
  +identity-transformation+)

(defun input-make-queue (kind &key (port (make-instance 'input-silent-port)))
  (make-instance (ecase kind
                   (:simple 'climi::simple-queue)
                   (:concurrent 'climi::concurrent-queue))
                 :port port))

(defun gen-input-queue-kind ()
  (gen-member :simple :concurrent))

;;; Events

(defparameter *input-event-classes*
  '((:key key-press-event) (:press pointer-button-press-event)
    (:motion pointer-motion-event) (:enter pointer-enter-event)
    (:exit pointer-exit-event) (:timer timer-event)
    (:configure window-configuration-event) (:repaint window-repaint-event)))

(define-input-descriptor :event (kind sheet x y)
  (and (assoc kind *input-event-classes*)
       (typep sheet '(integer 0 2))
       (typep x '(integer 0 8))
       (typep y '(integer 0 8))))

(define-generator gen-input-event () (lambda (value) (descriptor-kind-p value :event))
  (frequency
   (4 (tuple :event (gen-member :key :press :enter :exit :timer) (gen-integer-in 0 2)
             (gen-integer-in 0 8) (gen-integer-in 0 8)))
   (4 (tuple :event (gen-member :motion :repaint) (gen-integer-in 0 2)
             (gen-integer-in 0 8) (gen-integer-in 0 8)))
   (1 (tuple :event :configure (gen-integer-in 0 2)
             (gen-integer-in 0 8) (gen-integer-in 0 8)))))

(define-input-descriptor :append (event) (descriptor-kind-p event :event))
(define-input-descriptor :prepend (event) (descriptor-kind-p event :event))
(define-input-descriptor :queue (operation)
  (member operation '(:read :read-no-hang :peek :listen :drain)))
(define-input-descriptor :peek-if (kind) (assoc kind *input-event-classes*))

(define-generator gen-input-queue-operation ()
    (lambda (value) (descriptor-kind-p value :append :prepend :queue :peek-if))
  (frequency
   (12 (tuple :append (gen-input-event)))
   (2 (tuple :prepend (gen-input-event)))
   (4 (tuple :queue (gen-member :read :read-no-hang :peek :listen)))
   (1 (tuple :queue :drain))
   (2 (tuple :peek-if (apply #'gen-member (mapcar #'first *input-event-classes*))))))

(defun input-make-sheets ()
  (vector (make-instance 'input-top-sheet) (make-instance 'input-top-sheet)
          (make-instance 'input-child-sheet)))

(defun input-make-event (kind sheet x y)
  (let ((class (second (assoc kind *input-event-classes*))))
    (ecase kind
      ((:key) (make-instance class :sheet sheet :key-name :|a| :key-character #\a))
      ((:press) (make-instance class :sheet sheet :pointer nil :x x :y y
                                     :button +pointer-left-button+))
      ((:motion :enter :exit) (make-instance class :sheet sheet :pointer nil :x x :y y))
      ((:timer) (make-instance class :sheet sheet :qualifier :tick))
      ((:configure :repaint)
       (make-instance class :sheet sheet
                            :region (make-rectangle* x y (+ x 3) (+ y 2)))))))

;;; The model: a list of entries. An entry that stands for several repaint
;;; events knows their corners instead of the event object.

(defstruct (input-entry (:copier nil))
  kind sheet event timestamp (corners '()))

(defun input-entry-for (descriptor sheets)
  (destructuring-bind (kind index x y) (rest descriptor)
    (let* ((sheet (aref sheets index))
           (event (input-make-event kind sheet x y)))
      (make-input-entry :kind kind :sheet sheet :event event
                        :timestamp (event-timestamp event) :corners (list (list x y))))))

(defun input-same-source (entry)
  (lambda (other)
    (and (eq (input-entry-kind other) (input-entry-kind entry))
         (eq (input-entry-sheet other) (input-entry-sheet entry)))))

(defun input-model-append (entries entry)
  "Append ENTRY under the three compression rules."
  (let* ((older (remove-if-not (input-same-source entry) entries))
         (others (remove-if (input-same-source entry) entries)))
    (case (input-entry-kind entry)
      (:motion (append others (list entry)))
      (:configure (cons entry others))
      (:repaint
       (when older
         (setf (input-entry-event entry) nil
               (input-entry-corners entry)
               (append (input-entry-corners entry)
                       (alexandria:mappend #'input-entry-corners older))))
       (append others (list entry)))
      (t (append entries (list entry))))))

(defun input-corners-cover-p (corners x y)
  (some (lambda (corner)
          (destructuring-bind (left top) corner
            (and (< left x (+ left 3)) (< top y (+ top 2)))))
        corners))

(defun input-region-covers-p (region corners)
  (loop for x from 1/2 below 12
        always (loop for y from 1/2 below 12
                     always (eq (and (region-contains-position-p region x y) t)
                                (and (input-corners-cover-p corners x y) t)))))

(defun input-entry-denotes-p (entry event)
  (cond ((null entry) (null event))
        ((null event) nil)
        ((input-entry-event entry) (eq event (input-entry-event entry)))
        (t (and (typep event 'window-repaint-event)
                (eq (event-sheet event) (input-entry-sheet entry))
                (= (event-timestamp event) (input-entry-timestamp entry))
                (input-region-covers-p (window-event-native-region event)
                                       (input-entry-corners entry))))))

(defun input-entries-denote-p (entries events)
  (and (= (length entries) (length events))
       (every #'input-entry-denotes-p entries events)))

(defun input-queue-events (queue)
  (copy-list (climi::queue-head queue)))

(defun input-event-of-kind-p (kind)
  (lambda (event)
    (typep event (second (assoc kind *input-event-classes*)))))

(defun input-entry-of-kind-p (kind)
  (lambda (entry)
    (subtypep (second (assoc (input-entry-kind entry) *input-event-classes*))
              (second (assoc kind *input-event-classes*)))))

(defun input-queue-step (queue entries operation)
  "Do a reading operation, compare its result and return the entries left."
  (ecase operation
    ((:read :read-no-hang)
     (holds (input-entry-denotes-p (first entries)
                                   (if (and entries (eq operation :read))
                                       (climi::queue-read queue)
                                       (climi::queue-read-no-hang queue))))
     (rest entries))
    (:peek
     (holds (input-entry-denotes-p (first entries) (climi::queue-peek queue)))
     entries)
    (:listen
     (holds (eq (and (climi::queue-listen-or-wait queue 0 nil) t) (and entries t)))
     entries)
    (:drain
     (holds (input-entries-denote-p entries (climi::queue-drain queue)))
     '())))

(defproperty input.queue.matches-model
    ((kind (gen-input-queue-kind))
     (operations (list (gen-input-queue-operation))))
    (:suite :mcclim.properties.input :cost :stateful)
  (let ((queue (input-make-queue kind))
        (sheets (input-make-sheets))
        (entries '()))
    (loop for (operation argument) in operations
          do (ecase operation
               (:append
                (let ((entry (input-entry-for argument sheets)))
                  (climi::queue-append queue (input-entry-event entry))
                  (setf entries (input-model-append entries entry))
                  (when (and (eq (input-entry-kind entry) :repaint)
                             (null (input-entry-event entry)))
                    (classify :merged-repaint))))
               (:prepend
                (let ((entry (input-entry-for argument sheets)))
                  (climi::queue-prepend queue (input-entry-event entry))
                  (push entry entries)))
               (:queue (setf entries (input-queue-step queue entries argument)))
               (:peek-if
                (holds (input-entry-denotes-p
                        (find-if (input-entry-of-kind-p argument) entries)
                        (climi::queue-peek-if (input-event-of-kind-p argument) queue)))))
             (holds (input-entries-denote-p entries (input-queue-events queue))
                    "after ~S" (list operation argument)))))

;;; Cells that have left a queue

(defun input-queue-cells (queue)
  (append (loop for cell on (climi::queue-head queue) collect cell)
          (loop for cell on (climi::schedule-queue queue) collect cell)))

(define-generator gen-input-cell-operation ()
    (lambda (value) (descriptor-kind-p value :append :prepend :queue :peek-if :schedule))
  (frequency
   (8 (gen-input-queue-operation))
   (2 (tuple :schedule (gen-member 0 1000)))))

(define-input-descriptor :schedule (delay) (member delay '(0 1000)))

(defproperty input.queue.taken-cells-lead-nowhere
    ((kind (gen-input-queue-kind))
     (operations (list (gen-input-cell-operation))))
    (:suite :mcclim.properties.input :cost :stateful)
  "No later event can be reached from a cell that has left the queue or the schedule. An old
generation of the garbage collector would keep all of them. QUEUE-DRAIN returns the cells to its caller."
  (let ((queue (input-make-queue kind))
        (sheets (input-make-sheets)))
    (loop for (operation argument) in operations
          for cells = (input-queue-cells queue)
          do (ecase operation
               (:append (climi::queue-append
                         queue (input-entry-event (input-entry-for argument sheets))))
               (:prepend (climi::queue-prepend
                          queue (input-entry-event (input-entry-for argument sheets))))
               (:schedule (climi::queue-schedule
                           queue (input-make-event :timer (aref sheets 0) 0 0) argument))
               (:queue (ecase argument
                         ((:read :read-no-hang) (climi::queue-read-no-hang queue))
                         (:peek (climi::queue-peek queue))
                         (:listen (climi::queue-listen queue))
                         (:drain (climi::queue-read-no-hang queue)
                          (setf cells '())
                          (climi::queue-drain queue))))
               (:peek-if (climi::queue-peek-discarding (input-event-of-kind-p argument) queue)))
             (let ((taken (set-difference cells (input-queue-cells queue))))
               (when taken
                 (classify operation))
               (holds (every (lambda (cell) (null (rest cell))) taken)
                      "after ~S" (list operation argument)))
             (holds (eq (climi::queue-tail queue) (last (climi::queue-head queue)))))))

(define-regression input.queue.taken-cells-lead-nowhere.read
  input.queue.taken-cells-lead-nowhere :simple
  ((:append (:event :key 0 0 0)) (:append (:event :key 0 0 0)) (:queue :read)))

(define-regression input.queue.taken-cells-lead-nowhere.timer
  input.queue.taken-cells-lead-nowhere :concurrent
  ((:schedule 0) (:schedule 1000) (:queue :peek)))

(define-regression input.queue.taken-cells-lead-nowhere.motion
  input.queue.taken-cells-lead-nowhere :simple
  ((:append (:event :motion 0 0 0)) (:append (:event :key 0 0 0)) (:append (:event :motion 0 1 1))))

(define-regression input.queue.taken-cells-lead-nowhere.repaint
  input.queue.taken-cells-lead-nowhere :simple
  ((:append (:event :repaint 0 0 0)) (:append (:event :key 0 0 0)) (:append (:event :repaint 0 1 1))))

(defproperty input.queue.a-predicate-may-read-the-queue
    ((kind (gen-input-queue-kind)) (count (gen-integer-in 1 6)))
    (:suite :mcclim.properties.input)
  "QUEUE-PEEK-IF goes on after an event that the predicate has read."
  (let* ((queue (input-make-queue kind))
         (events (loop repeat count
                       collect (input-make-event :key (aref (input-make-sheets) 0) 0 0))))
    (dolist (event events)
      (climi::queue-append queue event))
    (holds (eq (climi::queue-peek-if (lambda (event)
                                       (climi::queue-read-no-hang queue)
                                       (eq event (alexandria:lastcar events)))
                                     queue)
               (alexandria:lastcar events)))))

(define-regression input.queue.a-predicate-may-read-the-queue.simple
  input.queue.a-predicate-may-read-the-queue :simple 3)

(defproperty input.queue.a-predicate-is-not-asked-about-read-events
    ((waiting (gen-integer-in 0 12))
     (reads (list (gen-integer-in 0 4) :max-length 12)))
    (:suite :mcclim.properties.input)
  "If the predicate of QUEUE-PEEK-IF reads events, the simple queue asks it next about the first
event that is left after the one that it was asked about."
  (let* ((queue (input-make-queue :simple))
         (sheet (aref (input-make-sheets) 0))
         (events (loop repeat waiting collect (input-make-event :key sheet 0 0)))
         (left (copy-list events))
         (last-asked nil)
         (counts reads))
    (dolist (event events)
      (climi::queue-append queue event))
    (holds (null (climi::queue-peek-if
                  (lambda (event)
                    (let ((place (position last-asked left)))
                      (holds (eq event (nth (if place (1+ place) 0) left))))
                    (loop repeat (or (pop counts) 0)
                          do (holds (eq (pop left) (climi::queue-read-no-hang queue))))
                    (setf last-asked event)
                    nil)
                  queue)))
    (holds (equal left (input-queue-events queue)))
    (holds (null (rest (member last-asked left))))))

(define-regression input.queue.a-predicate-is-not-asked-about-read-events.several
  input.queue.a-predicate-is-not-asked-about-read-events 5 (0 3 0))

(define-regression input.queue.a-predicate-is-not-asked-about-read-events.all
  input.queue.a-predicate-is-not-asked-about-read-events 3 (4))

(defun input-plain-motion-p (event)
  (and (typep event 'pointer-motion-event)
       (not (typep event 'pointer-boundary-event))))

(defproperty input.queue.appended-events-keep-their-order
    ((kind (gen-input-queue-kind)) (events (list (gen-input-event))))
    (:suite :mcclim.properties.input :cost :stateful)
  (let* ((queue (input-make-queue kind))
         (sheets (input-make-sheets))
         (sent (loop for descriptor in events
                     collect (input-entry-event (input-entry-for descriptor sheets)))))
    (dolist (event sent)
      (climi::queue-append queue event))
    (let ((received (loop for event = (climi::queue-read-no-hang queue)
                          while event collect event)))
      (flet ((incompressible (events)
               (remove-if (lambda (event)
                            (or (input-plain-motion-p event)
                                (typep event '(or window-configuration-event
                                               window-repaint-event))))
                          events)))
        (holds (equal (incompressible received) (incompressible sent))))
      (holds (= (count-if #'input-plain-motion-p received)
                (length (remove-duplicates
                         (mapcar #'event-sheet
                                 (remove-if-not #'input-plain-motion-p sent))))))
      (let ((repaint (position-if (input-event-of-kind-p :repaint) received))
            (configure (position-if (input-event-of-kind-p :configure) received
                                    :from-end t)))
        (holds (or (null repaint) (null configure) (< configure repaint)))))))

(defproperty input.queue.listen-tells-whether-events-are-queued
    ((kind (gen-input-queue-kind)) (events (list (gen-input-event) :max-length 3)))
    (:suite :mcclim.properties.input)
  (let ((queue (input-make-queue kind))
        (sheets (input-make-sheets)))
    (dolist (descriptor events)
      (climi::queue-append queue (input-entry-event (input-entry-for descriptor sheets))))
    (holds (eq (and (climi::queue-listen queue) t) (and events t)))))

(defproperty input.queue.child-configuration-events-are-kept
    ((kind (gen-input-queue-kind)))
    (:suite :mcclim.properties.input)
  (let ((queue (input-make-queue kind))
        (event (input-make-event :configure (make-instance 'input-child-sheet) 0 0)))
    (climi::queue-append queue event)
    (holds (eq (climi::queue-read-no-hang queue) event))))

(defproperty input.queue.events-remain-readable-without-a-port
    ((kind (gen-input-queue-kind)) (operation (gen-member :read :read-no-hang :peek)))
    (:suite :mcclim.properties.input)
  (let* ((queue (input-make-queue kind))
         (entry (input-entry-for '(:event :key 2 0 0) (input-make-sheets))))
    (climi::queue-append queue (input-entry-event entry))
    (setf (climi::queue-port queue) nil)
    (input-queue-step queue (list entry) operation)))

(defproperty input.queue.typed-peek-discards-other-events
    ((before (gen-integer-in 0 3)))
    (:suite :mcclim.properties.input)
  (let* ((sheet (make-instance 'input-child-sheet))
         (press (input-make-event :press sheet 0 0)))
    (setf (climi::queue-port (sheet-event-queue sheet)) (make-instance 'input-silent-port))
    (loop repeat before do (queue-event sheet (input-make-event :key sheet 0 0)))
    (queue-event sheet press)
    (holds (eq (event-peek sheet 'pointer-button-press-event) press))
    (holds (eq (event-read sheet) press))))

;;; Timer events

(defproperty input.queue.schedule-is-ordered-by-time
    ((kind (gen-input-queue-kind)) (delays (list (gen-integer-in 1 1000))))
    (:suite :mcclim.properties.input)
  (let ((queue (input-make-queue kind)))
    (dolist (delay delays)
      (climi::queue-schedule queue delay (* 100 delay)))
    (holds (equal (mapcar #'climi::schedule-entry-event (climi::schedule-queue queue))
                  (sort (copy-list delays) #'<)))
    (holds (null (climi::queue-read-no-hang queue)))))

(defproperty input.queue.overdue-events-are-released-together
    ((kind (gen-input-queue-kind)) (count (gen-integer-in 0 5)))
    (:suite :mcclim.properties.input)
  (let ((queue (input-make-queue kind)))
    (loop for index from 0 below count
          do (climi::queue-schedule queue index 0))
    (holds (equal (climi::queue-drain queue)
                  (loop for index from 0 below count collect index)))))

;;; A program can run for months. Its clock is as exact as on the first day then.

(defun input-exact-time ()
  "What CLOCK-TIME has to be, in nanoseconds."
  (multiple-value-bind (seconds nanoseconds) (sb-unix:clock-gettime sb-unix:clock-monotonic)
    (+ (* seconds (expt 10 9)) nanoseconds climi::*clock-offset*)))

(defmacro with-input-clock-after ((days) &body body)
  `(let ((climi::*clock-offset* (* ,days 24 60 60 (expt 10 9)))) ,@body))

(defproperty input.queue.timers-are-exact-at-any-age
    ((kind (gen-input-queue-kind)) (days (gen-integer-in 0 1000)) (delay (gen-integer-in 0 1000)))
    (:suite :mcclim.properties.input)
  (with-input-clock-after (days)
    (let* ((queue (input-make-queue kind))
           (start (input-exact-time)))
      (climi::queue-schedule queue :timer (/ delay 1000))
      (let ((due (- (climi::event-schedule-time queue) (* delay (expt 10 6)))))
        (holds (<= start due) "~F ms too early" (/ (- start due) 1000000))
        (holds (<= due (input-exact-time)) "~F ms too late"
               (/ (- due (input-exact-time)) 1000000))))))

(defproperty input.waits-do-not-end-early
    ((how (gen-member :queue :timer :process-wait :decay-loop)) (days (gen-integer-in 0 1000))
     (delay (gen-integer-in 0 40)))
    (:suite :mcclim.properties.input :cost :heavy)
  (classify how)
  (with-input-clock-after (days)
    (let ((queue (input-make-queue :concurrent)) (seconds (/ delay 1000))
          (start (input-exact-time)))
      (ecase how
        (:queue (holds (equal (multiple-value-list (climi::queue-read-or-wait queue seconds nil))
                              '(nil :timeout))))
        (:timer (climi::queue-schedule queue :timer seconds)
         (holds (eq (climi::queue-read queue) :timer)))
        (:process-wait (holds (null (clim-sys:process-wait-with-timeout
                                     "a wait" seconds (constantly nil)))))
        (:decay-loop (climi::with-timeout-decay-loop (rest seconds)
                       (when (zerop rest) (return))
                       (sleep rest))))
      (let ((elapsed (/ (- (input-exact-time) start) 1000000)))
        (holds (<= delay elapsed) "~F ms instead of ~D" elapsed delay)
        (holds (< elapsed (+ delay 5000)) "~F ms instead of ~D" elapsed delay)))))

(define-regression input.queue.timers-are-exact-at-any-age.first-day
  input.queue.timers-are-exact-at-any-age :concurrent 0 10)

(define-regression input.queue.timers-are-exact-at-any-age.ten-days
  input.queue.timers-are-exact-at-any-age :simple 10 10)

(define-regression input.waits-do-not-end-early.queue-after-ten-days
  input.waits-do-not-end-early :queue 10 7)

(define-regression input.waits-do-not-end-early.timer-after-ten-days
  input.waits-do-not-end-early :timer 10 7)

(defproperty input.events.default-timestamps-increase
    ((timestamps (list (gen-integer-in -1 100))))
    (:suite :mcclim.properties.input)
  (let ((climi::*last-timestamp* 0)
        (latest 0))
    (dolist (timestamp timestamps)
      (cond ((minusp timestamp)
             (let ((given (event-timestamp (make-instance 'timer-event :sheet nil))))
               (holds (> given latest))
               (setf latest given)))
            (t
             (holds (= timestamp (event-timestamp (make-instance 'timer-event :sheet nil
                                                                 :timestamp timestamp))))
             (setf latest (max latest timestamp)))))))
