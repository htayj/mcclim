(cl:in-package #:clim-properties)

(define-planted-defect commands.translators-skip-parents
    (:suite :mcclim.properties.commands :function map-over-command-table-translators)
  (lambda (function table &key inherited)
    (declare (ignore inherited))
    (call-original function table :inherited nil)))

(define-planted-defect commands.frame-passes-a-list
    (:suite :mcclim.properties.commands :method (execute-frame-command (application-frame t)))
  (lambda (frame command)
    (declare (ignore frame))
    (funcall (first command) (rest command))))

(define-planted-defect commands.inheritance-depth-one
    (:suite :mcclim.properties.commands
     :function command-accessible-in-command-table-p)
  (lambda (command table)
    (or (command-present-in-command-table-p command table)
        (some (lambda (parent) (command-present-in-command-table-p command parent))
              (command-table-inherit-from (find-command-table table))))))

(define-planted-defect commands.unparser-omits-keywords
    (:suite :mcclim.properties.commands :function command-line-command-unparser)
  (lambda (table stream command &rest arguments)
    (let ((text (with-output-to-string (string)
                  (apply #'call-original table string command arguments))))
      (loop for index below 3
            for name = (format nil ":Key-~D " index)
            for start = (search name text)
            when start
              do (setf text (concatenate 'string (subseq text 0 start)
                                         (subseq text (+ start (length name))))))
      (write-string text stream))))

(define-planted-defect commands.remove-leaves-menu-item
    (:suite :mcclim.properties.commands :function remove-command-from-command-table)
  (lambda (command table &rest arguments)
    (let* ((table (find-command-table table))
           (menu (copy-list (slot-value table 'climi::menu))))
      (multiple-value-prog1 (apply #'call-original command table arguments)
        (setf (slot-value table 'climi::menu) menu)))))

(define-planted-defect commands.lookup-ignores-modifiers
    (:suite :mcclim.properties.commands :function lookup-keystroke-item)
  (lambda (gesture table &rest arguments)
    (if (typep gesture 'key-press-event)
        (loop for name in *commands-gesture-names*
              for event = (commands-key-event name)
              when (eql (keyboard-event-character event)
                        (keyboard-event-character gesture))
                do (multiple-value-bind (item holder) (call-original event table)
                     (when item
                       (return (values item holder)))))
        (apply #'call-original gesture table arguments))))

(define-planted-defect commands.after-ignored
    (:suite :mcclim.properties.commands :function climi::%add-menu-item)
  (lambda (table item after)
    (call-original table item (if (stringp after) :end after))))

(define-planted-defect commands.disabled-set-shared
    (:suite :mcclim.properties.commands
     :method (command-enabled (t standard-application-frame)))
  (lambda (command frame &rest options)
    (declare (ignore options))
    (and (command-accessible-in-command-table-p command (frame-command-table frame))
         t)))

(define-planted-defect commands.keyword-names-are-not-completed
    (:suite :mcclim.properties.commands :function climi::complete-from-possibilities)
  (lambda (so-far &rest arguments)
    (if (member so-far '(":w" ":h") :test #'string-equal)
        (values so-far nil nil 0 '())
        (apply #'call-original so-far arguments))))

(define-planted-defect commands.strings-end-only-at-their-end
    (:suite :mcclim.properties.commands :function climi::string-ended-without-input-p)
  (constantly nil))

(define-planted-defect commands.quotation-marks-are-ordinary-characters
    (:suite :mcclim.properties.commands :function climi::next-quotation)
  (lambda (state character token)
    (declare (ignore state character token))
    (values nil t)))

(define-planted-defect commands.inner-quotation-marks-are-written-once
    (:suite :mcclim.properties.commands :function climi::quoted-token)
  (lambda (token &key open)
    (format nil "\"~A~:[\"~;~]" token open)))

(define-planted-defect commands.choice-ends-at-a-blank
    (:suite :mcclim.properties.commands :function climi::choice-may-continue-p)
  (constantly nil))

(define-planted-defect commands.unread-rest-is-skipped
    (:suite :mcclim.properties.commands :function climi::check-for-unread-text)
  (constantly nil))

(define-planted-defect commands.blanks-belong-to-the-choice
    (:suite :mcclim.properties.commands :function climi::without-blanks-at-the-end)
  (lambda (function text)
    (declare (ignore function))
    text))

(define-planted-defect commands.blank-behind-a-separator-is-read
    (:suite :mcclim.properties.commands :function climi::blank-behind-separator-p)
  (constantly nil))

(define-planted-defect commands.errors-show-the-type-as-lisp
    (:suite :mcclim.properties.commands :function climi::type-in-words)
  (lambda (type)
    (prin1-to-string type)))

(define-planted-defect commands.errors-of-completion-name-no-choice
    (:suite :mcclim.properties.commands :function climi::invalid-completion)
  (lambda (function so-far)
    (declare (ignore function))
    (simple-parse-error "Completion for ~S failed." so-far)))

(define-planted-defect commands.errors-name-one-word-of-the-rest
    (:suite :mcclim.properties.commands :function climi::unread-keyword-text)
  (lambda (stream start condition)
    (declare (ignore stream start))
    (climi::no-completion-unmatched condition)))

(define-planted-defect commands.disabled-names-hide-inherited-ones
    (:suite :mcclim.properties.commands :function climi::enabled-command-names)
  (lambda (table)
    (let ((disabled (climi::disabled-commands *application-frame*)))
      (remove-if (lambda (name)
                   (block hidden
                     (climi::map-over-command-table-names
                      (lambda (other command)
                        (when (and (string= (car name) other) (member command disabled))
                          (return-from hidden t)))
                      table)
                     nil))
                 (call-original table)))))
