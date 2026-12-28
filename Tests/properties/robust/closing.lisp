;;; What a process meets that still draws when the window is closed.

(in-package :clim-properties)

(defproperty robust.measuring-after-closing-names-the-pane
    ((measure (gen-member :ascent :descent :character-width :bounding-rectangle :size))
     (text (gen-member "" "a" "two words")))
    (:suite :mcclim.properties.robust)
  (robust-call-with-port '(:robust-raster)
    (lambda (port)
      (let ((frame (make-application-frame 'robust-dialogs
                                           :frame-manager (find-frame-manager :port port))))
        (enable-frame frame)
        (let* ((pane (find-pane-named frame 'output))
               (medium (climi::%sheet-medium pane))
               (style (make-text-style :fix :roman :normal)))
          (flet ((measure ()
                   (ecase measure
                     (:ascent (text-style-ascent style medium))
                     (:descent (text-style-descent style medium))
                     (:character-width (climb:text-style-character-width style medium #\a))
                     (:bounding-rectangle
                      (climb:text-bounding-rectangle* medium text :text-style style))
                     (:size (text-size medium text :text-style style)))))
            (measure)
            (layout-disown frame)
            (handler-case (measure)
              (climi::sheet-is-not-grafted (condition)
                (holds (eq pane (climi::sheet-is-not-grafted-sheet condition))))
              (:no-error (&rest values)
                (holds (null values) "The closed pane measures ~S" values)))))))))
