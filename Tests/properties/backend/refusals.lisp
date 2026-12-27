(cl:in-package #:clim-properties)

;;; A function of a capability that the backend lacks returns NIL and changes
;;; nothing. It neither warns nor is left without a method.

(defun backend-window-state (window)
  (list (multiple-value-list (bounding-rectangle* (sheet-region window)))
        (multiple-value-list (transform-position (sheet-transformation window) 0 0))
        (sheet-enabled-p window)
        (sheet-direct-mirror window)))

(defun backend-first-value-and-warnings (function)
  (let ((warnings '()))
    (values (handler-bind ((warning (lambda (condition)
                                      (push (princ-to-string condition) warnings)
                                      (muffle-warning condition))))
              (values (funcall function)))
            warnings)))

(defun backend-refuse (window function)
  (let ((before (backend-window-state window)))
    (multiple-value-bind (value warnings) (backend-first-value-and-warnings function)
      (holds (null value))
      (holds (null warnings))
      (holds (equal before (backend-window-state window))))))

(defmacro with-backend-refusal ((window port) &body body)
  `(with-backend-port (,port)
     (with-backend-window (,window ,port)
       (backend-refuse ,window (lambda () ,@body)))))

(define-backend-property backend.refusal.stacking
    ((call (gen-member :raise :bury)))
    (:needs (:mirrors) :refuses :stacking)
  (with-backend-refusal (window port)
    (ecase call
      (:raise (raise-mirror port window))
      (:bury (bury-mirror port window)))))

(define-backend-property backend.refusal.title
    ((title (gen-unicode-string)))
    (:needs (:mirrors) :refuses :title)
  (with-backend-refusal (window port)
    (climb:set-mirror-name port window title)))

(define-backend-property backend.refusal.icon
    ((iconp (gen-boolean)))
    (:needs (:mirrors) :refuses :icon)
  (with-backend-refusal (window port)
    (climb:set-mirror-icon port window
                           (and iconp (make-pattern #2A((0 1) (1 0))
                                                    (list +black+ +white+))))))

(define-backend-property backend.refusal.iconify
    ((enabledp (gen-boolean)))
    (:needs (:mirrors) :refuses :iconify)
  (with-backend-port (port)
    (with-backend-window (window port)
      (setf (sheet-enabled-p window) enabledp)
      (backend-refuse window (lambda () (climb:shrink-mirror port window))))))

(define-backend-property backend.refusal.cursors
    ((cursor (gen-member :default :button :prompt :busy)))
    (:needs (:mirrors) :refuses :cursors)
  (with-backend-refusal (window port)
    (climb:set-sheet-pointer-cursor port window cursor)))

(define-backend-property backend.refusal.move-pixels
    ((rectangle (gen-rectangle)) (dx (gen-integer-in -20 20)) (dy (gen-integer-in -20 20)))
    (:needs (:mirrors) :refuses :move-pixels)
  (with-backend-refusal (window port)
    (with-bounding-rectangle* (x1 y1 x2 y2) (realize rectangle)
      (climb:move-mirror-pixels port window x1 y1 x2 y2 dx dy))))

(define-backend-property backend.refusal.pointer-warp
    ((point (gen-point)))
    (:needs (:mirrors) :refuses :pointer-warp)
  (with-backend-refusal (window port)
    (let ((pointer (port-pointer port)))
      (multiple-value-bind (x y) (point-position (realize point))
        (let ((before (multiple-value-list (climb:pointer-screen-position pointer)))
              (value (setf (climb:pointer-screen-position pointer) (values x y))))
          (holds (equal before
                        (multiple-value-list (climb:pointer-screen-position pointer))))
          value)))))

(defun backend-try-to-grab (port window multiple-window)
  (backend-first-value-and-warnings
   (lambda ()
     (climb:port-grab-pointer port (port-pointer port) window
                              :multiple-window multiple-window))))

(define-backend-property backend.refusal.grab
    ((multiple-window (gen-boolean)))
    (:needs (:mirrors) :refuses :grab)
  (with-backend-port (port)
    (with-backend-window (window port)
      (holds (null (values (backend-try-to-grab port window multiple-window))))
      (holds (null (climi::port-grabbed-sheet port))))))

(define-backend-property backend.refusal.grab-is-silent
    ((multiple-window (gen-boolean)))
    (:needs (:mirrors) :refuses :grab)
  (with-backend-port (port)
    (with-backend-window (window port)
      (holds (null (nth-value 1 (backend-try-to-grab port window multiple-window)))))))
