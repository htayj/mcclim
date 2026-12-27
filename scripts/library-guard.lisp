(in-package "FORK-SCRIPTS")

(eval-when (:compile-toplevel :load-toplevel :execute)
  (require "SB-INTROSPECT"))

(defun map-library-symbols (function)
  "Call FUNCTION with each symbol that belongs to a package other than those of SBCL,
which are locked, and that of the scripts."
  (dolist (package (list-all-packages))
    (unless (or (sb-ext:package-locked-p package)
                (member (package-name package) '("KEYWORD" "FORK-SCRIPTS") :test #'string=))
      (do-symbols (symbol package)
        (when (eq package (symbol-package symbol))
          (funcall function symbol))))))

(defun function-definitions (name)
  (when (fboundp name)
    (let ((function (or (and (symbolp name) (macro-function name))
                        (fdefinition name))))
      (list* function
             (when (typep function 'generic-function)
               (copy-list (sb-mop:generic-function-methods function)))))))

(defun definition-files (name kind)
  (remove nil (mapcar #'sb-introspect:definition-source-pathname
                      (sb-introspect:find-definition-sources-by-name name kind))))

(defun definitions ()
  "A table of all definitions outside SBCL: functions, macros and methods by themselves,
the others by the file that they come from."
  (let ((table (make-hash-table :test #'equal)))
    (map-library-symbols
     (lambda (symbol)
       (dolist (name (list symbol `(setf ,symbol)))
         (let ((functions (function-definitions name)))
           (when functions
             (setf (gethash (list name :function) table) functions)))
         (let ((files (definition-files name :generic-function)))
           (when files
             (setf (gethash (list name :generic-function) table) files))))
       (dolist (kind '(:class :structure :condition :type :variable :constant :symbol-macro
                       :setf-expander :method-combination :compiler-macro))
         (let ((files (definition-files symbol kind)))
           (when files
             (setf (gethash (list symbol kind) table) files))))))
    table))

(defun replaced-definitions (before)
  "The name and kind of each definition in the table BEFORE that is no longer there. New
methods and new names replace nothing."
  (let ((after (definitions))
        (replaced '()))
    (maphash (lambda (key definitions)
               (unless (subsetp definitions (gethash key after) :test #'equal)
                 (push key replaced)))
             before)
    (sort replaced #'string< :key #'prin1-to-string)))
