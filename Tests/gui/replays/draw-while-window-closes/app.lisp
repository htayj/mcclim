(in-package #:clim-user)

(define-application-frame painted-frame () ()
  (:menu-bar nil)
  (:pane :application :scroll-bars nil :width 200 :height 100))

(defvar *drawer* nil)
(defvar *holding* nil)
(defvar *go-on* nil)

(defun wait-for (seconds test)
  (loop repeat (* 100 seconds)
        thereis (funcall test)
        do (sleep 1/100)))

;;; The process has what it needs of the window and stands before the call that shows its output.
(let ((showing (if (string= (uiop:getenv "GUI_BACKEND") "sdl2")
                   (uiop:find-symbol* "%MIRROR-FORCE-OUTPUT" "MCCLIM-SDL2")
                   (uiop:find-symbol* "COPY-AREA" "XLIB"))))
  (sb-ext:without-package-locks
    (sb-int:encapsulate showing 'hold
                        (lambda (function &rest arguments)
                          (when (eq (clim-sys:current-process) *drawer*)
                            (setf *holding* t)
                            (wait-for 15 (lambda () *go-on*)))
                          (apply function arguments)))))

(defun open-frame ()
  (let ((frame (make-application-frame 'painted-frame)))
    (clim-sys:make-process (lambda () (run-frame-top-level frame)))
    (wait-for 30 (lambda () (eq (frame-state frame) :enabled)))
    (sleep 1/2)
    frame))

(defun draw-in (pane)
  (setf *drawer* (clim-sys:current-process))
  (handler-case (with-output-buffered (pane)
                  (draw-rectangle* pane 0 0 50 50)
                  (finish-output pane)
                  :quiet)
    (error (condition) condition)))

(defun check-closing (what close)
  "Close a window while another process shows its output there. SDL2 waits for that process."
  (setf *holding* nil *go-on* nil)
  (let* ((frame (open-frame))
         (window (frame-top-level-sheet frame))
         (pane (frame-standard-output frame))
         (drawer (sb-thread:make-thread (lambda () (draw-in pane)))))
    (assert (wait-for 10 (lambda () *holding*)))
    (let ((closer (sb-thread:make-thread (lambda () (funcall close frame)))))
      (wait-for 2 (lambda () (null (climi::sheet-direct-mirror window))))
      (setf *go-on* t)
      (let ((result (sb-thread:join-thread drawer :timeout 20 :default :hangs)))
        (sb-thread:join-thread closer :timeout 20 :default nil)
        (gui-log:note "~:[WRONG~;RIGHT~] ~A: ~A" (eq result :quiet) what result)))))

(defun close-window (frame)
  (let ((window (frame-top-level-sheet frame)))
    (queue-event window (make-instance 'climi::lambda-event
                                       :sheet window :thunk (lambda () (frame-exit frame))))))

(defun close-port (frame)
  (destroy-port (port frame)))

(open-frame)
(wait-for 60 (lambda ()
               (probe-file (concatenate 'string (uiop:getenv "GUI_OUTPUT") "/seen.txt"))))
(check-closing "window" #'close-window)
(check-closing "port" #'close-port)
(gui-log:note "DONE")
