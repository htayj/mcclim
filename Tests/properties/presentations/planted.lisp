(cl:in-package #:clim-properties)

(define-planted-defect presentations.integer-ignores-high-bound
    (:suite :mcclim.properties.presentations :function climi::number-subtypep)
  (lambda (low high super-low super-high integerp)
    (declare (ignore super-high))
    (call-original low high super-low '* integerp)))

(define-planted-defect presentations.numbers-read-in-octal
    (:suite :mcclim.properties.presentations :function climi::accept-using-read)
  (lambda (stream type &rest arguments)
    (let ((*read-base* 8))
      (apply #'call-original stream type arguments))))

(define-planted-defect presentations.sequence-printed-with-semicolons
    (:suite :mcclim.properties.presentations :function climi::%present)
  (lambda (type-key object type &rest arguments)
    (apply #'call-original type-key object
           (if (typep type '(cons (eql sequence)))
               (list type :separator #\;)
               type)
           arguments)))

(define-planted-defect presentations.member-tested-with-eq
    (:suite :mcclim.properties.presentations :function climi::%presentation-typep)
  (lambda (type-key object type)
    (call-original
     type-key object
     (if (and (stringp object) (eq (presentation-type-name type) 'completion))
         (climi::with-presentation-type-decoded (name parameters options) type
           (destructuring-bind (sequence &rest keys) parameters
             `((,name ,sequence :test eq ,@keys) ,@options)))
         type))))

(define-planted-defect presentations.tester-ignored
    (:suite :mcclim.properties.presentations :function climi::tester)
  (lambda (translator)
    (declare (ignore translator))
    nil))

(define-planted-defect presentations.low-order-priority-ignored
    (:suite :mcclim.properties.presentations :function climi::priority)
  (lambda (translator)
    (* 10 (floor (call-original translator) 10))))

(define-planted-defect presentations.translator-cache-kept
    (:suite :mcclim.properties.presentations :function climi::invalidate-translator-caches)
  (lambda ()
    0))

(define-planted-defect presentations.description-drops-the-high-bound
    (:suite :mcclim.properties.presentations :function climi::describe-number-range)
  (lambda (low high base stream)
    (declare (ignore high))
    (call-original low '* base stream)))
