(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.palettes
  :in :mcclim.ledger)

(defclass palette-canvas (application-pane)
  ((repaints :initform 0 :accessor canvas-repaints)))

(defmethod handle-repaint :before ((pane palette-canvas) region)
  (declare (ignore region))
  (incf (canvas-repaints pane)))

(define-application-frame palette-frame ()
  ()
  (:menu-bar nil)
  (:panes (canvas palette-canvas :scroll-bars nil :width 100 :height 60))
  (:layouts (default canvas)))

(defun handle-frame-events (frame)
  (loop for event = (event-read-no-hang (frame-top-level-sheet frame))
        while event
        do (handle-event (event-sheet event) event)))

(defun count-repaints (frame function)
  (let ((pane (find-pane-named frame 'canvas)))
    (handle-frame-events frame)
    (setf (canvas-repaints pane) 0)
    (funcall function)
    (handle-frame-events frame)
    (canvas-repaints pane)))

(defclass recoloring-counter ()
  ((recolorings :initform 0 :accessor recolorings)))

(defmethod climi::note-colors-changed ((counter recoloring-counter))
  (incf (recolorings counter)))

(defun rgb (color) (multiple-value-list (color-rgb color)))

(test ledger.palettes.default
  "The frame and its manager use the palette of the port unless they get their own."
  (with-ledger-frame (frame 'palette-frame)
    (let* ((manager (frame-manager frame))
           (palette (port-default-palette (port manager)))
           (other (make-palette (port manager) :color-p nil :dynamic-p nil)))
      (is (palettep palette))
      (is (not (palettep 3)))
      (is (eq palette (port-default-palette (port manager))))
      (is (eq palette (frame-manager-palette manager)))
      (is (eq palette (frame-palette frame)))
      (is (palette-color-p palette))
      (is (palette-dynamic-p palette))
      (is (not (palette-color-p other)))
      (is (not (palette-dynamic-p other)))
      (setf (frame-manager-palette manager) other)
      (is (eq other (frame-palette frame)))
      (setf (frame-palette frame) palette)
      (is (eq palette (frame-palette frame)))
      (is (eq other (frame-manager-palette manager))))))

;;; Franz has the palette and other options here, Genera takes any.
(test ledger.palettes.frame-manager-options
  (let ((port (find-port :server-path '(:null)))
        (*default-frame-manager* nil))
    (unwind-protect
         (let* ((palette (make-palette port :color-p nil :dynamic-p nil))
                (first (find-frame-manager :port port))
                (made (silica:make-frame-manager port :palette palette :unknown 1)))
           (is (eq palette (frame-manager-palette made)))
           (is (eq (port-default-palette port)
                   (frame-manager-palette (silica:make-frame-manager port))))
           (is (eq first (find-frame-manager :port port)))
           (is (eq first (find-frame-manager :port port :palette (port-default-palette port))))
           (is (eq made (find-frame-manager :port port :palette palette)))
           (with-frame-manager (first)
             (is (eq made (find-frame-manager :port port :palette palette)))
             (is (eq made (find-frame-manager :server-path '(:null) :palette palette))))
           (let* ((other (make-palette port))
                  (manager (find-frame-manager :port port :palette other)))
             (is (eq other (frame-manager-palette manager)))
             (is (not (member manager (list first made))))
             (is (eq manager (find-frame-manager :port port :palette other)))))
      (destroy-port port))))

(test ledger.palettes.find-named-color
  "Case does not matter, and strings and symbols name a color."
  (with-ledger-frame (frame 'palette-frame)
    (dolist (where (list frame (frame-manager frame) (port (frame-manager frame))
                         (frame-palette frame)))
      (is (eq +red+ (find-named-color "red" where)))
      (is (eq +red+ (find-named-color "RED" where)))
      (is (eq +red+ (find-named-color :red where)))
      (is (eq +navy-blue+ (find-named-color "Navy-Blue" where)))
      (is (null (find-named-color "nosuch" where :errorp nil)))
      (signals color-not-found (find-named-color "nosuch" where)))
    (is (string= "The color named \"nosuch\" was not found"
                 (handler-case (find-named-color "nosuch" frame)
                   (color-not-found (condition) (princ-to-string condition)))))))

(test ledger.palettes.dynamic-color
  "What was drawn with a color is painted again when the color changes."
  (with-ledger-frame (frame 'palette-frame)
    (let ((pane (find-pane-named frame 'canvas))
          (color (make-dynamic-color +red+)))
      (draw-rectangle* pane 0 0 10 10 :ink color)
      (finish-output pane)
      (is (typep color 'color))
      (is (equal (rgb +red+) (rgb color)))
      (is (= 1 (count-repaints frame (lambda ()
                                       (setf (dynamic-color-color color) +blue+)))))
      (is (equal (rgb +blue+) (rgb color)))
      (is (eq +blue+ (dynamic-color-color color)))
      (signals error (setf (dynamic-color-color color) 3))
      (signals error (make-dynamic-color 3)))))

(test ledger.palettes.delayed-recoloring
  "Many changes count as one, also after an exit that is not normal."
  (let* ((counter (make-instance 'recoloring-counter))
         (climi::*all-ports* (list counter))
         (color (make-dynamic-color +red+)))
    (flet ((recolor ()
             (setf (dynamic-color-color color) +green+
                   (dynamic-color-color color) +blue+))
           (count-recolorings (function)
             (setf (recolorings counter) 0)
             (funcall function)
             (recolorings counter)))
      (is (= 2 (count-recolorings #'recolor)))
      (is (= 1 (count-recolorings
                (lambda ()
                  (is (equal '(1 2) (multiple-value-list
                                     (with-delayed-recoloring
                                       (recolor)
                                       (with-delayed-recoloring (recolor))
                                       (values 1 2)))))))))
      (is (= 1 (count-recolorings
                (lambda ()
                  (block nil (with-delayed-recoloring (recolor) (return)))))))
      (is (= 0 (count-recolorings (lambda () (with-delayed-recoloring 1))))))))

(test ledger.palettes.dynamic-color.pixels
  "A dynamic color is drawn as the color it has at that time."
  (let ((color (make-dynamic-color +red+)))
    (flet ((pixel ()
             (let ((image (with-output-to-drawing-stream (stream :raster :pattern
                                                                 :width 10 :height 10)
                            (draw-rectangle* stream 0 0 10 10 :ink color))))
               (rgb (climi::design-ink image 5 5)))))
      (is (every #'= (rgb +red+) (pixel)))
      (setf (dynamic-color-color color) +blue+)
      (is (every #'= (rgb +blue+) (pixel))))))

(test ledger.palettes.layered-colors
  "A layered color sets all colors of its layers and draws when it names every layer."
  (let ((set (make-layered-color-set 2 3)))
    (flet ((colors ()
             (loop for first below 2
                   append (loop for second below 3
                                collect (rgb (layered-color set first second))))))
      (is (eq (layered-color set 0 1) (layered-color set 0 1)))
      (is (eq (layered-color set 0) (layered-color set 0 nil)))
      (setf (layered-color-color (layered-color set nil nil)) +white+
            (layered-color-color (layered-color set 0 nil)) +red+
            (layered-color-color (layered-color set nil 1)) +green+)
      (is (equal (mapcar #'rgb (list +red+ +green+ +red+ +white+ +green+ +white+))
                 (colors)))
      (signals error (layered-color set 2 0))
      (signals error (layered-color set 1 1 1))
      (signals error (rgb (layered-color set 0 nil))))))

(test ledger.palettes.add-and-remove
  "Colors can be put in a palette, and a true color palette is never full."
  (with-ledger-frame (frame 'palette-frame)
    (let ((palette (frame-palette frame)))
      (is (null (add-color-to-palette palette +red+ (make-dynamic-color +red+))))
      (is (null (remove-color-from-palette palette +red+)))
      (signals error (add-color-to-palette palette 3))
      (let ((condition (make-condition 'palette-full :palette palette :color +red+)))
        (is (search "is full" (princ-to-string condition)))
        (is (eq palette (palette-full-palette condition)))
        (is (eq +red+ (palette-full-color condition))))
      (is (null (palette-full-color (make-condition 'palette-full :palette palette)))))))
