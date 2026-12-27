;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;; The keys that end a dialog.

(in-package #:clim-internals)

(define-gesture-name :exit-dialog    :keyboard :end)
(define-gesture-name :abort-dialog   :keyboard :abort)
(define-gesture-name :abort-dialog   :keyboard :escape :unique nil)
(define-gesture-name :default-dialog :keyboard #\newline)
(define-gesture-name :default-dialog :keyboard #\return :unique nil)

(defun dialog-exit-box-for-gesture (gesture exit-boxes)
  "The name of the one of EXIT-BOXES that GESTURE, an event or the name of a gesture, stands
for, or NIL. An exit box is a name or a list that starts with it. The name may be any object;
only :ABORT has a meaning."
  (let ((names (loop for box in exit-boxes
                     when box
                       collect (if (consp box) (first box) box))))
    (flet ((matches-p (name)
             (gesture-matches-spec-p gesture name)))
      (cond ((matches-p :abort-dialog)
             (find :abort names))
            ((or (matches-p :exit-dialog) (matches-p :default-dialog))
             (find-if-not (lambda (name) (eq name :abort)) names))))))
