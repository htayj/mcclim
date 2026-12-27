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
