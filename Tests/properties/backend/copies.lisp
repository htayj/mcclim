(cl:in-package #:clim-properties)

;;; A copy has a source and a target of the size of a picture. Its route says which of them is a
;;; pixmap and which a medium; :WITHIN has one medium for both. The media are moved by the same
;;; distance, a pixmap has no transformation, and only a target medium has the clip.

(defparameter *backend-copy-routes*
  '((:pixmap-to-pixmap :pixmap :pixmap) (:pixmap-to-medium :pixmap :medium)
    (:medium-to-pixmap :medium :pixmap) (:medium-to-medium :medium :medium)
    (:within :medium :medium)))

(defparameter *backend-boole-operations*
  (list :clr boole-clr :set boole-set :1 boole-1 :2 boole-2 :c1 boole-c1 :c2 boole-c2
        :and boole-and :ior boole-ior :xor boole-xor :eqv boole-eqv :nand boole-nand
        :nor boole-nor :andc1 boole-andc1 :andc2 boole-andc2 :orc1 boole-orc1
        :orc2 boole-orc2))

(define-generator gen-backend-copy () #'listp
  (tuple (gen-member :pixmap-to-pixmap :pixmap-to-medium :medium-to-pixmap :medium-to-medium
                     :within)
         (tuple (gen-integer-in -6 45) (gen-integer-in -6 35))
         (tuple (gen-integer-in 1 45) (gen-integer-in 1 35))
         (tuple (gen-integer-in -6 45) (gen-integer-in -6 35))
         (tuple (gen-integer-in -5 5) (gen-integer-in -5 5))
         (frequency (1 nil)
                    (1 (tuple (gen-integer-in -4 36) (gen-integer-in -4 26)
                              (gen-integer-in 1 30) (gen-integer-in 1 30))))))

(defun backend-copy-places (copy)
  "Where the source and the target of COPY begin, in pixels."
  (destructuring-bind (route (from-x from-y) size (to-x to-y) (dx dy) clip) copy
    (declare (ignore size clip))
    (destructuring-bind (source target) (rest (assoc route *backend-copy-routes*))
      (flet ((place (kind x y)
               (if (eq kind :medium)
                   (list (+ x dx) (+ y dy))
                   (list x y))))
        (values (place source from-x from-y) (place target to-x to-y))))))

(defun backend-copy-inside-p (copy)
  (multiple-value-bind (from to) (backend-copy-places copy)
    (destructuring-bind (width height) (third copy)
      (loop for (x y) in (list from to)
            always (and (<= 0 x (- *backend-picture-width* width))
                        (<= 0 y (- *backend-picture-height* height)))))))

(defun backend-copy-moved-inside (copy)
  "COPY with other places, so that it needs no pixel outside of the pictures."
  (destructuring-bind (route from (width height) to (dx dy) clip) copy
    (let ((width (min width *backend-picture-width*))
          (height (min height *backend-picture-height*)))
      (destructuring-bind (source target) (rest (assoc route *backend-copy-routes*))
        (flet ((inside (kind place)
                 (destructuring-bind (x y) place
                   (let ((dx (if (eq kind :medium) dx 0)) (dy (if (eq kind :medium) dy 0)))
                     (list (- (min (max 0 (+ x dx)) (- *backend-picture-width* width)) dx)
                           (- (min (max 0 (+ y dy)) (- *backend-picture-height* height))
                              dy))))))
          (list route (inside source from) (list width height) (inside target to)
                (list dx dy) clip))))))

(defun backend-copied-picture (copy operation source target)
  "The pictures SOURCE and TARGET combined by COPY. Pixels that one of them lacks are left out."
  (destructuring-bind (route from (width height) to (dx dy) clip) copy
    (declare (ignore from to dx dy))
    (let ((clip (and (not (member route '(:pixmap-to-pixmap :medium-to-pixmap))) clip))
          (function (getf *backend-boole-operations* operation)))
      (multiple-value-bind (from to) (backend-copy-places copy)
        (backend-picture
         (lambda (x y)
           (let ((column (- x (first to))) (row (- y (second to))) (old (aref target y x)))
             (if (and (< -1 column width) (< -1 row height)
                      (array-in-bounds-p source (+ row (second from)) (+ column (first from)))
                      (or (null clip)
                          (destructuring-bind (clip-x clip-y clip-width clip-height) clip
                            (and (< -1 (- x clip-x) clip-width)
                                 (< -1 (- y clip-y) clip-height)))))
                 (boole function
                        (aref source (+ row (second from)) (+ column (first from))) old)
                 old))))))))

(defun backend-clip-region (clip)
  "The region of CLIP: NIL for all, X Y WIDTH HEIGHT, or a shape and what it is made of."
  (flet ((rectangle (x y width height)
           (make-rectangle* x y (+ x width) (+ y height))))
    (case (first clip)
      ((nil) +everywhere+)
      (:ellipse (destructuring-bind (x y radius-x radius-y) (rest clip)
                  (make-ellipse* x y radius-x 0 0 radius-y)))
      (:both (region-union (apply #'rectangle (second clip)) (apply #'rectangle (third clip))))
      (t (apply #'rectangle clip)))))

(defun backend-make-copy (copy operation source source-medium target target-medium)
  (destructuring-bind (route (from-x from-y) (width height) (to-x to-y) (dx dy) clip) copy
    (declare (ignore route))
    (flet ((copy ()
             (climi::with-copy-function
                 ((getf *backend-boole-operations* operation) (or target-medium source-medium))
               (medium-copy-area source from-x from-y width height target to-x to-y)))
           (call-moved (medium clip function)
             (if medium
                 (with-drawing-options
                     (medium :clipping-region (backend-clip-region clip))
                   (with-translation (medium dx dy)
                     (funcall function)))
                 (funcall function))))
      (if (eq source target)
          (call-moved target clip #'copy)
          (call-moved (and (eq source source-medium) source) nil
                      (lambda ()
                        (call-moved (and (eq target target-medium) target) clip #'copy)))))))

(defun backend-call-with-picture-pixmap (medium rectangles function)
  "Call FUNCTION with a pixmap that shows RECTANGLES."
  (let ((pixmap (with-output-to-pixmap (pixmap-medium medium
                                        :width *backend-picture-width*
                                        :height *backend-picture-height*)
                  (backend-draw-rectangles pixmap-medium rectangles))))
    (unwind-protect (funcall function pixmap)
      (deallocate-pixmap pixmap))))

(defun backend-picture-after-drawing (medium function)
  "The picture on a new pixmap after FUNCTION was called with a medium for it."
  (let ((pixmap (with-output-to-pixmap (pixmap-medium medium
                                        :width *backend-picture-width*
                                        :height *backend-picture-height*)
                  (funcall function pixmap-medium))))
    (unwind-protect (backend-pixmap-picture pixmap)
      (deallocate-pixmap pixmap))))

(defun backend-picture-after-copy (medium copy operation source target)
  "What the rectangles TARGET look like after COPY from the rectangles SOURCE."
  (ecase (first copy)
    (:pixmap-to-pixmap
     (backend-call-with-picture-pixmap
      medium source
      (lambda (from)
        (backend-call-with-picture-pixmap
         medium target
         (lambda (to)
           (backend-make-copy copy operation from medium to nil)
           (backend-pixmap-picture to))))))
    (:pixmap-to-medium
     (backend-call-with-picture-pixmap
      medium source
      (lambda (from)
        (backend-picture-after-drawing
         medium (lambda (to)
                  (backend-draw-rectangles to target)
                  (backend-make-copy copy operation from nil to to))))))
    (:medium-to-pixmap
     (backend-call-with-picture-pixmap
      medium target
      (lambda (to)
        (backend-picture-after-drawing
         medium (lambda (from)
                  (backend-draw-rectangles from source)
                  (backend-make-copy copy operation from from to nil)))
        (backend-pixmap-picture to))))
    (:medium-to-medium
     (backend-picture-after-drawing
      medium (lambda (to)
               (backend-draw-rectangles to target)
               (backend-picture-after-drawing
                medium (lambda (from)
                         (backend-draw-rectangles from source)
                         (backend-make-copy copy operation from from to to))))))
    (:within
     (backend-picture-after-drawing
      medium (lambda (medium)
               (backend-draw-rectangles medium target)
               (backend-make-copy copy operation medium medium medium medium))))))

(defun backend-check-copy (copy operation source target)
  (classify (first copy))
  (let ((source (if (eq (first copy) :within) target source)))
    (call-with-backend-drawing-medium
     (lambda (medium)
       (backend-check-picture
        (backend-copied-picture copy operation (backend-rectangles-picture source)
                                (backend-rectangles-picture target))
        (backend-picture-after-copy medium copy operation source target))))))

(define-backend-property backend.copies.carry-the-pixels
    ((copy (gen-backend-copy))
     (source (list (gen-backend-rectangle) :min-length 1 :max-length 4))
     (target (list (gen-backend-rectangle) :min-length 1 :max-length 4)))
    (:needs (:pixels :read-pixels :pixmaps :copy-area) :cost :heavy)
  (backend-check-copy (backend-copy-moved-inside copy) :1 source target))

(define-backend-property backend.copies.leave-out-what-is-outside
    ((copy (gen-backend-copy))
     (source (list (gen-backend-rectangle) :min-length 1 :max-length 4))
     (target (list (gen-backend-rectangle) :min-length 1 :max-length 4)))
    (:needs (:pixels :read-pixels :pixmaps :copy-area) :cost :heavy)
  (classify (if (backend-copy-inside-p copy) :inside :outside))
  (backend-check-copy copy :1 source target))

(define-backend-property backend.copies.combine-the-pixels
    ((operation (gen-member :clr :set :1 :2 :c1 :c2 :and :ior :xor :eqv :nand :nor :andc1 :andc2
                            :orc1 :orc2))
     (copy (gen-backend-copy))
     (source (list (gen-backend-rectangle) :min-length 1 :max-length 4))
     (target (list (gen-backend-rectangle) :min-length 1 :max-length 4)))
    (:needs (:pixels :read-pixels :pixmaps :copy-area :copy-functions) :cost :heavy)
  (backend-check-copy (backend-copy-moved-inside copy) operation source target))

;;; The clip selects the pixels of a copy as it does those of a rectangle that covers all.

(defun backend-clipped-picture (medium clip picture target)
  "PICTURE inside of CLIP and TARGET outside."
  (let ((mask (backend-picture-after-drawing
               medium (lambda (medium)
                        (backend-draw-rectangles medium '())
                        (with-drawing-options (medium :clipping-region
                                                      (backend-clip-region clip))
                          (draw-rectangle* medium 0 0 *backend-picture-width*
                                           *backend-picture-height* :ink +black+))))))
    (backend-picture (lambda (x y)
                       (aref (if (zerop (aref mask y x)) picture target) y x)))))

(define-backend-property backend.copies.follow-the-shape-of-the-clip
    ((operation (gen-member :1 :xor))
     (copy (gen-backend-copy))
     (clip (frequency
            (1 (tuple (gen-member :ellipse) (gen-integer-in 0 40) (gen-integer-in 0 30)
                      (gen-integer-in 1 25) (gen-integer-in 1 25)))
            (1 (tuple (gen-member :both)
                      (tuple (gen-integer-in -4 36) (gen-integer-in -4 26)
                             (gen-integer-in 1 30) (gen-integer-in 1 30))
                      (tuple (gen-integer-in -4 36) (gen-integer-in -4 26)
                             (gen-integer-in 1 30) (gen-integer-in 1 30))))))
     (source (list (gen-backend-rectangle) :min-length 1 :max-length 4))
     (target (list (gen-backend-rectangle) :min-length 1 :max-length 4)))
    (:needs (:pixels :read-pixels :pixmaps :copy-area :copy-functions) :cost :heavy)
  (classify (first clip))
  (destructuring-bind (route from size to move &rest rest) copy
    (declare (ignore rest))
    (let* ((route (case route
                    (:pixmap-to-pixmap :pixmap-to-medium)
                    (:medium-to-pixmap :medium-to-medium)
                    (t route)))
           (source (if (eq route :within) target source))
           (from-picture (backend-rectangles-picture source))
           (to-picture (backend-rectangles-picture target)))
      (call-with-backend-drawing-medium
       (lambda (medium)
         (backend-check-picture
          (backend-clipped-picture
           medium clip
           (backend-copied-picture (list route from size to move nil) operation
                                   from-picture to-picture)
           to-picture)
          (backend-picture-after-copy medium (list route from size to move clip) operation
                                      source target)))))))

(define-backend-property backend.pixmap.has-its-size
    ((width (gen-integer-in 1 200)) (height (gen-integer-in 1 200)))
    (:needs (:pixmaps))
  (call-with-backend-drawing-medium
   (lambda (medium)
     (let ((pixmap (allocate-pixmap medium width height)))
       (holds (eql width (pixmap-width pixmap)))
       (holds (eql height (pixmap-height pixmap)))
       (holds (typep (pixmap-depth pixmap) '(integer 1)))
       (deallocate-pixmap pixmap)))))

(define-backend-property backend.window.pixels-move
    ((rectangles (list (gen-backend-rectangle) :min-length 1 :max-length 6))
     (from (tuple (gen-integer-in 0 39) (gen-integer-in 0 29)))
     (size (tuple (gen-integer-in 1 40) (gen-integer-in 1 30)))
     (to (tuple (gen-integer-in 0 39) (gen-integer-in 0 29))))
    (:needs (:mirrors :x-windows :pixels :read-pixels :move-pixels) :cost :heavy)
  (destructuring-bind (route (from-x from-y) (width height) (to-x to-y) &rest rest)
      (backend-copy-moved-inside (list :pixmap-to-pixmap from size to '(0 0) nil))
    (declare (ignore route rest))
    (with-backend-port (port)
      (with-backend-window (window port)
        (backend-check-port-lives port)
        (let* ((before (backend-rectangles-picture rectangles))
               (expected (backend-copied-picture
                          (list :pixmap-to-pixmap (list from-x from-y) (list width height)
                                (list to-x to-y) '(0 0) nil)
                          :1 before before))
               (medium (sheet-medium window)))
          (backend-call-with-x-window
           "Backend"
           (lambda (x-window)
             ;; What is drawn before the window is shown may be lost.
             (loop with deadline = (+ (backend-now) 5)
                   for moved = (progn
                                 (backend-draw-rectangles medium rectangles)
                                 (medium-finish-output medium)
                                 (climi::with-mirror-locked (window :geometry)
                                   (climb:move-mirror-pixels
                                    port window from-x from-y
                                    (+ from-x width) (+ from-y height)
                                    (- to-x from-x) (- to-y from-y))))
                   for (shown reason) = (progn (medium-finish-output medium)
                                               (backend-check-port-lives port)
                                               (multiple-value-list
                                                (backend-shown-picture x-window)))
                   do (holds moved "the pixels were not moved")
                   until (or (equalp expected shown) (> (backend-now) deadline))
                   do (sleep 1/50)
                   finally (holds shown "the window is not shown: ~A" reason)
                           (backend-check-picture expected shown)))))))))
