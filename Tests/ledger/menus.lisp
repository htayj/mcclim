(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.menus
  :in :mcclim.ledger)

(defvar *menu-arguments*)

(define-command-table ledger-menu-table
  :menu (("Shut" :command (com-ledger-shut))))

(defmethod frame-manager-menu-choose :around (manager items &rest options)
  (declare (ignore manager))
  (if (boundp '*menu-arguments*)
      (progn (setf *menu-arguments* options)
             (climi::menu-item-value (first items)))
      (call-next-method)))

(test ledger.menu-choose-command-from-command-table
  "The keywords of the specification reach the menu."
  (with-ledger-frame (frame 'ledger-command-frame)
    (let ((*menu-arguments* nil)
          (style (make-text-style :fix :bold :large)))
      (menu-choose-command-from-command-table
       'ledger-menu-table :associated-window (frame-top-level-sheet frame)
                          :default-style style :label "Pick" :cache t :unique-id 'x
                          :id-test #'equal :cache-value 3 :cache-test #'=)
      (is (equal "Pick" (getf *menu-arguments* :label)))
      (is (eq style (getf *menu-arguments* :text-style)))
      (is (eq 'x (getf *menu-arguments* :unique-id)))
      (is (eql 3 (getf *menu-arguments* :cache-value)))
      (menu-choose-command-from-command-table
       'ledger-menu-table :associated-window (frame-top-level-sheet frame))
      (is (eq 'ledger-menu-table (getf *menu-arguments* :unique-id))))))

(define-command-table ledger-deep-menu-table
  :menu (("Deep" :command (com-ledger-deep 3))))

(define-command-table ledger-inherited-menu-table
  :menu (("Inherited" :command com-ledger-inherited)))

(define-command com-ledger-two-arguments ((first 'integer) (second 'integer))
  (list first second))

(defun make-ledger-command (gesture numeric-argument)
  (list 'com-ledger-made gesture numeric-argument))

(define-command-table ledger-mixed-menu-table
  :inherit-from (ledger-inherited-menu-table)
  :inherit-menu t
  :menu (("Below" :menu ledger-deep-menu-table)
         ("Plain" :command com-ledger-plain :documentation "Quite plain")
         (nil :divider nil)
         ("More" :divider nil)
         ("Made" :function make-ledger-command)
         ("Two" :command com-ledger-two-arguments)
         ("Last" :command (com-ledger-last 1) :text-style (:fix :bold :large))))

(defun choose-from-command-table (table frame &rest names)
  "The values that the menu gives when NAMES are chosen one after another, and all items shown."
  (let ((shown '()))
    (sb-int:encapsulate 'menu-choose 'ledger
                        (lambda (function items &rest options)
                          (declare (ignore function options))
                          (push items shown)
                          (let ((item (find (pop names) items :key #'first :test #'equal)))
                            (values (getf (rest item) :value) item :gesture))))
    (unwind-protect
         (values (menu-choose-command-from-command-table
                  table :associated-window (frame-top-level-sheet frame))
                 (reverse shown))
      (sb-int:unencapsulate 'menu-choose 'ledger))))

(test ledger.menu-choose-command-from-command-table.commands
  "The answer is a command, from a menu in the order of the table."
  (with-ledger-frame (frame 'ledger-command-frame)
    (flet ((choose (&rest names)
             (apply #'choose-from-command-table 'ledger-mixed-menu-table frame names)))
      (is (equal '(com-ledger-plain) (choose "Plain")))
      (is (equal '(com-ledger-last 1) (choose "Last")))
      (is (equal '(com-ledger-made :gesture nil) (choose "Made")))
      (is (equal `(com-ledger-two-arguments ,*unsupplied-argument-marker*
                                            ,*unsupplied-argument-marker*)
                 (choose "Two")))
      (is (equal '(com-ledger-inherited) (choose "Inherited")))
      (is (null (choose "none")))
      (is (null (choose "Below" "none")))
      (multiple-value-bind (command shown) (choose "Below" "Deep")
        (is (equal '(com-ledger-deep 3) command))
        (destructuring-bind (items below) shown
          (is (equal '("Below" "Plain" nil "More" "Made" "Two" "Last" "Inherited")
                     (mapcar #'first items)))
          (is (equal '(:item :item :divider :label :item :item :item :item)
                     (mapcar (lambda (item) (getf (rest item) :type)) items)))
          (is (equal "Quite plain" (getf (rest (second items)) :documentation)))
          (is (equal '(:fix :bold :large) (getf (rest (seventh items)) :style)))
          (is (every (lambda (item) (getf (rest item) :active)) items))
          (is (equal '("Deep") (mapcar #'first below))))))))

(test ledger.menu-choose-command-from-command-table.disabled
  "A command that the frame does not allow now is shown and cannot be chosen."
  (with-ledger-frame (frame 'ledger-command-frame)
    (setf (frame-command-table frame) (find-command-table 'ledger-mixed-menu-table))
    (add-command-to-command-table 'com-ledger-plain 'ledger-mixed-menu-table :errorp nil)
    (flet ((inactive ()
             (loop for (name . options)
                     in (first (nth-value 1 (choose-from-command-table
                                             'ledger-mixed-menu-table frame "none")))
                   unless (getf options :active)
                     collect name)))
      (is (equal '() (inactive)))
      (setf (command-enabled 'com-ledger-plain frame) nil)
      (is (equal '("Plain") (inactive))))))

(test ledger.accept-in-a-pop-up-menu
  "The value of the chosen item is accepted. A menu that is closed without a choice aborts ACCEPT."
  (with-ledger-frame (frame 'ledger-command-frame)
    (flet ((choose (name)
             (sb-int:encapsulate 'menu-choose 'ledger
                                 (lambda (function items &rest options)
                                   (declare (ignore function options))
                                   (let ((item (find name items :key #'first :test #'equal)))
                                     (values (getf (rest item) :value) item (and item :event)))))
             (unwind-protect
                  (restart-case
                      (multiple-value-list
                       (accept '((completion ((:red "Scarlet" 1) (:green "Leaf" 2))
                                  :value-key third)
                                 :name-key second)
                               :stream (frame-standard-output frame) :prompt nil
                               :view 'climi::pop-up-menu-view))
                    (abort () :aborted))
               (sb-int:unencapsulate 'menu-choose 'ledger))))
      (is (eql 2 (first (choose "Leaf"))))
      (is (eq :aborted (choose nil))))))

(test ledger.draw-standard-menu
  "The items are a sequence, and the presentation of the default item is returned."
  (with-ledger-frame (frame 'ledger-command-frame)
    (let ((stream (frame-standard-output frame)))
      (dolist (items (list '("One" "Two") #("One" "Two")))
        (is (null (climi::draw-standard-menu stream 'menu-item items nil)))
        (is (string= "Two" (presentation-object
                            (climi::draw-standard-menu stream 'menu-item items
                                                       (elt items 1)))))))))

(test ledger.menu-divider
  "A divider is a horizontal line, as wide as the menu or as its :WIDTH says."
  (with-ledger-frame (frame 'ledger-command-frame)
    (let ((stream (frame-standard-output frame)))
      (flet ((size (&rest options)
               (multiple-value-list
                (bounding-rectangle-size
                 (with-output-to-output-record (stream)
                   (climi::draw-standard-menu stream 'menu-item
                                              (list (list* "Text" :type :divider options))
                                              nil))))))
        (destructuring-bind (width height) (size)
          (is (<= 50 width 52))
          (is (<= height 2)))
        (destructuring-bind (width height) (size :width 200 :thickness 6)
          (is (<= 200 width 206))
          (is (<= 6 height 7)))))))
