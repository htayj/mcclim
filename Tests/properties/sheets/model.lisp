(cl:in-package #:clim-properties)

;;; Sheet classes under test, built from the Silex mixins

(defvar *sheets-deliveries* '()
  "What was dispatched, latest first: (sheet event grafted-p).")
(defvar *sheets-handled* '()
  "What reached a handler of the client, latest first: (sheet event).")

(defclass sheets-probe (sheet-parent-mixin
                        permanent-medium-sheet-output-mixin
                        immediate-repainting-mixin
                        standard-sheet-input-mixin
                        sheet-translation-mixin
                        basic-sheet)
  ((notifications :initform '() :accessor sheets-notifications)
   (label :initarg :label :initform nil :reader sheets-label)))

(defclass sheets-multi (sheet-multiple-child-mixin sheets-probe) ())
(defclass sheets-single (sheet-single-child-mixin sheets-probe) ())
(defclass sheets-leaf (sheet-leaf-mixin sheets-probe) ())
(defclass sheets-child (mirrored-sheet-mixin sheet-multiple-child-mixin sheets-probe) ())
(defclass sheets-top (mirrored-sheet-mixin climi::top-level-sheet-mixin
                      sheet-multiple-child-mixin sheets-probe)
  ())

(defmethod print-object ((sheet sheets-probe) stream)
  (print-unreadable-object (sheet stream :type t)
    (format stream "~A" (sheets-label sheet))))

(macrolet ((record (&rest functions)
             `(progn
                ,@(loop for function in functions
                        collect `(defmethod ,function :after ((sheet sheets-probe))
                                   (incf (getf (sheets-notifications sheet) ',function 0)))))))
  (record note-sheet-adopted note-sheet-disowned note-sheet-grafted
          note-sheet-degrafted note-sheet-enabled note-sheet-disabled))

(defun sheets-below-a-graft-p (sheet)
  "What SHEET-GRAFTED-P has to answer, so that a law does not depend on it."
  (loop for ancestor = sheet then (sheet-parent ancestor)
        while ancestor
          thereis (climi::graftp ancestor)))

(defmethod dispatch-event :before ((sheet sheets-probe) event)
  (push (list sheet event (sheets-below-a-graft-p sheet)) *sheets-deliveries*))

(defmethod handle-event :before ((sheet sheets-probe) event)
  (push (list sheet event) *sheets-handled*))

;;; The model: a tree of nodes with integer rectangles and translations

(defstruct (sheets-node (:copier nil))
  (kind :multi :read-only t)
  (sheet nil :read-only t)
  (parent nil)
  (children '())
  (enabled t)
  (region (list 0 0 0 0))
  (dx 0) (dy 0)
  (notifications '()))

(defmethod print-object ((node sheets-node) stream)
  (print-unreadable-object (node stream)
    (format stream "~(~A~) ~A" (sheets-node-kind node)
            (if (eq (sheets-node-kind node) :graft)
                0
                (sheets-label (sheets-node-sheet node))))))

(defstruct (sheets-world (:copier nil))
  (port nil :read-only t)
  (graft nil :read-only t)
  (nodes '())
  (queue nil :read-only t)
  (entered '())
  (pressed nil)
  (focus nil))

(defparameter *sheets-population* 12)

(defun make-empty-sheets-world (port &key shared-queue)
  (let* ((graft (find-graft :port port))
         (queue (when shared-queue
                  (make-instance 'climi::simple-queue :port port))))
    (make-sheets-world :port port :queue queue
                       :graft (make-sheets-node :kind :graft :sheet graft))))

(defmacro with-sheets-world ((world &rest options) &body body)
  (let ((port (gensym "PORT")))
    `(with-sheets-port (,port)
       (let ((,world (make-empty-sheets-world ,port ,@options))
             (*sheets-deliveries* '())
             (*sheets-handled* '()))
         ,@body))))

(defun sheets-child-node (world index)
  "The node, other than the graft, that INDEX stands for, or NIL."
  (let ((nodes (sheets-world-nodes world)))
    (when nodes
      (nth (mod index (length nodes)) nodes))))

(defun sheets-any-node (world index)
  (let ((nodes (cons (sheets-world-graft world) (sheets-world-nodes world))))
    (nth (mod index (length nodes)) nodes)))

(defun sheets-find-node (world sheet)
  (find sheet (cons (sheets-world-graft world) (sheets-world-nodes world))
        :key #'sheets-node-sheet))

(defun sheets-make-node (world kind &key (region (list 0 0 40 40)) (dx 0) (dy 0) (enabled t))
  (let* ((queue (sheets-world-queue world))
         (sheet (apply #'make-instance
                       (ecase kind
                         (:top 'sheets-top) (:child 'sheets-child)
                         (:multi 'sheets-multi) (:single 'sheets-single)
                         (:leaf 'sheets-leaf))
                       :label (1+ (length (sheets-world-nodes world)))
                       :region (apply #'make-bounding-rectangle region)
                       :transformation (make-translation-transformation dx dy)
                       :enabled-p enabled
                       (when queue
                         (list :%event-queue queue :%event-queue-owner-p nil))))
         (node (make-sheets-node :kind kind :sheet sheet :region region
                                 :dx dx :dy dy :enabled enabled)))
    (alexandria:appendf (sheets-world-nodes world) (list node))
    node))

;;; Derived state

(defun sheets-mirrored-p (node)
  (member (sheets-node-kind node) '(:graft :top :child)))

(defun sheets-path (node)
  "NODE and its ancestors, innermost first."
  (loop for ancestor = node then (sheets-node-parent ancestor)
        while ancestor
        collect ancestor))

(defun sheets-path-below-graft (node)
  (remove :graft (sheets-path node) :key #'sheets-node-kind))

(defun sheets-subtree (node)
  "NODE and its descendants, parents first."
  (cons node (loop for child in (sheets-node-children node)
                   append (sheets-subtree child))))

(defun sheets-live-p (node)
  (eq (sheets-node-kind (alexandria:lastcar (sheets-path node))) :graft))

(defun sheets-viewable-p (node)
  (and (sheets-live-p node)
       (every #'sheets-node-enabled (sheets-path node))))

(defun sheets-shown-in-window-p (node)
  "Whether NODE, which has a window, is shown when the window around it is."
  (loop for step = node then (sheets-node-parent step)
        always (sheets-node-enabled step)
        until (sheets-mirrored-p (sheets-node-parent step))))

(defun sheets-offset (node &optional ancestor)
  "The translation from NODE's coordinates to those of ANCESTOR."
  (loop for step = node then (sheets-node-parent step)
        until (or (null step) (eq step ancestor))
        sum (sheets-node-dx step) into dx
        sum (sheets-node-dy step) into dy
        finally (return (values dx dy))))

(defun sheets-covers-p (node x y)
  "Whether NODE's region holds a position given in its parent's coordinates."
  (destructuring-bind (x1 y1 x2 y2) (sheets-node-region node)
    (and (<= x1 (- x (sheets-node-dx node)) x2)
         (<= y1 (- y (sheets-node-dy node)) y2))))

(defun sheets-overlaps-p (node x1 y1 x2 y2)
  (destructuring-bind (left top right bottom) (sheets-node-region node)
    (let ((dx (sheets-node-dx node)) (dy (sheets-node-dy node)))
      (and (< x1 (+ right dx)) (< (+ left dx) x2)
           (< y1 (+ bottom dy)) (< (+ top dy) y2)))))

(defun sheets-child-at (node x y)
  (find-if (lambda (child) (and (sheets-node-enabled child) (sheets-covers-p child x y)))
           (sheets-node-children node)))

(defun sheets-innermost (node x y)
  "The innermost enabled descendant of NODE that holds the position and shares
NODE's window."
  (let ((child (sheets-child-at node x y)))
    (if (or (null child) (sheets-mirrored-p child))
        node
        (sheets-innermost child (- x (sheets-node-dx child)) (- y (sheets-node-dy child))))))

(defun sheets-visible-box (node)
  "The part of NODE inside all its ancestors, in graft coordinates, or NIL."
  (loop with left = nil and top = nil and right = nil and bottom = nil
        for step in (sheets-path-below-graft node)
        do (destructuring-bind (x1 y1 x2 y2) (sheets-node-region step)
             (multiple-value-bind (dx dy) (sheets-offset step)
               (setf left (max (+ x1 dx) (or left (+ x1 dx)))
                     top (max (+ y1 dy) (or top (+ y1 dy)))
                     right (min (+ x2 dx) (or right (+ x2 dx)))
                     bottom (min (+ y2 dy) (or bottom (+ y2 dy))))))
        finally (return (when (and (< left right) (< top bottom))
                          (list left top right bottom)))))

(defun sheets-notify (node function)
  (incf (getf (sheets-node-notifications node) function 0)))

;;; Model transitions

(defun sheets-model-adopt (parent child)
  (push child (sheets-node-children parent))
  (setf (sheets-node-parent child) parent)
  (sheets-notify child 'note-sheet-adopted)
  (when (sheets-live-p parent)
    (dolist (node (sheets-subtree child))
      (sheets-notify node 'note-sheet-grafted))))

(defun sheets-model-disown (parent child)
  (let ((live (sheets-live-p parent)))
    (alexandria:removef (sheets-node-children parent) child)
    (setf (sheets-node-parent child) nil)
    (sheets-notify child 'note-sheet-disowned)
    (when live
      (dolist (node (sheets-subtree child))
        (sheets-notify node 'note-sheet-degrafted)))))

(defun sheets-model-enable (node enabled)
  (unless (eq enabled (sheets-node-enabled node))
    (setf (sheets-node-enabled node) enabled)
    (sheets-notify node (if enabled 'note-sheet-enabled 'note-sheet-disabled))))

(defun sheets-model-move (node x y)
  "Put the minimum corner of the region at (X,Y) in the parent's coordinates."
  (setf (sheets-node-dx node) (- x (first (sheets-node-region node)))
        (sheets-node-dy node) (- y (second (sheets-node-region node)))))

(defun sheets-model-resize (node width height)
  (destructuring-bind (x y x2 y2) (sheets-node-region node)
    (declare (ignore x2 y2))
    (setf (sheets-node-region node) (list x y (+ x width) (+ y height)))))
