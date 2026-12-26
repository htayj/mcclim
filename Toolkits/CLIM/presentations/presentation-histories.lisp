;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 1998-2000 by Michael McDonald <mikemac@mikemac.com>
;;;  (c) copyright 2001-2002 by Tim Moore <moore@bricoworks.com>
;;;  (c) copyright 2020-2026 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Implementatino of the presentation history. They are not well-specified in
;;; CLIM II, but it seems that they are mostly useful in ACCEPT. An element holds
;;; the object and its type, and the input that replaces the part of the line that
;;; is currently edited. The input does not necessarily parse to the presentation
;;; type, and then the element has no type -- this is to enable users i.e to
;;; insert incomplete input.
;;;

(in-package "CLIM-INTERNALS")

;;; This allocates a hash table even if the frame doesn't support
;;; histories!  I'm over it already. -- moore
(defclass presentation-history-mixin ()
  ((presentation-history :accessor frame-presentation-history
                         :initform (make-hash-table :test #'eq)))
  (:documentation "Mixin class for frames that implements presentation
type histories"))

(define-presentation-generic-function presentation-type-history-method
    presentation-type-history
  (type-key parameters type))

;;; This function should exist for convenience even if not mentioned in the
;;; spec.

(defun presentation-type-history (type)
  (funcall-presentation-generic-function presentation-type-history type))

(defstruct (presentation-history-element
            (:type list)
            (:constructor make-presentation-history-element (&key object type input)))
  object type input)

(defclass presentation-history (basic-history) ())

(defun make-presentation-type-history (type &key (maximum-length 40) history-name)
  (with-presentation-type-decoded (name) type
    (make-instance 'presentation-history
                   :maximum-length maximum-length
                   :name (or history-name (string-downcase name)))))

(defun presentation-history-element-items (element)
  "Returns what is inserted in the input buffer for ELEMENT."
  (or (presentation-history-element-input element)
      (present-to-string (presentation-history-element-object element)
                         (presentation-history-element-type element))))

(defmethod history-elements-equal ((history presentation-history) element-1 element-2)
  (if (or (presentation-history-element-input element-1)
          (presentation-history-element-input element-2))
      (equals (presentation-history-element-items element-1)
              (presentation-history-element-items element-2))
      (equal element-1 element-2)))

(defmethod print-history-element ((history presentation-history) element stream)
  (if-let ((type (presentation-history-element-type element)))
    (present (presentation-history-element-object element) type :stream stream)
    (write-string (string-from-items (presentation-history-element-input element)) stream)))

(define-default-presentation-method presentation-type-history (type)
  (let ((frame *application-frame*))
    (and (frame-maintain-presentation-histories frame)
         (with-presentation-type-decoded (name) type
           (let* ((ptype (get-ptype-metaclass name))
                  (history (history ptype)))
             (case history
               ((t)
                (let ((history-table (frame-presentation-history frame)))
                  (ensure-gethash name history-table
                    (make-presentation-type-history name))))
               ((nil)
                nil)
               (otherwise
                (funcall-presentation-generic-function presentation-type-history
                                                       type))))))))
