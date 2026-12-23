(cl:in-package #:clim-properties)

(define-planted-defect render.crossings-use-up-the-outline
    (:suite :mcclim.properties.render :function mcclim-render::closed-side-points)
  (lambda (points half joint &rest options)
    (values (apply #'mcclim-render::side-points
                   (append points (list (first points) (second points)))
                   t half joint options))))

(define-planted-defect render.whole-ellipse-is-open
    (:suite :mcclim.properties.render :function mcclim-render::ellipse-path)
  (lambda (&rest arguments)
    (let ((path (apply #'call-original arguments)))
      (setf (mcclim-render::path-closed path) nil)
      path)))
