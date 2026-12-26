;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2004 Robert Strandh <strandh@labri.fr>
;;;  (c) copyright 2004 Elliott Johnson <ejohnson@fasl.info>
;;;  (c) copyright 2006-2008 Troels Henriksen <thenriksen@common-lisp.net>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Kill ring system

(in-package #:drei-kill-ring)

(defconstant +kill-ring-smallest-max-size+ 5)

(defclass kill-ring (climi::kill-ring-history)
  ()
  (:documentation "A kill ring that a program makes for itself. The
operations also take the kill ring of CLIM."))

(defmethod initialize-instance :after ((kr kill-ring) &key max-size)
  "MAX-SIZE is the number of elements held by the kill ring. Once it
has been reached, older entries are dropped when new ones are added."
  (when max-size
    (setf (kill-ring-max-size kr) max-size)))

(defgeneric append-next-p (kr)
  (:documentation "Is the next kill appended to the newest element?")
  (:method ((kr climi::kill-ring-history))
    (climi::kill-ring-append-next-p kr)))

(defgeneric (setf append-next-p) (new-value kr)
  (:method (new-value (kr climi::kill-ring-history))
    (setf (climi::kill-ring-append-next-p kr) new-value)))

(define-condition empty-kill-ring (simple-error)
  ()
  (:report (lambda (condition stream)
             (declare (ignore condition))
             (format stream "The kill ring is empty")))
  (:documentation "This condition is signaled whenever a yank
  operation is performed on an empty kill ring."))

(defgeneric kill-ring-length (kr)
  (:documentation "Returns the current length of the kill-ring.
Note this is different than `kill-ring-max-size'."))

(defgeneric kill-ring-max-size (kr)
  (:documentation "Returns the value of the kill ring's maximum
size"))

(defgeneric (setf kill-ring-max-size) (kr size)
  (:documentation "Alters the maximum size of the kill ring, even
if it means dropping elements to do so."))

(defgeneric reset-yank-position (kr)
  (:documentation "Moves the current yank point back to the start
of of kill ring position"))

(defgeneric rotate-yank-position (kr &optional times)
  (:documentation "Moves the yank point associated with a
kill-ring one or times many positions away from the start of ring
position.  If times is greater than the current length then the
cursor will wrap to the start of ring position and continue
rotating."))

(defgeneric kill-ring-standard-push (kr vector)
  (:documentation "Pushes a vector of objects onto the kill ring
creating a new start of ring position.  This function is much
like an everyday Lisp push with size considerations.  If the
length of the kill ring is greater than the maximum size, then
\"older\" elements will be removed from the ring until the
maximum size is reached."))

(defgeneric kill-ring-concatenating-push (kr vector)
  (:documentation "Concatenates the contents of vector onto the
end of the current contents of the top of the kill ring.  If the
kill ring is empty the a new entry is pushed."))

(defgeneric kill-ring-reverse-concatenating-push (kr vector)
  (:documentation "Concatenates the contents of vector onto the front
of the current contents of the top of the kill ring. If the kill ring
is empty a new entry is pushed."))

(defgeneric kill-ring-yank (kr &optional reset)
  (:documentation "Returns the vector of objects currently
pointed to by the cursor.  If `reset' is T, a call to
`reset-yank-position' is called before the object is yanked.  The
default for reset is NIL.  If the kill ring is empty, a condition
of type `empty-kill-ring' is signalled."))

(defmethod kill-ring-length ((kr climi::kill-ring-history))
  (clim:history-length kr))

(defmethod kill-ring-max-size ((kr climi::kill-ring-history))
  (clim:history-maximum-length kr))

(defmethod (setf kill-ring-max-size) (size (kr climi::kill-ring-history))
  (unless (typep size 'integer)
    (error "Error, ~S, is not an integer value" size))
  (setf (clim:history-maximum-length kr) (max size +kill-ring-smallest-max-size+)))

(defmethod reset-yank-position ((kr climi::kill-ring-history))
  (climi::with-history-locked (kr)
    (setf (climi::history-position kr) nil
          (climi::history-last-yanked kr) nil))
  t)

(defmethod rotate-yank-position ((kr climi::kill-ring-history) &optional (times 1))
  (climi::with-history-locked (kr)
    (when (plusp (kill-ring-length kr))
      (let ((position (mod (+ times (or (climi::history-position kr) 0))
                           (kill-ring-length kr))))
        (climi::yank-history-position kr position)
        position))))

(defun push-kill (kr vector merge)
  (check-type vector vector)
  (climi::with-history-locked (kr)
    (climi::add-kill kr vector merge)
    (reset-yank-position kr)
    (let ((top (clim:history-top-element kr)))
      (when (stringp top)
        (alexandria:when-let ((pane (drei:editor-pane (drei:drei-instance))))
          (clime:publish-selection pane :clipboard top 'string)))))
  t)

(defmethod kill-ring-standard-push ((kr climi::kill-ring-history) vector)
  (climi::with-history-locked (kr)
    (push-kill kr vector (and (append-next-p kr) :back))
    (setf (append-next-p kr) nil)))

(defmethod kill-ring-concatenating-push ((kr climi::kill-ring-history) vector)
  (push-kill kr vector :back))

(defmethod kill-ring-reverse-concatenating-push ((kr climi::kill-ring-history) vector)
  (push-kill kr vector :front))

(defmethod kill-ring-yank ((kr climi::kill-ring-history) &optional (reset nil))
  (climi::with-history-locked (kr)
    (when reset
      (reset-yank-position kr))
    (when (zerop (kill-ring-length kr))
      (error 'empty-kill-ring))
    (climi::text-of-input-items (clim:yank-from-history kr))))
