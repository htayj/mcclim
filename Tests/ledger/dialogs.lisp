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

(defun drawn-strings (record)
  "The texts in RECORD, also of what stands as an object in a line of text."
  (let ((strings '()))
    (labels ((visit (record)
               (if (typep record 'climi::draw-text-output-record)
                   (push (slot-value record 'climi::string) strings)
                   (map-over-output-records #'visit record))))
      (visit record))
    (reverse strings)))

(test ledger.accept-values-command-button.prompt
  "The prompt is a string or a form that draws the button. Each button is drawn once."
  (with-ledger-frame (frame 'ledger-prompts-frame)
    (let ((stream (find-pane-named frame 'dialog)))
      (flet ((texts ()
               (sort (mapcar #'string-capitalize
                             (remove "" (drawn-strings (stream-output-history stream))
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
  (:panes (pane :application :scroll-bars nil))
  (:layouts (default pane)))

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

(defvar *drawing-passes* 0)

(defun display-ledger-drawing (frame stream)
  (declare (ignore frame))
  (incf *drawing-passes*)
  (let ((color (accept '(member :red :blue) :stream stream :prompt "Color" :default :red))
        (circle (accept 'boolean :stream stream :prompt "Circle" :default t)))
    (accept-values-command-button (stream) "Nothing"
      nil)
    (draw-rectangle* stream 100 100 120 120 :ink (if (eq color :red) +red+ +blue+))
    (when circle
      (draw-circle* stream 150 110 10))))

(define-application-frame ledger-drawing-frame ()
  ((every-pass :initarg :every-pass :reader ledger-drawing-every-pass))
  (:menu-bar nil)
  (:command-table (ledger-drawing-frame :inherit-from (climi::accept-values-pane)))
  (:panes (dialog climi::accept-values-pane
                  :display-function
                  `(climi::accept-values-pane-displayer
                    :displayer display-ledger-drawing
                    :resynchronize-every-pass ,(ledger-drawing-every-pass *application-frame*))))
  (:layouts (default dialog)))

(defun dialog-drawing (stream)
  "The color of the rectangle on STREAM and whether there is a circle."
  (let ((color nil) (circle nil))
    (labels ((visit (record)
               (typecase record
                 (climi::draw-rectangle-output-record
                  (when (member (displayed-output-record-ink record) (list +red+ +blue+))
                    (setf color (displayed-output-record-ink record))))
                 (climi::draw-ellipse-output-record (setf circle t))
                 (t (map-over-output-records #'visit record)))))
      (visit (stream-output-history stream)))
    (list color circle)))

(test ledger.accepting-values.drawing-follows
  "The body of a dialog runs again after each change, and once more if the caller wants that."
  (loop for (every-pass passes) in '((nil 1) (t 2))
        do (with-ledger-frame (frame 'ledger-drawing-frame :every-pass every-pass)
             (let ((stream (find-pane-named frame 'dialog)))
               (redisplay-frame-pane frame stream :force-p t)
               (is (equal (list +red+ t) (dialog-drawing stream)))
               (flet ((passes-of (function)
                        (let ((*drawing-passes* 0))
                          (funcall function)
                          *drawing-passes*))
                      (change (field value)
                        (climi::av-change-query (climi::find-av-query field stream) value)))
                 (is (= passes (passes-of (lambda () (change "Color" :blue)))))
                 (is (equal (list +blue+ t) (dialog-drawing stream)))
                 (is (= passes (passes-of (lambda () (change "Circle" nil)))))
                 (is (equal (list +blue+ nil) (dialog-drawing stream)))
                 (let ((button (climi::find-av-button "Nothing" stream)))
                   (is (= passes
                          (passes-of
                           (lambda ()
                             (climi::av-execute-action
                              stream (climi::av-command-button-action button)
                              (climi::av-command-button-resynchronize button))))))))))))

(defun display-ledger-defaults (frame stream)
  (declare (ignore frame))
  (accept '(float 0 100) :stream stream :prompt "Integer" :default 5)
  (accept 'integer :stream stream :prompt "Nothing" :default nil)
  (accept '(float 0 100) :stream stream :prompt "Upright" :default 5.0
                         :view '(climi::slider-view :orientation :vertical))
  (accept '(integer 0 100) :stream stream :prompt "Level" :default 5
                           :view '(climi::slider-view)))

(define-application-frame ledger-defaults-frame ()
  ()
  (:menu-bar nil)
  (:command-table (ledger-defaults-frame :inherit-from (climi::accept-values-pane)))
  (:panes (dialog climi::accept-values-pane
                  :display-function '(climi::accept-values-pane-displayer
                                      :displayer display-ledger-defaults)))
  (:layouts (default dialog)))

(test ledger.accepting-values.default-of-another-type
  "A dialog can end with a default that is not of the type. What the user gives is checked."
  (with-ledger-frame (frame 'ledger-defaults-frame)
    (let ((stream (find-pane-named frame 'dialog)))
      (redisplay-frame-pane frame stream :force-p t)
      (is (eq t (climi::av-verify stream)))
      (flet ((query (prompt) (climi::find-av-query prompt stream)))
        (climi::av-change-query (query "Integer") "no number")
        (is (null (climi::av-verify stream)))
        (climi::av-change-query (query "Integer") 7.0)
        (is (eq t (climi::av-verify stream)))
        (climi::av-change-query (query "Nothing") "no number")
        (is (null (climi::av-verify stream)))
        (climi::av-delete-query (query "Nothing"))
        (is (eq t (climi::av-verify stream)))))))

(define-application-frame ledger-empty-field-frame ()
  ((default :initarg :default :reader ledger-field-default))
  (:menu-bar nil)
  (:command-table (ledger-empty-field-frame :inherit-from (climi::accept-values-pane)))
  (:panes (dialog climi::accept-values-pane
                  :display-function '(climi::accept-values-pane-displayer
                                      :displayer display-ledger-empty-field)))
  (:layouts (default dialog)))

(defun display-ledger-empty-field (frame stream)
  (apply #'accept 'integer :stream stream :prompt "Number" (ledger-field-default frame)))

(test ledger.accepting-values.nothing-in-a-field
  "NIL as the default counts, as in Franz. Unlike there, a field without a default must be filled."
  (loop for (default endsp) in '(((:default nil) t) (() nil))
        do (with-ledger-frame (frame 'ledger-empty-field-frame :default default)
             (let ((stream (find-pane-named frame 'dialog)))
               (redisplay-frame-pane frame stream :force-p t)
               (is (eq endsp (climi::av-verify stream)))
               (climi::av-change-query (climi::find-av-query "Number" stream) 3)
               (is (eq t (climi::av-verify stream)))))))

(test ledger.accepting-values.orientation-of-a-slider
  (with-ledger-frame (frame 'ledger-defaults-frame)
    (let ((stream (find-pane-named frame 'dialog)))
      (redisplay-frame-pane frame stream :force-p t)
      (let ((orientations '()))
        (map-over-sheets (lambda (sheet)
                           (when (typep sheet 'slider)
                             (push (gadget-orientation sheet) orientations)))
                         stream)
        (is (equal '(:horizontal :horizontal :vertical) (sort orientations #'string<)))))))

(test ledger.accepting-values.cursor-of-the-stream
  "The cursor of the stream of a dialog can be set with the function of Franz."
  (with-ledger-frame (frame 'ledger-failing-dialog-frame)
    (let ((pane (find-pane-named frame 'pane)))
      (is (equal '(40 50)
                 (block displayed
                   (accepting-values (pane)
                     (stream-set-cursor-position pane 40 50)
                     (return-from displayed
                       (multiple-value-list (stream-cursor-position pane))))))))))

(test ledger.accepting-values.reason-of-a-refusal
  "A dialog that is refused names the field and says what is wrong, until the field is changed."
  (with-ledger-frame (frame 'ledger-empty-field-frame :default '())
    (let* ((stream (find-pane-named frame 'dialog))
           (climi::*accepting-values-stream* stream))
      (redisplay-frame-pane frame stream :force-p t)
      (flet ((query () (climi::find-av-query "Number" stream))
             (shown-p (text) (search text (pane-text stream))))
        (is (not (shown-p "missing")))
        (press-dialog-key 'climi::av-submit)
        (is (shown-p "Number: a value is missing"))
        (climi::av-change-query (query) 3)
        (is (not (shown-p "missing")))
        (press-dialog-key 'climi::av-submit)
        (is (not (shown-p "missing")))
        (climi::av-update-query (query) "seven" nil)
        (setf (climi::query-condition (query))
              (make-condition 'simple-error :format-control "~S is~%no number"
                                            :format-arguments '("seven")))
        (press-dialog-key 'climi::av-submit)
        (is (shown-p "Number: \"seven\" is no number"))))))

(defun display-ledger-tall-dialog (frame stream)
  (declare (ignore frame))
  (accept 'integer :stream stream :prompt "Number")
  (draw-rectangle* stream 0 100 50 900))

(define-application-frame ledger-tall-dialog-frame ()
  ()
  (:menu-bar nil)
  (:command-table (ledger-tall-dialog-frame :inherit-from (climi::accept-values-pane)))
  (:pane (scrolling (:width 200 :height 150)
           (make-pane 'climi::accept-values-pane
                      :name 'dialog
                      :display-function '(climi::accept-values-pane-displayer
                                          :displayer display-ledger-tall-dialog)))))

(test ledger.accepting-values.refused-field-in-view
  (with-ledger-frame (frame 'ledger-tall-dialog-frame)
    (let ((stream (find-pane-named frame 'dialog)))
      (redisplay-frame-pane frame stream :force-p t)
      (change-space-requirements stream :height 1000)
      (scroll-extent stream 0 600)
      (is (< 100 (bounding-rectangle-min-y (window-viewport stream))))
      (climi::scroll-to-query (climi::find-av-query "Number" stream))
      (is (> 100 (bounding-rectangle-min-y (window-viewport stream)))))))

(defun display-ledger-dialog-table (frame stream)
  (declare (ignore frame))
  (write-line "Fields" stream)
  (formatting-table (stream :x-spacing 28)
    (formatting-row (stream)
      (formatting-cell (stream) (write-string "First" stream))
      (formatting-cell (stream) (write-string "Second" stream)))
    (formatting-row (stream)
      (loop for name in '("First" "Second")
            do (formatting-cell (stream :align-y :top)
                 (accept '((completion (("Ada" "A") ("Lisp" "L")) :value-key cadr) :name-key car)
                         :stream stream :prompt nil :query-identifier name
                         :view '(climi::list-pane-view :visible-items 3))
                 (fresh-line stream)
                 (accept-values-command-button (stream :query-identifier (list name 'button)) "Go"
                   nil))))))

(define-application-frame ledger-dialog-table-frame ()
  ()
  (:menu-bar nil)
  (:command-table (ledger-dialog-table-frame :inherit-from (climi::accept-values-pane)))
  (:panes (dialog climi::accept-values-pane
                  :display-function '(climi::accept-values-pane-displayer
                                      :displayer display-ledger-dialog-table)))
  (:layouts (default dialog)))

(test ledger.accepting-values.selected-gadget-in-a-table
  "A field in a table that is displayed again by itself keeps its place."
  (with-ledger-frame (frame 'ledger-dialog-table-frame)
    (let ((stream (find-pane-named frame 'dialog)))
      (redisplay-frame-pane frame stream :force-p t)
      (labels ((query (name) (climi::find-av-query name stream))
               (gadget-place (name)
                 (multiple-value-list
                  (transform-position (sheet-transformation (climi::query-gadget (query name)))
                                      0 0)))
               (places () (mapcar #'gadget-place '("First" "Second"))))
        (let ((places (places)))
          (is (every (lambda (place) (< 0 (second place))) places))
          (dolist (name '("First" "Second" "First"))
            (climi::accept-values-resynchronize stream)
            (is (equal places (places)))
            (climi::av-select-query (query name))
            (is (equal places (places)))))))))
