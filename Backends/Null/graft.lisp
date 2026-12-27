;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2005 by Christophe Rhodes <c.rhodes@gold.ac.uk>
;;;
;;; ---------------------------------------------------------------------------
;;;

(in-package "MCCLIM-NULL")

(defclass null-graft (graft)
  ()
  (:default-initargs :region (make-bounding-rectangle 0 0 1920 1080)))

(defun pixels-in-units (pixels units)
  "PIXELS of a screen with 96 dots per inch in UNITS."
  (ecase units
    (:device pixels)
    (:inches (/ pixels 96))
    (:millimeters (* 254/10 (/ pixels 96)))
    (:screen-sized 1)))

(defmethod graft-width ((graft null-graft) &key (units :device))
  (pixels-in-units (bounding-rectangle-width (sheet-region graft)) units))

(defmethod graft-height ((graft null-graft) &key (units :device))
  (pixels-in-units (bounding-rectangle-height (sheet-region graft)) units))
