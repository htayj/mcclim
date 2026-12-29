(in-package #:clim-clx)

(defclass clx-ttf-port (ttf-port-mixin clim-clx:clx-render-port)
  ((glyph-set
    :initform nil
    :accessor glyph-set)
   (next-glyph-id
    :initform 0
    :accessor next-glyph-id)))

(defmethod find-port-type ((port (eql :clx-ttf)))
  (values 'clx-ttf-port (nth-value 1 (find-port-type :clx))))

(note-default-port-type (cond ((member :mcclim-ffi-freetype *features*) :clx-ff)
                              ((member :mcclim-clx-fb       *features*) :clx-fb)
                              ((member :mcclim-ugly         *features*) :clx)
                              (t :clx-ttf))
                        10)

(defun make-glyph-set (display)
  (xlib:render-create-glyph-set
   (xlib:find-standard-picture-format display :a8)))

(defvar *glyph-set-lock* (clim-sys:make-lock "glyph set"))

(defun ensure-glyph-set (port)
  (or (glyph-set port)
      (let* ((new (make-glyph-set (clx-port-display port)))
             (glyph-set (clim-sys:with-lock-held (*glyph-set-lock*)
                          (or (glyph-set port)
                              (setf (glyph-set port) new)))))
        (unless (eq glyph-set new)
          (xlib:render-free-glyph-set new))
        glyph-set)))

(defun free-glyph-set (port)
  (alexandria:when-let ((glyph-set (glyph-set port)))
    (xlib:render-free-glyph-set glyph-set)
    (setf (glyph-set port) nil)))

(defun draw-glyph-id (port)
  (clim-sys:atomic-incf (next-glyph-id port)))

;;; Restriction: no more than 65536 glyph pairs cached on a single display. I
;;; don't think that's unreasonable. Having keys as glyph pairs is essential for
;;; kerning where the same glyph may have different advance-dx values for
;;; different next elements. (byte 16 0) is the character code and (byte 16 16)
;;; is the next character code. For standalone glyphs (byte 16 16) is zero.

;;; The server gets a glyph in one request, which has a limit. A larger glyph goes there as strips,
;;; each a glyph of its own at the same origin, and only the last one moves the cursor.
(defun add-glyph (glyph-set next-id pixels pixel-bytes x0 y0 dx dy)
  "Give the server the glyph in the array PIXELS and return the list of its ids. NEXT-ID is a
function that returns a new id at each call."
  (destructuring-bind (height width) (array-dimensions pixels)
    (let* ((display (xlib::glyph-set-display glyph-set))
           (most-bytes (- (* 4 (xlib:display-max-request-length display)) 64))
           (rows (max 1 (floor most-bytes (* 4 (ceiling (* width pixel-bytes) 4))))))
      (loop for top from 0 below height by rows
            for bottom = (min height (+ top rows))
            for lastp = (= bottom height)
            for id = (funcall next-id)
            do (xlib:render-add-glyph glyph-set id
                                      :data (if (< (- bottom top) height)
                                                (copy-rows pixels top bottom)
                                                pixels)
                                      :x-origin x0 :y-origin (- y0 top)
                                      :x-advance (if lastp dx 0) :y-advance (if lastp dy 0))
            collect id))))

(defun copy-rows (pixels top bottom)
  (let* ((width (array-dimension pixels 1))
         (type (array-element-type pixels))
         (rows (make-array (list (- bottom top) width) :element-type type)))
    (replace (make-array (array-total-size rows) :element-type type :displaced-to rows)
             (make-array (array-total-size pixels) :element-type type :displaced-to pixels)
             :start2 (* top width))
    rows))

(defmethod font-generate-glyph :around
    ((port clx-ttf-port) font code direction)
  (declare (ignore font code direction))
  (let* ((info (call-next-method))
         (pixarray (glyph-info-pixarray info))
         (x0 (glyph-info-origin-x info))
         (y0 (glyph-info-origin-y info))
         (dx (glyph-info-advance-dx info))
         (dy (glyph-info-advance-dy info)))
    (when (= (array-dimension pixarray 0) 0)
      (setf pixarray (make-array (list 1 1)
                                 :element-type '(unsigned-byte 8)
                                 :initial-element 0)))
    (destructuring-bind (id . more-ids) (add-glyph (ensure-glyph-set port) (lambda () (draw-glyph-id port))
                   pixarray 1 x0 y0 dx dy)
      (setf (glyph-info-id info) id
            (glyph-info-more-ids info) more-ids))
    info))
