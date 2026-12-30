(cl:in-package #:clim-properties)

(defparameter *input-editor-keys*
  `((:forward :|f| #\f ,+control-key+)
    (:backward :left nil 0)
    (:forward-word :|f| #\f ,+meta-key+)
    (:backward-word :|b| #\b ,+meta-key+)
    (:bol :home nil 0)
    (:eol :|e| #\e ,+control-key+)
    (:bob :home nil ,+control-key+)
    (:eob :end nil ,+control-key+)
    (:next-line :|n| #\n ,+control-key+)
    (:previous-line :up nil 0)
    (:delete :|d| #\d ,+control-key+)
    (:erase :backspace #\Backspace 0)
    (:delete-word :|d| #\d ,+meta-key+)
    (:erase-word :backspace #\Backspace ,+meta-key+)
    (:kill-line :|k| #\k ,+control-key+)
    (:newline :|j| #\j ,+control-key+)
    (:open-line :|o| #\o ,+control-key+)
    (:clear :clear nil 0)
    (:forward-sexp :|f| #\f ,(logior +control-key+ +meta-key+))
    (:backward-sexp :|b| #\b ,(logior +control-key+ +meta-key+))
    (:delete-sexp :|k| #\k ,(logior +control-key+ +meta-key+))
    (:erase-sexp :backspace #\Backspace ,(logior +control-key+ +meta-key+))
    (:transpose-sexps :|t| #\t ,(logior +control-key+ +meta-key+))
    (:yank :|y| #\y ,+control-key+)
    (:yank-next :|y| #\y ,+meta-key+)
    (:insert-parentheses :|(| #\( ,+meta-key+)
    (:upcase-word :|u| #\u ,+meta-key+)
    (:downcase-word :|l| #\l ,+meta-key+)
    (:capitalize-word :|c| #\c ,+meta-key+)
    (:transpose-words :|t| #\t ,+meta-key+)
    (:scroll-forward :|v| #\v ,+control-key+)
    (:scroll-backward :|v| #\v ,+meta-key+)
    (:transpose :|t| #\t ,+control-key+)
    (:universal :|u| #\u ,+control-key+)
    (:activate :return #\Return 0)))

(defun input-press (sheet key-name character modifiers)
  (make-instance 'key-press-event :sheet sheet :key-name key-name
                                  :key-character character :modifier-state modifiers))

(defun input-character-event (sheet character)
  (input-press sheet (intern (string character) '#:keyword) character 0))

(defun input-command-event (sheet command)
  (destructuring-bind (key-name character modifiers)
      (or (rest (assoc command *input-editor-keys*))
          (error "No key for the editor command ~S." command))
    (input-press sheet key-name character modifiers)))

(define-input-descriptor :type (character)
  (find character "ab "))
(define-input-descriptor :command (command)
  (assoc command *input-editor-keys*))
(define-input-descriptor :counted (command)
  (assoc command *input-editor-keys*))
(define-input-descriptor :counted-type (character)
  (find character "ab "))

(defun input-line-operation-p (value)
  (and (descriptor-kind-p value :type :command :counted :counted-type)
       (not (member (second value) '(:newline :open-line)))))

(define-generator gen-input-line-operation () #'input-line-operation-p
  (frequency
   (8 (tuple :type (gen-member #\a #\b #\Space)))
   (8 (tuple :command
             (gen-member :forward :backward :forward-word :backward-word :bol :eol :bob
                         :eob :next-line :previous-line :delete :erase :delete-word
                         :erase-word :kill-line :clear :yank)))
   (1 (tuple :counted (gen-member :forward :backward :forward-word :backward-word
                                  :next-line :previous-line :delete :erase
                                  :delete-word :erase-word :kill-line)))
   (1 (tuple :counted-type (gen-member #\a #\b #\Space)))))

(define-generator gen-input-editor-operation ()
    (lambda (value) (descriptor-kind-p value :type :command :counted :counted-type))
  (frequency
   (5 (gen-input-line-operation))
   (1 (tuple :command (gen-member :newline :open-line)))))

(defun input-operation-events (sheet operation)
  (destructuring-bind (kind argument) operation
    (ecase kind
      (:type (list (input-character-event sheet argument)))
      (:command (list (input-command-event sheet argument)))
      (:counted (list (input-command-event sheet :universal)
                      (input-command-event sheet argument)))
      (:counted-type (list (input-command-event sheet :universal)
                           (input-character-event sheet argument))))))

(defun input-model-operation (model operation)
  (destructuring-bind (kind argument) operation
    (ecase kind
      ((:type :counted-type)
       (input-model-insert model (make-string (if (eq kind :type) 1 4)
                                              :initial-element argument))
       (setf (input-model-killing model) nil))
      (:command (input-model-command model argument))
      (:counted
       (setf (input-model-killing model) nil)
       (case argument
         ((:delete :erase) (input-model-delete-objects model argument 4))
         (:next-line (input-model-move-lines model 4))
         (:previous-line (input-model-move-lines model -4))
         (:kill-line (input-model-command model :kill-line))
         (t (loop repeat 4 do (input-model-command model argument))))))))

(defun input-clear-kill-history ()
  (climi::reset-history climi::*kill-ring*))

(defun input-call-with-pane (function)
  (let ((climi::*killring-uses-clipboard* nil)
        (result '()))
    (with-raster-image (pane :width 32 :height 32)
      (setf result (multiple-value-list (funcall function pane))))
    (values-list result)))

(defun input-call-with-editor (function &optional (class 'standard-input-editing-stream))
  "Call FUNCTION on an input editing stream with an empty buffer and kill ring."
  (input-call-with-pane
   (lambda (pane)
     (block editing
       (with-input-editing (pane :class class)
         (input-clear-kill-history)
         (return-from editing (funcall function pane)))))))

(defun input-send (editor &rest events)
  (dolist (event events)
    (holds (climi::handle-input-editor-event editor event))))

(defun input-send-command (editor command &optional (count 1))
  (loop repeat count do (input-send editor (input-command-event editor command))))

(defun input-send-text (editor text)
  (loop for character across text
        do (input-send editor (if (char= character #\Newline)
                                  (input-command-event editor :newline)
                                  (input-character-event editor character)))))

(defun input-editor-text (editor)
  (copy-seq (stream-input-buffer editor)))

(defproperty input.editor.commands-match-model
    ((operations (list (gen-input-editor-operation))))
    (:suite :mcclim.properties.input :cost :stateful)
  (input-call-with-editor
   (lambda (editor)
     (let ((model (make-input-model)))
       (dolist (operation operations)
         (apply #'input-send editor (input-operation-events editor operation))
         (input-model-operation model operation)
         (holds (string= (input-editor-text editor) (input-model-text model))
                "after ~S" operation)
         (holds (= (stream-insertion-pointer editor) (input-model-point model))
                "after ~S" operation))
       (classify (if (find #\Newline (input-model-text model)) :several-lines :one-line))
       (when (input-model-ring model) (classify :killed))))))

(defun input-type-ahead (pane operations)
  (dolist (operation operations)
    (dolist (event (input-operation-events pane operation))
      (climi::stream-append-gesture pane event)))
  (climi::stream-append-gesture pane (input-command-event pane :activate)))

(defun input-expected-text (operations)
  (let ((model (make-input-model)))
    (dolist (operation operations (input-model-text model))
      (input-model-operation model operation))))

(defproperty input.editor.activated-buffer-matches-model
    ((operations (list (gen-input-editor-operation))))
    (:suite :mcclim.properties.input :cost :heavy)
  (let ((editor nil))
    (input-call-with-pane
     (lambda (pane)
       (input-type-ahead pane operations)
       (with-input-editing (pane)
         (unless editor
           (setf editor pane)
           (input-clear-kill-history))
         (loop do (read-gesture :stream pane)
               until (climi::stream-activated-p pane)))
       (holds (string= (input-editor-text editor) (input-expected-text operations)))))))

(defun input-accept (type operations)
  "What ACCEPT returns, or :STILL-WAITING if it wants more input."
  (input-call-with-pane
   (lambda (pane)
     (let ((cleared nil))
       (input-type-ahead pane operations)
       (handler-case
           (with-input-editing (pane)
             (unless cleared
               (setf cleared t)
               (input-clear-kill-history))
             (accept type :stream pane :prompt nil))
         (climi::sheet-is-mute-for-input () :still-waiting))))))

(defproperty input.editor.accept-string-returns-model
    ((operations (list (gen-input-line-operation))))
    (:suite :mcclim.properties.input :cost :heavy)
  (holds (equal (input-accept 'string operations) (input-expected-text operations))))

;;; The end of input editing

(defun input-type-text (pane text &optional (activate t))
  (loop for character across text
        do (climi::stream-append-gesture pane (input-character-event pane character)))
  (when activate
    (climi::stream-append-gesture pane (input-command-event pane :activate))))

(defun input-read-characters (stream count)
  (loop repeat count collect (read-gesture :stream stream)))

(defproperty input.editor.early-return-leaves-input
    ((counts (list (gen-integer-in 0 3) :max-length 4))
     (nested (gen-boolean))
     (left (gen-integer-in 1 4)))
    (:suite :mcclim.properties.input)
  (input-call-with-pane
   (lambda (pane)
     (let ((text (subseq "abcdefghijklmnopqrst" 0 (+ (reduce #'+ counts) left)))
           (calls 0))
       (labels ((body (stream count)
                  (holds (<= (incf calls) 200) "the body runs again and again")
                  (input-read-characters stream count))
                (edit (stream counts)
                  (when counts
                    (with-input-editing (stream)
                      (append (body stream (first counts))
                              (edit stream (rest counts)))))))
         (input-type-text pane text)
         (let ((read (if nested
                         (edit pane counts)
                         (loop for count in counts
                               append (with-input-editing (pane) (body pane count))))))
           (holds (equal (append read (input-read-characters pane left))
                         (coerce text 'list)))))))))

(defvar *input-nothing-calls* 0)

(defparameter *input-typed-objects*
  '((form "(a b)") (expression "(a b)") (symbol "foo") (integer "42") (string "ab")))

(defproperty input.editor.accept-waits-for-activation
    ((type (gen-member 'form 'expression 'symbol 'integer 'string)) (activate (gen-boolean)))
    (:suite :mcclim.properties.input)
  (let* ((text (second (assoc type *input-typed-objects*)))
         (*package* (find-package '#:clim-properties))
         (object (input-call-with-pane
                  (lambda (pane)
                    (input-type-text pane text activate)
                    (handler-case (values (accept type :stream pane :prompt nil))
                      (climi::sheet-is-mute-for-input () :still-waiting))))))
    (holds (equal object (cond ((not activate) :still-waiting)
                               ((eq type 'string) text)
                               (t (read-from-string text)))))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (define-presentation-type input-nothing ()))

(define-presentation-method accept ((type input-nothing) stream view &key)
  (declare (ignore stream view))
  (holds (<= (incf *input-nothing-calls*) 200) "ACCEPT runs again and again")
  :nothing)

(defproperty input.editor.accept-without-reading-ends
    ((characters (list (gen-member #\a #\b) :max-length 4)))
    (:suite :mcclim.properties.input)
  (let ((*input-nothing-calls* 0))
    (input-call-with-pane
     (lambda (pane)
       (input-type-text pane (coerce characters 'string))
       (holds (eq (handler-case (values (accept 'input-nothing :stream pane :prompt nil))
                    (climi::sheet-is-mute-for-input () :still-waiting))
                  (if characters :still-waiting :nothing)))))))

(defparameter *input-reader-texts*
  '(("(a b)" :at-once) ("((a) b)" :at-once) ("(a \")\" b)" :at-once) ("()" :at-once)
    ("\"a b\"" :at-once) ("\"a\\\"b\"" :at-once) ("#(1 2)" :at-once) ("'(a)" :at-once)
    ("#|x|#(a)" :at-once) ("  (a)" :at-once)
    ("ab" :at-space) ("12" :at-space) ("'ab" :at-space)
    ("#'car" :at-space) ("#\\a" :at-space)
    ("(a b" :never) ("\"a b" :never) ("'" :never))
  "What the reader is given, and when :AUTO-ACTIVATE ends the input.")

(defproperty input.editor.auto-activate-ends-with-the-object
    ((case (gen-integer-in 0 (1- (length *input-reader-texts*))))
     (type (gen-member 'form 'expression 'command-or-form))
     (auto-activate (gen-boolean)) (preserve-whitespace (gen-boolean))
     (space (gen-boolean)))
    (:suite :mcclim.properties.input)
  (destructuring-bind (text ending) (nth case *input-reader-texts*)
    (let ((*package* (find-package '#:clim-properties))
          (options `(:auto-activate ,auto-activate
                     ,@(unless (eq type 'command-or-form)
                         `(:preserve-whitespace ,preserve-whitespace)))))
      (input-call-with-pane
       (lambda (pane)
         (input-type-text pane (if space (concatenate 'string text " ") text) nil)
         (let ((object (handler-case
                           (values (accept `(,(if (eq type 'command-or-form)
                                                  '(command-or-form
                                                    :command-table global-command-table)
                                                  (list type))
                                             ,@options)
                                           :stream pane :prompt nil))
                         (climi::sheet-is-mute-for-input () :still-waiting))))
           (holds (equalp object
                          (if (and auto-activate
                                   (or (eq ending :at-once)
                                       (and space (eq ending :at-space))))
                              (read-from-string text)
                              :still-waiting)))))))))

(defproperty input.editor.auto-activate-leaves-what-follows
    ((form (gen-member "(a b)" "\"a b\"")) (blank (gen-boolean))
     (rest (gen-member "" "xy" "(c)")))
    (:suite :mcclim.properties.input)
  (let ((*package* (find-package '#:clim-properties)))
    (input-call-with-pane
     (lambda (pane)
       (input-type-text pane (format nil "~A~:[~; ~]~A" form blank rest))
       (holds (equal (accept '((form) :auto-activate t) :stream pane :prompt nil)
                     (read-from-string form)))
       (unless (string= rest "")
         (holds (equal (accept 'string :stream pane :prompt nil) rest)))
       (holds (null (handler-case (read-gesture :stream pane :timeout 0)
                      (climi::sheet-is-mute-for-input () nil))))))))

;;; Several ACCEPTs in one editor. Each leaves the gesture that ended it.

(defun input-accept-in-turn (stream types)
  "Accept TYPES, each with a default, and eat the delimiters between them."
  (loop for (type . defaults) on types
        for index from 1
        collect (prog1 (accept type :stream stream :prompt nil :default (- index)
                                    :delimiter-gestures '(#\Space))
                  (when (and defaults (eql (read-gesture :stream stream :peek-p t) #\Space))
                    (read-gesture :stream stream)))))

(defproperty input.editor.accepts-share-an-editor
    ((numbers (list (gen-integer-in 0 99) :max-length 4))
     (more (gen-integer-in 0 2))
     (mistake (gen-member "" "7" "7 8" "7 8 9")))
    (:suite :mcclim.properties.input)
  (let* ((count (max 1 (+ (length numbers) more)))
         (mistake (subseq mistake 0 (min (length mistake) (1- (* 2 count)))))
         (expected (loop for index from 1 to count
                         collect (or (nth (1- index) numbers) (- index)))))
    (input-call-with-pane
     (lambda (pane)
       (input-type-text pane mistake nil)
       (loop repeat (length mistake)
             do (climi::stream-append-gesture pane (input-command-event pane :erase)))
       (input-type-text pane (format nil "~{~D~^ ~}" numbers))
       (holds (equal (handler-case
                         (with-input-editing (pane)
                           (input-accept-in-turn pane (make-list count :initial-element 'integer)))
                       (climi::sheet-is-mute-for-input () :still-waiting))
                     expected))
       (holds (null (handler-case (read-gesture :stream pane :timeout 0)
                      (climi::sheet-is-mute-for-input () nil))))))))

(defproperty input.editor.accept-leaves-its-delimiter
    ((words (list (gen-member "ab" "c" "def") :max-length 3)))
    (:suite :mcclim.properties.input)
  (let ((rest (format nil "~{ ~A~}" words)))
    (input-call-with-pane
     (lambda (pane)
       (input-type-text pane (concatenate 'string "ab" rest))
       (holds (equal (with-input-editing (pane)
                       (list (accept 'string :stream pane :prompt nil
                                             :delimiter-gestures '(#\Space))
                             (accept 'string :stream pane :prompt nil :default "")))
                     (list "ab" rest)))))))

(defproperty input.editor.accept-skips-the-delimiter-before-it
    ((numbers (list (gen-integer-in 0 99) :min-length 1 :max-length 2))
     (blank (gen-boolean)) (erased (gen-boolean)) (prompt (gen-member nil "Number")))
    (:suite :mcclim.properties.input)
  (destructuring-bind (first &optional (second -2)) numbers
    (let ((text (format nil "~D~:[~; ~]~@[~D~]" first (or blank (rest numbers))
                        (second numbers))))
      (input-call-with-pane
       (lambda (pane)
         (when erased
           (input-type-text pane (format nil "~C 8" (char text 0)) nil)
           (loop repeat 2
                 do (climi::stream-append-gesture pane (input-command-event pane :erase))))
         (input-type-text pane (subseq text (if erased 1 0)))
         (let ((buffer nil))
           (holds (equal (with-input-editing (pane)
                           (prog1 (list (accept 'integer :stream pane :prompt nil
                                                         :delimiter-gestures '(#\Space))
                                        (accept 'integer :stream pane :prompt prompt
                                                         :default -2))
                             (setf buffer (coerce (input-editor-text pane) 'string))))
                         (list first second)))
           (holds (equal buffer (format nil "~D~:[~; ~]~D" first
                                        (or blank (rest numbers)) second)))))))))

(defparameter *input-combined-types*
  '(((or integer string) "12" 12) ((or integer string) "ab" "ab")
    ((or integer boolean) "12" 12) ((or integer boolean) "Yes" t)
    (boolean "Yes" t) ((member :red :green) "Red" :red) (keyword ":A" :a)
    ((subset :red :green) "Red" (:red)) (character "a" #\a) (pathname "/a/b.c" #p"/a/b.c")
    ((sequence integer) "3,4" (3 4)) (expression "(1 2)" (1 2)) (input-line "ab" (:line "ab"))
    ((and integer (satisfies evenp)) "12" 12)
    ((or (and integer (satisfies evenp)) string) "13" "13")
    ((or (and integer (satisfies evenp)) boolean) "No" nil)
    (input-completed "ab" (:completed "ab"))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (define-presentation-type input-line ())
  (define-presentation-type input-completed ()))

(define-presentation-method accept
    ((type input-line) stream (view textual-view) &key)
  (let ((token (read-token stream)))
    (if (string= token "")
        (climi::empty-input-for-type type)
        (list :line token))))

(define-presentation-method presentation-typep (object (type input-line))
  (and (consp object) (eq (first object) :line)))

(define-presentation-method accept
    ((type input-completed) stream (view textual-view) &key)
  (let ((string (nth-value 2 (complete-input stream
                                             (lambda (string action)
                                               (declare (ignore action))
                                               (values string t string 1))))))
    (if (string= string "")
        (climi::empty-input-for-type type)
        (list :completed string))))

(define-presentation-method presentation-typep (object (type input-completed))
  (and (consp object) (eq (first object) :completed)))

(defun input-check-types (case place empty blank)
  (destructuring-bind (type text object) (nth case *input-combined-types*)
    (let ((typed (if empty "" text))
          (default (if (stringp object) 4 object))
          (object (if (and empty (stringp object)) 4 object)))
      (input-call-with-pane
       (lambda (pane)
         (flet ((read-it (stream &rest arguments)
                  (values (apply #'accept type :stream stream :prompt nil
                                 (append (when empty (list :default default)) arguments))))
                (read-integer (stream &rest arguments)
                  (values (apply #'accept 'integer :stream stream :prompt nil arguments))))
           (ecase place
             (:alone
              (input-type-text pane typed)
              (holds (equal (read-it pane) object)))
             (:first
              (input-type-text pane (format nil "~A~:[~; 5~]" typed blank))
              (holds (equal (with-input-editing (pane)
                              (list (read-it pane :delimiter-gestures '(#\Space))
                                    (read-integer pane :default -2)))
                            (list object (if blank 5 -2)))))
             (:second
              (let ((text (format nil "~:[~; ~]~A" (or blank (not empty)) typed))
                    (buffer nil))
                (input-type-text pane (concatenate 'string "5" text))
                (holds (equal (with-input-editing (pane)
                                (prog1 (list (read-integer pane :delimiter-gestures '(#\Space))
                                             (read-it pane))
                                  (setf buffer (coerce (input-editor-text pane) 'string))))
                              (list 5 (if (stringp object) text object))))
                (unless (or (stringp object) (string= text ""))
                  (holds (string= (subseq buffer 0 2) "5 "))))))))))))

(defproperty input.editor.types-share-an-editor
    ((case (gen-integer-in 0 (1- (length *input-combined-types*))))
     (place (gen-member :alone :first :second)) (empty (gen-boolean)) (blank (gen-boolean)))
    (:suite :mcclim.properties.input)
  (input-check-types case place empty blank))

;;; Numeric arguments

(defun input-count-events (sheet keys)
  "A digit is typed with Control, :MINUS is Control-minus, :UNIVERSAL is Control-U."
  (loop for key in keys
        collect (case key
                  (:universal (input-command-event sheet :universal))
                  (:minus (input-press sheet :- #\- +control-key+))
                  (t (let ((digit (digit-char key)))
                       (input-press sheet (intern (string digit) '#:keyword) digit
                                    +control-key+))))))

(defun input-count-value (keys)
  (let ((sign 1) (magnitude nil))
    (dolist (key keys (* sign (or magnitude 1)))
      (case key
        (:universal (setf magnitude (* 4 (or magnitude 1))))
        (:minus (setf sign (- sign)))
        (t (setf magnitude (+ (* 10 (or magnitude 0)) key)))))))

(define-input-descriptor :count (keys)
  (every (lambda (key) (or (typep key '(integer 0 9)) (member key '(:universal :minus))))
         keys))

(define-generator gen-input-count () (lambda (value) (descriptor-kind-p value :count))
  (tuple :count (list (gen-member 0 1 2 3 9 :minus :universal) :max-length 3)))

(defparameter *input-opposites*
  '(:forward :backward :forward-word :backward-word :delete :erase
    :delete-word :erase-word :next-line :previous-line))

(defun input-opposite (command)
  (loop for (one other) on *input-opposites* by #'cddr
        when (eq command one) return other
        when (eq command other) return one))

(defun input-model-counted (model command count)
  (let ((command (if (minusp count) (input-opposite command) command))
        (count (abs count)))
    (case command
      (:next-line (input-model-move-lines model count))
      (:previous-line (input-model-move-lines model (- count)))
      (t (loop repeat (min count (1+ (input-model-end model)))
               do (input-model-command model command))))))

(defproperty input.editor.counts-repeat-commands
    ((text (gen-input-text)) (position (gen-natural)) (count (gen-input-count))
     (command (gen-member :forward :backward :forward-word :backward-word :delete
                          :erase :delete-word :erase-word :next-line :previous-line)))
    (:suite :mcclim.properties.input)
  (let ((keys (second count)) (position (mod position (1+ (length text)))))
    (classify (cond ((minusp (input-count-value keys)) :negative)
                    ((zerop (input-count-value keys)) :zero)
                    (t :positive)))
    (input-call-with-editor
     (lambda (editor)
       (let ((model (make-input-model text position)))
         (input-send-text editor text)
         (setf (stream-insertion-pointer editor) position)
         (apply #'input-send editor (input-count-events editor keys))
         (input-send-command editor command)
         (input-model-counted model command (input-count-value keys))
         (holds (string= (input-editor-text editor) (input-model-text model)))
         (holds (= (stream-insertion-pointer editor) (input-model-point model)))
         (setf (stream-insertion-pointer editor) 0)
         (input-send-command editor :forward)
         (holds (= (stream-insertion-pointer editor)
                   (min 1 (input-model-end model)))
                "the count is used once"))))))

(defproperty input.editor.counts-repeat-characters
    ((count (gen-input-count)))
    (:suite :mcclim.properties.input)
  (let ((keys (second count)))
    (when (< 1000 (input-count-value keys)) (discard))
    (input-call-with-editor
     (lambda (editor)
       (apply #'input-send editor (input-count-events editor keys))
       (input-send editor (input-character-event editor #\a))
       (holds (= (length (input-editor-text editor)) (max 1 (input-count-value keys))))))))

;;; Rescanning

(defparameter *input-mistakes* "07,x- ")

(define-input-descriptor :mistake (position text)
  (and (typep position '(integer 0))
       (stringp text)
       (every (lambda (character) (find character *input-mistakes*)) text)))

(define-generator gen-input-mistake ()
    (lambda (value) (descriptor-kind-p value :mistake))
  (tuple :mistake (gen-natural) (gen-string-of *input-mistakes* :max-length 4)))

(defun input-type-operations (text)
  (map 'list (lambda (character) `(:type ,character)) text))

(defun input-type-with-mistakes (text mistakes)
  "Type TEXT, but type each mistake at its position and erase it again."
  (loop for position from 0 to (length text)
        append (loop for (nil place wrong) in mistakes
                     when (= position (mod place (1+ (length text))))
                       append (input-type-operations wrong)
                       and append (loop repeat (length wrong)
                                        collect '(:command :erase)))
        when (< position (length text))
          append (input-type-operations (string (char text position)))))

(defproperty input.editor.rescan-ignores-corrected-errors
    ((integers (list (integer) :min-length 1 :max-length 5))
     (mistakes (list (gen-input-mistake) :max-length 3)))
    (:suite :mcclim.properties.input :cost :heavy)
  (let ((text (format nil "~{~D~^,~}" integers)))
    (classify (if (some (lambda (mistake) (find #\, (third mistake))) mistakes)
                  :erased-delimiter
                  :no-erased-delimiter))
    (holds (equal (input-accept '(sequence integer) (input-type-operations text))
                  integers))
    (holds (equal (input-accept '(sequence integer)
                                (input-type-with-mistakes text mistakes))
                  integers))))

;;; Reading the input again

(defun input-read-again (editor count &optional peeks)
  "COUNT gestures from the start of the input. PEEKS says before which of them to peek."
  (reset-scan-pointer editor 0)
  (setf (climi::%stream-rescan-queued-p editor) nil)
  (loop for index below count
        for peeked = (and (nth index peeks) (read-gesture :stream editor :peek-p t))
        for gesture = (read-gesture :stream editor)
        do (when peeked (holds (eql peeked gesture)))
        collect gesture))

(defproperty input.editor.reads-again-what-is-before-the-cursor
    ((text (gen-input-text)) (position (gen-natural))
     (peeks (list (gen-boolean) :max-length 12)) (accelerator (gen-boolean)))
    (:suite :mcclim.properties.input)
  (when (find #\Newline text) (classify :several-lines))
  (let ((position (mod position (1+ (length text)))) (signals 0))
    (input-call-with-editor
     (lambda (editor)
       (input-send-text editor text)
       (setf (stream-insertion-pointer editor) position)
       (climi::with-accelerator-gestures ((if accelerator (list #\a) '()) :override t)
         (handler-bind ((accelerator-gesture (lambda (condition)
                                               (declare (ignore condition))
                                               (incf signals))))
           (holds (equal (coerce (input-read-again editor position peeks) 'string)
                         (subseq text 0 position)))
           (holds (= (stream-scan-pointer editor) position))
           (holds (= signals (if accelerator (count #\a text :end position) 0)))
           (holds (null (handler-case (read-gesture :stream editor :timeout 0)
                          (climi::sheet-is-mute-for-input () nil))))))))))

(defproperty input.editor.reading-again-looks-up-no-lines
    ((count (gen-integer-in 2 80)))
    (:suite :mcclim.properties.input :cost :stateful)
  (let ((text (input-text-of-lines count)))
    (input-call-with-editor
     (lambda (editor)
       (input-send-text editor text)
       (let ((*input-found-lines* 0))
         (input-read-again editor (length text))
         (holds (<= *input-found-lines* 4) "~D lookups for ~D lines"
                *input-found-lines* count))))))

(define-regression input.editor.reads-again-what-is-before-the-cursor.pin
    input.editor.reads-again-what-is-before-the-cursor
  "ab

b a" 5 (nil t nil t t) t)

(define-regression input.editor.reading-again-looks-up-no-lines.pin
    input.editor.reading-again-looks-up-no-lines
  60)

;;; A subclass with its own method for reading

(defclass input-noting-stream (standard-input-editing-stream)
  ((noted :initform '() :accessor input-noted)))

(defmethod stream-read-gesture ((stream input-noting-stream) &key &allow-other-keys)
  (multiple-value-bind (gesture reason) (call-next-method)
    (push gesture (input-noted stream))
    (values gesture reason)))

(defproperty input.editor.a-subclass-reads-each-character
    ((text (gen-input-text)))
    (:suite :mcclim.properties.input)
  (input-call-with-editor
   (lambda (editor)
     (input-send-text editor text)
     (setf (input-noted editor) '())
     (input-read-again editor (length text))
     (holds (equal text (coerce (reverse (input-noted editor)) 'string))))
   'input-noting-stream))

(defun input-read-while-edited (class text position accelerator command)
  "What is read up to the first ACCELERATOR, whose handler sends COMMAND, and what is left."
  (input-call-with-editor
   (lambda (editor)
     (let ((edited nil))
       (input-send-text editor text)
       (setf (stream-insertion-pointer editor) position)
       (reset-scan-pointer editor 0)
       (setf (climi::%stream-rescan-queued-p editor) nil)
       (climi::with-accelerator-gestures ((list accelerator) :override t)
         (handler-bind ((accelerator-gesture
                          (lambda (condition)
                            (declare (ignore condition))
                            (unless edited
                              (setf edited t)
                              (input-send editor (input-command-event editor command))))))
           (list (loop collect (read-gesture :stream editor) until edited)
                 (stream-scan-pointer editor)
                 (input-editor-text editor))))))
   class))

(defproperty input.editor.a-handler-may-edit-the-input
    ((before (gen-input-text)) (after (gen-input-text)) (position (gen-natural))
     (accelerator (gen-member #\a #\Newline))
     (command (gen-member :clear :kill-line :erase :newline :bob)))
    (:suite :mcclim.properties.input)
  (let* ((text (format nil "~A~C~A" before accelerator after))
         (position (+ 1 (length before) (mod position (1+ (length after))))))
    (holds (equal (input-read-while-edited 'input-noting-stream text position accelerator command)
                  (input-read-while-edited 'standard-input-editing-stream
                                           text position accelerator command)))))

(define-regression input.editor.a-subclass-reads-each-character.pin
    input.editor.a-subclass-reads-each-character
  "ab c")

(define-regression input.editor.a-handler-may-edit-the-input.cleared
    input.editor.a-handler-may-edit-the-input
  "b" "b" 1 #\a :clear)

(define-regression input.editor.a-handler-may-edit-the-input.next-line-gone
    input.editor.a-handler-may-edit-the-input
  "b" "b" 0 #\Newline :clear)

(define-planted-defect input.editor.reads-past-the-methods-of-a-subclass
    (:suite :mcclim.properties.input :function climi::reads-the-short-way-p)
  (lambda (stream)
    (declare (ignore stream))
    t))

(define-planted-defect input.editor.goes-on-with-the-item-before-the-signal
    (:suite :mcclim.properties.input :function climi::scan-place)
  (lambda (stream scan)
    (declare (ignore stream scan))
    (list nil)))

(define-planted-defect input.editor.reads-again-the-long-way
    (:suite :mcclim.properties.input :function climi::scan-plain-character)
  (lambda (stream peek-p)
    (declare (ignore stream peek-p))
    nil))

(define-planted-defect input.editor.reads-again-past-the-cursor
    (:suite :mcclim.properties.input :function climi::scan-before-edit-p)
  (lambda (stream scan edit)
    (or (call-original stream scan edit)
        (not (cluffer:end-of-line-p scan)))))

;;; Showing the input in chunks of lines

(defproperty input.editor.chunks-hold-all-lines
    ((count (gen-integer-in 1 300))
     (heads (list (gen-integer-in 0 299) :max-length 30)))
    (:suite :mcclim.properties.input)
  (let ((chunks (climi::line-chunks count (lambda (number) (member number heads)))))
    (destructuring-bind (least new greatest) climi::*input-chunk-sizes*
      (declare (ignore new))
      (holds (eql 0 (car (first chunks))))
      (holds (eql count (cdr (first (last chunks)))))
      (loop for ((start . end) next) on chunks
            do (holds (<= 1 (- end start) greatest))
               (when next
                 (holds (= end (car next)))
                 (holds (<= least (- end start)))))
      (holds (equal chunks (climi::line-chunks
                            count (lambda (number) (assoc number chunks))))
             "the chunks do not stay as they are"))))

(defun input-shown-texts (editor)
  (let ((texts '()))
    (climi::map-over-text-records
     (lambda (record start end index)
       (declare (ignore start end))
       (push (list index
                   (when (typep record 'climi::draw-text-output-record)
                     (copy-seq (slot-value record 'climi::string)))
                   (mapcar #'rational
                           (multiple-value-list (output-record-position record))))
             texts))
     (climi::%stream-prompt-record editor))
    (nreverse texts)))

(defun input-redraw (editor)
  (setf (climi::%stream-rescanning-p editor) nil)
  (redraw-input-buffer editor))

;;; The record around the input runs again only if the time of the buffer is another one.
(defun input-forget-what-is-shown (editor)
  (setf (climi::input-editor-display-timestamp editor) -1
        (climi::output-record-cache-value (climi::%stream-prompt-record editor)) nil)
  (clrhash (climi::input-chunk-heads editor)))

(defproperty input.editor.shows-what-it-would-show-anew
    ((count (gen-integer-in 1 100)) (position (gen-natural))
     (operations (list (gen-input-editor-operation) :max-length 8)))
    (:suite :mcclim.properties.input :cost :heavy)
  (input-call-with-editor
   (lambda (editor)
     (replace-input editor (input-text-of-lines count))
     (setf (stream-insertion-pointer editor)
           (mod position (1+ (climi::stream-fill-pointer editor))))
     (input-redraw editor)
     (dolist (operation operations)
       (apply #'input-send editor (input-operation-events editor operation))
       (input-redraw editor))
     (let ((shown (input-shown-texts editor)))
       (input-forget-what-is-shown editor)
       (input-redraw editor)
       (holds (equal shown (input-shown-texts editor)))))))

(define-regression input.editor.chunks-hold-all-lines.pin
    input.editor.chunks-hold-all-lines
  200 (3 40 150))

(define-regression input.editor.shows-what-it-would-show-anew.pin
    input.editor.shows-what-it-would-show-anew
  100 150 ((:type #\a) (:command :newline) (:command :erase) (:command :kill-line)
           (:command :kill-line) (:command :eob) (:type #\b)))

(define-regression input.editor.shows-what-it-would-show-anew.cleared
    input.editor.shows-what-it-would-show-anew
  100 150 ((:type #\a) (:command :clear) (:type #\a)))

(define-regression input.editor.shows-what-it-would-show-anew.one-chunk-and-several
    input.editor.shows-what-it-would-show-anew
  64 0 ((:type #\a) (:command :newline) (:type #\b) (:command :erase) (:command :erase)
        (:type #\c) (:command :newline)))

(define-regression input.editor.shows-what-it-would-show-anew.lines-that-move
    input.editor.shows-what-it-would-show-anew
  3 3 ((:command :newline) (:command :bob) (:command :delete-word) (:command :kill-line)))

;;; An object in the input that edits the input when it is shown for the first time

(defclass input-editing-item ()
  ((edit :initarg :edit :accessor input-item-edit)))

(defmethod print-object ((item input-editing-item) stream)
  (alexandria:when-let ((edit (shiftf (input-item-edit item) nil)))
    (funcall edit))
  (write-string "item" stream))

(defproperty input.editor.shows-a-text-that-gets-shorter
    ((count (gen-integer-in 1 100)) (place (gen-natural)) (deletions (gen-integer-in 1 20)))
    (:suite :mcclim.properties.input :cost :heavy)
  (input-call-with-editor
   (lambda (editor)
     (replace-input editor (input-text-of-lines count))
     (let* ((buffer (climi::editor-buffer editor))
            (cursor (climi::find-cursor editor :edit))
            (place (mod place count))
            (item (make-instance 'input-editing-item
                                 :edit (lambda ()
                                         (loop repeat deletions
                                               while (< (+ 2 place) (cluffer:line-count buffer))
                                               do (climi::smooth-jump-line buffer cursor (1+ place))
                                                  (climi::smooth-delete-line cursor))))))
       (climi::smooth-jump-line buffer cursor place)
       (climi::smooth-insert-item cursor item)
       (input-redraw editor)
       (holds (null (input-item-edit item)))
       (let ((shown (input-shown-texts editor)))
         (input-forget-what-is-shown editor)
         (input-redraw editor)
         (holds (equal shown (input-shown-texts editor))))))))

(define-regression input.editor.shows-a-text-that-gets-shorter.one-chunk
    input.editor.shows-a-text-that-gets-shorter
  7 0 8)

(define-regression input.editor.shows-a-text-that-gets-shorter.several-chunks
    input.editor.shows-a-text-that-gets-shorter
  100 3 20)

(define-planted-defect input.editor.shows-lines-that-are-gone
    (:suite :mcclim.properties.input :function climi::line-to-show)
  (lambda (buffer lines number time)
    (declare (ignore buffer time))
    (aref lines number)))

(defproperty input.editor.finds-the-cursor-in-its-chunk
    ((lengths (list (gen-member 0 0 1 5) :min-length 1 :max-length 8))
     (times (gen-integer-in 1 25))
     (operations (list (gen-input-editor-operation) :max-length 6))
     (place (gen-natural)))
    (:suite :mcclim.properties.input :cost :heavy)
  (input-call-with-editor
   (lambda (editor)
     (let ((style (medium-text-style editor)))
       (flet ((check ()
                (let ((places (multiple-value-list (climi::edit-cursor-place editor style)))
                      (chunks (shiftf (climi::shown-chunks editor) '())))
                  (when chunks (classify :several-chunks))
                  (holds (equalp places
                                 (multiple-value-list (climi::edit-cursor-place editor style))))
                  (setf (climi::shown-chunks editor) chunks))))
         (replace-input editor
                        (format nil "~{~A~^~%~}"
                                (loop repeat times
                                      nconc (loop for length in lengths
                                                  collect (make-string length
                                                                       :initial-element #\m)))))
         (input-redraw editor)
         (dolist (operation operations)
           (apply #'input-send editor (input-operation-events editor operation))
           (input-redraw editor)
           (check))
         (setf (stream-insertion-pointer editor)
               (mod place (1+ (climi::stream-fill-pointer editor))))
         (input-redraw editor)
         (check))))))

(define-regression input.editor.finds-the-cursor-in-its-chunk.last-chunk
    input.editor.finds-the-cursor-in-its-chunk
  (5 0 5 5 0 0 1) 15 ((:type #\a) (:command :newline)) 400)

(define-regression input.editor.finds-the-cursor-in-its-chunk.empty-lines
    input.editor.finds-the-cursor-in-its-chunk
  (0) 100 ((:command :newline) (:command :erase)) 32)

(defproperty input.editor.keeps-no-old-answer-about-accelerators
    ((character (gen-member #\a #\Newline #\e)))
    (:suite :mcclim.properties.input :cost :stateful)
  (input-call-with-editor
   (lambda (editor)
     (flet ((answers ()
              (loop repeat 2 collect (climi::signalled-character-p editor character))))
       (climi::delete-gesture-name 'input-test-gesture)
       ;; Outside of this the input editor has gestures of its own, a newline for one.
       (climi::without-gesture-conditions (t)
         (climi::with-accelerator-gestures ('(input-test-gesture) :override t)
          (unwind-protect
               (progn
                 (holds (equal '(nil nil) (answers)))
                 (climi::add-gesture-name 'input-test-gesture :keyboard (list character))
                 (holds (equal '(t t) (answers)))
                 (climi::with-accelerator-gestures (nil :override t)
                   (holds (equal '(nil nil) (answers))))
                 (holds (equal '(t t) (answers))))
            (climi::delete-gesture-name 'input-test-gesture))
          (holds (equal '(nil nil) (answers)))))))))

(define-regression input.editor.keeps-no-old-answer-about-accelerators.pin
    input.editor.keeps-no-old-answer-about-accelerators
  #\a)

(define-planted-defect input.editor.counts-from-the-wrong-line
    (:suite :mcclim.properties.input :function climi::record-around-cursor)
  (lambda (stream)
    (multiple-value-bind (record index) (call-original stream)
      (values record (if (climi::shown-chunks stream) (max 0 (- index 2)) index)))))

(define-planted-defect input.editor.never-asks-again-about-a-character
    (:suite :mcclim.properties.input :function climi::signalled-character-p)
  (let ((answers (make-hash-table)))
    (lambda (stream character)
      (alexandria:ensure-gethash character answers (call-original stream character)))))

(define-planted-defect input.editor.never-divides-a-chunk
    (:suite :mcclim.properties.input :function climi::line-chunks)
  (lambda (count begins-chunk-p)
    (declare (ignore begins-chunk-p))
    (list (cons 0 count))))

(define-planted-defect input.editor.shows-old-lines
    (:suite :mcclim.properties.input :function climi::line-modified-p)
  (lambda (line time)
    (and (minusp time)
         (call-original line time))))

;;; Kill and yank

(defun input-kill-then-yank (text position kill counted)
  (input-call-with-editor
   (lambda (editor)
     (input-send-text editor text)
     (setf (stream-insertion-pointer editor) (mod position (1+ (length text))))
     (when counted
       (input-send-command editor :universal))
     (input-send-command editor kill)
     (classify (if (string= (input-editor-text editor) text) :nothing-killed :killed))
     (input-send-command editor :yank)
     (input-editor-text editor))))

(defproperty input.editor.kill-then-yank-restores
    ((text (gen-input-text)) (position (gen-natural))
     (kill (gen-member :kill-line :delete-word :erase-word :delete-sexp :erase-sexp)))
    (:suite :mcclim.properties.input)
  (holds (string= (input-kill-then-yank text position kill nil) text)))

(defproperty input.editor.counted-kill-then-yank-restores
    ((text (gen-input-text)) (position (gen-natural))
     (kill (gen-member :kill-line :delete-word :erase-word :delete-sexp :erase-sexp
                       :delete :erase)))
    (:suite :mcclim.properties.input)
  (holds (string= (input-kill-then-yank text position kill t) text)))

(defproperty input.editor.counted-deletion-joins-the-kill-before-it
    ((text (gen-input-text)) (position (gen-natural)) (count (gen-integer-in 2 9))
     (commands (gen-member '(:delete-word :delete) '(:erase-word :erase)
                           '(:delete-word :delete-word))))
    (:suite :mcclim.properties.input)
  (input-call-with-editor
   (lambda (editor)
     (input-send-text editor text)
     (setf (stream-insertion-pointer editor) (mod position (1+ (length text))))
     (input-send-command editor (first commands))
     (apply #'input-send editor (input-count-events editor (list count)))
     (input-send-command editor (second commands))
     (input-send-command editor :yank)
     (holds (string= (input-editor-text editor) text)))))

(defun input-kill-entries (editor count &optional (start 0))
  "Kill COUNT lines, each a different digit, as separate entries."
  (loop for index from start below (+ start count)
        do (input-send editor (input-character-event editor (digit-char index 36)))
           (input-send-command editor :bol)
           (input-send-command editor :kill-line)))

(defproperty input.editor.yank-next-goes-round-the-ring
    ((entries (gen-integer-in 1 6)) (steps (gen-integer-in 0 8)))
    (:suite :mcclim.properties.input)
  (input-call-with-editor
   (lambda (editor)
     (input-kill-entries editor entries)
     (input-send-command editor :yank)
     (input-send-command editor :yank-next steps)
     (holds (string= (input-editor-text editor)
                     (string (digit-char (mod (- entries 1 steps) entries) 36)))))))

(defproperty input.editor.kill-goes-to-the-front-of-the-ring
    ((entries (gen-integer-in 1 6)) (steps (gen-integer-in 0 5)))
    (:suite :mcclim.properties.input)
  (input-call-with-editor
   (lambda (editor)
     (input-kill-entries editor entries)
     (input-send-command editor :yank)
     (input-send-command editor :yank-next steps)
     (input-send-command editor :clear)
     (input-kill-entries editor 1 entries)
     (input-send-command editor :yank)
     (holds (string= (input-editor-text editor) (string (digit-char entries 36))))
     (input-send-command editor :yank-next)
     (holds (string= (input-editor-text editor)
                     (string (digit-char (1- entries) 36)))))))

(defproperty input.editor.transpose-permutes-the-text
    ((text (gen-input-text)) (position (gen-natural)))
    (:suite :mcclim.properties.input)
  (input-call-with-editor
   (lambda (editor)
     (input-send-text editor text)
     (setf (stream-insertion-pointer editor) (mod position (1+ (length text))))
     (input-send-command editor :transpose)
     (holds (string= (sort (input-editor-text editor) #'char<)
                     (sort (copy-seq text) #'char<))))))

(defproperty input.editor.transpose-swaps-neighbours
    ((text (gen-input-text)) (position (gen-natural)))
    (:suite :mcclim.properties.input)
  (let* ((position (mod position (1+ (length text))))
         (middle (min position (1- (length text))))
         (expected (copy-seq text)))
    (cond ((plusp middle)
           (classify (if (find #\Newline text :start (1- middle) :end (1+ middle))
                         :swapped-a-newline
                         :swapped))
           (rotatef (char expected (1- middle)) (char expected middle)))
          (t
           (classify :nothing-to-swap)))
    (input-call-with-editor
     (lambda (editor)
       (input-send-text editor text)
       (setf (stream-insertion-pointer editor) position)
       (input-send-command editor :transpose)
       (holds (string= (input-editor-text editor) expected))
       (holds (= (stream-insertion-pointer editor)
                 (if (plusp middle) (1+ middle) position)))))))

;;; S-expressions

(defun input-edited (text position &rest commands)
  "The text and the position after COMMANDS, starting with TEXT and POSITION."
  (input-call-with-editor
   (lambda (editor)
     (input-send-text editor text)
     (setf (stream-insertion-pointer editor) position)
     (dolist (command commands)
       (input-send-command editor command))
     (values (input-editor-text editor) (stream-insertion-pointer editor)))))

(defparameter *input-expressions*
  '("ab" "a-b" "\"a (b\"" "\"a) b\"" "|a (b|" "()" "(a)" "'a" "(a (b \")\") ())"))
(defparameter *input-prefixes* '("" "'" "`" "," ",@" "#" "#'"))

(define-input-descriptor :list (prefix expressions)
  (and (find prefix *input-prefixes* :test #'equal)
       (every (lambda (expression)
                (find expression *input-expressions* :test #'equal))
              expressions)))

(define-generator gen-input-list () (lambda (value) (descriptor-kind-p value :list))
  (tuple :list (apply #'gen-member *input-prefixes*)
         (list (apply #'gen-member *input-expressions*) :max-length 4)))

(defun input-list-text (list)
  (destructuring-bind (prefix expressions) (rest list)
    (format nil "~A(~{~A~^ ~})" prefix expressions)))

(defproperty input.editor.sexp-commands-treat-a-list-as-one-thing
    ((list (gen-input-list)))
    (:suite :mcclim.properties.input)
  (let* ((expression (input-list-text list))
         (text (format nil "a ~A b" expression))
         (open (+ 2 (length (second list))))
         (end (+ 2 (length expression))))
    (flet ((check (start command expected-text expected-position)
             (multiple-value-bind (text position) (input-edited text start command)
               (holds (string= text expected-text) "~S" command)
               (holds (= position expected-position) "~S" command))))
      (check 1 :forward-sexp text end)
      (check end :backward-sexp text open)
      (check 1 :delete-sexp "a b" 1)
      (check end :erase-sexp (format nil "a ~A b" (second list)) open))))

(defproperty input.editor.sexp-commands-accept-any-text
    ((text (gen-string-of "ab ()\"|#',")) (position (gen-natural))
     (kill (gen-member :delete-sexp :erase-sexp)))
    (:suite :mcclim.properties.input)
  (let ((position (mod position (1+ (length text)))))
    (holds (string= (input-kill-then-yank text position kill nil) text))
    (holds (<= position (nth-value 1 (input-edited text position :forward-sexp))))
    (holds (>= position (nth-value 1 (input-edited text position :backward-sexp))))
    (holds (string= (sort (input-edited text position :transpose-sexps) #'char<)
                    (sort (copy-seq text) #'char<)))))

(defproperty input.editor.transpose-sexps-keeps-the-separator
    ((first (apply #'gen-member (remove "'a" *input-expressions* :test #'equal)))
     (second (apply #'gen-member (remove "'a" *input-expressions* :test #'equal)))
     (separator (gen-member " " "  " (string #\Newline))))
    (:suite :mcclim.properties.input)
  (multiple-value-bind (text position)
      (input-edited (concatenate 'string "(" first separator second " b)")
                    (1+ (length first)) :transpose-sexps)
    (holds (string= text (concatenate 'string "(" second separator first " b)")))
    (holds (= position (+ 1 (length first) (length separator) (length second))))))

(defproperty input.editor.insert-parentheses-puts-the-cursor-inside
    ((text (gen-input-text)) (position (gen-natural)))
    (:suite :mcclim.properties.input)
  (let ((position (mod position (1+ (length text)))))
    (multiple-value-bind (edited point)
        (input-edited text position :insert-parentheses)
      (holds (string= edited (concatenate 'string (subseq text 0 position) "()"
                                          (subseq text position))))
      (holds (= point (1+ position))))))

;;; Equal entries

(defproperty input.editor.yank-next-skips-equal-entries
    ((words (list (gen-member "a" "b") :min-length 1 :max-length 5))
     (steps (gen-integer-in 0 3)))
    (:suite :mcclim.properties.input)
  (input-call-with-editor
   (lambda (editor)
     (dolist (word words)
       (input-send-text editor word)
       (input-send-command editor :bol)
       (input-send-command editor :kill-line))
     (input-send-command editor :yank)
     (loop with other = (if (every #'equal words (rest words))
                            (first (last words))
                            nil)
           with expected = (first (last words))
           repeat steps
           do (input-send-command editor :yank-next)
              (unless other
                (setf expected (if (string= expected "a") "b" "a")))
              (holds (string= (input-editor-text editor) expected)))
     (classify (if (every #'equal words (rest words)) :all-equal :different)))))

(defun input-call-with-selection (value function)
  "Call FUNCTION while each request for a selection returns VALUE and none is published."
  (let ((request (fdefinition 'clime:request-selection))
        (publish (fdefinition 'clime:publish-selection)))
    (unwind-protect
         (progn
           (setf (fdefinition 'clime:request-selection) (constantly value)
                 (fdefinition 'clime:publish-selection) (constantly nil))
           (funcall function))
      (setf (fdefinition 'clime:request-selection) request
            (fdefinition 'clime:publish-selection) publish))))

(defproperty input.editor.yank-prefers-a-foreign-clipboard
    ((foreign (gen-boolean)))
    (:suite :mcclim.properties.input)
  (input-call-with-editor
   (lambda (editor)
     (input-kill-entries editor 2)
     (let ((climi::*killring-uses-clipboard* t)
           (clipboard (if foreign "foreign" "1")))
       (input-call-with-selection
        clipboard
        (lambda ()
          (input-send-command editor :yank)
          (holds (string= (input-editor-text editor) clipboard))
          (input-send-command editor :yank-next)
          (holds (string= (input-editor-text editor) (if foreign "1" "0")))
          (input-send-text editor "x")
          (input-send-command editor :yank)
          (holds (string= (input-editor-text editor) (if foreign "1xforeign" "0x0")))))))))

;;; The case of words

(defun input-word-boundaries (text backward)
  "The ends of the words in TEXT, or their starts in reverse."
  (flet ((word-p (index)
           (and (< -1 index (length text)) (alphanumericp (char text index)))))
    (if backward
        (loop for index from (length text) downto 0
              when (and (word-p index) (not (word-p (1- index)))) collect index)
        (loop for index from 0 to (length text)
              when (and (word-p (1- index)) (not (word-p index))) collect index))))

(defun input-words-away (text position count)
  "Where COUNT words from POSITION end, or the last word if there are fewer."
  (let* ((backward (minusp count))
         (boundaries (remove-if (if backward
                                    (lambda (index) (>= index position))
                                    (lambda (index) (<= index position)))
                                (input-word-boundaries text backward)))
         (reached (subseq boundaries 0 (min (abs count) (length boundaries)))))
    (or (first (last reached)) position)))

(defproperty input.editor.word-case-commands
    ((text (gen-string-of (coerce '(#\a #\B #\- #\Space #\Newline) 'string)))
     (position (gen-natural)) (count (gen-input-count))
     (command (gen-member :upcase-word :downcase-word :capitalize-word)))
    (:suite :mcclim.properties.input)
  (let* ((position (mod position (1+ (length text))))
         (value (input-count-value (second count)))
         (other (input-words-away text position value))
         (start (min position other))
         (end (max position other))
         (region (subseq text start end)))
    (classify (cond ((= start end) :no-word) ((minusp value) :backward) (t :forward)))
    (input-call-with-editor
     (lambda (editor)
       (input-send-text editor text)
       (setf (stream-insertion-pointer editor) position)
       (apply #'input-send editor (input-count-events editor (second count)))
       (input-send-command editor command)
       (holds (string= (input-editor-text editor)
                       (concatenate 'string (subseq text 0 start)
                                    (ecase command
                                      (:upcase-word (string-upcase region))
                                      (:downcase-word (string-downcase region))
                                      (:capitalize-word (string-capitalize region)))
                                    (subseq text end))))
       (holds (= (stream-insertion-pointer editor) end))))))

(defproperty input.editor.transpose-words-keeps-the-separator
    ((first (gen-member "a" "ab" "abc"))
     (second (gen-member "a" "ab" "abc"))
     (separator (gen-member " " "  " ", " "-" (string #\Newline)))
     (offset (gen-natural)))
    (:suite :mcclim.properties.input)
  (let ((offset (mod offset (+ (length separator) (length second)))))
    (classify (if (< offset (length separator)) :between :inside-the-second))
    (multiple-value-bind (text position)
        (input-edited (concatenate 'string "- " first separator second " a")
                      (+ 2 (length first) offset) :transpose-words)
      (holds (string= text (concatenate 'string "- " second separator first " a")))
      (holds (= position (+ 2 (length first) (length separator) (length second)))))))

(defproperty input.editor.transpose-words-needs-two-words
    ((word (gen-member "a" "ab" "abc")) (offset (gen-natural)))
    (:suite :mcclim.properties.input)
  (let ((offset (mod offset (length word)))
        (text (format nil "~A ab" word)))
    (multiple-value-bind (edited position) (input-edited text offset :transpose-words)
      (holds (string= edited text))
      (holds (= position offset)))
    (holds (string= (input-edited text (length text) :transpose-words) text))))

;;; Scrolling

(define-application-frame input-scroll-frame () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars :vertical)
          (typed :interactor))
  (:layouts (default (vertically () (200 canvas) (100 typed)))))

(defun input-call-with-scroll-frame (function)
  "Call FUNCTION on an editor in the interactor and on the output pane, which is
several pages long and shows its start."
  (let* ((manager (find-frame-manager :port (find-port :server-path '(:null))))
         (*application-frame* (make-application-frame 'input-scroll-frame
                                                      :frame-manager manager
                                                      :width 400 :height 300))
         (climi::*killring-uses-clipboard* nil))
    (enable-frame *application-frame*)
    (unwind-protect
         (let ((canvas (find-pane-named *application-frame* 'canvas))
               (typed (find-pane-named *application-frame* 'typed)))
           (draw-rectangle* canvas 0 0 10 2400)
           (change-space-requirements canvas)
           (scroll-extent canvas 0 0)
           (block editing
             (with-input-editing (typed)
               (return-from editing (funcall function typed canvas)))))
      (destroy-frame *application-frame*))))

(defun input-top (pane)
  (bounding-rectangle-min-y (pane-viewport-region pane)))

(defproperty input.editor.scrolling-moves-the-output
    ((count (gen-integer-in 1 9)))
    (:suite :mcclim.properties.input)
  (input-call-with-scroll-frame
   (lambda (editor canvas)
     (let ((start (input-top canvas))
           (page (bounding-rectangle-height (pane-viewport-region canvas)))
           (line (stream-line-height canvas)))
       (input-send-text editor "ab")
       (input-send-command editor :backward)
       (flet ((scroll (command &rest keys)
                (apply #'input-send editor (input-count-events editor keys))
                (input-send-command editor command)
                (- (input-top canvas) start)))
         (let ((distance (if (= count 1) page (* count line))))
           (holds (= (scroll :scroll-forward count) distance))
           (holds (= (scroll :scroll-forward :minus) (- distance line)))
           (holds (= (scroll :scroll-backward :minus) distance))
           (holds (= (scroll :scroll-forward) (+ distance page)))
           (holds (= (scroll :scroll-backward) distance))
           (holds (= (scroll :scroll-backward count) 0))
           (holds (= (scroll :scroll-backward) 0))))
       (holds (string= (input-editor-text editor) "ab"))
       (holds (= (stream-insertion-pointer editor) 1))))))

;;; Messages below the input

(eval-when (:compile-toplevel :load-toplevel :execute)
  (define-presentation-type input-refused (text)))

(define-presentation-method accept ((type input-refused) stream (view textual-view) &key)
  (read-token stream)
  (simple-parse-error "~A" text))

(defvar *input-beeps* 0)

(defclass input-beeping-pane (interactor-pane) ())

(defmethod medium-beep ((pane input-beeping-pane))
  (incf *input-beeps*))

(define-application-frame input-message-frame () ()
  (:menu-bar nil)
  (:pane (make-clim-stream-pane :type 'input-beeping-pane :scroll-bars :vertical)))

(defun input-look (editor)
  "The places of the pane of EDITOR, the edit cursor and the message, and the beeps so far."
  (flet ((place (region)
           (when region
             (with-bounding-rectangle* (left top right bottom) region
               (declare (ignore left right))
               (list top bottom)))))
    (list (place (pane-viewport-region (climi::encapsulating-stream-stream editor)))
          (place (climi::editing-cursor editor))
          (place (climi::stream-typeout-record editor))
          *input-beeps*)))

(defun input-looks (type lines-before &rest keys)
  "Write LINES-BEFORE lines, ACCEPT TYPE and type KEYS, characters and names of commands. Return
how the pane looks after each of them."
  (let* ((manager (find-frame-manager :port (find-port :server-path '(:null))))
         (*application-frame* (make-application-frame 'input-message-frame
                                                      :frame-manager manager
                                                      :width 400 :height 100))
         (climi::*killring-uses-clipboard* nil)
         (*input-beeps* 0)
         (looks '()))
    (enable-frame *application-frame*)
    (unwind-protect
         (let ((pane (frame-standard-output *application-frame*)))
           (dotimes (line lines-before)
             (format pane "line ~D~%" line))
           (block typing
             (labels ((next (editor)
                        (when editor
                          (push (input-look editor) looks))
                        (when (null keys)
                          (return-from typing))
                        (let ((key (pop keys)))
                          (climi::stream-append-gesture
                           pane (if (characterp key)
                                    (input-character-event pane key)
                                    (input-command-event pane key))))
                        (queue-event pane (make-instance
                                           'climi::lambda-event
                                           :sheet pane
                                           :thunk (lambda ()
                                                    (next climi::*input-editing-stream*))))))
               (next nil)
               (accept type :stream pane :prompt nil))))
      (destroy-frame *application-frame*))
    (nreverse looks)))

(defproperty input.editor.a-message-is-scrolled-into-view
    ((lines-before (gen-integer-in 0 40)) (lines (gen-integer-in 1 40)))
    (:suite :mcclim.properties.input)
  "The line with the cursor stays visible, and the message as far as there is room below it."
  (flet ((visible-p (look)
           (destructuring-bind ((top bottom) (cursor-top cursor-bottom) message beeps) look
             (declare (ignore message beeps))
             (<= top cursor-top cursor-bottom bottom))))
    (destructuring-bind (typed shown gone again shown-again)
        (input-looks `(input-refused ,(format nil "~V@{~A~:*~^~%~}" lines "refused"))
                     lines-before #\a :activate :erase #\a :activate)
      (dolist (look (list typed shown gone again shown-again))
        (holds (visible-p look)))
      (dolist (look (list typed gone again))
        (holds (null (third look))))
      (dolist (look (list shown shown-again))
        (destructuring-bind ((top bottom) (cursor-top cursor-bottom) message beeps) look
          (declare (ignore beeps))
          (holds (not (null message)))
          (destructuring-bind (message-top message-bottom) message
            (holds (<= cursor-bottom message-top))
            (cond ((<= message-bottom bottom)
                   (classify :whole))
                  (t
                   (classify :higher-than-the-pane)
                   (holds (< (abs (- top cursor-top)) 1)))))))
      (holds (equal (mapcar #'fourth (list typed shown gone again shown-again))
                    '(0 1 1 1 2))
             "beeps")
      (holds (equal (first again) (first gone)) "the pane keeps its place"))))

(defun input-message-rows (type typed width &optional (left-margin 0))
  "The rows of the message about the text TYPED for TYPE in a pane of WIDTH, lists of their text
and right edge."
  (let ((rows '()))
    (labels ((visit (record)
               (if (typep record 'climi::draw-text-output-record)
                   (with-bounding-rectangle* (left top right bottom) record
                     (declare (ignore left bottom))
                     (push (list (slot-value record 'climi::string) right top) rows))
                   (map-over-output-records #'visit record))))
      (with-raster-image (pane :width width :height 400)
        (setf (climi::stream-text-margins pane) `(:left (:absolute ,left-margin)))
        (setf (stream-cursor-position pane) (values left-margin 0))
        (input-type-text pane typed)
        (block typing
          (handler-bind ((climi::sheet-is-mute-for-input
                           (lambda (condition)
                             (declare (ignore condition))
                             (visit (climi::stream-typeout-record climi::*input-editing-stream*))
                             (return-from typing))))
            (accept type :stream pane :prompt nil)))))
    (mapcar (lambda (row) (subseq row 0 2)) (sort (nreverse rows) #'< :key #'third))))

(defproperty input.editor.a-message-fits-the-pane
    ((lengths (list (gen-integer-in 1 40) :min-length 1 :max-length 20))
     (width (gen-integer-in 120 500)))
    (:suite :mcclim.properties.input)
  "Lines are broken between words. Only a word that is too long for a line is split."
  (let ((words (loop for length in lengths
                     for index from 0
                     collect (make-string length :initial-element (code-char (+ 65 index))))))
    (let ((rows (input-message-rows `(input-refused ,(format nil "~{~A~^ ~}" words)) "a" width)))
      (holds (not (null rows)))
      (loop for (nil right) in rows
            do (holds (<= right width)))
      (let ((shown (loop for (text) in rows
                         append (uiop:split-string text :separator " "))))
        (dolist (word words)
          (cond ((find word shown :test #'string=)
                 (classify :whole))
                (t
                 (classify :split)
                 (let ((pieces (remove-if-not (lambda (text)
                                                (and (plusp (length text))
                                                     (every (lambda (character)
                                                              (char= character (char word 0)))
                                                            text)))
                                              shown)))
                   (holds (string= word (apply #'concatenate 'string pieces)))
                   (holds (< (- width 40)
                             (loop for (text right) in rows
                                   when (string= text (first pieces))
                                     maximize right))
                          "~S was split though there was room" word)))))))))

(defproperty input.editor.a-message-uses-the-width-beside-a-margin
    ((lengths (list (gen-integer-in 1 12) :min-length 1 :max-length 20))
     (width (gen-integer-in 160 400)) (margin (gen-integer-in 1 100)))
    (:suite :mcclim.properties.input)
  "Lines are broken as in a pane without the margin that is narrower by it."
  (let ((type `(input-refused ,(format nil "~{~A~^ ~}"
                                       (loop for length in lengths
                                             collect (make-string length :initial-element #\m))))))
    (flet ((lines (rows)
             (mapcar #'first rows))
           (right-edges (rows)
             (mapcar #'second rows)))
      (let ((rows (input-message-rows type "a" (+ width margin) margin))
            (narrower (input-message-rows type "a" width)))
        (holds (not (null rows)))
        (holds (equal (lines rows) (lines narrower)))
        (holds (every (lambda (right other)
                        (< (abs (- right margin other)) 1))
                      (right-edges rows) (right-edges narrower)))))))

(defun input-message (type typed)
  (format nil "~{~A~^ ~}" (mapcar #'first (input-message-rows type typed 3000))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (define-presentation-type input-described (kind)
    :inherit-from t))

(define-presentation-method accept ((type input-described) stream (view textual-view) &key)
  (input-not-of-required-type (read-token stream) type))

(define-presentation-method describe-presentation-type
    ((type input-described) stream plural-count)
  (declare (ignore plural-count))
  (ecase kind
    (:lines (format stream "~%a thing~%~%  of two lines~%"))
    (:presentation (with-output-as-presentation (stream 1 'integer)
                     (write-string "a presented thing" stream)))
    (:drawing (draw-rectangle* stream 0 0 10 10))
    (:nothing)
    (:failure (error "This description fails."))))

(defproperty input.editor.any-description-of-a-type-fits-into-the-message
    ((description (gen-member '(:lines "a thing of two lines") '(:presentation "a presented thing")
                              '(:drawing "of the type") '(:nothing "of the type")
                              '(:failure "of the type")))
     (text (gen-member "x" "12")))
    (:suite :mcclim.properties.input :cost :light)
  (destructuring-bind (kind words) description
    (let ((lines (remove "" (mapcar #'first (input-message-rows `(input-described ,kind) text 3000))
                         :test #'equal)))
      (holds (= 2 (length lines)))
      (holds (search (format nil "\"~A\" is not ~A" text words) (first lines))))))

(define-condition input-own-error (parse-error) ())

(define-presentation-type-abbreviation input-own () '(and string (satisfies input-own-p)))

(defun input-own-p (object)
  (declare (ignore object))
  (error 'input-own-error))

(defmethod climi::frame-manager-display-input-editor-error
    (frame-manager frame stream (condition input-own-error))
  (declare (ignore frame-manager frame))
  (with-input-editor-typeout (stream :erase t)
    (write-string "our own words" stream)))

(defproperty input.editor.a-program-can-word-its-errors ((text (gen-member "a" "b c")))
    (:suite :mcclim.properties.input :cost :light)
  (holds (string= "our own words" (string-trim " " (input-message 'input-own text)))))

(add-gesture-name :input-leave :keyboard '(#\x :control) :unique t)

(defproperty input.editor.a-message-names-the-key-that-leaves
    ((gestures (gen-member '(:input-leave "Control-X") '((:g :control :meta) "Control-Meta-G")
                           '(:nothing nil))))
    (:suite :mcclim.properties.input :cost :light)
  (destructuring-bind (gesture key) gestures
    (let* ((*abort-gestures* (if key (list gesture) '()))
           (message (input-message 'integer "x")))
      (if key
          (holds (search key message))
          (holds (not (search "press" message)))))))

;;; Help

(defparameter *input-help-nestings*
  '(;; The options of nested forms, outermost first, and the clauses that CLIM on
    ;; Genera has innermost.
    ((((:top-level-help "a")))
     (((:top-level-help :normal) "a")))
    ((((:top-level-help "a") (:subhelp "b")))
     (((:top-level-help :normal) "a") ((:subhelp :normal) "b")))
    ((((:subhelp "a"))
      ((:subhelp "b")))
     (((:subhelp :normal) "b") ((:subhelp :normal) "a")))
    (((((:subhelp :override) "a"))
      ((:subhelp "b")))
     (((:subhelp :override) "a")))
    (((((:subhelp :override) "a"))
      (((:subhelp :override) "b")))
     (((:subhelp :override) "a")))
    ((((:top-level-help "t"))
      ((:subhelp "a"))
      (((:subhelp :override) "b")))
     (((:subhelp :override) "b") ((:top-level-help :normal) "t")))
    ((((:top-level-help "a"))
      (((:top-level-help :establish-unless-overridden) "b")))
     (((:top-level-help :normal) "a")))
    ((((:subhelp "a"))
      (((:top-level-help :establish-unless-overridden) "b")))
     (((:top-level-help :establish-unless-overridden) "b") ((:subhelp :normal) "a")))
    ;; Genera signals an error for :APPEND, so this follows the specification.
    (((((:subhelp :append) "a"))
      (((:subhelp :append) "b")))
     (((:subhelp :append) "b") ((:subhelp :append) "a")))))

(defproperty input.accept-help.nested-forms-combine-as-on-genera
    ((index (gen-integer-in 0 (1- (length *input-help-nestings*)))))
    (:suite :mcclim.properties.input)
  (destructuring-bind (nesting expected) (nth index *input-help-nestings*)
    (let ((form 'climi::*accept-help*))
      (dolist (options (reverse nesting))
        (setf form `(with-accept-help ,options ,form)))
      (holds (equal (eval form) expected) "~S" form)
      (holds (null climi::*accept-help*)))))

(defproperty input.accept-help.help-gesture-calls-the-help
    ((possibilities (gen-boolean)))
    (:suite :mcclim.properties.input :cost :stateful)
  (let ((calls '()))
    (flet ((note (name)
             (lambda (stream action string)
               (write-string "Help" stream)
               (pushnew (list name action string) calls :test #'equal))))
      (input-call-with-pane
       (lambda (pane)
         (dolist (event (list (input-character-event pane #\a)
                              (input-press pane (if possibilities :f3 :f1) nil 0)
                              (input-character-event pane #\b)
                              (input-command-event pane :activate)))
           (climi::stream-append-gesture pane event))
         (with-accept-help ((:subhelp (note :inner)))
           (with-accept-help ((:top-level-help (note :top)))
             (holds (equal (accept 'string :stream pane :prompt nil) "ab")))))))
    (let ((action (if possibilities :possibilities :help)))
      (holds (null (set-exclusive-or calls `((:top ,action "") (:inner ,action ""))
                                     :test #'equal))))))

;;; Completion

(defun input-complete-from-suggestions (text allow-any-input)
  "The values of COMPLETING-FROM-SUGGESTIONS, or :STILL-WAITING if TEXT is refused."
  (input-call-with-pane
   (lambda (pane)
     (input-type-ahead pane (input-type-operations text))
     (handler-case
         (multiple-value-list
          (completing-from-suggestions (pane :allow-any-input allow-any-input)
            (suggest "ab" 1)
            (suggest "b" 2)))
       (climi::sheet-is-mute-for-input () :still-waiting)))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (define-presentation-type input-suggestion ()))

(define-presentation-method accept ((type input-suggestion) stream (view textual-view) &key)
  (values (completing-from-suggestions (stream)
            (suggest "ab" 1)
            (suggest "b" 2)
            (suggest "bb" 3))))

(defun input-accept-suggestion-from-string (text)
  (handler-case (values (accept-from-string 'input-suggestion text))
    (simple-completion-error (condition)
      (list :refused (climi::completion-error-input-so-far condition)))))

(defun input-accept-suggestion-from-pane (text)
  (input-call-with-pane
   (lambda (pane)
     (input-type-ahead pane (input-type-operations text))
     (handler-case (values (accept 'input-suggestion :stream pane :prompt nil))
       (climi::sheet-is-mute-for-input () (list :refused text))))))

(defproperty input.completion.unmatched-text-is-refused
    ((text (gen-member "a" "ab" "b" "bb" "ba" "aa" "abc" "x")))
    (:suite :mcclim.properties.input :cost :stateful)
  (let ((expected (or (cdr (assoc text '(("a" . 1) ("ab" . 1) ("b" . 2) ("bb" . 3))
                                  :test #'equal))
                      (list :refused text))))
    (holds (equal (input-accept-suggestion-from-string text) expected))
    (holds (equal (input-accept-suggestion-from-pane text) expected)))
  (holds (pathnamep (handler-case
                        (accept-from-string 'pathname
                                            (format nil "/no-such-directory/~A" text))
                      (simple-completion-error () :refused)))))

(defproperty input.string-stream.keeps-what-follows
    ((first (gen-integer-in -99 99)) (second (gen-integer-in -99 99)))
    (:suite :mcclim.properties.input)
  (with-input-from-string (stream (format nil "~D~%~D~%end" first second))
    (holds (eql (accept 'integer :stream stream :prompt nil) first))
    (holds (eql (read-char stream nil) #\Newline))
    (holds (eql (accept 'integer :stream stream :prompt nil) second))
    (holds (eql (read-char stream nil) #\Newline))
    (holds (equal (read-line stream nil) "end"))))

(defun input-accept-lines (lines wrap)
  (input-call-with-pane
   (lambda (pane)
     (dolist (line lines)
       (loop for character across line
             do (climi::stream-append-gesture pane (input-character-event pane character)))
       (climi::stream-append-gesture pane (input-command-event pane :activate)))
     (list (funcall wrap pane (lambda (stream) (accept 'string :stream stream :prompt nil)))
           (loop for gesture = (handler-case (read-gesture :stream pane :timeout 0)
                                 (climi::sheet-is-mute-for-input () nil))
                 while gesture
                 collect (if (characterp gesture) gesture (keyboard-event-key-name gesture)))))))

(defproperty input.accept.wrapped-streams-read-as-their-stream
    ((lines (list (gen-member "" "a" "ab") :min-length 1 :max-length 3)))
    (:suite :mcclim.properties.input)
  (holds (equal (input-accept-lines
                 lines (lambda (pane function)
                         (funcall function (make-instance 'standard-encapsulating-stream
                                                          :stream pane))))
                (input-accept-lines lines (lambda (pane function) (funcall function pane))))))

;;; Accelerators

(defun input-with-shortcuts (type text accelerators &key shortcuts-leave contents)
  "What ACCEPT returns for TEXT in a program that handles ACCELERATOR-GESTURE, and the events
that it is told of. If SHORTCUTS-LEAVE, it leaves the input, as the listener of Franz does."
  (let ((events '())
        (object nil))
    (with-raster-image (pane :width 500 :height 200)
      (input-type-text pane text)
      (setf object
            (block keystroke
              (handler-bind ((accelerator-gesture
                               (lambda (condition)
                                 (push (accelerator-gesture-event condition) events)
                                 (when shortcuts-leave
                                   (return-from keystroke :shortcut)))))
                (let ((*accelerator-gestures* accelerators))
                  (if contents
                      (with-input-editing (pane :initial-contents contents)
                        (accept type :stream pane :prompt nil))
                      (accept type :stream pane :prompt nil)))))))
    (values object events)))

(defparameter *input-finished-lines*
  '((form "(+ 1 2)" (+ 1 2))
    (string "two words" "two words")
    (integer "12" 12)
    ((sequence integer) "1,2" (1 2))
    ((sequence-enumerated integer string) "1,a" (1 "a"))
    ((completion ("red wine" "blue")) "red wine" "red wine"))
  "Lists of a type, a text and its value.")

(defproperty input.editor.the-end-of-the-input-is-no-shortcut
    ((index (gen-integer-in 0 5)) (accelerator (gen-member nil '(#\x :control) '(:f5))))
    (:suite :mcclim.properties.input)
  (destructuring-bind (type text value) (nth index *input-finished-lines*)
    (multiple-value-bind (object events)
        (input-with-shortcuts type text (and accelerator (list accelerator))
                              :shortcuts-leave t)
      (holds (equalp value (if (listp value) (coerce object 'list) object)))
      (holds (null events)))))

(defproperty input.editor.a-value-in-the-input-is-no-shortcut ((number (gen-integer-in 0 99)))
    (:suite :mcclim.properties.input)
  (multiple-value-bind (object events)
      (input-with-shortcuts 'integer "" '() :shortcuts-leave t
                                            :contents (list number 'integer))
    (holds (eql number object))
    (holds (null events))))

(defproperty input.editor.an-accelerator-is-signalled-even-if-it-ends-the-input
    ((index (gen-integer-in 0 5)))
    (:suite :mcclim.properties.input)
  (destructuring-bind (type text value) (nth index *input-finished-lines*)
    (declare (ignore value))
    (holds (eq :shortcut (input-with-shortcuts type text '(:newline) :shortcuts-leave t)))
    (holds (nth-value 1 (input-with-shortcuts type text '(:newline))))))

;;; The matchers are fast. Their models cut both texts into chunks and compare them.

(defun completion-chunks (text)
  (or (uiop:split-string text :separator '(#\Space #\-))
      '("")))

(defun model-prefix-p (chunk other)
  (let ((end (mismatch chunk other :test #'char-equal)))
    (or (null end) (= end (length chunk)))))

(defun model-fuzzy-p (chunk other)
  (loop with start = 0
        for character across chunk
        for position = (position character other :start start :test #'char-equal)
        always position
        do (setf start (1+ position))))

(defun model-compound (text choice chunk-matches-p)
  (let ((chunks (completion-chunks text))
        (others (completion-chunks choice)))
    (and (<= (length chunks) (length others))
         (every chunk-matches-p chunks others)
         others)))

(defproperty input.completion.matchers-agree-with-their-models
    ((text (list (gen-member #\a #\B #\b #\Space #\-) :max-length 5))
     (rest (list (gen-member #\a #\B #\b #\Space #\-) :max-length 5))
     (upcase (gen-boolean)) (own-text (gen-boolean)))
    (:suite :mcclim.properties.input :cost :light)
  (let* ((text (coerce text 'string))
         (choice (concatenate 'string (if own-text (if upcase (string-upcase text) text) "")
                              rest))
         (typed (make-array (length text) :element-type 'character :adjustable t
                                          :fill-pointer t :initial-contents text)))
    (climi::with-partial-completion-gestures ('(#\Space #\-) :override t)
      (classify (if (model-compound text choice #'model-prefix-p) :match :no-match))
      (dolist (text (list text typed))
        (holds (eq (and (climi::match-prefix text choice) t)
                   (and (model-prefix-p text choice) t)))
        (holds (equal (climi::match-prefix-compound text choice)
                      (model-compound text choice #'model-prefix-p)))
        (holds (equal (climi::match-fuzzy-compound text choice)
                      (model-compound text choice #'model-fuzzy-p)))))))

(defproperty input.completion.suggestions-pass-on-their-keywords
    ((text (gen-member "a" "ab" "b" "ba" "aa")) (allow-any-input (gen-boolean)))
    (:suite :mcclim.properties.input :cost :stateful)
  (let ((object (cdr (assoc text '(("a" . 1) ("ab" . 1) ("b" . 2)) :test #'equal)))
        (values (input-complete-from-suggestions text allow-any-input)))
    (cond ((or object allow-any-input)
           (holds (consp values))
           (holds (eql (first values) (if (and allow-any-input (equal text "a"))
                                          nil
                                          object))))
          (t
           (holds (eq values :still-waiting)))))
  (flet ((expands-p (keyword)
           (handler-case (macroexpand-1 `(completing-from-suggestions
                                             (stream ,keyword nil)))
             (error () nil)
             (:no-error (&rest values)
               (declare (ignore values))
               t))))
    (dolist (keyword '(:partial-completers :allow-any-input :possibility-printer
                       :help-displays-possibilities))
      (holds (expands-p keyword)))
    (holds (not (expands-p :no-such-keyword)))))

(defproperty input.editor.a-line-is-written-at-once
    ((length (gen-integer-in 1 300)))
    (:suite :mcclim.properties.input)
  (input-call-with-editor
   (lambda (editor)
     (replace-input editor (make-string length :initial-element #\a))
     (input-redraw editor)
     (input-forget-what-is-shown editor)
     (let ((written (formatting-count-calls 'climi::stream-add-text-output (constantly t)
                                            (lambda () (input-redraw editor)))))
       (holds (<= 1 written 3) "~D pieces for ~D characters" written length)))))

(define-regression input.editor.a-line-is-written-at-once.pin
    input.editor.a-line-is-written-at-once
  40)
