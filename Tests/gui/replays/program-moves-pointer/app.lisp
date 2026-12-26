(in-package "CLIM-USER")

(define-application-frame program-moves-pointer () ()
  (:pane :interactor)
  (:geometry :width 400 :height 300))

(defun report-place (pane what x y)
  (let ((pointer (port-pointer (port pane))))
    (multiple-value-bind (pointer-x pointer-y) (pointer-position pointer)
      (gui-log:note "~A ~D ~D POSITION ~D ~D ~:[ELSEWHERE~;IN THE PANE~]" what
                    (round x) (round y) (round pointer-x) (round pointer-y)
                    (eq pane (pointer-sheet pointer))))))

(define-program-moves-pointer-command (com-track :name t) ()
  (let* ((pane *standard-input*)
         (pointer (port-pointer (port pane)))
         (places (list '(200 150) '(120 200) '(60 50)))
         (started nil))
    (flet ((go-on ()
             (setf (pointer-position pointer) (values-list (first places)))))
      (tracking-pointer (pane)
        (:pointer-motion (x y)
         (cond ((not started)
                (setf started t)
                (go-on))
               ((equal (list (round x) (round y)) (first places))
                (report-place pane "TRACKED" x y)
                (pop places)
                (if places
                    (go-on)
                    (return-from com-track)))))))))

(define-program-moves-pointer-command (com-drag :name t) ()
  (let* ((pane *standard-output*)
         (pointer (port-pointer (port pane)))
         (warped nil)
         (record (with-new-output-record (pane)
                   (draw-rectangle* pane 50 40 80 60 :ink +red+))))
    (multiple-value-bind (x0 y0) (output-record-position record)
      (multiple-value-bind (x y)
          (drag-output-record
           pane record
           :erase (lambda (record pane)
                    (erase-output-record record pane)
                    (unless warped
                      (setf warped t
                            (pointer-position pointer) (values 160 120))
                      (gui-log:note "WARPED"))))
        (report-place pane "DRAGGED" x y))
      (multiple-value-bind (x1 y1) (output-record-position record)
        (gui-log:note "RECORD MOVED ~D ~D" (round (- x1 x0)) (round (- y1 y0)))))))

(define-program-moves-pointer-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'program-moves-pointer))
(gui-log:note "STOPPED")
