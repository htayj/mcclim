(cl:in-package #:clim-properties)

;;; Defining the command of a descriptor

(defun commands-define (name line-name table call)
  "Define NAME with the argument types of CALL. Every argument is named after its
position; the keyword arguments are KEY-0, KEY-1 and KEY-2."
  (destructuring-bind (required keywords reversed) (rest call)
    (declare (ignore reversed))
    (let ((positional (loop for value in (rest required)
                            for index from 0
                            collect (list (commands-symbol (format nil "ARG-~D" index))
                                          `',(commands-value-type value))))
          (named (loop for (value) in (rest keywords)
                       for index from 0
                       collect (list (commands-symbol (format nil "KEY-~D" index))
                                     `',(commands-value-type value)))))
      (eval `(define-command (,name :command-table ,(command-table-name table)
                                    :name ,line-name)
                 (,@positional ,@(when named `(&key ,@named)))
               (list ,@(mapcar #'first positional) ,@(mapcar #'first named)))))))

(defun commands-call-list (name call)
  (destructuring-bind (required keywords reversed) (rest call)
    (let ((supplied (loop for (value supplied) in (rest keywords)
                          for index from 0
                          when supplied
                            collect (list (alexandria:make-keyword
                                           (format nil "KEY-~D" index))
                                          (second value)))))
      (append (list name)
              (mapcar #'second (rest required))
              (alexandria:mappend #'identity
                                  (if reversed (reverse supplied) supplied))))))

(defmacro commands-with-call ((table command call &optional (line-name "Do Thing"))
                              &body body)
  "Bind TABLE to a table holding the command of CALL and COMMAND to the list."
  (alexandria:once-only (call)
    `(commands-with-package ()
       (let ((,table (make-command-table (commands-symbol "TABLE"))))
         (commands-define (commands-command 0) ,line-name ,table ,call)
         (let ((,command (commands-call-list (commands-command 0) ,call)))
           ,@body)))))

;;; A pane with typed-ahead gestures. Its input editor sees them one at a time,
;;; as if they were typed.

(defun commands-accept-line (type text)
  (let ((result nil))
    (with-raster-image (pane :width 16 :height 16)
      (map nil (lambda (character) (climi::stream-append-gesture pane character)) text)
      (climi::stream-append-gesture pane #\Return)
      (setf result (accept type :stream pane :prompt nil)))
    result))

(defun commands-line-result (type text)
  "What ACCEPT returns, or :REJECTED if it signals a parse error or waits for the
user to correct the line."
  (handler-case (commands-accept-line type text)
    ((or parse-error climi::sheet-is-mute-for-input) () :rejected)))

(defun commands-unparse (table command)
  (with-output-to-string (stream)
    (command-line-command-unparser table stream command :acceptably t)))

(defun commands-classify-call (call)
  (classify (if (some #'second (rest (third call))) :keywords :positional)))

(defproperty commands.parser.string-round-trip
    ((call (gen-commands-call)))
    (:suite :mcclim.properties.commands :cost :heavy)
  (commands-with-call (table command call)
    (commands-classify-call call)
    (let* ((type `(command :command-table ,table))
           (text (present-to-string command type :acceptably t)))
      (holds (equal (values (accept-from-string type text)) command) "text ~S" text))))

(defun commands-check-round-trip (call)
  (commands-with-call (table command call)
    (commands-classify-call call)
    (let ((text (commands-unparse table command)))
      (holds (equal (commands-line-result `(command :command-table ,table) text)
                    command)
             "text ~S" text))))

(defun commands-supply-keywords (call)
  "CALL with every keyword argument supplied."
  (destructuring-bind (head required keywords reversed) call
    (list head required
          (cons :keywords (loop for (value) in (rest keywords) collect (list value t)))
          reversed)))

(defproperty commands.parser.line-round-trip
    ((call (gen-commands-call :value #'gen-commands-token-value)))
    (:suite :mcclim.properties.commands :cost :heavy)
  (commands-check-round-trip (commands-supply-keywords call)))

(defproperty commands.parser.omitted-keywords
    ((call (gen-commands-call :value #'gen-commands-token-value)))
    (:suite :mcclim.properties.commands :cost :heavy)
  (commands-check-round-trip call))

(defproperty commands.parser.trailing-delimiter
    ((call (gen-commands-call :value #'gen-commands-token-value)))
    (:suite :mcclim.properties.commands :cost :heavy)
  (commands-with-call (table command call)
    (commands-classify-call call)
    (let ((type `(command :command-table ,table))
          (text (format nil "~A " (commands-unparse table command))))
      (holds (equal (commands-line-result type text) command) "text ~S" text)
      (holds (equal (values (accept-from-string type text)) command) "text ~S" text))))

(defproperty commands.parser.unparser-delimiters
    ((call (gen-commands-call)))
    (:suite :mcclim.properties.commands :cost :stateful)
  (commands-with-call (table command call)
    (let ((text (commands-unparse table command)))
      (holds (alexandria:starts-with-subseq
              (if (rest command) "Do Thing " "Do Thing") text))
      (holds (string= text (string-right-trim " " text)) "text ~S" text))))

(defproperty commands.parser.single-argument
    ((value (gen-commands-value)) (keyword (gen-boolean)))
    (:suite :mcclim.properties.commands :cost :heavy)
  (classify (first value))
  (commands-check-round-trip
   (if keyword
       `(:command-call (:required) (:keywords (,value t)) nil)
       `(:command-call (:required ,value) (:keywords) nil))))

(defproperty commands.parser.argument-after-lisp-token
    ((first (gen-commands-value)) (second (gen-commands-value)))
    (:suite :mcclim.properties.commands :cost :heavy)
  (commands-check-round-trip `(:command-call (:required ,first ,second) (:keywords) nil)))

(defproperty commands.parser.partial
    ((values (list (gen-commands-token-value) :max-length 4))
     (supplied (gen-integer-in 0 4)))
    (:suite :mcclim.properties.commands :cost :heavy)
  (commands-with-call (table command `(:command-call (:required ,@values)
                                                     (:keywords) nil))
    (let* ((count (length values))
           (supplied (min supplied count))
           (prefix (subseq command 0 (1+ supplied)))
           (complete (climi::expand-partial-command
                      (commands-accept-line
                       `(command :command-table ,table)
                       (string-right-trim " " (commands-unparse table prefix))))))
      (classify (if (< supplied count) :partial :complete))
      (holds (equal complete
                    (append prefix
                            (make-list (- count supplied)
                                       :initial-element *unsupplied-argument-marker*))))
      (holds (eq (and (partial-command-p complete) t) (< supplied count))))))

;;; Keyword arguments as a user types them

(defparameter *commands-keyword-defaults* '(:width 5 :height 6))

(defun commands-keyword-text (keyword style)
  (let ((name (string-capitalize keyword)))
    (format nil ":~A" (if (eq style :abbreviated) (subseq name 0 1) name))))

(defproperty commands.parser.keyword-arguments-as-typed
    ((arguments (list (tuple (gen-member :full :abbreviated) (gen-member nil 0 3 12))
                      :max-length 2))
     (swapped (gen-boolean)) (erased (gen-boolean)) (early-return (gen-boolean))
     (another (gen-boolean)))
    (:suite :mcclim.properties.commands :cost :heavy)
  (commands-with-package ()
    (let* ((table (make-command-table (commands-symbol "TABLE")))
           (name (commands-command 0))
           (type `(command :command-table ,table))
           (keywords (if swapped '(:height :width) '(:width :height)))
           (early-return (and early-return arguments)))
      (eval `(define-command (,name :command-table ,(command-table-name table)
                                    :name "Do Thing")
                 ((number 'integer)
                  &key (width 'integer :default ,(getf *commands-keyword-defaults* :width))
                       (height 'integer :default ,(getf *commands-keyword-defaults* :height)))
               (list number width height)))
      (input-call-with-pane
       (lambda (pane)
         (input-type-text pane "Do Thing 1" nil)
         (when erased
           (let ((mistake " :Width 9"))
             (input-type-text pane mistake nil)
             (loop repeat (length mistake)
                   do (climi::stream-append-gesture pane (input-command-event pane :erase)))))
         (loop for ((style value) . more) on arguments
               for keyword in keywords
               do (input-type-text pane
                                   (format nil " ~A" (commands-keyword-text keyword style))
                                   (and early-return (null more)))
                  (input-type-text pane (format nil " ~@[~D~]" value) nil))
         (input-type-text pane "")
         (let ((command (list* name 1
                               (loop for (nil value) in arguments
                                     for keyword in keywords
                                     collect keyword
                                     collect (or value
                                                 (getf *commands-keyword-defaults* keyword))))))
           (holds (equal (handler-case
                             (if another
                                 (with-input-editing (pane)
                                   (list (accept type :stream pane :prompt nil)
                                         (accept 'integer :stream pane :prompt nil
                                                          :default -1)))
                                 (list (accept type :stream pane :prompt nil)))
                           (climi::sheet-is-mute-for-input () :still-waiting))
                         (if another (list command -1) (list command))))))))))

;;; Words in quotation marks

(defproperty commands.parser.presented-name-is-read-back
    ((characters (list (gen-member #\a #\Space #\" #\\) :min-length 1 :max-length 5))
     (kind (gen-member :string :pathname :choice)) (typed (gen-boolean)))
    (:suite :mcclim.properties.commands :cost :heavy)
  (commands-with-package ()
    (let* ((table (make-command-table (commands-symbol "TABLE")))
           (name (commands-command 0))
           (type `(command :command-table ,table))
           (word (coerce (if (eq kind :pathname) (substitute #\b #\\ characters) characters)
                         'string)))
      (multiple-value-bind (argument-type object)
          (ecase kind
            (:string (values 'string word))
            (:pathname (values '((pathname) :merge-default nil)
                               (make-pathname :directory '(:absolute "none-here") :name word)))
            (:choice (values `(member-alist ((,word . :found) ("other" . :other))) :found)))
        (eval `(define-command (,name :command-table ,(command-table-name table)
                                      :name "Do Thing")
                   ((value ',argument-type) (count 'integer))
                 (list value count)))
        (let ((text (let ((*delimiter-gestures* '(#\Space)))
                      (format nil "Do Thing ~A 3"
                              (present-to-string object argument-type :acceptably t)))))
          (holds (equal (if typed
                            (commands-line-result type text)
                            (handler-case (values (accept-from-string type text))
                              (parse-error () :rejected)))
                        (list name object 3))
                 "text ~S" text))))))

(defproperty commands.parser.tab-completes-in-an-open-mark
    ((characters (list (gen-member #\a #\Space #\") :min-length 1 :max-length 6))
     (typed (gen-integer-in 1 6)))
    (:suite :mcclim.properties.commands :cost :heavy)
  "TYPED is how many characters of the name are typed before Tab."
  (commands-with-package ()
    (let* ((table (make-command-table (commands-symbol "TABLE")))
           (name (coerce characters 'string))
           (start (subseq name 0 (min typed (length name)))))
      (eval `(define-command (,(commands-command 0) :command-table ,(command-table-name table)
                                                    :name "Do Thing")
                 ((item '(member ,name "other")) (count 'integer))
               (list item count)))
      (with-raster-image (pane :width 16 :height 16)
        (input-type-text pane (format nil "Do Thing ~A" (climi::quoted-token start :open t)) nil)
        (climi::stream-append-gesture pane (input-press pane :tab #\Tab 0))
        (input-type-text pane "\" 3")
        (holds (equal (handler-case
                          (accept `(command :command-table ,table) :stream pane :prompt nil)
                        ((or parse-error climi::sheet-is-mute-for-input) () :rejected))
                      (list (commands-command 0) name 3))
               "name ~S, typed ~S" name start)))))

(defparameter *commands-quoted-words*
  '(("subdir" ("subdir" 6) (:joined 6))
    ("\"sub dir\"" ("sub dir" 9) (:found 9))
    ("\"subdir\"" ("subdir" 8) (:joined 8))
    ("\"sub dir" ("sub dir" 8) (:found 8))
    ("sub\"dir" ("sub\"dir" 7) :rejected)
    ("\"sub dir\"x" ("sub dirx" 10) :rejected))
  "Texts, and the object and the position that Genera returns for a string and a choice.")

(defproperty commands.strings.quoted-words-as-on-genera
    ((index (gen-integer-in 0 5)) (delimiters (gen-member () '(#\Space))))
    (:suite :mcclim.properties.commands)
  (destructuring-bind (text . expected) (nth index *commands-quoted-words*)
    (loop for type in '(string (member-alist (("sub dir" . :found) ("subdir" . :joined))))
          for answer in expected
          do (holds (equal answer
                           (handler-case
                               (multiple-value-bind (object returned-type position)
                                   (accept-from-string type text :delimiter-gestures delimiters)
                                 (declare (ignore returned-type))
                                 (list object position))
                             (parse-error () :rejected)))
                    "type ~S" type))))

;;; Choices with blanks

(define-generator gen-commands-choice () #'stringp
  (map (lambda (words) (format nil "~{~A~^ ~}" words))
       (list (gen-member "a" "ab" "b" "c") :min-length 1 :max-length 3)))

(defun commands-choice-results (choices text &optional (count-p t))
  "What the line and the string give for a choice named by TEXT, and the integer 3 if COUNT-P."
  (commands-with-package ()
    (let* ((table (make-command-table (commands-symbol "TABLE")))
           (type `(command :command-table ,table))
           (line (format nil "Do Thing ~A~:[~; 3~]" text count-p)))
      (eval `(define-command (,(commands-command 0) :command-table ,(command-table-name table)
                                                    :name "Do Thing")
                 ((item '(member ,@choices)) ,@(when count-p '((count 'integer))))
               (list item ,@(when count-p '(count)))))
      (values (commands-line-result type line)
              (handler-case (values (accept-from-string type line))
                (parse-error () :rejected))))))

(defproperty commands.parser.string-gives-what-the-line-gives
    ((choices (list (gen-commands-choice) :min-length 2 :max-length 4))
     (text (gen-commands-choice)) (count-p (gen-boolean)))
    (:suite :mcclim.properties.commands :cost :heavy)
  (let ((choices (remove-duplicates choices :test #'string=)))
    (multiple-value-bind (typed string) (commands-choice-results choices text count-p)
      (classify (if (eq typed :rejected) :rejected :accepted))
      (holds (equal typed string)))))

(defproperty commands.strings.longest-choice
    ((case (gen-integer-in 0 10)))
    (:suite :mcclim.properties.commands)
  (destructuring-bind (choices text expected)
      (nth case '((("red" "red wine") "red wine" "red wine")
                  (("red" "red wine") "red" "red")
                  (("red" "red wine") "red w" "red wine")
                  (("red" "red wine") "r w" "red wine")
                  (("red wine" "water") "red wine" "red wine")
                  (("red wine" "water") "red w" "red wine")
                  (("red wine" "water") "wat" "water")
                  (("red wine" "water") "red" :rejected)
                  (("red wine" "red water") "red water" "red water")
                  (("red wine" "red water") "red w" :rejected)
                  (("red wine" "water") "red x" :rejected)))
    (dolist (result (multiple-value-list (commands-choice-results choices text)))
      (holds (equal (if (consp result) (rest result) result)
                    (if (stringp expected) (list expected 3) expected))))))

;;; Text that no argument reads

(defparameter *commands-last-arguments*
  '((nil "") (integer "3" 3) (string "one" "one") ((member :small :large) "small" :small)
    (boolean "yes" t) (expression "(a b)" (a b)) ((sequence integer) "1,2" (1 2)))
  "A type, a text and what it gives.")

(defun commands-type-and-correct (type line rest)
  "Type LINE and REST and press Return. The cursor stands at REST then, so that the key which
deletes the rest of the line deletes it. Press Return again."
  (let ((result nil))
    (with-raster-image (pane :width 16 :height 16)
      (input-type-text pane (concatenate 'string line rest))
      (climi::stream-append-gesture pane (input-command-event pane :kill-line))
      (input-type-text pane "")
      (let ((climi::*killring-uses-clipboard* nil))
        (setf result (accept type :stream pane :prompt nil))))
    result))

(defproperty commands.parser.unread-rest-is-an-error
    ((index (gen-integer-in 0 6)) (rest (gen-member "" " " "   " " x" " 4" " :style list")))
    (:suite :mcclim.properties.commands :cost :heavy)
  (destructuring-bind (argument-type text . values) (nth index *commands-last-arguments*)
    (commands-with-package ()
      (let* ((table (make-command-table (commands-symbol "TABLE")))
             (type `(command :command-table ,table))
             (line (format nil "Do Thing~@[ ~A~]" (and argument-type text)))
             (command (cons (commands-command 0)
                            (if (equal values '((a b)))
                                (list (list (commands-symbol "A") (commands-symbol "B")))
                                values)))
             (blank (string-left-trim " " rest)))
        (eval `(define-command (,(commands-command 0) :command-table ,(command-table-name table)
                                                      :name "Do Thing")
                   ,(when argument-type `((value ',argument-type)))
                 ,@(when argument-type '(value))))
        (let ((*package* *commands-package*)
              (whole (concatenate 'string line rest)))
          (holds (equal (commands-line-result type whole)
                        (if (string= blank "") command :rejected)))
          (holds (equal (handler-case (values (accept-from-string type whole))
                          (parse-error (condition)
                            (holds (search blank (princ-to-string condition)))
                            :rejected))
                        (if (string= blank "") command :rejected)))
          (unless (string= blank "")
            (holds (equal (commands-type-and-correct type line rest) command)
                   "the corrected line")))))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (define-presentation-type commands-first-character ()))

(define-presentation-method accept
    ((type commands-first-character) stream (view textual-view) &key)
  (read-gesture :stream stream))

(defparameter *commands-single-values*
  (append '((commands-first-character "a" #\a)) (rest *commands-last-arguments*)))

(defproperty commands.accept.unread-rest-of-a-single-value
    ((index (gen-integer-in 0 6)) (rest (gen-member "" " " " x")) (string (gen-boolean)))
    (:suite :mcclim.properties.commands)
  "STRING is the way a dialog reads a field. A string takes all of the text."
  (destructuring-bind (type text value) (nth index *commands-single-values*)
    (let ((whole (concatenate 'string text rest)))
      (commands-with-package ()
        (let* ((*package* *commands-package*)
               (value (if (eq type 'expression) (read-from-string text) value))
               (expected (cond ((eq type 'string) whole)
                               ((string= rest " x") :rejected)
                               (t value))))
          (holds (equal (if string
                            (handler-case (values (climi::accept-all-of-string type whole))
                              (parse-error () :rejected))
                            (commands-line-result type whole))
                        expected)))))))

(defparameter *commands-values-before-blanks*
  '((integer "3") (float "1.5") (boolean "yes") (symbol "foo") (keyword "foo") (expression "(a b)")
    ((member :small :large) "small") ((member :small :large) "sm")
    ((member :small :large) "\"small\"")
    ((completion ("red" "red wine")) "red") ((completion ("red" "red wine")) "red wine")
    ((subset :small :large) "small,large") ((sequence integer) "1,2")
    ((or integer (member :small :large)) "small"))
  "Types that do not count blanks, and a text of each.")

(defproperty commands.accept.blanks-at-the-end-are-fine
    ((index (gen-integer-in 0 13)) (count (gen-integer-in 1 3)) (string (gen-boolean)))
    (:suite :mcclim.properties.commands)
  (destructuring-bind (type text) (nth index *commands-values-before-blanks*)
    (commands-with-package ()
      (let* ((*package* *commands-package*)
             (expected (accept-from-string type text))
             (whole (concatenate 'string text
                                 (make-string count :initial-element #\Space))))
        (holds (equal (if string
                          (handler-case (values (climi::accept-all-of-string type whole))
                            (parse-error () :rejected))
                          (commands-line-result type whole))
                      expected))))))

;;; Lists

(defparameter *commands-lists*
  '(((sequence integer) "1" "2") ((sequence string) "a" "b")
    ((sequence boolean) "yes" "no") ((sequence expression) "(a b)" "c")
    ((subset :small :large) "small" "large")
    ((sequence (completion ("red" "red wine"))) "red" "red wine")
    ((sequence (completion ("red" "red wine"))) "red wine" "red")
    ((sequence-enumerated integer (member :small)) "1" "small"))
  "Types of lists, and the texts of two elements.")

(defproperty commands.accept.blank-behind-a-separator
    ((index (gen-integer-in 0 7)) (blank (gen-boolean)) (argument (gen-boolean))
     (end (gen-boolean)))
    (:suite :mcclim.properties.commands)
  "ARGUMENT is a list as the argument of a command, where a blank is a delimiter too."
  (destructuring-bind (type first second) (nth index *commands-lists*)
    (commands-with-package ()
      (let* ((*package* *commands-package*)
             (text (format nil "~A,~:[~; ~]~A~:[~; ~]" first blank second
                           (and end (not (equal type '(sequence string))))))
             (value (values (accept-from-string type (format nil "~A,~A" first second)))))
        (holds (= (length value) 2))
        (if argument
            (let* ((table (make-command-table (commands-symbol "TABLE")))
                   (command-type `(command :command-table ,table))
                   (line (format nil "Do Thing ~A" text)))
              (eval `(define-command (,(commands-command 0)
                                      :command-table ,(command-table-name table)
                                      :name "Do Thing")
                         ((items ',type))
                       (list items)))
              (holds (equal (commands-line-result command-type line)
                            (list (commands-command 0) value)))
              (holds (equal (values (accept-from-string command-type line))
                            (list (commands-command 0) value))))
            (progn
              (holds (equal (commands-line-result type text) value))
              (holds (equal (values (climi::accept-all-of-string type text)) value))))))))

(defproperty commands.accept.declared-delimiter-ends-the-value
    ((index (gen-integer-in 0 6)))
    (:suite :mcclim.properties.commands)
  (destructuring-bind (type text value) (nth index *commands-single-values*)
    (commands-with-package ()
      (let ((*package* *commands-package*))
        (with-raster-image (pane :width 16 :height 16)
          (input-type-text pane (concatenate 'string text ";x"))
          (holds (equal (with-input-editing (pane)
                          (list (accept type :stream pane :prompt nil
                                             :delimiter-gestures '(#\;))
                                (read-gesture :stream pane)
                                (accept 'string :stream pane :prompt nil)))
                        (list (if (eq type 'expression) (read-from-string text) value)
                              #\; "x"))))))))

(defproperty commands.accept.keys-behind-return-are-the-next-input
    ((index (gen-integer-in 0 6)) (next (gen-integer-in 0 99)))
    (:suite :mcclim.properties.commands)
  (destructuring-bind (type text value) (nth index *commands-single-values*)
    (commands-with-package ()
      (let ((*package* *commands-package*))
        (with-raster-image (pane :width 16 :height 16)
          (input-type-text pane text)
          (input-type-text pane (princ-to-string next))
          (holds (equal (list (accept type :stream pane :prompt nil)
                              (accept 'integer :stream pane :prompt nil))
                        (list (if (eq type 'expression) (read-from-string text) value)
                              next))))))))

;;; An argument that has its delimiter and nothing else gets its default

(defparameter *commands-argument-defaults*
  '((integer 7) (real 5/2) ((member :small :large) :large) (boolean t) (string "text")
    (keyword :word) (symbol list) (expression (1 2)) (pathname #p"/tmp/file")))

(defproperty commands.parser.keyword-after-defaulted-arguments
    ((arguments (list (gen-integer-in 0 8) :min-length 1 :max-length 3))
     (first (gen-boolean)) (typed (gen-boolean)))
    (:suite :mcclim.properties.commands :cost :heavy)
  "FIRST is an argument before these that is typed. TYPED is the way the line is read."
  (commands-with-package ()
    (let* ((table (make-command-table (commands-symbol "TABLE")))
           (name (commands-command 0))
           (type `(command :command-table ,table))
           (arguments (loop for index in arguments
                            collect (nth index *commands-argument-defaults*)))
           (variables (loop for nil in arguments
                            for index from 0
                            collect (commands-symbol (format nil "ARG-~D" index))))
           (text (format nil "Do Thing~:[~; 3~]~{~*~C~} :Style List" first
                         (loop for nil in arguments collect t collect #\Space))))
      (eval `(define-command (,name :command-table ,(command-table-name table) :name "Do Thing")
                 (,@(when first '((count 'integer)))
                  ,@(loop for variable in variables
                          for (argument-type default) in arguments
                          collect `(,variable ',argument-type :default ',default))
                  &key (style '(member :items :list) :default :items))
               (list ,@(when first '(count)) ,@variables style)))
      (holds (equal (if typed
                        (commands-line-result type text)
                        (handler-case (values (accept-from-string type text))
                          (parse-error () :rejected)))
                    `(,name ,@(when first '(3)) ,@(mapcar #'second arguments) :style :list))
             "text ~S" text))))

(defproperty commands.strings.default-at-a-delimiter
    ((index (gen-integer-in 0 9)) (rest (gen-member "" " " " x" "  " " 5 6")))
    (:suite :mcclim.properties.commands)
  "Genera gives the empty string for a string, everything else as here."
  (destructuring-bind (type default)
      (nth index (append *commands-argument-defaults* '(((sequence integer) (1 2)))))
    (multiple-value-bind (object returned-type position)
        (accept-from-string type rest :default default :delimiter-gestures '(#\Space))
      (holds (equal object default))
      (holds (presentation-typep object returned-type))
      (holds (eql position 0)))))

(defproperty commands.parser.argument-without-default-is-required
    ((index (gen-member 0 1 2 3 5 6 7)) (rest (gen-member "" " " "  " "  :Style List")))
    (:suite :mcclim.properties.commands :cost :stateful)
  "The empty text is a string and a pathname, so these two are left out."
  (commands-with-package ()
    (let ((table (make-command-table (commands-symbol "TABLE")))
          (type (first (nth index *commands-argument-defaults*))))
      (eval `(define-command (,(commands-command 0) :command-table ,(command-table-name table)
                                                    :name "Do Thing")
                 ((value ',type) &key (style '(member :items :list) :default :items))
               (list value style)))
      (holds (eq :rejected
                 (handler-case (accept-from-string `(command :command-table ,table)
                                                   (concatenate 'string "Do Thing" rest))
                   (parse-error () :rejected)))))))

;;; ACCEPT on an extended input stream that is not interactive

(defclass commands-input-stream (standard-extended-input-stream) ())

(defmethod stream-element-type ((stream commands-input-stream))
  'character)

(defmethod input-editor-format ((stream commands-input-stream) control &rest arguments)
  (declare (ignore control arguments)))

(defvar *commands-editing-depth* 0)

(define-condition commands-runaway-recursion (error) ())

(defmethod climi::invoke-with-input-editing :around
    ((stream commands-input-stream) continuation sensitizer contents class)
  (declare (ignore continuation sensitizer contents class))
  (let ((*commands-editing-depth* (1+ *commands-editing-depth*)))
    (when (> *commands-editing-depth* 50)
      (error 'commands-runaway-recursion))
    (call-next-method)))

(defproperty commands.parser.plain-input-stream
    ((value (gen-commands-value)))
    (:suite :mcclim.properties.commands)
  (let ((stream (make-instance 'commands-input-stream))
        (type (commands-value-type value)))
    (map nil (lambda (character) (climi::stream-append-gesture stream character))
         (present-to-string (second value) type :acceptably t))
    (climi::stream-append-gesture stream #\Return)
    (holds (equal (values (accept type :stream stream :prompt nil))
                  (second value)))))

(defproperty commands.parser.unparser-names
    ((call (gen-commands-call)))
    (:suite :mcclim.properties.commands :cost :stateful)
  (commands-with-call (table command call)
    (let ((text (commands-unparse table command)))
      (holds (alexandria:starts-with-subseq "Do Thing" text))
      (loop for (nil supplied) in (rest (third call))
            for index from 0
            when supplied
              do (holds (search (format nil ":Key-~D" index) text) "text ~S" text)))))

(defproperty commands.commands.accessors
    ((call (gen-commands-call)) (hole (gen-integer-in 0 6)))
    (:suite :mcclim.properties.commands)
  (commands-with-package ()
    (let ((command (commands-call-list (commands-command 0) call)))
      (holds (equal (cons (command-name command) (command-arguments command)) command))
      (holds (not (partial-command-p command)))
      (when (< hole (length (rest command)))
        (setf (nth (1+ hole) command) *unsupplied-argument-marker*)
        (holds (partial-command-p command))))))

(defproperty commands.keystrokes.command-item
    ((arguments (list (gen-member :marker 1 2) :max-length 4))
     (numeric (gen-integer-in -3 9))
     (style (gen-member :command :function :absent)))
    (:suite :mcclim.properties.commands :cost :stateful)
  (commands-with-gestures ()
    (commands-with-call (table command
                               `(:command-call (:required ,@(loop repeat 4
                                                                  collect '(:integer 0)))
                                               (:keywords) nil))
      (let* ((value (cons (command-name command)
                          (loop for argument in arguments
                                collect (if (eq argument :marker)
                                            *numeric-argument-marker*
                                            argument))))
             (event (commands-key-event :commands-control-x))
             (padding (make-list (- 4 (length arguments))
                                 :initial-element *unsupplied-argument-marker*)))
        (classify style)
        (ecase style
          (:command
           (add-keystroke-to-command-table table :commands-control-x :command value))
          (:function
           (add-keystroke-to-command-table table :commands-control-x :function
                                           (lambda (gesture count)
                                             (holds (eq gesture event))
                                             (holds (eql count numeric))
                                             value)))
          (:absent))
        (holds (equal (lookup-keystroke-command-item event table :numeric-arg numeric)
                      (if (eq style :absent)
                          event
                          (append (substitute numeric *numeric-argument-marker* value)
                                  padding))))))))

;;; Enabled commands. The frames live on the Null port and are never run.

(define-application-frame commands-frame ()
  ()
  (:menu-bar t)
  (:pane (make-pane 'basic-pane)))

(define-application-frame commands-bare-frame ()
  ()
  (:menu-bar nil)
  (:pane (make-pane 'basic-pane)))

(defvar *commands-frame-manager* nil)

(defun commands-frame-manager ()
  (or *commands-frame-manager*
      (setf *commands-frame-manager*
            (find-frame-manager :port (find-port :server-path '(:null))))))

(defun commands-make-frame (table &optional (class 'commands-frame))
  (let ((frame (make-application-frame class
                                       :frame-manager (commands-frame-manager))))
    (setf (frame-command-table frame) table)
    frame))

(defmacro commands-with-frames ((frames count table) &body body)
  `(let ((,frames (loop repeat ,count collect (commands-make-frame ,table))))
     (unwind-protect (progn ,@body)
       (dolist (frame ,frames)
         (disown-frame (commands-frame-manager) frame)))))

(defproperty commands.enabled.model
    ((operations (list (tuple (gen-integer-in 0 1) (gen-integer-in 0 3)
                              (gen-boolean)))))
    (:suite :mcclim.properties.commands :cost :stateful)
  (commands-with-package ()
    (let* ((parent (make-command-table (commands-symbol "PARENT")))
           (table (make-command-table (commands-symbol "TABLE")
                                      :inherit-from (list parent)))
           (disabled (list '() '())))
      (add-command-to-command-table (commands-command 0) parent)
      (add-command-to-command-table (commands-command 1) table)
      (add-command-to-command-table (commands-command 2) table)
      (commands-with-frames (frames 2 table)
        (loop for (position index enabled) in operations
              for frame = (nth position frames)
              do (setf (command-enabled (commands-command index) frame) enabled)
                 (if enabled
                     (setf (nth position disabled)
                           (remove index (nth position disabled)))
                     (pushnew index (nth position disabled)))
                 (loop for frame in frames
                       for set in disabled
                       do (dotimes (index 4)
                            (holds (eq (and (command-enabled (commands-command index)
                                                             frame)
                                            t)
                                       (and (< index 3)
                                            (not (member index set))))))))))))

(defproperty commands.enabled.without-menu-bar
    ((enabled (gen-boolean)))
    (:suite :mcclim.properties.commands)
  (commands-with-package ()
    (let ((table (make-command-table (commands-symbol "TABLE")))
          (command (commands-command 0)))
      (add-command-to-command-table command table)
      (let ((frame (commands-make-frame table 'commands-bare-frame)))
        (unwind-protect
             (progn
               (setf (command-enabled command frame) enabled)
               (holds (eq (and (command-enabled command frame) t) enabled)))
          (disown-frame (commands-frame-manager) frame))))))

(defproperty commands.enabled.parser
    ((enabled (gen-boolean)) (color (apply #'gen-member *commands-colors*)))
    (:suite :mcclim.properties.commands :cost :heavy)
  (commands-with-call (table command `(:command-call (:required (:color ,color))
                                                     (:keywords) nil))
    (commands-with-frames (frames 1 table)
      (let* ((*application-frame* (first frames))
             (text (commands-unparse table command)))
        (setf (command-enabled (command-name command) *application-frame*) enabled)
        (holds (equal (commands-line-result `(command :command-table ,table) text)
                      (if enabled command :rejected)))))))

(define-regression commands.enabled.parser.disowned-after-its-port
  commands.enabled.parser nil :red)

(defproperty commands.parser.unknown-name
    ((text (gen-member "Absent" "Do Think" "Do Thing" "Undo Thing 3")))
    (:suite :mcclim.properties.commands :cost :heavy)
  (commands-with-call (table command '(:command-call (:required) (:keywords) nil))
    (holds (equal (commands-line-result `(command :command-table ,table) text)
                  (if (equal text "Do Thing") command :rejected)))))

;;; The words of the errors. Only what they have to tell is tested.

(defparameter *commands-wrong-lines*
  '((integer "12x" ("12x" "integer") ("|" "INTEGER"))
    ((integer 0 10) "50" ("50" "integer between 0 and 10") ("INTEGER"))
    ((member :red :green :blue) "gren" ("gren" "Red" "Green" "Blue") (":RED" "COMPLETION"))
    ((completion ("red wine" "red cap")) "red" ("red wine" "red cap") ("not"))
    ((completion ("red wine" "blue")) "red cap" ("red cap" "red wine" "blue") ())
    ((sequence (member :red :green)) "red,gren" ("gren" "Red" "Green") ("red,"))
    ((or integer (member :red :green)) "blu" ("blu" "integer" "Red" "Green") ("COMPLETION" "INTEGER"))
    (:command "Nosuch 5" ("Nosuch" "command") ("5"))
    (:command "Do Thing 5 what is this" ("what is this" "rest" ":Style") ())
    (:command "Do Thing 5 :foo 3" (":foo" "keyword" ":Style") ("rest" ":foo 3"))
    (:command "Do Thing 5 :style" (":Style" "value") ()))
  "Lists of a type, a text, and what the message has to say and must not say.")

(defproperty commands.errors.say-what-is-wrong
    ((index (gen-integer-in 0 10)) (string (gen-boolean)))
    (:suite :mcclim.properties.commands)
  (destructuring-bind (type text expected unexpected) (nth index *commands-wrong-lines*)
    (commands-with-package ()
      (let* ((table (make-command-table (commands-symbol "TABLE")))
             (type (if (eq type :command) `(command :command-table ,table) type)))
        (eval `(define-command (,(commands-command 0) :command-table ,(command-table-name table)
                                                      :name "Do Thing")
                   ((number 'integer) &key (style 'symbol))
                 (list number style)))
        (let ((message (if string
                           (handler-case (progn (climi::accept-all-of-string type text) "")
                             (parse-error (condition) (princ-to-string condition)))
                           (input-message type text))))
          (dolist (words expected)
            (holds (search words message) "~S is missing in ~S" words message))
          (dolist (words unexpected)
            (holds (not (search words message)) "~S is in ~S" words message)))))))
