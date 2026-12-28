(in-package "CLIM-USER")

(defvar *main* (clim-sys:current-process))
(defvar *reports* '())
(defvar *failures* 0)
(defvar *running* nil)

(defun note (control &rest arguments)
  (gui-log:note "~?" control arguments))

(defun abort-report (condition hook)
  (declare (ignore hook))
  (cond ((not (eq (clim-sys:current-process) *main*))
         (note "DEBUGGER in the event process: ~A" (type-of condition))
         (incf *failures*)
         (sb-thread:abort-thread))
        ((< (length *reports*) 5)
         (push (type-of condition) *reports*)
         (unless (typep condition '(or climi::frame-port-terminated simple-error))
           (note "UNEXPECTED ~A: ~A" (type-of condition) condition)
           (sb-debug:print-backtrace :count 80 :stream *trace-output*)
           (finish-output *trace-output*))
         (invoke-restart (find-restart 'abort condition)))
        (t
         (throw 'left :debugger))))

(setf sb-ext:*invoke-debugger-hook* 'abort-report)

(define-application-frame drawing () ()
  (:menu-bar nil)
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :left 0 :top 0 :width 500 :height 300))

(define-drawing-command com-writing ()
  (note "BUSY WITH WRITING")
  (let ((port (port *application-frame*)))
    ;; Each new character asks the X server for its glyph.
    (loop with rest = 200
          for i from 0
          while (plusp rest)
          do (unless (climi::port-alive-p port)
               (decf rest))
             (format t "~D ~C~%" i (code-char (+ 256 (mod i 5000))))
             (sleep .01)
             (when (zerop (mod i 30))
               (window-clear *standard-output*)))))

(define-drawing-command com-waiting ()
  (let ((port (port *application-frame*)))
    (note "BUSY WITH WAITING")
    (loop while (climi::port-alive-p port) do (sleep .05))
    (error "A fault of the command")))

(defun rescue-frame ()
  (let ((run *running*))
    (sleep 60)
    (when (eq run *running*)
      (sb-thread:interrupt-thread *main* (lambda () (throw 'left :rescued))))))

(defun wait-for-driver ()
  "The driver does not begin before the application is quiet, so no command may run until then."
  (loop until (probe-file (concatenate 'string (uiop:getenv "GUI_OUTPUT") "/begun.txt"))
        do (sleep .05)))

(defun lose-connection (command expected)
  (setf *running* command
        *reports* '())
  (note "~A" command)
  (clim-sys:make-process #'rescue-frame :name "rescue")
  (let* ((manager (find-frame-manager))
         (frame (make-application-frame 'drawing :pretty-name (string-capitalize command)
                                                 :frame-manager manager))
         (sheet (frame-top-level-sheet frame)))
    (clim-sys:make-process
     (lambda ()
       (wait-for-driver)
       (schedule-event sheet (make-instance 'climi::execute-command-event
                                            :sheet sheet :frame frame :command (list command))
                       1)))
    (let ((left (catch 'left (run-frame-top-level frame) :ended)))
      (setf *running* nil)
      (note "~A LEFT ~A after ~A" command left (reverse *reports*))
      (unless (and (eq left :ended) (equal expected (reverse *reports*)))
        (incf *failures*)))
    (destroy-port (port manager))))

(lose-connection 'com-writing '(climi::frame-port-terminated))
(lose-connection 'com-waiting '(simple-error climi::frame-port-terminated))

(gui-log:leave :code (if (zerop *failures*) 0 1))
