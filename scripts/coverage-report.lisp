(load (merge-pathnames "setup.lisp" *load-truename*))
(in-package "FORK-SCRIPTS")

;;; The packages must exist to read the sources.
(let ((*standard-output* (make-broadcast-stream))
      (*error-output* (make-broadcast-stream)))
  (handler-bind ((warning #'muffle-warning))
    (dolist (system '("mcclim" "mcclim-clx" "mcclim-clx-fb" "mcclim-sdl2" "mcclim-svg"
                      "mcclim-raster-image" "mcclim-null" "clim-pdf" "clim-postscript"))
      (asdf:load-system system))))
(assert-loaded-from-checkout)

(defvar *directory* (uiop:ensure-directory-pathname (uiop:getenv "MCCLIM_COVERAGE")))
(defvar *parts* '("Silex/" "Toolkits/CLIM/" "Backends/"))

(defstruct (measured (:conc-name m-))
  file kind name details state tier inline-p mentions examples expressions symbols)

;;; Definitions in the sources

(defun toplevel-forms (file)
  (let ((*package* (find-package "COMMON-LISP-USER")))
    (with-open-file (stream file :external-format :utf-8)
      (loop for form = (read stream nil stream)
            until (eq form stream)
            when (and (consp form) (eq (car form) 'in-package))
              do (setf *package* (or (find-package (second form)) *package*))
            collect form))))

(defun proper-list-p (form)
  (and (consp form) (null (cdr (last form)))))

(defun details (qualifiers lambda-list)
  (let ((*print-pretty* nil))
    (format nil "~{~(~S~) ~}~(~S~)" qualifiers
            (loop for item in lambda-list
                  until (member item lambda-list-keywords)
                  collect (if (and (consp item) (consp (cdr item))) (second item) t)))))

(defun map-definitions (function form path)
  "Call FUNCTION with kind, name, details, path and index of the body of each function and
method that FORM, which is at PATH in its file, defines."
  (when (proper-list-p form)
    (let ((head (if (symbolp (car form)) (symbol-name (car form)) "")))
      (cond ((member head '("DEFUN" "DEF-STREAM-METHOD" "DEFINE-INPUT-EDITOR-COMMAND"
                            "DEFINE-SDL2-REQUEST" "DEFINE-SDL2-HANDLER")
                     :test #'string=)
             (funcall function (string-downcase head) (second form) "" path 3 form))
            ((member head '("DEFMETHOD" "DEFMETHOD*" "DEFINE-PRESENTATION-METHOD"
                            "DEFINE-DEFAULT-PRESENTATION-METHOD")
                     :test #'string=)
             (let ((index (position-if #'listp form :start 2)))
               (when index
                 (funcall function (string-downcase head) (second form)
                          (details (subseq form 2 index) (nth index form))
                          path (1+ index) form))))
            ((string= head "DEFGENERIC")
             (loop for option in form
                   for index from 0
                   for at = (and (proper-list-p option) (eq (car option) :method)
                                 (position-if #'listp option :start 1))
                   when at
                     do (funcall function "defmethod" (second form)
                                 (details (subseq option 1 at) (nth at option))
                                 (append path (list index)) (1+ at) option)))
            ((uiop:string-prefix-p "DEF" head))
            (t
             (loop for part in form
                   for index from 0
                   do (map-definitions function part (append path (list index)))))))))

(defun symbols-in (form)
  (let ((symbols '()))
    (labels ((walk (form)
               (loop while (consp form)
                     do (walk (pop form)))
               (when (and form (symbolp form))
                 (pushnew form symbols))))
      (walk form))
    symbols))

(defun plain-name (name)
  (if (consp name) (second name) name))

(defun tier (name)
  (flet ((exported-p (package)
           (multiple-value-bind (symbol status) (find-symbol (string (plain-name name)) package)
             (and (eq status :external) (eq symbol (plain-name name))))))
    (cond ((or (exported-p "CLIM") (exported-p "CLIM-SYS")) 1)
          ((exported-p "CLIM-EXTENSIONS") 2)
          ((exported-p "CLIM-BACKEND") 3))))

(defun inline-p (name)
  (and (sb-int:info :function :inlinep name) t))

(defun template-p (name)
  (or (not (symbolp (plain-name name)))
      (and (consp name) (not (eq (car name) 'setf)))))

(defun measured-definitions (file paths bits)
  (let ((records (make-hash-table))
        (definitions '()))
    (loop for path across paths
          for bit across bits
          for (number . rest) = (reverse path)
          do (push (cons rest bit) (gethash number records)))
    (loop for form in (toplevel-forms (merge-pathnames file *root*))
          for number from 0
          do (map-definitions
              (lambda (kind name details path body definition)
                (unless (template-p name)
                  (let ((found (loop with depth = (length path)
                                     for (record . bit) in (gethash number records)
                                     when (and (> (length record) depth)
                                               (equal path (subseq record 0 depth))
                                               (>= (nth depth record) body))
                                       collect bit)))
                    (push (make-measured
                           :file file :kind kind :name name :details details
                           :state (cond ((null found) :unknown) ((find 1 found) :entered)
                                        (t :never))
                           :tier (tier name) :inline-p (inline-p name)
                           :expressions (length found)
                           :symbols (symbols-in (nthcdr body definition)))
                          definitions))))
              form '()))
    definitions))

;;; All parts together

(defun merged-parts ()
  (let ((table (make-hash-table :test #'equal))
        (parts (directory (merge-pathnames "*.coverage" *directory*))))
    (unless parts
      (error "There is no part in ~A" *directory*))
    (dolist (part parts)
      (loop for (file paths . bits) in (with-standard-io-syntax (uiop:read-file-form part))
            for known = (gethash file table)
            do (cond ((null known) (setf (gethash file table) (cons paths (copy-seq bits))))
                     ((equalp (car known) paths) (bit-ior (cdr known) bits (cdr known)))
                     (t (error "~A of ~A is from another source" file part)))))
    (format t "~&Parts: ~{~A~^, ~}~%" (mapcar #'pathname-name parts))
    table))

(defun words (file)
  (let ((words (make-hash-table :test #'equal)))
    (dolist (line (uiop:read-file-lines file :external-format '(:utf-8 :replacement #\?)) words)
      (dolist (word (uiop:split-string (subseq line 0 (position #\; line))
                                       :separator '(#\Space #\Tab #\( #\) #\' #\` #\, #\" #\: #\#)))
        (setf (gethash (string-downcase word) words) t)))))

(defun add-mentions (definitions)
  "Count for each definition the exported functions and the example files that mention it."
  (let ((mentions (make-hash-table :test #'eq))
        (examples (make-hash-table :test #'equal)))
    (dolist (definition definitions)
      (when (m-tier definition)
        (dolist (symbol (m-symbols definition))
          (incf (gethash symbol mentions 0)))))
    (dolist (part '("Examples/**/*.lisp" "Applications/**/*.lisp"))
      (dolist (file (directory (merge-pathnames part *root*)))
        (loop for word being the hash-keys of (words file)
              do (incf (gethash word examples 0)))))
    (dolist (definition definitions definitions)
      (let ((symbol (plain-name (m-name definition))))
        (setf (m-mentions definition) (gethash symbol mentions 0)
              (m-examples definition) (gethash (string-downcase symbol) examples 0))
        (unless (m-tier definition)
          (setf (m-tier definition) (if (plusp (m-mentions definition)) 4 5)))))))

(defun module (file)
  (let ((parts (uiop:split-string file :separator "/")))
    (format nil "~{~A~^/~}"
            (subseq parts 0 (min (if (string= (first parts) "Toolkits") 3 2)
                                 (1- (length parts)))))))

(defun print-row (name definitions)
  (flet ((number-of (state)
           (count state definitions :key #'m-state)))
    (let ((entered (number-of :entered)) (never (number-of :never)))
      (format t "~32A ~8D ~8D ~7@A ~8D~%" name entered never
              (if (plusp (+ entered never))
                  (format nil "~D%" (round (* 100 entered) (+ entered never)))
                  "-")
              (number-of :unknown)))))

(defun print-table (definitions)
  (format t "~&~32A ~8@A ~8@A ~7@A ~8@A~%" "Module" "Entered" "Never" "Share" "Unknown")
  (dolist (module (sort (remove-duplicates (mapcar (lambda (d) (module (m-file d))) definitions)
                                           :test #'string=)
                        #'string<))
    (print-row module (remove module definitions
                              :test-not #'string= :key (lambda (d) (module (m-file d))))))
  (dolist (part *parts*)
    (print-row part (remove-if-not (lambda (d) (uiop:string-prefix-p part (m-file d)))
                                   definitions)))
  (print-row "All" definitions))

(defun likelier-p (first second)
  (flet ((key (definition)
           (list (m-tier definition) (if (m-inline-p definition) 1 0)
                 (- (m-examples definition)) (- (m-mentions definition))
                 (- (m-expressions definition)))))
    (let ((difference (mismatch (key first) (key second))))
      (if difference
          (< (nth difference (key first)) (nth difference (key second)))
          (string< (prin1-to-string (m-name first)) (prin1-to-string (m-name second)))))))

(defun write-list (definitions file)
  (with-open-file (stream file :direction :output :if-exists :supersede)
    (format stream "tier~Cname~:*~Cspecializers~:*~Ckind~:*~Cfile~:*~Cexamples~:*~C~
                    mentioned by exported~:*~Cexpressions~:*~Cinline~%" #\Tab)
    (let ((*package* (find-package "CLIM-INTERNALS")) (*print-pretty* nil))
      (dolist (d definitions)
        (format stream "~A~{~C~A~}~%" (m-tier d)
                (loop for value in (list (format nil "~(~S~)" (m-name d)) (m-details d)
                                         (m-kind d) (m-file d) (m-examples d) (m-mentions d)
                                         (m-expressions d) (if (m-inline-p d) "inline" "-"))
                      collect #\Tab
                      collect value))))))

(defun files-never-loaded (table)
  (loop for part in *parts*
        nconc (loop for file in (directory (merge-pathnames (format nil "~A**/*.lisp" part)
                                                            *root*))
                    for name = (uiop:native-namestring (uiop:enough-pathname file *root*))
                    unless (or (gethash name table) (search "/tests/" name)
                               (search "/test/" name))
                      collect name)))

(let* ((table (merged-parts))
       (definitions (add-mentions
                     (loop for file being the hash-keys of table using (hash-value value)
                           nconc (measured-definitions file (car value) (cdr value)))))
       (never (sort (copy-list (remove :never definitions :test-not #'eq :key #'m-state))
                    #'likelier-p))
       (list (merge-pathnames "never-entered.tsv" *directory*)))
  (print-table definitions)
  (write-list never list)
  (format t "~&Files that no part loaded:~%~{  ~A~%~}" (files-never-loaded table))
  (format t "~&~D functions and methods never ran: ~A~%" (length never) list)
  (end-run t))
