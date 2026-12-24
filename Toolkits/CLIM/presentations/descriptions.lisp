;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;; Descriptions of the standard presentation types. SBCL warns about each
;;; presentation method that is compiled in the file that defines its type.
;;;

(in-package #:clim-internals)

(defun write-enumeration (items conjunction stream writer)
  (loop with last = (1- (length items))
        for index from 0 to last
        do (cond ((zerop index))
                 ((< index last) (write-string ", " stream))
                 (t (format stream "~:[,~;~] ~A " (= last 1) conjunction)))
           (funcall writer (elt items index))))

(define-presentation-method describe-presentation-type
    ((type null) stream plural-count)
  (declare (ignore plural-count))
  (write-string "None" stream))

(define-presentation-method describe-presentation-type :after
    ((type complex) stream plural-count)
  (declare (ignore plural-count))
  (when parameters
    (write-string " whose components are " stream)
    (describe-presentation-type part-type stream t)))

(defun describe-number-range (low high base stream)
  (let ((low-number (alexandria:ensure-car low))
        (high-number (alexandria:ensure-car high))
        (*print-base* base))
    (cond ((and (eq low '*) (eq high '*)))
          ((eq low '*)
           (format stream " less than ~:[~;or equal to ~]~S" (atom high) high-number))
          ((eq high '*)
           (format stream " greater than ~:[~;or equal to ~]~S" (atom low) low-number))
          ((eq (atom low) (atom high))
           (format stream " between ~S and ~S~:[ (exclusive)~;~]"
                   low-number high-number (atom low)))
          (t
           (format stream " ~:[>~;>=~] ~S and ~:[<~;<=~] ~S"
                   (atom low) low-number (atom high) high-number)))))

(define-presentation-method describe-presentation-type :after
    ((type real) stream plural-count)
  (declare (ignore plural-count))
  (describe-number-range low high base stream)
  (unless (= base 10)
    (format stream " in base ~D" base)))

(define-presentation-method describe-presentation-type
    ((type string) stream plural-count)
  (default-describe-presentation-type "string" stream plural-count)
  (unless (eq length '*)
    (format stream " of length ~D" length)))

(define-presentation-method describe-presentation-type
    ((type completion) stream plural-count)
  (flet ((name (element)
           (funcall name-key element)))
    (if (= (length sequence) 1)
        (default-describe-presentation-type
         (name (elt sequence 0)) stream (if (eql plural-count 1) nil plural-count))
        (progn
          (case plural-count
            ((nil 1)   (write-string "one of " stream))
            ((t)       (write-string "one or more of " stream))
            (otherwise (format stream "~R of " plural-count)))
          (write-enumeration sequence "or" stream
                             (lambda (element)
                               (write-string (name element) stream)))))))

(define-presentation-method describe-presentation-type
    ((type subset-completion) stream plural-count)
  (default-describe-presentation-type "subset" stream plural-count)
  (write-string " of " stream)
  (write-enumeration sequence "and" stream
                     (lambda (element)
                       (write-string (funcall name-key element) stream))))

(define-presentation-method describe-presentation-type :after
    ((type sequence) stream plural-count)
  (declare (ignore plural-count))
  (write-string " of " stream)
  (describe-presentation-type element-type stream t))

(define-presentation-method describe-presentation-type
    ((type sequence-enumerated) stream plural-count)
  (declare (ignore plural-count))
  (if (and types (every (alexandria:curry #'equal (first types)) (rest types)))
      (describe-presentation-type (first types) stream (length types))
      (write-enumeration types "and" stream
                         (lambda (type)
                           (describe-presentation-type type stream 1)))))

(define-presentation-method describe-presentation-type
    ((type or) stream plural-count)
  (write-enumeration types "or" stream
                     (lambda (type)
                       (describe-presentation-type type stream plural-count))))

(define-presentation-method describe-presentation-type
    ((type and) stream plural-count)
  (labels ((describe-condition (type negatedp)
             (with-presentation-type-decoded (name parameters) type
               (case name
                 (not
                  (describe-condition (first parameters) (not negatedp)))
                 (satisfies
                  (format stream " that ~:[satisfies~;doesn't satisfy~] ~S"
                          negatedp (first parameters)))
                 (otherwise
                  (format stream " that is~:[~; not~] " negatedp)
                  (describe-presentation-type type stream 1))))))
    (describe-presentation-type (first types) stream plural-count)
    (loop for (type . more) on (rest types)
          do (describe-condition type nil)
             (when more
               (write-string " and" stream)))))
