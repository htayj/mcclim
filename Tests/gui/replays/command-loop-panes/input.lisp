(in-package "GUI-DRIVER")

(defun differences (state)
  (loop for step below 8
        for (changed repainted)
          = (loop for word in '("changed" "repainted")
                  for picture = (format nil "~A-~D-~A" state step word)
                  do (wait-for-log (format nil "~A-~D ~A" state step word))
                     (settle)
                     (snap picture)
                     (key "space")
                  collect picture)
        collect (diff changed repainted)))

(defun exercise ()
  (xd "windowfocus" *win*)
  (let ((sound (differences "sound")))
    (assert (every #'zerop sound) ()
            "A redisplay shows something else than a full repaint: ~S" sound))
  (let ((trusting (differences "trusts-own-panes")))
    (assert (notevery #'zerop trusting) ()
            "The replay does not notice that a pane with its own drawing is not repainted: ~S"
            trusting)))
