(cl:in-package #:clim-properties)

;;; A newline makes a line, whichever way it comes into the buffer. Typed text is the
;;; measure. The ways are commands that turn an accept result into its text, and
;;; functions that fill the buffer.

(defun input-buffer-lines (editor)
  "The items of each line. A line that holds a newline character is no line."
  (let ((lines '()))
    (climi::map-over-lines (lambda (line) (push (coerce (cluffer:items line) 'list) lines))
                           (climi::editor-buffer editor))
    (nreverse lines)))

(defun input-state (editor)
  (list (input-buffer-lines editor) (stream-insertion-pointer editor)))

(defun input-text-result (text)
  (make-accept-result :display-string text :object text :type 'string))

(defun input-fill (editor text way)
  (ecase way
    (:typed (input-send-text editor text))
    (:replace-input (replace-input editor text :buffer-start 0))
    (:set-buffer (setf (input-editor-buffer editor) (coerce text 'vector)))
    (:result (setf (input-editor-buffer editor) (vector (input-text-result text))))))

(defun input-state-after (text way command position)
  "The lines and the insertion pointer after COMMAND in a buffer that is filled in WAY."
  (input-call-with-editor
   (lambda (editor)
     (setf (climi::%stream-rescanning-p editor) nil)
     (input-fill editor text way)
     (setf (stream-insertion-pointer editor)
           (min position (climi::stream-fill-pointer editor)))
     (input-send-command editor command)
     (input-state editor))))

(define-generator gen-input-lines () (string-of-p '(#\a #\b #\Space #\Newline))
  (gen-string-of '(#\a #\b #\Space #\Newline) :max-length 10))

(defproperty input.editor.every-newline-makes-a-line
    ((text (gen-input-lines))
     (way (gen-member :replace-input :set-buffer))
     (command (gen-member :next-line :previous-line :kill-line :bol :eol :forward :erase))
     (position (gen-integer-in 0 10)))
    (:suite :mcclim.properties.input :cost :stateful)
  (when (find #\Newline text) (classify :several-lines))
  (holds (equal (input-state-after text way command position)
                (input-state-after text :typed command position))))

(defproperty input.editor.the-text-of-a-result-has-lines
    ((text (gen-input-lines))
     (command (gen-member :forward :forward-word :delete :backward :backward-word :erase)))
    (:suite :mcclim.properties.input :cost :stateful)
  (when (string= text "") (discard))
  (when (find #\Newline text) (classify :several-lines))
  (let ((position (if (member command '(:forward :forward-word :delete)) 0 (length text))))
    (holds (equal (input-state-after text :result command position)
                  (input-state-after text :typed command position)))))

(defproperty input.editor.a-click-keeps-the-lines-of-a-result
    ((text (gen-input-lines)))
    (:suite :mcclim.properties.input :cost :stateful)
  (when (string= text "") (discard))
  (when (find #\Newline text) (classify :several-lines))
  (input-call-with-editor
   (lambda (editor)
     (setf (climi::%stream-rescanning-p editor) nil)
     (input-fill editor text :result)
     (redraw-input-buffer editor)
     (climi::update-cursor-position
      (climi::edit-cursor editor) editor
      (make-instance 'pointer-button-press-event :sheet editor :pointer nil :x 0 :y 0
                                                 :button +pointer-left-button+ :modifier-state 0))
     (holds (equal (input-buffer-lines editor)
                   (first (input-state-after text :typed :bol 0)))))))

;;; Gadgets

(defun input-gadget (class text)
  (make-instance (ecase class
                   (:field 'climi::text-field-pane)
                   (:editor 'climi::text-editor-pane))
                 :value text))

(defproperty input.gadget.keeps-the-value-it-is-given
    ((class (gen-member :field :editor)) (text (gen-input-lines)) (again (gen-input-lines)))
    (:suite :mcclim.properties.input)
  (when (find #\Newline text) (classify :several-lines))
  (let ((gadget (input-gadget class text)))
    (flet ((holds-value (value)
             (holds (equal (gadget-value gadget) value))
             (holds (= (cluffer:line-count (climi::editor-buffer gadget))
                       (if (eq class :field) 1 (1+ (count #\Newline value)))))))
      (holds-value text)
      (setf (gadget-value gadget) again)
      (holds-value again))))

(defproperty input.gadget.deletes-one-character
    ((class (gen-member :field :editor)) (text (gen-input-lines))
     (position (gen-integer-in 0 9)))
    (:suite :mcclim.properties.input)
  (unless (< position (length text)) (discard))
  (when (eql #\Newline (char text position)) (classify :newline))
  (let ((gadget (input-gadget class text)))
    (setf (climi::cursor-linear-position (climi::edit-cursor gadget)) position)
    (climi::ie-delete-object gadget (climi::editor-buffer gadget) nil 1)
    (holds (equal (gadget-value gadget)
                  (concatenate 'string (subseq text 0 position)
                               (subseq text (1+ position)))))))

;;; Keys

(defun input-key-names ()
  (sort (loop for name being the hash-keys of climi::*keysym-from-name* collect name)
        #'string<))

(define-generator gen-input-key () #'keywordp
  (apply #'gen-member (input-key-names)))

(defun input-text-after-key (key modifiers)
  (input-call-with-editor
   (lambda (editor)
     (input-send-text editor "ab")
     (climi::handle-input-editor-event
      editor (input-press editor key (climi::find-keysym-character key modifiers) modifiers))
     (input-editor-text editor))))

(defproperty input.editor.no-key-inserts-a-control-character
    ((key (gen-input-key))
     (modifiers (gen-member +no-key+ +shift-key+ +control-key+ +meta-key+)))
    (:suite :mcclim.properties.input :cost :stateful)
  (let ((text (input-text-after-key key modifiers)))
    (classify (if (> (length text) 2) :inserted :not-inserted))
    (holds (every (lambda (character)
                    (or (graphic-char-p character) (char= character #\Newline)))
                  text)
           "~S with modifiers ~D gives ~S" key modifiers text)))

(define-regression input.editor.no-key-inserts-a-control-character.escape
    input.editor.no-key-inserts-a-control-character
  :escape 0)

(define-regression input.editor.no-key-inserts-a-control-character.shift-tab
    input.editor.no-key-inserts-a-control-character
  :tab #.+shift-key+)

(define-regression input.editor.no-key-inserts-a-control-character.shift-return
    input.editor.no-key-inserts-a-control-character
  :return #.+shift-key+)
