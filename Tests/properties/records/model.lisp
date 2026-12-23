(cl:in-package #:clim-properties)

;;; A forest is one parentless compound record and the tree of nodes that says
;;; what it should hold.

(defstruct (records-node (:copier nil))
  (class (error "required") :read-only t)
  (record (error "required") :read-only t)
  (rectangle nil)
  (children '())
  (parent nil))

(defmethod print-object ((node records-node) stream)
  (print-unreadable-object (node stream)
    (format stream "~A ~S ~D children" (records-node-class node)
            (records-extent node) (length (records-node-children node)))))

(defparameter *records-classes*
  '(:sequence standard-sequence-output-record :tree standard-tree-output-record))

(defun records-compound-p (node)
  (not (eq (records-node-class node) :leaf)))

(defun records-nodes (node)
  "NODE and its descendants, parents before children."
  (cons node (alexandria:mappend #'records-nodes (records-node-children node))))

(defun records-compounds (node)
  (remove-if-not #'records-compound-p (records-nodes node)))

(defun records-pick (index nodes)
  (nth (mod index (length nodes)) nodes))

(defun records-ancestor-p (ancestor node)
  "True also if both are the same node."
  (loop for current = node then (records-node-parent current)
        while current
        thereis (eq current ancestor)))

;;; Rectangles are lists of edges

(defun records-edges (record)
  (multiple-value-list (bounding-rectangle* record)))

(defun records-empty-edges-p (edges)
  (destructuring-bind (x1 y1 x2 y2) edges
    (and (= x1 x2) (= y1 y2))))

(defun records-same-edges-p (a b)
  (every #'= a b))

(defun records-shift-edges (edges dx dy)
  (mapcar #'+ edges (list dx dy dx dy)))

(defun records-extent (node)
  "The union of the nonempty rectangles below NODE, or NIL if there are none."
  (if (records-compound-p node)
      (let ((extents (remove nil (mapcar #'records-extent (records-node-children node)))))
        (when extents
          (list (reduce #'min extents :key #'first) (reduce #'min extents :key #'second)
                (reduce #'max extents :key #'third) (reduce #'max extents :key #'fourth))))
      (let ((rectangle (records-node-rectangle node)))
        (unless (records-empty-edges-p rectangle)
          rectangle))))

;;; Building and changing a forest

(defmacro with-records-stream ((stream) &body body)
  `(with-raster-image (,stream :width 1 :height 1)
     ,@body))

(defun records-make-leaf (stream x1 y1 x2 y2)
  "The record of one drawing operation, without a parent."
  (let* ((container (with-output-to-output-record (stream)
                      (medium-draw-rectangle* stream x1 y1 x2 y2 t)))
         (leaf (elt (output-record-children container) 0)))
    (delete-output-record leaf container)
    leaf))

(defun records-make-compound (class)
  (make-records-node :class class :record (make-instance (getf *records-classes* class))))

(defun records-attach (child parent)
  (add-output-record (records-node-record child) (records-node-record parent))
  (setf (records-node-parent child) parent)
  (alexandria:appendf (records-node-children parent) (list child)))

(defun records-detach (child)
  (let ((parent (records-node-parent child)))
    (delete-output-record (records-node-record child) (records-node-record parent))
    (setf (records-node-parent child) nil)
    (alexandria:deletef (records-node-children parent) child)))

(defun records-shift-model (node dx dy)
  (dolist (node (records-nodes node))
    (unless (records-compound-p node)
      (setf (records-node-rectangle node)
            (records-shift-edges (records-node-rectangle node) dx dy)))))

(defun records-move (node dx dy)
  (let ((record (records-node-record node)))
    (multiple-value-bind (x y) (output-record-position record)
      (setf (output-record-position record) (values (+ x dx) (+ y dy)))))
  (records-shift-model node dx dy))

(defun records-apply (operation root stream class)
  "Apply OPERATION to the records and to the model. CLASS, if true, replaces the
class of every compound record. Operations on records that are not there do
nothing. :PRUNE deletes a record and the ancestors it would leave empty."
  (let ((nodes (records-nodes root))
        (compounds (records-compounds root)))
    (ecase (first operation)
      (:add
       (destructuring-bind (parent x y width height) (rest operation)
         (let ((edges (list x y (+ x width) (+ y height))))
           (records-attach (make-records-node
                            :class :leaf :rectangle edges
                            :record (apply #'records-make-leaf stream edges))
                           (records-pick parent compounds)))))
      (:add-compound
       (destructuring-bind (parent own-class) (rest operation)
         (records-attach (records-make-compound (or class own-class))
                         (records-pick parent compounds))))
      (:add-group
       (destructuring-bind (parent own-class &rest leaf) (rest operation)
         (let ((group (records-make-compound (or class own-class))))
           (records-apply (list* :add 0 leaf) group stream class)
           (records-attach group (records-pick parent compounds)))))
      (:delete
       (when (rest nodes)
         (records-detach (records-pick (second operation) (rest nodes)))))
      (:prune
       (when (rest nodes)
         (loop for node = (records-pick (second operation) (rest nodes)) then parent
               for parent = (records-node-parent node)
               while (and (records-node-parent parent)
                          (null (rest (records-node-children parent))))
               finally (records-detach node))))
      (:move
       (destructuring-bind (index dx dy) (rest operation)
         (records-move (records-pick index nodes) dx dy)))
      (:clear
       (let ((node (records-pick (second operation) compounds)))
         (clear-output-record (records-node-record node))
         (dolist (child (records-node-children node))
           (setf (records-node-parent child) nil))
         (setf (records-node-children node) '())))
      (:reparent
       (when (rest nodes)
         (let ((node (records-pick (second operation) (rest nodes)))
               (parent (records-pick (third operation) compounds)))
           (unless (records-ancestor-p node parent)
             (records-detach node)
             (records-attach node parent))))))))

(defun records-build (operations stream class)
  (let ((root (records-make-compound (or class :sequence))))
    (dolist (operation operations root)
      (records-apply operation root stream class))))

(defmacro do-records-forests ((root stream operations &key (classes ''(:sequence :tree nil)))
                              &body body)
  "Run BODY for a forest of sequence records, one of tree records and one with the
classes that OPERATIONS name."
  (alexandria:with-gensyms (class)
    `(with-records-stream (,stream)
       (dolist (,class ,classes)
         (let ((,root (records-build ,operations ,stream ,class)))
           ,@body)))))

;;; Observations

(defun records-node-records (nodes)
  (mapcar #'records-node-record nodes))

(defun records-snapshot (root)
  "What the output record protocol says about every record below ROOT."
  (loop for node in (records-nodes root)
        for record = (records-node-record node)
        collect (list record (output-record-parent record) (records-edges record)
                      (records-inserted-children record))))

(defun records-inserted-children (record)
  "The children of RECORD in the order in which it maps over them."
  (let ((children '()))
    (map-over-output-records (lambda (child) (push child children)) record)
    (nreverse children)))

;;; Generators

(defun records-operation-p (value)
  (flet ((naturals-p (&rest values)
           (every (lambda (value) (typep value '(integer 0))) values)))
    (and (consp value)
         (destructuring-bind (kind &rest arguments) value
           (case kind
             (:add (and (= (length arguments) 5) (every #'integerp arguments)
                        (naturals-p (first arguments) (fourth arguments) (fifth arguments))))
             (:add-compound (and (naturals-p (first arguments))
                                 (member (second arguments) '(:sequence :tree))))
             (:add-group (and (= (length arguments) 6)
                              (member (second arguments) '(:sequence :tree))
                              (records-operation-p
                               (list* :add (first arguments) (cddr arguments)))))
             ((:delete :clear :prune) (naturals-p (first arguments)))
             (:move (and (naturals-p (first arguments)) (every #'integerp arguments)))
             (:reparent (apply #'naturals-p arguments)))))))

(defun gen-records-coordinate ()
  (gen-integer-in -16 16))

(defun gen-records-index ()
  (gen-integer-in 0 60))

(define-generator gen-records-operation (&key (smallest 1)) #'records-operation-p
  (frequency
   (8 (tuple :add (gen-records-index) (gen-records-coordinate) (gen-records-coordinate)
             (gen-integer-in smallest 12) (gen-integer-in smallest 12)))
   (3 (tuple :add-compound (gen-records-index) (gen-member :sequence :tree)))
   (2 (tuple :delete (gen-records-index)))
   (3 (tuple :move (gen-records-index) (gen-records-coordinate) (gen-records-coordinate)))
   (1 (tuple :clear (gen-records-index)))
   (1 (tuple :reparent (gen-records-index) (gen-records-index)))))

(define-generator gen-records-operations (&key (smallest 1))
    (lambda (value) (every #'records-operation-p value))
  (list (gen-records-operation :smallest smallest)))

(define-generator gen-records-dense-operations ()
    (lambda (value) (every #'records-operation-p value))
  (list (frequency
         (6 (tuple :add (gen-records-index)
                   (gen-records-coordinate) (gen-records-coordinate)
                   (gen-integer-in 1 12) (gen-integer-in 1 12)))
         (4 (tuple :add-group (gen-records-index) (gen-member :sequence :tree)
                   (gen-records-coordinate) (gen-records-coordinate)
                   (gen-integer-in 1 12) (gen-integer-in 1 12)))
         (3 (tuple :prune (gen-records-index)))
         (3 (tuple :move (gen-records-index)
                   (gen-records-coordinate) (gen-records-coordinate))))))
