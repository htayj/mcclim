(in-package "GUI-DRIVER")

(defvar *read* 0 "How much of the log the replay has looked at.")

(defun next-in-log (text)
  "Wait for TEXT in the rest of the log, and return what is behind it on its line."
  (unless (wait-until (lambda () (search text (app-log) :start2 *read*)))
    (error "No ~S behind ~D in the log" text *read*))
  (let* ((log (app-log))
         (start (+ (length text) (search text log :start2 *read*)))
         (end (position #\Newline log :start start)))
    (setf *read* start)
    (subseq log start end)))

(defun click-possibility (name)
  "Ask for the possibilities with the right button and click on NAME."
  (settle)
  (move 500 350)
  (xd "click" 3)
  (destructuring-bind (x y) (read-from-string (next-in-log (format nil "SHOWN ~A at " name)))
    (settle)
    (xd "mousemove" x y "sleep" ".2" "click" 1))
  (settle))

(defun check (command possibility rest expected)
  (xd "type" "--delay" 20 command)
  (click-possibility possibility)
  (when rest
    (xd "type" "--delay" 20 rest)
    (settle))
  (key "Return")
  (settle)
  (snap (substitute #\- #\Space (format nil "~A~A" command possibility)))
  (let ((taken (next-in-log "TAKEN ")))
    (unless (string= expected taken)
      (error "~A, a click on ~A and ~S gave ~A, not ~A"
             command possibility rest taken expected)))
  (settle))

(defun exercise ()
  (settle)
  (xd "windowfocus" *win*)
  (click 500 350)
  (check "Mix " "red" "5" ":RED 5")
  (check "Mix " "red wine" "6" ":RED-WINE 6")
  (check "Mix r" "red wine" "7" ":RED-WINE 7")
  (check "Pick " "red" nil ":RED")
  (check "Pick " "red wine" nil ":RED-WINE")
  ;; In a sequence the click adds the comma, and another element follows.
  (check "Row " "red" "blue" "(:RED :BLUE)")
  (check "Row " "red wine" "blue" "(:RED-WINE :BLUE)")
  (enter "Leave")
  (wait-for-log "STOPPED"))
