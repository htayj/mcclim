(in-package "GUI-DRIVER")

;;; Arguments: SEED ROUNDS INPUTS EXAMPLE...
;;; Each round runs an example from start to end and sends INPUTS random inputs in
;;; bursts without pauses. The example must not signal, must stop when its
;;; window is closed, and its window must show what it shows after it was covered.
;;; An example with a ! before its name never becomes idle, or draws what a repaint
;;; erases on purpose; its picture is not judged.

(defvar *state*)

(defparameter *keys*
  '("a" "z" "1" "space" "comma" "Return" "Tab" "BackSpace" "Escape" "Delete" "Left" "Right"
    "Up" "Down" "Home" "End" "Prior" "Next" "F1" "F3" "ctrl+a" "ctrl+e" "ctrl+k" "ctrl+y"
    "ctrl+slash" "ctrl+question" "ctrl+space" "alt+b" "alt+n" "alt+p"))

(defun pick (sequence)
  (elt sequence (random (length sequence) *state*)))

(defun chance (percent)
  (< (random 100 *state*) percent))

(defun between (low high)
  (+ low (random (max 1 (- high low)) *state*)))

(defun log-lines (prefix)
  (remove-if-not (lambda (line) (uiop:string-prefix-p prefix line))
                 (uiop:split-string (app-log) :separator '(#\Newline))))

(defun panes ()
  "The rectangles the application reported last."
  (let ((*read-eval* nil))
    (read-from-string (first (last (log-lines "PANES "))) t nil :start (length "PANES "))))

(defun random-position (panes)
  "A place inside a pane, or on its edge or just outside of it."
  (destructuring-bind (x1 y1 x2 y2) (pick panes)
    (flet ((coordinate (low high)
             (if (chance 25)
                 (max 0 (+ (pick (list low high)) (between -1 2)))
                 (between low high))))
      (list "mousemove" "--window" :window (coordinate x1 x2) (coordinate y1 y2)))))

(defun random-input (panes)
  "Arguments of xdotool for one input."
  (let ((kind (random 100 *state*)))
    (cond ((< kind 30) (random-position panes))
          ((< kind 60) (append (random-position panes) (list "click" (pick '(1 1 1 1 2 3)))))
          ((< kind 66) (append (random-position panes) (list "mousedown" (pick '(1 1 3)))))
          ((< kind 74) (list "mouseup" (pick '(1 1 3))))
          ((< kind 80) (list "click" (pick '(4 5))))
          ((< kind 95) (list "key" (pick *keys*)))
          (t (list "windowsize" :window (between 40 900) (between 40 700))))))

(defun random-bursts (panes inputs)
  (loop while (plusp inputs)
        for length = (min inputs (pick '(1 2 4 8 16)))
        collect (loop repeat length collect (random-input panes))
        do (decf inputs length)))

(defun closed-p (line)
  (or (not (app-alive-p))
      (find line (log-lines "CLOSED ") :test #'string=)))

(defun send (inputs)
  "Send one burst. The window may go away while it is sent."
  (uiop:run-program (cons "xdotool" (mapcar #'princ-to-string
                                            (substitute *win* :window
                                                        (apply #'append inputs))))
                    :output nil :error-output nil :ignore-error-status t))

(defun send-bursts (bursts closed busy)
  (dolist (burst bursts)
    (when (closed-p closed)
      (return))
    (let ((*print-pretty* nil))
      (format t "~&BURST ~S~%" burst))
    (send burst)
    (if busy (sleep .2) (settle)))
  (send '(("mouseup" 1) ("mouseup" 2) ("mouseup" 3)))
  (unless busy (settle)))

(defun differing-pixels (reference image)
  "Pixels that differ and belong to a difference at least two pixels thick."
  (parse-integer
   (uiop:run-program
    (list "magick" (path reference) (path image)
          "-colorspace" "sRGB" "-type" "TrueColor"
          "-compose" "difference" "-composite" "-channel" "RGB"
          "-separate" "+channel" "-evaluate-sequence" "max"
          "-threshold" "0" "-morphology" "Open" "Rectangle:2x2"
          "-precision" "12" "-format" "%[fx:round(mean*w*h)]" "info:")
    :output :string)))

(defun cover-window ()
  "Cover the whole screen and uncover it, so that the application repaints."
  (let* ((windows (length (visible-windows)))
         (cover (uiop:launch-program '("xmessage" "-geometry" "1280x900+0+0" "cover"))))
    (unwind-protect
         (unless (wait-until (lambda () (> (length (visible-windows)) windows)))
           (error "The covering window did not appear"))
      (settle)
      (uiop:terminate-process cover)
      (uiop:wait-process cover))
    (settle)))

;;; An input beside the window, or the window that covers it, can take the keyboard away, and
;;; the cursor shows that.
(defun give-keyboard ()
  (send `(("windowfocus" ,*win*)))
  (settle))

(defun check-picture (name)
  (away)
  (give-keyboard)
  (snap name)
  (cover-window)
  (give-keyboard)
  (let ((again (concatenate 'string name "-repainted"))
        (pixels 0))
    ;; A busy application repaints late, and until then its window shows the cover.
    (wait-until (lambda ()
                  (uiop:delete-file-if-exists (path again))
                  (snap again)
                  (zerop (setf pixels (differing-pixels name again)))))
    (format t "~&PICTURE ~A: ~D pixels differ~%" name pixels)
    (zerop pixels)))

(defun close-example (closed)
  (loop repeat 3
        until (closed-p closed)
        do (send (if (window-manager)
                     `(("windowquit" ,*win*))
                     `(("windowsize" ,*win* 300 200) ("windowsize" ,*win* 333 222))))
           (wait-until (lambda () (closed-p closed)) :timeout 5))
  (unless (closed-p closed)
    (error "~A does not end when its window is closed" closed)))

(defun run-round (name round busy make-bursts)
  "Return true if the picture is right."
  (let ((opened (format nil "OPEN ~A ~D" name round))
        (closed (format nil "CLOSED ~A ~D" name round))
        (picture-right t))
    (flet ((panes-reported-p ()
             (let ((lines (uiop:split-string (app-log) :separator '(#\Newline))))
               (find-if (lambda (line) (uiop:string-prefix-p "PANES " line))
                        (rest (member opened lines :test #'string=))))))
      (unless (wait-until (lambda () (or (not (app-alive-p))
                                         (and (panes-reported-p)
                                              (setf *win* (first (visible-windows)))))))
        (error "~A opened no window" name)))
    (when (app-alive-p)
      (if busy (sleep 1) (settle))
      (send `(("windowfocus" ,*win*)))
      (format t "~&ROUND ~A ~D~%" name round)
      (send-bursts (funcall make-bursts (panes)) closed busy)
      (unless (or busy (closed-p closed))
        (setf picture-right (check-picture (format nil "~A-~D" (substitute #\- #\: name) round))))
      (close-example closed))
    (unless (app-alive-p)
      (unless (search "ALL CLOSED" (app-log))
        (error "The application ended in ~A ~D" name round)))
    picture-right))

(defun interrupt-application ()
  "Make an application that is stuck log where it is and exit."
  (when (and (app-alive-p) (not (search "ALL CLOSED" (app-log))))
    (sb-posix:kill (uiop:process-info-pid *proc*) sb-posix:sigint)
    (wait-until (lambda () (not (app-alive-p))))))

(defun exercise ()
  (handler-bind ((error (lambda (condition)
                          (format t "~&Interrupted: ~A~%" condition)
                          (interrupt-application))))
    (fuzz *arguments*)))

;;; For a case with a known failure. When this signals because the defect is fixed,
;;; delete the case, or keep the inputs as a case that must pass.
(defun replay-known-failure (name bursts)
  (handler-case (run-round name 0 nil (constantly bursts))
    (error (condition)
      (format t "~&Stopped: ~A~%" condition)))
  (interrupt-application)
  (unless (search "KNOWN FAILURE" (app-log))
    (error "Unexpected success: ~A does not fail any more" name)))

(defun fuzz (arguments)
  (destructuring-bind (seed rounds inputs &rest names) arguments
    (let ((wrong 0))
      (dolist (name names)
        (dotimes (round (parse-integer rounds))
          (let ((*state* (sb-ext:seed-random-state
                          (sxhash (list (parse-integer seed) name round))))
                (busy (char= (char name 0) #\!)))
            (unless (run-round name round busy
                               (lambda (panes)
                                 (random-bursts panes (parse-integer inputs))))
              (incf wrong)))))
      (unless (zerop wrong)
        (error "~D pictures differ from their repaint" wrong)))))
