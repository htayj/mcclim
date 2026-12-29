(in-package "GUI-DRIVER")

(defvar *wrong* 0)
(defvar *foreign*)

(defun sdl2-p ()
  (string= (uiop:getenv "GUI_BACKEND") "sdl2"))

(defun key-lines ()
  (remove-if-not (lambda (line)
                   (some (lambda (prefix) (uiop:string-prefix-p prefix line))
                         '("PRESS" "RELEASE" "TEXT" "FIELD" "OPEN TEXT")))
                 (uiop:split-string (app-log) :separator '(#\Newline))))

(defun without-doubles (lines)
  "LINES with each run of repeated presses, with their texts, as one."
  (loop with result = '()
        for line in lines
        do (push line result)
           (loop for size in '(1 2)
                 when (and (<= (* 2 size) (length result))
                           (equal (subseq result 0 size) (subseq result size (* 2 size)))
                           (equal "PRESS REPEAT" (nth (1- size) result))
                           (not (equal "RELEASE" (first result))))
                   do (setf result (nthcdr size result)))
        finally (return (nreverse result))))

(defun check (name expected function)
  "CLX has no text input, so the texts in EXPECTED are for SDL2 only."
  (let ((start (length (key-lines)))
        (expected (if (sdl2-p)
                      expected
                      (remove-if (lambda (line) (uiop:string-prefix-p "TEXT" line)) expected))))
    (funcall function)
    (pause .3)
    (let* ((found (without-doubles (nthcdr start (key-lines))))
           (right-p (equal found expected)))
      (format t "~&~:[WRONG~;ok   ~] ~A: ~{~A~^, ~}~%" right-p name found)
      (unless right-p
        (format t "      instead of ~{~A~^, ~}~%" expected)
        (incf *wrong*)))))

(defun down (key) (xd "keydown" key))
(defun up (key) (xd "keyup" key))

(defun focus (window)
  (xd (if (window-manager) "windowactivate" "windowfocus") window))

(defun away () (focus *foreign*) (sleep .3))
(defun back () (focus *win*) (sleep .3))

(defun check-pairs ()
  (check "a letter" '("PRESS" "TEXT 0079" "RELEASE") (lambda () (key "y")))
  (check "a held letter" '("PRESS" "TEXT 0079" "PRESS REPEAT" "TEXT 0079" "RELEASE")
         (lambda () (down "y") (sleep .9) (up "y")))
  (check "two letters at once"
         '("PRESS" "TEXT 0079" "PRESS" "TEXT 0064" "RELEASE" "RELEASE")
         (lambda () (down "y") (down "d") (up "y") (up "d")))
  (check "one letter three times, quickly"
         '("PRESS" "TEXT 0079" "RELEASE" "PRESS" "TEXT 0079" "RELEASE" "PRESS" "TEXT 0079" "RELEASE")
         (lambda () (xd "key" "--delay" 2 "y" "y" "y")))
  (check "a key without a text" '("PRESS" "RELEASE") (lambda () (key "Up")))
  (check "a command" '("PRESS" "PRESS" "RELEASE" "RELEASE") (lambda () (key "ctrl+d"))))

(defun check-layouts ()
  "The keys are given by their place, as numbers of the X server."
  (loop for (layout . keys) in '(("ru" (29 "043D") (34 "0445"))
                                 ("de" (29 "007A") (34 "00FC") (20 "00DF"))
                                 ("fr" (24 "0061") (10 "0026"))
                                 ("us" (29 "0079")))
        do (uiop:run-program (list "setxkbmap" layout))
           (sleep .5)
           (loop for (key text) in keys
                 do (check (format nil "key ~D of the layout ~A" key layout)
                           (list "PRESS" (format nil "TEXT ~A" text) "RELEASE")
                           (lambda () (key key))))))

(defun check-held-keys (key &rest text)
  "The keyboard comes while KEY is down. SDL2 gives a release when the keyboard leaves."
  (flet ((check (what expected function)
           (check (format nil "~A ~A" key what) expected function)))
    (let* ((new `("PRESS" ,@text))
           (again `("PRESS REPEAT" ,@text))
           (end '("RELEASE")))
      (check "held while the keyboard is away"
             `(,@new ,@again ,@(when (sdl2-p) `(,@end ,@again)) ,@end)
             (lambda () (down key) (sleep .9) (away) (back) (up key)))
      (check "pressed in another window and held" `(,@again ,@end)
             (lambda () (away) (down key) (sleep .1) (focus *win*) (sleep .9) (up key)))
      (check "let go in the other window" `(,@new ,@end)
             (lambda () (away) (down key) (sleep .1) (up key) (back) (key key)))
      (check "held at the first of two visits" `(,@new ,@end)
             (lambda ()
               (away) (down key) (sleep .1) (focus *win*) (sleep .1) (away) (up key) (back)
               (key key)))
      ;; A window manager gives the keyboard later, so the press can still go to the other window.
      (unless (window-manager)
        (check "pressed right after the keyboard came" `(,@new ,@end)
               (lambda ()
                 (away) (xd "windowfocus" *win* "keydown" key) (sleep .1) (up key)))))))

(defun check-composition ()
  (when (sdl2-p)
    (check "text input turned off" '("PRESS" "OPEN TEXT \"\"" "RELEASE") (lambda () (key "F8")))
    (check "a composition given up" '("PRESS" "OPEN TEXT \"\"" "RELEASE") (lambda () (key "F9")))
    (check "a letter after that" '("PRESS" "TEXT 0079" "RELEASE") (lambda () (key "y")))))

(defun exercise ()
  (settle)
  ;; Xdotool fails while there is no such window.
  (setf *foreign* (or (wait-until (lambda ()
                                    (ignore-errors
                                     (first (xd "search" "--onlyvisible" "--name" "Foreign")))))
                      (error "The other window is missing")))
  (back)
  (click 150 50)
  (check-pairs)
  (check-layouts)
  (check-composition)
  (xd "mousemove" 700 400)
  (check-held-keys "Up")
  (check-held-keys "y" "TEXT 0079")
  (click 150 150)
  (check "a pane that does not ask" (if (sdl2-p) '("TEXT 0079") '("PRESS" "RELEASE"))
         (lambda () (key "y")))
  (click 150 220)
  (check "a text field" '("FIELD \"y\"" "FIELD \"yd\"") (lambda () (key "y" "d")))
  (click 150 50)
  (key "F10")
  (unless (zerop *wrong*)
    (error "~D checks went wrong" *wrong*)))
