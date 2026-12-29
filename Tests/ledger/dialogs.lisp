(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.dialogs
  :in :mcclim.ledger)

(defvar *button-pass*)
(defvar *button-cache-value*)
(defvar *drawn-buttons*)
(defvar *executed-button*)

(defun display-ledger-dialog (frame stream)
  (declare (ignore frame))
  (let ((pass *button-pass*))
    (flet ((prompt (name)
             (lambda (stream)
               (push (list name pass) *drawn-buttons*)
               (format stream "~a ~d" name pass))))
      (accept-values-command-button (stream :query-identifier 'default) (prompt :default)
        (setf *executed-button* (list :default pass)))
      (accept-values-command-button (stream :query-identifier 'given
                                            :cache-value *button-cache-value*
                                            :cache-test #'equal)
          (prompt :given)
        (setf *executed-button* (list :given pass))))))

(define-application-frame ledger-dialog-frame ()
  ()
  (:menu-bar nil)
  (:command-table (ledger-dialog-frame :inherit-from (climi::accept-values-pane)))
  (:panes (dialog climi::accept-values-pane
                  :display-function '(climi::accept-values-pane-displayer
                                      :displayer display-ledger-dialog)))
  (:layouts (default dialog)))

(test ledger.accept-values-command-button.cache
  "A button is drawn again only when its cache value changes, and always runs the
action of the latest pass."
  (let ((*button-pass* 1)
        (*button-cache-value* (list 1))
        (*drawn-buttons* '())
        (*executed-button* nil))
    (with-ledger-frame (frame 'ledger-dialog-frame)
      (let ((stream (find-pane-named frame 'dialog)))
        (redisplay-frame-pane frame stream :force-p t)
        (is (equal '((:given 1) (:default 1))
                   (remove-duplicates *drawn-buttons* :test #'equal)))
        (let ((displayed (climi::find-av-button 'default stream)))
          (flet ((next-pass (cache-value)
                   (incf *button-pass*)
                   (setf *button-cache-value* cache-value
                         *drawn-buttons* '())
                   (climi::accept-values-resynchronize stream)
                   (remove-duplicates *drawn-buttons* :test #'equal)))
            (is (equal '() (next-pass (list 1))))
            (is (equal '((:given 3)) (next-pass (list 2)))))
          (funcall (climi::av-command-button-action (climi::current-av-button displayed)))
          (is (equal '(:default 3) *executed-button*)))))))

(defvar *displayed-number*)

(defun display-ledger-number (frame stream)
  (declare (ignore frame))
  (setf *displayed-number*
        (accept 'integer :stream stream :default 5 :query-identifier 'number)))

(define-application-frame ledger-number-frame ()
  ()
  (:menu-bar nil)
  (:command-table (ledger-number-frame :inherit-from (climi::accept-values-pane)))
  (:panes (dialog climi::accept-values-pane
                  :display-function '(climi::accept-values-pane-displayer
                                      :displayer display-ledger-number)))
  (:layouts (default dialog)))

(defun press-dialog-key (gesture-name)
  (map-over-command-table-keystrokes
   (lambda (menu-name keystroke item)
     (declare (ignore menu-name))
     (when (equal keystroke gesture-name)
       (funcall (command-menu-item-value item) gesture-name 1)))
   'climi::accept-values-pane))

(test ledger.accept-values-pane.keys
  "The submit key displays the dialog with the new value, and the cancel key resets it."
  (let ((*displayed-number* nil))
    (with-ledger-frame (frame 'ledger-number-frame)
      (let* ((stream (find-pane-named frame 'dialog))
             (climi::*accepting-values-stream* stream))
        (redisplay-frame-pane frame stream :force-p t)
        (is (eql 5 *displayed-number*))
        (climi::av-update-query (climi::find-av-query 'number stream) 7 'integer)
        (setf *displayed-number* nil)
        (press-dialog-key 'climi::av-submit)
        (is (eql 7 *displayed-number*))
        (press-dialog-key 'climi::av-cancel)
        (is (eql 5 (climi::query-current-value
                    (climi::find-av-query 'number stream))))))))

(test ledger.gadget-views-with-equal-colors
  "A view that is made again for each redisplay is the same view if its colors are equal."
  (flet ((view (gray label)
           (make-instance 'push-button-view :background (make-gray-color gray) :label label)))
    (is (climi::equals (view 1/2 "OK") (view 1/2 "OK")))
    (is (not (climi::equals (view 1/2 "OK") (view 1/4 "OK"))))
    (is (not (climi::equals (view 1/2 "OK") (view 1/2 "Ok"))))))

(defvar *dialog-variable* t)
(define-symbol-macro dialog-symbol-macro t)

(defun compile-warnings (form)
  "The texts of the warnings of the compiler about FORM, without the summary of undefined names."
  (let ((texts '()))
    (let ((*error-output* (make-broadcast-stream)))
      (with-compilation-unit (:override t)
        (handler-bind ((warning (lambda (condition)
                                  (push (princ-to-string condition) texts)
                                  (muffle-warning condition))))
          (compile nil `(lambda () ,form)))))
    (remove-if-not (lambda (text) (search "ACCEPTING-VALUES" text)) texts)))

(test ledger.accepting-values.unbound-stream
  "A stream that is no variable is reported with the form that names it."
  (let ((warnings (compile-warnings '(accepting-values (no-such-stream :own-window t)
                                      (accept 'integer :stream no-such-stream)))))
    (is (= 1 (length warnings)))
    (is (search "NO-SUCH-STREAM" (first warnings)))))

(test ledger.accepting-values.legal-streams
  "Whatever can name a stream is taken without a warning."
  (dolist (form '((accepting-values () 1)
                  (accepting-values (t) 1)
                  (accepting-values (*query-io*) 1)
                  (accepting-values (*dialog-variable* :own-window t) 1)
                  (accepting-values (dialog-symbol-macro) 1)
                  (let ((s *query-io*)) (accepting-values (s) 1))
                  (lambda (s) (accepting-values (s) (accepting-values (s) 1)))
                  (let ((s *query-io*)) (declare (special s)) (accepting-values (s) 1))
                  (locally (declare (special later)) (accepting-values (later) 1))
                  (symbol-macrolet ((s *query-io*)) (accepting-values (s) 1))
                  (with-slots (s) *dialog-variable* (accepting-values (s) 1))))
    (is (null (compile-warnings form)) "~S gives ~S" form (compile-warnings form))))

(defun display-ledger-prompts (frame stream)
  (declare (ignore frame))
  (let ((text "Returned"))
    (accept-values-command-button (stream) "Constant")
    (accept-values-command-button (stream) text)
    (accept-values-command-button (stream) (princ 'printed stream))
    (accept-values-command-button (stream)
        (with-text-face (stream :bold) (write-string "Bold" stream)))
    (accept-values-command-button (stream) (lambda (stream) (write-string "Function" stream)))
    (accept-values-command-button (stream) (draw-rectangle* stream 0 0 20 10))))

(define-application-frame ledger-prompts-frame ()
  ()
  (:menu-bar nil)
  (:command-table (ledger-prompts-frame :inherit-from (climi::accept-values-pane)))
  (:panes (dialog climi::accept-values-pane
                  :display-function '(climi::accept-values-pane-displayer
                                      :displayer display-ledger-prompts)))
  (:layouts (default dialog)))

(test ledger.accept-values-command-button.prompt
  "The prompt is a string or a form that draws the button. Each button is drawn once."
  (with-ledger-frame (frame 'ledger-prompts-frame)
    (let ((stream (find-pane-named frame 'dialog)))
      (flet ((texts ()
               (sort (mapcar #'string-capitalize
                             (remove "" (recorded-words (stream-output-history stream))
                                     :test #'string=))
                     #'string<))
             (buttons ()
               (map 'list #'climi::query-identifier (climi::buttons stream))))
        (redisplay-frame-pane frame stream :force-p t)
        (is (equal '("Bold" "Constant" "Function" "Printed" "Returned") (texts)))
        (is (= 6 (length (buttons))))
        (let ((named (remove-if-not #'stringp (buttons))))
          (is (= 5 (length named)))
          (climi::accept-values-resynchronize stream)
          (is (equal named (remove-if-not #'stringp (buttons))))
          (is (equal '("Bold" "Constant" "Function" "Printed" "Returned") (texts))))))))

(define-application-frame ledger-failing-dialog-frame () ()
  (:menu-bar nil)
  (:pane (make-pane 'application-pane :name 'pane)))

(test ledger.accepting-values.failed-display
  "A dialog whose first display ends with an error leaves no gadget on its stream."
  (with-ledger-frame (frame 'ledger-failing-dialog-frame)
    (let ((pane (find-pane-named frame 'pane)))
      (write-line "before" pane)
      (stream-close-text-output-record pane)
      (let* ((stream pane)
             (sheets (copy-list (sheet-children pane)))
             (place (multiple-value-list (stream-cursor-position pane)))
             (count (output-record-count (stream-output-history pane)))
             (gadget-shown-p nil))
        (signals arithmetic-error
          (accepting-values (pane)
            (accept '(member :red :green) :stream pane :default :red :prompt "Color"
                                          :view climi::+option-pane-view+)
            (setf gadget-shown-p (/= (length sheets) (length (sheet-children stream))))
            (error 'arithmetic-error)))
        (is-true gadget-shown-p)
        (is (equal sheets (sheet-children pane)))
        (is (equal place (multiple-value-list (stream-cursor-position pane))))
        (is (= count (output-record-count (stream-output-history pane))))))))

(defun drawn-menu-size (pane drawer)
  "The width and the height of a menu with the output of DRAWER when it opens."
  (multiple-value-list
   (block opened
     (with-menu (menu pane :scroll-bars nil)
       (menu-choose-from-drawer menu 'menu-item
                                (lambda (menu type)
                                  (declare (ignore type))
                                  (funcall drawer menu))
                                :default-presentation
                                (lambda ()
                                  (return-from opened
                                    (bounding-rectangle-size menu))))))))

(test ledger.menu-choose-from-drawer.unfinished-line
  "A menu shows output that does not end its line, as Franz's menu of the compass."
  (with-ledger-frame (frame 'ledger-failing-dialog-frame)
    (let ((pane (find-pane-named frame 'pane)))
      (is (equal (drawn-menu-size pane (lambda (menu) (format menu "a menu~%")))
                 (drawn-menu-size pane (lambda (menu) (format menu "a menu")))))
      (destructuring-bind (width height)
          (drawn-menu-size pane (lambda (menu)
                                  (with-room-for-graphics (menu :first-quadrant nil)
                                    (draw-rectangle* menu -30 -40 30 40))))
        (is (<= 60 width))
        (is (<= 80 height))))))
