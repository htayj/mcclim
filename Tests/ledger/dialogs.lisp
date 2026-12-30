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
        (is (shown-p "Number: \"seven\" is no number"))
        (climi::av-apply-stream (make-instance 'typed-text :text "7 x") (query))
        (press-dialog-key 'climi::av-submit)
        (is (not (shown-p "no number")))
        (is (shown-p "Number: "))
        (is (shown-p "\"x\""))))))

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

(define-application-frame ledger-dialog-table-frame ()
  ()
  (:menu-bar nil)
  (:panes (pane :application :width 700 :height 600 :scroll-bars nil))
  (:layouts (default pane)))

(defun accept-name (stream prompt)
  (accept '(completion ("Ada" "Lisp")) :stream stream :prompt prompt
                                       :view '(climi::list-pane-view :visible-items 3)))

(defun accept-in-table (stream)
  (formatting-table (stream :x-spacing 28)
    (formatting-row (stream)
      (formatting-cell (stream) (write-string "Beside" stream))
      (dolist (name '("First" "Second"))
        (formatting-cell (stream) (accept-name stream name))))))

(defun accept-in-layout (stream layout)
  "Two fields directly in the dialog, and two below them in LAYOUT."
  (dolist (name '("One" "A longer one"))
    (accept-name stream name)
    (fresh-line stream))
  (ecase layout
    (:table (accept-in-table stream))
    (:table-in-table
     (formatting-table (stream)
       (formatting-row (stream)
         (formatting-cell (stream) (write-string "Outside" stream))
         (formatting-cell (stream) (accept-in-table stream)))))
    (:item-list
     (formatting-item-list (stream :n-columns 2)
       (dolist (name '("First" "Second"))
         (formatting-cell (stream) (accept-name stream name)))))
    (:border
     (dolist (name '("First" "Second"))
       (surrounding-output-with-border (stream)
         (accept-name stream name))
       (fresh-line stream)))))

(defun call-in-dialog (function pane body &rest options)
  "Call FUNCTION with the dialog of BODY on PANE while it waits for input."
  (let ((results '()))
    (queue-event pane (make-instance 'climi::lambda-event
                                     :sheet pane
                                     :thunk (lambda ()
                                              (setf results
                                                    (multiple-value-list
                                                     (funcall function
                                                              climi::*accepting-values-stream*)))
                                              (invoke-restart 'climi::cancel))))
    (restart-case (apply #'climi::invoke-accepting-values pane body options)
      (abort () (values-list results)))))

(defun prompt-end (query)
  "The right edge of the text in the record of QUERY."
  (let ((end 0))
    (labels ((visit (record)
               (if (typep record 'climi::draw-text-output-record)
                   (setf end (max end (bounding-rectangle-max-x record)))
                   (map-over-output-records #'visit record))))
      (visit (climi::query-record query)))
    end))

(defun gadget-places (dialog names)
  (loop for name in names
        for gadget = (climi::query-gadget (climi::find-av-query name dialog))
        collect (multiple-value-list
                 (transform-position (sheet-transformation gadget) 0 0))))

(test ledger.accepting-values.aligned-fields-in-layouts
  "A field in a table, an item list or a border of the program has its prompt beside it, and keeps
its place when it is displayed again by itself. The fields directly in the dialog are aligned."
  (dolist (layout '(:table :table-in-table :item-list :border))
    (dolist (alignment '(nil t :left :right))
      (with-ledger-frame (frame 'ledger-dialog-table-frame)
        (let ((names '("One" "A longer one" "First" "Second")))
          (destructuring-bind (&optional prompts-end before after)
              (call-in-dialog
               (lambda (dialog)
                 (climi::accept-values-resynchronize dialog)
                 (let ((before (gadget-places dialog names))
                       (after '()))
                   (dolist (name (append names names))
                     (climi::av-select-query (climi::find-av-query name dialog))
                     (push (gadget-places dialog names) after))
                   (list (loop for name in names
                               collect (prompt-end (climi::find-av-query name dialog)))
                         before after)))
               (find-pane-named frame 'pane)
               (lambda (stream) (accept-in-layout stream layout))
               :align-prompts alignment)
            (is (= 8 (length after)))
            (is (every #'<= prompts-end (mapcar #'first before))
                "~S ~S: ~S ~S" layout alignment prompts-end before)
            (is (= 4 (length (remove-duplicates before :test #'equal)))
                "~S ~S: ~S" layout alignment before)
            (is (eq (null alignment)
                    (< (first (first before)) (first (second before))))
                "~S ~S: ~S" layout alignment before)
            (is (every (lambda (places) (equal before places)) after)
                "~S ~S: ~S became ~S" layout alignment before
                (find before after :test-not #'equal))))))))

(defparameter *kinds-of-gadgets*
  '((:text-field string climi::text-field-view "Ada Lovelace" "Lisp")
    (:text-editor string (climi::text-editor-view :nlines 3 :ncolumns 20) "Ada Lovelace" "Lisp")
    (:slider (integer 0 10) climi::slider-view 3 7)
    (:list-pane (completion ("Ada" "Lisp" "Cobol")) climi::list-pane-view "Ada" "Lisp")
    (:list-pane-of-some (subset-completion ("Ada" "Lisp" "Cobol")) climi::list-pane-view
     ("Ada") ("Lisp" "Cobol"))
    (:option-pane (completion ("Ada" "Lisp" "Cobol")) climi::option-pane-view "Ada" "Lisp")
    (:radio-box (completion ("Ada" "Lisp" "Cobol")) climi::radio-box-view "Ada" "Lisp")
    (:check-box (subset-completion ("Ada" "Lisp" "Cobol")) climi::check-box-view
     ("Ada") ("Lisp" "Cobol")))
  "A name, a type, a view, a value to start with and another value.")

(defun accept-kind (stream kind table-p)
  "A field of KIND called Kept, in a table of the program with TABLE-P, below one called Other."
  (destructuring-bind (type view value other-value) (rest kind)
    (declare (ignore other-value))
    (accept-name stream "Other")
    (fresh-line stream)
    (flet ((accept-kept ()
             (accept type :stream stream :prompt "Kept" :view view :default value)))
      (if table-p
          (formatting-table (stream :x-spacing 28)
            (formatting-row (stream)
              (formatting-cell (stream) (write-string "Beside" stream))
              (formatting-cell (stream) (accept-kept))))
          (accept-kept)))
    (fresh-line stream)))

(defun press-in-gadget (gadget key-name character &optional (modifiers 0))
  (handle-event gadget (make-instance 'key-press-event
                                      :sheet gadget :key-name key-name
                                      :key-character character :modifier-state modifiers)))

(defun gadget-state (gadget)
  "What the user has done to GADGET besides its value."
  (when (typep gadget 'climi::text-editing-gadget)
    (let ((cursor (climi::edit-cursor gadget)))
      (list (cluffer:line-number (cluffer:line cursor))
            (cluffer:cursor-position cursor)
            (climi::gadget-current-selection gadget)))))

(defun select-in-gadget (gadget)
  "Select the second and the third letter of a text gadget."
  (when (typep gadget 'climi::text-editing-gadget)
    (press-in-gadget gadget :home nil +control-key+)
    (press-in-gadget gadget :right nil)
    (press-in-gadget gadget :space #\space +control-key+)
    (press-in-gadget gadget :right nil)
    (press-in-gadget gadget :right nil)))

(defun check-kinds-of-gadgets (check)
  "Call CHECK with the dialog, its gadget and the kind, and a text that says which."
  (dolist (kind *kinds-of-gadgets*)
    (dolist (table-p '(nil t))
      (dolist (alignment '(nil t))
        (with-ledger-frame (frame 'ledger-dialog-table-frame)
          (let ((checked-p nil)
                ;; It writes a dot for each check, here into the pane of the dialog.
                (fiveam:*test-dribble* (make-broadcast-stream)))
            (call-in-dialog
             (lambda (dialog)
               (climi::accept-values-resynchronize dialog)
               (funcall check dialog (climi::query-gadget (climi::find-av-query "Kept" dialog))
                        kind (format nil "~S~:[~; in a table~]~:[~;, aligned~]"
                                     (first kind) table-p alignment))
               (setf checked-p t))
             (find-pane-named frame 'pane)
             (lambda (stream) (accept-kind stream kind table-p))
             :align-prompts alignment)
            (is-true checked-p)))))))

(defvar *gadgets-taken-off* :unwatched
  "The gadgets that were taken off their pane, when bound to a list. They lose the keyboard.")

(defmethod note-sheet-degrafted :before ((sheet basic-gadget))
  (when (listp *gadgets-taken-off*)
    (push sheet *gadgets-taken-off*)))

(defun shown-gadget-place (dialog)
  (let ((stream (encapsulating-stream-stream dialog)))
    (finish-output stream)
    (handle-queued-events stream))
  (first (gadget-places dialog '("Kept"))))

(test ledger.accepting-values.gadget-kept-when-another-changes
  "After a change of another field a gadget is the same object, in its place, with its value, its
cursor and its selection. It was never taken off its pane, which would take the keyboard from it."
  (check-kinds-of-gadgets
   (lambda (dialog gadget kind where)
     (declare (ignore kind))
     (select-in-gadget gadget)
     (let ((*gadgets-taken-off* '())
           (place (shown-gadget-place dialog))
           (value (gadget-value gadget))
           (state (gadget-state gadget)))
       (when state
         (is (equal '(0 3 "da") state) "~A: ~S" where state))
       (dolist (name '("Lisp" "Ada"))
         (climi::av-change-query (climi::find-av-query "Other" dialog) name)
         (is (eq gadget (climi::query-gadget (climi::find-av-query "Kept" dialog)))
             "~A was made again" where)
         (is (sheet-grafted-p gadget) "~A is gone" where)
         (is (equal place (shown-gadget-place dialog))
             "~A moved from ~S to ~S" where place (shown-gadget-place dialog))
         (is (equal value (gadget-value gadget)) "~A has another value" where)
         (is (equal state (gadget-state gadget))
             "~A: ~S became ~S" where state (gadget-state gadget))
         (is (not (member gadget *gadgets-taken-off*)) "~A was taken off its pane" where))))))

(test ledger.accepting-values.gadget-kept-when-it-changes
  "A gadget that is used stays the same object at its place. Letters go in where the cursor is."
  (check-kinds-of-gadgets
   (lambda (dialog gadget kind where)
     (let ((*gadgets-taken-off* '())
           (place (shown-gadget-place dialog))
           (query (climi::find-av-query "Kept" dialog)))
       (cond ((gadget-state gadget)
              (press-in-gadget gadget :home nil +control-key+)
              (press-in-gadget gadget :right nil)
              (press-in-gadget gadget :x #\x)
              (press-in-gadget gadget :y #\y)
              (is (equal "Axyda Lovelace" (climi::query-current-value query))
                  "~A: ~S" where (climi::query-current-value query))
              (is (equal '(0 3 nil) (gadget-state gadget))
                  "~A: ~S" where (gadget-state gadget)))
             (t
              (climi::av-change-query query (fifth kind))
              (is (equal (fifth kind) (climi::query-current-value query)) "~A" where)))
       (is (eq gadget (climi::query-gadget (climi::find-av-query "Kept" dialog)))
           "~A was made again" where)
       (is (not (member gadget *gadgets-taken-off*)) "~A was taken off its pane" where)
       (is (equal place (shown-gadget-place dialog))
           "~A moved from ~S to ~S" where place (shown-gadget-place dialog))))))

(defvar *states-of-accept* '())

(defun state-of-accept ()
  "What the questions of a dialog must not take over from an ACCEPT around it."
  (list climi::*recursive-accept-1-p* climi::*accept-help* climi::*active-type-history*
        (funcall climi::*default-for-empty-input* nil) *delimiter-gestures*
        (plusp climi::*rescan-loop-start-position*)))

(defun display-states-of-accept (frame stream)
  (declare (ignore frame))
  (push (state-of-accept) *states-of-accept*)
  (accept 'integer :stream stream :prompt "Graph type" :default 1)
  (fresh-line stream)
  (accept 'string :stream stream :prompt "Title" :default "One two")
  (accept-values-command-button (stream) "Button"
    (push (state-of-accept) *states-of-accept*)))

(define-application-frame ledger-state-frame ()
  ()
  (:menu-bar nil)
  (:command-table (ledger-state-frame :inherit-from (climi::accept-values-pane)))
  (:panes (dialog climi::accept-values-pane
                  :display-function '(climi::accept-values-pane-displayer
                                      :displayer display-states-of-accept)))
  (:layouts (default dialog)))

(defun texts-of-record (record)
  (let ((texts '()))
    (labels ((visit (record)
               (if (typep record 'text-displayed-output-record)
                   (push (text-displayed-output-record-string record) texts)
                   (map-over-output-records #'visit record))))
      (visit record))
    (nreverse texts)))

(test ledger.accept-values-pane.asks-for-itself
  "The questions of a dialog pane do not depend on an ACCEPT that waits while they are displayed or
answered. It reads the next command of the frame."
  (with-ledger-frame (frame 'ledger-state-frame)
    (let* ((*states-of-accept* '())
           (pane (find-pane-named frame 'dialog))
           (history (stream-output-history pane)))
      (redisplay-frame-pane frame pane :force-p t)
      (let ((texts (texts-of-record history)))
        (is (find "Graph type" texts :test #'search) "~S" texts)
        (let ((climi::*recursive-accept-p* t) (climi::*recursive-accept-1-p* t)
              (climi::*accept-help* (list "help")) (climi::*active-type-history* t)
              (climi::*default-for-empty-input* (constantly t))
              (climi::*rescan-loop-start-position* 6)
              (*activation-gestures* '(:newline)) (*delimiter-gestures* '(#\Space)))
          (loop for (how . function) in
                (list (cons :forced (lambda () (redisplay-frame-pane frame pane :force-p t)))
                      (cons :plain (lambda () (redisplay-frame-pane frame pane)))
                      (cons :resynchronized (lambda () (climi::accept-values-resynchronize pane)))
                      (cons :selected (lambda ()
                                        (climi::av-select-query
                                         (climi::find-av-query "Title" pane))))
                      (cons :changed (lambda ()
                                       (climi::av-change-query
                                        (climi::find-av-query "Graph type" pane) 1)))
                      (cons :button (lambda ()
                                      (climi::av-execute-action
                                       pane (lambda ()
                                              (push (state-of-accept) *states-of-accept*))
                                       t))))
                do (funcall function)
                   (is (equal texts (texts-of-record history))
                       "~S: ~S, not ~S" how (texts-of-record history) texts)))
        (is (every (lambda (state) (every #'null state)) *states-of-accept*)
            "~S" (remove-duplicates *states-of-accept* :test #'equal))))))

(test ledger.accept-values-pane.leaves-the-reader-alone
  "A question that is not being edited has nothing to finish. The signal for that would end the line
that the user types to the frame."
  (with-ledger-frame (frame 'ledger-state-frame)
    (let ((pane (find-pane-named frame 'dialog)) (signals '()))
      (redisplay-frame-pane frame pane :force-p t)
      (flet ((note-signal (condition) (push (type-of condition) signals)))
        (handler-bind ((accelerator-gesture #'note-signal) (abort-gesture #'note-signal)
                       (climi::editor-gesture #'note-signal))
          (climi::av-select-query (climi::find-av-query "Title" pane))
          (climi::av-select-query (climi::find-av-query "Graph type" pane))
          (climi::av-change-query (climi::find-av-query "Title" pane) "Three")
          (climi::av-delete-query (climi::find-av-query "Graph type" pane))
          (climi::av-execute-action
           pane (lambda () (climi::av-change-query (climi::find-av-query "Title" pane) "Four")) t)
          (climi::accept-values-resynchronize pane)))
      (is (null signals) "~S" signals)
      (is (equal "Four" (climi::query-current-value (climi::find-av-query "Title" pane)))))))

(define-application-frame ledger-reader-frame ()
  ()
  (:menu-bar nil)
  (:panes (interactor :interactor))
  (:layouts (default interactor)))

(test ledger.read-command.beside-another-editor
  "The reader of a command name goes on when a gesture ends the line of another editor meanwhile, such
as a field of a dialog pane."
  (dolist (gesture '(#\Newline #\Space #\Tab))
    (with-ledger-frame (frame 'ledger-reader-frame)
      (let ((pane (find-pane-named frame 'interactor)))
        (flet ((run-in-reader (function)
                 (queue-event pane (make-instance 'climi::lambda-event
                                                  :sheet pane :thunk function))))
          (run-in-reader (lambda ()
                           (let ((climi::*input-editing-stream* pane)
                                 (climi::*default-for-empty-input* (constantly nil)))
                             (with-activation-gestures (#\Newline)
                               (climi::signal-editor-gesture gesture)))))
          (run-in-reader (lambda () (throw 'reader :reading)))
          (is (eq :reading
                  (catch 'reader
                    (handler-case (read-command (frame-command-table frame) :stream pane)
                      (error (condition) condition))))
              "~S" gesture))))))

(defun prompt-inks (query)
  "The inks of the texts in the record of QUERY."
  (let ((inks '()))
    (labels ((visit (record)
               (if (typep record 'climi::draw-text-output-record)
                   (pushnew (climi::graphics-state-ink record) inks)
                   (map-over-output-records #'visit record))))
      (visit (climi::query-record query)))
    inks))

(test ledger.accepting-values.field-left-by-a-command
  "A field that a command of the program leaves by a jump does not look open any more."
  (with-ledger-frame (frame 'ledger-dialog-table-frame)
    (let ((pane (find-pane-named frame 'pane)))
      (destructuring-bind (&optional open closed)
          (call-in-dialog
           (lambda (dialog)
             (let ((query (climi::find-av-query "Number" dialog))
                   (open nil))
               (catch 'command
                 (queue-event pane (make-instance 'climi::lambda-event
                                                  :sheet pane
                                                  :thunk (lambda ()
                                                           (setf open (prompt-inks query))
                                                           (throw 'command nil))))
                 (climi::av-invoke-query query))
               (handle-queued-events pane)
               (list open (prompt-inks query))))
           pane
           (lambda (stream)
             (accept 'integer :stream stream :prompt "Number" :default 1)))
        (is (member +dark-green+ open) "~S" open)
        (is (not (member +dark-green+ closed)) "~S" closed)))))

(test ledger.accepting-values.dialog-ends-in-a-field
  "A dialog that ends while its field is open leaves nothing, also when its pane reads on."
  (with-ledger-frame (frame 'ledger-dialog-table-frame)
    (let ((pane (find-pane-named frame 'pane)) (query nil))
      (call-in-dialog
       (lambda (dialog)
         (setf query (climi::find-av-query "Number" dialog))
         (queue-event pane (make-instance 'climi::lambda-event
                                          :sheet pane
                                          :thunk (lambda () (invoke-restart 'climi::cancel))))
         (climi::av-invoke-query query))
       pane
       (lambda (stream) (accept 'integer :stream stream :prompt "Number" :default 1)))
      (is (not (null query)))
      (is (not (null (event-listen pane))) "The field has not asked for its redisplay")
      (handle-queued-events pane)
      (is (zerop (output-record-count (stream-output-history pane)))))))

(test ledger.text-gadget.gone-after-a-key
  "A text gadget may be gone after its callback."
  (dolist (class '(text-field text-editor))
    (with-ledger-frame (frame 'ledger-dialog-table-frame)
      (let* ((pane (find-pane-named frame 'pane))
             (gadget (with-look-and-feel-realization ((frame-manager frame) frame)
                       (make-pane class :value "ab"
                                        :value-changed-callback
                                        (lambda (gadget value)
                                          (declare (ignore value))
                                          (sheet-disown-child (sheet-parent gadget) gadget))))))
        (with-output-as-gadget (pane) gadget)
        (is (sheet-grafted-p gadget))
        (press-in-gadget gadget :x #\x)
        (is (not (sheet-grafted-p gadget)))
        (is (equal "abx" (gadget-value gadget)))))))

;;; Choices that the program draws

(defun draw-choice (name stream)
  (draw-rectangle* stream 0 0 (if (equal name "Lisp") 60 40) 30 :ink +red+))

(defun call-with-choices (function type view)
  "Call FUNCTION with the buttons of a radio box or a check box of TYPE in a dialog."
  (with-ledger-frame (frame 'ledger-dialog-table-frame)
    (let ((fiveam:*test-dribble* (make-broadcast-stream)))
      (call-in-dialog
       (lambda (dialog)
         (climi::accept-values-resynchronize dialog)
         (funcall function (climi::box-buttons
                            (climi::query-gadget (climi::find-av-query "Kept" dialog)))))
       (find-pane-named frame 'pane)
       (lambda (stream) (accept type :stream stream :prompt "Kept" :view view))))))

(defparameter *boxes-of-choices*
  '((completion climi::radio-box-view) (subset-completion climi::check-box-view)))

(test ledger.accepting-values.choices-of-a-printer
  "The buttons of a radio box and of a check box show what the :PRINTER of the type draws."
  (loop for (type view) in *boxes-of-choices*
        for drawn = (call-with-choices
                     (lambda (buttons)
                       (loop for button in buttons
                             for (width height) = (multiple-value-list
                                                   (climi::label-picture-size
                                                    (gadget-label button)))
                             collect (list (gadget-id button) width height)))
                     `((,type ("Ada" "Lisp")) :printer draw-choice) (list view))
        do (is (equal '(("Ada" 40 30) ("Lisp" 60 30))
                      (loop for (id width height) in drawn
                            collect (list id (and width (round width))
                                          (and height (round height)))))
               "~S: ~S" type drawn)))

(test ledger.accepting-values.choices-without-a-printer
  "Without a :PRINTER the names stay the labels of the buttons."
  (loop for (type view) in *boxes-of-choices*
        do (is (equal '("Ada" "Lisp")
                      (call-with-choices (lambda (buttons) (mapcar #'gadget-label buttons))
                                         `(,type ("Ada" "Lisp")) (list view))))))

(defun places-of-choices (names options)
  "For each kind of box the places of its buttons, in the order of NAMES."
  (loop for (type view) in *boxes-of-choices*
        collect (ignore-errors
                 (call-with-choices
                  (lambda (buttons)
                    (loop for button in buttons
                          for region = (transform-region (sheet-transformation button)
                                                         (sheet-region button))
                          collect (mapcar #'round (multiple-value-list
                                                   (bounding-rectangle* region)))))
                  `(,type ,names) (list* view options)))))

(test ledger.accepting-values.choices-in-rows-and-columns
  "The boxes take :ROWS, :COLUMNS and :SPACING from their view. The choices fill row after row."
  (loop with names = '("Ada" "Lisp" "C" "Cobol" "Forth")
        for (options columns) in '(((:columns 2) 2) ((:rows 2) 3) ((:rows 9 :columns 2) 2)
                                   ((:rows 1 :columns 3) 3) ((:columns 9) 5) ((:rows 9) 1)
                                   ((:columns 2 :spacing 7) 2) ((:columns 1 :spacing 7) 1))
        do (loop with gap = (getf options :spacing 0)
                 for places in (places-of-choices names options)
                 for rows = (loop for rest = places then (nthcdr columns rest)
                                  while rest
                                  collect (subseq rest 0 (min columns (length rest))))
                 do (is (= 5 (length places)) "~S: ~S" options places)
                    (is (every (lambda (row)
                                 (loop for (left right) on row
                                       always (or (null right)
                                                  (and (= (second left) (second right))
                                                       (= (+ gap (third left)) (first right))))))
                               rows)
                        "~S: ~S" options places)
                    (is (loop for (upper lower) on rows
                              always (every (lambda (above below)
                                              (and (= (first above) (first below))
                                                   (= (+ gap (fourth above)) (second below))))
                                            upper lower))
                        "~S: ~S" options places))))

(defun width-of-field (options)
  (call-with-pane-of-choices
   (lambda (gadget)
     (list (space-requirement-width (compose-space gadget))
           (text-style-width (medium-text-style gadget) gadget)))
   'string (list* 'climi::text-field-view options)))

(test ledger.accepting-values.width-of-a-text-field
  "The :WIDTH of a TEXT-FIELD-VIEW can be a number of characters, also a small one."
  (dolist (count '(4 40))
    (destructuring-bind (width character) (width-of-field `(:width (,count :character)))
      (is (= width (* count character)) "~D: ~S of ~S" count width character)))
  (is (= 60 (first (width-of-field '(:width 60)))))
  (is (<= 200 (first (width-of-field '())))))

(test ledger.accepting-values.slider-without-its-value
  "The :SHOW-VALUE-P of a SLIDER-VIEW counts. Without one the value is shown."
  (dolist (type '((integer 0 10) (real 0 10)))
    (flet ((shown-p (&rest options)
             (and (call-with-pane-of-choices #'climi::gadget-show-value-p
                                             type (list* 'climi::slider-view options))
                  t)))
      (is (equal '(t nil t) (list (shown-p) (shown-p :show-value-p nil) (shown-p :show-value-p t)))
          "~S" type))))

(test ledger.gadget-views-keep-every-option
  "A gadget view takes each option for its gadget. Which ones there are is known only to the gadget
that the frame manager chooses."
  (dolist (view '(climi::toggle-button-view climi::push-button-view climi::radio-box-view
                  climi::check-box-view climi::slider-view climi::text-field-view
                  climi::text-editor-view climi::list-pane-view climi::option-pane-view))
    (is (equal '(:of-a-backend 1)
               (ignore-errors
                (climi::view-gadget-initargs (make-instance view :of-a-backend 1))))
        "~S" view)))

(defparameter *panes-of-choices*
  '((completion climi::option-pane-view) (completion climi::list-pane-view)
    (subset-completion climi::list-pane-view)))

(defun call-with-pane-of-choices (function type view)
  "Call FUNCTION with the option pane or the list pane of TYPE in a dialog."
  (with-ledger-frame (frame 'ledger-dialog-table-frame)
    (let ((fiveam:*test-dribble* (make-broadcast-stream))
          (pane (find-pane-named frame 'pane)))
      (call-in-dialog
       (lambda (dialog)
         (climi::accept-values-resynchronize dialog)
         (let ((gadget (climi::query-gadget (climi::find-av-query "Kept" dialog))))
           (dispatch-repaint gadget +everywhere+)
           (handle-queued-events pane)
           (funcall function gadget)))
       pane
       (lambda (stream) (accept type :stream stream :prompt "Kept" :view view))))))

(defvar *choices-drawn* 0)

(defun draw-counted-choice (name stream)
  (incf *choices-drawn*)
  (draw-choice name stream))

(test ledger.accepting-values.printer-runs-once-for-each-choice
  "The drawings of the choices are kept when another field changes and when the dialog is displayed
again."
  (loop for (type view) in (append *boxes-of-choices* *panes-of-choices*)
        for *choices-drawn* = 0
        do (with-ledger-frame (frame 'ledger-dialog-table-frame)
             (call-in-dialog
              (lambda (dialog)
                (is (= 3 *choices-drawn*) "~S ~S: ~D" type view *choices-drawn*)
                (climi::av-change-query (climi::find-av-query "Other" dialog) "Lisp")
                (climi::accept-values-resynchronize dialog)
                (is (= 3 *choices-drawn*) "~S ~S: ~D" type view *choices-drawn*))
              (find-pane-named frame 'pane)
              (lambda (stream)
                (accept 'string :stream stream :prompt "Other" :default "Ada")
                (accept `((,type ,(list "Ada" "Lisp" "Cobol")) :printer draw-counted-choice)
                        :stream stream :prompt "Kept" :view (list view)))))))

(defun name-of-choice (gadget)
  (funcall (climi::list-pane-name-key gadget) (elt (climi::list-pane-items gadget) 1)))

(test ledger.accepting-values.panes-with-a-printer
  "An option pane and a list pane have the room that the :PRINTER needs for its choices."
  (loop for (type view) in *panes-of-choices*
        for (name width height) = (call-with-pane-of-choices
                                   (lambda (gadget)
                                     (let ((space (compose-space gadget)))
                                       (list (multiple-value-list
                                              (climi::label-picture-size (name-of-choice gadget)))
                                             (space-requirement-width space)
                                             (space-requirement-height space))))
                                   `((,type ("Ada" "Lisp")) :printer draw-choice) (list view))
        do (is (equal '(60 30) (mapcar (lambda (size) (and size (round size))) name))
               "~S: ~S" view name)
           (is (<= 60 width) "~S: ~S" view width)
           (is (<= (if (eq view 'climi::list-pane-view) 60 30) height) "~S: ~S" view height)))

(test ledger.accepting-values.panes-with-names-that-are-no-strings
  "Choices whose names are numbers or symbols are shown as they are printed."
  (loop for (type view) in *panes-of-choices*
        do (dolist (choices '((1 22 3) (:solid :dashed)))
             (let ((width (ignore-errors
                           (call-with-pane-of-choices
                            (lambda (gadget) (space-requirement-width (compose-space gadget)))
                            `((,type ,choices) :name-key identity) (list view)))))
               (is (integerp (and width (round width))) "~S ~S: ~S" view choices width)))))

(test ledger.accepting-values.choices-with-the-options-of-their-view
  "The buttons have the :BACKGROUND, :FOREGROUND and :TEXT-STYLE of the view of their box."
  (loop with style = (make-text-style :sans-serif :italic :huge)
        for (type view) in *boxes-of-choices*
        for options = (call-with-choices
                       (lambda (buttons)
                         (loop for button in buttons
                               collect (list (pane-background button) (pane-foreground button)
                                             (pane-text-style button))))
                       `(,type ("Ada" "Lisp"))
                       `(,view :background ,+red+ :foreground ,+blue+ :text-style ,style))
        do (is (= 2 (length options)))
           (loop for (background foreground text-style) in options
                 do (is (eq +red+ background) "~S: ~S" type background)
                    (is (eq +blue+ foreground) "~S: ~S" type foreground)
                    (is (equal '(:italic :huge)
                               (rest (multiple-value-list (text-style-components text-style))))
                        "~S: ~S" type text-style))))

(test ledger.toggle-button.room-for-its-indicator
  "A button is as high as its indicator, also when its label is a lower picture. Here a line of text
is 2 high."
  (with-ledger-frame (frame 'ledger-dialog-table-frame)
    (with-look-and-feel-realization ((frame-manager frame) frame)
      (flet ((height (label)
               (let ((button (make-pane 'toggle-button :label label)))
                 (sheet-adopt-child (find-pane-named frame 'pane) button)
                 (space-requirement-height (compose-space button)))))
        (is (= (height "Ada")
               (height (make-pattern (make-array '(1 40) :initial-element 0) (list +red+)))))))))

(test ledger.label-of-an-output-record
  "A record as a label is drawn with its upper left corner at the given place."
  (let ((image (with-output-to-drawing-stream (stream :raster :pattern :width 100 :height 100)
                 (draw-rectangle* stream 0 0 100 100 :ink +white+)
                 (climi::draw-label-picture stream
                                            (with-output-to-output-record (stream)
                                              (draw-rectangle* stream 7 9 27 19 :ink +red+))
                                            50 60))))
    (loop for (x y red-p) in '((52 62 t) (68 68 t) (45 62 nil) (52 55 nil) (72 62 nil) (52 72 nil))
          do (is (eq red-p (and (equalp (multiple-value-list (color-rgb +red+))
                                        (mapcar (lambda (part) (rational part))
                                                (multiple-value-list
                                                 (color-rgb (climi::design-ink image x y)))))
                                t))
                 "~D ~D" x y))))

(defun call-with-text-fields (function type default &rest accept-args)
  "Call FUNCTION with a dialog that asks for a name Other and for TYPE in a text field Kept."
  (with-ledger-frame (frame 'ledger-dialog-table-frame)
    (let ((fiveam:*test-dribble* (make-broadcast-stream)))
      (call-in-dialog
       (lambda (dialog)
         (climi::accept-values-resynchronize dialog)
         (funcall function dialog (climi::find-av-query "Kept" dialog)))
       (find-pane-named frame 'pane)
       (lambda (stream)
         (accept-name stream "Other")
         (fresh-line stream)
         (apply #'accept type :stream stream :prompt "Kept" :view 'climi::text-field-view
                              (append accept-args (list :default default))))))))

(defun type-in-gadget (gadget text)
  "Replace the text of GADGET by TEXT with keys."
  (press-in-gadget gadget :end nil)
  (loop repeat (length (gadget-value gadget))
        do (press-in-gadget gadget :backspace #\Backspace))
  (loop for character across text
        do (press-in-gadget gadget (intern (string-upcase character) "KEYWORD") character)))

(defun leave-gadget (gadget)
  (climi::call-focus-callback gadget (gadget-client gadget) (gadget-id gadget) nil))

(defun finish-gadget (gadget)
  (press-in-gadget gadget :return #\Newline))

(test ledger.accepting-values.text-field-of-any-type
  "A text field shows the default as its type prints it. Its text is read when the user leaves the
field or finishes it, and not before."
  (loop for (type default shown text value) in
        '((integer 12 "12" "0345" 345)
          ((integer 0 10) 3 "3" "7" 7)
          (real 1/2 "1/2" "3/4" 3/4)
          ((member :red :blue :green) :red "Red" "blue" :blue)
          ((completion ("Ada" "Lisp")) "Ada" "Ada" "lisp" "Lisp")
          ((sequence integer) (1 2) "1, 2" "3,4" (3 4))
          (pathname #p"/a/b.c" "/a/b.c" "/d/e.f" #p"/d/e.f"))
        do (dolist (end '(leave-gadget finish-gadget))
             (call-with-text-fields
              (lambda (dialog query)
                (declare (ignore dialog))
                (let ((gadget (climi::query-gadget query)))
                  (is (typep gadget 'text-field) "~S has no text field" type)
                  (when (typep gadget 'text-field)
                    (is (equal shown (gadget-value gadget)) "~S: ~S" type (gadget-value gadget))
                    (type-in-gadget gadget text)
                    (is (equal text (gadget-value gadget)) "~S: ~S" type (gadget-value gadget))
                    (is (equal default (climi::query-current-value query))
                        "~S was read too early" type)
                    (funcall end gadget)
                    (is (equal value (climi::query-current-value query))
                        "~S ~S: ~S" type end (climi::query-current-value query))
                    (is-true (climi::av-query-ok-p query) "~S ~S" type end)
                    (is (eq gadget (climi::query-gadget query)) "~S was made again" type))))
              type default))))

(test ledger.accepting-values.wrong-text-in-a-text-field
  "Text that is not of the type stays in the field. The dialog cannot end with it, but another field
can be used, and the field can be mended or reset."
  (call-with-text-fields
   (lambda (dialog query)
     (let ((gadget (climi::query-gadget query)))
       (is-true (typep gadget 'text-field))
       (when (typep gadget 'text-field)
         (type-in-gadget gadget "x")
         (leave-gadget gadget)
         (is (equal "x" (gadget-value gadget)))
         (is (not (climi::av-query-ok-p query)))
         (is (typep (climi::query-condition query) 'error))
         (climi::av-change-query (climi::find-av-query "Other" dialog) "Lisp")
         (is (equal "x" (gadget-value gadget)))
         (is (eq gadget (climi::query-gadget query)))
         (is (not (climi::av-verify dialog)))
         (type-in-gadget gadget "7")
         (is-true (climi::av-verify dialog))
         (is (eql 7 (climi::query-current-value query)))
         (type-in-gadget gadget "y")
         (climi::av-cancel dialog)
         (is (eql 3 (climi::query-current-value query)))
         (is (equal "3" (gadget-value gadget))))))
   '(integer 0 10) 3))

(test ledger.accepting-values.unread-text-of-a-text-field
  "Text that nobody has read yet is not lost when something else in the dialog is used."
  (loop for (name use) in
        `((:change ,(lambda (dialog)
                      (climi::av-change-query (climi::find-av-query "Other" dialog) "Lisp")))
          (:select ,(lambda (dialog)
                      (dolist (name '("Kept" "Other"))
                        (climi::av-select-query (climi::find-av-query name dialog)))
                      (climi::av-verify dialog)))
          (:button ,(lambda (dialog)
                      (climi::av-execute-action dialog (lambda () (climi::av-verify dialog)) t))))
        do (call-with-text-fields
            (lambda (dialog query)
              (let ((gadget (climi::query-gadget query)))
                (is-true (typep gadget 'text-field))
                (when (typep gadget 'text-field)
                  (type-in-gadget gadget "78")
                  (funcall use dialog)
                  (is (eql 78 (climi::query-current-value query))
                      "~S: ~S" name (climi::query-current-value query))
                  (is (equal "78" (gadget-value gadget)) "~S: ~S" name (gadget-value gadget)))))
            'integer 3)))

(define-presentation-type ledger-unreadable ())

(define-presentation-method present (object (type ledger-unreadable) stream view &key acceptably)
  (declare (ignore view object))
  (when acceptably
    (error "It has no text"))
  (write-string "thing" stream))

(define-presentation-method presentation-typep (object (type ledger-unreadable))
  (eq object :thing))

(test ledger.accepting-values.input-line-where-no-text-field-fits
  "A value that has no text to be read, or a text of several lines, has the plain input line."
  (loop with two-lines = (format nil "a~%b")
        for (type default) in `((ledger-unreadable :thing)
                                ((completion (,two-lines)) ,two-lines))
        do (call-with-text-fields
            (lambda (dialog query)
              (declare (ignore dialog))
              (is (null (climi::query-gadget query)) "~S" type)
              (is-true (climi::av-query-prompt query) "~S" type))
            type default)))

(defun display-tall-options (frame stream)
  (declare (ignore frame))
  (dotimes (number 30)
    (accept 'integer :stream stream :prompt (format nil "Number ~D" number) :default number)
    (terpri stream)))

(defun display-two-options (frame stream)
  (declare (ignore frame))
  (dolist (name '("First" "Second"))
    (accept 'integer :stream stream :prompt name :default 1)
    (terpri stream)))

(define-application-frame ledger-options-frame ()
  ()
  (:menu-bar nil)
  (:command-table (ledger-options-frame :inherit-from (climi::accept-values-pane)))
  (:panes (usual :accept-values
                 :display-function '(climi::accept-values-pane-displayer
                                     :displayer display-tall-options))
          (labelled :accept-values :label "Options" :scroll-bars :both
                    :width :compute :height :compute
                    :display-function '(climi::accept-values-pane-displayer
                                        :displayer display-tall-options))
          (bare :accept-values :scroll-bars nil
                :width :compute :height :compute :max-width :compute :max-height :compute
                :display-function '(climi::accept-values-pane-displayer
                                    :displayer display-two-options))
          (graph :application)
          (command :interactor :height '(5 :line)))
  (:geometry :width 400 :height 300)
  (:layouts (usual (vertically () usual command))
            (labelled (vertically () labelled command))
            (bare (vertically () (+fill+ graph)
                    (horizontally () (+fill+ command) bare)))))

(defun wrapping-of-pane (pane)
  "The scroll bars around PANE, and the text of the label around it."
  (let ((scroller (climi::pane-scroller pane))
        (label (loop for sheet = (sheet-parent pane) then (sheet-parent sheet)
                     while (typep sheet 'pane)
                     when (typep sheet 'label-pane)
                       return (climi::label-pane-label sheet))))
    (list (and scroller (climi::scroller-pane-scroll-bar scroller)) label)))

(defun shown-size (pane frame)
  "The size of the part of PANE, or of its viewport, that is within the window of FRAME."
  (let ((top (frame-top-level-sheet frame))
        (sheet (or (climi::pane-viewport pane) pane)))
    (multiple-value-list
     (bounding-rectangle-size
      (region-intersection (transform-region (climi::sheet-delta-transformation sheet top)
                                             (sheet-region sheet))
                           (sheet-region top))))))

(test ledger.accept-values-pane.wrapping
  "A pane of the type :ACCEPT-VALUES has a vertical scroll bar unless the program says otherwise, and
it takes a label. No pane beside a large one leaves the window, and a large one shows its beginning."
  (loop for (layout wrapping) in '((usual (:vertical nil)) (labelled (:both "Options"))
                                   (bare (nil nil)))
        do (with-ledger-frame (frame 'ledger-options-frame)
             (setf (frame-current-layout frame) layout)
             (let ((pane (find-pane-named frame layout))
                   (command (find-pane-named frame 'command)))
               (is (equal wrapping (wrapping-of-pane pane)) "~S: ~S" layout (wrapping-of-pane pane))
               (is (zerop (bounding-rectangle-min-y (climi::pane-viewport-region pane)))
                   "~S begins at ~S" layout (climi::pane-viewport-region pane))
               (dolist (each (list pane command))
                 (is (every (lambda (length) (< 30 length)) (shown-size each frame))
                     "~S: of ~S are ~S in the window" layout (pane-name each)
                     (shown-size each frame)))))))

(defun display-browser-options (frame stream)
  (declare (ignore frame))
  (accept '(member :function :class :package :filesystem :lisp-object)
          :stream stream :prompt "Browser type" :default :function
          :view 'climi::radio-box-view)
  (accept '(member :callers :callees) :stream stream :prompt "Subtype" :default :callers
                                      :view 'climi::radio-box-view)
  (accept 'string :stream stream :prompt "Name" :default "one" :view 'climi::text-field-view))

(defmacro define-frame-with-aligned-options (name alignment)
  `(define-application-frame ,name ()
     ()
     (:menu-bar nil)
     (:command-table (,name :inherit-from (climi::accept-values-pane)))
     (:panes (graph :application)
             (options :accept-values :scroll-bars nil
                                     :width :compute :height :compute
                                     :max-width :compute :max-height :compute
                                     :display-function
                                     '(climi::accept-values-pane-displayer
                                       :align-prompts ,alignment
                                       :displayer display-browser-options))
             (command :interactor :height '(5 :line)))
     (:geometry :width 900 :height 400)
     (:layouts (default (vertically () (+fill+ graph)
                          (horizontally () (+fill+ command) options))))))

(define-frame-with-aligned-options ledger-options-in-line nil)
(define-frame-with-aligned-options ledger-options-aligned t)
(define-frame-with-aligned-options ledger-options-at-left :left)
(define-frame-with-aligned-options ledger-options-at-right :right)

(test ledger.accept-values-pane.aligned-prompts
  "The questions of a dialog pane with :ALIGN-PROMPTS are the rows of a table. They keep their places
when the dialog or one of them is displayed again, and a pane beside them keeps its space."
  (loop with names = '("Browser type" "Subtype" "Name")
        for (name alignment) in '((ledger-options-in-line nil) (ledger-options-aligned :right)
                                  (ledger-options-at-left :left) (ledger-options-at-right :right))
        do (with-ledger-frame (frame name)
             (let ((pane (find-pane-named frame 'options)))
               (redisplay-frame-pane frame pane :force-p t)
               (flet ((queries ()
                        (loop for name in names collect (climi::find-av-query name pane))))
                 (let* ((places (gadget-places pane names))
                        (lefts (mapcar #'first places))
                        (rows (mapcar #'second places)))
                   (when alignment
                     (is (apply #'< rows) "~S: ~S" name places)
                     ;; The text field has a border of 5.
                     (is (<= (- (reduce #'max lefts) (reduce #'min lefts)) 5) "~S: ~S" name places)
                     (is (< 100 (first (shown-size (find-pane-named frame 'command) frame)))
                         "~S: the interactor has ~S" name
                         (shown-size (find-pane-named frame 'command) frame)))
                   (climi::accept-values-resynchronize pane)
                   (is (equal places (gadget-places pane names))
                       "~S: ~S became ~S" name places (gadget-places pane names))
                   (dolist (query (queries))
                     (climi::av-select-query query)
                     (is (equal places (gadget-places pane names))
                         "~S: ~S became ~S" name places (gadget-places pane names)))
                   (climi::av-change-query (first (queries)) :lisp-object)
                   (is (equal places (gadget-places pane names))
                       "~S: ~S became ~S" name places (gadget-places pane names))))))))

(defun values-of-question (function view &rest accept-args)
  "What ACCEPT of an integer returned in the last pass of a dialog, after each call that FUNCTION
makes to the function that it gets. That one gives the field a text."
  (let ((returned '()) (noted '()))
    (with-ledger-frame (frame 'ledger-dialog-table-frame)
      (let ((fiveam:*test-dribble* (make-broadcast-stream)))
        (call-in-dialog
         (lambda (dialog)
           (funcall function
                    (lambda (text)
                      (climi::av-apply-stream (make-instance 'typed-text :text text)
                                              (climi::find-av-query "Number" dialog))
                      (climi::accept-values-resynchronize dialog)
                      (push returned noted))))
         (find-pane-named frame 'pane)
         (lambda (stream)
           (setf returned (subseq (multiple-value-list
                                   (apply #'accept 'integer :stream stream :prompt "Number"
                                                            :view view accept-args))
                                  0 2))))))
    (reverse noted)))

(test ledger.accepting-values.value-beside-a-wrong-text
  "While a field has a text that is not of its type, ACCEPT returns the last right value, or the
default, and no type. The program that computes with the value does not get the text."
  (dolist (view (list climi::+textual-dialog-view+ '(climi::text-field-view)))
    (flet ((after (texts &rest args)
             (apply #'values-of-question (lambda (type-text) (mapc type-text texts)) view args)))
      (is (equal '((5 integer) (5 nil) (5 nil) (6 integer) (6 nil))
                 (after '("5" "x" "5 y" "6" "z") :default 1))
          "~S: ~S" view (after '("5" "x" "5 y" "6" "z") :default 1))
      (is (equal '((1 nil) (1 nil)) (after '("x" "y") :default 1))
          "~S: ~S" view (after '("x" "y") :default 1))
      (is (equal '((nil nil) (7 integer) (7 nil)) (after '("x" "7" "x")))
          "~S: ~S" view (after '("x" "7" "x"))))))

(test ledger.accepting-values.wrong-text-when-the-type-changes
  "The last right value is not returned if the question has another type now."
  (with-ledger-frame (frame 'ledger-dialog-table-frame)
    (let ((returned nil)
          (type 'integer)
          (fiveam:*test-dribble* (make-broadcast-stream)))
      (call-in-dialog
       (lambda (dialog)
         (flet ((type-text (text)
                  (climi::av-apply-stream (make-instance 'typed-text :text text)
                                          (climi::find-av-query "Question" dialog))
                  (climi::accept-values-resynchronize dialog)))
           (type-text "50")
           (is (eql 50 returned))
           (setf type '(integer 0 10))
           (climi::accept-values-resynchronize dialog)
           (is (eql 3 returned) "~S" returned)
           (type-text "4")
           (type-text "x")
           (is (eql 4 returned) "~S" returned)))
       (find-pane-named frame 'pane)
       (lambda (stream)
         (setf returned (accept type :stream stream :prompt "Question" :default 3)))))))
