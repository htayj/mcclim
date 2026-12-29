(cl:in-package #:clim-properties)

(defparameter *input-modifiers*
  `((:shift ,+shift-key+) (:control ,+control-key+) (:meta ,+meta-key+)
    (:super ,+super-key+) (:hyper ,+hyper-key+)))

(defparameter *input-keyboard-keys*
  (append (cons #\a (remove #\a (code-range 32 126)))
          '(:newline :linefeed :return :tab :backspace :page :rubout
            :left :right :up :down :home :end :f1 :f12)))

(defparameter *input-character-keys*
  '((:newline #\Newline) (:linefeed #\Linefeed) (:return #\Return) (:tab #\Tab)
    (:backspace #\Backspace) (:page #\Page) (:rubout #\Rubout)))

(defparameter *input-buttons*
  `((:left ,+pointer-left-button+) (:middle ,+pointer-middle-button+)
    (:right ,+pointer-right-button+)))

(defparameter *input-button-events*
  '((:pointer-button-press pointer-button-press-event)
    (:pointer-button-release pointer-button-release-event)))

(defun input-modifier-names (bits)
  (loop for (name) in *input-modifiers*
        for index from 0
        when (logbitp index bits) collect name))

(defun input-modifier-state (bits)
  (loop for (nil state) in *input-modifiers*
        for index from 0
        when (logbitp index bits) sum state))

(defun input-gesture-valid-p (type key bits)
  (and (typep bits '(integer 0 31))
       (if (eq type :keyboard)
           (member key *input-keyboard-keys*)
           (and (or (eq type :pointer-button) (assoc type *input-button-events*))
                (assoc key *input-buttons*)))
       t))

(define-input-descriptor :gesture (type key bits)
  (input-gesture-valid-p type key bits))

(define-generator gen-input-gesture () (lambda (value) (descriptor-kind-p value :gesture))
  (frequency
   (3 (tuple :gesture :keyboard (apply #'gen-member *input-keyboard-keys*)
             (gen-integer-in 0 31)))
   (2 (tuple :gesture
             (gen-member :pointer-button :pointer-button-press :pointer-button-release)
             (gen-member :left :middle :right) (gen-integer-in 0 31)))))

(defun input-near-gesture (gesture change)
  "GESTURE with one thing different, or the same for :SAME."
  (destructuring-bind (type key bits) (rest gesture)
    (flet ((next (item list)
             (or (second (member item list)) (first list))))
      (case change
        (:same gesture)
        (:key `(:gesture ,type ,(next key (if (eq type :keyboard)
                                              *input-keyboard-keys*
                                              '(:left :middle :right)))
                         ,bits))
        (:type (if (eq type :keyboard)
                   `(:gesture :pointer-button-press :left ,bits)
                   `(:gesture ,(next type '(:pointer-button-press :pointer-button-release))
                              ,key ,bits)))
        (t `(:gesture ,type ,key ,(logxor bits (ash 1 change))))))))

(defun input-event-type (type)
  (if (eq type :pointer-button) :pointer-button-press type))

(defun input-gesture-matches-p (event specification)
  "The rule of section 22.3: the key or button and all modifiers agree. Newline
and linefeed are one character in SBCL. Shift need not be named with a character that it
has chosen, and a letter can be named without it."
  (destructuring-bind ((type key bits) (wanted-type wanted-key wanted-bits))
      (list (rest (subst :newline :linefeed event))
            (rest (subst :newline :linefeed specification)))
    (and (or (and (eql key wanted-key) (= bits wanted-bits))
             (and (eq type :keyboard)
                  (characterp key)
                  (char/= key #\Space)
                  (logbitp 0 bits)
                  (or (and (eql key wanted-key) (= (logxor bits 1) wanted-bits))
                      (and (eql (char-downcase key) wanted-key) (= bits wanted-bits)))))
         (or (eq (input-event-type type) wanted-type)
             (and (eq wanted-type :pointer-button) (not (eq type :keyboard)))))))

(defun input-gesture-data (gesture)
  "The device name and modifier state of the event for GESTURE."
  (destructuring-bind (type key bits) (rest gesture)
    (values (if (eq type :keyboard)
                (or (second (assoc key *input-character-keys*)) key)
                (second (assoc key *input-buttons*)))
            (input-modifier-state bits))))

(defun input-gesture-event (gesture)
  (destructuring-bind (type key bits) (rest gesture)
    (declare (ignore bits))
    (multiple-value-bind (device modifiers) (input-gesture-data gesture)
      (if (eq type :keyboard)
          (input-press nil (if (characterp key) (intern (string key) '#:keyword) key)
                       (and (characterp device) device) modifiers)
          (make-instance (second (assoc (input-event-type type) *input-button-events*))
                         :sheet nil :pointer nil :button device
                         :modifier-state modifiers)))))

(defun input-add-gesture (name gesture &rest options)
  (destructuring-bind (type key bits) (rest gesture)
    (apply #'add-gesture-name name type (cons key (input-modifier-names bits)) options)))

(defmacro with-input-gesture-name ((name) &body body)
  `(let ((,name (gensym "GESTURE")))
     (unwind-protect (progn ,@body)
       (delete-gesture-name ,name))))

(defproperty input.gestures.match-their-specifications
    ((specifications (list (gen-input-gesture) :min-length 1 :max-length 4))
     (index (gen-natural))
     (change (gen-member :same :key :type 0 1 2 3 4)))
    (:suite :mcclim.properties.input)
  (with-input-gesture-name (name)
    (dolist (specification specifications)
      (input-add-gesture name specification))
    (let* ((specification (nth (mod index (length specifications)) specifications))
           (gesture (input-near-gesture specification change))
           (event (input-gesture-event gesture))
           (expected (some (lambda (specification)
                             (input-gesture-matches-p gesture specification))
                           specifications))
           (matched (event-matches-gesture-name-p event name)))
      (classify (if expected :match :mismatch))
      (holds (eq (and matched t) (and expected t)) "event ~S" gesture)
      (multiple-value-bind (device modifiers) (input-gesture-data gesture)
        (holds (eq (and (climi::event-data-matches-gesture-p
                         (input-event-type (second gesture)) device modifiers
                         (climi::find-gesture name))
                        t)
                   (and matched t)))
        (holds (eq (and (modifier-state-matches-gesture-name-p modifiers name) t)
                   (and (find (fourth gesture) specifications :key #'fourth) t))))
      (delete-gesture-name name)
      (holds (not (event-matches-gesture-name-p event name))))))

(defproperty input.gestures.unique-replaces-others
    ((old (gen-input-gesture)) (new (gen-input-gesture)))
    (:suite :mcclim.properties.input)
  (with-input-gesture-name (name)
    (input-add-gesture name old)
    (input-add-gesture name new :unique t)
    (holds (event-matches-gesture-name-p (input-gesture-event new) name))
    (holds (eq (and (event-matches-gesture-name-p (input-gesture-event old) name) t)
               (input-gesture-matches-p old new)))))

(defproperty input.gestures.wildcard-modifiers-match-any-state
    ((bits (gen-integer-in 0 31)))
    (:suite :mcclim.properties.input)
  (with-input-gesture-name (name)
    (add-gesture-name name :pointer-button-press '(:left t))
    (holds (event-matches-gesture-name-p
            (input-gesture-event `(:gesture :pointer-button-press :left ,bits)) name))
    (holds (modifier-state-matches-gesture-name-p (input-modifier-state bits) name))))

(defproperty input.gestures.every-button-event-can-be-matched
    ((kind (gen-member :press :release :hold :click :double-click :click-and-hold)))
    (:suite :mcclim.properties.input)
  (flet ((event (button)
           (make-instance (ecase kind
                            (:press 'pointer-button-press-event)
                            (:release 'pointer-button-release-event)
                            (:hold 'pointer-button-hold-event)
                            (:click 'pointer-click-event)
                            (:double-click 'pointer-double-click-event)
                            (:click-and-hold 'pointer-click-and-hold-event))
                          :sheet nil :pointer nil :button button)))
    (with-input-gesture-name (name)
      (add-gesture-name name :pointer-button '(:left))
      (holds (event-matches-gesture-name-p (event +pointer-left-button+) name))
      (holds (not (event-matches-gesture-name-p (event +pointer-right-button+) name))))
    (with-input-gesture-name (name)
      (add-gesture-name name :pointer-button-press '(:left))
      (holds (eq (and (event-matches-gesture-name-p (event +pointer-left-button+) name) t)
                 (eq kind :press))))))

;;; Backends differ in the keys they report with a character, and a stream reads an
;;; unmodified key as its character.

(defparameter *input-named-characters*
  (append *input-character-keys*
          '((:escape #\Escape) (:space #\Space) (:delete #\Rubout))))

(defun input-shaped-event (shape name character modifiers)
  (ecase shape
    (:name (input-press nil name nil modifiers))
    (:both (input-press nil name character modifiers))
    (:character (input-press nil nil character modifiers))
    (:read character)))

(defproperty input.gestures.a-key-and-its-character-are-one
    ((wanted (apply #'gen-member (mapcar #'first *input-named-characters*)))
     (written (gen-member :name :character))
     (pressed (apply #'gen-member (mapcar #'first *input-named-characters*)))
     (shape (gen-member :name :both :character :read))
     (wanted-bits (gen-integer-in 0 31))
     (pressed-bits (gen-integer-in 0 31)))
    (:suite :mcclim.properties.input)
  (flet ((key-character (name)
           (second (assoc name *input-named-characters*))))
    (loop for (key bits) in (list (list wanted wanted-bits) (list wanted pressed-bits)
                                  (list pressed wanted-bits))
          for modifiers = (if (eq shape :read) 0 bits)
          for event = (input-shaped-event shape key (key-character key)
                                          (input-modifier-state modifiers))
          for spec = (cons (if (eq written :name) wanted (key-character wanted))
                           (input-modifier-names wanted-bits))
          for expected = (and (eql (key-character key) (key-character wanted))
                              (= modifiers wanted-bits))
          do (with-input-gesture-name (name)
               (add-gesture-name name :keyboard spec)
               (holds (eq (and (event-matches-gesture-name-p event name) t) expected)
                      "~S as ~S for the gesture ~S" key shape spec)
               (holds (eq (and (event-matches-gesture-name-p event spec) t) expected)
                      "~S as ~S for the literal ~S" key shape spec)))))

;;; An event keeps the Shift that chose its character.

(defparameter *input-shifted-presses*
  '((#\_ (:control :shift) (#\_ :control) t)
    (#\_ (:control :shift) (#\_ :control :shift) t)
    (#\_ (:control :shift) (#\_ :meta) nil)
    (#\_ (:control :shift) (#\_) nil)
    (#\_ (:control) (#\_ :control :shift) nil)
    (#\? (:control :shift) (:? :control) t)
    (#\A (:control :shift) (#\A :control) t)
    (#\A (:control :shift) (#\a :control :shift) t)
    (#\A (:control :shift) (:a :control :shift) t)
    (#\A (:control :shift) (#\a :control) nil)
    (#\C (:control :shift) (:c :control) nil)
    (#\C (:control) (:c :control) t)
    (#\A (:shift) (#\A) t)
    (#\Space (:shift) (#\Space) nil)
    (#\Tab (:shift) (#\Tab) nil)
    (nil (:control :shift) (:right :control) nil)
    (nil (:control :shift) (:right :control :shift) t)
    (nil (:shift) (:f1) nil))
  "The character and the modifiers of a press, a gesture, and whether they match.")

(defproperty input.gestures.shift-need-not-be-named-with-its-character
    ((press (apply #'gen-member *input-shifted-presses*)))
    (:suite :mcclim.properties.input)
  (destructuring-bind (character modifiers spec expected) press
    (let ((event (input-press nil (if character :other (first spec)) character
                              (apply #'make-modifier-state modifiers))))
      (holds (= (event-modifier-state event) (apply #'make-modifier-state modifiers)))
      (holds (eq (and (event-matches-gesture-name-p event spec) t) expected)
             "~S with ~S for the gesture ~S" character modifiers spec))))

;;; Names of keys. Silex/windowing/standard-keys.lisp has the standard ones.

(defparameter *input-other-key-names*
  '((:esc :escape) (:rubout :delete) (:prior :page-up) (:next :page-down)
    (:kp-prior :kp-page-up) (:kp-next :kp-page-down)
    (:shift-left :lshift) (:shift-right :rshift) (:control-left :lctrl) (:control-right :rctrl)
    (:meta-left :lmeta) (:meta-right :rmeta) (:alt-left :lalt) (:alt-right :ralt)
    (:super-left :lsuper) (:super-right :rsuper) (:hyper-left :lhyper) (:hyper-right :rhyper)))

(defproperty input.gestures.other-key-names-mean-the-standard-ones
    ((names (apply #'gen-member *input-other-key-names*))
     (given (gen-member :other :standard))
     (form (gen-member :keystroke :physical-gesture))
     (bits (gen-integer-in 0 31)))
    (:suite :mcclim.properties.input)
  (destructuring-bind (other standard) names
    (let* ((modifiers (input-modifier-names bits))
           (spec (cons (if (eq given :other) other standard) modifiers))
           (keystroke (if (eq form :keystroke)
                          spec
                          (list :keyboard (first spec) (input-modifier-state bits))))
           (same (if (eq form :keystroke)
                     (cons (if (eq given :other) standard other) modifiers)
                     (list :keyboard (if (eq given :other) standard other)
                           (input-modifier-state bits))))
           (event (input-press nil standard nil (input-modifier-state bits)))
           (table (make-command-table nil)))
      (with-input-gesture-name (name)
        (add-gesture-name name :keyboard spec)
        (holds (event-matches-gesture-name-p event name))
        (let ((key (gesture-name-keysym-and-modifiers name)))
          (holds (or (characterp key) (eq key standard)) "~S is written as ~S" spec key)))
      (holds (event-matches-gesture-name-p event spec))
      (add-keystroke-to-command-table table keystroke :command '(com-input))
      (holds (find-keystroke-item event table :errorp nil))
      (holds (nth-value 1 (ignore-errors
                           (add-keystroke-to-command-table table same :command '(com-input))))
             "~S and ~S are two keystrokes" keystroke same)
      (remove-keystroke-from-command-table table same)
      (holds (not (find-keystroke-item event table :errorp nil))))))

(defparameter *input-keypad-keys*
  '((:kp-insert :insert) (:kp-end :end) (:kp-down :down) (:kp-page-down :page-down)
    (:kp-left :left) (:kp-right :right) (:kp-home :home) (:kp-up :up) (:kp-page-up :page-up)
    (:kp-delete :delete #\Rubout) (:kp-enter :return #\Return) (:kp-7 #\7 #\7)
    (:kp-decimal #\. #\.) (:kp-add #\+ #\+))
  "A key of the keypad, the key that does the same, and the character.")

(defproperty input.gestures.keypad-keys-do-what-the-others-do
    ((keypad-key (apply #'gen-member *input-keypad-keys*))
     (bits (gen-integer-in 0 31)))
    (:suite :mcclim.properties.input)
  (destructuring-bind (name plain &optional character) keypad-key
    (flet ((matches-p (event-name key)
             (event-matches-gesture-name-p
              (input-press nil event-name character (input-modifier-state bits))
              (cons key (input-modifier-names bits)))))
      (holds (matches-p name name) "~S does not match itself" name)
      (holds (matches-p name plain) "~S does not do what ~S does" name plain)
      (when (symbolp plain)
        (holds (not (matches-p plain name)) "~S does what ~S does" plain name)))))

;;; The editor's own command table

(defun input-physical-gestures (designator)
  (loop for (type device modifiers) in (if (symbolp designator)
                                           (climi::find-gesture designator)
                                           (list (climi::ensure-physical-gesture designator)))
        if (eq type :indirect)
          append (input-physical-gestures device)
        else
          collect (list type device modifiers)))

(defproperty input.gestures.editor-commands-are-unambiguous
    () (:suite :mcclim.properties.input)
  (let ((names (remove :ie-insert-object
                       (alexandria:hash-table-keys climi::*input-editor-commands*))))
    (holds (> (length names) 30))
    (dolist (name names)
      (loop for (type device modifiers) in (input-physical-gestures name)
            do (holds (equal (remove-if-not
                              (lambda (other)
                                (climi::event-data-matches-gesture-p
                                 type device modifiers (input-physical-gestures other)))
                              names)
                             (list name)))))))
