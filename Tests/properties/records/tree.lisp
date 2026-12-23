(cl:in-package #:clim-properties)

;;; Structure and extent after every operation

(defun records-same-members-p (a b)
  (and (= (length a) (length b))
       (null (set-exclusive-or (coerce a 'list) (coerce b 'list)))))

(defun records-check-structure (root)
  (dolist (node (records-compounds root))
    (let ((record (records-node-record node))
          (expected (records-node-records (records-node-children node))))
      (holds (= (output-record-count record) (length expected)))
      (holds (records-same-members-p (output-record-children record) expected))
      (holds (equal (records-inserted-children record) expected))
      (dolist (child expected)
        (holds (eq (output-record-parent child) record)))))
  (holds (null (output-record-parent (records-node-record root)))))

(defun records-check-extents (root)
  (dolist (node (records-nodes root))
    (let ((extent (records-extent node))
          (edges (records-edges (records-node-record node))))
      (cond (extent (holds (records-same-edges-p edges extent)))
            ((records-compound-p node) (holds (records-empty-edges-p edges)))
            (t (holds (records-same-edges-p edges (records-node-rectangle node))))))))

(defun records-check-every-step (operations check)
  (with-records-stream (stream)
    (dolist (class '(:sequence :tree nil))
      (let ((root (records-make-compound (or class :sequence))))
        (dolist (operation operations)
          (classify (first operation))
          (records-apply operation root stream class)
          (funcall check root))))))

(defproperty records.structure-matches-model
    ((operations (gen-records-operations :smallest 0)))
    (:suite :mcclim.properties.records :cost :stateful :max-size 30)
  (records-check-every-step operations #'records-check-structure))

(defproperty records.extent-is-union-of-children
    ((operations (gen-records-dense-operations)))
    (:suite :mcclim.properties.records :cost :stateful :max-size 30)
  (records-check-every-step operations #'records-check-extents))

(defun records-check-containment (root)
  (dolist (node (records-compounds root))
    (destructuring-bind (x1 y1 x2 y2) (records-edges (records-node-record node))
      (dolist (child (records-node-children node))
        (let ((extent (records-extent child)))
          (when extent
            (destructuring-bind (cx1 cy1 cx2 cy2) extent
              (holds (<= x1 cx1 cx2 x2))
              (holds (<= y1 cy1 cy2 y2)))))))))

(defproperty records.extent-contains-children
    ((operations (gen-records-operations :smallest 0)))
    (:suite :mcclim.properties.records :cost :stateful :max-size 30)
  (records-check-every-step operations #'records-check-containment))

(defproperty records.extent-ignores-empty-children
    ((operations (gen-records-operations :smallest 0)))
    (:suite :mcclim.properties.records :cost :stateful :max-size 30
     :known-failure "a changed child that is empty still stretches its parent")
  (records-check-every-step operations #'records-check-extents))

;;; Extent computed from scratch

(defun records-check-recomputed-extent (node)
  (let ((record (records-node-record node))
        (before (mapcar #'records-edges (records-node-records (records-nodes node)))))
    (tree-recompute-extent record)
    (holds (every #'records-same-edges-p before
                  (mapcar #'records-edges (records-node-records (records-nodes node)))))))

(defproperty records.recompute-keeps-extent
    ((operations (gen-records-dense-operations)))
    (:suite :mcclim.properties.records :cost :stateful :max-size 30)
  (do-records-forests (root stream operations)
    (dolist (node (records-compounds root))
      (records-check-recomputed-extent node))))

(defproperty records.recompute-ignores-empty-children
    ((operations (gen-records-operations :smallest 0)))
    (:suite :mcclim.properties.records :cost :stateful :max-size 30
     :known-failure "TREE-RECOMPUTE-EXTENT includes empty children")
  (do-records-forests (root stream operations)
    (tree-recompute-extent (records-node-record root))
    (records-check-extents root)))

(defproperty records.clear-restores-initial-extent
    ((x (gen-records-coordinate)) (y (gen-records-coordinate))
     (class (gen-member :sequence :tree))
     (rectangles (list (gen-rectangle) :min-length 1))
     (delete-first (gen-boolean)))
    (:suite :mcclim.properties.records
     :known-failure "CLEAR-OUTPUT-RECORD leaves the extent at the last computed position")
  (with-records-stream (stream)
    (let* ((record (make-instance (getf *records-classes* class) :x-position x :y-position y))
           (initial (records-edges record))
           (leaves (loop for (nil x y width height) in rectangles
                         collect (records-make-leaf stream x y (+ x width) (+ y height)))))
      (dolist (leaf leaves)
        (add-output-record leaf record))
      (when delete-first
        (delete-output-record (first leaves) record))
      (clear-output-record record)
      (holds (records-same-edges-p (records-edges record) initial)))))

;;; Moving

(defproperty records.move-shifts-descendants-only
    ((operations (gen-records-operations :smallest 0))
     (index (gen-records-index))
     (dx (gen-records-coordinate)) (dy (gen-records-coordinate)))
    (:suite :mcclim.properties.records :cost :stateful :max-size 30)
  (do-records-forests (root stream operations)
    (let* ((nodes (records-nodes root))
           (moved (records-pick index nodes))
           (before (mapcar #'records-edges (records-node-records nodes))))
      (classify (if (records-compound-p moved) :compound :leaf))
      (records-move moved dx dy)
      (loop for node in nodes
            for old in before
            for new = (records-edges (records-node-record node))
            do (cond ((records-ancestor-p moved node)
                      (holds (records-same-edges-p new (records-shift-edges old dx dy))))
                     ((not (records-ancestor-p node moved))
                      (holds (records-same-edges-p new old))))))))

;;; Queries. The expected answer comes from the rectangles of the records that
;;; the model says are there.

(defun records-visited (map-over record &rest arguments)
  "The records MAP-OVER visits, in order. Checks that it passes on its arguments."
  (let ((visited '()))
    (apply map-over (lambda (child &rest others)
                      (holds (equal others '(:first :second)))
                      (push child visited))
           record (append arguments '(:first :second)))
    (nreverse visited)))

(defun records-children-meeting (node x1 y1 x2 y2)
  "The children of NODE whose closed rectangles meet the given one, oldest first."
  (remove-if-not (lambda (child)
                   (destructuring-bind (cx1 cy1 cx2 cy2) (records-edges child)
                     (and (<= cx1 x2) (<= x1 cx2) (<= cy1 y2) (<= y1 cy2))))
                 (records-node-records (records-node-children node))))

(defproperty records.position-query-matches-brute-force
    ((operations (gen-records-operations :smallest 0))
     (points (list (tuple (gen-records-coordinate) (gen-records-coordinate)
                          (gen-records-coordinate) (gen-records-coordinate))
                   :min-length 1 :max-length 8)))
    (:suite :mcclim.properties.records :cost :stateful :max-size 30)
  (do-records-forests (root stream operations)
    (dolist (node (records-compounds root))
      (loop for (x y x-offset y-offset) in points
            for expected = (reverse (records-children-meeting node x y x y))
            do (classify (min 2 (length expected)))
               (holds (equal (records-visited #'map-over-output-records-containing-position
                                              (records-node-record node)
                                              (+ x x-offset) (+ y y-offset)
                                              x-offset y-offset)
                             expected))))))

(defun records-check-region-queries (operations regions x-offset y-offset classes)
  (do-records-forests (root stream operations :classes classes)
    (dolist (node (records-compounds root))
      (flet ((visited (region)
               (remove-if #'records-empty-edges-p
                          (records-visited #'map-over-output-records-overlapping-region
                                           (records-node-record node) region
                                           x-offset y-offset)
                          :key #'records-edges)))
        (loop for (nil x y width height) in regions
              for expected = (remove-if #'records-empty-edges-p
                                        (records-children-meeting
                                         node x y (+ x width) (+ y height))
                                        :key #'records-edges)
              for left = (+ x x-offset)
              for top = (+ y y-offset)
              do (classify (min 2 (length expected)))
                 (holds (equal (visited (make-rectangle* left top
                                                         (+ left width) (+ top height)))
                               expected)))
        (holds (equal (visited +everywhere+)
                      (remove-if #'records-empty-edges-p
                                 (records-node-records (records-node-children node))
                                 :key #'records-edges)))
        (holds (null (visited +nowhere+)))))))

(defun gen-records-regions ()
  (generator (list (tuple :rect (gen-records-coordinate) (gen-records-coordinate)
                          (gen-integer-in 1 16) (gen-integer-in 1 16))
                   :min-length 1 :max-length 8)))

(defproperty records.region-query-matches-brute-force
    ((operations (gen-records-operations)) (regions (gen-records-regions)))
    (:suite :mcclim.properties.records :cost :stateful :max-size 30)
  (records-check-region-queries operations regions 0 0 '(:sequence :tree nil)))

(defproperty records.sequence-region-query-with-offset
    ((operations (gen-records-operations)) (regions (gen-records-regions))
     (x-offset (gen-records-coordinate)) (y-offset (gen-records-coordinate)))
    (:suite :mcclim.properties.records :cost :stateful :max-size 30)
  (records-check-region-queries operations regions x-offset y-offset '(:sequence)))

(defproperty records.tree-region-query-with-offset
    ((operations (gen-records-operations)) (regions (gen-records-regions))
     (x-offset (gen-records-coordinate)) (y-offset (gen-records-coordinate)))
    (:suite :mcclim.properties.records :cost :stateful :max-size 30
     :known-failure "a tree record searches its index without applying the offsets")
  (records-check-region-queries operations regions x-offset y-offset '(:tree)))

(defproperty records.region-query-agrees-on-thin-children
    ((rectangle (map (lambda (x y extent vertical)
                       (list :rect x y (if vertical 0 extent) (if vertical extent 0)))
                     (gen-records-coordinate) (gen-records-coordinate)
                     (gen-integer-in 1 12) (gen-boolean)))
     (region (tuple :rect (gen-records-coordinate) (gen-records-coordinate)
                    (gen-integer-in 1 16) (gen-integer-in 1 16))))
    (:suite :mcclim.properties.records
     :known-failure "a tree record does not find children without width or height by region")
  (with-records-stream (stream)
    (destructuring-bind (x y width height) (rest rectangle)
      (flet ((visits (class)
               (let ((record (make-instance (getf *records-classes* class))))
                 (add-output-record (records-make-leaf stream x y (+ x width) (+ y height))
                                    record)
                 (length (records-visited #'map-over-output-records-overlapping-region
                                          record (realize region) 0 0)))))
        (classify (visits :sequence))
        (holds (= (visits :sequence) (visits :tree)))))))

;;; Errors

(defun records-signals-error-p (function)
  (handler-case (progn (funcall function) nil)
    (error () t)))

(defun records-check-rejected (root function)
  "FUNCTION signals an error and leaves the forest as it was."
  (let ((before (records-snapshot root)))
    (holds (records-signals-error-p function))
    (holds (equalp (records-snapshot root) before))))

(defproperty records.add-rejects-child-with-parent
    ((operations (gen-records-operations))
     (child (gen-records-index)) (parent (gen-records-index)))
    (:suite :mcclim.properties.records :cost :stateful :max-size 30)
  (do-records-forests (root stream operations)
    (let ((children (rest (records-nodes root))))
      (when children
        (classify :checked)
        (let ((child (records-node-record (records-pick child children)))
              (parent (records-node-record (records-pick parent (records-compounds root)))))
          (records-check-rejected root (lambda () (add-output-record child parent))))))))

(defun records-depth (node)
  (loop for parent = (records-node-parent node) then (records-node-parent parent)
        while parent count t))

(defun records-check-cycle-rejected (operations index depths)
  "Add the root to one of its descendants at one of DEPTHS. An accepted cycle can
make the call run forever, which is reported as :HUNG."
  (do-records-forests (root stream operations)
    (let ((parents (remove-if-not (lambda (node) (typep (records-depth node) depths))
                                  (records-compounds root))))
      (when parents
        (let ((parent (records-pick index parents)))
          (classify (records-depth parent))
          (let* ((before (records-snapshot root))
                 (outcome (handler-case
                              (with-time-limit (1/2)
                                (add-output-record (records-node-record root)
                                                   (records-node-record parent))
                                :accepted)
                            (error () :rejected)
                            (sb-ext:timeout () :hung))))
            (holds (eq outcome :rejected))
            (holds (equalp (records-snapshot root) before))))))))

(defproperty records.add-rejects-itself-and-its-parent
    ((operations (gen-records-operations)) (index (gen-records-index)))
    (:suite :mcclim.properties.records :cost :stateful :max-size 30)
  (records-check-cycle-rejected operations index '(integer 0 1)))

(defproperty records.add-rejects-distant-ancestor
    ((operations (gen-records-operations)) (index (gen-records-index)))
    (:suite :mcclim.properties.records :cost :stateful :max-size 30
     :known-failure "adding a record to a descendant two or more levels down is accepted and then loops")
  (records-check-cycle-rejected operations index '(integer 2)))

(defun records-check-foreign-delete (class rectangles foreign owned errorp)
  "Delete a leaf, with or without a parent of its own, from a record that does not
contain it."
  (with-records-stream (stream)
    (let ((root (records-make-compound class))
          (other (records-make-compound class))
          (leaf (destructuring-bind (x y width height) (rest foreign)
                  (records-make-leaf stream x y (+ x width) (+ y height)))))
      (loop for (nil . arguments) in rectangles
            do (records-apply (list* :add 0 arguments) root stream class))
      (when owned
        (add-output-record leaf (records-node-record other)))
      (flet ((delete-foreign ()
               (delete-output-record leaf (records-node-record root) errorp)))
        (if errorp
            (records-check-rejected root #'delete-foreign)
            (let ((before (records-snapshot root)))
              (delete-foreign)
              (holds (equalp (records-snapshot root) before)))))
      (holds (eq (output-record-parent leaf)
                 (if owned (records-node-record other) nil))))))

(defproperty records.delete-signals-for-foreign-child
    ((class (gen-member :sequence :tree))
     (rectangles (list (gen-rectangle))) (foreign (gen-rectangle)) (owned (gen-boolean)))
    (:suite :mcclim.properties.records)
  (records-check-foreign-delete class rectangles foreign owned t))

(defproperty records.sequence-delete-ignores-foreign-child
    ((rectangles (list (gen-rectangle))) (foreign (gen-rectangle)) (owned (gen-boolean)))
    (:suite :mcclim.properties.records
     :known-failure "deleting a record that is not a child changes the extent")
  (records-check-foreign-delete :sequence rectangles foreign owned nil))

(defproperty records.tree-delete-ignores-foreign-child
    ((rectangles (list (gen-rectangle))) (foreign (gen-rectangle)) (owned (gen-boolean)))
    (:suite :mcclim.properties.records
     :known-failure "deleting a record that is not a child signals in spite of ERRORP")
  (records-check-foreign-delete :tree rectangles foreign owned nil))
