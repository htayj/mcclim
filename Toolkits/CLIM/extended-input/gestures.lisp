;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 1998,1999,2000 Michael McDonald <mikemac@mikemac.com>
;;;  (c) copyright 2000,2014 Robert Strandh <robert.strandh@gmail.com>
;;;  (c) copyright 2001,2002 Tim Moore <moore@bricoworks.com>
;;;  (c) copyright 2019,2020 Daniel Kochmański <daniel@turtleware.eu>
;;;  (c) copyright 2020 Jan Moringen <jmoringe@techfak.uni-bielefeld.de>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Parsing and definition of gestures and matching of events against
;;; gestures.
;;;

(in-package #:clim-internals)

;;; Types for gestures

(deftype gesture-name ()
  'symbol)

(defun check-gesture-name (name)
  (unless (typep name 'gesture-name)
    (error "~S is not a valid gesture name." name)))

(deftype keyboard-gesture-type ()
  '(eql :keyboard))

;;; A correspondence between these keywords and POINTER-BUTTON-EVENTs is
;;; defined by a result of the function (EVENT-TYPE EVENT).
(deftype pointer-button-gesture-type ()
  '(member :pointer-button         ; standard
           :pointer-button-press   ; standard
           :pointer-button-release ; standard
           :pointer-scroll))       ; extension

(deftype pointer-motion-gesture-type ()
  '(eql :pointer-motion))

;;; "Other" gestures are defined only by the type and the qualifier -
;;; modifiers are ignored.
(deftype other-gesture-type ()
  '(member :timer :indirect))

(deftype gesture-type ()
  '(or keyboard-gesture-type
       pointer-button-gesture-type
       pointer-motion-gesture-type
       other-gesture-type))

(deftype event-data-type () t
  '(or (eql :ignore)
       (and gesture-type (not (eql :indirect)))))

(deftype physical-gesture ()
  '(cons gesture-type (cons (or symbol character integer) (cons integer null))))

;;; 22.3 Gestures and Gesture Names

(defun error-unknown-name (what value members)
  (error "~@<~S is not a known ~a name. ~
          Valid ~a names are ~{~S~^, ~}.~@:>"
         value what what (map 'list #'car members)))

(defun normalize-union (what value members)
  (cond ((assoc-value members value))
        (t (error-unknown-name what value members))))

(defun normalize-bmask (what values members)
  (reduce #'logior values
          :key (lambda (name)
                 (or (assoc-value members name)
                     (error-unknown-name what name members)))))

(defun normalize-state-with-wildcards (type function value)
  (when (or (eq value t)
            (and (eq type :bmask) (equal value '(t))))
    (return-from normalize-state-with-wildcards t))
  (ecase type
    (:union (funcall function value))
    (:bmask (apply function (ensure-list value)))))

(defconstant +gesture-modifier-key-to-event-modifier+
  `((:shift   . ,+shift-key+)
    (:control . ,+control-key+)
    (:meta    . ,+meta-key+)
    (:super   . ,+super-key+)
    (:hyper   . ,+hyper-key+)))

(defconstant +gesture-button-to-event-button+
  `((:none        . ,+pointer-no-button+)
    (:left        . ,+pointer-left-button+)
    (:middle      . ,+pointer-middle-button+)
    (:right       . ,+pointer-right-button+)
    (:wheel-up    . ,+pointer-wheel-up+)
    (:wheel-down  . ,+pointer-wheel-down+)
    (:wheel-left  . ,+pointer-wheel-left+)
    (:wheel-right . ,+pointer-wheel-right+)))

(defun make-modifier-state (&rest modifiers)
  (normalize-bmask "modifer key" modifiers +gesture-modifier-key-to-event-modifier+))

(defun make-button-state (&rest buttons)
  (normalize-bmask "pointer button" buttons +gesture-button-to-event-button+))

(defun make-pointer-button (button)
  (normalize-union "pointer button" button +gesture-button-to-event-button+))

;;; KLUDGE stream input procesing may coerce the gesture object from an event to
;;; a character (see EVENT-CHAR). In the case of ESA we match the gesture after
;;; it is processed, and in that case we lose the information about a key name.
;;; After adding TEXT-INPUT-EVENT remove this. -- jd 2024-03-29
;;;
;;; Backends also differ in the keys they report with a character: CLX has none for
;;; Escape. So both the gesture and the event are compared by this designator.
(defun gesture-key-name-designator (key-or-name)
  (case (standard-key-name key-or-name)
    (:newline   #\newline)
    (:linefeed  #\linefeed)
    (:return    #\return)
    (:tab       #\tab)
    (:backspace #\backspace)
    (:page      #\page)
    (:space     #\space)
    (:escape    #\escape)
    (:delete    #\rubout)
    (otherwise  (standard-key-name key-or-name))))

(defun same-key-p (key-or-name other)
  (let ((key (gesture-key-name-designator key-or-name))
        (other (gesture-key-name-designator other)))
    (or (eql key other)
        (and (or (keywordp key) (keywordp other))
             (string-equal key other)))))

(defun normalize-keyboard-physical-gesture (gesture-spec)
  (destructuring-bind (key-or-name &rest modifiers)
      (ensure-list gesture-spec)        ; extension
    (check-type key-or-name (or character symbol))
    (when (eq key-or-name :iso-left-tab) ; the name of Shift+Tab in X
      (setf key-or-name :tab)
      (unless (equal modifiers '(t))
        (pushnew :shift modifiers)))
    (values (gesture-key-name-designator key-or-name)
            (normalize-state-with-wildcards
             :bmask #'make-modifier-state modifiers))))

(defun same-keystroke-p (keystroke other)
  "Whether two keystrokes, as given by a program, differ at most in the name of a key."
  (flet ((standard (keystroke)
           (cond ((not (consp keystroke)) keystroke)
                 ((eq (first keystroke) :keyboard)
                  (list* :keyboard (gesture-key-name-designator (second keystroke))
                         (cddr keystroke)))
                 (t (cons (standard-key-name (first keystroke)) (rest keystroke))))))
    (equal (standard keystroke) (standard other))))

(defun normalize-pointer-button-physical-gesture (gesture-spec)
  (destructuring-bind (button-name &rest modifiers)
      (ensure-list gesture-spec)        ; extension
    (values (normalize-state-with-wildcards
             :union #'make-pointer-button button-name)
            (normalize-state-with-wildcards
             :bmask #'make-modifier-state modifiers))))

(defun normalize-pointer-motion-physical-gesture (gesture-spec)
  (destructuring-bind (button-names &rest modifiers)
      (ensure-list gesture-spec)        ; extension
    (values (normalize-state-with-wildcards
             :bmask #'make-button-state button-names)
            (normalize-state-with-wildcards
             :bmask #'make-modifier-state modifiers))))

(defun normalize-other-gesture (gesture-spec)
  (destructuring-bind (qualifier)
      (ensure-list gesture-spec)
    (values qualifier t)))

(defun normalize-physical-gesture (type gesture-spec)
  (multiple-value-call #'values
    type (typecase type
           (keyboard-gesture-type
            (normalize-keyboard-physical-gesture gesture-spec))
           (pointer-button-gesture-type
            (normalize-pointer-button-physical-gesture gesture-spec))
           (pointer-motion-gesture-type
            (normalize-pointer-motion-physical-gesture gesture-spec))
           (other-gesture-type
            (normalize-other-gesture gesture-spec))
           (t
            (error "~@<~S is not a known gesture type.~@:>" type)))))

;;; A mapping from names which are symbols to lists of type PHYSICAL-GESTURE.
(defvar *gesture-names* (make-hash-table))

(defvar *gesture-names-changes* 0
  "How many times *GESTURE-NAMES* has changed.")

(defun find-gesture (name)
  (check-gesture-name name)
  (gethash name *gesture-names*))

;; To calculate the pointer documentation only the pointer button events are
;; necessary. It's necessary to cache them for performances. The cache is
;; cleared everytime a new gesture is added or removed.
;; -- admich 2023-08-21

(defvar *gesture-for-pointer-documetation-cache* (make-hash-table))
(defvar *gesture-cache-lock* (clim-sys:make-lock "gesture cache"))

(defun gestures-for-pointer-documentation (gesture-name)
  (check-gesture-name gesture-name)
  (labels ((gestures-for-pointer-documentation-1 (gesture)
             (typecase gesture
               (null
                '())
               (symbol
                (gestures-for-pointer-documentation-1 (find-gesture gesture)))
               ((cons pointer-button-gesture-type)
                (list gesture))
               ((cons cons)
                (mappend #'gestures-for-pointer-documentation-1 gesture))
               ((cons (eql :indirect))
                (gestures-for-pointer-documentation-1 (find-gesture (second gesture)))))))
    (when gesture-name
      (clim-sys:with-lock-held (*gesture-cache-lock*)
        (ensure-gethash gesture-name *gesture-for-pointer-documetation-cache*
          (gestures-for-pointer-documentation-1 gesture-name))))))

;;; The pointer moves often, so a motion or a release is offered to translators
;;; only when the gesture of one of them has this very type. T and the general type
;;; :POINTER-BUTTON stand for presses.
(deftype awaited-gesture-type ()
  '(member :pointer-motion :pointer-button-release))

(defvar *translator-gesture-names* '())
(defvar *awaited-gesture-types* :unknown)

(defvar *required-gesture-type* nil
  "While a motion or a release is offered to translators, its gesture type.")

(defun gesture-name-types (name)
  (loop for (type qualifier) in (gethash name *gesture-names*)
        if (eq type :indirect)
          append (gesture-name-types qualifier)
        else
          collect type))

(defun note-translator-gesture (name)
  (clim-sys:with-lock-held (*gesture-cache-lock*)
    (pushnew name *translator-gesture-names*)
    (setf *awaited-gesture-types* :unknown)))

(defun gesture-type-awaited-p (type)
  "Does a translator have a gesture of TYPE, a motion or a release?"
  (let ((types *awaited-gesture-types*))
    (when (eq types :unknown)
      (clim-sys:with-lock-held (*gesture-cache-lock*)
        (setf types (remove-if-not (lambda (type) (typep type 'awaited-gesture-type))
                                   (remove-duplicates
                                    (mapcan #'gesture-name-types
                                            *translator-gesture-names*)))
              *awaited-gesture-types* types)))
    (and (member type types) t)))

(defun add-gesture-name (name type gesture-spec &key unique)
  (check-gesture-name name)
  (let ((gesture-entry (multiple-value-list
                        (normalize-physical-gesture type gesture-spec))))
    (clim-sys:with-lock-held (*gesture-cache-lock*)
      (clrhash *gesture-for-pointer-documetation-cache*)
      (setf *awaited-gesture-types* :unknown)
      (incf *gesture-names-changes*)
      (if unique
          (setf (gethash name *gesture-names*) (list gesture-entry))
          (push gesture-entry (gethash name *gesture-names*))))))

(defun delete-gesture-name (name)
  (check-gesture-name name)
  (clim-sys:with-lock-held (*gesture-cache-lock*)
    (clrhash *gesture-for-pointer-documetation-cache*)
    (setf *awaited-gesture-types* :unknown)
    (incf *gesture-names-changes*)
    (remhash name *gesture-names*)))

;;; Extension: GESTURE-SPEC can be an atom which is treated like a device name
;;; (that is pointer button or keyboard key) without modifiers.
(defmacro define-gesture-name (name type gesture-spec &key (unique t))
  (with-current-source-form (name)
    (check-gesture-name name))
  (with-current-source-form (gesture-spec)
    (normalize-physical-gesture type gesture-spec)) ; for effect
  `(add-gesture-name ',name ',type ',gesture-spec ,@(when unique
                                                      `(:unique ',unique))))

(defun gesture-name-button-and-modifiers (gesture-name)
  "The pointer button and the modifier state of GESTURE-NAME, or NIL."
  (when-let ((gesture (first (gestures-for-pointer-documentation gesture-name))))
    (values (second gesture) (third gesture))))

(defun gesture-name-keysym-and-modifiers (gesture-name)
  "The key, a character or a name, and the modifier state of GESTURE-NAME, or NIL."
  (loop for (type device-name modifier-state) in (find-gesture gesture-name)
        do (case type
             (:keyboard
              (return (values device-name modifier-state)))
             (:indirect
              (multiple-value-bind (key state)
                  (gesture-name-keysym-and-modifiers device-name)
                (when key
                  (return (values key state))))))))

(defun ensure-physical-gesture (designator)
  ;; We special-case literal characters and special-case literal 'physical'
  ;; gesture specs of the form: (type device-name modifier-state). Neither of
  ;; these things is required by the CLIM specification.
  (flet ((make-keyboard-gesture (gesture-spec)
           (multiple-value-list
            (normalize-physical-gesture :keyboard gesture-spec)))
         (make-indirect-gesture (gesture-spec)
           (multiple-value-list
            (normalize-physical-gesture :indirect gesture-spec))))
    (etypecase designator
      ((cons gesture-type)              ; Physical gesture
       designator)
      ((or cons character)
       (make-keyboard-gesture designator))
      (symbol
       (if (find-gesture designator)
           (make-indirect-gesture designator)
           (make-keyboard-gesture designator))))))

;;; DWIM method that find the first character that could be inserted into the
;;; input editing buffer.
(defgeneric character-from-gesture-spec (gesture)
  (:method ((name character))
    name)
  (:method ((name symbol))
    (dolist (entry (find-gesture name))
      (destructuring-bind (type device-name modifier-state) entry
        (when (and (typep type 'keyboard-gesture-type)
                   (eql modifier-state 0)
                   (characterp device-name))
          (return-from character-from-gesture-spec device-name)))))
  (:method ((gestures list))
    (dolist (entry gestures)
      (when (typep entry 'physical-gesture)
        (destructuring-bind (type device-name modifier-state) entry
          (when (and (typep type 'keyboard-gesture-type)
                     (eql modifier-state 0)
                     (characterp device-name))
            (return-from character-from-gesture-spec device-name))))
      (when-let ((result (character-from-gesture-spec entry)))
        (return-from character-from-gesture-spec result)))))

;;; An event tells all modifiers that are held. A gesture with a character like #\_ does
;;; not name the Shift that is needed to type it. A gesture that names a letter key, like
;;; (:C :CONTROL), is another one with Shift.
(defun shift-chose-character-p (character modifier-state)
  (and (characterp character)
       (integerp modifier-state)
       (logtest +shift-key+ modifier-state)
       (graphic-char-p character)
       (char/= character #\space)))

(defun modifiers-beside-character (event)
  "The modifiers of a keyboard event without a Shift that has chosen its character."
  (let ((modifier-state (event-modifier-state event)))
    (if (shift-chose-character-p (keyboard-event-character event) modifier-state)
        (logandc2 modifier-state +shift-key+)
        modifier-state)))

(defun shifted-character-matches-p (character modifier-state key modifiers)
  "Whether a press of CHARACTER with Shift is a gesture that leaves out Shift, or that names
the letter without it."
  (when (shift-chose-character-p character modifier-state)
    (let ((key (if (and (keywordp key)
                        (= (length (symbol-name key)) 1)
                        (not (alpha-char-p (char (symbol-name key) 0))))
                   (char (symbol-name key) 0)
                   key)))
      (or (and (eql character key)
               (eql (logandc2 modifier-state +shift-key+) modifiers))
          (and (eql (char-downcase character) key)
               (eql modifier-state modifiers))))))

;;; GESTURE is T or a list of normalized physical gestures.
(defun event-data-matches-gesture-p
    (type device-name modifier-state physical-gestures)
  (check-type type event-data-type)
  (labels ((matches-with-wildcards-p (match-value gesture-value)
             (or (eql gesture-value t)
                 (eql match-value :ignore)
                 (eql match-value gesture-value)))
           (physical-gesture-matches-p (gesture)
             (destructuring-bind (gtype gname gmods) gesture
               (if (eq gtype :indirect)
                   (event-data-matches-gesture-p
                    type device-name modifier-state (find-gesture gname))
                   (and (or (matches-with-wildcards-p type gtype)
                            (and (eq gtype :pointer-button)
                                 (typep type 'pointer-button-gesture-type)))
                        (or (and (or (matches-with-wildcards-p device-name gname)
                                     (and (eq gtype :keyboard)
                                          (same-key-p device-name gname)))
                                 (matches-with-wildcards-p modifier-state gmods))
                            (and (eq gtype :keyboard)
                                 (shifted-character-matches-p device-name modifier-state
                                                              gname gmods))))))))
    (or (eq physical-gestures t)
        (and (eq type :ignore)
             (eq device-name :ignore)
             (eq modifier-state :ignore))
        (some #'physical-gesture-matches-p physical-gestures))))

(defgeneric event-matches-gesture-p (event physical-gestures)
  (:method (event physical-gestures)
    (declare (ignore event physical-gestures))
    nil)
  (:method ((event character) physical-gestures)
    (event-data-matches-gesture-p :keyboard event 0 physical-gestures))
  (:method ((event key-press-event) physical-gestures)
    (let ((character (keyboard-event-character event))
          (name (keyboard-event-key-name event)))
      (flet ((matches-p (key)
               (event-data-matches-gesture-p :keyboard key (event-modifier-state event)
                                             physical-gestures)))
        (or (matches-p (or character name))
            (and character (keypad-key-name-p name) (matches-p name))
            (when-let ((plain-name (keypad-key-plain-name name)))
              (matches-p plain-name))))))
  (:method ((event pointer-button-event) physical-gestures)
    ;; Clicks and holds have no gesture type of their own.
    (event-data-matches-gesture-p (let ((type (event-type event)))
                                    (if (typep type 'pointer-button-gesture-type)
                                        type
                                        :pointer-button))
                                  (pointer-event-button event)
                                  (event-modifier-state event)
                                  physical-gestures))
  (:method ((event pointer-motion-event) physical-gestures)
    ;; Only :POINTER-MOTION is recognized as a valid event data gesture type.
    ;; Sending :POINTER-ENTER etc would signal an error.
    (when (eq (event-type event) :pointer-motion)
      (event-data-matches-gesture-p :pointer-motion
                                    (pointer-button-state event)
                                    (event-modifier-state event)
                                    physical-gestures)))
  (:method ((event timer-event) physical-gestures)
    (event-data-matches-gesture-p :timer
                                  (timer-event-qualifier event)
                                  :ignore
                                  physical-gestures))
  (:method ((event window-ime-preedit-event) physical-gestures)
    (declare (ignore event))
    (event-data-matches-gesture-p :keyboard
                                  :ie-ime-preedit-object
                                  :ignore
                                  physical-gestures))
  (:method ((event window-ime-commit-event) physical-gestures)
    (declare (ignore event))
    (event-data-matches-gesture-p :keyboard
                                  :ie-ime-commit-object
                                  :ignore
                                  physical-gestures)))

(defun event-matches-gesture-name-p (event gesture-name &optional port)
  "PORT has no effect, because gestures have the same definitions on all ports."
  (declare (ignore port))
  (let ((physical-gestures
          (cond ((when (symbolp gesture-name)
                   (find-gesture gesture-name)))
                ((when-let ((gesture (ensure-physical-gesture gesture-name)))
                   (list gesture))))))
    (event-matches-gesture-p event physical-gestures)))

(defun modifier-state-matches-gesture-name-p (modifier-state gesture-name)
  (labels ((match-1 (physical)
             (destructuring-bind (type device-name mods) physical
               (if (eql type :indirect)
                   (some #'match-1 (find-gesture device-name))
                   (or (eql mods t)
                       (eql modifier-state mods))))))
    (some #'match-1 (find-gesture gesture-name))))

;;; Wrapper around event-matches-gesture-name-p to match against characters and
;;; gesture names (i.e when we want to signal a gesture but don't now its spec).
(defgeneric gesture-matches-spec-p (gesture spec)
  (:documentation "Match a gesture against a gesture name or character.")
  (:method (gesture (spec symbol))
    (event-matches-gesture-name-p gesture spec))
  (:method ((gesture symbol) (spec symbol))
    (eql gesture spec))
  (:method ((gesture character) (spec character))
    (char-equal gesture spec))
  (:method (gesture spec)
    (declare (ignore gesture spec))
    nil))

(defun gesture-match (gesture list)
  "Returns t if gesture matches any gesture spec in list."
  (some #'(lambda (name)
            (gesture-matches-spec-p gesture name))
        list))
