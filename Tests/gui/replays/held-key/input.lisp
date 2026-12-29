(in-package "GUI-DRIVER")

(defvar *wrong* 0)

(defun key-lines ()
  (remove-if-not (lambda (line)
                   (or (uiop:string-prefix-p "PRESS" line) (uiop:string-prefix-p "RELEASE" line)))
                 (uiop:split-string (app-log) :separator '(#\Newline))))

(defun without-doubles (lines)
  "LINES with each run of repeated presses as one line."
  (loop for (line next) on lines
        unless (and (equal line next) (uiop:string-suffix-p line "REPEAT"))
          collect line))

(defun check (name expected function &rest others)
  "FUNCTION has to give the lines EXPECTED or one of the lists OTHERS."
  (let ((start (length (key-lines))))
    (funcall function)
    (pause .3)
    (let ((found (without-doubles (nthcdr start (key-lines)))))
      (let ((right-p (member found (cons expected others) :test #'equal)))
        (format t "~&~:[WRONG~;ok   ~] ~A: ~{~A~^, ~}~%" right-p name found)
        (unless right-p
          (incf *wrong*))))))

(defun hold (&rest keys)
  (dolist (key keys) (xd "keydown" key))
  (sleep 1.2)
  (dolist (key (reverse keys)) (xd "keyup" key)))

(defun root ()
  (let ((line (find "ROOT " (uiop:split-string (app-log) :separator '(#\Newline))
                    :test #'uiop:string-prefix-p)))
    (subseq line 5)))

(defun exercise ()
  (settle)
  (xd (if (window-manager) "windowactivate" "windowfocus") *win*)
  (click 150 50)
  (check "a key without a character" '("PRESS UP" "PRESS UP REPEAT" "RELEASE UP")
         (lambda () (hold "Up")))
  (check "a key with a command" '("PRESS RETURN" "PRESS RETURN REPEAT" "RELEASE RETURN")
         (lambda () (hold "Return")))
  (check "a modifier" '("PRESS LSHIFT" "RELEASE LSHIFT")
         (lambda () (hold "Shift_L")))
  (check "a key with a modifier"
         '("PRESS LCTRL" "PRESS D" "PRESS D REPEAT" "RELEASE D" "RELEASE LCTRL")
         (lambda () (hold "Control_L" "d")))
  (check "a letter" (when (string= (uiop:getenv "GUI_BACKEND") "clx")
                      '("PRESS D" "PRESS D REPEAT" "RELEASE D"))
         (lambda () (hold "d")))
  (check "two quick presses" '("PRESS UP" "RELEASE UP" "PRESS UP" "RELEASE UP")
         (lambda () (xd "key" "--delay" 2 "Up" "Up")))
  ;; SDL2 sends a release when the keyboard leaves and does not mark the first press after it
  ;; comes back, which does not always arrive.
  (check "a key held while the keyboard is away"
         (if (string= (uiop:getenv "GUI_BACKEND") "clx")
             '("PRESS UP" "PRESS UP REPEAT" "RELEASE UP")
             '("PRESS UP" "PRESS UP REPEAT" "RELEASE UP" "PRESS UP REPEAT" "RELEASE UP"))
         (lambda ()
           (xd "keydown" "Up")
           (sleep .9)
           (xd "windowfocus" (root))
           (sleep .3)
           (xd "windowfocus" *win*)
           (sleep .3)
           (xd "keyup" "Up"))
         (when (string= (uiop:getenv "GUI_BACKEND") "sdl2")
           '("PRESS UP" "PRESS UP REPEAT" "RELEASE UP"
             "PRESS UP" "PRESS UP REPEAT" "RELEASE UP")))
  (check "a press after that" '("PRESS UP" "RELEASE UP") (lambda () (xd "key" "Up")))
  (xd "key" "F10")
  (unless (zerop *wrong*)
    (error "~D of 8 checks went wrong" *wrong*)))
