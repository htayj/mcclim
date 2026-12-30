(in-package "GUI-DRIVER")

(defun words (line)
  (uiop:split-string line :separator " "))

(defun places-of-shown-window (name)
  "Where the last window that was mapped for the frame NAME was then, and each place until it was unmapped.
Openbox takes its border and title off a window that has closed, and moves the hidden rest."
  (loop with places = (make-hash-table :test #'equal)
        with shown = nil
        with visible-p = nil
        with result = '()
        for line in (rest (member (format nil "OPEN ~A" name)
                                  (uiop:split-string (app-log) :separator '(#\Newline))
                                  :test #'string=))
        until (or (uiop:string-prefix-p "OPEN" line) (uiop:string-prefix-p "STOPPED" line))
        do (cond ((uiop:string-prefix-p "X MAP " line)
                  (setf shown (third (words line))
                        visible-p t
                        result (list (gethash shown places))))
                 ((equal line (format nil "X UNMAP ~A" shown))
                  (setf visible-p nil))
                 ((uiop:string-prefix-p "X PLACE " line)
                  (destructuring-bind (id x y) (nthcdr 2 (words line))
                    (let ((place (list (parse-integer x) (parse-integer y))))
                      (setf (gethash id places) place)
                      (when (and visible-p (equal id shown))
                        (push place result))))))
        finally (return (reverse result))))

(defun exercise ()
  (wait-for-log "STOPPED" :timeout 30)
  (dolist (name '("PLACED" "UNPLACED" "FIXED"))
    (let ((places (places-of-shown-window name)))
      (format t "~&~A: ~S~%" name places)
      (unless places
        (error "The frame ~A showed no window" name))
      (unless (every (lambda (place) (equal place (first places))) places)
        (error "The window of ~A moved after it was shown: ~S" name places))
      ;; I3 divides the screen among the windows.
      (unless (or (string= name "UNPLACED") (equal (window-manager) "i3"))
        (destructuring-bind (x y) (first places)
          (unless (and (<= 298 x 302) (<= 225 y 255))
            (error "The window of ~A is at ~D ~D" name x y)))))))
