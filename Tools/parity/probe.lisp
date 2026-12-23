(load (merge-pathnames "../../scripts/setup.lisp" *load-truename*))

(asdf:load-system "mcclim")
(require "sb-introspect")
(require "sb-cltl2")

(defpackage "PARITY-PROBE"
  (:use "COMMON-LISP")
  (:local-nicknames ("MOP" "CLOSER-MOP") ("INTROSPECT" "SB-INTROSPECT")))

(in-package "PARITY-PROBE")

(fork-scripts:assert-loaded-from-checkout)

;;; JSON. An object is (:object key value ...), an array is a list or vector.

(defun write-json-string (string stream)
  (write-char #\" stream)
  (loop for char across string
        do (case char
             ((#\" #\\) (write-char #\\ stream) (write-char char stream))
             (t (if (< 31 (char-code char) 127)
                    (write-char char stream)
                    (format stream "\\u~4,'0x" (char-code char))))))
  (write-char #\" stream))

(defun write-json (value stream)
  (etypecase value
    ((eql t) (write-string "true" stream))
    ((eql :false) (write-string "false" stream))
    (null (write-string "[]" stream))
    (string (write-json-string value stream))
    (integer (format stream "~D" value))
    ((cons (eql :object))
     (write-char #\{ stream)
     (loop for (key item . more) on (rest value) by #'cddr
           do (write-json-string key stream)
              (write-char #\: stream)
              (write-json item stream)
              (when more (write-char #\, stream)))
     (write-char #\} stream))
    (sequence
     (write-char #\[ stream)
     (let ((first t))
       (map nil (lambda (item)
                  (if first (setf first nil) (write-char #\, stream))
                  (write-json item stream))
            value))
     (write-char #\] stream))))

(defun bool (value) (if value t :false))

(defun object (&rest plist)
  (cons :object (loop for (key value) on plist by #'cddr
                      when value append (list key value))))

;;; Names

(defun symbol-label (symbol)
  (let ((name (string-downcase (symbol-name symbol))))
    (if (symbol-package symbol)
        name
        (string-right-trim "0123456789" name))))

(defun qualified-name (symbol)
  (cond ((not (symbolp symbol)) (string-downcase (princ-to-string (type-of symbol))))
        ((symbol-package symbol)
         (format nil "~(~A:~A~)" (package-name (symbol-package symbol)) (symbol-name symbol)))
        (t (symbol-label symbol))))

(defun class-label (class)
  (let ((name (class-name class)))
    (if (typep name '(or symbol null)) (qualified-name name) "anonymous")))

;;; Source sites

(defvar *form-lines* (make-hash-table :test #'equal))

(defun top-level-form-lines (file)
  "The line on which each top-level form of FILE starts, in the order the
compiler numbers them."
  (or (gethash file *form-lines*)
      (setf (gethash file *form-lines*)
            (with-open-file (stream file :external-format :latin-1)
              (let ((offsets (let ((*read-suppress* t)
                                   (*package* (find-package "CL-USER")))
                               (loop for start = (progn (skip-comments stream)
                                                        (file-position stream))
                                     until (eq (read stream nil stream) stream)
                                     collect start)))
                    (line 1)
                    (position 0))
                (file-position stream 0)
                (map 'vector
                     (lambda (offset)
                       (loop while (< position offset)
                             do (when (char= (read-char stream) #\Newline) (incf line))
                                (incf position))
                       line)
                     offsets))))))

(defun skip-comments (stream)
  (loop for char = (peek-char t stream nil nil)
        while (eql char #\;)
        do (read-line stream nil nil)))

(defun source-site (source)
  (let ((file (introspect:definition-source-pathname source))
        (path (introspect:definition-source-form-path source)))
    (when (and file path (uiop:subpathp file fork-scripts:*root*) (probe-file file))
      (let ((lines (top-level-form-lines file)))
        (when (< (first path) (length lines))
          (list (uiop:native-namestring (uiop:enough-pathname file fork-scripts:*root*))
                (aref lines (first path))))))))

(defun site (name &rest types)
  (dolist (type types)
    (let ((sites (remove nil (mapcar #'source-site
                                     (ignore-errors
                                      (introspect:find-definition-sources-by-name name type))))))
      (when sites
        (destructuring-bind (file line)
            (first (sort sites (lambda (a b)
                                 (if (string= (first a) (first b))
                                     (< (second a) (second b))
                                     (string< (first a) (first b))))))
          (return (format nil "~A:~D" file line)))))))

;;; Lambda lists

(defun key-label (parameter)
  (let ((name (if (consp parameter) (first parameter) parameter)))
    (symbol-label (if (consp name) (first name) name))))

(defun lambda-list-facts (lambda-list)
  (let ((mode :required) required optional keys rest has-key allow)
    (loop with tail = lambda-list
          until (null tail)
          do (when (atom tail)
               (setf rest (symbol-label tail))
               (return))
             (let ((item (pop tail)))
               (case item
                 (&optional (setf mode :optional))
                 ((&rest &body sb-int:&more)
                  (let ((name (pop tail)))
                    (setf rest (if (symbolp name) (symbol-label name) "rest"))))
                 (&key (setf mode :key has-key t))
                 (&allow-other-keys (setf allow t))
                 (&aux (setf mode :aux))
                 ((&whole &environment) (pop tail))
                 (t (ecase mode
                      (:required (push (if (consp item)
                                           (lambda-list-facts item)
                                           (symbol-label item))
                                       required))
                      (:optional (push (if (consp item)
                                           (if (consp (first item))
                                               (lambda-list-facts (first item))
                                               (symbol-label (first item)))
                                           (symbol-label item))
                                       optional))
                      (:key (push (key-label item) keys))
                      (:aux))))))
    (object "required" (reverse required) "optional" (reverse optional)
            "rest" rest "keys" (reverse keys)
            "has_key" (and has-key t) "allow" allow)))

(defun method-facts (function)
  (let (keys allow specializers)
    (dolist (method (mop:generic-function-methods function))
      (multiple-value-bind (method-keys method-allow) (function-keywords method)
        (setf keys (union keys (mapcar #'symbol-label method-keys) :test #'string=)
              allow (or allow method-allow)))
      (push (map 'list (lambda (specializer)
                         (if (typep specializer 'class) (class-label specializer) "eql"))
                 (mop:method-specializers method))
            specializers))
    (list "method_keys" (sort keys #'string<)
          "method_allow" allow
          "methods" (sort (remove-duplicates specializers :test #'equal)
                          #'string< :key (lambda (names) (format nil "~{~A ~}" names))))))

(defun function-facts (name)
  (when (and (fboundp name) (not (and (symbolp name) (special-operator-p name))))
    (let* ((macro (and (symbolp name) (macro-function name)))
           (function (or macro (fdefinition name)))
           (generic (typep function 'generic-function)))
      (apply #'object
             "type" (cond (macro "macro") (generic "generic") (t "function"))
             "lambda" (lambda-list-facts (introspect:function-lambda-list
                                          (if macro name function)))
             "site" (if generic
                        (site name :generic-function :method)
                        (site name :function :macro))
             (when generic (method-facts function))))))

(defun setf-star-name (symbol)
  (let ((name (and (symbol-package symbol)
                   (find-symbol (format nil ".~A-STAR." (symbol-name symbol))
                                (symbol-package symbol)))))
    (and name (list 'setf name))))

(defun setf-facts (symbol)
  (or (function-facts (list 'setf symbol))
      (let ((star (setf-star-name symbol)))
        (when (and star (fboundp star))
          (append (function-facts star) (list "star" t))))
      (when (sb-int:info :setf :expander symbol)
        (object "type" "setf-expander"
                "site" (site symbol :setf-expander)))))

;;; Everything else a symbol can name

(defun variable-facts (symbol)
  (let ((kind (sb-cltl2:variable-information symbol)))
    (when (or (boundp symbol) (member kind '(:special :constant :symbol-macro :global)))
      (object "type" (if kind (string-downcase kind) "special")
              "bound" (bool (or (boundp symbol) (eq kind :symbol-macro)))
              "site" (site symbol :variable :constant :symbol-macro)))))

(defun initargs (class)
  (let ((names (mapcan (lambda (slot) (copy-list (mop:slot-definition-initargs slot)))
                       (mop:class-slots class)))
        allow)
    (setf names (append (mapcar #'first (mop:class-default-initargs class)) names))
    (dolist (gf (list #'initialize-instance #'shared-initialize))
      (dolist (method (mop:generic-function-methods gf))
        (when (member (first (mop:method-specializers method))
                      (mop:class-precedence-list class))
          (multiple-value-bind (keys method-allow) (function-keywords method)
            (setf names (append keys names) allow (or allow method-allow))))))
    (values (sort (remove-duplicates (mapcar #'symbol-label names) :test #'string=) #'string<)
            allow)))

(defun class-facts (symbol)
  (let ((class (find-class symbol nil)))
    (when class
      (ignore-errors (mop:ensure-finalized class))
      (let ((cpl (when (mop:class-finalized-p class)
                   (mapcar #'class-label (mop:class-precedence-list class)))))
        (multiple-value-bind (names allow)
            (when (and cpl (typep class 'standard-class)) (initargs class))
          (object "metaclass" (string-downcase (type-of class))
                  "cpl" cpl
                  "protocol" (equal (documentation class t) "CLIM protocol class")
                  "initargs" names
                  "absorbs" (and allow t)
                  "site" (site symbol :class :condition :structure)))))))

(defun presentation-type-facts (symbol)
  (let ((type (gethash symbol climi::*presentation-type-table*)))
    (cond (type
           (object "type" "type"
                   "parameters" (lambda-list-facts (climi::parameters type))
                   "options" (mapcar #'key-label (climi::options type))
                   "supertypes" (mapcar #'string-downcase
                                        (remove-if-not
                                         #'symbolp
                                         (mapcar #'climi::type-name
                                                 (climi::presentation-ptype-supers type))))))
          ((gethash symbol climi::*presentation-type-abbreviations*)
           (object "type" "abbreviation")))))

(defun presentation-function-facts (symbol)
  (let ((info (gethash symbol climi::*presentation-gf-table*)))
    (when info
      (object "lambda" (lambda-list-facts
                        (set-difference-in-order (climi::lambda-list info)
                                                 (list (climi::type-key-arg info)
                                                       (climi::parameters-arg info)
                                                       (climi::options-arg info))))
              "site" (site (climi::generic-function-name info) :generic-function)))))

(defun set-difference-in-order (list excluded)
  (remove-if (lambda (item) (and item (member item excluded))) list))

(defun type-facts (symbol)
  (when (and (null (find-class symbol nil)) (sb-int:info :type :expander symbol))
    (object "site" (site symbol :type))))

(defun symbol-facts (symbol external-in)
  (object "name" (string-downcase (symbol-name symbol))
          "package" (string-downcase (package-name (symbol-package symbol)))
          "external_in" external-in
          "function" (function-facts symbol)
          "setf" (setf-facts symbol)
          "variable" (variable-facts symbol)
          "class" (class-facts symbol)
          "type" (type-facts symbol)
          "ptype" (presentation-type-facts symbol)
          "pfunction" (presentation-function-facts symbol)
          "command_table" (and (gethash symbol climi::*command-tables*) t)))

(defun server-path-facts (type &rest path-options)
  "Whether a backend claims the port type TYPE, and whether its server path
parser takes the options the spec lists for it."
  (let ((method (find-method #'clim-backend:find-port-type '()
                             (list (mop:intern-eql-specializer type)) nil)))
    (when method
      (let ((parser (nth-value 1 (clim-backend:find-port-type type))))
        (object "site" (format nil "~{~A:~D~}"
                               (source-site (introspect:find-definition-source method)))
                "accepts_options" (bool (ignore-errors
                                         (funcall parser (cons type path-options)))))))))

(defun checkout-packages ()
  (sort (remove-if-not
         (lambda (package)
           (or (string= (package-name package) "CLIM-LISP")
               (let ((source (ignore-errors (introspect:find-definition-source package))))
                 (and source
                      (introspect:definition-source-pathname source)
                      (uiop:subpathp (introspect:definition-source-pathname source)
                                     fork-scripts:*root*)))))
         (list-all-packages))
        #'string< :key #'package-name))

(let ((symbols (make-hash-table :test #'eq))
      (packages (checkout-packages)))
  (dolist (package packages)
    (do-external-symbols (symbol package)
      (push (string-downcase (package-name package)) (gethash symbol symbols))))
  (do-symbols (symbol "CLIM-INTERNALS")
    (when (eq (symbol-package symbol) (find-package "CLIM-INTERNALS"))
      (unless (gethash symbol symbols) (setf (gethash symbol symbols) '()))))
  (with-open-file (stream (uiop:getenv "PARITY_FACTS")
                          :direction :output :if-exists :supersede)
    (write-json
     (object "sbcl" (lisp-implementation-version)
             "packages" (mapcar (lambda (package) (string-downcase (package-name package)))
                                packages)
             "server_paths" (let ((x-options '(:host "localhost" :display-id 0 :screen-id 0)))
                              (object ":clx" (apply #'server-path-facts :clx x-options)
                                      ":motif" (apply #'server-path-facts :motif x-options)
                                      ":openlook" (apply #'server-path-facts :openlook x-options)
                                      ":genera" (server-path-facts :genera :screen nil)))
             "drawing_options" (lambda-list-facts
                                (introspect:function-lambda-list
                                 'climi::do-graphics-with-options-internal))
             "symbols" (let (facts)
                         (maphash (lambda (symbol external-in)
                                    (push (symbol-facts symbol (sort external-in #'string<))
                                          facts))
                                  symbols)
                         (sort facts #'string<
                               :key (lambda (fact)
                                      (concatenate 'string (third fact) " " (fifth fact))))))
     stream))
  (format t "~&Probed ~D symbols in ~D packages.~%"
          (hash-table-count symbols) (length packages)))
