(cl:in-package #:clim-properties)

;;; Reference model, written from the specification: 27.2, 27.3 and 27.4.

(defstruct (commands-item (:conc-name commands-item-))
  menu-name key type value owner)

(defstruct (commands-model (:conc-name commands-model-))
  table
  (parents '())
  inherit-menu
  (commands '())
  (items '()))

(defun commands-model-preorder (model)
  (cons model (mapcan #'commands-model-preorder
                      (copy-list (commands-model-parents model)))))

(defun commands-model-menu-scope (model)
  (if (member (commands-model-inherit-menu model) '(t :menu))
      (commands-model-preorder model)
      (list model)))

(defun commands-model-key-scope (model)
  (if (member (commands-model-inherit-menu model) '(t :keystrokes))
      (commands-model-preorder model)
      (list model)))

(defun commands-model-find-text (model text)
  (find text (commands-model-items model)
        :key #'commands-item-menu-name :test #'equal))

(defun commands-model-find-key (model key)
  (find key (commands-model-items model) :key #'commands-item-key))

(defun commands-find-in-scope (finder scope datum)
  (dolist (model scope (values nil nil))
    (let ((item (funcall finder model datum)))
      (when item
        (return (values item model))))))

(defun commands-model-lookup-key (model models key)
  "What LOOKUP-KEYSTROKE-ITEM finds: the table's own scope, then the sub-menus
that have no keystroke of their own."
  (let ((scope (commands-model-key-scope model)))
    (multiple-value-bind (item owner)
        (commands-find-in-scope #'commands-model-find-key scope key)
      (when item
        (return-from commands-model-lookup-key (values item owner))))
    (dolist (table scope (values nil nil))
      (dolist (item (commands-model-items table))
        (when (and (eq (commands-item-type item) :menu)
                   (null (commands-item-key item)))
          (multiple-value-bind (found owner)
              (commands-model-lookup-key
               (find (commands-item-value item) models :key #'commands-model-table)
               models key)
            (when found
              (return-from commands-model-lookup-key (values found owner)))))))))

(defun commands-model-remove-command (model command)
  (setf (commands-model-commands model)
        (remove command (commands-model-commands model) :key #'car)
        (commands-model-items model)
        (remove command (commands-model-items model) :key #'commands-item-owner)))

(defun commands-model-remove-text (model text)
  (setf (commands-model-items model)
        (remove text (commands-model-items model)
                :key #'commands-item-menu-name :test #'equal)))

(defun commands-model-remove-key (model key)
  (let ((item (commands-model-find-key model key)))
    (cond ((null item))
          ((commands-item-menu-name item)
           (setf (commands-item-key item) nil))
          (t
           (setf (commands-model-items model)
                 (remove item (commands-model-items model)))))))

(defun commands-model-insert (model item after)
  (let ((items (commands-model-items model)))
    (setf (commands-model-items model)
          (if (eq after :start)
              (cons item items)
              (let ((position (and (stringp after)
                                   (position after items
                                             :key #'commands-item-menu-name
                                             :test #'equal))))
                (if position
                    (append (subseq items 0 (1+ position)) (list item)
                            (subseq items (1+ position)))
                    (append items (list item))))))))

;;; Building the tables of a forest

(defun commands-build-forest (forest)
  "Return a list of models, each holding a new command table."
  (let ((models '()))
    (loop for (nil parent-positions inherit-menu) in (rest forest)
          for position from 0
          for parents = (loop for parent in (commands-table-parents
                                             position parent-positions)
                              collect (nth parent (reverse models)))
          do (push (make-commands-model
                    :table (make-command-table
                            (commands-symbol (format nil "TABLE-~D" position))
                            :inherit-from (mapcar #'commands-model-table parents)
                            :inherit-menu inherit-menu)
                    :parents parents
                    :inherit-menu inherit-menu)
                   models))
    (nreverse models)))

(defmacro commands-with-forest ((models forest) &body body)
  `(commands-with-package ()
     (commands-with-gestures ()
       (let ((,models (commands-build-forest ,forest)))
         ,@body))))

(defun commands-condition-type (function)
  "Call FUNCTION and return the type of the command table error, or NIL."
  (handler-case (progn (funcall function) nil)
    (command-table-error (condition) (type-of condition))))

;;; Observables of a real table

(defun commands-item-facts (item)
  (and item
       (list (climi::command-menu-item-name item)
             (climi::command-menu-item-keystroke item)
             (command-menu-item-type item)
             (command-menu-item-value item))))

(defun commands-model-item-facts (item)
  (and item
       (list (commands-item-menu-name item) (commands-item-key item)
             (commands-item-type item) (commands-item-value item))))

(defun commands-collect-commands (table inherited)
  (let ((commands '()))
    (map-over-command-table-commands (lambda (command) (push command commands))
                                     table :inherited inherited)
    commands))

(defun commands-collect-names (table inherited)
  (let ((names '()))
    (map-over-command-table-names (lambda (name command)
                                    (push (cons name command) names))
                                  table :inherited inherited)
    names))

(defun commands-collect-menu (table)
  (let ((items '()))
    (map-over-command-table-menu-items
     (lambda (name key item)
       (declare (ignore name key))
       (push (commands-item-facts item) items))
     table)
    (nreverse items)))

(defun commands-collect-keystrokes (table)
  (let ((items '()))
    (map-over-command-table-keystrokes
     (lambda (name key item)
       (declare (ignore name key))
       (push (commands-item-facts item) items))
     table)
    (nreverse items)))

(defun commands-table-facts (table)
  "Everything the specification lets a program see of TABLE itself."
  (list (sort (commands-collect-commands table nil) #'string<)
        (sort (commands-collect-names table nil) #'string< :key #'car)
        (loop for command in (sort (commands-collect-commands table nil) #'string<)
              collect (command-line-name-for-command command table :errorp nil))
        (commands-collect-menu table)
        (commands-collect-keystrokes table)))

(defun commands-same-set-p (left right)
  (null (set-exclusive-or left right :test #'equal)))

;;; The model agrees with the tables

(defun commands-check-commands (model)
  (let* ((table (commands-model-table model))
         (preorder (commands-model-preorder model)))
    (loop for name across *commands-names*
          for command = (commands-symbol name)
          for holders = (remove-if-not
                         (lambda (holder)
                           (assoc command (commands-model-commands holder)))
                         preorder)
          do (holds (eq (and (command-present-in-command-table-p command table) t)
                        (and (member model holders) t)))
             (holds (eq (command-accessible-in-command-table-p command table)
                        (and holders (commands-model-table (first holders)))))
             (when (null (rest (remove-duplicates holders)))
               (let ((line-name (and holders
                                     (cdr (assoc command (commands-model-commands
                                                          (first holders)))))))
                 (holds (equal (command-line-name-for-command command table
                                                              :errorp nil)
                               line-name))
                 (holds (equal (command-line-name-for-command command table
                                                              :errorp :create)
                               (or line-name (command-name-from-symbol command))))
                 (holds (eq (commands-condition-type
                             (lambda () (command-line-name-for-command command table)))
                            (if line-name nil 'command-not-accessible))))))
    (holds (commands-same-set-p (commands-collect-commands table nil)
                                (mapcar #'car (commands-model-commands model))))
    (holds (commands-same-set-p
            (commands-collect-commands table t)
            (mapcan (lambda (holder) (mapcar #'car (commands-model-commands holder)))
                    (copy-list preorder))))))

(defun commands-check-names (model)
  (let ((table (commands-model-table model))
        (preorder (commands-model-preorder model)))
    (dolist (text (append *commands-texts* '("Alpha" "Delta Wing" "Absent")))
      (multiple-value-bind (command holder)
          (loop for holder in preorder
                for entry = (rassoc text (commands-model-commands holder)
                                    :test #'equal)
                when entry
                  return (values (car entry) (commands-model-table holder)))
        (holds (equal (multiple-value-list
                       (find-command-from-command-line-name text table :errorp nil))
                      (if command (list command holder) (list nil))))
        (holds (eq (commands-condition-type
                    (lambda () (find-command-from-command-line-name text table)))
                   (if command nil 'command-not-accessible)))))))

(defun commands-check-items (model models)
  (flet ((agrees (expected-item expected-model item table)
           (holds (equal (commands-item-facts item)
                         (commands-model-item-facts expected-item)))
           (holds (eq table (and expected-model
                                 (commands-model-table expected-model))))))
    (let ((table (commands-model-table model)))
      (holds (equal (commands-collect-menu table)
                    (loop for holder in (commands-model-menu-scope model)
                          append (loop for item in (commands-model-items holder)
                                       when (commands-item-menu-name item)
                                         collect (commands-model-item-facts item)))))
      (holds (equal (commands-collect-keystrokes table)
                    (loop for holder in (commands-model-key-scope model)
                          append (loop for item in (commands-model-items holder)
                                       when (commands-item-key item)
                                         collect (commands-model-item-facts item)))))
      (dolist (text *commands-texts*)
        (multiple-value-bind (item holder)
            (commands-find-in-scope #'commands-model-find-text
                                    (commands-model-menu-scope model) text)
          (multiple-value-bind (found found-table)
              (find-menu-item text table :errorp nil)
            (agrees item holder found found-table))
          (holds (eq (commands-condition-type (lambda () (find-menu-item text table)))
                     (if item nil 'command-not-present)))))
      (dolist (key *commands-gesture-names*)
        (multiple-value-bind (item holder)
            (commands-find-in-scope #'commands-model-find-key
                                    (commands-model-key-scope model) key)
          (multiple-value-bind (found found-table)
              (find-keystroke-item key table :test #'eql :errorp nil)
            (agrees item holder found found-table)))
        (multiple-value-bind (item holder)
            (commands-model-lookup-key model models key)
          (multiple-value-bind (found found-table)
              (lookup-keystroke-item key table :test #'eql)
            (agrees item holder found found-table)))))))

(defun commands-check-models (models)
  (dolist (model models)
    (commands-check-commands model)
    (commands-check-names model)
    (commands-check-items model models)))

;;; Applying an operation to the model and to the table. An operation that
;;; would meet an entry inherited from another table, or a command-line name of
;;; another command, is skipped: properties of their own cover those cases.

(defun commands-inherited-only-p (finder scope model datum)
  (and datum
       (not (funcall finder model datum))
       (commands-find-in-scope finder scope datum)
       t))

(defun commands-hidden-conflict-p (model text key)
  (or (commands-inherited-only-p #'commands-model-find-text
                                 (commands-model-menu-scope model) model text)
      (commands-inherited-only-p #'commands-model-find-key
                                 (commands-model-key-scope model) model key)))

(defun commands-resolve-after (model after exclude-p)
  (if (integerp after)
      (let ((names (loop for item in (commands-model-items model)
                         when (and (commands-item-menu-name item)
                                   (not (funcall exclude-p item)))
                           collect (commands-item-menu-name item))))
        (if names
            (nth (mod after (length names)) names)
            :end))
      after))

(defun commands-item-value-for (model models type index)
  "The value of a menu item and the type to use: a sub-menu can only be a table
before this one, which keeps the menus acyclic."
  (let ((position (position model models)))
    (cond ((and (eq type :menu) (plusp position))
           (values :menu (commands-model-table (nth (mod index position) models))))
          ((eq type :divider) (values :divider nil))
          (t (values :command (list (commands-command index) index))))))

(defun commands-check-signalled (expected function)
  (holds (eq (commands-condition-type function) expected)))

(defun commands-apply-add-command (model index name menu key after errorp)
  (let* ((table (commands-model-table model))
         (command (commands-command index))
         (line-name (if (eq name t) (command-name-from-symbol command) name))
         (text (if (eq menu t)
                   (or line-name (command-name-from-symbol command))
                   menu))
         (name-holder (car (rassoc line-name (commands-model-commands model)
                                   :test #'equal)))
         (after (if (stringp menu)
                    (commands-resolve-after
                     model after
                     (lambda (item)
                       (or (eq (commands-item-owner item) command)
                           (equal (commands-item-menu-name item) text))))
                    :end))
         (conflict (or (assoc command (commands-model-commands model))
                       (and text (commands-model-find-text model text))
                       (and key (commands-model-find-key model key)))))
    (unless (or (commands-hidden-conflict-p model text key)
                (and line-name name-holder (not (eq name-holder command))))
      (commands-check-signalled
       (and errorp conflict 'command-already-present)
       (lambda ()
         (add-command-to-command-table
          command table :name name :keystroke key :errorp errorp
                        :menu (if (stringp menu) (list menu :after after) menu))))
      (unless (and errorp conflict)
        (commands-model-remove-command model command)
        (when text (commands-model-remove-text model text))
        (when key (commands-model-remove-key model key))
        (push (cons command line-name) (commands-model-commands model))
        (when (or text key)
          (commands-model-insert
           model
           (make-commands-item :menu-name text :key key :type :command
                               :value command :owner command)
           after)))
      t)))

(defun commands-apply-add-item (model models text type index key after errorp)
  (let ((table (commands-model-table model))
        (after (commands-resolve-after
                model after
                (lambda (item) (equal (commands-item-menu-name item) text))))
        (conflict (or (and text (commands-model-find-text model text))
                      (and key (commands-model-find-key model key)))))
    (unless (commands-hidden-conflict-p model text key)
      (multiple-value-bind (type value) (commands-item-value-for model models type index)
        (commands-check-signalled
         (and errorp conflict 'command-already-present)
         (lambda ()
           (if text
               (add-menu-item-to-command-table table text type value :keystroke key
                                               :after after :errorp errorp)
               (add-keystroke-to-command-table table key type value :errorp errorp))))
        (unless (and errorp conflict)
          (when text (commands-model-remove-text model text))
          (when key (commands-model-remove-key model key))
          (commands-model-insert
           model (make-commands-item :menu-name text :key key :type type :value value)
           after)))
      t)))

(defun commands-apply-operation (operation models)
  "Return true unless the operation was skipped."
  (destructuring-bind (kind position . arguments) operation
    (let* ((model (nth (mod position (length models)) models))
           (table (commands-model-table model)))
      (ecase kind
        (:add-command
         (apply #'commands-apply-add-command model arguments))
        (:add-menu-item
         (apply #'commands-apply-add-item model models arguments))
        (:add-keystroke
         (destructuring-bind (key type index errorp) arguments
           (commands-apply-add-item model models nil type index key :end errorp)))
        (:remove-command
         (destructuring-bind (index errorp) arguments
           (let* ((command (commands-command index))
                  (present (assoc command (commands-model-commands model))))
             (commands-check-signalled
              (and errorp (not present) 'command-not-present)
              (lambda ()
                (remove-command-from-command-table command table :errorp errorp)))
             (when present
               (commands-model-remove-command model command))
             t)))
        (:remove-menu-item
         (destructuring-bind (text errorp) arguments
           (unless (commands-hidden-conflict-p model text nil)
             (commands-check-signalled
              (and errorp (not (commands-model-find-text model text))
                   'command-not-present)
              (lambda ()
                (remove-menu-item-from-command-table table text :errorp errorp)))
             (commands-model-remove-text model text)
             t)))
        (:remove-keystroke
         (destructuring-bind (key errorp) arguments
           (commands-check-signalled
            (and errorp (not (commands-model-find-key model key))
                 'command-not-present)
            (lambda ()
              (remove-keystroke-from-command-table table key :errorp errorp)))
           (commands-model-remove-key model key)
           t))))))

(defproperty commands.tables.model
    ((forest (gen-commands-forest))
     (operations (list (gen-commands-operation))))
    (:suite :mcclim.properties.commands :cost :stateful :max-size 40)
  (commands-with-forest (models forest)
    (commands-check-models models)
    (dolist (operation operations)
      (classify (if (commands-apply-operation operation models)
                    (first operation)
                    :skipped))
      (commands-check-models models))))

(defproperty commands.tables.add-remove-restores
    ((forest (gen-commands-forest))
     (operations (list (gen-commands-operation) :max-length 12))
     (position (gen-integer-in 0 5))
     (name (gen-commands-optional-text))
     (menu (gen-member nil t "New"))
     (key (gen-commands-optional-key))
     (after (gen-commands-after)))
    (:suite :mcclim.properties.commands)
  (commands-with-forest (models forest)
    (dolist (operation operations)
      (commands-apply-operation operation models))
    (let* ((model (nth (mod position (length models)) models))
           (table (commands-model-table model))
           (before (commands-table-facts table))
           (command (commands-symbol "COM-NEW-ONE")))
      (if (commands-apply-new-command model command name menu key after)
          (progn
            (classify :added)
            (holds (command-present-in-command-table-p command table))
            (remove-command-from-command-table command table)
            (holds (equal (commands-table-facts table) before)))
          (classify :conflict)))))

(defun commands-apply-new-command (model command name menu key after)
  "Add COMMAND if nothing in the table stands in its way."
  (let ((text (cond ((stringp menu) menu)
                    ((null menu) nil)
                    ((stringp name) name)
                    (t (command-name-from-symbol command))))
        (line-name (if (eq name t) (command-name-from-symbol command) name)))
    (unless (or (commands-hidden-conflict-p model text key)
                (and text (commands-model-find-text model text))
                (and key (commands-model-find-key model key))
                (and line-name (rassoc line-name (commands-model-commands model)
                                       :test #'equal)))
      (add-command-to-command-table
       command (commands-model-table model) :name name :keystroke key
       :menu (if (stringp menu)
                 (list menu :after (commands-resolve-after model after
                                                           (constantly nil)))
                 menu))
      t)))

;;; Traversal

(defproperty commands.tables.visit-order
    ((forest (gen-commands-forest)))
    (:suite :mcclim.properties.commands)
  (commands-with-forest (models forest)
    (let ((translators (make-hash-table)))
      (dolist (model models)
        (let ((translator (realize '(:ptranslator (:ptype :integer) (:ptype :real)
                                                  0 :select t t 1))))
          (setf (gethash model translators) translator)
          (add-presentation-translator-to-command-table (commands-model-table model) translator)))
      (dolist (model models)
        (let ((visited '())
              (table (commands-model-table model))
              (order (commands-model-preorder model)))
          (do-command-table-inheritance (current table)
            (push current visited))
          (holds (equal (reverse visited) (mapcar #'commands-model-table order)))
          (dolist (inherit '(nil t))
            (let ((seen '()))
              (map-over-command-table-translators
               (lambda (translator) (push translator seen)) table :inherited inherit)
              (holds (equal (reverse seen)
                            (loop for owner in (if inherit order (list model))
                                  collect (gethash owner translators)))))))))))

(defclass commands-protocol-only-frame (application-frame) ())

(defproperty commands.frame.applies-the-command
    ((arguments (list (gen-member 0 1 nil :keyword "text") :max-length 8)))
    (:suite :mcclim.properties.commands)
  (let ((frame (make-instance 'commands-protocol-only-frame)))
    (holds (not (typep frame 'standard-application-frame)))
    (holds (equal arguments
                  (multiple-value-list (execute-frame-command frame (cons 'values arguments)))))))

;;; An entry of a table shadows an inherited one with the same name

(defun commands-inheriting-tables (inherit-menu)
  (let ((parent (make-command-table (commands-symbol "PARENT") :inherit-from nil)))
    (values parent
            (make-command-table (commands-symbol "CHILD")
                                :inherit-from (list parent)
                                :inherit-menu inherit-menu))))

(defproperty commands.menu.shadow-inherited-item
    ((text (gen-commands-text))
     (inherit-menu (gen-member nil t :menu :keystrokes)))
    (:suite :mcclim.properties.commands)
  (commands-with-package ()
    (multiple-value-bind (parent child) (commands-inheriting-tables inherit-menu)
      (add-menu-item-to-command-table parent text :divider nil)
      (flet ((add (errorp)
               (add-menu-item-to-command-table child text :command
                                               (list (commands-command 0))
                                               :errorp errorp)))
        (commands-check-signalled
         (if (member inherit-menu '(t :menu)) 'command-already-present nil)
         (lambda () (add t)))
        (commands-check-signalled nil (lambda () (add nil))))
      (holds (eq (nth-value 1 (find-menu-item text child)) child))
      (holds (= (length (commands-collect-menu child)) 1))
      (holds (eq (nth-value 1 (find-menu-item text parent)) parent)))))

(defproperty commands.menu.remove-inherited-item
    ((text (gen-commands-text))
     (inherit-menu (gen-member nil t :menu :keystrokes)))
    (:suite :mcclim.properties.commands)
  (commands-with-package ()
    (multiple-value-bind (parent child) (commands-inheriting-tables inherit-menu)
      (add-menu-item-to-command-table parent text :divider nil)
      (commands-check-signalled
       (if (member inherit-menu '(t :menu)) nil 'command-not-present)
       (lambda () (remove-menu-item-from-command-table child text)))
      (holds (null (find-menu-item text child :errorp nil)))
      (holds (null (commands-collect-menu child)))
      (holds (find-menu-item text parent :errorp nil)))))

(defproperty commands.keystrokes.replace-inherited
    ((key (gen-commands-key))
     (inherit-menu (gen-member nil t :menu :keystrokes)))
    (:suite :mcclim.properties.commands)
  (commands-with-package ()
    (commands-with-gestures ()
      (multiple-value-bind (parent child) (commands-inheriting-tables inherit-menu)
        (add-keystroke-to-command-table parent key :command
                                        (list (commands-command 1)))
        (commands-check-signalled
         nil (lambda ()
               (add-keystroke-to-command-table child key :command
                                               (list (commands-command 0))
                                               :errorp nil)))
        (holds (eq (nth-value 1 (find-keystroke-item key child :test #'eql))
                   child))))))

;;; Character case

(defun commands-change-case (text change)
  (ecase change
    (:same text)
    (:upcase (string-upcase text))
    (:downcase (string-downcase text))))

(defproperty commands.menu.find-ignores-case
    ((text (gen-commands-text)) (change (gen-member :same :upcase :downcase)))
    (:suite :mcclim.properties.commands)
  (commands-with-package ()
    (let ((table (make-command-table (commands-symbol "TABLE"))))
      (add-menu-item-to-command-table table text :divider nil)
      (holds (find-menu-item (commands-change-case text change) table :errorp nil))
      (commands-check-signalled
       'command-already-present
       (lambda ()
         (add-menu-item-to-command-table table (commands-change-case text change)
                                         :divider nil))))))

(defproperty commands.menu.remove-ignores-case
    ((text (gen-commands-text)) (change (gen-member :same :upcase :downcase)))
    (:suite :mcclim.properties.commands)
  (commands-with-package ()
    (let ((table (make-command-table (commands-symbol "TABLE"))))
      (add-menu-item-to-command-table table text :divider nil)
      (remove-menu-item-from-command-table table (commands-change-case text change))
      (holds (null (commands-collect-menu table))))))

(defproperty commands.tables.line-name-ignores-case
    ((text (gen-commands-text)) (change (gen-member :same :upcase :downcase)))
    (:suite :mcclim.properties.commands)
  (commands-with-package ()
    (let ((table (make-command-table (commands-symbol "TABLE"))))
      (add-command-to-command-table (commands-command 0) table :name text)
      (holds (eq (find-command-from-command-line-name (commands-change-case text change)
                                                      table :errorp nil)
                 (commands-command 0))))))

(defproperty commands.menu.after-ignores-case
    ((change (gen-member :same :upcase :downcase)) (presentp (gen-boolean)))
    (:suite :mcclim.properties.commands)
  (commands-with-package ()
    (let ((table (make-command-table (commands-symbol "TABLE"))))
      (add-menu-item-to-command-table table "One" :divider nil)
      (add-menu-item-to-command-table table "Two" :divider nil)
      (commands-check-signalled
       (if presentp nil 'command-not-present)
       (lambda ()
         (add-menu-item-to-command-table
          table "Three" :divider nil
          :after (commands-change-case (if presentp "One" "Four") change))))
      (holds (equal (mapcar #'first (commands-collect-menu table))
                    (if presentp '("One" "Three" "Two") '("One" "Two")))))))

;;; Names and conditions

(defproperty commands.tables.line-name-taken-over
    ((text (gen-commands-text)) (remove-first (gen-boolean)))
    (:suite :mcclim.properties.commands)
  (commands-with-package ()
    (let ((table (make-command-table (commands-symbol "TABLE")))
          (first-command (commands-command 0))
          (second-command (commands-command 1)))
      (add-command-to-command-table first-command table :name text)
      (add-command-to-command-table second-command table :name text)
      (holds (command-present-in-command-table-p first-command table))
      (holds (null (command-line-name-for-command first-command table :errorp nil)))
      (holds (equal (command-line-name-for-command second-command table) text))
      (when remove-first
        (remove-command-from-command-table first-command table))
      (holds (eq (find-command-from-command-line-name text table :errorp nil)
                 second-command)))))

(defproperty commands.keystrokes.missing-condition
    ((key (gen-commands-key)))
    (:suite :mcclim.properties.commands)
  (commands-with-package ()
    (commands-with-gestures ()
      (let ((table (make-command-table (commands-symbol "TABLE"))))
        (commands-check-signalled
         'command-not-present
         (lambda () (find-keystroke-item key table :test #'eql)))))))

(defproperty commands.menu.sort-order
    ((texts (list (gen-ascii-string))))
    (:suite :mcclim.properties.commands)
  (commands-with-package ()
    (let ((table (make-command-table (commands-symbol "TABLE")))
          (texts (remove-duplicates texts :test #'string-equal)))
      (dolist (text texts)
        (add-menu-item-to-command-table table text :divider nil :after :sort))
      (let ((names (mapcar #'first (commands-collect-menu table))))
        (holds (commands-same-set-p names texts))
        (holds (loop for (first second) on names
                     always (or (null second) (string-lessp first second))))))))

(defproperty commands.tables.not-found
    ((accessor (gen-integer-in 0 12)))
    (:suite :mcclim.properties.commands)
  (commands-with-package ()
    (let ((missing (commands-symbol "MISSING"))
          (command (commands-command 0)))
      (holds (null (find-command-table missing :errorp nil)))
      (commands-check-signalled
       'command-table-not-found
       (lambda ()
         (ecase accessor
           (0 (find-command-table missing))
           (1 (command-present-in-command-table-p command missing))
           (2 (command-accessible-in-command-table-p command missing))
           (3 (add-command-to-command-table command missing))
           (4 (remove-command-from-command-table command missing))
           (5 (map-over-command-table-commands #'identity missing))
           (6 (map-over-command-table-names #'list missing))
           (7 (find-command-from-command-line-name "One" missing))
           (8 (command-line-name-for-command command missing))
           (9 (find-menu-item "One" missing))
           (10 (add-menu-item-to-command-table missing "One" :divider nil))
           (11 (remove-menu-item-from-command-table missing "One"))
           (12 (map-over-command-table-menu-items #'list missing))))))))

(defproperty commands.tables.make-twice
    ((errorp (gen-boolean)) (text (gen-commands-text)))
    (:suite :mcclim.properties.commands)
  (commands-with-package ()
    (let* ((name (commands-symbol "TABLE"))
           (old (make-command-table name))
           (new nil))
      (add-command-to-command-table (commands-command 0) old :name text)
      (commands-check-signalled
       (and errorp 'command-table-already-exists)
       (lambda () (setf new (make-command-table name :errorp errorp))))
      (holds (eq (find-command-table name) (if errorp old new)))
      (holds (eq (and (command-present-in-command-table-p (commands-command 0) name) t)
                 errorp)))))

(defun commands-redefine-child (child other)
  (eval `(define-command-table ,(command-table-name child)
           :inherit-from (,(command-table-name other)))))

(defproperty commands.tables.redefinition
    ((inherit-menu (gen-member nil t :menu :keystrokes))
     (text (gen-commands-text)))
    (:suite :mcclim.properties.commands)
  (commands-with-package ()
    (multiple-value-bind (parent child) (commands-inheriting-tables inherit-menu)
      (let ((other (make-command-table (commands-symbol "OTHER"))))
        (add-command-to-command-table (commands-command 0) parent)
        (add-command-to-command-table (commands-command 1) child :name text)
        (commands-redefine-child child other)
        (holds (eq (find-command-table (command-table-name child)) child))
        (holds (equal (command-table-inherit-from child) (list other)))
        (holds (null (command-accessible-in-command-table-p (commands-command 0) child)))
        (holds (eq (find-command-from-command-line-name text child :errorp nil)
                   (commands-command 1)))))))

(defproperty commands.tables.redefinition-keeps-inherit-menu
    ((inherit-menu (gen-member nil t :menu :keystrokes))
     (text (gen-commands-text)))
    (:suite :mcclim.properties.commands)
  (commands-with-package ()
    (multiple-value-bind (parent child) (commands-inheriting-tables inherit-menu)
      (declare (ignore parent))
      (let ((other (make-command-table (commands-symbol "OTHER"))))
        (add-menu-item-to-command-table other text :divider nil)
        (commands-redefine-child child other)
        (holds (eq (and (find-menu-item text child :errorp nil) t)
                   (and (member inherit-menu '(t :menu)) t)))))))

(defun gen-commands-words ()
  (generator (list (gen-member "SHOW" "FILE" "X" "ALL2") :max-length 4)))

(defproperty commands.tables.name-from-symbol
    ((prefix (gen-boolean)) (words (gen-commands-words)))
    (:suite :mcclim.properties.commands)
  (holds (equal (command-name-from-symbol
                 (make-symbol (format nil "~:[~;COM-~]~{~A~^-~}" prefix words)))
                (format nil "~{~:(~A~)~^ ~}" words))))

(defproperty commands.tables.name-keeps-other-prefixes
    ((prefix (gen-member "CMD" "ACT" "EXE" "TRN" "TRL" "FOO"))
     (words (gen-commands-words)))
    (:suite :mcclim.properties.commands)
  (let ((words (cons prefix words)))
    (holds (equal (command-name-from-symbol
                   (make-symbol (format nil "~{~A~^-~}" words)))
                  (format nil "~{~:(~A~)~^ ~}" words)))))

;;; Keystrokes given as events

(defproperty commands.keystrokes.events
    ((forest (gen-commands-forest))
     (operations (list (gen-commands-operation) :max-length 20)))
    (:suite :mcclim.properties.commands)
  (commands-with-forest (models forest)
    (dolist (operation operations)
      (commands-apply-operation operation models))
    (dolist (model models)
      (dolist (key *commands-gesture-names*)
        (let ((table (commands-model-table model))
              (event (commands-key-event key)))
          (multiple-value-bind (item holder)
              (commands-find-in-scope #'commands-model-find-key
                                      (commands-model-key-scope model) key)
            (multiple-value-bind (found found-table)
                (find-keystroke-item event table :errorp nil)
              (holds (equal (commands-item-facts found)
                            (commands-model-item-facts item)))
              (holds (eq found-table (and holder (commands-model-table holder))))))
          (multiple-value-bind (item holder)
              (commands-model-lookup-key model models key)
            (classify (if item :found :missing))
            (multiple-value-bind (found found-table)
                (lookup-keystroke-item event table)
              (holds (equal (commands-item-facts found)
                            (commands-model-item-facts item)))
              (holds (eq found-table (and holder
                                          (commands-model-table holder)))))))))))

(defclass commands-frame-with-disabled ()
  ((disabled :initarg :disabled :reader climi::disabled-commands)))

(defproperty commands.names.can-be-typed-once
    ((own (list (tuple (gen-integer-in 0 3) (gen-integer-in 0 3)) :max-length 5))
     (inherited (list (tuple (gen-integer-in 0 3) (gen-integer-in 0 3)) :max-length 5))
     (disabled (gen-integer-in 0 4)))
    (:suite :mcclim.properties.commands :cost :light)
  "Of two commands with a name, that of the table itself counts, unless it is disabled."
  (commands-with-package ()
    (let* ((parent (make-command-table (commands-symbol "PARENT") :inherit-from nil))
           (child (make-command-table (commands-symbol "CHILD") :inherit-from (list parent)))
           (*application-frame*
             (make-instance 'commands-frame-with-disabled
                            :disabled (and (< disabled 4) (list (commands-command disabled)))))
           (expected '()))
      (loop for (table pairs) in (list (list child own) (list parent inherited))
            do (loop for (name command) in pairs
                     do (setf (gethash (nth name *commands-texts*)
                                       (slot-value table 'climi::command-line-names))
                              (commands-command command))))
      (climi::map-over-command-table-names
       (lambda (name command)
         (unless (member command (climi::disabled-commands *application-frame*))
           (pushnew (cons name command) expected :key #'car :test #'string=)))
       child)
      (classify (if (= (length expected) (length (remove-duplicates (append own inherited)
                                                                    :key #'first)))
                    :all-names :some-names))
      (holds (equal expected (climi::enabled-command-names child))))))
