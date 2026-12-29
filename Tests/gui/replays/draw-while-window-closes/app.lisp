(in-package #:clim-user)

(define-application-frame painted-frame () ()
  (:menu-bar nil)
  (:pane :application :scroll-bars nil :width 200 :height 100))

(defvar *drawer* nil)
(defvar *place* nil
  "Where the process that draws is held while the window closes.")
(defvar *hold-at* nil)
(defvar *holding* nil)
(defvar *go-on* nil)

(defun wait-for (seconds test)
  (loop repeat (* 100 seconds)
        thereis (funcall test)
        do (sleep 1/100)))

(defun hold ()
  (setf *holding* t)
  (wait-for 15 (lambda () *go-on*)))

(defun hold-before (place name package)
  "Let the process that draws wait before it calls the function, for which it has all it needs."
  (sb-ext:without-package-locks
    (sb-int:encapsulate (uiop:find-symbol* name package) 'hold
                        (lambda (function &rest arguments)
                          (when (and (eq (clim-sys:current-process) *drawer*)
                                     (eq *hold-at* place))
                            (setf *hold-at* nil)
                            (hold))
                          (apply function arguments)))))

;;; SDL2 draws in its own memory and asks the window system only to show it.
(defparameter *places*
  (cond ((string= (uiop:getenv "GUI_BACKEND") "sdl2")
         (hold-before :showing "%MIRROR-FORCE-OUTPUT" "MCCLIM-SDL2")
         '(:showing :leaving))
        (t
         (hold-before :showing "COPY-AREA" "XLIB")
         (hold-before :drawing "DRAW-RECTANGLE" "XLIB")
         (hold-before :writing "RENDER-COMPOSITE-GLYPHS" "XLIB")
         '(:showing :leaving :drawing :writing))))

(defun open-frame ()
  (let ((frame (make-application-frame 'painted-frame)))
    (clim-sys:make-process (lambda () (run-frame-top-level frame)))
    (wait-for 30 (lambda () (eq (frame-state frame) :enabled)))
    (sleep 1/2)
    frame))

(defun draw-in (pane)
  (setf *drawer* (clim-sys:current-process)
        *hold-at* (unless (eq *place* :showing) *place*))
  (handler-case (with-output-buffered (pane)
                  (draw-rectangle* pane 0 0 50 50)
                  (draw-text* pane "text" 10 30)
                  (when (eq *place* :showing)
                    (setf *hold-at* :showing))
                  (finish-output pane)
                  (when (eq *place* :leaving)
                    (hold))
                  :quiet)
    (error (condition) condition)))

(defun check-closing (what close place)
  "Close a window or the port while another process draws there. SDL2 waits for that process."
  (setf *holding* nil *go-on* nil *place* place)
  (let* ((frame (open-frame))
         (window (frame-top-level-sheet frame))
         (pane (frame-standard-output frame))
         (drawer (sb-thread:make-thread (lambda () (draw-in pane)))))
    (assert (wait-for 10 (lambda () *holding*)))
    (let ((closer (sb-thread:make-thread (lambda () (funcall close frame)))))
      (wait-for 2 (lambda () (null (climi::sheet-direct-mirror window))))
      (unless (eq place :showing)
        (sb-thread:join-thread closer :timeout 5 :default nil))
      (setf *go-on* t)
      (let ((result (sb-thread:join-thread drawer :timeout 20 :default :hangs)))
        (sb-thread:join-thread closer :timeout 20 :default nil)
        (gui-log:note "~:[WRONG~;RIGHT~] ~A, ~(~A~): ~A" (eq result :quiet) what place result)))))

(defun close-window (frame)
  (let ((window (frame-top-level-sheet frame)))
    (queue-event window (make-instance 'climi::lambda-event
                                       :sheet window :thunk (lambda () (frame-exit frame))))))

(defun close-port (frame)
  (destroy-port (port frame)))

(open-frame)
(wait-for 60 (lambda ()
               (probe-file (concatenate 'string (uiop:getenv "GUI_OUTPUT") "/seen.txt"))))
(dolist (place *places*)
  (check-closing "window" #'close-window place)
  (check-closing "port" #'close-port place))
(gui-log:note "DONE")
