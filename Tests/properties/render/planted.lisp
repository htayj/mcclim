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

(define-planted-defect render.dash-after-the-end
    (:suite :mcclim.properties.render :function mcclim-render::dash-path)
  (lambda (path lengths)
    (let ((end (first (mcclim-render::path-reversed-points path))))
      (append (call-original path lengths)
              (list (mcclim-render::make-path (car end) (cdr end)))))))

(define-planted-defect render.empty-image-has-no-size
    (:suite :mcclim.properties.render :function mcclim-render:make-image)
  (lambda (width height)
    (if (or (zerop width) (zerop height))
        (call-original 0 0)
        (call-original width height))))

(define-planted-defect render.contours-are-drawn-one-by-one
    (:suite :mcclim.properties.render :function mcclim-render::map-contour-coverage)
  (lambda (contours &rest arguments)
    (dolist (contour contours)
      (apply #'call-original (list contour) arguments))))
