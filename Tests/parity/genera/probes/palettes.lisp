(take-results)

(defun rgb (color) (multiple-value-list (color-rgb color)))
(defun parity-palette () (port-default-palette (port (frame-manager (parity-application-frame)))))

(probe "palette.default"
  (let ((palette (parity-palette)))
    (list (palettep palette) (palettep 3) (truth (typep palette 'palette)))))
(probe "palette.make"
  (let ((port (port (frame-manager (parity-application-frame)))))
    (list (truth (palettep (make-palette port)))
          (truth (palette-color-p (make-palette port :color-p t)))
          (truth (palette-dynamic-p (make-palette port :dynamic-p t))))))
(probe "palette.frame"
  (truth (palettep (frame-palette (parity-application-frame)))))
(probe "palette.find-named-color"
  (mapcar #'(lambda (name) (rgb (find-named-color name (parity-palette))))
          (list "red" "RED" :red "white" "black")))
(probe "palette.find-named-color.missing"
  (list (find-named-color "nosuch" (parity-palette) :errorp nil)
        (handler-case (find-named-color "nosuch" (parity-palette))
          (color-not-found (condition) (princ-to-string condition)))))
(probe "palette.dynamic-color"
  (let ((color (make-dynamic-color +red+)))
    (list (truth (typep color 'color)) (rgb color)
          (truth (eq +blue+ (setf (dynamic-color-color color) +blue+)))
          (rgb color) (rgb (dynamic-color-color color)))))
(probe "palette.dynamic-color.draw"
  (call-with-parity-window
   #'(lambda (window)
       (draw-rectangle* window 10 10 50 50 :ink (make-dynamic-color +red+))
       :drawn)))
(probe "palette.layered-color"
  (let ((set (make-layered-color-set 2 3)))
    (list (truth (eq (layered-color set 0 1) (layered-color set 0 1)))
          (truth (eq (layered-color set 0 1) (layered-color set 0 2)))
          (truth (layered-color set 0 nil))
          (truth (typep (layered-color set 0 1) 'design)))))
(probe "palette.layered-color.outside" (layered-color (make-layered-color-set 2 3) 5 5))
(probe "palette.delayed-recoloring"
  (let ((color (make-dynamic-color +red+)))
    (multiple-value-list
     (with-delayed-recoloring (setf (dynamic-color-color color) +green+) (values 1 2)))))

(take-results)
