;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2001 by Tim Moore <moore@bricoworks.com>
;;;
;;; ---------------------------------------------------------------------------
;;;

(in-package #:clim-internals)

;;; Views are defined here and not in presentations.lisp so that they
;;; can be referenced in the streams code.

(defclass textual-view (view)
  ())

(defclass textual-menu-view (textual-view)
  ())

(defclass textual-dialog-view (textual-view)
  ())

(defclass gadget-view (textual-view)
  ((foreground :initarg :foreground :reader gadget-view-foreground)
   (background :initarg :background :reader gadget-view-background)
   (text-style :initarg :text-style :reader gadget-view-text-style)))

(defclass gadget-menu-view (gadget-view)
  ())

(defclass gadget-dialog-view (gadget-view)
  ())

(defclass iconic-view (gadget-view)
  ())

(defclass pointer-documentation-view (textual-view)
  ())

;; Each of these views is made just once. Do not compile a constructor per class.
(defun make-default-view (class)
  (declare (notinline make-instance))
  (make-instance class))

(defun ensure-view (view)
  "VIEW, which can also be the name of a class or a list of one and its options."
  (typecase view
    (null view)
    (symbol (make-instance view))
    (cons (apply #'make-instance view))
    (otherwise view)))

(defparameter +textual-view+ (make-default-view 'textual-view))

(defparameter +textual-menu-view+ (make-default-view 'textual-menu-view))

(defparameter +textual-dialog-view+ (make-default-view 'textual-dialog-view))

(defparameter +gadget-view+ (make-default-view 'gadget-view))

(defparameter +gadget-menu-view+ (make-default-view 'gadget-menu-view))

(defparameter +gadget-dialog-view+ (make-default-view 'gadget-dialog-view))

(defparameter +iconic-view+ (make-default-view 'iconic-view))

(defparameter +pointer-documentation-view+ (make-default-view 'pointer-documentation-view))


(defmethod stream-default-view (stream)
  (declare (ignore stream))
  +textual-view+)
