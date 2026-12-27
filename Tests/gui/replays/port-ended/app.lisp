(in-package #:clim-user)

(defvar *sdl2* (string= (uiop:getenv "GUI_BACKEND") "sdl2"))
(defvar *gate* (sb-thread:make-semaphore))
(defvar *started* (sb-thread:make-semaphore))
(defvar *reports* 0)

(define-application-frame ended ()
  ()
  (:menu-bar nil)
  (:panes (out :application :scroll-bars nil :width 300 :height 100)
          (in :interactor :scroll-bars nil :width 300 :height 60))
  (:layouts (default (vertically () out in)))
  (:geometry :left 0 :top 0))

(define-ended-command com-stay ()
  (sb-thread:signal-semaphore *started*)
  (sb-thread:wait-on-semaphore *gate* :timeout 120)
  (write-string "The port is gone" (find-pane-named *application-frame* 'out))
  (finish-output (find-pane-named *application-frame* 'out)))

(defvar *port-to-end* nil)
(defvar *asking* nil
  "A semaphore for a frame that asks the event process while that destroys the port.")
(defvar *destroying* (sb-thread:make-semaphore))

(define-ended-command com-ask ()
  (let ((port (port *application-frame*)))
    (sb-thread:signal-semaphore *asking*)
    (climi::port-modifier-state port)))

(defmethod climi::dispatch-event :before ((sheet climi::top-level-sheet-mixin) event)
  (declare (ignore event))
  (let ((port (port sheet)))
    (when (and *port-to-end* (eq port *port-to-end*)
               (member (clim-sys:current-process) (climi::port-processes port)))
      (setf *port-to-end* nil)
      (when *asking*
        (sb-thread:signal-semaphore *destroying*)
        ;; A frame that asks something already does not get to its command.
        (gui-log:note "The frame ~:[asks already~;asks~]"
                      (sb-thread:wait-on-semaphore *asking* :timeout 2))
        (sleep 1/2))
      (gui-log:note "DESTROYED BY THE EVENT PROCESS")
      (destroy-port port))))

(defun check (what truth)
  (gui-log:note "~:[WRONG~;RIGHT~] ~A" truth what)
  (unless truth
    (gui-log:leave :code 1)))

(define-ended-command com-stay-and-ask ()
  (let ((port (port *application-frame*)))
    (sb-thread:signal-semaphore *started*)
    (sb-thread:wait-on-semaphore *gate* :timeout 120)
    (climi::port-modifier-state port)
    (check "a destroyed port gives no answer" nil)))

(defun wait-for (what function)
  (check what (loop repeat 3000 thereis (funcall function) do (sleep 1/100))))

(defun start (frame &rest options)
  (let ((process (sb-thread:make-thread
                  (lambda ()
                    (handler-bind ((climi::frame-port-terminated
                                     (lambda (condition)
                                       (incf *reports*)
                                       (invoke-restart (find-restart 'abort condition)))))
                      (apply #'run-frame-top-level frame options)
                      :returned)))))
    (wait-for "the frame runs" (lambda () (and (climi::frame-process frame)
                                               (eq (frame-state frame) :enabled))))
    process))

(defun check-returned (process)
  (check "the top level returned"
         (eq (sb-thread:join-thread process :timeout 30 :default :waits) :returned)))

(defun disowned-p (frame)
  (and (eq (frame-state frame) :disowned)
       (null (frame-manager frame))
       (not (sheet-grafted-p (frame-top-level-sheet frame)))))

(defun make-frame (port &optional enable)
  (make-application-frame 'ended :frame-manager (find-frame-manager :port port) :enable enable))

(defun run-again (frame port)
  (let ((process (start frame :port port)))
    (check "the frame is on the new port" (eq (port (frame-manager frame)) port))
    (execute-frame-command frame '(com-stay))
    (sb-thread:signal-semaphore *gate*)
    (frame-exit frame)
    (check-returned process)))

(defun destroy-from-outside ()
  (let* ((port (find-port))
         (second (when *sdl2* (find-port :server-path '(:sdl2 :version :second))))
         (enabled (make-frame port t))
         (disabled (make-frame port))
         (running (make-frame port))
         (busy (make-frame port))
         (runner (start running))
         (worker (start busy)))
    (execute-frame-command busy '(com-stay))
    (check "the command started" (sb-thread:wait-on-semaphore *started* :timeout 30))
    (destroy-port port)
    (check "the frames left the port" (every #'disowned-p (list enabled disabled running)))
    (check-returned runner)
    (check "the busy frame keeps its panes" (frame-manager busy))
    (gui-log:note "DESTROYED")
    (wait-for "the windows are gone"
              (lambda () (probe-file (concatenate (quote string) (uiop:getenv "GUI_OUTPUT") "/gone.txt"))))
    (sb-thread:signal-semaphore *gate*)
    (check-returned worker)
    (check "the busy frame left the port" (disowned-p busy))
    (let ((port (or second (find-port))))
      (run-again enabled port)
      (run-again busy port)
      (destroy-port port))))

(defun check-window-table ()
  (when *sdl2*
    (let ((managers (slot-value (find-port) (find-symbol "SDL2->MANAGER" "MCCLIM-SDL2"))))
      (check "no window of a destroyed port is known"
             (loop for port being the hash-values of managers
                   always (climi::port-alive-p port)))
      (destroy-port (find-port)))))

(defun destroy-in-the-event-process (&key asking)
  (setf *asking* (and asking (sb-thread:make-semaphore)))
  (let* ((port (find-port))
         (processes (climi::port-processes port))
         (idle (make-frame port t))
         (running (make-frame port))
         (runner (start running)))
    (setf *port-to-end* port)
    (let ((changes (sb-thread:make-thread
                    (lambda ()
                      ;; The port may end in the middle of this.
                      (handler-case (progn (setf (frame-pretty-name idle) "Another name")
                                           (disable-frame idle)
                                           (enable-frame idle))
                        (error (condition)
                          (gui-log:note "Met by the end of the port: ~A" (type-of condition))))
                      :returned))))
      (when asking
        (check "the event process begins to destroy the port"
               (sb-thread:wait-on-semaphore *destroying* :timeout 30))
        (execute-frame-command running '(com-ask)))
      (check-returned changes))
    (check-returned runner)
    (check "the frames left the port" (and (disowned-p idle) (disowned-p running)))
    (wait-for "the event process ended"
              (lambda () (notany #'sb-thread:thread-alive-p processes)))
    (check "the port is forgotten" (null climi::*all-ports*))))

(defun destroy-the-only-port ()
  ;; A frame that ended before its command ran has left its signal.
  (setf *gate* (sb-thread:make-semaphore)
        *started* (sb-thread:make-semaphore))
  (let* ((port (find-port))
         (busy (make-frame port))
         (worker (start busy)))
    (execute-frame-command busy '(com-stay-and-ask))
    (check "the command started" (sb-thread:wait-on-semaphore *started* :timeout 30))
    (destroy-port port)
    (sb-thread:signal-semaphore *gate*)
    (check-returned worker)
    (check "the busy frame left the only port" (disowned-p busy))
    (let ((port (find-port)))
      (run-again busy port)
      (destroy-port port))))

(defun start-server ()
  "Return the process and the display of a new X server."
  (let* ((process (uiop:launch-program '("Xvfb" "-displayfd" "1" "-noreset" "-nolisten" "tcp"
                                         "-screen" "0" "800x600x24")
                                       :output :stream :error-output nil))
         (display (parse-integer (read-line (uiop:process-info-output process)))))
    (values process display)))

(defun end-the-server ()
  (multiple-value-bind (server display) (start-server)
    (let* ((port (find-port :server-path (list :clx :host "" :protocol :local
                                                    :display-id display)))
           (idle (make-frame port t))
           (running (make-frame port))
           (runner (start running)))
      (uiop:terminate-process server :urgent t)
      (uiop:wait-process server)
      (check-returned runner)
      (check "the lost port was reported once" (= *reports* 1))
      (wait-for "the frames left the port" (lambda () (and (disowned-p idle)
                                                          (disowned-p running))))
      (destroy-port port)
      (let ((port (find-port)))
        (run-again idle port)
        (run-again running port)
        (destroy-port port)))))

(destroy-from-outside)
(check-window-table)
(destroy-in-the-event-process)
(destroy-in-the-event-process :asking t)
(destroy-the-only-port)
(unless *sdl2*
  (end-the-server))
(gui-log:note "DONE")
