(cl:in-package #:clim-properties)

(define-planted-defect input.backward-stops-at-line-start
    (:suite :mcclim.properties.input :function climi::smooth-backward-item)
  (lambda (cursor)
    (unless (cluffer:beginning-of-line-p cursor)
      (call-original cursor))))

(define-planted-defect input.position-off-by-one-after-first-line
    (:suite :mcclim.properties.input :function (setf climi::cursor-linear-position))
  (lambda (position cursor)
    (let ((first-line (cluffer:find-line (cluffer:buffer cursor) 0)))
      (call-original (if (> position (cluffer:item-count first-line))
                         (1- position)
                         position)
                     cursor))))

(define-planted-defect input.motion-compression-ignores-sheet
    (:suite :mcclim.properties.input :method (climi::queue-append (climi::simple-queue t)))
  (lambda (queue item)
    (when (input-plain-motion-p item)
      (setf (climi::queue-head queue)
            (remove-if #'input-plain-motion-p (climi::queue-head queue))
            (climi::queue-tail queue) (last (climi::queue-head queue))))
    (call-original queue item)))

(define-planted-defect input.taken-cells-keep-the-rest
    (:suite :mcclim.properties.input :function climi::detach-cell)
  #'first)

(define-planted-defect input.peek-walks-the-queue-itself
    (:suite :mcclim.properties.input :method (climi::queue-peek-if (t climi::simple-queue)))
  (lambda (predicate queue)
    (find-if predicate (climi::queue-head queue))))

(define-planted-defect input.prepend-appends
    (:suite :mcclim.properties.input :method (climi::queue-prepend (climi::simple-queue t)))
  (lambda (queue item)
    (climi::%queue-push-tail queue item)))

(define-planted-defect input.gesture-match-ignores-shift
    (:suite :mcclim.properties.input :function climi::event-data-matches-gesture-p)
  (lambda (type device modifiers gestures)
    (or (call-original type device modifiers gestures)
        (and (integerp modifiers)
             (call-original type device (logxor modifiers +shift-key+) gestures)))))

(define-planted-defect input.escape-is-no-character
    (:suite :mcclim.properties.input :function climi::gesture-key-name-designator)
  (lambda (key-or-name)
    (if (member key-or-name '(:escape :space :delete))
        key-or-name
        (call-original key-or-name))))

(define-planted-defect input.keys-without-a-character-match-no-character
    (:suite :mcclim.properties.input :function climi::same-key-p)
  (lambda (key-or-name other)
    (or (eql key-or-name other)
        (and (or (keywordp key-or-name) (keywordp other))
             (string-equal key-or-name other)))))

(define-planted-defect input.slide-forgets-its-anchor
    (:suite :mcclim.properties.input :function climi::extend-buffer-slide)
  (lambda (slide position)
    (call-original slide position)
    (setf (climi::%anchor slide) (climi::lcursor slide))))

(define-planted-defect input.unparse-drops-the-last-item
    (:suite :mcclim.properties.input :function climi::input-editor-unparse)
  (lambda (object stream &rest arguments)
    (let ((items (climi::accept-result-items object)))
      (apply #'replace-input stream (subseq items 0 (max 0 (1- (length items))))
             arguments))))

(define-planted-defect input.schedule-ignores-time
    (:suite :mcclim.properties.input
     :method (climi::queue-schedule (climi::schedule-mixin t t)))
  (lambda (queue event delay)
    (call-original queue event delay)
    (setf (climi::schedule-queue queue) (reverse (climi::schedule-queue queue)))))

(define-planted-defect input.minus-is-the-first-digit
    (:suite :mcclim.properties.input
     :method (climi::ie-negative-argument (climi::edward-mixin t t t)))
  (lambda (sheet buffer event numeric-argument)
    (call-original sheet buffer event numeric-argument)
    (setf (climi::numeric-argument-magnitude sheet) 1)))

(define-planted-defect input.list-ends-inside-a-string
    (:suite :mcclim.properties.input :function climi::scan-list)
  (lambda (items position backward)
    (call-original (substitute #\a #\" items) position backward)))

(define-planted-defect input.transpose-stops-before-the-end
    (:suite :mcclim.properties.input :function climi::edward-transpose)
  (lambda (editor scanner)
    (call-original editor scanner)
    (climi::smooth-backward-item (climi::edit-cursor editor))))

(define-planted-defect input.parentheses-leave-the-cursor-outside
    (:suite :mcclim.properties.input
     :method (climi::ie-insert-parentheses (climi::edward-mixin cluffer:buffer t t)))
  (lambda (sheet buffer event numeric-argument)
    (call-original sheet buffer event numeric-argument)
    (climi::smooth-forward-item (climi::edit-cursor sheet))))

(define-planted-defect input.capitalize-upcases-the-whole-word
    (:suite :mcclim.properties.input
     :method (climi::ie-capitalize-word (climi::edward-mixin cluffer:buffer t t)))
  (lambda (sheet buffer event numeric-argument)
    (declare (ignore buffer event))
    (climi::edward-change-words sheet numeric-argument
                                (lambda (character previous)
                                  (declare (ignore previous))
                                  (char-upcase character)))))

(define-planted-defect input.words-include-punctuation
    (:suite :mcclim.properties.input :function climi::word-item-p)
  (lambda (item)
    (or (call-original item) (eql item #\,))))

(define-planted-defect input.scrolling-ignores-the-count
    (:suite :mcclim.properties.input :function climi::scroll-frame-output)
  (lambda (count direction)
    (declare (ignore count))
    (call-original 1 direction)))

(define-planted-defect input.kill-entries-are-never-equal
    (:suite :mcclim.properties.input :function climi::items-equal)
  (constantly nil))

(define-planted-defect input.erased-objects-are-saved-reversed
    (:suite :mcclim.properties.input :function climi::edward-delete-objects)
  (lambda (editor count delete-item end-p merge)
    (declare (ignore merge))
    (call-original editor count delete-item end-p :back)))

(define-planted-defect input.accept-help-ignores-an-outer-override
    (:suite :mcclim.properties.input :function climi::extend-accept-help)
  (lambda (clauses type mode help)
    (call-original clauses type (if (eq mode :normal) :append mode) help)))

(define-planted-defect input.help-forgets-the-subhelp
    (:suite :mcclim.properties.input :function climi::ordered-accept-help)
  (lambda ()
    (last (call-original))))

(define-planted-defect input.completion-refuses-any-input
    (:suite :mcclim.properties.input
     :method (complete-input (input-editing-stream t)))
  (lambda (stream function &rest arguments)
    (apply #'call-original stream function :allow-any-input nil arguments)))

(define-planted-defect input.unmatched-text-is-accepted
    (:suite :mcclim.properties.input :function climi::complete-input-by-character)
  (lambda (stream function &optional allow-any-input)
    (declare (ignore allow-any-input))
    (call-original stream function t)))

(define-planted-defect input.string-completion-refuses-any-input
    (:suite :mcclim.properties.input :function climi::complete-input-by-character)
  (lambda (stream function &optional allow-any-input)
    (declare (ignore allow-any-input))
    (call-original stream function nil)))

(define-planted-defect input.typing-ignores-the-count
    (:suite :mcclim.properties.input
     :method (climi::ie-insert-object (climi::edward-mixin cluffer:buffer t t)))
  (lambda (sheet buffer event numeric-argument)
    (declare (ignore numeric-argument))
    (call-original sheet buffer event 1)))

(define-planted-defect input.a-key-inserts-its-character
    (:suite :mcclim.properties.input
     :method (climi::ie-insert-object (climi::edward-mixin cluffer:buffer t t)))
  (lambda (sheet buffer event numeric-argument)
    (declare (ignore buffer numeric-argument))
    (climi::smooth-insert-item (climi::edit-cursor sheet)
                               (if (characterp event) event (keyboard-event-character event)))))

(define-planted-defect input.replacing-deletes-one-more
    (:suite :mcclim.properties.input :function climi::smooth-replace-region)
  (lambda (cursor start end items)
    (call-original cursor start end items)
    (climi::smooth-delete-item cursor)))

(define-planted-defect input.transpose-starts-from-the-next-word
    (:suite :mcclim.properties.input :function climi::edward-transpose)
  (lambda (editor scanner)
    (climi::edward-move-over editor scanner 1)
    (call-original editor scanner)))

(define-planted-defect input.own-kill-counts-as-foreign
    (:suite :mcclim.properties.input :function climi::yank-from-history)
  (constantly nil))

(define-planted-defect input.counted-deletion-starts-an-entry
    (:suite :mcclim.properties.input :function climi::edward-delete-objects)
  (lambda (editor &rest arguments)
    (setf (climi::last-command editor) nil)
    (apply #'call-original editor arguments)))

(define-planted-defect input.finished-editors-swallow-the-line
    (:suite :mcclim.properties.input :function climi::input-editing-rescan-step)
  (lambda (editor &rest arguments)
    (multiple-value-prog1 (apply #'call-original editor arguments)
      (climi::stream-read-until-activated-p editor))))

(define-planted-defect input.finished-bodies-run-again
    (:suite :mcclim.properties.input :function climi::input-editing-rescan-step)
  (lambda (editor &rest arguments)
    (multiple-value-prog1 (apply #'call-original editor arguments)
      (when (plusp (climi::stream-fill-pointer editor))
        (immediate-rescan editor)))))

(define-planted-defect input.accept-does-not-wait
    (:suite :mcclim.properties.input :function climi::stream-read-until-activated-p)
  (lambda (editor &optional delimited-too)
    (declare (ignore editor delimited-too))))

(define-planted-defect input.every-scan-finds-an-empty-object
    (:suite :mcclim.properties.input :function climi::stream-read-until-activated-p)
  (lambda (editor &rest arguments)
    (when (= (stream-scan-pointer editor) (climi::stream-zero-pointer editor))
      (climi::sensitize-input editor nil 'null +textual-view+))
    (apply #'call-original editor arguments)))

(define-planted-defect input.string-stream-is-read-to-its-end
    (:suite :mcclim.properties.input
     :method (climi::stream-accept (string-stream t)))
  (lambda (stream type &rest arguments)
    (multiple-value-prog1 (apply #'call-original stream type arguments)
      (loop while (read-char stream nil)))))

(define-planted-defect input.wrapped-streams-keep-a-gesture
    (:suite :mcclim.properties.input
     :method (climi::stream-discard-gesture (climi::standard-encapsulating-stream t)))
  (lambda (stream gesture)
    (declare (ignore stream gesture))))

(define-planted-defect input.cursor-reaches-the-next-line
    (:suite :mcclim.properties.input :function climi::input-line-extent)
  (lambda (record index y height)
    (call-original record index y (* 2 height))))

(define-planted-defect input.accept-eats-its-delimiter
    (:suite :mcclim.properties.input :function accept)
  (lambda (type &rest arguments &key stream &allow-other-keys)
    (multiple-value-prog1 (apply #'call-original type arguments)
      (when (and (null climi::*recursive-accept-1-p*)
                 (climi::input-editing-stream-p stream)
                 (eql (read-gesture :stream stream :peek-p t) #\Space))
        (read-gesture :stream stream)))))

(define-planted-defect input.return-ends-only-one-accept
    (:suite :mcclim.properties.input :function climi::activator-left-by-accept)
  (lambda (editor)
    (declare (ignore editor))
    nil))

(define-planted-defect input.accept-forgets-the-delimiter-it-left
    (:suite :mcclim.properties.input :function climi::delimiter-left-by-accept)
  (lambda (editor position)
    (declare (ignore editor position))
    nil))

(define-planted-defect input.auto-activate-waits-for-return
    (:suite :mcclim.properties.input :function climi::sensitize-input)
  (lambda (editor &rest arguments)
    (setf climi::*input-ends-with-object-p* nil)
    (apply #'call-original editor arguments)))

(define-planted-defect input.forms-never-wait-for-return
    (:suite :mcclim.properties.input :function climi::sensitize-input)
  (lambda (editor &rest arguments)
    (setf climi::*input-ends-with-object-p* t)
    (apply #'call-original editor arguments)))

(define-planted-defect input.blanks-are-no-empty-input
    (:suite :mcclim.properties.input :function climi::whitespace-character-p)
  (lambda (character)
    (declare (ignore character))
    nil))

(define-planted-defect input.readers-see-the-blank
    (:suite :mcclim.properties.input :function climi::skip-left-blank)
  (lambda (stream type)
    (declare (ignore stream type))))

(define-planted-defect input.newlines-are-items-of-a-line
    (:suite :mcclim.properties.input :function climi::smooth-insert-input)
  (lambda (cursor items &key (start 0) (end (length items)))
    (loop for index from start below end
          do (cluffer:insert-item cursor (aref items index)))))

(define-planted-defect input.unparsed-text-loses-its-newlines
    (:suite :mcclim.properties.input :function climi::unparse-item-after-cursor)
  (lambda (cursor)
    (climi::smooth-insert-line
     cursor (climi::accept-result-items (climi::smooth-delete-item cursor)))))

(define-planted-defect input.lisp-types-ignore-their-default
    (:suite :mcclim.properties.input :function climi::read-or-take-default)
  (lambda (reader stream)
    (funcall reader stream)))

(define-planted-defect input.positions-do-not-count-newlines
    (:suite :mcclim.properties.input :function climi::line-tree-size)
  (lambda (node)
    (if node (cluffer-standard-buffer::item-count node) 0)))

(define-planted-defect input.noise-strings-are-not-noted
    (:suite :mcclim.properties.input :function climi::note-noise-string)
  #'identity)

(define-planted-defect input.lines-compare-the-wrong-way
    (:suite :mcclim.properties.input :function climi::line-compare)
  (lambda (line-1 line-2)
    (- (call-original line-1 line-2))))

(define-planted-defect input.a-gadget-drops-newlines
    (:suite :mcclim.properties.input :function climi::insert-gadget-text)
  (lambda (gadget items)
    (climi::smooth-insert-input (climi::edit-cursor gadget) (remove #\Newline items))))

(define-planted-defect input.other-key-names-are-unknown
    (:suite :mcclim.properties.input :function climi::standard-key-name)
  (lambda (name)
    name))

(define-planted-defect input.keystrokes-are-compared-by-their-text
    (:suite :mcclim.properties.input :function climi::same-keystroke-p)
  (lambda (keystroke other)
    (equal keystroke other)))

(define-planted-defect input.keypad-keys-stand-alone
    (:suite :mcclim.properties.input :function climi::keypad-key-plain-name)
  (lambda (name)
    (declare (ignore name))
    nil))

(define-planted-defect input.every-key-draws-all-lines
    (:suite :mcclim.properties.input
     :method (climi::output-record-complete-p (standard-updating-output-record)))
  (lambda (record)
    (declare (ignore record))
    nil))

(define-planted-defect input.invisible-values-have-no-mark
    (:suite :mcclim.properties.input :function climi::accept-result-shows-itself-p)
  #'climi::accept-result-acceptable-p)

(define-planted-defect input.shift-always-counts
    (:suite :mcclim.properties.input :function climi::shift-chose-character-p)
  (constantly nil))

(define-planted-defect input.shift-with-a-letter-key-is-dropped
    (:suite :mcclim.properties.input :function climi::event-data-matches-gesture-p)
  (lambda (type device modifiers gestures)
    (or (call-original type device modifiers gestures)
        (and (characterp device)
             (climi::shift-chose-character-p device modifiers)
             (call-original type device (logandc2 modifiers +shift-key+) gestures)))))

(define-planted-defect input.characters-are-written-one-by-one
    (:suite :mcclim.properties.input :function climi::replay-input-line)
  (lambda (stream line)
    (loop for item across (cluffer:items line)
          do (stream-write-char (climi::encapsulating-stream-stream stream) item))))

(define-planted-defect input.only-the-cursor-is-scrolled-into-view
    (:suite :mcclim.properties.input :function climi::scroll-to-input)
  (lambda (stream)
    (climi::scroll-extent* (climi::encapsulating-stream-stream* stream)
                           (climi::editing-cursor stream))))

(define-planted-defect input.messages-are-as-wide-as-the-pane
    (:suite :mcclim.properties.input :function climi::typeout-width)
  (lambda (stream)
    (+ (call-original stream) 20)))

(define-planted-defect input.messages-break-within-words
    (:suite :mcclim.properties.input :function climi::call-with-typeout-width)
  (lambda (drawer stream width)
    (call-original (lambda (stream)
                     (climi::with-end-of-line-action (stream :wrap)
                       (funcall drawer stream)
                       (climi::stream-close-text-output-record stream)))
                   stream width)))

(define-planted-defect input.messages-name-no-key
    (:suite :mcclim.properties.input :function climi::key-in-words)
  (lambda (gesture)
    (declare (ignore gesture))
    nil))

(define-planted-defect input.messages-are-the-same-for-every-program
    (:suite :mcclim.properties.input
     :function climi::frame-manager-display-input-editor-error)
  (lambda (frame-manager frame stream condition)
    (declare (ignore frame-manager frame))
    (with-input-editor-typeout (stream :erase t)
      (princ condition stream))))

(define-planted-defect input.completion-matches-only-the-same-case
    (:suite :mcclim.properties.input :function climi::match-prefix)
  (lambda (text choice)
    (alexandria:starts-with-subseq text choice :test #'char=)))

(define-planted-defect input.completion-drops-the-other-chunks
    (:suite :mcclim.properties.input :function climi::match-compound)
  (lambda (text choice match-chunk)
    (let ((chunks (call-original text choice match-chunk)))
      (subseq chunks 0 (min (length chunks) (length (completion-chunks text)))))))

(define-planted-defect input.messages-leave-the-margin-out-twice
    (:suite :mcclim.properties.input :function climi::typeout-width)
  (lambda (stream)
    (max 1 (- (call-original stream)
              (bounding-rectangle-min-x (stream-page-region stream))))))

(define-planted-defect input.the-editor-signals-accelerators-for-itself
    (:suite :mcclim.properties.input :function climi::signal-editor-gesture)
  (lambda (event)
    (call-original event)
    (signal 'accelerator-gesture :event event)))

(define-planted-defect input.the-editor-keeps-accelerators-to-itself
    (:suite :mcclim.properties.input :function climi::signal-editor-gesture)
  (lambda (event)
    (call-original event)
    (setf *accelerator-gestures* '())))

(define-planted-defect input.clock-moves-in-steps
    (:suite :mcclim.properties.input :function climi::clock-time)
  (lambda ()
    (* 4000000 (floor (call-original) 4000000))))

(define-planted-defect input.clock-is-a-single-float
    (:suite :mcclim.properties.input :function climi::clock-time)
  (lambda ()
    (round (* (rational (coerce (/ (call-original) (expt 10 9)) 'single-float)) (expt 10 9)))))

(define-planted-defect input.messages-take-a-description-as-it-is
    (:suite :mcclim.properties.input :function climi::type-in-words)
  (lambda (type)
    (describe-presentation-type type nil 1)))

(define-planted-defect input.editor.middle-button-uses-the-rows-of-the-pane
    (:suite :mcclim.properties.input
     :method (climi::ie-request-primary (climi::edward-mixin cluffer:buffer t t)))
  (lambda (editor buffer event numeric-argument)
    (declare (ignore buffer numeric-argument))
    (multiple-value-bind (line position)
        (climi::edward-cursor-position-from-coordinates
         editor (pointer-event-x event) (pointer-event-y event))
      (climi::smooth-set-position (climi::edit-cursor editor) line position))))
