;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;; The clock for waits, queues and timers.
;;;

(in-package #:clim-internals)

;;; GET-INTERNAL-REAL-TIME moves with the tick of the kernel, in steps of 1 to 4 ms, so a wait that is
;;; measured with it can end too early.

(defconstant +clock-units-per-second+ 1000000000)

(declaim (type fixnum *clock-offset*))
(defvar *clock-offset* 0
  "What CLOCK-TIME adds. A test binds it to see a program that has run for days.")

(defun clock-time ()
  "The time since some moment in the past, in units of the clock. It never goes back."
  #+sbcl
  (multiple-value-bind (seconds nanoseconds)
      (sb-unix:clock-gettime sb-unix:clock-monotonic)
    (declare (type (unsigned-byte 32) seconds nanoseconds))
    (the fixnum (+ (* seconds +clock-units-per-second+) nanoseconds *clock-offset*)))
  #-sbcl
  (+ (* (get-internal-real-time)
        (/ +clock-units-per-second+ internal-time-units-per-second))
     *clock-offset*))

(defun clock-units (seconds)
  "SECONDS in units of the clock, rounded up."
  (flet ((whole-units (seconds)
           (declare (type double-float seconds))
           (values (ceiling (the (double-float -4d18 4d18)
                                 (max -4d18 (min 4d18 (* seconds 1d9))))))))
    (declare (inline whole-units))
    (typecase seconds
      (single-float (whole-units (coerce seconds 'double-float)))
      (double-float (whole-units seconds))
      (t (values (ceiling (* seconds +clock-units-per-second+)))))))

(defun clock-seconds (units)
  "UNITS of the clock in seconds, as a float that is not less."
  (declare (type fixnum units))
  (coerce (* units (/ (+ 1 1d-7) +clock-units-per-second+)) 'single-float))

(defun clock-deadline (seconds)
  "The time of the clock after SECONDS, or NIL for no limit."
  (and seconds (+ (clock-time) (clock-units seconds))))

(defun clock-seconds-until (deadline)
  "The seconds until DEADLINE, or the integer 0 if it has passed."
  (let ((units (- deadline (clock-time))))
    (if (plusp units) (clock-seconds units) 0)))
