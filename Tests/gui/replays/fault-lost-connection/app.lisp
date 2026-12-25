(in-package "CLIM-USER")

(defvar *main* (clim-sys:current-process))
(defvar *lost* nil)
(defvar *failures* 0)

(defun note (control &rest arguments)
  (gui-log:note "~?" control arguments))

(defvar *reports* 0)

(defun leave-program (condition hook)
  (declare (ignore hook))
  (note "DEBUGGER in the ~:[event~;frame's~] process: ~A"
        (eq (clim-sys:current-process) *main*) (type-of condition))
  (setf *lost* t)
  (cond ((not (eq (clim-sys:current-process) *main*))
         (sb-thread:abort-thread))
        ((and (typep condition 'climi::frame-port-terminated) (= (incf *reports*) 1))
         (invoke-restart (find-restart 'abort condition)))
        (t
         (throw 'left :debugger))))

(setf sb-ext:*invoke-debugger-hook* 'leave-program)

(define-application-frame connected () ()
  (:menu-bar nil)
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :left 0 :top 0 :width 500 :height 300))

(define-connected-command (com-leave :name "Leave") ()
  (frame-exit *application-frame*))

(defun rescue-frame ()
  (loop until *lost* do (sleep 0.1))
  (sleep 5)
  (unless (eq *lost* :left)
    (incf *failures*)
    (note "The frame waits though its connection is lost")
    (sb-thread:interrupt-thread *main* (lambda () (throw 'left :rescued)))))

(clim-sys:make-process #'rescue-frame :name "rescue")

(let* ((manager (find-frame-manager))
       (port (port manager)))
  (let ((left (catch 'left
                (run-frame-top-level
                 (make-application-frame 'connected :frame-manager manager))
                :ended)))
    (note "LEFT ~A after ~D reports" left *reports*)
    (unless (and (eq left :ended) (= *reports* 1))
      (incf *failures*)
      (note "The frame did not end by itself")))
  (setf *lost* :left)
  (note "DESTROY-PORT ~A" (catch 'left (destroy-port port) :returned))
  (unless (null climi::*all-ports*)
    (incf *failures*)
    (note "The port is still known")))

(let ((frame (make-application-frame 'connected :frame-manager (find-frame-manager))))
  (schedule-event (frame-top-level-sheet frame)
                  (make-instance 'climi::execute-command-event
                                 :sheet (frame-top-level-sheet frame)
                                 :frame frame :command '(com-leave))
                  1)
  (run-frame-top-level frame)
  (note "SECOND PORT WORKS"))

(sb-ext:exit :code (if (zerop *failures*) 0 1) :abort t)
