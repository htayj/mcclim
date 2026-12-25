(in-package #:mcclim-sdl2)

(defclass sdl2-sw-port (sdl2-port mcclim-render:render-port-mixin) ())

(defclass sdl2-sw-mirror (sdl2-mirror mcclim-render:image-mirror-mixin)
  ())

(defclass sdl2-sw-medium (mcclim-render:render-medium-mixin basic-medium)
  ())

(defmethod find-port-type ((port (eql :sdl2-soft)))
  (values 'sdl2-sw-port 'parse-server-path))

(defmethod find-port-type ((port (eql :sdl2)))
  (values 'sdl2-sw-port 'parse-server-path))

(defmethod realize-mirror ((port sdl2-sw-port) (sheet unmanaged-sheet-mixin))
  (with-bounding-rectangle* (x y :width w :height h) sheet
    (let* ((title "(McCLIM)")
           (flags '(:hidden :borderless))
           (mirror (sdl2-create-mirror
                    'sdl2-sw-mirror sheet title x y w h flags :synchronize t)))
      (register-resource port mirror)
      (when (sheet-enabled-p sheet)
        (show-window mirror))
      mirror)))

(defmethod realize-mirror ((port sdl2-sw-port) (sheet top-level-sheet-mixin))
  (with-bounding-rectangle* (x y :width w :height h) sheet
    (let* ((title (sheet-pretty-name sheet))
           (flags '(:hidden :resizable))
           (mirror (sdl2-create-mirror
                    'sdl2-sw-mirror sheet title x y w h flags :synchronize t)))
      (register-resource port mirror)
      (alx:when-let ((icon (sheet-icon sheet)))
        (let ((resource (ensure-resource (port (alx:ensure-car icon))
                          (sdl2-create-rgb-surface-from-image
                           ^clim-object :synchronize t))))
          (change-window-icon mirror resource)))
      mirror)))

;;; This renderer isn't oriented around speed. It is defined to illustrate how
;;; the software renderer may be used in early stages of a backend development.

(defun update-surface-from-pattern (surface pattern x1 y1 x2 y2)
  (declare (optimize speed))
  (sdl2-ffi.functions:sdl-lock-surface surface)
  (unwind-protect
       (let ((width (sdl2:surface-width surface))
             ;;(height (sdl2:surface-height surface))
             (pointer (plus-c:c-ref surface sdl2-ffi:sdl-surface :pixels))
             (array (pattern-array pattern))
             (elt-size 4))
         (loop for y from y1 below y2 do
           (loop for x from x1 below x2 do
             (let ((offset (* elt-size (+ (* y width) x))))
               (setf (cffi:mem-ref pointer :uint32 offset)
                     (aref array y x))))))
    (sdl2-ffi.functions:sdl-unlock-surface surface)))

(defun update-surface (mirror pattern dirty-region)
  (let* ((window (sdl2-mirror-window mirror))
         (surface (sdl2:get-window-surface window))
         (width (sdl2:surface-width surface))
         (height (sdl2:surface-height surface))
         ;; The window and the image are resized at different times.
         (visible-region
           (region-intersection
            dirty-region
            (make-rectangle* 0 0
                             (min width (pattern-width pattern))
                             (min height (pattern-height pattern))))))
    (unless (region-equal visible-region +nowhere+)
      (with-bounding-rectangle* (x1 y1 x2 y2) visible-region
        (update-surface-from-pattern surface pattern x1 y1 x2 y2)
        (sdl2-ffi.functions:sdl-update-window-surface window)))))

;;; TODO Mention in the documentation that we lock the mirror /inside/ the
;;; handler, not over the request. Consider the alternative strategy:
;;;
;;; 1: (with-image-lock (mirror) (%mirror-force-output mirror :synchronize t))
;;;
;;; We lock the mirror (from /any/ thread) and then we push the event into the
;;; queue. Now consider a second function that also locks the image and it is
;;; executed from the main thread in some handler:
;;;
;;; 2: (sdl2-handler () (with-image-lock (mirror) ...))
;;;
;;; Now consider that first we enqueue 2, then we lock in 1 and enqueue it,
;;; then we handle 2 - a classic deadlock.
(define-sdl2-request %mirror-force-output (mirror)
  (unless (or (sdl2-resource-deallocated-p mirror)
              (region-equal (mcclim-render:image-dirty-region mirror) +nowhere+))
    (mcclim-render:with-image-locked (mirror)
      (let* ((dirty (mcclim-render:image-dirty-region mirror))
             (image (mcclim-render:image-mirror-image mirror)))
        (unless (region-equal dirty +nowhere+)
          (setf (mcclim-render:image-dirty-region mirror) +nowhere+)
          (update-surface mirror image dirty))))))

(defmethod port-force-output ((port sdl2-sw-port))
  (flet ((sync (id resource)
           (declare (ignore id))
           (when (typep resource 'sdl2-mirror)
             (%mirror-force-output resource))))
    (map-sdl2-resources #'sync port)))

(defmethod make-medium ((port sdl2-sw-port) sheet)
  (make-instance 'sdl2-sw-medium :port port :sheet sheet))

(defmethod medium-finish-output :before ((medium sdl2-sw-medium))
  (alx:when-let ((mirror (medium-drawable medium)))
    (%mirror-force-output mirror :synchronize t)))

(defmethod medium-force-output :before ((medium sdl2-sw-medium))
  (alx:when-let ((mirror (medium-drawable medium)))
    (%mirror-force-output mirror :synchronize nil)))
