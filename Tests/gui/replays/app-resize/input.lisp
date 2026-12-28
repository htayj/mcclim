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

(defun size-limits ()
  "The smallest width and height of the window and the largest ones, as its hints say."
  (let ((lines (uiop:run-program (list "xprop" "-id" *win* "WM_NORMAL_HINTS") :output :lines)))
    (loop for name in '("minimum size: " "maximum size: ")
          for line = (or (find name lines :test #'search)
                         (error "The window has no ~A~A" name lines))
          for start = (+ (search name line) (length name))
          append (list (parse-integer line :start start :junk-allowed t)
                       (parse-integer line :start (+ (search " by " line :start2 start) 4)
                                           :junk-allowed t)))))

(defun allowed-size (width height)
  "The size that the window gets when the user asks for WIDTH and HEIGHT."
  (destructuring-bind (min-width min-height max-width max-height) (size-limits)
    (if (window-manager)
        (values (max min-width (min max-width width)) (max min-height (min max-height height)))
        (values width height))))

(defun check-size (name margins wanted-width wanted-height)
  "Return true if the panes keep MARGINS when the user asks for a new size of the window."
  (multiple-value-bind (width height) (allowed-size wanted-width wanted-height)
    (resize wanted-width wanted-height)
    (check-margins name margins width height)))

(defun check-margins (name margins width height)
  (snap (format nil "~A-~Dx~D" (substitute #\- #\: name) width height))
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
      (close-window)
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
