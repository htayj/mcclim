;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2016 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; CLIM-2, Chapter 32.2 Multi-processing (using a library bordeaux-threads).
;;;

(in-package "CLIM-INTERNALS")

;;; B.2 Multi-processing
;;;
;;; Most Lisp implementations provide some form of
;;; multi-processing. CLIM provides a pset of functions that implement
;;; a uniform interface to the multi-processing functionality.

(defparameter *multiprocessing-p* bt:*supports-threads-p*
  "The value of *multiprocessing-p* is t if the current Lisp environment
supports multi-processing, otherwise it is nil.")

(defun make-process (function &rest args &key name &allow-other-keys)
    "Creates a process named name. The new process will evaluate the
function function. On systems that do not support multi-processing,
make-process will signal an error."
  (declare (ignore name))
  (apply #'bt:make-thread function args))

(defun destroy-process (process)
  "Terminates the process process. process is an object returned by
make-process. If it has ended already, this does nothing."
  (handler-bind ((error (lambda (condition)
                          (declare (ignore condition))
                          (unless (process-state process)
                            (return-from destroy-process nil)))))
    (bt:destroy-thread process)))

(defun join-process (process)
  (bt:join-thread process))

(defun current-process ()
  "Returns the currently running process, which will be the same kind
of object as would be returned by make-process. "
  (bt:current-thread))

(defun all-processes ()
  "Returns a sequence of all of the processes."
  (bt:all-threads))

(defun processp (object)
  "Returns t if object is a process, otherwise returns nil."
  (bt:threadp object))

(defun process-name (process)
  "Returns the name of the process. Platform dependent."
  (bt:thread-name process))

(defun process-state (process)
  "Returns the state of the process. Platform dependent."
  (bt:thread-alive-p process))

;;; This would require some wapper around the process primitive.
(defun process-whostate (process)
  "Returns the whostate of the process. Platform dependent."
  (declare (ignore process))
  nil)

(defun process-wait (reason predicate)
  "Causes the current process to wait until PREDICATE returns
true. REASON is a reason for waiting, usually a string. On systems
that do not support multi-processing, process-wait will loop until
predicate returns true."
  (declare (ignore reason))
  (loop for value = (funcall predicate)
        until value
        do (process-yield)
        finally (return value)))

(defun process-wait-with-timeout (reason timeout predicate)
  "Causes the current process to wait until either predicate returns
true, or the number of seconds specified by timeout has
elapsed. reason is a \"reason\" for waiting, usually a string. On
systems that do not support multi-processing,
process-wait-with-timeout will loop until predicate returns true or
the timeout has elapsed. A timeout of nil is no limit. Returns the value of
predicate, which is nil after the timeout."
  (if (null timeout)
      (process-wait reason predicate)
      (loop with end = (clock-deadline timeout)
            for value = (funcall predicate)
            until (or value (>= (clock-time) end))
            do (process-yield)
            finally (return value))))

(defun process-yield ()
  "Allows other processes to run. On systems that do not support
multi-processing, this does nothing."
  (bt:thread-yield))

(defun process-interrupt (process function)
    "Interrupts the process process and causes it to evaluate the
function function. On systems that do not support multi-processing,
this is equivalent to funcall'ing function."
  (bt:interrupt-thread process function))

;;; These functions aren't supported by bordeaux-threads and arguably
;;; shouldn't be supported by McCLIM to keep backend as portable as
;;; possible.
;;;
;;; DISABLE-PROCESS, ENABLE-PROCESS, RESTART-PROCESS,
;;; WITHOUT-SCHEDULING, ATOMIC-INCF, ATOMIC-DECF.

(defun disable-process (process)
  "Disables the process process from becoming runnable until it is
enabled again."
  (declare (ignore process))
  (error "Bordeaux-threads doesn't support DISABLE-PROCESS"))

(defun enable-process (process)
  "Allows the process process to become runnable again after it has
been disabled."
  (declare (ignore process))
  (error "Bordeaux-threads doesn't support ENABLE-PROCESS"))

(defun restart-process (process)
  "Restarts the process process by \"unwinding\" it to its initial
state, and reinvoking its top-level function."
  (declare (ignore process))
  (error "Bordeaux-threads doesn't support RESTART-PROCESS"))

(defmacro without-scheduling (&body body)
  "Evaluates body as progn does. Other processes run on: threads that share
a processor or have their own cannot be stopped. A form that must not see the
changes of another process needs a lock that both take."
  `(progn ,@body))


;;; B.3 Locks

(defun make-lock (&optional name)
  "Creates a lock whose name is name.

On systems that do not support locking, this will return a new list of
one element, nil."
  (bt:make-lock name))

(defmacro with-lock-held ((place &optional state) &body body)
  "Evaluates body with the lock named by place. place is a reference
to a lock created by make-lock.

On systems that do not support locking, with-lock-held is equivalent
to progn."
  (declare (ignore state))
  `(bt:with-lock-held (,place) ,@body))

(defun make-recursive-lock (&optional name)
  "Creates a recursive lock whose name is name.

On systems that do not support locking, this will return a new list of
one element, nil. A recursive lock differs from an ordinary lock in
that a process that already holds the recursive lock can call
with-recursive-lock-held on the same lock without blocking."
  (bt:make-recursive-lock name))

(defmacro with-recursive-lock-held ((place &optional state) &body body)
  "Evaluates body with the recursive lock named by place. place is a
reference to a recursive lock created by make-recursive-lock.

On systems that do not support locking, with-recursive-lock-held is
equivalent to progn."
  (declare (ignore state))
  `(bt:with-recursive-lock-held (,place) ,@body))

(defvar *atomic-lock* (make-recursive-lock "atomic operations"))

(defun wrapping-fixnum-add (value delta)
  (let ((range (- (1+ most-positive-fixnum) most-negative-fixnum)))
    (+ most-negative-fixnum
       (mod (- (+ value delta) most-negative-fixnum) range))))

(define-modify-macro wrapping-incf (&optional (delta 1)) wrapping-fixnum-add)

(defmacro atomic-incf (reference &optional (delta 1))
  "Increments the fixnum value referred to by reference by delta as a single,
atomic operation and returns the new value. The value wraps around at the
limits of a fixnum."
  `(with-recursive-lock-held (*atomic-lock*)
     (wrapping-incf ,reference ,delta)))

(defmacro atomic-decf (reference &optional (delta 1))
  "Decrements the fixnum value referred to by reference by delta as a single,
atomic operation and returns the new value. The value wraps around at the
limits of a fixnum."
  `(with-recursive-lock-held (*atomic-lock*)
     (wrapping-incf ,reference (- ,delta))))


;;; O.0 Conditionals
;;;
;;; These functions aren't in the CLIM specification but event queue uses them.

(defun make-condition-variable ()
  (bt:make-condition-variable))

(defun condition-wait (cv lock &optional timeout)
  ;; Some implementations have interface for condition wait with timeout, but
  ;; raise an error when this function is called. When not necessary, we provide
  ;; working variant.
  (if timeout
      (bt:condition-wait cv lock :timeout timeout)
      (bt:condition-wait cv lock)))

(defun condition-notify (cv)
  (bt:condition-notify cv))
