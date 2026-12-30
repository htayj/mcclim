(in-package "GUI-DRIVER")

(defun places ()
  (loop for line in (uiop:split-string (app-log) :separator '(#\Newline))
        when (uiop:string-prefix-p "PLACE " line)
          collect (mapcar #'parse-integer
                          (rest (uiop:split-string line :separator '(#\Space))))))

(defun try-act (name act typed rest)
  "Type TYPED, do ACT, and type REST and Return."
  (flet ((snap-as (state)
           (settle)
           (snap (format nil "~A-~D-~A" name (length typed) state))))
    (xd "type" typed)
    (settle)
    (funcall act)
    (pause 1)
    (snap-as "after")
    (xd "type" rest)
    (xd "key" "Return")
    (pause 1)
    (snap-as "returned")
    (xd "key" "ctrl+c")
    (settle)
    (enter "Mark")))

(defun exercise ()
  (settle)
  (click 380 580)
  (enter "Places")
  (assert (wait-until (lambda () (= 2 (length (places))))))
  (destructuring-bind (menu button) (places)
    (loop for (typed rest) in '(("Sa" "y hello") ("Say hel" "lo"))
          do (try-act "menu" (lambda () (apply #'click menu) (click 380 580)) typed rest)
             (try-act "button" (lambda () (apply #'click button) (click 380 580)) typed rest)
             (try-act "key" (lambda () (xd "key" "F5")) typed rest)
             (try-act "editor-key" (lambda () (xd "key" "ctrl+e")) typed rest)))
  (xd "key" "ctrl+e")
  (wait-for-log "ACT editor key")
  (xd "key" "l")
  (wait-for-log "ACT letter")
  (settle)
  (enter "Leave")
  (wait-for-log "ENDED")
  (assert (equal '("ACT menu" "MARK"
                   "ACT button" "MARK"
                   "ACT key" "MARK"
                   "SAID \"hello\"" "MARK"
                   "SAID \"hello\"" "ACT menu" "MARK"
                   "SAID \"hello\"" "ACT button" "MARK"
                   "SAID \"hello\"" "ACT key" "MARK"
                   "SAID \"hello\"" "MARK"
                   "ACT editor key" "ACT letter")
                 (remove-if-not (lambda (line)
                                  (some (lambda (prefix) (uiop:string-prefix-p prefix line))
                                        '("ACT" "SAID" "MARK")))
                                (uiop:split-string (app-log) :separator '(#\Newline))))))
