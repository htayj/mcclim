(cl:in-package #:clim-properties)

;;; Frames whose port is destroyed or loses its connection

(define-application-frame ending-frame ()
  ((port-to-end :initform nil :accessor ending-port-to-end)
   (seconds :initform nil :accessor ending-seconds)
   (lost-when-opened :initform nil :accessor ending-lost-when-opened)
   (started :initform (sb-thread:make-semaphore) :reader ending-started)
   (gate :initform (sb-thread:make-semaphore) :reader ending-gate))
  (:menu-bar nil)
  (:panes (out :application :scroll-bars nil :width 100 :height 50)
          (in :interactor :scroll-bars nil :width 100 :height 50))
  (:layouts (default (vertically () out in))
            (other (vertically () in out))))

(defun ending-now ()
  (/ (get-internal-real-time) internal-time-units-per-second))

(define-ending-frame-command com-end-port-and-read ()
  (let ((port (ending-port-to-end *application-frame*)))
    (destroy-port port)
    (process-next-event port)
    (error "A destroyed port gave an event")))

(define-ending-frame-command com-end-port ()
  (let ((frame *application-frame*)
        (start (ending-now)))
    (destroy-port (ending-port-to-end frame))
    (setf (ending-seconds frame) (- (ending-now) start))
    (write-string "still there" (find-pane-named frame 'out))
    (finish-output (find-pane-named frame 'out))))

(define-ending-frame-command com-stay ()
  (sb-thread:signal-semaphore (ending-started *application-frame*))
  (sb-thread:wait-on-semaphore (ending-gate *application-frame*) :timeout 60))

(defun ending-make-busy (frame)
  (execute-frame-command frame '(com-stay))
  (holds (sb-thread:wait-on-semaphore (ending-started frame) :timeout 20)))

(define-condition ending-connection-lost (error) ())

(defmethod climi::port-connection-lost-p ((port mcclim-null::null-port)
                                          (condition ending-connection-lost))
  t)

(defun ending-lost ()
  (make-condition 'ending-connection-lost))

(defmethod enable-frame :after ((frame ending-frame))
  (when (shiftf (ending-lost-when-opened frame) nil)
    (error (ending-lost))))

(define-ending-frame-command com-meet-lost-connection ()
  (error (ending-lost)))

(define-ending-frame-command com-meet-lost-connection-again ()
  (unwind-protect (error (ending-lost))
    (error (ending-lost))))

(defun ending-start (frame &rest options)
  "Run FRAME in a process that returns how its top level ended and the reports of a lost port,
or :UNNOTICED if the loss went through the top level."
  (let ((process (start-own-process
                  (lambda ()
                    (let ((clim-sys:*multiprocessing-p* t)
                          (climi::*default-frame-manager* nil)
                          (reports 0))
                      (handler-case
                          (handler-bind ((climi::frame-port-terminated
                                           (lambda (condition)
                                             (incf reports)
                                             (invoke-restart
                                              (find-restart 'abort condition)))))
                            (apply #'run-frame-top-level frame options)
                            (list :returned reports))
                        (ending-connection-lost () :unnoticed)))))))
    (loop repeat 2000
          while (sb-thread:thread-alive-p process)
          until (and (climi::frame-process frame) (eq (frame-state frame) :enabled))
          do (sleep 1/100))
    process))

(defun ending-join (process)
  (join-own-process process :timeout 10 :default :waits))

(defun ending-facts (frame manager)
  (list (frame-state frame) (frame-manager frame)
        (and (member frame (frame-manager-frames manager)) :listed)
        (and (frame-top-level-sheet frame) (sheet-grafted-p (frame-top-level-sheet frame)))))

(defun ending-graft-children (port)
  (let ((children '()))
    (map-over-grafts (lambda (graft) (setf children (append (sheet-children graft) children)))
                     port)
    children))

(defun ending-end (port way)
  (ecase way
    (:destroy (destroy-port port))
    (:lose (climi::port-terminated port (ending-lost)))))

(defmacro with-ending-port ((port manager) &body body)
  `(let ((climi::*all-ports* '())
         (climi::*default-frame-manager* nil)
         (clim-sys:*multiprocessing-p* t))
     (let* ((,port (find-port :server-path '(:null)))
            (,manager (find-frame-manager :port ,port)))
       (unwind-protect (progn ,@body)
         (mapc #'destroy-port (copy-list climi::*all-ports*))))))

(defun ending-make-frame (manager state)
  (let ((frame (make-application-frame 'ending-frame :frame-manager manager)))
    (when (member state '(:enabled :shrunk))
      (enable-frame frame))
    (when (eq state :shrunk)
      (shrink-frame frame))
    (values frame (and (eq state :running) (ending-start frame)))))

(defun ending-check-gone (frame manager)
  (holds (equal (ending-facts frame manager) '(:disowned nil nil nil))))

(defun ending-check-runs-again (frame)
  "FRAME runs on a new port."
  (let* ((port (find-port :server-path '(:null)))
         (process (ending-start frame :port port)))
    (holds (eq (and (frame-manager frame) (port (frame-manager frame))) port))
    (frame-exit frame)
    (holds (equal (ending-join process) '(:returned 0)) "the second run")
    (destroy-port port)))

(defproperty robust.ended-port.disowns-its-frames
    ((way (gen-member :destroy :lose))
     (states (list (gen-member :disabled :enabled :shrunk :running) :min-length 1 :max-length 4)))
    (:suite :mcclim.properties.robust :cost :heavy)
  (classify way)
  (with-ending-port (port manager)
    (let ((frames (loop for state in states
                        collect (multiple-value-list (ending-make-frame manager state)))))
      (unwind-protect
           (progn
             (ending-end port way)
             (when (eq way :lose)
               (loop for (nil process) in frames
                     when process
                       do (holds (equal (ending-join process) '(:returned 1)))))
             (loop for (frame) in frames
                   do (ending-check-gone frame manager))
             (when (eq way :destroy)
               (loop for (nil process) in frames
                     when process
                       do (holds (equal (ending-join process) '(:returned 0)))))
             (holds (null (ending-graft-children port)))
             (holds (not (climi::port-alive-p port)))
             (holds (null climi::*all-ports*))
             (destroy-port port)
             (loop for (frame) in frames
                   do (ending-check-runs-again frame)))
        (loop for (frame process) in frames
              when (and process (sb-thread:thread-alive-p process))
                do (frame-exit frame)
                   (ending-join process))))))

(defproperty robust.ended-port.command-may-destroy-it ((others (gen-integer-in 0 2)))
    (:suite :mcclim.properties.robust :cost :heavy)
  (with-ending-port (port manager)
    (multiple-value-bind (frame process) (ending-make-frame manager :running)
      (let ((others (loop repeat others
                          collect (multiple-value-list (ending-make-frame manager :running)))))
        (setf (ending-port-to-end frame) port)
        (execute-frame-command frame '(com-end-port))
        (holds (equal (ending-join process) '(:returned 0)))
        (holds (< (ending-seconds frame) 3/2) "the command waited for its own frame")
        (ending-check-gone frame manager)
        (loop for (other process) in others
              do (holds (equal (ending-join process) '(:returned 0)))
                 (ending-check-gone other manager))))))

(defproperty robust.ended-port.request-after-its-end-leaves-the-frame ()
    (:suite :mcclim.properties.robust :cost :heavy)
  (with-ending-port (port manager)
    (multiple-value-bind (frame process) (ending-make-frame manager :running)
      (setf (ending-port-to-end frame) port)
      (execute-frame-command frame '(com-end-port-and-read))
      (holds (equal (ending-join process) '(:returned 0)))
      (ending-check-gone frame manager))))

(defproperty robust.ended-port.request-that-loses-it-is-reported-once
    ((command (gen-member 'com-meet-lost-connection 'com-meet-lost-connection-again)))
    (:suite :mcclim.properties.robust :cost :heavy)
  (with-ending-port (port manager)
    (multiple-value-bind (frame process) (ending-make-frame manager :running)
      (execute-frame-command frame (list command))
      (holds (equal (ending-join process) '(:returned 1)))
      (holds (not (climi::port-alive-p port)))
      ;; The process of the frame does not see the ports of this test.
      (climi::forget-port port)
      (ending-check-gone frame manager)
      (ending-check-runs-again frame))))

(defproperty robust.ended-port.request-beside-a-frame-loses-it-quietly
    ((state (gen-member :disabled :enabled :shrunk)))
    (:suite :mcclim.properties.robust)
  (with-ending-port (port manager)
    (let ((frame (ending-make-frame manager state)))
      (holds (null (handler-case
                       (multiple-value-list
                        (climi::when-port-alive (port)
                          (error (ending-lost))))
                     (ending-connection-lost () :unnoticed))))
      (holds (not (climi::port-alive-p port)))
      (ending-check-gone frame manager)
      (ending-check-runs-again frame))))

(defproperty robust.ended-port.loss-while-a-frame-opens-is-reported-once ()
    (:suite :mcclim.properties.robust :cost :heavy)
  (with-ending-port (port manager)
    (let ((frame (ending-make-frame manager :disabled)))
      (setf (ending-lost-when-opened frame) t)
      (holds (equal (ending-join (ending-start frame)) '(:returned 1)))
      (climi::forget-port port)
      (holds (not (climi::port-alive-p port)))
      (ending-check-gone frame manager)
      (ending-check-runs-again frame))))

(defproperty robust.ended-port.does-not-wait-for-ever ()
    (:suite :mcclim.properties.robust :cost :heavy)
  (with-ending-port (port manager)
    (multiple-value-bind (frame process) (ending-make-frame manager :running)
      (ending-make-busy frame)
      (let ((start (ending-now)))
        (destroy-port port)
        (holds (< 1 (- (ending-now) start) 8)))
      (holds (not (climi::port-alive-p port)))
      (holds (frame-manager frame) "the sheets were taken from a command that runs")
      (sb-thread:signal-semaphore (ending-gate frame))
      (holds (equal (ending-join process) '(:returned 0)))
      (ending-check-gone frame manager)
      (ending-check-runs-again frame))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *ending-operations*
    '(destroy-frame frame-exit shrink-frame disable-frame raise-frame bury-frame layout-frame
      disown-frame frame-current-layout)))

(defun ending-operate (operation frame manager)
  "Return the condition when OPERATION does not return."
  (handler-case (progn
                  (case operation
                    (disown-frame (disown-frame manager frame))
                    (frame-current-layout (setf (frame-current-layout frame) 'other))
                    (t (funcall operation frame)))
                  nil)
    (climi::port-is-terminated () nil)
    (error (condition) condition)))

(defproperty robust.ended-port.leaves-frames-that-can-be-used
    ((way (gen-member :destroy :lose))
     (state (gen-member :disabled :enabled :shrunk))
     (operations (list (apply #'gen-member *ending-operations*) :min-length 1 :max-length 3)))
    (:suite :mcclim.properties.robust :cost :heavy)
  "What a program may still call on a frame after the end of its port."
  (with-ending-port (port manager)
    (let ((frame (ending-make-frame manager state)))
      (ending-end port way)
      (loop for operation in operations
            do (classify operation)
               (holds (null (ending-operate operation frame manager)))
               (ending-check-gone frame manager))
      (ending-check-runs-again frame))))

(defproperty robust.ended-port.leaves-running-frames-that-can-be-used
    ((operation (apply #'gen-member *ending-operations*)))
    (:suite :mcclim.properties.robust :cost :heavy)
  "The same while a command keeps the panes of the frame."
  (with-ending-port (port manager)
    (multiple-value-bind (frame process) (ending-make-frame manager :running)
      (ending-make-busy frame)
      (let ((climi::*port-release-seconds* 1/10))
        (destroy-port port))
      (holds (null (ending-operate operation frame manager)))
      (sb-thread:signal-semaphore (ending-gate frame))
      (holds (equal (ending-join process) '(:returned 0)))
      (ending-check-gone frame manager)
      (ending-check-runs-again frame))))

(defproperty robust.ended-port.takes-no-new-frames
    ((way (gen-member :destroy :lose)) (moment (gen-member :before :during :after)))
    (:suite :mcclim.properties.robust :cost :heavy)
  (classify moment)
  (with-ending-port (port manager)
    (let ((blocker (and (eq moment :during) (ending-make-frame manager :running)))
          (frame (make-application-frame 'ending-frame))
          (ended nil))
      (flet ((adopt ()
               (handler-case (progn (adopt-frame manager frame) (enable-frame frame) :adopted)
                 (climi::port-is-terminated () :refused))))
        (ecase moment
          (:before
           (holds (eq (adopt) :adopted))
           (ending-end port way))
          (:during
           (ending-make-busy blocker)
           (setf ended (start-own-process (lambda () (ending-end port way) :ended)))
           (sleep 1/2)
           (unwind-protect (holds (eq (adopt) :refused))
             (sb-thread:signal-semaphore (ending-gate blocker)))
           (holds (eq (ending-join ended) :ended))
           ;; The process that ended it does not see the ports of this test.
           (climi::forget-port port))
          (:after
           (ending-end port way)
           (holds (eq (adopt) :refused)))))
      (ending-check-gone frame manager)
      (ending-check-runs-again frame))))

(defun ending-call-with-reports (function)
  "Call FUNCTION with a function that returns the reports of lost ports in any process so far."
  (let ((hook (sb-ext:symbol-global-value 'sb-ext:*invoke-debugger-hook*))
        (reports 0))
    (setf (sb-ext:symbol-global-value 'sb-ext:*invoke-debugger-hook*)
          (lambda (condition next)
            (when (typep condition 'climi::frame-port-terminated)
              (incf reports)
              (invoke-restart (find-restart 'abort condition)))
            (when hook
              (funcall hook condition next))))
    (unwind-protect (funcall function (lambda () reports))
      (setf (sb-ext:symbol-global-value 'sb-ext:*invoke-debugger-hook*) hook))))

(defproperty robust.ended-port.ends-window-streams ((way (gen-member :destroy :lose)))
    (:suite :mcclim.properties.robust :cost :heavy)
  (ending-call-with-reports
   (lambda (reports)
     (with-ending-port (port manager)
       (let* ((before (clim-sys:all-processes))
              (window (open-window-stream :port port))
              (loops (remove "Window Stream event loop"
                             (set-difference (clim-sys:all-processes) before)
                             :key #'clim-sys:process-name :test-not #'equal)))
         (holds (= (length loops) 1))
         (ending-end port way)
         (holds (not (eq (sb-thread:join-thread (first loops) :timeout 5 :default :waits)
                         :waits))
                "the event loop of the window waits")
         (holds (= (funcall reports) (if (eq way :lose) 1 0)))
         (ending-check-gone (pane-frame window) manager))))))

(define-planted-defect robust.running-frames-are-not-told
    (:suite :mcclim.properties.robust
     :method (climi::end-frame-with-port (climi::standard-application-frame t)))
  (lambda (frame condition)
    (unless (climi::frame-process frame)
      (call-original frame condition))))

(define-planted-defect robust.idle-frames-stay-on-their-port
    (:suite :mcclim.properties.robust
     :method (climi::end-frame-with-port (climi::standard-application-frame t)))
  (lambda (frame condition)
    (when (climi::frame-process frame)
      (call-original frame condition))))

(define-planted-defect robust.ended-ports-take-frames
    (:suite :mcclim.properties.robust :function climi::check-port-takes-sheets)
  (lambda (port)
    (declare (ignore port))))

(define-planted-defect robust.window-streams-stay-on-their-port
    (:suite :mcclim.properties.robust
     :method (climi::end-frame-with-port (climi::a-window-stream t)))
  (lambda (frame condition)
    (declare (ignore frame condition))))

(define-planted-defect robust.requests-to-destroyed-ports-reach-the-debugger
    (:suite :mcclim.properties.robust :function climi::call-until-port-ends)
  (lambda (frame function)
    (declare (ignore frame))
    (funcall function)))

(define-planted-defect robust.disowning-needs-the-graft
    (:suite :mcclim.properties.robust
     :method (disown-frame (climi::standard-frame-manager climi::standard-application-frame)))
  (lambda (manager frame)
    (unless (sheet-parent (frame-top-level-sheet frame))
      (error "The top level sheet has no parent."))
    (call-original manager frame)))

(define-planted-defect robust.disabling-needs-the-port
    (:suite :mcclim.properties.robust :method (disable-frame (application-frame)))
  (lambda (frame)
    (unless (climi::frame-port-alive-p frame)
      (error "The port of ~A is dead." frame))
    (call-original frame)))

(define-regression robust.ended-port.request-after-its-end-leaves-the-frame.pin
    robust.ended-port.request-after-its-end-leaves-the-frame)

(define-regression robust.ended-port.request-beside-a-frame-loses-it-quietly.pin
    robust.ended-port.request-beside-a-frame-loses-it-quietly
  :enabled)

(define-regression robust.ended-port.loss-while-a-frame-opens-is-reported-once.pin
    robust.ended-port.loss-while-a-frame-opens-is-reported-once)

(define-regression robust.ended-port.request-that-loses-it-is-reported-once.pin
    robust.ended-port.request-that-loses-it-is-reported-once
  com-meet-lost-connection)

(define-regression robust.ended-port.request-that-loses-it-is-reported-once.in-the-cleanup
    robust.ended-port.request-that-loses-it-is-reported-once
  com-meet-lost-connection-again)

(define-regression robust.ended-port.disowns-its-frames.running-frames-are-not-told
    robust.ended-port.disowns-its-frames
  :destroy (:running))

(define-regression robust.ended-port.disowns-its-frames.idle-frames-stay-on-their-port
    robust.ended-port.disowns-its-frames
  :lose (:enabled :disabled :shrunk))

(define-regression robust.ended-port.disowns-its-frames.lost-while-running
    robust.ended-port.disowns-its-frames
  :lose (:running))

(macrolet ((pin-operations ()
             `(progn
                ,@(loop for operation in *ending-operations*
                        collect `(define-regression
                                     ,(intern (format nil "~A.~A"
                                                      'robust.ended-port.leaves-frames-that-can-be-used
                                                      operation))
                                     robust.ended-port.leaves-frames-that-can-be-used
                                   :destroy :enabled (,operation))
                        collect `(define-regression
                                     ,(intern (format nil "~A.~A"
                                                      'robust.ended-port.leaves-running-frames-that-can-be-used
                                                      operation))
                                     robust.ended-port.leaves-running-frames-that-can-be-used
                                   ,operation)))))
  (pin-operations))

(define-regression robust.ended-port.takes-no-new-frames.ended-ports-take-frames
    robust.ended-port.takes-no-new-frames
  :destroy :during)

(define-regression robust.ended-port.takes-no-new-frames.lost
    robust.ended-port.takes-no-new-frames
  :lose :after)

(define-regression robust.ended-port.ends-window-streams.window-streams-stay-on-their-port
    robust.ended-port.ends-window-streams
  :destroy)
