;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;; Tables that all processes read while they draw: text styles, fonts and
;;; glyphs. A lookup takes no lock and does not allocate. Everything else takes
;;; the lock of the table.
;;;
;;; The cells hold each key followed by its value. The key of a free pair is NIL.
;;; Another process may read a vector of cells at any time, so a pair is never
;;; changed once its key is stored: a new pair gets its value before its key, and
;;; any other change makes new cells.
;;;
;;; The hash of a key must be stable, as that of SXHASH is. A hash table that
;;; hashes by address is rehashed by its readers after a garbage collection.

(in-package #:clim-internals)

(deftype stable-hash ()
  '(and fixnum unsigned-byte))

(defstruct (shared-table (:constructor make-shared-table (test hash-function))
                         (:copier nil))
  (cells (make-array 64 :initial-element nil) :type simple-vector)
  (count 0 :type fixnum)
  (epoch 0 :type fixnum)
  (test (error "required") :type function :read-only t)
  (hash-function (error "required") :type function :read-only t)
  (lock (make-lock "shared table") :read-only t))

(defmethod print-object ((table shared-table) stream)
  (print-unreadable-object (table stream :type t :identity t)
    (format stream "~D entries" (shared-table-count table))))

(defmacro order-memory-operations (kind)
  #+sbcl `(sb-thread:barrier (,kind))
  #-sbcl (declare (ignore kind)))

(declaim (inline first-cell find-in-cells find-shared-entry))
(defun first-cell (hash length)
  (declare (type stable-hash hash)
           (type (integer 2 #.(ash 1 40)) length))
  (logand (ash (ldb (byte 64 0) (* hash #x9E3779B97F4A7C15)) -20)
          (- length 2)))

(defun find-in-cells (cells key hash test)
  "Return the value of KEY and true, or false twice."
  (declare (type simple-vector cells)
           (type stable-hash hash))
  (let* ((length (length cells))
         (place (first-cell hash length)))
    (declare (type (unsigned-byte 40) place))
    (loop
      (let ((found (svref cells place)))
        (cond ((null found)
               (return (values nil nil)))
              ((funcall test found key)
               (order-memory-operations :read)
               (return (values (svref cells (1+ place)) t)))
              (t
               (setf place (logand (+ place 2) (- length 2)))))))))

(defun find-shared-entry (table key hash test)
  "Return the value of KEY and true, or false twice. HASH and TEST must agree with
those of TABLE."
  (find-in-cells (shared-table-cells table) key hash test))

(defun store-in-cells (cells key hash value)
  (loop with length = (length cells)
        for place = (first-cell hash length) then (logand (+ place 2) (- length 2))
        while (svref cells place)
        finally (setf (svref cells (1+ place)) value)
                (order-memory-operations :write)
                (setf (svref cells place) key)))

(defun copy-cells (table size keep)
  "Return new cells with room for SIZE entries, which hold the entries of TABLE
whose key and value satisfy KEEP, and the number of these entries."
  (loop with old = (shared-table-cells table)
        with new = (make-array (max 64 (ash 1 (integer-length (1- (* 4 size)))))
                               :initial-element nil)
        with count = 0
        for place from 0 below (length old) by 2
        for key = (svref old place)
        for value = (svref old (1+ place))
        when (and key (funcall keep key value))
          do (store-in-cells new key (funcall (shared-table-hash-function table) key) value)
             (incf count)
        finally (return (values new count))))

(defun publish-cells (table cells count)
  (order-memory-operations :write)
  (setf (shared-table-cells table) cells
        (shared-table-count table) count))

(defun add-shared-entry (table key value epoch)
  "Return the value of KEY. This is VALUE, and is kept, if there was none. VALUE is
not kept if entries were replaced or removed since EPOCH, because it may be out of date."
  (with-lock-held ((shared-table-lock table))
    (let ((hash (funcall (shared-table-hash-function table) key))
          (needed (1+ (shared-table-count table))))
      (multiple-value-bind (old found)
          (find-shared-entry table key hash (shared-table-test table))
        (cond (found old)
              ((/= epoch (shared-table-epoch table)) value)
              (t
               (when (> (* 4 needed) (length (shared-table-cells table)))
                 (multiple-value-call #'publish-cells table
                   (copy-cells table (* 2 needed) (constantly t))))
               (store-in-cells (shared-table-cells table) key hash value)
               (setf (shared-table-count table) needed)
               value))))))

(defun set-shared-entry (table key value)
  "Make VALUE the value of KEY for all lookups that begin from now on."
  (with-lock-held ((shared-table-lock table))
    (multiple-value-bind (cells count)
        (copy-cells table (1+ (shared-table-count table))
                    (lambda (other value)
                      (declare (ignore value))
                      (not (funcall (shared-table-test table) other key))))
      (store-in-cells cells key (funcall (shared-table-hash-function table) key) value)
      (publish-cells table cells (1+ count))
      (incf (shared-table-epoch table))))
  value)

(defun remove-shared-entries (table predicate)
  "Remove the entries whose value satisfies PREDICATE."
  (with-lock-held ((shared-table-lock table))
    (multiple-value-call #'publish-cells table
      (copy-cells table (max 1 (shared-table-count table))
                  (lambda (key value)
                    (declare (ignore key))
                    (not (funcall predicate value)))))
    (incf (shared-table-epoch table))))

(defmacro ensure-shared-entry ((table key hash test) &body make)
  "Return the value of KEY in TABLE. If there is none, evaluate MAKE without the lock and
keep its value, unless another process was faster."
  (with-gensyms (epoch value found)
    (once-only (table key)
      `(let ((,epoch (shared-table-epoch ,table)))
         (multiple-value-bind (,value ,found) (find-shared-entry ,table ,key ,hash ,test)
           (if ,found
               ,value
               (add-shared-entry ,table ,key (progn ,@make) ,epoch)))))))
