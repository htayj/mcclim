(in-package "GUI-DRIVER")

;;; Arguments: SEED ROUNDS INPUTS EXAMPLE...
;;; Each round runs an example from start to end and sends INPUTS random inputs in
;;; bursts without pauses. After a third of them the example is asked for its next layout,
;;; and after two thirds in every other round for a second window, which gets inputs too.
;;; The example must not signal, must stop when its window is closed, and its windows must
;;; show what they show after they were covered.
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

(defun panes (&optional (prefix "PANES "))
  "The rectangles the application reported last."
  (let ((*read-eval* nil))
    (read-from-string (first (last (log-lines prefix))) t nil :start (length prefix))))

(defun random-position (panes)
  "A place inside a pane, or on its edge or just outside of it."
  (destructuring-bind (x1 y1 x2 y2) (pick panes)
    (flet ((coordinate (low high)
             (if (chance 25)
                 (max 0 (+ (pick (list low high)) (between -1 2)))
                 (between low high))))
      (list "mousemove" "--window" :window (coordinate x1 x2) (coordinate y1 y2)))))

(defun wheel-over-menu (panes)
  "Press where a menu may open, turn the wheel over it and beside it, and choose or leave."
  (append (random-position panes) (list "click" (pick '(1 3)) "sleep" ".15")
          (loop repeat (between 1 5) append (list "click" (pick '(4 5))))
          (random-position panes)
          (loop repeat (between 1 4) append (list "click" (pick '(4 5))))
          (pick '(("click" 1) ("key" "Escape") ()))))

(defun random-input (panes)
  "Arguments of xdotool for one input."
  (let ((kind (random 106 *state*)))
    (cond ((< kind 30) (random-position panes))
          ((< kind 60) (append (random-position panes) (list "click" (pick '(1 1 1 1 2 3)))))
          ((< kind 66) (append (random-position panes) (list "mousedown" (pick '(1 1 3)))))
          ((< kind 74) (list "mouseup" (pick '(1 1 3))))
          ((< kind 80) (list "click" (pick '(4 5))))
          ((< kind 95) (list "key" (pick *keys*)))
          ((< kind 100) (list "windowsize" :window (between 40 900) (between 40 700)))
          ((< kind 104) (wheel-over-menu panes))
          (t (list "windowfocus" :window "key" "F11")))))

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

(defvar *second-window* nil)

(defun find-second-window ()
  "The window with the name that the application gives to the second one. A window manager may put
it elsewhere than the application asks."
  (find-if (lambda (window)
             (uiop:string-prefix-p "Second window"
                                   (uiop:run-program (list "xdotool" "getwindowname" window)
                                                     :output :string :error-output nil
                                                     :ignore-error-status t)))
           (visible-windows)))

(defun open-second-window ()
  "Ask for the second window. The example does not open it while a menu or a dialog waits."
  (let ((reported (length (log-lines "SECOND-PANES "))))
    (send `(("windowfocus" ,*win* "key" "Escape" "sleep" ".2" "key" "F12")))
    (when (wait-until (lambda () (or (not (app-alive-p))
                                     (log-lines-after-open-p "SECOND OPEN")))
                      :timeout 3)
      (unless (wait-until (lambda ()
                            (or (not (app-alive-p))
                                (and (< reported (length (log-lines "SECOND-PANES ")))
                                     (setf *second-window* (find-second-window)))))
                          :timeout 20)
        (error "The second window did not appear")))))

(defun log-lines-after-open-p (line)
  "Whether LINE was logged in this round."
  (let ((log (app-log)))
    (search line log :start2 (or (search (format nil "~%OPEN ") log :from-end t) 0))))

(defun second-window-open-p ()
  (and *second-window* (app-alive-p)
       (find *second-window* (visible-windows) :test #'equal)))

(defun send-all-bursts (inputs closed busy second-p)
  (let ((third (max 1 (floor inputs 3))))
    (send-bursts (random-bursts (panes) third) closed busy)
    (send `(("windowfocus" ,*win* "key" "F11")))
    (if busy (sleep .2) (settle))
    (send-bursts (random-bursts (panes) third) closed busy)
    (when (and second-p (not (closed-p closed)))
      (open-second-window))
    (loop repeat (max 1 (floor third 10))
          until (closed-p closed)
          do (send-bursts (random-bursts (panes) 10) closed busy)
             (when (second-window-open-p)
               (let ((*win* *second-window*))
                 (send-bursts (random-bursts (panes "SECOND-PANES ") 10) closed busy))))))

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

(defun differing-pixels (reference image &key thin)
  "Pixels that differ and, unless THIN, belong to a difference at least two pixels thick."
  (parse-integer
   (uiop:run-program
    (append (list "magick" (path reference) (path image)
                  "-colorspace" "sRGB" "-type" "TrueColor"
                  "-compose" "difference" "-composite" "-channel" "RGB"
                  "-separate" "+channel" "-evaluate-sequence" "max"
                  "-threshold" "0")
            (unless thin '("-morphology" "Open" "Rectangle:2x2"))
            '("-precision" "12" "-format" "%[fx:round(mean*w*h)]" "info:"))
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
    (format t "~&PICTURE ~A: ~D pixels differ, ~D with thin ones~%" name pixels
            (differing-pixels name again :thin t))
    (zerop pixels)))

(defun ask-to-close ()
  (send (if (window-manager)
            `(("windowquit" ,*win*))
            `(("windowsize" ,*win* 300 200) ("windowsize" ,*win* 333 222)))))

(defun close-second-window ()
  (when (second-window-open-p)
    (let ((*win* *second-window*))
      (loop repeat 3
            while (second-window-open-p)
            do (ask-to-close)
               (wait-until (lambda () (not (second-window-open-p))) :timeout 5)))
    (when (second-window-open-p)
      (error "The second window does not close"))))

(defvar *left-windows* '()
  "Windows that the examples before opened themselves and left open.")

(defun close-example (closed)
  (loop repeat 3
        until (closed-p closed)
        do (ask-to-close)
           (wait-until (lambda () (closed-p closed)) :timeout 5))
  (unless (closed-p closed)
    (error "~A does not end when its window is closed" closed)))

(defun start-next-example ()
  (unless (wait-until (lambda () (not (member *win* (visible-windows) :test #'equal))))
    (error "The window ~A is still there" *win*))
  (setf *left-windows* (visible-windows))
  (with-open-file (stream (path "next-example" "txt")
                          :direction :output :if-exists :supersede)
    (write-line "go" stream)))

(defun run-round (name round busy make-bursts)
  "Return true if the pictures are right. MAKE-BURSTS is a function that returns the bursts,
or how many random inputs to send."
  (let ((opened (format nil "OPEN ~A ~D" name round))
        (closed (format nil "CLOSED ~A ~D" name round))
        (picture-right t)
        (*second-window* nil))
    (flet ((panes-reported-p ()
             (let ((lines (uiop:split-string (app-log) :separator '(#\Newline))))
               (find-if (lambda (line) (uiop:string-prefix-p "PANES " line))
                        (rest (member opened lines :test #'string=))))))
      (unless (wait-until (lambda () (or (not (app-alive-p))
                                         (and (panes-reported-p)
                                              (setf *win* (find-if-not (lambda (window)
                                                                            (member window *left-windows*
                                                                                    :test #'equal))
                                                                          (visible-windows)))))))
        (error "~A opened no window; visible: ~A, left by others: ~A"
               name (visible-windows) *left-windows*)))
    (when (app-alive-p)
      (if busy (sleep 1) (settle))
      (send `(("windowfocus" ,*win*)))
      (format t "~&ROUND ~A ~D~%" name round)
      (if (functionp make-bursts)
          (send-bursts (funcall make-bursts (panes)) closed busy)
          (send-all-bursts make-bursts closed busy (evenp (random 1000 *state*))))
      (unless busy
        (let ((picture (format nil "~A-~D" (substitute #\- #\: name) round)))
          (away)
          (settle)
          (unless (closed-p closed)
            (setf picture-right (check-picture picture)))
          (when (second-window-open-p)
            (let ((*win* *second-window*))
              (unless (check-picture (concatenate 'string picture "-second"))
                (setf picture-right nil))))))
      (when (app-alive-p)
        (close-second-window))
      (close-example closed)
      (when (and (app-alive-p) (log-lines-after-open-p "SECOND OPEN"))
        (unless (wait-until (lambda () (or (not (app-alive-p))
                                           (log-lines-after-open-p "SECOND CLOSED"))))
          (error "The second window of ~A does not close" name)))
      (when (app-alive-p)
        (start-next-example)))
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
            (unless (run-round name round busy (parse-integer inputs))
              (incf wrong)))))
      (unless (zerop wrong)
        (error "~D pictures differ from their repaint" wrong)))))
