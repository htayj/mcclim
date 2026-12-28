;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2001 by Tim Moore <moore@bricoworks.com>
;;;
;;; ---------------------------------------------------------------------------
;;;

(in-package #:clim-internals)

(defun setf-name-p (name)
  (typep name '(cons (eql setf) (cons symbol null))))

;;; Many implementations complain if a defsetf definition and a setf function
;;; exist for the same place. Time to stop fighting that...

(defun make-setf*-gfn-name (function-name)
  (let* ((name-sym (cadr function-name)))
    `(setf ,(intern (format nil ".~A-~A."
                            (symbol-name name-sym)
                            (symbol-name '#:star))
                    (symbol-package name-sym)))))

(defmacro defgeneric* (fun-name lambda-list &body options)
  "Defines a SETF* generic function.  FUN-NAME is a SETF function
name.  The last required argument is the single argument to the function in a
SETF place form; the other arguments are values collected from the
SETF new value form."
  (unless (setf-name-p fun-name)
    (error "~S is not a valid name for a SETF* generic function." fun-name))
  (let* ((required (alexandria:parse-ordinary-lambda-list lambda-list))
         (store-count (1- (length required)))
         (accessor (second fun-name))
         (gf (make-setf*-gfn-name fun-name)))
    `(progn
       (define-setf-expander ,accessor (object &rest arguments)
         (let* ((forms (cons object arguments))
                (temps (alexandria:make-gensym-list (length forms)))
                (stores (alexandria:make-gensym-list ,store-count)))
           (values temps forms stores
                   (list* 'funcall '(function ,gf) (append stores temps))
                   (cons ',accessor temps))))
       (defgeneric ,gf ,lambda-list ,@options))))

(defmacro defmethod* (name lambda-list &body body)
  "Defines a SETF* method.  NAME is a SETF function name.  Otherwise,
like DEFMETHOD except there must exist a corresponding DEFGENERIC* form."
  (unless (setf-name-p name)
    (error "~S is not a valid name for a SETF* generic function." name))
  `(defmethod ,(make-setf*-gfn-name name) ,lambda-list ,@body))
