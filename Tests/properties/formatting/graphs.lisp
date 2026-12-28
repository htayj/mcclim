(cl:in-package #:clim-properties)

;;; Graph descriptors: (:graph NODE...), where a node is (:node WIDTH HEIGHT LINK...).
;;; A link is a natural number, so that every list of nodes is a valid graph of
;;; each shape:
;;;
;;; :tree    node N > 0 is a child of the node that its first link names among 0..N-1
;;; :dag     the links of node N name its children among the nodes after N
;;; :cyclic  the links of node N name its children among all nodes

(defun formatting-node-p (value)
  (and (consp value) (eq (first value) :node) (>= (length value) 3)
       (typep (second value) '(integer 1)) (typep (third value) '(integer 1))
       (every (lambda (link) (typep link '(integer 0))) (nthcdr 3 value))))

(defun formatting-graph-p (value)
  (and (consp value) (eq (first value) :graph) (rest value)
       (every #'formatting-node-p (rest value))))

(define-generator gen-formatting-node () #'formatting-node-p
  (map (lambda (width height links) (list* :node width height links))
       (gen-integer-in 1 40) (gen-integer-in 1 30)
       (list (gen-integer-in 0 20) :max-length 3)))

(define-generator gen-formatting-graph (&key (max-nodes 7)) #'formatting-graph-p
  (map (lambda (first others) (list* :graph first others))
       (gen-formatting-node) (list (gen-formatting-node) :max-length (1- max-nodes))))

(defun formatting-graph-children (graph shape)
  "A vector with the list of children of each node."
  (let* ((nodes (coerce (rest graph) 'vector))
         (count (length nodes))
         (children (make-array count :initial-element '())))
    (flet ((links (index) (nthcdr 3 (aref nodes index))))
      (dotimes (index count children)
        (ecase shape
          (:tree
           (when (plusp index)
             (let ((parent (mod (or (first (links index)) 0) index)))
               (setf (aref children parent)
                     (append (aref children parent) (list index))))))
          (:dag
           (let ((after (- count index 1)))
             (when (plusp after)
               (setf (aref children index)
                     (remove-duplicates (loop for link in (links index)
                                              collect (+ index 1 (mod link after))))))))
          (:cyclic
           (setf (aref children index)
                 (remove-duplicates (loop for link in (links index)
                                          collect (mod link count))))))))))

(defun formatting-graph-depths (children roots)
  "A vector with the length of the shortest path from ROOTS to each node, or NIL."
  (let ((depths (make-array (length children) :initial-element nil)))
    (loop for depth from 0
          for generation = roots
            then (remove-duplicates (loop for node in generation
                                          append (aref children node)))
          for new = (remove-if (lambda (node) (aref depths node)) generation)
          while new
          do (dolist (node new)
               (setf (aref depths node) depth))
             (setf generation new))
    depths))

(defun formatting-graph-roots (children)
  "Nodes from which every node can be reached, in ascending order."
  (let ((roots '()))
    (dotimes (node (length children) (nreverse roots))
      (unless (aref (formatting-graph-depths children (reverse roots)) node)
        (push node roots)))))

(defun formatting-draw-graph (stream graph children roots &rest options)
  (let ((nodes (coerce (rest graph) 'vector)))
    (apply #'format-graph-from-roots roots
           (lambda (node stream)
             (destructuring-bind (width height &rest links) (rest (aref nodes node))
               (declare (ignore links))
               (draw-rectangle* stream 0 0 width height)))
           (lambda (node) (aref children node))
           :stream stream options)))

(defun formatting-graph-capture (graph children roots &rest options)
  (nth-value 1 (formatting-capture (stream)
                 (apply #'formatting-draw-graph stream graph children roots options))))

(defun formatting-graph-nodes (record)
  (formatting-find-records #'graph-node-output-record-p record))

(defun formatting-graph-edges (record)
  "The edges of the graph RECORD as pairs of node records."
  (loop for edge in (formatting-find-records
                     (lambda (record) (typep record 'climi::standard-edge-output-record))
                     record)
        collect (list (climi::from-node edge) (climi::to-node edge))))

(defun formatting-graph-objects (records)
  (sort (mapcar #'graph-node-object records) #'<))

(defun formatting-sorted-pairs (pairs)
  (sort (copy-list pairs) (lambda (a b)
                            (or (< (first a) (first b))
                                (and (= (first a) (first b)) (< (second a) (second b)))))))

(defun formatting-edge-objects (record)
  (formatting-sorted-pairs
   (loop for edge in (formatting-graph-edges record)
         collect (mapcar #'graph-node-object edge))))

(defun formatting-major-start (record orientation)
  (if (eq orientation :horizontal) (formatting-left record) (formatting-top record)))

(defun formatting-major-end (record orientation)
  (if (eq orientation :horizontal) (formatting-right record) (formatting-bottom record)))

(defun formatting-minor-start (record orientation)
  (if (eq orientation :horizontal) (formatting-top record) (formatting-left record)))

(defun formatting-minor-end (record orientation)
  (if (eq orientation :horizontal) (formatting-bottom record) (formatting-right record)))

(defun formatting-generations (records orientation center)
  "Group RECORDS by their start, or by their middle if CENTER, along the graph."
  (let ((generations (make-hash-table)))
    (dolist (record records)
      (let ((start (formatting-major-start record orientation))
            (end (formatting-major-end record orientation)))
        (push record (gethash (round (* 1000 (if center (+ start end) start)))
                              generations))))
    (loop for key in (sort (alexandria:hash-table-keys generations) #'<)
          collect (gethash key generations))))

(defun formatting-check-graph-layout (record orientation generation-separation
                                      within-generation-separation
                                      &key center (generations t))
  "Check that nodes are disjoint, generations are apart by exactly their
separation and the nodes of a generation by at least theirs."
  (let ((nodes (formatting-graph-nodes record)))
    (formatting-check-disjoint nodes)
    (when generations
      (loop for (generation next) on (formatting-generations nodes orientation center)
            do (let ((sorted (sort (copy-list generation) #'<
                                   :key (lambda (node)
                                          (formatting-minor-start node orientation)))))
                 (loop for (a b) on sorted
                       while b
                       do (holds (>= (- (formatting-minor-start b orientation)
                                        (formatting-minor-end a orientation))
                                     (- within-generation-separation 1/1000)))))
               (when next
                 (flet ((edge (records choose key)
                          (reduce choose records
                                  :key (lambda (node) (funcall key node orientation)))))
                   (holds (formatting-close-p (- (edge next #'min #'formatting-major-start)
                                                 (edge generation #'max #'formatting-major-end))
                                              generation-separation))))))))

(defun formatting-check-edge-order (record orientation generation-separation)
  "Check that every child starts after its parent ends."
  (loop for (parent child) in (formatting-graph-edges record)
        do (holds (>= (- (formatting-major-start child orientation)
                         (formatting-major-end parent orientation))
                      (- generation-separation 1/1000))
                  "from ~S to ~S" (graph-node-object parent) (graph-node-object child))))

;;; Graph properties

(defproperty formatting.graph.trees-are-laid-out-by-generation
    ((graph (gen-formatting-graph :max-nodes 12))
     (orientation (gen-member :horizontal :vertical)) (center (gen-boolean))
     (generation-separation (gen-integer-in 1 40))
     (within-separation (gen-integer-in 0 40)))
    (:suite :mcclim.properties.formatting)
  (let* ((children (formatting-graph-children graph :tree))
         (count (length children))
         (record (formatting-graph-capture
                  graph children '(0) :orientation orientation :center-nodes center
                  :generation-separation generation-separation
                  :within-generation-separation within-separation)))
    (classify (if (> count 4) :larger :small))
    (holds (equal (alexandria:iota count)
                  (formatting-graph-objects (formatting-graph-nodes record))))
    (holds (equal (formatting-sorted-pairs
                   (loop for parent from 0 below count
                         append (loop for child in (aref children parent)
                                      collect (list parent child))))
                  (formatting-edge-objects record)))
    (formatting-check-graph-layout record orientation generation-separation
                                   within-separation :center center)
    (formatting-check-edge-order record orientation generation-separation)
    (let ((depths (formatting-graph-depths children '(0))))
      (loop for generation in (formatting-generations (formatting-graph-nodes record)
                                                      orientation center)
            for depth from 0
            do (dolist (node generation)
                 (holds (= depth (aref depths (graph-node-object node)))))))))

(defproperty formatting.graph.merged-nodes-appear-once
    ((graph (gen-formatting-graph :max-nodes 10)) (shape (gen-member :dag :cyclic))
     (orientation (gen-member :horizontal :vertical))
     (type (gen-member nil :digraph :directed-graph :dag :directed-acyclic-graph :tree))
     (generation-separation (gen-integer-in 1 40))
     (within-separation (gen-integer-in 0 40)))
    (:suite :mcclim.properties.formatting)
  (let* ((children (formatting-graph-children graph shape))
         (roots (formatting-graph-roots children))
         (record (formatting-graph-capture
                  graph children roots :orientation orientation :merge-duplicates t
                  :graph-type type :generation-separation generation-separation
                  :within-generation-separation within-separation)))
    (classify (list shape (if (rest roots) :several-roots :one-root)))
    (holds (equal (alexandria:iota (length children))
                  (formatting-graph-objects (formatting-graph-nodes record))))
    (holds (equal (formatting-sorted-pairs
                   (loop for parent from 0 below (length children)
                         append (loop for child in (aref children parent)
                                      collect (list parent child))))
                  (formatting-edge-objects record)))
    (formatting-check-graph-layout record orientation generation-separation
                                   within-separation)))

(defproperty formatting.graph.unmerged-nodes-appear-once-per-path
    ((graph (gen-formatting-graph :max-nodes 6))
     (orientation (gen-member :horizontal :vertical)))
    (:suite :mcclim.properties.formatting)
  (let* ((children (formatting-graph-children graph :dag))
         (roots (formatting-graph-roots children))
         (record (formatting-graph-capture graph children roots :orientation orientation
                                                                :generation-separation 10
                                                                :within-generation-separation 5))
         (paths '()))
    (labels ((walk (node)
               (push node paths)
               (mapc #'walk (aref children node))))
      (mapc #'walk roots))
    (classify (if (> (length paths) (length children)) :shared :tree))
    (holds (equal (sort (copy-list paths) #'<)
                  (formatting-graph-objects (formatting-graph-nodes record))))
    (holds (= (- (length paths) (length roots))
              (length (formatting-graph-edges record))))
    (formatting-check-graph-layout record orientation 10 5)
    (formatting-check-edge-order record orientation 10)))

(defproperty formatting.graph.maximized-generations-follow-all-parents
    ((graph (gen-formatting-graph :max-nodes 10))
     (orientation (gen-member :horizontal :vertical)))
    (:suite :mcclim.properties.formatting)
  (let* ((children (formatting-graph-children graph :dag))
         (roots (formatting-graph-roots children))
         (record (formatting-graph-capture
                  graph children roots :orientation orientation :merge-duplicates t
                  :maximize-generations t :generation-separation 10
                  :within-generation-separation 5)))
    (holds (equal (alexandria:iota (length children))
                  (formatting-graph-objects (formatting-graph-nodes record))))
    (formatting-check-graph-layout record orientation 10 5)
    (formatting-check-edge-order record orientation 10)))

(defproperty formatting.graph.maximized-cycles-stay-apart
    ((graph (gen-formatting-graph :max-nodes 6))
     (orientation (gen-member :horizontal :vertical)))
    (:suite :mcclim.properties.formatting)
  (let* ((children (formatting-graph-children graph :cyclic))
         (depths (formatting-graph-depths children '(0)))
         (record (formatting-graph-capture
                  graph children '(0) :orientation orientation :merge-duplicates t
                  :maximize-generations t :generation-separation 10
                  :within-generation-separation 5)))
    (holds (equal (loop for depth across depths
                        for node from 0
                        when depth
                          collect node)
                  (formatting-graph-objects (formatting-graph-nodes record))))
    (formatting-check-graph-layout record orientation 10 5)))

(defproperty formatting.graph.roots-may-be-inferiors
    ((graph (gen-formatting-graph :max-nodes 6)) (reverse (gen-boolean)))
    (:suite :mcclim.properties.formatting)
  (let* ((children (formatting-graph-children graph :dag))
         (nodes (alexandria:iota (length children)))
         (record (formatting-graph-capture graph children
                                           (if reverse (reverse nodes) nodes)
                                           :merge-duplicates t :generation-separation 10
                                           :within-generation-separation 5)))
    (holds (equal nodes (formatting-graph-objects (formatting-graph-nodes record))))
    (formatting-check-disjoint (formatting-graph-nodes record))))

(defproperty formatting.graph.maximized-roots-may-be-inferiors
    ((graph (gen-formatting-graph :max-nodes 6)))
    (:suite :mcclim.properties.formatting)
  (let* ((children (formatting-graph-children graph :dag))
         (nodes (alexandria:iota (length children)))
         (record (formatting-graph-capture graph children (reverse nodes)
                                           :merge-duplicates t :maximize-generations t
                                           :generation-separation 10
                                           :within-generation-separation 5)))
    (holds (equal nodes (formatting-graph-objects (formatting-graph-nodes record))))
    (formatting-check-disjoint (formatting-graph-nodes record))
    (formatting-check-edge-order record :horizontal 10)))

(defproperty formatting.graph.cutoff-omits-deeper-nodes
    ((graph (gen-formatting-graph :max-nodes 10)) (cutoff (gen-integer-in 1 6))
     (merge (gen-boolean)))
    (:suite :mcclim.properties.formatting)
  (let* ((children (formatting-graph-children graph (if merge :dag :tree)))
         (roots (formatting-graph-roots children))
         (depths (formatting-graph-depths children roots))
         (record (formatting-graph-capture graph children roots :merge-duplicates merge
                                                                :cutoff-depth cutoff)))
    (dolist (node (formatting-graph-objects (formatting-graph-nodes record)))
      (holds (< (aref depths node) cutoff)))
    (unless merge
      (holds (= (count-if (lambda (depth) (< depth cutoff)) depths)
                (length (formatting-graph-nodes record)))))))

(defproperty formatting.graph.cutoff-keeps-shallower-nodes
    ((graph (gen-formatting-graph :max-nodes 10)) (cutoff (gen-integer-in 1 6)))
    (:suite :mcclim.properties.formatting)
  (let* ((children (formatting-graph-children graph :dag))
         (roots (formatting-graph-roots children))
         (depths (formatting-graph-depths children roots))
         (record (formatting-graph-capture graph children roots :merge-duplicates t
                                                                :cutoff-depth cutoff)))
    (holds (equal (loop for depth across depths
                        for node from 0
                        when (< depth cutoff)
                          collect node)
                  (formatting-graph-objects (formatting-graph-nodes record))))))

(defproperty formatting.graph.starts-at-the-cursor
    ((graph (gen-formatting-graph :max-nodes 6)) (shape (gen-member :tree :cyclic))
     (x (gen-integer-in 0 50)) (y (gen-integer-in 0 50)) (move (gen-boolean))
     (orientation (gen-member :horizontal :vertical)))
    (:suite :mcclim.properties.formatting)
  (let ((children (formatting-graph-children graph shape)))
    (formatting-capture (stream)
      (setf (stream-cursor-position stream) (values x y))
      (let ((record (formatting-draw-graph
                     stream graph children (formatting-graph-roots children)
                     :merge-duplicates (eq shape :cyclic) :orientation orientation
                     :move-cursor move)))
        (holds (formatting-close-p x (formatting-left record)))
        (holds (formatting-close-p y (formatting-top record)))
        (multiple-value-bind (cursor-x cursor-y) (stream-cursor-position stream)
          (holds (formatting-close-p cursor-x (if move (formatting-right record) x)))
          (holds (formatting-close-p
                  (if move
                      (+ cursor-y (text-style-height (medium-merged-text-style stream) stream))
                      cursor-y)
                  (if move (formatting-bottom record) y))))))))

(defproperty formatting.graph.duplicates-follow-key-and-test
    ((graph (gen-formatting-graph :max-nodes 6)))
    (:suite :mcclim.properties.formatting)
  (let* ((children (formatting-graph-children graph :dag))
         (roots (formatting-graph-roots children))
         (nodes (formatting-graph-nodes
                 (nth-value
                  1 (formatting-capture (stream)
                      (format-graph-from-roots
                       (mapcar #'list roots)
                       (lambda (object stream)
                         (declare (ignore object))
                         (draw-rectangle* stream 0 0 5 5))
                       (lambda (object) (mapcar #'list (aref children (first object))))
                       :stream stream :merge-duplicates t
                       :duplicate-key (lambda (object) (format nil "~D" (first object)))
                       :duplicate-test #'equal))))))
    (holds (equal (alexandria:iota (length children))
                  (sort (loop for node in nodes collect (first (graph-node-object node)))
                        #'<)))))

;;; One root

(defun formatting-describe-graph (record)
  "Class, edges and objects of RECORD and all records in it, in order of output."
  (let ((parts '()))
    (labels ((visit (record)
               (push (list* (type-of record) (formatting-edges record)
                            (typecase record
                              (graph-node-output-record (list (graph-node-object record)))
                              (climi::standard-edge-output-record
                               (list (graph-node-object (climi::from-node record))
                                     (graph-node-object (climi::to-node record))))))
                     parts)
               (when (output-record-p record)
                 (map-over-output-records #'visit record))))
      (visit record))
    (nreverse parts)))

(defproperty formatting.graph.one-root-is-a-list-of-one
    ((graph (gen-formatting-graph :max-nodes 6)) (shape (gen-member :tree :dag :cyclic))
     (orientation (gen-member :horizontal :vertical)) (center (gen-boolean))
     (separation (gen-integer-in 1 40)) (depth (gen-integer-in 1 5)) (move (gen-boolean)))
    (:suite :mcclim.properties.formatting)
  (let ((children (formatting-graph-children graph shape)) (nodes (coerce (rest graph) 'vector)))
    (flet ((parts (function root)
             (multiple-value-bind (output record x y)
                 (formatting-capture (stream)
                   (setf (stream-cursor-position stream) (values 30 20))
                   (let ((record (funcall function root
                                          (lambda (node stream)
                                            (draw-rectangle* stream 0 0
                                                             (second (aref nodes node))
                                                             (third (aref nodes node))))
                                          (lambda (node) (aref children node))
                                          :stream stream :orientation orientation
                                          :center-nodes center :cutoff-depth depth
                                          :merge-duplicates (not (eq shape :tree))
                                          :generation-separation separation
                                          :move-cursor move)))
                     (multiple-value-call #'values record (stream-cursor-position stream))))
               (declare (ignore output))
               (list x y (formatting-describe-graph record)))))
      (let ((expected (parts #'format-graph-from-roots (list 0)))
            (found (parts #'format-graph-from-root 0)))
        (holds (formatting-graph-nodes-p (third found)))
        (holds (equal expected found))))))

(defproperty formatting.graph.one-root-has-key-and-test
    ((graph (gen-formatting-graph :max-nodes 6)))
    (:suite :mcclim.properties.formatting)
  (let ((children (formatting-graph-children graph :dag)))
    (flet ((objects (function root &rest options)
             (loop for node in (formatting-graph-nodes
                                (formatting-capture (stream)
                                  (apply function root
                                         (lambda (object stream)
                                           (declare (ignore object))
                                           (draw-rectangle* stream 0 0 5 5))
                                         (lambda (object)
                                           (mapcar #'list (aref children (first object))))
                                         :stream stream :merge-duplicates t options)))
                   collect (first (graph-node-object node))))
           (name (object) (format nil "~D" (first object))))
      (let ((found (objects #'format-graph-from-root (list 0) :key #'name :test #'equal)))
        (holds (equal (objects #'format-graph-from-roots (list (list 0))
                               :duplicate-key #'name :duplicate-test #'equal)
                      found))
        (holds (= (length found) (length (remove-duplicates found))))))))

(defproperty formatting.graph.objects-need-not-be-stored
    ((graph (gen-formatting-graph :max-nodes 6)) (shape (gen-member :tree :dag :cyclic))
     (orientation (gen-member :horizontal :vertical)) (depth (gen-integer-in 1 5)))
    (:suite :mcclim.properties.formatting)
  (let ((children (formatting-graph-children graph shape)))
    (flet ((parts (store)
             (let ((drawn '()))
               (multiple-value-bind (output record)
                   (formatting-capture (stream)
                     (formatting-draw-graph
                      stream graph children (list 0) :orientation orientation
                      :cutoff-depth depth :merge-duplicates (not (eq shape :tree))
                      :store-objects store
                      :arc-drawer (lambda (stream from to x1 y1 x2 y2 &rest options)
                                    (declare (ignore options))
                                    (push (list from to) drawn)
                                    (draw-line* stream x1 y1 x2 y2))))
                 (declare (ignore output))
                 (values (mapcar (lambda (part) (subseq part 0 2))
                                 (formatting-describe-graph record))
                         drawn
                         (mapcar #'graph-node-object (formatting-graph-nodes record)))))))
      (multiple-value-bind (expected expected-drawn stored) (parts t)
        (multiple-value-bind (found drawn objects) (parts nil)
          (holds (equal expected found))
          (holds (equal expected-drawn drawn))
          (holds (every #'integerp stored))
          (holds (= (length stored) (length objects)))
          (holds (every #'null objects)))))))

;;; Arc drawers

(defproperty formatting.graph.arc-drawer-gets-the-objects
    ((graph (gen-formatting-graph :max-nodes 6)) (shape (gen-member :tree :dag :cyclic))
     (orientation (gen-member :horizontal :vertical)) (depth (gen-integer-in 1 5))
     (store (gen-boolean)))
    (:suite :mcclim.properties.formatting)
  (let* ((children (formatting-graph-children graph shape))
         (arcs '())
         (record (nth-value
                  1 (formatting-capture (stream)
                      (format-graph-from-root
                       (list 0)
                       (lambda (object stream)
                         (declare (ignore object))
                         (draw-rectangle* stream 0 0 5 5))
                       (lambda (object) (mapcar #'list (aref children (first object))))
                       :stream stream :orientation orientation :cutoff-depth depth
                       :merge-duplicates (not (eq shape :tree)) :key #'first
                       :store-objects store
                       :arc-drawer
                       (lambda (stream from to x1 y1 x2 y2)
                         (multiple-value-bind (from-node to-node) (clime:graph-arc-nodes)
                           (holds (eq from (graph-node-object from-node)))
                           (holds (eq to (graph-node-object to-node)))
                           (push (list from-node to-node) arcs))
                         (draw-line* stream x1 y1 x2 y2)))))))
    (let ((edges (formatting-graph-edges record)))
      (holds (= (length edges) (length arcs)))
      (holds (null (set-exclusive-or edges arcs :test #'equal))))))

(defproperty formatting.graph.loops-join-a-node-with-itself
    ((orientation (gen-member :horizontal :vertical)) (depth (gen-integer-in 1 4)))
    (:suite :mcclim.properties.formatting)
  (flet ((shapes (root successor merge)
           (loop for (class edges)
                   in (formatting-describe-graph
                       (nth-value
                        1 (formatting-capture (stream)
                            (format-graph-from-root
                             root (lambda (object stream)
                                    (declare (ignore object))
                                    (draw-rectangle* stream 0 0 30 20))
                             (lambda (object) (list (funcall successor object)))
                             :stream stream :graph-type (if merge :digraph :tree)
                             :arc-drawer #'climi::arrow-arc-drawer :orientation orientation
                             :cutoff-depth depth :merge-duplicates merge))))
                 collect (list class edges))))
    (let ((chain (shapes 0 #'1+ nil)))
      (holds (equal chain (shapes :same #'identity nil)))
      (holds (not (find 'climi::draw-ellipse-output-record chain :key #'first)))
      (when (> depth 1)
        (holds (find 'climi::draw-ellipse-output-record (shapes :same #'identity t)
                     :key #'first))))))

(defun formatting-graph-nodes-p (parts)
  (some (lambda (part) (subtypep (first part) 'graph-node-output-record)) parts))

;;; Bordered output

(defun formatting-border-parts (shape content &rest options)
  "The record of CONTENT inside a border and the record of the whole."
  (let* ((record (formatting-capture (stream)
                   (apply #'climi::invoke-surrounding-output-with-border stream
                          (lambda (stream) (formatting-draw-content stream content))
                          :shape shape options)))
         (border (first (formatting-find-records
                         (lambda (record) (typep record 'climi::bordered-output-record))
                         record))))
    (values (slot-value border 'climi::record) border)))

(defproperty formatting.border.surrounds-the-padded-output
    ((content (frequency (1 (gen-formatting-word)) (1 (gen-formatting-box))))
     (shape (gen-member :rectangle :oval :rounded :ellipse :inset))
     (padding (gen-integer-in 0 20)) (move (gen-boolean)))
    (:suite :mcclim.properties.formatting)
  (classify shape)
  (multiple-value-bind (inner border)
      (formatting-border-parts shape content :padding padding :move-cursor move)
    (destructuring-bind (left top right bottom) (formatting-edges inner)
      (destructuring-bind (outer-left outer-top outer-right outer-bottom)
          (formatting-edges border)
        (holds (<= outer-left (- left padding)))
        (holds (<= outer-top (- top padding)))
        (holds (>= outer-right (+ right padding)))
        (holds (>= outer-bottom (+ bottom padding)))
        (when (eq shape :rectangle)
          (holds (formatting-close-p outer-left (- left padding 1)))
          (holds (formatting-close-p outer-top (- top padding 1)))
          (holds (formatting-close-p outer-right (+ right padding 1)))
          (holds (formatting-close-p outer-bottom (+ bottom padding 1))))))))

(defproperty formatting.border.shadow-falls-to-the-lower-right
    ((content (frequency (1 (gen-formatting-word)) (1 (gen-formatting-box)))))
    (:suite :mcclim.properties.formatting)
  (multiple-value-bind (inner border) (formatting-border-parts :drop-shadow content)
    (holds (region-contains-region-p (bounding-rectangle border)
                                     (bounding-rectangle inner)))
    (holds (> (formatting-right border) (formatting-right inner)))
    (holds (> (formatting-bottom border) (formatting-bottom inner)))))

(defun formatting-line-records (record)
  (formatting-find-records (lambda (record) (typep record 'climi::draw-line-output-record))
                           record))

(defproperty formatting.border.underline-ignores-graphics
    ((box (gen-formatting-box)))
    (:suite :mcclim.properties.formatting)
  (holds (null (formatting-line-records
                (nth-value 1 (formatting-border-parts :underline box))))))

(defproperty formatting.border.underline-follows-the-baseline
    ((word (gen-formatting-word)))
    (:suite :mcclim.properties.formatting)
  (multiple-value-bind (inner border) (formatting-border-parts :underline word)
    (let ((baseline (+ (formatting-top inner)
                       (nth-value 1 (formatting-capture (stream)
                                      (text-style-ascent (medium-text-style stream)
                                                         stream)))))
          (lines (formatting-line-records border)))
      (holds (= 1 (length lines)))
      (holds (<= (formatting-top (first lines)) (+ baseline 1)))
      (holds (>= (formatting-bottom (first lines)) (- baseline 1))))))

(defproperty formatting.border.highlighting-keeps-the-bounds
    ((content (frequency (1 (gen-formatting-word)) (1 (gen-formatting-box))))
     (shape (gen-member :rectangle :oval :rounded :ellipse :drop-shadow))
     (dx (gen-integer-in 0 99)) (dy (gen-integer-in 0 99)))
    (:suite :mcclim.properties.formatting)
  (classify (if (= dx dy 0) :at-a-pixel :between-pixels))
  (multiple-value-bind (inner border)
      (formatting-border-parts shape content :highlight-background +red+)
    (multiple-value-bind (x y) (output-record-position border)
      (setf (output-record-position border)
            (values (+ x (/ dx 100)) (+ y (/ dy 100)))))
    (let ((inner-edges (formatting-edges inner))
          (outer-edges (formatting-edges border)))
      (dolist (state '(:highlight :unhighlight))
        (highlight-output-record border (climi::border-stream border) state)
        (holds (every #'formatting-close-p inner-edges (formatting-edges inner)))
        (holds (every #'formatting-close-p outer-edges (formatting-edges border)))))))
