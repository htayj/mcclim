(in-package #:mcclim-sdl2)

;;; This variable is bound in the context of event processing so it is
;;; possible to reference the port making it a requiered argument for
;;; clim-agnostic handlers.
(defvar *sdl2-port*)

;;; SDL2 is always expecting to run in a single thread. Moreover a process may
;;; have only a one context. Ergo SDL2 thread is a synchronized singleton.

(defclass sdl2-port (resource-manager-mixin basic-port)
  ((main-thread
    :allocation :class
    :initform nil
    :accessor main-thread)
   (main-thread-lock
    :allocation :class
    :initform (clim-sys:make-lock "McCLIM SDL2 lock")
    :reader main-thread-lock)
   (sdl2-clients
    :allocation :class
    :initform '()
    :accessor sdl2-clients)
   (last-modifier-state
    :initform nil
    :writer (setf last-modifier-state)
    :documentation "As of the last key event or change of the focus.")
   (key-decisions
    :initform (make-hash-table)
    :reader key-decisions
    :documentation "From the scan code of a held key to :EVENT or :TEXT, what its press became.")
   (command-characters
    :initform '()
    :accessor command-characters
    :documentation "What SDL may send as text for the press before, which had a command modifier.")
   (composition-sheet
    :initform nil
    :accessor composition-sheet
    :documentation "The sheet that was told of a text that the input method has not finished.")))

(defmethod print-object ((port sdl2-port) stream)
  (print-unreadable-object (port stream :type t :identity t)
    (if (member port (sdl2-clients port))
        (format stream "(active)")
        (format stream "(inactive)"))))

;;; We use the key VERSION to allow starting multiple ports.
(defun parse-server-path (server-path)
  (destructuring-bind (type &key (version :alpha)) server-path
    `(,type :version ,version)))

(defmethod find-port-type ((port (eql :sdl2-base)))
  (values 'sdl2-port 'parse-server-path))

(defmethod initialize-instance :after ((port sdl2-port) &key server-path)
  (declare (ignore server-path))
  (clim-sys:with-lock-held ((main-thread-lock port))
    (%init-port port)
    (push port (sdl2-clients port))))

(defun clim-free-port (port)
  (map-over-grafts (lambda (g)
                     (dolist (child (sheet-children g))
                       (sheet-disown-child g child)))
                   port)
  (sdl2-free-port port :synchronize t))

(defmethod destroy-port ((port sdl2-port))
  ;; Close the SDL2 loop only after the last port is destroyed.
  (when (member port (sdl2-clients port))
    (clim-sys:with-lock-held ((main-thread-lock port))
      (unless (typep (climi::port-termination port) 'sdl2-connection-lost)
        (sdl2-free-port port :synchronize t))
      (alx:removef (sdl2-clients port) port)
      (when (null (sdl2-clients port))
        (%quit-port port))))
  port)

(defmethod restart-port ((port sdl2-port))
  (clim-sys:with-lock-held ((main-thread-lock port))
    (clim-free-port port))
  port)

(define-condition sdl2-clim () ())
(define-condition sdl2-error (sdl2-clim simple-error) ())
(define-condition sdl2-exit-port (sdl2-clim) ())

(defun call-with-port (function)
  "Call FUNCTION with a port for *SDL2-PORT*. Without a thread for SDL2, a request runs outside
the event processing. One port then stands for all, as in the loop."
  (if (boundp '*sdl2-port*)
      (funcall function)
      (let ((*sdl2-port* (alx:lastcar (sdl2-clients (sb-mop:class-prototype
                                                     (find-class 'sdl2-port))))))
        (funcall function))))

(defun maybe-funcall (fn)
  (and fn (funcall fn)))

(defun seconds-now ()
  (multiple-value-bind (seconds nanoseconds)
      (sb-unix:clock-gettime sb-unix:clock-monotonic)
    (+ seconds (/ nanoseconds 1000000000))))

(defun milliseconds-until (deadline)
  "What SDL2 takes as a timeout, a non-negative int."
  (alx:clamp (ceiling (* 1000 (- deadline (seconds-now)))) 0 (1- (expt 2 31))))

(defmethod climi::port-processes ((port sdl2-port))
  (alx:when-let ((process (main-thread port)))
    (list* process (call-next-method))))

(defun handle-next-sdl2-event (port &key wait-function timeout)
  (let ((*sdl2-port* port)
        (deadline (and timeout (+ (seconds-now) (rational timeout)))))
    (loop (multiple-value-bind (result reason)
              (%next-sdl2 wait-function (and deadline (milliseconds-until deadline)))
            (cond ((eventp result)
                   (alx:when-let ((port (port (event-sheet result))))
                     (distribute-event port result))
                   (return-from handle-next-sdl2-event
                     (values t reason)))
                  ((or (eq reason :wait-function)
                       (and (eq reason :timeout)
                            (or (null deadline) (>= (seconds-now) deadline))))
                   (return-from handle-next-sdl2-event
                     (values result reason)))
                  ((member reason '(:clim-sdl2-exit-port :clim-sdl2-connection-lost))
                   (return-from handle-next-sdl2-event
                     (values result reason))))))))

(defmethod process-next-event ((port sdl2-port) &key wait-function timeout)
  (handle-next-sdl2-event port :wait-function wait-function :timeout timeout))

;;; SDL is started either in a thread-safe loop or in a single thread. In the
;;; latter case it is the user responsibility to call PROCESS-NEXT-EVENT
;;; (indirectly handled by higher level interfaces).

(defun %init-port (port)
  (log:info "Starting the port ~s." port)
  (when (and *connection-lost-p* (main-thread port))
    (sb-thread:join-thread (main-thread port) :default nil))
  (if *multiprocessing-p*
      (unless (main-thread port)
        (setf (main-thread port)
              (clim-sys:make-process (alx:curry #'%loop-port port)))
        (clim-sys:with-lock-held (*initialized-lock*)
          (loop until *initialized-p*
                do (clim-sys:condition-wait *initialized-cv* *initialized-lock*))))
      (%init-sdl2)))

(defun %quit-port (port)
  (log:info "Stopping the port ~s." port)
  (if *multiprocessing-p*
      (%quit-loop port)
      (%quit-sdl2)))

(defun %quit-loop (port)
  (alx:when-let ((main (main-thread port)))
    (when (bt:thread-alive-p main)
      (sdl2-exit-port :synchronize t)
      (unless (eql main (bt:current-thread))
        (bt:join-thread main)))
    (setf (main-thread port) nil)))

(defvar *ignore-loop-errors* nil)

(defun %loop-port (port)
  (float-features:with-float-traps-masked t
    (%init-sdl2)
    (unwind-protect
         (let ((exit-port nil))
           (handler-bind ((sdl2-exit-port
                            (lambda (c)
                              (declare (ignore c))
                              ;; We don't return from the function eagerly
                              ;; because PROCESS-NEXT-EVENT may still have
                              ;; something to finish.
                              (setf exit-port t)))
                          (error
                            (lambda (c)
                              (when *ignore-loop-errors*
                                (log:error "Ignoring the error ~a" c)
                                (invoke-restart (find-restart 'ignore c))))))
             (log:info "SDL2 loop started.")
             (loop
               (when exit-port
                 (return-from %loop-port))
               ;; All ports share this loop, and PORT may be destroyed before the others.
               (with-simple-restart (ignore "Ignore error and continue.")
                 (handle-next-sdl2-event port)))))
      (log:info "SDL2 loop stopped.")
      (unless *process-exits-p*
        (%quit-sdl2))
      (setf (main-thread port) nil))))

;;; When the process exits, SBCL terminates the other threads wherever they
;;; are. SDL2 calls Xlib, which is left in a broken state when a thread is
;;; terminated inside it, and SDL_Quit then waits forever. So the loop is stopped
;;; between two events, and SDL2 is left to the end of the process. A thread that
;;; still makes a request, also while it is terminated, gets NIL.
(defun stop-loop-at-exit ()
  (let ((thread *initialized-p*))
    (setf *process-exits-p* t)
    (when (and *multiprocessing-p*
               thread
               (bt:thread-alive-p thread)
               (not (eq thread (bt:current-thread))))
      (sdl2-exit-port)
      (sb-thread:join-thread thread :timeout 10 :default nil))))

(pushnew 'stop-loop-at-exit sb-ext:*exit-hooks*)


;;; User-requested exit - this event is usually signaled when the last window
;;; is closed (in addition to windowevent/close), but may be also prompted by
;;; the window manager or an interrupt. The application may ignore it.
(defvar *quit-stops-the-port-p* nil)
(define-sdl2-handler (event :quit) ()
  (log:info "Quit requested... ~a"
            (if *quit-stops-the-port-p* "signaling" "ignoring"))
  (when *quit-stops-the-port-p*
    (signal 'sdl2-exit-port)))

(define-sdl2-request sdl2-exit-port ()
  (signal 'sdl2-exit-port))

(define-sdl2-request sdl2-connection-lost ()
  (let ((condition (make-condition 'sdl2-connection-lost)))
    (dolist (port (sdl2-clients *sdl2-port*))
      (climi::port-terminated port condition)))
  (signal 'sdl2-exit-port))

(defmethod climi::port-connection-lost-p ((port sdl2-port) (condition sdl2-connection-lost))
  t)

(define-sdl2-request sdl2-free-port (port)
  (free-resources port))

;;; This function should be called with synchronization as a timeout - it will
;;; return :pong only when the event is processed (so the loop is processing).
#+ (or) (sdl2-ping :synchronize 0.1)
(define-sdl2-request sdl2-ping ()
  :pong)

;;; This function is for testing.
;;; WARNING this will freeze the event loop for requested amount of time.
(define-sdl2-request sdl2-delay (ms)
  (sdl2-ffi.functions:sdl-delay ms)
  :done)

;;; This function is for testing.
;;; WARNING this function will signal an error in the event loop.
(define-sdl2-request sdl2-error (message)
  (error message))
