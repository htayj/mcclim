(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.timers
  :in :mcclim.ledger)

(defvar *timed-updates*)

(define-application-frame timed-browser ()
  ((timer :initform nil :accessor browser-timer)
   (delay :initform 1/100 :accessor browser-delay))
  (:menu-bar nil)
  (:panes (processes :application :scroll-bars nil))
  (:layouts (default processes)))

(defmethod read-frame-command :around ((frame timed-browser) &key)
  (unwind-protect
       (progn
         (setf (browser-timer frame)
               (clime:make-command-timer frame '(com-update-browser)
                                         :delay (browser-delay frame)))
         (call-next-method))
    (clime:delete-timer (browser-timer frame))))

(define-timed-browser-command (com-update-browser) ()
  (push (list *application-frame* (clim-sys:current-process)) *timed-updates*)
  (when (= 4 (length *timed-updates*))
    (frame-exit *application-frame*)))

(test ledger.timers.process-browser
  "The process browser of Franz makes a timer for each command that it reads and deletes it
afterwards."
  (with-ledger-frame (frame 'timed-browser)
    (let ((*timed-updates* '()))
      (sb-ext:with-timeout 10 (run-frame-top-level frame))
      (is (equal (make-list 4 :initial-element (list frame (clim-sys:current-process)))
                 *timed-updates*)))))

(define-application-frame timed-clock () ()
  (:menu-bar nil)
  (:panes (clock :application :scroll-bars nil))
  (:layouts (default clock)))

(define-timed-clock-command (com-timed-count) ((most 'integer) (timer t))
  (push :count *timed-updates*)
  (when (= most (length *timed-updates*))
    (clime:delete-timer (first timer))))

(define-timed-clock-command (com-end-clock) ()
  (frame-exit *application-frame*))

(test ledger.timers.repeated-command
  "It comes again after each interval until its timer is deleted, also from inside of itself."
  (with-ledger-frame (frame 'timed-clock)
    (let ((*timed-updates* '()) (timer (list nil)))
      (setf (first timer) (clime:make-command-timer frame `(com-timed-count 3 ,timer)
                                                    :interval 1/100))
      (clime:make-command-timer frame '(com-end-clock) :delay 1/2)
      (sb-ext:with-timeout 10 (run-frame-top-level frame))
      (is (equal '(:count :count :count) *timed-updates*)))))

(test ledger.timers.wrong-arguments
  (with-ledger-frame (frame 'timed-clock)
    (signals type-error (clime:make-command-timer frame 'com-end-clock))
    (signals type-error (clime:make-command-timer frame '(com-end-clock) :delay -1))
    (signals type-error (clime:make-command-timer frame '(com-end-clock) :interval -1))))

(defun wait-until (predicate)
  (clim-sys:process-wait-with-timeout "test" 10 predicate))

(test ledger.timers.functions
  "A timer calls its function with itself in a process that ends when no timer is left."
  (let* ((calls '())
         (once (climi::add-timer
                (climi::make-timer :delay 1/100
                                   :function (lambda (timer)
                                               (push (list timer (clim-sys:current-process))
                                                     calls)))))
         (count 0)
         (often (climi::add-timer
                 (climi::make-timer :interval 1/100
                                    :function (lambda (timer)
                                                (when (= 3 (incf count))
                                                  (clime:delete-timer timer))))))
         (never (climi::add-timer
                 (climi::make-timer :delay 1/50 :function (lambda (timer)
                                                            (declare (ignore timer))
                                                            (incf count 100))))))
    (clime:delete-timer never)
    (is-true (wait-until (lambda () (and calls (= 3 count) (null climi::*timer-process*)))))
    (is (= 3 count))
    (is (eq once (first (first calls))))
    (is (not (eq (clim-sys:current-process) (second (first calls)))))
    (is (null (climi::timer-firing often)))
    (climi::add-timer once)
    (is-true (wait-until (lambda () (= 2 (length calls)))))))
