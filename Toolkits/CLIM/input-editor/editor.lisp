;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2020-2023 Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; The base for input editing. This file does not implement stream interfaces.
;;; A concrete implementation is Edward (based on Cluffer), on top of which both
;;; gadgets and input editing streams are defined. A common abstraction allows
;;; redefining gesture-sets for both streams and gadgets.
;;;
;;; TODO make the editor use command tables instead of hash tables
;;; TODO add-input-editor-command adds a function but we want a name - checkme
;;; TODO implement the syntax-aware editing
;;; TODO import syntaxes from drei (most notably indentation and inks for lisp)

(in-package #:clim-internals)

(defgeneric editor-buffer (sheet)
  (:documentation "Returns an opaque editor buffer."))

;; (define-command-table editor-common :inherit-from nil)
;; (define-command-table editor-emacs  :inherit-from '(editor-command-table))
;; (define-command-table editor-cua    :inherit-from '(editor-command-table))
;; (define-command-table editor-vim    :inherit-from '(editor-command-table))

;;; The key is a gesture name and the value is an input editor command or a
;;; sub-table. This should be replaced by a command table.
(defvar *input-editor-commands*
  (make-hash-table :test #'equal))

(defgeneric input-editor-table (sheet)
  (:documentation "Returns the input editor command table.")
  (:method (sheet)
    (declare (ignore sheet))
    *input-editor-commands*))

;;; GESTURES - gestures that must be typed in order to invoke the command
;;; FUNCTION - lambda list: (sheet buffer event numeric-argument)
;;; COMMAND-TABLE - [McCLIM extension] the command table of the new command
(defun add-input-editor-command
    (gestures command &optional (editor-table *input-editor-commands*))
  (when (rest gestures)
    (error "Chained editor commands are not yet supported."))
  (setf (gethash (first gestures) editor-table) command))

(defun find-input-editor-command (event editor-command-table)
  (maphash (lambda (gesture-name function-or-table)
             ;; Insert object is matched last.
             (when (and (not (eq gesture-name :ie-insert-object))
                        (event-matches-gesture-name-p event gesture-name))
               ;; Should we look for other gesture names that match the event?
               ;; Or maybe the ie-command definer should error for duplicates?
               (return-from find-input-editor-command
                 function-or-table)))
           editor-command-table)
  (if (event-matches-gesture-name-p event :ie-insert-object)
      #'ie-insert-object
      nil))

(defun handle-input-editor-event (client event)
  "This function returns true when the editor command was executed."
  (if-let ((command (find-input-editor-command event (input-editor-table client))))
    (let ((buffer (editor-buffer client)))
      (invoke-with-numeric-argument
       client (lambda (numarg) (funcall command client buffer event numarg)))
      t)
    nil))

(defgeneric invoke-with-numeric-argument (editor continuation)
  (:documentation "Calls CONTINUATION with the accumulated numeric argument, and
then resets the argument unless CONTINUATION has extended it."))

(defgeneric reset-numeric-argument (editor))

(defgeneric note-input-editor-command-executed (editor type)
  (:method (editor type)
    (declare (ignore editor type))))

(defmacro define-input-editor-command (name-and-options gestures)
  (destructuring-bind (name &key type) (ensure-list name-and-options)
    (let ((gesture-name (make-keyword name))
          (rescan (ecase type
                    ((:motion :scroll :argument nil) nil)
                    ((:edit :kill :yank :abort) t)
                    ;; When we push after the scan pointer, then there is no
                    ;; need to trigger the rescan because we've not reached yet
                    ;; the new output. This is most useful when the insertion
                    ;; pointer is at the end of the buffer. -- jd -2025-03-04
                    ((:push) :extend)
                    #+ (or) ((:???) :immediate))))
      `(progn
         (defgeneric ,name (sheet buffer event numeric-argument)
           (:method (sheet buffer event numeric-argument)
             (format *debug-io* "~a not defined for args ~a (~a).~%" ',name
                     (mapcar (alexandria:compose #'class-name #'class-of)
                             (list sheet buffer event))
                     numeric-argument))
           (:method ((stream encapsulating-stream) buffer event num-arg)
             (,name (encapsulating-stream-stream stream) buffer event num-arg))
           ,@(unless (eq type :argument)
               `((:method :after ((sheet edward-mixin) buffer event numeric-argument)
                   (declare (ignore buffer event numeric-argument))
                   (if (eq (last-command sheet) :abort)
                       (setf (last-command sheet) nil)
                       (setf (last-command sheet) ,type))
                   (when (last-command sheet)
                     (note-input-editor-command-executed sheet ,type)))))
           (:method :after ((stream input-editing-stream) buffer event num-arg)
             (declare (ignorable stream buffer event num-arg))
             ,@(ecase rescan
                 (:immediate  `((immediate-rescan stream)))
                 ((t :extend) `((queue-rescan stream)))
                 ((nil)       `()))))
         (delete-gesture-name ,gesture-name)
         ,@(loop for (type . gesture-spec) in gestures
                 collect `(add-gesture-name ,gesture-name ,type ',gesture-spec))
         (add-input-editor-command '(,gesture-name) (function ,name))))))

;;; This command is by default a no-op.
(define-input-editor-command ie-default-command ())

#+ ()
(defmethod ie-default-command (s i e &optional n)
  (declare (ignore s i e n)))

;;; Commands proposed in the spec.

;;; Motion
(define-input-editor-command (ie-forward-object :type :motion)
    ((:keyboard :f :control)
     (:keyboard :right)))

(define-input-editor-command (ie-forward-word :type :motion)
    ((:keyboard :f :meta)
     (:keyboard :right :control)))

(define-input-editor-command (ie-backward-object :type :motion)
    ((:keyboard :b :control)
     (:keyboard :left)))

(define-input-editor-command (ie-backward-word :type :motion)
    ((:keyboard :b :meta)
     (:keyboard :left :control)))

(define-input-editor-command (ie-forward-sexp :type :motion)
    ((:keyboard :f :control :meta)))

(define-input-editor-command (ie-backward-sexp :type :motion)
    ((:keyboard :b :control :meta)))

(define-input-editor-command (ie-beginning-of-line :type :motion)
    ((:keyboard :a :control)
     (:keyboard :home)))

(define-input-editor-command (ie-end-of-line :type :motion)
    ((:keyboard :e :control)
     (:keyboard :end)))

(define-input-editor-command (ie-next-line :type :motion)
    ((:keyboard :n :control)
     (:keyboard :down)))

(define-input-editor-command (ie-previous-line :type :motion)
    ((:keyboard :p :control)
     (:keyboard :up)))

(define-input-editor-command (ie-beginning-of-buffer :type :motion)
    ((:keyboard #\< :meta)
     (:keyboard :home :control)))

(define-input-editor-command (ie-end-of-buffer :type :motion)
    ((:keyboard #\> :meta)
     (:keyboard :end :control)))

;;; I'd like to have a different _default_ numeric argument for each gesture:
;;; for the keyboard gesture and C-wheel_down it would be one page, and for
;;; :wheel-down it would be four lines.
(define-input-editor-command (ie-scroll-forward :type :scroll)
    ((:pointer-scroll :wheel-down :control)
     (:keyboard #\v :control)
     (:keyboard :page-down)
     (:keyboard :next)))

(define-input-editor-command (ie-scroll-backward :type :scroll)
    ((:pointer-scroll :wheel-up :control)
     (:keyboard #\v :meta)
     (:keyboard :page-up)
     (:keyboard :prior)))

(define-input-editor-command (ie-select-object :type :motion)
    (;; :select ; <- support named gesturs to copy their specs?
     (:pointer-button-press :left)
     (:keyboard #\space :control)))

(define-input-editor-command (ie-release-object :type :motion)
    ((:pointer-button-release :left)))

;;; The dragged object may be either a selected region or the edit cursor
;;; modifying the selected region.
(define-input-editor-command (ie-select-region :type :motion)
    ((:pointer-motion :left)))

(define-input-editor-command (ie-context-menu :type :motion)
    ((:pointer-button-press :right)))

;;; Deletion commands

;;; XXX don't use the character #\delete because some (ekhm CCL) implementations
;;; think that it is the same as #\backspace. To avoid confusion use #\rubout.

(define-input-editor-command (ie-delete-object :type :edit)
    ((:keyboard :d :control)
     (:keyboard #\rubout)
     (:keyboard #\rubout :shift)))

(define-input-editor-command (ie-erase-object :type :edit)
    ((:keyboard #\backspace)
     (:keyboard #\backspace :shift)))

;;; XXX Should this put contents in the kill ring?  :type :kill
(define-input-editor-command (ie-clear-input-buffer :type :edit)
    ((:keyboard :clear)
     (:keyboard #\backspace :control :meta :shift)))

;;; Killing spree

(define-input-editor-command (ie-delete-word :type :kill)
    ((:keyboard :d :meta)
     (:keyboard :d :meta)
     (:keyboard #\rubout :control)
     (:keyboard #\rubout :control :shift)))

(define-input-editor-command (ie-erase-word :type :kill)
    ((:keyboard #\Backspace :meta)
     (:keyboard #\Backspace :control)
     (:keyboard #\Backspace :meta :shift)
     (:keyboard #\Backspace :control :shift)))

(define-input-editor-command (ie-delete-sexp :type :kill)
    ((:keyboard :k :control :meta)))

(define-input-editor-command (ie-erase-sexp :type :kill)
    ((:keyboard #\Backspace :control :meta)))

(define-input-editor-command (ie-kill-line :type :kill)
    ((:keyboard :k :control)))

(define-input-editor-command (ie-kill-slide :type :kill)
    ((:keyboard :w :control)))

#+ (or)
(define-input-editor-command (ie-kill-region :type :kill)
    ((:keyboard :w :control)))

;;; Editing operations

(define-input-editor-command (ie-insert-newline :type :edit)
    ((:keyboard :j :control)
     (:keyboard #\Newline)
     (:keyboard #\Return)
     (:keyboard :kp-enter)
     (:keyboard #\Newline :shift)
     (:keyboard #\Return :shift)
     (:keyboard :kp-enter :shift)))

(define-input-editor-command (ie-insert-newline-after-cursor :type :edit)
    ((:keyboard :o :control)))

(define-input-editor-command (ie-insert-parentheses :type :edit)
    ((:keyboard #\( :meta)))

;;; Transposition commands seem to be savoured by some Emacs users, so we'll
;;; leave them be. They don't seem to be present in the "cua" world.
(define-input-editor-command (ie-transpose-objects :type :edit)
    ((:keyboard :t :control)))

(define-input-editor-command (ie-transpose-words :type :edit)
    ((:keyboard :t :meta)))

(define-input-editor-command (ie-transpose-sexps :type :edit)
    ((:keyboard :t :control :meta)))

(define-input-editor-command (ie-upcase-word :type :edit)
    ((:keyboard :u :meta)))

(define-input-editor-command (ie-downcase-word :type :edit)
    ((:keyboard :l :meta)))

(define-input-editor-command (ie-capitalize-word :type :edit)
    ((:keyboard :c :meta)))

;;; IE-YANK-HISTORY is for input editing streams. Should IE-YANK-KILL-RING
;;; first look in the clipboard? Should IE-KILL-* put killed content in the
;;; clipboard? The answer to both question is "rather yes".
(define-input-editor-command (ie-yank-kill-ring :type :yank)
    ((:keyboard :y :control)))

(define-input-editor-command (ie-yank-next-item :type :yank)
    ((:keyboard :y :meta)))

(define-input-editor-command (ie-yank-history :type :yank)
    ((:keyboard :y :control :meta)))


;;; The clipboard and the primary selection
(define-input-editor-command (ie-request-primary :type :edit)
    ((:pointer-button-press :middle)))

(define-input-editor-command (ie-cut :type :edit)
    ((:keyboard :x :control)))

(define-input-editor-command (ie-copy :type nil)
    ((:keyboard :c :control)))

;;; Control-V scrolls. Control-Y yanks what another application put in the
;;; clipboard, and IE-PASTE is in the context menu.
(define-input-editor-command (ie-paste :type :edit) ())

;;;
(define-input-editor-command (ie-abort :type :abort)
    ((:keyboard :g :control)))

;;; implementme(?) C-z (cua) C-/ (emacs), redo C-y (cua) C-spooky (emacs)

;;; Numeric arguments.

;;; FIXME do we really want to handle universal arguments as commands?
(define-input-editor-command (ie-numeric-argument :type nil)
    ((:keyboard :u :control)))

;;; Unlike the universal argument these leave LAST-COMMAND alone, so that kills
;;; merge across a count.
(define-input-editor-command (ie-digit-argument :type :argument)
    #.(loop for digit across "0123456789"
            append (loop for modifiers in '((:control) (:meta) (:control :meta))
                         collect `(:keyboard ,digit ,@modifiers))))

(define-input-editor-command (ie-negative-argument :type :argument)
    ((:keyboard #\- :control)
     (:keyboard #\- :meta)
     (:keyboard #\- :control :meta)))

;;; FIXME we should put here something meaningful. Then use (:TYPE :EDIT).
(define-input-editor-command (ie-complete-object :type nil)
    ((:keyboard :tab)))

;;; Inserts an object in the buffer.
(define-input-editor-command (ie-insert-object :type :push)
    ((:keyboard t)
     (:keyboard t :shift)
     (:keyboard #\space :shift)))

;;; IME
(define-input-editor-command (ie-ime-preedit-object :type nil)
    ((:keyboard :ie-ime-preedit-object)))

(define-input-editor-command (ie-ime-commit-object :type :edit)
    ((:keyboard :ie-ime-commit-object)))
