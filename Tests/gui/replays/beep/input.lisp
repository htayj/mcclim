(in-package "GUI-DRIVER")

(defun bells ()
  (count "BELL" (uiop:split-string (app-log) :separator '(#\Newline)) :test #'string=))

(defun exercise ()
  (settle)
  (click 100 50)
  (loop for (key expected) in '(("Left" 0) ("Up" 1) ("Down" 2))
        do (key key)
           (pause .3)
           (unless (= expected (bells))
             (error "~D bells instead of ~D after the key ~A" (bells) expected key)))
  (key "F10"))
