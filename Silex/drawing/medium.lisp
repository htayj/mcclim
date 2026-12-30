;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 1998-2000 by Michael McDonald <mikemac@mikemac.com>
;;;  (c) copyright 2002-2003 by Gilbert Baumann <unk6@rz.uni-karlsruhe.de>
;;;  (c) copyright 2014 by Robert Strandh <robert.strandh@gmail.com>
;;;  (c) copyright 2020-2022 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Implementation of the graphics state, mediums and line styles.
;;;

(in-package #:clim-internals)

;;; GRAPHICS-STATE class

;;; Factor out the graphics state portions of the output records so
;;; they can be manipulated seperately e.g., by incremental
;;; display. The individual slots of a graphics state are factored
;;; into mixin classes so that each output record can capture only the
;;; state that it needs. -- moore
;;;
;;; Now graphics-state is an ancestor of both medium and some of
;;; output-records. Thanks to that we can treat medium as
;;; graphics-state without consing new objects and assign its state
;;; from another graphics-state object. -- jd

(defclass graphics-state ()
  ()
  (:documentation "Stores those parts of the medium/stream graphics state
  that need to be restored when drawing an output record"))

(defmacro define-graphics-state-mixin (class-name slot-names &rest readers)
  "READERS is a plist of slot names and the functions that read them from a stream, if
not the accessor of the medium."
  `(progn
     (defclass ,class-name (graphics-state)
       ,(loop for slot-name in slot-names
              for initarg = (make-keyword slot-name)
              for acc-name = (symbol-concat "GRAPHICS-STATE-" slot-name)
              collect `(,slot-name :initarg ,initarg :accessor ,acc-name)))
     (defmethod initialize-instance :after
         ((object ,class-name) &key (stream nil))
       (when stream
         ,@(loop for slot-name in slot-names
                 for reader-name = (getf readers slot-name (symbol-concat "MEDIUM-" slot-name))
                 collect `(unless (slot-boundp object ',slot-name)
                            (setf (slot-value object ',slot-name)
                                  (,reader-name stream))))))
     (defmethod (setf graphics-state) :after
         ((new-gs ,class-name) (old-gs ,class-name))
       ,@(loop for slot-name in slot-names
               collect `(setf (slot-value old-gs ',slot-name)
                              (slot-value new-gs ',slot-name))))))

(define-graphics-state-mixin gs-transformation-mixin
    (transformation))

(define-graphics-state-mixin gs-clip-mixin
    (clipping-region))

(define-graphics-state-mixin gs-ink-mixin
    (ink))

(define-graphics-state-mixin gs-line-style-mixin
    (line-style))

(define-graphics-state-mixin gs-text-style-mixin
    (text-style)
  text-style medium-merged-text-style)

(define-graphics-state-mixin gs-layout-mixin
    (line-direction
     page-direction))

(defvar *default-line-direction* :left-to-right)
(defvar *default-page-direction* :top-to-bottom)
(defvar *default-line-style* (make-line-style))

(defclass complete-medium-state (gs-transformation-mixin
                                 gs-clip-mixin
                                 gs-ink-mixin
                                 gs-line-style-mixin
                                 gs-text-style-mixin
                                 gs-layout-mixin)
  ((transformation
    :type transformation
    :initform +identity-transformation+
    :accessor medium-transformation)
   (clipping-region
    :type region
    :initform +everywhere+
    :accessor medium-region
    :documentation "Clipping region in the SHEET coordinates. A stream is a sheet too, so
neither this slot nor the transformation has an initarg: that is the place of the sheet.")
   (ink
    :initarg :ink
    :initform +foreground-ink+
    :accessor medium-ink)
   (line-style
    :initarg :line-style
    :initform *default-line-style*
    :accessor medium-line-style)
   (text-style
    :initarg :text-style
    :initform *default-text-style*
    :accessor medium-text-style
    :type text-style)
   (line-direction
    :initarg :line-direction
    :initform *default-line-direction*
    :accessor medium-line-direction)
   (page-direction
    :initarg :page-direction
    :initform *default-page-direction*
    :accessor medium-page-direction)
   ;; Default values
   (foreground
    :initarg :foreground
    :initform +black+
    :accessor medium-foreground)
   (background
    :initarg :background
    :initform +white+
    :accessor medium-background)
   (default-text-style
    :initarg :default-text-style
    :initform *default-text-style*
    :accessor medium-default-text-style
    :type text-style)
   ;; The medium of a recording stream takes over a new text style of the stream, but not
   ;; while a text style is bound.
   (followed-text-style
    :initform nil
    :accessor followed-text-style)
   (followed-colors
    :initform '()
    :accessor followed-colors)
   (text-style-bindings
    :initform 0
    :type fixnum
    :accessor text-style-bindings)))

(defmethod (setf graphics-state) ((new-gs graphics-state) (gs graphics-state))
  #+(or) "This is a no-op, but :after methods don't work without a primary method.")

(defmethod (setf graphics-state) :after
    ((new-gs complete-medium-state) (gs complete-medium-state))
  (setf (slot-value gs 'default-text-style) (slot-value new-gs 'default-text-style)))


;;; MEDIUM class

(defclass transform-coordinates-mixin ()
  ;; This class is reponsible for transforming coordinates in an :around method
  ;; on medium-draw-xyz. It is mixed into basic-medium. We should document it
  ;; and mix it in the appropriate downstream backend-specific medium.  Mixing
  ;; in basic-medium makes hardware-based transformations hard. -- jd 2018-03-06
  ())

(defgeneric medium-window-sheet (medium)
  (:documentation "The sheet that MEDIUM draws on by itself, or NIL. The cached geometry of this
sheet depends on the options of MEDIUM.")
  (:method ((medium medium))
    (medium-sheet medium)))

(defclass basic-medium (transform-coordinates-mixin
                        multiline-medium-mixin
                        complete-medium-state
                        medium)
  ((sheet :initarg :sheet
          :initform nil ;; NIL means that medium is not linked to a sheet
          :reader medium-sheet
          :reader medium-window-sheet
          :writer (setf %medium-sheet))
   (former-sheet :initform nil
                 :accessor medium-former-sheet)
   (port :initarg :port
         :accessor port)
   (drawable :initform nil
             :accessor %medium-drawable)
   (buffering-p :initform nil
                :accessor medium-buffering-output-p)
   (state-cached-p :initform nil
                   :accessor medium-state-cached-p))
  (:documentation "The basic class, on which all CLIM mediums are built."))

(defun invoke-with-medium-state-cached (medium continuation)
  (when (medium-state-cached-p medium)
    (error "The state of ~S is already cached." medium))
  (setf (medium-state-cached-p medium) t)
  (unwind-protect (funcall continuation)
    (setf (medium-state-cached-p medium) nil)))

(defmacro with-medium-state-cached ((medium) &body body)
  "Return the values of BODY. The state of MEDIUM is not cached, so that this
saves no time; it is an error to nest it for one medium."
  `(invoke-with-medium-state-cached ,medium (lambda () ,@body)))

(defmethod medium-drawable ((medium basic-medium))
  (or (%medium-drawable medium)
      (when-let ((sheet (medium-sheet medium)))
        (sheet-mirror sheet))))

(defmethod (setf medium-drawable) (new-drawable (medium basic-medium))
  (setf (%medium-drawable medium) new-drawable))

(defmethod medium-clipping-region ((medium complete-medium-state))
  (untransform-region (medium-transformation medium)
                      (medium-region medium)))

(defmethod (setf medium-clipping-region) (region (medium complete-medium-state))
  (setf (medium-region medium)
        (transform-region (medium-transformation medium) region)))

(defmethod medium-merged-text-style ((medium medium))
  (merge-text-styles (medium-text-style medium) (medium-default-text-style medium)))

(defun medium-effective-line-style (medium)
  (let ((line-style (medium-line-style medium)))
    (if (eq (line-style-unit line-style) :coordinate)
        (line-style-in-device-units line-style medium)
        line-style)))

(defmethod medium-miter-limit ((medium medium))
  #.(* 2 single-float-epsilon))

;;; Medium Device functions

(defmethod medium-device-transformation ((medium medium))
  (if-let ((sheet (medium-sheet medium)))
    (sheet-device-transformation sheet)
    (medium-transformation medium)))

(defmethod medium-device-region ((medium medium))
  (if-let ((sheet (medium-sheet medium)))
    (sheet-device-region sheet)
    (transform-region (medium-device-transformation medium)
                      (medium-clipping-region medium))))

(defmethod medium-native-transformation ((medium medium))
  (if-let ((sheet (medium-sheet medium)))
    (sheet-native-transformation sheet)
    +identity-transformation+))

(defmethod medium-native-region ((medium medium))
  (if-let ((sheet (medium-sheet medium)))
    (sheet-native-region sheet)
    (transform-region (compose-transformations (medium-native-transformation medium)
                                               (medium-transformation medium))
                      (medium-clipping-region medium))))


;;; Misc ops

(defmacro with-output-buffered ((medium &optional (buffer-p t)) &body body)
  (with-gensyms (cont)
    `(flet ((,cont () ,@body))
       (declare (dynamic-extent (function ,cont)))
       (invoke-with-output-buffered ,medium (function ,cont) ,buffer-p))))

;;; Default method.
(defmethod invoke-with-output-buffered
    (sheet continuation &optional (buffered-p t))
  (declare (ignore sheet buffered-p))
  (funcall continuation))

(defmacro with-clipping-region ((stream clipping-region) &body body)
  (with-stream-designator (stream '*standard-output*)
    (with-gensyms (cont medium)
      `(flet ((,cont (,medium)
                (declare (ignore ,medium))
                ,@body))
         (declare (dynamic-extent (function ,cont)))
         (invoke-with-clipping-region ,stream (function ,cont) ,clipping-region)))))

;;; This operator is specializable to allow creating compound output records
;;; responsible for clipping the output. -- jd 2022-11-03
(defgeneric invoke-with-clipping-region (medium continuation region)
  (:argument-precedence-order region medium continuation))

(defmethod invoke-with-clipping-region (medium continuation (region null))
  (declare (ignore region))
  (funcall continuation medium))

(defmethod invoke-with-clipping-region (medium continuation (region everywhere-region))
  (declare (ignore region))
  (funcall continuation medium))

(defun call-with-clipping-region (medium continuation region)
  (let* ((old-region (medium-clipping-region medium))
         (slanted (typecase medium
                    (sheet (sheet-slanted-p medium))
                    (medium (sheet-slanted-p (medium-window-sheet medium))))))
    (if (or (eq region +everywhere+)
            (eq region old-region)
            (and (or (not slanted) (rectanglep region))
                 (region-contains-region-p region old-region)))
        (funcall continuation medium)
        (let ((old-clip (medium-region medium)))
          (unwind-protect
               (progn
                 (setf (medium-clipping-region medium)
                       (if (and slanted
                                (not (and (rectanglep region) (rectanglep old-region))))
                           (unmerged-intersection region old-region)
                           (region-intersection region old-region)))
                 (funcall continuation medium))
            (setf (medium-region medium) old-clip))))))

(defmethod invoke-with-clipping-region ((medium medium) continuation region)
  (call-with-clipping-region medium continuation region))


;;; Pixmaps

(defvar *copy-function* boole-1
  "The BOOLE operation that MEDIUM-COPY-AREA applies to the source and the
destination pixels.")

(defgeneric copy-functions-supported-p (drawable)
  (:documentation "Whether MEDIUM-COPY-AREA uses *COPY-FUNCTION* for DRAWABLE. When
it does not, an operation other than BOOLE-1 is an error.")
  (:method (drawable)
    (declare (ignore drawable))
    nil))

(defun check-copy-function (function drawable)
  (unless (member function (list boole-clr boole-set boole-1 boole-2 boole-c1 boole-c2
                                 boole-and boole-ior boole-xor boole-eqv boole-nand
                                 boole-nor boole-andc1 boole-andc2 boole-orc1 boole-orc2))
    (error "~S is not a BOOLE operation." function))
  (unless (or (eql function boole-1) (copy-functions-supported-p drawable))
    (error "~S can't combine the source with the destination." drawable))
  function)

(defmacro with-copy-function ((function drawable) &body body)
  `(let ((*copy-function* (check-copy-function ,function ,drawable)))
     ,@body))

(defmethod medium-copy-area ((from-drawable basic-medium) from-x from-y width height
                             to-drawable to-x to-y)
  (declare (ignore from-x from-y width height to-drawable to-x to-y))
  (error "MEDIUM-COPY-AREA is not implemented for basic MEDIUMs"))

(defmethod medium-copy-area (from-drawable from-x from-y width height
                             (to-drawable basic-medium) to-x to-y)
  (declare (ignore from-drawable from-x from-y width height to-x to-y))
  (error "MEDIUM-COPY-AREA is not implemented for basic MEDIUMs"))

(defun output-to-new-pixmap (target sheet cont width height)
  "Return a new pixmap for TARGET, a medium or a sheet, on which CONT has drawn. If CONT does
not return, nobody gets the pixmap, and it is deallocated."
  (let ((port (port target))
        (pixmap (allocate-pixmap target width height))
        (finishedp nil))
    (unwind-protect
         (let ((pixmap-medium (make-medium port sheet)))
           (degraft-medium pixmap-medium port target)
           (letf (((medium-drawable pixmap-medium) pixmap)
                  ((medium-clipping-region pixmap-medium) (make-rectangle* 0 0 width height))
                  ((medium-background pixmap-medium) +transparent-ink+))
             (medium-clear-area pixmap-medium 0 0 width height)
             (funcall cont pixmap-medium))
           (setf finishedp t)
           pixmap)
      (unless finishedp
        (deallocate-pixmap pixmap)))))

(defmethod invoke-with-output-to-pixmap ((medium basic-medium) cont &key width height)
  (unless (and width height)
    (error "WITH-OUTPUT-TO-PIXMAP: please provide :WIDTH and :HEIGHT."))
  (output-to-new-pixmap medium (medium-sheet medium) cont width height))


;;; Medium-specific Drawing Functions

;;; TRANSFORM-COORDINATES-MIXIN methods change the medium transformation to
;;; identity in order to avoid transforming coordinates multiple times by the
;;; backends. On the other hand LINE-STYLE-EFFECTIVE-{THICKNESS,DASHES} uses the
;;; medium transformation when the line unit is :COORDINATE. We address this
;;; issue by supplementing a line style with the unit :device. -- jd 2022-04-05

(defmacro with-identity-transformation* ((medium &rest coords) &body body)
  (with-gensyms (transformation)
    `(let ((,transformation (medium-transformation ,medium)))
       (if (identity-transformation-p ,transformation)
           (progn ,@body)
           (with-transformed-positions* (,transformation ,@coords)
             (letf (((medium-line-style ,medium) (medium-effective-line-style ,medium))
                    ((medium-transformation ,medium) +identity-transformation+))
               ,@body))))))

(defmethod medium-draw-point* :around ((medium transform-coordinates-mixin) x y)
  (with-identity-transformation* (medium x y)
    (call-next-method medium x y)))

(defmethod medium-draw-points* :around ((medium transform-coordinates-mixin) coord-seq)
  (with-identity-transformation* (medium coord-seq)
    (call-next-method medium coord-seq)))

(defmethod medium-draw-line* :around ((medium transform-coordinates-mixin) x1 y1 x2 y2)
  (with-identity-transformation* (medium x1 y1 x2 y2)
    (call-next-method medium x1 y1 x2 y2)))

(defmethod medium-draw-lines* :around ((medium transform-coordinates-mixin) coord-seq)
  (with-identity-transformation* (medium coord-seq)
    (call-next-method medium coord-seq)))

(defmethod medium-draw-polygon* :around ((medium transform-coordinates-mixin) coord-seq closed filled)
  (with-identity-transformation* (medium coord-seq)
    (call-next-method medium coord-seq closed filled)))

(defmethod medium-draw-bezigon* :around ((medium transform-coordinates-mixin) coord-seq closed filled)
  (with-identity-transformation* (medium coord-seq)
    (call-next-method medium coord-seq closed filled)))

(defun expand-rectangle-coords (left top right bottom)
  "Expand the two corners of a rectangle into a polygon coord-seq"
  (vector left top right top right bottom left bottom))

(defmethod medium-draw-rectangle* :around ((medium transform-coordinates-mixin) x1 y1 x2 y2 filled)
  (if (rectilinear-transformation-p (medium-transformation medium))
      (with-identity-transformation* (medium x1 y1 x2 y2)
        (call-next-method medium (min x1 x2) (min y1 y2) (max x1 x2) (max y1 y2) filled))
      (medium-draw-polygon* medium (expand-rectangle-coords x1 y1 x2 y2) t filled)))

(defmethod medium-draw-rectangles* :around ((medium transform-coordinates-mixin) coord-seq filled)
  (if (rectilinear-transformation-p (medium-transformation medium))
      (with-identity-transformation* (medium coord-seq)
        (call-next-method medium coord-seq filled))
      (do-sequence ((x1 y1 x2 y2) coord-seq)
        (medium-draw-polygon* medium (vector x1 y1 x1 y2 x2 y2 x2 y1) t filled))))

(defmethod medium-draw-ellipse* :around ((medium transform-coordinates-mixin)
                                         cx cy rdx1 rdy1 rdx2 rdy2 eta1 eta2 filled)
  (let ((tr (medium-transformation medium)))
    (with-identity-transformation (medium)
      (if (identity-transformation-p tr)
          (call-next-method)
          (multiple-value-bind (cx cy rdx1 rdy1 rdx2 rdy2 eta1 eta2)
              (transform-ellipse tr cx cy rdx1 rdy1 rdx2 rdy2 eta1 eta2)
            (call-next-method medium cx cy rdx1 rdy1 rdx2 rdy2 eta1 eta2 filled))))))

(defmethod medium-draw-pattern* :around ((medium transform-coordinates-mixin) pattern x y)
  (with-identity-transformation* (medium x y)
    (call-next-method medium pattern x y)))

;;; If TRANSFORM-GLYPHS was always T, that is "text-size-unit" was always
;;; :COORDINATE, then this method would be correct,.  -- jd 2024-06-29
#+ (or)
(defmethod medium-draw-text* :around ((medium transform-coordinates-mixin)
                                      string x y start end
                                      align-x align-y toward-x toward-y transform-glyphs)
  (with-identity-transformation* (medium x y toward-x toward-y)
    (call-next-method medium string x y start end align-x align-y toward-x toward-y transform-glyphs)))

;;; Tables draw a transparent rectangle in each cell, so it pays to notice that
;;; nothing is to be drawn before the backend does.
(macrolet ((define-invisible-output (&rest functions)
             `(progn
                ,@(loop for (name . parameters) in functions
                        collect `(defmethod ,name :around ((medium basic-medium) ,@parameters)
                                   (declare (ignore ,@parameters))
                                   (unless (eq (medium-ink medium) +transparent-ink+)
                                     (call-next-method)))))))
  (define-invisible-output
    (medium-draw-point* x y)
    (medium-draw-points* coord-seq)
    (medium-draw-line* x1 y1 x2 y2)
    (medium-draw-lines* coord-seq)
    (medium-draw-polygon* coord-seq closed filled)
    (medium-draw-bezigon* coord-seq closed filled)
    (medium-draw-rectangle* x1 y1 x2 y2 filled)
    (medium-draw-rectangles* coord-seq filled)
    (medium-draw-ellipse* cx cy rdx1 rdy1 rdx2 rdy2 eta1 eta2 filled)))

;;; A record keeps a text without a target as it is, so that the text is level too when the
;;; record is replayed in other coordinates. The methods of the backends get a target always.
(defmethod medium-draw-text* :around ((medium basic-medium) string x y start end align-x align-y
                                      toward-x toward-y transform-glyphs)
  (unless (eq (medium-ink medium) +transparent-ink+)
    (if (and toward-x toward-y)
        (call-next-method)
        (multiple-value-bind (toward-x toward-y)
            (text-target medium x y toward-x toward-y transform-glyphs)
          (call-next-method medium string x y start end align-x align-y toward-x toward-y
                            transform-glyphs)))))

;;; A sheet is passed on as it is: its primary method calls again with its medium, which can be
;;; the medium of the other argument. Both positions are transformed then.
(defmethod medium-copy-area :around ((from-drawable transform-coordinates-mixin)
                                     from-x from-y width height
                                     (to-drawable transform-coordinates-mixin) to-x to-y)
  (if (eq from-drawable to-drawable)
      (with-identity-transformation* (from-drawable from-x from-y to-x to-y)
        (call-next-method from-drawable from-x from-y width height to-drawable to-x to-y))
      (with-identity-transformation* (from-drawable from-x from-y)
        (with-identity-transformation* (to-drawable to-x to-y)
          (call-next-method from-drawable from-x from-y width height to-drawable to-x to-y)))))

(defmethod medium-copy-area :around ((from-drawable transform-coordinates-mixin)
                                     from-x from-y width height
                                     to-drawable to-x to-y)
  (if (sheetp to-drawable)
      (call-next-method)
      (with-identity-transformation* (from-drawable from-x from-y)
        (call-next-method from-drawable from-x from-y width height to-drawable to-x to-y))))

(defmethod medium-copy-area :around (from-drawable from-x from-y width height
                                     (to-drawable  transform-coordinates-mixin)
                                     to-x to-y)
  (if (sheetp from-drawable)
      (call-next-method)
      (with-identity-transformation* (to-drawable to-x to-y)
        (call-next-method from-drawable from-x from-y width height to-drawable to-x to-y))))

;;; Fallback methods relying on MEDIUM-DRAW-POLYGON*

(defmethod medium-draw-point* ((medium basic-medium) x y)
  (let ((radius (line-style-effective-thickness (medium-line-style medium) medium)))
    (medium-draw-circle* medium x y radius 0 (* 2 pi) t)))

(defmethod medium-draw-line* ((medium basic-medium) x1 y1 x2 y2)
  (medium-draw-polygon* medium (list x1 y1 x2 y2) nil nil))

(defmethod medium-draw-rectangle* ((medium basic-medium) x1 y1 x2 y2 filled)
  (medium-draw-polygon* medium (list x1 y1 x2 y1 x2 y2 x1 y2) t filled))

(defmethod medium-draw-circle* ((medium basic-medium) cx cy radius eta1 eta2 filled)
  (medium-draw-ellipse* medium cx cy radius 0 0 radius eta1 eta2 filled))

(defmethod medium-draw-ellipse* ((medium basic-medium)
                                 cx cy rdx1 rdy1 rdx2 rdy2 eta1 eta2 filled)
  (let ((coords (polygonalize-ellipse cx cy rdx1 rdy1 rdx2 rdy2 eta1 eta2 :filled filled)))
    (medium-draw-polygon* medium coords nil filled)))

#+ (or)
(defmethod medium-draw-circle* ((medium basic-medium) cx cy radius eta1 eta2 filled)
  (medium-draw-ellipse* medium cx cy radius 0 0 radius eta1 eta2 filled))

(defun medium-draw-bezier-curve* (medium coord-seq filled)
  (unless (= 2 (mod (length coord-seq) 6))
    (error "A Bezier curve has 3n+1 points, not ~D coordinates." (length coord-seq)))
  (medium-draw-bezigon* medium coord-seq filled filled))

(defmethod medium-draw-bezigon* ((medium basic-medium) coord-seq closed filled)
  (let ((polygon-coord-seq (polygonalize-bezigon coord-seq)))
    (medium-draw-polygon* medium polygon-coord-seq closed filled)))

;;; Fall-through Methods For Multiple Objects Drawing Functions

(defmethod medium-draw-points* ((medium transform-coordinates-mixin) coord-seq)
  (do-sequence ((x y) coord-seq)
    (medium-draw-point* medium x y)))

(defmethod medium-draw-lines* ((medium transform-coordinates-mixin) position-seq)
  (do-sequence ((x1 y1 x2 y2) position-seq)
    (medium-draw-line* medium x1 y1 x2 y2)))

(defmethod medium-draw-rectangles* ((medium transform-coordinates-mixin) coord-seq filled)
  (do-sequence ((x1 y1 x2 y2) coord-seq)
    (medium-draw-rectangle* medium x1 y1 x2 y2 filled)))

(defmethod medium-draw-string* ((medium medium) string x y start end align-x align-y
                                toward-x toward-y transform-glyphs)
  (medium-draw-text* medium string x y start end align-x align-y
                     toward-x toward-y transform-glyphs))

(defmethod medium-draw-character* ((medium medium) character x y align-x align-y
                                   toward-x toward-y transform-glyphs)
  (medium-draw-string* medium (string character) x y 0 1 align-x align-y
                       toward-x toward-y transform-glyphs))

(defmethod medium-draw-pixmap* ((medium basic-medium) pixmap x y function)
  (copy-from-pixmap pixmap 0 0 (pixmap-width pixmap) (pixmap-height pixmap)
                    medium x y function))

;;; Other fallback methods
(defmethod medium-draw-pattern* ((medium basic-medium) pattern x y)
  (let ((new (transform-region (make-translation-transformation x y) pattern)))
    (letf (((medium-ink medium) new))
      (medium-draw-rectangle* medium x y
                              (+ x (pattern-width new))
                              (+ y (pattern-height new))
                              t))))


;;; Other Medium-specific Output Functions

(defmethod medium-finish-output ((medium basic-medium))
  nil)

(defmethod medium-force-output ((medium basic-medium))
  nil)

(defmethod medium-clear-area ((medium basic-medium) left top right bottom)
  (draw-rectangle* medium left top right bottom
                   :ink (compose-over (medium-background medium) +black+)))

(defmethod medium-beep ((medium basic-medium))
  nil)

;;;;;;;;;

(defmethod engraft-medium ((medium basic-medium) port sheet)
  (declare (ignorable port))
  (assert (eq (port medium) port))
  (setf (%medium-sheet medium) sheet))

(defmethod degraft-medium ((medium basic-medium) port sheet)
  (declare (ignorable port sheet))
  (assert (eq (port medium) port))
  (setf (medium-former-sheet medium) (medium-sheet medium)
        (%medium-sheet medium) nil))

(defmethod allocate-medium ((port port) sheet)
  ;; If we decide to use the resource pool, then this method should at least
  ;; setf the port of a recycled medium.
  (make-medium port sheet))

(defmethod make-medium ((port port) sheet)
  (make-instance 'basic-medium :port port :sheet sheet))

(defmethod deallocate-medium ((port port) medium)
  (declare (ignorable port))
  (setf (port medium) nil))

(defmethod graft ((medium basic-medium))
  (when-let ((sheet (medium-sheet medium)))
    (graft sheet)))

;;; XXX the specification says, that only mediums that have a mirrored sheet
;;; should return a non-NIL port. That is not practical, especially if we want
;;; to reuse mediums for pixmap operations. This method would fulfill the spec
;;; to the letter (or we could NIL the port when degrated). -- jd 2023-09-07
#+ (or)
(defmethod port :around ((medium basic-medium))
  (if-let ((sheet (medium-sheet medium)))
    (port sheet)
    (call-next-method)))


;;; Helpers and mixins
(defun text-target (medium x y toward-x toward-y transform-glyphs)
  "The place toward which text at X and Y is drawn. Text without a target is level, whatever
the transformation is, unless the glyphs are transformed too."
  (let ((transformation (medium-transformation medium)))
    (if (or toward-x toward-y transform-glyphs
            (translation-transformation-p transformation)
            (not (invertible-transformation-p transformation)))
        (values (or toward-x (1+ x)) (or toward-y y))
        (multiple-value-bind (dx dy) (untransform-distance transformation 1000 0)
          (values (+ x dx) (+ y dy))))))

(defun text-direction (x y toward-x toward-y)
  "The horizontal and vertical distance of the target of a text. The rounding errors of a
transformation do not turn text that is level or upright."
  (let ((dx (- toward-x x))
        (dy (- toward-y y)))
    (cond ((< (abs dy) (/ (abs dx) 1000)) (values dx 0))
          ((< (abs dx) (/ (abs dy) 1000)) (values 0 dy))
          (t (values dx dy)))))

(defun draw-text-rotation* (x y toward-x toward-y)
  (multiple-value-bind (dx dy) (text-direction x y toward-x toward-y)
    (make-rotation-transformation* (find-angle 1 0 dx dy) 0 0)))

(defun draw-text-transformation* (medium x0 y0 x1 y1 transform-glyphs)
  (flet ((text-transformation (fx fy tx ty)
           (multiple-value-bind (dx dy) (text-direction fx fy tx ty)
             (if (and (zerop dy) (plusp dx))
                 (make-translation-transformation fx fy)
                 (compose-transformations
                  (make-translation-transformation fx fy)
                  (draw-text-rotation* fx fy tx ty))))))
    (let ((transf (medium-transformation medium)))
      (if transform-glyphs
          (compose-transformations
           transf (text-transformation x0 y0 x1 y1))
          (with-transformed-positions* (transf x0 y0 x1 y1)
            (text-transformation x0 y0 x1 y1))))))


(defclass multiline-medium-mixin (medium) ())

(defun line-advance (medium text-style)
  "The distance from the start of a line of text to that of the next one."
  (multiple-value-bind (width height dx dy)
      (text-size medium #.(format nil " ~%") :text-style text-style)
    (declare (ignore width height))
    (values dx dy)))

;;; A tab goes to the next multiple of eight times the step of the digit 0, always beyond
;;; the place where it starts. The rule is the one of Franz CLIM, and Genera CLIM has the
;;; same stops in the styles in which it was asked.
(defun tab-column-width (medium text-style)
  (let* ((text-style (merge-text-styles text-style (medium-merged-text-style medium)))
         (step (values (text-style-character-width text-style medium #\0))))
    (* 8 (if (plusp step)
             step
             (max 1 (text-style-width text-style medium))))))

(defun tab-stop-after (distance column-width)
  ;; Sums of fractions can end right before the stop on which they should be.
  (* column-width (1+ (floor (+ distance (/ column-width 1000)) column-width))))

(defun line-offset (medium distance)
  "The horizontal and vertical offset of the place at DISTANCE from the start of a line."
  (ecase (medium-line-direction medium)
    (:left-to-right (values distance 0))
    (:right-to-left (values (- distance) 0))
    (:top-to-bottom (values 0 distance))
    (:bottom-to-top (values 0 (- distance)))))

(defun map-over-text-between-tabs (function medium string text-style start end)
  "Call FUNCTION with the start and the end of each piece of a line, and with the offset of
the piece from the start of the line. It returns the cursor motion of the piece. Return the
cursor motion of the whole line."
  (loop with column-width = (tab-column-width medium text-style)
        with distance = 0
        for idx0 = start then (1+ idx1)
        for idx1 = (position #\tab string :start idx0 :end end)
        do (multiple-value-bind (dx dy)
               (multiple-value-call function idx0 (or idx1 end) (line-offset medium distance))
             (incf distance (max (abs dx) (abs dy))))
        while idx1
        do (setf distance (tab-stop-after distance column-width))
        finally (return (line-offset medium distance))))

(defun one-piece-of-text-p (string start end)
  "Whether STRING is a string that has neither a line break nor a tab between START and END."
  (and start
       (stringp string)
       (not (find #\newline string :start start :end end))
       (not (find #\tab string :start start :end end))))

;;; These methods run for each text, so one that is a single piece costs no closure. The
;;; pieces of any other text come here again one by one.
(defmethod text-bounding-rectangle* :around ((medium multiline-medium-mixin) string
                                             &key text-style (start 0) end)
  (if (one-piece-of-text-p string start end)
      (multiple-value-bind (left top right bottom dx dy) (call-next-method)
        (values (min 0 left) (min 0 top) (max 0 right) (max 0 bottom) dx dy))
      (multiline-text-bounds medium string text-style start end)))

(defun multiline-text-bounds (medium string text-style start end)
  (setf string (string string))
  (orf start 0)
  (orf end (length string))
  (let ((total-xmin 0)
        (total-ymin 0)
        (total-xmax 0)
        (total-ymax 0)
        (current-dx 0)
        (current-dy 0))
    (labels ((extend (dx dy xmin ymin xmax ymax)
               (minf total-xmin (+ current-dx dx xmin))
               (minf total-ymin (+ current-dy dy ymin))
               (maxf total-xmax (+ current-dx dx xmax))
               (maxf total-ymax (+ current-dy dy ymax)))
             (handle-piece (idx0 idx1 dx dy)
               (multiple-value-bind (xmin ymin xmax ymax cursor-dx cursor-dy)
                   (text-bounding-rectangle* medium string :text-style text-style
                                             :start idx0 :end idx1)
                 (extend dx dy xmin ymin xmax ymax)
                 (values cursor-dx cursor-dy)))
             (handle-line (idx0 idx1)
               (multiple-value-bind (cursor-dx cursor-dy)
                   (if (find #\tab string :start idx0 :end idx1)
                       (multiple-value-bind (dx dy)
                           (map-over-text-between-tabs #'handle-piece medium string text-style
                                                       idx0 idx1)
                         (multiple-value-bind (left top right bottom)
                             (text-bounding-rectangle* medium " " :text-style text-style)
                           (declare (ignore left right))
                           (extend 0 0 0 top 0 bottom))
                         (extend dx dy 0 0 0 0)
                         (values dx dy))
                       (handle-piece idx0 idx1 0 0))
                 (values (+ current-dx cursor-dx) (+ current-dy cursor-dy)))))
      (loop for idx0 = start then (1+ idx1)
            for idx1 = (position #\newline string :start idx0 :end end)
            until (null idx1)
            do (handle-line idx0 idx1)
               (multiple-value-bind (dx dy) (line-advance medium text-style)
                 (incf current-dx dx)
                 (incf current-dy dy))
            finally
               (multiple-value-bind (cursor-dx cursor-dy) (handle-line idx0 end)
                 (return (values total-xmin total-ymin total-xmax total-ymax
                                 cursor-dx cursor-dy)))))))

(defmethod text-size :around ((medium multiline-medium-mixin) string
                              &key text-style (start 0) end)
  (if (one-piece-of-text-p string start end)
      (multiple-value-bind (width height dx dy baseline) (call-next-method)
        (declare (ignore dy))
        (values width height dx 0 baseline))
      (multiline-text-size medium string text-style start end)))

(defun multiline-text-size (medium string text-style start end)
  (setf string (string string))
  (orf start 0)
  (orf end (length string))
  (let ((block-ws 0)
        (block-hs 0)
        (current-dy 0))
    (labels ((measure-line (idx0 idx1)
               (if (find #\tab string :start idx0 :end idx1)
                   (multiple-value-bind (width height x y baseline)
                       (text-size medium " " :text-style text-style)
                     (declare (ignore x y))
                     (multiple-value-bind (dx dy)
                         (map-over-text-between-tabs
                          (lambda (idx0 idx1 offset-dx offset-dy)
                            (multiple-value-bind (ws hs dx dy piece-baseline)
                                (text-size medium string :text-style text-style
                                           :start idx0 :end idx1)
                              (maxf width (+ (abs offset-dx) ws))
                              (maxf height (+ (abs offset-dy) hs))
                              (maxf baseline piece-baseline)
                              (values dx dy)))
                          medium string text-style idx0 idx1)
                       (values (max width (abs dx)) (max height (abs dy)) dx dy baseline)))
                   (text-size medium string :text-style text-style
                              :start idx0 :end idx1)))
             (handle-line (idx0 idx1)
               (multiple-value-bind (ws hs dx dy baseline)
                   (measure-line idx0 idx1)
                 (declare (ignore dx dy baseline))
                 (maxf block-ws ws)
                 (incf block-hs hs)
                 (ecase (medium-page-direction medium)
                   ((:top-to-bottom :right-to-left)
                    (incf current-dy hs))
                   ((:bottom-to-top :left-to-right)
                    (decf current-dy hs)))))
             (handle-last (idx0)
               (multiple-value-bind (ws hs dx dy baseline)
                   (measure-line idx0 end)
                 (declare (ignore dy))
                 (maxf block-ws ws)
                 (incf block-hs hs)
                 (values block-ws
                         block-hs
                         dx current-dy
                         baseline))))
      (loop for idx0 = start then (1+ idx1)
            for idx1 = (position #\newline string :start idx0 :end end)
            until (null idx1)
            do (handle-line idx0 idx1)
            finally
               (return (handle-last idx0))))))

(defmethod medium-draw-text* :around ((medium multiline-medium-mixin) string x y
                                      start end
                                      align-x align-y toward-x toward-y
                                      transform-glyphs)
  (if (one-piece-of-text-p string start end)
      (call-next-method)
      (flet ((draw (string x y start end align-x align-y toward-x toward-y)
               (call-next-method medium string x y start end align-x align-y toward-x toward-y
                                 transform-glyphs)))
        (declare (dynamic-extent #'draw))
        (multiple-value-bind (toward-x toward-y)
            (text-target medium x y toward-x toward-y transform-glyphs)
          (draw-multiline-text #'draw medium string x y start end align-x align-y
                               toward-x toward-y transform-glyphs)))))

(defun draw-multiline-text (draw medium string x y start end align-x align-y
                            toward-x toward-y transform-glyphs)
  (setf string (string string))
  (orf end (length string))
  (let (text-transf dx dy)
    (labels ((text-transf ()
               (or text-transf
                   (setf text-transf
                         (let ((base-transf (medium-transformation medium)))
                           (if transform-glyphs
                               (draw-text-rotation* x y toward-x toward-y)
                               (with-transformed-positions*
                                   (base-transf x y toward-x toward-y)
                                 (compose-transformations
                                  (invert-transformation base-transf)
                                  (draw-text-rotation* x y toward-x toward-y))))))))
             (position-box ()
               (multiple-value-bind (xmin ymin xmax ymax)
                   (text-bounding-rectangle* medium string :start start :end end)
                 (let* ((xmid (/ (+ xmin xmax) 2))
                        (ymid (/ (+ ymin ymax) 2))
                        (dx (ecase align-x
                              (:baseline 0)
                              (:left   (- xmin))
                              (:right  (- xmax))
                              (:center (- xmid))))
                        (dy (ecase align-y
                              (:baseline 0)
                              (:top    (- ymin))
                              (:bottom (- ymax))
                              (:center (- ymid)))))
                   (with-transformed-distance ((text-transf) dx dy)
                     (incf x dx) (incf toward-x dx)
                     (incf y dy) (incf toward-y dy)))
                 (setf align-x :baseline align-y :baseline)))
             (advance-line ()
               (unless dx
                 (multiple-value-bind (w h line-dx line-dy baseline)
                     (text-size medium #.(format nil " ~%"))
                   ;;      ;; IDX1 is a position of #\newline hence #'1+
                   #+ (or) (text-size medium string :start idx0 :end (1+ idx1))
                   (declare (ignore w h baseline))
                   (multiple-value-setq (dx dy)
                     (transform-distance (text-transf) line-dx line-dy))))
               (incf x dx) (incf toward-x dx)
               (incf y dy) (incf toward-y dy))
             ;; A distant target gives all lines and pieces the same direction.
             (draw-piece (idx0 idx1 offset)
               (multiple-value-bind (ux uy) (transform-distance (text-transf) 1 0)
                 (let ((x (+ x (* offset ux)))
                       (y (+ y (* offset uy))))
                   (funcall draw string x y idx0 idx1 align-x align-y
                            (+ x (* 1000 ux)) (+ y (* 1000 uy))))))
             (draw-piece-of-line (idx0 idx1 offset-dx offset-dy)
               (cond ((= idx0 idx1) (values 0 0))
                     (t (draw-piece idx0 idx1 (+ offset-dx offset-dy))
                        (cursor-motion idx0 idx1))))
             (cursor-motion (idx0 idx1)
               (multiple-value-bind (xmin ymin xmax ymax dx dy)
                   (text-bounding-rectangle* medium string :start idx0 :end idx1)
                 (declare (ignore xmin ymin xmax ymax))
                 (values dx dy))))
      (when (and (or (not (eq align-x :baseline))
                     (not (eq align-y :baseline)))
                 (find-if (lambda (character) (member character '(#\newline #\tab)))
                          string :start start :end end))
        (position-box))
      (loop for idx0 = start then (1+ idx1)
            for idx1 = (position #\newline string :start idx0 :end end)
            do (if (find #\tab string :start idx0 :end idx1)
                   (map-over-text-between-tabs #'draw-piece-of-line medium string nil
                                               idx0 (or idx1 end))
                   (draw-piece idx0 (or idx1 end) 0))
            while idx1
            do (advance-line)))))
