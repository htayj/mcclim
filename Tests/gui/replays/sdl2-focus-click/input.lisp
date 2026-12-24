(in-package "GUI-DRIVER")

(defun presses ()
  (count "FOCUS-CLICK pressed" (uiop:split-string (app-log) :separator '(#\Newline))
         :test #'string=))

(defun exercise ()
  (let ((other (uiop:launch-program
                '("xmessage" "-geometry" "+950+600" "other"))))
    (unwind-protect
         (progn
           (unless (wait-until (lambda () (= (length (visible-windows)) 2)))
             (error "The window of the other application did not appear"))
           (let ((other-window (find *win* (visible-windows) :test-not #'equal)))
             (loop for number from 1 to 5
                   do (xd "windowfocus" other-window)
                      (xd "mousemove" "--window" *win* 200 150 "windowfocus" *win* "click" 1)
                      (unless (wait-until (lambda () (= (presses) number)) :timeout 5)
                        (error "Click ~D, which came with the focus, was lost" number)))))
      (uiop:terminate-process other)))
  (xd "mousemove" "--window" *win* 200 150 "click" 3))
