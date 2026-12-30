(in-package "GUI-DRIVER")

(defvar *places* 0)

(defun cursor-place ()
  "The number of the cursor in the input, and its place in the window."
  (settle)
  (key "F5")
  (let ((text (format nil "PLACE ~D " (incf *places*))))
    (wait-for-log text)
    (read-from-string (app-log) t nil :start (+ (length text) (search text (app-log))))))

(defun places (text)
  "The place before each character of TEXT, which was just typed, and the one behind it."
  (let ((places (list (cursor-place))))
    (loop repeat (length text)
          do (key "Left")
             (push (cursor-place) places))
    (key "End")
    (coerce places 'vector)))

(defun place-of (word text places &optional behind-p)
  (rest (aref places (+ (search word text) (if behind-p (length word) 0)))))

(defun mark (from to)
  (xd "mousemove" "--window" *win* (first from) (second from) "sleep" .1
      "mousedown" 1 "sleep" .1
      "mousemove" "--window" *win* (floor (+ (first from) (first to)) 2) (second to) "sleep" .1
      "mousemove" "--window" *win* (first to) (second to) "sleep" .1
      "mouseup" 1 "sleep" .1))

(defun paste (place)
  (xd "mousemove" "--window" *win* (first place) (second place) "sleep" .1
      "click" 2 "sleep" .3))

(defun check-paste (text word before expected wrapped-p)
  "Type TEXT, mark WORD and paste it before the word BEFORE."
  (enter "Ask")
  (settle)
  (xd "type" "--delay" 14 text)
  (let* ((places (places text))
         (from (place-of word text places))
         (to (place-of word text places t))
         (target (place-of before text places)))
    (assert (eq wrapped-p (> (second target) (second (rest (aref places 0))))) ()
            "The place of ~S is in the wrong row: ~S" before places)
    (assert (= (second from) (second to)) () "~S is in two rows: ~S" word places)
    (mark from to)
    (snap (format nil "marked-~A" word))
    (paste target)
    (snap (format nil "pasted-~A" word))
    (key "Return")
    (wait-for-log (format nil "READ ~S" expected))))

(defun exercise ()
  (settle)
  (check-paste "alpha beta" "alpha" "beta" "alpha alphabeta" nil)
  (check-paste "one two three four five six seven eight nine ten eleven twelve"
               "eleven" "ten" "one two three four five six seven eight nine eleventen eleven twelve"
               t)
  (enter "Leave"))
