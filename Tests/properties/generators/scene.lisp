(cl:in-package #:clim-properties)

(alexandria:define-constant +canvas-size+ 64)

(defparameter *canvas-margin* 8)

;;; Inks and styles

(defparameter *palette*
  '((:rgb 0 0 0) (:rgb 1 0 0) (:rgb 0 1 0) (:rgb 0 0 1)
    (:rgb 1 1 0) (:rgb 1 0 1) (:rgb 0 1 1) (:rgb 1/2 1/2 1/2))
  "White is absent because it is the background. The gray lies between two levels.")

(define-descriptor :rgb (red green blue)
  :valid (every (lambda (value) (typep value '(real 0 1))) (list red green blue))
  :realize (make-rgb-color red green blue))

(define-descriptor :translucent (color opacity)
  :valid (and (descriptor-kind-p color :rgb) (< 0 opacity 1))
  :realize (compose-in (realize color) (make-opacity opacity)))

(define-descriptor :line-style (thickness cap joint dashes)
  :valid (and (typep thickness '(integer 1 6))
              (member cap '(:butt :square :round))
              (member joint '(:miter :bevel :round))
              (typep dashes '(or null (integer 0 8))))
  :realize (make-line-style :thickness thickness :cap-shape cap :joint-shape joint
                            :dashes (when dashes
                                      (make-contrasting-dash-patterns 9 dashes))))

(define-descriptor :text-style (family face size)
  :valid (and (member family '(:fix :serif :sans-serif))
              (member face '(:roman :bold :italic (:bold :italic)) :test #'equal)
              (typep size '(or (integer 1)
                            (member :normal :tiny :very-small :small :large :very-large :huge))))
  :realize (make-text-style family face size))

(define-generator gen-ink () (lambda (value) (member value *palette* :test #'equal))
  (apply #'gen-member *palette*))

(define-generator gen-translucent-ink () (kind-predicate :translucent)
  (tuple :translucent (gen-ink) (gen-member 1/2 1/4 3/4)))

(define-generator gen-line-style () (kind-predicate :line-style)
  (tuple :line-style (gen-integer-in 1 6)
         (gen-member :butt :square :round)
         (gen-member :miter :bevel :round)
         (frequency (2 nil) (1 (gen-integer-in 0 8)))))

(define-generator gen-text-style () (kind-predicate :text-style)
  (tuple :text-style
         (gen-member :fix :serif :sans-serif)
         (gen-member :roman :bold :italic)
         (gen-integer-in 8 20)))

;;; Drawing operations

(defun ink-descriptor-p (descriptor)
  (descriptor-kind-p descriptor :rgb :translucent))

(defun shape-operation-valid-p (kind shape filled ink line-style)
  (and (descriptor-kind-p shape kind)
       (typep filled 'boolean)
       (ink-descriptor-p ink)
       (descriptor-kind-p line-style :line-style)))

(defgeneric draw-op-kind (kind stream arguments))

(defmacro define-draw-op (kind lambda-list (stream) valid &body body)
  "Define the operation (KIND . LAMBDA-LIST), which draws and has no object."
  (alexandria:with-gensyms (head arguments)
    `(progn
       (define-descriptor ,kind ,lambda-list
         :valid ,valid
         :realize (error "~S is a drawing operation, use DRAW-OP on ~S."
                         ,kind (list ,@lambda-list)))
       (defmethod draw-op-kind ((,head (eql ,kind)) ,stream ,arguments)
         (destructuring-bind ,lambda-list ,arguments
           ,@body)))))

(defun draw-op (stream operation)
  "Draw one operation through the public drawing functions."
  (draw-op-kind (first operation) stream (rest operation)))

(define-draw-op :draw-rectangle (rectangle filled ink line-style) (stream)
    (shape-operation-valid-p :rect rectangle filled ink line-style)
  (destructuring-bind (x y width height) (rest rectangle)
    (draw-rectangle* stream x y (+ x width) (+ y height) :filled filled
                     :ink (realize ink) :line-style (realize line-style))))

(define-draw-op :draw-polygon (polygon filled ink line-style) (stream)
    (shape-operation-valid-p :polygon polygon filled ink line-style)
  (draw-polygon* stream (alexandria:flatten (rest polygon)) :filled filled
                 :ink (realize ink) :line-style (realize line-style)))

(define-draw-op :draw-ellipse (ellipse filled ink line-style) (stream)
    (shape-operation-valid-p :ellipse ellipse filled ink line-style)
  (destructuring-bind (cx cy r1dx r1dy r2dx r2dy start end) (rest ellipse)
    (multiple-value-call #'draw-ellipse* stream cx cy r1dx r1dy r2dx r2dy
      :filled filled :ink (realize ink) :line-style (realize line-style)
      (if start (values :start-angle start :end-angle end) (values)))))

(define-draw-op :draw-line (line ink line-style) (stream)
    (shape-operation-valid-p :line line nil ink line-style)
  (destructuring-bind (x1 y1 x2 y2) (rest line)
    (draw-line* stream x1 y1 x2 y2 :ink (realize ink) :line-style (realize line-style))))

(define-draw-op :draw-point (point ink line-style) (stream)
    (shape-operation-valid-p :point point nil ink line-style)
  (destructuring-bind (x y) (rest point)
    (draw-point* stream x y :ink (realize ink) :line-style (realize line-style))))

(define-draw-op :draw-text (string x y ink text-style) (stream)
    (and (stringp string) (coordinates-p x y) (ink-descriptor-p ink)
         (descriptor-kind-p text-style :text-style))
  (draw-text* stream string x y :ink (realize ink) :text-style (realize text-style)))

(defun gen-canvas-coordinate ()
  "Integers on the canvas and in a margin around it."
  (gen-integer-in (- *canvas-margin*) (+ +canvas-size+ *canvas-margin*)))

(defun canvas-coordinate-p (value)
  (<= (- *canvas-margin*) value (+ +canvas-size+ *canvas-margin*)))

(defun gen-canvas-rectangle ()
  (generator (map (lambda (x1 y1 x2 y2)
                    (list :rect (min x1 x2) (min y1 y2)
                          (max 1 (abs (- x2 x1))) (max 1 (abs (- y2 y1)))))
                  (gen-canvas-coordinate) (gen-canvas-coordinate)
                  (gen-canvas-coordinate) (gen-canvas-coordinate))))

(defun gen-canvas-polygon ()
  (generator (map (lambda (a b c others)
                    (let ((points (remove-duplicates (list* a b c others) :test #'equal)))
                      (cons :polygon
                            (if (collinear-p points)
                                (list a
                                      (list (+ (first a) 8) (second a))
                                      (list (first a) (+ (second a) 8)))
                                (star-order points)))))
                  (gen-vertex #'gen-canvas-coordinate) (gen-vertex #'gen-canvas-coordinate)
                  (gen-vertex #'gen-canvas-coordinate)
                  (list (gen-vertex #'gen-canvas-coordinate) :max-length 4))))

(defun gen-canvas-ellipse ()
  (generator (map (lambda (cx cy rx ry slant angles)
                    (list :ellipse cx cy rx 0 slant ry (first angles) (second angles)))
                  (gen-canvas-coordinate) (gen-canvas-coordinate)
                  (gen-integer-in 1 32) (gen-integer-in 1 32) (gen-integer-in -8 8)
                  (gen-angle-pair))))

(defun operation-anchor (operation)
  "The first coordinates of OPERATION's shape or text."
  (if (eq (first operation) :draw-text)
      (subseq operation 2 4)
      (let ((shape (second operation)))
        (if (eq (first shape) :polygon)
            (second shape)
            (subseq shape 1 3)))))

(defun operation-descriptor-p (descriptor)
  (and (descriptor-kind-p descriptor :draw-rectangle :draw-polygon :draw-ellipse
                          :draw-line :draw-point :draw-text)
       (every #'canvas-coordinate-p (operation-anchor descriptor))))

(define-generator gen-draw-op (&key (ink (gen-ink)) (filled (gen-boolean)))
    #'operation-descriptor-p
  (frequency
   (3 (tuple :draw-rectangle (gen-canvas-rectangle) filled ink (gen-line-style)))
   (2 (tuple :draw-polygon (gen-canvas-polygon) filled ink (gen-line-style)))
   (2 (tuple :draw-ellipse (gen-canvas-ellipse) filled ink (gen-line-style)))
   (2 (tuple :draw-line (gen-line :coordinate #'gen-canvas-coordinate) ink (gen-line-style)))
   (1 (tuple :draw-point (gen-point :coordinate #'gen-canvas-coordinate) ink
             (gen-line-style)))
   (1 (tuple :draw-text (gen-ascii-string) (gen-canvas-coordinate) (gen-canvas-coordinate)
             ink (gen-text-style)))))

;;; Scenes

(define-descriptor :scene (operations transformation clipping-region)
  :valid (and (<= 1 (length operations) 12)
              (every #'operation-descriptor-p operations)
              (or (null transformation) (descriptor-kind-p transformation :tr))
              (or (null clipping-region)
                  (descriptor-kind-p clipping-region :rect :rectangle-set)))
  :realize (error "Use DRAW-SCENE on ~S."
                  (list operations transformation clipping-region)))

(defun draw-scene (stream scene)
  "Draw SCENE through the public drawing functions. The clipping region is in the
coordinates of STREAM, outside the scene's transformation."
  (destructuring-bind (operations transformation clipping-region) (rest scene)
    (with-drawing-options (stream :clipping-region (if clipping-region
                                                       (realize clipping-region)
                                                       +everywhere+))
      (with-drawing-options (stream :transformation (if transformation
                                                        (realize transformation)
                                                        +identity-transformation+))
        (dolist (operation operations)
          (draw-op stream operation))))))

(define-generator gen-scene (&key (operation #'gen-draw-op) (max-operations 12))
    (kind-predicate :scene)
  (map (lambda (first others transformation clipping-region)
         (list :scene (cons first others) transformation clipping-region))
       (funcall operation)
       (list (funcall operation) :max-length (1- max-operations))
       (frequency
        (2 nil)
        (1 (gen-translation :coordinate (lambda () (gen-integer-in -16 16))))
        (1 (map (lambda (x-sign y-sign quarter-turn tx ty)
                  (append (if quarter-turn
                              (list :tr 0 (- y-sign) x-sign 0)
                              (list :tr x-sign 0 0 y-sign))
                          (list (+ tx (/ +canvas-size+ 2)) (+ ty (/ +canvas-size+ 2)))))
                (gen-member 1 -1) (gen-member 1 -1) (gen-boolean)
                (gen-integer-in -16 16) (gen-integer-in -16 16))))
       (frequency
        (2 nil)
        (1 (gen-canvas-rectangle))
        (1 (map (lambda (rectangle others) (list* :rectangle-set rectangle others))
                (gen-canvas-rectangle)
                (list (gen-canvas-rectangle) :max-length 3))))))
