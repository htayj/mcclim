(defvar *s* nil)
(setq *s* (clim:get-frame-pane *render-frame* 'canvas))

(defun edges (record)
  (multiple-value-list (clim:bounding-rectangle* record)))

(defun oval (x-radius y-radius &rest options)
  (list* x-radius y-radius
         (edges (clim:with-output-to-output-record (*s*)
                  (apply #'clim:draw-oval* *s* 100 100 x-radius y-radius options)))))

(defun inked (x-radius y-radius)
  "The first and the last inked column of the middle row and row of the middle column of a
filled oval, counted from its center."
  (clim:window-clear *s*)
  (clim:draw-oval* *s* 100 100 x-radius y-radius)
  (let* ((window (clim:sheet-mirror *s*))
         (blank (scl:send window :point 199 199)))
    (flet ((run (dx dy)
             (let ((places (loop for place from -60 to 60
                                 unless (eql blank (scl:send window :point (+ 102 (* dx place))
                                                             (+ 102 (* dy place))))
                                   collect place)))
               (list (first places) (first (last places))))))
      (list x-radius y-radius :across (run 1 0) :down (run 0 1)))))

(defun border (width height)
  (list width height
        (edges (clim:surrounding-output-with-border (*s* :shape :oval :move-cursor nil)
                 (clim:draw-rectangle* *s* 60 60 (+ 60 width) (+ 60 height))))))

(defmacro try (name form)
  `(list ,name (handler-case ,form (error (c) (list :error (princ-to-string c))))))

(list
 (try :wide (oval 30 10))
 (try :tall (oval 10 30))
 (try :round (oval 20 20))
 (try :flat (oval 30 0))
 (try :thin (oval 0 30))
 (try :outline (oval 30 10 :filled nil))
 (try :inked-wide (inked 30 10))
 (try :inked-tall (inked 10 30))
 (try :inked-round (inked 20 20))
 (try :border-wide (border 60 12))
 (try :border-tall (border 12 60)))
