;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 1998-2000 by Michael McDonald <mikemac@mikemac.com>
;;;  (c) copyright 2001-2002 by Tim Moore <moore@bricoworks.com>
;;;  (c) copyright 2020 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Implementatino of the presentation history. The concept is not
;;; well-specified in CLIM II specification, but it seems that they
;;; are mostly useful in ACCEPT.
;;;

(in-package #:clim-internals)

;;; This allocates a hash table even if the frame doesn't support
;;; histories!  I'm over it already. -- moore
(defclass presentation-history-mixin ()
  ((presentation-history :accessor frame-presentation-history
                         :initform (make-hash-table :test #'eq)))
  (:documentation "Mixin class for frames that implements presentation
type histories"))

(define-presentation-generic-function %presentation-type-history
    presentation-type-history
  (type-key parameters type))

;;; This function should exist for convenience even if not mentioned in the
;;; spec.

(defun presentation-type-history (type)
  (funcall-presentation-generic-function presentation-type-history type))

(defclass presentation-history ()
  ((stack :accessor presentation-history-array
          :initform (make-array 1 :fill-pointer 0
                                  :adjustable t)
          :documentation "The history, with the newest objects at
the end of the array. Should contain accept results.")
   (pointer :accessor presentation-history-pointer
            :initform nil
            :documentation "The index of the \"current\" object,
used when navigating the history. If NIL, means that no
navigation has yet been performed."))
  (:documentation "Class for objects that contain the history for
a specific type."))

(define-default-presentation-method presentation-type-history (type)
  (and (frame-maintain-presentation-histories *application-frame*)
       (with-presentation-type-decoded (name) type
         (let* ((ptype (get-ptype-metaclass name))
                (history (history ptype)))
           (case history
             ((t)
              (let* ((history-table (frame-presentation-history
                                     *application-frame*))
                     (history-object (gethash name history-table)))
                (unless history-object
                  (setf history-object
                        (make-instance 'presentation-history)
                        (gethash name history-table)
                        history-object))
                history-object))
             ((nil)
              nil)
             (otherwise
              (funcall-presentation-generic-function presentation-type-history
                                                     type)))))))

(defun presentation-history-insert (history accept-result)
  "Unconditionally insert ACCEPT-RESULT at the top of the presentation history
HISTORY, as the most recently added object."
  (vector-push-extend accept-result (presentation-history-array history)))

(defun presentation-history-top (history ptype)
  "Find the topmost (most recently added) ACCEPT-VALUE of HISTORY that is of the
presentation type PTYPE or a subtype. If no object can be found, returns NIL."
  (find-if (lambda (elt)
             (presentation-subtypep (accept-result-type elt) ptype))
           (presentation-history-array history)
           :from-end t))

(defun presentation-history-reset-pointer (history)
  "Set the pointer to point at the object most recently added object."
  (setf (presentation-history-pointer history) nil))

(defun presentation-history-next (history ptype)
  "Go to the next input (forward in time) in HISTORY that is a PRESENTATION-SUBTYPE
of PTYPE, respective to the pointer in HISTORY. Returns ACCEPT-RESULT or NIL."
  (with-accessors ((pointer presentation-history-pointer)
                   (array presentation-history-array)) history
    ;; If no navigation has been performed, we have no object to go forwards to.
    (if (or (null pointer) (>= (1+ pointer) (length array)))
        nil
        (progn
          (incf pointer)
          (let* ((object (aref array pointer))
                 (object-ptype (accept-result-type object)))
            (if (presentation-subtypep object-ptype ptype)
                object
                (presentation-history-next history ptype)))))))

(defun presentation-history-previous (history ptype)
  "Go to the previous input (backward in time) in HISTORY that is a
PRESENTATION-SUBTYPE of PTYPE, respective to the pointer in HISTORY. Returns
ACCEPT-RESULT or NIL."
  (with-accessors ((pointer presentation-history-pointer)
                   (array presentation-history-array)) history
    (if (and (numberp pointer) (zerop pointer))
        nil
        (progn
          (cond ((and (numberp pointer) (plusp pointer))
                 (decf pointer))
                ((plusp (length array))
                 (setf pointer (1- (fill-pointer array)))))
          (if (and (numberp pointer) (array-in-bounds-p array pointer))
              (let* ((object (aref array pointer))
                     (object-ptype (accept-result-type object)))
                (if (presentation-subtypep object-ptype ptype)
                    object
                    (presentation-history-previous history ptype)))
              nil)))))

(defun presentation-history-add (history accept-result)
  "Add ACCEPT-RESULT to the HISTORY unless it is already at the front."
  (let* ((ptype (accept-result-type accept-result))
         (top-result (presentation-history-top history ptype)))
    (unless (equals accept-result top-result)
      (presentation-history-insert history accept-result))))

#+ (or)
(defmacro with-object-on-history ((history object ptype) &body body)
  "Evaluate `body' with `object' as `ptype' as the head (most
recently added object) on `history', and remove it again after
`body' has run. If `body' as `ptype' is already the head, the
history will be unchanged."
  (with-gensyms (added)
    `(let ((,added (presentation-history-add ,history ,object ,ptype)))
       (unwind-protect (progn ,@body)
         (when ,added
           (decf (fill-pointer (presentation-history-array ,history))))))))
