;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;; Histories of input, as in CLIM 2 on Genera. The kill ring and the history
;;; of a presentation type are both histories. Processes may share a history, so
;;; changes hold its lock. A test runs on the list as it was before the test.
;;;

(in-package #:clim-internals)

(defclass basic-history ()
  ((name :initarg :name :initform nil :reader history-name)
   (maximum-length :initarg :maximum-length :initform 40
                   :reader history-maximum-length)
   (elements :initform '() :accessor history-elements
             :documentation "The elements, the newest first.")
   (position :initform nil :accessor history-position
             :documentation "The index of the element that a yank returns, or NIL for the
newest one. Only yanking the next element moves it.")
   (last-yanked :initform nil :accessor history-last-yanked
                :documentation "The index of the element that was yanked last, from which the next
one is counted.")
   (lock :initform (make-recursive-lock "History") :reader history-lock)))

(defmacro with-history-locked ((history) &body body)
  `(with-recursive-lock-held ((history-lock ,history)) ,@body))

(defgeneric history-elements-equal (history element-1 element-2)
  (:method ((history basic-history) element-1 element-2)
    (equal element-1 element-2)))

(defun trim-history (history)
  (with-accessors ((elements history-elements) (maximum history-maximum-length)) history
    (when (and maximum (> (length elements) maximum))
      (setf elements (subseq elements 0 maximum)))))

(defgeneric (setf history-maximum-length) (length history)
  (:method (length (history basic-history))
    (with-history-locked (history)
      (setf (slot-value history 'maximum-length) length)
      (trim-history history))
    length))

(defgeneric history-length (history)
  (:method ((history basic-history))
    (length (history-elements history))))

(defgeneric history-top-element (history)
  (:method ((history basic-history))
    (first (history-elements history))))

(defgeneric (setf history-top-element) (element history)
  (:method (element (history basic-history))
    (with-history-locked (history)
      (when (null (history-elements history))
        (error "~S has no element to replace." history))
      (setf (history-elements history) (cons element (rest (history-elements history)))))
    element))

(defun record-history-push (history element duplicate)
  (setf (history-position history) nil
        (history-last-yanked history) nil)
  (unless duplicate
    (push element (history-elements history))
    (trim-history history)))

(defgeneric push-history-element (history element)
  (:method ((history basic-history) element)
    (loop for elements = (with-history-locked (history) (history-elements history))
          for duplicate = (and elements (history-elements-equal history element (first elements)))
          do (with-history-locked (history)
               (when (eq elements (history-elements history))
                 (record-history-push history element duplicate)
                 (return nil))))))

(defgeneric pop-history-element (history)
  (:method ((history basic-history))
    (with-history-locked (history)
      (pop (history-elements history)))))

(defgeneric reset-history (history)
  (:method ((history basic-history))
    (with-history-locked (history)
      (setf (history-position history) nil
            (history-last-yanked history) nil
            (history-elements history) '()))
    nil))

(defgeneric history-element (history index &optional clip)
  (:documentation "Returns the element at INDEX and the index, or NIL and an index when
there is none. When CLIP is true, an index outside the history means the nearest
element.")
  (:method ((history basic-history) index &optional clip)
    (let* ((elements (history-elements history))
           (last (1- (length elements))))
      (cond ((<= 0 index last)
             (values (nth index elements) index))
            (clip
             (let ((nearest (min (max index 0) last)))
               (values (and elements (nth nearest elements)) nearest)))
            ((minusp index) (values nil 0))
            (t (values nil nil))))))

(defun map-over-history (function history &key (index 1) (offset 0) cutoff-length test)
  (let* ((elements (coerce (history-elements history) 'vector))
         (length (length elements))
         (start (+ index offset -1)))
    (loop repeat (min length (or cutoff-length length))
          for position from (if (minusp index) (1+ start) start)
          for place = (mod position length)
          for element = (aref elements place)
          when (or (null test) (funcall test element))
            do (funcall function element place))))

(defmacro do-history-elements
    ((history element index &rest options &key ((:index start)) offset cutoff-length test)
     &body body)
  (declare (ignore start offset cutoff-length test))
  `(map-over-history (lambda (,element ,index)
                       (declare (ignorable ,element ,index))
                       ,@body)
                     ,history ,@options))

(defun yank-history-position (history position)
  "Move to the element at POSITION and return it."
  (setf (history-position history) position
        (history-last-yanked history) position)
  (nth position (history-elements history)))

(defun check-history-index (index)
  (when (eql index 0)
    (error "An element of a history can not be yanked with the index 0.")))

(defun choose-history-element (history choose next-p)
  (loop
    (multiple-value-bind (elements position last)
        (with-history-locked (history)
          (values (history-elements history) (history-position history) (history-last-yanked history)))
      (let ((chosen (funcall choose elements position last)))
        (with-history-locked (history)
          (when (and (eq elements (history-elements history))
                     (eql position (history-position history))
                     (eql last (history-last-yanked history)))
            (return (when chosen
                      (if next-p
                          (yank-history-position history chosen)
                          (progn
                            (setf (history-last-yanked history) chosen)
                            (nth chosen elements)))))))))))

(define-keyword-generic yank-from-history (history &key index test)
  (:documentation "Returns the element that YANK-NEXT-FROM-HISTORY came to, or the newest one, or
with INDEX the one that is so many from the newest, which is 1.")
  (:method ((history basic-history) &key index test)
    (check-history-index index)
    (flet ((choose (elements position last)
             (declare (ignore last))
             (when elements
               (let* ((start (if index (1- index) (or position 0)))
                      (place (min (max start 0) (1- (length elements)))))
                 (if test (position-if test elements :start place) place)))))
      (choose-history-element history #'choose nil))))

(define-keyword-generic yank-next-from-history (history &key index test)
  (:documentation "Returns the element that is INDEX older than the one yanked last. After
the oldest comes the newest.")
  (:method ((history basic-history) &key (index 1) test)
    (check-history-index index)
    (flet ((choose (elements position last)
             (let* ((items (coerce elements 'vector))
                    (length (length items))
                    (place (or last position 0)))
               (when (< 1 length)
                 (loop repeat length
                       do (setf place (mod (+ place index) length))
                       when (or (null test) (funcall test (aref items place)))
                         return place)))))
      (choose-history-element history #'choose t))))

(defgeneric print-history-element (history element stream))

;;; The kill ring. An element is what was killed, a string unless there is
;;; something else than characters in it.

(defclass kill-ring-history (basic-history)
  ((append-next-p :initform nil :accessor kill-ring-append-next-p
                  :documentation "Is the next kill of Drei appended to the newest element?")
   (kill-count :initform 0 :accessor kill-ring-kill-count
               :documentation "How many kills there were. An editor joins its kill to the one
before only if no other editor killed something in between."))
  (:default-initargs :name "Kill ring"))

(defvar *kill-ring* (make-instance 'kill-ring-history))

(defmethod history-elements-equal ((history kill-ring-history) element-1 element-2)
  (items-equal element-1 element-2))

(defun kill-ring-element (items)
  (if (every #'characterp items)
      (coerce items 'string)
      (coerce items 'vector)))

(defun add-kill (history items merge)
  (with-history-locked (history)
    (incf (kill-ring-kill-count history)))
  (if (null merge)
      (push-history-element history (kill-ring-element items))
      (with-history-locked (history)
        (let ((top (history-top-element history)))
          (ecase (and top merge)
            ((nil)
             (record-history-push history (kill-ring-element items) nil))
            (:front
             (setf (history-top-element history)
                   (kill-ring-element (concatenate 'vector items top))))
            (:back
             (setf (history-top-element history)
                   (kill-ring-element (concatenate 'vector top items)))))))))

(defun text-of-input-items (items)
  "Returns ITEMS, or their text if some of them mean something to the input editor only."
  (if (some (lambda (item) (typep item '(or noise-string accept-result))) items)
      (string-from-items items)
      items))

(defun input-items-from-kill (items)
  "Returns ITEMS with the printed text of each object that is not input."
  (if (every (lambda (item) (typep item '(or character noise-string accept-result))) items)
      items
      (apply #'concatenate 'vector
             (map 'list (lambda (item)
                          (if (typep item '(or character noise-string accept-result))
                              (vector item)
                              (princ-to-string item)))
                  items))))

(defmethod print-history-element ((history kill-ring-history) element stream)
  (let* ((string (string-from-items element))
         (length (length string)))
    (if (> length 63)
        (format stream "~A...~A" (subseq string 0 30) (subseq string (- length 30)))
        (write-string string stream))))
