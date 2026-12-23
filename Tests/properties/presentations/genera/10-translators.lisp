(define-command-table probe-table :inherit-from nil)
(define-gesture-name :probe-left :pointer-button (:left))
(define-presentation-translator probe-any
    (integer integer probe-table :gesture t) (object) object)
(define-presentation-translator probe-left
    (integer integer probe-table :gesture :probe-left) (object) object)
(define-presentation-translator probe-nil
    (integer integer probe-table :gesture nil) (object) object)
(define-presentation-translator probe-from
    ((integer * 2) string probe-table :gesture :probe-left) (object)
  (format nil "~D" object))
(define-presentation-translator probe-tested
    (integer symbol probe-table :gesture :probe-left
             :tester ((object) (integerp object))) (object)
  (if (< object 5) :small object))
(define-presentation-translator probe-not-definitive
    (integer real probe-table :gesture :probe-left
             :tester ((object) (integerp object)) :tester-definitive nil) (object)
  (* 10 object))
(define-presentation-translator probe-definitive
    (integer real probe-table :gesture :probe-left
             :tester ((object) (integerp object)) :tester-definitive t) (object)
  (* 10 object))
(define-presentation-translator probe-default-tester
    (integer real probe-table :gesture :probe-left) (object)
  (* 10 object))
(defun probe-find (name from to)
  (or (find name (find-presentation-translators from to 'probe-table)
            :key #'(lambda (translator) (slot-value translator 'clim-internals::name)))
      (error "not found")))
(defun probe-event (button modifiers)
  (make-instance 'pointer-button-press-event
                 :sheet nil :x 0 :y 0 :button button :modifier-state modifiers))
(defun probe-test (name object type from to context &rest options)
  (and (apply #'test-presentation-translator (probe-find name from to)
              (make-instance 'standard-presentation :object object :type type)
              context nil nil 0 0 options)
       t))
(probe
 (length (find-presentation-translators 'integer 'integer 'probe-table))
 (probe-test 'probe-any 0 'integer 'integer 'integer 'integer
             :event (probe-event +pointer-left-button+ 0))
 (probe-test 'probe-any 0 'integer 'integer 'integer 'integer
             :event (probe-event +pointer-right-button+ +shift-key+))
 (probe-test 'probe-any 0 'integer 'integer 'integer 'integer :modifier-state +shift-key+)
 (probe-test 'probe-left 0 'integer 'integer 'integer 'integer
             :event (probe-event +pointer-left-button+ 0))
 (probe-test 'probe-left 0 'integer 'integer 'integer 'integer
             :event (probe-event +pointer-right-button+ 0))
 (probe-test 'probe-nil 0 'integer 'integer 'integer 'integer
             :event (probe-event +pointer-left-button+ 0))
 (probe-test 'probe-from 0 'integer 'integer 'string 'string :for-menu t)
 (probe-test 'probe-from 5 'integer 'integer 'string 'string :for-menu t)
 (probe-test 'probe-from 0 '(integer 0 9) 'integer 'string 'string :for-menu t)
 (probe-test 'probe-left 0 'integer 'integer 'integer '(integer * 2) :for-menu t)
 (probe-test 'probe-left 5 'integer 'integer 'integer '(integer * 2) :for-menu t)
 (probe-test 'probe-not-definitive 0 'integer 'integer 'real '(real * 2) :for-menu t)
 (probe-test 'probe-not-definitive 5 'integer 'integer 'real '(real * 2) :for-menu t)
 (probe-test 'probe-definitive 5 'integer 'integer 'real '(real * 2) :for-menu t)
 (probe-test 'probe-default-tester 0 'integer 'integer 'real '(real * 2) :for-menu t)
 (probe-test 'probe-default-tester 5 'integer 'integer 'real '(real * 2) :for-menu t))
