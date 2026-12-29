(in-package "GUI-DRIVER")

;;; The X server rounds the corners of a clipping mask to whole pixels, once for each region of
;;; a slanted sheet and once for their common outline under a slanted medium. The last shape and
;;; the picture of all shapes have such clips. The pixels that differ lie along the edges.
(defun allowed-difference (index drawn)
  (max 3 (ceiling drawn (if (and (string= (uiop:getenv "GUI_BACKEND") "clx") (<= 16 index))
                            15
                            100))))

(defun exercise ()
  (wait-for-log "READY")
  (settle)
  (let* ((shapes 17)
         (names '("fraction" "flip" "rotation"))
         (remaining (* 2 (1+ shapes) (length names)))
         (wrong '()))
    (away)
    (snap "empty")
    (dolist (name names)
      (loop for index from 0 to shapes
            for pictures = (loop for mode in '("sheet" "medium")
                                 for picture = (format nil "~A-~D-~A" name index mode)
                                 do (click 250 20)
                                    (away)
                                    (decf remaining)
                                    (wait-for-log (format nil "STEP ~D" remaining))
                                    (settle)
                                    (snap picture)
                                 collect picture)
            for count = (diff (first pictures) (second pictures))
            for drawn = (diff "empty" (first pictures))
            do (assert (plusp drawn) () "~A ~D: nothing is drawn" name index)
               (when (< (allowed-difference index drawn) count)
                 (push (list name index count drawn) wrong))))
    (assert (null wrong) () "Pixels that differ between sheet and medium: ~S" (reverse wrong)))
  (click 250 20))
