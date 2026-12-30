;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2025 by Daniel Kochmański (daniel@turtleware.eu)
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; 24.5 Completion

(in-package "CLIM-INTERNALS")

;;; Potentially (!) relevant gestures. Purposes are partially a guesswork:
;;;
;;; *COMPLETION-GESTURES*         -- :COMPLETE-MAXIMAL without activation
;;; *PARTIAL-COMPLETION-GESTURES* -- :COMPLETE-LIMITED without activation
;;; *HELP-GESTURES* -- provide a contextual help and sometimes :POSSIBILITIES
;;; *POSSIBILITIES-GESTURES* -- provides a contextual help and :POSSIBILITIES
;;; *DELIMITER-GESTURES*     -- :COMPLETE and finish context (when allowed)
;;; *ACTIVATION-GESTURES*    -- :COMPLETE and finish editing (when allowed)
;;; *ABORT-GESTURES*         -- abort the completion context
;;;
;;; The biggest nuisance is the handling ambiguity between delimiter and partial
;;; completer gestures. Consider that we have commands "Zig" and "Zig Zag" where
;;; the space is both a partial completer and a delimiter. What happens when we
;;; press space after "Zi"? We complete to "Zig" and since it is an exact match
;;; we finish the completion.

(defvar *completion-possibilities-continuation* nil
  "While COMPLETE-INPUT waits for a gesture, a function that shows or hides the
possibilities. The presentation action POSSIBILITIES-MENU calls it.")

(define-presentation-type possibility ()
  :inherit-from t)

(define-presentation-method presentation-typep (object (type possibility))
  (declare (ignore object))
  t)

(defun possibility-printer (possibility ptype stream)
  (with-output-as-presentation (stream possibility ptype)
    (format stream "~a" (first possibility))))

;;; Help
;;;
;;; An element of *ACCEPT-HELP* is ((help-type mode) help), innermost first. HELP
;;; is a string, or a function that writes to its first argument. The mode is as
;;; in the specification, or :NORMAL when none was given, which means :APPEND
;;; unless there is an outer :OVERRIDE.

(defvar *accept-help* '())

(defun extend-accept-help (clauses type mode help)
  (flet ((same-type-p (clause)
           (eq (caar clause) type))
         (override-p (clause)
           (equal (first clause) (list type :override))))
    (if (ecase mode
          (:append nil)
          ((:normal :override) (some #'override-p clauses))
          (:establish-unless-overridden (some #'same-type-p clauses)))
        clauses
        (cons (list (list type mode) help)
              (if (eq mode :override)
                  (remove-if #'same-type-p clauses)
                  clauses)))))

(defmacro with-accept-help (options &body body)
  (flet ((extend (option clauses)
           (destructuring-bind (help-option help) option
             (destructuring-bind (type &optional (mode :normal)) (ensure-list help-option)
               (check-type type (member :top-level-help :subhelp))
               (check-type mode (member :normal :append :override
                                        :establish-unless-overridden))
               `(extend-accept-help ,clauses ,type ,mode ,help)))))
    `(let ((*accept-help* ,(reduce #'extend options :from-end t
                                                    :initial-value '*accept-help*)))
       ,@body)))

(defun ordered-accept-help ()
  (flet ((help-of-type (type)
           (loop for ((clause-type) help) in *accept-help*
                 when (eq clause-type type)
                   collect help)))
    (append (reverse (help-of-type :top-level-help))
            (reverse (help-of-type :subhelp)))))

(defun print-accept-help (help stream action so-far)
  (dolist (item help)
    (fresh-line stream)
    (if (stringp item)
        (write-string item stream)
        (funcall item stream action so-far)))
  (fresh-line stream))

(defun display-accept-help (stream action so-far)
  (if-let ((help (ordered-accept-help)))
    (with-input-editor-typeout (stream :erase t)
      (print-accept-help help stream action so-far))
    (beep stream)))

(defun print-possibilities (function so-far action stream possibility-printer
                            &aux (help (ordered-accept-help)))
  (with-input-editor-typeout (stream :erase t)
    (when help
      (print-accept-help help stream action so-far))
    (multiple-value-bind (string successp object nmatches possibilities)
        (funcall function so-far :possibilities)
      (declare (ignore string successp object))
      (if (or (null nmatches) (zerop nmatches))
          (with-text-face (stream :italic)
            (format stream "No matching possibilities..."))
          ;; Similar to format-textual-list, but this one wraps text.
          (formatting-item-list (stream :row-wise t :x-spacing 0)
            (loop for possibility in possibilities
                  for ptype = `((possibility) :description ,(first possibility))
                  do (formatting-cell (stream)
                       (with-text-face (stream :bold)
                         (funcall possibility-printer possibility ptype stream))
                       (case (decf nmatches)
                         (0 (princ "." stream))
                         (1 (princ " and " stream))
                         (otherwise (princ ", " stream))))))))))

(defvar *default-for-empty-input* (constantly nil)
  "A function of a stream. If an ACCEPT with a default has got no input from the
stream, it returns a function that makes this ACCEPT return the default.")

(defun invalid-completion (function so-far)
  (flet ((choices (text)
           (multiple-value-bind (string successp object count possibilities)
               (funcall function text :possibilities)
             (declare (ignore string successp object))
             (and count (plusp count) (mapcar #'first possibilities)))))
    (let ((text (coerce (string-right-trim " " so-far) 'simple-string)))
      (error 'no-completion
             :input-so-far so-far
             :unmatched (loop for end = (position #\Space text)
                                then (position #\Space text :start (1+ end))
                              for words = (subseq text 0 end)
                              when (null (choices words))
                                return words
                              while end)
             :choices (choices text)))))

(defun without-blanks-at-the-end (function text)
  "TEXT without the blanks at its end if FUNCTION completes that, unless a choice has them."
  (let ((trimmed (string-right-trim " " text)))
    (flet ((completion (text)
             (multiple-value-bind (string successp) (funcall function text :complete)
               (and successp string))))
      (if (or (emptyp trimmed)
              (= (length trimmed) (length text))
              (equalp (completion text) text)
              (null (completion trimmed)))
          text
          trimmed))))

(define-keyword-generic complete-input (stream function &key partial-completers
                                                             allow-any-input
                                                             possibility-printer
                                                             help-displays-possibilities))

(defmethod complete-input (stream function &rest args &key allow-any-input
                           &allow-other-keys)
  (if (interactive-stream-p stream)
      (with-input-editing (stream)
        (apply #'complete-input stream function args))
      (complete-input-by-character stream function allow-any-input)))

(defun blank-gesture-p (gesture)
  (eql #\Space (if (typep gesture 'key-press-event)
                   (event-char gesture)
                   gesture)))

(defun count-blanks (text)
  (count #\Space text))

(defun complete-each-word (function text)
  "Complete TEXT with each of its words as an abbreviation. \"Se\" stands for \"Set\" even if
there is \"Set Colour\" too, but words are added only if a single choice fits."
  (multiple-value-bind (string successp object match-count)
      (funcall function text :complete-maximal)
    (if successp
        (values string t object match-count)
        (multiple-value-bind (string successp object)
            (funcall function string :complete)
          (if (and successp (<= (count-blanks string) (count-blanks text)))
              (values string t object match-count)
              (values text nil nil match-count))))))

(defun words-completer (function)
  "As FUNCTION, but the whole text is completed word by word, and so is the beginning of a
choice if nothing begins with it as it stands."
  (flet ((first-words (string count)
           (loop for start = 0 then (1+ end)
                 for end = (position #\Space string :start start)
                 repeat count
                 finally (return (subseq string 0 end)))))
    (lambda (text action)
      (multiple-value-bind (string successp object match-count possibilities)
          (funcall function text action)
        (if (or (and (eq action :complete)
                     (plusp (length text)))
                (and (eq action :complete-limited)
                     (eql match-count 0)
                     (find #\Space text)))
            (multiple-value-bind (words words-successp object match-count)
                (complete-each-word function text)
              (cond ((and (eq action :complete-limited)
                          (> (count-blanks words) (count-blanks text)))
                     (values (first-words words (count-blanks text)) nil nil match-count nil))
                    (words-successp
                     (values words t object match-count nil))
                    (t
                     (values (if successp text string) nil nil match-count nil))))
            (values string successp object match-count possibilities))))))

(defun read-longest-choice (stream completer)
  "Read the longest choice at the scan pointer of STREAM, which reads a string. A choice may
contain blanks and each of its words may be abbreviated. Words may be missing only at
the end of the input. Return the same values as COMPLETE-INPUT."
  (let ((so-far (make-array 0 :element-type 'character :adjustable t :fill-pointer t))
        (choice nil)
        (line-name nil)
        (position nil))
    (flet ((match-name (name finishedp)
             (multiple-value-bind (string successp object match-count)
                 (complete-each-word completer name)
               (when (and successp
                          (or finishedp
                              (= (count-blanks name) (count-blanks string))))
                 (setf choice object
                       line-name string
                       position (1- (stream-scan-pointer stream))))
               (and match-count (plusp match-count)))))
      (loop for gesture = (read-gesture :stream stream)
            for finishedp = (or (null gesture)
                                (activation-gesture-p gesture)
                                (and (delimiter-gesture-p gesture)
                                     (not (eql gesture #\Space))))
            for name = (string-left-trim " " so-far)
            do (when (and finishedp position (char= (last-elt so-far) #\Space))
                 (return))
               (when (and (plusp (length name))
                          (or finishedp
                              (and (delimiter-gesture-p gesture)
                                   (char/= (last-elt so-far) #\Space)))
                          (not (match-name name finishedp)))
                 (return))
               (when finishedp
                 (return))
               (vector-push-extend gesture so-far)))
    (when position
      (setf (stream-scan-pointer stream) position))
    (values choice (and position t) (or line-name so-far))))

(defun choice-may-continue-p (stream partial-completers)
  "Does a blank separate the words of a choice in STREAM as well as the arguments?"
  (let ((next (read-gesture :stream stream :peek-p t)))
    (and (member #\Space partial-completers)
         (delimiter-gesture-p #\Space)
         (characterp next)
         (not (eql next #\"))
         (not (delimiter-gesture-p next))
         (not (activation-gesture-p next)))))

(defmethod complete-input ((stream string-input-stream) function
                           &key allow-any-input partial-completers &allow-other-keys)
  (if (or allow-any-input (not (choice-may-continue-p stream partial-completers)))
      (complete-input-by-character stream function allow-any-input)
      (multiple-value-bind (object successp string)
          (with-partial-completion-gestures (partial-completers :override t)
            (read-longest-choice stream function))
        (unless successp
          (invalid-completion function string))
        (values object successp string))))

;;; The stream is not interactive, but we still need to go by character to allow
;;; completing input for substrings, for example "ye, 42".
(defun complete-input-by-character (stream function &optional allow-any-input)
  (let ((so-far (read-token stream)))
    (unless allow-any-input
      (setf function (words-completer function)
            so-far (without-blanks-at-the-end function so-far)))
    (multiple-value-bind (string successp object)
        (funcall function so-far :complete)
      (unless (or successp allow-any-input)
        (invalid-completion function so-far))
      (values object successp string))))

(defmethod complete-input :around ((stream input-editing-stream) function
                                   &key partial-completers
                                     allow-any-input
                                     (possibility-printer #'possibility-printer)
                                     (help-displays-possibilities t))
  (declare (ignore function allow-any-input possibility-printer help-displays-possibilities))
  (unwind-protect
       (with-input-context ('possibility)
           (possibility)
           (with-partial-completion-gestures (partial-completers :override t)
             (with-accelerator-gestures ((append *help-gestures*
                                                 *possibilities-gestures*
                                                 *completion-gestures*
                                                 *partial-completion-gestures*
                                                 *delimiter-gestures*
                                                 *standard-activation-gestures*)
                                         :override nil)
               (call-next-method)))
         (t
          (destructuring-bind (string . object) possibility
            (replace-input stream string)
            (when-let ((ch (character-from-gesture-spec *delimiter-gestures*)))
              (let ((sp (stream-scan-pointer stream)))
                (replace-input stream (string ch) :buffer-start sp)
                (setf (stream-scan-pointer stream) sp)))
            (return-from complete-input (values object t string)))))
    (erase-typeout stream)))

(defmethod complete-input ((stream input-editing-stream) function
                           &key partial-completers
                             allow-any-input
                             (possibility-printer #'possibility-printer)
                             (help-displays-possibilities t))
  (declare (ignore partial-completers))
  (symbol-macrolet ((possibilities-displayed-p
                      (ref-property stream :show-possibilities)))
    (let ((function (if allow-any-input function (words-completer function)))
          (activated nil)
          (quotation nil)
          (shorter nil)
          (so-far (create-string "" 0 0)))
      (loop
        (block process-gesture
          (labels ((toggle-possibilities (&optional (action :possibilities))
                     (setf possibilities-displayed-p
                           (if possibilities-displayed-p nil action))
                     (unless possibilities-displayed-p
                       (erase-typeout stream)))
                   (update-possibilities ()
                     (if possibilities-displayed-p
                         (print-possibilities function so-far possibilities-displayed-p
                                              stream possibility-printer)
                         (redraw-input-buffer stream)))
                   (replace-input-string (string action)
                     (adjust-array so-far (length string) :fill-pointer t)
                     (replace so-far string)
                     (replace-input stream
                                    (if quotation
                                        (quoted-token string
                                                      :open (and (eq quotation :open)
                                                                 (eq action :complete-maximal)))
                                        string)))
                   (update-input-string (action)
                     (multiple-value-bind (string successp object nmatches)
                         (funcall function so-far action)
                       (if (string= string so-far)
                           (when (and nmatches (> nmatches 1))
                             (unless possibilities-displayed-p
                               (toggle-possibilities)))
                           (replace-input-string string action))
                       (values string successp object)))
                   (possible-p (string)
                     (let ((count (nth-value 3 (funcall function string :complete-maximal))))
                       (and count (plusp count))))
                   (longer-choice-p (string)
                     (and (not allow-any-input)
                          (null quotation)
                          (possible-p (concatenate 'string string " "))))
                   (only-blank-after-shorter-p ()
                     (and shorter
                          (= (length so-far) (1+ (length (second shorter))))))
                   ;; What was typed behind the shorter choice is read again.
                   (finish-shorter-choice ()
                     (destructuring-bind (object string position) shorter
                       (reset-scan-pointer stream position)
                       (return-from complete-input (values object t string))))
                   (finish-input-string (object success string)
                     (setf activated (list object success string)))
                   (accept-any-input (action)
                     (multiple-value-bind (string successp object)
                         (funcall function so-far action)
                       (if (string= string so-far)
                           (finish-input-string object successp so-far)
                           (finish-input-string nil t so-far))))
                   (accept-try-input (action)
                     (let ((text (without-blanks-at-the-end function so-far)))
                       (unless (= (length text) (length so-far))
                         (replace-input-string text action)))
                     (multiple-value-bind (string successp object)
                         (update-input-string action)
                       (if successp
                           (finish-input-string object successp string)
                           (invalid-completion function so-far))))
                   (accept-input-string (action)
                     (cond (allow-any-input
                            (accept-any-input action))
                           ((and (emptyp so-far)
                                 (funcall *default-for-empty-input* stream))
                            (finish-input-string nil nil so-far))
                           (t
                            (accept-try-input action))))
                   (other-editor-p ()
                     (not (member *input-editing-stream* (list nil stream))))
                   (handle-accelerator (c)
                     (when (other-editor-p)
                       (return-from handle-accelerator))
                     ;; When we transfer control, the gesture is not processed
                     ;; by the editing stream and is not inserted in a buffer.
                     (let ((gesture (accelerator-gesture-event c)))
                       (cond
                         ((possibilities-gesture-p gesture)
                          (toggle-possibilities)
                          (return-from process-gesture))
                         ((help-gesture-p gesture)
                          (if help-displays-possibilities
                              (toggle-possibilities :help)
                              (display-accept-help stream :help so-far))
                          (return-from process-gesture))
                         ((completion-gesture-p gesture)
                          (update-input-string :complete-maximal)
                          (immediate-rescan stream))
                         ((and (emptyp so-far)
                               (blank-gesture-p gesture)
                               (directly-behind-separator-p stream)))
                         ((and (only-blank-after-shorter-p)
                               (activation-gesture-p gesture))
                          (setf (stream-activator stream) gesture)
                          (finish-shorter-choice))
                         ((and (only-blank-after-shorter-p)
                               (delimiter-gesture-p gesture))
                          (finish-shorter-choice))
                         ((and (eq quotation :open)
                               (not (activation-gesture-p gesture))
                               (or (delimiter-gesture-p gesture)
                                   (partial-completion-gesture-p gesture))))
                         ((and (delimiter-gesture-p gesture)
                               (emptyp so-far)
                               (not (stream-rescanning-p stream))
                               (funcall *default-for-empty-input* stream))
                          (finish-input-string nil nil so-far))
                         ((and (partial-completion-gesture-p gesture)
                               (not (delimiter-gesture-p gesture))
                               (plusp (length so-far))
                               (char= (last-elt so-far) #\Space)))
                         ((partial-completion-gesture-p gesture)
                          (multiple-value-bind (string successp object)
                              (update-input-string :complete-limited)
                            (when (and successp (delimiter-gesture-p gesture))
                              (if (longer-choice-p string)
                                  (setf shorter (list object string
                                                      (stream-scan-pointer stream)))
                                  (setf activated (list object successp string))))))
                         ((activation-gesture-p gesture)
                          (when (= (stream-scan-pointer stream)
                                   (stream-fill-pointer stream))
                            (accept-input-string :complete)))
                         ((delimiter-gesture-p gesture)
                          (unless (stream-rescanning-p stream)
                            (accept-input-string :complete))))))
                   (handle-abort (c)
                     (signal c)
                     (return-from complete-input (values nil nil nil)))
                   ;; We conditionally interrupt a rescan if the accelerator
                   ;; yielded successful completion.
                   (handle-rescan (c)
                     (when (and activated (eq stream (editing-stream c)))
                       (return-from complete-input
                         (apply #'values activated)))
                     (signal c)))
            (handler-bind* ((rescan-condition #'handle-rescan)
                            (accelerator-gesture #'handle-accelerator)
                            (abort-gesture #'handle-abort))
              (update-possibilities)
              (let ((gesture (let ((*completion-possibilities-continuation*
                                     (lambda ()
                                       (toggle-possibilities)
                                       (update-possibilities))))
                               (read-gesture :stream stream))))
                (cond
                  ((null gesture)
                   (return-from complete-input
                     (apply #'values activated)))
                  (activated
                   (stream-unread-gesture stream gesture)
                   (return-from complete-input
                     (apply #'values activated)))
                  ((characterp gesture)
                   (multiple-value-bind (state part-of-token-p)
                       (next-quotation quotation gesture so-far)
                     (setf quotation state)
                     (when part-of-token-p
                       (vector-push-extend gesture so-far))
                     (when (and shorter (not (possible-p so-far)))
                       (finish-shorter-choice)))))))))))))

;;; Here we can decide whether we the character case matters.
(defparameter *match-test* #'char-equal)

(defun match-always (user-input possibility)
  (declare (ignore user-input possibility))
  t)

(defun match-prefix (user-input possibility)
  (let ((test *match-test*))
    (and (<= (length user-input) (length possibility))
         (loop for index below (length user-input)
               always (funcall test (elt user-input index) (elt possibility index))))))

(defun match-apropos (user-input possibility)
  (search user-input possibility :test *match-test*))

(defun match-fuzzy (user-input possibility)
  (loop for character across user-input
        for position = (position character possibility :test *match-test*)
          then (position character possibility :start (1+ position)
                                               :test *match-test*)
        when (null position) do
          (return-from match-fuzzy nil))
  t)

(defvar *separator-answers* nil
  "What PARTIAL-COMPLETION-GESTURE-P says of the characters while one text is completed.")

(defun separator-p (character)
  (let ((answers *separator-answers*)
        (code (char-code character)))
    (cond ((or (null answers) (>= code (length answers)))
           (partial-completion-gesture-p character))
          ((eq (svref answers code) :unknown)
           (setf (svref answers code) (and (partial-completion-gesture-p character) t)))
          (t
           (svref answers code)))))

(defun match-compound (user-input possibility match-chunk)
  "The chunks of POSSIBILITY if those of USER-INPUT match the first of them."
  (flet ((next-chunk (string start)
           (let ((end (position-if #'separator-p string :start start)))
             (values (subseq string start end) (and end (1+ end))))))
    (loop with source-start = 0
          with target-start = 0
          while (or source-start target-start)
          collect (let ((source nil) (target nil))
                    (when (null target-start)
                      (return nil))
                    (when source-start
                      (setf (values source source-start) (next-chunk user-input source-start)))
                    (setf (values target target-start) (next-chunk possibility target-start))
                    (unless (or (null source) (funcall match-chunk source target))
                      (return nil))
                    target))))

(defun match-always-compound (user-input possibility)
  (match-compound user-input possibility #'match-always))

(defun match-prefix-compound (user-input possibility)
  (match-compound user-input possibility #'match-prefix))

;;; This one works great!
(defun match-fuzzy-compound (user-input possibility)
  (match-compound user-input possibility #'match-fuzzy))

(defun match-apropos-compound (user-input possibility)
  (match-compound user-input possibility #'match-apropos))

(defparameter *complete-input-match* #'match-prefix)
(defparameter *complete-input-match-compound* #'match-prefix-compound)

;;; A word of explanation what :ALWAYS matcher is good for. It accepts any
;;; possibility suggested by the generator, even these that have nothing in
;;; common with the user input -- these matchers are used for corrections.
(defun set-complete-input-matcher (match &optional match-compound)
  (multiple-value-setq (*complete-input-match* *complete-input-match-compound*)
    (case match
      (:always  (values #'match-always  #'match-always-compound))
      (:prefix  (values #'match-prefix  #'match-prefix-compound))
      (:fuzzy   (values #'match-fuzzy   #'match-fuzzy-compound))
      (:apropos (values #'match-apropos #'match-apropos-compound))
      (otherwise
       (values match (or match-compound
                         (lambda (user-input possibility)
                           (match-compound user-input possibility match))))))))
;;; (set-complete-input-matcher #'match-fuzzy #'match-fuzzy-compound)

(defmacro with-complete-input-matcher ((match &optional match-compound) &body body)
  `(let ((*complete-input-match* *complete-input-match*)
         (*complete-input-match-compound* *complete-input-match-compound*))
     (set-complete-input-matcher ,match ,match-compound)
     ,@body))

(defun make-longest-completer (so-far)
  (let ((best-object nil)
        (best-string nil)
        (diverge-ndx nil)
        (exact-match nil)
        (match-count 0))
    (values
     (lambda (string object result)
       (declare (ignore result))
       (incf match-count)
       (when (null exact-match)
         (cond ((null (mismatch so-far string :test *match-test*))
                (setf best-object object
                      best-string string
                      diverge-ndx nil
                      exact-match t))
               ((null best-object)
                (setf best-object object
                      best-string string
                      diverge-ndx (length string)))
               ((when-let ((ndx (mismatch best-string string :test *match-test*)))
                  (minf diverge-ndx ndx))))))
     (lambda ()
       (case match-count
         (0 (values so-far nil nil 0 nil))
         (1 (values best-string t best-object match-count nil))
         (otherwise
          (if exact-match
              (values best-string t best-object match-count nil)
              (values (subseq best-string 0 diverge-ndx) nil nil match-count nil))))))))

#+ (or)
(multiple-value-bind (add fin)
    (make-longest-completer "")
  (funcall add "Hello" :hello t)
  (funcall add "Clear" :hello t)
  (funcall add "Hack" :hello t)
  (funcall fin))

(defun make-partial-completer (so-far)
  (multiple-value-bind (adder finish)
      (make-longest-completer so-far)
    (values
     adder
     (lambda ()
       (multiple-value-bind (string success object nmatches)
           (funcall finish)
         (if-let ((ndx (and (< (length so-far) (length string))
                            (position-if #'partial-completion-gesture-p string
                                         :start (length so-far)))))
           (let ((result (subseq string 0 ndx)))
             (if (funcall *complete-input-match* so-far result)
                 (values result nil nil nmatches nil)
                 (values so-far nil nil nmatches nil)))
           (if (funcall *complete-input-match* so-far string)
               (values string success object nmatches nil)
               (values so-far nil nil nmatches nil))))))))

;;; The maximal completer has a nice property of ignoring mismatch between
;;; different (valid) delimiters. For example "Brown_Fox" may match "Brown-Fox".
(defun make-maximal-completer (so-far)
  (let ((best-object nil)
        (best-string nil)
        (merge-chunk nil)
        (exact-match nil)
        (match-count 0))
    (values
     (lambda (string object result)
       (incf match-count)
       (when (null exact-match)
         (cond ((null (mismatch so-far string :test *match-test*))
                (setf best-object object
                      best-string string
                      merge-chunk result
                      exact-match t))
               ((null best-object)
                (setf best-object object
                      best-string string
                      merge-chunk result))
               (t
                (setf merge-chunk
                      (loop for chunk-1 in merge-chunk
                            for chunk-2 in result
                            for ndx = (mismatch chunk-1 chunk-2 :test *match-test*)
                            collect (subseq chunk-1 0 ndx)))))))
     (lambda ()
       (case match-count
         (0 (values so-far nil nil 0 nil))
         (1 (values best-string t best-object match-count nil))
         (otherwise
          (let* ((del (find-if #'characterp *partial-completion-gestures*))
                 (fmt (if (null del) "~{~a~}"
                          (substitute del #\- "~{~a~^-~}")))
                 (merged (format nil fmt merge-chunk))
                 (chunks (match-compound so-far merged *complete-input-match*)))
            (if (null chunks)
                (values so-far nil nil match-count nil)
                (values merged nil nil match-count nil)))))))))

(defun make-consing-completer (so-far)
  (let ((match-count 0))
    (collect (possibilities)
     (values
      (lambda (string object result)
        (declare (ignore result))
        (incf match-count)
        (possibilities (cons string object)))
      (lambda ()
        (values so-far nil nil match-count (possibilities)))))))

(defun make-counter-completer (so-far)
  (let ((match-count 0))
    (values
     (lambda (string object result)
       (declare (ignore string object result))
       (incf match-count))
     (lambda ()
       (values so-far nil nil match-count nil)))))

(defun complete-from-generator (so-far generator delimiters
                                &key (action :complete)
                                     (predicate (constantly t)))
  (with-partial-completion-gestures (delimiters :override t)
    (flet ((process-completer (completer match-fun
                               &aux (so-far (coerce so-far 'simple-string))
                                    (*separator-answers*
                                     (make-array 128 :initial-element :unknown)))
             (multiple-value-bind (adder finalizer)
                 (funcall completer so-far)
               (flet ((suggester (string object &optional presentation-type)
                        (declare (ignore presentation-type))
                        (when-let ((result (and (funcall predicate object)
                                                (funcall match-fun so-far string))))
                          (funcall adder string object result))))
                 (funcall generator so-far #'suggester)
                 (funcall finalizer)))))
      (ecase action
        ;; Complete as much as possible.
        (:complete
         (process-completer #'make-longest-completer *complete-input-match*))
        ;; Complete the current "chunk".
        (:complete-limited
         (process-completer #'make-partial-completer *complete-input-match*))
        ;; Complete all "chunks" individually (compound match).
        (:complete-maximal
         ;; We can simply stick here #'match-fuzzy-compound and it just works!
         (process-completer #'make-maximal-completer *complete-input-match-compound*))
        ;; Possibility operations.
        (:possibilities
         (process-completer #'make-consing-completer *complete-input-match*))
        ;; Undocumented
        (:compound-possibilities
         (process-completer #'make-consing-completer *complete-input-match-compound*))
        (:possibilities-quick-length
         (process-completer #'make-counter-completer *complete-input-match*))
        (:compound-possibilities-quick-length
         (process-completer #'make-counter-completer *complete-input-match-compound*))
        ;; Syntactic sugar - redundant due to WITH-COMPLETE-INPUT-MATCHER.
        (:apropos-possibilities
         (process-completer #'make-consing-completer #'match-apropos))
        (:fuzzy-possibilities
         (process-completer #'make-consing-completer #'match-fuzzy))))))

(defun complete-from-possibilities (so-far possibilities delimiters
                                    &key (action :complete)
                                      (predicate (constantly t))
                                      (name-key #'first)
                                      (value-key #'second))
  (flet ((generator (so-far suggester)
           (declare (ignore so-far))
           (domap (possibility possibilities)
             (funcall suggester
                      (funcall name-key possibility)
                      (funcall value-key possibility)))))
    (complete-from-generator so-far #'generator delimiters
                             :action action
                             :predicate predicate)))

(defun suggest (completion object &optional presentation-type)
  "COMPLETING-FROM-SUGGESTIONS defines this function in its body."
  (declare (ignore completion object presentation-type))
  (error "You cannot use ~S outside of ~S." 'suggest 'completing-from-suggestions))

(defmacro completing-from-suggestions
    ((stream &rest args &key partial-completers
                             allow-any-input
                             possibility-printer
                             (help-displays-possibilities t))
     &body body)
  (declare (ignore partial-completers allow-any-input possibility-printer
                   help-displays-possibilities))
  (with-stream-designator (stream '*standard-input*)
    (with-gensyms (completer user-input suggester)
      `(flet ((,completer (so-far action)
                (flet ((generator (,user-input ,suggester)
                         (declare (ignore ,user-input))
                         (flet ((suggest (completion &optional (object completion) presentation-type)
                                  (funcall ,suggester completion object presentation-type)))
                           ,@body)))
                  (complete-from-generator so-far #'generator
                                           *partial-completion-gestures* :action action))))
         (complete-input ,stream (function ,completer) ,@args)))))
