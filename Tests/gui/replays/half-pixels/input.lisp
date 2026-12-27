(in-package "GUI-DRIVER")

(defparameter *steps* 8)

(defun differences (state)
  (loop for step below *steps*
        for name = (format nil "~A-~2,'0D" state step)
        for (changed repainted)
          = (loop for word in '("changed" "repainted")
                  for picture = (format nil "~A-~A" name word)
                  do (wait-for-log (format nil "~A ~A" name word))
                     (snap picture)
                     (key "space")
                  collect picture)
        collect (diff changed repainted)))

(defun exercise ()
  (xd "windowfocus" *win*)
  (let ((sound (differences "sound")))
    (assert (every #'zerop sound) () "A change shows something else than a full repaint: ~S"
            sound))
  (let ((covers (differences "covers-extents"))
        (chooses (differences "chooses-extents")))
    (when (string= (uiop:getenv "GUI_BACKEND") "clx")
      (destructuring-bind (drawn moved erased &rest random) covers
        (declare (ignore moved))
        (assert (and (plusp drawn) (plusp erased) (notevery #'zerop random)) ()
                "The replay does not notice that a repaint covers only extents: ~S" covers))
      (destructuring-bind (drawn moved erased &rest random) chooses
        (declare (ignore drawn erased))
        (assert (and (plusp moved) (notevery #'zerop random)) ()
                "The replay does not notice that records are chosen by their extent: ~S"
                chooses)))))
