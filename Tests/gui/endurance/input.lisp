(in-package "GUI-DRIVER")

;;; Arguments: random SEED STEPS, or steps FILE, or shrink FILE TEXT. See Tests/gui/README.md.
;;; A step is a list that names what a user does, with fractions between 0 and 1 for each choice.
;;; It means something in every state, so that any part of a script is a script as well.

(defvar *state*)
(defvar *requests* nil)
(defvar *replies* nil)
(defvar *request* 0)
(defvar *finds* '() "What was wrong in this run, latest first.")
(defvar *log-read* 0 "How much of the log of the application was looked at.")
(defvar *censuses* '() "What the application held at the end of each lap, latest first.")
(defvar *pictures* 0)

(defparameter *steps-per-minute* 45)
(defparameter *minutes-per-lap* 5)
(defparameter *most-frames* 5)

(define-condition run-is-over (error)
  ((reason :initarg :reason :reader reason))
  (:report (lambda (condition stream)
             (write-string (reason condition) stream))))

(defun find-wrong (control &rest arguments)
  (let ((text (format nil "~?" control arguments)))
    (format t "~&FIND ~A~%" text)
    (push text *finds*)))

(defun give-up (control &rest arguments)
  (let ((text (format nil "~?" control arguments)))
    (find-wrong "~A" text)
    (error 'run-is-over :reason text)))

;;; Requests

(defun output-file (name)
  (concatenate 'string (uiop:native-namestring *output*) name))

(defun read-reply (id)
  "The value of the reply ID, or NIL if it is not there yet, and whether it is."
  (loop for start = (file-position *replies*)
        for (line unfinished-p) = (multiple-value-list (read-line *replies* nil))
        while line
        when unfinished-p
          do (file-position *replies* start)
             (return (values nil nil))
        do (destructuring-bind (number value) (let ((*read-eval* nil)) (read-from-string line))
             (when (= number id)
               (return (values value t))))))

(defun send-request (operation &rest arguments)
  (with-standard-io-syntax
    (format *requests* "~S~%" (list* (incf *request*) operation arguments)))
  (finish-output *requests*)
  *request*)

(defun request (operation &rest arguments)
  (let ((id (apply #'send-request operation arguments)) (value nil) (replied nil))
    (wait-until (lambda ()
                  (unless (app-alive-p)
                    (give-up "dead: the application ended"))
                  (setf (values value replied) (read-reply id))
                  replied)
                :interval .01 :timeout 15)
    (unless replied
      (unless (eq operation :stacks)
        (request :stacks))
      (give-up "hang: no answer to ~S" (cons operation arguments)))
    value))

;;; Windows. The application and the driver know a window by different names, and its place on the
;;; screen is what both can see.

(defun x-geometry (id)
  (let ((values (make-hash-table :test #'equal)))
    (dolist (line (uiop:run-program (list "xdotool" "getwindowgeometry" "--shell" id)
                                    :output :lines :error-output nil :ignore-error-status t))
      (let ((position (position #\= line)))
        (when position
          (setf (gethash (subseq line 0 position) values) (subseq line (1+ position))))))
    (when (gethash "WIDTH" values)
      (mapcar (lambda (name) (parse-integer (gethash name values)))
              '("X" "Y" "WIDTH" "HEIGHT")))))

(defun x-window (window)
  "The X id of WINDOW, or NIL."
  (find-if (lambda (id)
             (let ((geometry (x-geometry id)))
               (and geometry
                    (every (lambda (one other) (<= (abs (- one other)) 2))
                           geometry (getf window :place)))))
           (reverse (visible-windows))))

(defun windows ()
  (request :windows))

(defun menu-p (window)
  (string= (getf window :kind) "MENU"))

(defun debugger-p (window)
  (string= (getf window :kind) "CLIM-DEBUGGER"))

(defun choose-element (list fraction)
  (when list
    (nth (min (1- (length list)) (floor (* fraction (length list)))) list)))

(defun pick-window (which)
  "WHICH is a fraction, the kind of a frame, or :NEWEST."
  (let ((windows (windows)))
    (etypecase which
      ((eql :newest) (first (last windows)))
      (string (find which windows :key (lambda (window) (getf window :kind))
                                  :test #'string= :from-end t))
      (real (choose-element windows which)))))

(defun send-input (&rest arguments)
  "The window may go away while the input is sent."
  (uiop:run-program (cons "xdotool" (mapcar #'princ-to-string arguments))
                    :output nil :error-output nil :ignore-error-status t))

(defun go-to-window (window)
  "Bring WINDOW to the front with the keyboard, and return its X id."
  (let ((id (x-window window)))
    (when id
      (unless (menu-p window)
        (send-input "windowraise" id "windowfocus" id)
        (settle))
      id)))

(defun targets (window)
  (let ((targets (request :targets (getf window :serial))))
    (if (listp targets) targets '())))

(defun pick-target (window what fraction)
  "WHAT is a kind of target, the text of one, or :ANY."
  (choose-element (remove-if-not (lambda (target)
                                   (destructuring-bind (kind text place flags) target
                                     (declare (ignore place flags))
                                     (or (eq what :any)
                                         (eq what kind)
                                         (and (stringp what) (string-equal what text)))))
                                 (targets window))
                    fraction))

(defun place-in (target x y)
  (destructuring-bind (x1 y1 x2 y2) (third target)
    (flet ((between (low high fraction)
             (min (1- high) (+ low (floor (* fraction (- high low)))))))
      (list (between x1 x2 x) (between y1 y2 y)))))

;;; Steps

(defun press (which what fraction x y button)
  (let* ((window (pick-window which))
         (target (and window (pick-target window what fraction)))
         (id (and target (go-to-window window))))
    (when (and id (or (= button 1) (menu-p window)
                      (and (= button 3) (member :menu (fourth target)))))
      (destructuring-bind (x y) (place-in target x y)
        (send-input "mousemove" "--window" id x y "sleep" ".03" "mousedown" button
                    "sleep" ".03" "mouseup" button)))))

(defun drag (which what fraction x1 y1 x2 y2 button)
  (let* ((window (pick-window which))
         (target (and window (pick-target window what fraction)))
         (id (and target (go-to-window window))))
    (when id
      (destructuring-bind ((x1 y1) (x2 y2)) (list (place-in target x1 y1) (place-in target x2 y2))
        (send-input "mousemove" "--window" id x1 y1 "sleep" ".03" "mousedown" button "sleep" ".03"
                    "mousemove" "--window" id (floor (+ x1 x2) 2) (floor (+ y1 y2) 2)
                    "sleep" ".03"
                    "mousemove" "--window" id x2 y2 "sleep" ".03" "mouseup" button)))))

(defun turn-wheel (which fraction button count)
  (let* ((window (pick-window which))
         (target (and window (pick-target window :pane fraction)))
         (id (and target (go-to-window window))))
    (when id
      (destructuring-bind (x y) (place-in target 1/2 1/2)
        (send-input "mousemove" "--window" id x y "click" "--repeat" count "--delay" 15 button)))))

(defun press-keys (which keys)
  (let* ((window (pick-window which)) (id (and window (go-to-window window))))
    (when id
      (apply #'send-input "key" "--delay" 15 keys))))

(defun type-text (which text)
  (let* ((window (pick-window which)) (id (and window (go-to-window window))))
    (when id
      (send-input "type" "--delay" 8 text))))

(defun change-size (which width height)
  (let* ((window (pick-window which)) (id (and window (not (menu-p window)) (x-window window))))
    (when id
      (send-input "windowsize" id width height))))

(defun change-place (which x y)
  (let* ((window (pick-window which)) (id (and window (not (menu-p window)) (x-window window))))
    (when id
      (send-input "windowmove" id x y))))

(defun frame-p (window)
  (not (or (menu-p window) (getf window :called) (debugger-p window))))

(defun open-frame (kind argument)
  (when (< (count-if #'frame-p (windows)) *most-frames*)
    (request :open kind argument)))

(defun close-frame (window)
  "Close WINDOW and fail if it stays."
  (let ((serial (getf window :serial)))
    (request :close serial)
    (unless (wait-until (lambda ()
                          (not (find serial (windows) :key (lambda (other) (getf other :serial)))))
                        :timeout 8)
      (request :ping serial)
      (find-wrong "does not close: ~A" (getf window :kind))
      nil)))

(defun close-one (which)
  "Close a frame, but not while a dialog or a menu is open: they belong to some frame."
  (let ((windows (windows)))
    (when (every #'frame-p windows)
      (let ((window (choose-element (rest windows) which)))
        (when window
          (close-frame window))))))

;;; Checks

(defun check-log ()
  "Take the errors from the part of the log that is new."
  (let* ((log (app-log)) (new (subseq log (min *log-read* (length log)))))
    (setf *log-read* (length log))
    (loop for before = "" then line
          for (line next) on (uiop:split-string new :separator '(#\Newline)) do
      (cond ((search "<INFO>" before))
            ((uiop:string-prefix-p "FIND " line)
             (find-wrong "~A" (subseq line (length "FIND "))))
            ((uiop:string-prefix-p "PLANNED " line))
            ((and (some (lambda (word) (search word line :test #'char-equal))
                        '("warning" "corrupt" "exhausted" "unhandled" "badwindow" "baddrawable"))
                  (not (digit-char-p (char (string-left-trim " " (format nil "~A " line)) 0))))
             (find-wrong "log: ~A~@[ ~A~]" line
                         (when (uiop:string-suffix-p line "WARNING:")
                           (string-left-trim " " (or next "")))))))))

(defun check-windows-answer ()
  (dolist (window (windows))
    (request :ping (getf window :serial))))

(defun calm-down ()
  "Leave the debuggers, dialogs and menus. They are closed from the last one opened to the first."
  (loop repeat 25
        for window = (find-if-not #'frame-p (windows) :from-end t)
        while window
        do (cond ((menu-p window)
                  (format t "~&MENU ~S~%" window)
                  (let ((owner (find (getf window :owner) (windows)
                                     :key (lambda (other) (getf other :serial)))))
                    (when owner
                      (go-to-window owner)))
                  (send-input "key" "Escape")
                  (settle)
                  (when (find (getf window :serial) (windows)
                              :key (lambda (other) (getf other :serial)))
                    (find-wrong "Escape does not close a menu: ~S" window)
                    (send-input "mousemove" 1270 890 "click" 1)))
                 (t (close-frame window)))
           (settle)
        finally (when window
                  (check-windows-answer)
                  (request :stacks)
                  (give-up "dialogs do not end: ~S" (windows)))))

(defun snap-window (id name)
  (send-input "windowraise" id "windowfocus" id "mousemove" 1279 899)
  (settle)
  (let ((*win* id))
    (snap name)))

(defun windows-from-the-top ()
  (let ((ids (reverse (visible-windows))))
    (sort (windows) #'< :key (lambda (window)
                               (or (position (x-window window) ids :test #'equal) 0)))))

;;; The random circles of GADGET-TEST are others after each repaint.
(defparameter *changing-pictures* '("GADGET-TEST"))

(defun different-pixels (before after)
  "Pixels of differences that are at least two pixels thick. Lines that are clipped in two ways may
differ in single dots."
  (parse-integer
   (uiop:run-program
    (list "magick" (path before) (path after) "-colorspace" "sRGB" "-type" "TrueColor"
          "-compose" "difference" "-composite" "-channel" "RGB" "-separate" "+channel"
          "-evaluate-sequence" "max" "-threshold" "0" "-morphology" "Open" "Rectangle:2x2"
          "-precision" "12" "-format" "%[fx:round(mean*w*h)]" "info:")
    :output :string)))

(defun check-pictures ()
  "Each window must show after a repaint what it showed before. A window that was covered is
repainted when it comes to the front, so the one in front is the first."
  (dolist (window (windows-from-the-top))
    (let ((id (x-window window)) (kind (getf window :kind)))
      (cond ((null id)
             (find-wrong "place: ~A is not where it thinks, ~S" kind (getf window :place)))
            ((member kind *changing-pictures* :test #'string=))
            (t
             (let* ((before (format nil "~4,'0D-~A" (incf *pictures*) kind))
                    (after (concatenate 'string before "-repainted")))
               (snap-window id before)
               (request :repaint (getf window :serial))
               (snap-window id after)
               (cond ((zerop (different-pixels before after))
                      (uiop:delete-file-if-exists (path before))
                      (uiop:delete-file-if-exists (path after)))
                     (t (find-wrong "picture: ~A differs from its repaint, ~A" kind before)))))))))

(defun check-minute ()
  (calm-down)
  (check-windows-answer)
  (check-pictures)
  (format t "~&CENSUS ~S~%" (request :census nil)))

(defparameter *steady-things*
  '((:threads 0) (:files 0) (:frames 2) ("WINDOW" 0) ("PIXMAP" 2) ("GC" 6) ("PICTURE" 4)
    ("CURSOR" 2) (:sheets 40) (:pixmaps 2) (:heap 6000))
  "What must not grow from lap to lap, and by how much it may differ from the least of the laps
before. The heap is in KB. Colormaps are left out: the SDL library keeps one for each closed window.")

(defun thing-in (thing census)
  (loop for (name count) on census by #'cddr
        when (string= name thing) return count
        finally (return 0)))

(defun check-growth ()
  "A thing grows if each of the last three laps ended with more of it than the one before, and it
is more than what is allowed. In the first lap caches and the heap get their size, so it does not
count."
  (when (>= (length *censuses*) 5)
    (destructuring-bind (last third second first &rest others) *censuses*
      (declare (ignore others))
      (loop for (thing allowed) in *steady-things*
            for (a b c d) = (mapcar (lambda (census) (thing-in thing census))
                                    (list first second third last))
            when (and (< a b c d) (> (- d a) allowed))
              do (find-wrong "growth: ~A ~D ~D ~D ~D" thing a b c d)))))

(defun check-lap ()
  "Close everything except one empty Listener and count what is left."
  (calm-down)
  (check-windows-answer)
  (loop for window in (reverse (windows))
        unless (and (string= (getf window :kind) "LISTENER")
                    (= (getf window :serial)
                       (loop for other in (windows)
                             when (string= (getf other :kind) "LISTENER")
                               minimize (getf other :serial))))
          do (close-frame window))
  (unless (windows)
    (request :open :listener 0)
    (wait-until #'windows))
  (settle)
  (press-keys "LISTENER" '("ctrl+alt+shift+BackSpace"))
  (settle)
  (loop repeat 3
        do (type-text "LISTENER" (format nil "0~%"))
           (settle))
  (type-text "LISTENER" (format nil ",Clear Output History~%"))
  (settle)
  (push (request :census t) *censuses*)
  (format t "~&LAP ~D ~S~%" (length *censuses*) (first *censuses*))
  (check-growth))

(defun do-step (step)
  (destructuring-bind (operation &rest arguments) step
    (ecase operation
      (:open (apply #'open-frame arguments))
      (:close (apply #'close-one arguments))
      (:press (apply #'press arguments))
      (:drag (apply #'drag arguments))
      (:wheel (apply #'turn-wheel arguments))
      (:keys (press-keys (first arguments) (rest arguments)))
      (:type (apply #'type-text arguments))
      (:size (apply #'change-size arguments))
      (:move (apply #'change-place arguments))
      (:minute (check-minute))
      (:lap (check-lap)))))

;;; The user

(defun pick (sequence)
  (elt sequence (random (length sequence) *state*)))

(defun chance (percent)
  (< (random 100 *state*) percent))

(defun fraction ()
  (/ (random 1000 *state*) 1000))

(defun line (which text)
  `(:type ,which ,(format nil "~A~%" text)))

(defparameter *listener-lines*
  '("(+ 1 2)" "(list 1 2 3)" "(values 1 2 3)" "'(a (b c) \"d\")" "(find-class 'integer)"
    "(make-hash-table)" "(endurance:fill-lines 5)" "(endurance:fill-lines 60)"
    "(endurance:sample-graph 3)" "(endurance:sample-graph 5)" "(endurance:sample-table 12)"
    "(endurance:sample-table 40)" "*" "(loop for i below 30 collect i)"
    ",Show Directory" ",Show Directory sub/" ",Show File two.txt" ",Display Image good.png"
    ",Show Class Slots sheet" ",Show Class Superclasses integer" ",Show Class Subclasses stream"
    ",Show Generic Function handle-event" ",Show Used Packages" ",Apropos presentation-typep"
    ",Room" ",Load File one.lisp" ",Clear Output History" ",List Systems" ",Up Directory"
    ",Push Directory sub/" ",Pop Directory" ",Display Directory Stack"
    "(clim:notify-user clim:*application-frame* \"Hello\")"
    "(clim:menu-choose '(1 2 3))" "(clim:accept 'integer)" "12"
    "(clim:accepting-values (*standard-output*) (clim:accept 'integer :default 3))"
    "(clim:accepting-values (*query-io* :own-window t) (clim:accept 'string :default \"a\"))"
    "" "(" ")"))

(defparameter *failing-lines*
  '("(endurance:fail)" "(endurance:fail-deep 12)" "(car 1)" "unbound-variable" "(undefined-one)"
    "(error \"planned\")" "(/ 1 0)" "(break)"))

(defparameter *keys*
  '("a" "z" "1" "space" "Return" "Tab" "BackSpace" "Escape" "Left" "Right" "Up" "Down" "Home"
    "End" "Prior" "Next" "ctrl+a" "ctrl+e" "ctrl+k" "ctrl+y" "ctrl+f" "ctrl+b" "alt+b" "alt+f"
    "alt+p" "alt+n" "ctrl+space" "ctrl+slash" "ctrl+c"))

(defun use-listener ()
  (case (random 10 *state*)
    ((0 1 2 3 4) (list (line "LISTENER" (pick *listener-lines*))))
    (5 (list (line "LISTENER" (pick *failing-lines*))))
    (6 `((:press "LISTENER" :presentation ,(fraction) 1/2 1/2 1)))
    (7 `((:press "LISTENER" :presentation ,(fraction) 1/2 1/2 3)
         ,@(if (chance 60)
               `((:press :newest :presentation ,(fraction) 1/2 1/2 1))
               `((:keys :newest "Escape")))))
    (8 `((:type "LISTENER" ,(pick '("(list 1" ",Show D" "abc" "\"text\"")))
         (:keys "LISTENER" ,@(loop repeat 6 collect (pick *keys*)))
         (:keys "LISTENER" "ctrl+alt+shift+BackSpace")))
    (t `((:press "LISTENER" ,(pick '("Listener" "Lisp" "Filesystem" "Show")) 0 1/2 1/2 1)
         (:keys :newest "Escape")))))

(defun use-address-book ()
  (case (random 6 *state*)
    ((0 1) `((:press "ADDRESS-BOOK" "ADDRESS" ,(fraction) 1/2 1/2 1)))
    (2 `((:press "ADDRESS-BOOK" ,(pick '("ADDRESS-NAME" "ADDRESS-ADDRESS" "ADDRESS-NUMBER"))
                 0 1/2 1/2 1)
         ,(line "ADDRESS-BOOK" (pick '("Ada Byron" "12 High Street" "" "555-0100")))))
    (3 `((:press "ADDRESS-BOOK" "New" 0 1/2 1/2 1)
         (:press "ADDRESS-BOOK" :presentation ,(fraction) 1/2 1/2 1)
         ,(line "ADDRESS-BOOK" (pick '("Alan Kay" "Grace Hopper" "x")))
         (:keys "ADDRESS-BOOK" ,(pick '("ctrl+bracketright" "Escape" "ctrl+Return" "Tab")))))
    (4 `((:press "ADDRESS-BOOK" "ADDRESS" ,(fraction) 1/2 1/2 3)
         (:press :newest :presentation ,(fraction) 1/2 1/2 1)))
    (t `((:press "ADDRESS-BOOK" :any ,(fraction) ,(fraction) ,(fraction) 1)
         (:keys "ADDRESS-BOOK" ,(pick '("ctrl+bracketright" "Return" "ctrl+c")))))))

(defun use-fig ()
  (case (random 8 *state*)
    (0 `((:press "CLIM-FIG" ,(pick '("Point" "Line" "Arrow" "Rectangle" "Ellipse" "Bezier" "Fill"
                                     "Constrict" "Round Cap/Joint"))
                 0 1/2 1/2 1)))
    (1 `((:press "CLIM-FIG" " " ,(fraction) 1/2 1/2 1)))
    (2 `((:press "CLIM-FIG" ,(pick '("Undo" "Undo" "Redo" "Clear")) 0 1/2 1/2 1)))
    (3 `((:drag "CLIM-FIG" "CANVAS" 0 ,(fraction) ,(fraction) ,(fraction) ,(fraction) 3)))
    (4 `((:drag "CLIM-FIG" "Line Width" 0 ,(fraction) 1/2 ,(/ (fraction) 4) 1/2 1)))
    (t `((:drag "CLIM-FIG" "CANVAS" 0 ,(fraction) ,(fraction) ,(fraction) ,(fraction) 1)))))

(defun use-inspector ()
  (case (random 6 *state*)
    ((0 1 2) `((:press "INSPECTOR" :presentation ,(fraction) 1/2 1/2 1)))
    (3 `((:press "INSPECTOR" :presentation ,(fraction) 1/2 1/2 3)
         ,@(if (chance 50)
               `((:press :newest :presentation ,(fraction) 1/2 1/2 1))
               `((:keys :newest "Escape")))))
    (4 `((:keys "INSPECTOR" "ctrl+i")))
    (t `((:wheel "INSPECTOR" ,(fraction) ,(pick '(4 5)) ,(random 6 *state*))))))

(defun use-troubles ()
  (case (random 7 *state*)
    (0 `((:press "TROUBLES" ,(pick '("Callback" "Fail" "Display")) 0 1/2 1/2 1)))
    (1 `((:press "TROUBLES" ,(pick '("Count" "Layout")) 0 1/2 1/2 1)))
    (2 `((:press "TROUBLES" "INTEGER" ,(fraction) 1/2 1/2 1)))
    (3 `((:press "TROUBLES" ,(pick '("Window" "File" "Notify")) 0 1/2 1/2 1)
         (:press :newest :any ,(fraction) 1/2 1/2 1)
         (:type :newest "7")
         (:press :newest ,(pick '("OK" "Cancel" "Exit")) 0 1/2 1/2 1)))
    (4 `((:press "TROUBLES" "Inline" 0 1/2 1/2 1)
         (:press "TROUBLES" :any ,(fraction) 1/2 1/2 1)
         (:type "TROUBLES" ,(format nil "4~%"))
         (:press "TROUBLES" ,(pick '("OK" "Cancel" "Exit")) 0 1/2 1/2 1)))
    (5 `((:press "TROUBLES" "Choose" 0 1/2 1/2 1)
         (:press :newest :presentation ,(fraction) 1/2 1/2 1)
         (:keys :newest "Escape")))
    (t (list (line "TROUBLES" (pick '("Count" "Pick 3" "Fail" "Pick x" "Layout" "Co")))))))

(defun use-debugger ()
  (case (random 6 *state*)
    ((0 1) `((:press "CLIM-DEBUGGER" "STACK-FRAME" ,(fraction) 1/2 1/2 1)))
    (2 `((:keys "CLIM-DEBUGGER" ,(pick '("m" "alt+n" "alt+p" "Tab" "r" "ctrl+i")))))
    (3 `((:press "CLIM-DEBUGGER" "RESTART" ,(fraction) 1/2 1/2 1)))
    (4 `((:wheel "CLIM-DEBUGGER" 0 ,(pick '(4 5)) ,(1+ (random 8 *state*)))))
    (t `((:keys "CLIM-DEBUGGER" ,(pick '("q" "0")))))))

(defun use-any-window ()
  (let ((window (fraction)))
    (case (random 8 *state*)
      ((0 1) `((:size ,window ,(+ 160 (random 900 *state*)) ,(+ 120 (random 700 *state*)))))
      (2 `((:move ,window ,(random 500 *state*) ,(random 350 *state*))))
      (3 `((:wheel ,window ,(fraction) ,(pick '(4 5)) ,(1+ (random 8 *state*)))))
      (4 `((:drag ,window :gadget ,(fraction) ,(fraction) ,(fraction) ,(fraction) ,(fraction) 1)))
      (5 `((:keys ,window ,@(loop repeat (1+ (random 5 *state*)) collect (pick *keys*)))))
      (t `((:press ,window :gadget ,(fraction) ,(fraction) ,(fraction) 1))))))

(defun open-something ()
  `((:open ,(pick '(:address-book :fig :troubles :inspector :inspector :listener :gadgets
                    :methods :checkers :drawing :tables :scigraph :address-book :fig :troubles))
           ,(random 4 *state*))
    (:move :newest ,(random 400 *state*) ,(random 250 *state*))))

(defun random-action ()
  "The steps of one thing that a user does."
  (let ((kind (random 100 *state*)))
    (cond ((< kind 9) (open-something))
          ((< kind 13) `((:close ,(fraction))))
          ((< kind 33) (use-listener))
          ((< kind 43) (use-address-book))
          ((< kind 56) (use-fig))
          ((< kind 66) (use-inspector))
          ((< kind 76) (use-troubles))
          ((< kind 84) (use-debugger))
          (t (use-any-window)))))

(defun random-script (seed count)
  "Actions with a check after each minute and the end of a lap after some minutes."
  (let ((*state* (sb-ext:seed-random-state seed)) (steps '()) (minutes 0))
    (loop for since = 0 then (+ since (length action))
          for action = (random-action)
          while (< (length steps) count)
          do (setf steps (revappend action steps))
             (when (>= since *steps-per-minute*)
               (push (if (zerop (mod (incf minutes) *minutes-per-lap*)) '(:lap) '(:minute)) steps)
               (setf since 0)))
    (nreverse (list* '(:lap) '(:minute) steps))))

;;; Running a script

(defun connect ()
  (unless (wait-until (lambda () (probe-file (output-file "replies")))
                      :timeout 30)
    (give-up "The application does not answer"))
  (setf *requests* (open (output-file "requests") :direction :output :if-exists :append
                                              :external-format :utf-8)
        *replies* (open (output-file "replies") :external-format :utf-8)
        *request* 0
        *log-read* (search "READY" (app-log))
        *censuses* '()))

(defun play (steps)
  "Run STEPS. The return value is false if the application cannot be used any more."
  (handler-case
      (loop for step in steps
            for number from 1
            do (let ((*print-pretty* nil))
                 (format t "~&~D ~S~%" number step))
               (do-step step)
               (unless (app-alive-p)
                 (give-up "dead: the application ended"))
               (settle)
               (check-log)
            finally (return t))
    (run-is-over () nil)
    (error (condition)
      (find-wrong "driver: ~A" (substitute #\Space #\Newline (princ-to-string condition)))
      nil)))

(defun end-application (usable)
  (when usable
    (calm-down)
    (mapc #'close-frame (reverse (windows)))
    (settle))
  (check-log)
  (when (app-alive-p)
    (send-request :stop))
  (close *replies*)
  ;; The pipe may have no reader any more.
  (close *requests* :abort t))

(defun write-script (name steps)
  (with-open-file (stream (path name "lisp") :direction :output :if-exists :supersede)
    (with-standard-io-syntax
      (format stream "~{~S~%~}" steps))))

(defun read-script (file)
  (with-standard-io-syntax
    (let ((*read-eval* nil))
      (uiop:read-file-forms file))))

(defun run-script (steps)
  "Run STEPS in the application that was started, and return what was wrong."
  (setf *finds* '())
  (connect)
  (end-application (play steps))
  (reverse *finds*))

;;; Shrinking

(defun start-again ()
  (when (app-alive-p)
    (uiop:terminate-process *proc* :urgent t))
  (uiop:wait-process *proc*)
  (dolist (name '("requests" "replies"))
    (uiop:delete-file-if-exists (output-file name)))
  (setf *win* nil)
  (launch))

(defun shows-p (steps text)
  (let ((finds (run-script steps)))
    (start-again)
    (some (lambda (find) (search text find)) finds)))

(defun without (steps start end)
  (append (subseq steps 0 start) (nthcdr end steps)))

(defun shrink (steps text)
  "Leave out what is not needed for a find that contains TEXT."
  (unless (shows-p steps text)
    (error "The script does not show ~S" text))
  (loop with size = (ceiling (length steps) 2)
        do (loop with start = 0
                 while (< start (length steps))
                 do (let ((shorter (without steps start (min (length steps) (+ start size)))))
                      (cond ((and shorter (shows-p shorter text))
                             (setf steps shorter)
                             (write-script "shrunk" steps)
                             (format t "~&SHRUNK to ~D steps~%" (length steps)))
                            (t (incf start size)))))
        until (= size 1)
        do (setf size (ceiling size 2)))
  steps)

(defun fail-if-wrong (finds)
  (when finds
    (error "~D find~:P:~{~%  ~A~}" (length finds) (remove-duplicates finds :test #'string=))))

(defun exercise ()
  (destructuring-bind (mode first &optional second) *arguments*
    (cond ((string= mode "random")
           (let ((steps (random-script (parse-integer first) (parse-integer second))))
             (write-script "steps" steps)
             (fail-if-wrong (run-script steps))))
          ((string= mode "steps")
           (fail-if-wrong (run-script (read-script first))))
          ((string= mode "shrink")
           (format t "~&~{~S~%~}" (shrink (read-script first) second)))
          (t (error "Unknown mode ~A" mode)))))
