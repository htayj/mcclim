(in-package "GUI-DRIVER")

;;; Nothing here repaints a window, so a cursor that is not drawn again after a change of the
;;; keyboard focus keeps its old color.

(defvar *order* 0)
(defvar *windows* '())
(defvar *cursors* '() "Lists of the name of a window, that of a pane and its edges.")

(defun log-lines (prefix)
  (remove prefix (uiop:split-string (app-log) :separator '(#\Newline))
          :test-not #'uiop:string-prefix-p))

(defun window (name)
  (cdr (assoc name *windows* :test #'string=)))

(defun send-order (text)
  (incf *order*)
  (let ((file (path (format nil "order-~D" *order*) "new")))
    (with-open-file (stream file :direction :output)
      (write-line text stream))
    (rename-file file (path (format nil "order-~D" *order*) "txt"))))

(defun known-owner ()
  "The window and the pane with the keyboard as the port of the program knows it."
  (send-order "owner")
  (let ((answer (format nil "ORDER ~D OWNER " *order*)))
    (wait-for-log answer)
    (subseq (first (log-lines answer)) (length answer))))

(defun window-with-keyboard ()
  (car (rassoc (first (xd "getwindowfocus" "-f")) *windows* :test #'equal)))

(defun colors (picture edges)
  "The numbers of red and of blue pixels between EDGES."
  (destructuring-bind (x1 y1 x2 y2) edges
    (loop for color in '("red" "blue")
          collect (parse-integer
                   (uiop:run-program
                    (list "magick" (path picture)
                          "-crop" (format nil "~Dx~D+~D+~D" (- x2 x1) (- y2 y1) x1 y1) "+repage"
                          "-fill" "black" "+opaque" color "-fill" "white" "-opaque" color
                          "-format" "%[fx:round(mean*w*h)]" "info:")
                    :output :string)))))

(defun expected-color (cursor pane owner next-owner)
  "The one color of CURSOR, a window and its PANE, or NIL if it must not show."
  (cond ((string= cursor owner) :red)
        ((or (string= pane "line") (string= cursor next-owner)) :blue)))

(defun check-colors (step owner &optional (next-owner owner))
  "OWNER is the window and the pane that must have the keyboard, or \"nobody\". NEXT-OWNER gets it
when it comes back from another program. A field that is neither shows no cursor."
  (settle)
  (let ((known (known-owner))
        (holder (window-with-keyboard)))
    (unless (string= known owner)
      (error "~A: the port knows ~A, not ~A" step known owner))
    (unless (if (string= owner "nobody")
                (string= holder "Foreign")
                (uiop:string-prefix-p holder owner))
      (error "~A: the window ~A has the keyboard, not ~A" step holder owner))
    (dolist (name '("First" "Second"))
      (let ((*win* (window name)))
        (snap (format nil "~D-~A" *order* name))))
    (loop for (window pane . edges) in *cursors*
          for (red blue) = (colors (format nil "~D-~A" *order* window) edges)
          for expected = (expected-color (format nil "~A ~A" window pane) pane owner next-owner)
          do (unless (and (eq (plusp red) (eq expected :red))
                          (eq (plusp blue) (eq expected :blue)))
               (error "~A: ~A has the keyboard, and the cursor of ~A ~A has ~D red and ~D blue ~
                       pixels, not ~:[none~;~:*~(~A~) ones~]"
                      step owner window pane red blue expected)))
    (format t "~&~A: ~A~%" step owner)))

(defun give-keyboard (name)
  (xd (if (window-manager) "windowactivate" "windowfocus") (window name))
  (settle)
  (pause .4))

(defun click-into (window pane)
  (destructuring-bind (x1 y1 x2 y2)
      (cddr (find-if (lambda (cursor)
                       (and (string= window (first cursor)) (string= pane (second cursor))))
                     *cursors*))
    (xd "mousemove" "--window" (window window) (floor (+ x1 x2) 2) (floor (+ y1 y2) 2)
        "sleep" ".1" "click" 1)))

(defun read-cursors ()
  (wait-for-log "PLACED")
  (setf *cursors*
        (loop for line in (log-lines "PLACE ")
              for (window pane . edges) = (rest (uiop:split-string line))
              collect (list* window pane (mapcar #'parse-integer edges))))
  (assert (= 4 (length *cursors*)))
  (setf *windows*
        (loop for name in '("First" "Second" "Foreign")
              collect (cons name (wait-until
                                  (lambda ()
                                    (first (xd "search" "--onlyvisible" "--name"
                                               (format nil "^~A$" name)))))))))

(defun exercise ()
  (read-cursors)
  (let ((last-pane (list (cons "First" nil) (cons "Second" nil))))
    (loop for (window pane) in '(("First" "field") ("First" "line") ("Second" "field")
                                 ("Second" "line") ("First" "field") ("Second" "field")
                                 ("First" "line") ("Second" "line"))
          for owner = (format nil "~A ~A" window pane)
          for remembered = (assoc window last-pane :test #'string=)
          do (give-keyboard window)
             (when (cdr remembered)
               (check-colors "window changed" (format nil "~A ~A" window (cdr remembered))))
             (click-into window pane)
             (setf (cdr remembered) pane)
             (check-colors "clicked" owner)
             (give-keyboard "Foreign")
             (check-colors "another program" "nobody" owner)
             (give-keyboard window)
             (check-colors "returned" owner)))
  (send-order "exit"))
