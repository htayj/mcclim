(defun symbol-kinds (symbol)
  (append
    (cond ((special-operator-p symbol) '(:special-operator))
          ((macro-function symbol) '(:macro))
          ((not (fboundp symbol)) '())
          ((typep (fdefinition symbol) 'generic-function) '(:generic-function))
          (t '(:function)))
    (when (ignore-errors (fboundp `(setf ,symbol))) '(:setf-function))
    (cond ((constantp symbol) '(:constant))
          ((boundp symbol) '(:variable)))
    (let ((class (find-class symbol nil)))
      (when class (list :class (class-name (class-of class)))))
    (when (ignore-errors (clim:find-presentation-type-class symbol nil))
      '(:presentation-type))))

(defun external-symbols (package)
  (let ((symbols '()))
    (do-external-symbols (symbol package)
      (pushnew symbol symbols))
    (sort symbols #'string< :key #'symbol-name)))

(defun write-symbol-dump (pathname package-names)
  (with-open-file (stream pathname :direction :output)
    (let ((*print-base* 10) (*print-radix* nil) (*print-pretty* nil))
      (mapcar
        #'(lambda (name)
            (let ((symbols (external-symbols (find-package name))))
              (dolist (symbol symbols)
                (oracle::write-portable
                  (list name (symbol-name symbol)
                        :home (package-name (symbol-package symbol))
                        :kinds (symbol-kinds symbol)
                        :arglist (when (fboundp symbol)
                                   (list (ignore-errors
                                           (values (scl:arglist symbol))))))
                  stream)
                (terpri stream))
              (list name (length symbols))))
        package-names))))

(write-symbol-dump "DIS-EMB-HOST:/work/mcclim-oracle/res/symbols.sexp"
                   '("CLIM" "CLIM-SYS" "CLIM-LISP" "CLIM-SILICA"))
