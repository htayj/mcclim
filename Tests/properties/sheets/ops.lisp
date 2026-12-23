(cl:in-package #:clim-properties)

;;; Operations are lists (kind argument...). Sheet arguments are integers taken
;;; modulo the number of sheets, so every subsequence of a list is valid.
;;; Coordinates of sheets are even and pointer positions odd, so a pointer is
;;; never on an edge.

(defun sheets-operations-p (value)
  (and (listp value)
       (every (lambda (operation)
                (and (consp operation)
                     (keywordp (first operation))
                     (every (lambda (argument)
                              (typep argument '(or integer symbol
                                                (cons (cons integer (cons integer null))))))
                            (rest operation))))
              value)))

(defun gen-sheets-even (low high)
  (generator (map (lambda (half) (* 2 half)) (gen-integer-in low high))))

(defun gen-sheets-odd (low high)
  (generator (map (lambda (half) (1+ (* 2 half))) (gen-integer-in low high))))

(defun gen-sheets-kind ()
  (generator (frequency (3 (gen-member :multi)) (2 (gen-member :top)) (2 (gen-member :child))
                        (2 (gen-member :leaf)) (1 (gen-member :single)))))

(define-generator gen-sheets-structure-operation ()
    (lambda (value) (sheets-operations-p (list value)))
  (frequency
   (6 (tuple :make (gen-sheets-kind) (gen-natural)))
   (3 (tuple :adopt (gen-natural) (gen-natural)))
   (3 (tuple :disown (gen-natural) (gen-natural) (gen-boolean)))
   (2 (tuple :disown-from-parent (gen-natural)))
   (2 (tuple :enable (gen-natural)))
   (2 (tuple :disable (gen-natural)))
   (1 (tuple :raise (gen-natural)))
   (1 (tuple :bury (gen-natural)))
   (1 (tuple :reorder (gen-natural) (gen-natural) (gen-member :permute :omit :foreign)))
   (1 (tuple :move (gen-natural) (gen-sheets-even -10 20) (gen-sheets-even -10 20)))
   (1 (tuple :resize (gen-natural) (gen-sheets-even 1 25) (gen-sheets-even 1 25)))
   (1 (tuple :move-and-resize (gen-natural) (gen-sheets-even -10 20) (gen-sheets-even -10 20)
             (gen-sheets-even 1 25) (gen-sheets-even 1 25)))
   (1 (tuple :set-transformation (gen-natural)
             (gen-sheets-even -10 20) (gen-sheets-even -10 20)))
   (1 (tuple :set-region (gen-natural) (gen-sheets-even -10 10) (gen-sheets-even -10 10)
             (gen-sheets-even 1 25) (gen-sheets-even 1 25)))))

(define-generator gen-sheets-query ()
    (lambda (value) (sheets-operations-p (list value)))
  (tuple :query (gen-natural) (gen-integer-in -25 50) (gen-integer-in -25 50)
         (gen-sheets-odd 0 12) (gen-sheets-odd 0 12)))

(define-generator gen-sheets-input-operation ()
    (lambda (value) (sheets-operations-p (list value)))
  (frequency
   (6 (tuple :motion (gen-sheets-odd 0 35) (gen-sheets-odd 0 35)))
   (4 (tuple :motion-into (gen-natural)))
   (2 (tuple :press))
   (2 (tuple :release))
   (1 (tuple :key (gen-natural)))
   (1 (tuple :focus (gen-natural)))))

(define-generator gen-sheets-structure () #'sheets-operations-p
  (list (gen-sheets-structure-operation)))

(define-generator gen-sheets-structure-and-queries () #'sheets-operations-p
  (list (frequency (4 (gen-sheets-structure-operation)) (1 (gen-sheets-query)))))

(define-generator gen-sheets-session () #'sheets-operations-p
  (list (frequency (4 (gen-sheets-structure-operation))
                   (1 (tuple :disable (gen-natural)))
                   (5 (gen-sheets-input-operation)))))

;;; Performing an operation on the sheets and on the model

(defgeneric sheets-perform (kind world &rest arguments))

(defun sheets-perform-operation (world operation)
  (apply #'sheets-perform (first operation) world (rest operation)))

(defun sheets-attempt (violated function)
  "Call FUNCTION, which must signal one of the conditions VIOLATED, or none if
there are none. Return true if it returned."
  (let ((condition (handler-case (progn (funcall function) nil)
                     (error (condition) condition))))
    (if violated
        (holds (some (lambda (type) (typep condition type)) violated)
               "expected one of ~S, got ~A" violated condition)
        (holds (null condition) "signalled ~A" condition))
    (null condition)))

(defun sheets-adopt-violations (parent child)
  (append
   (when (sheets-node-parent child)
     '(climi::sheet-already-has-parent))
   (when (member child (sheets-path parent))
     '(climi::sheet-is-ancestor))
   (case (sheets-node-kind parent)
     (:leaf '(error))
     (:single (when (sheets-node-children parent)
                '(climi::sheet-supports-only-one-child))))))

(defun sheets-refresh-geometry (node)
  "Do what a layout does after it adopts a sheet. SHEETS.MIRRORS.GRAFTED-GEOMETRY
and SHEETS.GEOMETRY.REPARENTED-NATIVE-POSITION test what happens without this."
  (climi::invalidate-cached-transformations (sheets-node-sheet node))
  (climi::invalidate-cached-regions (sheets-node-sheet node))
  (dolist (node (sheets-subtree node))
    (when (sheets-mirrored-p node)
      (climi::update-mirror-geometry (sheets-node-sheet node)))))

(defun sheets-adopt (world parent child)
  "Unmirrored children of a graft are left out, since no port supports them. So
is adoption by the present parent: see SHEETS.GENEALOGY.ADOPT-TWICE."
  (declare (ignore world))
  (unless (or (and (eq (sheets-node-kind parent) :graft) (not (sheets-mirrored-p child)))
              (and (eq parent (sheets-node-parent child))
                   (not (eq (sheets-node-kind parent) :single))))
    (when (sheets-attempt (sheets-adopt-violations parent child)
                          (lambda ()
                            (sheet-adopt-child (sheets-node-sheet parent)
                                               (sheets-node-sheet child))))
      (sheets-model-adopt parent child)
      (when (sheets-live-p child)
        (sheets-refresh-geometry child)))))

(defmethod sheets-perform ((kind (eql :make)) world &rest arguments)
  "The first sheet of a world is a top-level sheet."
  (destructuring-bind (kind parent) arguments
    (when (null (sheets-world-nodes world))
      (setf kind :top))
    (when (< (length (sheets-world-nodes world)) *sheets-population*)
      (let ((parent (if (eq kind :top)
                        (sheets-world-graft world)
                        (or (sheets-child-node world parent) (sheets-world-graft world))))
            (offset (* 4 (length (sheets-world-nodes world)))))
        (sheets-adopt world parent
                      (sheets-make-node world kind :dx (mod offset 14) :dy (mod offset 10)))))))

(defmethod sheets-perform ((kind (eql :adopt)) world &rest arguments)
  (let ((parent (sheets-any-node world (first arguments)))
        (child (sheets-child-node world (second arguments))))
    (when child
      (sheets-adopt world parent child))))

(defun sheets-disown (parent child &optional (errorp t))
  (when (sheets-attempt (unless (eq parent (sheets-node-parent child))
                          (if (eq (sheets-node-kind parent) :leaf)
                              '(error)
                              '(climi::sheet-is-not-child)))
                        (lambda ()
                          (sheet-disown-child (sheets-node-sheet parent)
                                              (sheets-node-sheet child)
                                              :errorp errorp)))
    (sheets-model-disown parent child)))

(defmethod sheets-perform ((kind (eql :disown)) world &rest arguments)
  "Disowning a stranger with ERRORP false is left to
SHEETS.GENEALOGY.DISOWN-STRANGER."
  (destructuring-bind (parent child errorp) arguments
    (let ((parent (sheets-any-node world parent))
          (child (sheets-child-node world child)))
      (when (and child (or errorp (eq parent (sheets-node-parent child))))
        (sheets-disown parent child errorp)))))

(defmethod sheets-perform ((kind (eql :disown-from-parent)) world &rest arguments)
  (let ((child (sheets-child-node world (first arguments))))
    (when (and child (sheets-node-parent child))
      (sheets-disown (sheets-node-parent child) child))))

(defun sheets-set-enabled (node enabled)
  "Mirrored sheets are left alone until they are grafted: see
SHEETS.MIRRORS.ENABLE-UNGRAFTED."
  (when (and node (or (sheets-live-p node) (not (sheets-mirrored-p node))))
    (sheets-attempt '() (lambda ()
                          (setf (sheet-enabled-p (sheets-node-sheet node)) enabled)))
    (sheets-model-enable node enabled)))

(defmethod sheets-perform ((kind (eql :enable)) world &rest arguments)
  (sheets-set-enabled (sheets-child-node world (first arguments)) t))

(defmethod sheets-perform ((kind (eql :disable)) world &rest arguments)
  (sheets-set-enabled (sheets-child-node world (first arguments)) nil))

(defun sheets-restack (node function reorder)
  (when node
    (sheets-attempt '() (lambda () (funcall function (sheets-node-sheet node))))
    (let ((parent (sheets-node-parent node)))
      (when parent
        (setf (sheets-node-children parent)
              (funcall reorder (remove node (sheets-node-children parent))))))))

(defmethod sheets-perform ((kind (eql :raise)) world &rest arguments)
  (let ((node (sheets-child-node world (first arguments))))
    (sheets-restack node #'raise-sheet (lambda (others) (cons node others)))))

(defmethod sheets-perform ((kind (eql :bury)) world &rest arguments)
  (let ((node (sheets-child-node world (first arguments))))
    (sheets-restack node #'bury-sheet (lambda (others) (append others (list node))))))

(defun sheets-permute (list index)
  "The permutation of LIST that INDEX selects in the factorial number system."
  (if (null list)
      '()
      (multiple-value-bind (quotient remainder) (floor index (length list))
        (let ((element (nth remainder list)))
          (cons element (sheets-permute (remove element list :count 1) quotient))))))

(defmethod sheets-perform ((kind (eql :reorder)) world &rest arguments)
  "Only for parents of several children: see SHEETS.GENEALOGY.REORDER-ONLY-CHILD."
  (destructuring-bind (parent index how) arguments
    (let* ((parent (sheets-any-node world parent))
           (children (sheets-node-children parent))
           (permuted (sheets-permute children index))
           (stranger (find-if-not (lambda (node) (member node children))
                                  (sheets-world-nodes world))))
      (multiple-value-bind (ordering violated)
          (cond ((and (eq how :omit) children)
                 (values (rest permuted) '(climi::sheet-ordering-underspecified)))
                ((and (eq how :foreign) stranger)
                 (values (append permuted (list stranger)) '(climi::sheet-is-not-child)))
                (t (values permuted '())))
        (unless (member (sheets-node-kind parent) '(:leaf :single))
          (when (sheets-attempt violated
                                (lambda ()
                                  (reorder-sheets (sheets-node-sheet parent)
                                                  (mapcar #'sheets-node-sheet ordering))))
            (setf (sheets-node-children parent) ordering)))))))

(defmethod sheets-perform ((kind (eql :move)) world &rest arguments)
  (destructuring-bind (index x y) arguments
    (let ((node (sheets-child-node world index)))
      (when node
        (sheets-attempt '() (lambda () (move-sheet (sheets-node-sheet node) x y)))
        (sheets-model-move node x y)))))

(defmethod sheets-perform ((kind (eql :resize)) world &rest arguments)
  "Only for grafted sheets: see SHEETS.GEOMETRY.RESIZE-UNGRAFTED."
  (destructuring-bind (index width height) arguments
    (let ((node (sheets-child-node world index)))
      (when (and node (sheets-live-p node))
        (sheets-attempt '() (lambda ()
                              (resize-sheet (sheets-node-sheet node) width height)))
        (sheets-model-resize node width height)))))

(defmethod sheets-perform ((kind (eql :move-and-resize)) world &rest arguments)
  (destructuring-bind (index x y width height) arguments
    (let ((node (sheets-child-node world index)))
      (when node
        (sheets-attempt '() (lambda ()
                              (move-and-resize-sheet (sheets-node-sheet node)
                                                     x y width height)))
        (setf (sheets-node-region node) (list 0 0 width height))
        (sheets-model-move node x y)))))

(defmethod sheets-perform ((kind (eql :set-transformation)) world &rest arguments)
  (destructuring-bind (index dx dy) arguments
    (let ((node (sheets-child-node world index)))
      (when node
        (sheets-attempt '() (lambda ()
                              (setf (sheet-transformation (sheets-node-sheet node))
                                    (make-translation-transformation dx dy))))
        (setf (sheets-node-dx node) dx
              (sheets-node-dy node) dy)))))

(defmethod sheets-perform ((kind (eql :set-region)) world &rest arguments)
  (destructuring-bind (index x y width height) arguments
    (let ((node (sheets-child-node world index))
          (region (list x y (+ x width) (+ y height))))
      (when node
        (sheets-attempt '() (lambda ()
                              (setf (sheet-region (sheets-node-sheet node))
                                    (apply #'make-bounding-rectangle region))))
        (setf (sheets-node-region node) region)))))
