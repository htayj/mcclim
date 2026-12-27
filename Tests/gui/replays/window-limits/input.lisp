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

(defun change-by-order (name size)
  "Give the order NAME. The window has to take SIZE without any other size on the way. Openbox
makes a window larger in one direction before it makes it smaller in the other one."
  (let* ((before (length (layouts)))
         (allowed (list size
                        (when (equal (window-manager) "openbox")
                          (mapcar #'max size (window-size))))))
    (order name)
    (expect-size name size)
    (let ((others (set-difference (nthcdr before (layouts)) allowed :test #'equal)))
      (when others
        (error "~A: the window was ~A before it was ~A" name others size)))))

(defun drag-to (width height size)
  (resize width height .3)
  (expect-size (format nil "~Dx~D by the user" width height) size))

;;; The limits always include the present size, which a new layout leaves alone.
(defun exercise ()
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
  (order "exit"))
