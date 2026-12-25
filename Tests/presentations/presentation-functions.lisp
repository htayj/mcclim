(cl:in-package #:clim-tests)
(in-suite :mcclim.presentations)

;;; Presentation methods depend on the presentation generic function
;;; being defined during macroexpansion of the method macros.
;;; Ultimately we'd like to fix this inconvenience.

(define-presentation-generic-function %pgf1 pgf1
  (climi::type-key type))

(test pgf-specializers
  (finishes
    (define-default-presentation-method pgf1 (type)    (list :default type))
    (define-presentation-method pgf1 ((type (eql t)))  (list :eql-t   type))
    (define-presentation-method pgf1 ((type symbol))   (list :symbol  type))
    (define-presentation-method pgf1 ((type sequence)) (list :seq-int type)))
  (macrolet ((call-spec (spec)
               `(funcall-presentation-generic-function pgf1 ',spec)))
    (is (equal '(:default         expression) (call-spec         expression)))
    (is (equal '(:eql-t                    t) (call-spec                  t)))
    (is (equal '(:symbol              symbol) (call-spec             symbol)))
    (is (equal '(:seq-int (sequence integer)) (call-spec (sequence integer))))))

(define-presentation-type pgf-warning.type1 ())
(define-presentation-type pgf-warning.type2 (arg1)      :options (arg1 arg2))
(define-presentation-type pgf-warning.type3 (type arg1) :options (arg1 arg2))
(define-presentation-type pgf-warning.type4 ()          :options (type))
(macrolet ((define-it (name args)
             `(define-presentation-generic-function ,(gensym) ,name ,args)))
  (define-it pgf-warning.fn1 (climi::type-key type))
  (define-it pgf-warning.fn2 (climi::type-key climi::parameters type))
  (define-it pgf-warning.fn3 (climi::type-key climi::parameters climi::options type)))

(test pgf-warning
  (macrolet ((signals-style-warning (expected form)
               (let ((fail1 "~%~S~%~% not expected to signal STYLE-WARNING")
                     (fail2 "~%~S~%~% expected to signal STYLE-WARNING"))
                 `(let ((sig nil))
                    (handler-bind ((style-warning
                                     (lambda (c)
                                       (setf sig t)
                                       (muffle-warning c))))
                      (compile nil '(lambda () ,form))
                      (if (eq sig ,expected)
                          (pass)
                          (if sig
                              (fail ,fail1 ',form)
                              (fail ,fail2 ',form))))))))
    ;; method/parameters/options doesn't coincide
    (signals-style-warning
     nil (define-presentation-method pgf-warning.fn1
             ((type pgf-warning.type1))))
    (signals-style-warning
     nil (define-presentation-method pgf-warning.fn2
             ((type pgf-warning.type1))))
    (signals-style-warning
     nil (define-presentation-method pgf-warning.fn3
             ((type pgf-warning.type1))))
    ;; parameters/options coincide
    (signals-style-warning
     nil (define-presentation-method pgf-warning.fn1
             ((type pgf-warning.type2))))
    (signals-style-warning
     nil (define-presentation-method pgf-warning.fn2
             ((type pgf-warning.type2))))
    (signals-style-warning
     t (define-presentation-method pgf-warning.fn3
           ((type pgf-warning.type2))))
    ;; method/parameters and parameters/options coincide
    (signals-style-warning
     nil (define-presentation-method pgf-warning.fn1
             ((type pgf-warning.type3))))
    (signals-style-warning
     t (define-presentation-method pgf-warning.fn2
             ((type pgf-warning.type3))))
    (signals-style-warning
     t (define-presentation-method pgf-warning.fn3
           ((type pgf-warning.type3))))
    ;; method/options coincide
    (signals-style-warning
     nil (define-presentation-method pgf-warning.fn1
             ((type pgf-warning.type4))))
    (signals-style-warning
     nil (define-presentation-method pgf-warning.fn2
           ((type pgf-warning.type4))))
    (signals-style-warning
     t (define-presentation-method pgf-warning.fn3
           ((type pgf-warning.type4))))))

(define-presentation-generic-function
    pgf-regression-test.1 pgf-regression-test.1
  (climi::type-key climi::parameters  type))

(define-presentation-method pgf-regression-test.1 ((type (eql t)))
  (list :eql-t type))

;;; This call triggered a no-applicable-method error on a function
;;; PRESENTATION-PTYPE-SUPERS, because there was no definition for the
;;; presentation type T. This is because MASSAGED-TYPE was not fixed
;;; to the PRESENTATION-TYPE-OF of the object (MASSAGED-TYPE is bound
;;; only when the generic function has specified PARAMETERS/OPTIONS.
(test pgf-regression-test.1
  (finishes (funcall-presentation-generic-function pgf-regression-test.1 t)))

(define-presentation-method presentation-default-preprocessor
    (default (type even-default) &key default-type)
  (declare (ignore default-type))
  (values (* 2 (floor default 2)) type))

(test presentation-default-preprocessor.function
  (flet ((check (expected &rest arguments)
           (is (equal expected
                      (multiple-value-list
                       (apply #'presentation-default-preprocessor arguments))))))
    (check '(5 integer) 5 'integer)
    (check '(5 real) 5 'integer :default-type 'real)
    (check '(4 even-default) 5 'even-default :default-type 'integer)
    (check '((5) (sequence integer)) '(5) '(sequence integer))
    (check '(nil (sequence integer)) nil '(sequence integer))
    (check '((5) (sequence integer)) 5 '(sequence integer))
    (check '((5) (sequence integer)) 5 '(sequence real) :default-type 'integer))
  (let ((type '((pathname) :default-type "c")))
    (is (string= "a.c" (file-namestring
                        (presentation-default-preprocessor #p"a.b" type)))))
  (is (string= "a.b" (file-namestring
                      (presentation-default-preprocessor
                       #p"a.b" '((pathname) :default-type "c" :merge-default nil))))))

(test presentation-default-preprocessor.accept
  "ACCEPT calls the method for a default, ACCEPT-FROM-STRING does not."
  (flet ((accept-text (text &rest options)
           (with-input-from-string (stream text)
             (values (apply #'accept 'even-default :stream stream :prompt nil options)))))
    (is (eql 4 (accept-text "" :default 5)))
    (is (eql 7 (accept-text "7" :default 5)))
    (is (eql 7 (accept-text "7"))))
  (is (eql 5 (accept-from-string 'even-default "" :default 5))))

(define-application-frame presentation-parent-frame () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil))
  (:layouts (default canvas)))

(test with-output-as-presentation.parent
  (let* ((port (find-port :server-path '(:null)))
         (frame (make-application-frame 'presentation-parent-frame
                                        :frame-manager (find-frame-manager :port port))))
    (unwind-protect
         (progn
           (enable-frame frame)
           (dolist (sensitivep '(t nil))
             (let ((stream (find-pane-named frame 'canvas))
                   (parent (make-instance 'standard-sequence-output-record))
                   (climi::*allow-sensitive-inferiors* sensitivep))
               (with-output-as-presentation (stream 1 'integer :parent parent))
               (is (= 1 (output-record-count parent))))))
      (destroy-frame frame)
      (destroy-port port))))

(define-presentation-type quiet-type ())

(test presentation-methods.keyword-arguments
  "A method need not name the keyword arguments of the generic function."
  (finishes
    (eval '(define-presentation-method present
            (object (type quiet-type) stream (view textual-view) &key)
            (format stream "<~A>" object)))
    (eval '(define-presentation-method accept
            ((type quiet-type) stream (view textual-view) &key)
            (read-char stream))))
  (is (string= "<1>" (present-to-string 1 'quiet-type :acceptably t)))
  (is (eql #\a (accept-from-string 'quiet-type "a" :default 1)))
  (is (subsetp '(climi::acceptably climi::for-context-type)
               (c2mop:generic-function-lambda-list #'climi::present-method))))

(defvar *shown-help* '())

(define-presentation-method accept
    ((type asked-type) stream (view textual-view) &key)
  (setf *shown-help*
        (loop for (nil help) in climi::*accept-help*
              collect (if (stringp help)
                          help
                          (with-output-to-string (stream)
                            (funcall help stream :help "")))))
  (values (parse-integer (read-token stream)) type))

(test accept.default-help
  (flet ((check (expected type)
           (let ((*shown-help* '()))
             (accept-from-string type "5")
             (is (equal expected *shown-help*)))))
    (check '("You are being asked to enter an asked type.") 'asked-type)
    (check '("You are being asked to enter a sequence of asked types.")
           '(sequence asked-type))
    (with-accept-help ((:top-level-help "Mine"))
      (check '("Mine") 'asked-type))
    (with-accept-help ((:subhelp "More"))
      (check '("You are being asked to enter an asked type." "More") 'asked-type))))

(defvar *descriptions* 0)

(define-presentation-method describe-presentation-type :after
    ((type asked-type) stream plural-count)
  (declare (ignore stream plural-count))
  (incf *descriptions*))

(define-application-frame accept-help-frame () ()
  (:menu-bar nil)
  (:panes (typed :interactor :scroll-bars nil))
  (:layouts (default typed)))

(test accept.help-gesture
  "The Help key shows the default help and leaves the input alone."
  (let* ((port (find-port :server-path '(:null)))
         (frame (make-application-frame 'accept-help-frame
                                        :frame-manager (find-frame-manager :port port))))
    (unwind-protect
         (flet ((descriptions (&rest keys)
                  (let ((pane (find-pane-named frame 'typed))
                        (*application-frame* frame)
                        (*descriptions* 0))
                    (loop for (name character) in keys
                          do (climi::stream-append-gesture
                              pane (make-instance 'key-press-event
                                                  :sheet pane :key-name name
                                                  :key-character character
                                                  :modifier-state 0)))
                    (is (eql 5 (accept 'asked-type :stream pane :prompt nil)))
                    *descriptions*)))
           (enable-frame frame)
           (is (< (descriptions '(:|5| #\5) '(:return #\Return))
                  (descriptions '(:f1 nil) '(:|5| #\5) '(:return #\Return)))))
      (destroy-frame frame)
      (destroy-port port))))
