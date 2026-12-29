;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;; Palettes, named colors and colors that change after they are drawn, as in
;;; CLIM 2 on Genera. The displays are true color, so a palette never fills up,
;;; and what was drawn with a color that changed is painted again.
;;;

(in-package #:clim-internals)

(defclass palette () ())

(defgeneric palettep (object)
  (:method (object) nil)
  (:method ((object palette)) t))

(defgeneric palette-color-p (palette))
(defgeneric palette-dynamic-p (palette))
(defgeneric add-color-to-palette (palette &rest colors))
(defgeneric remove-color-from-palette (palette &rest colors))
(defgeneric make-palette (port &key &allow-other-keys))

(defgeneric note-colors-changed (port)
  (:documentation "Called for each port after colors that may be on its displays have changed.")
  (:method (port)
    (declare (ignore port))))

(defclass standard-palette (palette)
  ((port :initarg :port :reader port)
   (color-p :initarg :color-p :initform t :reader palette-color-p)
   (dynamic-p :initarg :dynamic-p :initform t :reader palette-dynamic-p)
   (colors :initform '() :accessor palette-colors)))

(define-condition palette-full (error)
  ((palette :initarg :palette :reader palette-full-palette)
   (color :initarg :color :initform nil :reader palette-full-color
          :documentation "The color that did not fit in, or NIL."))
  (:report (lambda (condition stream)
             (format stream "The palette ~A is full" (palette-full-palette condition)))))

(define-condition color-not-found (error)
  ((color :initarg :color :reader color-not-found-color))
  (:report (lambda (condition stream)
             (format stream "The color named ~S was not found"
                     (color-not-found-color condition)))))

(defmethod add-color-to-palette ((palette standard-palette) &rest colors)
  (dolist (color colors)
    (check-type color (or color layered-color))
    (pushnew color (palette-colors palette) :test #'design-equalp))
  nil)

(defmethod remove-color-from-palette ((palette standard-palette) &rest colors)
  (dolist (color colors)
    (alexandria:removef (palette-colors palette) color :test #'design-equalp))
  nil)

(defun add-colors-to-palette (palette &rest colors)
  (apply #'add-color-to-palette palette colors))

(defun remove-colors-from-palette (palette &rest colors)
  (apply #'remove-color-from-palette palette colors))

(define-keyword-generic find-named-color (name palette &key errorp)
  (:method (name (palette palette) &key (errorp t))
    (let* ((name (string name))
           (symbol (find-symbol (format nil "+~A+" (string-upcase name)) '#:clim)))
      (cond ((and symbol (boundp symbol) (typep (symbol-value symbol) 'color))
             (symbol-value symbol))
            (errorp
             (error 'color-not-found :color name))))))

(defvar *delayed-recoloring* nil
  "NIL, or while recoloring is delayed :DELAYED, and :RECOLORED after a color has changed.")

(defun recolor-displays ()
  (if *delayed-recoloring*
      (setf *delayed-recoloring* :recolored)
      (map-over-ports #'note-colors-changed)))

(defun invoke-with-delayed-recoloring (continuation)
  (if *delayed-recoloring*
      (funcall continuation)
      (let ((recolored nil))
        (unwind-protect
             (let ((*delayed-recoloring* :delayed))
               (unwind-protect (funcall continuation)
                 (setf recolored (eq *delayed-recoloring* :recolored))))
          (when recolored
            (recolor-displays))))))

(defmacro with-delayed-recoloring (&body body)
  `(invoke-with-delayed-recoloring (lambda () ,@body)))

(defclass dynamic-color (indirect-ink color)
  ((color :initarg :color :reader dynamic-color-color :reader indirect-ink-ink))
  (:default-initargs :symbol nil :default nil))

(defun make-dynamic-color (color)
  (check-type color color)
  (make-instance 'dynamic-color :color color))

(defgeneric (setf dynamic-color-color) (color dynamic-color)
  (:method (color (dynamic-color dynamic-color))
    (check-type color color)
    (setf (slot-value dynamic-color 'color) color)
    (recolor-displays)
    color))

(defclass layered-color-set ()
  ((layers :initarg :layers :reader layered-color-set-layers)
   (dynamic-colors :initarg :dynamic-colors :reader layered-color-set-dynamic-colors)
   (layered-colors :initform (make-hash-table :test #'equal)
                   :reader layered-color-set-layered-colors)))

(defun make-layered-color-set (&rest layers)
  (let ((colors (make-array layers)))
    (dotimes (index (array-total-size colors))
      (setf (row-major-aref colors index) (make-dynamic-color +black+)))
    (make-instance 'layered-color-set :layers layers :dynamic-colors colors)))

(defclass layered-color (indirect-ink)
  ((set :initarg :set :reader layered-color-set)
   (layers :initarg :layers :reader layered-color-layers))
  (:default-initargs :symbol nil :default nil))

(defun layered-color (set &rest layers)
  "Returns the design that sets every layer to its number. A layer that is NIL or left out
is any layer, which can be colored and not drawn with."
  (let* ((sizes (layered-color-set-layers set))
         (missing (- (length sizes) (length layers)))
         (layers (append layers (make-list (max missing 0) :initial-element nil))))
    (unless (and (not (minusp missing))
                 (every (lambda (layer size) (or (null layer) (< -1 layer size)))
                        layers sizes))
      (error "~S does not name layers of ~S." layers set))
    (ensure-gethash layers (layered-color-set-layered-colors set)
      (make-instance 'layered-color :set set :layers layers))))

(defun layered-color-dynamic-colors (layered-color)
  (let ((colors (layered-color-set-dynamic-colors (layered-color-set layered-color)))
        (matching '()))
    (labels ((collect (layers subscripts)
               (cond ((null layers)
                      (push (apply #'aref colors (reverse subscripts)) matching))
                     ((first layers)
                      (collect (rest layers) (cons (first layers) subscripts)))
                     (t
                      (dotimes (layer (array-dimension colors (length subscripts)))
                        (collect (rest layers) (cons layer subscripts)))))))
      (collect (layered-color-layers layered-color) '()))
    (nreverse matching)))

(defmethod indirect-ink-ink ((ink layered-color))
  (when (member nil (layered-color-layers ink))
    (error "~S leaves layers out and is not a color to draw with." ink))
  (first (layered-color-dynamic-colors ink)))

(defgeneric (setf layered-color-color) (color layered-color)
  (:method (color (layered-color layered-color))
    (with-delayed-recoloring
      (dolist (dynamic-color (layered-color-dynamic-colors layered-color))
        (setf (dynamic-color-color dynamic-color) color)))
    color))
