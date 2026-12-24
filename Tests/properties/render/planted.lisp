(cl:in-package #:clim-properties)

(define-planted-defect render.crossings-leave-the-segments
    (:suite :mcclim.properties.render :function mcclim-render::crossing-reach)
  (constantly 0))

(define-planted-defect render.crossings-lose-their-triangle
    (:suite :mcclim.properties.render :function mcclim-render::crossing-reach)
  (lambda (half angle)
    (* half (tan (/ angle 2)))))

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

(define-planted-defect render.miters-are-cut-off
    (:suite :mcclim.properties.render :function mcclim-render::outer-joint-points)
  (lambda (corner in out half angle joint)
    (if (and (eq joint :miter) (< 2.6 angle))
        '()
        (call-original corner in out half angle joint))))

(define-planted-defect render.polygons-count-every-winding
    (:suite :mcclim.properties.render :function mcclim-render::fill-paths)
  (lambda (image design paths transformation clipping-region)
    (mcclim-render::draw-contours image design
                                  (mapcar #'mcclim-render::path-reversed-points paths)
                                  mcclim-render::+non-zero+ transformation
                                  clipping-region)))
