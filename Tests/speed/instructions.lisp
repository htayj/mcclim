(in-package "CLIM-SPEED")

;;; The instructions that this process uses, from the counter of the processor. Linux gives it to
;;; programs if /proc/sys/kernel/perf_event_paranoid is 2 or less.

#+(and linux x86-64)
(progn
  (defconstant +perf-event-open+ 298)

  (defun open-counter ()
    "A file descriptor from which the instructions outside the kernel can be read, or NIL."
    (let ((attributes (sb-alien:make-alien (sb-alien:unsigned 64) 16)))
      (unwind-protect
           (progn
             (dotimes (index 16)
               (setf (sb-alien:deref attributes index) 0))
             (setf (sb-alien:deref attributes 0) (ash 112 32) ; hardware, and the size of this
                   (sb-alien:deref attributes 1) 1            ; instructions
                   ;; Also the threads that start later, but nothing in the kernel.
                   (sb-alien:deref attributes 5) (logior (ash 1 1) (ash 1 5) (ash 1 6)))
             (let ((descriptor (sb-alien:alien-funcall
                                (sb-alien:extern-alien
                                 "syscall" (function sb-alien:long sb-alien:long
                                                     sb-sys:system-area-pointer sb-alien:long
                                                     sb-alien:long sb-alien:long sb-alien:long))
                                +perf-event-open+ (sb-alien:alien-sap attributes) 0 -1 -1 0)))
               (unless (minusp descriptor)
                 descriptor)))
        (sb-alien:free-alien attributes))))

  (defun read-counter (descriptor)
    (let ((count (make-array 1 :element-type '(unsigned-byte 64))))
      (sb-sys:with-pinned-objects (count)
        (assert (= 8 (sb-unix:unix-read descriptor (sb-sys:vector-sap count) 8))))
      (aref count 0))))

#-(and linux x86-64)
(defun open-counter ()
  nil)

(defun start-counting-instructions ()
  "Let PROCESSOR-TIME return instructions from now on."
  (let ((counter (or (open-counter)
                     (error "This machine does not let programs count instructions"))))
    (setf (fdefinition 'processor-time) (lambda () (read-counter counter)))))

(defun count-instructions (action stream)
  "Write the least of the million instructions that a repetition takes, so without a garbage
collection. One can add a quarter, and an action of two repetitions has no median without it."
  (let ((counts (nth-value 1 (run-action action :time))))
    (write-measure stream action "instructions" (/ (reduce #'min counts) 1000000.0))))
