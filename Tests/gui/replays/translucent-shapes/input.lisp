(in-package "GUI-DRIVER")

(defun page-pictures (page)
  (loop for state in '("sound" "whole" "narrow")
        for picture = (format nil "~A-~D" state page)
        do (wait-for-log (format nil "~A shown" picture) :timeout 30)
           (snap picture)
           (key "space")
        collect picture))

(defun exercise ()
  (xd "windowfocus" *win*)
  (loop for page below 4
        for (sound whole narrow) = (page-pictures page)
        collect (diff sound whole) into differences
        collect (diff whole narrow) into noticed
        finally (assert (every #'zerop differences) ()
                        "Shapes are cut off: ~S pixels differ" differences)
                (when (string= (uiop:getenv "GUI_BACKEND") "clx")
                  (assert (notevery #'zerop noticed) ()
                          "The replay does not notice that lines are cut off"))))
