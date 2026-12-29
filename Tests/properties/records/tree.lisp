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
    (:suite :mcclim.properties.records :cost :stateful :max-size 30)
  (records-check-every-step operations #'records-check-extents))

;;; A tree of many records looks for its edges in the nodes of the spatial tree

(defun records-column-p (value)
  (and (= (length value) 6)
       (every #'integerp value)
       (notany #'minusp (cddr value))))

(define-generator gen-records-columns () (lambda (value) (every #'records-column-p value))
  (list (tuple (gen-records-coordinate) (gen-integer-in -200 200)
               (gen-integer-in 0 12) (gen-integer-in 0 12)
               (gen-integer-in 1 12) (gen-integer-in 0 16))))

(defun records-add-columns (columns root stream)
  "Each column is the first rectangle, the number of its copies and the step down."
  (loop for (x y width height copies step) in columns
        do (loop for copy below copies
                 for top = (+ y (* copy step))
                 do (records-apply (list :add 0 x top width height) root stream nil))))

(defproperty records.large-tree-extent
    ((columns (gen-records-columns))
     (operations (gen-records-operations :smallest 0))
     (deletions (list (gen-integer-in 0 200))))
    (:suite :mcclim.properties.records :cost :stateful :max-size 60)
  (with-records-stream (stream)
    (let ((root (records-make-compound :tree)))
      (records-add-columns columns root stream)
      (records-check-extents root)
      (dolist (operation operations)
        (classify (first operation))
        (records-apply operation root stream nil)
        (records-check-extents root))
      (dolist (index deletions)
        (records-apply (list :delete index) root stream nil)
        (records-check-extents root)))))

(defproperty records.recompute-tells-the-tree
    ((operations (gen-records-dense-operations))
     (dx (gen-records-coordinate)) (dy (gen-records-coordinate))
     (deletions (list (gen-records-index))))
    (:suite :mcclim.properties.records :cost :stateful :max-size 30)
  (with-records-stream (stream)
    (let ((root (records-build operations stream :tree)))
      (dolist (node (records-nodes root))
        (unless (records-compound-p node)
          (records-shift-model node dx dy)
          (setf (climi::rectangle-edges* (records-node-record node))
                (values-list (records-node-rectangle node)))))
      (tree-recompute-extent (records-node-record root))
      (records-check-extents root)
      (dolist (index deletions)
        (records-apply (list :delete index) root stream :tree)
        (records-check-extents root)))))

;;; A clipped record shrinks after its parent was told of the whole child

(defun records-clip-p (value)
  (and (= (length value) 5)
       (every #'integerp value)
       (notany #'minusp (cddr value))))

(define-generator gen-records-clips () (lambda (value) (every #'records-clip-p value))
  (list (tuple (gen-records-coordinate) (gen-records-coordinate)
               (gen-integer-in 1 12) (gen-integer-in 1 12) (gen-integer-in 0 12))))

(defun records-add-clipped (stream parent x y width height margin)
  "Clip a rectangle that is larger than the clipping region by MARGIN on each side."
  (let ((clipped (make-instance 'climi::clipping-output-record
                                :clipping-region (make-rectangle* x y (+ x width) (+ y height)))))
    (add-output-record clipped parent)
    (add-output-record (records-make-leaf stream (- x margin) (- y margin)
                                          (+ x width margin) (+ y height margin))
                       clipped)
    clipped))

(defproperty records.clipped-children-count-as-clipped
    ((clips (gen-records-clips)) (deletions (list (gen-records-index))))
    (:suite :mcclim.properties.records :cost :stateful :max-size 60)
  (with-records-stream (stream)
    (let* ((tree (make-instance 'standard-tree-output-record))
           (left (loop for clip in clips
                       collect (cons (apply #'records-add-clipped stream tree clip)
                                     (destructuring-bind (x y width height margin) clip
                                       (declare (ignore margin))
                                       (list x y (+ x width) (+ y height)))))))
      (dolist (index deletions)
        (when left
          (let ((deleted (records-pick index left)))
            (delete-output-record (car deleted) tree)
            (setf left (remove deleted left)))
          (let ((edges (mapcar #'cdr left)))
            (holds (records-same-edges-p
                    (records-edges tree)
                    (if edges
                        (list (reduce #'min edges :key #'first) (reduce #'min edges :key #'second)
                              (reduce #'max edges :key #'third) (reduce #'max edges :key #'fourth))
                        '(0 0 0 0))))))))))

(defun records-test-clip (kind)
  (let ((box (make-rectangle* 9 6 26 21))
        (other (make-rectangle* 18 12 36 30)))
    (ecase kind
      (:rectangle box)
      (:ellipse (make-ellipse* 16 14 10 0 3 9))
      (:polygon (make-polygon* '(8 6 27 12 18 23)))
      (:union (region-union box other))
      (:intersection (region-intersection box other))
      (:difference (region-difference box other))
      (:everywhere +everywhere+)
      (:nowhere +nowhere+))))

(defproperty records.rebuilding-preserves-clips
    ((kind (gen-member :rectangle :ellipse :polygon :union :intersection :difference
                       :everywhere :nowhere))
     (dx (gen-integer-in -15 25)) (dy (gen-integer-in -15 25)))
    (:suite :mcclim.properties.records :cost :heavy)
  (with-records-stream (stream)
    (flet ((make-clipped (x y)
             (let ((record (make-instance 'climi::clipping-output-record
                                          :clipping-region (records-test-clip kind))))
               (add-output-record (records-make-leaf stream x y (+ x 32) (+ y 28)) record)
               record))
           (render (record)
             (with-raster-image (target)
               (replay-output-record record target +everywhere+))))
      (let* ((history (make-instance 'standard-tree-output-record))
             (root (make-instance 'standard-tree-output-record))
             (clipped (make-clipped 0 0))
             (leaf (elt (output-record-children clipped) 0))
             (fresh (make-clipped dx dy))
             (expected (records-edges fresh)))
        (add-output-record clipped root)
        (add-output-record root history)
        (setf (output-record-position leaf) (values dx dy))
        (holds (records-same-edges-p expected (records-edges clipped)))
        (tree-recompute-extent clipped)
        (holds (records-same-edges-p expected (records-edges clipped)))
        (tree-recompute-extent root)
        (holds (records-same-edges-p expected (records-edges clipped)))
        (holds (records-same-edges-p expected (records-edges root)))
        (when (eq kind :rectangle)
          (flet ((hits (x y)
                   (let ((found nil))
                     (map-over-output-records-containing-position
                      (lambda (record) (push record found)) history x y)
                     found)))
            (holds (null (hits (+ dx (if (< dx 8) 1 31)) (+ dy 14))))
            (unless (records-empty-edges-p expected)
              (destructuring-bind (left top right bottom) expected
                (holds (equal (list root) (hits (/ (+ left right) 2) (/ (+ top bottom) 2))))))))
        (holds (images-equal (render fresh) (render root)))))))

;;; Only a change of the own extent reaches the ancestors

(defclass records-listening-record (standard-tree-output-record)
  ((changes :initform '() :accessor records-changes)))

(defmethod recompute-extent-for-changed-child :before
    ((record records-listening-record) child x1 y1 x2 y2)
  (push (records-same-edges-p (records-edges child) (list x1 y1 x2 y2))
        (records-changes record)))

(defproperty records.deletion-tells-changes-only
    ((columns (gen-records-columns))
     (deletions (list (gen-integer-in 0 200) :min-length 1)))
    (:suite :mcclim.properties.records :cost :stateful :max-size 60)
  (with-records-stream (stream)
    (let ((root (records-make-compound :tree))
          (ancestor (make-instance 'records-listening-record)))
      (records-add-columns columns root stream)
      (add-output-record (records-node-record root) ancestor)
      (dolist (index deletions)
        (let ((before (records-edges (records-node-record root))))
          (setf (records-changes ancestor) '())
          (records-apply (list :delete index) root stream nil)
          (let ((changedp (not (records-same-edges-p
                                before (records-edges (records-node-record root))))))
            (classify (if changedp :changed :same))
            (holds (equal (records-changes ancestor) (and changedp '(nil))))))))))

;;; Every way to make or change a record tells the parent how large it is

(defparameter *records-strings* #("a" "bcd" "a longer line of text" ""))

(defun records-way-p (value)
  (and (consp value)
       (member (first value) '(:string :add-string :newline :cursor :rectangle :group :move
                               :table :items :graph :redisplay :delete
                               :gadget :size-gadget :label-gadget))
       (every #'integerp (rest value))))

(defun gen-records-size ()
  (gen-integer-in 1 12))

(define-generator gen-records-ways () (lambda (value) (every #'records-way-p value))
  (list (frequency
         (3 (tuple :string (gen-integer-in 0 3)))
         (2 (tuple :add-string (gen-integer-in 0 3)))
         (1 (tuple :newline))
         (1 (tuple :cursor (gen-integer-in 0 60) (gen-integer-in 0 60)))
         (3 (tuple :rectangle (gen-records-coordinate) (gen-records-coordinate)
                   (gen-records-size) (gen-records-size)))
         (2 (tuple :group (gen-records-coordinate) (gen-records-coordinate)
                   (gen-records-size) (gen-records-size)))
         (4 (tuple :move (gen-records-index) (gen-records-coordinate) (gen-records-coordinate)))
         (2 (tuple :table (gen-records-size) (gen-records-size)))
         (2 (tuple :items (gen-records-size) (gen-records-size)))
         (2 (tuple :graph (gen-records-size) (gen-records-size)))
         (4 (tuple :redisplay (gen-records-size) (gen-records-size)))
         (3 (tuple :delete (gen-records-index)))
         (3 (tuple :gadget (gen-records-size) (gen-records-size)))
         (3 (tuple :size-gadget (gen-records-index) (gen-records-size) (gen-records-size)))
         (2 (tuple :label-gadget (gen-records-index) (gen-integer-in 0 3))))))

(defun records-below (record)
  "All records in RECORD, without RECORD."
  (loop for child in (records-inserted-children record)
        collect child
        append (records-below child)))

(defun records-draw-block (stream size)
  (multiple-value-bind (x y) (stream-cursor-position stream)
    (draw-rectangle* stream x y (+ x (* 3 size)) (+ y size))
    (setf (stream-cursor-position stream) (values x (+ y size)))))

(defun records-draw-document (stream sizes)
  (dotimes (part 3)
    (let ((size (elt sizes (mod part 2))))
      (updating-output (stream :unique-id part :cache-value size)
        (records-draw-block stream size)))))

(define-application-frame records-frame ()
  ()
  (:menu-bar nil)
  (:pane (make-clim-stream-pane :name 'pane :scroll-bars nil :width 200 :height 200)))

(define-application-frame records-scroll-frame ()
  ()
  (:menu-bar nil)
  (:pane (make-clim-stream-pane :name 'pane :scroll-bars :both :width 200 :height 200)))

(defun records-call-with-pane (function &optional (frame-class 'records-frame))
  (let* ((port (find-port :server-path '(:null)))
         (frame (make-application-frame frame-class
                                        :frame-manager (find-frame-manager :port port)))
         (*application-frame* frame))
    (unwind-protect
         (progn
           (enable-frame frame)
           (funcall function (find-pane-named frame 'pane)))
      (destroy-frame frame))))

(defproperty records.clear-forgets-updating-children
    ((size (gen-integer-in 1 10)))
    (:suite :mcclim.properties.records :cost :heavy)
  (records-call-with-pane
   (lambda (stream)
     (holds (redisplayable-stream-p stream))
     (holds (not (stream-redisplaying-p stream)))
     (holds (not (stream-rescanning-p stream)))
     (let ((record (updating-output (stream :unique-id :document)
                     (records-draw-document stream (list size 1)))))
       (holds (climi::get-from-map record 0 #'eql))
       (clear-output-record record)
       (holds (zerop (output-record-count record)))
       (holds (zerop (climi::element-count record)))
       (dotimes (id 3)
         (holds (not (climi::get-from-map record id #'eql))))))))

(defun records-make-gadget (stream width height)
  (with-output-as-gadget (stream)
    (make-pane 'push-button :label "a" :width (* 10 width) :height (* 5 height))))

(defproperty records.scrolling-brings-the-gadget-to-its-record
    ((x (gen-integer-in 240 320)) (y (gen-integer-in 100 180)))
    (:suite :mcclim.properties.records :cost :heavy)
  (records-call-with-pane
   (lambda (stream)
     (layout-frame *application-frame* 200 200)
     (setf (stream-cursor-position stream) (values x y))
     (multiple-value-bind (button record) (records-make-gadget stream 1 1)
       (finish-output stream)
       (change-space-requirements stream)
       (scroll-extent stream 0 0)
       (holds (not (region-intersects-region-p (pane-viewport-region stream)
                                               (bounding-rectangle record))))
       (setf (output-record-position record) (values x (1- y)))
       (scroll-extent stream x (1- y))
       (holds (region-contains-region-p (pane-viewport-region stream)
                                       (bounding-rectangle record)))
       (let ((place (transform-region (sheet-transformation button) (sheet-region button))))
         (holds (records-same-edges-p (records-edges place) (records-edges record))))))
   'records-scroll-frame))

(defun records-ways-runner (stream)
  "A function that does one step on STREAM."
  (let ((sizes nil) (document nil) (history (stream-output-history stream)))
    (lambda (way)
      (destructuring-bind (kind &optional (a 0) (b 0) width height) way
        (ecase kind
          (:string (write-string (aref *records-strings* a) stream))
          (:add-string
           (let ((string (aref *records-strings* a))
                 (style (medium-merged-text-style (sheet-medium stream))))
             (stream-add-string-output stream string 0 (length string) style
                                       (stream-string-width stream string)
                                       (text-style-height style stream)
                                       (text-style-ascent style stream))))
          (:newline (terpri stream))
          (:gadget (records-make-gadget stream a b))
          (:size-gadget
           (let ((gadgets (sheet-children stream)))
             (when gadgets
               (change-space-requirements (records-pick a gadgets)
                                          :width (* 10 b) :height (* 5 width)))))
          (:label-gadget
           (let ((gadgets (sheet-children stream)))
             (when gadgets
               (setf (gadget-label (records-pick a gadgets)) (aref *records-strings* b)))))
          (:cursor (setf (stream-cursor-position stream) (values a b)))
          (:rectangle (draw-rectangle* stream a b (+ a width) (+ b height)))
          (:group (with-new-output-record (stream)
                    (draw-rectangle* stream a b (+ a width) (+ b height))
                    (draw-rectangle* stream b a (+ b width) (+ a height))))
          (:move
           (let ((records (records-below history)))
             (when records
               (climi::move-output-record (records-pick a records) b width))))
          (:table
           (formatting-table (stream)
             (dolist (row (list a b))
               (formatting-row (stream)
                 (formatting-cell (stream :min-width 9) (records-draw-block stream row))
                 (formatting-cell (stream) (write-string "bcd" stream))))))
          (:items
           (formatting-item-list (stream)
             (dolist (size (list a b a))
               (formatting-cell (stream) (records-draw-block stream size)))))
          (:graph
           (format-graph-from-roots (list a)
                                    (lambda (size stream) (records-draw-block stream size))
                                    (lambda (size) (when (eql size a) (list (+ 20 b) (+ 30 b))))
                                    :stream stream))
          (:redisplay
           (setf sizes (list a b))
           (if (and document (climi::output-record-ancestor-p history document))
               (redisplay document stream)
               (setf document (updating-output (stream :unique-id :document)
                                (records-draw-document stream sizes)))))
          (:delete
           (let ((children (records-inserted-children history)))
             (when children
               (delete-output-record (records-pick a children) history)))))))))

(defun records-full-walk (record)
  (let ((edges (remove-if #'records-empty-edges-p
                          (mapcar #'records-edges (records-inserted-children record)))))
    (if edges
        (list (reduce #'min edges :key #'first) (reduce #'min edges :key #'second)
              (reduce #'max edges :key #'third) (reduce #'max edges :key #'fourth))
        '(0 0 0 0))))

(defun records-check-parents (record)
  "Each parent below RECORD knows how large its children are."
  (when (typep record 'standard-tree-output-record)
    (dolist (child (records-inserted-children record))
      (let ((known (climi::%output-record-entry-to-spatial-tree-rectangle
                    (climi::%entry-in-children-cache record child))))
        (destructuring-bind (x1 y1 x2 y2) (records-edges child)
          (holds (and (every #'<= (rectangles:lows known) (list x1 y1))
                      (every #'>= (rectangles:highs known) (list x2 y2)))
                 "~S is larger than its parent knows" child)))))
  (when (or (typep record 'standard-tree-output-record)
            (member (class-name (class-of record))
                    '(standard-sequence-output-record standard-updating-output-record)))
    (holds (records-same-edges-p (records-edges record) (records-full-walk record))
           "the extent of ~S" record))
  (mapc #'records-check-parents (records-inserted-children record)))

(defun records-check-gadgets (stream)
  "The history of STREAM reaches around its gadgets, which follow their records when it is replayed."
  ;; The default replay stops at the viewport. We check the offscreen gadgets too.
  (clim:replay (stream-output-history stream) stream +everywhere+)
  (destructuring-bind (left top right bottom) (records-edges (stream-output-history stream))
    (dolist (gadget (sheet-children stream))
      (with-bounding-rectangle* (x1 y1 x2 y2)
          (transform-region (sheet-transformation gadget) (sheet-region gadget))
        (holds (and (<= left x1) (<= top y1) (>= right x2) (>= bottom y2))
               "~S is outside of the history" gadget)))))

(defun records-last-line-height (record)
  "The height of the largest letters on the last line of RECORD, found by looking at all of it."
  (let ((height 0))
    (labels ((visit (record)
               (cond ((typep record 'climi::standard-text-displayed-output-record)
                      (let ((start (climi::text-output-record-last-line record)))
                        (when (plusp start)
                          (setf height 0))
                        (loop for child across (subseq (output-record-children record) start)
                              do (setf height
                                       (max height
                                            (if (typep child 'climi::draw-text-output-record)
                                                (bounding-rectangle-height child)
                                                (records-last-line-height child))))))
                      (when (climi::text-output-record-closed record)
                        (setf height 0)))
                     ((cell-output-record-p record)
                      (setf height (max height (records-last-line-height record))))
                     (t (map-over-output-records #'visit record)))))
      (if (cell-output-record-p record)
          (map-over-output-records #'visit record)
          (visit record)))
    height))

(defun records-cells (record)
  (append (when (typep record 'climi::standard-cell-output-record) (list record))
          (mapcan #'records-cells (records-inserted-children record))))

(defun records-check-line-heights (record)
  "What the cells below RECORD keep of their last lines is what they would find now."
  (dolist (cell (records-cells record))
    (let ((kept (climi::cell-last-line-height cell)))
      (when kept
        (holds (= kept (records-last-line-height cell)) "the height of ~S" cell)))))

(defproperty records.every-way-tells-the-parent
    ((ways (gen-records-ways)))
    (:suite :mcclim.properties.records :cost :stateful :max-size 30)
  (records-call-with-pane
   (lambda (stream)
     (let ((run (records-ways-runner stream))
           (history (stream-output-history stream)))
       (dolist (way ways)
         (classify (first way))
         (mapc #'climi::last-line-height (records-cells history))
         (funcall run way)
         (records-check-line-heights history)
         (when (member (first way) '(:rectangle :gadget))
           (holds (plusp (output-record-count history)) "nothing is recorded"))
         (when (eq (first way) :gadget)
           (holds (sheet-children stream) "the stream has no gadget"))
         (records-check-parents history)
         (records-check-gadgets stream))))))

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
    (:suite :mcclim.properties.records :cost :stateful :max-size 30)
  (do-records-forests (root stream operations)
    (tree-recompute-extent (records-node-record root))
    (records-check-extents root)))

(defproperty records.clear-resets-extent-to-origin
    ((x (gen-records-coordinate)) (y (gen-records-coordinate))
     (class (gen-member :sequence :tree))
     (rectangles (list (gen-rectangle) :min-length 1))
     (delete-all (gen-boolean)))
    (:suite :mcclim.properties.records)
  (with-records-stream (stream)
    (let* ((record (make-instance (getf *records-classes* class) :x-position x :y-position y))
           (leaves (loop for (nil x y width height) in rectangles
                         collect (records-make-leaf stream x y (+ x width) (+ y height)))))
      (dolist (leaf leaves)
        (add-output-record leaf record))
      (if delete-all
          (dolist (leaf leaves)
            (delete-output-record leaf record))
          (clear-output-record record))
      (holds (records-same-edges-p (records-edges record) '(0 0 0 0))))))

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
                                              (- x x-offset) (- y y-offset)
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
              for left = (- x x-offset)
              for top = (- y y-offset)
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
    (:suite :mcclim.properties.records :cost :stateful :max-size 30)
  (records-check-region-queries operations regions x-offset y-offset '(:tree)))

(defproperty records.region-query-agrees-on-thin-children
    ((rectangle (map (lambda (x y extent vertical)
                       (list :rect x y (if vertical 0 extent) (if vertical extent 0)))
                     (gen-records-coordinate) (gen-records-coordinate)
                     (gen-integer-in 1 12) (gen-boolean)))
     (region (tuple :rect (gen-records-coordinate) (gen-records-coordinate)
                    (gen-integer-in 1 16) (gen-integer-in 1 16))))
    (:suite :mcclim.properties.records)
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

(defproperty records.graphics-leaves-stay-childless
    ((x (gen-records-coordinate)) (y (gen-records-coordinate)))
    (:suite :mcclim.properties.records)
  (with-records-stream (stream)
    (let* ((leaf (records-make-leaf stream x y (+ x 8) (+ y 5)))
           (other (make-instance 'standard-sequence-output-record))
           (parent (make-instance 'standard-tree-output-record))
           (before (records-edges leaf)))
      (add-output-record leaf parent)
      (holds (records-signals-error-p (lambda () (add-output-record other leaf))))
      (holds (records-signals-error-p (lambda () (delete-output-record other leaf))))
      (delete-output-record other leaf nil)
      (clear-output-record leaf)
      (holds (zerop (output-record-count leaf)))
      (holds (zerop (length (output-record-children leaf))))
      (holds (null (records-visited #'map-over-output-records-overlapping-region
                                    leaf +everywhere+ 0 0)))
      (holds (equal '(nil nil) (multiple-value-list (output-record-end-cursor-position leaf))))
      (holds (null (output-record-parent other)))
      (holds (eq parent (output-record-parent leaf)))
      (holds (records-same-edges-p before (records-edges leaf)))
      (holds (records-same-edges-p before (records-edges parent))))))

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
    (:suite :mcclim.properties.records :cost :stateful :max-size 30)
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
    (:suite :mcclim.properties.records)
  (records-check-foreign-delete :sequence rectangles foreign owned nil))

(defproperty records.tree-delete-ignores-foreign-child
    ((rectangles (list (gen-rectangle))) (foreign (gen-rectangle)) (owned (gen-boolean)))
    (:suite :mcclim.properties.records)
  (records-check-foreign-delete :tree rectangles foreign owned nil))
