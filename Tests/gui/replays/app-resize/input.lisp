(in-package "GUI-DRIVER")

(defun log-lines (prefix)
  (remove-if-not (lambda (line) (uiop:string-prefix-p prefix line))
                 (uiop:split-string (app-log) :separator '(#\Newline))))

(defun last-layout ()
  "The width and height of the window and the margins of the panes at the last layout."
  (settle)
  (let ((*read-eval* nil)
        (line (first (last (log-lines "LAYOUT ")))))
    (with-input-from-string (stream line :start (length "LAYOUT "))
      (list (read stream) (read stream) (read stream)))))

(defun same-margins-p (margins others)
  (every (lambda (margin other)
           (every (lambda (a b) (<= (abs (- a b)) 3)) margin other))
         margins others))

(defun check-size (name margins width height)
  "Return true if the panes keep MARGINS when the window gets a new size."
  (resize width height)
  (snap (format nil "~A-~D" (substitute #\- #\: name) width))
  (destructuring-bind (new-width new-height new-margins) (last-layout)
    (assert (and (= new-width width) (= new-height height)))
    (let ((kept (same-margins-p margins new-margins)))
      (format t "~&~:[STRAY~;KEPT~] ~A ~Dx~D: margins ~A, before ~A~%"
              kept name width height new-margins margins)
      kept)))

(defun check-application (name)
  (unless (wait-until (lambda () (setf *win* (first (visible-windows)))))
    (error "~A opened no window" name))
  (destructuring-bind (width height margins) (last-layout)
    (let ((large (check-size name margins (+ width 160) (+ height 120)))
          (small (check-size name margins (- width 40) (- height 60))))
      (resize 333 222 0)
      (and large small))))

(defun exercise ()
  (loop with failures = 0
        for number from 0
        do (unless (wait-until (lambda ()
                                 (or (search "ALL CLOSED" (app-log))
                                     (> (length (log-lines "OPEN ")) number))))
             (error "Application ~D did not close" number))
           (when (search "ALL CLOSED" (app-log))
             (format t "~&~D applications, ~D with panes that do not follow the window~%"
                     number failures)
             (assert (and (plusp number) (zerop failures)))
             (return))
           (unless (check-application (subseq (nth number (log-lines "OPEN ")) 5))
             (incf failures))))
