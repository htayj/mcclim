(in-package #:mcclim-sdl2)

(defclass sdl2-sw-port (sdl2-port mcclim-render:render-port-mixin) ())

(defclass sdl2-sw-mirror (sdl2-mirror mcclim-render:flushed-image-mirror-mixin)
  ())

(defclass sdl2-sw-medium (mcclim-render:render-medium-mixin basic-medium)
  ())

(defmethod find-port-type ((port (eql :sdl2-soft)))
  (values 'sdl2-sw-port 'parse-server-path))

(defmethod find-port-type ((port (eql :sdl2)))
  (values 'sdl2-sw-port 'parse-server-path))

(note-default-port-type :sdl2 20)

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
           (icon (find-icon-image port sheet))
           (mirror (sdl2-create-mirror
                    'sdl2-sw-mirror sheet title x y w h flags :synchronize t)))
      (register-resource port mirror)
      (when icon
        (change-window-icon mirror icon))
      mirror)))

;;; This renderer isn't oriented around speed. It is defined to illustrate how
;;; the software renderer may be used in early stages of a backend development.

(defun copy-pixels (pixels pointer pitch width height x1 y1 x2 y2)
  "Copy the rectangle of PIXELS to the same place at POINTER, where HEIGHT rows of WIDTH
pixels begin PITCH bytes apart. The rectangle has to be inside both."
  (declare (type mcclim-render::argb-pixel-array pixels)
           (type (signed-byte 32) pitch width height x1 y1 x2 y2)
           (optimize speed))
  (unless (and (<= 0 x1 x2 width) (<= x2 (array-dimension pixels 1))
               (<= 0 y1 y2 height) (<= y2 (array-dimension pixels 0))
               (<= (* 4 width) pitch))
    (error "The rectangle (~D ~D ~D ~D) is not inside ~D x ~D pixels with rows of ~D bytes ~
            and an image of ~D x ~D."
           x1 y1 x2 y2 width height pitch
           (array-dimension pixels 1) (array-dimension pixels 0)))
  (loop with columns of-type fixnum = (array-dimension pixels 1)
        for y of-type fixnum from y1 below y2
        do (loop for from of-type fixnum from (+ (* y columns) x1) below (+ (* y columns) x2)
                 for to of-type fixnum from (+ (* y pitch) (* 4 x1)) by 4
                 do (setf (cffi:mem-ref pointer :uint32 to)
                          (row-major-aref pixels from)))))

(defun update-surface-from-pattern (surface pattern x1 y1 x2 y2)
  (sdl2-ffi.functions:sdl-lock-surface surface)
  (unwind-protect
       (copy-pixels (pattern-array pattern)
                    (sdl2:surface-pixels surface) (sdl2:surface-pitch surface)
                    (sdl2:surface-width surface) (sdl2:surface-height surface)
                    x1 y1 x2 y2)
    (sdl2-ffi.functions:sdl-unlock-surface surface)))

(defun update-surface (mirror)
  (let* ((window (sdl2-mirror-window mirror))
         (surface (sdl2:get-window-surface window))
         ;; The window and the image are resized at different times.
         (width (sdl2:surface-width surface))
         (height (sdl2:surface-height surface))
         (copied nil))
    (flet ((copy (x1 y1 x2 y2)
             (let ((x2 (min x2 width)) (y2 (min y2 height)))
               (when (and (< x1 x2) (< y1 y2))
                 (update-surface-from-pattern
                  surface (mcclim-render:image-mirror-image mirror) x1 y1 x2 y2)
                 (setf copied t)))))
      (mcclim-render:map-over-image-changes #'copy mirror))
    (when copied
      (sdl2-ffi.functions:sdl-update-window-surface window))))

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
  (when (and (not (sdl2-resource-deallocated-p mirror))
             (mcclim-render:image-changed-p mirror))
    (mcclim-render:with-image-locked (mirror)
      (when (mcclim-render:image-changed-p mirror)
        (update-surface mirror)))))

(defmethod port-force-output ((port sdl2-sw-port))
  (flet ((sync (id resource)
           (declare (ignore id))
           (when (and (typep resource 'sdl2-mirror)
                      (mcclim-render:image-changed-p resource))
             (%mirror-force-output resource))))
    (map-sdl2-resources #'sync port)))

(defmethod make-medium ((port sdl2-sw-port) sheet)
  (climi::make-instance-for-setup 'sdl2-sw-medium :port port :sheet sheet))

(defmethod medium-finish-output :before ((medium sdl2-sw-medium))
  (let ((drawable (medium-drawable medium)))
    (when (typep drawable 'sdl2-mirror)
      (%mirror-force-output drawable :synchronize t))))

(defmethod medium-force-output :before ((medium sdl2-sw-medium))
  (let ((drawable (medium-drawable medium)))
    (when (typep drawable 'sdl2-mirror)
      (%mirror-force-output drawable :synchronize nil))))
