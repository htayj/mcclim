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

(test ledger.draw-standard-menu
  "The items are a sequence, and the presentation of the default item is returned."
  (with-ledger-frame (frame 'ledger-command-frame)
    (let ((stream (frame-standard-output frame)))
      (dolist (items (list '("One" "Two") #("One" "Two")))
        (is (null (climi::draw-standard-menu stream 'menu-item items nil)))
        (is (string= "Two" (presentation-object
                            (climi::draw-standard-menu stream 'menu-item items
                                                       (elt items 1)))))))))
