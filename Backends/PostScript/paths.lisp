;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;; Outlines and clipping regions for page description languages.
;;;

(in-package #:clim-postscript)

(defstruct (outline (:constructor make-outline (order coordinates simplep)))
  "COORDINATES are the vertices of a polygon when ORDER is 2 and the points of
cubic segments when it is 4. An outline is simple when it does not cross itself."
  (order 2 :type (member 2 4))
  (coordinates '() :type list)
  (simplep nil))

(defun transform-outline (transformation outline)
  (make-outline (outline-order outline)
                (coerce (climi::transform-positions transformation
                                                    (outline-coordinates outline))
                        'list)
                (outline-simplep outline)))

(defun trace-outline (outline closed move-to line-to curve-to close-path)
  (destructuring-bind (x y &rest others) (outline-coordinates outline)
    (funcall move-to x y)
    (ecase (outline-order outline)
      (2 (loop for (x y) on others by #'cddr
               do (funcall line-to x y)))
      (4 (loop for (x1 y1 x2 y2 x3 y3) on others by (lambda (list) (nthcdr 6 list))
               do (funcall curve-to x1 y1 x2 y2 x3 y3)))))
  (when closed
    (funcall close-path)))

(defun segments-cross-p (ax ay bx by cx cy dx dy)
  (flet ((side (x1 y1 x2 y2 x y)
           (- (* (- x2 x1) (- y y1)) (* (- y2 y1) (- x x1)))))
    (and (minusp (* (side ax ay bx by cx cy) (side ax ay bx by dx dy)))
         (minusp (* (side cx cy dx dy ax ay) (side cx cy dx dy bx by))))))

(defun coordinates-cross-p (coordinates)
  (let ((edges (loop for (x1 y1 x2 y2) on coordinates by #'cddr
                     collect (list x1 y1
                                   (or x2 (first coordinates))
                                   (or y2 (second coordinates))))))
    (loop for (edge . others) on edges
            thereis (loop for other in others
                            thereis (multiple-value-call #'segments-cross-p
                                      (values-list edge) (values-list other))))))

(defun coordinates-clockwise-p (coordinates)
  (minusp (loop for (x1 y1 x2 y2) on coordinates by #'cddr
                sum (- (* x1 (or y2 (second coordinates)))
                       (* y1 (or x2 (first coordinates)))))))

(defun outline-counterclockwise (outline)
  (if (coordinates-clockwise-p (outline-coordinates outline))
      (make-outline (outline-order outline)
                    (loop with result = '()
                          for (x y) on (outline-coordinates outline) by #'cddr
                          do (setf result (list* x y result))
                          finally (return result))
                    (outline-simplep outline))
      outline))

(defun segment-between (x1 y1 x2 y2)
  (list x1 y1 x2 y2 x2 y2))

(defun ellipse-outline (center-x center-y rdx1 rdy1 rdx2 rdy2 start-angle end-angle filled)
  "The outline of an ellipse, an arc or, when FILLED, a slice. NIL when it is empty."
  (let* ((start (or start-angle 0))
         (sweep (- (or end-angle (* 2 pi)) start))
         (fullp (>= (abs sweep) (- (* 2 pi) 1e-6)))
         (sweep (if fullp (* 2 pi) (mod sweep (* 2 pi)))))
    (unless (or (zerop sweep)
                (null (climi::ellipse-normalized-representation* rdx1 rdy1 rdx2 rdy2)))
      (let ((arc (coerce (climi::bezigonalize-ellipse* center-x center-y rdx1 rdy1 rdx2 rdy2
                                                       (- (+ start sweep)) (- start))
                         'list)))
        (make-outline 4
                      (if (and filled (not fullp))
                          (destructuring-bind (x y) (last arc 2)
                            (append arc
                                    (segment-between x y center-x center-y)
                                    (segment-between center-x center-y
                                                     (first arc) (second arc))))
                          arc)
                      t)))))

(defgeneric region-outline (region)
  (:documentation "The outline of an area, or NIL for a region without an area.")
  (:method (region)
    (declare (ignore region))
    nil)
  (:method ((region rectangle))
    (with-bounding-rectangle* (x1 y1 x2 y2) region
      (make-outline 2 (list x1 y1 x2 y1 x2 y2 x1 y2) t)))
  (:method ((region polygon))
    (let ((coordinates (loop for point in (coerce (polygon-points region) 'list)
                             collect (point-x point)
                             collect (point-y point))))
      (make-outline 2 coordinates (not (coordinates-cross-p coordinates)))))
  (:method ((region climi::bezigon))
    (let ((coordinates (loop for point in (coerce (climi::bezigon-points region) 'list)
                             collect (point-x point)
                             collect (point-y point))))
      (make-outline 4 coordinates
                    (not (coordinates-cross-p
                          (coerce (climi::polygonalize-bezigon coordinates) 'list))))))
  (:method ((region ellipse))
    (multiple-value-bind (center-x center-y) (ellipse-center-point* region)
      (multiple-value-bind (rdx1 rdy1 rdx2 rdy2) (ellipse-radii region)
        (ellipse-outline center-x center-y rdx1 rdy1 rdx2 rdy2
                         (ellipse-start-angle region) (ellipse-end-angle region) t)))))

(defun union-outlines (areas transformation)
  "Outlines that do not cross themselves and run the same way round. Filled at once
with the non-zero rule they fill the union of AREAS."
  (flet ((simple-outlines (area)
           (let ((outline (region-outline area)))
             (if (or (null outline) (outline-simplep outline))
                 (list outline)
                 (mapcar #'region-outline
                         (region-set-regions (climi::decompose-polygon area)))))))
    (loop for area in areas
          nconc (loop for outline in (simple-outlines area)
                      when outline
                        collect (outline-counterclockwise
                                 (transform-outline transformation outline))))))

;;; A page description language intersects the clipping path with the inside of
;;; a path. A region becomes a list of cells that do not overlap. A cell is a
;;; list of constraints (KIND . OUTLINES) which all hold in it, where KIND is
;;; :EVEN-ODD, :NONZERO or :OUTSIDE. Drawing once in each cell draws in the
;;; region.

(defun conjoin-cells (cells1 cells2)
  (loop for cell1 in cells1
        nconc (loop for cell2 in cells2
                    collect (append cell1 cell2))))

(defun invert-constraint (constraint)
  (destructuring-bind (kind &rest outlines) constraint
    (ecase kind
      (:outside `((:even-odd ,@outlines)))
      ((:even-odd :nonzero) (loop for outline in outlines
                                  collect `(:outside ,outline))))))

(defun invert-cells (cells)
  (flet ((invert-cell (cell)
           (loop for (constraint) on cell
                 for before = '() then (cons previous before)
                 for previous = constraint
                 collect (append (invert-constraint constraint) before))))
    (reduce #'conjoin-cells (mapcar #'invert-cell cells) :initial-value '(()))))

(defun unite-cells (cells-of-parts)
  (let ((simple '()) (result '()))
    (dolist (cells cells-of-parts)
      (let ((constraint (caar cells)))
        (if (and (null (rest cells))
                 (null (rest (first cells)))
                 (member (first constraint) '(:even-odd :nonzero))
                 (every #'outline-simplep (rest constraint)))
            (setf simple (append (rest constraint) simple))
            (push cells result))))
    (when simple
      (push `(((:nonzero ,@(mapcar #'outline-counterclockwise simple)))) result))
    (loop with united = '()
          for cells in result
          do (setf united (append united (conjoin-cells cells (invert-cells united))))
          finally (return united))))

(defgeneric region-cells (region transformation)
  (:method (region transformation)
    (let ((outline (region-outline region)))
      (when outline
        `(((:even-odd ,(transform-outline transformation outline)))))))
  (:method ((region climi::everywhere-region) transformation)
    (declare (ignore transformation))
    '(()))
  (:method ((region climi::nowhere-region) transformation)
    (declare (ignore transformation))
    '())
  (:method ((region standard-region-complement) transformation)
    (invert-cells (region-cells (region-complement region) transformation)))
  (:method ((region standard-region-intersection) transformation)
    (reduce #'conjoin-cells
            (mapcar (lambda (part) (region-cells part transformation))
                    (region-set-regions region))))
  (:method ((region region-set) transformation)
    (unite-cells (mapcar (lambda (part) (region-cells part transformation))
                         (region-set-regions region)))))

(defun medium-clipping-cells (medium)
  (region-cells (medium-clipping-region medium)
                (medium-device-transformation medium)))

(defvar *page-outline*
  (make-outline 2 '(-32000 -32000 32000 -32000 32000 32000 -32000 32000) t))
