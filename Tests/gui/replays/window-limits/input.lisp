(in-package "GUI-DRIVER")

(defvar *order* 0)

(defun order (text)
  (incf *order*)
  (let ((file (path (format nil "order-~D" *order*) "new")))
    (with-open-file (stream file :direction :output)
      (write-line text stream))
    (rename-file file (path (format nil "order-~D" *order*) "txt")))
  (unless (string= text "exit")
    (wait-for-log (format nil "ORDER ~D SIZE " *order*))
    (settle)))

(defun numbers (line)
  (loop for word in (uiop:split-string line :separator " ,")
        for number = (parse-integer word :junk-allowed t)
        when number collect number))

(defun hint (name)
  (let ((line (find name (uiop:run-program (list "xprop" "-id" *win* "WM_NORMAL_HINTS")
                                           :output :lines)
                    :test #'search)))
    (when line
      (numbers line))))

(defun window-size ()
  (loop for name in '("WIDTH=" "HEIGHT=")
        collect (parse-integer (find name (xd "getwindowgeometry" "--shell" *win*)
                                     :test #'uiop:string-prefix-p)
                               :start (length name))))

(defun expect-limits (what smallest largest)
  (let ((seen nil))
    (unless (wait-until (lambda ()
                          (equal (list smallest largest)
                                 (setf seen (list (hint "minimum size") (hint "maximum size"))))))
      (error "~A: the window manager is told ~A, not ~A" what seen (list smallest largest)))
    (format t "~&~A: from ~A to ~A~%" what smallest largest)))

(defun expect-size (what size)
  (let ((seen nil))
    (unless (wait-until (lambda () (equal size (setf seen (window-size)))))
      (error "~A: the window is ~A, not ~A" what seen size))
    (settle)
    (unless (equal size (window-size))
      (error "~A: the window became ~A after ~A" what (window-size) size))
    (format t "~&~A: ~A~%" what size)))

(defun layouts ()
  (loop for line in (uiop:split-string (app-log) :separator '(#\Newline))
        when (uiop:string-prefix-p "LAYOUT " line) collect (numbers line)))

(defun order-while-manager-waits (name)
  "Openbox hears of all requests at once and reads the last limits before the first request."
  (let ((process (princ-to-string (uiop:process-info-pid *window-manager-process*))))
    (uiop:run-program (list "kill" "-STOP" process))
    (unwind-protect (order name)
      (uiop:run-program (list "kill" "-CONT" process)))))

(defun change-by-order (name size &optional (order #'order))
  "Give the order NAME. The window has to take SIZE without any other size on the way. Openbox
makes a window larger in one direction before it makes it smaller in the other one."
  (let* ((before (length (layouts)))
         (allowed (list size
                        (when (equal (window-manager) "openbox")
                          (mapcar #'max size (window-size))))))
    (funcall order name)
    (expect-size name size)
    (let ((others (set-difference (nthcdr before (layouts)) allowed :test #'equal)))
      (when others
        (error "~A: the window was ~A before it was ~A" name others size)))))

(defun drag-to (width height size)
  (resize width height .3)
  (expect-size (format nil "~Dx~D by the user" width height) size))

(defun change-by-way-of-another-size ()
  "On its way from 600x140 to 400x200 openbox may report 600x200, which must not stay in the limits.
Events are combined, so the program does not see that size each time."
  (loop with seen-p = nil
        repeat 10 until seen-p
        for before = 0
        do (order "wide")
           (order "fit")
           (expect-size "The wide layout again" '(700 120))
           (drag-to 100 700 '(600 140))
           (setf before (length (layouts)))
           (change-by-order "narrow and fit" '(400 200))
           (setf seen-p (member '(600 200) (nthcdr before (layouts)) :test #'equal))
           (expect-limits "The narrow layout" '(300 150) '(500 300))
        finally (format t "~&600x200 on the way was ~:[not ~;~]seen~%" seen-p)))

(defun expect-wide-limits (what)
  (destructuring-bind (width height) (window-size)
    (expect-limits what (list (min 600 width) (min 100 height))
                   (list (max 800 width) (max 140 height)))))

(defun refuse-size ()
  "A full-screen window does not get the size of the new layout. Its limits include the size that it
has, and no longer than it has it."
  (flet ((screen-sized-p ()
           (equal (window-size) '(1280 900))))
    (xd "windowstate" "--add" "FULLSCREEN" *win*)
    (unless (wait-until #'screen-sized-p)
      (error "The full-screen window is ~A" (window-size)))
    (settle)
    (order "wide")
    (order "fit")
    (expect-size "A new layout of a full-screen window" '(1280 900))
    (unless (wait-until (lambda () (equal (first (last (layouts))) '(1280 900))))
      (error "The panes of the full-screen window have the layout for ~A" (first (last (layouts)))))
    ;; SDL2 tells no limits while the window is full-screen.
    (when (string= (uiop:getenv "GUI_BACKEND") "clx")
      (expect-wide-limits "The full-screen window"))
    (xd "windowstate" "--remove" "FULLSCREEN" *win*)
    (unless (wait-until (lambda () (not (screen-sized-p))))
      (error "The window stays full-screen"))
    (settle)
    (format t "~&The window is ~A again~%" (window-size))
    (expect-wide-limits "The window after that")))

;;; The limits always include the present size, which a new layout leaves alone.
(defun exercise-tiled ()
  "I3 gives a window the size of its place and refuses any other."
  (let ((size (window-size)))
    (order "wide")
    (order "fit")
    (expect-size "A new layout of a tiled window" size)
    (expect-wide-limits "The tiled window")
    (refuse-size)
    (order "exit")))

(defun exercise-floating ()
  (expect-size "The start" '(400 200))
  (expect-limits "The start" '(300 150) '(500 300))
  (when (equal (window-manager) "openbox")
    (drag-to 1000 700 '(500 300))
    (drag-to 100 50 '(300 150)))
  (drag-to 450 250 '(450 250))
  (change-by-order "wide" '(450 250))
  (expect-limits "The wide layout" '(450 100) '(800 250))
  (when (equal (window-manager) "openbox")
    (drag-to 1000 200 '(800 200)))
  (change-by-order "fit" '(700 120))
  (expect-limits "The wide layout in its own size" '(600 100) '(800 140))
  (when (equal (window-manager) "openbox")
    (drag-to 100 700 '(600 140)))
  (change-by-order "narrow and fit" '(400 200))
  (expect-limits "The narrow layout" '(300 150) '(500 300))
  (when (equal (window-manager) "openbox")
    (order "wide")
    (order "fit")
    (expect-size "The wide layout again" '(700 120))
    (drag-to 100 700 '(600 140))
    (change-by-order "narrow and fit" '(400 200) #'order-while-manager-waits)
    (expect-limits "The narrow layout again" '(300 150) '(500 300))
    (change-by-way-of-another-size))
  (order "exit"))

(defun exercise ()
  (if (equal (window-manager) "i3")
      (exercise-tiled)
      (exercise-floating)))
