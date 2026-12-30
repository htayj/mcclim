(in-package #:clim-user)

(define-application-frame painted-frame () ()
  (:menu-bar nil)
  (:pane :application :scroll-bars nil :width 200 :height 100))

(defvar *sdl2-p* (string= (uiop:getenv "GUI_BACKEND") "sdl2"))
(defvar *drawer* nil)
(defvar *port* nil)
(defvar *end-at* nil
  "The name of the function before which the port ends.")

(defun wait-for (seconds test)
  (loop repeat (* 100 seconds)
        thereis (funcall test)
        do (sleep 1/100)))

(defun connection-closed-p (port)
  (if *sdl2-p*
      (not (climi::port-alive-p port))
      (xlib::buffer-dead (clim-clx::clx-port-display port))))

(defun end-port (port)
  "End PORT. On SDL2 it waits for the process that draws, which is this one."
  (sb-thread:make-thread (lambda () (destroy-port port)))
  (let ((closed (wait-for (if *sdl2-p* 1 10) (lambda () (connection-closed-p port)))))
    (assert (or closed *sdl2-p*))))

(defun end-before (name package)
  "Let the port end once the process that draws has begun to call the function."
  (sb-ext:without-package-locks
    (sb-int:encapsulate (find-symbol name package) 'end
                        (lambda (function &rest arguments)
                          (when (and (eq (clim-sys:current-process) *drawer*)
                                     (equal *end-at* name))
                            (setf *end-at* nil)
                            (end-port *port*))
                          (apply function arguments)))))

(defun draw-on-window (pane)
  (with-output-recording-options (pane :record nil)
    (draw-rectangle* pane 0 0 50 50)))

(defun write-on-window (pane)
  (with-output-recording-options (pane :record nil)
    (draw-text* pane "text" 10 30)))

(defun copy-on-window (pane)
  (with-output-recording-options (pane :record nil)
    (copy-area pane 0 0 20 20 30 30)))

(defun end-behind-buffer (name)
  (lambda (pane)
    (with-output-buffered (pane)
      (draw-on-window pane)
      (setf *end-at* name))))

;;; SDL2 draws in its own memory and asks the window system only to show it.
(defparameter *cases*
  (cond (*sdl2-p*
         (end-before "%MIRROR-FORCE-OUTPUT" "MCCLIM-SDL2")
         `(("showing a buffer" nil ,(lambda (pane)
                                      (draw-on-window pane)
                                      (setf *end-at* "%MIRROR-FORCE-OUTPUT")
                                      (finish-output pane)))))
        (t
         (dolist (name '("DRAW-RECTANGLE" "RENDER-COMPOSITE-GLYPHS" "COPY-AREA"
                         "DISPLAY-FORCE-OUTPUT"))
           (end-before name "XLIB"))
         `(("drawing" "DRAW-RECTANGLE" draw-on-window)
           ("writing" "RENDER-COMPOSITE-GLYPHS" write-on-window)
           ("copying" "COPY-AREA" copy-on-window)
           ("showing a buffer" nil ,(end-behind-buffer "COPY-AREA"))
           ("sending" nil ,(end-behind-buffer "DISPLAY-FORCE-OUTPUT"))))))

(defun open-frame ()
  (let ((frame (make-application-frame 'painted-frame)))
    (clim-sys:make-process (lambda () (run-frame-top-level frame)))
    (wait-for 30 (lambda () (eq (frame-state frame) :enabled)))
    (sleep 1/2)
    frame))

(defun draw-until-port-ends (pane name draw)
  (setf *drawer* (clim-sys:current-process)
        *port* (port pane)
        *end-at* name)
  (handler-case (progn (funcall draw pane)
                       (if *end-at* :never-called :quiet))
    (error (condition) condition)))

(defun check (what name draw)
  (let* ((pane (frame-standard-output (open-frame)))
         (drawer (sb-thread:make-thread #'draw-until-port-ends :arguments (list pane name draw)))
         (result (sb-thread:join-thread drawer :timeout 30 :default :hangs)))
    (gui-log:note "~:[WRONG~;RIGHT~] ~A: ~A" (eq result :quiet) what result)))

(open-frame)
(wait-for 60 (lambda ()
               (probe-file (concatenate 'string (uiop:getenv "GUI_OUTPUT") "/seen.txt"))))
(loop for (what name draw) in *cases*
      do (check what name draw))
(gui-log:note "DONE")
