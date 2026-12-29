(cl:in-package #:clim-properties)

;;; Queries

(defun sheets-of (nodes)
  (mapcar #'sheets-node-sheet nodes))

(defun sheets-visited (map &rest arguments)
  "The sheets that the mapping function MAP visits, in order."
  (let ((visited '()))
    (apply map (lambda (sheet) (push sheet visited)) arguments)
    (nreverse visited)))

(defmethod sheets-perform ((kind (eql :query)) world &rest arguments)
  (destructuring-bind (index x y width height) arguments
    (let* ((node (sheets-any-node world index))
           (sheet (sheets-node-sheet node))
           (children (sheets-node-children node))
           (x1 (1+ (* 2 x))) (y1 (1+ (* 2 y)))
           (x2 (+ x1 (* 2 width))) (y2 (+ y1 (* 2 height)))
           (child (sheets-child-at node x y))
           (overlapping (remove-if-not (lambda (child) (sheets-overlaps-p child x1 y1 x2 y2))
                                       children)))
      (holds (eq (child-containing-position sheet x y)
                 (and child (sheets-node-sheet child))))
      (holds (equal (sheets-visited #'map-over-sheets-containing-position sheet x y)
                    (sheets-of (remove-if-not (lambda (child) (sheets-covers-p child x y))
                                              children))))
      (holds (equal (children-overlapping-rectangle* sheet x1 y1 x2 y2)
                    (sheets-of (remove-if-not #'sheets-node-enabled overlapping))))
      (holds (equal (sheets-visited #'map-over-sheets-overlapping-region sheet
                                    (make-rectangle* x1 y1 x2 y2))
                    (sheets-of overlapping)))
      (unless (eq (sheets-node-kind node) :graft)
        (multiple-value-bind (parent-x parent-y) (map-sheet-position-to-parent sheet x y)
          (holds (equal (list parent-x parent-y)
                        (list (+ x (sheets-node-dx node)) (+ y (sheets-node-dy node)))))
          (holds (equal (multiple-value-list
                         (map-sheet-position-to-child sheet parent-x parent-y))
                        (list x y))))))))

;;; Invariants

(defun sheets-check-relations (world node)
  (let* ((sheet (sheets-node-sheet node))
         (parent (sheets-node-parent node))
         (path (sheets-path node)))
    (holds (eq (sheet-parent sheet) (and parent (sheets-node-sheet parent))))
    (holds (equal (sheet-children sheet) (sheets-of (sheets-node-children node))))
    (holds (equal (sheet-enabled-children sheet)
                  (sheets-of (remove-if-not #'sheets-node-enabled
                                            (sheets-node-children node)))))
    (holds (equal (sheets-visited #'map-over-sheets sheet) (sheets-of (sheets-subtree node))))
    (if parent
        (holds (equal (sheet-siblings sheet)
                      (sheets-of (remove node (sheets-node-children parent)))))
        (holds (typep (nth-value 1 (ignore-errors (sheet-siblings sheet)))
                      'climi::sheet-is-not-child)))
    (dolist (other (cons (sheets-world-graft world) (sheets-world-nodes world)))
      (let ((ancestor (member other path)))
        (holds (eq (and (sheet-ancestor-p sheet (sheets-node-sheet other)) t)
                   (and ancestor t)))
        (when ancestor
          (multiple-value-bind (dx dy) (sheets-offset node other)
            (holds (transformation-equal
                    (sheet-delta-transformation sheet (sheets-node-sheet other))
                    (make-translation-transformation dx dy)))))))))

(defun sheets-check-state (world node)
  (let* ((sheet (sheets-node-sheet node))
         (port (sheets-world-port world))
         (live (sheets-live-p node))
         (mirror (sheet-direct-mirror sheet)))
    (holds (eq (and (sheet-grafted-p sheet) t) live))
    (holds (eq (port sheet) (and live port)))
    (holds (eq (graft sheet) (and live (sheets-node-sheet (sheets-world-graft world)))))
    (holds (eq (sheet-enabled-p sheet) (sheets-node-enabled node)))
    (holds (eq (and (sheet-viewable-p sheet) t) (sheets-viewable-p node)))
    (holds (eq (and (sheet-medium sheet) t) live))
    (holds (region-equal (sheet-region sheet)
                         (apply #'make-bounding-rectangle (sheets-node-region node))))
    (dolist (function '(note-sheet-adopted note-sheet-disowned note-sheet-grafted
                        note-sheet-degrafted note-sheet-enabled note-sheet-disabled))
      (holds (= (getf (sheets-notifications sheet) function 0)
                (getf (sheets-node-notifications node) function 0))
             "~A of ~A" function sheet))
    (cond ((and live (sheets-mirrored-p node))
           (holds (typep mirror 'sheets-window))
           (holds (sheets-window-alive mirror))
           (holds (eq (sheets-window-mapped mirror) (sheets-shown-in-window-p node))))
          (t (holds (null mirror))))))

(defun sheets-check-world (world)
  (let ((nodes (sheets-world-nodes world))
        (port (sheets-world-port world)))
    (holds (equal (sheet-children (sheets-node-sheet (sheets-world-graft world)))
                  (sheets-of (sheets-node-children (sheets-world-graft world)))))
    (dolist (node nodes)
      (sheets-check-relations world node)
      (sheets-check-state world node))
    (holds (null (sheets-port-faults port)))
    (holds (null (set-exclusive-or
                  (mapcar #'sheets-window-sheet (sheets-port-live-windows port))
                  (sheets-of (remove-if-not (lambda (node)
                                              (and (sheets-mirrored-p node) (sheets-live-p node)))
                                            nodes)))))))

(defun sheets-node-in (world parent kind &rest options)
  "Make a sheet and adopt it. PARENT is a node, or T for the graft."
  (let ((node (apply #'sheets-make-node world kind options))
        (parent (if (eq parent t) (sheets-world-graft world) parent)))
    (when parent
      (sheets-adopt world parent node))
    node))

(defun sheets-standard-tree (world)
  "Two top-level sheets side by side; the first one holds a pane with a leaf and
a mirrored child."
  (let* ((first (sheets-node-in world t :top :region (list 0 0 40 40)))
         (pane (sheets-node-in world first :multi :dx 4 :dy 4 :region (list 0 0 30 30)))
         (leaf (sheets-node-in world pane :leaf :dx 2 :dy 2 :region (list 0 0 10 10)))
         (child (sheets-node-in world pane :child :dx 14 :dy 14 :region (list 0 0 10 10)))
         (second (sheets-node-in world t :top :dx 40 :region (list 0 0 40 40))))
    (list first pane leaf child second)))

(defproperty sheets.genealogy.model
    ((populated (gen-member t nil)) (operations (gen-sheets-structure-and-queries)))
    (:suite :mcclim.properties.sheets :cost :stateful)
  (with-sheets-world (world)
    (when populated
      (sheets-standard-tree world))
    (dolist (operation operations)
      (sheets-perform-operation world operation)
      (sheets-check-world world))
    (when (some #'sheets-live-p (sheets-world-nodes world))
      (classify :grafted))
    (when (some (lambda (node) (getf (sheets-node-notifications node) 'note-sheet-degrafted))
                (sheets-world-nodes world))
      (classify :degrafted))
    (when (some (lambda (node) (> (length (sheets-path node)) 3)) (sheets-world-nodes world))
      (classify :deep))))

(defproperty sheets.genealogy.adopt-twice
    ((others (gen-integer-in 0 3)) (grafted (gen-boolean)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let ((parent (sheets-node-in world grafted :top)))
      (loop repeat others do (sheets-node-in world parent :leaf))
      (let ((child (sheets-node-in world parent :leaf)))
        (sheets-attempt '(climi::sheet-already-has-parent)
                        (lambda ()
                          (sheet-adopt-child (sheets-node-sheet parent)
                                             (sheets-node-sheet child))))
        (sheets-check-world world)))))

(defproperty sheets.genealogy.disown-stranger
    ((kind (gen-member :multi :single)) (occupied (gen-boolean)) (parented (gen-boolean)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((top (sheets-node-in world t :top))
           (parent (sheets-node-in world top kind))
           (stranger (sheets-node-in world (and parented top) :leaf)))
      (when occupied
        (sheets-node-in world parent :leaf))
      (sheet-disown-child (sheets-node-sheet parent) (sheets-node-sheet stranger) :errorp nil)
      (sheets-check-world world))))

(defproperty sheets.genealogy.reorder-only-child
    ((occupied (gen-boolean)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((top (sheets-node-in world t :top))
           (parent (sheets-node-in world top :single)))
      (when occupied
        (sheets-node-in world parent :leaf))
      (sheets-attempt '() (lambda ()
                            (reorder-sheets (sheets-node-sheet parent)
                                            (sheets-of (sheets-node-children parent)))))
      (sheets-check-world world))))

(defproperty sheets.genealogy.reorder-strangers
    ((kind (gen-member :leaf :single :multi)) (strangers (gen-integer-in 1 3)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((top (sheets-node-in world t :top))
           (parent (sheets-node-in world top kind))
           (others (loop repeat strangers collect (sheets-node-in world top :multi))))
      (sheets-attempt '(climi::sheet-is-not-child)
                      (lambda ()
                        (reorder-sheets (sheets-node-sheet parent) (sheets-of others))))
      (sheets-check-world world))))

(define-generator gen-sheets-placements ()
    (lambda (value)
      (every (lambda (placement) (and (= (length placement) 5) (integerp (first placement))))
             value))
  (list (tuple (gen-sheets-even -8 8) (gen-sheets-even -8 8)
               (gen-sheets-even 1 8) (gen-sheets-even 1 8) (gen-boolean))
        :min-length 1 :max-length 6))

(defun sheets-place-children (world parent kind placements)
  "Adopt one child for each placement (dx dy width height disabled), the last
one on top."
  (loop for (dx dy width height disabled) in placements
        collect (sheets-node-in world parent kind :dx dx :dy dy
                                                  :region (list 0 0 width height)
                                                  :enabled (not disabled))))

(defun sheets-check-allocation (parent child)
  (when (sheets-node-enabled child)
    (let ((region (sheet-allocated-region (sheets-node-sheet parent) (sheets-node-sheet child))))
      ;; Placements have even edges, so one odd point per cell avoids boundary conventions.
      (loop for x from 1 below 34 by 2 do
        (loop for y from 1 below 34 by 2 do
          (holds (eq (not (null (region-contains-position-p region x y)))
                     (eq child (sheets-child-at parent x y)))
                 "allocation disagrees with stacking at (~D, ~D)" x y))))))

(defproperty sheets.genealogy.occluding-sheets
    ((placements (gen-sheets-placements)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((parent (sheets-node-in world t :top))
           (child (first (sheets-place-children world parent :leaf placements)))
           (box (sheets-node-region child)))
      (sheets-check-allocation parent child)
      (multiple-value-bind (dx dy) (sheets-offset child parent)
        (destructuring-bind (x1 y1 x2 y2) box
          (holds (equal (sheet-occluding-sheets (sheets-node-sheet parent)
                                                (sheets-node-sheet child))
                        (sheets-of
                         (remove-if-not
                          (lambda (sibling)
                            (and (sheets-node-enabled sibling)
                                 (sheets-overlaps-p sibling (+ x1 dx) (+ y1 dy)
                                                    (+ x2 dx) (+ y2 dy))))
                          (ldiff (sheets-node-children parent)
                                 (member child (sheets-node-children parent))))))))))))

;;; A graft is shared by the processes of all frames.

(defun sheets-map-subclasses (function class)
  (funcall function class)
  (dolist (subclass (sb-mop:class-direct-subclasses class))
    (sheets-map-subclasses function subclass)))

(defun sheets-check-swappable-children ()
  "Every class with a list of children compares and swaps its slot."
  (sheets-map-subclasses
   (lambda (class)
     (sb-mop:finalize-inheritance class)
     (let ((sheet (allocate-instance class)) (children (list :old)))
       (setf (slot-value sheet 'climi::children) children)
       (holds (eq (sb-ext:compare-and-swap (slot-value sheet 'climi::children)
                                           (list :old) (list :new))
                  children))
       (holds (eq (slot-value sheet 'climi::children) children) "~A swaps without comparing" class)
       (sb-ext:compare-and-swap (slot-value sheet 'climi::children) children (list :new))
       (holds (equal (slot-value sheet 'climi::children) '(:new)) "~A does not swap" class)))
   (find-class 'sheet-multiple-child-mixin)))

(defparameter *sheets-shared-rounds* 3000)

(defun sheets-start-sharing (parent)
  "Start a process that adopts and disowns a child of PARENT many times. It returns
:CHILD-LOST if PARENT does not know the child any more."
  (let ((child (make-instance 'sheets-affine)))
    (start-own-process
     (lambda ()
       (handler-case (loop repeat *sheets-shared-rounds*
                           do (sheet-adopt-child parent child)
                              (bury-sheet child)
                              (raise-sheet child)
                              (sheet-disown-child parent child)
                           finally (return :shared))
         (climi::sheet-is-not-child () :child-lost))))))

(defproperty sheets.genealogy.shared-parent ((processes (gen-integer-in 2 4)))
    (:suite :mcclim.properties.sheets :cost :stateful)
  (sheets-check-swappable-children)
  (with-sheets-world (world)
    (let* ((graft (sheets-node-sheet (sheets-world-graft world)))
           (others (loop repeat 3 collect (make-instance 'sheets-affine))))
      (dolist (other others)
        (sheet-adopt-child graft other))
      (dolist (thread (loop repeat processes
                            collect (sheets-start-sharing graft)))
        (holds (eq :shared (join-own-process thread))))
      (holds (equal (sheet-children graft) (reverse others))))))

(defun sheets-reorder-shared-parent (parent processes)
  "Reverse the children of PARENT until PROCESSES have ended. An ordering that another
process has overtaken is refused."
  (loop while (some #'sb-thread:thread-alive-p processes)
        do (handler-case (reorder-sheets parent (reverse (sheet-children parent)))
             ((or climi::sheet-ordering-underspecified climi::sheet-is-not-child) ()))))

(defproperty sheets.genealogy.reorder-shared-parent ((processes (gen-integer-in 1 3)))
    (:suite :mcclim.properties.sheets :cost :stateful)
  (with-sheets-world (world)
    (let* ((graft (sheets-node-sheet (sheets-world-graft world)))
           (others (loop repeat 3 collect (make-instance 'sheets-affine))))
      (dolist (other others)
        (sheet-adopt-child graft other))
      (let ((threads (loop repeat processes
                           collect (sheets-start-sharing graft))))
        (sheets-reorder-shared-parent graft threads)
        (let ((ends (mapcar #'join-own-process threads)))
          (holds (every (lambda (end) (eq end :shared)) ends))))
      (holds (= (length (sheet-children graft)) (length others)))
      (holds (null (set-exclusive-or (sheet-children graft) others))))))

;;; Geometry

(defclass sheets-affine (sheet-parent-mixin sheet-multiple-child-mixin
                         sheet-transformation-mixin basic-sheet)
  ())

(defclass sheets-inverted (sheet-parent-mixin sheet-y-inverting-transformation-mixin
                           basic-sheet) ())

(defun sheets-check-rectangle (sheet rectangle-mapper point-mapper x y)
  (let (xs ys)
    (dolist (u (list x 0))
      (dolist (v (list y 0))
        (multiple-value-bind (a b) (funcall point-mapper sheet u v)
          (push a xs)
          (push b ys))))
    (holds (equal (multiple-value-list (funcall rectangle-mapper sheet x y 0 0))
                  (list (apply #'min xs) (apply #'min ys) (apply #'max xs) (apply #'max ys))))))

(defproperty sheets.geometry.rectangle-bounds
    ((skew (gen-integer-in -2 2)) (dx (gen-integer-in -5 5)) (dy (gen-integer-in -5 5))
     (x (gen-integer-in -8 8)) (y (gen-integer-in -8 8)))
    (:suite :mcclim.properties.sheets)
  (let ((child (make-instance (if (zerop skew) 'sheets-inverted 'sheets-affine))))
    (sheet-adopt-child (make-instance 'sheets-affine) child)
    (setf (sheet-transformation child) (make-transformation 1 skew 0 -1 dx dy))
    (when (zerop skew)
      (sheets-attempt '(error) (lambda () (setf (sheet-transformation child)
                                                 +identity-transformation+))))
    (sheets-check-rectangle child #'map-sheet-rectangle*-to-parent #'map-sheet-position-to-parent x y)
    (sheets-check-rectangle child #'map-sheet-rectangle*-to-child #'map-sheet-position-to-child x y)))

(5am:def-test sheets.geometry.bare-sheet (:suite :mcclim.properties.sheets)
  (let ((sheet (make-instance 'basic-sheet))
        (child (make-instance 'sheets-affine)))
    (5am:signals simple-error (sheet-adopt-child sheet child))
    (5am:is (null (sheet-parent child)))
    (5am:signals climi::sheet-is-not-child (raise-sheet sheet))
    (5am:signals climi::sheet-is-not-child (bury-sheet sheet))
    (5am:signals simple-error (sheet-transformation sheet))
    (5am:signals simple-error (setf (sheet-transformation sheet) +identity-transformation+))
    (5am:signals simple-error (map-sheet-position-to-child sheet 0 0))
    (5am:signals simple-error (map-sheet-position-to-parent sheet 0 0))
    (5am:signals simple-error (map-sheet-rectangle*-to-child sheet 0 0 1 1))
    (5am:signals simple-error (map-sheet-rectangle*-to-parent sheet 0 0 1 1))
    (5am:is (eq 'climi::sheet-is-not-top-level
                (handler-case (shrink-sheet sheet) (error (condition) (type-of condition)))))))

(defproperty sheets.geometry.delta-transformation
    ((outer (gen-invertible-transformation)) (inner (gen-invertible-transformation))
     (point (gen-point :coordinate #'gen-rational-coordinate)))
    (:suite :mcclim.properties.sheets)
  (let ((root (make-instance 'sheets-affine))
        (middle (make-instance 'sheets-affine :transformation (realize outer)))
        (leaf (make-instance 'sheets-affine :transformation (realize inner))))
    (sheet-adopt-child root middle)
    (sheet-adopt-child middle leaf)
    (multiple-value-bind (x y) (point-position (realize point))
      (holds (equal (multiple-value-list
                     (transform-position (sheet-delta-transformation leaf root) x y))
                    (multiple-value-list
                     (multiple-value-call #'map-sheet-position-to-parent middle
                       (map-sheet-position-to-parent leaf x y))))))))

(defproperty sheets.geometry.resize-ungrafted
    ((width (gen-sheets-even 1 25)) (height (gen-sheets-even 1 25)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let ((node (sheets-node-in world nil :leaf)))
      (sheets-attempt '() (lambda () (resize-sheet (sheets-node-sheet node) width height)))
      (sheets-model-resize node width height)
      (sheets-check-world world))))

(defproperty sheets.geometry.resize-through-nothing
    ((x (gen-sheets-even -10 10)) (y (gen-sheets-even -10 10))
     (width (gen-sheets-even 0 5)) (height (gen-sheets-even 0 5))
     (new-width (gen-sheets-even 1 25)) (new-height (gen-sheets-even 1 25)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let ((node (sheets-node-in world (sheets-node-in world t :top) :leaf
                                :region (list x y (+ x 10) (+ y 10)))))
      (loop for (width height) in (list (list width height) (list new-width new-height))
            do (resize-sheet (sheets-node-sheet node) width height)
               (sheets-model-resize node width height)
               (with-bounding-rectangle* (x1 y1 x2 y2) (sheets-node-sheet node)
                 (holds (equal (list x1 y1 x2 y2) (sheets-node-region node))))))))

(defproperty sheets.geometry.reparented-native-position
    ((from (gen-sheets-even -10 10)) (to (gen-sheets-even -10 10)) (between (gen-boolean)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((top (sheets-node-in world t :top :region (list 0 0 200 200)))
           (first (sheets-node-in world top :multi :dx from))
           (second (sheets-node-in world top :multi :dx to))
           (leaf (sheets-node-in world first :leaf)))
      (flet ((check ()
               (holds (transformation-equal
                       (sheet-native-transformation (sheets-node-sheet leaf))
                       (compose-transformations
                        (sheet-native-transformation (sheets-node-sheet top))
                        (make-translation-transformation (sheets-offset leaf top) 0))))))
        (check)
        (sheet-disown-child (sheets-node-sheet first) (sheets-node-sheet leaf))
        (sheets-model-disown first leaf)
        (when between
          (sheet-native-transformation (sheets-node-sheet leaf)))
        (sheet-adopt-child (sheets-node-sheet second) (sheets-node-sheet leaf))
        (sheets-model-adopt second leaf)
        (check)))))

;;; Mirrors

(defproperty sheets.mirrors.enable-ungrafted
    ((kind (gen-member :top :child)) (enabled (gen-boolean)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let ((node (sheets-node-in world nil kind :enabled (not enabled))))
      (sheets-attempt '() (lambda ()
                            (setf (sheet-enabled-p (sheets-node-sheet node)) enabled)))
      (sheets-model-enable node enabled)
      (sheets-check-world world)
      (sheets-adopt world (sheets-world-graft world) node)
      (sheets-check-world world))))

(defproperty sheets.mirrors.icon-ungrafted
    ()
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let ((sheet (sheets-node-sheet (sheets-node-in world nil :top))))
      (setf (sheet-icon sheet) '())
      (holds (null (sheet-icon sheet))))))

;;; As in CLIM 2 on Genera.
(defproperty sheets.mirrors.cursor-ungrafted
    ((kind (gen-member :leaf :top)))
    (:suite :mcclim.properties.sheets)
  "A sheet that is in no window yet keeps its cursor for later. Genera signals an error."
  (with-sheets-world (world)
    (let ((sheet (sheets-node-sheet (sheets-node-in world nil kind))))
      (setf (sheet-pointer-cursor sheet) :busy)
      (holds (eq :busy (sheet-pointer-cursor sheet))))))

(defun sheets-window-box (window)
  (multiple-value-bind (x y) (sheets-window-origin window)
    (list x y (+ x (sheets-window-width window)) (+ y (sheets-window-height window)))))

(defun sheets-check-window-geometry (node)
  (let ((box (sheets-visible-box node)))
    (when box
      (holds (equal (sheets-window-box (sheet-direct-mirror (sheets-node-sheet node))) box)))))

(define-generator gen-sheets-geometry-changes () #'sheets-operations-p
  (list (frequency
         (2 (tuple :move (gen-integer-in 0 3) (gen-sheets-even -10 20) (gen-sheets-even -10 20)))
         (1 (tuple :resize (gen-integer-in 0 3) (gen-sheets-even 1 25) (gen-sheets-even 1 25)))
         (1 (tuple :set-region (gen-integer-in 0 3) (gen-sheets-even -10 10)
                   (gen-sheets-even -10 10) (gen-sheets-even 1 25) (gen-sheets-even 1 25))))))

(defproperty sheets.mirrors.geometry
    ((operations (gen-sheets-geometry-changes)))
    (:suite :mcclim.properties.sheets :cost :stateful)
  (with-sheets-world (world)
    (let* ((top (sheets-node-in world t :top :dx 100 :dy 100))
           (middle (sheets-node-in world top :multi :dx 4 :dy 4))
           (outer (sheets-node-in world middle :child :dx 4 :dy 4))
           (inner (sheets-node-in world outer :child :dx 4 :dy 4)))
      (dolist (operation operations)
        (sheets-perform-operation world operation)
        (classify (if (sheets-visible-box inner) :visible :clipped-away))
        (mapc #'sheets-check-window-geometry (list top outer inner))))))

(defproperty sheets.mirrors.grafted-geometry
    ((x (gen-sheets-even 0 20)) (y (gen-sheets-even 0 20))
     (width (gen-sheets-even 1 20)) (height (gen-sheets-even 1 20)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let ((node (sheets-node-in world nil :top :dx x :dy y
                                               :region (list 0 0 width height)))
          (graft (sheets-world-graft world)))
      (sheet-adopt-child (sheets-node-sheet graft) (sheets-node-sheet node))
      (sheets-model-adopt graft node)
      (sheets-check-window-geometry node))))

(define-generator gen-sheets-toggles () #'sheets-operations-p
  (list (tuple (gen-member :disable :enable) (gen-integer-in 0 3))))

(defproperty sheets.mirrors.visibility-of-grafted-sheets
    ((operations (gen-sheets-toggles)))
    (:suite :mcclim.properties.sheets :cost :stateful)
  (with-sheets-world (world)
    (let* ((top (sheets-node-in world nil :top))
           (middle (sheets-node-in world top :multi))
           (inner (sheets-node-in world (sheets-node-in world middle :multi) :child)))
      (dolist (operation operations)
        (sheets-perform-operation world operation))
      (sheets-adopt world (sheets-world-graft world) top)
      (holds (eq (sheets-window-mapped (sheet-direct-mirror (sheets-node-sheet inner)))
                 (sheets-shown-in-window-p inner)))
      (sheets-check-world world))))

(defproperty sheets.mirrors.visibility
    ((operations (gen-sheets-toggles)))
    (:suite :mcclim.properties.sheets :cost :stateful)
  (with-sheets-world (world)
    (let* ((top (sheets-node-in world t :top))
           (middle (sheets-node-in world top :multi))
           (outer (sheets-node-in world middle :child))
           (inner (sheets-node-in world outer :child)))
      (dolist (operation operations)
        (sheets-perform-operation world operation)
        (dolist (node (list top outer inner))
          (let ((sheet (sheets-node-sheet node)))
            (holds (eq (every #'sheets-window-mapped
                              (sheets-window-ancestry (sheet-direct-mirror sheet)))
                       (and (sheet-viewable-p sheet) t)))))))))

(defun sheets-check-stacking (parent)
  (let ((sheet (sheets-node-sheet parent)))
    (holds (equal (mapcar #'sheets-window-sheet
                          (sheets-window-children (sheet-direct-mirror sheet)))
                  (sheet-children sheet)))))

(define-generator gen-sheets-restacking () #'sheets-operations-p
  (list (tuple (gen-member :raise :bury) (gen-integer-in 0 4))))

(defproperty sheets.mirrors.stacking
    ((operations (gen-sheets-restacking)))
    (:suite :mcclim.properties.sheets :cost :stateful)
  (with-sheets-world (world)
    (let ((top (sheets-node-in world t :top)))
      (loop repeat 4 do (sheets-node-in world top :child))
      (sheets-check-stacking top)
      (dolist (operation operations)
        (sheets-perform-operation world operation)
        (sheets-check-stacking top)))))

(defproperty sheets.mirrors.stacking-after-reorder
    ((count (gen-integer-in 0 4)) (permutation (gen-integer-in 0 23)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let ((top (sheets-node-in world t :top)))
      (loop repeat count do (sheets-node-in world top :child))
      (sheets-perform :reorder world 1 permutation :permute)
      (sheets-check-stacking top))))

(defproperty sheets.mirrors.stacking-after-grafting
    ((count (gen-integer-in 0 4)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let ((top (sheets-node-in world nil :top)))
      (loop repeat count do (sheets-node-in world top :child))
      (sheets-adopt world (sheets-world-graft world) top)
      (sheets-check-stacking top))))
