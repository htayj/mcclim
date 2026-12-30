(in-package "GUI-DRIVER")

(defvar *wrong* 0)

(defparameter *places* '((:plain 75) (:button 225) (:tracked 375)))

(defun log-lines (start &optional (prefixes '("PRESS" "RELEASE" "ACTIVATED")))
  (remove-if-not (lambda (line)
                   (some (lambda (prefix) (uiop:string-prefix-p prefix line))
                         prefixes))
                 (uiop:split-string (subseq (app-log) start) :separator '(#\Newline))))

(defun lines-of (function &rest prefixes)
  (let ((start (length (app-log))))
    (funcall function)
    (pause .3)
    (if prefixes
        (log-lines start prefixes)
        (log-lines start))))

(defun check (name found expected)
  (let ((right-p (equal found expected)))
    (format t "~&~:[WRONG~;ok   ~] ~A ~S~@[ instead of ~S~]~%" right-p name found
            (unless right-p expected))
    (unless right-p
      (incf *wrong*))))

(defun click-lines (pane)
  (remove nil (list (format nil "PRESS ~A." pane)
                    (format nil "RELEASE ~A." pane)
                    (when (eq pane :button) "ACTIVATED BUTTON."))))

(defun to (x &optional (y 75))
  (list "mousemove" "--window" *win* x y))

(defun leave-and-return (pane release-at slowly-p &key (outside '(700 500)) (what ""))
  "Press the button in PANE, take the pointer out of the window and back, and release it in PANE, in
the pane beside it or outside. Then click in PANE. A release in PANE makes a click of the gesture too."
  (let* ((x (second (assoc pane *places*)))
         (beside (if (eq pane :tracked) 225 (+ x 150)))
         (steps (append (list (to x) '("mousedown" 1) (apply #'to outside))
                        (ecase release-at
                          (:same (list (to x) '("mouseup" 1)))
                          (:same-moved (list (to (- x 10)) (to x) '("mouseup" 1)))
                          (:beside (list (to beside) '("mouseup" 1)))
                          (:outside (list '("mouseup" 1) (to x)))))))
    (flet ((carry-out (steps)
             (if slowly-p
                 (dolist (step steps)
                   (apply #'xd step)
                   (settle))
                 (apply #'xd (reduce #'append steps)))))
      (let ((gesture (lines-of (lambda () (carry-out steps))))
            (click (lines-of (lambda ()
                               (carry-out (list (to x) '("mousedown" 1) '("mouseup" 1))))))
            (expected (click-lines pane))
            (right-p nil))
        (setf right-p (and (equal click expected)
                           (or (member release-at '(:beside :outside))
                               (equal gesture expected))))
        (format t "~&~:[WRONG~;ok   ~] ~(~A, released ~A~), ~:[at once~;slowly~]~A ~S, then ~S~%"
                right-p pane release-at slowly-p what gesture click)
        (unless right-p
          (incf *wrong*))
        ;; The next check begins without anything left over.
        (carry-out (list (to x) '("mousedown" 1) '("mouseup" 1)))
        (pause .3)))))

(defun check-pane (pane)
  (let* ((x (second (assoc pane *places*)))
         (click (lines-of (lambda () (move x 75) (xd "click" 1)))))
    (unless (equal click (click-lines pane))
      (error "A click in ~A gives ~S" pane click)))
  (dolist (release-at '(:same :same-moved :beside :outside))
    (dolist (slowly-p '(t nil))
      (leave-and-return pane release-at slowly-p))))

(defun check-return (name x y expected prefixes)
  "What the program hears when the pointer jumps back to X and Y with the button held."
  (move x y)
  (xd "mousedown" 1)
  (move 700 500)
  (check name (apply #'lines-of (lambda () (move x y)) prefixes) expected)
  (xd "mouseup" 1)
  (settle))

(defun check-slider ()
  (move 225 175)
  (xd "mousedown" 1)
  (settle)
  (let ((there (lines-of (lambda () (move 245 175)) "DRAG")))
    (format t "~&The slider ~S, outside ~S~%" there (lines-of (lambda () (move 700 500)) "DRAG"))
    (check "slider, back in the window" (lines-of (lambda () (move 245 175)) "DRAG") (last there)))
  (xd "mouseup" 1)
  (settle))

(defun turn-wheel (text)
  (move 75 75)
  (xd "click" 4)
  (wait-for-log text)
  (settle))

(defun exercise ()
  (settle)
  (check-return "plain, back in the window" 75 75 '("ENTER PLAIN." "MOTION PLAIN 75 75.")
                '("ENTER" "EXIT" "MOTION"))
  (check-slider)
  (check-pane :plain)
  (check-pane :button)
  (dolist (slowly-p '(t nil))
    (leave-and-return :plain :same slowly-p :outside '(2390 1190) :what ", past the edge of the screen"))
  (turn-wheel "FORGET")
  (dolist (release-at '(:same :same-moved :outside))
    (dolist (slowly-p '(t nil))
      (leave-and-return :plain release-at slowly-p :what ", press forgotten")))
  (turn-wheel "TRACK")
  ;; The pane has a border of one pixel.
  (check-return "tracked, back in the window" 375 75 '("MOTION TRACKED 74 74.") '("MOTION"))
  (check-pane :tracked)
  (xd "click" 2)
  (unless (zerop *wrong*)
    (error "~D clicks went wrong" *wrong*)))
