(in-package "CLIM-USER")

(define-application-frame floating-window () ()
  (:menu-bar nil)
  (:panes (stream :application :scroll-bars nil :display-function nil))
  (:layouts (default stream))
  (:geometry :left 40 :top 50 :width 300 :height 200))

(defvar *failures* '())

(defun check (name found expected)
  (let ((right-p (equal found expected)))
    (gui-log:note "~:[WRONG~;ok   ~] ~A: ~S~@[ instead of ~S~]" right-p name found
                  (unless right-p expected))
    (unless right-p
      (push name *failures*))))

(defun place (sheet)
  (mapcar #'round (multiple-value-list (transform-position (sheet-transformation sheet) 0 0))))

(defun margins (sheet)
  (multiple-value-list (climb:window-frame-margins (port sheet) sheet)))

(defun wait-for (function)
  (loop repeat 100 thereis (funcall function) do (sleep 1/20)))

(defun move (sheet place)
  (move-sheet sheet (first place) (second place))
  (sleep 1/2))

(defun hide-and-show (frame)
  (disable-frame frame)
  (sleep 1/2)
  (enable-frame frame)
  (sleep 1))

(defun check-dialog (frame)
  "A dialog over a small frame at the corner of the screen has its title on the screen."
  (let* ((graft (graft (frame-top-level-sheet frame)))
         (before (copy-list (sheet-children graft)))
         (pane (frame-standard-output frame))
         (process (clim-sys:make-process
                   (lambda ()
                     (catch 'done
                       (let ((*application-frame* frame))
                         (accepting-values (pane :own-window t)
                           (accept 'integer :stream pane :default 1))))))))
    (assert (wait-for (lambda () (set-difference (sheet-children graft) before))))
    (sleep 1)
    (let ((window (first (set-difference (sheet-children graft) before))))
      (gui-log:note "The dialog is at ~S with margins ~S" (place window) (margins window))
      (check "the title of a dialog is on the screen"
             (every #'<= (margins window) (place window)) t))
    (clim-sys:process-interrupt process (lambda () (throw 'done nil)))
    (sleep 1/2)))

(defun check-frame (frame start)
  (let* ((sheet (frame-top-level-sheet frame))
         (margins (margins sheet)))
    (gui-log:note "Margins ~S" margins)
    (when start
      (check "a new frame, the whole window" (place sheet) (mapcar #'+ start margins)))
    (move sheet '(100 120))
    (check "moved" (place sheet) '(100 120))
    (move sheet (place sheet))
    (check "moved to its place" (place sheet) '(100 120))
    (dotimes (i 3)
      (let ((place (place sheet)))
        (move sheet '(200 220))
        (move sheet place)))
    (check "away and back three times" (place sheet) '(100 120))
    (dotimes (i 2)
      (hide-and-show frame)
      (check "hidden and shown" (place sheet) '(100 120)))
    (layout-frame frame 320 210)
    (sleep 1/2)
    (check "another size" (place sheet) '(100 120))
    (disable-frame frame)
    (sleep 1/2)
    (move sheet '(150 160))
    (enable-frame frame)
    (sleep 1)
    (check "moved while hidden" (place sheet) '(150 160))
    (climi::position-sheet-carefully sheet 0 0)
    (sleep 1/2)
    (check "carefully to the corner" (place sheet) margins)
    (check-dialog frame)))

(defun open-window ()
  (let ((frame (make-application-frame 'floating-window :pretty-name "Floating window")))
    (clim-sys:make-process (lambda () (run-frame-top-level frame)))
    (assert (wait-for (lambda () (eq :enabled (frame-state frame)))))
    (sleep 1)
    frame))

(defun check-first-request (name function)
  "The first thing that happens to a new window, and to one that is shown again, does not move it."
  (let* ((frame (open-window))
         (sheet (frame-top-level-sheet frame))
         (place (place sheet)))
    (funcall function frame 310 205)
    (sleep 1/2)
    (check (format nil "a new window, ~A" name) (place sheet) place)
    (hide-and-show frame)
    (funcall function frame 320 210)
    (sleep 1/2)
    (check (format nil "a window shown again, ~A" name) (place sheet) place)
    (execute-frame-command frame '(com-close))
    (sleep 1/2)))

(define-floating-window-command (com-close) ()
  (frame-exit *application-frame*))

(check-first-request "moved to its place"
                     (lambda (frame width height)
                       (declare (ignore width height))
                       (let ((sheet (frame-top-level-sheet frame)))
                         (move sheet (place sheet)))))
(check-first-request "another size" #'layout-frame)
(let ((frame (open-window)))
  ;; I3 chooses the place of a new floating window by rules of its own.
  (check-frame frame (unless (string= (uiop:getenv "GUI_WM") "i3") '(40 50)))
  (gui-log:note "FAILED ~S" *failures*)
  (gui-log:leave :code (if *failures* 1 0)))
