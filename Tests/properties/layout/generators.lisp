(cl:in-package #:clim-properties)

;;; Pane trees
;;;
;;;   (:leaf min-width width max-width min-height height max-height)
;;;   (:hbox spacing align-x align-y content...), also :vbox :hrack :vrack
;;;   (:table x-spacing y-spacing align-x align-y (pane...)...), also :grid
;;;   (:spacing thickness align-x align-y pane), also :border :outlined
;;;   (:restraining pane)
;;;   (:bboard width height pane...)
;;;   (:scroller width height pane)
;;;
;;; A maximum may be :FILL. Box contents are panes, (:gap n), (:fill),
;;; (:stretch pane), (:fixed n pane) or (:share fraction pane).

(defun layout-size-p (value)
  (typep value '(integer 0)))

(defun layout-range-p (min preferred max)
  (and (layout-size-p min) (layout-size-p preferred) (<= min preferred)
       (or (eq max :fill) (and (layout-size-p max) (<= preferred max)))))

(defun layout-align-p (align-x align-y)
  (and (member align-x '(:left :center :right))
       (member align-y '(:top :center :bottom))))

(defun layout-content-p (content)
  (case (first content)
    (:gap (and (layout-size-p (second content)) (null (cddr content))))
    (:fill (null (rest content)))
    (:stretch (layout-pane-p (second content)))
    (:fixed (and (typep (second content) '(integer 1)) (layout-pane-p (third content))))
    (:share (and (typep (second content) '(rational (0) (1)))
                 (layout-pane-p (third content))))
    (t (layout-pane-p content))))

(defun layout-pane-p (value)
  (and (consp value)
       (destructuring-bind (kind &rest arguments) value
         (case kind
           (:leaf (and (= (length arguments) 6)
                       (apply #'layout-range-p (subseq arguments 0 3))
                       (apply #'layout-range-p (subseq arguments 3))))
           ((:hbox :vbox :hrack :vrack)
            (destructuring-bind (spacing align-x align-y &rest contents) arguments
              (and (layout-size-p spacing) (layout-align-p align-x align-y)
                   contents (every #'layout-content-p contents))))
           ((:table :grid)
            (destructuring-bind (x-spacing y-spacing align-x align-y &rest rows) arguments
              (and (layout-size-p x-spacing) (layout-size-p y-spacing)
                   (layout-align-p align-x align-y)
                   rows (every #'consp rows)
                   (every (lambda (row) (every #'layout-pane-p row)) rows))))
           ((:spacing :border :outlined)
            (destructuring-bind (thickness align-x align-y child) arguments
              (and (layout-size-p thickness) (layout-align-p align-x align-y)
                   (layout-pane-p child))))
           (:restraining (and (null (rest arguments)) (layout-pane-p (first arguments))))
           (:bboard (and (layout-size-p (first arguments)) (layout-size-p (second arguments))
                         (every #'layout-pane-p (cddr arguments))))
           (:scroller (and (layout-size-p (first arguments)) (layout-size-p (second arguments))
                           (layout-pane-p (third arguments))
                           (null (cdddr arguments))))))
       t))

(define-generator gen-layout-range ()
    (lambda (value) (apply #'layout-range-p value))
  (map (lambda (min shrinkable stretchable fill)
         (list min (+ min shrinkable)
               (if fill :fill (+ min shrinkable stretchable))))
       (gen-natural) (gen-natural) (gen-natural) (gen-boolean)))

(define-generator gen-layout-leaf () #'layout-pane-p
  (map (lambda (horizontal vertical) `(:leaf ,@horizontal ,@vertical))
       (gen-layout-range) (gen-layout-range)))

(defun gen-layout-align-x ()
  (gen-member :left :center :right))

(defun gen-layout-align-y ()
  (gen-member :top :center :bottom))

(defun gen-layout-nonempty (make-element &key (max-more 3))
  (generator (map #'cons (funcall make-element)
                  (list (funcall make-element) :max-length max-more))))

(define-generator gen-layout-content (&key (pane #'gen-layout-leaf)
                                           (kinds '(:pane :gap :fill)))
    #'layout-content-p
  (chain ((kind (apply #'gen-member kinds)))
    (ecase kind
      (:pane (funcall pane))
      (:gap (generator (tuple :gap (gen-natural))))
      (:fill (generator (tuple :fill)))
      (:stretch (generator (tuple :stretch (funcall pane))))
      (:fixed (generator (map (lambda (size pane) (list :fixed (1+ size) pane))
                              (gen-natural) (funcall pane))))
      (:share (generator (tuple :share (gen-member 1/2 1/3 1/4 2/3) (funcall pane)))))))

(define-generator gen-layout-box (&key (kinds '(:hbox :vbox :hrack :vrack))
                                       (pane #'gen-layout-leaf)
                                       (contents '(:pane)))
    #'layout-pane-p
  (map (lambda (kind spacing align-x align-y contents)
         `(,kind ,spacing ,align-x ,align-y ,@contents))
       (apply #'gen-member kinds) (gen-integer-in 0 6)
       (gen-layout-align-x) (gen-layout-align-y)
       (gen-layout-nonempty
        (lambda () (gen-layout-content :pane pane :kinds contents)))))

(define-generator gen-layout-table (&key (kind :table) (pane #'gen-layout-leaf)
                                         (max-spacing 6))
    #'layout-pane-p
  (map (lambda (x-spacing y-spacing align-x align-y rows)
         `(,kind ,x-spacing ,y-spacing ,align-x ,align-y ,@rows))
       (gen-integer-in 0 max-spacing) (gen-integer-in 0 max-spacing)
       (gen-layout-align-x) (gen-layout-align-y)
       (gen-layout-nonempty (lambda () (gen-layout-nonempty pane :max-more 2))
                            :max-more 2)))

(define-generator gen-layout-wrapper (&key (kinds '(:spacing :border :outlined))
                                           (pane #'gen-layout-leaf))
    #'layout-pane-p
  (map (lambda (kind thickness align-x align-y child)
         (list kind thickness align-x align-y child))
       (apply #'gen-member kinds) (gen-integer-in 0 6)
       (gen-layout-align-x) (gen-layout-align-y) (funcall pane)))

(define-generator gen-layout-scroller (&key (pane #'gen-layout-leaf) (min-size 0))
    #'layout-pane-p
  (map (lambda (width height child) (list :scroller width height child))
       (gen-integer-in min-size 200) (gen-integer-in min-size 200) (funcall pane)))

(defparameter *layout-sound-kinds* '(:leaf :box :wrapper :restraining :bboard))

(define-generator gen-layout-tree (&key (depth 3) (kinds *layout-sound-kinds*)
                                        (contents '(:pane :pane :share)))
    #'layout-pane-p
  (if (zerop depth)
      (gen-layout-leaf)
      (generator
       (chain ((kind (apply #'gen-member kinds)))
        (flet ((child ()
                 (gen-layout-tree :depth (1- depth) :kinds kinds :contents contents)))
          (ecase kind
            (:leaf (gen-layout-leaf))
            (:box (gen-layout-box :pane #'child :contents contents))
            (:table (gen-layout-table :pane #'child))
            (:grid (gen-layout-table :kind :grid :pane #'child))
            (:wrapper (gen-layout-wrapper :pane #'child))
            (:restraining (generator (tuple :restraining (child))))
            (:bboard (generator (tuple :bboard (gen-natural) (gen-natural) (child))))
            (:scroller (gen-layout-scroller :pane #'child))))))))

(define-generator gen-layout-fraction () (lambda (value) (typep value '(rational 0 1)))
  (map (lambda (numerator) (/ numerator 8)) (gen-integer-in 0 8)))

;;; Building panes

(defvar *layout-allocations* 0)
(defvar *layout-compositions* 0)

(defclass layout-node ()
  ((descriptor :initarg :descriptor :reader layout-node-descriptor)
   (parts :initarg :parts :initform '() :reader layout-node-parts))
  (:documentation "Mixed into every pane under test. PARTS holds
(content-descriptor . pane or NIL) in the order of the contents."))

(defmethod compose-space :before ((pane layout-node) &key width height)
  (declare (ignore width height))
  (incf *layout-compositions*))

(defmethod allocate-space :before ((pane layout-node) width height)
  (declare (ignore width height))
  (incf *layout-allocations*))

(defclass layout-leaf (layout-node climi::sheet-leaf-mixin climi::basic-pane) ())

(macrolet ((define-node-classes (&rest names)
             `(progn
                ,@(loop for name in names
                        collect `(defclass ,(alexandria:symbolicate '#:layout- name)
                                     (layout-node
                                      ,(find-symbol (format nil "~A-PANE" name) '#:climi))
                                   ())))))
  (define-node-classes #:hbox #:vbox #:hrack #:vrack #:table #:grid #:spacing
    #:border #:outlined #:restraining #:bboard #:scroller))

(defun layout-class (kind)
  (find-symbol (format nil "LAYOUT-~A" kind) '#:clim-properties))

(defun layout-option (value)
  (if (eq value :fill) +fill+ value))

(defun layout-leaf-options (descriptor)
  (destructuring-bind (min-width width max-width min-height height max-height)
      (rest descriptor)
    (list :min-width min-width :width width :max-width (layout-option max-width)
          :min-height min-height :height height :max-height (layout-option max-height))))

(defun layout-content-pane (content)
  (case (first content)
    ((:gap :fill) nil)
    (:stretch (second content))
    ((:fixed :share) (third content))
    (t content)))

(defun layout-content-argument (content pane)
  (case (first content)
    (:gap (second content))
    (:fill +fill+)
    (:stretch (list +fill+ pane))
    ((:fixed :share) (list (second content) pane))
    (t pane)))

(defun layout-build (descriptor)
  (destructuring-bind (kind &rest arguments) descriptor
    (flet ((make (contents parts &rest options)
             (apply #'make-pane (layout-class kind) :descriptor descriptor
                    :parts parts :contents contents options))
           (parts (contents)
             (loop for content in contents
                   for child = (layout-content-pane content)
                   collect (cons content (and child (layout-build child))))))
      (ecase kind
        (:leaf
         (apply #'make-pane 'layout-leaf :descriptor descriptor
                (layout-leaf-options descriptor)))
        ((:hbox :vbox :hrack :vrack)
         (destructuring-bind (spacing align-x align-y &rest contents) arguments
           (let ((parts (parts contents)))
             (make (loop for (content . pane) in parts
                         collect (layout-content-argument content pane))
                   parts :spacing spacing :align-x align-x :align-y align-y))))
        ((:table :grid)
         (destructuring-bind (x-spacing y-spacing align-x align-y &rest rows) arguments
           (let ((rows (mapcar #'parts rows)))
             (make (loop for row in rows collect (mapcar #'cdr row))
                   (reduce #'append rows)
                   :x-spacing x-spacing :y-spacing y-spacing
                   :align-x align-x :align-y align-y))))
        ((:spacing :border :outlined)
         (destructuring-bind (thickness align-x align-y child) arguments
           (let ((parts (parts (list child))))
             (make (mapcar #'cdr parts) parts
                   (if (eq kind :border) :border-width :thickness) thickness
                   :align-x align-x :align-y align-y))))
        (:restraining
         (let ((parts (parts arguments)))
           (make (mapcar #'cdr parts) parts)))
        (:bboard
         (destructuring-bind (width height &rest children) arguments
           (let ((parts (parts children)))
             (make (mapcar #'cdr parts) parts :width width :height height))))
        (:scroller
         (destructuring-bind (width height child) arguments
           (let ((parts (parts (list child))))
             (make (list (make-pane 'climi::viewport-pane :contents (list (cdr (first parts)))))
                   parts :width width :height height))))))))

;;; Frames on the null port

(define-application-frame layout-tree-frame ()
  ((trees :initarg :trees :reader layout-frame-trees)
   (layout-count :initform 0 :accessor layout-frame-layout-count))
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (first-tree (layout-build (first (layout-frame-trees *application-frame*))))
          (second-tree (layout-build (second (layout-frame-trees *application-frame*)))))
  (:layouts (:first first-tree)
            (:second second-tree)))

(defmethod layout-frame :before ((frame layout-tree-frame) &optional width height)
  (declare (ignore width height))
  (incf (layout-frame-layout-count frame)))

(defun layout-null-manager ()
  (find-frame-manager :port (find-port :server-path '(:null))))

(defun layout-make-frame (first-tree &optional (second-tree '(:leaf 0 0 0 0 0 0)))
  (make-application-frame 'layout-tree-frame :trees (list first-tree second-tree)))

(defun layout-disown (frame)
  (alexandria:when-let ((manager (frame-manager frame)))
    (disown-frame manager frame)))

(defun layout-call-with-frame (frame function)
  (let ((*application-frame* frame))
    (adopt-frame (layout-null-manager) frame)
    (unwind-protect (funcall function frame)
      (layout-disown frame))))

(defmacro layout-with-frame ((frame &rest trees) &body body)
  `(layout-call-with-frame (layout-make-frame ,@trees) (lambda (,frame) ,@body)))

(defmacro layout-with-pane ((pane tree) &body body)
  "Run BODY with the root pane of TREE, adopted by a frame."
  (alexandria:with-gensyms (frame)
    `(layout-with-frame (,frame ,tree)
       (let ((,pane (frame-panes ,frame)))
         ,@body))))

;;; Observing panes

(defun layout-requirement (pane)
  "Width, minimum, maximum, height, minimum, maximum."
  (multiple-value-list (space-requirement-components (compose-space pane))))

(defun layout-rectangle (pane)
  "X, y, width and height in the coordinates of the parent."
  (multiple-value-bind (x1 y1 x2 y2) (bounding-rectangle* (sheet-region pane))
    (multiple-value-bind (x y) (transform-position (sheet-transformation pane) x1 y1)
      (list x y (- x2 x1) (- y2 y1)))))

(defun layout-geometry (pane)
  (list* (layout-rectangle pane)
         (loop for (nil . child) in (layout-node-parts pane)
               when child
                 collect (layout-geometry child))))

(defun layout-panes (pane)
  "PANE and the panes under it that a descriptor describes, in preorder."
  (cons pane (loop for (nil . child) in (layout-node-parts pane)
                   when child
                     append (layout-panes child))))

(defun layout-leaves (pane)
  (remove-if-not (lambda (pane) (typep pane 'layout-leaf)) (layout-panes pane)))

(defun layout-replace-leaf (tree index leaf)
  "TREE with its leaf number INDEX, counted in preorder, replaced by LEAF."
  (let ((position -1))
    (labels ((walk (value)
               (cond ((atom value) value)
                     ((eq (first value) :leaf)
                      (if (= (incf position) index) leaf value))
                     (t (mapcar #'walk value)))))
      (walk tree))))
