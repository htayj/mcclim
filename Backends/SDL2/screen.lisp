(in-package #:mcclim-sdl2)

(define-sdl2-request sdl2-get-num-video-displays ()
  (sdl2-ffi.functions:sdl-get-num-video-displays))

(define-sdl2-request sdl2-get-display-name (index)
  (sdl2-ffi.functions:sdl-get-display-name index))

(define-sdl2-request sdl2-get-display-dpi (index)
  (plus-c:c-with ((ddpi :float) (hdpi :float) (vdpi :float))
    (if (zerop (sdl2-ffi.functions:sdl-get-display-dpi index
                                                       (ddpi plus-c:&)
                                                       (hdpi plus-c:&)
                                                       (vdpi plus-c:&)))
        hdpi
        96.0)))

;;; Not useful (usually [always?] returns :UNKNOWN).
(define-sdl2-request sdl2-get-display-orientation (index)
  (autowrap:enum-key 'display-orientation
   (sdl2-ffi.functions:sdl-get-display-orientation index)))

(define-sdl2-request sdl2-get-display-bounds (index)
  (plus-c:c-with ((rect sdl2-ffi:sdl-rect))
    (sdl2-ffi.functions:sdl-get-display-bounds index (rect plus-c:&))
    (let ((x (plus-c:c-ref rect sdl2-ffi:sdl-rect :x))
          (y (plus-c:c-ref rect sdl2-ffi:sdl-rect :y))
          (w (plus-c:c-ref rect sdl2-ffi:sdl-rect :w))
          (h (plus-c:c-ref rect sdl2-ffi:sdl-rect :h)))
      (list x y w h))))

(defclass sdl2-graft (graft)
  ((dpi :accessor display-dpi :initarg :dpi)))

(defmethod print-object ((self sdl2-graft) stream)
  (print-unreadable-object (self stream :type t :identity nil)
    (format stream ":dpi ~a" (display-dpi self))))

(defun display-region ()
  (destructuring-bind (x y width height) (sdl2-get-display-bounds 0 :synchronize t)
    (make-bounding-rectangle x y (+ x width) (+ y height))))

;;; XXX :native-region?
(defmethod climb:make-graft ((port sdl2-port) &key orientation units)
  (let ((region (display-region))
        (density (sdl2-get-display-dpi 0 :synchronize t)))
    (climi::make-instance-for-setup 'sdl2-graft
                                    :port port :region region
                                    :orientation orientation :units units :dpi density)))

(define-sdl2-request update-screen-size ()
  (let ((region (display-region)))
    (dolist (port (sdl2-clients *sdl2-port*))
      (climi::map-over-grafts (lambda (graft) (climi::note-graft-region graft region)) port))))

(defmethod graft-width ((graft sdl2-graft) &key (units :device))
  (case units
    (:screen-sized 1)
    (:device (bounding-rectangle-width (sheet-region graft)))
    (:inches
     (/ (bounding-rectangle-width (sheet-region graft))
        (display-dpi graft)))
    (:millimeters
     (* 25.4
        (/ (bounding-rectangle-width (sheet-region graft))
           (display-dpi graft))))))

(defmethod graft-height ((graft sdl2-graft) &key (units :device))
  (case units
    (:screen-sized 1)
    (:device (bounding-rectangle-height (sheet-region graft)))
    (:inches
     (/ (bounding-rectangle-height (sheet-region graft))
        (display-dpi graft)))
    (:millimeters
     (* 25.4
        (/ (bounding-rectangle-height (sheet-region graft))
           (display-dpi graft))))))
