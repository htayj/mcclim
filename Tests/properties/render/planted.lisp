(cl:in-package #:clim-properties)

(define-planted-defect render.whole-ellipse-is-open
    (:suite :mcclim.properties.render :function mcclim-render::ellipse-path)
  (lambda (&rest arguments)
    (let ((path (apply #'call-original arguments)))
      (setf (mcclim-render::path-closed path) nil)
      path)))
