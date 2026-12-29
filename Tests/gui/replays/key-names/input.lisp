(in-package "GUI-DRIVER")

;;; One table for all backends: the key for xdotool, and the name, the character and the
;;; modifiers of the event. What differs on purpose has a second list for SDL2, where
;;; :TEXT stands for text input without a key event.
(defparameter *keys*
  `(,@(loop for number from 1 to 12
            collect (list (format nil "F~D" number)
                          (format nil ":F~D NIL 0~A" number
                                  (case number
                                    (1 " HELP") (2 " EDIT") (3 " POSSIBILITIES") (t "")))))
    ("Up" ":UP NIL 0") ("Down" ":DOWN NIL 0") ("Left" ":LEFT NIL 0") ("Right" ":RIGHT NIL 0")
    ("Home" ":HOME NIL 0") ("End" ":END NIL 0")
    ("Prior" ":PAGE-UP NIL 0") ("Next" ":PAGE-DOWN NIL 0")
    ("Insert" ":INSERT NIL 0") ("Delete" ":DELETE #\\Rubout 0")
    ("Escape" ":ESCAPE #\\Esc 0")
    ("Tab" ":TAB #\\Tab 0") ("shift+Tab" ":TAB #\\Tab 256")
    ("Return" ":RETURN #\\Return 0") ("BackSpace" ":BACKSPACE #\\Backspace 0")
    ("Menu" ":MENU NIL 0") ("Print" ":PRINT NIL 0") ("Pause" ":PAUSE NIL 0")
    ("Scroll_Lock" ":SCROLL-LOCK NIL 0") ("Caps_Lock" ":CAPS-LOCK NIL 0")
    ("Caps_Lock" ":CAPS-LOCK NIL 0")
    ("Shift_L" ":LSHIFT NIL 256") ("Shift_R" ":RSHIFT NIL 256")
    ("Control_L" ":LCTRL NIL 512") ("Control_R" ":RCTRL NIL 512")
    ("Alt_L" ":LALT NIL 1024") ("Alt_R" ":RALT NIL 1024")
    ("Super_L" ":LSUPER NIL 2048") ("Super_R" ":RSUPER NIL 2048" ":RSUPER NIL 6144")
    ("ctrl+F1" ":F1 NIL 512") ("shift+F1" ":F1 NIL 256")
    ("space" ":SPACE #\\  0" :text) ("a" ":A #\\a 0" :text)
    ("ctrl+a" ":A #\\a 512") ("ctrl+shift+a" ":A #\\A 768")
    ("ctrl+underscore" ":_ #\\_ 768" ":- #\\_ 768")
    ("alt+less" ":< #\\< 1280" ":|,| #\\< 1280") ("ctrl+shift+Right" ":RIGHT NIL 768")
    ;; On SDL2 the letter comes as text, after the event of the Shift key.
    ("shift+a" ":A #\\A 256" ":LSHIFT NIL 256")))

(defparameter *keypad*
  '((79 ":KP-HOME NIL 0" ":KP-7 #\\7 0") (80 ":KP-UP NIL 0" ":KP-8 #\\8 0")
    (81 ":KP-PAGE-UP NIL 0" ":KP-9 #\\9 0") (83 ":KP-LEFT NIL 0" ":KP-4 #\\4 0")
    (84 ":KP-BEGIN NIL 0" ":KP-5 #\\5 0") (85 ":KP-RIGHT NIL 0" ":KP-6 #\\6 0")
    (87 ":KP-END NIL 0" ":KP-1 #\\1 0") (88 ":KP-DOWN NIL 0" ":KP-2 #\\2 0")
    (89 ":KP-PAGE-DOWN NIL 0" ":KP-3 #\\3 0") (90 ":KP-INSERT NIL 0" ":KP-0 #\\0 0")
    (91 ":KP-DELETE #\\Rubout 0" ":KP-DECIMAL #\\. 0"))
  "The key code, and the event without and with Num Lock.")

(defparameter *keypad-operators*
  '((106 ":KP-DIVIDE #\\/ 0") (63 ":KP-MULTIPLY #\\* 0") (82 ":KP-SUBTRACT #\\- 0")
    (86 ":KP-ADD #\\+ 0") (125 ":KP-EQUAL #\\= 0")))

(defvar *wrong* 0)

(defun sdl2-p ()
  (string= (uiop:getenv "GUI_BACKEND") "sdl2"))

(defun place (name)
  (let ((prefix (format nil "PLACE-~A " name)))
    (let ((*read-eval* nil))
      (read-from-string (find prefix (uiop:split-string (app-log) :separator '(#\Newline))
                              :test #'uiop:string-prefix-p)
                        t nil :start (length prefix)))))

(defun last-key (start)
  (let ((line (find "KEY " (uiop:split-string (subseq (app-log) start) :separator '(#\Newline))
                    :test #'uiop:string-prefix-p :from-end t)))
    (if line (string-right-trim "." (subseq line 4)) :text)))

(defun check-key (key expected &optional (on-sdl2 expected))
  (let ((start (length (app-log)))
        (wanted (if (sdl2-p) on-sdl2 expected)))
    (xd "key" key)
    (settle)
    (let ((found (last-key start)))
      (format t "~&~:[WRONG~;ok   ~] ~12A ~30A~@[ instead of ~A~]~%"
              (equal found wanted) key found (unless (equal found wanted) wanted))
      (unless (equal found wanted)
        (incf *wrong*)))))

(defun check-value (value)
  (settle)
  (let ((line (find "FIELD " (uiop:split-string (app-log) :separator '(#\Newline))
                    :test #'uiop:string-prefix-p :from-end t)))
    (unless (equal line (format nil "FIELD ~S" value))
      (error "The text is ~A instead of ~S" line value))))

(defun line-after (key)
  "The line of the cursor in Drei after KEY."
  (let ((start (length (app-log))))
    (xd "key" key)
    (unless (wait-until (lambda () (search "LINE " (app-log) :start2 start)))
      (error "Drei did not get the key ~A" key))
    (settle)
    (let ((log (app-log)))
      (parse-integer log :start (+ 5 (search "LINE " log :from-end t)) :junk-allowed t))))

(defun check-paging (down up)
  (let* ((below (line-after down)) (above (line-after up)))
    (format t "~&Drei: ~A goes to line ~D, ~A to line ~D~%" down below up above)
    (assert (< 5 below))
    (assert (< above below))))

(defun check-escape-prefix ()
  "Escape and then V is Meta-V."
  (let ((below (line-after "Next")))
    (xd "key" "Escape")
    (settle)
    (let ((above (line-after "v")))
      (format t "~&Drei: Escape V goes from line ~D to line ~D~%" below above)
      (assert (< above below)))))

(defun exercise ()
  (settle)
  (xd "windowfocus" *win*)
  (apply #'click (place 'stream))
  (loop for (key . events) in *keys*
        do (apply #'check-key key events))
  (loop for (key event) in *keypad*
        do (check-key key event))
  (loop for (key event) in *keypad-operators*
        do (check-key key event :text))
  (check-key 104 ":KP-ENTER #\\Return 0")
  (check-key "Num_Lock" ":NUM-LOCK NIL 0")
  (loop for (key nil event) in *keypad*
        do (check-key key event :text))
  (unless (zerop *wrong*)
    (error "~D keys have a wrong event" *wrong*))
  (apply #'click (place 'field))
  (xd "key" 87 "key" 88 "key" 86 "key" 89 "key" 91 "key" 84)
  (check-value "12+3.5")
  (check-key-activates 104)
  (check-key-activates "shift+Return")
  (xd "key" "Num_Lock")
  (xd "key" 79 "key" 91)
  (check-value "2+3.5")
  (xd "key" "Escape" "key" "shift+Tab")
  (xd "key" "exclam")
  (check-value "!2+3.5")
  (xd "key" "BackSpace")
  (check-value "2+3.5")
  (xd "key" "ctrl+a" "key" "ctrl+d")
  (check-value "+3.5")
  (apply #'click (place 'editor))
  (check-paging "Next" "Prior")
  (check-paging 89 81)
  (check-escape-prefix)
  (xd "key" "shift+Return" "key" "shift+Tab" "key" "Escape" "key" "Escape" "key" "Up")
  (settle)
  (assert (not (search "CONTROL" (app-log))))
  (snap "end")
  (apply #'click (place 'quit)))

(defun check-key-activates (key)
  (let ((start (length (app-log))))
    (xd "key" key)
    (unless (wait-until (lambda () (search "ACTIVATED" (app-log) :start2 start)))
      (error "The key ~A does not activate the text field" key))))
