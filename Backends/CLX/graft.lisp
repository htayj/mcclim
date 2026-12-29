;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 1998-2000 Michael McDonald <mikemac@mikemac.com>
;;;
;;; ---------------------------------------------------------------------------
;;;

(in-package #:clim-clx)

;;; CLX-GRAFT class
;;;
;;; Note that GRAFT-WIDTH and GRAFT-HEIGHT are _not_ reliable for physical size
;;; on X11. It defaults to 96 DPI unless explicitly configured to say otherwise,
;;; disregarding of the real display size. -- jd 2023-12-27

(defclass clx-graft (graft) ())

(defun graft-size (units pixels first-pixels first-millimeters)
  "The screen can change its size later, but the server says only at first how large a pixel is."
  (let ((millimeters (* pixels (/ first-millimeters first-pixels))))
    (ecase units
      (:device pixels)
      (:inches (/ millimeters 25.4s0))
      (:millimeters millimeters)
      (:screen-sized 1))))

(defmethod graft-width ((graft clx-graft) &key (units :device))
  (let ((screen (clx-port-screen (port graft))))
    (graft-size units (bounding-rectangle-width (sheet-region graft))
                (xlib:screen-width screen) (xlib:screen-width-in-millimeters screen))))

(defmethod graft-height ((graft clx-graft) &key (units :device))
  (let ((screen (clx-port-screen (port graft))))
    (graft-size units (bounding-rectangle-height (sheet-region graft))
                (xlib:screen-height screen) (xlib:screen-height-in-millimeters screen))))

(defun note-screen-size (port width height)
  (climi::map-over-grafts
   (lambda (graft)
     (climi::note-graft-region graft (make-bounding-rectangle 0 0 width height)))
   port))
