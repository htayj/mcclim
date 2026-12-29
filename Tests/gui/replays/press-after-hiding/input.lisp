(in-package "GUI-DRIVER")

(defvar *wrong* 0)

(defun log-lines (prefixes &optional (start 0))
  (remove-if-not (lambda (line)
                   (some (lambda (prefix) (uiop:string-prefix-p prefix line)) prefixes))
                 (uiop:split-string (subseq (app-log) start) :separator '(#\Newline))))

(defun check (name expected function &optional (prefixes '("PRESS" "RELEASE")))
  (let ((start (length (app-log))))
    (funcall function)
    (pause .3)
    (let ((found (log-lines prefixes start)))
      (format t "~&~:[WRONG~;ok   ~] ~A ~S~%" (equal found expected) name found)
      (unless (equal found expected)
        (format t "      instead of ~S~%" expected)
        (incf *wrong*)))))

(defun left () (move 75 75))
(defun right () (move 225 75))
(defun down (button) (xd "mousedown" button) (settle))
(defun up (button) (xd "mouseup" button) (settle))

(defun visible-p ()
  (member *win* (visible-windows) :test #'equal))

;;; SDL2 does not tell its program that another client has hidden the window, so ask the server.
(defun wait-for-window (visible-p)
  (unless (wait-until (lambda () (eq visible-p (and (visible-p) t))))
    (error "The window ~:[is still there~;did not come back~]" visible-p)))

(defun show-desktop (number)
  (if (equal (window-manager) "i3")
      (uiop:run-program (list "i3-msg" "workspace" (princ-to-string number)))
      (xd "set_desktop" (1- number))))

(defun hide (way)
  (ecase way
    (:hidden (xd "windowunmap" *win*))
    (:minimized (xd "windowminimize" *win*))
    (:on-another-desktop (show-desktop 2))))

(defun show (way)
  (ecase way
    (:hidden (xd "windowmap" *win*))
    (:minimized (xd "windowactivate" *win*))
    (:on-another-desktop (show-desktop 1))))

(defun call-while-stopped (function)
  "The application gets all events of FUNCTION at once, afterwards."
  (let ((pid (parse-integer (first (log-lines '("PID"))) :start 4)))
    (sb-posix:kill pid sb-posix:sigstop)
    (unwind-protect (funcall function)
      (sb-posix:kill pid sb-posix:sigcont))))

(defun hide-and-show (way stopped-p button-p)
  (flet ((hide-window ()
           (hide way)
           (wait-for-window nil)
           ;; The window manager answers after the window is hidden.
           (sleep .5)))
    (left)
    (when button-p (down 1))
    (if stopped-p
        (call-while-stopped #'hide-window)
        (hide-window))
    (pause .3)
    (when button-p (up 1))
    (show way)
    (wait-for-window t)
    (settle)))

(defun ways-to-hide ()
  "I3 minimizes no windows."
  (cond ((null (window-manager)) '(:hidden))
        ((equal (window-manager) "i3") '(:hidden :on-another-desktop))
        (t '(:hidden :minimized :on-another-desktop))))

(defun check-hiding (way stopped-p drag)
  (flet ((name (what)
           (format nil "~A, window ~(~A~)~:[~;, program stopped~]" what way stopped-p)))
    (dolist (button-p '(t nil))
      ;; Only SDL2 needs a release. CLX has no state of its own.
      (check (name (if button-p "releases for a held button" "releases without a button"))
             (when (and button-p (string= (uiop:getenv "GUI_BACKEND") "sdl2"))
               '("SENT 1"))
             (lambda () (hide-and-show way stopped-p button-p))
             '("SENT"))
      (check (name "drag afterwards") drag #'drag-to-the-left))))

(defun drag-to-the-left ()
  (right) (down 1) (left) (up 1))

(defun exercise ()
  (settle)
  (let ((drag '("PRESS RIGHT 1 1." "RELEASE RIGHT 1 0." "RELEASE LEFT 1 0.")))
    (check "drag" drag #'drag-to-the-left)
    (check "two buttons"
           '("PRESS LEFT 1 1." "PRESS RIGHT 4 5." "RELEASE LEFT 4 1." "RELEASE RIGHT 4 1."
             "RELEASE LEFT 1 0." "RELEASE RIGHT 1 0.")
           (lambda () (left) (down 1) (right) (down 3) (up 3) (up 1)))
    ;; SDL2 leaves out the first motion after the pointer has come back.
    (check "drag out of the window and back"
           '("PRESS LEFT 1 1." "RELEASE LEFT 1 0." "RELEASE RIGHT 1 0.")
           (lambda ()
             (left) (down 1) (move 700 500) (pause .3) (move 200 75) (right) (up 1))
           '("PRESS" "RELEASE" "SENT"))
    (when (window-manager)
      (xd "windowactivate" *win*)
      (unless (equal (window-manager) "i3")
        (xd "set_num_desktops" 2)))
    (settle)
    (dolist (way (ways-to-hide))
      (dolist (stopped-p '(nil t))
        (check-hiding way stopped-p drag))))
  (left)
  (xd "click" 2)
  (unless (zerop *wrong*)
    (error "~D checks went wrong" *wrong*)))
